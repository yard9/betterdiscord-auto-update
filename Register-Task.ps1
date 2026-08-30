<#
.SYNOPSIS
    Registers the scheduled task that runs Update-BetterDiscord.ps1.

.DESCRIPTION
    Creates a per-user task with two triggers:

      - a short delay after logon, which is the boot pass;
      - a repeating pass thereafter, which picks up a Discord or plugin update
        that lands part way through the day.

    The task runs as the current user with ordinary privileges. Nothing here
    needs administrator rights, because BetterDiscord, Discord and bdcli all
    live under the user profile.

.PARAMETER Channel
    Which Discord channel to maintain. Defaults to stable.

.PARAMETER LogonDelayMinutes
    How long after logon the boot pass runs. The default keeps it clear of the
    logon rush so it does not compete for disk and network while the desktop is
    still settling.

.PARAMETER RepeatHours
    Interval for the repeating pass. Set to 0 to register the logon trigger only.

.PARAMETER TaskName
    Name of the scheduled task.

.PARAMETER Unregister
    Remove the task instead of creating it.

.EXAMPLE
    .\Register-Task.ps1

.EXAMPLE
    .\Register-Task.ps1 -RepeatHours 12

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
    throw "Update-BetterDiscord.ps1 was not found next to this script at $ScriptPath"
}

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
    # Ten years stands in for "indefinitely"; the scheduler rejects
    # TimeSpan.MaxValue as out of range.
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
    -Description 'Repairs the BetterDiscord injection when Discord has updated, then updates BetterDiscord and its plugins.' `
    -Action $action `
    -Trigger $triggers `
    -Settings $settings `
    -Principal $principal | Out-Null

Write-Host "Registered the scheduled task '$TaskName'."
Write-Host "  Script:  $ScriptPath"
Write-Host "  Channel: $Channel"
Write-Host "  Log:     $env:LOCALAPPDATA\BetterDiscordAutoUpdate\update.log"
Write-Host ''
Write-Host "Run it now with: Start-ScheduledTask -TaskName `"$TaskName`""
