# Chipe-Oeufs DA "Stylized Semi-Realistic" : house_l2 v2, entrable, avec interieur meuble.
# 1 unite = 1 stud, pivot = centre de l'emprise au sol, facade/porte vers -Y Blender (= -Z Roblox).
# Nom de piece : Nom__RRGGBB__texture (texture = cle de textures/<cle>.png, optionnelle). UV en studs : 1 tuile = TILE[cle] studs.
import sys, os, math
sys.path.insert(0, "/home/user/APPS-VIE/scripts")
from blender_lib import *
import bpy, bmesh
from mathutils import Vector
OUT = sys.argv[1]; TEX = sys.argv[2]
os.makedirs(OUT, exist_ok=True)
TILE = {"crepi": 8, "pierre": 6, "tuile": 5, "bois": 4, "tissu": 3, "herbe": 8, "metal": 4, "rocher": 8, "ecorce": 4, "terre": 8}
_mats = {}
def mat(key):
    if key in _mats: return _mats[key]
    m = bpy.data.materials.new(key); m.use_nodes = True
    n = m.node_tree.nodes; img = n.new("ShaderNodeTexImage")
    img.image = bpy.data.images.load(os.path.join(TEX, key + ".png"))
    m.node_tree.links.new(img.outputs[0], n["Principled BSDF"].inputs["Base Color"])
    _mats[key] = m; return m

def uv(o, key):
    me = o.data
    bm = bmesh.new(); bm.from_mesh(me)
    layer = bm.loops.layers.uv.verify(); s = TILE[key]
    mw = o.matrix_world
    for f in bm.faces:
        nrm = (mw.to_3x3() @ f.normal); a = [abs(nrm.x), abs(nrm.y), abs(nrm.z)]; ax = a.index(max(a))
        for l in f.loops:
            p = mw @ l.vert.co
            u, v = ((p.y, p.z), (p.x, p.z), (p.x, p.y))[ax]
            l[layer].uv = (u / s, v / s)
    bm.to_mesh(me); bm.free()
    me.materials.clear(); me.materials.append(mat(key))

def T(o, key):
    if key: uv(o, key)
    return o
def B(name, hexc, loc, size, key=None, rot=(0, 0, 0)):
    return T(box(name, hexc + ("__" + key if key else ""), loc, size, rot=rot), key)
def C(name, hexc, loc, r, h, key=None, v=12, rot=(0, 0, 0)):
    return T(cyl(name, hexc + ("__" + key if key else ""), loc, r, h, rot=rot, v=v), key)

def prism(name, hexc, key, pts, y0, y1):
    """pignon triangulaire : pts = [(x,z)...] extrude selon y"""
    me = bpy.data.meshes.new(name); o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o)
    bm = bmesh.new()
    a = [bm.verts.new((y0, y, z)) for y, z in pts]; b = [bm.verts.new((y1, y, z)) for y, z in pts]
    bm.faces.new(a[::-1]); bm.faces.new(b)
    for i in range(len(pts)):
        j = (i + 1) % len(pts); bm.faces.new((a[i], a[j], b[j], b[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(me); bm.free()
    bpy.context.view_layer.objects.active = o; o.select_set(True)
    o.name = f"{name}__{hexc}__{key}"; me.name = o.name; bpy.ops.object.shade_smooth()
    return T(o, key)

reset()
W, D, H, Z0, TH = 40.0, 18.0, 9.0, 1.0, 1.0   # largeur, profondeur, hauteur murs, sol, epaisseur
WALL = "F2EAD8"
def wall(axis, fixed, a0, a1, openings, name="Murs", hexc=WALL, key="crepi", th=TH):
    """mur plein de a0 a a1 avec ouvertures [(centre, largeur, z0, z1)]"""
    cuts = sorted(openings); cur = a0
    def seg(p0, p1, z0, z1):
        if p1 - p0 < 0.05 or z1 - z0 < 0.05: return
        c = (p0 + p1) / 2; zc = (z0 + z1) / 2
        loc = (c, fixed, zc) if axis == "x" else (fixed, c, zc)
        size = (p1 - p0, th, z1 - z0) if axis == "x" else (th, p1 - p0, z1 - z0)
        B(name, hexc, loc, size, key)
    for (c, w, z0, z1) in cuts:
        seg(cur, c - w / 2, Z0, Z0 + H)
        seg(c - w / 2, c + w / 2, Z0, z0); seg(c - w / 2, c + w / 2, z1, Z0 + H)
        cur = c + w / 2
    seg(cur, a1, Z0, Z0 + H)

DOORX, DW, DH = -4.0, 3.8, 6.8
fy = -D / 2; by = D / 2
front_open = [(DOORX, DW, Z0, Z0 + DH), (-14, 3.4, Z0 + 3.2, Z0 + 6.6), (7, 3.4, Z0 + 3.2, Z0 + 6.6), (15, 3.4, Z0 + 3.2, Z0 + 6.6)]
wall("x", fy, -W / 2, W / 2, front_open)
wall("x", by, -W / 2, W / 2, [(-10, 3.4, Z0 + 3.2, Z0 + 6.6), (6, 3.4, Z0 + 3.2, Z0 + 6.6), (14, 3.4, Z0 + 3.2, Z0 + 6.6)])
wall("y", -W / 2, fy + TH / 2, by - TH / 2, [(0, 3.4, Z0 + 3.2, Z0 + 6.6)])
wall("y", W / 2, fy + TH / 2, by - TH / 2, [])
# soubassement en pierre (anneau exterieur) et sol interieur
for (loc, size) in [((0, fy - 0.15, Z0 / 2), (W + 0.6, TH + 0.3, Z0)), ((0, by + 0.15, Z0 / 2), (W + 0.6, TH + 0.3, Z0)),
                    ((-W / 2 - 0.15, 0, Z0 / 2), (TH + 0.3, D - TH, Z0)), ((W / 2 + 0.15, 0, Z0 / 2), (TH + 0.3, D - TH, Z0))]:
    B("Soubassement", "A8A8B0", loc, size, "pierre")
B("Sol", "B98A5A", (0, 0, Z0 - 0.15), (W - TH, D - TH, 0.3), "bois")
B("Seuil", "A8A8B0", (DOORX, fy - 0.9, 0.3), (DW + 1.2, 1.4, 0.6), "pierre")
B("Marche", "A8A8B0", (DOORX, fy - 2.0, 0.15), (DW + 2.2, 1.2, 0.3), "pierre")

# colombages exterieurs (poteaux d'angle, sablieres, croix)
for x in (-W / 2, W / 2):
    for y in (fy - 0.2, by + 0.2):
        B("Colombage", "5A3C28", (x, y, Z0 + H / 2), (0.9, 0.5, H), "bois")
B("Soliveau", "5A3C28", (0, fy - 0.2, Z0 + H - 0.4), (W + 0.8, 0.5, 0.8), "bois")
B("Soliveau", "5A3C28", (0, by + 0.2, Z0 + H - 0.4), (W + 0.8, 0.5, 0.8), "bois")
for x in (-8.5, 0.5, 11.0):
    B("Colombage", "5A3C28", (x, fy - 0.2, Z0 + H - 1.6), (0.5, 0.4, 2.4), "bois")
for sx, ang in ((-1, 0.6), (1, -0.6)):
    B("Colombage", "5A3C28", (-17 + 0.0 * sx, fy - 0.2, Z0 + H - 1.6), (0.4, 0.4, 3.0), "bois", rot=(0, 0.5 * sx, 0))
# porte (creux realise par l'ouverture) : linteau, cadre, vantail pivotant
B("Linteau", "5A3C28", (DOORX, fy - 0.15, Z0 + DH + 0.35), (DW + 1.4, 0.7, 0.7), "bois")
for sx in (-1, 1):
    B("CadrePorte", "5A3C28", (DOORX + sx * (DW / 2 + 0.2), fy - 0.1, Z0 + DH / 2), (0.4, 0.8, DH), "bois")
B("Porte", "8A5A30", (DOORX, fy + 0.35, Z0 + (DH - 0.2) / 2), (DW - 0.2, 0.3, DH - 0.2), "bois")  # charniere : arete gauche (x min)
B("Poignee", "C8CCD6", (DOORX + DW / 2 - 0.6, fy - 0.0, Z0 + 3.4), (0.25, 0.25, 0.25), "metal")
# fenetres : vitre + cadre + volets + appui
def fen(x, y, z0, z1, axis="x"):
    w = 3.4; zc = (z0 + z1) / 2; hh = z1 - z0
    sz = (w, 0.15, hh) if axis == "x" else (0.15, w, hh)
    B("Vitre", "9CC8E8", (x, y, zc) if axis == "x" else (y, x, zc), sz)
    for s in (-1, 1):
        off = s * (w / 2 + 0.15)
        if axis == "x":
            B("CadreFen", "5A3C28", (x + off, y, zc), (0.3, 0.7, hh + 0.6), "bois")
            B("Volet", "6E8E5A", (x + s * (w / 2 + 0.9), y - 0.45, zc), (0.9, 0.2, hh), "bois")
        else:
            B("CadreFen", "5A3C28", (y, x + off, zc), (0.7, 0.3, hh + 0.6), "bois")
    if axis == "x":
        B("Appui", "A8A8B0", (x, y - 0.4, z0 - 0.15), (w + 1.0, 0.9, 0.3), "pierre")
        B("CadreFen", "5A3C28", (x, y, z1 + 0.15), (w + 0.6, 0.7, 0.3), "bois")
        B("CadreFen", "5A3C28", (x, y, zc), (0.2, 0.5, hh), "bois")
for x in (-14, 7, 15): fen(x, fy, Z0 + 3.2, Z0 + 6.6)
for x in (-10, 6, 14): fen(x, by, Z0 + 3.2, Z0 + 6.6)
fen(0, -W / 2, Z0 + 3.2, Z0 + 6.6, axis="y")

# toit : deux pans en tuiles, faitage, pignons
RISE = 6.0; OVER = 1.8; ang = math.atan2(RISE, D / 2); L = math.hypot(D / 2 + OVER, RISE * (D / 2 + OVER) / (D / 2)) 
run = D / 2 + OVER; slope = math.hypot(run, run * RISE / (D / 2))
for s in (-1, 1):
    zc = Z0 + H + RISE / 2 - (OVER * RISE / (D / 2)) / 2 + 0.2
    B("Toit", "C46E50", (0, s * run / 2, zc), (W + 2 * OVER, slope, 0.6), "tuile", rot=(-s * ang, 0, 0))
B("Faitage", "8A3A2A", (0, 0, Z0 + H + RISE + 0.45), (W + 2 * OVER + 0.2, 1.2, 0.7), "tuile")
for xg in (-W / 2, W / 2):
    prism("Pignon", WALL, "crepi", [(-D / 2, Z0 + H), (D / 2, Z0 + H), (0, Z0 + H + RISE)], xg - 0.5, xg + 0.5)
# tirants intérieurs (charpente visible)
for x in (-14, -5, 5, 14):
    B("Tirant", "5A3C28", (x, 0, Z0 + H - 0.4), (0.6, D - 1, 0.6), "bois")
# cheminee exterieure (mur est) + foyer interieur
B("Cheminee", "A8A8B0", (W / 2 + 1.3, 0, 9.5), (2.6, 4.2, 17), "pierre")
B("CheminéeTete", "6E6E78", (W / 2 + 1.3, 0, 18.2), (3.2, 4.8, 0.6), "pierre")
B("Foyer", "8A8A92", (W / 2 - 1.8, 0, Z0 + 2.0), (3.0, 6.0, 4.0), "pierre")
B("FoyerTrou", "2A2420", (W / 2 - 1.5, 0, Z0 + 1.2), (2.6, 3.4, 2.2))
B("Linteau", "5A3C28", (W / 2 - 1.5, 0, Z0 + 2.5), (3.0, 4.0, 0.5), "bois")
# interieur meuble (1 piece)
B("Table", "8A5A30", (-8, 1, Z0 + 2.6), (5.0, 3.0, 0.3), "bois")
for sx in (-1, 1):
    B("PiedTable", "6E4C2E", (-8 + sx * 2.2, 1, Z0 + 1.3), (0.4, 2.4, 2.6), "bois")
for sx in (-1, 1):
    B("Chaise", "8A5A30", (-8 + sx * 1.4, -2.3, Z0 + 1.6), (1.4, 1.4, 0.25), "bois")
    B("Chaise", "6E4C2E", (-8 + sx * 1.4, -3.0, Z0 + 2.6), (1.4, 0.25, 2.0), "bois")
B("Lit", "6E4C2E", (-15, 5.5, Z0 + 1.0), (6.0, 3.6, 1.2), "bois")
B("Matelas", "C84A4A", (-15, 5.5, Z0 + 1.8), (5.6, 3.2, 0.7), "tissu")
B("Oreiller", "F2EAD8", (-17.2, 5.5, Z0 + 2.4), (1.4, 2.4, 0.5), "crepi")
B("Etagere", "6E4C2E", (0, by - 0.9, Z0 + 4.5), (8.0, 0.9, 0.3), "bois")
B("Etagere", "6E4C2E", (0, by - 0.9, Z0 + 6.2), (8.0, 0.9, 0.3), "bois")
C("Tapis", "C84A4A", (4, -1.5, Z0 + 0.06), 3.0, 0.12, "tissu", v=20)
C("Tonneau", "8A5A30", (11, 6.5, Z0 + 1.2), 1.1, 2.4, "bois", v=12)
C("Lampe", "FFE9A8", (-8, 1, Z0 + 3.2), 0.4, 0.6, v=10)
n, t = export(os.path.join(OUT, "house_l2_v2.fbx"))
print("PARTS", n, "TRIS", t)
