# Rodeo R1 : 8 animaux provisoires (non cubiques, distincts). Devant = -Y, origine au centre du sol, hauteur normalisee a 1, gauche = +X.
# Usage : python make_animals.py <dossier_sortie> [espece ...]   (requiert bpy ; depend de scripts/blender_lib.py)
import sys, json, os, math
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "scripts"))
from blender_lib import *
import bpy
from mathutils import Vector
OUT = sys.argv[1]; ONLY = sys.argv[2:]; M = {}
os.makedirs(OUT, exist_ok=True)

def normalize():
    objs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    pts = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
    zmin = min(p.z for p in pts); h = max(p.z for p in pts) - zmin
    f = 1.0 / h
    for o in objs:
        o.location = (o.location.x * f, o.location.y * f, (o.location.z - zmin) * f); o.scale = (o.scale.x * f,) * 3
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs: o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.transform_apply(location=True, scale=True)
    pts = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
    return max(p.z for p in pts) - min(p.z for p in pts)

_sph = sph
def sph(name, hexc, loc, r, sc=(1, 1, 1), seg=12, rings=8):
    old = os.environ.get("BEVEL"); os.environ["BEVEL"] = "0"
    try: return _sph(name, hexc, loc, r, sc, seg, rings)
    finally:
        if old is None: os.environ.pop("BEVEL", None)
        else: os.environ["BEVEL"] = old

def reg(fn):
    reset(); fn(); h = normalize(); n, t = export(os.path.join(OUT, fn.__name__ + ".fbx"))
    names = sorted(o.name.split("__")[0].split(".")[0] for o in bpy.context.scene.objects)
    M[fn.__name__] = {"parts": n, "tris": t, "height": round(h, 2), "names": names}

def bar(name, c, base, d, ln, r1, r2, v=8):
    d = Vector(d).normalized(); loc = Vector(base) + d * ln / 2
    cone(name, c, tuple(loc), r1, r2, ln, tuple(d.to_track_quat("Z", "Y").to_euler()), v)
def end(base, d, ln): return tuple(Vector(base) + Vector(d).normalized() * ln)
def leg(name, c, x, y, ztop, r1, r2, hoof=None, hh=0.05):
    # patte conique du sol (r1) vers le haut (r2), sabot/patin optionnel
    z0 = hh if hoof else 0
    cone(name, c, (x, y, z0 + (ztop - z0) / 2), r1, r2, ztop - z0, v=9)
    if hoof: cyl(name + "Sabot", hoof, (x, y, hh / 2), r1 * 1.08, hh, v=9)
def eyes(y, z, s, r=0.035, c="111111"):
    for k in (-1, 1): sph("Oeil", c, (k * s, y, z), r, (0.8, 0.8, 1), seg=8, rings=6)
def patch(name, c, side, y, z, B, w, h, t=0.03):
    # plaque plate posee sur la surface d'un ellipsoide B=(cz,sx,sy,sz) a (y,z)
    cz, sx, sy, sz = B; q = 1 - (y / sy) ** 2 - ((z - cz) / sz) ** 2
    if q <= 0.02: return
    sph(name, c, (side * sx * math.sqrt(q) * 0.97, y, z), 1, (t, w, h), seg=8, rings=5)
def band(name, c, y, B, t=0.03, k=1.04):
    # anneau autour du corps (ellipsoide B) a la position y
    cz, sx, sy, sz = B; f = math.sqrt(max(0.05, 1 - (y / sy) ** 2)) * k
    sph(name, c, (0, y, cz), 1, (sx * f, t, sz * f), seg=14, rings=6)

# ---------- 1. Buffle africain : massif, bosse, cornes recourbees ----------
def buffle():
    c, dk, hn = "694E37", "4A3626", "DCD2B4"
    B = (0.62, 0.40, 0.66, 0.36)
    sph("Corps", c, (0, 0, B[0]), 1, (B[1], B[2], B[3]), seg=16, rings=10)
    sph("Bosse", c, (0, -0.28, 0.93), 0.27, (1, 1.1, 0.9))
    sph("Poitrail", dk, (0, -0.42, 0.50), 0.27, (1.1, 0.9, 1))
    sph("Tete", c, (0, -0.84, 0.58), 0.22, (0.95, 1.2, 1.0))
    sph("Museau", dk, (0, -1.04, 0.5), 0.14, (1.1, 1, 0.8))
    sph("Front", dk, (0, -0.8, 0.72), 0.16, (1.5, 0.8, 0.6))
    for k in (-1, 1):
        bar("CorneBase", hn, (k * 0.17, -0.82, 0.7), (k, 0, 0.15), 0.26, 0.07, 0.055)
        bar("CorneHaut", hn, (k * 0.42, -0.82, 0.74), (k * 0.5, -0.2, 1), 0.24, 0.055, 0.02)
        sph("Oreille", c, (k * 0.25, -0.72, 0.6), 0.09, (1, 0.35, 0.7), seg=8, rings=5)
    eyes(-0.97, 0.64, 0.14)
    for k in (-1, 1):
        sph("Narine", "1A120C", (k * 0.05, -1.14, 0.52), 0.025, seg=6, rings=4)
        leg("PatteAv" + G(k), c, k * 0.2, -0.42, 0.42, 0.09, 0.12, "2A1E16", 0.07)
        leg("PatteAr" + G(k), c, k * 0.2, 0.42, 0.42, 0.09, 0.13, "2A1E16", 0.07)
    bar("Queue", dk, (0, 0.62, 0.7), (0, 0.4, -1), 0.45, 0.035, 0.02)
    sph("QueueTouffe", "2A1E16", (0, 0.72, 0.22), 0.07, (1, 1.2, 1.6))
def G(k): return "G" if k > 0 else "D"
reg(buffle)

# ---------- 2. Zebre : fin, cou arque, rayures noires ----------
def zebre():
    c, st = "EBEBE1", "1C1C1C"
    B = (0.64, 0.2, 0.5, 0.22)
    sph("Corps", c, (0, 0, B[0]), 1, (B[1], B[2], B[3]), seg=16, rings=10)
    sph("Croupe", c, (0, 0.3, 0.66), 0.21, (1, 1.1, 1.05))
    for i, y in enumerate((-0.36, -0.24, -0.12, 0, 0.12, 0.24, 0.36)): band("Rayure", st, y, B, 0.04, 1.07)
    bar("Cou", c, (0, -0.38, 0.72), (0, -0.55, 0.85), 0.5, 0.15, 0.09)
    for i, t in enumerate((0.12, 0.26, 0.4)):
        p = Vector((0, -0.38, 0.72)) + Vector((0, -0.55, 0.85)).normalized() * 0.5 * t * 1.6
        sph("RayureCou", st, (0, p.y, p.z + 0.03), 0.11, (1.0, 0.1, 1.0), seg=8, rings=5)
    sph("Tete", c, (0, -0.78, 1.14), 0.12, (0.85, 1.4, 0.9))
    sph("Museau", "2B2B2B", (0, -0.94, 1.06), 0.075, (0.9, 1.1, 0.8))
    sph("Crinière", st, (0, -0.56, 1.1), 0.07, (0.5, 1, 2.6))
    sph("Toupet", st, (0, -0.76, 1.27), 0.05, (0.6, 1, 1.4))
    for k in (-1, 1):
        sph("Oreille", c, (k * 0.07, -0.68, 1.27), 0.045, (0.7, 0.5, 1.8), seg=8, rings=5)
        leg("PatteAv" + G(k), c, k * 0.12, -0.32, 0.5, 0.045, 0.075, "2B2B2B", 0.06)
        leg("PatteAr" + G(k), c, k * 0.12, 0.34, 0.5, 0.045, 0.085, "2B2B2B", 0.06)
        for y, nm in ((-0.32, "Av"), (0.34, "Ar")):
            cyl("RayurePatte" + nm + G(k), st, (k * 0.12, y, 0.27), 0.064, 0.045, v=9); cyl("RayurePatteB" + nm + G(k), st, (k * 0.12, y, 0.4), 0.06, 0.04, v=9)
    eyes(-0.86, 1.19, 0.08, 0.022)
    bar("Queue", c, (0, 0.6, 0.72), (0, 0.5, -1), 0.4, 0.025, 0.02)
    sph("QueueTouffe", st, (0, 0.78, 0.3), 0.05, (1, 1.2, 2.2))
reg(zebre)

# ---------- 3. Elephant : enorme, grandes oreilles, trompe, defenses ----------
def elephant():
    c, ear, tk = "737373", "6A6464", "EFE8D2"
    sph("Corps", c, (0, 0.05, 0.62), 1, (0.46, 0.68, 0.42), seg=16, rings=10)
    sph("Dos", c, (0, 0.05, 0.84), 0.3, (1.3, 1.9, 0.6))
    sph("Tete", c, (0, -0.72, 0.68), 0.3, (1.0, 0.95, 1.05), seg=14)
    sph("Front", c, (0, -0.78, 0.9), 0.2, (1.2, 0.8, 0.7))
    for k in (-1, 1):
        sph("Oreille", ear, (k * 0.36, -0.62, 0.76), 0.3, (0.12, 1.0, 1.15), seg=14)
        sph("OreilleInt", "8E8282", (k * 0.41, -0.62, 0.76), 0.2, (0.1, 1.0, 1.1), seg=12)
        bar("Defense" + G(k), tk, (k * 0.14, -0.9, 0.52), (k * 0.2, -1, -0.15), 0.3, 0.05, 0.035)
        bar("DefensePointe" + G(k), tk, (k * 0.17, -1.17, 0.46), (k * 0.1, -0.5, 0.9), 0.2, 0.035, 0.012)
        leg("PatteAv" + G(k), c, k * 0.26, -0.4, 0.46, 0.14, 0.17, "A9A294", 0.07)
        leg("PatteAr" + G(k), c, k * 0.26, 0.5, 0.46, 0.14, 0.18, "A9A294", 0.07)
        sph("Oeil", "111111", (k * 0.2, -0.95, 0.76), 0.03, seg=8, rings=6)
    # trompe en 4 segments qui s'enroulent
    p = (0, -0.96, 0.62)
    for i, (d, ln, r1, r2) in enumerate((((0, -0.5, -0.9), 0.24, 0.12, 0.1), ((0, -0.25, -1), 0.24, 0.1, 0.085), ((0, 0.1, -1), 0.2, 0.085, 0.07), ((0, 0.7, -0.5), 0.17, 0.07, 0.055))):
        bar("Trompe%d" % (i + 1), c, p, d, ln, r2, r1) if False else bar("Trompe%d" % (i + 1), c, p, d, ln, r1, r2)
        p = end(p, d, ln)
    bar("Queue", c, (0, 0.72, 0.7), (0, 0.3, -1), 0.4, 0.04, 0.025)
    sph("QueueTouffe", "4A4646", (0, 0.8, 0.3), 0.05, (1, 1, 1.8))
reg(elephant)

# ---------- 4. Girafe : tres long cou, jambes longues, taches ----------
def girafe():
    c, sp = "D29B41", "8A5A24"
    B = (0.9, 0.2, 0.42, 0.22)
    sph("Corps", c, (0, 0, B[0]), 1, (B[1], B[2], B[3]), seg=16, rings=10)
    sph("Croupe", c, (0, 0.28, 0.88), 0.18, (1, 1.2, 1.1))
    bar("Cou", c, (0, -0.3, 1.0), (0, -0.3, 1), 1.0, 0.13, 0.075)
    p = end((0, -0.3, 1.0), (0, -0.3, 1), 1.0)
    sph("Tete", c, (p[0], p[1] - 0.08, p[2] + 0.04), 0.1, (0.85, 1.5, 0.85))
    sph("Museau", "6B4A2A", (0, p[1] - 0.22, p[2] - 0.02), 0.06, (1, 1.2, 0.8))
    bar("Crinière", "5A3A18", (0, -0.2, 1.0), (0, -0.3, 1), 0.95, 0.035, 0.022)
    for k in (-1, 1):
        bar("Ossicone" + G(k), "5A3A18", (k * 0.05, p[1] - 0.02, p[2] + 0.1), (k * 0.15, 0, 1), 0.14, 0.022, 0.016)
        sph("OssiconeBout" + G(k), "3A2410", (k * 0.07, p[1] - 0.02, p[2] + 0.255), 0.03, seg=6, rings=5)
        sph("Oreille" + G(k), c, (k * 0.11, p[1] + 0.02, p[2] + 0.04), 0.04, (1.8, 0.5, 0.8), seg=8, rings=5)
        sph("Oeil", "111111", (k * 0.07, p[1] - 0.1, p[2] + 0.05), 0.022, seg=8, rings=6)
        leg("PatteAv" + G(k), c, k * 0.13, -0.26, 0.82, 0.04, 0.085, "3A2A18", 0.06)
        leg("PatteAr" + G(k), c, k * 0.13, 0.3, 0.82, 0.04, 0.095, "3A2A18", 0.06)
    for side in (-1, 1):
        for y, z, w, h in ((-0.3, 0.97, 0.08, 0.07), (-0.05, 1.0, 0.09, 0.08), (0.18, 0.92, 0.08, 0.1), (-0.15, 0.82, 0.09, 0.07), (0.1, 0.76, 0.1, 0.06), (0.32, 0.84, 0.06, 0.07)):
            patch("Tache", sp, side, y, z, B, w, h)
    for i, t in enumerate((0.25, 0.55, 0.8)):
        sph("TacheCou", sp, (0, -0.3 - t * 0.3 + 0.0, 1.0 + t * 1.0), 0.07, (1.25, 1, 1.4), seg=8, rings=5)
    bar("Queue", c, (0, 0.46, 0.96), (0, 0.4, -1), 0.5, 0.025, 0.018)
    sph("QueueTouffe", "3A2410", (0, 0.65, 0.4), 0.05, (1, 1.2, 2.2))
reg(girafe)

# ---------- 5. Gorille : debout sur les jointures, gros bras, dos argente, crinière ----------
def gorille():
    c, sk, sv = "373737", "5A5A5A", "A8A8A8"
    sph("Torse", c, (0, 0, 0.62), 1, (0.34, 0.3, 0.4), seg=14, rings=10)
    sph("Ventre", c, (0, -0.04, 0.42), 0.3, (1.15, 1, 1.1))
    sph("DosArgente", sv, (0, 0.17, 0.72), 0.3, (1.0, 0.45, 1.05), seg=14)
    sph("Poitrail", sk, (0, -0.22, 0.7), 0.2, (1.1, 0.4, 1.0))
    sph("Epaules", c, (0, -0.03, 0.9), 0.3, (1.65, 1.1, 0.75), seg=14)
    for i, (x, z) in enumerate(((-0.2, 0.97), (0, 1.02), (0.2, 0.97))):
        sph("Criniere", "2A2A2A", (x, 0.05, z), 0.13, (1, 1.2, 0.8), seg=8, rings=5)
    sph("Tete", c, (0, -0.2, 1.0), 0.17, (1, 1, 1.05))
    sph("Crete", c, (0, -0.16, 1.15), 0.11, (0.9, 1.4, 0.9))
    sph("Visage", sk, (0, -0.31, 0.97), 0.12, (1.0, 0.7, 1.0))
    sph("Museau", "6A6A6A", (0, -0.36, 0.92), 0.08, (1.2, 0.8, 0.9))
    sph("Arcade", c, (0, -0.3, 1.06), 0.1, (1.6, 0.8, 0.45))
    for k in (-1, 1):
        sph("Oeil", "0A0A0A", (k * 0.06, -0.37, 1.02), 0.022, seg=8, rings=6)
        sph("Narine", "111111", (k * 0.03, -0.42, 0.93), 0.014, seg=6, rings=4)
        sph("Oreille", c, (k * 0.17, -0.19, 0.99), 0.03, (0.5, 0.9, 1.3), seg=8, rings=5)
        bar("Bras" + G(k), c, (k * 0.4, -0.03, 0.9), (k * 0.25, -0.12, -1), 0.8, 0.1, 0.13)
        sph("Poing" + G(k), "2A2A2A", (k * 0.47, -0.12, 0.08), 0.1, (1.0, 1.1, 0.85))
        sph("Cuisse" + G(k), c, (k * 0.2, 0.08, 0.3), 0.15, (1.0, 1.0, 1.3))
        leg("Jambe" + G(k), c, k * 0.2, -0.02, 0.28, 0.08, 0.1, "2A2A2A", 0.05)
        sph("Pied" + G(k), "2A2A2A", (k * 0.2, -0.08, 0.03), 0.09, (1, 1.5, 0.5), seg=8, rings=5)
reg(gorille)

# ---------- 6. Crocodile : long, bas, machoire, queue, dos a ecailles ----------
def crocodile():
    c, bl, tx = "416E41", "D8D49A", "2E4F2E"
    B = (0.2, 0.22, 0.62, 0.14)
    sph("Corps", c, (0, 0, B[0]), 1, (B[1], B[2], B[3]), seg=16, rings=10)
    sph("Ventre", bl, (0, -0.02, 0.1), 0.2, (1.0, 2.6, 0.5), seg=12, rings=6)
    sph("Crane", c, (0, -0.72, 0.24), 0.17, (1.0, 1.1, 0.75))
    bar("Museau", c, (0, -0.8, 0.22), (0, -1, 0), 0.45, 0.1, 0.075, 10)
    bar("Machoire", bl, (0, -0.8, 0.14), (0, -1, 0), 0.42, 0.075, 0.055, 10)
    sph("NaseauBout", c, (0, -1.25, 0.24), 0.08, (1, 1, 0.8))
    for k in (-1, 1):
        sph("Oeil", "D8C23A", (k * 0.11, -0.74, 0.37), 0.045, (1, 1, 1), seg=8, rings=6)
        sph("Pupille", "111111", (k * 0.14, -0.74, 0.37), 0.02, (0.6, 0.6, 1.2), seg=6, rings=4)
        sph("Arcade" + G(k), tx, (k * 0.11, -0.72, 0.4), 0.06, seg=8, rings=5)
        for i, d in enumerate((-0.98, -1.1)):
            cone("Dent%d" % (i + 1) + G(k), "FFF8E0", (k * 0.07, d - 0.0, 0.17), 0.012, 0.0, 0.05, v=5)
        # pattes ecartees : cuisse oblique + patte
        for nm, y in (("Av", -0.38), ("Ar", 0.38)):
            bar("Patte" + nm + G(k), c, (k * 0.2, y, 0.17), (k * 1, 0, -0.9), 0.17, 0.065, 0.05)
            sph("Pied" + nm + G(k), tx, (k * 0.3, y - 0.03, 0.025), 0.065, (1.2, 1.5, 0.4), seg=8, rings=5)
    # ecailles dorsales
    for i, y in enumerate((-0.45, -0.3, -0.15, 0, 0.15, 0.3, 0.45)):
        sph("Ecaille", tx, (0, y, 0.33 - (abs(y) / 0.62) ** 2 * 0.1), 0.06, (1.4, 0.7, 1.0), seg=8, rings=5)
    # queue : 4 segments decroissants
    p = (0, 0.55, 0.19)
    for i, (r1, r2, ln, dz) in enumerate(((0.13, 0.1, 0.4, -0.05), (0.1, 0.07, 0.4, -0.05), (0.07, 0.045, 0.35, 0.0), (0.045, 0.012, 0.35, 0.05))):
        d = (0.25 * (1 if i % 2 == 0 else -1) * (i > 0), 1, dz); bar("Queue%d" % (i + 1), c, p, d, ln, r1, r2, 8)
        p = end(p, d, ln)
        sph("QueueEcaille%d" % (i + 1), tx, (p[0], p[1] - ln * 0.5, p[2] + r2 + 0.01), r2 * 0.9, (1, 1.3, 0.7), seg=6, rings=4)
reg(crocodile)

# ---------- 7. Tigre : felin muscle, rayures, queue rayee ----------
def tigre():
    c, st, cr = "DC7D23", "151515", "F4E6CC"
    B = (0.58, 0.19, 0.5, 0.2)
    sph("Corps", c, (0, 0, B[0]), 1, (B[1], B[2], B[3]), seg=16, rings=10)
    sph("Ventre", cr, (0, 0, 0.47), 0.17, (1.0, 2.6, 0.7))
    sph("Epaule", c, (0, -0.3, 0.64), 0.2, (1.15, 1.1, 1.05))
    sph("Hanche", c, (0, 0.32, 0.6), 0.2, (1.1, 1.2, 1.0))
    sph("Tete", c, (0, -0.68, 0.76), 0.17, (1.2, 1.0, 1.0))
    sph("Museau", cr, (0, -0.82, 0.71), 0.09, (1.3, 1.0, 0.85))
    sph("Nez", "D86A74", (0, -0.9, 0.74), 0.03, (1.4, 1, 0.9), seg=6, rings=4)
    sph("Cou", c, (0, -0.5, 0.7), 0.17, (1.1, 1.2, 1.1))
    for i, y in enumerate((-0.38, -0.22, -0.06, 0.1, 0.26, 0.4)):
        for side in (-1, 1):
            patch("Rayure", st, side, y, 0.62 + (0.05 if i % 2 else 0), B, 0.035, 0.12)
            patch("RayureBas", st, side, y + 0.04, 0.45, B, 0.03, 0.07)
    for k in (-1, 1):
        sph("Oreille", c, (k * 0.13, -0.62, 0.93), 0.06, (1, 0.55, 1), seg=8, rings=5)
        sph("OreilleInt", "F4E6CC", (k * 0.13, -0.64, 0.93), 0.035, (0.9, 0.4, 0.9), seg=6, rings=4)
        sph("Oeil", "E8C020", (k * 0.08, -0.82, 0.8), 0.03, (1, 0.7, 1), seg=8, rings=6)
        sph("Joue" + G(k), cr, (k * 0.12, -0.74, 0.7), 0.06, (1, 1.2, 0.8), seg=8, rings=5)
        sph("RayureTete", st, (k * 0.1, -0.74, 0.9), 0.04, (0.5, 1.2, 0.5), seg=6, rings=4)
        leg("PatteAv" + G(k), c, k * 0.14, -0.32, 0.5, 0.06, 0.09, None)
        leg("PatteAr" + G(k), c, k * 0.14, 0.34, 0.5, 0.065, 0.1, None)
        sph("Patin" + G(k), cr, (k * 0.14, -0.35, 0.04), 0.075, (1, 1.4, 0.55), seg=8, rings=5)
        sph("PatinAr" + G(k), cr, (k * 0.14, 0.31, 0.04), 0.08, (1, 1.4, 0.55), seg=8, rings=5)
        cyl("RayurePatte" + G(k), st, (k * 0.14, -0.32, 0.3), 0.075, 0.025, v=9)
    p = (0, 0.55, 0.62)
    for i, (d, ln, r1, r2) in enumerate((((0, 0.6, 0.15), 0.3, 0.05, 0.045), ((0, 0.4, -0.6), 0.28, 0.045, 0.04), ((0, 0.2, -1), 0.26, 0.04, 0.035))):
        bar("Queue%d" % (i + 1), c, p, d, ln, r1, r2); p = end(p, d, ln)
        cyl("QueueRayure%d" % (i + 1), st, (p[0], p[1] - 0.05, p[2] + (0.07 if i == 0 else 0.0) + (0.02 if i == 1 else 0.1)), r2 * 1.25, 0.03, (math.radians(70), 0, 0), v=8)
    sph("QueueBout", st, p, 0.04, seg=6, rings=4)
reg(tigre)

# ---------- 8. Rhinoceros : blindé, deux cornes, plis, oreilles ----------
def rhinoceros():
    c, fd, hn = "6C6C67", "5A5A55", "B8B09A"
    B = (0.58, 0.38, 0.66, 0.36)
    sph("Corps", c, (0, 0, B[0]), 1, (B[1], B[2], B[3]), seg=16, rings=10)
    sph("Epaule", c, (0, -0.28, 0.66), 0.34, (1.1, 1.0, 1.05))
    sph("Croupe", c, (0, 0.38, 0.62), 0.33, (1.05, 1.0, 1.0))
    for y in (-0.5, -0.05, 0.3):
        band("Pli", fd, y, B, 0.028, 1.03)
    sph("Cou", c, (0, -0.62, 0.52), 0.25, (1.2, 1.0, 1.05))
    sph("Tete", c, (0, -0.86, 0.38), 0.21, (0.95, 1.4, 0.9))
    sph("Museau", fd, (0, -1.06, 0.3), 0.14, (1.1, 1.2, 0.8))
    sph("Levre", fd, (0, -1.12, 0.22), 0.1, (1.3, 1.0, 0.5), seg=8, rings=5)
    bar("CornePrincipale", hn, (0, -1.04, 0.38), (0, -0.55, 1), 0.34, 0.075, 0.012, 10)
    bar("CornePetite", hn, (0, -0.84, 0.5), (0, -0.2, 1), 0.17, 0.06, 0.012, 10)
    for k in (-1, 1):
        sph("Oreille", c, (k * 0.13, -0.74, 0.58), 0.07, (0.6, 0.5, 1.5), seg=8, rings=5)
        sph("Oeil", "111111", (k * 0.2, -0.92, 0.44), 0.025, seg=8, rings=6)
        sph("Narine" + G(k), "222222", (k * 0.06, -1.2, 0.27), 0.02, seg=6, rings=4)
        leg("PatteAv" + G(k), c, k * 0.22, -0.4, 0.38, 0.12, 0.15, fd, 0.08)
        leg("PatteAr" + G(k), c, k * 0.22, 0.44, 0.38, 0.12, 0.16, fd, 0.08)
    bar("Queue", fd, (0, 0.68, 0.7), (0, 0.2, -1), 0.4, 0.035, 0.02)
    sph("QueueTouffe", "2E2E2A", (0, 0.76, 0.28), 0.05, (1, 1.2, 1.8))
reg(rhinoceros)

json.dump(M, open(os.path.join(OUT, "manifest.json"), "w"), indent=1)
print(json.dumps({k: (v["parts"], v["tris"], v["height"]) for k, v in M.items()}))
