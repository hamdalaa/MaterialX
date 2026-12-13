# Setup and troubleshooting

Start with the [quick start](../README.md#quick-start). The app, service and emulator run under one macOS user. Run setup as that user, without sudo.

## Prerequisites

- Install the macOS Command Line Tools with `xcode-select --install` if needed. Check `swiftc --version` and make sure `xcrun --show-sdk-version` reports at least 15.
- With Homebrew, `brew install node librsvg` and `brew install --cask android-platform-tools` provide Node, SVG rendering and ADB. Use a compatible scrcpy **3.3.4** distribution with its matching server. Check `scrcpy --version`. A newer server may use a different wire format.
- Install [Avo](https://github.com/nizwar/avo/releases) at `~/Applications/Avo.app`. Launch Avo and finish Android setup before connecting. Set ADB to 5867 in Avo's developer settings.
- Optional APK inspection and dashboard installation require Android SDK Build Tools 37.0.0 and Java 21. Install the build tools through Android Studio's SDK Manager. The default SDK location is `~/Library/Android/sdk`. Set `ANDROID_HOME` and `JAVA_HOME` before setup if needed. A standalone MCP process needs those variables in its own environment for custom paths.

Run `npm run doctor` to check the core tools. It does not start a VM, check for an Android boot or test the optional SDK.

## Updating from 1.0.0 or 1.0.1

Quit the previous app, keep the existing checkout in place and run `npm run setup -- --replace` after the checks in the quick start. Open `~/Applications/MaterialX.app`. The bundle identifier, pairing key, Android data and service paths stay the same. Existing MCP client entries still work. Keep your current entry or replace it with the new one to prevent duplicate tools.

After checking MaterialX, you can archive the previous app bundle and shortcuts. Use **MaterialX Controls** for new shortcuts.

## Local files

| Path under your home directory | Purpose |
| --- | --- |
| `Applications/MaterialX.app` | Locally compiled and ad hoc signed macOS application |
| `Applications/MaterialX Controls/` | Pairing, status, identity, fast start and restart shortcuts |
| `Library/LaunchAgents/local.avo.dashboard.plist` | Login service for the web dashboard and native management API |
| `Library/Application Support/Avo Control/dashboard/server.mjs` | Installed MCP entry point with its own dependencies and adjacent APK library |
| `Library/Application Support/Avo Control/runtime/` | Local copies of adb and scrcpy-server, plus a link to Node |
| `Library/Application Support/Avo Control/` | Private preferences, key, recovery scripts, history and local logs |

The service uses a deployed copy. Editing the checkout leaves that copy unchanged until the next setup. Run setup again with `--replace` after moving Node or updating the tools. Save open work first.

## Recovery options

The default install provides manual recovery. Run `python3 recovery.py status` to check state. Use `python3 recovery.py daily` for a checkpoint that is deduplicated by local date. Setup does not schedule a daily task.

To enable the optional login watcher, run `python3 install-recovery.py --watch`. It can start a stopped guest on login and checks for display closures and failures every ten seconds. Rapid changes can be missed. A crash checkpoint can preserve a failed state. Restore only a point you trust.

The recovery script retains up to seven daily, five close and three failure checkpoints under its management. It defers new captures below 8 GiB free space. Other checkpoints remain outside its retention policy.

## Common issues

| Symptom | Check |
| --- | --- |
| Missing display | Confirm that Android has booted and Avo owns the local listener on 5867. Check the scrcpy version and run the doctor. |
| Browser asks to connect | Open Dashboard.command again. Use the same browser profile and finish pairing within 60 seconds. |
| Dashboard unavailable | Check `launchctl print "gui/$(id -u)/local.avo.dashboard"` and the private dashboard.log. Check for another service on 8498. |
| APK checks unavailable | Verify the SDK and Java paths. Use a regular file up to 512 MiB with a plain .apk filename. |
| MCP tools appear but status fails | Check the Avo app location and start its daemon by opening Avo. Tool discovery works without a device. |

## Stop or remove

To stop both login jobs and prevent automatic relaunch, run this as the user who installed them. The commands move their plists into a new backup directory and leave emulator data untouched.

```sh
backup=$(mktemp -d "$HOME/materialx-backup.XXXXXX")
for name in local.avo.recovery local.avo.dashboard; do
  file="$HOME/Library/LaunchAgents/$name.plist"
  if [ -f "$file" ]; then
    launchctl bootout "gui/$(id -u)/$name" || true
    mv "$file" "$backup/"
  fi
done
```

To start the dashboard again, return its plist to LaunchAgents and open Dashboard.command. To remove MaterialX, quit the app and remove its MCP entry from your client. Review the local files table before moving any remaining files to the Trash. The support folder can contain APKs and checkpoint history shared with older Avo Control installs. Keep the separate Avo app and emulator data.
