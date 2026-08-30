<#
.SYNOPSIS
    Registers the scheduled task that runs Update-BetterDiscord.ps1.

.DESCRIPTION
    Creates a task under your own account with two triggers: one shortly after
    you sign in, and one that repeats through the day. Administrator rights are
    not required, because Discord, BetterDiscord and bdcli all live inside your
    user profile.

.PARAMETER Channel
    Which Discord channel to maintain. Defaults to stable.

.PARAMETER LogonDelayMinutes
    How long to wait after sign-in before the first run, leaving the desktop
    free to finish starting up.

.PARAMETER RepeatHours
    How often to repeat afterwards. Set to 0 for a sign-in trigger only.

.PARAMETER TaskName
    Name of the scheduled task.

.PARAMETER Unregister
    Remove the task instead of creating it.

.EXAMPLE
    .\Register-Task.ps1

.EXAMPLE
    .\Register-Task.ps1 -Channel ptb -RepeatHours 12

.EXAMPLE
    .\Register-Task.ps1 -Unregister
#>
[CmdletBinding()]
param(
    [ValidateSet('stable', 'ptb', 'canary')]
    [string]$Channel = 'stable',

    [ValidateRange(0, 60)]
    [int]$LogonDelayMinutes = 2,

    [ValidateRange(0, 24)]
    [int]$RepeatHours = 6,

    [string]$TaskName = 'BetterDiscord Auto Update',

    [switch]$Unregister
)

$ErrorActionPreference = 'Stop'

$ScriptPath = Join-Path $PSScriptRoot 'Update-BetterDiscord.ps1'

if ($Unregister) {
    if (Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue) {
        Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false
        Write-Host "Removed the scheduled task '$TaskName'."
    }
    else {
        Write-Host "No scheduled task named '$TaskName' was found."
    }
    return
}

if (-not (Test-Path -LiteralPath $ScriptPath)) {
    throw "Update-BetterDiscord.ps1 was not found beside this script at $ScriptPath"
}

# Windows PowerShell 5.1 ships with Windows, so the task does not depend on
# PowerShell 7 being installed.
$powershell = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'

$action = New-ScheduledTaskAction -Execute $powershell -Argument (
    '-NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File "{0}" -Channel {1}' -f $ScriptPath, $Channel
)

$user = "$env:USERDOMAIN\$env:USERNAME"
$triggers = @()

$logonTrigger = New-ScheduledTaskTrigger -AtLogOn -User $user
if ($LogonDelayMinutes -gt 0) {
    $logonTrigger.Delay = 'PT{0}M' -f $LogonDelayMinutes
}
$triggers += $logonTrigger

if ($RepeatHours -gt 0) {
    # Ten years stands in for an unlimited duration, which the scheduler will
    # not accept as a value.
    $triggers += New-ScheduledTaskTrigger -Once -At (Get-Date).Date.AddHours(9) `
        -RepetitionInterval (New-TimeSpan -Hours $RepeatHours) `
        -RepetitionDuration (New-TimeSpan -Days 3650)
}

$settings = New-ScheduledTaskSettingsSet `
    -AllowStartIfOnBatteries `
    -DontStopIfGoingOnBatteries `
    -StartWhenAvailable `
    -Hidden `
    -ExecutionTimeLimit (New-TimeSpan -Minutes 15) `
    -RestartCount 2 `
    -RestartInterval (New-TimeSpan -Minutes 5) `
    -MultipleInstances IgnoreNew

$principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited

if (Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue) {
    Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false
}

Register-ScheduledTask `
    -TaskName $TaskName `
    -Description 'Reinstalls BetterDiscord if a Discord update has left it behind, and keeps it on the latest release.' `
    -Action $action `
    -Trigger $triggers `
    -Settings $settings `
    -Principal $principal | Out-Null

Write-Host "Registered the scheduled task '$TaskName'."
Write-Host "  Script:  $ScriptPath"
Write-Host "  Channel: $Channel"
Write-Host "  Log:     $env:LOCALAPPDATA\BetterDiscordAutoUpdate\update.log"
Write-Host ''
Write-Host "To run it straight away: Start-ScheduledTask -TaskName `"$TaskName`""
