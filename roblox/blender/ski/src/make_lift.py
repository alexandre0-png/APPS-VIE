# Lot 1 : sieges, cabine, pylones, perche, tapis, couverture de tapis.  Usage : python3 make_lift.py [nom...]
import sys
from lib_ski import *
MET = "9AA3AE"; DARK = "3B4048"; SEATC = "2F4F86"

def chair(name, W):
    reset(); hw = W / 2
    box("Assise", SEATC, "toile", (0, -0.3, 1.5), (W - 0.3, 2.3, 0.45), bev=0.12)
    box("Dossier", SEATC, "toile", (0, 1.05, 2.7), (W - 0.3, 0.5, 2.3), bev=0.12)
    for sx in (-1, 1):
        rod("Cadre", MET, "metal", (sx * hw * 0.985, -1.5, 2.45), (sx * hw * 0.985, 1.2, 2.45), 0.14, seg=6)
        rod("Cadre", MET, "metal", (sx * hw * 0.985, 1.2, 0.9), (sx * hw * 0.985, 1.2, 3.8), 0.14, seg=6)
        rod("Cadre", MET, "metal", (sx * hw * 0.985, -1.5, 2.45), (sx * hw * 0.985, -1.5, 0.35), 0.12, seg=6)
    rod("Repose", MET, "metal", (-hw * 0.985, -1.5, 0.35), (hw * 0.985, -1.5, 0.35), 0.13, seg=6)
    rod("Traverse", MET, "metal", (-hw * 0.985, 1.6, 4.0), (hw * 0.985, 1.6, 4.0), 0.16, seg=6)
    rod("Traverse", MET, "metal", (-hw * 0.985, 1.3, 0.9), (hw * 0.985, 1.3, 0.9), 0.14, seg=6)
    # suspente + pince
    rod("Suspente", MET, "metal", (0, 1.6, 3.9), (0, 1.6, 6.3), 0.22, 0.18, seg=8)
    rod("Suspente", MET, "metal", (-hw * 0.45, 1.6, 4.0), (0, 1.6, 5.6), 0.12, seg=6)
    rod("Suspente", MET, "metal", (hw * 0.45, 1.6, 4.0), (0, 1.6, 5.6), 0.12, seg=6)
    box("Pince", DARK, "metal", (0, 1.6, 6.55), (0.9, 1.8, 0.8), bev=0.1)
    cyl("Pince", DARK, "metal", (0, 1.6, 7.0), 0.42, 0.35, seg=12, rot=(math.pi / 2, 0, 0))
    snow_slab("Neige", (0, -0.3, 1.74), (1, 0, 0), (0, 1, 0), W - 0.6, 2.0, thick=0.28, cell=1.6, sink=0.12, edge=0.5, lump=0.3)
    snow_slab("Neige", (0, 1.05, 3.84), (1, 0, 0), (0, 1, 0), W - 0.6, 0.55, thick=0.25, cell=1.6, sink=0.12, edge=0.5, lump=0.3)
    export(name, (W, 7, 4))

def gondola():
    reset(); RED = "C4352B"
    box("Chassis", MET, "metal", (0, 0, 0.25), (6.8, 6.8, 0.35), bev=0.1)
    box("Jupe", RED, None, (0, 0, 1.3), (8.0, 8.0, 1.8), bev=0.35)
    box("Plancher", "55504C", "bois", (0, 0, 2.18), (7.2, 7.2, 0.15))
    for sy in (-1, 1): box("Banquette", "262A33", "toile", (0, sy * 2.9, 3.05), (6.4, 1.1, 0.5), bev=0.1); box("Banquette", "262A33", "toile", (0, sy * 3.45, 4.0), (6.4, 0.35, 1.4), bev=0.1)
    box("Vitres", "A9D3EA", None, (0, 0, 3.6), (7.7, 7.7, 2.7))
    for sx in (-1, 1):
        for sy in (-1, 1): box("Montants", RED, None, (sx * 3.9, sy * 3.9, 3.7), (0.38, 0.38, 2.9), bev=0.08)
    for sx in (-1, 1): box("Montants", RED, None, (sx * 3.95, 0, 3.7), (0.22, 0.3, 2.9)); box("Montants", RED, None, (0, sx * 3.95, 3.7), (0.3, 0.22, 2.9))
    box("Ceinture", RED, None, (0, 0, 5.0), (8.0, 8.0, 0.35), bev=0.1)
    box("Toit", "E4E6EA", None, (0, 0, 5.55), (7.6, 7.6, 0.9), bev=0.35)
    box("Toit", "E4E6EA", None, (0, 0, 6.05), (5.0, 5.0, 0.35), bev=0.12)
    for sx in (-1, 1): rod("Suspente", MET, "metal", (sx * 1.6, 0, 6.2), (0, 0, 8.0), 0.17, 0.15, seg=6)
    rod("Suspente", MET, "metal", (0, 0, 6.2), (0, 0, 8.7), 0.26, 0.2, seg=8)
    box("Pince", DARK, "metal", (0, 0, 8.55), (1.7, 1.0, 0.8), bev=0.1)
    snow_slab("Neige", (0, 0, 6.2), (1, 0, 0), (0, 1, 0), 7.2, 7.2, thick=0.38, cell=1.8, sink=0.25, edge=0.5, lump=0.45)
    export("Gondola_Cabin", (8, 9, 8))

def pylon(name, W, H, panels, bt=0.9):
    reset(); Hh = H - 4.2; b0 = W / 2 * 0.86; b1 = W * 0.17
    def bz(z): return b0 + (b1 - b0) * (z / Hh)
    box("Socle", "9A9690", "pierre", (0, 0, 0.7), (W * 0.9, W * 0.9, 1.4), bev=0.15)
    zs = [1.2 + (Hh - 1.2) * i / panels for i in range(panels + 1)]
    for sx in (-1, 1):
        for sy in (-1, 1):
            rod("Montant", "8E96A0", "metal", (sx * bz(zs[0]), sy * bz(zs[0]), zs[0]), (sx * bz(Hh), sy * bz(Hh), Hh), 0.16, 0.12, seg=6)
    for i in range(panels + 1):
        z = zs[i]; b = bz(z)
        for (a, c) in (((-1, -1), (1, -1)), ((1, -1), (1, 1)), ((1, 1), (-1, 1)), ((-1, 1), (-1, -1))):
            rod("Entretoise", "8E96A0", "metal", (a[0] * b, a[1] * b, z), (c[0] * b, c[1] * b, z), 0.08, seg=5, caps=False)
    for i in range(panels):
        z0, z1 = zs[i], zs[i + 1]; b0_, b1_ = bz(z0), bz(z1)
        for k, (a, c) in enumerate((((-1, -1), (1, -1)), ((1, -1), (1, 1)), ((1, 1), (-1, 1)), ((-1, 1), (-1, -1)))):
            s = 1 if (i + k) % 2 == 0 else -1
            p0 = (a[0] * b0_, a[1] * b0_, z0) if s > 0 else (c[0] * b0_, c[1] * b0_, z0); p1 = (c[0] * b1_, c[1] * b1_, z1) if s > 0 else (a[0] * b1_, a[1] * b1_, z1)
            rod("Diagonale", "8E96A0", "metal", p0, p1, 0.07, seg=5, caps=False)
    # tete : plateforme, traverse a poulies
    bh = bz(Hh)
    box("Plateforme", "6B727C", "metal", (0, 0, Hh + 0.12), (bh * 2 + 0.7, bh * 2 + 0.7, 0.25), bev=0.05)
    for sx in (-1, 1):
        for sy in (-1, 1): rod("Garde", "8E96A0", "metal", (sx * (bh + 0.3), sy * (bh + 0.3), Hh), (sx * (bh + 0.3), sy * (bh + 0.3), Hh + 1.0), 0.06, seg=5)
    rod("Garde", "8E96A0", "metal", (-bh - 0.3, bh + 0.3, Hh + 1.0), (bh + 0.3, bh + 0.3, Hh + 1.0), 0.06, seg=5)
    rod("Mat", "8E96A0", "metal", (0, 0, Hh), (0, 0, Hh + 2.2), 0.28, 0.22, seg=8)
    cz = Hh + 2.4
    rod("Traverse", "7C848E", "metal", (-W / 2 + 0.3, 0, cz), (W / 2 - 0.3, 0, cz), 0.26, seg=8)
    for sx in (-1, 1):
        x = sx * (W / 2 - 0.85)
        box("Balancier", DARK, "metal", (x, 0, cz + 0.55), (0.35, 3.3, 0.35), bev=0.05)
        rod("Balancier", DARK, "metal", (x, 0, cz), (x, 0, cz + 0.55), 0.12, seg=6)
        for k in range(4):
            y = -1.2 + k * 0.8
            cyl("Poulie", "2A2D33", "caoutchouc", (x, y, cz + 1.05), 0.5, 0.42, seg=14, rot=(0, math.pi / 2, 0))
            cyl("Moyeu", MET, "metal", (x, y, cz + 1.05), 0.17, 0.62, seg=8, rot=(0, math.pi / 2, 0))
        box("Flasque", DARK, "metal", (x - 0.28, 0, cz + 0.95), (0.1, 3.4, 0.9)); box("Flasque", DARK, "metal", (x + 0.28, 0, cz + 0.95), (0.1, 3.4, 0.9))
    snow_slab("Neige", (0, 0, Hh + 0.25), (1, 0, 0), (0, 1, 0), bh * 2 + 0.5, bh * 2 + 0.5, thick=0.3, cell=1.2, sink=0.1, edge=0.5, lump=0.3)
    snow_slab("Neige", (0, 0, 1.4), (1, 0, 0), (0, 1, 0), W * 0.85, W * 0.85, thick=0.5, cell=1.3, sink=0.2, edge=0.5, lump=0.4)
    export(name, (W, H, W))

def dragline():
    reset()
    box("Pince", DARK, "metal", (0, 0, 5.75), (0.7, 0.9, 0.55), bev=0.08)
    cyl("Ressort", MET, "metal", (0, 0, 5.15), 0.2, 0.75, seg=10)
    for i in range(7): cyl("Ressort", "5C626B", "metal", (0, 0, 4.8 + i * 0.11), 0.26, 0.06, seg=10)
    rod("Perche", "8E96A0", "metal", (0, 0, 4.75), (0, 0, 0.55), 0.1, 0.09, seg=8)
    rod("Poignee", "2A2D33", "caoutchouc", (0, 0, 2.1), (0, 0, 3.3), 0.15, seg=8)
    lathe("Assiette", "D9A441", None, [(0, 0.12), (0.4, 0.2), (0.95, 0.12), (1.0, 0.0), (0.9, -0.05), (0, -0.05)], seg=20, loc=(0, 0, 0.5))
    cyl("Moyeu", DARK, "metal", (0, 0, 0.62), 0.22, 0.22, seg=8)
    snow_slab("Neige", (0, 0, 0.68), (1, 0, 0), (0, 1, 0), 1.4, 1.4, thick=0.12, cell=0.7, sink=0.05, edge=0.5, lump=0.2)
    export("Dragline_Plate", (2, 6, 2))

def carpet_belt():
    reset(); L = 30
    box("Chassis", "6B727C", "metal", (0, 0, 0.3), (5.8, L, 0.5), bev=0.08)
    for sx in (-1, 1): box("Rebord", "8E96A0", "metal", (sx * 2.85, 0, 0.62), (0.3, L, 0.75), bev=0.06)
    # tapis : profil a nervures (dents de scie)
    n = 66; pts = []
    for i in range(n):
        y = -L / 2 + 0.6 + (L - 1.2) * i / (n - 1); pts += [(y, 0.74), (y + 0.2, 0.86)]
    pts = pts + [(L / 2 - 0.6 + 0.2, 0.62), (-L / 2 + 0.6, 0.62)]
    prism_x("Tapis", "46474E", "caoutchouc", pts, -2.5, 2.5, smooth=None)
    for sy in (-1, 1): cyl("Rouleau", MET, "metal", (0, sy * (L / 2 - 0.45), 0.55), 0.5, 5.4, seg=14, rot=(0, math.pi / 2, 0))
    for sy in (-1, 1): box("Tole", "6B727C", "metal", (0, sy * (L / 2 + 0.05), 0.55), (5.8, 0.4, 0.9), bev=0.08)
    for sy in (-1, 1):
        for sx in (-1, 1): snow_slab("Neige", (sx * 2.85, sy * 12, 1.0), (0, 1, 0), (1, 0, 0), 5.5, 0.28, thick=0.18, cell=1.5, sink=0.1, edge=0.5, lump=0.35)
    export("Carpet_Belt", (6, 1, 30))

def carpet_canopy():
    reset(); L = 30; hw = 4.0
    n = 18; outer = []; inner = []
    for i in range(n + 1):
        a = math.pi * i / n; outer.append((math.cos(a) * hw, 0.4 + math.sin(a) * 3.6))
    for i in range(n, -1, -1):
        a = math.pi * i / n; inner.append((math.cos(a) * (hw - 0.3), 0.4 + math.sin(a) * 3.3))
    pts = outer[::-1] + inner[::-1]
    pts = [(math.cos(math.pi * i / n) * hw, 0.4 + math.sin(math.pi * i / n) * 3.6) for i in range(n + 1)] + [(math.cos(math.pi * i / n) * (hw - 0.3), 0.4 + math.sin(math.pi * i / n) * 3.3) for i in range(n, -1, -1)]
    # polygone dans le sens anti-horaire : exterieur droite->gauche puis interieur gauche->droite
    prism_y("Toile", "BFC8D2", "toile", pts, -L / 2, L / 2, smooth=45)
    for k in range(7):
        y = -L / 2 + 0.4 + k * (L - 0.8) / 6
        arc = [(math.cos(math.pi * i / n) * (hw + 0.1), 0.4 + math.sin(math.pi * i / n) * 3.7) for i in range(n + 1)] + [(math.cos(math.pi * i / n) * (hw - 0.45), 0.4 + math.sin(math.pi * i / n) * 3.15) for i in range(n, -1, -1)]
        prism_y("Arceau", "7C848E", "metal", arc, y - 0.2, y + 0.2, smooth=45)
    for sx in (-1, 1): box("Soubassement", "8E96A0", "metal", (sx * (hw - 0.1), 0, 0.2), (0.5, L, 0.7), bev=0.06)
    sh = bpy.context.scene.objects
    t = [o for o in PARTS if o["pname"] == "Toile"][0]
    sn = snow_on(t, thr=0.6, thick=0.35, seed=3, patch=0.1, nscale=0.1, lump=0.5, minz=1.5)
    if sn: sn["pname"] = "Neige"
    export("Carpet_Canopy", (8, 4, 30))

ALL = {
    "Chair_3": lambda: chair("Chair_3", 7), "Chair_4": lambda: chair("Chair_4", 9), "Chair_6": lambda: chair("Chair_6", 13),
    "Gondola_Cabin": gondola,
    "Pylon_Lift_A": lambda: pylon("Pylon_Lift_A", 4, 40, 7), "Pylon_Lift_B": lambda: pylon("Pylon_Lift_B", 5, 55, 10),
    "Dragline_Plate": dragline, "Carpet_Belt": carpet_belt, "Carpet_Canopy": carpet_canopy,
}
if __name__ == "__main__":
    for k in (sys.argv[1:] or ALL): ALL[k]()
