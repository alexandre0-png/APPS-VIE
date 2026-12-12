# Assemble les rendus de controle du lot (3 vues par modele) en une image par modele et une planche contact.
# Usage : python3 tools/blender/v5_planche.py <dossier_preview> <lot> [--small]
import os, sys
from PIL import Image, ImageDraw
d, lot = sys.argv[1], sys.argv[2]
names = sorted({f.rsplit("_", 1)[0] for f in os.listdir(d) if f.endswith("_3q.png") and "_var" not in f})
tiles = []
for n in names:
    ims = [Image.open(os.path.join(d, "%s_%s.png" % (n, v))) for v in ("3q", "course", "dessus") if os.path.exists(os.path.join(d, "%s_%s.png" % (n, v)))]
    w = sum(i.width for i in ims); h = max(i.height for i in ims)
    row = Image.new("RGB", (w, h), "white"); x = 0
    for i in ims: row.paste(i, (x, 0)); x += i.width
    vars_ = sorted(f for f in os.listdir(d) if f.startswith(n + "_var") and f.endswith("_3q.png"))
    if vars_:
        vs = [Image.open(os.path.join(d, f)).resize((h // 2, h // 2)) for f in vars_]
        r2 = Image.new("RGB", (w, h + h // 2), "white"); r2.paste(row, (0, 0))
        for j, v in enumerate(vs): r2.paste(v, (j * (h // 2), h))
        row = r2
    ImageDraw.Draw(row).text((8, 8), n, fill="black")
    row.save(os.path.join(d, n + ".png")); tiles.append((n, ims[0]))
# planche : vue 3/4 de chaque modele, 6 colonnes
cols = 6; tw = 240
rows = (len(tiles) + cols - 1) // cols
sheet = Image.new("RGB", (cols * tw, rows * (tw + 18)), (235, 232, 225))
dr = ImageDraw.Draw(sheet)
for i, (n, im) in enumerate(tiles):
    x, y = (i % cols) * tw, (i // cols) * (tw + 18)
    sheet.paste(im.resize((tw, tw)), (x, y + 18)); dr.text((x + 6, y + 3), n.replace("animal_", ""), fill="black")
sheet.save(os.path.join(d, lot + "_planche.png"))
# miniature a ~12 % d'ecran (lisibilite)
small = sheet.resize((sheet.width // 3, sheet.height // 3)); small.save(os.path.join(d, lot + "_planche_petit.png"))
print(len(tiles), "modeles")
