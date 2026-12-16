# Lot 2 : chalets, boutique, bureau, lodge.  Usage : python3 make_buildings.py [nom...]
import sys
from bld_lib import *

def body(W, D, fz, wh, ov, rise, roof="5A4638", rkey="bardeaux", wall="D2B48C", logs=True, snowthick=0.9, ovx=None):
    """fondation + murs + pignons + toit + neige ; renvoie ze, zr, yo"""
    ovx = ov if ovx is None else ovx
    ze = fz + wh; zr = ze + rise; yo = D / 2 + ov
    box("Soubassement", STONE, "pierre", (0, 0, fz / 2), (W + 0.8, D + 0.8, fz), bev=0.1)
    box("Murs", wall, "rondins", (0, 0, fz + wh / 2), (W, D, wh))
    pignons(-W / 2, W / 2, D / 2, ze, zr, wall)
    gable(-W / 2 - ovx, W / 2 + ovx, yo, ze, zr, 0.9, roof, rkey)
    slope_snow(-W / 2 - ovx, W / 2 + ovx, yo, ze, zr, snowthick, seed=int(W))
    if logs: log_ends(W, D, fz + 1.0, ze - 0.5)
    return ze, zr, yo

def chalet_A():
    reset(); W, D = 34, 26; fz = 2.5
    ze, zr, yo = body(W, D, fz, 11, 3.0, 11.0)
    fy = -D / 2
    door(0, fy, z0=fz, w=4.0, h=7.0)
    for x in (-9, 9): window(x, fy, fz + 4.0, 4.0, 4.0)
    for x in (-14.5, 14.5): window(x, fy, fz + 4.0, 2.4, 4.0, shutters=False)
    for x in (-12, -4, 4, 12): window(x, fy, 11.0 + fz, 3.2, 3.6)
    balcony(-15, 15, fy, fz + 5.2 + 0.1, 3.0)
    for sx in (-1, 1):
        for y in (-6, 6): window(sx * W / 2, y, fz + 4.0, 3.2, 3.8, face=sx, axis="y", shutters=False); window(sx * W / 2, y, fz + 9.5, 3.2, 3.4, face=sx, axis="y", shutters=False)
        box("Fenetres", GLOW, None, (sx * (W / 2 + 0.15), 0, ze + 3.2), (0.12, 3.2, 3.2)); box("Cadre", WOOD_D, "bois", (sx * (W / 2 + 0.05), 0, ze + 3.2), (0.3, 4.0, 4.0))
    for x in (-10, 10): window(x, -fy, fz + 4.0, 3.4, 3.6, face=1, shutters=False)
    chimney(10.5, 5, ze - 1, zr + 3.2)
    rafters(-W / 2 - 3, W / 2 + 3, yo - 1.0, ze - 1.0)
    rafters(-W / 2 - 3, W / 2 + 3, -yo + 1.0, ze - 1.0)
    export("Chalet_A", (40, 28, 32))

def chalet_B():
    reset(); W, D = 26, 22; fz = 2.2
    ze, zr, yo = body(W, D, fz, 9, 2.8, 11.5, roof="6A4A3A", wall="C9A878")
    fy = -D / 2
    door(-4, fy, z0=fz, w=3.8, h=6.6)
    window(6, fy, fz + 4.0, 4.0, 3.8); window(11, fy, fz + 4.0, 2.4, 3.8, shutters=False)
    window(-8, fy, fz + 11.4 - 3, 3.0, 3.2); window(4, fy, fz + 8.6, 3.0, 3.2); window(10, fy, fz + 8.6, 3.0, 3.2)
    # auvent d'entree
    for sx in (-1, 1): rod("Poteau", WOOD_D, "bois", (-4 + sx * 3.2, fy - 3.4, fz), (-4 + sx * 3.2, fy - 3.4, fz + 7.6), 0.35, seg=6)
    gable(-8.8, 0.8, 3.8, fz + 7.7, fz + 10.2, 0.6, "6A4A3A", "bardeaux", ycen=fy - 2.0, name="Auvent")
    # appentis a bois
    box("Appentis", "A8794A", "rondins", (W / 2 + 3.2, 2, fz + 3.6), (5.6, 12, 7.2))
    prism_x("ToitAppentis", "6A4A3A", "bardeaux", [(-7.0, fz + 7.2), (7.0, fz + 7.2), (7.0, fz + 8.0), (-7.0, fz + 9.8)], W / 2 + 0.2, W / 2 + 6.8, smooth=30)
    for i in range(6): cyl("PileBois", "A8794A", "bois", (W / 2 + 3.2, -3.5 + i * 1.4, fz + 1.2), 0.55, 4.8, seg=6, rot=(0, math.pi / 2, 0))
    snow_slab("Neige", (W / 2 + 3.5, 2, fz + 8.7), (1, 0, 0), (0, 0.97, 0.2), 6.8, 13, thick=0.7, cell=2.6, sink=0.5, edge=0.55, lump=0.4)
    for y in (-5, 5): window(-W / 2, y, fz + 4.0, 3.2, 3.6, face=-1, axis="y", shutters=False)
    window(0, -fy, fz + 4, 3.4, 3.6, face=1, shutters=False)
    chimney(-6, 3, ze - 1, zr + 2.8, 2.6)
    export("Chalet_B", (32, 24, 28))

def chalet_C():
    reset(); W, D = 48, 30; fz = 3.0
    ze, zr, yo = body(W, D, fz, 12, 3.2, 11.5, roof="4F4038", wall="CBAA7C")
    fy = -D / 2
    # pignon central en facade (traverse)
    cw = 18
    box("Avancee", "CBAA7C", "rondins", (0, fy - 2.0, fz + 7.5), (cw, 4.0, 15))
    prism_y("PignonAvance", "CBAA7C", "rondins", [(-cw / 2, ze + 3.0), (cw / 2, ze + 3.0), (0, ze + 9.5)], fy - 4.0, fy + 1.0, smooth=30)
    prism_y("ToitAvance", "4F4038", "bardeaux", [(-cw / 2 - 2.5, ze + 2.6), (0, ze + 10.3), (cw / 2 + 2.5, ze + 2.6), (cw / 2 + 2.5, ze + 1.7), (0, ze + 9.4), (-cw / 2 - 2.5, ze + 1.7)], fy - 7.0, fy + 3.0, smooth=30)
    for sg in (-1, 1):
        a = math.atan2(7.7, cw / 2 + 2.5); c, s = math.cos(a), math.sin(a)
        snow_slab("Neige", (sg * (cw / 2 + 2.5) / 2, fy - 2.0, ze + 6.5 + 0.05), (0, 1, 0), (-sg * c, 0, s), 10.0, math.hypot(cw / 2 + 2.5, 7.7) + 0.2, thick=0.9, seed=5 + sg, cell=3.0, sink=0.5, edge=0.55, lump=0.4, droop=0.5)
    door(0, fy - 4.0, z0=fz, w=5.0, h=8.0)
    box("Fenetres", GLOW, None, (0, fy - 4.2, ze + 4.5), (3.4, 0.12, 3.8)); box("Cadre", WOOD_D, "bois", (0, fy - 4.1, ze + 4.5), (4.2, 0.35, 4.6))
    for x in (-5.5, 5.5): window(x, fy - 4.0, fz + 5.0, 2.6, 4.2, shutters=False)
    for x in (-19, -12, 12, 19): window(x, fy, fz + 5.0, 3.6, 4.4)
    for x in (-20, -13, 13, 20): window(x, fy, fz + 12.2 - 0.5, 3.0, 3.6)
    for x in (-5.5, 5.5): window(x, fy - 4.0, fz + 11.0, 2.8, 3.6, shutters=False)
    balcony(-9, 9, fy - 4.0, fz + 8.4, 2.6, rail=1.6)
    for sx in (-1, 1):
        for y in (-8, 0, 8): window(sx * W / 2, y, fz + 5.0, 3.4, 4.2, face=sx, axis="y", shutters=False); window(sx * W / 2, y, fz + 11.5, 3.4, 3.8, face=sx, axis="y", shutters=False)
    for x in (-14, -5, 5, 14): window(x, -fy, fz + 5, 3.4, 4.2, face=1, shutters=False); window(x, -fy, fz + 11.5, 3.4, 3.8, face=1, shutters=False)
    chimney(-16, 6, ze - 1, zr + 3.4, 3.4); chimney(16, 6, ze - 1, zr + 3.4, 3.4)
    rafters(-W / 2 - 3.2, W / 2 + 3.2, yo - 1.0, ze - 1.0); rafters(-W / 2 - 3.2, W / 2 + 3.2, -yo + 1.0, ze - 1.0)
    export("Chalet_C", (56, 30, 40))



def body2(W, D, fz, h1, h2, ov, rise, roof, wall1="A39C92", k1="pierre", wall2="8A6A4A", k2="rondins", snowthick=0.9):
    ze = fz + h1 + h2; zr = ze + rise; yo = D / 2 + ov
    box("Soubassement", "8A857E", "pierre", (0, 0, fz / 2), (W + 0.8, D + 0.8, fz), bev=0.1)
    box("MursBas", wall1, k1, (0, 0, fz + h1 / 2), (W, D, h1))
    box("MursHaut", wall2, k2, (0, 0, fz + h1 + h2 / 2), (W + 0.3, D + 0.3, h2))
    pignons(-W / 2, W / 2, D / 2, ze, zr, wall2, k2)
    gable(-W / 2 - ov, W / 2 + ov, yo, ze, zr, 0.9, roof, "bardeaux")
    slope_snow(-W / 2 - ov, W / 2 + ov, yo, ze, zr, snowthick, seed=int(W) + 3)
    rafters(-W / 2 - ov, W / 2 + ov, yo - 1.0, ze - 1.0); rafters(-W / 2 - ov, W / 2 + ov, -yo + 1.0, ze - 1.0)
    return ze, zr, yo

def skis(x, y, n, face=-1):
    cols = ["D03030", "2F6FD0", "F2F2F2", "E8A21E", "2E9E4A", "26262B"]
    for i in range(n):
        xx = x + (i - (n - 1) / 2) * 1.0
        box("Skis", cols[i % 6], None, (xx, y + face * 0.9, 3.3), (0.35, 0.22, 6.8), rot=(0.22 * face * -1, 0, 0), bev=0.04)
    box("Rack", WOOD_D, "bois", (x, y + face * 0.9, 0.9), (n * 1.0 + 1.2, 0.5, 0.4)); box("Rack", WOOD_D, "bois", (x, y + face * 2.2, 0.4), (n * 1.0 + 1.2, 0.5, 0.4))
    box("Rack", WOOD_D, "bois", (x, y + face * 0.5, 5.4), (n * 1.0 + 1.2, 0.35, 0.35))
    for sx in (-1, 1): rod("Rack", WOOD_D, "bois", (x + sx * (n * 0.5 + 0.5), y + face * 0.4, 5.4), (x + sx * (n * 0.5 + 0.5), y + face * 2.2, 0.2), 0.16, seg=5)

def awning(x0, x1, y, z, depth=4.0, n=8, tilt=0.45):
    w = (x1 - x0) / n
    for i in range(n):
        box("Auvent" + ("A" if i % 2 == 0 else "B"), "C4352B" if i % 2 == 0 else "F2EFE8", "toile", (x0 + w * (i + 0.5), y - depth / 2 * math.cos(tilt), z - depth / 2 * math.sin(tilt)), (w, depth, 0.2), rot=(-tilt, 0, 0))
    for sx in (x0 + 0.3, x1 - 0.3): rod("Auvent", WOOD_D, "bois", (sx, y - 0.2, z + 0.4), (sx, y - depth * math.cos(tilt) + 0.2, z - depth * math.sin(tilt)), 0.12, seg=5)

def enseigne(x, y, z, w, h, col="23405E"):
    box("Cadre", WOOD_D, "bois", (x, y - 0.05, z), (w + 0.8, 0.5, h + 0.8), bev=0.08)
    box("Enseigne", col, None, (x, y - 0.4, z), (w, 0.1, h))

def shop():
    reset(); W, D = 48, 32; fz = 2.0
    ze, zr, yo = body2(W, D, fz, 9.5, 5.0, 5.0, 9.5, "5E4B3F", "C9B79C", "crepi", "9A6E44", "rondins")
    fy = -D / 2
    for x in (-15, -4.5): box("Cadre", WOOD_D, "bois", (x, fy - 0.1, fz + 4.6), (8.0, 0.45, 6.8)); box("Fenetres", GLOW, None, (x, fy - 0.3, fz + 4.6), (7.2, 0.12, 6.0))
    for x in (-15, -4.5): box("Croisillon", WOOD_D, "bois", (x, fy - 0.4, fz + 4.6), (0.25, 0.12, 6.0))
    door(8.5, fy, w=6.0, h=7.6, z0=fz)
    box("Fenetres", GLOW, None, (8.5, fy - 0.45, fz + 4.8), (2.0, 0.1, 4.8))
    window(18.5, fy, fz + 4.4, 3.4, 4.6, shutters=False)
    awning(-20.5, 1.0, fy - 0.6, fz + 8.6, 4.2)
    enseigne(-9.5, fy - 0.4, fz + 11.6, 18, 2.6)
    for x in (-8, 0, 8, 16): window(x, fy, fz + 13.2, 3.2, 3.2, shutters=(x != 0))
    skis(-14, fy - 3.8, 12); skis(2, fy - 3.8, 8)
    # chassis lateral
    for sx in (-1, 1):
        for y in (-8, 0, 8): window(sx * W / 2, y, fz + 5.5, 3.4, 4.4, face=sx, axis="y", shutters=False); window(sx * W / 2, y, fz + 12.8, 3.0, 3.2, face=sx, axis="y", shutters=False)
    chimney(-14, 6, ze - 1, zr + 3.4, 3.2)
    export("Shop_Rental", (60, 30, 44))

def office():
    reset(); W, D = 46, 32; fz = 2.0
    ze, zr, yo = body2(W, D, fz, 10.0, 5.0, 4.0, 8.5, "4A4A52", "9C968C", "pierre", "B08A5E", "rondins")
    fy = -D / 2
    # tour d'observation a gauche : fut sorti du mur avant (visible), cabine au-dessus du faite
    tx = -W / 2 + 4.6; ty = fy - 1.2
    box("Tour", "9C968C", "pierre", (tx, ty, 14.5), (8.6, 8.6, 25))
    box("Tour", "B08A5E", "rondins", (tx, ty, 28.0), (9.2, 9.2, 4.6))
    for sx in (-1, 1): box("Fenetres", GLOW, None, (tx, ty - 4.7, 28.0), (6.0, 0.12, 2.6)); box("Fenetres", GLOW, None, (tx + sx * 4.7, ty, 28.0), (0.12, 6.0, 2.6))
    cyl("ToitTour", "4A4A52", "bardeaux", (tx, ty, 33.0), 7.2, 5.2, seg=4, rot=(0, 0, math.pi / 4), r2=0.0)
    snow_on(PARTS[-1], thr=0.3, thick=0.6, seed=2, patch=0.1, nscale=0.1).__setitem__("pname", "Neige")
    rod("Mat", "8E96A0", "metal", (tx, ty, 35.3), (tx, ty, 40.0), 0.18, 0.1, seg=6)
    box("Drapeau", "D03030", "toile", (tx + 1.9, ty, 38.6), (3.6, 0.12, 2.2))
    door(2.0, fy, w=5.0, h=7.4, z0=fz)
    box("Fenetres", GLOW, None, (2.0, fy - 0.45, fz + 4.6), (1.8, 0.1, 4.6))
    for x in (-6, 10, 16): box("Cadre", WOOD_D, "bois", (x, fy - 0.1, fz + 5.2), (4.6, 0.4, 4.2)); box("Fenetres", GLOW, None, (x, fy - 0.3, fz + 5.2), (3.8, 0.12, 3.4))
    for x in (-4, 4, 12, 18): window(x, fy, fz + 12.8, 3.0, 3.0, shutters=False)
    enseigne(10, fy - 0.3, fz + 9.2, 14, 1.9, "A42B2B")
    box("Croix", "F2F2F2", None, (-2.5, fy - 0.5, fz + 9.2), (2.0, 0.12, 2.0)); box("Croix", "D03030", None, (-2.5, fy - 0.6, fz + 9.2), (1.4, 0.1, 0.45)); box("Croix", "D03030", None, (-2.5, fy - 0.6, fz + 9.2), (0.45, 0.1, 1.4))
    for sx in (-1, 1):
        for y in (-8, 0, 8): window(sx * W / 2, y, fz + 6, 3.2, 4.0, face=sx, axis="y", shutters=False)
    chimney(12, 4, ze - 1, zr + 3.0, 3.0)
    rod("Antenne", "8E96A0", "metal", (-12, 2, zr), (-12, 2, zr + 6.5), 0.12, 0.06, seg=6)
    export("Office_Pistes", (60, 30, 44))

def lodge():
    reset(); W, D = 50, 34; fz = 2.2
    ze, zr, yo = body2(W, D, fz, 9.5, 5.5, 4.5, 9.5, "5C6B68", "B9B1A3", "pierre", "5E4630", "rondins")
    fy = -D / 2; cw = 20
    box("Avancee", "B9B1A3", "pierre", (0, fy - 2.5, fz + 5.5), (cw, 5.0, 11))
    box("AvanceeHaut", "5E4630", "rondins", (0, fy - 2.0, fz + 14.0), (cw - 1, 4.0, 6))
    prism_y("PignonAvance", "5E4630", "rondins", [(-cw / 2, ze + 0.5), (cw / 2, ze + 0.5), (0, ze + 7.5)], fy - 5.0, fy + 1.0, smooth=30)
    prism_y("ToitAvance", "5C6B68", "bardeaux", [(-cw / 2 - 2.2, ze + 0.4), (0, ze + 8.3), (cw / 2 + 2.2, ze + 0.4), (cw / 2 + 2.2, ze - 0.5), (0, ze + 7.4), (-cw / 2 - 2.2, ze - 0.5)], fy - 7.5, fy + 3.0, smooth=30)
    for sg in (-1, 1):
        a = math.atan2(7.9, cw / 2 + 2.2); c, s = math.cos(a), math.sin(a)
        snow_slab("Neige", (sg * (cw / 2 + 2.2) / 2, fy - 2.2, ze + 4.35 + 0.05), (0, 1, 0), (-sg * c, 0, s), 10.5, math.hypot(cw / 2 + 2.2, 7.9) + 0.2, thick=0.9, seed=8 + sg, cell=3.0, sink=0.5, edge=0.55, lump=0.4, droop=0.5)
    # grande baie vitree + portes
    box("Cadre", WOOD_D, "bois", (0, fy - 5.1, fz + 7.0), (14.5, 0.5, 11.5)); box("Fenetres", GLOW, None, (0, fy - 5.35, fz + 7.0), (13.4, 0.12, 10.6))
    for x in (-4.4, 0, 4.4): box("Croisillon", WOOD_D, "bois", (x, fy - 5.5, fz + 7.0), (0.35, 0.14, 10.6))
    box("Croisillon", WOOD_D, "bois", (0, fy - 5.5, fz + 5.0), (13.4, 0.14, 0.35))
    door(0, fy - 5.0, w=4.6, h=6.0, z0=fz, steps=False)
    for sx in (-1, 1): box("Colonne", "A39C92", "pierre", (sx * 8.4, fy - 6.6, fz + 6.5), (1.6, 1.6, 13), bev=0.08); box("Colonne", "7C766E", "pierre", (sx * 8.4, fy - 6.6, fz + 13.2), (2.2, 2.2, 0.5))
    # terrasse avec garde-corps
    box("Terrasse", "8A6A4A", "bois", (0, fy - 9.5, fz + 0.3), (34, 7.0, 0.6), bev=0.05)
    for x in (-17, 17): pass
    for i in range(17): rod("Balustre", WOOD_D, "bois", (-16.5 + i * 2.06, fy - 12.7, fz + 0.6), (-16.5 + i * 2.06, fy - 12.7, fz + 2.6), 0.12, seg=5)
    rod("Lisse", WOOD_D, "bois", (-16.5, fy - 12.7, fz + 2.6), (16.5, fy - 12.7, fz + 2.6), 0.2, seg=5)
    for sx in (-1, 1): rod("Lisse", WOOD_D, "bois", (sx * 16.5, fy - 12.7, fz + 2.6), (sx * 16.5, fy - 6.2, fz + 2.6), 0.2, seg=5)
    cyl("Jacuzzi", "6A4A32", "bois", (-12, fy - 9.5, fz + 1.2), 3.0, 1.2, seg=18); cyl("Eau", "6FB7D8", None, (-12, fy - 9.5, fz + 1.75), 2.6, 0.1, seg=18)
    snow_slab("Neige", (10, fy - 9.5, fz + 0.6), (1, 0, 0), (0, 1, 0), 12, 5, thick=0.35, cell=2.4, sink=0.15, edge=0.5, lump=0.4)
    for x in (-18, -12.5, 12.5, 18): window(x, fy, fz + 5.2, 3.2, 4.4, shutters=False)
    for x in (-18, -12.5, 12.5, 18): window(x, fy, fz + 13.2, 3.0, 3.2, shutters=False)
    for sx in (-1, 1):
        for y in (-9, 0, 9): window(sx * W / 2, y, fz + 5.8, 3.4, 4.2, face=sx, axis="y", shutters=False); window(sx * W / 2, y, fz + 13.0, 3.2, 3.2, face=sx, axis="y", shutters=False)
    chimney(-15, 4, ze - 1, zr + 4.0, 4.2); chimney(16, 4, ze - 1, zr + 3.4, 3.2)
    export("Lodge_VIP", (60, 30, 44))

ALL = {"Chalet_A": chalet_A, "Chalet_B": chalet_B, "Chalet_C": chalet_C, "Shop_Rental": shop, "Office_Pistes": office, "Lodge_VIP": lodge}
if __name__ == "__main__":
    for k in (sys.argv[1:] or ALL): ALL[k]()
