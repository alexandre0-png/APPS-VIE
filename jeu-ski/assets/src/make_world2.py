# Lot « monde vivant » : bâtiments variés, mobilier, canon à neige, dameuse, arbres et rochers. Usage : python3 make_world2.py [nom...]
import sys, random
from make_buildings import *
import bmesh as _bm

def hotel(name, W, D, floors, wing, seed):
    reset(); fz = 2.0; fh = 9.0
    box("Soubassement", "8A857E", "pierre", (0, 0, fz / 2), (W + 0.8, D + 0.8, fz), bev=0.1)
    box("MursBas", "A39C92", "pierre", (0, 0, fz + 5.5), (W, D, 11.0))
    for f in range(1, floors): box("MursHaut", "8A6A4A", "rondins", (0, 0, fz + 11.0 + (f - 1) * fh + fh / 2), (W + 0.3, D + 0.3, fh))
    ze = fz + 11.0 + (floors - 1) * fh; rise = 9.5; ov = 4.0; yo = D / 2 + ov; zr = ze + rise
    pignons(-W / 2, W / 2, D / 2, ze, zr, "8A6A4A"); gable(-W / 2 - ov, W / 2 + ov, yo, ze, zr, 0.9, "4A4A52", "bardeaux"); slope_snow(-W / 2 - ov, W / 2 + ov, yo, ze, zr, 1.0, seed=seed, cell=3.4)
    rafters(-W / 2 - ov, W / 2 + ov, yo - 1.0, ze - 1.0); rafters(-W / 2 - ov, W / 2 + ov, -yo + 1.0, ze - 1.0)
    fy = -D / 2; door(0, fy, w=7.0, h=8.5, z0=fz); awning(-6, 6, fy - 0.4, fz + 10.0, 4.0, 6); enseigne(0, fy - 0.4, fz + 12.5, 16, 2.6, "7A1E2A")
    n = max(3, int(W // 9))
    for i in range(n):
        x = -W / 2 + 6 + i * (W - 12) / (n - 1)
        if abs(x) > 5: window(x, fy, fz + 5.0, 3.6, 4.6, shutters=False)
        for f in range(1, floors):
            z = fz + 11.0 + (f - 1) * fh + fh / 2 - 0.5; window(x, fy, z, 3.2, 4.0, shutters=(i % 2 == 0))
            if (i + f) % 2 == 0: balcony(x - 3.2, x + 3.2, fy, z - 2.6, 2.6)
    for sx in (-1, 1):
        for y in (-7, 0, 7):
            for f in range(floors): window(sx * W / 2, y, fz + 5.0 + f * 8.5, 3.2, 4.0, face=sx, axis="y", shutters=False)
    chimney(W / 4, 4, ze - 1, zr + 3.4, 3.4); chimney(-W / 4, 4, ze - 1, zr + 3.0, 3.0)
    if wing:
        ww = 18; wz = fz + 11.0 + fh; box("AileMurs", "8A6A4A", "rondins", (W / 2 + ww / 2, 4, (fz + wz) / 2), (ww, D * 0.7, wz - fz)); box("AileSoub", "A39C92", "pierre", (W / 2 + ww / 2, 4, fz + 5.5), (ww + 0.4, D * 0.7 + 0.4, 11.0))
        for y in (-3, 4, 11): window(W / 2 + ww, y, fz + 5.0, 3.2, 4.0, face=1, axis="y", shutters=False)
    export(name, None)

def restaurant():
    reset(); W, D = 44, 28; fz = 2.0
    ze, zr, yo = body2(W, D, fz, 9.0, 5.0, 4.5, 8.5, "5A4638", "C9B79C", "crepi", "9A6E44", "rondins"); fy = -D / 2
    door(-12, fy, w=5.0, h=7.4, z0=fz); box("Fenetres", GLOW, None, (6, fy - 0.3, fz + 5.0), (20, 0.12, 5.4)); box("Cadre", WOOD_D, "bois", (6, fy - 0.1, fz + 5.0), (21, 0.4, 6.2))
    for x in range(-2, 16, 4): box("Croisillon", WOOD_D, "bois", (x + 0.5, fy - 0.4, fz + 5.0), (0.3, 0.12, 5.4))
    for x in (-14, -5, 5, 14): window(x, fy, fz + 13.0, 3.0, 3.2, shutters=(x < 0))
    enseigne(-2, fy - 0.4, fz + 10.6, 14, 2.4, "2E5E3A")
    # terrasse en bois avec garde-corps, tables et parasols
    box("Terrasse", "8A6A4A", "bois", (4, fy - 6.0, fz + 0.4), (40, 12, 0.8))
    for sx in (-20, 24): rod("Rampe", WOOD_D, "bois", (sx, fy - 12, fz + 0.8), (sx, fy - 12, fz + 3.0), 0.2, seg=5)
    rod("Rampe", WOOD_D, "bois", (-20, fy - 12, fz + 3.0), (24, fy - 12, fz + 3.0), 0.18, seg=5)
    for k, x in enumerate((-12, 0, 12, 22)):
        cyl("Table", "6B4A2E", "bois", (x, fy - 7, fz + 1.8), 2.0, 0.3, seg=14); rod("PiedTable", "6B4A2E", "bois", (x, fy - 7, fz + 0.8), (x, fy - 7, fz + 1.8), 0.2, seg=6)
        rod("Mat", "8E96A0", "metal", (x, fy - 7, fz + 0.8), (x, fy - 7, fz + 7.2), 0.14, seg=6); cyl("Parasol", ["C4352B", "F2EFE8", "2F6FD0", "E8A21E"][k], "toile", (x, fy - 7, fz + 7.0), 4.2, 1.2, seg=14, r2=0.4)
    chimney(10, 4, ze - 1, zr + 3.0, 3.2); export("Restaurant_Terrasse", None)

def eglise():
    reset(); W, D = 22, 36; fz = 1.6; wh = 15.0
    box("Soubassement", "8A857E", "pierre", (0, 2, fz / 2), (W + 1, D + 1, fz), bev=0.1); box("Nef", "D9D3C6", "crepi", (0, 2, fz + wh / 2), (W, D, wh)); zr = fz + wh + 10
    pignons(-W / 2, W / 2, D / 2, fz + wh, zr, "D9D3C6", "crepi", ycen=2); gable(-W / 2 - 1.5, W / 2 + 1.5, D / 2 + 1.5, fz + wh, zr, 0.8, "4A4F57", "bardeaux", ycen=2)
    slope_snow(-W / 2 - 1.5, W / 2 + 1.5, D / 2 + 1.5, fz + wh, zr, 0.9, seed=3, cell=3.2, ycen=2)
    # clocher carré + flèche
    tx, ty = 0, -D / 2 - 5; box("Clocher", "D9D3C6", "crepi", (tx, ty, fz + 14), (11, 11, 28)); box("Corniche", "8A857E", "pierre", (tx, ty, fz + 28.4), (12.4, 12.4, 1.0))
    cyl("Fleche", "4A4F57", "bardeaux", (tx, ty, fz + 28.9 + 7), 6.4, 14, seg=4, rot=(0, 0, math.pi / 4), r2=0.0); rod("Croix", "E8C45A", "metal", (tx, ty, fz + 43), (tx, ty, fz + 48), 0.25, seg=6); rod("Croix", "E8C45A", "metal", (tx - 1.4, ty, fz + 46.2), (tx + 1.4, ty, fz + 46.2), 0.2, seg=6)
    for y in (-1, 1): pass
    for sx in (-1, 1): box("Fenetres", GLOW, None, (tx + sx * 5.6, ty, fz + 22), (0.12, 3.0, 5.0)); box("Fenetres", GLOW, None, (tx, ty - 5.6, fz + 22), (3.0, 0.12, 5.0))
    box("Horloge", "F2EFE8", None, (tx, ty - 5.7, fz + 14), (4.4, 0.15, 4.4)); door(tx, ty - 5.5, w=5.0, h=8.0, z0=fz, col="4A2E1E")
    for sx in (-1, 1):
        for y in (-8, 2, 12): box("Fenetres", GLOW, None, (sx * (W / 2 + 0.1), y, fz + 8.5), (0.12, 2.6, 6.0)); box("Cadre", "8A857E", "pierre", (sx * (W / 2 + 0.05), y, fz + 8.5), (0.4, 3.4, 6.8))
    export("Eglise", None)

def ecole_ski():
    reset(); W, D = 38, 26; fz = 2.0
    ze, zr, yo = body(W, D, fz, 10, 3.5, 9.0, roof="2E4E7E", wall="C9A878"); fy = -D / 2
    door(0, fy, w=5.0, h=7.2, z0=fz); box("Banderole", "E8A21E", None, (0, fy - 0.5, fz + 9.5), (18, 0.1, 2.6)); box("Cadre", WOOD_D, "bois", (0, fy - 0.2, fz + 9.5), (18.8, 0.5, 3.4))
    for x in (-11, 11): window(x, fy, fz + 5.0, 4.0, 4.4); 
    for x in (-12, -4, 4, 12): window(x, fy, fz + 13.0, 3.0, 3.0, shutters=False)
    for i, x in enumerate(range(-16, 17, 4)):
        rod("Mat", "8E96A0", "metal", (x, fy - 5, 0.0), (x, fy - 5, 11), 0.15, seg=5); box("Fanion", ["C4352B", "2F6FD0", "E8A21E", "2E9E4A", "F2EFE8"][i % 5], "toile", (x + 1.0, fy - 5, 9.4), (2.0, 0.1, 1.5))
    skis(-9, fy - 3.6, 10); skis(7, fy - 3.6, 8); balcony(-8, 8, fy, fz + 10.6, 2.8); chimney(10, 3, ze - 1, zr + 3.2); export("Ecole_Ski", None)

def mazot(name, W, D, seed):
    reset(); h = 8.0
    for sx in (-1, 1):
        for sy in (-1, 1): cyl("Pied", "8A857E", "pierre", (sx * (W / 2 - 1.2), sy * (D / 2 - 1.2), 1.0), 1.0, 2.0, seg=8, r2=1.4)
    box("Plancher", "6A4A2E", "bois", (0, 0, 2.3), (W + 1.0, D + 1.0, 0.6)); box("Murs", "8A5E3C", "rondins", (0, 0, 2.6 + h / 2), (W, D, h)); zr = 2.6 + h + 5.5
    pignons(-W / 2, W / 2, D / 2, 2.6 + h, zr, "8A5E3C"); gable(-W / 2 - 1.8, W / 2 + 1.8, D / 2 + 1.8, 2.6 + h, zr, 0.7, "4A3A2E", "bardeaux"); slope_snow(-W / 2 - 1.8, W / 2 + 1.8, D / 2 + 1.8, 2.6 + h, zr, 0.8, seed=seed, cell=2.4)
    door(0, -D / 2, w=2.8, h=5.0, z0=2.6, steps=True); window(-W / 2 + 3.0, -D / 2, 2.6 + 5.5, 2.2, 2.4); log_ends(W, D, 3.0, 2.0 + h, 1.0, 0.45); export(name, None)

def refuge():
    reset(); W, D = 46, 30; fz = 2.0
    ze, zr, yo = body2(W, D, fz, 8.0, 5.0, 4.0, 8.0, "4A3A2E", "8A857E", "pierre", "9A6E44", "rondins"); fy = -D / 2
    box("Terrasse", "8A6A4A", "bois", (0, fy - 6, fz + 0.4), (36, 12, 0.8)); door(-14, fy, w=5.0, h=7.0, z0=fz)
    for x in (-4, 5, 14): box("Fenetres", GLOW, None, (x, fy - 0.3, fz + 4.8), (6.0, 0.12, 5.0)); box("Cadre", WOOD_D, "bois", (x, fy - 0.1, fz + 4.8), (6.8, 0.4, 5.8))
    for x in (-12, -4, 4, 12): window(x, fy, fz + 11.8, 3.0, 3.0, shutters=False)
    rod("Mat", "8E96A0", "metal", (18, 0, ze), (18, 0, zr + 9), 0.2, seg=6); box("Drapeau", "C4352B", "toile", (19.8, 0, zr + 7.8), (3.4, 0.12, 2.2)); chimney(-8, 3, ze - 1, zr + 3.4, 3.2)
    for k, x in enumerate((-8, 4, 14)): cyl("Table", "6B4A2E", "bois", (x, fy - 7, fz + 1.8), 1.8, 0.3, seg=12); rod("P", "6B4A2E", "bois", (x, fy - 7, fz + 0.8), (x, fy - 7, fz + 1.8), 0.2, seg=5)
    export("Refuge_Sommet", None)

# ---------------------------------------------------------------- mobilier et vie
def lampadaire():
    reset(); rod("Mat", "2A2D33", "metal", (0, 0, 0), (0, 0, 14), 0.35, 0.25, seg=10); box("Socle", "8A857E", "pierre", (0, 0, 0.7), (2.2, 2.2, 1.4), bev=0.1)
    rod("Bras", "2A2D33", "metal", (0, 0, 13.6), (1.6, 0, 14.4), 0.18, seg=6); box("Lanterne", "2A2D33", "metal", (1.6, 0, 14.6), (1.8, 1.8, 0.4), bev=0.05); box("Lueur", GLOW, None, (1.6, 0, 14.2), (1.3, 1.3, 0.8)); box("Chapeau", "2A2D33", "metal", (1.6, 0, 15.2), (1.4, 1.4, 0.8), bev=0.1)
    snow_slab("Neige", (1.6, 0, 15.62), (1, 0, 0), (0, 1, 0), 1.7, 1.7, thick=0.25, cell=0.8, sink=0.1, edge=0.5, lump=0.3); export("Lampadaire", None)
def banc():
    reset(); box("Assise", "8A5E3C", "bois", (0, 0, 2.2), (7.0, 1.8, 0.35), bev=0.05); box("Dossier", "8A5E3C", "bois", (0, 0.9, 3.4), (7.0, 0.3, 1.5), bev=0.05)
    for sx in (-1, 1): box("Pied", "2A2D33", "metal", (sx * 3.0, 0, 1.1), (0.4, 1.8, 2.2)); 
    snow_slab("Neige", (0, 0, 2.42), (1, 0, 0), (0, 1, 0), 6.8, 1.6, thick=0.35, cell=1.4, sink=0.15, edge=0.5, lump=0.3); export("Banc", None)
def buches():
    reset(); r = random.Random(4)
    for row in range(4):
        for i in range(5 - row // 2): rod("Buche", "9A6E44", "bois", (-2.4 + i * 1.1 + (0.5 if row % 2 else 0), -1.6, 0.6 + row * 1.0), (-2.4 + i * 1.1 + (0.5 if row % 2 else 0), 1.6, 0.6 + row * 1.0), 0.55, seg=8)
    box("Appui", "6B4A2E", "bois", (0, 0, 4.4), (6.4, 3.8, 0.3)); snow_slab("Neige", (0, 0, 4.6), (1, 0, 0), (0, 1, 0), 6.4, 3.8, thick=0.5, cell=1.2, sink=0.2, edge=0.5, lump=0.4); export("Buches", None)
def bonhomme():
    reset(); lathe("Boule", "F6F9FF", "neige", [(0, 0.0), (2.6, 1.0), (2.9, 2.6), (2.0, 4.8), (0.0, 5.0)], seg=24, loc=(0, 0, 0)); 
    for (r, z) in ((3.0, 2.8), (2.3, 6.6), (1.7, 9.8)):
        lathe("Boule", "F6F9FF", "neige", [(0, -r), (r * 0.7, -r * 0.7), (r, 0), (r * 0.7, r * 0.7), (0, r)], seg=22, loc=(0, 0, z))
    cyl("Nez", "E8782A", None, (0, -1.9, 9.8), 0.35, 1.6, seg=8, rot=(math.pi / 2, 0, 0), r2=0.02)
    for sx in (-1, 1): cyl("Oeil", "1A1A1E", None, (sx * 0.6, -1.55, 10.5), 0.22, 0.2, seg=8, rot=(math.pi / 2, 0, 0))
    cyl("Chapeau", "26262B", "toile", (0, 0, 11.6), 1.6, 1.8, seg=14); cyl("Bord", "26262B", "toile", (0, 0, 10.9), 2.5, 0.25, seg=16)
    box("Echarpe", "C4352B", "toile", (0, 0, 8.4), (4.2, 4.2, 0.7), bev=0.2); rod("Bras", "5A3A22", "bois", (-2.0, 0, 6.8), (-5.0, 0, 8.6), 0.15, seg=5); rod("Bras", "5A3A22", "bois", (2.0, 0, 6.8), (5.0, 0, 8.6), 0.15, seg=5); export("BonhommeNeige", None)
def canon():
    reset(); rod("Mat", "9AA3AE", "metal", (0, 0, 0.5), (0, 0, 13), 0.5, 0.35, seg=10)
    for k in range(3):
        a = k * 2 * math.pi / 3; rod("Pied", "9AA3AE", "metal", (0, 0, 8), (math.cos(a) * 4.5, math.sin(a) * 4.5, 0.2), 0.3, seg=6)
    cyl("Tete", "C4352B", None, (0, 0, 13.6), 1.5, 3.2, seg=16, rot=(math.radians(70), 0, 0), r2=1.15); cyl("Helice", "2A2D33", "metal", (0, -1.8, 14.2), 1.3, 0.3, seg=18, rot=(math.radians(70), 0, 0))
    box("Boitier", "2A2D33", "metal", (0, 1.0, 12.0), (1.8, 1.8, 1.4), bev=0.1); rod("Tuyau", "2A2D33", "caoutchouc", (0.4, 0.6, 0.5), (0.4, 0.6, 10), 0.22, seg=6); export("CanonNeige", None)
def dameuse():
    reset(); RED = "C4352B"
    for sx in (-1, 1):
        box("Chenille", "26262B", "caoutchouc", (sx * 4.6, 0, 1.6), (2.8, 15.0, 3.2), bev=0.9)
        for k in range(5): cyl("Galet", "8E96A0", "metal", (sx * 4.6, -5.5 + k * 2.75, 1.6), 1.0, 3.0, seg=12, rot=(0, math.pi / 2, 0))
    box("Chassis", RED, None, (0, 0, 3.8), (8.0, 14.0, 2.4), bev=0.4); box("Cabine", RED, None, (0, 2.0, 6.8), (7.2, 6.0, 4.2), bev=0.5); box("Vitres", "9FC3D6", None, (0, 2.0, 7.2), (7.4, 6.2, 2.4), bev=0.3)
    box("Capot", RED, None, (0, -4.6, 5.6), (7.4, 4.4, 1.6), bev=0.3); box("Lame", "E8E8EC", "metal", (0, -9.0, 3.0), (11.0, 1.2, 3.8), bev=0.2); box("Rampe", "F2A21E", None, (0, 2.0, 9.3), (6.0, 1.0, 0.4)); 
    for sx in (-1, 1): box("Phare", "FFF2B0", None, (sx * 2.4, -4.7, 6.8), (1.0, 0.4, 0.7)); 
    box("Fraise", "2A2D33", "metal", (0, 8.6, 2.6), (9.4, 2.2, 3.0), bev=0.3); rod("Gyro", "F2A21E", "metal", (0, 1, 9.2), (0, 1, 10.0), 0.15, seg=6)
    snow_slab("Neige", (0, 2.0, 9.0), (1, 0, 0), (0, 1, 0), 7.0, 6.0, thick=0.35, cell=1.6, sink=0.15, edge=0.5, lump=0.3); export("Dameuse", None)
def ratelier():
    reset(); box("Barre", "8A5E3C", "bois", (0, 0, 1.2), (10, 1.4, 0.5)); box("Barre", "8A5E3C", "bois", (0, 0, 4.4), (10, 1.4, 0.5))
    for sx in (-4.6, 4.6): box("Pied", "8A5E3C", "bois", (sx, 0, 2.4), (0.6, 1.4, 4.8))
    cols = ["C4352B", "2F6FD0", "E8A21E", "2E9E4A", "F2EFE8", "26262B"]
    for i in range(9): box("Ski", cols[i % 6], None, (-4 + i * 1.0, 0.3, 3.2 + 0.15 * (i % 2)), (0.35, 0.5, 6.4 + 0.3 * (i % 3)), rot=(0.05 * (i % 3 - 1), 0, 0), bev=0.08)
    export("RatelierSkis", None)
def banniere():
    reset(); rod("Mat", "9AA3AE", "metal", (0, 0, 0), (0, 0, 18), 0.3, 0.2, seg=8); rod("Bras", "9AA3AE", "metal", (0, 0, 17), (3.6, 0, 17), 0.15, seg=6); rod("Bras", "9AA3AE", "metal", (0, 0, 17.6), (0, 0, 17.6), 0.1, seg=4)
    pts = [(0.0, 16.6), (0.4, 17.0), (3.4, 17.0), (3.4, 4.0), (1.7, 5.2), (0.4, 4.0), (0.4, 16.6)]
    prism_y("Banniere", "C4352B", "toile", [(0.45, 16.9), (3.3, 16.9), (3.3, 5.0), (1.9, 6.2), (0.45, 5.0)], -0.08, 0.08, smooth=40); box("Liseré", "F2EFE8", "toile", (1.9, 0.0, 14.6), (2.6, 0.12, 0.5)); export("Banniere", None)
def fontaine():
    reset(); lathe("Bassin", "9A968F", "pierre", [(0, 0.0), (6.5, 0.0), (6.8, 1.0), (6.2, 3.0), (5.6, 3.0), (5.8, 1.6), (0, 1.5)], seg=40); lathe("Colonne", "9A968F", "pierre", [(0, 1.5), (1.4, 1.6), (0.9, 5.0), (2.2, 6.2), (0.0, 6.6)], seg=24)
    cyl("Glace", "BFE0F2", None, (0, 0, 2.5), 5.6, 0.3, seg=40); snow_slab("Neige", (0, 0, 3.15), (1, 0, 0), (0, 1, 0), 11.4, 11.4, thick=0.4, cell=2.0, sink=0.3, edge=0.6, lump=0.4); export("Fontaine", None)

# ---------------------------------------------------------------- nature
def rocher(name, w, h, seed):
    reset(); bm = _bm.new(); _bm.ops.create_icosphere(bm, subdivisions=5, radius=1.0); r = random.Random(seed)
    for v in bm.verts:
        n = noise.noise(v.co * 1.7 + Vector((seed, seed, 0))); n2 = noise.noise(v.co * 4.5 + Vector((0, seed, seed)))
        s = 1.0 + 0.3 * n + 0.04 * n2; v.co = Vector((v.co.x * w * 0.5 * s, v.co.y * w * 0.42 * s, v.co.z * h * 0.5 * s))
    for v in bm.verts:
        if v.co.z < -h * 0.1: v.co.z = -h * 0.1 + (v.co.z + h * 0.1) * 0.1
    bm.normal_update(); sb = _bm.new(); vm = {}
    snowf = [f for f in bm.faces if f.normal.z > 0.55]
    nrm = {}
    for f in snowf:
        for v in f.verts: nrm[v.index] = nrm.get(v.index, Vector((0, 0, 0))) + f.normal
    for f in snowf:
        fv = []
        for v in f.verts:
            if v.index not in vm: n_ = nrm[v.index].normalized(); vm[v.index] = sb.verts.new(v.co + n_ * (0.22 + 0.18 * (1 + noise.noise(v.co * 0.5))) * w / 14)
            fv.append(vm[v.index])
        try: sb.faces.new(fv)
        except ValueError: pass
    ob = reg(bm, "Roche", "6E6A66", "rocher", 70, Matrix.Translation((0, 0, h * 0.4))); sn = reg(sb, "Neige", "FAFAFA", "neige", 70, Matrix.Translation((0, 0, h * 0.4)))
    export(name, None)
def pin_nain():
    reset(); r = random.Random(9); rod("Tronc", "5A4636", "ecorce", (0, 0, 0), (0, 0.5, 1.6), 0.5, 0.35, seg=7)
    for k in range(7):
        a = k * 0.9 + r.random() * 0.5; d = 1.4 + r.random() * 1.8; h = 1.5 + r.random() * 2.2; rad = 1.4 + r.random() * 0.8
        lathe("Branche", "3E6B4A", "aiguilles", [(0, -rad * 0.5), (rad * 0.9, -rad * 0.2), (rad, 0.2), (rad * 0.7, rad * 0.6), (0, rad * 0.8)], seg=14, loc=(math.cos(a) * d, math.sin(a) * d, h))
    snow_slab("Neige", (0, 0, 4.3), (1, 0, 0), (0, 1, 0), 5.4, 5.0, thick=0.7, cell=1.4, sink=0.3, edge=0.6, lump=0.5); export("Pin_Nain", None)
def arbre_mort():
    reset(); r = random.Random(13); rod("Tronc", "6B5A4A", "ecorce", (0, 0, 0), (0.3, 0, 20), 0.9, 0.25, seg=8)
    for k in range(7):
        z = 5 + k * 2.1; a = k * 2.4; L_ = 4.0 - k * 0.38; e = (math.cos(a) * L_, math.sin(a) * L_, z + 2.0 + r.random())
        rod("Branche", "6B5A4A", "ecorce", (0.15, 0, z), e, 0.3, 0.1, seg=6); rod("Rameau", "6B5A4A", "ecorce", e, (e[0] * 1.3, e[1] * 1.3, e[2] + 1.4), 0.12, 0.05, seg=5)
    snow_slab("Neige", (0.15, 0, 0.2), (1, 0, 0), (0, 1, 0), 3.4, 3.4, thick=0.4, cell=1.2, sink=0.15, edge=0.5, lump=0.3); export("Arbre_Mort", None)
def souche():
    reset(); cyl("Souche", "7A5A3E", "ecorce", (0, 0, 1.2), 1.7, 2.4, seg=12, r2=1.35); cyl("Coupe", "C9A878", "bois", (0, 0, 2.42), 1.3, 0.05, seg=14)
    snow_slab("Neige", (0, 0, 2.5), (1, 0, 0), (0, 1, 0), 2.6, 2.6, thick=0.3, cell=0.9, sink=0.12, edge=0.5, lump=0.3); export("Souche", None)

ALL = {"Hotel_A": lambda: hotel("Hotel_A", 62, 36, 4, False, 3), "Hotel_B": lambda: hotel("Hotel_B", 48, 32, 3, True, 5), "Restaurant_Terrasse": restaurant, "Eglise": eglise, "Ecole_Ski": ecole_ski,
       "Mazot_A": lambda: mazot("Mazot_A", 14, 12, 3), "Mazot_B": lambda: mazot("Mazot_B", 11, 10, 5), "Refuge_Sommet": refuge, "Lampadaire": lampadaire, "Banc": banc, "Buches": buches,
       "BonhommeNeige": bonhomme, "CanonNeige": canon, "Dameuse": dameuse, "RatelierSkis": ratelier, "Banniere": banniere, "Fontaine": fontaine,
       "Rocher_A": lambda: rocher("Rocher_A", 14, 9, 3), "Rocher_B": lambda: rocher("Rocher_B", 24, 15, 7), "Rocher_C": lambda: rocher("Rocher_C", 8, 5, 11), "Pin_Nain": pin_nain, "Arbre_Mort": arbre_mort, "Souche": souche}
if __name__ == "__main__":
    for k in (sys.argv[1:] or ALL): ALL[k]()
