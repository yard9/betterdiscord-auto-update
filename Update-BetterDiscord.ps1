<#
.SYNOPSIS
    Keeps BetterDiscord, its injection and its plugins up to date.

.DESCRIPTION
    Intended to run at logon and on a repeating schedule. It works in three
    layers, each of which is a no-op when there is nothing to do:

      1. Injection repair. BetterDiscord re-injects itself into a new Discord
         build when Discord quits cleanly, so this only steps in when that did
         not happen, for example after a crash or after Discord was ended from
         Task Manager.
      2. Loader update, using the official BetterDiscord CLI (bdcli).
      3. Plugin and theme updates. The CLI covers everything carried by the
         BetterDiscord store. Plugins hosted elsewhere are refreshed from their
         own @updateUrl using conditional HTTP requests, so an unchanged plugin
         costs one 304 response and no file transfer.

.PARAMETER Force
    Repair the injection even when Discord is running. Without this the repair
    is deferred while Discord is open, because repairing closes and reopens the
    client.

.PARAMETER Channel
    Which Discord channel to maintain. Defaults to stable.

.PARAMETER Console
    Echo each log line to the console as well as the log file.

.EXAMPLE
    .\Update-BetterDiscord.ps1 -Console

.EXAMPLE
    .\Update-BetterDiscord.ps1 -Force -Console

.LINK
    https://github.com/BetterDiscord/cli
#>
[CmdletBinding()]
param(
    [switch]$Force,

    [ValidateSet('stable', 'ptb', 'canary')]
    [string]$Channel = 'stable',

    [switch]$Console
)

$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

# bdcli writes UTF-8. Without this the console decodes its output as the OEM
# code page and the log fills with mojibake when the task runs unattended.
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch { }

$BdFolder      = Join-Path $env:APPDATA 'BetterDiscord'
$PluginFolder  = Join-Path $BdFolder 'plugins'
$StateFolder   = Join-Path $env:LOCALAPPDATA 'BetterDiscordAutoUpdate'
$StateFile     = Join-Path $StateFolder 'http-cache.json'
$LogFile       = Join-Path $StateFolder 'update.log'
$OverridesFile = Join-Path $PSScriptRoot 'overrides.json'

# Discord folder names per channel, as they appear under %LOCALAPPDATA%.
$ChannelFolders = @{
    'stable' = 'Discord'
    'ptb'    = 'DiscordPTB'
    'canary' = 'DiscordCanary'
}

# Discord process names per channel.
$ChannelProcesses = @{
    'stable' = 'Discord'
    'ptb'    = 'DiscordPTB'
    'canary' = 'DiscordCanary'
}

if (-not (Test-Path -LiteralPath $StateFolder)) {
    New-Item -ItemType Directory -Path $StateFolder -Force | Out-Null
}

function Write-Log {
    param([string]$Message, [string]$Level = 'INFO')
    $line = '{0} [{1}] {2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Level, $Message
    try { Add-Content -LiteralPath $LogFile -Value $line -Encoding UTF8 } catch { }
    if ($Console) { Write-Host $line }
}

function Limit-LogSize {
    if (-not (Test-Path -LiteralPath $LogFile)) { return }
    if ((Get-Item -LiteralPath $LogFile).Length -le 512KB) { return }
    $tail = Get-Content -LiteralPath $LogFile -Tail 300
    Set-Content -LiteralPath $LogFile -Value $tail -Encoding UTF8
}

function Resolve-BdCli {
    $cmd = Get-Command 'bdcli.exe' -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }

    $fixed = @(
        (Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Links\bdcli.exe'),
        (Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\bdcli.exe')
    )
    foreach ($path in $fixed) {
        if (Test-Path -LiteralPath $path) { return $path }
    }

    $packages = Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Packages'
    if (Test-Path -LiteralPath $packages) {
        $found = Get-ChildItem -LiteralPath $packages -Recurse -Filter 'bdcli.exe' -ErrorAction SilentlyContinue |
                 Select-Object -First 1
        if ($found) { return $found.FullName }
    }
    return $null
}

function Get-DiscordResources {
    $base = Join-Path $env:LOCALAPPDATA $ChannelFolders[$Channel]
    if (-not (Test-Path -LiteralPath $base)) { return $null }

    $latest = Get-ChildItem -LiteralPath $base -Directory -Filter 'app-*' -ErrorAction SilentlyContinue |
              Sort-Object { try { [version]$_.Name.Substring(4) } catch { [version]'0.0.0' } } |
              Select-Object -Last 1
    if (-not $latest) { return $null }
    return (Join-Path $latest.FullName 'resources')
}

function Test-Injection {
    param([string]$Resources)
    if (-not $Resources) { return $false }
    return (Test-Path -LiteralPath (Join-Path $Resources 'app\index.js')) -and
           (Test-Path -LiteralPath (Join-Path $Resources 'betterdiscord.app.asar'))
}

function Test-DiscordRunning {
    return [bool](Get-Process -Name $ChannelProcesses[$Channel] -ErrorAction SilentlyContinue)
}

function Invoke-BdCli {
    param([string]$Exe, [string[]]$Arguments, [string]$Label)
    $output = & $Exe @Arguments 2>&1
    $code = $LASTEXITCODE
    foreach ($line in @($output)) {
        $text = ($line | Out-String).TrimEnd()
        if ($text) { Write-Log ("  {0}" -f $text) }
    }
    if ($code -ne 0) {
        Write-Log ("{0} failed with exit code {1}." -f $Label, $code) 'WARN'
        return $false
    }
    return $true
}

# Optional. Plugins that are neither carried by the BetterDiscord store nor
# declare an @updateUrl of their own can be listed in overrides.json beside this
# script. See overrides.example.json for the format. Keys beginning with an
# underscore are ignored, so the example file can carry comments.
function Read-UpdateUrlOverrides {
    if (-not (Test-Path -LiteralPath $OverridesFile)) { return @{} }
    try {
        $raw = Get-Content -LiteralPath $OverridesFile -Raw
        if (-not $raw) { return @{} }

        $table = @{}
        foreach ($property in (ConvertFrom-Json $raw).PSObject.Properties) {
            if ($property.Name.StartsWith('_')) { continue }
            $table[$property.Name] = [string]$property.Value
        }
        return $table
    }
    catch {
        Write-Log ("overrides.json could not be read and has been ignored. {0}" -f $_.Exception.Message) 'WARN'
        return @{}
    }
}

function Read-HttpCache {
    if (-not (Test-Path -LiteralPath $StateFile)) { return @{} }
    try {
        $raw = Get-Content -LiteralPath $StateFile -Raw
        if (-not $raw) { return @{} }
        $obj = ConvertFrom-Json $raw
        $table = @{}
        foreach ($property in $obj.PSObject.Properties) {
            $table[$property.Name] = @{
                etag         = $property.Value.etag
                lastModified = $property.Value.lastModified
            }
        }
        return $table
    }
    catch {
        Write-Log 'HTTP cache was unreadable and has been reset.' 'WARN'
        return @{}
    }
}

function Write-HttpCache {
    param([hashtable]$Cache)
    try {
        ($Cache | ConvertTo-Json -Depth 4) | Set-Content -LiteralPath $StateFile -Encoding UTF8
    }
    catch {
        Write-Log ("Could not save the HTTP cache: {0}" -f $_.Exception.Message) 'WARN'
    }
}

function Get-AddonMeta {
    param([string]$Text)
    $meta = @{}
    $head = $Text.Substring(0, [Math]::Min(4000, $Text.Length))
    foreach ($key in @('name', 'version', 'updateUrl')) {
        $pattern = '(?im)^\s*\*?\s*@' + $key + '\s+(.+?)\s*$'
        $match = [regex]::Match($head, $pattern)
        if ($match.Success) { $meta[$key] = $match.Groups[1].Value.Trim() }
    }
    return $meta
}

# Splits a version string into numeric parts, or returns $null when it is not
# purely numeric and therefore cannot be ordered.
function ConvertTo-VersionParts {
    param([string]$Version)
    if (-not $Version) { return $null }

    $clean = ($Version -replace '^[vV]', '') -replace '[^0-9.].*$', ''
    $clean = $clean.Trim('.')
    if (-not $clean) { return $null }

    $parts = @()
    foreach ($piece in $clean.Split('.')) {
        $number = 0
        if (-not [int]::TryParse($piece, [ref]$number)) { return $null }
        $parts += $number
    }
    return ,$parts
}

# An @updateUrl occasionally serves something other than the plugin, such as a
# bootstrap stub carrying a much lower version number. Requiring the remote
# version to be strictly higher stops a stray response downgrading a plugin.
function Test-IsNewerVersion {
    param([string]$Remote, [string]$Local)

    $remoteParts = ConvertTo-VersionParts $Remote
    $localParts  = ConvertTo-VersionParts $Local

    # One of them is not numeric, so fall back to treating any change as an update.
    if (-not $remoteParts -or -not $localParts) { return ($Remote -ne $Local) }

    $count = [Math]::Max($remoteParts.Count, $localParts.Count)
    for ($i = 0; $i -lt $count; $i++) {
        $r = if ($i -lt $remoteParts.Count) { $remoteParts[$i] } else { 0 }
        $l = if ($i -lt $localParts.Count)  { $localParts[$i] }  else { 0 }
        if ($r -gt $l) { return $true }
        if ($r -lt $l) { return $false }
    }
    return $false
}

# Returns a hashtable describing the response. NotModified is true when the
# server answered 304, in which case no body was transferred.
function Get-IfChanged {
    param([string]$Url, [hashtable]$CacheEntry)

    $headers = @{ 'User-Agent' = 'BetterDiscord-AutoUpdate' }
    if ($CacheEntry) {
        if ($CacheEntry.etag)         { $headers['If-None-Match']     = $CacheEntry.etag }
        if ($CacheEntry.lastModified) { $headers['If-Modified-Since'] = $CacheEntry.lastModified }
    }

    try {
        $response = Invoke-WebRequest -Uri $Url -Headers $headers -UseBasicParsing -TimeoutSec 30 -ErrorAction Stop
    }
    catch {
        $status = $null
        if ($_.Exception.PSObject.Properties['Response'] -and $_.Exception.Response) {
            try { $status = [int]$_.Exception.Response.StatusCode } catch { }
        }
        if ($status -eq 304) { return @{ NotModified = $true } }
        throw
    }

    if ([int]$response.StatusCode -eq 304) { return @{ NotModified = $true } }

    $content = $response.Content
    if ($content -is [byte[]]) { $content = [Text.Encoding]::UTF8.GetString($content) }

    return @{
        NotModified  = $false
        Content      = $content
        ETag         = $response.Headers['ETag']
        LastModified = $response.Headers['Last-Modified']
    }
}

function Update-AddonsFromUpdateUrl {
    if (-not (Test-Path -LiteralPath $PluginFolder)) {
        Write-Log 'No plugin folder found, skipping the direct update pass.'
        return
    }

    $overrides = Read-UpdateUrlOverrides
    if ($overrides.Count) {
        Write-Log ("Loaded {0} update URL override(s) from overrides.json." -f $overrides.Count)
    }

    $cache = Read-HttpCache
    $checked = 0
    $updated = 0

    foreach ($file in Get-ChildItem -LiteralPath $PluginFolder -Filter '*.plugin.js' -File) {
        try {
            $local = Get-Content -LiteralPath $file.FullName -Raw
            $meta = Get-AddonMeta $local

            # An override wins over the plugin's own header, so a plugin whose
            # declared @updateUrl has gone stale can be repointed locally.
            $url = $null
            if ($overrides.ContainsKey($file.Name)) { $url = $overrides[$file.Name] }
            if (-not $url) { $url = $meta['updateUrl'] }
            if (-not $url) { continue }

            $checked++
            $result = Get-IfChanged -Url $url -CacheEntry $cache[$url]
            if ($result.NotModified) { continue }

            $cache[$url] = @{ etag = $result.ETag; lastModified = $result.LastModified }

            $remoteMeta = Get-AddonMeta $result.Content
            $localVersion = $meta['version']
            $remoteVersion = $remoteMeta['version']

            if (-not $remoteVersion) {
                Write-Log ("{0}: the download carried no @version header, leaving it alone." -f $file.Name) 'WARN'
                continue
            }
            if ($remoteVersion -eq $localVersion) { continue }
            if (-not (Test-IsNewerVersion -Remote $remoteVersion -Local $localVersion)) {
                Write-Log ("{0}: the source offered v{1} against local v{2}, which is not newer. Skipped." -f $file.Name, $remoteVersion, $localVersion) 'WARN'
                continue
            }

            $encoding = New-Object System.Text.UTF8Encoding($false)
            [System.IO.File]::WriteAllText($file.FullName, $result.Content, $encoding)

            $updated++
            Write-Log ("{0}: updated {1} to {2}." -f $file.Name, $localVersion, $remoteVersion)
        }
        catch {
            Write-Log ("{0}: update check failed. {1}" -f $file.Name, $_.Exception.Message) 'WARN'
        }
    }

    Write-HttpCache $cache
    Write-Log ("Direct update pass: {0} plugin(s) checked, {1} updated." -f $checked, $updated)
}

# ---------------------------------------------------------------------------

Limit-LogSize
Write-Log ("--- BetterDiscord maintenance run starting ({0}) ---" -f $Channel)

$bdcli = Resolve-BdCli
if (-not $bdcli) {
    Write-Log 'bdcli was not found. Install it with: winget install --id betterdiscord.cli' 'ERROR'
    exit 1
}
Write-Log ("Using bdcli at {0}" -f $bdcli)

# Layer 1: repair the injection only when it is actually missing.
$resources = Get-DiscordResources
if (-not $resources) {
    Write-Log ("No Discord {0} installation was found, skipping the injection check." -f $Channel) 'WARN'
}
elseif (Test-Injection -Resources $resources) {
    Write-Log ("Injection is present in {0}" -f $resources)
}
else {
    Write-Log ("Injection is missing from {0}" -f $resources) 'WARN'
    if ((Test-DiscordRunning) -and (-not $Force)) {
        Write-Log 'Discord is running, so the repair is deferred. It will run at the next logon, or run this script with -Force now.' 'WARN'
    }
    else {
        Write-Log 'Reinjecting BetterDiscord into Discord.'
        Invoke-BdCli -Exe $bdcli -Arguments @('install', '--channel', $Channel) -Label 'bdcli install' | Out-Null
    }
}

# Layer 2: update the BetterDiscord loader itself.
Invoke-BdCli -Exe $bdcli -Arguments @('update') -Label 'bdcli update' | Out-Null

# Layer 3: store addons via the CLI, then everything with its own update URL.
Invoke-BdCli -Exe $bdcli -Arguments @('plugins', 'update', '--all') -Label 'bdcli plugins update' | Out-Null
Invoke-BdCli -Exe $bdcli -Arguments @('themes', 'update', '--all') -Label 'bdcli themes update' | Out-Null

Update-AddonsFromUpdateUrl

Write-Log '--- BetterDiscord maintenance run finished ---'
exit 0
