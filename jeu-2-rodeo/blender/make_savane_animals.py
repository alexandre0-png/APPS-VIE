# Rodeo modeles v3 : 5 animaux provisoires de la savane (autruche, vautour, leopard, hyene, guepard). Memes conventions que make_animals.py.
# Devant = -Y, origine au centre du sol, hauteur normalisee a 1, <= 40 pieces, noms Nom__RRGGBB.
# Usage : python make_savane_animals.py <dossier_sortie> [animal_autruche ...]   (requiert bpy ; depend de scripts/blender_lib.py)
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


# ---------- Autruche : grand oiseau coureur, long cou nu, pattes nues, plumes noires et blanches ----------
def animal_autruche():
    bk, wh, sk, lg = "2B2B2B", "F2EEE4", "E3B8A8", "D9A292"
    sph("Corps", bk, (0, 0.06, 0.58), 1, (0.2, 0.3, 0.2), seg=14, rings=10)
    sph("Croupe", bk, (0, 0.28, 0.6), 0.17, (1.0, 1.1, 1.0))
    sph("Poitrine", bk, (0, -0.16, 0.6), 0.16, (1.0, 1.0, 1.1))
    for i, (x, z) in enumerate(((-0.1, 0.62), (0, 0.66), (0.1, 0.62))):
        sph("PlumeQueue", wh, (x, 0.5, z), 0.09, (1, 1.6, 1.3), seg=8, rings=5)
    for k in (-1, 1):
        sph("Aile" + G(k), wh, (k * 0.2, 0.06, 0.62), 0.2, (0.28, 1.1, 0.8), seg=12, rings=8)
        sph("AileBout" + G(k), wh, (k * 0.2, 0.28, 0.52), 0.1, (0.3, 1.3, 1.0), seg=8, rings=5)
        leg("Cuisse" + G(k), bk, k * 0.1, 0.08, 0.5, 0.075, 0.09, None)
        leg("Jambe" + G(k), lg, k * 0.1, 0.06, 0.4, 0.028, 0.05, None)
        sph("Pied" + G(k), lg, (k * 0.1, 0.0, 0.02), 0.05, (1.0, 2.0, 0.4), seg=8, rings=5)
        sph("Orteil" + G(k), lg, (k * 0.1, -0.1, 0.018), 0.03, (1.0, 1.5, 0.5), seg=6, rings=4)
    bar("Cou", sk, (0, -0.2, 0.7), (0, -0.2, 1), 0.45, 0.075, 0.045, 10)
    p = end((0, -0.2, 0.7), (0, -0.2, 1), 0.45)
    sph("Tete", sk, (p[0], p[1] - 0.03, p[2] + 0.03), 0.055, (1.0, 1.25, 0.9), seg=10, rings=6)
    sph("Bec", "C9A48C", (0, p[1] - 0.12, p[2] + 0.015), 0.04, (1.1, 1.7, 0.6), seg=8, rings=5)
    sph("CollerBlanc", wh, (0, -0.2, 0.74), 0.08, (1.2, 1, 0.5), seg=8, rings=5)
    for k in (-1, 1):
        sph("Oeil", "111111", (k * 0.04, p[1] - 0.05, p[2] + 0.05), 0.016, seg=6, rings=4)
        sph("Cil" + G(k), bk, (k * 0.04, p[1] - 0.045, p[2] + 0.075), 0.02, (1.2, 1, 0.5), seg=6, rings=4)
reg(animal_autruche)

# ---------- Vautour : ailes grandes ouvertes, tete nue, collerette blanche, bec crochu ----------
def animal_vautour():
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
        sph("Oeil", "D8A020", (k * 0.05, -0.36, 0.91), 0.018, seg=6, rings=4)
        sph("Arcade" + G(k), "8C7873", (k * 0.05, -0.35, 0.94), 0.03, (1.3, 1.2, 0.5), seg=6, rings=4)
        sph("AileEpaule" + G(k), br, (k * 0.3, 0.06, 0.6), 0.2, (1.5, 1.1, 0.3), seg=12, rings=6)
        sph("AileMilieu" + G(k), dk, (k * 0.58, 0.1, 0.58), 0.2, (1.5, 0.95, 0.22), seg=12, rings=6)
        for i, (dx, dy) in enumerate(((0.0, -0.02), (0.1, 0.1), (0.18, 0.22))):
            sph("Penne%d" % (i + 1) + G(k), dk, (k * (0.84 + dx), dy, 0.56), 0.1, (1.6, 0.4, 0.16), seg=8, rings=5)
        leg("Patte" + G(k), "C9B79C", k * 0.08, 0.0, 0.26, 0.03, 0.045, None)
        sph("Serre" + G(k), "C9B79C", (k * 0.08, -0.04, 0.02), 0.05, (1.0, 1.8, 0.4), seg=8, rings=5)
    sph("Queue", dk, (0, 0.38, 0.4), 0.1, (1.2, 2.2, 0.35), seg=10, rings=6)
    sph("QueueBout", br, (0, 0.52, 0.38), 0.08, (1.3, 1.2, 0.3), seg=8, rings=5)
reg(animal_vautour)

# ---------- Leopard : felin bas et long, robe fauve a rosettes, longue queue recourbee ----------
def animal_leopard():
    c, sp, cr = "D9A84E", "2A1C10", "F1E2BE"
    B = (0.5, 0.17, 0.55, 0.19)
    sph("Corps", c, (0, 0, B[0]), 1, (B[1], B[2], B[3]), seg=16, rings=10)
    sph("Ventre", cr, (0, 0, 0.4), 0.15, (1.0, 2.8, 0.6))
    sph("Epaule", c, (0, -0.3, 0.55), 0.18, (1.2, 1.1, 1.1))
    sph("Hanche", c, (0, 0.32, 0.54), 0.19, (1.1, 1.2, 1.0))
    sph("Cou", c, (0, -0.5, 0.62), 0.14, (1.0, 1.2, 1.1))
    sph("Tete", c, (0, -0.66, 0.66), 0.14, (1.15, 1.0, 1.0))
    sph("Museau", cr, (0, -0.78, 0.62), 0.07, (1.3, 1.0, 0.8))
    sph("Nez", "5A3A32", (0, -0.85, 0.64), 0.025, (1.3, 1, 0.9), seg=6, rings=4)
    for y, z in ((-0.25, 0.62), (0.0, 0.64), (0.24, 0.62)):
        patch("Rosette", sp, 1, y, z, B, 0.07, 0.07)
        patch("Rosette", sp, -1, y + 0.05, z - 0.02, B, 0.07, 0.07)
    for y, z in ((-0.3, 0.5), (0.0, 0.48), (0.3, 0.5)):
        patch("Tache", sp, 1, y, z, B, 0.06, 0.06)
        patch("Tache", sp, -1, y + 0.04, z, B, 0.06, 0.06)
    for k in (-1, 1):
        sph("Oreille", c, (k * 0.1, -0.6, 0.8), 0.045, (1, 0.55, 1), seg=8, rings=5)
        sph("Oeil", "C8B030", (k * 0.07, -0.76, 0.7), 0.022, (1, 0.7, 1), seg=8, rings=6)
        sph("MarqueOeil" + G(k), sp, (k * 0.09, -0.74, 0.62), 0.02, (0.5, 0.5, 3.0), seg=6, rings=4)
        leg("PatteAv" + G(k), c, k * 0.12, -0.3, 0.46, 0.05, 0.075, None)
        leg("PatteAr" + G(k), c, k * 0.12, 0.34, 0.46, 0.055, 0.085, None)
        sph("Patin" + G(k), cr, (k * 0.12, -0.33, 0.035), 0.06, (1, 1.4, 0.55), seg=8, rings=5)
        sph("PatinAr" + G(k), cr, (k * 0.12, 0.31, 0.035), 0.065, (1, 1.4, 0.55), seg=8, rings=5)
    p = (0, 0.5, 0.58)
    for i, (d, ln, r1, r2) in enumerate((((0, 0.7, -0.2), 0.3, 0.05, 0.045), ((0, 0.5, 0.5), 0.3, 0.045, 0.04), ((0, -0.2, 1), 0.22, 0.04, 0.035))):
        bar("Queue%d" % (i + 1), c, p, d, ln, r1, r2); p = end(p, d, ln)
    sph("QueueBout", sp, p, 0.04, seg=6, rings=4)
reg(animal_leopard)

# ---------- Hyene : dos fuyant, epaules hautes, grosse tete, mufle puissant, oreilles rondes, crinière dorsale ----------
def animal_hyene():
    c, sp, dk, cr = "B59A66", "3A2C1E", "4E3E2C", "D8C8A0"
    sph("Poitrine", c, (0, -0.28, 0.7), 0.24, (1.0, 1.35, 1.2), seg=14, rings=10)
    sph("Arriere", c, (0, 0.3, 0.52), 0.22, (1.0, 1.4, 1.05), seg=14, rings=10)
    sph("Milieu", c, (0, 0.0, 0.62), 0.2, (1.0, 1.6, 1.0))
    for i, (y, z) in enumerate(((-0.42, 0.9), (-0.28, 0.92), (-0.12, 0.84), (0.04, 0.78), (0.2, 0.7))):
        sph("Crinière", dk, (0, y, z), 0.07, (0.5, 1.4, 1.2), seg=6, rings=4)
    bar("Cou", c, (0, -0.5, 0.7), (0, -0.7, 0.35), 0.28, 0.15, 0.12, 10)
    sph("Tete", c, (0, -0.8, 0.76), 0.17, (1.1, 1.1, 1.0), seg=12, rings=8)
    sph("Museau", dk, (0, -0.96, 0.7), 0.11, (1.0, 1.3, 0.85))
    sph("Nez", "151515", (0, -1.06, 0.73), 0.035, (1.3, 1, 0.9), seg=6, rings=4)
    for k in (-1, 1):
        sph("Oreille", c, (k * 0.16, -0.76, 0.92), 0.08, (1.0, 0.5, 1.1), seg=8, rings=5)
        sph("OreilleInt", dk, (k * 0.16, -0.79, 0.92), 0.05, (0.9, 0.4, 1.0), seg=6, rings=4)
        sph("Oeil", "151515", (k * 0.1, -0.92, 0.8), 0.022, seg=8, rings=6)
        leg("PatteAv" + G(k), c, k * 0.14, -0.34, 0.6, 0.06, 0.09, None)
        leg("PatteAr" + G(k), c, k * 0.14, 0.4, 0.46, 0.055, 0.09, None)
        sph("Patin" + G(k), dk, (k * 0.14, -0.37, 0.035), 0.065, (1, 1.4, 0.55), seg=8, rings=5)
        sph("PatinAr" + G(k), dk, (k * 0.14, 0.37, 0.035), 0.065, (1, 1.4, 0.55), seg=8, rings=5)
        sph("TacheCuisse" + G(k), sp, (k * 0.2, 0.38, 0.55), 0.06, (0.4, 1.0, 1.4), seg=6, rings=4)
        sph("TacheEpaule" + G(k), sp, (k * 0.24, -0.3, 0.7), 0.055, (0.4, 1.0, 1.3), seg=6, rings=4)
        sph("TacheFlanc" + G(k), sp, (k * 0.2, 0.05, 0.62), 0.05, (0.4, 1.0, 1.2), seg=6, rings=4)
    bar("Queue", dk, (0, 0.62, 0.55), (0, 0.4, -1), 0.3, 0.05, 0.035)
    sph("QueueTouffe", "2A2018", (0, 0.72, 0.28), 0.06, (1, 1.2, 1.6))
reg(animal_hyene)

# ---------- Guepard : fin, longues pattes, petite tete, lignes noires des larmes, queue longue ----------
def animal_guepard():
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
    for y, z in ((-0.2, 0.7), (0.0, 0.72), (0.22, 0.7), (-0.08, 0.58), (0.18, 0.57)):
        patch("Tache", sp, 1, y, z, B, 0.035, 0.035)
        patch("Tache", sp, -1, y + 0.04, z, B, 0.035, 0.035)
    for k in (-1, 1):
        sph("Oreille", c, (k * 0.07, -0.64, 0.93), 0.035, (1, 0.5, 1), seg=8, rings=5)
        sph("Oeil", "C8A020", (k * 0.05, -0.76, 0.87), 0.018, (1, 0.7, 1), seg=8, rings=6)
        sph("Larme" + G(k), sp, (k * 0.06, -0.77, 0.82), 0.014, (0.5, 0.6, 4.0), seg=6, rings=4)
        leg("PatteAv" + G(k), c, k * 0.1, -0.32, 0.55, 0.04, 0.06, None)
        leg("PatteAr" + G(k), c, k * 0.1, 0.36, 0.55, 0.042, 0.07, None)
        sph("Patin" + G(k), cr, (k * 0.1, -0.35, 0.03), 0.045, (1, 1.5, 0.55), seg=8, rings=5)
        sph("PatinAr" + G(k), cr, (k * 0.1, 0.33, 0.03), 0.048, (1, 1.5, 0.55), seg=8, rings=5)
    p = (0, 0.5, 0.66)
    for i, (d, ln, r1, r2) in enumerate((((0, 0.8, -0.1), 0.34, 0.04, 0.035), ((0, 0.6, -0.5), 0.34, 0.035, 0.032), ((0, 0.2, -1), 0.26, 0.032, 0.03))):
        bar("Queue%d" % (i + 1), c, p, d, ln, r1, r2); p = end(p, d, ln)
        cyl("QueueAnneau%d" % (i + 1), sp, (p[0], p[1] - 0.04, p[2] + 0.03), r2 * 1.3, 0.025, (math.radians(70), 0, 0), v=8)
    sph("QueueBout", "F4E8C8", p, 0.04, seg=6, rings=4)
reg(animal_guepard)

json.dump(M, open(os.path.join(OUT, "manifest_savane.json"), "w"), indent=1)
print(json.dumps({k: (v["parts"], v["tris"], v["height"]) for k, v in M.items()}))
