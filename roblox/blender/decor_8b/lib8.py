# Lot 8B-decor : helpers communs (s'appuie sur houses_v2/lib_tex2.py). Usage : python3 make_lot_x.py <dossier de sortie, ex. .>
import sys, os, math
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "houses_v2"))
os.environ.setdefault("TEXDIR", os.path.join(HERE, "..", "textures"))
from lib_tex2 import *
import lib_tex2
from mathutils import Vector
OUT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, "out")
os.makedirs(OUT, exist_ok=True)

def tag(o, h, k=None):
    return o

def poly(name, hexc, key, pts, z0, z1):
    """prisme vertical : polygone (x,y) extrude de z0 a z1"""
    me = bpy.data.meshes.new(name); o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o)
    bm = bmesh.new(); a = [bm.verts.new((x, y, z0)) for x, y in pts]; b = [bm.verts.new((x, y, z1)) for x, y in pts]
    bm.faces.new(a[::-1]); bm.faces.new(b)
    for i in range(len(pts)):
        j = (i + 1) % len(pts); bm.faces.new((a[i], a[j], b[j], b[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(me); bm.free()
    bpy.context.view_layer.objects.active = o; o.select_set(True); o.name = f"{name}__{hexc}" + (f"__{key}" if key else ""); me.name = o.name
    bpy.ops.object.shade_smooth(); return T(o, key)

def starpoly(name, hexc, cx, y, cz, R, depth, key=None):
    """etoile 5 branches dans le plan XZ, epaisseur selon Y (face lisible vers -Y)"""
    pts = []
    for i in range(10):
        a = math.pi / 2 + i * math.pi / 5; r = R if i % 2 == 0 else R * 0.45
        pts.append((cx + r * math.cos(a), cz + r * math.sin(a)))
    me = bpy.data.meshes.new(name); o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o)
    bm = bmesh.new(); a = [bm.verts.new((x, y, z)) for x, z in pts]; b = [bm.verts.new((x, y + depth, z)) for x, z in pts]
    bm.faces.new(a); bm.faces.new(b[::-1])
    for i in range(10):
        j = (i + 1) % 10; bm.faces.new((a[j], a[i], b[i], b[j]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(me); bm.free()
    o.name = f"{name}__{hexc}" + (f"__{key}" if key else ""); me.name = o.name; bpy.ops.object.shade_smooth(); return T(o, key)

def lathe(name, hexc, key, prof, seg=32, a0=0.0, a1=2 * math.pi):
    """solide de revolution : prof = [(r,z)...] polygone ferme ; angle a0..a1 (caps si partiel)"""
    me = bpy.data.meshes.new(name); o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o)
    bm = bmesh.new(); full = abs((a1 - a0) - 2 * math.pi) < 1e-6; n = seg if full else seg + 1; rows = []
    for i in range(n):
        a = a0 + (a1 - a0) * i / seg; rows.append([bm.verts.new((r * math.cos(a), r * math.sin(a), z)) for r, z in prof])
    m = len(prof)
    for i in range(seg if not full else seg):
        r0, r1 = rows[i], rows[(i + 1) % n]
        for j in range(m):
            k = (j + 1) % m; bm.faces.new((r0[j], r0[k], r1[k], r1[j]))
    if not full: bm.faces.new(rows[0][::-1]); bm.faces.new(rows[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(me); bm.free()
    o.name = f"{name}__{hexc}" + (f"__{key}" if key else ""); me.name = o.name; bpy.ops.object.shade_smooth(); return T(o, key)

def join(objs, name, hexc, key=None):
    """fusionne des objets en une seule piece"""
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs: o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]; bpy.ops.object.join()
    o = bpy.context.active_object; o.name = f"{name}__{hexc}" + (f"__{key}" if key else ""); o.data.name = o.name
    o.data.materials.clear()
    if key: o.data.materials.append(mat(key))
    return o

def lump(name, hexc, key, loc, r, sc, seed, strength=0.25, sub=2):
    import random
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=sub, radius=r, location=loc); o = bpy.context.active_object
    o.scale = sc; bpy.ops.object.transform_apply(scale=True)
    random.seed(seed)
    for v in o.data.vertices:
        v.co += Vector((random.uniform(-1, 1), random.uniform(-1, 1), random.uniform(-1, 1))) * r * strength * 0.5
    for v in o.data.vertices:
        if v.co.z < loc[2] - 0.001 + 0: pass
    o.name = f"{name}__{hexc}" + (f"__{key}" if key else ""); o.data.name = o.name
    bpy.ops.object.shade_flat(); return T(o, key)

def item(name, fn):
    reset(); lib_tex2._m.clear(); fn()
    finish(os.path.join(OUT, name + ".fbx"))
    objs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    lo = Vector((1e9,) * 3); hi = Vector((-1e9,) * 3)
    for o in objs:
        for c in o.bound_box:
            w = o.matrix_world @ Vector(c); lo = Vector(map(min, lo, w)); hi = Vector(map(max, hi, w))
    print("  ", name, "pieces", len(objs), "dim", tuple(round(x, 1) for x in (hi - lo)), "x[%.1f,%.1f] y[%.1f,%.1f] z[%.1f,%.1f]" % (lo.x, hi.x, lo.y, hi.y, lo.z, hi.z))

def rot_apply(o, rz=0.0):
    o.rotation_euler = (0, 0, rz); bpy.context.view_layer.objects.active = o; bpy.ops.object.select_all(action="DESELECT"); o.select_set(True)
    bpy.ops.object.transform_apply(rotation=True); return o
