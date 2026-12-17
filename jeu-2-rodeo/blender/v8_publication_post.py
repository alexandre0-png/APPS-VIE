# Post-traitement des visuels de publication (Pillow, python3 systeme) : ciel degrade + nuages derriere les rendus
# transparents de v8_publication.py, logo WILD RUSH (art/out/icones/logo_wild_rush.png), mise au format Roblox
# (icone 512x512, miniatures 1920x1080), poids < 1 Mo (PNG optimise, sinon JPG qualite 90), planche contact.
# Usage : python3 blender/v8_publication_post.py <dossier_brut> <dossier_sortie>
import json
import os
import random
import sys

from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, ".."))
ICONS = os.path.join(ROOT, "art", "out", "icones")
PICTOS = os.path.join(ROOT, "art", "out", "pictos")
LOGO = os.path.join(ICONS, "logo_wild_rush.png")
MAX_BYTES = 1_000_000

SKY_TOP = (96, 160, 232)
SKY_HORIZON = (255, 232, 196)


def sky(size, seed=1, horizon=0.62, clouds=7):
    w, h = size
    img = Image.new("RGB", size)
    px = img.load()
    for y in range(h):
        t = min(1.0, y / (h * horizon))
        t = t**1.6
        c = tuple(int(SKY_TOP[i] + (SKY_HORIZON[i] - SKY_TOP[i]) * t) for i in range(3))
        for x in range(w):
            px[x, y] = c
    rnd = random.Random(seed)
    layer = Image.new("RGBA", size, (255, 255, 255, 0))  # blanc transparent : pas de liseré sombre au flou
    d = ImageDraw.Draw(layer)
    for _ in range(clouds):
        cx, cy = rnd.uniform(0, w), rnd.uniform(0.05 * h, 0.4 * h)
        s = rnd.uniform(0.05, 0.11) * w
        for _ in range(5):
            ox, oy = rnd.uniform(-1.2, 1.2) * s, rnd.uniform(-0.25, 0.25) * s
            r = s * rnd.uniform(0.45, 0.8)
            d.ellipse([cx + ox - r, cy + oy - r * 0.6, cx + ox + r, cy + oy + r * 0.6], fill=(255, 255, 255, 215))
    layer = layer.filter(ImageFilter.GaussianBlur(max(2, w // 260)))
    img.paste(layer, (0, 0), layer)
    return img.convert("RGBA")


def over_sky(raw, seed=1, horizon=0.62, clouds=7):
    im = Image.open(raw).convert("RGBA")
    bg = sky(im.size, seed, horizon, clouds)
    bg.alpha_composite(im)
    return bg


def logo(width):
    lg = Image.open(LOGO).convert("RGBA")
    bbox = lg.getbbox()
    lg = lg.crop(bbox)
    h = int(lg.height * width / lg.width)
    return lg.resize((width, h), Image.LANCZOS)


def paste_logo(img, width, pos, shadow=True):
    lg = logo(width)
    x, y = pos
    if shadow:
        sh = Image.new("RGBA", lg.size, (0, 0, 0, 0))
        sh.putalpha(lg.getchannel("A").point(lambda a: int(a * 0.45)))
        sh = sh.filter(ImageFilter.GaussianBlur(max(2, width // 90)))
        img.alpha_composite(sh, (x + width // 120, y + width // 60))
    img.alpha_composite(lg, (x, y))
    return lg.size


def warm(img, k=0.05):
    """Leger voile chaud (planche cible : lumiere de fin d'apres-midi)."""
    tint = Image.new("RGBA", img.size, (255, 196, 120, int(255 * k)))
    out = img.copy()
    out.alpha_composite(tint)
    return out


def save(img, out_dir, stem):
    """PNG optimise si < 1 Mo, sinon JPG qualite 90. Renvoie le chemin ecrit."""
    rgb = img.convert("RGB")
    png = os.path.join(out_dir, stem + ".png")
    jpg = os.path.join(out_dir, stem + ".jpg")
    rgb.save(png, optimize=True)
    if os.path.getsize(png) <= MAX_BYTES:
        if os.path.exists(jpg):
            os.remove(jpg)
        return png
    os.remove(png)
    rgb.save(jpg, quality=90, optimize=True, subsampling=0)
    return jpg


def fit(img, size):
    """Recadre au centre au rapport voulu puis redimensionne."""
    w, h = img.size
    tw, th = size
    r = tw / th
    if w / h > r:
        nw = int(h * r)
        img = img.crop(((w - nw) // 2, 0, (w - nw) // 2 + nw, h))
    else:
        nh = int(w / r)
        img = img.crop((0, (h - nh) // 2, w, (h - nh) // 2 + nh))
    return img.resize(size, Image.LANCZOS)


def corner_logo(img):
    w, h = img.size
    lw = int(w * 0.17)
    paste_logo(img, lw, (w - lw - int(w * 0.025), int(h * 0.035)))
    return img


def picto(name, size):
    p = Image.open(os.path.join(PICTOS, name + ".png")).convert("RGBA")
    p = p.crop(p.getbbox())
    p.thumbnail((size, size), Image.LANCZOS)
    return p


def carte(raw_dir):
    img = over_sky(os.path.join(raw_dir, "carte.png"), seed=5, horizon=0.95, clouds=9)
    w, h = img.size
    with open(os.path.join(raw_dir, "carte.json")) as f:
        pts = [(x * w, y * h) for x, y in json.load(f)]
    # chemin pointille entre les iles (courbe de Bezier quadratique, points ronds)
    d = ImageDraw.Draw(img)
    r = max(3, w // 200)
    for i in range(len(pts) - 1):
        (x0, y0), (x1, y1) = pts[i], pts[i + 1]
        cx, cy = (x0 + x1) / 2, min(y0, y1) - h * 0.08
        n = 14
        for k in range(1, n):
            t = k / n
            x = (1 - t) ** 2 * x0 + 2 * (1 - t) * t * cx + t**2 * x1
            y = (1 - t) ** 2 * y0 + 2 * (1 - t) * t * cy + t**2 * y1
            done = i == 0
            col = (255, 214, 90, 255) if done else (255, 255, 255, 235)
            d.ellipse([x - r - 2, y - r - 2, x + r + 2, y + r + 2], fill=(60, 40, 30, 160))
            d.ellipse([x - r, y - r, x + r, y + r], fill=col)
    biomes = ["biome_savane", "biome_jungle", "biome_montagne", "biome_banquise", "biome_ruines"]
    states = ["ile_terminee", "ile_actuelle", "ile_a_venir", "ile_a_venir", "ile_a_venir"]
    bs = int(h * 0.12)
    ss = int(h * 0.075)
    for i, (x, y) in enumerate(pts):
        b = picto(biomes[i], bs)
        img.alpha_composite(b, (int(x - b.width / 2), int(y - bs * 1.05)))
        s = picto(states[i], ss)
        img.alpha_composite(s, (int(x + bs * 0.28), int(y - bs * 1.15)))
    # cavalier (chapeau) sur l'ile actuelle
    hat = Image.open(os.path.join(ICONS, "chapeau_cowboy.png")).convert("RGBA")
    hat = hat.crop(hat.getbbox())
    hat.thumbnail((int(h * 0.11), int(h * 0.11)), Image.LANCZOS)
    x, y = pts[1]
    img.alpha_composite(hat, (int(x - hat.width / 2), int(y - h * 0.03)))
    # cadre de panneau (style des menus : bord sombre arrondi, liseré clair)
    frame = Image.new("RGBA", img.size, (0, 0, 0, 0))
    fd = ImageDraw.Draw(frame)
    m = int(h * 0.03)
    fd.rounded_rectangle([m, m, w - m, h - m], radius=int(h * 0.05), outline=(43, 33, 26, 255), width=int(h * 0.018))
    fd.rounded_rectangle([m + int(h * 0.018), m + int(h * 0.018), w - m - int(h * 0.018), h - m - int(h * 0.018)],
                         radius=int(h * 0.04), outline=(255, 240, 210, 200), width=max(2, int(h * 0.005)))
    img.alpha_composite(frame)
    # barre des 5 niveaux de l'ile actuelle (pictos du jeu) : 2 termines, 1 en cours, 2 a venir
    bar = Image.new("RGBA", img.size, (0, 0, 0, 0))
    bd = ImageDraw.Draw(bar)
    cell = int(h * 0.13)
    gap = int(h * 0.025)
    total = 5 * cell + 4 * gap
    x0 = (w - total) // 2
    y0 = int(h * 0.80)
    bd.rounded_rectangle([x0 - gap, y0 - gap, x0 + total + gap, y0 + cell + gap], radius=int(h * 0.03),
                         fill=(43, 33, 26, 200))
    img.alpha_composite(bar)
    for i in range(5):
        cx = x0 + i * (cell + gap)
        n = picto("niveau_%d" % (i + 1), int(cell * 0.86))
        img.alpha_composite(n, (cx + (cell - n.width) // 2, y0 + (cell - n.height) // 2))
        st = ["etat_termine", "etat_termine", "etat_pret", "etat_bloque", "etat_bloque"][i]
        s = picto(st, int(cell * 0.42))
        img.alpha_composite(s, (cx + cell - s.width + int(cell * 0.12), y0 - int(cell * 0.12)))
    paste_logo(img, int(w * 0.17), (int(w * 0.05), int(h * 0.075)))
    return img


def logo_plein(raw_dir):
    img = over_sky(os.path.join(raw_dir, "logo_fond.png"), seed=9)
    img = img.filter(ImageFilter.GaussianBlur(3)).convert("RGBA")
    w, h = img.size
    veil = Image.new("RGBA", img.size, (255, 236, 200, 60))
    img.alpha_composite(veil)
    lw = int(w * 0.62)
    lgw, lgh = logo(lw).size
    paste_logo(img, lw, ((w - lw) // 2, (h - lgh) // 2 - int(h * 0.04)))
    return img


def icone(raw_dir):
    img = over_sky(os.path.join(raw_dir, "icone.png"), seed=3, horizon=0.55, clouds=4)
    w, h = img.size
    lw = int(w * 0.86)
    lgw, lgh = logo(lw).size
    paste_logo(img, lw, ((w - lw) // 2, h - lgh - int(h * 0.035)))
    return img.resize((512, 512), Image.LANCZOS)


THUMBS = [
    ("vignette_01_bateau", "bateau.png", 2),
    ("vignette_02_course", "course.png", 4),
    ("vignette_03_elephant", "elephant.png", 6),
    ("vignette_04_zoo_variantes", "zoo.png", 8),
    ("vignette_05_carte", None, 0),
    ("vignette_06_lion", "lion.png", 10),
    ("vignette_07_jungle", "jungle.png", 12),
    ("vignette_08_logo", None, 0),
]


def planche(files, out):
    tw, th = 480, 270
    cols = 3
    rows = (len(files) + cols - 1) // cols
    pad = 12
    sheet = Image.new("RGB", (cols * (tw + pad) + pad, rows * (th + pad) + pad), (40, 34, 30))
    for i, fp in enumerate(files):
        im = Image.open(fp).convert("RGB")
        if im.width == im.height:
            im = im.resize((th, th), Image.LANCZOS)
        else:
            im = im.resize((tw, th), Image.LANCZOS)
        sheet.paste(im, (pad + (i % cols) * (tw + pad), pad + (i // cols) * (th + pad)))
    sheet.save(out, optimize=True)
    return out


def main():
    raw, out = sys.argv[1], sys.argv[2]
    os.makedirs(out, exist_ok=True)
    written = [save(icone(raw), out, "icone_512")]
    for stem, src, seed in THUMBS:
        if stem.endswith("carte"):
            img = carte(raw)
        elif stem.endswith("logo"):
            img = logo_plein(raw)
        else:
            img = corner_logo(warm(over_sky(os.path.join(raw, src), seed=seed)))
        written.append(save(fit(img, (1920, 1080)), out, stem))
    written.append(planche(written, os.path.join(out, "planche.png")))
    for fp in written:
        print("%-60s %8d octets" % (os.path.relpath(fp, ROOT), os.path.getsize(fp)))


if __name__ == "__main__":
    main()
