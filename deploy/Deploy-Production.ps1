<#
.SYNOPSIS
    Stage Flutter Web and back up Beetaskee on IIS. Deploy and check health when explicitly enabled.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string] $PublishPath,
    [ValidateSet('BackupOnly', 'Deploy')][string] $Mode = 'BackupOnly',
    [string] $DeployRoot = 'D:\Deployments\Beetaskee',
    [string] $CommitSha = $env:GITHUB_SHA,
    [int] $HealthTimeoutSec = 180,
    [int] $StopTimeoutSec = 120
)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'Beetaskee.Iis.psm1') -DisableNameChecking

function Get-TreeStats([string] $Path, [switch] $ExcludeLogs) {
    $items = @(Get-ChildItem -LiteralPath $Path -Force |
        Where-Object { -not ($ExcludeLogs -and $_.PSIsContainer -and $_.Name -ieq 'logs') })
    $files = @(foreach ($item in $items) {
        if ($item.PSIsContainer) { Get-ChildItem -LiteralPath $item.FullName -Recurse -File -Force }
        else { $item }
    })
    $sum = $files | Measure-Object -Property Length -Sum
    return @{ Files = $sum.Count; Bytes = [long]$sum.Sum }
}

function Save-Snapshot([string] $Source, [string] $Destination, [switch] $ExcludeLogs, $Release) {
    $staging = "$Destination.partial"
    $expected = Get-TreeStats $Source -ExcludeLogs:$ExcludeLogs
    $exclusions = @()
    if ($ExcludeLogs) { $exclusions = @('/XD', (Join-Path $Source 'logs')) }
    Invoke-IisCopy $Source $staging $exclusions
    $actual = Get-TreeStats $staging
    if ($actual.Files -ne $expected.Files -or $actual.Bytes -ne $expected.Bytes) {
        throw "Incomplete snapshot $staging ($($actual.Files) files, expected $($expected.Files))."
    }
    $required = @('index.html', 'flutter_bootstrap.js', 'main.dart.js')
    $backupMarker = Join-Path $staging 'beetaskee-release.json'
    $hasMarker = Test-Path -LiteralPath (Join-Path $Source 'beetaskee-release.json')
    if ($hasMarker) { $required += 'beetaskee-release.json' }
    foreach ($relative in $required) {
        $before = (Get-FileHash -LiteralPath (Join-Path $Source $relative)).Hash
        $after = (Get-FileHash -LiteralPath (Join-Path $staging $relative)).Hash
        if ($before -ne $after) { throw "Snapshot verification failed for $relative." }
    }
    if ($Release.bundleSha256 -and -not $hasMarker) {
        [IO.File]::WriteAllText($backupMarker, ($Release | ConvertTo-Json))
        Write-Host 'Added the verified legacy release marker to the backup.'
    }
    Read-WebRelease $staging $Release.firebaseProjectId -LegacyBundleSha256 $Release.bundleSha256 | Out-Null
    Rename-Item -LiteralPath $staging -NewName (Split-Path -Leaf $Destination)
    Write-Host "Snapshot verified: $Destination ($($actual.Files) files, $($actual.Bytes) bytes)."
}

function Remove-OldEntries([string] $Folder, [int] $Keep, [scriptblock] $Filter) {
    $prefix = (Get-LocalPath $Folder) + '\'
    $old = @(Get-ChildItem -LiteralPath $Folder -Force | Where-Object $Filter |
        Sort-Object Name -Descending | Select-Object -Skip $Keep)
    foreach ($item in $old) {
        if (-not (Get-LocalPath $item.FullName).StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) {
            throw "Retention path outside $Folder."
        }
        Assert-NoReparsePoint $item.FullName
        if ($item.PSIsContainer) { Assert-NoLinkedChildren $item.FullName }
        Remove-Item -LiteralPath $item.FullName -Recurse -Force
    }
}

$lock = $null
$transcribing = $false
$exitCode = 0
try {
    $targetPath = Join-Path $DeployRoot 'iis-target.json'
    if (-not (Test-Path -LiteralPath $targetPath -PathType Leaf)) {
        if ($Mode -eq 'Deploy') { throw "Configure $targetPath before enabling Deploy." }
        Write-Host "Build available. Backup pending: configure $targetPath after Test Beetaskee Runner."
        exit 0
    }
    $principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
    if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        throw 'The self-hosted runner must have administrator permissions.'
    }
    $lock = Enter-DeploymentLock $DeployRoot
    $target = Read-IisTarget $DeployRoot
    $ProductionPath = $target.productionPath
    $AppPools = @($target.appPools)
    $checks = @(Get-IisHealthChecks $target)
    $production = Read-WebRelease $ProductionPath $target.firebaseProjectId -LegacyBundleSha256 $target.legacyBundleSha256
    $publish = Read-WebRelease $PublishPath $target.firebaseProjectId
    if ($CommitSha -and $publish.commit -cne $CommitSha) { throw 'Publish commit differs from the workflow commit.' }
    if ((Test-PathOverlap (Get-LocalPath $PublishPath) $ProductionPath) -or
        (Test-PathOverlap (Get-LocalPath $PublishPath) (Get-LocalPath $DeployRoot))) {
        throw 'Publish must be outside production and deployment storage.'
    }
    $releaseId = '{0}_{1}' -f (Get-Date -Format 'yyyyMMdd-HHmmss-fff'), $publish.commit.Substring(0, 7)
    $releaseDir = Join-Path $DeployRoot 'releases'
    $backupDir = Join-Path $DeployRoot 'backup'
    $logDir = Join-Path $DeployRoot 'logs'
    foreach ($dir in @($releaseDir, $backupDir, $logDir)) {
        Assert-NoReparsePoint $dir
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
    }
    $logPath = Join-Path $logDir "deploy-$releaseId.log"
    Assert-NoReparsePoint $logPath
    Start-Transcript -LiteralPath $logPath | Out-Null
    $transcribing = $true
    Write-Host "Beetaskee $Mode | publish=$PublishPath | production=$ProductionPath | sites=$($target.sites -join ', ')"
    Assert-IisConfiguration $PublishPath
    Assert-IisConfiguration $ProductionPath
    if ($Mode -eq 'Deploy') {
        Get-Command curl.exe -ErrorAction Stop | Out-Null
        Test-IisHealth $checks $production $HealthTimeoutSec
    }

    Assert-NoLinkedChildren $PublishPath
    Assert-NoLinkedChildren $ProductionPath
    $requiredBytes = (Get-TreeStats $PublishPath).Bytes + (Get-TreeStats $ProductionPath -ExcludeLogs).Bytes
    $drive = Get-PSDrive -Name (Split-Path -Qualifier $DeployRoot).TrimEnd(':')
    if ($drive.Free -lt ($requiredBytes + 100MB)) { throw 'Insufficient free space to stage and back up production.' }

    $releasePath = Join-Path $releaseDir $releaseId
    $backupPath = Join-Path $backupDir $releaseId
    Save-Snapshot $PublishPath $releasePath -Release $publish
    Save-Snapshot $ProductionPath $backupPath -ExcludeLogs -Release $production
    Write-Host "Backup created: $backupPath"

    Remove-OldEntries $backupDir 10 { $_.PSIsContainer -and $_.Name -match '^\d{8}-\d{6}-\d{3}_[0-9a-f]{7}$' }
    Remove-OldEntries $releaseDir 5 { $_.PSIsContainer -and $_.Name -match '^\d{8}-\d{6}-\d{3}_[0-9a-f]{7}$' }
    Remove-OldEntries $logDir 30 { -not $_.PSIsContainer -and $_.Name -match '^deploy-\d{8}-\d{6}-\d{3}_[0-9a-f]{7}\.log$' }
    foreach ($name in @('Rollback-Production.ps1', 'Beetaskee.Iis.psm1')) {
        $destination = Join-Path $DeployRoot $name
        Assert-NoReparsePoint $destination
        Copy-Item -LiteralPath (Join-Path $PSScriptRoot $name) -Destination $destination -Force
    }

    if ($Mode -eq 'Deploy') {
        $copyStarted = $false
        try {
            Set-AppPoolsState $AppPools Stopped $StopTimeoutSec
            $copyStarted = $true
            Invoke-IisCopy $releasePath $ProductionPath (Get-ProtectedArguments $target $releasePath)
            Set-AppPoolsState $AppPools Started 60
            Test-IisHealth $checks $publish $HealthTimeoutSec
        }
        catch {
            $deployError = $_.Exception.Message
            try {
                if ($copyStarted) {
                    Write-Host "Restoring verified backup $backupPath"
                    Set-AppPoolsState $AppPools Stopped $StopTimeoutSec
                    Invoke-IisCopy $backupPath $ProductionPath (Get-ProtectedArguments $target $backupPath)
                }
                Set-AppPoolsState $AppPools Started 60
                Test-IisHealth $checks $production $HealthTimeoutSec
                Write-Host 'Original release healthy.'
            }
            catch {
                Write-Host "##[error]Recovery failed: $($_.Exception.Message). Backup: $backupPath"
                try { Set-AppPoolsState $AppPools Started 60 } catch { Write-Host "##[error]$($_.Exception.Message)" }
            }
            throw "Deploy failed: $deployError"
        }
    }
    Write-Host "RESULT: SUCCESS ($Mode)"
}
catch {
    $exitCode = 1
    Write-Host "##[error]$($_.Exception.Message)"
    Write-Host 'RESULT: FAILED'
}
finally {
    if ($transcribing) { Stop-Transcript | Out-Null }
    if ($lock) { $lock.Dispose() }
}
exit $exitCode
