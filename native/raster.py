"""Reuse verified PNGs from this app's previous build without caching image data."""
from hashlib import sha256
import json
from pathlib import Path
import shutil
import subprocess
import tempfile


class Rasterizer:
    def __init__(self, destination, manifest):
        self.manifest = manifest
        version = subprocess.check_output(['rsvg-convert', '--version'])
        self.scope = version + b'\0' + bytes(destination.resolve()) + b'\0'
        self.digests = {}
        self.rendered = {}
        try:
            previous = json.loads(manifest.read_bytes())
            self.previous = previous if isinstance(previous, dict) else {}
        except (OSError, ValueError):
            self.previous = {}

    def render(self, output, width, svg):
        data = svg.encode()
        key = sha256(self.scope + str(width).encode() + b'\0' + data).hexdigest()
        if output.is_symlink():
            raise ValueError(f'Expected a regular PNG output at {output}')
        # Some icon sizes serve as both a 1x and a 2x resource.
        if key in self.rendered:
            shutil.copyfile(self.rendered[key], output)
            return

        digest = self.previous.get(key)
        if not digest or not output.is_file() or sha256(output.read_bytes()).hexdigest() != digest:
            subprocess.run(['rsvg-convert', '-w', str(width), '-o', str(output)], input=data, check=True)
            digest = sha256(output.read_bytes()).hexdigest()
        self.digests[key] = digest
        self.rendered[key] = output

    def save(self):
        self.manifest.parent.mkdir(parents=True, exist_ok=True)
        with tempfile.NamedTemporaryFile(dir=self.manifest.parent, delete=False) as tmp:
            tmp.write(json.dumps(self.digests).encode())
        Path(tmp.name).replace(self.manifest)
