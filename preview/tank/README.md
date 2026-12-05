# Sector 07 TX-07

Original fictional armored vehicle exterior for the game asset viewer. The GLB includes cosmetic mesh animation only, not physical simulation, functional systems or gameplay integration.

## Rigid hierarchy

- `VehicleRoot`: whole vehicle translation.
- `Chassis`: hull, wheels, tread belt and discrete decorative tread links.
- `TurretYaw`: independent upper-body visual pivot, sibling of Chassis.
- `TubeElevation`: decorative upper attachment pivot, child of TurretYaw.

The four glTF clips are Drive preview, Turret sweep, Tube tilt and Drive + turret. They return to rest at the end, and shared buffer data keeps the combined animation compact. The catalog supplies animation names for the list badge; the viewer discovers actual clips when loading any GLB. Use named pivots for cosmetic transforms in a future game scene rather than a deformable skeletal rig.

Regenerate with Blender 4.3 or newer: `blender -b --python generate.py`. Add `-- --render-preview` for an optional studio render. Validate hierarchy and clips using `godot --headless --path . --script preview/tank/test_animation.gd` from the Pages checkout root.
