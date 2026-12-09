$ErrorActionPreference = 'Stop'

function Get-LocalPath([string] $Path) {
    $expanded = [Environment]::ExpandEnvironmentVariables($Path)
    if ($expanded -notmatch '^[A-Za-z]:\\') { throw "Expected a local absolute path: $Path" }
    return [IO.Path]::GetFullPath($expanded).TrimEnd('\')
}

function Test-PathOverlap([string] $First, [string] $Second) {
    return $First -ieq $Second -or
        $First.StartsWith("$Second\", [StringComparison]::OrdinalIgnoreCase) -or
        $Second.StartsWith("$First\", [StringComparison]::OrdinalIgnoreCase)
}

function Assert-NoReparsePoint([string] $Path) {
    for ($current = $Path; $current; $current = Split-Path -Parent $current) {
        if ((Test-Path -LiteralPath $current) -and
            ((Get-Item -LiteralPath $current -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw "Deployment paths cannot traverse a junction or symbolic link: $current"
        }
    }
}

function Assert-NoLinkedChildren([string] $Path) {
    $pending = [Collections.Generic.Stack[string]]::new()
    $pending.Push($Path)
    while ($pending.Count) {
        $directory = $pending.Pop()
        foreach ($item in (Get-ChildItem -LiteralPath $directory -Force)) {
            if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) {
                throw "Junction or symbolic link in deployment tree: $($item.FullName)"
            }
            if ($item.PSIsContainer) { $pending.Push($item.FullName) }
        }
    }
}

function Read-IisTarget([string] $DeployRoot) {
    $path = Join-Path $DeployRoot 'iis-target.json'
    Assert-NoReparsePoint $path
    $target = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
    if ([string]$target.firebaseProjectId -notmatch '^[a-z][a-z0-9-]+$') {
        throw "Set firebaseProjectId in $path."
    }
    if ($target.legacyBundleSha256 -and $target.legacyBundleSha256 -notmatch '^[0-9a-f]{64}$') {
        throw "Set legacyBundleSha256 in $path to the preexisting Beetaskee main.dart.js SHA-256."
    }
    $target.productionPath = Get-LocalPath $target.productionPath
    if ($target.productionPath -match '^[A-Za-z]:$' -or
        (Test-PathOverlap $target.productionPath (Get-LocalPath $DeployRoot))) {
        throw "Production must be a dedicated folder outside $DeployRoot."
    }
    Assert-NoReparsePoint $target.productionPath
    Assert-NoReparsePoint (Get-LocalPath $DeployRoot)

    foreach ($key in @('sites', 'appPools', 'healthHosts')) {
        if (-not $target.$key -or @($target.$key | Where-Object { [string]::IsNullOrWhiteSpace($_) }).Count) {
            throw "Set $key in $path using the IIS inventory."
        }
    }
    foreach ($relative in (@($target.protectedDirs) + @($target.protectedFiles))) {
        if ($null -eq $relative) { continue }
        if ($relative -notmatch '^[^\\/:*?"<>|]+(\\[^\\/:*?"<>|]+)*$' -or
            @($relative -split '\\' | Where-Object { $_ -match '[. ]$' }).Count -or
            $relative -in @('index.html', 'flutter_bootstrap.js', 'main.dart.js', 'beetaskee-release.json')) {
            throw "Invalid protected path in $($path): $relative"
        }
    }
    return $target
}

function Assert-ConfiguredNames($Configured, $Actual, [string] $Label) {
    $expected = @($Configured | Sort-Object -Unique)
    $found = @($Actual | Sort-Object -Unique)
    if ($expected.Count -ne $found.Count -or @($expected | Where-Object { $_ -notin $found }).Count) {
        throw "$Label mismatch. Configured: $($expected -join ', '). IIS: $($found -join ', '). Run Test Beetaskee Runner."
    }
}

function Test-IisPathOverlap([string] $PhysicalPath, [string] $ProductionPath) {
    $expanded = [Environment]::ExpandEnvironmentVariables($PhysicalPath)
    return $expanded -match '^[A-Za-z]:\\' -and (Test-PathOverlap (Get-LocalPath $expanded) $ProductionPath)
}

function Get-IisHealthChecks($Target) {
    Import-Module WebAdministration
    $sites = @(Get-ChildItem IIS:\Sites)
    $matching = @($sites | Where-Object {
        $expanded = [Environment]::ExpandEnvironmentVariables([string]$_.physicalPath)
        $expanded -match '^[A-Za-z]:\\' -and (Get-LocalPath $expanded) -ieq $Target.productionPath
    })
    Assert-ConfiguredNames $Target.sites @($matching | ForEach-Object { $_.Name }) 'Sites'
    Assert-ConfiguredNames $Target.appPools @($matching | ForEach-Object { $_.applicationPool }) 'App pools'

    foreach ($site in $sites) {
        if ($site.Name -notin $Target.sites -and
            ($site.applicationPool -in $Target.appPools -or (Test-IisPathOverlap $site.physicalPath $Target.productionPath))) {
            throw "IIS site '$($site.Name)' shares a pool or overlaps the production directory."
        }
        foreach ($app in (Get-WebApplication -Site $site.Name)) {
            if ($app.applicationPool -in $Target.appPools -or (Test-IisPathOverlap $app.PhysicalPath $Target.productionPath)) {
                throw "IIS application '$($site.Name)$($app.path)' shares a pool or overlaps the production directory."
            }
        }
        foreach ($directory in (Get-WebVirtualDirectory -Site $site.Name)) {
            if ($directory.path -ne '/' -and (Test-IisPathOverlap $directory.PhysicalPath $Target.productionPath)) {
                throw "IIS virtual directory '$($site.Name)$($directory.path)' overlaps the production directory."
            }
        }
    }

    $bindings = @(foreach ($site in $matching) {
        foreach ($binding in $site.bindings.Collection) {
            if ($binding.protocol -in @('http', 'https') -and
                $binding.bindingInformation -match '^(.*):(\d+):([^:]*)$') {
                [pscustomobject]@{
                    Site = $site.Name; Scheme = $binding.protocol
                    Address = $Matches[1]; Port = [int]$Matches[2]; Host = $Matches[3]
                }
            }
        }
    })
    $checks = @(foreach ($value in $Target.healthHosts) {
        $url = [uri]$value
        if (-not $url.IsAbsoluteUri -or $url.Scheme -notin @('http', 'https') -or
            $url.PathAndQuery -ne '/' -or $url.UserInfo -or $url.Fragment) {
            throw "Use an HTTP(S) site root as a health URL: $value"
        }
        $candidates = @($bindings | Where-Object {
            $_.Scheme -eq $url.Scheme -and $_.Port -eq $url.Port -and
                ($_.Host -eq $url.DnsSafeHost -or
                    ($_.Host.StartsWith('*.') -and $url.DnsSafeHost -like $_.Host) -or
                    (-not $_.Host -and $url.HostNameType -in @('IPv4', 'IPv6') -and
                        $_.Address -in @('*', '0.0.0.0', '[::]', $url.DnsSafeHost, "[$($url.DnsSafeHost)]")))
        })
        if ($candidates.Count -ne 1) { throw "Health URL must match exactly one IIS binding: $value" }
        $binding = $candidates[0]
        $address = $binding.Address
        if ($address -in @('*', '0.0.0.0', '[::]')) {
            $address = if ($binding.Host) { '127.0.0.1' } else { $url.DnsSafeHost }
        }
        [pscustomobject]@{ Url = $url; Site = $binding.Site; Host = $binding.Host; Address = $address }
    })
    Assert-ConfiguredNames $Target.sites @($checks | ForEach-Object { $_.Site }) 'Sites covered by health checks'
    foreach ($binding in ($bindings | Where-Object Host)) {
        if (-not ($checks | Where-Object { $_.Site -eq $binding.Site -and $_.Host -eq $binding.Host })) {
            throw "Add a health URL for '$($binding.Host)' on '$($binding.Site)'."
        }
    }
    return $checks
}

function Test-IisHealth($Checks, $ExpectedRelease, [int] $TimeoutSec) {
    $pending = @($Checks)
    $deadline = (Get-Date).AddSeconds($TimeoutSec)
    $requestId = [guid]::NewGuid().ToString('N')
    while ($pending.Count -and (Get-Date) -lt $deadline) {
        $pending = @(foreach ($check in $pending) {
            $url = $check.Url
            $root = $url.GetLeftPart([UriPartial]::Authority)
            $resolve = @()
            if ($url.HostNameType -eq 'Dns') {
                $address = $check.Address
                if ($address.Contains(':') -and -not $address.StartsWith('[')) { $address = "[$address]" }
                $resolve = @('--resolve', "$($url.DnsSafeHost):$($url.Port):$address")
            }
            $curlArgs = @('--silent', '--fail', '--noproxy', '*', '--max-time', '10') + $resolve
            $healthy = Test-ServedRelease $curlArgs $root $requestId $ExpectedRelease
            if ($healthy) {
                foreach ($file in @('index.html', 'flutter_bootstrap.js', 'main.dart.js')) {
                    $status = & curl.exe @curlArgs --head --output NUL --write-out '%{http_code}' "$root/$file"
                    if ($LASTEXITCODE -ne 0 -or $status -ne '200') { $healthy = $false; break }
                }
            }
            if ($healthy) { Write-Host "$root -> HTTP 200, expected release HEALTHY" }
            else { Write-Host "$root -> site or release check failed"; $check }
        })
        if ($pending.Count) { Start-Sleep -Seconds 3 }
    }
    if ($pending.Count) { throw "Health check failed for $($pending.Url -join ', ')." }
}

function Test-ServedRelease([string[]] $CurlArgs, [string] $Root, [string] $RequestId, $ExpectedRelease) {
    if ($ExpectedRelease.bundleSha256) {
        $temporaryBundle = [IO.Path]::GetTempFileName()
        try {
            # Request uncompressed bytes for the on-disk SHA-256 comparison.
            $status = & curl.exe @CurlArgs --header 'Accept-Encoding: identity' --output $temporaryBundle --write-out '%{http_code}' "$Root/main.dart.js?check=$RequestId"
            return $LASTEXITCODE -eq 0 -and $status -eq '200' -and
                (Get-FileHash -LiteralPath $temporaryBundle).Hash -eq $ExpectedRelease.bundleSha256
        }
        finally { Remove-Item -LiteralPath $temporaryBundle -Force }
    }

    $response = & curl.exe @CurlArgs --write-out '\n%{http_code}' "$Root/beetaskee-release.json?check=$RequestId"
    if ($LASTEXITCODE -ne 0 -or $response[-1] -ne '200') { return $false }
    try {
        $json = ($response | Select-Object -SkipLast 1) -join "`n"
        $served = $json.TrimStart([char]0xFEFF) | ConvertFrom-Json
        return $served.application -ceq 'beetaskee' -and
            $served.firebaseProjectId -ceq $ExpectedRelease.firebaseProjectId -and
            $served.commit -ceq $ExpectedRelease.commit
    }
    catch {
        Write-Host "$Root returned an invalid release marker."
        return $false
    }
}

function Read-WebRelease(
    [string] $Path,
    [string] $ProjectId,
    [switch] $IdentityOnly,
    [string] $LegacyBundleSha256
) {
    Assert-NoReparsePoint $Path
    $marker = Join-Path $Path 'beetaskee-release.json'
    Assert-NoReparsePoint $marker
    $hasMarker = Test-Path -LiteralPath $marker
    $required = @()
    if ($hasMarker -or -not $LegacyBundleSha256) { $required += 'beetaskee-release.json' }
    if (-not $IdentityOnly -or -not $hasMarker) { $required += @('index.html', 'flutter_bootstrap.js', 'main.dart.js') }
    foreach ($file in $required) {
        $fullPath = Join-Path $Path $file
        Assert-NoReparsePoint $fullPath
        if (-not (Test-Path -LiteralPath $fullPath -PathType Leaf) -or
            (Get-Item -LiteralPath $fullPath).Length -eq 0) {
            throw "Required Flutter Web file missing or empty: $fullPath"
        }
    }
    if ($hasMarker) {
        $release = Get-Content -LiteralPath $marker -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($release.application -cne 'beetaskee' -or $release.firebaseProjectId -cne $ProjectId) {
            throw "Wrong application or Firebase project in $marker."
        }
        if ($release.commit -match '^[0-9a-f]{40}$' -and -not $release.bundleSha256) { return $release }
        if (-not $LegacyBundleSha256 -or $release.bundleSha256 -ne $LegacyBundleSha256 -or $release.commit) {
            throw "Wrong commit or legacy bundle SHA-256 in $marker."
        }
    }
    if (-not $IdentityOnly -or -not $hasMarker) {
        $bundle = Join-Path $Path 'main.dart.js'
        if ((Get-FileHash -LiteralPath $bundle).Hash -ne $LegacyBundleSha256) {
            throw "The legacy bundle at $bundle differs from the verified legacyBundleSha256."
        }
    }
    return [pscustomobject]@{ application = 'beetaskee'; firebaseProjectId = $ProjectId; bundleSha256 = $LegacyBundleSha256 }
}

function Assert-IisConfiguration([string] $Root) {
    $path = Join-Path $Root 'web.config'
    Assert-NoReparsePoint $path
    if (Test-Path -LiteralPath $path) {
        [xml]$config = Get-Content -LiteralPath $path -Raw -Encoding UTF8
        if ($config.DocumentElement.Name -ne 'configuration' -or $config.SelectSingleNode('//aspNetCore')) {
            throw "Expected IIS static-site configuration in $path."
        }
    }
    Write-Host "Config check OK: $Root"
}

function Get-ProtectedArguments($Target, [string] $Source, [switch] $IncludeConfig) {
    $dirs = @('logs') + @($Target.protectedDirs | Where-Object { $_ })
    $files = @('web.config') + @($Target.protectedFiles | Where-Object { $_ })
    $result = @('/XD') + @($dirs | ForEach-Object { Join-Path $Source $_ })
    if (-not $IncludeConfig) { $result += @('/XF') + @($files | ForEach-Object { Join-Path $Source $_ }) }
    return $result
}

function Invoke-IisCopy([string] $Source, [string] $Destination, [string[]] $ExtraArgs = @()) {
    Assert-NoReparsePoint $Source
    Assert-NoReparsePoint $Destination
    if (Test-PathOverlap (Get-LocalPath $Source) (Get-LocalPath $Destination)) {
        throw "Source and destination overlap: $Source and $Destination"
    }
    Assert-NoLinkedChildren $Source
    if (Test-Path -LiteralPath $Destination) { Assert-NoLinkedChildren $Destination }
    $copyArgs = @($Source, $Destination, '/E', '/COPY:DAT', '/DCOPY:T', '/R:3', '/W:5', '/MT:16',
        '/NP', '/NFL', '/NDL', '/NJH', '/XJ', '/IS', '/IT') + $ExtraArgs
    & robocopy.exe @copyArgs | ForEach-Object { if ($_.Trim()) { Write-Host "    | $_" } }
    if ($LASTEXITCODE -ge 8) { throw "Robocopy failed ($LASTEXITCODE): $Source -> $Destination" }
}

function Enter-DeploymentLock([string] $DeployRoot) {
    Assert-NoReparsePoint $DeployRoot
    New-Item -ItemType Directory -Path $DeployRoot -Force | Out-Null
    $path = Join-Path $DeployRoot 'deployment.lock'
    Assert-NoReparsePoint $path
    return [IO.File]::Open($path, 'OpenOrCreate', 'ReadWrite', 'None')
}

function Set-AppPoolsState($AppPools, [ValidateSet('Started', 'Stopped')][string] $State, [int] $TimeoutSec) {
    foreach ($pool in $AppPools) {
        if ((Get-WebAppPoolState -Name $pool).Value -eq $State) { continue }
        if ($State -eq 'Started') { Start-WebAppPool -Name $pool }
        else { Stop-WebAppPool -Name $pool }
    }
    $deadline = (Get-Date).AddSeconds($TimeoutSec)
    do {
        if (-not ($AppPools | Where-Object { (Get-WebAppPoolState -Name $_).Value -ne $State })) {
            Write-Host "App pools $($State): $($AppPools -join ', ')"
            return
        }
        Start-Sleep -Seconds 2
    } while ((Get-Date) -lt $deadline)
    throw "App pools did not reach $State within $($TimeoutSec)s."
}

function Invoke-FlutterCommand([string] $FailureMessage, [string[]] $FlutterArguments) {
    $flutter = Get-Command -Name flutter.bat -CommandType Application -TotalCount 1 -ErrorAction Stop
    # Windows PowerShell can turn native stderr messages into terminating errors.
    $ErrorActionPreference = 'Continue'
    & $flutter.Source @FlutterArguments 2>&1 | ForEach-Object { Write-Host $_ }
    if ($LASTEXITCODE -ne 0) { throw "$FailureMessage ($LASTEXITCODE)." }
}

function Invoke-FlutterWebBuild {
    if ([string]::IsNullOrWhiteSpace($env:BEETASKEE_FIREBASE_WEB_CONFIG)) {
        throw 'Set the repository variable BEETASKEE_FIREBASE_WEB_CONFIG to the Firebase Web SDK configuration JSON.'
    }
    $config = $env:BEETASKEE_FIREBASE_WEB_CONFIG | ConvertFrom-Json
    foreach ($key in @('apiKey', 'appId', 'messagingSenderId', 'projectId', 'authDomain', 'storageBucket')) {
        if ($config.$key -isnot [string] -or [string]::IsNullOrWhiteSpace($config.$key)) {
            throw "BEETASKEE_FIREBASE_WEB_CONFIG is missing the string field '$key'."
        }
    }
    if ($config.appId -notmatch '^1:\d+:web:[0-9a-f]+$' -or
        $config.projectId -notmatch '^[a-z][a-z0-9-]+$' -or $env:GITHUB_SHA -notmatch '^[0-9a-f]{40}$') {
        throw 'Expected a Firebase Web app ID, a valid Firebase project ID and a GitHub commit SHA.'
    }
    $definesPath = Join-Path $env:RUNNER_TEMP ('beetaskee-firebase-' + [guid]::NewGuid().ToString('N') + '.json')
    try {
        [IO.File]::WriteAllText($definesPath, $env:BEETASKEE_FIREBASE_WEB_CONFIG)
        Invoke-FlutterCommand 'Flutter dependency restore failed' @('pub', 'get', '--enforce-lockfile')
        Invoke-FlutterCommand 'Flutter Web build failed' @(
            'build', 'web', '--release', '--no-pub', '--no-web-resources-cdn', "--dart-define-from-file=$definesPath"
        )
        $publish = Join-Path $env:GITHUB_WORKSPACE 'build\web'
        Copy-Item -LiteralPath (Join-Path $env:GITHUB_WORKSPACE 'web\web.config') -Destination $publish -Force
        $release = @{ application = 'beetaskee'; firebaseProjectId = $config.projectId; commit = $env:GITHUB_SHA }
        [IO.File]::WriteAllText((Join-Path $publish 'beetaskee-release.json'), ($release | ConvertTo-Json))
        Read-WebRelease $publish $config.projectId | Out-Null
        Assert-IisConfiguration $publish
        Get-ChildItem -LiteralPath $publish
    }
    finally {
        if (Test-Path -LiteralPath $definesPath) { Remove-Item -LiteralPath $definesPath -Force }
    }
}

Export-ModuleMember -Function Read-IisTarget, Get-IisHealthChecks, Test-IisHealth, Read-WebRelease,
    Assert-IisConfiguration, Get-ProtectedArguments, Invoke-IisCopy, Enter-DeploymentLock, Set-AppPoolsState,
    Invoke-FlutterWebBuild, Get-LocalPath, Test-PathOverlap, Assert-NoReparsePoint, Assert-NoLinkedChildren
