# AUDIO.md

Every sound is a real recording under CC0 (public domain) from OpenGameArt.org, processed by
`tools/process_audio.py` (re-run it on the raw downloads to rebuild `assets/audio/`).

Processing per sound: optional cut, optional layer of a second recording, leading silence below -50 dBFS
removed, length capped with a squared fade-out, optional filter, mono 44.1 kHz, peak-normalised, OGG Vorbis
(q3 effects, q2 to q4 for loops). Loops (music, city ambience, wind) get an equal-power crossfade of their
tail into their head so they repeat without a seam.

At runtime (`scripts/core/audio.gd`): 2-4 variants per action picked at random with ±6% pitch jitter, a
global limit of 14 voices (the oldest is stolen), a per-sound rate limit, separate Music / SFX / Ambience
buses with their own sliders, wind that rises with running speed, music and ambience ducked under menus,
and everything muted while the app is in the background.

## Sources

| Pack (OpenGameArt page) | Submitted by | Licence | Used for |
| --- | --- | --- | --- |
| footsteps-0 ("Footsteps") | GboxMikeFozzy | CC0 | concrete steps, wall-run steps |
| metal-footsteps-on-concrete | Thimras | CC0 | metal steps (cut from one take) |
| 50-rpg-sound-effects (Kenney RPG Audio) | Kenney | CC0 | wood and gravel steps, cloth, leather drops |
| 100-cc0-sfx | rubberduck | CC0 | hand slaps, slams, hits, slide noise |
| jump-landing | Macro | CC0 | jump efforts |
| jump-landing-sound | qubodup | CC0 | landings |
| swishes-sound-pack | artisticdude | CC0 | whooshes on vaults and kicks |
| wind-whoosh-loop | SketchMan3 | CC0 | speed wind loop |
| interface-sounds (Kenney Interface Sounds) | Kenney | CC0 | every UI and HUD sound |
| high-traffic-road-sounds ("gatve Varniu 2") | IgnasD | CC0 | city ambience bed |
| concrete-jungle | EZduzziteh | CC0 | music loop |

## Files (new for this project; none reused from elsewhere)

| Sound | Source | Raw bytes | Runtime bytes | Length s |
| --- | --- | --- | --- | --- |
| step_concrete_1 | 01-footstep.ogg | 9715 | 5214 | 0.15 |
| step_concrete_2 | 02-footstep.ogg | 10531 | 5408 | 0.17 |
| step_concrete_3 | 04-footstep.ogg | 13771 | 5804 | 0.24 |
| step_concrete_4 | 06-footstep.ogg | 11329 | 5403 | 0.22 |
| step_metal_1 | metal_steps.ogg | 189965 | 4759 | 0.14 |
| step_metal_2 | metal_steps.ogg | 189965 | 4569 | 0.14 |
| step_metal_3 | metal_steps.ogg | 189965 | 4734 | 0.14 |
| step_wood_1 | RPGsounds_Kenney/OGG/footstep00.ogg | 9475 | 5150 | 0.24 |
| step_wood_2 | RPGsounds_Kenney/OGG/footstep02.ogg | 9528 | 5213 | 0.24 |
| step_wood_3 | RPGsounds_Kenney/OGG/footstep04.ogg | 11303 | 5610 | 0.24 |
| step_gravel_1 | RPGsounds_Kenney/OGG/footstep05.ogg | 10288 | 5981 | 0.26 |
| step_gravel_2 | RPGsounds_Kenney/OGG/footstep07.ogg | 10264 | 5790 | 0.26 |
| step_gravel_3 | RPGsounds_Kenney/OGG/footstep09.ogg | 9356 | 5519 | 0.22 |
| jump_1 | Jump_1.wav | 103368 | 6390 | 0.35 |
| jump_2 | Jump_2.wav | 98696 | 6564 | 0.35 |
| jump_3 | Jump_3.wav | 119860 | 6324 | 0.35 |
| land_soft_1 | jumpland.wav | 39250 | 6904 | 0.40 |
| land_soft_2 | jumpland.wav + 100-CC0-SFX_0/hit_02.ogg | 56426 | 6918 | 0.40 |
| land_hard_1 | 100-CC0-SFX_0/slam_04.ogg + jumpland.wav | 55801 | 6558 | 0.41 |
| roll_1 | RPGsounds_Kenney/OGG/cloth1.ogg + 100-CC0-SFX_0/hit_01.ogg | 31270 | 8457 | 0.60 |
| roll_2 | RPGsounds_Kenney/OGG/cloth3.ogg + RPGsounds_Kenney/OGG/dropLeather.ogg | 24127 | 6941 | 0.47 |
| vault_1 | 100-CC0-SFX_0/hit_02.ogg + swishes/swishes/swish-2.wav | 43312 | 5591 | 0.31 |
| vault_2 | RPGsounds_Kenney/OGG/dropLeather.ogg + swishes/swishes/swish-10.wav | 45557 | 6304 | 0.40 |
| vault_3 | 100-CC0-SFX_0/hit_03.ogg + swishes/swishes/swish-11.wav | 48989 | 5962 | 0.40 |
| grab_1 | 100-CC0-SFX_0/hit_04.ogg | 22089 | 5108 | 0.25 |
| grab_2 | RPGsounds_Kenney/OGG/dropLeather.ogg | 11695 | 5763 | 0.30 |
| climb_1 | RPGsounds_Kenney/OGG/cloth4.ogg + RPGsounds_Kenney/OGG/footstep03.ogg | 21602 | 6759 | 0.38 |
| climb_2 | RPGsounds_Kenney/OGG/clothBelt.ogg + RPGsounds_Kenney/OGG/footstep06.ogg | 31376 | 8586 | 0.50 |
| wall_step_1 | 03-footstep.ogg | 14136 | 5456 | 0.20 |
| wall_step_2 | 05-footstep.ogg | 13595 | 5343 | 0.20 |
| wall_step_3 | RPGsounds_Kenney/OGG/footstep01.ogg | 9900 | 5053 | 0.20 |
| slide_1 | 100-CC0-SFX_0/noise_02.ogg + RPGsounds_Kenney/OGG/cloth2.ogg | 41648 | 7927 | 0.51 |
| cloth_1 | RPGsounds_Kenney/OGG/cloth2.ogg | 11787 | 6452 | 0.35 |
| cloth_2 | RPGsounds_Kenney/OGG/cloth3.ogg | 12432 | 6320 | 0.35 |
| cloth_3 | RPGsounds_Kenney/OGG/cloth4.ogg | 11043 | 6476 | 0.35 |
| whoosh_1 | swishes/swishes/swish-1.wav | 34138 | 4490 | 0.11 |
| whoosh_2 | swishes/swishes/swish-12.wav | 20892 | 4139 | 0.07 |
| ui_move | kenney_interfaceSounds/Audio/select_001.ogg | 5468 | 3837 | 0.04 |
| ui_confirm | kenney_interfaceSounds/Audio/confirmation_001.ogg | 8968 | 4312 | 0.29 |
| ui_back | kenney_interfaceSounds/Audio/back_002.ogg | 7029 | 4392 | 0.09 |
| ui_denied | kenney_interfaceSounds/Audio/error_004.ogg | 6393 | 4415 | 0.10 |
| ui_toggle | kenney_interfaceSounds/Audio/switch_002.ogg | 7097 | 4314 | 0.25 |
| checkpoint | kenney_interfaceSounds/Audio/confirmation_002.ogg | 14169 | 6041 | 0.54 |
| countdown | kenney_interfaceSounds/Audio/bong_001.ogg | 4848 | 3652 | 0.12 |
| go | kenney_interfaceSounds/Audio/confirmation_003.ogg | 9535 | 4832 | 0.32 |
| finish | kenney_interfaceSounds/Audio/maximize_006.ogg + kenney_interfaceSounds/Audio/confirmation_004.ogg | 24009 | 5266 | 0.49 |
| medal | kenney_interfaceSounds/Audio/glass_002.ogg | 4917 | 3711 | 0.12 |
| combo | kenney_interfaceSounds/Audio/drop_002.ogg | 6411 | 4241 | 0.19 |
| record | kenney_interfaceSounds/Audio/confirmation_004.ogg | 12391 | 5131 | 0.49 |
| step_done | kenney_interfaceSounds/Audio/maximize_002.ogg | 9915 | 4693 | 0.26 |
| music_loop | concrete_jungle.ogg (loop, 2.5 s crossfade) | 966360 | 391927 | 48.35 |
| amb_city | traffic_2.ogg (loop, 3.0 s crossfade) | 558092 | 445735 | 56.59 |
| wind_loop | wind_woosh_loop.ogg (loop, 1.5 s crossfade) | 251584 | 26462 | 4.46 |
TOTAL raw 3495630 runtime 1142900

Total: 3.50 MB of source files -> 1.14 MB at runtime (53 files).

## Stand-ins

- `slide_1` is a filtered noise recording layered with cloth: it reads as a scrape but is not a real
  shoe-on-concrete slide. Replace with a recorded slide when one is available.
- Wood and gravel footsteps come from Kenney's RPG boot steps (filtered): passable, not surface-true.
- The music is one 48 s CC0 track looped with a crossfade; there is no loop point inside it (the loop
  finder found no repeating section above 0.19 similarity), so the seam is a blend, not a musical repeat.
