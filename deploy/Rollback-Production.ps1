<#
.SYNOPSIS
    Restore a Beetaskee backup or redeploy a staged release on IIS.
.EXAMPLE
    .\Rollback-Production.ps1 -List
.EXAMPLE
    .\Rollback-Production.ps1 -BackupName 20261209-164525-100_09d3858
#>
[CmdletBinding(DefaultParameterSetName = 'Backup')]
param(
    [Parameter(ParameterSetName = 'List')][switch] $List,
    [Parameter(ParameterSetName = 'Backup')][string] $BackupName,
    [Parameter(ParameterSetName = 'Backup')][switch] $IncludeConfig,
    [Parameter(Mandatory = $true, ParameterSetName = 'Release')][string] $ReleaseName,
    [switch] $Force,
    [string] $DeployRoot = 'C:\Deployments\Beetaskee',
    [int] $HealthTimeoutSec = 180,
    [int] $StopTimeoutSec = 120
)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'Beetaskee.Iis.psm1') -DisableNameChecking

$lock = $null
$transcribing = $false
$exitCode = 0
try {
    $principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
    if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        throw 'Run this script in PowerShell as Administrator.'
    }
    $target = Read-IisTarget $DeployRoot
    $ProductionPath = $target.productionPath
    $AppPools = @($target.appPools)
    $backupDir = Join-Path $DeployRoot 'backup'
    $releaseDir = Join-Path $DeployRoot 'releases'
    $autoName = '^\d{8}-\d{6}-\d{3}_[0-9a-f]{7}$'
    foreach ($dir in @($backupDir, $releaseDir)) { Assert-NoReparsePoint $dir }

    if ($List) {
        $(foreach ($dir in @($backupDir, $releaseDir)) {
            if (-not (Test-Path -LiteralPath $dir -PathType Container)) { continue }
            foreach ($item in (Get-ChildItem -LiteralPath $dir -Directory | Sort-Object Name -Descending)) {
                if ($item.Name -notmatch $autoName -and $item.Name -notmatch '^manual-[a-z0-9_-]+$') { continue }
                if (-not (Test-Path -LiteralPath (Join-Path $item.FullName 'beetaskee-release.json') -PathType Leaf)) { continue }
                $release = Read-WebRelease $item.FullName $target.firebaseProjectId -LegacyBundleSha256 $target.legacyBundleSha256
                $identity = if ($release.commit) { $release.commit } else { "Legacy SHA-256 $($release.bundleSha256)" }
                [pscustomobject]@{ Type = (Split-Path -Leaf $dir); Name = $item.Name; Release = $identity }
            }
        }) | Format-Table -AutoSize
        exit 0
    }

    $lock = Enter-DeploymentLock $DeployRoot
    $checks = @(Get-IisHealthChecks $target)
    Get-Command curl.exe -ErrorAction Stop | Out-Null
    # Even a partially copied site must retain a valid Beetaskee identity before rollback.
    Read-WebRelease $ProductionPath $target.firebaseProjectId -IdentityOnly -LegacyBundleSha256 $target.legacyBundleSha256 | Out-Null
    if ($ReleaseName) {
        if ($ReleaseName -notmatch $autoName) { throw 'Use a release name from -List.' }
        $source = Join-Path $releaseDir $ReleaseName
    }
    elseif ($BackupName) {
        if ($BackupName -notmatch $autoName -and $BackupName -notmatch '^manual-[a-z0-9_-]+$') {
            throw 'Use a backup name from -List.'
        }
        $source = Join-Path $backupDir $BackupName
    }
    else {
        $latest = Get-ChildItem -LiteralPath $backupDir -Directory | Where-Object { $_.Name -match $autoName } |
            Sort-Object Name -Descending | Select-Object -First 1
        if (-not $latest) { throw "No verified automatic backup found in $backupDir." }
        $source = $latest.FullName
    }
    $release = Read-WebRelease $source $target.firebaseProjectId -LegacyBundleSha256 $target.legacyBundleSha256
    if (-not (Test-Path -LiteralPath (Join-Path $source 'beetaskee-release.json') -PathType Leaf)) {
        throw 'Use a verified CI backup with a release marker for rollback.'
    }
    Assert-IisConfiguration $source
    $identity = if ($release.commit) { $release.commit } else { "Legacy SHA-256 $($release.bundleSha256)" }
    Write-Host "Restore $identity from $source to $ProductionPath."
    Write-Host "App pools: $($AppPools -join ', ')"
    if (-not $Force -and (Read-Host 'Type YES to continue') -cne 'YES') {
        Write-Host 'Rollback cancelled.'
        exit 1
    }

    $logDir = Join-Path $DeployRoot 'logs'
    Assert-NoReparsePoint $logDir
    New-Item -ItemType Directory -Path $logDir -Force | Out-Null
    $log = Join-Path $logDir "rollback-$(Get-Date -Format 'yyyyMMdd-HHmmss-fff').log"
    Assert-NoReparsePoint $log
    Start-Transcript -LiteralPath $log | Out-Null
    $transcribing = $true
    try {
        Set-AppPoolsState $AppPools Stopped $StopTimeoutSec
        Invoke-IisCopy $source $ProductionPath (Get-ProtectedArguments $target $source -IncludeConfig:$IncludeConfig)
        Set-AppPoolsState $AppPools Started 60
        Test-IisHealth $checks $release $HealthTimeoutSec
    }
    catch {
        try { Set-AppPoolsState $AppPools Started 60 } catch { Write-Host "Could not start app pools: $($_.Exception.Message)" }
        throw
    }
    Write-Host "RESULT: SUCCESS (restored $source)"
}
catch {
    $exitCode = 1
    Write-Host "ERROR: $($_.Exception.Message)"
    Write-Host 'RESULT: FAILED'
}
finally {
    if ($transcribing) { Stop-Transcript | Out-Null }
    if ($lock) { $lock.Dispose() }
}
exit $exitCode
