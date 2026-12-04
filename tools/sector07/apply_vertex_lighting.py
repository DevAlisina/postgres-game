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
    emissive_digest, emissive_encoded = (CITY / "emissive_lighting.b64").read_text().splitlines()
    if emissive_digest != digest:
        raise RuntimeError("District geometry changed; rebake emissive lighting.")
    emissive = zlib.decompress(base64.b64decode(emissive_encoded, validate=True))
    size = struct.unpack_from("<I", original, 12)[0]
    doc = json.loads(original[20:20+size])
    binary = bytearray(original[28+size:])
    offset = 0
    for mesh in doc["meshes"]:
        for primitive in mesh["primitives"]:
            count = doc["accessors"][primitive["attributes"]["POSITION"]]["count"]
            lighting = baked[offset:offset+count*4]
            assert len(lighting) == count*4
            light_offset = offset//4*3
            spill = emissive[light_offset:light_offset+count*3]
            assert len(spill) == count*3
            offset += count*4
            while len(binary)%4: binary.append(0)
            view = len(doc["bufferViews"])
            doc["bufferViews"].append({"buffer":0,"byteOffset":len(binary),"byteLength":len(lighting),"target":34962})
            binary.extend(lighting)
            primitive["attributes"]["COLOR_0"] = len(doc["accessors"])
            doc["accessors"].append({"bufferView":view,"componentType":5121,"normalized":True,"count":count,"type":"VEC4"})
            # Godot glTF imports TEXCOORD_2/3 as CUSTOM0.xy/zw.
            # Use normalized floats for portable, independently adjustable RGB.
            for channel, coords in ((1, bytes(count*2)), (2, bytes(v for i in range(0,len(spill),3) for v in (spill[i],spill[i+1]))), (3, bytes(v for i in range(0,len(spill),3) for v in (spill[i+2],0)))):
                while len(binary)%4: binary.append(0)
                view = len(doc["bufferViews"])
                doc["bufferViews"].append({"buffer":0,"byteOffset":len(binary),"byteLength":len(coords),"target":34962,"byteStride":4})
                # glTF vertex attributes must be aligned to 4 bytes.
                padded = bytearray(count*4)
                padded[0::4] = coords[0::2]
                padded[1::4] = coords[1::2]
                doc["bufferViews"][-1]["byteLength"] = len(padded)
                binary.extend(padded)
                primitive["attributes"][f"TEXCOORD_{channel}"] = len(doc["accessors"])
                doc["accessors"].append({"bufferView":view,"componentType":5121,"normalized":True,"count":count,"type":"VEC2"})
    assert offset == len(baked) and offset//4*3 == len(emissive)
    while len(binary)%4: binary.append(0)
    doc["buffers"][0]["byteLength"]=len(binary)
    encoded=json.dumps(doc,separators=(",",":")).encode()
    encoded+=b" "*(-len(encoded)%4)
    out=struct.pack("<4sIIII",b"glTF",2,28+len(encoded)+len(binary),len(encoded),0x4e4f534a)+encoded+struct.pack("<II",len(binary),0x004e4942)+binary
    (CITY / "district_baked.glb").write_bytes(out)
    print("Reconstructed baked lighting for",offset//4,"vertices")

if __name__ == "__main__":
    apply()
