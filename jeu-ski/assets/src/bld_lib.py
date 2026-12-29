# Helpers batiments (devant = -Y, toit a pignon dont le faitage est parallele a X)
from lib_ski import *
WOOD = "B88A5E"; WOOD_D = "8A5E3C"; STONE = "A39C92"; GLOW = "FFC96B"
def slope_snow(x0, x1, yo, ze, zr, thick=0.9, seed=1, ysign=(-1, 1), droop=0.5, lift=0.05, cell=3.0, ycen=0.0):
    a = math.atan2(zr - ze, yo); c, s = math.cos(a), math.sin(a)
    for sg in ysign:
        V_ = (0, -sg * c, s); o = (( x0 + x1) / 2, ycen + sg * yo / 2, (ze + zr) / 2 + lift)
        snow_slab("Neige", o, (1, 0, 0), V_, (x1 - x0) + 0.4, math.hypot(yo, zr - ze) + 0.3, thick=thick, seed=seed + sg, cell=cell, sink=0.5, edge=0.55, lump=0.4, droop=droop)

def gable(x0, x1, yo, ze, zr, t=0.9, hexc="5A4638", key="bardeaux", ycen=0.0, name="Toit"):
    pts = [(ycen - yo, ze), (ycen, zr), (ycen + yo, ze), (ycen + yo, ze - t), (ycen, zr - t), (ycen - yo, ze - t)]
    prism_x(name, hexc, key, pts, x0, x1, smooth=30)
    rod("Faitage", "4A3A2E", "bois", (x0 - 0.2, ycen, zr + 0.05), (x1 + 0.2, ycen, zr + 0.05), 0.35, seg=6)

def pignons(x0, x1, hw, ze, zr, hexc="C4A07A", key="rondins", t=0.9, ycen=0.0):
    prism_x("Pignon", hexc, key, [(ycen - hw, ze - 0.3), (ycen + hw, ze - 0.3), (ycen, zr - t - 0.2)], x0, x1, smooth=30)

def window(x, y, z, w, h, face=-1, shutters=True, sill=True, axis="x", glow=True):
    """fenetre sur mur avant/arriere (axis x) ou lateral (axis y : x fixe = x, position le long de y)"""
    if axis == "x":
        box("Cadre", WOOD_D, "bois", (x, y + face * 0.05, z), (w + 0.7, 0.35, h + 0.7))
        if glow: box("Fenetres", GLOW, None, (x, y + face * 0.2, z), (w, 0.12, h))
        box("Croisillon", WOOD_D, "bois", (x, y + face * 0.3, z), (0.22, 0.12, h)); box("Croisillon", WOOD_D, "bois", (x, y + face * 0.3, z), (w, 0.12, 0.22))
        if sill: box("Appui", WOOD, "bois", (x, y + face * 0.35, z - h / 2 - 0.5), (w + 1.2, 0.8, 0.28))
        if shutters:
            for sx in (-1, 1): box("Volets", "7A2E22", "bois", (x + sx * (w / 2 + 0.95), y + face * 0.25, z), (0.9, 0.18, h + 0.5))
    else:
        box("Cadre", WOOD_D, "bois", (x + face * 0.05, y, z), (0.35, w + 0.7, h + 0.7))
        if glow: box("Fenetres", GLOW, None, (x + face * 0.2, y, z), (0.12, w, h))
        box("Croisillon", WOOD_D, "bois", (x + face * 0.3, y, z), (0.12, 0.22, h)); box("Croisillon", WOOD_D, "bois", (x + face * 0.3, y, z), (0.12, w, 0.22))
        if sill: box("Appui", WOOD, "bois", (x + face * 0.35, y, z - h / 2 - 0.5), (0.8, w + 1.2, 0.28))

def door(x, y, face=-1, w=3.6, h=6.6, z0=0.0, steps=True, col="6B4426"):
    box("Cadre", WOOD_D, "bois", (x, y + face * 0.1, z0 + h / 2 + 0.2), (w + 0.9, 0.45, h + 0.5))
    box("Porte", col, "bois", (x, y + face * 0.3, z0 + h / 2), (w, 0.25, h), bev=0.05)
    sph("Poignee", "D9B56A", "metal", (x + w * 0.35, y + face * 0.5, z0 + h * 0.45), (0.17, 0.17, 0.17), seg=6, rings=4)
    if steps: box("Marche", STONE, "pierre", (x, y + face * 1.2, z0 + 0.35), (w + 2.5, 2.6, 0.7))

def log_ends(W, D, z0, z1, step=1.0, r=0.5):
    n = int((z1 - z0) / step)
    for i in range(n):
        z = z0 + step * (i + 0.5)
        for sx in (-1, 1):
            for sy in (-1, 1):
                if i % 2 == 0: cyl("BoutsRondins", "A8794A", "bois", (sx * (W / 2 + 0.25), sy * (D / 2 - r), z), r, 1.1, seg=6, rot=(0, math.pi / 2, 0))
                else: cyl("BoutsRondins", "A8794A", "bois", (sx * (W / 2 - r), sy * (D / 2 + 0.25), z), r, 1.1, seg=6, rot=(math.pi / 2, 0, 0))

def balcony(x0, x1, y_wall, z, depth=3.0, face=-1, rail=1.7):
    xc = (x0 + x1) / 2; L = x1 - x0; yc = y_wall + face * depth / 2
    box("Balcon", WOOD, "bois", (xc, yc, z), (L, depth, 0.4), bev=0.05)
    yf = y_wall + face * (depth - 0.15)
    n = max(2, int(L / 1.4))
    for i in range(n + 1):
        x = x0 + L * i / n
        rod("Balustre", WOOD_D, "bois", (x, yf, z + 0.2), (x, yf, z + rail), 0.12, seg=5)
    rod("Lisse", WOOD_D, "bois", (x0, yf, z + rail), (x1, yf, z + rail), 0.18, seg=5)
    for sx in (x0, x1): rod("Lisse", WOOD_D, "bois", (sx, y_wall + face * 0.2, z + rail), (sx, yf, z + rail), 0.18, seg=5)

def chimney(x, y, z0, z1, w=3.0):
    box("Cheminee", STONE, "pierre", (x, y, (z0 + z1) / 2), (w, w, z1 - z0), bev=0.05)
    box("Cheminee", "7C766E", "pierre", (x, y, z1 + 0.25), (w + 0.7, w + 0.7, 0.5))
    snow_slab("Neige", (x, y, z1 + 0.5), (1, 0, 0), (0, 1, 0), w + 0.7, w + 0.7, thick=0.4, cell=1.2, sink=0.1, edge=0.5, lump=0.3)

def rafters(x0, x1, y, z, n=None, face=-1):
    n = n or int((x1 - x0) / 3.0)
    for i in range(n + 1):
        x = x0 + (x1 - x0) * i / n
        box("Chevrons", WOOD_D, "bois", (x, y, z), (0.45, 1.4, 0.45))

def finish_nodes(name, dims): export(name, dims)
