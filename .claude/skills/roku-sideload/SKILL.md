---
name: roku-sideload
description: Package this Roku channel, sideload it to the developer-mode Roku and read the BrightScript console for compile and runtime errors. Use after changing BrightScript or SceneGraph files when the change should be checked on the device, when asked to run, deploy, sideload or install the channel, to read the device log, or to test a deep-link launch.
---

# Sideload to the Roku and check the console

The script `.claude/skills/roku-sideload/sideload.py` (Python 3.8+, standard library only) does everything in one run:

1. Zips `manifest`, `source/`, `components/` and `images/` into `dist/channel.zip`, with `manifest` at the root and `/` separators.
2. Connects to the console on port 8085 *before* installing, so the compile output is captured.
3. Uploads the zip to `http://<ip>/plugin_install` as user `rokudev`. It gets the digest challenge with a small GET first and uploads once, signed: the Roku resets a connection whose large body arrives without credentials.
4. Optionally launches with deep-link parameters through ECP (port 8060).
5. Echoes the console for `--log-seconds`, saves it to `dist/last-log.txt` and flags errors.

## Device details: environment variables only

The script reads `ROKU_DEV_TARGET` (IP) and `ROKU_DEV_PASSWORD`.

- **Never** read or copy them from `.vscode/launch.json`, and never write them into a file, commit, command line or message.
- They're set at Windows user level. A session started before they were set doesn't see them, so load them in the same command:
  ```powershell
  $env:ROKU_DEV_TARGET=[Environment]::GetEnvironmentVariable('ROKU_DEV_TARGET','User'); $env:ROKU_DEV_PASSWORD=[Environment]::GetEnvironmentVariable('ROKU_DEV_PASSWORD','User'); python .claude/skills/roku-sideload/sideload.py
  ```
- If the script prints `NOT CONFIGURED` (exit 2), stop and ask the user to set them in their own terminal:
  ```powershell
  [Environment]::SetEnvironmentVariable('ROKU_DEV_TARGET', '<roku-ip>', 'User')
  [Environment]::SetEnvironmentVariable('ROKU_DEV_PASSWORD', '<password>', 'User')
  ```

## Options

| Option | Use |
|---|---|
| `--log-seconds 40` | read the console longer, e.g. while the user navigates on the TV |
| `--deep-link "contentId=1&mediaType=series"` | launch with deep-link args after install |
| `--zip-only` | only build `dist/channel.zip` (no device needed) |
| `--no-log` | install without reading the console |

Exit codes: 0 ok, 1 install failed or errors in the log, 2 not configured.

## Reading the result

- `INSTALL: success` or `identical ... relaunching`: the channel is running.
- `INSTALL: failed - wrong password (401)`: ask the user to check `ROKU_DEV_PASSWORD`.
- `can't reach the Roku`: the Roku is off, on another network, or developer mode is disabled.
- `couldn't open the console`: port 8085 takes one client; a VS Code debug session (F5) or a telnet window holds it. The install still happens.
- `LOG: errors found`: open `dist/last-log.txt`. Compile errors give `file(line)`; a runtime crash leaves a `Brightscript Debugger>` prompt with a backtrace. Fix the code and run again; the next install replaces the halted channel.

Startup only creates Home. Errors in other screens (Series, Video, Search) appear only once they're opened: raise `--log-seconds` and ask the user to open them, or drive the remote through ECP (`POST http://<ip>:8060/keypress/Down`, `Right`, `Select`, `Back`).

Usual causes in this project (see CLAUDE.md): two functions with the same name in one component's scope (names are case-insensitive), a component that includes `ShowUtils.brs` without `CardStyles.brs`, a component that sets colors without including `Theme.brs`, or a component referenced by a name that doesn't match its XML `name`.

## Limits

The console shows `print` output and errors only. It can't show what's on screen, so ask the user to confirm visual changes.
