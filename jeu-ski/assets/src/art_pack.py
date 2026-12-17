# Assemble les visuels de présentation (rendus Blender) : héros, bandeaux par écran, écran de chargement, icône du jeu. Usage : python3 art_pack.py <rendus> <sortie>
import sys, os
from PIL import Image, ImageDraw, ImageFilter
SRC, OUT = sys.argv[1], sys.argv[2]; os.makedirs(OUT, exist_ok=True)
def L(n): return Image.open(os.path.join(SRC, n + ".png")).convert("RGB")
def crop(im, fx, fy, ratio, scale=1.0):
    W, H = im.size; w = int(min(W, H * ratio) * scale); h = int(w / ratio); x = int(np_clip(fx * W - w / 2, 0, W - w)); y = int(np_clip(fy * H - h / 2, 0, H - h)); return im.crop((x, y, x + w, y + h))
def np_clip(v, a, b): return max(a, min(b, v))
def grad_bottom(im, strength=170):
    W, H = im.size; g = Image.new("L", (1, H)); px = g.load()
    for y in range(H): t = max(0.0, (y / H - 0.45) / 0.55); px[0, y] = int(strength * t * t)
    g = g.resize((W, H)); dark = Image.new("RGB", (W, H), (8, 22, 52)); im = im.copy(); im.paste(dark, (0, 0), g); return im
HERO = ["hero_day", "hero_sunset", "hero_night", "village_night", "piste_day", "lift_day"]
for n in HERO:
    if os.path.exists(os.path.join(SRC, n + ".png")): L(n).save(os.path.join(OUT, n + ".png"), optimize=True)
B = {"play": ("hero_day", .5, .62, 1.0), "map": ("piste_day", .5, .55, 1.0), "missions": ("lift_day", .5, .5, 1.0), "boards": ("hero_sunset", .5, .35, 1.0), "events": ("hero_night", .5, .5, 1.0),
     "equipment": ("piste_day", .3, .6, .8), "season": ("hero_sunset", .7, .5, .8), "shop": ("village_night", .5, .55, 1.0), "profile": ("hero_day", .5, .3, .9), "settings": ("hero_night", .3, .4, .8)}
for k, (src, fx, fy, sc) in B.items():
    if not os.path.exists(os.path.join(SRC, src + ".png")): continue
    im = crop(L(src), fx, fy, 3.0, sc).resize((1024, 341), Image.LANCZOS); grad_bottom(im).save(os.path.join(OUT, f"banner_{k}.png"), optimize=True)
# écran de chargement (16:9) : héros + dégradé bas pour le logo/la barre
if os.path.exists(os.path.join(SRC, "hero_day.png")): grad_bottom(L("hero_day"), 150).save(os.path.join(OUT, "loading.png"), optimize=True)
# icône du jeu (carré) avec le logo en bas
if os.path.exists(os.path.join(SRC, "hero_sunset.png")):
    ic = crop(L("hero_sunset"), .55, .55, 1.0, .85).resize((512, 512), Image.LANCZOS); ic = grad_bottom(ic, 200)
    logo = Image.open(os.path.join(os.path.dirname(__file__), "..", "ui", "logo.png")).convert("RGBA"); lw = 440; logo = logo.resize((lw, int(lw * logo.height / logo.width)), Image.LANCZOS)
    ic = ic.convert("RGBA"); ic.alpha_composite(logo, ((512 - lw) // 2, 512 - logo.height - 20)); ic.convert("RGB").save(os.path.join(OUT, "game_icon.png"), optimize=True)
print(sorted(os.listdir(OUT)))
