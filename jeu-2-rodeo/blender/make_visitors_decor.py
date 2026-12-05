# Rodeo v1 : visiteurs (4), decor savane (7 modeles), tuile map.island1_savanna.
# Echelle reelle 1 unite = 1 stud (adulte ~5,8). Devant = -Y, origine au centre du sol, gauche = +X, couleurs plates.
# Usage : python make_visitors_decor.py <dossier_sortie> [modele ...]   (requiert bpy ; depend de scripts/blender_lib.py)
import sys, json, os, math
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "scripts"))
from blender_lib import *
import bpy
from mathutils import Vector
OUT = sys.argv[1]; ONLY = sys.argv[2:]; M = {}
os.makedirs(OUT, exist_ok=True)

_sph = sph
def sph(name, hexc, loc, r=1, sc=(1, 1, 1), seg=12, rings=8):
    old = os.environ.get("BEVEL"); os.environ["BEVEL"] = "0"
    try: return _sph(name, hexc, loc, r, sc, seg, rings)
    finally:
        if old is None: os.environ.pop("BEVEL", None)
        else: os.environ["BEVEL"] = old
def nobevel(fn, *a, **k):
    old = os.environ.get("BEVEL"); os.environ["BEVEL"] = "0"
    try: return fn(*a, **k)
    finally:
        if old is None: os.environ.pop("BEVEL", None)
        else: os.environ["BEVEL"] = old

def reg(maxparts):
    def deco(fn):
        if ONLY and fn.__name__ not in ONLY: return fn
        reset(); fn()
        n, t = export(os.path.join(OUT, fn.__name__ + ".fbx"))
        assert n <= maxparts, (fn.__name__, n)
        pts = [o.matrix_world @ Vector(c) for o in bpy.context.scene.objects if o.type == "MESH" for c in o.bound_box]
        mn = [round(min(p[i] for p in pts), 2) for i in range(3)]; mx = [round(max(p[i] for p in pts), 2) for i in range(3)]
        M[fn.__name__] = {"parts": n, "tris": t, "min": mn, "max": mx}
        return fn
    return deco

def bar(name, c, base, tgt_or_dir, ln=None, r1=0.1, r2=0.1, v=8, is_dir=True):
    base = Vector(base); d = Vector(tgt_or_dir)
    if not is_dir: d = d - base
    if ln is None: ln = d.length
    d = d.normalized(); loc = base + d * ln / 2
    cone(name, c, tuple(loc), r1, r2, ln, tuple(d.to_track_quat("Z", "Y").to_euler()), v)

# ---------------- personnages ----------------
SHOE = "3A2E26"
def person(ox, oy, s, hk, shirt, pants, skin, hair, hands=None, tag=""):
    # jambes (pose de marche), hanches, torse, tete, cheveux, yeux, bras. hk = taille relative de la tete.
    for side in (-1, 1):
        fy = -0.42 * side
        base = (ox + side * 0.4 * s, oy + fy * s, 0.22 * s); top = (ox + side * 0.4 * s, oy, 2.5 * s)
        bar("Jambe", pants, base, top, None, 0.3 * s, 0.38 * s, 9, False)
        sph("Chaussure", SHOE, (ox + side * 0.4 * s, oy + (fy - 0.2) * s, 0.22 * s), 0.34 * s, (1, 1.6, 0.65))
    sph("Hanches", pants, (ox, oy, 2.5 * s), 0.85 * s, (1, 0.65, 0.7))
    sph("Torse", shirt, (ox, oy, 3.3 * s), s, (0.95, 0.62, 1.15))
    hz = (4.2 + 0.8 * hk) * s
    sph("Tete", skin, (ox, oy - 0.05 * s, hz), 0.8 * hk * s, (1, 0.95, 1))
    sph("Nez", skin, (ox, oy - 0.74 * hk * s, hz - 0.08 * s), 0.1 * s, (1, 0.9, 1), seg=8, rings=6)
    if hair: sph("Cheveux", hair, (ox, oy + 0.14 * s, hz + 0.18 * hk * s), 0.82 * hk * s, (1.0, 0.95, 0.85))
    for k in (-1, 1): sph("Oeil", "1E1E1E", (ox + k * 0.3 * hk * s, oy - 0.72 * hk * s, hz + 0.06 * s), 0.09 * s, (0.8, 0.6, 1), seg=8, rings=6)
    for side in (-1, 1):
        S = Vector((ox + side * 1.0 * s, oy, 4.0 * s))
        T = hands[side] if hands and side in hands else Vector((ox + side * 1.3 * s, oy + 0.55 * side * s, 2.45 * s))
        sph("Epaule", shirt, tuple(S), 0.36 * s)
        bar("Bras", shirt, S, T, None, 0.3 * s, 0.25 * s, 8, False)
        sph("Main", skin, tuple(T), 0.27 * s)
    return hz

SK1, SK2 = "F2C9A0", "C68B59"

@reg(40)
def visitor_family1():
    ax, kx = -1.5, 1.9
    sa, sk = 1.0, 0.62
    hand = Vector((0.45, -0.15, 2.3))
    kid_sh = Vector((kx - 1.0 * sk, 0, 4.0 * sk))
    person(ax, 0, sa, 1.0, "3E8E9B", "4A5A7A", SK1, "5A3A24", {1: hand})
    sph("Sac", "C0504D", (ax, 0.85, 3.4), 0.9, (0.75, 0.38, 0.85))
    sph("Queue", "5A3A24", (ax, 0.75, 5.5), 0.3, (0.8, 0.8, 1.6), seg=8, rings=6)
    person(kx, 0, sk, 1.25, "E88A3A", "3F5F9A", SK1, "8A5A2B", {-1: hand + Vector((0, 0, 0.05))})

@reg(40)
def visitor_guide():
    hz = person(0, 0, 1.0, 1.0, "B59A5B", "6B5B3E", SK2, None)
    sph("Gilet", "7A6A3A", (0, -0.12, 3.5), 1, (0.99, 0.6, 0.85))
    sph("Poche", "6B5B3E", (0.5, -0.6, 3.2), 0.28, (1, 0.35, 1), seg=8, rings=5)
    sph("Poche", "6B5B3E", (-0.5, -0.6, 3.2), 0.28, (1, 0.35, 1), seg=8, rings=5)
    sph("Cheveux", "3A2A1E", (0, 0.45, hz + 0.1), 0.78, (1, 0.7, 0.8))
    sph("Bord", "C9A55A", (0, -0.05, hz + 0.58), 1, (1.45, 1.45, 0.14), seg=18, rings=6)
    sph("Calotte", "C9A55A", (0, 0, hz + 0.66), 0.88, (1, 1, 0.78), seg=16)
    sph("Ruban", "5A4224", (0, 0, hz + 0.6), 0.9, (1.0, 1.0, 0.2), seg=16, rings=6)
    sph("Sifflet", "D8D8D8", (0.0, -0.66, 3.9), 0.15, (1, 0.6, 1), seg=8, rings=5)

@reg(40)
def visitor_kid():
    s, hk = 0.62, 1.25
    hand = Vector((1.15, -0.5, 3.0))
    hz = person(0, 0, s, hk, "E8C93A", "3F5F9A", SK1, "8A5A2B", {1: hand})
    bx = 1.15
    sph("Ballon", "D93A3A", (bx, 0.0, 6.5), 1.15, (1, 1, 1.18), seg=14, rings=10)
    sph("Noeud", "B02A2A", (bx, 0.0, 5.25), 0.14, (1, 1, 1.4), seg=8, rings=5)
    bar("Ficelle", "E6E6E6", Vector((bx, 0, 5.15)), hand, None, 0.03, 0.03, 6, False)

@reg(40)
def visitor_scout():
    hz = person(0, 0, 1.0, 1.0, "6E8B4E", "7A6A4A", SK1, None,
                {-1: Vector((-0.55, -0.85, 4.45)), 1: Vector((0.55, -0.85, 4.45))})
    sph("Cheveux", "4A3322", (0, 0.45, hz + 0.1), 0.78, (1, 0.7, 0.8))
    sph("Casquette", "5E7D3A", (0, 0.05, hz + 0.38), 0.86, (1, 1, 0.62), seg=16)
    sph("Visiere", "4A6330", (0, -0.7, hz + 0.3), 1, (0.7, 0.75, 0.1), seg=14, rings=6)
    for k in (-1, 1):
        cyl("Jumelle", "2B2B2B", (k * 0.32, -0.95, hz + 0.02), 0.27, 0.8, (math.pi / 2, 0, 0), v=12)
        cyl("Lentille", "6FA8DC", (k * 0.32, -1.37, hz + 0.02), 0.22, 0.06, (math.pi / 2, 0, 0), v=12)
    box("Pont", "2B2B2B", (0, -0.95, hz + 0.02), (0.4, 0.4, 0.2))
    sph("Sac", "8A6A3A", (0, 0.85, 3.4), 0.9, (0.75, 0.38, 0.85))

# ---------------- decor ----------------
def acacia_at(ox, oy, s, variant):
    G1, G2, TR = "6F9A3A", "5C8530", "6B4A32"
    if variant == 0:
        bar("Tronc", TR, (ox, oy, -0.2 * s), (0.25, 0, 1), 6.5 * s, 0.95 * s, 0.5 * s, 9)
        bar("Branche", TR, (ox + 1.5 * s, oy, 5.6 * s), (0.9, 0.1, 0.8), 3.2 * s, 0.35 * s, 0.22 * s)
        bar("Branche", TR, (ox + 1.4 * s, oy, 5.8 * s), (-0.8, -0.2, 0.8), 3.2 * s, 0.35 * s, 0.22 * s)
        sph("Cime", G1, (ox + 1.6 * s, oy, 10.3 * s), 1, (7.2 * s, 6.4 * s, 1.5 * s), seg=16, rings=8)
        sph("Cime", G2, (ox + 4.4 * s, oy - 1.2 * s, 9.3 * s), 1, (4.2 * s, 3.8 * s, 1.1 * s), seg=14, rings=7)
        sph("Cime", G2, (ox - 2.2 * s, oy + 1.4 * s, 9.1 * s), 1, (4.4 * s, 3.6 * s, 1.1 * s), seg=14, rings=7)
        sph("Dessus", G1, (ox + 1.2 * s, oy + 0.2 * s, 11.3 * s), 1, (4.2 * s, 3.8 * s, 0.9 * s), seg=14, rings=7)
    else:
        bar("Tronc", TR, (ox, oy, -0.2 * s), (-0.1, 0, 1), 4.2 * s, 0.9 * s, 0.55 * s, 9)
        bar("Fourche", TR, (ox - 0.1 * s, oy, 3.8 * s), (-0.7, 0.2, 1), 4.0 * s, 0.5 * s, 0.28 * s)
        bar("Fourche", TR, (ox - 0.1 * s, oy, 3.8 * s), (0.8, -0.1, 1), 4.4 * s, 0.5 * s, 0.28 * s)
        sph("Cime", G2, (ox - 3.0 * s, oy + 0.3 * s, 8.6 * s), 1, (5.2 * s, 4.6 * s, 1.3 * s), seg=16, rings=8)
        sph("Cime", G1, (ox + 3.4 * s, oy - 0.4 * s, 9.1 * s), 1, (5.6 * s, 4.8 * s, 1.4 * s), seg=16, rings=8)
        sph("Cime", G1, (ox + 0.2 * s, oy + 0.6 * s, 9.4 * s), 1, (3.8 * s, 3.4 * s, 1.0 * s), seg=14, rings=7)

@reg(25)
def decor_acacia_a(): acacia_at(0, 0, 1, 0)
@reg(25)
def decor_acacia_b(): acacia_at(0, 0, 1, 1)

def rock_at(ox, oy, s, variant):
    A, B, C = "8E877B", "756E63", "A59E8E"
    if variant == 0:
        sph("Roche", A, (ox, oy, 1.7 * s), 1, (3.2 * s, 2.6 * s, 2.2 * s), seg=12, rings=8)
        sph("Roche", B, (ox + 2.9 * s, oy - 1.0 * s, 0.8 * s), 1, (1.8 * s, 1.5 * s, 1.1 * s))
        sph("Roche", C, (ox - 2.6 * s, oy + 1.4 * s, 0.6 * s), 1, (1.4 * s, 1.2 * s, 0.9 * s))
        sph("Caillou", B, (ox + 1.0 * s, oy - 2.6 * s, 0.25 * s), 1, (0.7 * s, 0.6 * s, 0.4 * s), seg=8, rings=6)
    else:
        sph("Roche", B, (ox, oy, 2.6 * s), 1, (1.8 * s, 1.6 * s, 3.2 * s), seg=12, rings=8)
        sph("Roche", A, (ox + 1.8 * s, oy - 0.5 * s, 1.5 * s), 1, (1.9 * s, 1.6 * s, 2.0 * s))
        sph("Roche", C, (ox - 1.5 * s, oy - 0.8 * s, 0.7 * s), 1, (1.6 * s, 1.3 * s, 1.1 * s))
        sph("Caillou", A, (ox + 0.4 * s, oy + 2.0 * s, 0.3 * s), 1, (0.8 * s, 0.7 * s, 0.5 * s), seg=8, rings=6)

@reg(25)
def decor_rock_a(): rock_at(0, 0, 1, 0)
@reg(25)
def decor_rock_b(): rock_at(0, 0, 1, 1)

def mound_at(ox, oy, s):
    A, B = "B0714E", "9A5F40"
    sph("Base", A, (ox, oy, 0.9 * s), 1, (2.8 * s, 2.7 * s, 1.5 * s), seg=14, rings=8)
    sph("Milieu", B, (ox, oy, 2.4 * s), 1, (2.0 * s, 1.9 * s, 1.8 * s), seg=14, rings=8)
    sph("Haut", A, (ox + 0.1 * s, oy, 3.9 * s), 1, (1.3 * s, 1.2 * s, 1.5 * s), seg=12, rings=8)
    sph("Pointe", B, (ox + 0.1 * s, oy, 5.1 * s), 1, (0.7 * s, 0.65 * s, 0.9 * s), seg=10, rings=6)
    for i, (a, z) in enumerate(((-90, 1.0), (-40, 2.2), (-135, 2.4))):
        r = 2.4 * s if z < 1.5 else 1.8 * s
        sph("Trou", "4A2E20", (ox + math.cos(math.radians(a)) * r * (1 - (z / (2.2 * 1.6)) ** 2 * 0.2), oy + math.sin(math.radians(a)) * r * 0.97, z * s), 0.28 * s, (1, 0.5, 1), seg=8, rings=5)

@reg(25)
def decor_termite_mound(): mound_at(0, 0, 1)

def tuft_at(ox, oy, s, n=11):
    cols = ("C9B458", "B5A04A", "9DAE4B", "D3BF62")
    for i in range(n):
        a = i * 2.4; r = (0.15 + 0.1 * (i % 4)) * s
        ln = (1.5 + 0.9 * ((i * 7) % 5) / 4) * s
        bar("Brin", cols[i % 4], (ox + math.cos(a) * r, oy + math.sin(a) * r, 0), (math.cos(a) * 0.45, math.sin(a) * 0.45, 1), ln, 0.17 * s, 0.015 * s, 6)

@reg(25)
def decor_grass_tuft():
    sph("Motte", "8F7A3E", (0, 0, 0.05), 0.55, (1, 1, 0.4), seg=10, rings=6)
    tuft_at(0, 0, 1)

@reg(25)
def decor_water_hole():
    cyl("Berge", "8B6B45", (0, 0, 0.18), 8.0, 0.36, v=28)
    cyl("Eau", "4FA3C7", (0, 0, 0.2), 6.4, 0.36, v=28)
    cyl("Reflet", "8CC9E0", (-1.5, 1.0, 0.4), 2.2, 0.04, v=16)
    for i in range(7):
        a = i * 0.9 + 0.3; r = 7.6 + 0.4 * (i % 2)
        sph("Pierre", "8E877B" if i % 2 else "756E63", (math.cos(a) * r, math.sin(a) * r, 0.5), 1, (1.1 + 0.4 * (i % 3), 0.9 + 0.3 * (i % 2), 0.7 + 0.2 * (i % 3)), seg=10, rings=6)
    for a, r in ((2.3, 6.2), (3.1, 6.6)):
        for j in range(3):
            aa = a + j * 0.12
            bar("Roseau", "6E8B3D", (math.cos(aa) * r, math.sin(aa) * r, 0.2), (math.cos(aa) * 0.12, math.sin(aa) * 0.12, 1), 3.2 - 0.5 * j, 0.1, 0.03, 6)
    cyl("Nenuphar", "5E9B4A", (1.8, -1.8, 0.4), 0.9, 0.05, v=12)
    cyl("Nenuphar", "5E9B4A", (-0.6, -3.2, 0.4), 0.7, 0.05, v=12)

# ---------------- tuile 150 studs ----------------
def mini_acacia(ox, oy, s, v):
    TR, G1, G2 = "6B4A32", "6F9A3A", "5C8530"
    bar("Tronc", TR, (ox, oy, -0.2 * s), (0.2, 0, 1), 6.0 * s, 0.9 * s, 0.5 * s, 8)
    sph("Cime", G1 if v else G2, (ox + 1.2 * s, oy, 9.6 * s), 1, (7.0 * s, 6.2 * s, 1.5 * s), seg=14, rings=7)
    sph("Cime", G2 if v else G1, (ox + 3.2 * s, oy - 0.8 * s, 8.8 * s), 1, (3.8 * s, 3.4 * s, 1.0 * s), seg=12, rings=6)

def mini_tuft(ox, oy, s):
    for i in range(3):
        a = i * 2.1; bar("Brin", ("C9B458", "B5A04A", "9DAE4B")[i], (ox + math.cos(a) * 0.2 * s, oy + math.sin(a) * 0.2 * s, 0), (math.cos(a) * 0.45, math.sin(a) * 0.45, 1), 1.8 * s, 0.17 * s, 0.015 * s, 6)

@reg(100)
def map_island1_savanna():
    nobevel(box, "Sol", "D8BF6A", (0, 0, -1.0), (150, 150, 2.0))
    for i, (x, y, rx, ry, c) in enumerate((
        (-45, 40, 20, 12, "9DB04A"), (40, 48, 16, 10, "88A03F"), (-50, -42, 15, 11, "88A03F"), (45, -45, 21, 12, "9DB04A"),
        (-20, 22, 8, 6, "B5B456"), (22, -22, 9, 6, "B5B456"), (-66, 12, 7, 15, "9DB04A"), (66, -14, 7, 14, "88A03F"))):
        sph("Pelouse", c, (x, y, 0), 1, (rx, ry, 0.22), seg=24, rings=6)
    nobevel(box, "Piste", "B98F5A", (0, 0, 0.05), (150, 9, 0.3))
    for sg in (-1, 1): nobevel(box, "Piste", "B98F5A", (0, sg * 39.75, 0.05), (7, 70.5, 0.3))
    for y in (-2.2, 2.2): nobevel(box, "Ornière", "A57C4B", (0, y, 0.22), (150, 0.9, 0.14))
    for x in (-1.6, 1.6):
        for sg in (-1, 1): nobevel(box, "Ornière", "A57C4B", (x, sg * 39.75, 0.22), (0.8, 70.5, 0.14))
    for (x, y, s, v) in ((-62, 60, 1.0, 0), (30, 66, 0.9, 1), (62, 30, 1.0, 1), (-64, -58, 0.9, 0)): mini_acacia(x, y, s, v)
    rock_pos = ((-30, 66, 0.7), (66, 62, 0.9), (-66, -22, 0.8), (22, -66, 0.7))
    for (x, y, s) in rock_pos:
        sph("Roche", "8E877B", (x, y, 1.2 * s), 1, (2.6 * s, 2.2 * s, 1.8 * s), seg=12, rings=8)
        sph("Roche", "756E63", (x + 2.6 * s, y - 1.0 * s, 0.6 * s), 1, (1.5 * s, 1.2 * s, 0.9 * s), seg=10, rings=6)
    for (x, y) in ((-34, -30), (46, 14)):
        sph("Termitiere", "B0714E", (x, y, 1.0), 1, (2.4, 2.3, 1.7), seg=12, rings=7)
        sph("Termitiere", "9A5F40", (x, y, 2.6), 1, (1.5, 1.4, 1.9), seg=12, rings=7)
    for (x, y) in ((-14, 70), (12, -70), (70, -64), (-70, 36), (-12, 14), (30, 30)): mini_tuft(x, y, 1.2)
    cyl("Mare", "8B6B45", (-46, -66, 0.15), 6.5, 0.3, v=20)
    cyl("Eau", "4FA3C7", (-46, -66, 0.2), 5.0, 0.32, v=20)
    sph("Pierre", "8E877B", (-39, -62, 0.4), 1, (1.2, 1.0, 0.7), seg=10, rings=6)

json.dump(M, open(os.path.join(OUT, "manifest.json"), "w"), indent=1)
print(json.dumps({k: (v["parts"], v["tris"], v["min"], v["max"]) for k, v in M.items()}))
