# BetterDiscord Auto Update

Reinstalls BetterDiscord automatically when a Discord update leaves it behind,
and keeps it on the latest version. Set it up once and stop thinking about it.

## The problem this solves

BetterDiscord works by adding a small file inside Discord's own program folder.
Discord loads that file when it starts, which is how your themes and plugins
appear.

When Discord updates itself, it installs the new version into a fresh folder
and the old one stops being used. BetterDiscord knows about this and copies
itself across as Discord shuts down, so most of the time an update passes
without you noticing.

The catch is that the copy only happens if Discord closes properly. If Discord
crashes, or you end it from Task Manager, or your PC restarts while it is still
open, that step never runs. The next time you open Discord, BetterDiscord has
vanished and you have to install it again by hand.

This tool watches for exactly that situation and puts BetterDiscord back before
you notice it has gone.

## What it does

Every time it runs, it performs two checks and takes action only if something
is actually wrong:

1. **Is BetterDiscord still installed in the version of Discord that will
   launch?** If not, it reinstalls it. If Discord happens to be open at the
   time, it waits, because reinstalling has to close and reopen Discord.
2. **Is BetterDiscord on the latest version?** If not, it updates it.

If both answers are yes, it writes a line to its log and stops. A normal run
takes well under a second.

It does not touch your plugins, your themes or your settings.

## Before you start

You will need:

- Windows 10 or Windows 11.
- Discord installed the normal way, from discord.com. The version from the
  Microsoft Store will not work, because BetterDiscord cannot modify it.
- BetterDiscord already installed and working.

You do not need administrator rights, and you do not need to install
PowerShell. Windows already includes the version this uses.

## Installing

### Step 1: install the BetterDiscord command line tool

This tool relies on `bdcli`, the official BetterDiscord command line tool. The
quickest way to get it is `winget`, the app installer built into Windows.

Open **Terminal** or **PowerShell** from the Start menu and run:

```powershell
winget install --id betterdiscord.cli
```

Close the window and open a new one afterwards, so that Windows picks up the
newly installed command.

### Step 2: download this tool

Download the latest release from the
[releases page](https://github.com/yard9/betterdiscord-auto-update/releases),
then extract the zip file somewhere sensible and permanent, such as
`Documents\BetterDiscord-AutoUpdate`. The scheduled task will point at
whichever folder you choose, so moving it later means setting it up again.

Windows marks files downloaded from the internet as blocked, which stops
PowerShell running them. To clear that mark, open PowerShell in the folder you
extracted to and run:

```powershell
Get-ChildItem *.ps1 | Unblock-File
```

### Step 3: try it once by hand

Still in that folder, run:

```powershell
.\Update-BetterDiscord.ps1 -Console
```

The `-Console` switch prints what it is doing rather than only writing to the
log. You should see it confirm that BetterDiscord is installed and up to date.

If PowerShell refuses to run the script and mentions an execution policy, that
is Windows being cautious about scripts in general. You can allow this one
without changing any settings permanently:

```powershell
powershell -ExecutionPolicy Bypass -File .\Update-BetterDiscord.ps1 -Console
```

### Step 4: set it to run automatically

```powershell
.\Register-Task.ps1
```

This creates a scheduled task, which is Windows' built in way of running
something on a timer. The task is called **BetterDiscord Auto Update** and runs
two minutes after you sign in, then every six hours while your PC is on. It
runs silently, so you will not see a window appear.

## Checking it worked

To see the task and confirm it ran successfully:

```powershell
Get-ScheduledTaskInfo -TaskName "BetterDiscord Auto Update"
```

`LastTaskResult` of `0` means the last run finished without error.

To read the log:

```powershell
Get-Content "$env:LOCALAPPDATA\BetterDiscordAutoUpdate\update.log" -Tail 20 -Encoding UTF8
```

To run it immediately rather than waiting for the next scheduled time:

```powershell
Start-ScheduledTask -TaskName "BetterDiscord Auto Update"
```

## Options

```powershell
# Reinstall right now, even though Discord is open.
# This will close and reopen Discord.
.\Update-BetterDiscord.ps1 -Force -Console

# Use Discord PTB or Canary instead of the normal release.
.\Update-BetterDiscord.ps1 -Channel ptb -Console
.\Register-Task.ps1 -Channel ptb

# Check every twelve hours instead of every six.
.\Register-Task.ps1 -RepeatHours 12

# Only check when you sign in, with no repeat during the day.
.\Register-Task.ps1 -RepeatHours 0

# Start sooner after sign-in.
.\Register-Task.ps1 -LogonDelayMinutes 1
```

Running `Register-Task.ps1` again replaces the existing task, so changing an
option is simply a matter of running it again with the new value.

## Where it keeps things

| Location | What it is |
| --- | --- |
| `%LOCALAPPDATA%\BetterDiscordAutoUpdate\update.log` | The log. Trimmed automatically once it passes 512 KB. |
| Task Scheduler, under `BetterDiscord Auto Update` | The schedule itself. Visible in the Task Scheduler app. |

Nothing else is created or modified. The tool reads Discord's folders to check
whether BetterDiscord is present, and everything beyond that is handled by
`bdcli`.

## Removing it

```powershell
.\Register-Task.ps1 -Unregister
```

That deletes the scheduled task. You can then delete the folder you extracted.
BetterDiscord itself is untouched and stays installed.

## If something goes wrong

**The log says bdcli was not found.** Step 1 either did not finish or the new
command has not been picked up yet. Open a fresh PowerShell window and run
`bdcli version` to check. If that fails, run the `winget install` command
again.

**The log says BetterDiscord is missing but Discord is running.** This is
working as intended. Reinstalling has to close Discord, so the tool will not do
it out from under you. Close Discord and it will sort itself out at the next
run, or use `-Force` to have it happen straight away.

**The task shows a result other than 0.** Open the log, which will usually name
the problem directly.

**Discord updated and BetterDiscord disappeared anyway.** Check that the task
exists and is enabled. Note that the tool repairs things at its next scheduled
run rather than the instant Discord updates, so a gap of up to six hours is
normal unless you sign out and back in.

## Credits

Built on the [BetterDiscord CLI](https://github.com/BetterDiscord/cli), which
does the actual installing and updating.

## Licence

MIT. See [LICENSE](LICENSE).
