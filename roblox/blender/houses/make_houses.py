# Chipe-Oeufs B6 : 6 maisons + enclos + chateau. 1 unite = 1 stud, pivot = centre de l'emprise au sol (z=0),
# facade et porte vers -Y Blender (= -Z Roblox), aucune rotation residuelle.
import sys, os, math
sys.path.insert(0, "/home/user/APPS-VIE/scripts")
from blender_lib import *
import bpy
OUT = sys.argv[1]; os.makedirs(OUT, exist_ok=True)
res = {}
WIN = "9CC8E8"

def gable(W, D, h, col, over=1.2, th=0.7, ang=0.45, y0=0.0, x0=0.0):
    run = D / 2 + over
    L = run / math.cos(ang)
    rise = (D / 2) * math.tan(ang)
    for s in (-1, 1):
        box("Toit", col, (x0, y0 + s * (D / 4 + over / 4), h + rise / 2 + th / 2 - 0.1), (W + 2 * over, L, th), rot=(-s * ang, 0, 0))
    return h + rise + th

def windows_front(W, D, rows, cols, y=None, z0=3.0, dz=4.5, skip=(), w=2.4, hh=2.8):
    y = -D / 2 - 0.05 if y is None else y
    for r in range(rows):
        for c in range(cols):
            if (r, c) in skip: continue
            x = -W / 2 + (c + 0.5) * W / cols
            box("Fenetres", WIN, (x, y, z0 + r * dz), (w, 0.2, hh))
            box("Fenetres", "FFFFFF", (x, y - 0.02, z0 + r * dz - hh / 2 - 0.15), (w + 0.6, 0.35, 0.3))

def door(x, D, hdoor=5.5, col="6E4C2E"):
    box("Porte", col, (x, -D / 2 - 0.08, hdoor / 2), (3.0, 0.3, hdoor))
    box("Porte", "FFCD46", (x + 1.0, -D / 2 - 0.3, hdoor / 2), (0.3, 0.15, 0.3))

def chimney(x, y, top, col="9A7A60"):
    box("Cheminee", col, (x, y, top - 2.0), (2.4, 2.4, 6.0))
    box("Cheminee", "5A4A40", (x, y, top + 1.1), (2.9, 2.9, 0.4))

def terrace(x, y, w, d, h=0.5, col="C4B494", rail=True):
    box("Terrasse", col, (x, y, h / 2), (w, d, h))
    if rail:
        for i in range(5):
            px = x - w / 2 + 0.4 + i * (w - 0.8) / 4
            box("Terrasse", "FFFFFF", (px, y - d / 2 + 0.3, h + 0.9), (0.3, 0.3, 1.8))
        box("Terrasse", "FFFFFF", (x, y - d / 2 + 0.3, h + 1.8), (w, 0.35, 0.3))

def garage(x, y, w=11, h=6.5, col="C8CCD6"):
    box("Garage", col, (x, y, h / 2), (w, 0.4, h))
    for k in range(4):
        box("Garage", "A8AEBC", (x, y - 0.22, 1.0 + k * 1.5), (w - 0.6, 0.12, 0.25))

def house(name, W, D, H, wall, roof, kind):
    reset()
    box("Murs", wall, (0, 0, H / 2), (W, D, H))
    box("Murs", "8A8A92", (0, 0, 0.35), (W + 0.4, D + 0.4, 0.7))  # soubassement
    top = H
    if kind == "chalet":
        top = gable(W, D, H, roof, ang=0.55, over=1.5)
        windows_front(W, D, 1, 5, skip=((0, 2),), z0=5.0)
        door(0, D)
        chimney(W / 2 - 6, 0, top - 1)
        terrace(0, -D / 2 - 3, 12, 5)
    elif kind == "tour":
        top = gable(W - 14, D, H, roof, ang=0.45, x0=-7)
        tw = 15
        box("Murs", wall, (W / 2 - tw / 2, 0, 25), (tw, tw - 1, 50))
        cone("Toit", roof, (W / 2 - tw / 2, 0, 50 + 2), tw / 2 + 1.5, 0.4, 8, v=4, rot=(0, 0, math.radians(45)))
        windows_front(W - 15, D, 2, 3, skip=((0, 1),), z0=3.5)
        for k in range(4):
            box("Fenetres", WIN, (W / 2 - tw / 2, -(tw - 1) / 2 - 0.05, 12 + k * 9), (2.4, 0.2, 3.0))
        door(-6, D)
        chimney(-W / 2 + 6, 3, H + 5)
    elif kind == "auvent":
        top = gable(W, D, H, roof, ang=0.4)
        windows_front(W, D, 1, 4, skip=((0, 0), (0, 1)), z0=5.0, y=-D / 2 - 0.05)
        door(8, D)
        garage(-12, -D / 2 - 0.2)  # portail de garage
        box("Auvent", "B06046", (-12, -D / 2 - 3.0, 7.6), (14, 6.0, 0.5), rot=(0.12, 0, 0))
        for sx in (-18.4, -5.6):
            cyl("Poteau", "6E4C2E", (sx, -D / 2 - 5.4, 3.6), 0.4, 7.2, v=10)
        chimney(W / 2 - 5, 0, top - 1)
    elif kind == "garage":
        top = gable(W - 14, D, H, roof, ang=0.42, x0=7)
        box("Murs", wall, (-W / 2 + 8, 0, 4.5), (16, D - 2, 9))
        box("Toit", "8A5A40", (-W / 2 + 8, 0, 9.4), (18, D, 0.8))
        garage(-W / 2 + 8, -D / 2 + 0.9, w=11, h=7)
        windows_front(W - 14, D, 1, 3, z0=5.0, y=-D / 2 - 0.05)
        for f in (0,):  # decale la facade des fenetres vers la maison (x0=7)
            pass
        door(7, D)
        terrace(8, D / 2 + 3, 20, 6, h=0.6)  # terrasse de reference
        chimney(W / 2 - 6, 0, top - 1)
    elif kind == "villa":
        box("Toit", roof, (0, 0, H + 0.4), (W + 2.4, D + 2.4, 0.8))
        box("Murs", wall, (-W / 2 + 10, 0, H + 3.5), (18, D - 2, 7))
        box("Toit", roof, (-W / 2 + 10, 0, H + 7.4), (20, D, 0.8))
        for c in range(4):
            x = -W / 2 + (c + 0.5) * W / 4
            box("Fenetres", WIN, (x, -D / 2 - 0.05, 6.5), (7.0, 0.2, 5.5))
        box("Fenetres", WIN, (-W / 2 + 10, -(D - 2) / 2 - 0.05, H + 3.5), (9, 0.2, 4))
        door(6, D, hdoor=6.5, col="3A3A42")
        terrace(-4, -D / 2 - 3.5, 22, 7, h=0.6)
    elif kind == "grand":
        top = gable(W - 16, D, H, roof, ang=0.38)
        for sx in (-1, 1):
            box("Murs", wall, (sx * (W / 2 - 8), 0, H / 2 + 2), (16, D - 3, H + 4))
            box("Toit", roof, (sx * (W / 2 - 8), 0, H + 4.6), (18, D - 1, 0.9))
            for r in range(2):
                box("Fenetres", WIN, (sx * (W / 2 - 8), -(D - 3) / 2 - 0.05, 4 + r * 6), (3, 0.2, 3.4))
        windows_front(W - 16, D, 2, 3, z0=4.0, dz=6.0, skip=((0, 1),), y=-D / 2 - 0.05)
        door(0, D, hdoor=7.0)
        for sx in (-3, 3):
            cyl("Poteau", "F2F2F2", (sx * 1.1, -D / 2 - 2.8, 4.0), 0.7, 8, v=14)
        box("Terrasse", "C4B494", (0, -D / 2 - 3, 0.3), (10, 5.5, 0.6))
        box("Toit", roof, (0, -D / 2 - 3, 8.4), (11, 6, 0.6))
        chimney(-6, 3, top - 1); chimney(6, 3, top - 1)
    return export(os.path.join(OUT, name + ".fbx"))

# (nom, plus grande arete, profondeur, hauteur murs, murs, toit, type)
res["house_l2"] = house("house_l2", 52, 14, 10, "C9A26B", "8A3A2A", "chalet")
res["house_l3"] = house("house_l3", 54, 16, 12, "D9C8A0", "5A6A8A", "tour")
res["house_l4"] = house("house_l4", 56, 12, 12, "E6DCC8", "B04A3A", "auvent")
res["house_l5"] = house("house_l5", 60, 14, 13, "DCD6CC", "4A5A6A", "garage")
res["house_l6"] = house("house_l6", 62, 14, 12, "F2F2F2", "3A3A42", "villa")
res["house_l7"] = house("house_l7", 64, 16, 14, "E8D8B8", "7A3A32", "grand")

# ---- base.level1 : enclos 52 x 52, entree -Y
reset()
cyl("Sol", "5CB256", (0, 0, 0.15), 1, 0.3)  # remplace plus bas
bpy.ops.object.delete()
for side in range(4):
    for i in range(13):
        t = -24 + i * 4
        if side == 0:
            if abs(t) < 4: continue
            pos = (t, -25, 1.6)
        elif side == 1: pos = (t, 25, 1.6)
        elif side == 2: pos = (-25, t, 1.6)
        else: pos = (25, t, 1.6)
        cyl("Poteau", "8A5A30", pos, 0.35, 3.2, v=8)
for (cx, cy, sx, sy) in [(-14, -25, 22, 0.3), (14, -25, 22, 0.3), (0, 25, 50, 0.3), (-25, 0, 0.3, 50), (25, 0, 0.3, 50)]:
    for z in (1.2, 2.4):
        box("Barriere", "A97A44", (cx, cy, z), (sx, sy, 0.35))
for sx in (-1, 1):
    cyl("Poteau", "6E4C2E", (sx * 4.2, -25, 2.2), 0.5, 4.4, v=10)
box("Porte", "6E4C2E", (0, -25, 4.7), (9.4, 0.4, 0.6))
box("Terrasse", "C4B494", (0, -21, 0.1), (7.6, 6, 0.2))
res["base_level1"] = export(os.path.join(OUT, "base_level1.fbx"))

# ---- base.level8 : chateau dore 68
reset()
G, G2 = "FFCD46", "E6B030"
box("Murs", G, (0, 6, 9), (46, 30, 18))
box("Murs", G2, (0, 6, 0.5), (48, 32, 1.0))
for sx in (-1, 1):
    for sy in (-1, 1):
        x, y = sx * 27, 6 + sy * 17
        cyl("Murs", G, (x, y, 14), 6.0, 28, v=16)
        cone("Toit", "C8323C", (x, y, 31), 7.0, 0.3, 7, v=16)
        for k in range(2):
            box("Fenetres", WIN, (x, y - 5.95, 11 + k * 8), (1.6, 0.3, 3.0))
cyl("Murs", G, (0, 6, 25), 8.0, 14, v=20)
cone("Toit", "C8323C", (0, 6, 36.5), 9.5, 0.3, 9, v=20)
box("Porte", "6E4C2E", (0, -9.1, 5), (7, 0.5, 10))
box("Porte", G2, (0, -9.4, 10.6), (8.2, 0.4, 1.4))
for i in range(-3, 4):
    box("Murs", G2, (i * 6.2, -9.1, 18.8), (3.0, 0.8, 1.6))
for r in range(2):
    for c in (-3, -1, 1, 3):
        if r == 0 and c in (-1, 1): continue
        box("Fenetres", WIN, (c * 5.5, -9.05, 6 + r * 6.5), (2.6, 0.2, 3.6))
box("Terrasse", "C4B494", (0, -14, 0.3), (12, 8, 0.6))
res["base_level8"] = export(os.path.join(OUT, "base_level8.fbx"))
print(res)
