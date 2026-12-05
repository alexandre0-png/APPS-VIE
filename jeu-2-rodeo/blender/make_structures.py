# Rodeo modeles v1 : bateau (3 etapes), enclos savane (3 niveaux), canon.
# Unites : 1 unite = 1 stud, devant = -Y, origine au centre du sol (z=0), couleurs plates, pieces nommees Nom__RRGGBB.
# Usage : python make_structures.py <dossier_sortie> [modele ...]   (requiert bpy ; depend de scripts/blender_lib.py)
import sys, json, os, math
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "scripts"))
import blender_lib as L
from blender_lib import reset, export
import bpy, bmesh
from mathutils import Vector

OUT = sys.argv[1]; ONLY = sys.argv[2:]; M = {}
os.makedirs(OUT, exist_ok=True)
_cnt = {}
PI = math.pi

def uniq(n):
    _cnt[n] = _cnt.get(n, 0) + 1
    return n if _cnt[n] == 1 else f"{n}{_cnt[n]:02d}"

def box(n, c, loc, size, rot=(0, 0, 0)): return L.box(uniq(n), c, loc, size, rot)
def cyl(n, c, loc, r, h, rot=(0, 0, 0), v=12): return L.cyl(uniq(n), c, loc, r, h, rot, v)
def cone(n, c, loc, r1, r2, h, rot=(0, 0, 0), v=12): return L.cone(uniq(n), c, loc, r1, r2, h, rot, v)
def torus(n, c, loc, R, r, rot=(0, 0, 0)):
    return L.torus(uniq(n), c, loc, R, r, rot)

def sph(n, c, loc, r, sc=(1, 1, 1), seg=14, rings=9):
    # spheres sans bevel (le bevel deformerait les ellipsoides)
    old = os.environ.get("BEVEL"); os.environ["BEVEL"] = "0"
    try: return L.sph(uniq(n), c, loc, r, sc, seg, rings)
    finally:
        if old is None: os.environ.pop("BEVEL", None)
        else: os.environ["BEVEL"] = old

def bar(n, c, base, d, ln, r1, r2, v=10):
    d = Vector(d).normalized(); loc = Vector(base) + d * ln / 2
    return cone(n, c, tuple(loc), r1, r2, ln, tuple(d.to_track_quat("Z", "Y").to_euler()), v)

def ring(n, c, z, rx, ry, r, sz):
    # anneau elliptique plat (bordage, liston)
    bpy.ops.mesh.primitive_torus_add(location=(0, 0, z), major_segments=56, minor_segments=6, major_radius=1, minor_radius=r)
    o = bpy.context.active_object; o.scale = (rx, ry, sz); bpy.ops.object.transform_apply(scale=True)
    return L._fin(o, uniq(n), c, bevel=False)

def hull(n, c, rx, ry, rz, zc):
    # demi-ellipsoide : fond arrondi, dessus plat a z=zc
    bpy.ops.mesh.primitive_uv_sphere_add(location=(0, 0, zc), segments=32, ring_count=16, radius=1)
    o = bpy.context.active_object; o.scale = (rx, ry, rz); bpy.ops.object.transform_apply(scale=True)
    bm = bmesh.new(); bm.from_mesh(o.data)
    geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
    bmesh.ops.bisect_plane(bm, geom=geom, plane_co=(0, 0, zc), plane_no=(0, 0, 1), clear_outer=True)
    edges = [e for e in bm.edges if e.is_boundary]
    bmesh.ops.triangle_fill(bm, edges=edges, use_beauty=True)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(o.data); bm.free()
    return L._fin(o, uniq(n), c, bevel=False)

def reg(fn):
    if ONLY and fn.__name__ not in ONLY: return
    _cnt.clear(); reset(); fn()
    pts = [o.matrix_world @ Vector(cc) for o in bpy.context.scene.objects if o.type == "MESH" for cc in o.bound_box]
    dims = [round(max(p[i] for p in pts) - min(p[i] for p in pts), 1) for i in range(3)]
    zmin = min(p.z for p in pts)
    n, t = export(os.path.join(OUT, fn.__name__ + ".fbx"))
    names = sorted(o.name.split("__")[0] for o in bpy.context.scene.objects)
    M[fn.__name__] = {"parts": n, "tris": t, "size_xyz": dims, "zmin": round(zmin, 2), "names": names}
    print(fn.__name__, n, "pieces", t, "faces", dims, flush=True)

# ---------------- couleurs ----------------
HULL, STRIPE, BULW, DECK, SOCK = "8B5A34", "2F6D9E", "5E3B20", "C79A63", "E2C98F"
SAIL, SAILB, FLAG, WOOD, DWOOD = "F2EBDD", "C0392B", "D9482B", "7A4E2D", "4E3320"

def half_w(rx, ry, y): return rx * math.sqrt(max(0.0, 1 - (y / ry) ** 2))

def slots(pos, deck):
    for i, (x, y) in enumerate(pos, 1):
        box(f"Emplacement_{i:02d}", SOCK, (x, y, deck + 0.2), (11, 11, 0.4))

def base_boat(rx, ry, rz, deck, bowlen):
    hull("Coque", HULL, rx, ry, rz, deck)
    f = math.sqrt(1 - (1.3 / rz) ** 2)
    ring("Liston", STRIPE, deck - 1.3, rx * f, ry * f, 0.05, 6 if rz > 4 else 5)
    sph("Pont", DECK, (0, 0, deck), 1, (rx * 0.985, ry * 0.985, 0.22), seg=40, rings=6)
    ring("Bordage", BULW, deck + 0.25, rx * 0.99, ry * 0.99, 0.03, 14)
    bar("Etrave", DWOOD, (0, -ry + 0.8, deck - 1.4), (0, -1, 0.55), bowlen, 0.95, 0.22)
    p = Vector((0, -ry + 0.8, deck - 1.4)) + Vector((0, -1, 0.55)).normalized() * bowlen
    sph("Figure", "E0A93B", tuple(p + Vector((0, 0, 0.1))), 0.6, (1, 1.1, 1))

def mast(x, y, deck, h, w, sh, flag=True, band=True):
    cyl("Mat", WOOD, (x, y, deck + h / 2), 0.38, h, v=10)
    cyl("Vergue", WOOD, (x, y, deck + h * 0.88), 0.22, w * 2 + 0.8, rot=(0, PI / 2, 0), v=8)
    sph("Voile", SAIL, (x, y - 0.45, deck + h * 0.88 - sh * 0.95), 1, (w, 0.28, sh), seg=16, rings=10)
    if band: sph("VoileBande", SAILB, (x, y - 0.7, deck + h * 0.88 - sh * 0.95), 1, (w * 0.98, 0.2, sh * 0.16), seg=14, rings=6)
    if flag:
        sph("Fanion", FLAG, (x, y + 0.9, deck + h + 0.4), 1, (0.14, 1.1, 0.55), seg=8, rings=5)
        sph("MatPointe", "E0A93B", (x, y, deck + h + 0.2), 0.32)

def cabin(x, y, z0, w, d, h, win=2):
    box("Cabine", "A8723F", (x, y, z0 + h / 2), (w, d, h))
    box("Toit", "6E4A2C", (x, y, z0 + h + 0.3), (w + 1.0, d + 1.0, 0.6))
    box("Porte", DWOOD, (x, y - d / 2 - 0.02, z0 + 1.1), (1.4, 0.2, 2.2))
    for k in range(win):
        xx = (-1 if k == 0 else 1) * w * 0.3
        box("Fenetre", "7FC4E0", (xx, y - d / 2 - 0.02, z0 + h * 0.65), (1.0, 0.2, 0.9))

def lantern(x, y, z0):
    cyl("Mat_lanterne", DWOOD, (x, y, z0 + 1.2), 0.12, 2.4, v=8)
    sph("Lanterne", "F2C14E", (x, y, z0 + 2.6), 0.4)

def barrels(pts, z0):
    for x, y in pts: cyl("Tonneau", "9A6A3A", (x, y, z0 + 0.75), 0.75, 1.5, v=12)

def anchor(x, y, z0, s=1.0):
    torus("AncreAnneau", "6B7078", (x, y, z0 + 1.7 * s), 0.35 * s, 0.09 * s, rot=(PI / 2, 0, 0))
    cyl("AncreTige", "6B7078", (x, y, z0 + 0.9 * s), 0.1 * s, 1.8 * s, v=8)

def boat_stage1():
    rx, ry, rz, dk = 8, 18, 4, 4
    base_boat(rx, ry, rz, dk, 3.2)
    slots([(0, -6.5), (0, 6.5)], dk)
    mast(0, -14.3, dk, 13, 3.8, 4.2)
    cabin(0, 14.6, dk, 6.2, 4.6, 3.4)
    lantern(3.4, 17.0, dk)
    barrels([(-2.3, -16.6), (2.3, -16.6)], dk)
reg(boat_stage1)

def boat_stage2():
    rx, ry, rz, dk = 13.5, 26, 5, 5
    base_boat(rx, ry, rz, dk, 4.2)
    slots([(-6.5, -6.5), (6.5, -6.5), (-6.5, 6.5), (6.5, 6.5)], dk)
    mast(0, -19.5, dk, 17, 5.6, 6.0)
    # pont supplementaire : dunette a la poupe
    box("Dunette", "9C6B3C", (0, 18.5, dk + 1.2), (12, 8, 2.4))
    for i in range(2): box("Marche", "B88650", (0, 13.9 - i * 0.0 + (0.0), dk + 0.4 + i * 0.8), (6, 1.2 - 0.0, 0.8))
    cabin(0, 19.0, dk + 2.4, 8, 5.6, 3.8)
    cyl("Cheminee", "5E5A55", (3.0, 20.8, dk + 2.4 + 5.2), 0.6, 2.8, v=10)
    cyl("CheminBord", "3B3836", (3.0, 20.8, dk + 2.4 + 6.7), 0.75, 0.35, v=10)
    lantern(-5.0, 14.8, dk + 2.4); lantern(5.0, 14.8, dk + 2.4)
    barrels([(-4, -22.3), (4, -22.3), (-8.5, 21.5)], dk)
    anchor(-8.5, -17.5, dk)
    for sx in (-1, 1):
        sph("Sabord", "2B2B2B", (sx * (rx * 0.97 * math.sqrt(1 - (2.6 / rz) ** 2) * 0.99), -3, dk - 2.6), 0.55, (0.3, 1, 1), seg=10, rings=6)
reg(boat_stage2)

def boat_stage3():
    rx, ry, rz, dk = 17, 36, 6, 6
    base_boat(rx, ry, rz, dk, 5.2)
    slots([(-6.5, -12.5), (6.5, -12.5), (-6.5, 0), (6.5, 0), (-6.5, 12.5), (6.5, 12.5)], dk)
    mast(0, -27.5, dk, 21, 6.4, 5.6)
    sph("VoileHaute", SAIL, (0, -28.0, dk + 21 * 0.88 + 3.5), 1, (3.4, 0.25, 2.6), seg=14, rings=8)
    mast(0, 22.0, dk, 16, 5.0, 4.6, band=False)
    box("Dunette", "9C6B3C", (0, 28.5, dk + 1.3), (12.6, 7.4, 2.6))
    cabin(0, 29.0, dk + 2.6, 9, 5.4, 3.8, win=3)
    cyl("Cheminee", "5E5A55", (4.0, 30.5, dk + 2.6 + 4.1 + 0.8), 0.7, 2.6, v=10)
    lantern(-5.0, 24.8, dk + 2.6); lantern(5.0, 24.8, dk + 2.6)
    barrels([(-4.2, -22.5), (4.2, -22.5)], dk)
    anchor(-11.0, -23.0, dk, 1.2)
reg(boat_stage3)

# ---------------- enclos savane ----------------
DIRT, POST, RAIL, THATCH, WATER, STONE, GRASS = "C69C66", "8A5A2E", "A06A38", "D6B25E", "4FA8C9", "8D8579", "C9B04A"

def fence(pr, ph, rr, hs):
    zg = 0.4
    P = [(-5, -5), (5, -5), (-5, 5), (5, 5), (-1.3, -5), (1.3, -5), (-5, 0), (5, 0), (0, 5)]
    for x, y in P: cyl("Poteau", POST, (x, y, zg + ph / 2), pr, ph, v=10)
    for z in hs:
        cyl("LisseDos", RAIL, (0, 5, zg + z), rr, 10, rot=(0, PI / 2, 0), v=8)
        cyl("LisseG", RAIL, (-5, 0, zg + z), rr, 10, rot=(PI / 2, 0, 0), v=8)
        cyl("LisseD", RAIL, (5, 0, zg + z), rr, 10, rot=(PI / 2, 0, 0), v=8)
        cyl("LisseAvG", RAIL, (-3.15, -5, zg + z), rr, 3.7, rot=(0, PI / 2, 0), v=8)
        cyl("LisseAvD", RAIL, (3.15, -5, zg + z), rr, 3.7, rot=(0, PI / 2, 0), v=8)

def ground(c=DIRT): box("Sol", c, (0, 0, 0.2), (10.4, 10.4, 0.4))
def pond(x, y, R=1.6):
    cyl("Eau", WATER, (x, y, 0.46), R, 0.12, v=20)
    torus("BordEau", STONE, (x, y, 0.5), R + 0.05, 0.22)
def tuft(x, y, h=0.9):
    cone("Herbe", GRASS, (x, y, 0.4 + h / 2), 0.35, 0.03, h, v=8)
def hut(x, y, h=2.4, r=2.4, knob=False):
    for dx in (-1.5, 1.5):
        for dy in (-1.5, 1.5): cyl("PoteauAbri", POST, (x + dx, y + dy, 0.4 + h / 2), 0.14, h, v=8)
    cone("ToitAbri", THATCH, (x, y, 0.4 + h + 0.7), r, 0.08, 1.4, v=12)
    if knob: sph("ToitPointe", "B88F3E", (x, y, 0.4 + h + 1.4), 0.25)

def enclos_lvl1():
    ground(); fence(0.22, 2.0, 0.12, (1.2, 1.9))
    hut(-2.7, 2.7); pond(2.7, 2.6)
    for x, y in ((-3.5, -2.8), (3.8, -3.2), (0.8, 0.8)): tuft(x, y)
reg(enclos_lvl1)

def enclos_lvl2():
    ground(); fence(0.3, 2.5, 0.17, (1.0, 2.0))
    hut(-2.7, 2.7, h=2.6, r=2.6, knob=True)
    # acacia
    cyl("AcaciaTronc", "6B4A2E", (3.2, 3.0, 0.4 + 1.5), 0.28, 3.0, rot=(0.1, 0.0, 0), v=8)
    sph("AcaciaCime", "6F8F3A", (3.2, 3.0, 0.4 + 3.4), 2.1, (1, 1, 0.3), seg=14, rings=8)
    sph("AcaciaCime2", "7FA044", (2.2, 2.5, 0.4 + 3.0), 1.3, (1, 1, 0.3), seg=12, rings=7)
    sph("Rocher", "8D8579", (3.7, -2.5, 0.4 + 0.45), 0.9, (1.2, 1, 0.8)); sph("Rocher", "7D766B", (2.6, -3.3, 0.4 + 0.3), 0.6, (1.2, 1, 0.8))
    pond(-3.0, -2.5, 1.5)
    for x, y in ((0.5, 0.8), (-0.8, -0.3), (1.6, -1.5)): tuft(x, y)
reg(enclos_lvl2)

def enclos_lvl3():
    ground("D4B26E"); fence(0.3, 2.6, 0.17, (1.0, 2.0))
    hut(-2.7, 2.7, h=2.7, r=2.7, knob=True)
    torus("ToitFrange", "B88F3E", (-2.7, 2.7, 0.4 + 2.7 + 0.08), 2.62, 0.14)
    # grande acacia
    cyl("AcaciaTronc", "6B4A2E", (3.3, 3.2, 0.4 + 1.8), 0.34, 3.6, rot=(0.1, 0, 0), v=8)
    bar("AcaciaBranche", "6B4A2E", (3.3, 3.2, 0.4 + 3.2), (-0.6, -0.2, 0.7), 1.8, 0.2, 0.12, v=8)
    sph("AcaciaCime", "6F8F3A", (3.3, 3.2, 0.4 + 4.3), 2.4, (1, 1, 0.3), seg=14, rings=8)
    sph("AcaciaCime2", "86A94A", (1.9, 2.3, 0.4 + 3.7), 1.4, (1, 1, 0.3), seg=12, rings=7)
    sph("Rocher", "8D8579", (3.8, -2.6, 0.4 + 0.5), 1.0, (1.2, 1, 0.8))
    cone("Termitiere", "B5683A", (-3.5, -3.3, 0.4 + 0.8), 0.9, 0.25, 1.6, v=9)
    pond(-0.2, 0.6 - 0.2, 1.5)
    cyl("PanneauPoteau", POST, (1.8, -5.6, 1.2), 0.1, 2.0, v=8)
    box("Panneau", "E0A93B", (1.8, -5.65, 2.2), (1.4, 0.15, 0.7))
    for x, y in ((0.2, -2.8), (-2.0, -0.8), (2.6, -1.2)): tuft(x, y, 1.0)
reg(enclos_lvl3)

# ---------------- canon ----------------
def cannon_base():
    IRON, GOLD = "3B3F46", "B58B3A"
    a = math.radians(16); d = Vector((0, -math.cos(a), math.sin(a))); piv = Vector((0, -0.4, 3.4))
    cyl("Plateforme", "7D7463", (0, 0.4, 0.2), 4.6, 0.4, v=28)
    base = piv - d * 3.2
    bar("Tube", IRON, tuple(base), tuple(d), 7.0, 1.2, 0.85, v=20)
    sph("Culasse", IRON, tuple(base - d * 0.1), 1.2, seg=16, rings=10)
    sph("Cascabel", IRON, tuple(base - d * 1.5), 0.45)
    end = base + d * 7.0
    torus("Bouche", GOLD, tuple(end - d * 0.2), 0.9, 0.2, rot=tuple(d.to_track_quat("Z", "Y").to_euler()))
    torus("Frette", GOLD, tuple(base + d * 2.2), 1.08, 0.16, rot=tuple(d.to_track_quat("Z", "Y").to_euler()))
    cyl("Tourillon", GOLD, tuple(piv), 0.35, 3.8, rot=(0, PI / 2, 0), v=10)
    for sx in (-1, 1):
        box("Flasque", WOOD, (sx * 1.5, 0.7, 2.7), (0.7, 5.8, 2.0))
        sph("RoueTourillon", GOLD, (sx * 1.5, -0.4, 3.4), 0.5, (0.6, 1, 1), seg=10, rings=6)
        cyl("RoueDisque", "6B4226", (sx * 2.3, -0.8, 2.0), 1.5, 0.4, rot=(0, PI / 2, 0), v=16)
        torus("RoueJante", "5E6168", (sx * 2.3, -0.8, 2.0), 1.55, 0.2, rot=(0, PI / 2, 0))
        cyl("RoueMoyeu", GOLD, (sx * 2.45, -0.8, 2.0), 0.4, 0.6, rot=(0, PI / 2, 0), v=10)
    cyl("Essieu", DWOOD, (0, -0.8, 2.0), 0.22, 4.6, rot=(0, PI / 2, 0), v=8)
    box("Traverse", "6B4226", (0, 3.2, 1.5), (3.0, 0.8, 1.0))
    box("Crosse", WOOD, (0, 4.3, 0.85), (1.0, 2.6, 0.7))
    for i, (x, y) in enumerate(((-3.0, -3.0), (-3.9, -2.2), (-2.6, -2.2))): sph("Boulet", "2B2E33", (x, y, 0.4 + 0.55), 0.55)
    sph("Meche", "F2C14E", tuple(base - d * 1.9 + Vector((0, 0, 0.5))), 0.16, seg=6, rings=4)
reg(cannon_base)

json.dump(M, open(os.path.join(OUT, "manifest.json"), "w"), indent=1)
