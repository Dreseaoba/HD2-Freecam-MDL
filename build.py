"""Build the freecam as an independent MDL3 archive using the tested probe layout."""
import json
import argparse
import struct
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent
VERSION = "1.2.2"
GUID = "50d9e226-a547-47a1-8cef-21c48893cb63"
PATH = b"mods/iaslab/freecam"


def build(dev):
    """Encode a single Lua resource with the stable Freecam resource ID."""
    source = (ROOT / "freecam.lua").read_bytes()
    assert source.splitlines()[0] == b"-- HD2-Addon: " + PATH
    assert f'version="{VERSION}"'.encode() in source
    label = VERSION
    if dev is not None:
        if dev < 1:
            raise ValueError("Expected a positive development build number")
        label += f".dev{dev:02d}"
        source = source.replace(f'version="{VERSION}"'.encode(), f'version="{label}"'.encode(), 1)
    key, lua = 0xE89888F4D1224CBA, 0xA14E8DFA2CD117E2
    data = bytearray((200+len(source)+15) & ~15)
    struct.pack_into("<III",data,0,0xF0000011,1,1)
    struct.pack_into("<Q",data,32,len(data))
    struct.pack_into("<QQII",data,80,lua,1,16,16)
    struct.pack_into("<QQQ",data,104,key,lua,192)
    struct.pack_into("<5I",data,160,len(source)+8,0,0,16,16)
    struct.pack_into("<II",data,192,len(source),2)
    data[200:200+len(source)] = source
    name = "Freecam " + label
    manifest = dict(Version=1, Guid=GUID, Name=name, Description="Free camera with camera presets for MDL3",
                    Options=[dict(Name=name, Description="Requires MDL3. F10 toggles the camera.", Include=["core"])])
    path = ROOT / f"Freecam-MDL3-{label}.zip"
    base = "core/9ba626afa44a3aa3.patch_0"
    with zipfile.ZipFile(path, "x", zipfile.ZIP_DEFLATED) as z:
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
    parser = argparse.ArgumentParser()
    parser.add_argument("--dev", type=int)
    build(parser.parse_args().dev)
