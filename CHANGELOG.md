# Changelog

## 1.0.0 - 2026-08-30

First release.

### Added

- `Update-BetterDiscord.ps1`, a three layer maintenance pass:
  1. Repairs the BetterDiscord injection, but only when it is genuinely
     missing and Discord is not running.
  2. Updates the BetterDiscord loader through `bdcli update`.
  3. Updates plugins and themes through `bdcli plugins update --all` and
     `bdcli themes update --all`, then refreshes anything carrying its own
     `@updateUrl` header.
- `Register-Task.ps1`, which registers a per-user scheduled task. Triggers are
  logon plus a delay, and a repeating pass thereafter. Both are configurable,
  and neither needs administrator rights.
- `overrides.json` support for plugins that are neither on the BetterDiscord
  store nor declare an `@updateUrl`. An override also takes precedence over a
  plugin's own header, so a stale declared URL can be repointed locally. The
  file is gitignored so a plugin list need not be published alongside the tool.
- Conditional HTTP requests in the direct update pass. Each source's ETag and
  `Last-Modified` are cached, so an unchanged plugin costs a 304 with no body
  transferred and a warm run finishes in well under a second.
- `-Channel` support for stable, PTB and Canary throughout.

### Notes

- The direct pass requires a downloaded plugin's version to be strictly higher
  than the installed one before it will write anything. Some repositories serve
  a small bootstrap stub from the path where you would expect the plugin, and
  such a stub reports a low version number; without the ordering check, a run
  would happily install it over the real plugin.
- Console output encoding is forced to UTF-8 before invoking `bdcli`, otherwise
  its output is decoded as the OEM code page and the log fills with mojibake
  when the task runs unattended.
