# Zparkour

A third-person 3D freerunning game for Android, made in Godot 4.4. Run, vault, climb, wall-run,
slide and roll through a compact city district. Free roam, three timed challenges, and an interactive
tutorial.

![](assets/icon.png)

## Play

- **Play**: the tutorial the first time, then the next challenge without a medal, then free roam.
- **Free Roam**: the whole district. Chained moves build a flow score.
- **Challenges**: Rooftop Run, Alley Cat, Skyline Dash, with checkpoints, a timer and medals.
  Bronze unlocks the next one.

### Controls

| | Touch | Keyboard | Gamepad |
| --- | --- | --- | --- |
| Move | left side: floating stick | WASD / arrows | left stick |
| Camera | drag on the right side | mouse (click to capture), IJKL | right stick |
| Jump (also climbs, wall-jumps) | JUMP | Space | A |
| Parkour (vault, grab, climb up) | PARKOUR (lights up and names the move) | E / F | X / RB |
| Slide / roll / drop | SLIDE | C / Ctrl | B |
| Sprint | RUN (toggle) or push the stick fully | Shift | L3 / LB |
| Pause | top-right button | Esc / P | Start |

Every keyboard key can be rebound in Settings > Controls. "Auto parkour" (on by default) vaults low walls
and grabs ledges just by running at them.

## Build

### Requirements

- Godot 4.4.1 (standard build) and its export templates (`Godot_v4.4.1-stable_export_templates.tpz`,
  installed to `~/.local/share/godot/export_templates/4.4.1.stable/`).
- Android SDK with `platform-tools`, `build-tools;34.0.0`, `platforms;android-34`.
- JDK 17 or newer.
- A debug keystore:
  `keytool -genkeypair -keystore ~/.android/debug.keystore -storepass android -alias androiddebugkey -keypass android -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Android Debug,O=Android,C=US"`

Point Godot at them (Editor Settings > Export > Android, or `~/.config/godot/editor_settings-4.4.tres`):

```
export/android/android_sdk_path = "/path/to/android-sdk"
export/android/java_sdk_path = "/path/to/jdk"
export/android/debug_keystore = "/home/you/.android/debug.keystore"
export/android/debug_keystore_user = "androiddebugkey"
export/android/debug_keystore_pass = "android"
```

### Debug APK

```
godot --headless --path . --import
godot --headless --path . --export-debug Android build/zparkour-debug.apk
adb install -r build/zparkour-debug.apk
```

The preset (`export_presets.cfg`) builds arm64-v8a and armeabi-v7a, landscape, immersive, no
permissions, min SDK 21, target SDK 34. The debug APK built here is 59.8 MB.

For a release build, create your own keystore, set it under Export > Android > Keystore > Release, and use
`--export-release`. For a Play Store AAB, enable `gradle_build/use_gradle_build` and install the Android
build template from the editor (Project > Install Android Build Template).

### Run on desktop

`godot --path .` (or open the folder in the Godot editor and press F5). Desktop builds use the same
project; touch controls appear on the first touch.

## Tests

```
godot --headless --fixed-fps 60 --path . res://tests/traversal_test.tscn   # 29 traversal checks
godot --headless --path . res://tests/verify.tscn                          # 96 rule checks
godot --headless --fixed-fps 60 --path . res://tests/route_bot.tscn        # bot finishes all 3 challenges
xvfb-run godot --path . --resolution 1280x720 -- --tour --shots=/tmp/shots # screenshot walk (add --touch)
```

Each exits with code 0 on success. Details and the latest results are in [SPEC.md](SPEC.md).

## Project layout

```
scenes/main.tscn        entry scene (everything else is built in code)
scripts/core/           settings, save, input, audio, shared state (autoloads)
scripts/world/          city builder and mesh batcher
scripts/player/         runner controller, pose, rig + IK, animator
scripts/game/           boot and flow, camera, modes, courses, flow score, dust
scripts/ui/             theme, menus, HUD, touch controls
assets/                 textures, sounds, fonts, icon
tools/                  scripts that rebuild textures and sounds from the CC0 downloads
tests/                  checks, bots, screenshot and animation tours
```

## Credits and licences

Textures: ambientCG (CC0). Sounds and music: OpenGameArt contributors (CC0), listed in
[AUDIO.md](AUDIO.md). Font: Barlow Condensed (SIL OFL 1.1, `assets/fonts/OFL.txt`). Engine: Godot (MIT).
Art notes and stand-ins: [ART.md](ART.md).

## Known limitations

- Not yet run on a physical Android device: performance on real phones is unmeasured.
- The runner is a procedurally animated segmented rig (a stand-in for a skinned character model).
- See SPEC.md "Not done or not verified" for the full list.
