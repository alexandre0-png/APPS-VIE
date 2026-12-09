# Chipe-Oeufs B4/B5 : boutique d'oeufs, presentoir, panneau de prix, caisse, 3 etals.
# 1 unite = 1 stud, pivot = centre de l'emprise au sol (z=0), devant = -Y Blender (= -Z Roblox).
import sys, os, math
sys.path.insert(0, "/home/user/APPS-VIE/scripts")
from blender_lib import *
import bpy
OUT = sys.argv[1]; os.makedirs(OUT, exist_ok=True)
res = {}

def stripes(w, d, zc, tilt, c1, c2, n):
    """auvent raye : n bandes de largeur w/n, inclinees (dos plus haut)"""
    bw = w / n
    for i in range(n):
        x = -w / 2 + bw * (i + 0.5)
        col, nm = (c1, "Auvent") if i % 2 == 0 else (c2, "AuventBande")
        box(nm, col, (x, 0, zc), (bw, d, 0.3), rot=(tilt, 0, 0))

def counter_front(w, y, h, cols=("96622C", "7A4F22")):
    box("Comptoir", "96622C", (0, y, h / 2), (w, 1.2, h))
    box("ComptoirDessus", "C4B494", (0, y, h + 0.1), (w + 0.4, 1.6, 0.2))
    k = 6
    for i in range(k):
        x = -w / 2 + (i + 0.5) * w / k
        box("Lambris", cols[i % 2], (x, y - 0.65, h / 2), (w / k - 0.1, 0.12, h - 0.3))

def eggs(pts, hexc="FFF1D8", r=0.28):
    for x, y, z in pts:
        sph("Oeuf", hexc, (x, y, z), r, (0.8, 0.8, 1.15), seg=10, rings=7)

# ---- B4 egg_shop 12 x 5 x 7 (ouvert vers -Y)
reset()
counter_front(11, -1.9, 1.6)
for x in (-5.6, 5.6):
    for y in (-2.2, 2.2):
        cyl("Poteau", "6E4C2E", (x, y, 3.2), 0.3, 6.4, v=10)
tilt = 0.12
stripes(12.4, 5.6, 6.55, tilt, "C8323C", "FFFFFF", 8)
for z in (1.8, 3.1, 4.4):
    box("Etagere", "6E4C2E", (0, 2.0, z), (10, 0.9, 0.2))
for x in (-4.9, 4.9):
    box("Etagere", "6E4C2E", (x, 2.0, 2.6), (0.2, 0.9, 5.2))
eggs([(x, 2.0, z + 0.38) for z in (1.8, 3.1, 4.4) for x in (-3, -1, 1, 3)])
box("Caisse", "C4B494", (-3.5, -1.9, 2.3), (1.6, 1.0, 1.0))
eggs([(-3.9, -1.9, 3.0), (-3.5, -1.9, 3.0), (-3.1, -1.9, 3.0)])
cyl("Balance", "C8CCD6", (3.5, -1.9, 2.0), 0.35, 0.4, v=12)
cyl("Balance", "C8CCD6", (3.5, -1.9, 2.5), 0.08, 0.7, v=8)
cyl("Balance", "C8CCD6", (3.5, -1.9, 3.0), 0.7, 0.1, v=14)
box("Planche", "96622C", (0, 2.4, 5.7), (8, 0.3, 1.0))
sph("Lueur", "FFE9A8", (0, 0, 5.9), 0.35, seg=8, rings=6)
res["egg_shop"] = export(os.path.join(OUT, "egg_shop.fbx"))

# ---- egg_display 2 x 3.2, 14 parts max
reset()
cyl("Support", "96622C", (0, 0, 0.2), 1.0, 0.4, v=16)
cyl("Support", "6E4C2E", (0, 0, 0.7), 0.35, 0.8, v=12)
cyl("Support", "96622C", (0, 0, 1.15), 0.8, 0.15, v=16)
sph("Coussin", "C8323C", (0, 0, 1.3), 0.7, (1, 1, 0.35), seg=14, rings=8)
o = sph("Oeuf", "FFF1D8", (0, 0, 2.2), 1.0, (0.8, 0.8, 1.0), seg=16, rings=12); o.name = "Oeuf"; o.data.name = "Oeuf"
res["egg_display"] = export(os.path.join(OUT, "egg_display.fbx"))

# ---- price_sign 2.2 x 3 haut, 8 parts max
reset()
cyl("Poteau", "6E4C2E", (0, 0, 1.0), 0.15, 2.0, v=10)
cyl("Poteau", "6E4C2E", (0, 0, 0.1), 0.45, 0.2, v=12)
box("Cadre", "FFCD46", (0, 0, 2.3), (2.2, 0.28, 1.4))
box("Planche", "96622C", (0, -0.1, 2.3), (1.9, 0.12, 1.1))
res["price_sign"] = export(os.path.join(OUT, "price_sign.fbx"))

# ---- egg_crate 2.5 x 1.5 x 1.5, 12 parts max
reset()
box("Caisse", "C4B494", (0, 0, 0.5), (2.5, 1.5, 1.0))
box("Paille", "E8C860", (0, 0, 1.02), (2.2, 1.2, 0.1))
eggs([(-0.7, -0.3, 1.3), (0, -0.3, 1.3), (0.7, -0.3, 1.3), (-0.7, 0.3, 1.3), (0, 0.3, 1.3), (0.7, 0.3, 1.3)], r=0.3)
res["egg_crate"] = export(os.path.join(OUT, "egg_crate.fbx"))

# ---- B5 etals : 10 x 6 x 8, 70 parts max
for col in ("E65050", "5AAAF0", "FFBE3C"):
    reset()
    counter_front(9, -2.2, 1.6)
    for x in (-4.6, 4.6):
        for y in (-2.4, 2.4):
            cyl("Poteau", "6E4C2E", (x, y, 3.6), 0.3, 7.2, v=10)
    stripes(10, 6.4, 7.5, 0.1, col, "FFFFFF", 8)
    for z in (1.8, 3.2):
        box("Etagere", "6E4C2E", (0, 2.3, z), (8.6, 0.9, 0.2))
    eggs([(x, 2.3, z + 0.38) for z in (1.8, 3.2) for x in (-2.5, -0.8, 0.8, 2.5)])
    for x in (-3, 0, 3):
        box("Caisse", "C4B494", (x, -2.2, 2.2), (1.4, 1.0, 1.0))
    box("Planche", "96622C", (0, 2.7, 5.6), (7, 0.3, 1.3))
    res["stall_" + col] = export(os.path.join(OUT, "stall_" + col + ".fbx"))
print(res)
