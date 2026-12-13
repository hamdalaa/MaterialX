# Contributing to Pixel Flight Deck

For a bug, include the smallest reproducible steps and the affected interface. Redact device names, pairing codes and private paths. Use the [security policy](SECURITY.md) for sensitive reports.

1. Branch from `main` and keep the change focused on one behavior.
2. Run `npm ci --ignore-scripts` and `npm test`. These checks run on Linux and macOS without a live emulator.
3. For a tool change, update the input schema, test the boundary and run `npm run tools` to regenerate the catalog.
4. On a supported Mac, run `npm run build` for Swift or asset changes. Run `bash tests/staging.sh` with the runtime dependencies installed to check setup in a temporary home with a stubbed login manager.
5. Stage new docs and assets. Run `npm run check:docs` to verify relative Markdown links, local images and the tool count. Run `npm audit` and `git diff --check`. Describe what you tested and what remains unverified.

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

## Dashboard preview checks

Use `npm run demo` to work on the UI without pairing a real device. The preview uses [a separate sample model](demo/model.mjs) with the same dashboard code. Keep changes to guest behavior in the real service.

Run `npm run test:preview` with Helium installed to check the desktop and mobile layout, app switching, rotation, checkpoints and tool search. Set `HELIUM_PATH` to the Helium executable if it is outside the usual macOS Applications folder. The test opens a temporary profile and fails on unexpected network requests or page errors.

The preview check writes light, dark and performance screenshots into `reports/`. Review them before updating the corresponding images under `docs/`. Use only sample data for public previews.
