# ART.md

## Direction

Stylized-realistic city in late-afternoon light: photo textures (CC0) on simple, readable block geometry,
warm sun, cool fog, one bright orange runner with cyan accents who reads against the grey-brown city.
Orange marks (stripes on walls, edges) show where a wall run or a ledge grab is meant to happen.

## Character (stand-in)

`scripts/player/rig.gd` builds the runner from primitive meshes (capsules, spheres, boxes) placed on a
skeleton that is solved every frame with two-bone IK. It is a stand-in for a skinned character model:
the animation code only produces joint targets (`Pose`), so a skinned model can replace the meshes
without changing the animator.

| Part | Mesh | Notes |
| --- | --- | --- |
| Limbs | 8 capsules (10 radial segments, 3 rings) | thigh 0.45 m, shin 0.44 m, upper arm 0.29 m, forearm 0.27 m |
| Torso | 3 flattened capsules + accent stripe box | hoodie |
| Head | sphere + hair cap + hood + headphones | headphones in the accent colour are the runner's hook |
| Joints | 6 spheres (knees, elbows, shoulders) | hide seams between segments |
| Feet | 2 shoe boxes + 2 sole boxes | pitched by the pose's toe angle |
| Contact shadow | 1 quad, generated radial texture | fades with height above ground |

About 3,000 triangles and 37 draw calls. Three outfits are defined (ember, teal, violet); the save keeps
the choice (only ember is selectable in the UI so far). Height 1.78 m, capsule radius 0.3 m.

## City

Built in code (`scripts/world/city.gd`) from boxes with metre-scale UVs, merged into one mesh per
48 m chunk and material (`scripts/world/geo.gd`). Small props are a separate layer with a draw distance
set by the graphics preset (70 / 110 / 160 m). Side faces near the ground get a darkened vertex row as a
cheap contact-occlusion band; building tints come from vertex colours so one material serves many
buildings. No lightmaps are baked.

## Textures

All from ambientCG.com (CC0), 1K-JPG downloads resized to 512 px by `tools/make_textures.py`; the game
imports them VRAM-compressed (ETC2/ASTC on Android). Colour maps are sRGB, normal maps are OpenGL-style
(`NormalGL`) and linear.

| Game texture | ambientCG asset | Maps | Tile size in game |
| --- | --- | --- | --- |
| concrete | Concrete034 | colour, normal | 3 m |
| roof | Concrete047A | colour, normal | 4 m |
| brick | Bricks105 | colour, normal | 2.6 m |
| asphalt | Asphalt031 | colour, normal | 6 m |
| sidewalk | Tiles141 | colour, normal | 2.4 m |
| metal | Metal046B | colour | 2 m |
| corrugated | CorrugatedSteel009 | colour, normal | 2.5 m |
| office | Facade006 | colour | 10 x 11 m, whole tiles per face |
| planks | Planks037A | colour | 2 m |
| plaster | PaintedPlaster006 | colour | 3 m |
| apartment | generated: Bricks105 plus two windows (one lit) | colour, normal | 6 x 3.2 m (one floor), whole tiles per face |

18 files, 1.1 MB on disk. Normal maps switch off on the Low preset.

## UI

Code-built theme (`scripts/ui/ui_kit.gd`): skewed button styles, framed panels with an orange accent,
Barlow Condensed (SIL OFL 1.1, bundled in `assets/fonts/` with its licence). Medal marks are drawn with a
letter and ring count so they never rely on colour alone. This theme is a stand-in for a painted UI kit.

## Icon

`assets/icon.png` (512 px): two slanted stripes and "ZPK", drawn by script. A stand-in for painted key art.

## Stand-ins to replace

- Character: segmented primitive rig instead of a skinned, textured model.
- UI kit: StyleBox theme instead of painted 9-slice frames.
- Icon / store art: script-drawn.
- Skyline: untextured-shape boxes with the facade textures, no silhouette variety (no roof shapes).
