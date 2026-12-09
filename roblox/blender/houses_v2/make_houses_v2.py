# Chipe-Oeufs DA semi-realiste : maisons l3 a l7, enclos (level1), chateau (level8). Entrables, textures, noms Nom__RRGGBB__cle.
# Usage : TEXDIR=<textures> python3 make_houses_v2.py <sortie>
import sys, os
from lib_tex2 import *
OUT = sys.argv[1]; os.makedirs(OUT, exist_ok=True)
WALL = "F2EAD8"; Z0 = 1.0; TH = 1.0

def wall(axis, fixed, a0, a1, H, openings, hexc=WALL, key="crepi", name="Murs"):
    cur = a0
    def seg(p0, p1, z0, z1):
        if p1 - p0 < 0.05 or z1 - z0 < 0.05: return
        c = (p0 + p1) / 2; zc = (z0 + z1) / 2
        B(name, hexc, (c, fixed, zc) if axis == "x" else (fixed, c, zc), (p1 - p0, TH, z1 - z0) if axis == "x" else (TH, p1 - p0, z1 - z0), key)
    for (c, w, z0, z1) in sorted(openings):
        seg(cur, c - w / 2, Z0, Z0 + H); seg(c - w / 2, c + w / 2, Z0, z0); seg(c - w / 2, c + w / 2, z1, Z0 + H); cur = c + w / 2
    seg(cur, a1, Z0, Z0 + H)

def fen(x, y, z0, z1, axis="x", w=3.4, shutters=True):
    zc = (z0 + z1) / 2; hh = z1 - z0
    B("Vitre", "9CC8E8", (x, y, zc) if axis == "x" else (y, x, zc), (w, 0.15, hh) if axis == "x" else (0.15, w, hh))
    for s in (-1, 1):
        if axis == "x":
            B("CadreFen", "5A3C28", (x + s * (w / 2 + 0.15), y, zc), (0.3, 0.7, hh + 0.6), "bois")
            if shutters: B("Volet", "6E8E5A", (x + s * (w / 2 + 0.9), y - 0.45, zc), (0.9, 0.2, hh), "bois")
        else:
            B("CadreFen", "5A3C28", (y, x + s * (w / 2 + 0.15), zc), (0.7, 0.3, hh + 0.6), "bois")
    if axis == "x":
        B("Appui", "A8A8B0", (x, y - 0.4, z0 - 0.15), (w + 1.0, 0.9, 0.3), "pierre"); B("CadreFen", "5A3C28", (x, y, z1 + 0.15), (w + 0.6, 0.7, 0.3), "bois")

def door(x, fy, DW=3.8, DH=6.8, col="8A5A30"):
    B("Linteau", "5A3C28", (x, fy - 0.15, Z0 + DH + 0.35), (DW + 1.4, 0.7, 0.7), "bois")
    for s in (-1, 1): B("CadrePorte", "5A3C28", (x + s * (DW / 2 + 0.2), fy - 0.1, Z0 + DH / 2), (0.4, 0.8, DH), "bois")
    B("Porte", col, (x, fy + 0.35, Z0 + (DH - 0.2) / 2), (DW - 0.2, 0.3, DH - 0.2), "bois")
    B("Poignee", "C8CCD6", (x + DW / 2 - 0.6, fy, Z0 + 3.4), (0.25, 0.25, 0.25), "metal")
    B("Seuil", "A8A8B0", (x, fy - 0.9, 0.3), (DW + 1.2, 1.4, 0.6), "pierre"); B("Marche", "A8A8B0", (x, fy - 2.0, 0.15), (DW + 2.2, 1.2, 0.3), "pierre")

def shell(W, D, H, front, back, left, right, cx=0.0, cy=0.0):
    fy, by = cy - D / 2, cy + D / 2
    wall("x", fy, cx - W / 2, cx + W / 2, H, front); wall("x", by, cx - W / 2, cx + W / 2, H, back)
    wall("y", cx - W / 2, fy + TH / 2, by - TH / 2, H, left); wall("y", cx + W / 2, fy + TH / 2, by - TH / 2, H, right)
    for (loc, size) in [((cx, fy - 0.15, Z0 / 2), (W + 0.6, TH + 0.3, Z0)), ((cx, by + 0.15, Z0 / 2), (W + 0.6, TH + 0.3, Z0)),
                        ((cx - W / 2 - 0.15, cy, Z0 / 2), (TH + 0.3, D - TH, Z0)), ((cx + W / 2 + 0.15, cy, Z0 / 2), (TH + 0.3, D - TH, Z0))]:
        B("Soubassement", "A8A8B0", loc, size, "pierre")
    B("Sol", "B98A5A", (cx, cy, Z0 - 0.15), (W - TH, D - TH, 0.3), "bois")
    for x in (cx - W / 2, cx + W / 2):
        for y in (fy - 0.2, by + 0.2): B("Colombage", "5A3C28", (x, y, Z0 + H / 2), (0.9, 0.5, H), "bois")

def gable(W, D, H, cx=0.0, cy=0.0, rise=6.0, over=1.8, col="C46E50", ridge="8A3A2A"):
    ang = math.atan2(rise, D / 2); run = D / 2 + over; slope = math.hypot(run, run * rise / (D / 2))
    for s in (-1, 1):
        B("Toit", col, (cx, cy + s * run / 2, Z0 + H + rise / 2 - (over * rise / (D / 2)) / 2 + 0.2), (W + 2 * over, slope, 0.6), "tuile", rot=(-s * ang, 0, 0))
    B("Faitage", ridge, (cx, cy, Z0 + H + rise + 0.45), (W + 2 * over + 0.2, 1.2, 0.7), "tuile")
    for xg in (cx - W / 2, cx + W / 2): prism("Pignon", WALL, "crepi", [(cy - D / 2, Z0 + H), (cy + D / 2, Z0 + H), (cy, Z0 + H + rise)], xg - 0.5, xg + 0.5)
    for x in (cx - W / 2 + 6, cx - W / 6, cx + W / 6, cx + W / 2 - 6): B("Tirant", "5A3C28", (x, cy, Z0 + H - 0.4), (0.6, D - 1, 0.6), "bois")

def chimney(x, y, top):
    B("Cheminee", "A8A8B0", (x, y, top / 2 + 0.5), (2.6, 2.6, top), "pierre"); B("CheminéeTete", "6E6E78", (x, y, top + 0.8), (3.2, 3.2, 0.6), "pierre")

def furniture(cx, cy, W, D):
    B("Table", "8A5A30", (cx - W / 5, cy + 1, Z0 + 2.6), (5.0, 3.0, 0.3), "bois")
    for s in (-1, 1): B("PiedTable", "6E4C2E", (cx - W / 5 + s * 2.2, cy + 1, Z0 + 1.3), (0.4, 2.4, 2.6), "bois")
    for s in (-1, 1): B("Chaise", "8A5A30", (cx - W / 5 + s * 1.4, cy - 2.3, Z0 + 1.6), (1.4, 1.4, 0.25), "bois"); B("Chaise", "6E4C2E", (cx - W / 5 + s * 1.4, cy - 3.0, Z0 + 2.6), (1.4, 0.25, 2.0), "bois")
    B("Lit", "6E4C2E", (cx - W / 2 + 4.5, cy + D / 2 - 3, Z0 + 1.0), (6.0, 3.6, 1.2), "bois"); B("Matelas", "C84A4A", (cx - W / 2 + 4.5, cy + D / 2 - 3, Z0 + 1.8), (5.6, 3.2, 0.7), "tissu")
    B("Etagere", "6E4C2E", (cx, cy + D / 2 - 0.9, Z0 + 4.5), (8.0, 0.9, 0.3), "bois")
    C("Tapis", "C84A4A", (cx + 4, cy - 1.5, Z0 + 0.06), 3.0, 0.12, "tissu", v=20)
    C("Tonneau", "8A5A30", (cx + W / 2 - 4, cy + D / 2 - 3, Z0 + 1.2), 1.1, 2.4, "bois", v=12)
    pet_bed(cx + 6, cy + D / 2 - 3.5); slot("Pet", cx - W / 2 + 4.5, cy - 3.5, Z0 + 0.05); slot("Mob", cx, cy - 4.5, Z0 + 0.05)

def fireplace(x, cy, side=1):
    B("Foyer", "8A8A92", (x - side * 1.8, cy, Z0 + 2.0), (3.0, 6.0, 4.0), "pierre"); B("FoyerTrou", "2A2420", (x - side * 1.5, cy, Z0 + 1.2), (2.6, 3.4, 2.2))

def garage_door(x, fy, w=11, h=6.8):
    for s in (-1, 1): B("CadreGarage", "A8A8B0", (x + s * (w / 2 + 0.3), fy - 0.1, Z0 + h / 2), (0.6, 0.9, h), "pierre")
    B("Linteau", "A8A8B0", (x, fy - 0.1, Z0 + h + 0.3), (w + 1.2, 0.9, 0.6), "pierre")
    B("Portail", "C8CCD6", (x, fy + 0.3, Z0 + h / 2), (w, 0.3, h), "metal")
    for k in range(5): B("Portail", "A8AEBC", (x, fy - 0.0, Z0 + 0.8 + k * 1.3), (w - 0.6, 0.12, 0.2), "metal")

def terrace(x, y, w, d, h=0.6):
    B("Terrasse", "C4B494", (x, y, h / 2), (w, d, h), "pierre")
    for i in range(6):
        px = x - w / 2 + 0.4 + i * (w - 0.8) / 5; B("Rambarde", "F2EAD8", (px, y + d / 2 - 0.3, h + 0.9), (0.3, 0.3, 1.8), "bois")
    B("Rambarde", "F2EAD8", (x, y + d / 2 - 0.3, h + 1.8), (w, 0.35, 0.3), "bois")

import lib_tex2

def slot(kind, x, y, z, r=0.9):
    C("Slot" + kind, "FFFFFF" if kind == "Pet" else "FF0000", (x, y, z), r, 0.1, v=12)
def pet_bed(x, y, z=Z0):
    torus("Panier", "A97A44", (x, y, z + 0.45), 1.3, 0.28); C("Coussin", "C84A4A", (x, y, z + 0.3), 1.15, 0.3, "tissu", v=16)
    C("Gamelle", "C8CCD6", (x + 2.0, y - 0.4, z + 0.2), 0.45, 0.4, "metal", v=12); slot("Pet", x, y, z + 0.5)
def camera(x, y, z, face=-1):
    B("SupportCam", "3A3A42", (x, y - face * 0.1 * -1, z + 0.5), (0.3, 0.6, 0.3), "metal"); B("Camera", "3A3A42", (x, y + face * 0.7, z), (0.7, 1.2, 0.6), "metal"); S("Lentille", "2A6AE0", (x, y + face * 1.35, z), 0.22)
def alarm(x, y):
    C("Mat", "3A3A42", (x, y, 1.6), 0.15, 3.2, "metal", v=8); S("Alarme", "FF3030", (x, y, 3.4), 0.45, (1, 1, 1.2))
def kennel(x, y):
    B("Niche", "96622C", (x, y, Z0 + 1.6), (4.4, 3.6, 3.2), "bois")
    B("NicheToit", "C46E50", (x - 0, y - 1.3, Z0 + 3.8), (5.0, 2.6, 0.4), "tuile", rot=(0.5, 0, 0)); B("NicheToit", "C46E50", (x, y + 1.3, Z0 + 3.8), (5.0, 2.6, 0.4), "tuile", rot=(-0.5, 0, 0))
    B("NicheTrou", "2A2420", (x, y - 1.82, Z0 + 1.3), (2.0, 0.1, 2.2)); slot("Pet", x, y - 3.6, Z0 + 0.15)
def exterior(W, D, cx=0.0):
    kennel(cx - W / 2 - 4.5, -D / 2 + 3); camera(cx + W / 2 - 3, -D / 2 - 0.5, Z0 + 8.0); alarm(cx - W / 2 - 1.6, -D / 2 - 3.5)
    B("Panneau", "C8323C", (cx - W / 2 - 1.6, -D / 2 - 3.5 - 0.0, 1.0), (0.1, 0.1, 0.1))
def new(): reset(); lib_tex2._m.clear()

# ---- l3 maison-tour : corps + tour de pierre a toit conique
new(); W, D, H = 32, 16, 9
shell(W, D, H, [(-6, 3.8, Z0, Z0 + 6.8), (-14, 3.4, Z0 + 3.2, Z0 + 6.6), (4, 3.4, Z0 + 3.2, Z0 + 6.6)], [(-8, 3.4, Z0 + 3.2, Z0 + 6.6), (6, 3.4, Z0 + 3.2, Z0 + 6.6)], [(0, 3.4, Z0 + 3.2, Z0 + 6.6)], [])
door(-6, -D / 2); fen(-14, -D / 2, Z0 + 3.2, Z0 + 6.6); fen(4, -D / 2, Z0 + 3.2, Z0 + 6.6)
gable(W, D, H, rise=5.5); furniture(0, 0, W, D); chimney(-W / 2 + 4, 3, 17)
tx, ty, tr, th = W / 2 + 5.0, 0, 6.2, 34
C("Tour", "A8A8B0", (tx, ty, th / 2 + Z0), tr, th, "pierre", v=24); C("TourBase", "8A8A92", (tx, ty, 1.0), tr + 0.5, 1.4, "pierre", v=24)
CN("ToitTour", "C46E50", (tx, ty, th + Z0 + 4.2), tr + 1.6, 0.3, 8.4, "tuile", v=24)
C("TourPlancher", "B98A5A", (tx, ty, Z0 + 0.1), tr - 0.4, 0.3, "bois", v=24)
for k in range(4):
    for s in (-1, 1): B("Vitre", "9CC8E8", (tx, ty - tr + 0.0, Z0 + 8 + k * 6.5), (1.8, 0.2, 3.2)); break
for k in range(4): B("CadreFen", "5A3C28", (tx, ty - tr - 0.05, Z0 + 8 + k * 6.5), (2.4, 0.3, 4.0), "bois")
B("Passage", "2A2420", (W / 2 + 0.2, 0, Z0 + 3.4), (0.3, 3.6, 6.8))
exterior(W, D)
finish(os.path.join(OUT, "house_l3_v2.fbx"))

# ---- l4 maison a l'auvent + portail de garage
new(); W, D, H = 42, 16, 9
shell(W, D, H, [(6, 3.8, Z0, Z0 + 6.8), (-2, 3.4, Z0 + 3.2, Z0 + 6.6), (15, 3.4, Z0 + 3.2, Z0 + 6.6), (-17, 11.6, Z0, Z0 + 7.0)], [(-10, 3.4, Z0 + 3.2, Z0 + 6.6), (6, 3.4, Z0 + 3.2, Z0 + 6.6), (16, 3.4, Z0 + 3.2, Z0 + 6.6)], [(0, 3.4, Z0 + 3.2, Z0 + 6.6)], [])
door(6, -D / 2); fen(-2, -D / 2, Z0 + 3.2, Z0 + 6.6); fen(15, -D / 2, Z0 + 3.2, Z0 + 6.6)
garage_door(-17, -D / 2)
gable(W, D, H, rise=5.0, col="B04A3A", ridge="8A3A2A")
B("Auvent", "B06046", (-17, -D / 2 - 3.2, Z0 + 8.2), (14, 6.4, 0.5), "tuile", rot=(0.12, 0, 0))
for sx in (-23.4, -10.6): C("Poteau", "6E4C2E", (sx, -D / 2 - 5.8, Z0 + 4.0), 0.4, 8.0, "ecorce", v=10)
furniture(8, 0, 24, D); chimney(W / 2 - 4, 3, 17)
exterior(W, D)
finish(os.path.join(OUT, "house_l4_v2.fbx"))

# ---- l5 maison au garage + terrasse arriere
new(); W, D, H = 46, 16, 9
shell(W, D, H, [(2, 3.8, Z0, Z0 + 6.8), (-6, 3.4, Z0 + 3.2, Z0 + 6.6), (10, 3.4, Z0 + 3.2, Z0 + 6.6), (-17, 11.6, Z0, Z0 + 7.0)], [(2, 4.0, Z0, Z0 + 6.8), (-8, 3.4, Z0 + 3.2, Z0 + 6.6), (12, 3.4, Z0 + 3.2, Z0 + 6.6)], [], [(0, 3.4, Z0 + 3.2, Z0 + 6.6)])
door(2, -D / 2); fen(-6, -D / 2, Z0 + 3.2, Z0 + 6.6); fen(10, -D / 2, Z0 + 3.2, Z0 + 6.6); garage_door(-17, -D / 2)
gable(W, D, H, rise=5.0, col="8A5A40", ridge="5A3C28")
terrace(2, D / 2 + 3.5, 18, 7)  # terrasse de reference, derriere la porte arriere
furniture(8, 0, 28, D); chimney(W / 2 - 4, -3, 17)
exterior(W, D)
finish(os.path.join(OUT, "house_l5_v2.fbx"))

# ---- l6 villa moderne : toits plats, grandes baies, bardage bois et pierre
new(); W, D, H = 48, 16, 10
shell(W, D, H, [(0, 3.8, Z0, Z0 + 7.2), (-14, 9, Z0 + 1.5, Z0 + 8.2), (14, 9, Z0 + 1.5, Z0 + 8.2)], [(-10, 9, Z0 + 1.5, Z0 + 8.2), (10, 9, Z0 + 1.5, Z0 + 8.2)], [(0, 3.4, Z0 + 3.2, Z0 + 6.6)], [])
door(0, -D / 2, DH=7.0, col="3A3A42")
for x in (-14, 14): fen(x, -D / 2, Z0 + 1.5, Z0 + 8.2, w=9, shutters=False)
B("Toit", "3A3A42", (0, 0, Z0 + H + 0.45), (W + 3, D + 3, 0.9), "pierre")
B("Etage", WALL, (-W / 2 + 12, 0, Z0 + H + 4.4), (24, D - 3, 7.6), "crepi"); B("Toit", "3A3A42", (-W / 2 + 12, 0, Z0 + H + 8.7), (26, D - 1, 0.8), "pierre")
for k in range(3): fen(-W / 2 + 4.5 + k * 7.5, -(D - 3) / 2, Z0 + H + 2.2, Z0 + H + 6.4, shutters=False)
for s in (-1, 1): B("Bardage", "96622C", (s * 8, -D / 2 - 0.2, Z0 + 4), (6, 0.3, 7.4), "bois")
terrace(10, -D / 2 - 4, 18, 7)
furniture(8, 0, 30, D)
exterior(W, D)
finish(os.path.join(OUT, "house_l6_v2.fbx"))

# ---- l7 grande villa : corps central, deux ailes, colonnes
new(); W, D, H = 50, 18, 10
shell(W, D, H, [(0, 4.2, Z0, Z0 + 7.6), (-8, 3.4, Z0 + 3.4, Z0 + 7.0), (8, 3.4, Z0 + 3.4, Z0 + 7.0), (-18, 3.4, Z0 + 3.4, Z0 + 7.0), (18, 3.4, Z0 + 3.4, Z0 + 7.0)],
      [(-14, 3.4, Z0 + 3.4, Z0 + 7.0), (0, 3.4, Z0 + 3.4, Z0 + 7.0), (14, 3.4, Z0 + 3.4, Z0 + 7.0)], [(0, 3.4, Z0 + 3.4, Z0 + 7.0)], [(0, 3.4, Z0 + 3.4, Z0 + 7.0)])
door(0, -D / 2, DW=4.2, DH=7.6, col="6E4C2E")
for x in (-8, 8, -18, 18): fen(x, -D / 2, Z0 + 3.4, Z0 + 7.0)
gable(W - 20, D, H, rise=6.5, col="7A3A32", ridge="5A2A24")
for sx in (-1, 1):
    B("Aile", WALL, (sx * (W / 2 - 5), 0, Z0 + H / 2 + 2), (10, D - 1, H + 4), "crepi"); B("Toit", "7A3A32", (sx * (W / 2 - 5), 0, Z0 + H + 4.4), (12.4, D + 1.6, 0.8), "tuile")
for sx in (-1, 1): C("Colonne", "F2F2F2", (sx * 3.6, -D / 2 - 3.2, Z0 + 4.2), 0.75, 8.4, "pierre", v=14)
B("Portique", "A8A8B0", (0, -D / 2 - 3.2, Z0 + 8.7), (9.6, 5.4, 0.6), "pierre"); B("Terrasse", "C4B494", (0, -D / 2 - 3.2, 0.3), (10, 5.8, 0.6), "pierre")
furniture(0, 0, 28, D); chimney(-8, 4, 18); chimney(8, 4, 18)
exterior(W, D)
finish(os.path.join(OUT, "house_l7_v2.fbx"))

# ---- base_level1 : enclos 50x50 securise : clotures electrifiees, portail laser, poste de garde, niches
new()
for side in range(4):
    for i in range(7):
        t = -24 + i * 8
        if side == 0 and abs(t) < 5: continue
        pos = [(t, -25), (t, 25), (-25, t), (25, t)][side]
        C("Poteau", "6E4C2E", (pos[0], pos[1], 1.4), 0.3, 2.8, "ecorce", v=8)
for (cx, cy, sx, sy) in [(-14, -25, 22, 0.28), (14, -25, 22, 0.28), (0, 25, 50, 0.28), (-25, 0, 0.28, 50), (25, 0, 0.28, 50)]:
    for z in (1.0, 2.0): B("Lisse", "A97A44", (cx, cy, z), (sx, sy, 0.34), "bois")
for sx in (-1, 1):
    C("Poteau", "3A3A42", (sx * 4.2, -25, 2.6), 0.4, 5.2, "metal", v=10); B("Emetteur", "C8CCD6", (sx * 4.2, -24.4, 3.2), (0.5, 0.5, 0.8), "metal")
for z in (1.0, 2.2, 3.4): B("Laser", "FF2020", (0, -25, z), (7.8, 0.08, 0.08))
B("Linteau", "3A3A42", (0, -25, 5.4), (9.4, 0.4, 0.5), "metal"); camera(4.2, -25.6, 5.0)
B("Chemin", "C4B494", (0, -21, 0.1), (7.6, 6, 0.2), "pierre")
for (x, y) in ((-24, -24), (24, -24)): alarm(x, y)
# poste de garde
B("Garde", "96622C", (-14, -19, 2.4), (5, 5, 4.8), "bois"); B("GardeToit", "C46E50", (-14, -19, 5.2), (6.2, 6.2, 0.5), "tuile"); B("Vitre", "9CC8E8", (-14, -21.55, 3.0), (2.4, 0.1, 1.6)); slot("Mob", -14, -22.5, 0.05)
# niches (emplacements de pets) et gamelles
for k, (x, y) in enumerate([(-16, 8), (0, 16), (16, 8)]):
    B("Niche", "96622C", (x, y, 1.4), (4.0, 3.2, 2.8), "bois"); B("NicheToit", "C46E50", (x, y, 3.1), (4.8, 3.8, 0.4), "tuile"); B("NicheTrou", "2A2420", (x, y - 1.62, 1.1), (1.8, 0.1, 2.0)); slot("Pet", x, y - 3.2, 0.05)
for (x, y) in ((-10, -4), (0, -8), (10, -4)): slot("Pet", x, y, 0.05)
finish(os.path.join(OUT, "base_level1_v2.fbx"))

# ---- base_level8 : FORTERESSE D'ELEVAGE (niveau max). Hall d'exposition des pets + chambre forte laser + salle du trone. Entrable.
new(); G, G2 = "FFCD46", "E6B030"; Z0 = 1.0; HH = 18
B("Sol", "D9B56A", (0, 6, 0.5), (48, 32, 1.0), "pierre")
wall("x", -9.5, -23, 23, HH, [(0, 8, Z0, Z0 + 9.5)], hexc=G, key="pierre", name="Murs")
wall("x", 21.5, -23, 23, HH, [], hexc=G, key="pierre", name="Murs")
wall("y", -23, -9.0, 21.0, HH, [], hexc=G, key="pierre", name="Murs"); wall("y", 23, -9.0, 21.0, HH, [], hexc=G, key="pierre", name="Murs")
B("Plafond", G2, (0, 6, Z0 + HH + 0.4), (48, 32, 0.8), "pierre")
for sx in (-1, 1):
    for sy in (-1, 1):
        x, y = sx * 27, 6 + sy * 17
        C("Tour", G, (x, y, 14), 6.0, 28, "pierre", v=18); CN("ToitTour", "C8323C", (x, y, 31), 7.4, 0.3, 7, "tuile", v=18)
        B("Vitre", "9CC8E8", (x, y - 5.95, 18), (1.6, 0.3, 3.0))
        for k in range(3): a = k * 2.1; B("Creneau", G2, (x + 6.2 * math.cos(a), y + 6.2 * math.sin(a), 28.4), (1.4, 1.4, 1.4), "pierre", rot=(0, 0, a))
C("Donjon", G, (0, 6, 29), 8.0, 20, "pierre", v=22); CN("ToitDonjon", "C8323C", (0, 6, 42), 9.8, 0.3, 9, "tuile", v=22)
B("Porte", "6E4C2E", (-1.8, -9.2, 5.5), (3.6, 0.4, 9.0), "bois"); B("Porte", "6E4C2E", (1.8, -9.2, 5.5), (3.6, 0.4, 9.0), "bois")
B("Arche", G2, (0, -9.7, 11.6), (9.4, 0.8, 1.6), "pierre")
for i in (-3, -1, 1, 3): B("Creneau", G2, (i * 6.2, -9.7, Z0 + HH + 1.4), (3.0, 0.8, 1.6), "pierre")
for c in (-14, 14): B("Vitre", "9CC8E8", (c, -9.55, 11), (2.4, 0.2, 4.0))
B("Terrasse", "C4B494", (0, -14, 0.3), (12, 8, 0.6), "pierre")
# interieur : tapis rouge, hall de vitrines a pets (6 emplacements), trone, chambre forte laser, bannieres, torches
B("Tapis", "B02030", (0, 4, Z0 + 0.06), (4.4, 26, 0.12), "tissu")
for k, (x, y) in enumerate([(-9, -3), (9, -3), (-9, 6), (9, 6), (-9, 15), (9, 15)]):
    C("Piedestal", "C4B494", (x, y, Z0 + 1.0), 1.6, 2.0, "pierre", v=14); C("Dome", "9CC8E8", (x, y, Z0 + 3.2), 1.3, 2.2, v=14); slot("Pet", x, y, Z0 + 2.05, r=1.1)
B("Trone", "6E4C2E", (0, 19, Z0 + 1.0), (3.2, 2.4, 2.0), "bois"); B("TroneDos", "B02030", (0, 20.2, Z0 + 3.6), (3.2, 0.5, 3.6), "tissu"); B("Marche", "A8A8B0", (0, 17.0, Z0 + 0.4), (6, 2.0, 0.8), "pierre")
B("ChambreForte", "6E6E78", (-17, 17, Z0 + 4.5), (1.0, 9, 9), "metal"); B("Grille", "3A3A42", (-17, 12.3, Z0 + 4.5), (0.4, 0.4, 9), "metal")
for z in (2.0, 3.4, 4.8): B("Laser", "FF2020", (-20, 12.5, Z0 + z), (6, 0.08, 0.08))
slot("Mob", 0, 10, Z0 + 0.05); slot("Mob", -4, 0, Z0 + 0.05); slot("Mob", 4, 0, Z0 + 0.05)
for sx in (-9, 9): C("Torche", "3A3A42", (sx, -8.0, Z0 + 5.0), 0.15, 1.4, "metal", v=6); S("Flamme", "FFB020", (sx, -8.0, Z0 + 6.0), 0.35, (1, 1, 1.4))
for sx in (-9, 9): B("Banniere", "B02030", (sx, 20.8, Z0 + 8.5), (2.0, 0.1, 5.0), "tissu")
finish(os.path.join(OUT, "base_level8_v2.fbx"))
