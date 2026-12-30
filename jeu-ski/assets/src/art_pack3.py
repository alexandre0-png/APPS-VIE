# Visuels de présentation v3 : rendus du monde réel du jeu avec personnages équipés (tools/reel/rendre_monde.py, variable SCENE).
# Usage : python3 art_pack3.py <dossier contenant descente.png saut.png village.png nuit.png icone.png>  -> assets/art/*.png, assets/art/thumbs/*.png
import os, sys
from PIL import Image
A = os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."); O = os.path.join(A, "art"); L = lambda n: Image.open(os.path.join(sys.argv[1], n + ".png")).convert("RGB")
def bas(im, force=150, debut=.5):
    w, h = im.size; g = Image.new("L", (1, h)); g.putdata([int(force * max(0, (y / h - debut) / (1 - debut)) ** 2) for y in range(h)]); im = im.copy(); im.paste(Image.new("RGB", (w, h), (8, 22, 52)), (0, 0), g.resize((w, h))); return im
def bande(im, fy, fx=.5, k=1.0):
    w, h = im.size; bw = int(w * k); bh = bw // 5; x = int(min(max(fx * w - bw / 2, 0), w - bw)); y = int(min(max(fy * h - bh / 2, 0), h - bh)); return bas(im.crop((x, y, x + bw, y + bh)), 110, .55)
def ecrit(im, nom, t): im.resize(t, Image.LANCZOS).save(os.path.join(O, nom + ".png"), optimize=True)
d, s, v, u, i = (L(n) for n in ("descente", "saut", "village", "nuit", "icone"))
os.makedirs(os.path.join(O, "thumbs"), exist_ok=True)
for n, im in (("descente", d), ("saut", s), ("village", v), ("village_nuit", u)): ecrit(im, "thumbs/" + n, (1920, 1080))
ecrit(bas(v), "loading_bg", (1024, 576)); ecrit(d, "home_bg", (1024, 576))
ecrit(bande(d, .52), "banner_missions", (1024, 205)); ecrit(bande(s, .22, .5, 1.0), "banner_events", (1024, 205)); ecrit(bande(u, .38, .5), "banner_season", (1024, 205))
ecrit(bande(v, .42, .8, .5), "banner_shop", (1024, 205)); ecrit(bande(s, .70, .5, 1.0), "banner_boards", (1024, 205))
w = i.size[0]; c = i.crop((int(w * .22), int(w * .20), int(w * .84), int(w * .82))).resize((512, 512), Image.LANCZOS); c = bas(c, 120, .6).convert("RGBA")
logo = Image.open(os.path.join(A, "ui", "logo.png")).convert("RGBA"); lw = 330; logo = logo.resize((lw, lw * logo.height // logo.width), Image.LANCZOS); c.alpha_composite(logo, ((512 - lw) // 2, 512 - logo.height - 8)); c.convert("RGB").save(os.path.join(O, "game_icon.png"), optimize=True)
