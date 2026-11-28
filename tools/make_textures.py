"""Builds the game's textures from ambientCG CC0 downloads (1K-JPG zips, unzipped).
Usage: python3 tools/make_textures.py <raw_tex_dir> assets/textures
Each source folder is named after its ambientCG asset id. Output: 512 px JPGs (albedo, normal GL)."""
import sys, os
from PIL import Image, ImageDraw, ImageFilter
import numpy as np

raw, out = sys.argv[1], sys.argv[2]
os.makedirs(out, exist_ok=True)
SRC = {  # game name: (ambientCG id, keep normal map)
    "concrete": ("Concrete034", True), "roof": ("Concrete047A", True), "brick": ("Bricks105", True),
    "asphalt": ("Asphalt031", True), "tiles": ("Tiles141", True), "metal": ("Metal046B", False),
    "corrugated": ("CorrugatedSteel009", True), "office": ("Facade006", False), "planks": ("Planks037A", False),
    "plaster": ("PaintedPlaster006", False),
}
def load(aid, kind):
    return Image.open(os.path.join(raw, aid, f"{aid}_1K-JPG_{kind}.jpg")).convert("RGB")
for name, (aid, nrm) in SRC.items():
    load(aid, "Color").resize((512, 512), Image.LANCZOS).save(f"{out}/{name}_albedo.jpg", quality=88)
    if nrm:
        load(aid, "NormalGL").resize((512, 512), Image.LANCZOS).save(f"{out}/{name}_normal.jpg", quality=92)

# Apartment wall: brick with two windows per tile. The tile covers 6.0 m wide x 3.2 m tall (one floor).
brick = load("Bricks105", "Color").resize((512, 512), Image.LANCZOS)
W, H = 512, 512
img = brick.copy(); d = ImageDraw.Draw(img)
def win(x0, lit):
    x1, y0, y1 = x0 + 120, 120, 400
    d.rectangle([x0 - 10, y0 - 12, x1 + 10, y1 + 10], fill=(196, 188, 176))          # stone frame
    d.rectangle([x0 - 16, y1 + 10, x1 + 16, y1 + 26], fill=(170, 162, 150))          # sill
    glass = np.zeros((y1 - y0, x1 - x0, 3), np.float32)
    g = np.linspace(0, 1, y1 - y0)[:, None, None]
    base = np.array([255, 200, 120] if lit else [60, 78, 96], np.float32)
    top = np.array([255, 226, 170] if lit else [120, 146, 170], np.float32)
    glass[:] = base * (1 - g * 0.0) * (0.75 + 0.25 * g) + top * (1 - g) * 0.25
    img.paste(Image.fromarray(np.clip(glass, 0, 255).astype(np.uint8)), (x0, y0))
    d.rectangle([x0 + 57, y0, x0 + 63, y1], fill=(210, 204, 194))                      # mullion
    d.rectangle([x0, y0 + 110, x1, y0 + 116], fill=(210, 204, 194))
win(70, False); win(322, True)
img.save(f"{out}/apartment_albedo.jpg", quality=88)
# Matching normal: brick normal with flat windows.
n = load("Bricks105", "NormalGL").resize((512, 512), Image.LANCZOS); dn = ImageDraw.Draw(n)
for x0 in (70, 322):
    dn.rectangle([x0 - 16, 108, x0 + 136, 436], fill=(128, 128, 255))
n.save(f"{out}/apartment_normal.jpg", quality=92)
print("ok", sorted(os.listdir(out)))
