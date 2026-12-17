#!/usr/bin/env python3
# Planche contact v7 (passe de detail des animaux) : pour chaque animal, vue 3/4 proche (rangee 1), puis la meme vue a la
# taille de course : ~12 % d'un ecran de 1280 px (154 px, ~150 studs) et ~8 % (100 px, ~250 studs) (rangees 2 et 3).
# Option --avant <dossier> : ajoute la vue 3/4 v6 correspondante (avant / apres) en premiere rangee.
# Usage : python3 tools/blender/v7_planche.py <dossier_rendus> <sortie.png> animal_buffalo animal_zebra ... [--avant <dossier_v6>]
import os, sys
from PIL import Image, ImageDraw

args = sys.argv[1:]
avant = None
if "--avant" in args:
    i = args.index("--avant"); avant = args[i + 1]; del args[i:i + 2]
src, out, names = args[0], args[1], args[2:]
C = 300


def cell(d, n):
    p = os.path.join(d, n + ".png")
    if not os.path.exists(p):
        p = os.path.join(d, n + "_3q.png")  # lots « autres » / felins : vue 3/4 seule
    if not os.path.exists(p):
        return None
    im = Image.open(p).convert("RGB")
    w = im.width // 3 if im.width >= im.height * 2 else im.width
    return im.crop((0, 0, w, im.height)).resize((C, C), Image.LANCZOS)


cols = len(names)
rows = [("apres (v7)", [cell(src, n) for n in names])]
if avant:
    rows.insert(0, ("avant (v6)", [cell(avant, n) for n in names]))
H = len(rows) * (C + 18) + 154 + 100 + 60
sheet = Image.new("RGB", (cols * C, H), (236, 233, 226))
dr = ImageDraw.Draw(sheet)
y = 0
for label, cells in rows:
    for j, c in enumerate(cells):
        if c:
            sheet.paste(c, (j * C, y + 18))
        dr.text((j * C + 6, y + 3), "%s  %s" % (names[j].replace("animal_", ""), label), fill=(40, 40, 40))
    y += C + 18
last = rows[-1][1]
for size, lab in ((154, "course ~12 %% (154 px)"), (100, "course ~8 %% (100 px)")):
    dr.text((6, y + 3), lab.replace("%%", "%"), fill=(40, 40, 40))
    for j, c in enumerate(last):
        if c:
            sheet.paste(c.resize((size, size), Image.LANCZOS).resize((size, size)), (j * C + (C - size) // 2, y + 18))
    y += size + 24
sheet.save(out)
print("ecrit", out)
