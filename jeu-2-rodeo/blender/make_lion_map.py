# Rodeo modeles v2 : animal_lion (Epique) et map.island1_diamond (losange de sable, 5 noeuds).
# Lion : hauteur normalisee a 1, devant -Y, origine au sol. Carte : 1 unite = 1 stud, ~60x60, origine centre au sol.
# Usage : python make_lion_map.py <dossier_sortie> [animal_lion|map_island1_diamond]   (requiert bpy ; depend de scripts/blender_lib.py)
import sys, json, os, math, random
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "scripts"))
from blender_lib import *
import bpy
from mathutils import Vector
OUT = sys.argv[1]; ONLY = sys.argv[2:]; M = {}
os.makedirs(OUT, exist_ok=True)

_sph = sph
def sph(name, hexc, loc, r, sc=(1, 1, 1), seg=12, rings=8):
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

def normalize():
    objs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    pts = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
    zmin = min(p.z for p in pts); h = max(p.z for p in pts) - zmin; f = 1.0 / h
    for o in objs:
        o.location = (o.location.x * f, o.location.y * f, (o.location.z - zmin) * f); o.scale = (o.scale.x * f,) * 3
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs: o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.transform_apply(location=True, scale=True)
    pts = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
    return max(p.z for p in pts) - min(p.z for p in pts)

def reg(norm):
    def deco(fn):
        if ONLY and fn.__name__ not in ONLY: return fn
        reset(); fn(); h = normalize() if norm else 0
        n, t = export(os.path.join(OUT, fn.__name__ + ".fbx"))
        objs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
        pts = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
        M[fn.__name__] = {"parts": n, "tris": t, "height": round(h, 2),
            "min": [round(min(p[i] for p in pts), 2) for i in range(3)], "max": [round(max(p[i] for p in pts), 2) for i in range(3)]}
        return fn
    return deco

def bar(name, c, base, d, ln, r1, r2, v=8):
    d = Vector(d).normalized(); loc = Vector(base) + d * ln / 2
    cone(name, c, tuple(loc), r1, r2, ln, tuple(d.to_track_quat("Z", "Y").to_euler()), v)
def end(base, d, ln): return tuple(Vector(base) + Vector(d).normalized() * ln)
def G(k): return "G" if k > 0 else "D"

# ---------- Lion : crinière brun foncé, corps or, queue touffue ----------
@reg(True)
def animal_lion():
    gold, ocre, mane, light = "D9A441", "B98230", "5B3519", "EBCB8A"
    B = (0.52, 0.2, 0.5, 0.22)
    sph("Corps", gold, (0, 0.12, B[0]), 1, (B[1], B[2], B[3]), seg=16, rings=10)
    sph("Ventre", light, (0, 0.1, 0.4), 0.16, (1.0, 2.8, 0.7))
    sph("Epaule", gold, (0, -0.22, 0.56), 0.22, (1.15, 1.1, 1.1))
    sph("Hanche", gold, (0, 0.5, 0.55), 0.22, (1.1, 1.15, 1.05))
    # crinière : noyau + couronne de touffes + barbe
    hc = (0, -0.46, 0.7)
    sph("Criniere", mane, (0, hc[1] + 0.04, hc[2]), 0.28, (1.0, 0.85, 1.05), seg=14, rings=10)
    for i in range(10):
        a = i / 10 * 2 * math.pi
        sph("Meche", mane, (0.3 * math.sin(a), hc[1] + 0.06 - 0.02 * (math.cos(a) > 0), hc[2] + 0.3 * math.cos(a)), 0.1, (1, 1.2, 1), seg=8, rings=6)
    sph("Barbe", mane, (0, hc[1] - 0.02, 0.5), 0.2, (1.1, 1.1, 0.9))
    sph("Poitrail", mane, (0, -0.4, 0.45), 0.17, (1.2, 1, 0.9), seg=10, rings=6)
    sph("Tete", gold, (0, -0.64, 0.68), 0.17, (1.05, 1.0, 1.0))
    sph("Museau", light, (0, -0.76, 0.62), 0.1, (1.15, 1.2, 0.9))
    sph("Nez", "5A3A32", (0, -0.85, 0.66), 0.035, (1.5, 1, 0.9), seg=8, rings=6)
    sph("Menton", light, (0, -0.76, 0.55), 0.05, (1.2, 1.3, 0.8), seg=8, rings=5)
    for k in (-1, 1):
        sph("Oreille" + G(k), gold, (k * 0.16, -0.52, 0.97), 0.07, (1, 0.6, 1), seg=8, rings=6)
        sph("Oeil" + G(k), "2A1A0E", (k * 0.08, -0.79, 0.73), 0.03, (0.9, 0.8, 1.1), seg=8, rings=6)
        sph("Joue" + G(k), light, (k * 0.1, -0.74, 0.62), 0.05, (1, 1.2, 0.9), seg=8, rings=5)
        # pattes puissantes
        for nm, y, r1, r2, zt in (("Av", -0.24, 0.085, 0.13, 0.46), ("Ar", 0.5, 0.09, 0.13, 0.44)):
            cone("Patte" + nm + G(k), gold, (k * 0.16, y, zt / 2 + 0.02), r1, r2, zt - 0.04, v=10)
            sph("Pied" + nm + G(k), ocre, (k * 0.16, y - 0.025, 0.04), 0.09, (1.05, 1.4, 0.55), seg=10, rings=6)
    # queue : arc + touffe sombre
    p = (0, 0.7, 0.52)
    for d, ln, r1, r2 in (((0, 0.5, -0.3), 0.22, 0.045, 0.04), ((0, 0.25, -1), 0.3, 0.04, 0.035), ((0, -0.3, -1), 0.2, 0.035, 0.03)):
        bar("Queue", ocre, p, d, ln, r1, r2); p = end(p, d, ln)
    sph("QueueTouffe", mane, (p[0], p[1] - 0.02, p[2] - 0.06), 0.085, (1, 1.2, 1.9), seg=10, rings=7)

# ---------- Carte île 1 : losange de sable, 5 noeuds ----------
def outline(n=48, half=30.0, p=1.15):
    pts = []
    for i in range(n):
        t = 2 * math.pi * i / n; c, s = math.cos(t), math.sin(t)
        r = half / ((abs(c) ** p + abs(s) ** p) ** (1 / p))
        r *= 1 + 0.035 * math.sin(3 * t + 1) + 0.03 * math.sin(5 * t + 2) + 0.025 * math.sin(9 * t) + 0.02 * math.sin(13 * t + 4)
        pts.append((r * c, r * s))
    cx = (min(p[0] for p in pts) + max(p[0] for p in pts)) / 2; cy = (min(p[1] for p in pts) + max(p[1] for p in pts)) / 2
    return [(x - cx, y - cy) for x, y in pts]

def mesh_obj(name, hexc, verts, faces):
    me = bpy.data.meshes.new(name); me.from_pydata(verts, [], faces); me.update()
    o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o)
    bpy.context.view_layer.objects.active = o; o.select_set(True)
    return nobevel(lambda: _fin2(o, name, hexc))
def _fin2(o, name, hexc):
    import blender_lib; return blender_lib._fin(o, name, hexc, bevel=False)

def slab(name, hexc, pts, z0, z1):
    n = len(pts); v = [(x, y, z0) for x, y in pts] + [(x, y, z1) for x, y in pts] + [(0, 0, z0), (0, 0, z1)]
    f = []
    for i in range(n):
        j = (i + 1) % n
        f += [(i, j, n + j, n + i), (2 * n, j, i), (2 * n + 1, n + i, n + j)]
    return mesh_obj(name, hexc, v, f)

def strip(name, hexc, outer, inner, z0, z1):
    n = len(outer); v = []
    for arr in (outer, inner):
        for z in (z0, z1): v += [(x, y, z) for x, y in arr]
    f = []
    for i in range(n - 1):
        j = i + 1
        ob, ot, ib, it = 0, n, 2 * n, 3 * n
        f += [(ot + i, ot + j, it + j, it + i), (ob + i, ob + j, ot + j, ot + i), (it + i, it + j, ib + j, ib + i), (ib + i, ib + j, ob + j, ob + i)]
    f += [(0, n, 3 * n, 2 * n), (n - 1, 3 * n - 1, 4 * n - 1, 2 * n - 1)]
    return mesh_obj(name, hexc, v, f)

NODES = [(0, -20), (11, -9), (-8, 1), (7, 11), (-1, 21)]
def path_pts():
    out = []
    for a, b in zip(NODES, NODES[1:]):
        dx, dy = b[0] - a[0], b[1] - a[1]; L = math.hypot(dx, dy); nx, ny = -dy / L, dx / L
        sgn = 1 if (a[1] < -5) else -1
        for k in range(4):
            t = k / 4; off = 2.2 * math.sin(math.pi * t) * sgn
            out.append((a[0] + dx * t + nx * off, a[1] + dy * t + ny * off))
    out.append(NODES[-1]); return out

def dist_path(x, y, P):
    best = 1e9
    for a, b in zip(P, P[1:]):
        dx, dy = b[0] - a[0], b[1] - a[1]; t = max(0, min(1, ((x - a[0]) * dx + (y - a[1]) * dy) / (dx * dx + dy * dy)))
        best = min(best, math.hypot(x - a[0] - t * dx, y - a[1] - t * dy))
    return best

@reg(False)
def map_island1_diamond():
    sand, sand2, grass, grass2, yel, yel2, dk, rock = "EAD58F", "CFAF66", "6FA83A", "5A9230", "F4C62A", "C9971A", "4A2F14", "8E8A80"
    O = outline(48, 30.0)
    slab("Sable", sand, O, 0, 1.0)
    # bords d'herbe : 4 arcs (un par bord du losange), irréguliers
    n = len(O)
    def shrink(k, f): return (O[k % n][0] * f, O[k % n][1] * f)
    for q in range(4):
        idx = range(q * 12 - 3, q * 12 + 10)
        outr = [shrink(k, 1.0) for k in idx]; inn = [shrink(k, 0.9 - 0.025 * math.sin(k * 1.7)) for k in idx]
        strip("Herbe", grass, outr, inn, 0.98, 1.3)
    P = path_pts()
    # chemin sinueux (segments plats arrondis par les joints)
    for a, b in zip(P, P[1:]):
        dx, dy = b[0] - a[0], b[1] - a[1]; L = math.hypot(dx, dy)
        sph("Chemin", sand2, (0, 0, 0), 1.1, (1, 1, 0.09), seg=12, rings=6)
        o = bpy.context.active_object; bpy.ops.object.select_all(action="DESELECT"); o.select_set(True)
        o.scale = (1.0, L / 2.2 + 0.55, 1); o.rotation_euler = (0, 0, math.atan2(dy, dx) - math.pi / 2)
        o.location = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2, 1.0)
        bpy.ops.object.transform_apply(location=True, scale=True, rotation=True)
    # noeuds + numeros
    for i, (x, y) in enumerate(NODES):
        cyl("Socle", yel2, (x, y, 1.25), 3.6, 0.5, v=24)
        cyl("NoeudDessus", yel, (x, y, 1.6), 3.0, 0.25, v=24)
        bpy.ops.object.text_add(location=(0, 0, 0)); t = bpy.context.active_object
        t.data.body = str(i + 1); t.data.size = 3.0; t.data.extrude = 0.12; t.data.align_x = "CENTER"; t.data.align_y = "CENTER"
        bpy.ops.object.convert(target="MESH"); t = bpy.context.active_object
        t.location = (x, y, 1.73); _fin2(t, "Numero%d" % (i + 1), dk)
    # rochers et herbes a l'ecart du chemin
    rnd = random.Random(11)
    def free(x, y, m): return abs(x) + abs(y) < 24 and dist_path(x, y, P) > m and all(math.hypot(x - a, y - b) > 6 for a, b in NODES)
    got = 0; tries = 0
    while got < 6 and tries < 400:
        tries += 1; x, y = rnd.uniform(-24, 24), rnd.uniform(-24, 24)
        if not free(x, y, 6.5) or abs(x) + abs(y) < 8: continue
        s = rnd.uniform(1.3, 2.3)
        sph("Rocher", rock if got % 2 else "A29E92", (x, y, 1.0 + s * 0.3), s, (1.2, 1.0, 0.7), seg=8, rings=5)
        sph("RocherPetit", "75726A", (x + s * 1.1, y + s * 0.4, 1.0 + s * 0.15), s * 0.45, (1.1, 1, 0.7), seg=7, rings=5)
        got += 1
    got = 0; tries = 0
    while got < 7 and tries < 500:
        tries += 1; x, y = rnd.uniform(-25, 25), rnd.uniform(-25, 25)
        if not free(x, y, 4.0): continue
        sph("Herbe_touffe", grass2, (x, y, 1.3), 0.9, (1, 1, 0.9), seg=8, rings=5)
        got += 1

json.dump(M, open(os.path.join(OUT, "manifest_lion_map.json"), "w"), indent=1)
print(json.dumps({k: (v["parts"], v["tris"], v["height"], v["min"], v["max"]) for k, v in M.items()}))
