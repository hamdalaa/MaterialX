![Pixel Flight Deck — Android control for Apple silicon](docs/banner.svg)

# Pixel Flight Deck

[![CI](https://github.com/hamdalaa/pixel-flight-deck/actions/workflows/ci.yml/badge.svg)](https://github.com/hamdalaa/pixel-flight-deck/actions/workflows/ci.yml)
[![License MIT](https://img.shields.io/badge/license-MIT-9ae6c4)](LICENSE)
![Platform](https://img.shields.io/badge/macOS-15%2B%20%C2%B7%20Apple%20silicon-beb4ff)

Control the [Avo Android emulator](https://github.com/nizwar/avo) from a native SwiftUI app, a local web dashboard, or an AI agent through the Model Context Protocol (MCP). Keep Android in a separate phone window while you work, then check the foreground app, inspect frame timing, or save a checkpoint from the same Mac.

**[Try the demo](#try-the-demo) · [Quick start](#quick-start) · [One prompt for an LLM](PROMPT.md) · [92 MCP tools](docs/tools.md) · [Feature map](native/COVERAGE.md)**

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/dashboard-dark.png">
  <img src="docs/dashboard-light.png" alt="Pixel Flight Deck dashboard showing a simulated Android 17 phone, performance charts and app shortcuts">
</picture>

## Try the demo

Explore the dashboard with Node.js 24+ and npm. The demo runs on your computer with sample data. It needs no Avo installation, Android image, Mac login service or device permissions.

```sh
git clone https://github.com/hamdalaa/pixel-flight-deck.git
cd pixel-flight-deck
npm ci --ignore-scripts
npm run demo
```

Open the loopback URL printed in the terminal. Launch **Clock**, return **Home**, then choose **Rotation → 90°**. Save a checkpoint and find it in **Recovery**. Under **Tools**, search for `avo_status` and run it to see an example response.

The demo loads the real MCP tool descriptions, then closes its discovery connection. Simulated actions run in the browser tab. The numbers in the preview are examples. Reload to reset the device or press **Ctrl+C** in the terminal to stop the server.

## What you can do

| What you want to do | Where to start |
| --- | --- |
| Use the phone alongside your editor | Open **Device** and press **⇧⌘P** to detach the live display. |
| Map a controller or keyboard to touch input | Press **⇧⌘K**, then drag the targets in **Edit layout**. |
| Test an Android build | Open **Apps** to stage an APK, review its signature and choose whether to install it. |
| Investigate a slow screen | Use **Tools** to inspect per-app frame counters and jank. |
| Return to a known state | Save a checkpoint before making changes. Review available points under **Recovery**. |
| Share a look across clients | Choose from 12 palettes and 8 wallpaper styles. The app and paired dashboard share appearance preferences. |

## Quick start

Pixel Flight Deck is a companion to Avo. Install [Avo](https://github.com/nizwar/avo/releases) separately at `~/Applications/Avo.app`, complete Android setup, and enable local ADB on port **5867**. This project targets one local Avo guest on Apple silicon running macOS 15 or later.

For a source build, use Xcode or its Command Line Tools with the macOS 15 SDK or newer, Python 3, Node.js 24 or newer, npm and `rsvg-convert` from librsvg. Live control also needs Android platform tools (`adb`) and **[scrcpy 3.3.4](https://github.com/Genymobile/scrcpy/releases/tag/v3.3.4)**. The video bridge uses that exact server protocol. Set `SCRCPY_SERVER_PATH` if the matching server lives outside your scrcpy prefix.

Clone the project and install dependencies as shown in [Try the demo](#try-the-demo). You can skip `npm run demo` and continue in the same folder.

```sh
npm test
npm run doctor
```

The tests use isolated data. The doctor checks the host and required executables. For a build without installing any services, run `npm run build`. The locally signed bundle lands in `build/`.

### Install and open

```sh
npm run setup
open "$HOME/Applications/Pixel Flight Deck.app"
```

Setup builds the app and installs a per-user dashboard service that starts at login. It also installs recovery shortcuts. The optional checkpoint watcher stays off on a fresh install. To update an existing setup, quit Pixel Flight Deck, update the checkout, repeat the checks, then run `npm run setup -- --replace`.

**First check** — With Avo running, open **Device**. Check that the display responds to a tap and that **Tools** lists `avo_status`. If the phone is blank, verify Avo's location, ADB port and scrcpy version. See [setup and troubleshooting](docs/setup.md) for APK prerequisites, service controls and removal.

**Web dashboard** — Open `~/Applications/Avo Controls/Dashboard.command` to pair your browser with `http://127.0.0.1:8498`. The shortcut supplies a one-time code that expires after 60 seconds. Keep the pairing URL private. The service runs in your macOS login session.

## Connect an MCP client

Start with the [single setup prompt](PROMPT.md), or generate a ready-to-merge configuration from your checkout. Choose the format your client uses.

| Client configuration | Command |
| --- | --- |
| JSON with `mcpServers` | `npm run --silent mcp:config` |
| TOML with `mcp_servers` | `npm run --silent mcp:config -- toml` |

Both commands verify tool discovery, then print absolute paths for the active Node executable and this checkout. They leave client settings untouched. Merge the entry into your existing configuration. Keep this output private because it contains local paths.

Restart the client, list tools, then call `avo_status` with `{}`. A running Avo daemon should return the VM state and configuration. Tool discovery works even without Avo. The **[tool catalog](docs/tools.md)** lists inputs and purposes for all 92 tools. A standalone server uses its own `lab/` folder beside `server.mjs`. To share the dashboard APK library, use the [installed server path](docs/setup.md#local-files).

Keep approval prompts enabled. A client with tool access can view screens and change the guest. Review the [security notes](SECURITY.md) before connecting an agent.

## Keyboard and controller

| Shortcut or input | Action |
| --- | --- |
| ⇧⌘P | Detach the phone or return it to the dashboard |
| ⇧⌘K | Toggle the native game controls |
| ⇧⌘S | Take a screenshot |
| WASD, arrows, left stick or D-pad | Move the virtual stick |
| Space, J, K, L | Trigger A, B, X, Y |
| Q, E | Trigger the shoulder buttons |

In **Edit layout**, drag each target onto the Android control, then select **Done**. Portrait and landscape layouts are saved separately per app.

<details>
<summary>Preview the native appearance picker</summary>

<img src="docs/appearance.png" width="520" alt="Twelve color palettes and eight wallpaper patterns in Pixel Flight Deck, with Iris and Bloom selected">

</details>

<details>
<summary>Browse the performance tools</summary>

![Demo tool library filtered to performance and graphics](docs/tool-library.png)

</details>

## How it works

- **SwiftUI** renders native controls and a separate phone window. A private Node bridge carries video and input through the local ADB transport.
- **Dashboard** serves bundled assets on loopback. Management requests use a local key. The dashboard starts its own MCP process over standard input and output.
- **Recovery** tracks checkpoints by Avo storage ID. The optional watcher responds to observed display closures and failures. Restores are manual.
- **Network** samples connection endpoints on request. It can miss short connections and does not record packet contents.

[Architecture](docs/architecture.md) · [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md) · [Third-party notices](NOTICE.md) · [MIT license](LICENSE)

Pixel Flight Deck is an independent project. Avo, Android system images, platform tools and scrcpy are installed separately. Google and the Avo project do not sponsor or endorse this project.
