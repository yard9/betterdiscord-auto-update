# Changelog

## 1.0.0

First release.

### Added

- `Update-BetterDiscord.ps1`, which reinstalls BetterDiscord when a Discord
  update has left it behind, then updates it to the latest release. Both steps
  run through the official BetterDiscord CLI and do nothing when there is
  nothing to do.
- `Register-Task.ps1`, which registers a scheduled task under the current
  account. It runs shortly after sign-in and repeats through the day. The
  channel, the sign-in delay, the repeat interval and the task name are all
  configurable, and administrator rights are not required.
- Support for the stable, PTB and Canary Discord channels.
- A log at `%LOCALAPPDATA%\BetterDiscordAutoUpdate\update.log`, trimmed
  automatically once it passes 512 KB.

### Notes

- The repair is skipped while Discord is running, because reinstalling closes
  and reopens the client. It is recorded in the log and applied at the next
  run, or immediately with `-Force`.
- Console output encoding is set to UTF-8 before the CLI is called. Without it
  the CLI's output is decoded as the OEM code page and the log fills with
  unreadable characters when the task runs unattended.
