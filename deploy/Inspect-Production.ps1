<#
.SYNOPSIS
    Compare the IIS production folder with a Flutter Web publish without modifying production.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string] $PublishPath,
    [string] $DeployRoot = 'C:\Deployments\Beetaskee',
    [int] $SampleSize = 40
)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'Beetaskee.Iis.psm1') -DisableNameChecking

function Get-FileIndex([string] $Root) {
    Assert-NoReparsePoint $Root
    Assert-NoLinkedChildren $Root
    $prefix = (Get-LocalPath $Root) + '\'
    $files = @{}
    Get-ChildItem -LiteralPath $Root -Recurse -File -Force | ForEach-Object {
        $files[$_.FullName.Substring($prefix.Length)] = $_
    }
    return $files
}

function Show-Sample([string] $Label, $Paths, $Files) {
    Write-Host "$Label ($($Paths.Count) files)"
    $Paths | Sort-Object | Select-Object -First $SampleSize | ForEach-Object {
        [pscustomobject]@{ Path = $_; Bytes = $Files[$_].Length; LastWrite = $Files[$_].LastWriteTime }
    } | Format-Table -AutoSize | Out-String -Width 4096 | Write-Host
}

$target = Read-IisTarget $DeployRoot
$ProductionPath = $target.productionPath
$Sites = @($target.sites)
$AppPools = @($target.appPools)
$checks = @(Get-IisHealthChecks $target)
Write-Host "Runner: $(whoami) on $env:COMPUTERNAME"
Write-Host "IIS sites: $($Sites -join ', ')  |  app pools: $($AppPools -join ', ')"
Write-Host "Health URLs: $($checks.Url -join ', ')"
Write-Host "Production: $ProductionPath  |  Flutter Web publish: $PublishPath"

Read-WebRelease $PublishPath $target.firebaseProjectId | Out-Null
$prod = Get-FileIndex $ProductionPath
$pub = Get-FileIndex $PublishPath
$onlyProd = @($prod.Keys | Where-Object { -not $pub.ContainsKey($_) })
$onlyPublish = @($pub.Keys | Where-Object { -not $prod.ContainsKey($_) })
$common = @($pub.Keys | Where-Object { $prod.ContainsKey($_) })
$changed = @(foreach ($path in $common) {
    if ($prod[$path].Length -ne $pub[$path].Length -or
        (Get-FileHash -LiteralPath $prod[$path].FullName).Hash -ne
        (Get-FileHash -LiteralPath $pub[$path].FullName).Hash) { $path }
})

Write-Host "Production: $($prod.Count) files. Publish: $($pub.Count) files. Identical: $($common.Count - $changed.Count)."
Show-Sample 'Only in production (review protection)' $onlyProd $prod
Show-Sample 'Only in publish' $onlyPublish $pub
Show-Sample 'Different content' $changed $prod
Assert-IisConfiguration $ProductionPath
Assert-IisConfiguration $PublishPath
(Get-Acl -LiteralPath $ProductionPath).Access |
    Select-Object IdentityReference, FileSystemRights, AccessControlType, IsInherited |
    Format-Table -AutoSize
Write-Host 'INSPECTION COMPLETED (read-only)'
