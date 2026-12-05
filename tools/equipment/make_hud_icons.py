"""Generate an antialiased side-view icon atlas from the game's own GLB art."""
import json
import struct
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
NAMES = ["R03", "Switchback", "Meridian", "Copperline", "NightRail", "Foundry", "TwinArc", "Breaker", "Kiln", "Ferry", "Courier", "Ember", "Finch", "Signal", "Anchor", "Frag", "Smoke", "Flash"]
W, H, SS = 160, 72, 3

def geometry(path):
    raw = path.read_bytes()
    length, _ = struct.unpack_from("<II", raw, 12)
    data = json.loads(raw[20:20+length])
    buf = raw[28+length:]
    def read(index):
        acc = data["accessors"][index]
        view = data["bufferViews"][acc["bufferView"]]
        dtype = np.dtype({5121:"u1",5123:"<u2",5125:"<u4",5126:"<f4"}[acc["componentType"]])
        dims = {"SCALAR":1,"VEC3":3}[acc["type"]]
        return np.ndarray((acc["count"],dims), dtype=dtype, buffer=buf,
                          offset=view.get("byteOffset",0)+acc.get("byteOffset",0),
                          strides=(view.get("byteStride",dims*dtype.itemsize),dtype.itemsize))
    triangles = []
    def visit(index, parent):
        node = data["nodes"][index]
        if "matrix" in node:
            mat = np.array(node["matrix"]).reshape(4,4).T
        else:
            x,y,z,w = node.get("rotation",[0,0,0,1])
            mat = np.eye(4)
            mat[:3,:3] = np.array([[1-2*(y*y+z*z),2*(x*y-z*w),2*(x*z+y*w)],
                                  [2*(x*y+z*w),1-2*(x*x+z*z),2*(y*z-x*w)],
                                  [2*(x*z-y*w),2*(y*z+x*w),1-2*(x*x+y*y)]]) @ np.diag(node.get("scale",[1,1,1]))
            mat[:3,3] = node.get("translation",[0,0,0])
        mat = parent @ mat
        if "mesh" in node:
            for prim in data["meshes"][node["mesh"]]["primitives"]:
                pos = read(prim["attributes"]["POSITION"])
                vertices = pos @ mat[:3,:3].T + mat[:3,3]
                ids = read(prim["indices"]).reshape(-1,3)
                triangles.append(vertices[ids])
        for child in node.get("children",[]): visit(child,mat)
    for node in data["scenes"][data.get("scene",0)]["nodes"]: visit(node,np.eye(4))
    return np.concatenate(triangles)

atlas = Image.new("RGBA",(W*3,H*6))
for i,name in enumerate(NAMES):
    path = ROOT/"game/equipment"/("r03.glb" if i == 0 else f"studio/{name}.glb")
    tris = geometry(path)
    projected = tris[:,:,:2]*[1,-1]
    lo,hi = projected.min(axis=(0,1)),projected.max(axis=(0,1))
    factor = min((W-12)/(hi[0]-lo[0]),(H-10)/(hi[1]-lo[1]))
    points = (projected-(lo+hi)/2)*factor+[W/2,H/2]
    mask = Image.new("L",(W*SS,H*SS))
    draw = ImageDraw.Draw(mask)
    for tri in points*SS: draw.polygon([tuple(x) for x in tri],fill=255)
    mask = mask.resize((W,H),Image.Resampling.LANCZOS)
    color = [(171,192,146),(139,211,205),(238,223,170)][i-15] if i >= 15 else (224,237,238)
    icon = Image.new("RGBA",(W,H),(*color,0))
    icon.putalpha(mask)
    atlas.paste(icon,((i%3)*W,(i//3)*H))
atlas.save(ROOT/"game/ui/equipment_icons.png",optimize=True)
