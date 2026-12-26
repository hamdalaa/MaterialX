# Contributing to MaterialX

For a bug, include the smallest reproducible steps and the affected interface. Redact device names, pairing codes and private paths. Use the [security policy](SECURITY.md) for sensitive reports.

1. Branch from `main` and keep the change focused on one behavior.
2. Run `npm ci --ignore-scripts` and `npm test`. These checks run on Linux and macOS without a live emulator.
3. For a tool change, update the input schema, test the boundary and run `npm run tools` to regenerate the catalog.
4. On a supported Mac, run `npm run build` for Swift or asset changes. Run `bash tests/staging.sh` with the runtime dependencies installed to check setup in a temporary home with a stubbed login manager.
5. Stage new docs and assets. Run `npm run check:docs` to verify relative Markdown links, local images and the tool count. Run `npm audit` and `git diff --check`. Describe what you tested and what remains unverified.

Repeated native builds reuse wallpaper and icon PNGs in the same output directory after checking their contents, SVG source, width and renderer version. Remove `reports/native-raster.json` to force a full rasterization. The manifest stays outside the signed app.

## Code map

| Area | Start here |
| --- | --- |
| Native app | `native/App.swift`, `native/Model.swift`, `native/Video.swift` |
| Live stream | `live.mjs`, `native/bridge.mjs`, `device.mjs` |
| Web app and shared theme catalog | `web/app.js`, `web/themes.js`, `native/assets.py` |
| Pairing and service | `dashboard.mjs`, `install-dashboard.py` |
| MCP registration | `server.mjs`, `tools.mjs`, `lab.mjs` |
| Recovery logic | `recovery.py`, `test_recovery.py` |

Keep device actions out of unattended tests. The optional `native/test.sh` and `native/measure.mjs` exercises interact with a running Android guest and may send gestures or create private reports. Use only with a disposable guest and explicit permission. Keep generated output local.

## Dashboard screenshots

Run `npm run test:preview` only with a running test device on a clean Android home screen. The capture test uses the production dashboard and a temporary browser profile. It reads the actual display and performance metrics and changes only the temporary dashboard preferences. It opens the rotation controls without rotating the device.

Install Helium first. Set `HELIUM_PATH` if the executable is outside the usual macOS Applications folder. The test selects **Device details** in the sidebar to keep installed apps out of the screenshots.

Review every image under `reports/gallery/` for sensitive information before copying individual files into `docs/`. Device details do not hide the Android screen itself. Never publish a personal device ID, app list, pairing URL, private notification or connection history.
