# Chipe-Oeufs DA semi-realiste : decor (rochers, clotures, plantes, chemins, pont, puits, fontaine, mobilier).
# Usage : python3 make_decor.py <sortie> <dossier textures>. 1 unite = 1 stud, pivot au sol, face -Y Blender (= -Z Roblox).
import sys, os, math, random
sys.path.insert(0, "/home/user/APPS-VIE/scripts")
from blender_lib import *
import bpy, bmesh
OUT, TEX = sys.argv[1], sys.argv[2]; os.makedirs(OUT, exist_ok=True)
TILE = {"crepi": 8, "pierre": 6, "tuile": 5, "bois": 4, "tissu": 3, "herbe": 6, "metal": 4, "rocher": 8, "ecorce": 4, "terre": 8}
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

def lump(n, h, k, loc, r, sc, seed, strength=0.25, sub=3, flat=False):
    """rocher / buisson irregulier : icosphere deformee par bruit"""
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=sub, radius=r, location=loc); o = bpy.context.active_object
    o.scale = sc; bpy.ops.object.transform_apply(scale=True)
    t = bpy.data.textures.new("n%d" % seed, "CLOUDS"); t.noise_scale = r * 0.9; t.noise_depth = 2
    d = o.modifiers.new("d", "DISPLACE"); d.texture = t; d.strength = strength * r; d.mid_level = 0.5; d.texture_coords = "OBJECT"; d.texture_coords_object = None
    random.seed(seed); o.rotation_euler = (random.random(), random.random(), random.random())
    bpy.context.view_layer.objects.active = o; bpy.ops.object.modifier_apply(modifier="d"); o.rotation_euler = (0, 0, 0)
    o.name = nm(n + "__" + h, k) if False else f"{n}__{h}" + (f"__{k}" if k else ""); o.data.name = o.name
    (bpy.ops.object.shade_flat() if flat else bpy.ops.object.shade_smooth()); return T(o, k)

def ground(o, zmin=0.0):
    pass

def item(name, fn):
    reset(); _m.clear(); fn()
    # pose au sol : plus bas point z = 0
    objs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    from mathutils import Vector
    lo = min((o.matrix_world @ Vector(c)).z for o in objs for c in o.bound_box)
    if abs(lo) > 1e-4:
        for o in objs: o.location.z -= lo
        bpy.ops.object.select_all(action="SELECT"); bpy.ops.object.transform_apply(location=True)
    n, t = export(os.path.join(OUT, name + ".fbx")); print(name, n, t)

def rocks_a():
    lump("Rocher", "8A8A92", "rocher", (0, 0, 1.3), 2.0, (1.3, 1.0, 0.8), 1, 0.63, sub=2, flat=True)
    lump("Rocher", "9A9AA2", "rocher", (2.6, -0.8, 0.8), 1.2, (1.0, 1.1, 0.8), 2, 0.63, sub=2, flat=True)
    lump("Rocher", "7A7A84", "rocher", (-2.2, 1.0, 0.6), 0.9, (1.2, 1.0, 0.7), 3, 0.63, sub=2, flat=True)
    S("Mousse", "5CB256", (0.3, 0.2, 2.2), 1.1, (1.5, 1.1, 0.35), "herbe")
def rocks_b():
    lump("Rocher", "8A8A92", "rocher", (0, 0, 1.6), 2.3, (1.0, 1.2, 1.0), 5, 0.7200000000000001, sub=2, flat=True)
    lump("Rocher", "6E6E78", "rocher", (-2.4, -1.2, 0.7), 1.0, (1.0, 1.0, 0.7), 6, 0.63, sub=2, flat=True)
    lump("Rocher", "9A9AA2", "rocher", (2.0, 1.6, 0.5), 0.7, (1.2, 1.0, 0.7), 7, 0.63, sub=2, flat=True)
def rock_small():
    lump("Rocher", "8A8A92", "rocher", (0, 0, 0.5), 0.9, (1.2, 1.0, 0.7), 8, 0.63, sub=2, flat=True)
    lump("Rocher", "9A9AA2", "rocher", (1.2, 0.5, 0.25), 0.45, (1.2, 1.0, 0.7), 9, 0.54, sub=2, flat=True)
def fence():
    for x in (-2, 2):
        C("Poteau", "6E4C2E", (x, 0, 1.2), 0.22, 2.4, "ecorce", v=8)
        S("Chapeau", "6E4C2E", (x, 0, 2.45), 0.26, (1, 1, 0.6), "bois", 8, 6)
    for z in (0.8, 1.7): B("Lisse", "96622C", (0, 0, z), (4.2, 0.18, 0.3), "bois")
    for x in (-1.4, -0.45, 0.5, 1.45): B("Planche", "A97A44", (x, -0.12, 1.15), (0.5, 0.12, 2.0), "bois")
def gate():
    for x in (-2.4, 2.4):
        C("Poteau", "6E4C2E", (x, 0, 1.5), 0.3, 3.0, "ecorce", v=8)
        S("Chapeau", "6E4C2E", (x, 0, 3.05), 0.34, (1, 1, 0.6), "bois", 8, 6)
    for z in (0.8, 2.0): B("Porte", "96622C", (0, 0, z), (4.4, 0.2, 0.35), "bois")
    for x in (-1.7, -0.6, 0.6, 1.7): B("Porte", "A97A44", (x, -0.05, 1.4), (0.3, 0.14, 1.9), "bois")
    B("Porte", "7A4F22", (0, -0.1, 1.4), (4.0, 0.12, 0.25), "bois", rot=(0, 0.5, 0))
def bush():
    lump("Feuillage", "5CB256", "herbe", (0, 0, 1.1), 1.4, (1.1, 1.0, 0.8), 11, 0.5)
    lump("Feuillage", "3E8E44", "herbe", (1.0, 0.6, 0.8), 0.9, (1.0, 1.0, 0.8), 12, 0.5)
    lump("Feuillage", "4FA352", "herbe", (-0.9, -0.5, 0.7), 0.8, (1.0, 1.0, 0.8), 13, 0.5)
def flowerbed():
    B("Bordure", "A8A8B0", (0, -1.9, 0.25), (5.0, 0.6, 0.5), "pierre"); B("Bordure", "A8A8B0", (0, 1.9, 0.25), (5.0, 0.6, 0.5), "pierre")
    B("Bordure", "A8A8B0", (-2.2, 0, 0.25), (0.6, 3.2, 0.5), "pierre"); B("Bordure", "A8A8B0", (2.2, 0, 0.25), (0.6, 3.2, 0.5), "pierre")
    B("Terre", "6E4C2E", (0, 0, 0.3), (4.2, 3.2, 0.4), "terre")
    random.seed(4)
    for i in range(10):
        x, y = random.uniform(-1.8, 1.8), random.uniform(-1.3, 1.3)
        C("Tige", "3E8E44", (x, y, 0.8), 0.05, 0.9, v=6)
        S("Fleur", random.choice(["E65050", "FFCD46", "F5A9C0", "FFFFFF"]), (x, y, 1.3), 0.28, (1, 1, 0.7), seg=8, rings=6)
def path_tile():
    random.seed(2)
    for i, (x, y, w, d) in enumerate([(-1.2, -1.2, 2.2, 2.0), (1.1, -1.1, 1.9, 2.2), (-1.0, 1.1, 1.8, 2.0), (1.2, 1.2, 2.2, 1.9)]):
        B("Dalle", random.choice(["B0A082", "A09478", "BDB090"]), (x, y, 0.12), (w, d, 0.24), "pierre", rot=(0, 0, random.uniform(-0.08, 0.08)))
def bridge():
    for y in (-2.0, 2.0): B("Poutre", "5A3C28", (0, y, 0.6), (12, 0.5, 0.7), "bois")
    for i in range(18): B("Planche", "96622C" if i % 2 else "A97A44", (-5.7 + i * 0.67, 0, 1.0), (0.6, 4.6, 0.25), "bois")
    for y in (-2.4, 2.4):
        for x in (-5.5, 0, 5.5): C("Poteau", "6E4C2E", (x, y, 2.0), 0.22, 2.0, "ecorce", v=8)
        B("Rambarde", "96622C", (0, y, 2.7), (11.6, 0.25, 0.3), "bois"); B("Rambarde", "96622C", (0, y, 1.9), (11.6, 0.2, 0.25), "bois")
def well():
    C("Margelle", "A8A8B0", (0, 0, 0.9), 1.9, 1.8, "pierre", v=20)
    C("Eau", "4FA3D8", (0, 0, 1.75), 1.5, 0.1, v=20)
    for x in (-1.7, 1.7): B("Montant", "6E4C2E", (x, 0, 3.2), (0.4, 0.4, 4.4), "bois")
    for s in (-1, 1): B("Toit", "C46E50", (0, s * 1.1, 5.6), (4.6, 2.6, 0.35), "tuile", rot=(-s * 0.55, 0, 0))
    B("Faitage", "8A3A2A", (0, 0, 6.15), (4.8, 0.5, 0.4), "tuile")
    C("Treuil", "5A3C28", (0, 0, 4.0), 0.22, 3.4, "bois", v=8, rot=(0, math.pi / 2, 0))
    C("Seau", "8A5A30", (0.8, 0, 3.0), 0.4, 0.55, "bois", v=10)
def fountain():
    C("Bassin", "A8A8B0", (0, 0, 0.5), 5.5, 1.0, "pierre", v=28); C("Eau", "4FA3D8", (0, 0, 1.0), 4.8, 0.12, v=28)
    C("Colonne", "B0B0B8", (0, 0, 2.2), 0.8, 2.6, "pierre", v=14); C("Vasque", "A8A8B0", (0, 0, 3.6), 2.2, 0.5, "pierre", v=20)
    C("Eau", "4FA3D8", (0, 0, 3.9), 1.9, 0.1, v=20); S("Sommet", "C8CCD6", (0, 0, 4.4), 0.5, (1, 1, 1.3), "metal")
def bench():
    for y in (-0.5, 0.0, 0.5): B("Assise", "96622C", (0, y, 1.1), (4.0, 0.4, 0.2), "bois")
    for y in (0.7, 1.15): B("Dossier", "96622C", (0, y, 1.9), (4.0, 0.15, 0.4), "bois", rot=(0.15, 0, 0))
    for x in (-1.7, 1.7):
        B("Pied", "3A3A42", (x, 0.2, 0.55), (0.25, 1.6, 1.1), "metal"); B("Montant", "3A3A42", (x, 0.9, 1.5), (0.25, 0.25, 1.8), "metal")
def lantern():
    C("Poteau", "3A3A42", (0, 0, 2.5), 0.18, 5.0, "metal", v=10); C("Base", "3A3A42", (0, 0, 0.3), 0.45, 0.6, "metal", v=10)
    B("Bras", "3A3A42", (0.5, 0, 4.9), (1.0, 0.15, 0.15), "metal")
    S("Lueur", "FFE9A8", (1.0, 0, 4.6), 0.35, (1, 1, 1.3)); B("Chapeau", "3A3A42", (1.0, 0, 5.05), (0.9, 0.9, 0.15), "metal")
def signpost():
    C("Poteau", "6E4C2E", (0, 0, 1.6), 0.18, 3.2, "ecorce", v=8)
    B("Planche", "96622C", (0, -0.2, 2.7), (2.6, 0.2, 1.1), "bois"); B("Cadre", "5A3C28", (0, -0.1, 2.7), (2.8, 0.1, 1.3), "bois")
def crates():
    B("Caisse", "A97A44", (0, 0, 0.7), (1.4, 1.4, 1.4), "bois"); B("Caisse", "96622C", (1.5, 0.2, 0.6), (1.2, 1.2, 1.2), "bois", rot=(0, 0, 0.2))
    B("Caisse", "A97A44", (0.4, 0.1, 2.0), (1.1, 1.1, 1.1), "bois", rot=(0, 0, -0.3))
    for x in (-0.6, 0.6): B("Bande", "5A3C28", (x, -0.72, 0.7), (0.16, 0.06, 1.4), "bois")
def barrels():
    for x in (-0.8, 0.9):
        C("Tonneau", "8A5A30", (x, 0, 0.9), 0.75, 1.8, "bois", v=14)
        for z in (0.35, 1.45): C("Cercle", "6E6E78", (x, 0, z), 0.79, 0.1, "metal", v=14)
def hay():
    C("Botte", "E8C860", (0, 0, 1.0), 1.0, 1.8, "herbe", v=16, rot=(math.pi / 2, 0, 0))
    for y in (-0.5, 0.5): C("Lien", "8A5A30", (0, y, 1.0), 1.03, 0.08, v=16, rot=(math.pi / 2, 0, 0))
def flag():
    C("Mat", "5A3C28", (0, 0, 3.0), 0.12, 6.0, "bois", v=8); S("Pommeau", "FFCD46", (0, 0, 6.1), 0.2)
    B("Drapeau", "C8323C", (1.0, 0, 5.2), (1.9, 0.08, 1.3), "tissu", rot=(0, 0.08, 0))
def nest():
    torus("Nid", "C8A050", (0, 0, 0.5), 1.1, 0.45)
    random.seed(3)
    for i in range(12):
        a = i * 0.52; S("Paille", "E8C860", (math.cos(a) * 1.2, math.sin(a) * 1.2, 0.7), 0.3, (1.6, 0.4, 0.4), seg=6, rings=4)
    S("Fond", "E8C860", (0, 0, 0.45), 0.9, (1, 1, 0.3))
for nme, f in [("rock_cluster_a", rocks_a), ("rock_cluster_b", rocks_b), ("rock_small", rock_small), ("fence", fence), ("fence_gate", gate),
               ("bush_round", bush), ("flowerbed", flowerbed), ("path_tile", path_tile), ("bridge", bridge), ("well_roofed", well),
               ("fountain", fountain), ("bench_park", bench), ("lantern_post", lantern), ("sign_base", signpost), ("crate_stack", crates),
               ("barrel_pair", barrels), ("hay_bale", hay), ("flag_banner", flag), ("nest", nest)]:
    item(nme, f)
