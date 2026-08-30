# BetterDiscord Auto Update

Keeps BetterDiscord, its injection into Discord, and its plugins current on
Windows without any manual steps. Two PowerShell scripts and a scheduled task,
built on the official [BetterDiscord CLI](https://github.com/BetterDiscord/cli).

## Why this exists, and what it does not need to do

BetterDiscord does more for itself than most guides suggest, so it is worth
being precise about which part actually needs automating. Plenty of the scripts
you will find online solve a problem that no longer exists.

- **The loader updates itself.** BetterDiscord checks its own GitHub releases
  and updates `betterdiscord.asar` in place.
- **The injection usually survives a Discord update.** Current BetterDiscord
  renames Discord's `app.asar` to `betterdiscord.app.asar` and puts a small
  loader in `resources\app`. A migrator bound to Discord's `before-quit` event
  carries that arrangement into the newly downloaded `app-<version>` folder.
  This is why reinject-on-every-boot scripts are the wrong shape against a
  current install: they fight a problem BetterDiscord already handles, and the
  older ones target an injection layout that is no longer used.
- **The gap is a dirty exit.** The migrator only runs when Discord quits
  cleanly. If Discord is ended from Task Manager, crashes, or the machine is
  reset while it is open, the migration never runs and the next launch is
  plain Discord.
- **Plugin updates need a nudge.** BetterDiscord checks addons periodically but
  shows a notice rather than applying them, and it only knows about addons
  carried by the BetterDiscord store.

## What the script does

1. **Injection repair.** Checks the newest `app-*` folder for both
   `resources\app\index.js` and `resources\betterdiscord.app.asar`. If either is
   missing it runs `bdcli install`. This is skipped while Discord is running,
   because repairing has to close and reopen the client; pass `-Force` to
   override that.
2. **Loader update.** `bdcli update`.
3. **Addon updates.** `bdcli plugins update --all` and `bdcli themes update
   --all` handle everything the store carries. A second pass then re-downloads
   any plugin declaring an `@updateUrl` header, which covers plugins hosted
   outside the store.

Each layer is a no-op when there is nothing to do.

## Requirements

- Windows 10 or 11
- Discord desktop, installed normally under `%LOCALAPPDATA%` (the Microsoft
  Store build is not supported by BetterDiscord)
- BetterDiscord already installed
- Windows PowerShell 5.1, which ships with Windows

## Install

```powershell
winget install --id betterdiscord.cli

git clone https://github.com/yard9/betterdiscord-auto-update.git
cd betterdiscord-auto-update

# Check it behaves before handing it to the scheduler
.\Update-BetterDiscord.ps1 -Console

.\Register-Task.ps1
```

`Register-Task.ps1` creates a per-user task called `BetterDiscord Auto Update`
that runs two minutes after logon and every six hours thereafter. It needs no
administrator rights, because BetterDiscord, Discord and `bdcli` all live under
the user profile.

## Usage

```powershell
# Run a pass now, with output on screen
.\Update-BetterDiscord.ps1 -Console

# Repair the injection even though Discord is open
.\Update-BetterDiscord.ps1 -Force -Console

# Maintain a different channel
.\Update-BetterDiscord.ps1 -Channel ptb -Console
.\Register-Task.ps1 -Channel ptb

# Change the schedule, or drop the repeating pass entirely
.\Register-Task.ps1 -RepeatHours 12
.\Register-Task.ps1 -RepeatHours 0

# Run the scheduled task by hand
Start-ScheduledTask -TaskName "BetterDiscord Auto Update"

# Read the log
Get-Content "$env:LOCALAPPDATA\BetterDiscordAutoUpdate\update.log" -Tail 30 -Encoding UTF8

# Remove the automation
.\Register-Task.ps1 -Unregister
```

## Plugins the script cannot see

Most plugins are covered without configuration: `bdcli` handles anything on the
BetterDiscord store, and the direct pass handles anything declaring an
`@updateUrl` header.

A plugin that is on neither list needs an entry in `overrides.json`. Copy
`overrides.example.json` to `overrides.json` and add one line per plugin:

```json
{
  "SomePlugin.plugin.js": "https://github.com/some-author/SomePlugin/releases/latest/download/SomePlugin.plugin.js"
}
```

The key is the filename exactly as it appears in
`%APPDATA%\BetterDiscord\plugins`. An override also takes precedence over the
plugin's own header, so you can repoint a plugin whose declared `@updateUrl` has
gone stale.

Point overrides at the **built** plugin. Some repositories keep a small
bootstrap stub where you would expect the plugin to be, and that stub reports a
low version number. The script refuses any download whose version is not
strictly higher than the installed one, so a mistake here is logged rather than
applied.

`overrides.json` is listed in `.gitignore`. That is deliberate: it keeps the
tool shareable without publishing which plugins you run.

## Performance

A warm run finishes in well under a second. The direct pass stores each source's
ETag in `%LOCALAPPDATA%\BetterDiscordAutoUpdate\http-cache.json` and sends
`If-None-Match`, so an unchanged plugin costs a 304 with no body transferred.
Only the first run downloads the plugin files themselves.

## Files it touches

| Path | Purpose |
| --- | --- |
| `%LOCALAPPDATA%\BetterDiscordAutoUpdate\update.log` | Run log, trimmed at 512 KB |
| `%LOCALAPPDATA%\BetterDiscordAutoUpdate\http-cache.json` | ETags for conditional requests |
| `%APPDATA%\BetterDiscord\plugins\*.plugin.js` | Updated in place when newer |
| `%LOCALAPPDATA%\<channel>\app-*\resources` | Injection, repaired only when missing |

## Known limits

- If Discord updates part way through a session and is then force-closed, the
  repeating pass will find the injection missing but will not repair it while
  Discord is open. It is logged as a warning and repaired at the next logon, or
  immediately with `-Force`.
- The direct pass trusts each plugin author's `@updateUrl`. That is the same
  trust BetterDiscord's own updater places in the store, but it is worth
  knowing.
- Windows only. The BetterDiscord CLI itself is cross-platform, so the same
  three layers would port to a launchd agent or a systemd user timer.

## Licence

MIT. See [LICENSE](LICENSE).
