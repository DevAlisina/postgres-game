"""Precompute two static equirectangular reflection maps with CPU BVH rays.
Run after bake_direct_lighting.py: blender -b -t 4 --python tools/sector07/bake_reflections.py
RGB stores sqrt(linear radiance / 4); shader squares samples to decode.
"""
import base64
import json
import math
import struct
import tempfile
import zlib
from pathlib import Path
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

CITY = Path(__file__).resolve().parents[2] / "game/sector07"
raw = (CITY / "district.glb").read_bytes()
size = struct.unpack_from("<I", raw, 12)[0]
doc = json.loads(raw[20:20+size])
binary = raw[28+size:]
def read(i):
    a = doc["accessors"][i]; v = doc["bufferViews"][a["bufferView"]]
    dtype = {5126:"<f4",5125:"<u4",5123:"<u2",5121:"u1"}[a["componentType"]]
    w = {"SCALAR":1,"VEC2":2,"VEC3":3,"VEC4":4}[a["type"]]
    return np.frombuffer(binary,dtype=dtype,count=a["count"]*w,offset=v.get("byteOffset",0)+a.get("byteOffset",0)).reshape(-1,w).copy()

positions, normals, uv, triangles, materials = [], [], [], [], []
offset = 0
for m in doc["meshes"]:
    for p in m["primitives"]:
        pos = read(p["attributes"]["POSITION"])
        tri = read(p["indices"]).reshape(-1,3).astype(np.int32)
        positions.append(pos); normals.append(read(p["attributes"]["NORMAL"]))
        uv.append(read(p["attributes"]["TEXCOORD_0"]))
        triangles.append(tri+offset); materials.extend([p["material"]]*len(tri))
        offset += len(pos)
positions = np.concatenate(positions); normals = np.concatenate(normals); uv = np.concatenate(uv)
triangles = np.concatenate(triangles)
tree = BVHTree.FromPolygons(positions.tolist(), triangles.tolist(), all_triangles=True)

def payload(name, width):
    return np.frombuffer(zlib.decompress(base64.b64decode((CITY/name).read_text().splitlines()[1])),np.uint8).reshape(-1,width).astype(np.float32)/255
bounce = payload("vertex_lighting.b64",4); spill = payload("emissive_lighting.b64",3)
direct = payload("direct_lighting.b64",8)
assert len(bounce) == len(spill) == len(direct) == offset

# Blender decodes embedded PNG textures; store pixels in linear sRGB for rays.
textures = {}
with tempfile.TemporaryDirectory() as folder:
    for i, tex in enumerate(doc["textures"]):
        img = doc["images"][tex["source"]]
        view = doc["bufferViews"][img["bufferView"]]; start = view.get("byteOffset",0)
        path = Path(folder)/f"{i}.png"; path.write_bytes(binary[start:start+view["byteLength"]])
        image = bpy.data.images.load(str(path))
        w,h = image.size
        data = np.empty(w*h*4,dtype=np.float32); image.pixels.foreach_get(data)
        textures[i] = data.reshape(h,w,4)[:,:,:3].copy()
        bpy.data.images.remove(image)

def tex(index, coords):
    arr = textures[index]
    h,w,_=arr.shape
    x,y=coords
    return arr[int((-y%1)*h)%h,int((x%1)*w)%w]

mats=[]
for m in doc["materials"]:
    p = m["pbrMetallicRoughness"]
    mats.append((np.array(p.get("baseColorFactor",[1,1,1,1])[:3]), p.get("baseColorTexture",{}).get("index"),
        np.array(m.get("emissiveFactor",[0,0,0]))*m.get("extensions",{}).get("KHR_materials_emissive_strength",{}).get("emissiveStrength",1),
        m.get("emissiveTexture",{}).get("index")))

def linear(c): return c/12.92 if c<=.04045 else ((c+.055)/1.055)**2.4
ambient=np.array([linear(c) for c in (.26,.42,.56)])*.55
moon_color=np.array([linear(c) for c in (.55,.71,1.)])*.38
moon_dir=np.array([.6691306,-.36028373,.6499691])
def trace(origin,ray):
    hit,_,index,_=tree.ray_cast(origin,ray,65.)
    if hit is None:
        h=max(0.,min(1.,ray.y/.72)); h=h*h*(3-2*h)
        return np.array([.065,.13,.17])*(1-h)+np.array([.008,.019,.043])*h
    ids=triangles[index]; a,b,c=positions[ids]
    v0=b-a; v1=c-a; v2=np.array(hit)-a
    d00=float(v0@v0); d01=float(v0@v1); d11=float(v1@v1); d20=float(v2@v0); d21=float(v2@v1)
    den=d00*d11-d01*d01
    if abs(den)<1e-12: weight=np.array([1.,0.,0.])
    else:
        v=(d11*d20-d01*d21)/den; w=(d00*d21-d01*d20)/den
        weight=np.array([1-v-w,v,w])
    coords=weight@uv[ids]
    color,albedo,emission,emit=mats[materials[index]]
    base=color*(tex(albedo,coords) if albedo is not None else 1.)
    emissive=emission*(tex(emit,coords) if emit is not None else 1.)
    bnc=weight@bounce[ids]; d=weight@direct[ids]
    n=weight@normals[ids]
    light=ambient*bnc[3]+bnc[:3]+weight@spill[ids]+4*d[:3]**2+moon_color*d[3]*max(0.,n@moon_dir)
    return base*light+emissive

# Write deterministic PNGs using the standard library.
# via an image with Non-Color data, ensuring the encoded texels are preserved.
def write_png(path, pixels):
    h,w,_=pixels.shape
    def chunk(tag,data):
        return struct.pack(">I",len(data))+tag+data+struct.pack(">I",zlib.crc32(tag+data)&0xffffffff)
    scan=b"".join(b"\0"+row.tobytes() for row in pixels)
    path.write_bytes(b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",struct.pack(">IIBBBBB",w,h,8,2,0,0,0))
        +chunk(b"IDAT",zlib.compress(scan,9))+chunk(b"IEND",b""))

W,H=384,192
for label,z in [("south",12.5),("north",-12.5)]:
    pixels=np.zeros((H,W,3),np.uint8)
    origin=Vector((0,2.5,z))
    for y in range(H):
        phi=math.pi*(.5-(y+.5)/H)
        for x in range(W):
            theta=2*math.pi*((x+.5)/W-.5)
            ray=Vector((math.sin(theta)*math.cos(phi), math.sin(phi), math.cos(theta)*math.cos(phi)))
            color=trace(origin,ray)
            pixels[y,x]=np.rint(np.sqrt(np.clip(color/4.,0.,1.))*255).astype(np.uint8)
    write_png(CITY/f"reflection_{label}.png",pixels)
    print("Baked reflection",label,flush=True)
