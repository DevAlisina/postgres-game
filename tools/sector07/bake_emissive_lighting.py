"""Bake static emissive surface spill, separately from the street-light bounce.
Run: blender -b -t 4 --python tools/sector07/bake_emissive_lighting.py
No additional real-time lights are created. Area samples and BVH visibility
approximate direct irradiance and one diffuse bounce.
"""
import base64
import hashlib
import json
import math
import struct
import tempfile
import zlib
from collections import defaultdict
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

root = Path(__file__).resolve().parents[2]
city = root / "game/sector07"
raw = (city / "district.glb").read_bytes()
size = struct.unpack_from("<I", raw, 12)[0]
doc = json.loads(raw[20:20+size])
binary = raw[28+size:]
primitives = [p for m in doc["meshes"] for p in m["primitives"]]

def read(index):
    acc = doc["accessors"][index]
    view = doc["bufferViews"][acc["bufferView"]]
    dtype = {5126:"<f4",5125:"<u4",5123:"<u2",5121:"u1"}[acc["componentType"]]
    width = {"SCALAR":1,"VEC2":2,"VEC3":3,"VEC4":4}[acc["type"]]
    return np.frombuffer(binary,dtype=dtype,count=acc["count"]*width,
        offset=view.get("byteOffset",0)+acc.get("byteOffset",0)).reshape(-1,width).copy()

# Use the actual embedded emissive textures, averaged in linear space.
radiance = {}
with tempfile.TemporaryDirectory() as temp:
    for index, mat in enumerate(doc["materials"]):
        if not any(mat.get("emissiveFactor", [])):
            continue
        tex = doc["textures"][mat["emissiveTexture"]["index"]]
        img = doc["images"][tex["source"]]
        view = doc["bufferViews"][img["bufferView"]]
        start = view.get("byteOffset",0)
        path = Path(temp) / (str(index)+".png")
        path.write_bytes(binary[start:start+view["byteLength"]])
        image = bpy.data.images.load(str(path))
        pixels = np.empty(len(image.pixels),dtype=np.float32)
        image.pixels.foreach_get(pixels)
        color = pixels.reshape(-1,4)[:, :3].mean(axis=0)
        bpy.data.images.remove(image)
        strength = mat.get("extensions",{}).get("KHR_materials_emissive_strength",{}).get("emissiveStrength",1)
        radiance[index] = Vector(color * np.array(mat["emissiveFactor"]) * strength)

positions, normals, triangles = [], [], []
emitters = defaultdict(lambda: [Vector((0,0,0)),0.0])
offset = 0
for p in primitives:
    pos = read(p["attributes"]["POSITION"])
    nor = read(p["attributes"]["NORMAL"])
    tri = read(p["indices"]).reshape(-1,3).astype(np.int32)
    positions.append(pos)
    normals.append(nor)
    triangles.append(tri+offset)
    offset += len(pos)
    if p["material"] not in radiance:
        continue
    for ids in tri:
        a,b,c = map(Vector,pos[ids])
        cross = (b-a).cross(c-a)
        area = cross.length*.5
        if area < .001:
            continue
        normal = Vector(nor[ids].mean(axis=0)).normalized()
        center = (a+b+c)/3
        # Aggregate nearby coplanar triangles into small area samples.
        key = (p["material"],tuple(round(v*2) for v in center),tuple(round(v*4) for v in normal))
        entry = emitters[key]
        entry[0] += center*area
        entry[1] += area
grid = defaultdict(list)
for (mat,_,n),(weighted,area) in emitters.items():
    center = weighted/area
    normal = Vector(n).normalized()
    if normal.length_squared < .1:
        continue
    grid[tuple(math.floor(v/3) for v in center)].append((center,normal,radiance[mat]*area))
print("Emitter samples",len(emitters),"building BVH",flush=True)
tree = BVHTree.FromPolygons(np.concatenate(positions).tolist(),np.concatenate(triangles).tolist(),all_triangles=True)

# Cache spatial neighborhood and irradiance. Finite radius keeps dark areas dark.
nearby = {}
cache = {}
def direct(p,n):
    key = tuple(round(v*8) for v in p)+tuple(round(v*4) for v in n)
    if key in cache:
        return cache[key]
    cell = tuple(math.floor(v/3) for v in p)
    if cell not in nearby:
        nearby[cell] = [e for x in range(-1,2) for y in range(-1,2) for z in range(-1,2)
            for e in grid.get((cell[0]+x,cell[1]+y,cell[2]+z),())]
    candidates = []
    for loc,normal,energy in nearby[cell]:
        delta = loc-p
        d2 = delta.length_squared
        if d2 > 9 or d2 < .015: continue
        d = math.sqrt(d2)
        ray = delta/d
        cos_r, cos_e = n.dot(ray), -normal.dot(ray)
        if cos_r <= 0 or cos_e <= 0: continue
        weight = cos_r*cos_e*(1-d2/9)**2 / max(.35,d2)
        candidates.append((weight*energy.length_squared,loc,normal,energy*weight))
    result = Vector((0,0,0))
    # Keep the strongest local samples; occlusion tests prevent shining through walls.
    for _,loc,normal,energy in sorted(candidates,key=lambda e:e[0],reverse=True)[:12]:
        start = p+n*.025
        delta = loc+normal*.012-start
        if tree.ray_cast(start,delta.normalized(),max(.001,delta.length-.015))[0] is None:
            result += energy
    result *= 1.4
    cache[key] = result
    return result

baked = bytearray()
for i,(pos,nor) in enumerate(zip(positions,normals)):
    values = []
    for p,n in zip(pos,nor):
        p,n = Vector(p),Vector(n).normalized()
        if n.length_squared < .1: n = Vector((0,1,0))
        value = direct(p,n).copy()
        # One deterministic diffuse-bounce sample, deliberately subtle.
        if value.length_squared < .20:
            tangent = n.cross(Vector((0,1,0)) if abs(n.y)<.95 else Vector((1,0,0))).normalized()
            ray = (n*.866+tangent*.5).normalized()
            hit,normal,_,dist = tree.ray_cast(p+n*.035,ray,2.0)
            if hit is not None:
                if normal.dot(ray)>0: normal=-normal
                value += direct(hit,normal)*.16*(1-dist/2)
        values.append(tuple(round(max(0,min(1,v))*255) for v in value))
    baked.extend(np.array(values,dtype=np.uint8).tobytes())
    if i%40==0: print("Emissive surfaces",i+1,"/",len(primitives),"cache",len(cache),flush=True)
(city/"emissive_lighting.b64").write_text(hashlib.sha256(raw).hexdigest()+"\n"+base64.b64encode(zlib.compress(baked,9)).decode()+"\n")
print("Emissive bake complete",len(baked)//3,"vertices",flush=True)
