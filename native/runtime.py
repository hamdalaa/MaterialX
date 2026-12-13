"""Check local dependencies without starting Avo or touching the user's settings."""
import filecmp
import os
from pathlib import Path
import platform
import shutil
import subprocess
import tempfile


def check():
    errors = []
    def require(label, valid):
        print((' OK  ' if valid else 'MISS ') + label)
        if not valid:
            errors.append(label)

    require('Apple silicon, macOS 15+', platform.machine() == 'arm64' and
            platform.system() == 'Darwin' and int(platform.mac_ver()[0].split('.')[0]) >= 15)
    require('Avo in ~/Applications', os.access(Path.home()/'Applications/Avo.app/Contents/MacOS/avoctl', os.X_OK))
    for binary in ['swiftc', 'iconutil', 'rsvg-convert', 'npm', 'codesign']:
        require(binary, shutil.which(binary))
    node = shutil.which('node')
    require('Node.js 24+', node and int(subprocess.check_output([node, '-p',
            'process.versions.node.split(".")[0]'], text=True)) >= 24)
    adb = shutil.which(os.environ.get('ADB', 'adb'))
    require('Android platform tools (adb)', adb)
    scrcpy = shutil.which('scrcpy')
    require('scrcpy 3.3.4', scrcpy and subprocess.run([scrcpy, '--version'],
            capture_output=True, text=True).stdout.startswith('scrcpy 3.3.4 '))
    prefix = Path(scrcpy).parent.parent if scrcpy else Path('/opt/homebrew')
    server = Path(os.getenv('SCRCPY_SERVER_PATH', prefix/'share/scrcpy/scrcpy-server'))
    require('scrcpy-server (set SCRCPY_SERVER_PATH if needed)', server.is_file())
    if errors:
        raise SystemExit('Missing requirements. See README.md before running setup.')
    return node, adb, server


def stage(dest, node, adb, server):
    dest.mkdir(mode=0o700, parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=dest) as tmp:
        link = Path(tmp) / 'node'
        link.symlink_to(node)
        os.replace(link, dest/'node')
        for name, source, mode in [('adb', adb, 0o700), ('scrcpy-server', server, 0o600)]:
            target = dest / name
            if target.is_file() and filecmp.cmp(source, target, shallow=False):
                continue
            new = Path(tmp) / name
            shutil.copyfile(source, new)
            new.chmod(mode)
            os.replace(new, target)


if __name__ == '__main__':
    check()
