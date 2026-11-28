"""Builds assets/audio from the CC0 downloads listed in AUDIO.md.

Usage: python3 tools/process_audio.py <raw_dir> assets/audio
Per sound: optional cut (start/len), optional mix of a second file, leading-silence trim (-50 dBFS),
length cap with fade-out, optional filters, mono 44.1 kHz, peak normalise, OGG Vorbis.
Loops (music, ambience, wind) get an equal-power crossfade of their tail into their head so they repeat
without a seam. Prints the byte table for AUDIO.md.
"""
import subprocess, sys, os, re, json, tempfile
import numpy as np

RAW, OUT = sys.argv[1], sys.argv[2]
os.makedirs(OUT, exist_ok=True)
SR = 44100
K = "kenney_interfaceSounds/Audio/"
RPG = "RPGsounds_Kenney/OGG/"
C0 = "100-CC0-SFX_0/"
SW = "swishes/swishes/"

# out name: dict(src, start, len, mix, mix_db, max, fade, peak, filt, pitch)
SPEC = {
    "step_concrete_1": dict(src="01-footstep.ogg", max=0.22, fade=0.08, peak=-3),
    "step_concrete_2": dict(src="02-footstep.ogg", max=0.22, fade=0.08, peak=-3),
    "step_concrete_3": dict(src="04-footstep.ogg", max=0.24, fade=0.1, peak=-3),
    "step_concrete_4": dict(src="06-footstep.ogg", max=0.22, fade=0.08, peak=-3),
    "step_metal_1": dict(src="metal_steps.ogg", start=0.31, len=0.16, max=0.16, fade=0.06, peak=-4),
    "step_metal_2": dict(src="metal_steps.ogg", start=0.61, len=0.16, max=0.16, fade=0.06, peak=-4),
    "step_metal_3": dict(src="metal_steps.ogg", start=0.89, len=0.16, max=0.16, fade=0.06, peak=-4),
    "step_wood_1": dict(src=RPG + "footstep00.ogg", max=0.24, fade=0.08, peak=-3, filt="lowpass=f=5000"),
    "step_wood_2": dict(src=RPG + "footstep02.ogg", max=0.24, fade=0.08, peak=-3, filt="lowpass=f=5000"),
    "step_wood_3": dict(src=RPG + "footstep04.ogg", max=0.24, fade=0.08, peak=-3, filt="lowpass=f=5000"),
    "step_gravel_1": dict(src=RPG + "footstep05.ogg", max=0.26, fade=0.1, peak=-3),
    "step_gravel_2": dict(src=RPG + "footstep07.ogg", max=0.26, fade=0.1, peak=-3),
    "step_gravel_3": dict(src=RPG + "footstep09.ogg", max=0.26, fade=0.1, peak=-3),
    "jump_1": dict(src="Jump_1.wav", max=0.35, fade=0.15, peak=-3),
    "jump_2": dict(src="Jump_2.wav", max=0.35, fade=0.15, peak=-3),
    "jump_3": dict(src="Jump_3.wav", max=0.35, fade=0.15, peak=-3),
    "land_soft_1": dict(src="jumpland.wav", max=0.4, fade=0.15, peak=-2),
    "land_soft_2": dict(src="jumpland.wav", mix=C0 + "hit_02.ogg", mix_db=-12, max=0.4, fade=0.15, peak=-2, pitch=0.92),
    "land_hard_1": dict(src=C0 + "slam_04.ogg", mix="jumpland.wav", mix_db=-2, max=0.5, fade=0.2, peak=-1, filt="lowpass=f=6000"),
    "roll_1": dict(src=RPG + "cloth1.ogg", mix=C0 + "hit_01.ogg", mix_db=-8, max=0.6, fade=0.25, peak=-3),
    "roll_2": dict(src=RPG + "cloth3.ogg", mix=RPG + "dropLeather.ogg", mix_db=-4, max=0.55, fade=0.22, peak=-3),
    "vault_1": dict(src=C0 + "hit_02.ogg", mix=SW + "swish-2.wav", mix_db=-6, max=0.4, fade=0.18, peak=-3, filt="lowpass=f=7000"),
    "vault_2": dict(src=RPG + "dropLeather.ogg", mix=SW + "swish-10.wav", mix_db=-6, max=0.4, fade=0.18, peak=-3),
    "vault_3": dict(src=C0 + "hit_03.ogg", mix=SW + "swish-11.wav", mix_db=-6, max=0.4, fade=0.18, peak=-3, filt="lowpass=f=6500"),
    "grab_1": dict(src=C0 + "hit_04.ogg", max=0.25, fade=0.12, peak=-3, filt="lowpass=f=6000"),
    "grab_2": dict(src=RPG + "dropLeather.ogg", max=0.3, fade=0.12, peak=-3),
    "climb_1": dict(src=RPG + "cloth4.ogg", mix=RPG + "footstep03.ogg", mix_db=-4, max=0.45, fade=0.2, peak=-3),
    "climb_2": dict(src=RPG + "clothBelt.ogg", mix=RPG + "footstep06.ogg", mix_db=-5, max=0.5, fade=0.2, peak=-3),
    "wall_step_1": dict(src="03-footstep.ogg", max=0.2, fade=0.08, peak=-4, pitch=1.08),
    "wall_step_2": dict(src="05-footstep.ogg", max=0.2, fade=0.08, peak=-4, pitch=1.08),
    "wall_step_3": dict(src=RPG + "footstep01.ogg", max=0.2, fade=0.08, peak=-4, pitch=1.1),
    "slide_1": dict(src=C0 + "noise_02.ogg", mix=RPG + "cloth2.ogg", mix_db=-3, max=0.55, fade=0.3, peak=-4, filt="lowpass=f=3500,highpass=f=180"),
    "cloth_1": dict(src=RPG + "cloth2.ogg", max=0.35, fade=0.15, peak=-4),
    "cloth_2": dict(src=RPG + "cloth3.ogg", max=0.35, fade=0.15, peak=-4),
    "cloth_3": dict(src=RPG + "cloth4.ogg", max=0.35, fade=0.15, peak=-4),
    "whoosh_1": dict(src=SW + "swish-1.wav", max=0.45, fade=0.2, peak=-4),
    "whoosh_2": dict(src=SW + "swish-12.wav", max=0.45, fade=0.2, peak=-4),
    "ui_move": dict(src=K + "select_001.ogg", max=0.1, fade=0.03, peak=-6),
    "ui_confirm": dict(src=K + "confirmation_001.ogg", max=0.35, fade=0.1, peak=-4),
    "ui_back": dict(src=K + "back_002.ogg", max=0.2, fade=0.05, peak=-4),
    "ui_denied": dict(src=K + "error_004.ogg", max=0.3, fade=0.1, peak=-5),
    "ui_toggle": dict(src=K + "switch_002.ogg", max=0.25, fade=0.08, peak=-5),
    "checkpoint": dict(src=K + "confirmation_002.ogg", max=0.6, fade=0.2, peak=-3),
    "countdown": dict(src=K + "bong_001.ogg", max=0.6, fade=0.25, peak=-4),
    "go": dict(src=K + "confirmation_003.ogg", max=0.7, fade=0.25, peak=-2),
    "finish": dict(src=K + "maximize_006.ogg", mix=K + "confirmation_004.ogg", mix_db=-2, max=1.0, fade=0.4, peak=-2),
    "medal": dict(src=K + "glass_002.ogg", max=0.6, fade=0.25, peak=-3),
    "combo": dict(src=K + "drop_002.ogg", max=0.3, fade=0.1, peak=-6),
    "record": dict(src=K + "confirmation_004.ogg", max=0.9, fade=0.3, peak=-2),
    "step_done": dict(src=K + "maximize_002.ogg", max=0.6, fade=0.2, peak=-3),
}
LOOPS = {
    "music_loop": dict(src="concrete_jungle.ogg", xfade=2.5, peak=-4, q=4),
    "amb_city": dict(src="traffic_2.ogg", xfade=3.0, peak=-8, q=2, filt="highpass=f=60"),
    "wind_loop": dict(src="wind_woosh_loop.ogg", xfade=1.5, peak=-6, q=2),
}


def ff(args):
    r = subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-y"] + args, capture_output=True, text=True)
    if r.returncode != 0:
        raise RuntimeError(r.stderr)


def decode(path, start=None, length=None):
    with tempfile.NamedTemporaryFile(suffix=".f32", delete=False) as t:
        tmp = t.name
    args = []
    if start is not None:
        args += ["-ss", str(start)]
    args += ["-i", path]
    if length is not None:
        args += ["-t", str(length)]
    ff(args + ["-ac", "1", "-ar", str(SR), "-f", "f32le", tmp])
    a = np.fromfile(tmp, dtype=np.float32)
    os.unlink(tmp)
    return a


def apply_filt(a, filt):
    with tempfile.TemporaryDirectory() as d:
        i, o = f"{d}/i.f32", f"{d}/o.f32"
        a.astype(np.float32).tofile(i)
        ff(["-f", "f32le", "-ar", str(SR), "-ac", "1", "-i", i, "-af", filt, "-f", "f32le", o])
        return np.fromfile(o, dtype=np.float32)


def trim_lead(a, db=-50.0):
    thr = 10 ** (db / 20.0)
    idx = np.argmax(np.abs(a) > thr) if np.any(np.abs(a) > thr) else 0
    return a[max(0, idx - int(0.004 * SR)):]


def encode(a, out, q):
    with tempfile.TemporaryDirectory() as d:
        i = f"{d}/i.f32"
        a.astype(np.float32).tofile(i)
        ff(["-f", "f32le", "-ar", str(SR), "-ac", "1", "-i", i, "-c:a", "libvorbis", "-q:a", str(q), out])


def norm(a, peak_db):
    p = np.max(np.abs(a)) if a.size else 0
    return a if p <= 0 else a * (10 ** (peak_db / 20.0) / p)


rows = []
for name, s in SPEC.items():
    src = os.path.join(RAW, s["src"])
    a = decode(src, s.get("start"), s.get("len"))
    if "pitch" in s:
        a = apply_filt(a, f"asetrate={int(SR * s['pitch'])},aresample={SR}")
    if "mix" in s:
        b = decode(os.path.join(RAW, s["mix"]))
        b = trim_lead(b) * (10 ** (s.get("mix_db", 0) / 20.0))
        a = trim_lead(a)
        n = max(len(a), len(b))
        a = np.pad(a, (0, n - len(a))) + np.pad(b, (0, n - len(b)))
    a = trim_lead(a)
    mx = int(s["max"] * SR)
    a = a[:mx]
    fl = min(int(s["fade"] * SR), len(a))
    if fl > 0:
        a[-fl:] *= np.linspace(1.0, 0.0, fl) ** 2
    if "filt" in s:
        a = apply_filt(a, s["filt"])
    a = norm(a, s["peak"])
    out = os.path.join(OUT, name + ".ogg")
    encode(a, out, 3)
    raw_bytes = os.path.getsize(src) + (os.path.getsize(os.path.join(RAW, s["mix"])) if "mix" in s else 0)
    rows.append((name, s["src"] + (" + " + s["mix"] if "mix" in s else ""), raw_bytes, os.path.getsize(out), len(a) / SR))

for name, s in LOOPS.items():
    src = os.path.join(RAW, s["src"])
    a = decode(src)
    if "filt" in s:
        a = apply_filt(a, s["filt"])
    x = int(s["xfade"] * SR)
    head, body, tail = a[:x], a[x:len(a) - x], a[len(a) - x:]
    t = np.linspace(0.0, 1.0, x)
    # Equal-power crossfade: the tail fades out while the head fades in, placed at the end of the body.
    seam = tail * np.cos(t * np.pi / 2) + head * np.sin(t * np.pi / 2)
    loop = np.concatenate([body, seam])
    loop = norm(loop, s["peak"])
    out = os.path.join(OUT, name + ".ogg")
    encode(loop, out, s["q"])
    rows.append((name, s["src"] + " (loop, %.1f s crossfade)" % s["xfade"], os.path.getsize(src), os.path.getsize(out), len(loop) / SR))

print("| Sound | Source | Raw bytes | Runtime bytes | Length s |")
print("| --- | --- | --- | --- | --- |")
for r in rows:
    print("| %s | %s | %d | %d | %.2f |" % r)
print("TOTAL raw %d runtime %d" % (sum(r[2] for r in rows), sum(r[3] for r in rows)))
