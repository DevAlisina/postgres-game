# Postgres Game

A small first-person 3D Android prototype made with Godot 4.4.1 and the Compatibility renderer. The test map has a covered warehouse, an open loading yard and a raised dock with a walkable ramp.

Open `project.godot` in Godot and run the main scene. On desktop, click to capture the mouse, use WASD to move, and press Esc to release the mouse. On Android, drag the left half of the screen to move and the right half to look around. Both gestures work together.

## Android builds

Every branch push on GitHub runs the Android APK workflow. A successful build creates a prerelease for that commit with `postgres-game.apk` attached. The APK targets API 34, supports Android 6 (API 23) and newer, and contains ARMv7 and ARM64 builds. The device needs OpenGL ES 3.0.

Each CI build uses a fresh debug signing key. To install a newer prerelease over a previous CI build, uninstall the old APK first.

The expanded map includes an annex with a walkable staircase and balcony, a lit service tunnel, and landscaped islands. Landscape rendering expands to fill wide displays. Camera sway and step motion follow actual ground speed.

## Texture sources

- Poly Haven (CC0): [concrete](https://polyhaven.com/a/concrete_wall_008), [asphalt](https://polyhaven.com/a/asphalt_02), and [rock](https://polyhaven.com/a/rock_boulder_dry).
- Poly Haven (CC0): [brick](https://polyhaven.com/a/brick_wall_001), [grass](https://polyhaven.com/a/grass_path_2), and [wood](https://polyhaven.com/a/wood_planks_dirt).

The service garage, electrical room and annex connect through the underground shelter.
Aim at a nearby door and tap **Open door** or **Close door**. On desktop use **E**.
Look down to see the worker's clothing and footsteps animate as you walk.

Additional textures are from Poly Haven (CC0): [cobblestones](https://polyhaven.com/a/cobblestone_floor_08), [metal](https://polyhaven.com/a/metal_plate), [denim](https://polyhaven.com/a/denim_fabric_03), and [leather](https://polyhaven.com/a/brown_leather).
The sample prints use Unsplash photos [Mountains](https://images.unsplash.com/photo-1464822759023-fed622ff2c3b), [Forest](https://images.unsplash.com/photo-1473448912268-2022ce9509d8), and [Sky](https://images.unsplash.com/photo-1519608487953-e999c86e7455).
