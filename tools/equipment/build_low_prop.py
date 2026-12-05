"""Create the low-detail third-person display mesh from the existing R03 asset.

Run: blender -b -t 2 --python tools/equipment/build_low_prop.py
Keep node transforms, the separately movable VisualAccessory and effect marker.
"""
from pathlib import Path
import bpy

root = Path(__file__).resolve().parents[2]
source = root / "game/equipment/r03.glb"
output = root / "game/equipment/r03_low.glb"
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(source))
mat = bpy.data.materials.new("ThirdPersonNeutral")
mat.diffuse_color = (0.19, 0.21, 0.24, 1.0)
mat.use_nodes = True
bsdf = mat.node_tree.nodes.get("Principled BSDF")
bsdf.inputs["Base Color"].default_value = mat.diffuse_color
bsdf.inputs["Roughness"].default_value = 0.85
before = after = 0
for obj in list(bpy.context.scene.objects):
    if obj.type != "MESH":
        continue
    mesh = obj.data
    mesh.calc_loop_triangles()
    count = len(mesh.loop_triangles)
    before += count
    mesh.materials.clear()
    mesh.materials.append(mat)
    for poly in mesh.polygons:
        poly.material_index = 0
    # Preserve tiny details and the effect marker's bounding box.
    if count > 96 and "solidnosecap" not in obj.name.lower().replace("_", "").replace(" ", ""):
        bpy.context.view_layer.objects.active = obj
        mod = obj.modifiers.new("MobileDecimation", 'DECIMATE')
        mod.ratio = max(0.27, 70.0 / count)
        bpy.ops.object.modifier_apply(modifier=mod.name)
    obj.data.calc_loop_triangles()
    after += len(obj.data.loop_triangles)
print(f"Third-person prop: {before} -> {after} triangles")
bpy.ops.export_scene.gltf(filepath=str(output), export_format="GLB", export_animations=False, export_materials='EXPORT')
