# Lot 1 : signaletique, piquets, filet, lampadaire.  Usage : python3 make_signs.py [nom...]
import sys
from lib_ski import *
POST = "8A6A4A"; MET = "9AA3AE"

def sign(name, col, shape):
    reset()
    for sx in (-1, 1):
        box("Poteau", POST, "bois", (sx * 1.6, 0.0, 3.9), (0.4, 0.4, 7.8), bev=0.07)
        snow_slab("Neige", (sx * 1.6, 0, 7.8), (1, 0, 0), (0, 1, 0), 0.6, 0.6, thick=0.22, cell=0.6, sink=0.1, edge=0.5, lump=0.3)
    box("Cadre", "F2F2F2", None, (0, 0.05, 5.35), (3.7, 0.22, 3.3), bev=0.06)
    box("Planche", col, None, (0, -0.1, 5.35), (3.4, 0.1, 3.0))
    for z in (3.9, 6.9): box("Traverse", POST, "bois", (0, 0.3, z), (3.4, 0.2, 0.25))
    # pastille / losange au sommet
    if shape == "disc": cyl("Symbole", col, None, (0, -0.15, 7.05), 0.0001, 0.0001, seg=3) if False else None
    snow_slab("Neige", (0, 0.05, 7.0), (1, 0, 0), (0, 1, 0), 3.6, 0.5, thick=0.2, cell=1.0, sink=0.1, edge=0.5, lump=0.3)
    sy = -0.28
    if shape == "disc": cyl("Symbole", "F2F2F2", None, (0, sy, 7.05), 0.0, 0.0, seg=3) if False else None
    export(name, (4, 8, 1))

def sign2(name, col, shape):
    reset()
    for sx in (-1, 1):
        box("Poteau", POST, "bois", (sx * 1.6, 0.0, 3.9), (0.4, 0.4, 7.8), bev=0.07)
        snow_slab("Neige", (sx * 1.6, 0, 7.8), (1, 0, 0), (0, 1, 0), 0.6, 0.6, thick=0.22, cell=0.6, sink=0.1, edge=0.5, lump=0.3)
    box("Cadre", "F2F2F2", None, (0, 0.05, 4.6), (3.7, 0.22, 3.3), bev=0.06)
    box("Planche", col, None, (0, -0.1, 4.6), (3.4, 0.1, 3.0))
    for z in (3.0, 6.0): box("Traverse", POST, "bois", (0, 0.3, z), (3.4, 0.2, 0.25))
    for sx in (-1, 1): rod("Contrefiche", POST, "bois", (sx * 1.6, 0.1, 5.0), (sx * 1.6, 0.8, 0.0), 0.11, seg=6)
    snow_slab("Neige", (0, 0.05, 6.25), (1, 0, 0), (0, 1, 0), 3.6, 0.5, thick=0.2, cell=1.0, sink=0.1, edge=0.5, lump=0.3)
    cz = 7.0
    if shape == "disc": cyl("Symbole", col, None, (0, -0.1, cz), 0.62, 0.14, seg=20, rot=(math.pi / 2, 0, 0)); cyl("Symbole", "F2F2F2", None, (0, -0.02, cz), 0.72, 0.1, seg=20, rot=(math.pi / 2, 0, 0))
    elif shape == "square": box("Symbole", col, None, (0, -0.1, cz), (1.1, 0.14, 1.1), bev=0.05); box("Symbole", "F2F2F2", None, (0, -0.02, cz), (1.3, 0.1, 1.3), bev=0.05)
    elif shape == "diamond": box("Symbole", col, None, (0, -0.1, cz), (0.95, 0.14, 0.95), rot=(0, math.pi / 4, 0), bev=0.04); box("Symbole", "F2F2F2", None, (0, -0.02, cz), (1.15, 0.1, 1.15), rot=(0, math.pi / 4, 0), bev=0.04)
    else:
        for dx in (-0.5, 0.5): box("Symbole", col, None, (dx, -0.1, cz), (0.7, 0.14, 0.7), rot=(0, math.pi / 4, 0), bev=0.04)
        box("Symbole", "F2F2F2", None, (0, -0.02, cz), (1.9, 0.1, 0.9), bev=0.04)
    export(name, (4, 8, 1))

def marker():
    reset()
    rod("Piquet", "5A4A3C", "bois", (0, 0, 0), (0, 0, 4.6), 0.2, 0.15, seg=8)
    for z in (3.9, 4.35): cyl("Bande", "E8701F", None, (0, 0, z), 0.22, 0.34, seg=8)
    cyl("Bande", "F2F2F2", None, (0, 0, 4.12), 0.22, 0.12, seg=8)
    cyl("Pointe", "E8701F", None, (0, 0, 4.85), 0.15, 0.4, seg=8, r2=0.0)
    lathe("Neige", "FAFAFA", "neige", [(0, 0.0), (0.5, 0.0), (0.5, 0.2), (0.3, 0.6), (0, 0.78)], seg=10, loc=(0, 0, 0))
    export("Pole_Marker", (1, 5, 1))

def fence():
    reset(); W = 8
    for sx in (-1, 1):
        rod("Poteau", POST, "bois", (sx * 3.9, 0, 0), (sx * 3.9, 0, 4.0), 0.1, 0.08, seg=8)
    rod("Poteau", POST, "bois", (0, 0, 0), (0, 0, 4.0), 0.1, 0.08, seg=8)
    for z in (0.35, 3.85): rod("Corde", "D6D6D6", "toile", (-3.9, 0, z), (3.9, 0, z), 0.045, seg=5)
    n = 16
    for i in range(n + 1): rod("Filet", "E8701F", "toile", (-3.9 + 7.8 * i / n, 0, 0.35), (-3.9 + 7.8 * i / n, 0, 3.85), 0.03, seg=4, caps=False)
    for j in range(8): rod("Filet", "E8701F", "toile", (-3.9, 0, 0.35 + 3.5 * j / 7), (3.9, 0, 0.35 + 3.5 * j / 7), 0.03, seg=4, caps=False)
    for sx in (-1, 0, 1): rod("Contrefiche", POST, "bois", (sx * 3.9, 0, 2.6), (sx * 3.9, 0.9, 0.0), 0.08, seg=6)
    snow_slab("Neige", (0, 0, 0.35), (1, 0, 0), (0, 1, 0), 8, 1.6, thick=0.35, cell=1.2, sink=0.5, edge=0.45, lump=0.5)
    export("Net_Fence_8", (8, 4, 1))

def lamp():
    reset()
    box("Socle", "9A9690", "pierre", (0, 0, 0.35), (1.5, 1.5, 0.7), bev=0.1)
    rod("Mat", "6B727C", "metal", (0, 0, 0.6), (0, 0, 16.6), 0.34, 0.17, seg=10)
    rod("Bras", "6B727C", "metal", (0, 0, 16.2), (0, -0.55, 17.45), 0.12, seg=6)
    rod("Bras", "6B727C", "metal", (0, -0.55, 17.45), (0, -0.8, 17.45), 0.12, seg=6)
    box("Tete", "4A5058", "metal", (0, -0.8, 17.7), (1.5, 1.9, 0.4), bev=0.12)
    box("Lueur", "FFE9B0", None, (0, -0.8, 17.45), (1.2, 1.5, 0.1))
    snow_slab("Neige", (0, -0.8, 17.9), (1, 0, 0), (0, 1, 0), 1.5, 1.9, thick=0.22, cell=0.9, sink=0.1, edge=0.5, lump=0.3)
    snow_slab("Neige", (0, 0, 0.7), (1, 0, 0), (0, 1, 0), 1.5, 1.5, thick=0.3, cell=0.9, sink=0.1, edge=0.5, lump=0.3)
    export("Lamp_Night", (2, 18, 2))

ALL = {
    "Sign_Trail_Green": lambda: sign2("Sign_Trail_Green", "2E9E4A", "disc"),
    "Sign_Trail_Blue": lambda: sign2("Sign_Trail_Blue", "2F6FD0", "square"),
    "Sign_Trail_Red": lambda: sign2("Sign_Trail_Red", "D03030", "disc"),
    "Sign_Trail_Black": lambda: sign2("Sign_Trail_Black", "26262B", "diamond"),
    "Sign_Trail_Freeride": lambda: sign2("Sign_Trail_Freeride", "F08A1E", "double"),
    "Pole_Marker": marker, "Net_Fence_8": fence, "Lamp_Night": lamp,
}
if __name__ == "__main__":
    for k in (sys.argv[1:] or ALL): ALL[k]()
