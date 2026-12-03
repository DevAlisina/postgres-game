# Postgres Game

A small first-person 3D Android prototype made with Godot 4.4.1 and the Compatibility renderer. The test map has a covered warehouse, an open loading yard and a raised dock with a walkable ramp.

Open `project.godot` in Godot and run the main scene. On desktop, click to capture the mouse, use WASD to move, and press Esc to release the mouse. On Android, drag the left half of the screen to move and the right half to look around. Both gestures work together.

## Android builds

Every branch push on GitHub runs the Android APK workflow. A successful build creates a prerelease for that commit with `postgres-game.apk` attached. The APK targets API 34, supports Android 6 (API 23) and newer, and contains ARMv7 and ARM64 builds. The device needs OpenGL ES 3.0.

Each CI build uses a fresh debug signing key. To install a newer prerelease over a previous CI build, uninstall the old APK first.
