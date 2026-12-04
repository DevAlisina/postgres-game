"""Generate an asset-free, reproducible Android local-light diagnostic."""
import argparse
import shutil
from pathlib import Path

PROFILES = {
    "forward": ("forward_plus", "Forward Plus", 512),
    "mobile": ("mobile", "Mobile", 512),
    "compatibility": ("gl_compatibility", "GL Compatibility", 512),
    "cluster32": ("forward_plus", "Forward Plus", 32),
    "cluster128": ("forward_plus", "Forward Plus", 128),
    "forward48": ("forward_plus", "Forward Plus", 512),
}

def prepare(destination: Path, profile: str) -> None:
    source = Path(__file__).resolve().parent
    renderer, feature, capacity = PROFILES[profile]
    version = "4.8" if profile == "forward48" else "4.7"
    destination.mkdir(parents=True, exist_ok=True)
    # Match the known reproducer across all profiles. Compatibility may ignore
    # RD-only settings; the report records the actual renderer and viewport.
    (destination / "project.godot").write_text(f'''config_version=5
[application]
config/name="Light Diagnostics {profile}"
run/main_scene="res://diagnostic.tscn"
config/features=PackedStringArray("{version}", "{feature}")

[display]
window/size/viewport_width=960
window/size/viewport_height=540
window/handheld/orientation=4
window/stretch/mode="viewport"
window/stretch/aspect="expand"
window/frame_pacing/android/enable_frame_pacing=false
window/vsync/vsync_mode=1

[input_devices]
pointing/emulate_mouse_from_touch=true

[rendering]
textures/vram_compression/import_etc2_astc=true
renderer/rendering_method="{renderer}"
renderer/rendering_method.mobile="{renderer}"
anti_aliasing/quality/msaa_2d=1
anti_aliasing/quality/msaa_3d=1
rendering_device/vsync/swapchain_image_count=2
rendering_device/vsync/frame_queue_size=1
scaling_3d/scale=0.5
limits/cluster_builder/max_clustered_elements={capacity}
''')
    (destination / "profile.txt").write_text(profile + "\n")
    for name in ("diagnostic.gd", "diagnostic.tscn"):
        shutil.copyfile(source / name, destination / name)
    preset = (source.parent.parent / "export_presets.cfg").read_text()
    preset = preset.replace('include_filter=""', 'include_filter="profile.txt"')
    preset = preset.replace('org.loadingyard.prototype', 'org.loadingyard.lightdiag.' + profile)
    preset = preset.replace('package/name="Postgres Game"', f'package/name="Light Diag {profile}"')
    preset = preset.replace('build/postgres-game.apk', f'build/light-{profile}.apk')
    (destination / "export_presets.cfg").write_text(preset)

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("destination", type=Path)
    parser.add_argument("profile", choices=PROFILES)
    args = parser.parse_args()
    prepare(args.destination, args.profile)
