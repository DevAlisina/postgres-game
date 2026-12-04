"""Generate an isolated, minimal city-asset Android GPU test project."""
import argparse
import shutil
import json
import struct
import re
from pathlib import Path

PROFILES = ("forward-baseline", "forward-msaa", "forward-no-swappy",
            "forward-double-buffer", "forward-viewport", "forward-portrait",
            "forward-combined", "mobile", "compatibility")

def copy_city_samples(repo: Path, destination: Path) -> None:
    src = repo / "game/sector07"
    dst = destination / "game/sector07"
    dst.mkdir(parents=True, exist_ok=True)
    for name in ("district.glb", "district.glb.import", "night_sky.gdshader"):
        shutil.copyfile(src / name, dst / name)
    # Keep the original diagnostic conditions separate from production lighting.
    source = Path(__file__).resolve().parent
    shutil.copyfile(source / "wet_baseline.gdshader", dst / "wet_surface.gdshader")
    scene = (source / "city_baseline.tscn").read_text()
    scene = re.sub(r'^\[ext_resource type="Script"[^\n]*\]\n', "", scene, flags=re.M)
    scene = re.sub(r'^script = ExtResource\([^\n]+\)\n', "", scene, flags=re.M)
    (dst / "district.tscn").write_text(scene)
    # Keep the environment-only stage independent of heavy GLB resources.
    environment = scene.split('[node name="Sector07"', 1)[0]
    environment = re.sub(r'^\[ext_resource type="PackedScene"[^\n]*\]\n', "", environment, flags=re.M)
    environment += '[node name="NightAtmosphere" type="WorldEnvironment"]\nenvironment = SubResource("Environment_7evkw")\n'
    (dst / "environment.tscn").write_text(environment)
    # Extract the exact wet street maps, rather than invented test textures.
    with (src / "district.glb").open("rb") as stream:
        stream.read(12)
        length, _ = struct.unpack("<II", stream.read(8))
        gltf = json.loads(stream.read(length))
        length, _ = struct.unpack("<II", stream.read(8))
        buffer = stream.read(length)
    material = next(m for m in gltf["materials"] if m["name"] == "asphalt_wet")
    pbr = material["pbrMetallicRoughness"]
    for name, texture in (("albedo", pbr["baseColorTexture"]),
                          ("normal", material["normalTexture"]),
                          ("orm", pbr["metallicRoughnessTexture"])):
        image = gltf["images"][gltf["textures"][texture["index"]]["source"]]
        assert image["mimeType"] == "image/png"
        view = gltf["bufferViews"][image["bufferView"]]
        offset = view.get("byteOffset", 0)
        data = buffer[offset:offset + view["byteLength"]]
        (destination / (name + ".png")).write_bytes(data)
        if name == "albedo":
            (destination / "albedo.bin").write_bytes(data)

def prepare(destination: Path, profile: str) -> None:
    source = Path(__file__).resolve().parent
    repo = source.parent.parent
    destination.mkdir(parents=True, exist_ok=True)
    renderer = {"mobile": "mobile", "compatibility": "gl_compatibility"}.get(profile, "forward_plus")
    feature = {"mobile": "Mobile", "gl_compatibility": "GL Compatibility"}.get(renderer, "Forward Plus")
    combined = profile == "forward-combined"
    msaa = combined or profile == "forward-msaa"
    no_swappy = combined or profile == "forward-no-swappy"
    double_buffer = combined or profile == "forward-double-buffer"
    viewport = combined or profile == "forward-viewport"
    portrait = profile == "forward-portrait"
    width, height = (540, 960) if portrait else (960, 540)
    orientation = 1 if portrait else 4
    config = f'''config_version=5
[application]
config/name="GPU Diagnostics"
run/main_scene="res://diagnostic.tscn"
config/features=PackedStringArray("4.7", "{feature}")

[display]
window/size/viewport_width={width}
window/size/viewport_height={height}
window/handheld/orientation={orientation}
window/stretch/mode="{"viewport" if viewport else "disabled"}"
window/stretch/aspect="expand"
window/frame_pacing/android/enable_frame_pacing={str(not no_swappy).lower()}
window/vsync/vsync_mode=1

[input_devices]
pointing/emulate_mouse_from_touch=true

[rendering]
textures/vram_compression/import_etc2_astc=true
renderer/rendering_method="{renderer}"
renderer/rendering_method.mobile="{renderer}"
anti_aliasing/quality/msaa_2d={int(msaa)}
anti_aliasing/quality/msaa_3d={int(msaa)}
rendering_device/vsync/swapchain_image_count={2 if double_buffer else 3}
rendering_device/vsync/frame_queue_size={1 if double_buffer else 2}
scaling_3d/scale={0.5 if combined else 1.0}
lights_and_shadows/directional_shadow/size.mobile=1024

[importer_defaults]
texture={{
"compress/mode": 2,
"mipmaps/generate": true
}}
'''
    (destination / "project.godot").write_text(config)
    (destination / "profile.txt").write_text(profile + "\n")
    for name in ("diagnostic.gd", "diagnostic.tscn"):
        shutil.copyfile(source / name, destination / name)
    copy_city_samples(repo, destination)
    preset = (repo / "export_presets.cfg").read_text()
    preset = preset.replace('include_filter=""', 'include_filter="profile.txt,albedo.bin"')
    preset = preset.replace('org.loadingyard.prototype', 'org.loadingyard.gpudiagnostics')
    preset = preset.replace('package/name="Postgres Game"', 'package/name="GPU Diagnostics"')
    preset = preset.replace('build/postgres-game.apk', 'build/gpu-diagnostics.apk')
    (destination / "export_presets.cfg").write_text(preset)

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("destination", type=Path)
    parser.add_argument("profile", choices=PROFILES)
    args = parser.parse_args()
    prepare(args.destination, args.profile)
