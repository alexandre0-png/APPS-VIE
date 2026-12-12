#!/usr/bin/env python3
# Planche contact du lot V5 « animaux de base » : vue 3/4 de chaque animal (rangees 1-2), puis la meme vue reduite a
# ~12 % d'une largeur d'ecran de 1280 px (rangee 3 : controle de lisibilite a la taille de jeu).
# Usage : python3 tools/blender/planche_animaux_base.py   -> art/out/preview/animaux_base/animaux_base_planche.png
import os
from PIL import Image, ImageDraw
D = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "art", "out", "preview", "animaux_base")
IDS = ["buffalo", "zebra", "elephant", "giraffe", "lion", "rhino", "hippo", "ostrich", "crocodile", "gorilla", "tiger"]
cells = []
for i in IDS:
    im = Image.open(os.path.join(D, "animal_%s.png" % i)).convert("RGB")
    w = im.width // 3
    cells.append(im.crop((0, 0, w, im.height)).resize((320, 320)))
cols = 6; C = 320
small = 154  # 12 % de 1280
sheet = Image.new("RGB", (cols * C, 2 * C + small + 40), (236, 233, 226))
dr = ImageDraw.Draw(sheet)
for n, (i, c) in enumerate(zip(IDS, cells)):
    sheet.paste(c, ((n % cols) * C, (n // cols) * C)); dr.text(((n % cols) * C + 8, (n // cols) * C + 6), i, fill=(40, 40, 40))
for n, c in enumerate(cells):
    sheet.paste(c.resize((small, small)), (n * (small + 20) + 10, 2 * C + 30))
dr.text((10, 2 * C + 10), "taille de jeu (~12 % de l'ecran)", fill=(40, 40, 40))
sheet.save(os.path.join(D, "animaux_base_planche.png"))
print("ok")
