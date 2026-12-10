# Chipe-Oeufs DA semi-realiste : pilote de 3 pets (mouton, loup, dragon). Devant = -Y, pivot au sol, hauteur normalisee a 1 (dragon 1,25).
# Noms de pieces : Nom__RRGGBB__texture. Yeux = pieces nommees `Yeux`.
import sys, os
from lib_tex2 import *
import lib_tex2
from mathutils import Vector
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

