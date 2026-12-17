# Wild Rush (lot pictos) : finition 2D des rendus bruts de v5_pictos.py (python3 + Pillow, sans Blender).
# Reutilise la finition des icones (contour sombre arrondi + ombre portee douce + reduction 2x, v5_icones_post.finish)
# et ecrit art/out/pictos/<nom>.png, puis :
#  - la planche de controle pictos_planche.png (fond clair / fonce alternes, grande taille) ;
#  - la planche de lisibilite pictos_planche_32.png (chaque picto reduit a 32 px et 48 px, sur fond clair et fonce) ;
#  - manifest_pictos.json : mesures lues par tests/art_pictos.luau (taille, part opaque, contraste a 32 px).
# Usage : python3 blender/v5_pictos_post.py [nom ...]
import os, sys, json
from PIL import Image, ImageDraw, ImageFont, ImageStat

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import v5_icones_post as P  # noqa: E402

RAW = os.path.join(HERE, "..", "art", "out", "preview", "pictos", "raw")
OUT = os.path.join(HERE, "..", "art", "out", "pictos")
P.RAW, P.OUT = RAW, OUT


def lum(px):
    r, g, b = px[:3]
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def measure(name):
    im = Image.open(os.path.join(OUT, name + ".png")).convert("RGBA")
    W, H = im.size
    a = im.split()[3]
    hist = a.histogram()
    opaque = sum(hist[129:]) / float(W * H)
    small = im.resize((32, 32), Image.LANCZOS)
    vals = sorted(lum(p) for p in small.getdata() if p[3] > 128)
    if vals:
        lo = vals[int(len(vals) * 0.05)]
        hi = vals[int(len(vals) * 0.95) - 1]
    else:
        lo = hi = 0
    sa = small.split()[3]
    cover32 = sum(1 for v in sa.getdata() if v > 128) / 1024.0
    # contraste interne de la silhouette a 32 px (ecart lum 5e-95e centile) : < 40 = picto « plat » illisible
    return {"w": W, "h": H, "opaque": round(opaque, 4), "cover32": round(cover32, 4), "lumRange32": round(hi - lo, 1),
            "lumMin32": round(lo, 1), "lumMax32": round(hi, 1)}


def planche_32(names):
    cell = 64
    cols = 10
    rows = (len(names) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * cell * 2, rows * (cell + 14)), (236, 230, 222))
    d = ImageDraw.Draw(sheet)
    try:
        f = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 9)
    except Exception:
        f = ImageFont.load_default()
    for i, n in enumerate(names):
        im = Image.open(os.path.join(OUT, n + ".png")).convert("RGBA")
        r, c = divmod(i, cols)
        x, y = c * cell * 2, r * (cell + 14)
        d.rectangle([x, y, x + cell - 1, y + cell - 1], fill=(236, 230, 222))
        d.rectangle([x + cell, y, x + 2 * cell - 1, y + cell - 1], fill=(58, 66, 92))
        s32 = im.resize((32, 32), Image.LANCZOS)
        s48 = im.resize((48, 48), Image.LANCZOS)
        sheet.paste(s32, (x + 16, y + 16), s32)
        sheet.paste(s48, (x + cell + 8, y + 8), s48)
        d.text((x + 2, y + cell + 1), n[:22], fill=(40, 30, 50), font=f)
    sheet.save(os.path.join(OUT, "pictos_planche_32.png"))


def main(names):
    meta = json.load(open(os.path.join(RAW, "_meta.json")))
    todo = names or sorted(meta)
    for n in todo:
        P.finish(n, meta[n])
    allnames = [n for n in sorted(meta, key=lambda k: (meta[k]["group"], k)) if os.path.exists(os.path.join(OUT, n + ".png"))]
    P.planche(allnames, meta)
    os.replace(os.path.join(OUT, "icones_planche.png"), os.path.join(OUT, "pictos_planche.png"))
    planche_32(allnames)
    man = {n: dict(measure(n), group=meta[n]["group"]) for n in allnames}
    json.dump(man, open(os.path.join(OUT, "manifest_pictos.json"), "w"), indent=1, sort_keys=True)
    for n in allnames:
        m = man[n]
        flag = " <-- FAIBLE" if (m["lumRange32"] < 40 or m["cover32"] < 0.15) else ""
        print("%-24s %dx%d opaque=%.2f cover32=%.2f range32=%.0f%s" % (n, m["w"], m["h"], m["opaque"], m["cover32"], m["lumRange32"], flag))


if __name__ == "__main__":
    main(sys.argv[1:])
