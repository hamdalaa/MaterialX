# How Pixel Flight Deck connects to Avo

The app and dashboard share one Avo guest. The demo uses a separate, simulated device.

```mermaid
flowchart TD
    Mac[SwiftUI app] -->|Management| Web
    Browser[Paired browser] -->|Loopback HTTP| Web[Dashboard service]
    Mac -->|Video and input| Bridge[Native bridge]
    Web -->|Video| Stream[Stream adapter]
    Bridge --> Stream
    Stream --> ADB[Local ADB transport]
    Web -->|stdio| MCP[Dashboard MCP process]
    Agent[Trusted MCP client] -->|stdio| Own[Standalone MCP process]
    MCP --> Device[Device adapter]
    Own --> Device
    Device --> ADB
    Device --> CLI[avoctl]
    Mac -->|VM preferences| CLI
    Recovery[Optional recovery watcher] --> CLI
    CLI --> Avo[Avo]
    ADB --> Avo
```

## Follow a request

1. The native app reads the local service key. The browser exchanges a short-lived pairing code for a key. [The dashboard](../dashboard.mjs) checks the loopback host, origin and authorization before handling management calls.
2. For a tool request, the dashboard checks the name against the discovered catalog. [The MCP server](../server.mjs) registers the tools, validates arguments and serializes operations within that process.
3. [The device adapter](../device.mjs) talks to Avo through its CLI. Guest operations use the local ADB transport. The connection check verifies the listener and the guest boot state.
4. A separate AI client starts its own process. Its in-memory state and adjacent APK library depend on the server instance and path. Review the [local file map](setup.md#local-files) before choosing a path.

## Video and input

The [native video layer](../native/Video.swift) starts [a private helper](../native/bridge.mjs) over pipes. The native client and dashboard share the [stream adapter](../live.mjs). A browser without usable video decoding can fall back to periodic stills.

## What the demo can access

The [preview server](../scripts/demo.mjs) obtains the tool catalog over stdio, closes that process and listens on an ephemeral loopback port. It serves an explicit list of static assets and the catalog. All POST requests are rejected. The [sample model](../demo/model.mjs) runs in the browser and simulates a small set of actions. It never receives a dashboard key.

## Where to make changes

| Change | Update | Check |
| --- | --- | --- |
| Tool arguments or behavior | [Tool registration](../tools.mjs) and [server](../server.mjs) | Run `npm run tools` and `npm test` |
| Colors or wallpaper | [Theme catalog](../web/themes.js) and [styles](../web/style.css) | Run `npm run build` and `npm run test:preview` |
| Checkpoint retention | [Recovery helper](../recovery.py) | Run `python3 -B -m unittest test_recovery` |
| Login service or installer | [Installer](../install-dashboard.py) | Run `bash tests/staging.sh` on a supported Mac |
