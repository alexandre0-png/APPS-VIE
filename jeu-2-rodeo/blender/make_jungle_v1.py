# Rodeo modeles Jungle v1 : 6 especes a ajouter (hippopotame, jaguar, perroquet, sanglier, toucan, anaconda).
# Meme convention que make_savane_v4.py : devant = -Y, origine au sol, hauteur normalisee a 1, <= 40 pieces, noms Nom__RRGGBB.
# Usage : python make_jungle_v1.py <dossier_sortie> [v1_hippopotame ...]   (requiert bpy ; depend de scripts/blender_lib.py)
# Option : --preview <dossier> rend un apercu PNG par modele pour verification visuelle.
import sys, json, os, math
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "scripts"))
from blender_lib import *
import bpy
from mathutils import Vector

ARGS = sys.argv[1:]
PREVIEW = None
if "--preview" in ARGS:
    i = ARGS.index("--preview"); PREVIEW = ARGS[i + 1]; del ARGS[i:i + 2]
OUT = ARGS[0]; ONLY = ARGS[1:]; M = {}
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

def bar(name, c, base, d, ln, r1, r2, v=8):
    d = Vector(d).normalized(); loc = Vector(base) + d * ln / 2
    cone(name, c, tuple(loc), r1, r2, ln, tuple(d.to_track_quat("Z", "Y").to_euler()), v)
def end(base, d, ln): return tuple(Vector(base) + Vector(d).normalized() * ln)
def leg(name, c, x, y, ztop, r1, r2, hoof=None, hh=0.05):
    z0 = hh if hoof else 0
    cone(name, c, (x, y, z0 + (ztop - z0) / 2), r1, r2, ztop - z0, v=9)
    if hoof: cyl(name + "Sabot", hoof, (x, y, hh / 2), r1 * 1.08, hh, v=9)
def G(k): return "G" if k > 0 else "D"
def spot(name, c, side, y, z, cz, sx, sy, sz, w, h, t=0.03):
    # tache plate posee sur la surface d'un ellipsoide (cz, sx, sy, sz)
    q = 1 - (y / sy) ** 2 - ((z - cz) / sz) ** 2
    if q <= 0.02: return
    sph(name, c, (side * sx * math.sqrt(q) * 0.97, y, z), 1, (t, w, h), seg=8, rings=5)

def reg(fn):
    if ONLY and fn.__name__ not in ONLY: return
    reset(); fn(); h = normalize(); n, t = export(os.path.join(OUT, fn.__name__ + ".fbx"))
    if PREVIEW: render(os.path.join(PREVIEW, fn.__name__ + ".png"))
    M[fn.__name__] = {"parts": n, "tris": t, "height": round(h, 2)}

def render(path):
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE" if "BLENDER_EEVEE" in [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items] else scene.render.engine
    scene.render.resolution_x = 640; scene.render.resolution_y = 640
    scene.render.filepath = path
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    scene.collection.objects.link(cam)
    cam.location = (2.6, -2.6, 0.9); cam.rotation_euler = (math.radians(78), 0, math.radians(45))
    scene.camera = cam
    light = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN")); scene.collection.objects.link(light)
    light.rotation_euler = (math.radians(50), 0, math.radians(30)); light.data.energy = 3
    bpy.ops.render.render(write_still=True)

# ---------- Hippopotame : corps en barrique, museau plat, petites oreilles ----------
def v1_hippopotame():
    c, d, cr = "787887", "5C5C6A", "C98A8A"
    sph("Corps", c, (0, 0, 0.55), 1, (0.42, 0.62, 0.36), seg=16, rings=10)
    sph("Tete", c, (0, -0.55, 0.6), 1, (0.3, 0.3, 0.27), seg=14, rings=8)
    sph("Museau", c, (0, -0.86, 0.5), 1, (0.16, 0.18, 0.13), seg=12, rings=7)
    sph("Gueule", cr, (0, -0.87, 0.42), 1, (0.12, 0.14, 0.04), seg=10, rings=5)
    for k in (-1, 1):
        sph("Oreille", d, (k * 0.12, -0.45, 0.85), 0.05, (1, 0.6, 0.6), seg=8, rings=5)
        sph("Oeil", "111111", (k * 0.14, -0.78, 0.7), 0.028, (1, 0.8, 0.9), seg=6, rings=4)
        leg("PatteAv" + G(k), d, k * 0.2, -0.3, 0.3, 0.1, 0.11, None)
        leg("PatteAr" + G(k), d, k * 0.2, 0.35, 0.3, 0.1, 0.11, None)
    sph("Queue", d, (0, 0.72, 0.6), 0.05, (1, 0.6, 2.2), seg=6, rings=4)
reg(v1_hippopotame)

# ---------- Jaguar : corps felin plus puissant, rosettes a point central ----------
def v1_jaguar():
    c, sp, cr = "C8963C", "2A1C10", "F1E2BE"
    B = (0.5, 0.17, 0.55, 0.19)
    sph("Corps", c, (0, 0, B[0]), 1, (B[1], B[2], B[3]), seg=16, rings=10)
    sph("Epaule", c, (0, -0.3, 0.55), 0.19, (1.2, 1.1, 1.1))
    sph("Hanche", c, (0, 0.32, 0.54), 0.2, (1.1, 1.2, 1.0))
    sph("Tete", c, (0, -0.66, 0.63), 0.16, (1.2, 1.1, 1.0))
    sph("Museau", cr, (0, -0.8, 0.6), 0.08, (1.3, 1.1, 0.8))
    for y, z in ((-0.25, 0.62), (0.05, 0.64), (0.3, 0.6)):
        spot("Rosette", sp, 1, y, z, B[0], B[1], B[2], B[3], 0.07, 0.07)
        spot("Rosette", sp, -1, y + 0.05, z - 0.02, B[0], B[1], B[2], B[3], 0.07, 0.07)
    for k in (-1, 1):
        sph("Oreille", c, (k * 0.11, -0.7, 0.8), 0.04, (1, 0.55, 1), seg=8, rings=5)
        leg("PatteAv" + G(k), c, k * 0.12, -0.3, 0.46, 0.05, 0.075, None)
        leg("PatteAr" + G(k), c, k * 0.12, 0.34, 0.46, 0.055, 0.085, None)
    p = (0, 0.5, 0.58)
    bar("Queue", c, p, (0, 0.6, 0.2), 0.7, 0.045, 0.03); 
reg(v1_jaguar)

# ---------- Perroquet : oiseau, corps dresse, grand bec courbe, queue longue ----------
def v1_perroquet():
    g, b, r, y = "3CAA50", "2B6CC4", "D73A2E", "F2C230"
    sph("Corps", g, (0, 0, 0.5), 1, (0.2, 0.22, 0.3), seg=14, rings=9)
    sph("Tete", r, (0, -0.02, 0.84), 1, (0.16, 0.16, 0.16), seg=12, rings=8)
    sph("Bec", y, (0, -0.14, 0.78), 1, (0.08, 0.1, 0.1), seg=10, rings=6)
    sph("BecSup", y, (0, -0.2, 0.82), 1, (0.05, 0.06, 0.05), seg=8, rings=5)
    for k in (-1, 1):
        sph("Aile" + G(k), b, (k * 0.2, 0.08, 0.5), 1, (0.05, 0.16, 0.26), seg=10, rings=6)
        sph("Oeil", "111111", (k * 0.11, -0.12, 0.86), 0.03, (1, 0.8, 1), seg=6, rings=4)
        leg("Patte" + G(k), y, k * 0.07, -0.02, 0.22, 0.012, 0.014, None)
    bar("Queue", b, (0, 0.18, 0.22), (0, 0.4, -0.9), 0.46, 0.06, 0.04)
reg(v1_perroquet)

# ---------- Sanglier : corps trapu, soies dorsales sombres, defenses ----------
def v1_sanglier():
    c, d, w = "5A4637", "3A2D22", "F4F0E6"
    sph("Corps", c, (0, 0, 0.42), 1, (0.3, 0.5, 0.3), seg=16, rings=10)
    sph("Tete", c, (0, -0.52, 0.38), 1, (0.22, 0.24, 0.24), seg=14, rings=8)
    cyl("Museau", d, (0, -0.8, 0.36), 0.12, 0.2, (math.radians(90), 0, 0), v=12)
    for k in (-1, 1):
        cone("Defense" + G(k), w, (k * 0.08, -0.84, 0.2), 0.03, 0.01, 0.22, (math.radians(-60), 0, 0), v=8)
        sph("Oreille", d, (k * 0.1, -0.5, 0.62), 0.05, (1, 0.5, 1.2), seg=8, rings=5)
        sph("Oeil", "111111", (k * 0.12, -0.7, 0.5), 0.025, (1, 0.8, 1), seg=6, rings=4)
        leg("PatteAv" + G(k), d, k * 0.18, -0.28, 0.25, 0.07, 0.085, None)
        leg("PatteAr" + G(k), d, k * 0.18, 0.3, 0.25, 0.07, 0.085, None)
    bar("Crinière", d, (0, -0.3, 0.7), (0, 0.5, 0.2), 0.5, 0.07, 0.02)
    cone("Queue", d, (0, 0.5, 0.5), 0.02, 0.01, 0.2, (math.radians(-40), 0, 0), v=6)
reg(v1_sanglier)

# ---------- Toucan : petit oiseau noir, gros bec orange ----------
def v1_toucan():
    n, o, wh, bk = "1E1E22", "F59A23", "F4F0E6", "111111"
    sph("Corps", n, (0, 0, 0.42), 1, (0.2, 0.24, 0.26), seg=14, rings=9)
    sph("Poitrine", wh, (0, -0.1, 0.38), 1, (0.14, 0.2, 0.12), seg=10, rings=6)
    sph("Tete", n, (0, -0.1, 0.7), 1, (0.16, 0.16, 0.15), seg=12, rings=8)
    sph("BecHaut", o, (0, -0.28, 0.74), 1, (0.08, 0.2, 0.07), seg=10, rings=6)
    sph("BecBas", o, (0, -0.28, 0.67), 1, (0.07, 0.18, 0.05), seg=10, rings=6)
    sph("BecPointe", bk, (0, -0.44, 0.71), 0.04, (1, 1, 0.8), seg=6, rings=4)
    for k in (-1, 1):
        sph("Oeil", "111111", (k * 0.1, -0.2, 0.74), 0.028, (1, 0.8, 1), seg=6, rings=4)
        sph("Aile" + G(k), n, (k * 0.2, 0.05, 0.45), 1, (0.05, 0.14, 0.2), seg=10, rings=6)
        leg("Patte" + G(k), bk, k * 0.06, -0.02, 0.2, 0.012, 0.014, None)
    bar("Queue", n, (0, 0.2, 0.3), (0, 0.5, -0.6), 0.3, 0.07, 0.045)
reg(v1_toucan)

# ---------- Anaconda : serpent long et lisse, tache sombres, tete large ----------
def v1_anaconda():
    c, sp, t = "4E7A3A", "2B4A22", "C7B77A"
    pts = [(0.0, -0.9, 0.12), (0.0, -0.5, 0.14), (0.0, 0.0, 0.14), (0.0, 0.5, 0.12), (0.0, 0.95, 0.07)]
    prev = None
    for i in range(len(pts) - 1):
        a, b = pts[i], pts[i + 1]
        bar("Corps%d" % i, c, a, (b[0] - a[0], b[1] - a[1], b[2] - a[2]), 0.5, a[2], b[2])
    for i, (y, z) in enumerate(((-0.6, 0.08), (-0.2, 0.09), (0.2, 0.09), (0.6, 0.07))):
        for k in (-1, 1):
            sph("Tache%d" % i, sp, (k * 0.1, y, z), 1, (0.05, 0.08, 0.06), seg=8, rings=5)
    sph("Tete", c, (0, -1.0, 0.14), 1, (0.18, 0.2, 0.14), seg=14, rings=8)
    sph("Museau", c, (0, -1.13, 0.12), 1, (0.12, 0.14, 0.1), seg=10, rings=6)
    for k in (-1, 1):
        sph("Oeil", t, (k * 0.13, -1.0, 0.2), 0.03, (1, 1, 1), seg=6, rings=4)
        sph("OeilPupille", "111111", (k * 0.135, -1.02, 0.2), 0.012, (0.5, 1, 1), seg=6, rings=4)
reg(v1_anaconda)

json.dump(M, open(os.path.join(OUT, "manifest_jungle_v1.json"), "w"), indent=1)
print(json.dumps(M))
