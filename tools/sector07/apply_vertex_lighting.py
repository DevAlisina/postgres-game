"""Reconstruct the baked city GLB from the original and checked-in lighting.
No Blender or GPU is required for the normal build.
"""
from pathlib import Path
import base64
import hashlib
import json
import struct
import zlib

ROOT = Path(__file__).resolve().parents[2]
CITY = ROOT / "game/sector07"

def apply():
    original = (CITY / "district.glb").read_bytes()
    digest, encoded = (CITY / "vertex_lighting.b64").read_text().splitlines()
    if hashlib.sha256(original).hexdigest() != digest:
        raise RuntimeError("District geometry changed; rebake vertex lighting.")
    baked = zlib.decompress(base64.b64decode(encoded, validate=True))
    size = struct.unpack_from("<I", original, 12)[0]
    doc = json.loads(original[20:20+size])
    binary = bytearray(original[28+size:])
    offset = 0
    for mesh in doc["meshes"]:
        for primitive in mesh["primitives"]:
            count = doc["accessors"][primitive["attributes"]["POSITION"]]["count"]
            lighting = baked[offset:offset+count*4]
            assert len(lighting) == count*4
            offset += count*4
            while len(binary)%4: binary.append(0)
            view = len(doc["bufferViews"])
            doc["bufferViews"].append({"buffer":0,"byteOffset":len(binary),"byteLength":len(lighting),"target":34962})
            binary.extend(lighting)
            primitive["attributes"]["COLOR_0"] = len(doc["accessors"])
            doc["accessors"].append({"bufferView":view,"componentType":5121,"normalized":True,"count":count,"type":"VEC4"})
    assert offset == len(baked)
    while len(binary)%4: binary.append(0)
    doc["buffers"][0]["byteLength"]=len(binary)
    encoded=json.dumps(doc,separators=(",",":")).encode()
    encoded+=b" "*(-len(encoded)%4)
    out=struct.pack("<4sIIII",b"glTF",2,28+len(encoded)+len(binary),len(encoded),0x4e4f534a)+encoded+struct.pack("<II",len(binary),0x004e4942)+binary
    (CITY / "district_baked.glb").write_bytes(out)
    print("Reconstructed baked lighting for",offset//4,"vertices")

if __name__ == "__main__":
    apply()
