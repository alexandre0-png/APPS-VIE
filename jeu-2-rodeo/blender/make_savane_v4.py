# Rodeo modeles v4 : 10 especes de la savane + Lion ancestral (boss), versions plus abouties (yeux a pupilles, sourcils, silhouettes affinees).
# Nouveaux assets distincts des v1/v3. Variantes = couleurs/textures cote jeu, pas de nouveau maillage.
# Devant = -Y, origine au centre du sol, hauteur normalisee a 1, <= 40 pieces, noms Nom__RRGGBB.
# Usage : python make_savane_v4.py <dossier_sortie> [v4_autruche ...]   (requiert bpy ; depend de scripts/blender_lib.py)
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
    if ONLY and fn.__name__ not in ONLY: return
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
def G(k): return "G" if k > 0 else "D"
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



BR = "1E1610"
def eyes2(y, z, x, r=0.035, brow=None, pc="111111", ec="F4F0E6", bc=BR):
    # oeil blanc + pupille ; brow>0 : regard dur (coin interne bas), brow<0 : doux
    for k in (-1, 1):
        sph("OeilBlanc", ec, (k * x, y, z), r, (0.9, 0.55, 1.0), seg=8, rings=6)
        sph("Pupille", pc, (k * x * 0.97, y - r * 0.5, z), r * 0.6, (0.8, 0.5, 1.0), seg=6, rings=4)
        if brow is not None:
            bar("Sourcil", bc, (k * (x - r * 1.1), y - r * 0.2, z + r * 1.8 - brow * r * 0.6), (k, 0, brow * 0.6), r * 2.6, r * 0.5, r * 0.4, 6)


# ---------- Buffle : massif, regard buté, grosses cornes recourbees ----------
def v4_buffle():
    c, dk, hn = "694E37", "4A3626", "DCD2B4"
    B = (0.62, 0.40, 0.66, 0.36)
    sph("Corps", c, (0, 0, B[0]), 1, (B[1], B[2], B[3]), seg=16, rings=10)
    sph("Bosse", c, (0, -0.28, 0.93), 0.27, (1, 1.1, 0.9))
    sph("Poitrail", dk, (0, -0.42, 0.50), 0.27, (1.1, 0.9, 1))
    sph("Tete", c, (0, -0.84, 0.58), 0.22, (0.95, 1.2, 1.0))
    sph("Museau", dk, (0, -1.04, 0.5), 0.14, (1.1, 1, 0.8))
    sph("Front", dk, (0, -0.8, 0.72), 0.16, (1.5, 0.8, 0.6))
    for k in (-1, 1):
        p = (k * 0.17, -0.82, 0.7)
        for i, (d, ln, r1, r2) in enumerate((((k, 0, 0.15), 0.24, 0.08, 0.065), ((k * 0.7, -0.1, 0.8), 0.22, 0.065, 0.045), ((-k * 0.3, -0.35, 1), 0.2, 0.045, 0.012))):
            bar("Corne%d" % (i + 1) + G(k), hn, p, d, ln, r1, r2, 9); p = end(p, d, ln)
        sph("Oreille", c, (k * 0.25, -0.7, 0.58), 0.09, (1, 0.35, 0.7), seg=8, rings=5)
        sph("Narine", "1A120C", (k * 0.05, -1.14, 0.52), 0.025, seg=6, rings=4)
        leg("PatteAv" + G(k), c, k * 0.2, -0.42, 0.42, 0.09, 0.12, "2A1E16", 0.07)
        leg("PatteAr" + G(k), c, k * 0.2, 0.42, 0.42, 0.09, 0.13, "2A1E16", 0.07)
    eyes2(-0.95, 0.63, 0.15, 0.04, brow=0.9, pc="2A0E0A", ec="E8DCC0")
    bar("Queue", dk, (0, 0.62, 0.7), (0, 0.4, -1), 0.45, 0.035, 0.02)
    sph("QueueTouffe", "2A1E16", (0, 0.72, 0.22), 0.07, (1, 1.2, 1.6))
reg(v4_buffle)

# ---------- Zebre : fin, cou arque, rayures, regard doux ----------
def v4_zebre():
    c, st = "EBEBE1", "1C1C1C"
    B = (0.64, 0.2, 0.5, 0.22)
    sph("Corps", c, (0, 0, B[0]), 1, (B[1], B[2], B[3]), seg=16, rings=10)
    sph("Croupe", c, (0, 0.3, 0.66), 0.21, (1, 1.1, 1.05))
    for y in (-0.3, -0.15, 0, 0.15, 0.3): band("Rayure", st, y, B, 0.04, 1.07)
    bar("Cou", c, (0, -0.38, 0.72), (0, -0.55, 0.85), 0.5, 0.15, 0.09)
    for t in (0.12, 0.26, 0.4):
        p = Vector((0, -0.38, 0.72)) + Vector((0, -0.55, 0.85)).normalized() * 0.5 * t * 1.6
        sph("RayureCou", st, (0, p.y, p.z + 0.03), 0.11, (1.0, 0.1, 1.0), seg=8, rings=5)
    sph("Tete", c, (0, -0.78, 1.14), 0.12, (0.85, 1.4, 0.9))
    sph("Museau", "2B2B2B", (0, -0.94, 1.06), 0.075, (0.9, 1.1, 0.8))
    sph("Criniere", st, (0, -0.56, 1.1), 0.07, (0.5, 1, 2.6))
    sph("Toupet", st, (0, -0.76, 1.27), 0.05, (0.6, 1, 1.4))
    for k in (-1, 1):
        sph("Oreille", c, (k * 0.07, -0.68, 1.27), 0.045, (0.7, 0.5, 1.8), seg=8, rings=5)
        leg("PatteAv" + G(k), c, k * 0.12, -0.32, 0.5, 0.045, 0.075, "2B2B2B", 0.06)
        leg("PatteAr" + G(k), c, k * 0.12, 0.34, 0.5, 0.045, 0.085, "2B2B2B", 0.06)
        cyl("RayurePatteAv" + G(k), st, (k * 0.12, -0.32, 0.3), 0.064, 0.045, v=9)
        cyl("RayurePatteAr" + G(k), st, (k * 0.12, 0.34, 0.3), 0.07, 0.045, v=9)
    eyes2(-0.88, 1.2, 0.085, 0.03, brow=-0.5, ec="FFFFFF")
    bar("Queue", c, (0, 0.6, 0.72), (0, 0.5, -1), 0.4, 0.025, 0.02)
    sph("QueueTouffe", st, (0, 0.78, 0.3), 0.05, (1, 1.2, 2.2))
reg(v4_zebre)

# ---------- Elephant : enorme, grandes oreilles, trompe enroulee, regard doux ----------
def v4_elephant():
    c, ear, tk = "737373", "6A6464", "EFE8D2"
    sph("Corps", c, (0, 0.05, 0.62), 1, (0.46, 0.68, 0.42), seg=16, rings=10)
    sph("Dos", c, (0, 0.05, 0.84), 0.3, (1.3, 1.9, 0.6))
    sph("Tete", c, (0, -0.72, 0.68), 0.3, (1.0, 0.95, 1.05), seg=14)
    sph("Front", c, (0, -0.78, 0.9), 0.2, (1.2, 0.8, 0.7))
    for k in (-1, 1):
        sph("Oreille", ear, (k * 0.38, -0.6, 0.78), 0.3, (0.12, 1.0, 1.15), seg=14)
        sph("OreilleInt", "8E8282", (k * 0.43, -0.6, 0.78), 0.2, (0.1, 1.0, 1.1), seg=12)
        bar("Defense" + G(k), tk, (k * 0.16, -0.9, 0.52), (k * 0.2, -1, -0.15), 0.3, 0.055, 0.04)
        bar("DefensePointe" + G(k), tk, (k * 0.19, -1.17, 0.46), (k * 0.1, -0.5, 0.9), 0.2, 0.04, 0.012)
        leg("PatteAv" + G(k), c, k * 0.26, -0.4, 0.46, 0.14, 0.17, "A9A294", 0.07)
        leg("PatteAr" + G(k), c, k * 0.26, 0.5, 0.46, 0.14, 0.18, "A9A294", 0.07)
        sph("Joue" + G(k), "7C7C7C", (k * 0.2, -0.88, 0.58), 0.1, (1, 1, 1), seg=8, rings=5)
        sph("Ongle" + G(k), tk, (k * 0.26, -0.55, 0.03), 0.05, (1.4, 0.6, 0.6), seg=6, rings=4)
        sph("OngleAr" + G(k), tk, (k * 0.26, 0.35, 0.03), 0.05, (1.4, 0.6, 0.6), seg=6, rings=4)
    p = (0, -0.96, 0.62)
    for i, (d, ln, r1, r2) in enumerate((((0, -0.5, -0.9), 0.26, 0.13, 0.105), ((0, -0.25, -1), 0.26, 0.105, 0.09), ((0, 0.1, -1), 0.22, 0.09, 0.075), ((0, 0.7, -0.5), 0.18, 0.075, 0.055))):
        bar("Trompe%d" % (i + 1), c, p, d, ln, r1, r2); p = end(p, d, ln)
    eyes2(-0.96, 0.78, 0.2, 0.04, brow=-0.6, ec="F4F0E6")
    bar("Queue", c, (0, 0.72, 0.7), (0, 0.3, -1), 0.4, 0.04, 0.025)
    sph("QueueTouffe", "4A4646", (0, 0.8, 0.3), 0.05, (1, 1, 1.8))
reg(v4_elephant)

# ---------- Girafe : tres long cou, jambes longues, taches, grands yeux ----------
def v4_girafe():
    c, sp = "D29B41", "8A5A24"
    B = (0.9, 0.2, 0.42, 0.22)
    sph("Corps", c, (0, 0, B[0]), 1, (B[1], B[2], B[3]), seg=16, rings=10)
    sph("Croupe", c, (0, 0.28, 0.88), 0.18, (1, 1.2, 1.1))
    bar("Cou", c, (0, -0.3, 1.0), (0, -0.3, 1), 1.0, 0.13, 0.075)
    p = end((0, -0.3, 1.0), (0, -0.3, 1), 1.0)
    sph("Tete", c, (p[0], p[1] - 0.08, p[2] + 0.04), 0.1, (0.85, 1.5, 0.85))
    sph("Museau", "6B4A2A", (0, p[1] - 0.22, p[2] - 0.02), 0.06, (1, 1.2, 0.8))
    bar("Criniere", "5A3A18", (0, -0.2, 1.0), (0, -0.3, 1), 0.95, 0.035, 0.022)
    for k in (-1, 1):
        bar("Ossicone" + G(k), "5A3A18", (k * 0.05, p[1] - 0.02, p[2] + 0.1), (k * 0.15, 0, 1), 0.14, 0.022, 0.016)
        sph("OssiconeBout" + G(k), "3A2410", (k * 0.07, p[1] - 0.02, p[2] + 0.255), 0.03, seg=6, rings=5)
        sph("Oreille" + G(k), c, (k * 0.12, p[1] + 0.02, p[2] + 0.04), 0.04, (1.8, 0.5, 0.8), seg=8, rings=5)
        leg("PatteAv" + G(k), c, k * 0.13, -0.26, 0.82, 0.04, 0.085, "3A2A18", 0.06)
        leg("PatteAr" + G(k), c, k * 0.13, 0.3, 0.82, 0.04, 0.095, "3A2A18", 0.06)
    for side in (-1, 1):
        for y, z, w, h in ((-0.3, 0.97, 0.08, 0.07), (-0.05, 1.0, 0.09, 0.08), (0.18, 0.92, 0.08, 0.1), (0.05, 0.78, 0.1, 0.06)):
            patch("Tache", sp, side, y, z, B, w, h)
    for t in (0.25, 0.55, 0.8):
        sph("TacheCou", sp, (0, -0.3 - t * 0.3, 1.0 + t * 1.0), 0.07, (1.25, 1, 1.4), seg=8, rings=5)
    eyes2(p[1] - 0.12, p[2] + 0.06, 0.075, 0.03, brow=-0.4, ec="FFFFFF")
    bar("Queue", c, (0, 0.46, 0.96), (0, 0.4, -1), 0.5, 0.025, 0.018)
    sph("QueueTouffe", "3A2410", (0, 0.65, 0.4), 0.05, (1, 1.2, 2.2))
reg(v4_girafe)

# ---------- Lion (identite du lion approuve) et Lion ancestral (boss, plus imposant) ----------
def lion_build(boss):
    gold, ocre, mane, light = ("C8902E", "9A6A22", "3E2410", "E3C27A") if boss else ("D9A441", "B98230", "5B3519", "EBCB8A")
    S = 1.18 if boss else 1.0                     # carrure
    B = (0.52, 0.2 * S, 0.5, 0.22 * S)
    sph("Corps", gold, (0, 0.12, B[0]), 1, (B[1], B[2], B[3]), seg=16, rings=10)
    if not boss: sph("Ventre", light, (0, 0.1, 0.4), 0.16, (1.0, 2.8, 0.7))
    sph("Epaule", gold, (0, -0.22, 0.56), 0.22 * S, (1.2, 1.1, 1.15))
    sph("Hanche", gold, (0, 0.5, 0.55), 0.22 * S, (1.1, 1.15, 1.05))
    hc = (0, -0.46, 0.7)
    R = 0.34 if boss else 0.28
    sph("Criniere", mane, (0, hc[1] + 0.04, hc[2]), R, (1.0, 0.85, 1.05), seg=14, rings=10)
    n = 11 if boss else 8
    for i in range(n):
        a = i / n * 2 * math.pi
        sph("Meche", mane, (R * 1.07 * math.sin(a), hc[1] + 0.06 - 0.02 * (math.cos(a) > 0), hc[2] + R * 1.07 * math.cos(a)), 0.12 if boss else 0.1, (1, 1.2, 1), seg=8, rings=6)
    sph("Barbe", mane, (0, hc[1] - 0.02, 0.5), 0.24 if boss else 0.2, (1.1, 1.1, 0.9))
    sph("Poitrail", mane, (0, -0.4, 0.45), 0.19 if boss else 0.17, (1.2, 1, 0.9), seg=10, rings=6)
    sph("Tete", gold, (0, -0.64, 0.68), 0.18 if boss else 0.17, (1.05, 1.0, 1.0))
    sph("Museau", light, (0, -0.76, 0.62), 0.1, (1.15, 1.2, 0.9))
    sph("Nez", "5A3A32", (0, -0.85, 0.66), 0.035, (1.5, 1, 0.9), seg=8, rings=6)
    for k in (-1, 1):
        sph("Oreille" + G(k), gold, (k * 0.16, -0.52, 0.99 if boss else 0.97), 0.07, (1, 0.6, 1), seg=8, rings=6)
        for nm, y, r1, r2, zt in (("Av", -0.24, 0.085, 0.13, 0.46), ("Ar", 0.5, 0.09, 0.13, 0.44)):
            m = 1.2 if boss else 1.0
            cone("Patte" + nm + G(k), gold, (k * 0.16 * (1.1 if boss else 1), y, zt / 2 + 0.02), r1 * m, r2 * m, zt - 0.04, v=10)
            sph("Pied" + nm + G(k), ocre, (k * 0.16 * (1.1 if boss else 1), y - 0.025, 0.04), 0.09 * m, (1.05, 1.4, 0.55), seg=10, rings=6)
    if boss:
        for k in (-1, 1):
            sph("Oeil", "F2A21E", (k * 0.08, -0.79, 0.73), 0.035, (0.9, 0.6, 1.0), seg=8, rings=6)
            bar("Sourcil", "1E1208", (k * 0.04, -0.8, 0.78), (k, 0, 0.7), 0.1, 0.02, 0.016, 6)
        bar("Cicatrice", "7A2A1E", (-0.1, -0.8, 0.77), (0.5, 0, -1), 0.14, 0.012, 0.012, 6)
    else:
        eyes2(-0.78, 0.73, 0.075, 0.03, brow=0.35, pc="2A1A0E", ec="F4EBD0", bc="3A2412")
    p = (0, 0.7, 0.52)
    for d, ln, r1, r2 in (((0, 0.5, -0.3), 0.22, 0.045, 0.04), ((0, 0.25, -1), 0.3, 0.04, 0.035), ((0, -0.3, -1), 0.2, 0.035, 0.03)):
        bar("Queue", ocre, p, d, ln, r1, r2); p = end(p, d, ln)
    sph("QueueTouffe", mane, (p[0], p[1] - 0.02, p[2] - 0.06), 0.1 if boss else 0.085, (1, 1.2, 1.9), seg=10, rings=7)
def v4_lion(): lion_build(False)
def v4_lion_ancestral(): lion_build(True)
reg(v4_lion); reg(v4_lion_ancestral)

# ---------- Autruche : cou nu, plumes noires et blanches, cil et regard vif ----------
def v4_autruche():
    bk, wh, sk, lg = "2B2B2B", "F2EEE4", "E3B8A8", "D9A292"
    sph("Corps", bk, (0, 0.06, 0.58), 1, (0.2, 0.3, 0.2), seg=14, rings=10)
    sph("Croupe", bk, (0, 0.28, 0.6), 0.17, (1.0, 1.1, 1.0))
    sph("Poitrine", bk, (0, -0.16, 0.6), 0.16, (1.0, 1.0, 1.1))
    for x, z in ((-0.1, 0.62), (0, 0.66), (0.1, 0.62)): sph("PlumeQueue", wh, (x, 0.5, z), 0.09, (1, 1.6, 1.3), seg=8, rings=5)
    for k in (-1, 1):
        sph("Aile" + G(k), wh, (k * 0.2, 0.06, 0.62), 0.2, (0.28, 1.1, 0.8), seg=12, rings=8)
        sph("AileBout" + G(k), wh, (k * 0.2, 0.28, 0.52), 0.1, (0.3, 1.3, 1.0), seg=8, rings=5)
        leg("Cuisse" + G(k), bk, k * 0.1, 0.08, 0.5, 0.075, 0.09, None)
        leg("Jambe" + G(k), lg, k * 0.1, 0.06, 0.4, 0.028, 0.05, None)
        sph("Pied" + G(k), lg, (k * 0.1, 0.0, 0.02), 0.05, (1.0, 2.0, 0.4), seg=8, rings=5)
        sph("Orteil" + G(k), lg, (k * 0.1, -0.1, 0.018), 0.03, (1.0, 1.5, 0.5), seg=6, rings=4)
    bar("Cou", sk, (0, -0.2, 0.7), (0, -0.2, 1), 0.45, 0.075, 0.045, 10)
    p = end((0, -0.2, 0.7), (0, -0.2, 1), 0.45)
    sph("Tete", sk, (p[0], p[1] - 0.03, p[2] + 0.03), 0.06, (1.0, 1.25, 0.9), seg=10, rings=6)
    sph("Bec", "C9A48C", (0, p[1] - 0.12, p[2] + 0.015), 0.04, (1.1, 1.7, 0.6), seg=8, rings=5)
    sph("CollerBlanc", wh, (0, -0.2, 0.74), 0.08, (1.2, 1, 0.5), seg=8, rings=5)
    eyes2(p[1] - 0.06, p[2] + 0.05, 0.05, 0.025, brow=0.0, pc="111111", ec="FFFFFF")
reg(v4_autruche)

# ---------- Vautour : ailes ouvertes, tete nue, regard severe ----------
def v4_vautour():
    br, dk, rf, sk, bk = "5B4632", "3C2E22", "EFE8D8", "B9A39C", "3A3A3A"
    sph("Corps", br, (0, 0.06, 0.45), 1, (0.17, 0.26, 0.24), seg=14, rings=10)
    sph("Poitrail", br, (0, -0.14, 0.5), 0.15, (1.0, 1.0, 1.1))
    sph("Ventre", "7A6048", (0, -0.1, 0.35), 0.13, (1.0, 1.2, 0.9))
    sph("Collerette", rf, (0, -0.2, 0.7), 0.15, (1.5, 1.0, 0.6), seg=12, rings=6)
    bar("Cou", sk, (0, -0.2, 0.68), (0, -0.4, 1), 0.2, 0.055, 0.04, 8)
    sph("Tete", sk, (0, -0.31, 0.88), 0.07, (0.9, 1.2, 0.95), seg=10, rings=6)
    sph("BecBase", "C9B24A", (0, -0.4, 0.86), 0.04, (0.9, 1.5, 0.8), seg=8, rings=5)
    cone("BecCrochet", bk, (0, -0.46, 0.83), 0.035, 0.0, 0.1, (math.radians(-110), 0, 0), 8)
    for k in (-1, 1):
        sph("AileEpaule" + G(k), br, (k * 0.3, 0.06, 0.6), 0.2, (1.5, 1.1, 0.3), seg=12, rings=6)
        sph("AileMilieu" + G(k), dk, (k * 0.58, 0.1, 0.58), 0.2, (1.5, 0.95, 0.22), seg=12, rings=6)
        for i, (dx, dy) in enumerate(((0.0, -0.02), (0.1, 0.1), (0.18, 0.22))):
            sph("Penne%d" % (i + 1) + G(k), dk, (k * (0.84 + dx), dy, 0.56), 0.1, (1.6, 0.4, 0.16), seg=8, rings=5)
        leg("Patte" + G(k), "C9B79C", k * 0.08, 0.0, 0.26, 0.03, 0.045, None)
        sph("Serre" + G(k), "C9B79C", (k * 0.08, -0.04, 0.02), 0.05, (1.0, 1.8, 0.4), seg=8, rings=5)
    eyes2(-0.37, 0.91, 0.05, 0.025, brow=1.0, pc="111111", ec="E8C040", bc="6F5A55")
    sph("Queue", dk, (0, 0.38, 0.4), 0.1, (1.2, 2.2, 0.35), seg=10, rings=6)
    sph("QueueBout", br, (0, 0.52, 0.38), 0.08, (1.3, 1.2, 0.3), seg=8, rings=5)
reg(v4_vautour)

# ---------- Leopard : felin bas, rosettes, regard concentre ----------
def v4_leopard():
    c, sp, cr = "D9A84E", "2A1C10", "F1E2BE"
    B = (0.5, 0.17, 0.55, 0.19)
    sph("Corps", c, (0, 0, B[0]), 1, (B[1], B[2], B[3]), seg=16, rings=10)
    sph("Ventre", cr, (0, 0, 0.4), 0.15, (1.0, 2.8, 0.6))
    sph("Epaule", c, (0, -0.3, 0.55), 0.18, (1.2, 1.1, 1.1))
    sph("Hanche", c, (0, 0.32, 0.54), 0.19, (1.1, 1.2, 1.0))
    sph("Cou", c, (0, -0.5, 0.6), 0.14, (1.0, 1.2, 1.1))
    sph("Tete", c, (0, -0.66, 0.63), 0.14, (1.2, 1.05, 0.95))
    sph("Museau", cr, (0, -0.79, 0.59), 0.075, (1.3, 1.1, 0.8))
    sph("Nez", "5A3A32", (0, -0.86, 0.61), 0.025, (1.3, 1, 0.9), seg=6, rings=4)
    for y, z in ((-0.25, 0.62), (0.0, 0.64), (0.24, 0.62)):
        patch("Rosette", sp, 1, y, z, B, 0.07, 0.07); patch("Rosette", sp, -1, y + 0.05, z - 0.02, B, 0.07, 0.07)
    for y, z in ((-0.3, 0.5), (0.0, 0.48), (0.3, 0.5)):
        patch("Tache", sp, 1, y, z, B, 0.06, 0.06); patch("Tache", sp, -1, y + 0.04, z, B, 0.06, 0.06)
    for k in (-1, 1):
        sph("Oreille", c, (k * 0.115, -0.6, 0.75), 0.04, (1, 0.55, 1), seg=8, rings=5)
        leg("PatteAv" + G(k), c, k * 0.12, -0.3, 0.46, 0.05, 0.075, None)
        leg("PatteAr" + G(k), c, k * 0.12, 0.34, 0.46, 0.055, 0.085, None)
        sph("Patin" + G(k), cr, (k * 0.12, -0.33, 0.035), 0.06, (1, 1.4, 0.55), seg=8, rings=5)
        sph("PatinAr" + G(k), cr, (k * 0.12, 0.31, 0.035), 0.065, (1, 1.4, 0.55), seg=8, rings=5)
    eyes2(-0.77, 0.67, 0.075, 0.026, brow=0.7, pc="111111", ec="D8C84A", bc=sp)
    p = (0, 0.5, 0.58)
    for i, (d, ln, r1, r2) in enumerate((((0, 0.7, -0.2), 0.3, 0.05, 0.045), ((0, 0.5, 0.5), 0.3, 0.045, 0.04), ((0, -0.2, 1), 0.22, 0.04, 0.035))):
        bar("Queue%d" % (i + 1), c, p, d, ln, r1, r2); p = end(p, d, ln)
    sph("QueueBout", sp, p, 0.04, seg=6, rings=4)
reg(v4_leopard)

# ---------- Hyene : dos fuyant, grosse tete, sourire carnassier ----------
def v4_hyene():
    c, sp, dk, cr = "B59A66", "3A2C1E", "4E3E2C", "D8C8A0"
    sph("Poitrine", c, (0, -0.28, 0.7), 0.24, (1.0, 1.35, 1.2), seg=14, rings=10)
    sph("Arriere", c, (0, 0.3, 0.52), 0.22, (1.0, 1.4, 1.05), seg=14, rings=10)
    sph("Milieu", c, (0, 0.0, 0.62), 0.2, (1.0, 1.6, 1.0))
    for y, z in ((-0.42, 0.9), (-0.28, 0.92), (-0.12, 0.84), (0.04, 0.78), (0.2, 0.7)):
        sph("Criniere", dk, (0, y, z), 0.07, (0.5, 1.4, 1.2), seg=6, rings=4)
    bar("Cou", c, (0, -0.5, 0.7), (0, -0.7, 0.35), 0.28, 0.15, 0.12, 10)
    sph("Tete", c, (0, -0.8, 0.76), 0.17, (1.1, 1.1, 1.0), seg=12, rings=8)
    sph("Museau", dk, (0, -0.96, 0.7), 0.11, (1.0, 1.3, 0.85))
    sph("Nez", "151515", (0, -1.06, 0.73), 0.035, (1.3, 1, 0.9), seg=6, rings=4)
    sph("Dents", "F2ECD8", (0, -1.0, 0.63), 0.06, (1.6, 1.2, 0.35), seg=8, rings=5)
    for k in (-1, 1):
        sph("Oreille", c, (k * 0.16, -0.76, 0.93), 0.085, (1.0, 0.5, 1.15), seg=8, rings=5)
        sph("OreilleInt", dk, (k * 0.16, -0.79, 0.93), 0.05, (0.9, 0.4, 1.0), seg=6, rings=4)
        leg("PatteAv" + G(k), c, k * 0.14, -0.34, 0.6, 0.06, 0.09, None)
        leg("PatteAr" + G(k), c, k * 0.14, 0.4, 0.46, 0.055, 0.09, None)
        sph("Patin" + G(k), dk, (k * 0.14, -0.37, 0.035), 0.065, (1, 1.4, 0.55), seg=8, rings=5)
        sph("PatinAr" + G(k), dk, (k * 0.14, 0.37, 0.035), 0.065, (1, 1.4, 0.55), seg=8, rings=5)
        sph("TacheCuisse" + G(k), sp, (k * 0.2, 0.38, 0.55), 0.06, (0.4, 1.0, 1.4), seg=6, rings=4)
        sph("TacheEpaule" + G(k), sp, (k * 0.24, -0.3, 0.7), 0.055, (0.4, 1.0, 1.3), seg=6, rings=4)
    eyes2(-0.93, 0.8, 0.1, 0.03, brow=0.5, pc="111111", ec="E0D098", bc=dk)
    bar("Queue", dk, (0, 0.62, 0.55), (0, 0.4, -1), 0.3, 0.05, 0.035)
    sph("QueueTouffe", "2A2018", (0, 0.72, 0.28), 0.06, (1, 1.2, 1.6))
reg(v4_hyene)

# ---------- Guepard : fin, longues pattes, larmes noires, regard calme ----------
def v4_guepard():
    c, sp, cr = "E2B455", "2A1C10", "F4E8C8"
    B = (0.6, 0.14, 0.52, 0.16)
    sph("Corps", c, (0, 0, B[0]), 1, (B[1], B[2], B[3]), seg=16, rings=10)
    sph("Poitrine", c, (0, -0.28, 0.62), 0.16, (1.0, 1.2, 1.2))
    sph("Ventre", cr, (0, 0.05, 0.5), 0.12, (1.0, 3.0, 0.6))
    sph("Hanche", c, (0, 0.34, 0.6), 0.16, (1.0, 1.2, 1.1))
    bar("Cou", c, (0, -0.4, 0.68), (0, -0.5, 0.45), 0.25, 0.1, 0.075, 10)
    sph("Tete", c, (0, -0.68, 0.84), 0.1, (1.0, 1.05, 0.95), seg=12, rings=8)
    sph("Museau", cr, (0, -0.77, 0.8), 0.05, (1.1, 1.0, 0.8))
    sph("Nez", "2A1C10", (0, -0.82, 0.82), 0.02, (1.3, 1, 0.9), seg=6, rings=4)
    for y, z in ((-0.2, 0.7), (0.0, 0.72), (0.22, 0.7)):
        patch("Tache", sp, 1, y, z, B, 0.035, 0.035); patch("Tache", sp, -1, y + 0.04, z, B, 0.035, 0.035)
    for k in (-1, 1):
        sph("Oreille", c, (k * 0.07, -0.64, 0.93), 0.035, (1, 0.5, 1), seg=8, rings=5)
        sph("Larme" + G(k), sp, (k * 0.062, -0.775, 0.8), 0.014, (0.5, 0.6, 4.0), seg=6, rings=4)
        leg("PatteAv" + G(k), c, k * 0.1, -0.32, 0.55, 0.04, 0.06, None)
        leg("PatteAr" + G(k), c, k * 0.1, 0.36, 0.55, 0.042, 0.07, None)
        sph("Patin" + G(k), cr, (k * 0.1, -0.35, 0.03), 0.045, (1, 1.5, 0.55), seg=8, rings=5)
        sph("PatinAr" + G(k), cr, (k * 0.1, 0.33, 0.03), 0.048, (1, 1.5, 0.55), seg=8, rings=5)
    eyes2(-0.76, 0.87, 0.052, 0.02, brow=0.2, pc="111111", ec="E8D890", bc=sp)
    p = (0, 0.5, 0.66)
    for i, (d, ln, r1, r2) in enumerate((((0, 0.8, -0.1), 0.34, 0.04, 0.035), ((0, 0.6, -0.5), 0.34, 0.035, 0.032), ((0, 0.2, -1), 0.26, 0.032, 0.03))):
        bar("Queue%d" % (i + 1), c, p, d, ln, r1, r2); p = end(p, d, ln)
        cyl("QueueAnneau%d" % (i + 1), sp, (p[0], p[1] - 0.04, p[2] + 0.03), r2 * 1.3, 0.025, (math.radians(70), 0, 0), v=8)
    sph("QueueBout", "F4E8C8", p, 0.04, seg=6, rings=4)
reg(v4_guepard)

json.dump(M, open(os.path.join(OUT, "manifest_v4.json"), "w"), indent=1)
print(json.dumps({k: (v["parts"], v["tris"], v["height"]) for k, v in M.items()}))
