"""Read APK directory and standard DEX header counts without extracting files."""
import json
import re
import struct
import sys
from zipfile import ZipFile

with ZipFile(sys.argv[1]) as apk:
    files = apk.infolist()
    if len(files) > 60000 or sum(f.file_size for f in files) > 2**31:
        raise ValueError("Archive over limit")
    names = [f.filename for f in files]
    if len(set(names)) != len(files) or 'AndroidManifest.xml' not in names:
        raise ValueError("Ambiguous or missing manifest")
    dex, native = [], {}
    for f in files:
        match = re.fullmatch(r'lib/([A-Za-z0-9_-]+)/([A-Za-z0-9_.+-]+\.so)', f.filename)
        if match:
            native.setdefault(match[1], []).append(match[2])
        if re.fullmatch(r'classes[0-9]*\.dex', f.filename):
            if len(dex) >= 128:
                raise ValueError("Too many DEX entries")
            with apk.open(f) as stream:
                header = stream.read(112)
            if not re.fullmatch(rb'dex\n0[0-9]{2}\x00', header[:8]) or len(header) != 112:
                raise ValueError("Invalid DEX header")
            dex.append(dict(name=f.filename, size=f.file_size,
                            version=header[4:7].decode('ascii'),
                            methodIds=struct.unpack_from('<I', header, 88)[0],
                            classDefs=struct.unpack_from('<I', header, 96)[0]))
    print(json.dumps(dict(entries=len(files), dex=dex,
                          libraries={k:dict(count=len(v), names=sorted(v)[:40])
                                     for k,v in sorted(native.items())[:16]},
                          resources=sum(n.startswith('res/') for n in names),
                          assets=sum(n.startswith('assets/') for n in names))))
