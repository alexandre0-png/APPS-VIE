import sys, os, math, random
sys.path.insert(0, "/home/user/APPS-VIE/scripts")
from blender_lib import *
import bpy, bmesh
TEX = os.environ.get("TEXDIR", "")
TILE = {"crepi": 8, "pierre": 6, "tuile": 5, "bois": 4, "tissu": 3, "herbe": 6, "metal": 4, "rocher": 8, "ecorce": 4, "terre": 8, "coquille": 4, "feuille": 5, "fourrure": 3, "laine": 3, "ecailles": 3}
_m = {}
def mat(k):
    if k not in _m:
        m = bpy.data.materials.new(k); m.use_nodes = True; n = m.node_tree.nodes; i = n.new("ShaderNodeTexImage")
        i.image = bpy.data.images.load(os.path.join(TEX, k + ".png")); m.node_tree.links.new(i.outputs[0], n["Principled BSDF"].inputs["Base Color"]); _m[k] = m
    return _m[k]
def T(o, k):
    if not k: return o
    bm = bmesh.new(); bm.from_mesh(o.data); L = bm.loops.layers.uv.verify(); mw = o.matrix_world; s = TILE[k]
    for f in bm.faces:
        n = mw.to_3x3() @ f.normal; a = [abs(n.x), abs(n.y), abs(n.z)]; ax = a.index(max(a))
        for l in f.loops:
            p = mw @ l.vert.co; u, v = ((p.y, p.z), (p.x, p.z), (p.x, p.y))[ax]; l[L].uv = (u / s, v / s)
    bm.to_mesh(o.data); bm.free(); o.data.materials.clear(); o.data.materials.append(mat(k)); return o
def nm(h, k): return h + ("__" + k if k else "")
def B(n, h, loc, size, k=None, rot=(0, 0, 0)): return T(box(n, nm(h, k), loc, size, rot=rot), k)
def C(n, h, loc, r, ht, k=None, v=12, rot=(0, 0, 0)): return T(cyl(n, nm(h, k), loc, r, ht, rot=rot, v=v), k)
def S(n, h, loc, r, sc=(1, 1, 1), k=None, seg=12, rings=8): return T(sph(n, nm(h, k), loc, r, sc, seg, rings), k)
def CN(n, h, loc, r1, r2, ht, k=None, v=12, rot=(0, 0, 0)): return T(cone(n, nm(h, k), loc, r1, r2, ht, rot=rot, v=v), k)
def prism(name, hexc, key, pts, x0, x1):
    me = bpy.data.meshes.new(name); o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o)
    bm = bmesh.new(); a = [bm.verts.new((x0, y, z)) for y, z in pts]; b = [bm.verts.new((x1, y, z)) for y, z in pts]
    bm.faces.new(a[::-1]); bm.faces.new(b)
    for i in range(len(pts)):
        j = (i + 1) % len(pts); bm.faces.new((a[i], a[j], b[j], b[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(me); bm.free()
    bpy.context.view_layer.objects.active = o; o.select_set(True); o.name = f"{name}__{hexc}__{key}"; me.name = o.name
    bpy.ops.object.shade_smooth(); return T(o, key)
def finish(path):
    from mathutils import Vector
    objs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    lo = min((o.matrix_world @ Vector(c)).z for o in objs for c in o.bound_box)
    if abs(lo) > 1e-4:
        for o in objs: o.location.z -= lo
        bpy.ops.object.select_all(action="SELECT"); bpy.ops.object.transform_apply(location=True)
    print(os.path.basename(path), *export(path))
def lump(n, h, k, loc, r, sc, seed, strength=0.4, sub=2, flat=False):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=sub, radius=r, location=loc); o = bpy.context.active_object
    o.scale = sc; bpy.ops.object.transform_apply(scale=True)
    t = bpy.data.textures.new("n%d" % seed, "CLOUDS"); t.noise_scale = r * 0.8; t.noise_depth = 2
    d = o.modifiers.new("d", "DISPLACE"); d.texture = t; d.strength = strength * r; d.mid_level = 0.5; d.texture_coords = "OBJECT"
    bpy.context.view_layer.objects.active = o; bpy.ops.object.modifier_apply(modifier="d")
    o.name = f"{n}__{h}" + (f"__{k}" if k else ""); o.data.name = o.name
    (bpy.ops.object.shade_flat() if flat else bpy.ops.object.shade_smooth()); return T(o, k)
