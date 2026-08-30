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

This relies on `bdcli`, the official BetterDiscord command line tool. The
easiest way to get it is `winget`, the app installer built into Windows.

Open **Terminal** from the Start menu and run:

```powershell
winget install --id betterdiscord.cli
```

Wait for it to report success.

One thing to be aware of: `bdcli` will often not become a command you can type
yourself. Windows finds programs by looking through a list of folders called
the PATH, and this particular package does not reliably add itself to it. That
is fine, and nothing to fix. The scripts here look for `bdcli` in the folders
winget installs into, so they find it whether or not you can type it. If you
try `bdcli version` and get told the command is not recognised, ignore it and
carry on.

### Step 2: download this tool

Go to the
[releases page](https://github.com/yard9/betterdiscord-auto-update/releases)
and download the zip from the latest release. Extract it somewhere permanent,
such as inside your Documents folder. You will get a single folder containing
five files. The scheduled task points at wherever you put it, so moving the
folder later means setting it up again.

### Step 3: open Terminal inside that folder

This part matters, because the commands below only work from inside the folder
you extracted.

Right-click the extracted folder, or an empty space inside it, and choose
**Open in Terminal**. If you do not see that option, open **Terminal** from the
Start menu and move to the folder yourself using `cd`, followed by the full
path in quotes:

```powershell
cd "C:\Users\YourName\Documents\BetterDiscord-AutoUpdate-1.0.0"
```

Replace that path with wherever you actually extracted it. A quick way to get
it right is to click the address bar at the top of the File Explorer window,
which turns it into text you can copy. To confirm you are in the right place,
run `dir`, which should list `Update-BetterDiscord.ps1`.

### Step 4: unblock the files and try it once

```powershell
Get-ChildItem *.ps1 | Unblock-File
powershell -ExecutionPolicy Bypass -File .\Update-BetterDiscord.ps1 -Console
```

The first line clears the mark Windows puts on anything downloaded from the
internet.

The second line needs a word of explanation, because it looks more complicated
than it should. Windows refuses to run PowerShell scripts by default, as a
safety measure, and simply typing `.\Update-BetterDiscord.ps1` will be blocked
on most machines. Writing it out this way runs this one script and nothing
else, and changes no settings on your PC. There is no need to lower that
protection permanently, and you should not.

`-Console` prints what it is doing rather than only writing to the log. You
should see it confirm that BetterDiscord is installed and up to date.

### Step 5: set it to run automatically

```powershell
powershell -ExecutionPolicy Bypass -File .\Register-Task.ps1
```

This creates a scheduled task, which is Windows' built in way of running
something on a timer. The task is called **BetterDiscord Auto Update** and runs
two minutes after you sign in, then every six hours while your PC is on. It
runs silently, so you will not see a window appear.

That is the last step. The task carries the same permission setting internally,
so it keeps working from then on without any of this.

## Checking it worked

These commands work from anywhere, so you do not need to be in the folder.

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

Run these from inside the folder, as in step 3, keeping the same
`powershell -ExecutionPolicy Bypass -File` prefix explained in step 4.

```powershell
# Reinstall right now, even though Discord is open.
# This will close and reopen Discord.
powershell -ExecutionPolicy Bypass -File .\Update-BetterDiscord.ps1 -Force -Console

# Use Discord PTB or Canary instead of the normal release.
powershell -ExecutionPolicy Bypass -File .\Update-BetterDiscord.ps1 -Channel ptb -Console
powershell -ExecutionPolicy Bypass -File .\Register-Task.ps1 -Channel ptb

# Check every twelve hours instead of every six.
powershell -ExecutionPolicy Bypass -File .\Register-Task.ps1 -RepeatHours 12

# Only check when you sign in, with no repeat during the day.
powershell -ExecutionPolicy Bypass -File .\Register-Task.ps1 -RepeatHours 0

# Start sooner after sign-in.
powershell -ExecutionPolicy Bypass -File .\Register-Task.ps1 -LogonDelayMinutes 1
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
powershell -ExecutionPolicy Bypass -File .\Register-Task.ps1 -Unregister
```

That deletes the scheduled task. You can then delete the folder you extracted.
BetterDiscord itself is untouched and stays installed.

## If something goes wrong

**"running scripts is disabled on this system".** You have left off the
`powershell -ExecutionPolicy Bypass -File` prefix and typed the script name on
its own. Windows blocks scripts by default, so the full form from step 4 is
needed every time you run one of these by hand.

**"The term '.\Update-BetterDiscord.ps1' is not recognised".** You are not in
the right folder. Run `dir` to see where you are. If it does not list
`Update-BetterDiscord.ps1`, go back to step 3. This most often happens when a
folder ends up inside another folder of a similar name after extracting.

**The log says bdcli was not found.** The winget install in step 1 did not
finish. Check whether the files arrived:

```powershell
Get-ChildItem "$env:LOCALAPPDATA\Microsoft\WinGet\Packages" -Recurse -Filter bdcli.exe
```

If that lists a file, the tool will find it and something else is wrong. If it
lists nothing, run the `winget install` command from step 1 again. Do not judge
this by whether you can type `bdcli` yourself, because as described in step 1
that often does not work even on a correct installation.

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
