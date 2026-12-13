# Pixel Flight Deck feature map

The native client reads the same Avo installation and Android data as the web dashboard. It uses the local service for management, direct Avo commands for VM preferences and a private stream for video and input. Pixel Flight Deck leaves the installed Avo app and its signed helpers intact.

| Where | Available inside Pixel Flight Deck | Opens the original Avo interface |
|---|---|---|
| Device | Dockable phone window, pinning, keyboard and controller touch layouts, live display selection, tap, drag, wheel, keys, typing, rotation, focus, pause, screenshot, media controls, power, root, Wi-Fi, checkpoints, pinned launchers | Separate native app windows, optional external mirror |
| Apps | Install packages, stage APKs, verify signatures, inspect, uninstall, recreate shortcuts, inspect usage, launch and switch displays | Per-app permissions, game controls, window features |
| System status | Current VM state, displays, apps, seven days of foreground time, sessions and frame statistics from Avo when available | Detailed Avo system diagnostics |
| Recovery | Watcher status, checkpoint creation, restore and deletion | Android reset |
| Network | Wi-Fi, mobile network settings, existing opt-in connection metadata | Mac permission prompts |
| Tools | All registered MCP forms, validation, search, categories, stars and results | Actions that invoke a Mac permission prompt |
| General | Window appearance, game quit prompts, recording audio, shortcuts, Dock settings, translation target and preloading | Notification permission |
| Android | Version and build, checkpoints and recovery | System images, version installation, destructive reset |
| Google Apps | Installation status and Android version | Package selection and installation |
| Performance | Memory, processors, idle behavior, GPU retry | Host-specific diagnostics |
| Storage | Volume information, inspect locations, move or use existing data | Shared folder authorization, disk resizing, erase and start fresh |
| Graphics | Renderer, GLES, FPS cap, HUD, dimensions, three graphics profiles, per-app overrides and shader cache | Avo's alternative profile editor |
| Devices | Networks, radios, camera selection, microphone, volume, clipboard, location sharing, scrolling | Map selection and host permission dialogs |
| Privacy & Security | Installed device profiles and hardware emulation | Mac permission management |
| Fingerprints | Test finger creation, renaming, removal and sensor touch | Enrollment inside Android |
| Developer | ADB switch, port status, base VM root and Magisk controls | Avo's own advanced developer UI |
| About | Installed versions and tool count | Avo updater and problem reporting |
| Pixel Flight Deck | Twelve three-color palettes, eight wallpaper patterns, dark mode, phone window on launch and compact streaming | — |

Use **Game controls** on the Device page or in the separate phone window for native touch mapping. See the [keyboard and controller guide](../README.md#keyboard-and-controller).

From **Apps → Mac windows**, open an app in its original Avo window for key mapping, gamepad support, screen translation, screen recording with audio, shake, location, picture in picture or phone style. Pixel Flight Deck shows the shortcuts for these controls. They run in Avo's window host.
