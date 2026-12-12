# Wild Rush (lot art4) : finition 2D des rendus bruts de v5_icones.py (python3 + Pillow, sans Blender).
# Contour sombre arrondi autour de la silhouette + ombre portee douce (decalee vers le bas), reduction 2x (anticrenelage),
# PNG RGBA dans art/out/icones/<nom>.png, puis planche contact art/out/icones/icones_planche.png (sur fond clair et fonce).
# Usage : python3 blender/v5_icones_post.py [nom ...]
import os, sys, json
from PIL import Image, ImageFilter, ImageChops, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
RAW = os.path.join(HERE, "..", "art", "out", "preview", "icones", "raw")
OUT = os.path.join(HERE, "..", "art", "out", "icones")
CONTOUR = (34, 26, 52)  # violet-marine tres sombre


def dilate(a, r):
    # dilatation circulaire approx : MaxFilter repete (taille impaire <= 9 par passe)
    out = a
    while r > 0:
        k = min(r, 4)
        out = out.filter(ImageFilter.MaxFilter(2 * k + 1))
        r -= k
    return out


def finish(name, meta):
    src = Image.open(os.path.join(RAW, name + ".png")).convert("RGBA")
    W, H = src.size
    base = min(W, H)
    group = meta.get("group", "menu")
    ow = max(4, int(base * (0.022 if group != "titre" else 0.03)))  # epaisseur du contour (pixels du rendu 2x)
    a = src.split()[3]
    a_bin = a.point(lambda v: 255 if v > 24 else 0)
    outl = dilate(a_bin, ow).filter(ImageFilter.GaussianBlur(1.2))
    # ombre portee : silhouette contour, floue, decalee vers le bas
    sh = outl.filter(ImageFilter.GaussianBlur(base * 0.018))
    off = int(base * 0.028)
    shadow_a = Image.new("L", (W, H), 0)
    shadow_a.paste(sh, (int(off * 0.35), off))
    shadow_a = shadow_a.point(lambda v: int(v * 0.42))
    canvas = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    canvas = Image.alpha_composite(canvas, Image.merge("RGBA", (*Image.new("RGB", (W, H), (20, 14, 30)).split(), shadow_a)))
    canvas = Image.alpha_composite(canvas, Image.merge("RGBA", (*Image.new("RGB", (W, H), CONTOUR).split(), outl)))
    canvas = Image.alpha_composite(canvas, src)
    tw, th = W // 2, H // 2
    final = canvas.resize((tw, th), Image.LANCZOS)
    os.makedirs(OUT, exist_ok=True)
    final.save(os.path.join(OUT, name + ".png"), optimize=True)
    return final


def planche(names, meta):
    cell = 200
    pad = 14
    items = [n for n in names]
    cols = 8
    rows = (len(items) + cols - 1) // cols
    W = cols * (cell + pad) + pad
    H = rows * (cell + pad + 22) + pad
    sheet = Image.new("RGB", (W, H), (236, 230, 222))
    d = ImageDraw.Draw(sheet)
    try:
        f = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 13)
    except Exception:
        f = ImageFont.load_default()
    for i, n in enumerate(items):
        im = Image.open(os.path.join(OUT, n + ".png")).convert("RGBA")
        r, c = divmod(i, cols)
        x = pad + c * (cell + pad)
        y = pad + r * (cell + pad + 22)
        # fond alterne clair / fonce (lisibilite sur les deux types de boutons)
        bg = (236, 230, 222) if (r + c) % 2 == 0 else (58, 66, 92)
        d.rectangle([x, y, x + cell, y + cell], fill=bg)
        im.thumbnail((cell - 8, cell - 8), Image.LANCZOS)
        sheet.paste(im, (x + (cell - im.width) // 2, y + (cell - im.height) // 2), im)
        d.text((x + 2, y + cell + 3), n, fill=(40, 30, 50), font=f)
    sheet.save(os.path.join(OUT, "icones_planche.png"))


def main(names):
    meta = json.load(open(os.path.join(RAW, "_meta.json")))
    todo = names or sorted(meta)
    for n in todo:
        finish(n, meta[n])
    allnames = [n for n in sorted(meta, key=lambda k: (meta[k]["group"], k)) if os.path.exists(os.path.join(OUT, n + ".png"))]
    planche(allnames, meta)


if __name__ == "__main__":
    main(sys.argv[1:])
