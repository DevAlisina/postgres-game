"""Offline static vertex irradiance/AO bake. Run with Blender's Python:
blender -b -t 4 --python tools/sector07/bake_vertex_lighting.py
Uses the original district geometry and light positions, no GPU required.
"""
import base64
import hashlib
import zlib
import json
import math
import re
import struct
from pathlib import Path
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

root = Path(__file__).resolve().parents[2]
path = root / "game/sector07/district.glb"
raw = path.read_bytes()
size = struct.unpack_from("<I", raw, 12)[0]
doc = json.loads(raw[20:20+size])
binary = bytearray(raw[28+size:])
primitives = [p for mesh in doc["meshes"] for p in mesh["primitives"]]
def read(index):
    acc = doc["accessors"][index]
    view = doc["bufferViews"][acc["bufferView"]]
    dtype = {5126:"<f4", 5125:"<u4", 5123:"<u2", 5121:"u1"}[acc["componentType"]]
    width = {"SCALAR":1,"VEC2":2,"VEC3":3,"VEC4":4}[acc["type"]]
    return np.frombuffer(binary, dtype=dtype, count=acc["count"]*width,
        offset=view.get("byteOffset",0)+acc.get("byteOffset",0)).reshape(-1,width).copy()

positions, normals, triangles = [], [], []
offset = 0
for p in primitives:
    pos = read(p["attributes"]["POSITION"])
    positions.append(pos)
    normals.append(read(p["attributes"]["NORMAL"]))
    triangles.append(read(p["indices"]).reshape(-1,3).astype(np.int32)+offset)
    offset += len(pos)
verts = np.concatenate(positions)
faces = np.concatenate(triangles)
print("Building BVH:", len(verts), len(faces), flush=True)
tree = BVHTree.FromPolygons(verts.tolist(), faces.tolist(), all_triangles=True)
lights = []
scene = (root / "game/sector07/district.tscn").read_text()
for block in re.split(r'\n\[node ', scene):
    if 'type="OmniLight3D"' not in block: continue
    transform = [float(x) for x in re.search(r"transform = Transform3D\(([^)]+)\)",block)[1].split(",")]
    color = [float(x) for x in re.search(r"light_color = Color\(([^)]+)\)",block)[1].split(",")]
    energy = float(re.search(r"light_energy = ([\d.]+)",block)[1])
    radius = float(re.search(r"omni_range = ([\d.]+)",block)[1])
    attenuation = float(re.search(r"omni_attenuation = ([\d.]+)",block)[1])
    lights.append((Vector(transform[-3:]), Vector(color[:3]), energy, radius, attenuation))

def reflected_at(p, n):
    result = Vector((0.,0.,0.))
    for loc, col, energy, radius, attenuation in lights:
        delta = loc-p
        distance = delta.length
        if distance >= radius or distance < .05: continue
        ray = delta/distance
        cosine = n.dot(ray)
        if cosine <= 0.: continue
        if tree.ray_cast(p+n*.045,ray,max(.01,distance-.08))[0] is not None: continue
        falloff = max(0.,1.-(distance/radius)**4)**2 / max(1.,distance**attenuation)
        result += col*(energy*cosine*falloff)
    # Neutral diffuse reflectance approximation; one actual visibility-tested bounce.
    return result * .42

# Deterministic cosine-weighted hemisphere samples (no random bake noise).
samples = []
for i in range(8):
    u = (i+.5)/8
    a = i*2.399963229728653
    samples.append((math.sqrt(u)*math.cos(a), math.sqrt(u)*math.sin(a), math.sqrt(1-u)))
cache = {}
def bake(p,n):
    if n.length_squared < .001: n = Vector((0,1,0))
    n.normalize()
    key = tuple(round(v*12) for v in p)+tuple(round(v*5) for v in n)
    if key in cache: return cache[key]
    tangent = n.cross(Vector((0,1,0)) if abs(n.y)<.95 else Vector((1,0,0))).normalized()
    bitangent = n.cross(tangent)
    bounce = Vector((0,0,0))
    occluded = 0.
    for x,y,z in samples:
        ray = tangent*x+bitangent*y+n*z
        hit, normal, _, distance = tree.ray_cast(p+n*.04,ray,5.)
        if hit is None: continue
        occluded += max(0.,1.-distance/1.6)
        if normal.dot(ray)>0: normal=-normal
        bounce += reflected_at(hit,normal)*max(0.,1.-distance/6.)
    bounce *= 1./len(samples)
    ao = max(.35,1.-.75*occluded/len(samples))
    value = tuple(round(min(1.,max(0.,v))*255) for v in (*bounce,ao))
    cache[key] = value
    return value

colors = bytearray()
for i,(primitive, pos, nor) in enumerate(zip(primitives,positions,normals)):
    baked = np.array([bake(Vector(p),Vector(n)) for p,n in zip(pos,nor)],dtype=np.uint8)
    colors.extend(baked.tobytes())
    if i%40==0: print("Baked surfaces",i+1,"/",len(primitives),"samples",len(cache),flush=True)
payload = hashlib.sha256(raw).hexdigest()+"\n"+base64.b64encode(zlib.compress(colors,9)).decode()+"\n"
(root / "game/sector07/vertex_lighting.b64").write_text(payload)
# Generate the ready-to-import asset without modifying original geometry.
import runpy
runpy.run_path(str(root / "tools/sector07/apply_vertex_lighting.py"),run_name="__main__")
print("Bake complete:",len(cache),"unique irradiance samples",flush=True)
