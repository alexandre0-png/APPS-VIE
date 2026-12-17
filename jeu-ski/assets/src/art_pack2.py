# Assemble les visuels de présentation v2 depuis les rendus keyart2 (sans texte). Roblox plafonne les images à 1024 px.
# Usage : python3 art_pack2.py <rendus> <sortie>
import sys, os
from PIL import Image
SRC, OUT = sys.argv[1], sys.argv[2]; os.makedirs(OUT, exist_ok=True)
def L(n): return Image.open(os.path.join(SRC, n + ".png")).convert("RGB")
def has(n): return os.path.exists(os.path.join(SRC, n + ".png"))
def clip(v, a, b): return max(a, min(b, v))
def crop(im, fx, fy, ratio, scale=1.0):
    W, H = im.size; w = int(min(W, H * ratio) * scale); h = int(w / ratio); x = int(clip(fx * W - w / 2, 0, W - w)); y = int(clip(fy * H - h / 2, 0, H - h)); return im.crop((x, y, x + w, y + h))
def grad_bottom(im, strength=170, start=0.45):
    W, H = im.size; g = Image.new("L", (1, H)); px = g.load()
    for y in range(H): t = max(0.0, (y / H - start) / (1 - start)); px[0, y] = int(strength * t * t)
    g = g.resize((W, H)); dark = Image.new("RGB", (W, H), (8, 22, 52)); im = im.copy(); im.paste(dark, (0, 0), g); return im
def save(im, name, size): im.resize(size, Image.LANCZOS).save(os.path.join(OUT, name + ".png"), optimize=True)
# fonds plein écran 16:9 (1024x576)
if has("hero_day"): save(grad_bottom(L("hero_day"), 150), "loading_bg", (1024, 576))
if has("hero_sunset"): save(L("hero_sunset"), "home_bg", (1024, 576))
for n in ("hero_day", "hero_sunset", "hero_night", "village_day", "village_night", "piste_day"):
    if has(n): save(L(n), "art_" + n, (1024, 576))
# bannières 5:1 (1024x205), zone sûre centrale
B = {"shop": ("village_night", .5, .62), "season": ("hero_sunset", .5, .55), "events": ("hero_night", .5, .55), "missions": ("piste_day", .5, .6), "boards": ("village_day", .5, .6)}
for k, (src, fx, fy) in B.items():
    if has(src): save(grad_bottom(crop(L(src), fx, fy, 5.0), 120, 0.55), "banner_" + k, (1024, 205))
# icône du jeu carrée avec logo
if has("hero_sunset"):
    ic = grad_bottom(crop(L("hero_sunset"), .5, .6, 1.0, .9).resize((512, 512), Image.LANCZOS), 200)
    lp = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "ui", "logo.png")
    if os.path.exists(lp):
        logo = Image.open(lp).convert("RGBA"); lw = 440; logo = logo.resize((lw, int(lw * logo.height / logo.width)), Image.LANCZOS)
        ic = ic.convert("RGBA"); ic.alpha_composite(logo, ((512 - lw) // 2, 512 - logo.height - 20)); ic = ic.convert("RGB")
    ic.save(os.path.join(OUT, "game_icon.png"), optimize=True)
print(sorted(os.listdir(OUT)))
