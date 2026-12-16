# Lot remontees v2 (photorealisme) : cabine de telecabine realiste. Usage : python3 make_lift_pbr.py [nom...]
import sys
from lib_ski import *
from lib_ski import _mw, bevel_bm, reg
RED = "B3261E"; WHITE = "E9ECEF"; ALU = "B8BEC6"; DARKM = "2A2D33"; RUB = "1C1C1E"; SEAT = "3A3F47"

def rbox(name, hexc, key, loc, size, bev, seg=5, smooth=80):
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts: v.co.x *= size[0]; v.co.y *= size[1]; v.co.z *= size[2]
    bevel_bm(bm, bev, seg)
    return reg(bm, name, hexc, key, smooth, _mw(loc, (0, 0, 0), (1, 1, 1)))

def cabin():
    reset()
    # Caisse peinte (jupe) avec arrondis larges, pare-chocs caoutchouc
    rbox("Caisse", RED, None, (0, 0, 1.55), (7.7, 7.7, 2.3), 0.55)
    rbox("Pare-chocs", RUB, "caoutchouc", (0, 0, 0.62), (8.0, 8.0, 0.42), 0.18, seg=4)
    rbox("Plancher", "58524C", "bois", (0, 0, 2.72), (7.2, 7.2, 0.12), 0.04, seg=2)
    # Vitrage : coque epaisse arrondie, un seul volume en verre
    rbox("Vitre", "9FC3D6", None, (0, 0, 4.15), (7.5, 7.5, 3.0), 0.62)
    # Montants alu : 4 coins + 2 par face (portes coulissantes), lisses de bas et de haut
    for sx in (-1, 1):
        for sy in (-1, 1): rbox("Alu", ALU, "metal", (sx * 3.74, sy * 3.74, 4.15), (0.34, 0.34, 3.05), 0.12, seg=3)
    for k in (-1, 1):
        for sgn in (-1, 1):
            rbox("Alu", ALU, "metal", (k * 0.9, sgn * 3.77, 4.15), (0.16, 0.14, 3.0), 0.05, seg=2)
            rbox("Alu", ALU, "metal", (sgn * 3.77, k * 0.9, 4.15), (0.14, 0.16, 3.0), 0.05, seg=2)
    rbox("Alu", ALU, "metal", (0, 0, 2.86), (7.7, 7.7, 0.16), 0.06, seg=2)
    rbox("Alu", ALU, "metal", (0, 0, 5.66), (7.7, 7.7, 0.16), 0.06, seg=2)
    # Joints de portes (rainures sombres) sur les quatre faces, poignees
    for sgn in (-1, 1):
        box("Joint", DARKM, None, (0, sgn * 3.81, 4.15), (0.05, 0.05, 2.95)); box("Joint", DARKM, None, (sgn * 3.81, 0, 4.15), (0.05, 0.05, 2.95))
    # Bandeau de marque sur la jupe
    for sgn in (-1, 1):
        rbox("Peint", WHITE, None, (0, sgn * 3.87, 1.75), (3.6, 0.06, 0.42), 0.02, seg=2)
        rbox("Peint", WHITE, None, (sgn * 3.87, 0, 1.75), (0.06, 3.6, 0.42), 0.02, seg=2)
    # Banquettes et barre de maintien
    for sy in (-1, 1):
        rbox("Siege", SEAT, "toile", (0, sy * 2.75, 3.3), (6.2, 1.15, 0.5), 0.12, seg=3)
        rbox("Siege", SEAT, "toile", (0, sy * 3.2, 4.0), (6.2, 0.35, 1.3), 0.12, seg=3)
    rod("Barre", ALU, "metal", (0, -1.0, 3.3), (0, -1.0, 5.0), 0.1, seg=8)
    # Toit blanc bombe + lanterneau + antenne
    rbox("Toit", WHITE, None, (0, 0, 6.05), (7.9, 7.9, 0.75), 0.36, seg=6)
    rbox("Toit", WHITE, None, (0, 0, 6.6), (4.2, 4.2, 0.45), 0.2, seg=5)
    rbox("Lanterneau", DARKM, None, (2.2, 1.8, 6.4), (1.3, 1.0, 0.3), 0.08, seg=3)
    rod("Antenne", DARKM, None, (-2.2, -1.8, 6.4), (-2.2, -1.8, 7.2), 0.07, 0.04, seg=6)
    # Suspente : bras en fourche, axe, mors de pince et poulie de fermeture
    rod("Suspente", ALU, "metal", (-1.5, 0, 6.8), (0, 0, 8.0), 0.2, 0.15, seg=10)
    rod("Suspente", ALU, "metal", (1.5, 0, 6.8), (0, 0, 8.0), 0.2, 0.15, seg=10)
    rod("Suspente", ALU, "metal", (0, 0, 6.8), (0, 0, 8.55), 0.34, 0.26, seg=12)
    rbox("Pince", DARKM, "metal", (0, 0, 8.45), (1.5, 0.9, 0.9), 0.2, seg=4)
    cyl("Pince", DARKM, "metal", (0, 0.0, 8.95), 0.42, 0.28, seg=16, rot=(math.pi / 2, 0, 0))
    export("Gondola_Cabin", (8, 9, 8), views=[(-35, 18), (145, 12)])

ALL = {"Gondola_Cabin": cabin}
if __name__ == "__main__":
    for k in (sys.argv[1:] or ALL): ALL[k]()
