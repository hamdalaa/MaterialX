#!/bin/bash
# Exercise setup without using a personal emulator or registering a login service.
set -euo pipefail
cd "$(dirname "$0")/.."
sandbox=$(mktemp -d)
trap 'rm -rf "$sandbox"' EXIT
export HOME="$sandbox/home"
export PATH="$sandbox/bin:$PATH"
avo="$HOME/Applications/Avo.app/Contents/MacOS"
mkdir -p "$avo" "$sandbox/bin"
ln -s /usr/bin/false "$avo/avoctl"
cat >"$sandbox/bin/launchctl" <<'STUB'
#!/bin/bash
set -eu
[[ "$1" == bootstrap && "$3" == "$HOME/Library/LaunchAgents/local.avo.dashboard.plist" ]]
plutil -lint "$3"
STUB
chmod +x "$sandbox/bin/launchctl"
export OPTIMIZE=-Onone
python3 -B install-dashboard.py
codesign --verify --strict "$HOME/Applications/MaterialX.app"
state="$HOME/Library/Application Support/Avo Control"
test -x "$state/runtime/node"
test -x "$state/runtime/adb"
test -s "$state/runtime/scrcpy-server"
test -x "$state/recovery.py"
test -x "$HOME/Applications/MaterialX Controls/Dashboard.command"
test ! -f "$HOME/Library/LaunchAgents/local.avo.recovery.plist"
test -d "$state/dashboard/lab"
test -f "$state/dashboard/web/themes.js"
test -f "$state/dashboard/machine-stats.mjs"
test -d "$state/dashboard/node_modules/@modelcontextprotocol/sdk"
if python3 -B install-dashboard.py; then
    echo 'An existing installation was unexpectedly replaced.' >&2
    exit 1
fi
echo "Staged installation verified"
