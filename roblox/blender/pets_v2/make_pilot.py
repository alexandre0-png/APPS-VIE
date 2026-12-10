# Chipe-Oeufs DA semi-realiste : pilote de 3 pets (mouton, loup, dragon). Devant = -Y, pivot au sol, hauteur normalisee a 1 (dragon 1,25).
# Noms de pieces : Nom__RRGGBB__texture. Yeux = pieces nommees `Yeux`.
import sys, os
from lib_tex2 import *
import lib_tex2
from mathutils import Vector
OUT = sys.argv[1]; os.makedirs(OUT, exist_ok=True)
def new(): reset(); lib_tex2._m.clear()
def ell(n, h, k, c, r, rot=(0, 0, 0), seg=18, rings=12):
    o = S(n, h, c, 1.0, r, k, seg, rings)
    if any(rot):
        from mathutils import Euler
        from mathutils import Matrix
        c0 = Vector(c); o.data.transform(Matrix.Translation(c0) @ Euler(rot).to_matrix().to_4x4() @ Matrix.Translation(-c0)); o.data.update(); T(o, k)
    return o
def seg(p0, p1, d0, d1, h, k, name="Membre", n=10):
    a = Vector(p0); b = Vector(p1); ax = (b - a).normalized()
    u = ax.cross(Vector((0, 0, 1)) if abs(ax.z) < 0.95 else Vector((1, 0, 0))).normalized(); w = ax.cross(u)
    me = bpy.data.meshes.new(name); o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o)
    bm = bmesh.new(); ra = []; rb = []
    for i in range(n):
        t = i * 6.2832 / n; d = u * math.cos(t) + w * math.sin(t); ra.append(bm.verts.new(a + d * d0 / 2)); rb.append(bm.verts.new(b + d * d1 / 2))
    for i in range(n): bm.faces.new((ra[i], ra[(i + 1) % n], rb[(i + 1) % n], rb[i]))
    bm.faces.new(ra[::-1]); bm.faces.new(rb); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(me); bm.free()
    o.name = f"{name}__{h}" + (f"__{k}" if k else ""); me.name = o.name; bpy.context.view_layer.objects.active = o; o.select_set(True); bpy.ops.object.shade_smooth()
    return T(o, k)
def leg(x, y, top, h, k, knee=(0.0, 0.0), foot="Sabot", fh="3A2A1C", w=0.11, foot_len=0.12):
    k0 = (x + knee[0], y + knee[1], top[2] * 0.55)
    seg((x, y, top[2]), k0, w * 1.5, w * 1.0, h, k, "Patte"); seg(k0, (x, y - 0.02, 0.06), w * 0.9, w * 0.7, h, k, "Patte")
    ell(foot, fh, None, (x, y - 0.03, 0.04), (w * 0.85, foot_len, 0.05))
def normalise(H):
    objs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    pts = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
    zmin = min(p.z for p in pts); f = H / (max(p.z for p in pts) - zmin)
    cx = (min(p.x for p in pts) + max(p.x for p in pts)) / 2; cy = (min(p.y for p in pts) + max(p.y for p in pts)) / 2
    for o in objs: o.location = ((o.location.x - cx) * f, (o.location.y - cy) * f, (o.location.z - zmin) * f); o.scale = (o.scale.x * f,) * 3
    bpy.ops.object.select_all(action="SELECT"); bpy.ops.object.transform_apply(location=True, scale=True)

# ---------- MOUTON
new(); W = "FAFAFA"; D = "4A4650"
ell("Corps", W, "laine", (0, 0.05, 0.62), (0.40, 0.58, 0.36))
for i, (x, y, z, r) in enumerate([(-.3, -.25, .74, .2), (.3, -.25, .74, .2), (-.36, .05, .7, .22), (.36, .05, .7, .22), (-.3, .36, .66, .2), (.3, .36, .66, .2), (0, -.3, .9, .22), (0, .08, .94, .25), (0, .42, .84, .2), (-.2, .62, .6, .17), (.2, .62, .6, .17), (0, -.5, .78, .18)]):
    lump("Laine", W, "laine", (x, y, z), r, (1, 1, .95), 10 + i, .35, sub=2)
ell("Tete", D, "fourrure", (0, -.66, .66), (.15, .22, .17), rot=(.25, 0, 0))
ell("Museau", D, "fourrure", (0, -.84, .6), (.09, .14, .09), rot=(.35, 0, 0)); ell("Nez", "1A1A1E", None, (0, -.97, .58), (.04, .03, .03))
lump("Laine", W, "laine", (0, -.6, .84), .13, (1.3, 1, .7), 30, .3, sub=2)
for sx in (-1, 1):
    ell("Yeux", "1A1A1E", None, (sx * .08, -.84, .7), (.03, .03, .035)); ell("Oreilles", D, "fourrure", (sx * .2, -.62, .66), (.12, .05, .05), rot=(0, 0, sx * .5))
    leg(sx * .17, -.36, (0, 0, .52), .5, "fourrure", w=.14); leg(sx * .17, .42, (0, 0, .52), .5, "fourrure", w=.14)
lump("Queue", W, "laine", (0, .68, .62), .1, (1, 1, 1), 40, .3, sub=1)
normalise(1.0); finish(os.path.join(OUT, "pet_mouton_v2.fbx"))

# ---------- LOUP
new(); G = "8A8C94"; L = "C8CAD0"; DK = "4A4C54"
ell("Corps", G, "fourrure", (0, .1, .58), (.26, .5, .26), rot=(-.06, 0, 0)); ell("Poitrail", L, "fourrure", (0, -.28, .5), (.24, .2, .26)); ell("Ventre", L, "fourrure", (0, .12, .42), (.2, .4, .12))
ell("Epaules", G, "fourrure", (0, -.2, .64), (.3, .26, .27))
seg((0, -.42, .66), (0, -.62, .78), .26, .2, G, "fourrure", "Cou")
ell("Tete", G, "fourrure", (0, -.72, .8), (.17, .2, .16), rot=(.15, 0, 0)); ell("Museau", L, "fourrure", (0, -.9, .74), (.09, .17, .08), rot=(.12, 0, 0))
ell("Nez", "1A1A1E", None, (0, -1.06, .74), (.045, .035, .035)); ell("Machoire", L, "fourrure", (0, -.88, .68), (.075, .13, .035))
for sx in (-1, 1):
    ell("Yeux", "E0A020", None, (sx * .09, -.87, .85), (.035, .02, .03), rot=(0, 0, sx * .4))
    CN("Oreilles", DK, (sx * .1, -.66, .98), .075, .01, .2, "fourrure", v=6, rot=(sx * .2, 0, sx * -.25))
    for y, front in ((-.36, 1), (.5, 0)):
        top = .5 if front else .54
        k0 = (sx * .16, y + (0.05 if front else -.1), .3); seg((sx * .16, y, top), k0, .2, .13, DK, "fourrure", "Patte")
        seg(k0, (sx * .16, y - (.03 if front else -.08), .05), .12, .09, DK, "fourrure", "Patte"); ell("Patte", G, "fourrure", (sx * .16, y - .07, .035), (.075, .12, .045))
for i, (y, z, r) in enumerate([(.62, .66, .12), (.78, .62, .11), (.93, .55, .1), (1.06, .46, .08)]): ell("Queue", G if i < 3 else L, "fourrure", (0, y, z), (r, .14, r))
for i, (x, y, z) in enumerate([(-.12, -.5, .84), (.12, -.5, .84), (0, -.58, .9)]): ell("Crinière", L, "fourrure", (x, y, z), (.09, .1, .09))
normalise(1.0); finish(os.path.join(OUT, "pet_loup_v2.fbx"))

# ---------- DRAGON
new(); GN = "3E9E5A"; GL = "C8E08A"; DKG = "2A6A3A"; HO = "E8D8A0"
ell("Corps", GN, "ecailles", (0, 0, .6), (.3, .5, .28), rot=(-.12, 0, 0)); ell("Ventre", GL, "ecailles", (0, -.04, .46), (.22, .42, .16), rot=(-.12, 0, 0))
pts = [(0, -.4, .74), (0, -.52, .92), (0, -.58, 1.1), (0, -.7, 1.24)]
for i in range(3): seg(pts[i], pts[i + 1], .22 - i * .03, .19 - i * .03, GN, "ecailles", "Cou")
ell("Tete", GN, "ecailles", (0, -.8, 1.26), (.14, .22, .12), rot=(.2, 0, 0)); ell("Museau", GN, "ecailles", (0, -.97, 1.2), (.09, .12, .07), rot=(.25, 0, 0)); ell("Machoire", GL, "ecailles", (0, -.96, 1.15), (.075, .12, .03))
for sx in (-1, 1):
    ell("Yeux", "FFC020", None, (sx * .09, -.9, 1.32), (.035, .03, .035))
    CN("Cornes", HO, (sx * .08, -.72, 1.42), .045, .005, .26, None, v=6, rot=(-.5, sx * .2, 0))
    # pattes puissantes + griffes
    for y in (-.2, .3):
        k0 = (sx * .22, y - .04, .32); seg((sx * .2, y, .52), k0, .26, .16, DKG, "ecailles", "Patte"); seg(k0, (sx * .22, y - .08, .05), .15, .11, DKG, "ecailles", "Patte")
        ell("Pied", DKG, "ecailles", (sx * .22, y - .1, .04), (.09, .14, .045))
        for c in (0,): CN("Griffe", HO, (sx * .22 + c * .04, y - .24, .035), .02, .003, .08, None, v=5, rot=(math.pi / 2, 0, 0))
    # ailes : os + membrane
    base = Vector((sx * .2, .0, .86)); tip = Vector((sx * 1.0, .12, 1.34)); mid = Vector((sx * .62, -.02, 1.22))
    seg(base, mid, .06, .045, DKG, "ecailles", "AileOs"); seg(mid, tip, .045, .02, DKG, "ecailles", "AileOs")
    me = bpy.data.meshes.new("Aile"); o = bpy.data.objects.new("Aile", me); bpy.context.collection.objects.link(o)
    bm = bmesh.new(); vs = [bm.verts.new(v) for v in (base, mid, tip, Vector((sx * .8, .42, .96)), Vector((sx * .48, .38, .9)), Vector((sx * .2, .3, .8)))]
    bm.faces.new(vs if sx > 0 else vs[::-1]); bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bmesh.ops.solidify(bm, geom=bm.faces[:] + bm.edges[:] + bm.verts[:], thickness=.012); bm.to_mesh(me); bm.free()
    o.name = "Aile__B8D890__ecailles"; me.name = o.name; bpy.context.view_layer.objects.active = o; o.select_set(True); bpy.ops.object.shade_smooth(); T(o, "ecailles")
tp = [(0, .46, .56), (0, .74, .48), (0, 1.0, .4), (0, 1.22, .36), (0, 1.4, .4)]
for i in range(4): seg(tp[i], tp[i + 1], .2 - i * .045, .16 - i * .045, GN, "ecailles", "Queue")
for i, (y, z) in enumerate([(-.1, .9), (.2, .86), (.5, .72)]): CN("Pics", HO, (0, y, z + .06), .05, .005, .14, None, v=5)
normalise(1.25); finish(os.path.join(OUT, "pet_dragon_v2.fbx"))
