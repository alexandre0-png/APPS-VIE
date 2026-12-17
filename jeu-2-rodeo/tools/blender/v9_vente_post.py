# Compose les images de vente 512x512 : disque degrade + motif de rayons + anneau d'accent par famille + sujet rendu
# (contour sombre, ombre au sol). Marge ~10 % : sujet dans un cercle de 76 % (Roblox rogne en cercle / carre arrondi).
# Usage : /tmp/bpyenv/bin/python tools/blender/v9_vente_post.py <dossier_brut> <dossier_sortie>
import math
import os
import sys

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

N = 512
# famille : (centre du fond, bord du fond, anneau clair, anneau fonce)
FAM = {
    "coins": ((52, 84, 110), (22, 38, 62), (255, 208, 64), (196, 122, 18)),
    "pass": ((52, 110, 178), (20, 46, 100), (130, 205, 255), (52, 120, 205)),
    "comfort": ((38, 110, 82), (14, 52, 42), (120, 232, 130), (40, 160, 80)),
    "boss": ((112, 40, 92), (42, 14, 46), (255, 90, 90), (150, 60, 220)),
    "gold": ((58, 54, 92), (24, 24, 52), (255, 208, 64), (196, 122, 18)),
    "neon": ((34, 62, 84), (14, 28, 50), (90, 255, 200), (30, 170, 140)),
    "crystal": ((48, 70, 110), (20, 32, 66), (190, 238, 255), (90, 160, 225)),
    "mythic": ((74, 38, 96), (32, 16, 56), (255, 110, 215), (170, 50, 170)),
    "trio": ((52, 64, 100), (22, 28, 58), None, None),
}
KEY_FAM = {
    "VIP": "pass", "DoubleXP": "pass", "DoubleZoo": "pass", "MountSlot": "pass", "CustomPack": "pass",
    "DailyBonus": "pass", "SeasonPremium": "pass", "CoinsStarter": "coins", "CoinsExplorer": "coins",
    "Coins500": "coins", "Coins2500": "coins", "Coins10000": "coins", "Coins30000": "coins", "ZooPack": "coins",
    "Revive": "comfort", "SkinGold": "gold", "SkinNeon": "neon", "SkinCrystal": "crystal", "MythicAnimal": "mythic",
    "SkinPack3": "trio", "BossClassique": "boss", "BossRare": "boss", "BossEpique": "boss", "BossLegendaire": "boss",
    "ZooRename": "comfort", "MissionMule": "comfort", "FirstRodeoPack": "coins",
}
S = 2  # sur-echantillonnage du fond


def lerp(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def background(fam):
    c0, c1, _, _ = FAM[fam]
    n = N * S
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32)
    cx = cy = n / 2
    dx, dy = xx - cx, yy - (cy - n * 0.06)
    d = np.sqrt(dx * dx + dy * dy) / (n * 0.5)
    t = np.clip(d, 0, 1.15)[..., None]
    col = np.array(c0, np.float32) * (1 - t) + np.array(c1, np.float32) * t
    ang = np.arctan2(dy, dx)
    rays = (np.sin(ang * 8.0) > 0).astype(np.float32)[..., None]
    fade = np.clip(1.0 - d * 0.9, 0, 1)[..., None]
    col = col * (1 + 0.07 * rays * fade) + 10 * rays * fade
    img = Image.fromarray(np.clip(col, 0, 255).astype(np.uint8), "RGB").convert("RGBA")
    return img


def ring_color_map(fam):
    _, _, lo, hi = FAM[fam]
    n = N * S
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32)
    dx, dy = xx - n / 2, yy - n / 2
    if fam == "trio":
        stops = [(255, 208, 64), (90, 255, 200), (190, 238, 255)]
        a = (np.arctan2(dy, dx) + math.pi) / (2 * math.pi)
        a3 = a * 3
        idx = np.floor(a3).astype(int) % 3
        f = (a3 - np.floor(a3))[..., None]
        s = np.array(stops, np.float32)
        col = s[idx] * (1 - f) + s[(idx + 1) % 3] * f
    else:
        t = np.clip((dy / (n / 2) + 1) / 2, 0, 1)[..., None]  # clair en haut, fonce en bas
        col = np.array(lo, np.float32) * (1 - t) + np.array(hi, np.float32) * t
    return Image.fromarray(np.clip(col, 0, 255).astype(np.uint8), "RGB").convert("RGBA")


def disc_mask(r_frac):
    n = N * S
    m = Image.new("L", (n, n), 0)
    d = ImageDraw.Draw(m)
    r = n * r_frac / 2
    d.ellipse((n / 2 - r, n / 2 - r, n / 2 + r, n / 2 + r), fill=255)
    return m


def compose(raw_path, key):
    fam = KEY_FAM[key]
    n = N * S
    base = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    outer = disc_mask(0.985)
    ring_outline = Image.new("RGBA", (n, n), (18, 22, 40, 255))
    base.paste(ring_outline, (0, 0), outer)
    base.paste(ring_color_map(fam), (0, 0), disc_mask(0.955))
    base.paste(Image.new("RGBA", (n, n), (18, 22, 40, 255)), (0, 0), disc_mask(0.865))
    bg = background(fam)
    base.paste(bg, (0, 0), disc_mask(0.85))
    # reflet doux en haut du disque
    hl = Image.new("L", (n, n), 0)
    ImageDraw.Draw(hl).ellipse((n * 0.18, n * 0.07, n * 0.82, n * 0.5), fill=26)
    hl = hl.filter(ImageFilter.GaussianBlur(n * 0.04))
    hl = ImageChops.multiply(hl, disc_mask(0.85))
    base.paste(Image.new("RGBA", (n, n), (255, 255, 255, 255)), (0, 0), hl)
    base = base.resize((N, N), Image.LANCZOS)
    # sujet
    sub = Image.open(raw_path).convert("RGBA")
    bb = sub.getbbox()
    sub = sub.crop(bb)
    target = int(N * 0.74)
    sc = target / max(sub.size)
    sub = sub.resize((max(1, round(sub.width * sc)), max(1, round(sub.height * sc))), Image.LANCZOS)
    # contour sombre
    pad = 8
    canvas = Image.new("RGBA", (sub.width + 2 * pad, sub.height + 2 * pad), (0, 0, 0, 0))
    canvas.paste(sub, (pad, pad), sub)
    a = canvas.split()[3]
    ol = a.filter(ImageFilter.MaxFilter(5))
    outline = Image.new("RGBA", canvas.size, (20, 22, 44, 255))
    outline.putalpha(ol)
    outline.alpha_composite(canvas)
    canvas = outline
    px = (N - canvas.width) // 2
    py = (N - canvas.height) // 2 - 6
    # ombre au sol (ellipse floue sous le sujet)
    sh = Image.new("L", (N, N), 0)
    ImageDraw.Draw(sh).ellipse((px + canvas.width * 0.12, py + canvas.height - 26, px + canvas.width * 0.88,
                                py + canvas.height + 4), fill=150)
    sh = sh.filter(ImageFilter.GaussianBlur(7))
    sh = ImageChops.multiply(sh, disc_mask(0.85).resize((N, N)))
    base.paste(Image.new("RGBA", (N, N), (6, 8, 20, 255)), (0, 0), sh)
    base.alpha_composite(canvas, (px, py))
    return base


def sheet(out_dir, keys):
    cols, tile = 7, 200
    rows = math.ceil(len(keys) / cols)
    H = rows * (tile + 24) + 190
    img = Image.new("RGB", (cols * (tile + 10) + 10, H), (236, 228, 214))
    d = ImageDraw.Draw(img)
    try:
        f = ImageFont.truetype("DejaVuSans.ttf", 13)
    except Exception:
        f = ImageFont.load_default()
    for i, k in enumerate(keys):
        im = Image.open(os.path.join(out_dir, k + ".png")).convert("RGBA").resize((tile, tile), Image.LANCZOS)
        x, y = 10 + (i % cols) * (tile + 10), 8 + (i // cols) * (tile + 24)
        img.paste(im, (x, y), im)
        d.text((x + 4, y + tile + 3), k, fill=(40, 40, 50), font=f)
    y0 = rows * (tile + 24) + 14
    d.text((10, y0 - 4), "64 px", fill=(40, 40, 50), font=f)
    for i, k in enumerate(keys):
        im = Image.open(os.path.join(out_dir, k + ".png")).convert("RGBA").resize((64, 64), Image.LANCZOS)
        img.paste(im, (10 + (i % 14) * 70, y0 + 14 + (i // 14) * 70), im)
    img.save(os.path.join(out_dir, "planche_produits.png"))


if __name__ == "__main__":
    raw, out = sys.argv[1], sys.argv[2]
    os.makedirs(out, exist_ok=True)
    keys = sys.argv[3:] or list(KEY_FAM)
    for k in keys:
        p = os.path.join(raw, k + ".png")
        if os.path.exists(p):
            compose(p, k).save(os.path.join(out, k + ".png"), optimize=True)
            print("ok", k)
    if not sys.argv[3:]:
        sheet(out, list(KEY_FAM))
