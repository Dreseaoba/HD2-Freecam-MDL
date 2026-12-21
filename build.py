"""Build the freecam as an independent MDL3 archive using the tested probe layout."""
import json
import runpy
import struct
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent
PROBE = ROOT.parent / "MDL3-Camera-Probe"
VERSION = "1.2.2"
GUID = "50d9e226-a547-47a1-8cef-21c48893cb63"
PATH = b"mods/iaslab/freecam"


def build():
    """Reuse the verified archive header, replacing the script key and sizes."""
    helper = runpy.run_path(str(PROBE / "build.py"))
    source = (ROOT / "freecam.lua").read_bytes()
    assert source.splitlines()[0] == b"-- HD2-Addon: " + PATH
    assert f'version="{VERSION}"'.encode() in source
    header = helper["archive"]((PROBE / "probe.lua").read_bytes())[:200]
    key = helper["resource_id"](PATH)
    data = header + source + bytes(-(200+len(source)) % 16)
    for offset, fmt, value in [(32,"Q",len(data)), (104,"Q",key),
                               (160,"I",len(source)+8), (192,"I",len(source))]:
        struct.pack_into("<"+fmt, data, offset, value)
    name = "Freecam " + VERSION
    manifest = dict(Version=1, Guid=GUID, Name=name, Description="Free camera with camera presets for MDL3",
                    Options=[dict(Name=name, Description="Requires MDL3. F10 toggles the camera.", Include=["core"])])
    path = ROOT / f"Freecam-MDL3-{VERSION}.zip"
    base = helper["BASE"]
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as z:
        z.writestr("manifest.json", json.dumps(manifest, indent=2))
        z.writestr("README.md", (ROOT / "README.md").read_bytes())
        z.writestr(base, data)
        for ext in (".gpu_resources", ".stream"):
            z.writestr(base + ext, b"")
    with zipfile.ZipFile(path) as z:
        assert z.testzip() is None and len(z.namelist()) == 5
        assert z.read("README.md") == (ROOT / "README.md").read_bytes()
        assert json.loads(z.read("manifest.json")) == manifest
        assert not z.read(base+".stream") and not z.read(base+".gpu_resources")
        b = z.read(base)
        assert struct.unpack_from("<III", b) == (0xF0000011,1,1)
        assert struct.unpack_from("<QQQ", b,104) == (key,0xA14E8DFA2CD117E2,192)
        size, kind = struct.unpack_from("<II", b,192)
        assert kind == 2 and b[200:200+size] == source and len(b)%16 == 0
        print(path.name, hex(key), len(b))


if __name__ == "__main__":
    build()
