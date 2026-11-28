# SPEC.md

Design numbers and the reasoning behind them. Code is the source of truth; this file explains it.

## Engine and structure

- Godot 4.4.1, Mobile renderer (Vulkan, falls back to OpenGL ES 3 where Vulkan is missing), Jolt physics.
- Fixed physics step 60 Hz with physics interpolation; the runner simulates on the step, the rig and
  camera draw from the interpolated transform every frame (smooth at 30, 60, 90, 120 Hz).
- Everything is built in code from small scripts:
  - `scripts/core/` settings (`user://settings.cfg`), versioned save (`user://save.json` + `.bak`),
    one input layer for touch/keyboard/pad, audio mixer, shared state.
  - `scripts/world/` the city (`city.gd`) and the box batcher (`geo.gd`).
  - `scripts/player/` controller (`runner.gd`), pose (`pose.gd`), rig + IK (`rig.gd`), animator (`animator.gd`).
  - `scripts/game/` boot and flow (`main.gd`), camera, modes (`run_ctrl.gd`), flow score, courses, dust.
  - `scripts/ui/` theme, menus, HUD, touch controls.

## Movement (runner.gd)

| Quantity | Value | Why |
| --- | --- | --- |
| Gravity | 24 m/s², x1.1 when falling | snappier arcs than 9.8 without floatiness |
| Jump speed | 7.6 m/s | apex 1.27 m (measured), airtime ~0.62 s |
| Walk / jog / sprint | 2.2 / 5.2 / 8.2 m/s | sprint builds over 1.3 s of sprinting (momentum `charge`) |
| Running jump distance | ~5 m flat at full sprint | gaps on routes are 2.5-4 m |
| Ground accel | 16 m/s² to jog, 6.5 above | quick start, earned top speed |
| Turn rate | 14 rad/s standing -> 4.4 rad/s at sprint | wide arcs at speed; a >140° reversal above 5 m/s skids |
| Air control | 7.5 m/s², never faster than take-off speed | steer, not fly |
| Coyote time / jump buffer | 0.12 s / 0.15 s | forgiving edges and early presses |
| Balance | beams tagged narrow cap speed at 2.4 m/s, ease you to the centre line | |
| Step-up | obstacles up to 0.42 m are stepped over automatically | curbs, low steps |

## Traversal ranges

| Move | Trigger | Range |
| --- | --- | --- |
| Vault | run at it (auto) or JUMP/PARKOUR | height 0.42-1.35 m, thickness <= 1.7 m (2.4 m at >= 5.5 m/s), clear landing |
| Vault kinds | by speed and shape | kong (deep or fast), speed (>= 5.6 m/s), lazy (slower), step (<= 0.7 m) |
| Mantle | JUMP at a wall, or auto for deep low boxes | top 0.42-2.45 m above the feet, standing room on top |
| Run up a wall | JUMP close to a tall wall, facing it | rises ~1.9 m, then grabs a ledge in reach |
| Ledge grab | in the air moving toward the wall (auto) or PARKOUR | top 1.2-2.4 m above the feet (lower tops mantle straight away) |
| Hang | after a grab | shimmy 1.3 m/s along the ledge while it continues; JUMP climbs; stick away + JUMP kicks off; SLIDE drops |
| Wall run | airborne next to a wall, >= 4.4 m/s, moving along it | up to 1.35 s; gravity x0.34; JUMP kicks off at an angle |
| Wall jump | JUMP facing a wall in the air | 5.4 m/s away + 7.2 m/s up (climbs a 2.4 m shaft) |
| Slide | SLIDE at >= 3.4 m/s | +0.8 m/s, 0.35-1.15 s, 0.9 m tall capsule; JUMP from a slide adds 0.6 m/s |
| Roll | SLIDE within 0.5 s before a landing >= 11 m/s (~2.5 m drop) | keeps 92% of speed, min 4 m/s |
| Hard landing | landing >= 11 m/s without a roll | 0.42 s, speed x0.25, chain lost |
| Bail | landing >= 17 m/s without a roll | 1.15 s down and up |
| Wipeout | landing >= 25.5 m/s (~12 m drop), or falling out of the world | fade and respawn |

Path moves (vault, mantle, climb-up) check their path with shape queries before they start, then move
the body along it; momentum is carried out of vaults (x0.96, kong x1.04) and mantles (x0.55).

## Animation (animator.gd, rig.gd)

- One pose generator per state; a state change cross-fades 0.07-0.16 s from a snapshot of the last pose.
- Locomotion: cadence 0.8-1.52 Hz by speed; the stance foot moves back at exactly the ground speed
  (stance fraction = stance travel x cadence / speed), so feet stay planted. Walk <-> run blend by speed;
  hip bob, pelvis twist, counter-rotating chest, arm swing that rises to chest height at a sprint.
- Lean into speed and acceleration, bank into turns; reduce-motion halves it.
- Landing dip: a damped spring on hip height scaled by impact.
- IK: two-bone legs and arms; feet fitted to the ground (curbs, ramps); hands placed on ledges, vault
  tops and the hang edge in world space.
- Footsteps fire on the frame a foot touches down (surface from the floor collider: concrete, metal,
  wood, gravel); wall runs and wall climbs step on the wall.
- Idle: breathing, weight shifts, looking around, three idle variants.

## Camera (cam_rig.gd)

Orbit at 4.4 m (3-6.5 setting), pivot 1.45 m above the feet, smoothing `1 - exp(-k dt)` (k = 16
horizontal, 10 vertical, 4.5-16 in the air by fall speed), sphere cast pulls the camera in (fast in,
slow out), FOV +7° at sprint and +3° on walls, lean up to 2.6° in fast turns, shake only on heavy
landings (setting 0-100%). Optional auto-align behind the run after 1.2 s without camera input.
Hanging raises the pivot and pulls back 0.7 m to show the ledge.

## Scoring (flow.gd)

Moves add points (kong 150, wall jump 120, speed vault 120, roll 100, long jump 100, wall run 90 + 45/s,
precision 80, ...). A move repeated within the same chain is worth `1 / (1 + 0.6 n)`. The multiplier
rises by 0.5 every 3 moves up to x5. Speed above 6 m/s trickles points and keeps the chain alive. The
chain banks after 2.6 s without a move; a hard landing, bail or wipeout loses the unbanked chain only.

## Challenges and medals

Three routes with checkpoints on real surfaces (`courses.gd`); checkpoint radius 2.6 m. Medal times
come from the route bot (`tests/route_bot.gd`), which runs every course with the real controller:

| Course | Bot time | Gold (x1.12) | Silver (x1.4) | Bronze (x1.9) |
| --- | --- | --- | --- | --- |
| Rooftop Run | 22.53 s | 25.0 | 31.5 | 43.0 |
| Alley Cat | 19.22 s | 21.5 | 27.0 | 36.5 |
| Skyline Dash | 29.32 s | 33.0 | 41.0 | 56.0 |

Bronze on a course unlocks the next one.

## Graphics presets

| | Low | Medium | High |
| --- | --- | --- | --- |
| Sun shadows | off (contact blob only) | 1 split, 40 m | 2 splits, 70 m |
| MSAA | off | off | 2x |
| Glow | off | off | on |
| Normal maps | off | on | on |
| Prop draw distance | 70 m | 110 m | 160 m |
| Dust particles | x0.5 | x1 | x1.2 |

Render scale 50-100% (default 85%) and a 30/60 fps cap in settings.

Measured in the busiest views (desktop software renderer, 1280x720; draw calls and triangles do not
depend on the GPU): Low 125-157 draw calls, 9-12k triangles; Medium 192-235, 15-22k; High 213-280,
22-26k. Texture memory 86-101 MB reported by the software renderer (uncompressed textures on desktop).

## Tests

| Command | What it checks | Last result |
| --- | --- | --- |
| `godot --headless --fixed-fps 60 --path . res://tests/traversal_test.tscn` | 29 movement/traversal checks on purpose-built obstacles | 29/29 |
| `godot --headless --path . res://tests/verify.tscn` | 96 checks: settings validation, save migration and recovery, scoring, medals, input maths, rebinding, every checkpoint on a floor | 96/96 |
| `godot --headless --fixed-fps 60 --path . res://tests/route_bot.tscn` | the bot finishes all three challenges | 3/3 |
| traversal `--only=jump_height` at `--fixed-fps 30 / 60 / 144` | same jump apex at any frame rate | 1.267 m at all three |
| `xvfb-run godot --path . --resolution 1280x720 -- --tour --shots=DIR` (`--touch` for the touch HUD) | walks every screen and mode, saves screenshots, 0 script errors | 16 screens, 0 errors at 1280x720 and 1688x780 |
| `xvfb-run godot --path . --resolution 300x360 --fixed-fps 30 res://tests/anim_strip.tscn -- --out=DIR` | frame strips of every move for review by eye | reviewed |
| `xvfb-run godot --path . res://tests/perf_probe.tscn` | draw calls / triangles per preset | see above |

## Not done or not verified

- Not run on a physical Android phone: frame time, touch feel and thermals on real hardware are unmeasured.
- Character is a primitive segmented rig, not a skinned model (see ART.md).
- No in-game error card: GDScript has no global exception hook; errors abort only the failing function.
- Controller rumble, pad rebinding UI and per-language text are not implemented.
- First-time coach cards exist only as the tutorial; later moves are not introduced with cards.
- Outfit choice is stored but not selectable in the UI.
