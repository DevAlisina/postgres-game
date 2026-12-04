"""Bake local direct diffuse + moon visibility and dominant local light direction.
Run: blender -b -t 4 --python tools/sector07/bake_direct_lighting.py
All values are stored in linear space, in two RGBA8 streams (sqrt(RGB irradiance / 4),
moon visibility; dominant direction encoded [-1,1], sqrt(peak strength / 4)).
"""
import base64
import hashlib
import json
import math
import re
import struct
import zlib
from pathlib import Path

import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

CITY = Path(__file__).resolve().parents[2] / "game/sector07"
raw = (CITY / "district.glb").read_bytes()
scene = (CITY / "district.tscn").read_text()
size = struct.unpack_from("<I", raw, 12)[0]
doc = json.loads(raw[20:20+size])
binary = raw[28+size:]
primitives = [p for m in doc["meshes"] for p in m["primitives"]]

def read(index):
    acc = doc["accessors"][index]
    view = doc["bufferViews"][acc["bufferView"]]
    dtype = {5126:"<f4", 5125:"<u4", 5123:"<u2", 5121:"u1"}[acc["componentType"]]
    width = {"SCALAR":1,"VEC2":2,"VEC3":3,"VEC4":4}[acc["type"]]
    return np.frombuffer(binary, dtype=dtype, count=acc["count"]*width,
        offset=view.get("byteOffset",0)+acc.get("byteOffset",0)).reshape(-1,width).copy()

def linear(c):
    return c / 12.92 if c <= .04045 else ((c + .055) / 1.055) ** 2.4

positions, normals, triangles = [], [], []
offset = 0
for p in primitives:
    pos = read(p["attributes"]["POSITION"])
    positions.append(pos)
    normals.append(read(p["attributes"]["NORMAL"]))
    triangles.append(read(p["indices"]).reshape(-1,3).astype(np.int32) + offset)
    offset += len(pos)
tree = BVHTree.FromPolygons(np.concatenate(positions).tolist(), np.concatenate(triangles).tolist(), all_triangles=True)
lights = []
moon = None
for block in re.split(r'\n\[node ', scene):
    if 'type="OmniLight3D"' not in block and 'type="DirectionalLight3D"' not in block:
        continue
    transform = [float(x) for x in re.search(r"transform = Transform3D\(([^)]+)\)",block)[1].split(",")]
    color = [float(x) for x in re.search(r"light_color = Color\(([^)]+)\)",block)[1].split(",")]
    energy = float(re.search(r"light_energy = ([\d.]+)",block)[1])
    if 'type="DirectionalLight3D"' in block:
        # Direction towards the source is +local Z.
        moon = Vector(transform[6:9]).normalized()
        continue
    radius = float(re.search(r"omni_range = ([\d.]+)",block)[1])
    attenuation = float(re.search(r"omni_attenuation = ([\d.]+)",block)[1])
    # Match the previous Android profile: two shadow-casting local lights.
    shadow = 'name="StreetLight_01"' in block or 'name="StreetLight_02"' in block
    lights.append((Vector(transform[-3:]), Vector([linear(c) for c in color[:3]]), energy, radius, attenuation, shadow))
assert moon is not None and len(lights) == 16
print("Direct bake:", offset, "vertices,", len(lights), "lights", flush=True)

def enc(v): return round(max(0.,min(1.,v))*255)

cache = {}
def bake(pos, normal):
    n = normal.normalized()
    key = tuple(round(v*20) for v in pos)+tuple(round(v*12) for v in n)
    if key in cache:
        return cache[key]
    rgb = Vector((0,0,0))
    direction = Vector((0,1,0))
    peak = 0.
    origin = pos + n*.035
    for loc, col, energy, radius, attenuation, shadow in lights:
        delta = loc - pos
        distance = delta.length
        if distance < .025 or distance >= radius:
            continue
        ray = delta / distance
        cosine = max(0., n.dot(ray))
        if cosine <= 0.:
            continue
        # Trace toward the actual lamp, using a small normal bias.
        if shadow and tree.ray_cast(origin, (loc-origin).normalized(), max(.01,(loc-origin).length-.08))[0] is not None:
            continue
        intensity = energy * max(0.,1.-(distance/radius)**4)**2 / max(.25,distance**attenuation)
        irradiance = col * intensity
        rgb += irradiance * cosine
        strength = max(irradiance) * cosine
        if strength > peak:
            direction = ray
            peak = strength
    moon_vis = float(n.dot(moon) > 0. and tree.ray_cast(origin,moon,80.)[0] is None)
    value = bytes([*(enc(math.sqrt(max(0.,c)/4.)) for c in rgb),enc(moon_vis),
                   *(enc(v*.5+.5) for v in direction),enc(math.sqrt(peak/4.))])
    cache[key] = value
    return value

result = bytearray()
for i,(pos,nor) in enumerate(zip(positions,normals)):
    for p,n in zip(pos,nor):
        result.extend(bake(Vector(p),Vector(n)))
    if i%60==0: print(i+1, "/",len(primitives),len(cache),"samples",flush=True)
assert len(result) == offset*8
# Geometry and actual light scene fingerprints protect against stale bakes.
header = hashlib.sha256(raw).hexdigest()+" "+hashlib.sha256(scene.encode()).hexdigest()
(CITY / "direct_lighting.b64").write_text(header+"\n"+base64.b64encode(zlib.compress(result,9)).decode()+"\n")
print("Direct bake complete:",len(cache),"unique samples",flush=True)
