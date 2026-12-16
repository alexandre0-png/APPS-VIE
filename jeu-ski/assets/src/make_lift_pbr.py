# Lot remontees v2 (photorealisme) : cabine de telecabine realiste. Usage : python3 make_lift_pbr.py [nom...]
import sys
from lib_ski import *
from lib_ski import _mw, bevel_bm, reg
RED = "B3261E"; WHITE = "E9ECEF"; ALU = "B8BEC6"; DARKM = "2A2D33"; RUB = "1C1C1E"; SEAT = "3A3F47"

LODSEG = [0]
def rbox(name, hexc, key, loc, size, bev, seg=5, smooth=80):
    if LODSEG[0]: seg = 1
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts: v.co.x *= size[0]; v.co.y *= size[1]; v.co.z *= size[2]
    bevel_bm(bm, bev, seg)
    return reg(bm, name, hexc, key, smooth, _mw(loc, (0, 0, 0), (1, 1, 1)))

def cabin(lod=0):
    reset(); LODSEG[0] = lod
    # Caisse peinte (jupe) avec arrondis larges, pare-chocs caoutchouc
    rbox("Caisse", RED, None, (0, 0, 1.55), (7.7, 7.7, 2.3), 0.55)
    rbox("Pare-chocs", RUB, "caoutchouc", (0, 0, 0.62), (8.0, 8.0, 0.42), 0.18, seg=4)
    rbox("Plancher", "58524C", "bois", (0, 0, 2.72), (7.2, 7.2, 0.12), 0.04, seg=2)
    # Vitrage : coque epaisse arrondie, un seul volume en verre
    rbox("Vitre", "9FC3D6", None, (0, 0, 4.15), (7.5, 7.5, 3.0), 0.62)
    # Montants alu : 4 coins + 2 par face (portes coulissantes), lisses de bas et de haut
    for sx in (-1, 1):
        for sy in (-1, 1): rbox("Alu", ALU, "metal", (sx * 3.74, sy * 3.74, 4.15), (0.34, 0.34, 3.05), 0.12, seg=3)
    for k in ((-1, 1) if not lod else ()):
        for sgn in (-1, 1):
            rbox("Alu", ALU, "metal", (k * 0.9, sgn * 3.77, 4.15), (0.16, 0.14, 3.0), 0.05, seg=2)
            rbox("Alu", ALU, "metal", (sgn * 3.77, k * 0.9, 4.15), (0.14, 0.16, 3.0), 0.05, seg=2)
    rbox("Alu", ALU, "metal", (0, 0, 2.86), (7.7, 7.7, 0.16), 0.06, seg=2)
    rbox("Alu", ALU, "metal", (0, 0, 5.66), (7.7, 7.7, 0.16), 0.06, seg=2)
    # Joints de portes (rainures sombres) sur les quatre faces, poignees
    for sgn in ((-1, 1) if not lod else ()):
        box("Joint", DARKM, None, (0, sgn * 3.81, 4.15), (0.05, 0.05, 2.95)); box("Joint", DARKM, None, (sgn * 3.81, 0, 4.15), (0.05, 0.05, 2.95))
    # Bandeau de marque sur la jupe
    for sgn in ((-1, 1) if not lod else ()):
        rbox("Peint", WHITE, None, (0, sgn * 3.87, 1.75), (3.6, 0.06, 0.42), 0.02, seg=2)
        rbox("Peint", WHITE, None, (sgn * 3.87, 0, 1.75), (0.06, 3.6, 0.42), 0.02, seg=2)
    # Banquettes et barre de maintien
    for sy in ((-1, 1) if not lod else ()):
        rbox("Siege", SEAT, "toile", (0, sy * 2.75, 3.3), (6.2, 1.15, 0.5), 0.12, seg=3)
        rbox("Siege", SEAT, "toile", (0, sy * 3.2, 4.0), (6.2, 0.35, 1.3), 0.12, seg=3)
    if not lod: rod("Barre", ALU, "metal", (0, -1.0, 3.3), (0, -1.0, 5.0), 0.1, seg=8)
    # Toit blanc bombe + lanterneau + antenne
    rbox("Toit", WHITE, None, (0, 0, 6.05), (7.9, 7.9, 0.75), 0.36, seg=6)
    rbox("Toit", WHITE, None, (0, 0, 6.6), (4.2, 4.2, 0.45), 0.2, seg=5)
    if not lod: rbox("Lanterneau", DARKM, None, (2.2, 1.8, 6.4), (1.3, 1.0, 0.3), 0.08, seg=3)
    if not lod: rod("Antenne", DARKM, None, (-2.2, -1.8, 6.4), (-2.2, -1.8, 7.2), 0.07, 0.04, seg=6)
    # Suspente : bras en fourche, axe, mors de pince et poulie de fermeture
    rod("Suspente", ALU, "metal", (-1.5, 0, 6.8), (0, 0, 8.0), 0.2, 0.15, seg=10)
    rod("Suspente", ALU, "metal", (1.5, 0, 6.8), (0, 0, 8.0), 0.2, 0.15, seg=10)
    rod("Suspente", ALU, "metal", (0, 0, 6.8), (0, 0, 8.55), 0.34, 0.26, seg=12)
    rbox("Pince", DARKM, "metal", (0, 0, 8.45), (1.5, 0.9, 0.9), 0.2, seg=4)
    cyl("Pince", DARKM, "metal", (0, 0.0, 8.95), 0.42, 0.28, seg=16, rot=(math.pi / 2, 0, 0))
    export("Gondola_Cabin" + ("_LOD1" if lod else ""), (8, 9, 8), views=[(-35, 18), (145, 12)] if not lod else [(-35, 18)])


STEEL = "8D949C"; CONC = "A7A49C"; REDB = "C23127"

def pylon(name, W, H, tiers, lod=0):
    reset(); SG = 28 if not lod else 6
    hm = H - 3.2                      # sommet du mat
    r0 = W * 0.30; r1 = W * 0.17      # rayon base / sommet du mat tubulaire conique
    rbox("Beton", CONC, "pierre", (0, 0, 0.9), (W * 0.98, W * 0.98, 1.8), 0.2 if not lod else 0.0, seg=3)
    for sx in ((-1, 1) if not lod else ()):
        for sy in (-1, 1): cyl("Boulon", STEEL, "metal", (sx * W * 0.36, sy * W * 0.36, 1.95), 0.12, 0.3, seg=8)
    if not lod: cyl("Platine", STEEL, "metal", (0, 0, 2.0), W * 0.38, 0.28, seg=24)
    # mat conique en viroles bridees
    n = tiers
    for i in range(n):
        za = 2.1 + (hm - 2.1) * i / n; zb = 2.1 + (hm - 2.1) * (i + 1) / n
        ra = r0 + (r1 - r0) * i / n; rb = r0 + (r1 - r0) * (i + 1) / n
        band = (i % 4 == 1)
        cyl("Mat", REDB if (band and i > n * 0.45) else STEEL, None if (band and i > n * 0.45) else "metal", ((0), (0), (za + zb) / 2), ra, zb - za, seg=SG, r2=rb)
        if not lod: cyl("Bride", STEEL, "metal", (0, 0, zb), rb * 1.16, 0.18, seg=28)
    # echelle de securite + crinoline cote -Y
    if lod: return pylon_head(name, W, H, hm, lod)
    yl = -r0 * 0.95
    for sx in (-1, 1): rod("Echelle", STEEL, "metal", (sx * 0.28, yl - 0.1, 2.3), (sx * 0.28, yl + 0.0 - (r0 - r1) * 0.0, hm - 1.0), 0.05, seg=6)
    z = 2.6
    while z < hm - 1.2:
        rod("Echelon", STEEL, "metal", (-0.28, yl - 0.1, z), (0.28, yl - 0.1, z), 0.035, seg=5); z += 0.9
    return pylon_head(name, W, H, hm, 0, r0=r0, r1=r1)

def pylon_head(name, W, H, hm, lod, r0=None, r1=None):
    # plateforme de maintenance avec garde-corps
    zp = hm - 1.2
    cyl("Plateforme", STEEL, "metal", (0, 0, zp), W * 0.48, 0.14, seg=24 if not lod else 8)
    for k in range(16 if not lod else 0):
        a = 2 * math.pi * k / 16
        rod("Garde-corps", STEEL, "metal", (math.cos(a) * W * 0.47, math.sin(a) * W * 0.47, zp), (math.cos(a) * W * 0.47, math.sin(a) * W * 0.47, zp + 1.0), 0.04, seg=5)
    for zz in ((zp + 0.55, zp + 1.0) if not lod else ()):
        cyl("Garde-corps", STEEL, "metal", (0, 0, zz), W * 0.47, 0.06, seg=16, caps=False)
    # tete : traverse + deux batteries de galets (fermeture/balancier)
    zt = hm + 0.1
    rbox("Traverse", STEEL, "metal", (0, 0, zt), (W * 0.95, 0.8, 0.7), 0.12, seg=3)
    for sx in (-1, 1):
        xs = sx * W * 0.3
        rbox("Balancier", DARKM, "metal", (xs, 0, zt + 0.95), (0.5, 3.3, 0.45), 0.1, seg=3)
        rod("Fourche", STEEL, "metal", (xs, 0, zt + 0.3), (xs, 0, zt + 0.7), 0.14, seg=8)
        for j in range(5 if not lod else 2):
            yj = ((j - 2) * 0.66) if not lod else (j - 0.5) * 1.3
            cyl("Galet", RUB, "caoutchouc", (xs, yj, zt + 1.45), 0.34, 0.42, seg=16 if not lod else 6, rot=(0, math.pi / 2, 0))
            if not lod: cyl("Moyeu", STEEL, "metal", (xs, yj, zt + 1.45), 0.12, 0.5, seg=8, rot=(0, math.pi / 2, 0))
        for yy in ((-1.4, 1.4) if not lod else ()): rbox("Garde-cable", STEEL, "metal", (xs, yy, zt + 1.9), (0.5, 0.12, 0.7), 0.03, seg=2)
    box("Balise", REDB, None, (0, 0, hm + 2.6), (0.5, 0.5, 0.6))
    export(name, (W, H, W), views=[(-35, 14)])

def pylon_a(): pylon("Pylon_Lift_A", 4, 40, 12)
def pylon_b(): pylon("Pylon_Lift_B", 5, 55, 15)
def pylon_a1(): pylon("Pylon_Lift_A_LOD1", 4, 40, 3, 1)
def pylon_b1(): pylon("Pylon_Lift_B_LOD1", 5, 55, 3, 1)

SEATB = "23262C"

def chair(name, W):
    """siege fixe a pince, avec bulle ouvrante abaissee : coque rembourree, barre de securite, repose-pieds, suspente en Y et pince"""
    reset(); hw = W / 2
    rbox("Assise", SEATB, "toile", (0, -0.2, 1.55), (W - 0.5, 2.2, 0.5), 0.16, seg=4)
    rbox("Dossier", SEATB, "toile", (0, 1.15, 2.85), (W - 0.5, 0.6, 2.3), 0.2, seg=4)
    rbox("Dossier", SEATB, "toile", (0, 1.05, 4.05), (W - 0.9, 0.5, 0.35), 0.12, seg=3)
    for sx in (-1, 1):
        x = sx * (hw - 0.15)
        rbox("Accoudoir", DARKM, "caoutchouc", (x, 0.0, 2.55), (0.4, 2.6, 0.28), 0.1, seg=3)
        rod("Cadre", ALU, "metal", (x, 1.3, 0.9), (x, 1.3, 4.4), 0.16, seg=10)
        rod("Cadre", ALU, "metal", (x, -1.3, 2.55), (x, -1.3, 0.4), 0.13, seg=8)
        rod("Cadre", ALU, "metal", (x, -1.3, 2.55), (x, 1.3, 2.55), 0.13, seg=8)
        rod("Pivot", ALU, "metal", (x, 1.3, 4.4), (0, 1.3, 6.3), 0.14, 0.12, seg=8)
    rod("Repose", ALU, "metal", (-hw + 0.15, -1.3, 0.4), (hw - 0.15, -1.3, 0.4), 0.12, seg=8)
    rbox("Repose-pieds", RUB, "caoutchouc", (0, -1.3, 0.45), (W - 0.8, 0.9, 0.12), 0.04, seg=2)
    rod("Barre", ALU, "metal", (-hw + 0.1, -1.55, 3.9), (hw - 0.1, -1.55, 3.9), 0.12, seg=8)
    for sx in (-1, 1): rod("Barre", ALU, "metal", (sx * (hw - 0.1), -1.55, 3.9), (sx * (hw - 0.2), -0.6, 4.6), 0.1, seg=6)
    rod("Suspente", ALU, "metal", (0, 1.3, 6.2), (0, 1.3, 7.0), 0.3, 0.26, seg=10)
    rbox("Pince", DARKM, "metal", (0, 1.3, 7.15), (1.0, 1.6, 0.8), 0.18, seg=4)
    cyl("Pince", DARKM, "metal", (0, 1.3, 7.55), 0.4, 0.3, seg=14, rot=(math.pi / 2, 0, 0))
    export(name, (W, 7, 4), views=[(-35, 18)])

ALL = {"Gondola_Cabin": cabin, "Gondola_Cabin_LOD1": lambda: cabin(1), "Pylon_Lift_A": pylon_a, "Pylon_Lift_B": pylon_b,
       "Pylon_Lift_A_LOD1": pylon_a1, "Pylon_Lift_B_LOD1": pylon_b1,
       "Chair_3": lambda: chair("Chair_3", 7), "Chair_4": lambda: chair("Chair_4", 9), "Chair_6": lambda: chair("Chair_6", 13)}
if __name__ == "__main__":
    for k in (sys.argv[1:] or ALL): ALL[k]()
