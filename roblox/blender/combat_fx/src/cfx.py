# Bibliotheque commune combat_fx : reutilise pets_v2/pets_lib.py (lecture seule). Devant = -Y, pivot au sol, 1 unite = 1 stud apres normalise.
import sys, os, math
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "..", "pets_v2"))
os.environ.setdefault("TEXDIR", os.path.abspath(os.path.join(HERE, "..", "..", "textures")))
from pets_lib import *
import lib_tex2
from mathutils import Vector, Euler
OUTDIR = os.path.abspath(os.path.join(HERE, "..", "fbx"))
os.makedirs(OUTDIR, exist_ok=True)

def lighten(h, f=.5):
    r, g, b = int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16)
    return "%02X%02X%02X" % tuple(int(v + (255 - v) * f) for v in (r, g, b))
def darken(h, f=.55):
    r, g, b = int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16)
    return "%02X%02X%02X" % tuple(int(v * f) for v in (r, g, b))
def V(*a): return Vector(a)

def spike(n, h, k, base, tip, r, r2=.004, v=6):
    """Cone de `base` (rayon r) vers `tip`."""
    b = Vector(base); t = Vector(tip); d = t - b; ht = d.length
    eul = Vector((0, 0, 1)).rotation_difference(d.normalized()).to_euler()
    return CN(n, h, tuple((b + t) / 2), r, r2, ht, k, v=v, rot=tuple(eul))

def base_of(o): return o.name.split("__")[0].split(".")[0]
def join(base):
    """Fusionne tous les objets dont le nom de base est `base` (meme cle de texture attendue)."""
    objs = [o for o in bpy.context.scene.objects if o.type == "MESH" and base_of(o) == base]
    if len(objs) < 2: return objs[0] if objs else None
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs: o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    return bpy.context.active_object
def join_all(*bases):
    for b in bases: join(b)
def rename(old, new):
    for o in bpy.context.scene.objects:
        if o.type == "MESH" and base_of(o) == old:
            p = o.name.split("__"); p[0] = new; o.name = "__".join(p); o.data.name = o.name

def retex():
    for o in bpy.context.scene.objects:
        if o.type != "MESH": continue
        p = o.name.split("__")
        if len(p) > 2:
            k = p[2].split(".")[0]
            if k in lib_tex2.TILE and len(o.data.materials) <= 1: T(o, k)
def nparts(): return len([o for o in bpy.context.scene.objects if o.type == "MESH"])
def fin(name, H, sub=""):
    normalise(H); retex()
    d = os.path.join(OUTDIR, sub); os.makedirs(d, exist_ok=True)
    n = nparts(); finish(os.path.join(d, name + ".fbx")); return n
def ring(n, h, loc, R, r, rot=(0, 0, 0)): return torus(n, h, loc, R, r, rot=rot)

def poly(n, h, k, pts, th, loc=(0, 0, 0), rot=(0, 0, 0), bevel=.012):
    """Plaque polygonale extrudee (pts en XY locaux, epaisseur th), puis placee en loc/rot. Eclats, etoiles, emblemes."""
    me = bpy.data.meshes.new(n); o = bpy.data.objects.new(n, me); bpy.context.collection.objects.link(o)
    bm = bmesh.new(); a = [bm.verts.new((x, y, -th / 2)) for x, y in pts]; b = [bm.verts.new((x, y, th / 2)) for x, y in pts]
    bm.faces.new(a[::-1]); bm.faces.new(b)
    for i in range(len(pts)):
        j = (i + 1) % len(pts); bm.faces.new((a[i], a[j], b[j], b[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(me); bm.free()
    o.rotation_euler = rot; o.location = loc
    o.name = nm(n + "__" + h, k) if False else (f"{n}__{h}" + (f"__{k}" if k else "")); me.name = o.name
    bpy.context.view_layer.objects.active = o; o.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True)
    if bevel:
        m = o.modifiers.new("b", "BEVEL"); m.width = bevel; m.segments = 2; m.limit_method = "ANGLE"
        try: bpy.ops.object.modifier_apply(modifier="b")
        except Exception: pass
    bpy.ops.object.shade_smooth()
    return T(o, k)
def star_pts(n, R, r, rot=math.pi / 2):
    return [((R if i % 2 == 0 else r) * math.cos(rot + i * math.pi / n), (R if i % 2 == 0 else r) * math.sin(rot + i * math.pi / n)) for i in range(2 * n)]

def join_col(base, hexc):
    """Fusionne les pieces `base` de couleur `hexc` (la couleur est portee par le nom)."""
    objs = [o for o in bpy.context.scene.objects if o.type == "MESH" and base_of(o) == base and o.name.split("__")[1].split(".")[0] == hexc]
    if len(objs) < 2: return objs[0] if objs else None
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs: o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]; bpy.ops.object.join()
    return bpy.context.active_object
def star_plate(n, h, c, R, r, rot_out, loc, th=.03, pts=4, bevel=.006):
    """Etoile plate (pts branches) dont la face regarde vers l'exterieur (angle rot_out autour de Z)."""
    return poly(n, h, None, star_pts(pts, R, r), th, loc, (1.5708, 0, rot_out + 1.5708), bevel)
