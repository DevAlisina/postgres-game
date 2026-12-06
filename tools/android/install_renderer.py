"""Patch the official Godot Android Gradle template after extraction."""
from pathlib import Path
import shutil
import sys

root = Path(sys.argv[1] if len(sys.argv) > 1 else "android/build")
here = Path(__file__).resolve().parent
activity = root / "src/main/java/com/godot/game/GodotApp.java"
source = activity.read_text()
marker = "public class GodotApp extends GodotActivity {"
if "private static final String RENDERER_PREFS" not in source:
    if source.count(marker) != 1 or "getCommandLine()" in source:
        raise SystemExit("Unexpected GodotApp template; review renderer integration")
    source = source.replace(marker, marker + "\n" + (here / "renderer_activity.inc").read_text(), 1)
    activity.write_text(source)
shutil.copyfile(here / "RendererPolicy.java", activity.parent / "RendererPolicy.java")
