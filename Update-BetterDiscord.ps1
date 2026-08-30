<#
.SYNOPSIS
    Keeps BetterDiscord installed and current after Discord updates.

.DESCRIPTION
    Two steps, each of which does nothing when there is nothing to do:

      1. Reinstalls BetterDiscord if a Discord update has left it behind.
         BetterDiscord normally carries itself into a new Discord build when
         Discord closes properly, so this only applies when it could not, such
         as after a crash or after Discord was ended from Task Manager.
      2. Updates the BetterDiscord loader to the latest release.

    Both steps run through the official BetterDiscord CLI.

.PARAMETER Channel
    Which Discord channel to maintain. Defaults to stable.

.PARAMETER Force
    Reinstall even while Discord is running. Reinstalling closes and reopens
    Discord, so by default the repair waits until Discord is closed.

.PARAMETER Console
    Write each log line to the console as well as the log file.

.EXAMPLE
    .\Update-BetterDiscord.ps1 -Console

.EXAMPLE
    .\Update-BetterDiscord.ps1 -Force -Console

.LINK
    https://github.com/yard9/betterdiscord-auto-update
#>
[CmdletBinding()]
param(
    [ValidateSet('stable', 'ptb', 'canary')]
    [string]$Channel = 'stable',

    [switch]$Force,

    [switch]$Console
)

$ErrorActionPreference = 'Stop'

# bdcli writes UTF-8. Without this its output is decoded as the OEM code page
# and the log fills with unreadable characters when the task runs unattended.
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch { }

$StateFolder = Join-Path $env:LOCALAPPDATA 'BetterDiscordAutoUpdate'
$LogFile     = Join-Path $StateFolder 'update.log'

# Folder and process names differ per Discord channel.
$ChannelNames = @{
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
    $command = Get-Command 'bdcli.exe' -ErrorAction SilentlyContinue
    if ($command) { return $command.Source }

    # winget publishes an alias in one of these two locations.
    $aliases = @(
        (Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Links\bdcli.exe'),
        (Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\bdcli.exe')
    )
    foreach ($alias in $aliases) {
        if (Test-Path -LiteralPath $alias) { return $alias }
    }

    $packages = Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Packages'
    if (Test-Path -LiteralPath $packages) {
        $found = Get-ChildItem -LiteralPath $packages -Recurse -Filter 'bdcli.exe' -ErrorAction SilentlyContinue |
                 Select-Object -First 1
        if ($found) { return $found.FullName }
    }

    return $null
}

# Discord keeps each build in its own app-<version> folder. The highest version
# is the one that will launch.
function Get-DiscordResources {
    $base = Join-Path $env:LOCALAPPDATA $ChannelNames[$Channel]
    if (-not (Test-Path -LiteralPath $base)) { return $null }

    $latest = Get-ChildItem -LiteralPath $base -Directory -Filter 'app-*' -ErrorAction SilentlyContinue |
              Sort-Object { try { [version]$_.Name.Substring(4) } catch { [version]'0.0.0' } } |
              Select-Object -Last 1
    if (-not $latest) { return $null }

    return (Join-Path $latest.FullName 'resources')
}

# BetterDiscord is in place when both its loader and Discord's renamed original
# are present.
function Test-Installed {
    param([string]$Resources)

    if (-not $Resources) { return $false }
    return (Test-Path -LiteralPath (Join-Path $Resources 'app\index.js')) -and
           (Test-Path -LiteralPath (Join-Path $Resources 'betterdiscord.app.asar'))
}

function Test-DiscordRunning {
    return [bool](Get-Process -Name $ChannelNames[$Channel] -ErrorAction SilentlyContinue)
}

function Invoke-BdCli {
    param([string]$Exe, [string[]]$Arguments, [string]$Label)

    $output = & $Exe @Arguments 2>&1
    $code = $LASTEXITCODE

    foreach ($line in @($output)) {
        $text = ($line | Out-String).TrimEnd()
        if ($text) { Write-Log ('  {0}' -f $text) }
    }

    if ($code -ne 0) {
        Write-Log ('{0} failed with exit code {1}.' -f $Label, $code) 'WARN'
        return $false
    }
    return $true
}

# ---------------------------------------------------------------------------

Limit-LogSize
Write-Log ('Starting maintenance run for the {0} channel.' -f $Channel)

$bdcli = Resolve-BdCli
if (-not $bdcli) {
    Write-Log 'bdcli was not found. Install it with: winget install --id betterdiscord.cli' 'ERROR'
    exit 1
}
Write-Log ('Using bdcli at {0}' -f $bdcli)

$resources = Get-DiscordResources
if (-not $resources) {
    Write-Log ('No Discord {0} installation was found, so there is nothing to maintain.' -f $Channel) 'WARN'
    exit 0
}

if (Test-Installed -Resources $resources) {
    Write-Log ('BetterDiscord is installed in {0}' -f $resources)
}
elseif ((Test-DiscordRunning) -and (-not $Force)) {
    Write-Log ('BetterDiscord is missing from {0}, but Discord is running.' -f $resources) 'WARN'
    Write-Log 'The repair will run at the next logon, or now if you rerun this script with -Force.' 'WARN'
}
else {
    Write-Log ('BetterDiscord is missing from {0}, reinstalling it.' -f $resources) 'WARN'
    Invoke-BdCli -Exe $bdcli -Arguments @('install', '--channel', $Channel) -Label 'bdcli install' | Out-Null
}

Invoke-BdCli -Exe $bdcli -Arguments @('update') -Label 'bdcli update' | Out-Null

Write-Log 'Maintenance run finished.'
exit 0
