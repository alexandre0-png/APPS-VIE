# Chipe-Oeufs DA : arbres v3 (troncs epais et tordus, branches visibles, feuillage en nombreux amas). Pivot au pied, hauteur cible exacte.
import sys, os, math, random
from lib_tex2 import *
import lib_tex2
from mathutils import Vector
OUT = sys.argv[1]; os.makedirs(OUT, exist_ok=True)
def new(): reset(); lib_tex2._m.clear()
def limb(p0, p1, d0, d1, col, name="Branche", n=9):
    a = Vector(p0); b = Vector(p1); ax = (b - a).normalized()
    u = ax.cross(Vector((0, 0, 1)) if abs(ax.z) < 0.95 else Vector((1, 0, 0))).normalized(); w = ax.cross(u)
    me = bpy.data.meshes.new(name); o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o)
    bm = bmesh.new(); ra = []; rb = []
    for k in range(n):
        t = k * 6.2832 / n; d = u * math.cos(t) + w * math.sin(t); ra.append(bm.verts.new(a + d * d0 / 2)); rb.append(bm.verts.new(b + d * d1 / 2))
    for k in range(n): bm.faces.new((ra[k], ra[(k + 1) % n], rb[(k + 1) % n], rb[k]))
    bm.faces.new(ra[::-1]); bm.faces.new(rb)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(me); bm.free()
    o.name = f"{name}__{col}__ecorce"; me.name = o.name; bpy.context.view_layer.objects.active = o; o.select_set(True); bpy.ops.object.shade_smooth()
    return T(o, "ecorce")
def trunk(h, d, col, sway, rnd, forks):
    pts = [Vector((0, 0, 0))]
    for k in range(1, 5):
        t = k / 4; pts.append(Vector((math.sin(t * 2.2 + sway) * d * 0.55 * t, math.cos(t * 1.7 + sway) * d * 0.4 * t, h * t)))
    for k in range(4):
        limb(pts[k], pts[k + 1], d * (1.0 - 0.18 * k), d * (1.0 - 0.18 * (k + 1)), col, "Tronc")
    CN("Racines", col, (0, 0, 0.45), d * 1.05, d * 0.55, 0.9, "ecorce", v=12)
    for k in range(5):
        a = k * 1.26 + 0.3; S("Racines", col, (math.cos(a) * d * 1.0, math.sin(a) * d * 1.0, 0.3), d * 0.3, (1.7, 0.5, 0.5), "ecorce", 8, 6).rotation_euler = (0, 0, a)
    return pts
def clump(i, x, y, z, r, light, mid, dark, zmax, seed):
    t = max(0, min(1, z / zmax)); c = light if t > 0.72 else (mid if t > 0.42 else dark)
    lump("Feuillage" if t > 0.55 else "Feuillage2", c, "feuille", (x, y, z), r, (1, 1, 0.82), seed + i, 0.55)
def broadleaf(name, H, th, td, col, cols, spread, nbr, sat, seed, top=1.0):
    new(); random.seed(seed)
    pts = trunk(th, td, col, seed * 0.7, random, nbr)
    tip = pts[-1]; light, mid, dark = cols; i = 0; ends = []
    for b in range(nbr):
        a = b * (6.283 / nbr) + random.uniform(-.3, .3); zb = th * random.uniform(.62, .85); base = pts[3] if zb > th * .75 else pts[2]
        L = spread * random.uniform(.75, 1.0); end = Vector((base.x + math.cos(a) * L, base.y + math.sin(a) * L, zb + random.uniform(1.2, 2.2) + th * .12))
        limb(base, end, td * .42, td * .16, col); ends.append(end)
    ends.append(Vector((tip.x, tip.y, tip.z + 1.2)))
    for e in ends:
        R = spread * random.uniform(.42, .55)
        clump(i, e.x, e.y, e.z + R * .45, R, light, mid, dark, H, seed); i += 1
        for s in range(2):
            a = random.uniform(0, 6.283); clump(i, e.x + math.cos(a) * R * .9, e.y + math.sin(a) * R * .9, e.z + R * random.uniform(-.1, .5), R * random.uniform(.5, .7), light, mid, dark, H, seed); i += 1
    for k in range(sat):
        a = random.uniform(0, 6.283); rr = random.uniform(.2, .7) * spread; z = th * random.uniform(.85, 1.15) + random.uniform(0, 2.5)
        clump(i, tip.x + math.cos(a) * rr, tip.y + math.sin(a) * rr, z, spread * random.uniform(.28, .4), light, mid, dark, H, seed); i += 1
    from mathutils import Vector as V
    objs = [o for o in bpy.context.scene.objects if o.type == "MESH"]; zt = max((o.matrix_world @ V(c)).z for o in objs for c in o.bound_box); f = H / zt
    for o in objs: o.location = o.location * f; o.scale = (o.scale.x * f,) * 3
    bpy.ops.object.select_all(action="SELECT"); bpy.ops.object.transform_apply(location=True, scale=True)
    finish(os.path.join(OUT, name + ".fbx"))
GR = ("C4F07A", "7ED04E", "4AA640")
broadleaf("tree_oak_a", 10, 5.6, 1.5, "6E4C2E", GR, 3.6, 4, 7, 1)
broadleaf("tree_oak_b", 10, 5.0, 1.7, "5A3C28", ("B8EC70", "6EC04A", "40963C"), 3.8, 5, 8, 7)
broadleaf("tree_birch", 10, 6.0, 0.9, "E8E4D8", ("D4F48A", "9EDC64", "6CBE4E"), 2.6, 4, 5, 3)
broadleaf("tree_sakura", 10, 5.2, 1.4, "4A3228", ("FFC8DC", "FF9CC0", "E0709C"), 3.7, 4, 7, 5)
broadleaf("tree_round", 8, 3.4, 1.4, "6E4C2E", GR, 2.9, 3, 6, 9)
# sapin : tronc + 5 etages de branches tombantes (cones evases a bord ecaille)
new(); random.seed(4)
C("Tronc", "5A3C28", (0, 0, 2.0), 0.7, 4.0, "ecorce", v=12); CN("Racines", "5A3C28", (0, 0, 0.55), 1.3, 0.7, 1.1, "ecorce", v=12)
tiers = [(2.6, 3.7, 2.8), (4.4, 3.2, 2.6), (6.2, 2.6, 2.4), (7.8, 2.0, 2.2), (9.2, 1.4, 2.0)]
for k, (z, r, h) in enumerate(tiers):
    c = ("2F6A3A", "3E7A44", "4E9552")[k % 3]
    CN("Feuillage" if k % 2 == 0 else "Feuillage2", c, (0, 0, z + h / 2), r, 0.25, h, "feuille", v=16)
    for j in range(8):
        a = j * .785 + k * .4; S("Feuillage2", "5CAE5A", (math.cos(a) * r * .86, math.sin(a) * r * .86, z + .25), r * .34, (1.2, 1.2, .5), "feuille", 8, 6)
S("Feuillage", "6EC060", (0, 0, 11.0), .55, (1, 1, 1.5), "feuille")
objs = [o for o in bpy.context.scene.objects if o.type == "MESH"]; zt = max((o.matrix_world @ Vector(c)).z for o in objs for c in o.bound_box); f = 11 / zt
for o in objs: o.location = o.location * f; o.scale = (o.scale.x * f,) * 3
bpy.ops.object.select_all(action="SELECT"); bpy.ops.object.transform_apply(location=True, scale=True); finish(os.path.join(OUT, "tree_pine.fbx"))
