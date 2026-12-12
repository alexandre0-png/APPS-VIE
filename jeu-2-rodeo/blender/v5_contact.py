# Planche contact des rendus de controle : python3 blender/v5_contact.py <dossier_preview> <sortie.png> [prefixe ...] [--top] [--cols N] [--size PX]
# Assemble les vues 3/4 (<id>_3q.png ; avec --top, aussi <id>_top.png) en grille legendee (PIL, python3 systeme).
import sys, os
from PIL import Image, ImageDraw
a = sys.argv[1:]
top = "--top" in a; a = [x for x in a if x != "--top"]
cols, size = 6, 320
if "--cols" in a: i = a.index("--cols"); cols = int(a[i + 1]); del a[i:i + 2]
if "--size" in a: i = a.index("--size"); size = int(a[i + 1]); del a[i:i + 2]
d, out, pre = a[0], a[1], a[2:]
ids = sorted({f[:-7] for f in os.listdir(d) if f.endswith("_3q.png")})
if pre: ids = [i for i in ids if any(i.startswith(p) for p in pre)]
views = ["3q", "top"] if top else ["3q"]
cw = size * len(views); ch = size + 22
rows = (len(ids) + cols - 1) // cols
sheet = Image.new("RGB", (cols * cw, max(1, rows) * ch), (250, 250, 250))
dr = ImageDraw.Draw(sheet)
for n, i in enumerate(ids):
    x, y = (n % cols) * cw, (n // cols) * ch
    for k, v in enumerate(views):
        p = os.path.join(d, "%s_%s.png" % (i, v))
        if os.path.exists(p): sheet.paste(Image.open(p).convert("RGB").resize((size, size)), (x + k * size, y + 22))
    dr.text((x + 6, y + 5), i, fill=(20, 20, 20))
sheet.save(out); print(out, len(ids), "modeles")
