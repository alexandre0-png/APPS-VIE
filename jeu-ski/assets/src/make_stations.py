# Lot 1 : gares de gondole (bas / haut).  Axe de la remontee le long de X, devant = -Y.  Usage : python3 make_stations.py [nom...]
import sys
from bld_lib import *

def station(name, top):
    reset(); W, D = 58.0, 34.0; fz = 1.2; wh = 14.0; yo = D / 2 + 3.0; ze = fz + wh
    box("Dalle", "8D8A86", "pierre", (0, 0, fz / 2), (70, 40, fz), bev=0.15)
    # murs : pierre en bas (5), bois au-dessus, ouvertures de passage des cabines aux deux extremites
    box("MursArriere", "A39C92", "pierre", (0, D / 2 - 0.5, fz + 3.0), (W, 1.0, 6.0))
    box("MursArriere", "7A5A3E", "rondins", (0, D / 2 - 0.5, fz + 6.0 + 4.0), (W, 1.0, 8.0))
    for sx in (-1, 1):
        xw = sx * (W / 2 - 0.5)
        # mur d'extremite : ouverture 18 x 12 centree (couvre la voie montante y=-4 et la voie de retour y=+4, cabines de 8 studs)
        box("MursCote", "A39C92", "pierre", (xw, -13.0, fz + 7.0), (1.0, 8.0, 14.0)); box("MursCote", "A39C92", "pierre", (xw, 13.0, fz + 7.0), (1.0, 8.0, 14.0))
        box("MursCote", "7A5A3E", "rondins", (xw, 0, fz + 13.0), (1.0, 18.0, 2.0))
        for y in (-9.25, 9.25): box("Cadre", "5A4636", "bois", (xw, y, fz + 6.0), (1.3, 0.5, 12.0))
        box("Cadre", "5A4636", "bois", (xw, 0, fz + 12.0), (1.3, 18.5, 0.6))
    # facade avant : soubassement, poteaux, grandes baies
    box("MursAvant", "A39C92", "pierre", (0, -D / 2 + 0.5, fz + 1.8), (W, 1.0, 3.6))
    for i in range(9): box("Poteau", "6B4A2E", "bois", (-W / 2 + 1.0 + i * (W - 2.0) / 8, -D / 2 + 0.5, fz + 8.6), (1.0, 1.1, 10.0), bev=0.05)
    box("Linteau", "6B4A2E", "bois", (0, -D / 2 + 0.5, ze - 0.6), (W, 1.2, 1.2))
    box("Vitres", "A9D3EA", None, (0, -D / 2 + 0.55, fz + 8.6), (W - 2, 0.2, 9.4))
    box("Fenetres", GLOW, None, (0, -D / 2 + 0.4, fz + 5.5), (W - 4, 0.1, 3.0))
    box("Enseigne", "23405E", None, (0, -D / 2 - 0.4, ze - 2.2), (20, 0.1, 2.4)); box("Cadre", "5A4636", "bois", (0, -D / 2 - 0.1, ze - 2.2), (20.8, 0.5, 3.2))
    # toit : pignon bas (gare basse) ou toit monopente (gare haute)
    if not top:
        gable(-W / 2 - 3, W / 2 + 3, yo, ze, ze + 6.5, 1.0, "4A4A52", "bardeaux")
        pignons(-W / 2, W / 2, D / 2, ze, ze + 6.5, "7A5A3E")
        slope_snow(-W / 2 - 3, W / 2 + 3, yo, ze, ze + 6.5, 1.2, seed=3, cell=3.5)
        zr = ze + 6.5
    else:
        h0 = ze + 9.5; h1 = ze + 1.0
        a = math.atan2(h0 - h1, 2 * yo)
        prism_x("Toit", "4A4A52", "bardeaux", [(-yo, h1), (yo, h0), (yo, h0 - 1.0), (-yo, h1 - 1.0)], -W / 2 - 3, W / 2 + 3, smooth=30)
        prism_x("Pignon", "7A5A3E", "rondins", [(-D / 2, ze - 0.2), (D / 2, ze - 0.2), (D / 2, h0 - 1.4), (-D / 2, h1 - 1.0 + 0.5)], -W / 2, W / 2, smooth=30)
        c, s = math.cos(a), math.sin(a)
        snow_slab("Neige", (0, 0, (h0 + h1) / 2 + 0.05), (1, 0, 0), (0, c, s), W + 6.4, math.hypot(2 * yo, h0 - h1) + 0.3, thick=1.2, seed=7, cell=3.5, sink=0.5, edge=0.55, lump=0.4, droop=0.5)
        zr = h0
    # interieur : roue de renvoi (rayon 4.4) centree entre les deux voies (y=-4 montee, y=+4 retour, ecart RETURN_OFFSET = 8 de LiftLogic)
    wx = 12.0 if top else -12.0; wz = fz + 7.6
    lathe("Roue", "6B727C", "metal", [(4.0, 0.0), (4.5, 0.0), (4.5, 1.1), (4.0, 1.1), (3.7, 0.9), (3.7, 0.2)], seg=32, loc=(wx, 0, wz))
    cyl("Moyeu", "4A4F57", "metal", (wx, 0, wz + 0.5), 1.0, 1.6, seg=14)
    for k in range(6):
        a = k * math.pi / 3; rod("Rayons", "7C848E", "metal", (wx, 0, wz + 0.55), (wx + math.cos(a) * 3.9, math.sin(a) * 3.9, wz + 0.55), 0.18, seg=5)
    rod("Axe", "4A4F57", "metal", (wx, 0, fz), (wx, 0, wz + 0.5), 0.7, seg=10)
    for yr in (-4.0, 4.0):
        rod("Rail", "8E96A0", "metal", (wx, yr if False else yr, wz + 1.2), (wx + (W / 2 - 1 - wx) * (1 if not top else -1) * 0 + (W / 2 - 1 if not top else -(W / 2 - 1)) - wx * 0, yr, wz + 1.2), 0.3, seg=6) if False else None
    for yr in (-4.0, 4.0):
        x0 = wx; x1 = (W / 2 - 1) if not top else -(W / 2 - 1)
        rod("Rail", "8E96A0", "metal", (x0, yr, wz + 1.2), (x1, yr, wz + 1.2), 0.3, seg=6)
    # quai d'embarquement + garde-corps
    box("Quai", "6A6660", "pierre", (0, -11.7, fz + 0.3), (W - 4, 6.0, 0.6))
    for i in range(10): box("Portillon", "D9A441", "metal", (-20 + i * 4.4, -13.5, fz + 1.6), (0.3, 0.3, 2.2))
    rod("Lisse", "D9A441", "metal", (-20, -13.5, fz + 2.5), (19.6, -13.5, fz + 2.5), 0.15, seg=5)
    if top:
        box("Escalier", "8D8A86", "pierre", (-34.5, -4, fz + 0.5), (3.0, 10, 1.0)); box("Escalier", "8D8A86", "pierre", (-33.0, -4, fz + 1.0), (3.0, 10, 2.0))
        chimney(-12, 8, ze, zr + 3.0, 3.0)
    else:
        chimney(14, 8, ze, zr + 3.4, 3.4)
        box("Rampe", "8D8A86", "pierre", (-34.0, -4, fz + 0.5), (3.0, 10, 1.0))
    rafters(-W / 2 - 3, W / 2 + 3, -yo + 1.0, ze - 1.0)
    rod("Antenne", "8E96A0", "metal", (-24, 8, zr), (-24, 8, zr + 5.5), 0.12, 0.06, seg=6)
    export(name, (70, 30, 40), views=[(-35, 18), (90, 4)])

ALL = {"Gondola_StationBottom": lambda: station("Gondola_StationBottom", False), "Gondola_StationTop": lambda: station("Gondola_StationTop", True)}
if __name__ == "__main__":
    for k in (sys.argv[1:] or ALL): ALL[k]()
