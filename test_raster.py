import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from native.raster import Rasterizer


class RasterTests(unittest.TestCase):
    def test_reuses_only_verified_assets(self):
        calls = []

        def convert(command, *, input, check):
            calls.append(command)
            Path(command[-1]).write_bytes(input + command[2].encode())

        with tempfile.TemporaryDirectory() as tmp, patch('subprocess.run', convert), \
                patch('subprocess.check_output', return_value=b'version 1') as version:
            root = Path(tmp)
            target = root / 'Resources'
            target.mkdir()
            manifest = root / 'reports' / 'raster.json'

            def build(svg='art'):
                calls.clear()
                raster = Rasterizer(target, manifest)
                raster.render(target/'large.png', 2000, svg)
                raster.render(target/'small.png', 360, 'other')
                raster.render(target/'same.png', 360, 'other')
                raster.save()
                return len(calls)

            self.assertEqual(build(), 2)
            self.assertEqual((target/'same.png').read_bytes(), (target/'small.png').read_bytes())
            self.assertEqual(build(), 0)
            (target/'large.png').write_bytes(b'bad')
            self.assertEqual(build(), 1)
            self.assertEqual((target/'large.png').read_bytes(), b'art2000')
            (target/'small.png').unlink()
            self.assertEqual(build(), 1)
            self.assertEqual(build('edited'), 1)
            self.assertEqual((target/'large.png').read_bytes(), b'edited2000')
            version.return_value = b'version 2'
            self.assertEqual(build('edited'), 2)
            manifest.write_bytes(b'{')
            self.assertEqual(build('edited'), 2)
            target.rename(root/'Moved')
            target = root/'Moved'
            self.assertEqual(build('edited'), 2)
