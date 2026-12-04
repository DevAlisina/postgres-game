"""Generate an isolated, asset-free Android GPU test project."""
import argparse
import shutil
from pathlib import Path

PROFILES = ("forward-baseline", "forward-msaa", "forward-no-swappy",
            "forward-double-buffer", "forward-viewport", "forward-portrait",
            "forward-combined", "mobile", "compatibility")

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

[rendering]
# Android export requires ETC2/ASTC even for projects without imported textures.
textures/vram_compression/import_etc2_astc=true
renderer/rendering_method="{renderer}"
renderer/rendering_method.mobile="{renderer}"
anti_aliasing/quality/msaa_2d={int(msaa)}
anti_aliasing/quality/msaa_3d={int(msaa)}
rendering_device/vsync/swapchain_image_count={2 if double_buffer else 3}
rendering_device/vsync/frame_queue_size={1 if double_buffer else 2}
scaling_3d/scale={0.5 if combined else 1.0}
'''
    (destination / "project.godot").write_text(config)
    (destination / "profile.txt").write_text(profile + "\n")
    for name in ("diagnostic.gd", "diagnostic.tscn"):
        shutil.copyfile(source / name, destination / name)
    preset = (repo / "export_presets.cfg").read_text()
    preset = preset.replace('include_filter=""', 'include_filter="profile.txt"')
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
