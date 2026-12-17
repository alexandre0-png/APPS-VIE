# Rodeo Art V3 (lot « decor ») : boite a outils commune aux scripts v5_decor.py et v5_pens.py.
# Conventions (ART-BIBLE-V3) : 1 unite = 1 stud, pieds a z=0, centre x=y=0 (recentrage automatique), avant = -Y,
# pieces nommees Nom__RRGGBB, FUSION PAR COULEUR a la fin (une piece par couleur : decor <= 8 pieces),
# export FBX avec les reglages de scripts/blender_lib.export (apply_unit_scale, mesh_smooth_type FACE, sans os ni animation).
# Les primitives sont construites en bmesh (rapide), aretes biseautees en chanfrein (1 segment) pour l'aspect « voxel arrondi ».
# Usage d'un script :  from v5_kit_decor import *   @model("id", family="Decor", ...)  def _(): ...   puis finish("decor")
# Ligne de commande :  /tmp/bpyenv/bin/python blender/v5_decor.py <dossier_sortie> [--preview <dossier>] [id ...]
import sys, os, json, math, random
import bpy, bmesh
from mathutils import Vector, Matrix, Euler

ARGS = sys.argv[1:]
if "--" in ARGS: ARGS = ARGS[ARGS.index("--") + 1:]
PREVIEW = None
if "--preview" in ARGS:
    _i = ARGS.index("--preview"); PREVIEW = ARGS[_i + 1]; del ARGS[_i:_i + 2]
OUT = ARGS[0] if ARGS else "/tmp/v5_decor_out"
ONLY = set(ARGS[1:])
os.makedirs(OUT, exist_ok=True)
if PREVIEW: os.makedirs(PREVIEW, exist_ok=True)
M = {}
RNG = random.Random(7)
SHARD = os.environ.get("SHARD")  # "i/n" : ce processus ne construit qu'un modele sur n (rendus en parallele, v5_run.py)
_COUNT = [0]

# ---------------- palette (planche cible + DA V2) ----------------
WOOD_D, WOOD, WOOD_L, TRUNK, TRUNK_D = "5A3A22", "8A5A32", "B07A45", "7A4E2D", "5E3B22"
GRASS, GRASS_D, GRASS_L = "7DBA4A", "5E9A3A", "A2D063"
DIRT, DIRT_D = "9A6440", "7A4C30"
SAND, SAND_D, SAND_L = "E3C27A", "C9A25E", "F0D99A"
SNOW, ICE, ICE_D = "F4F8FC", "A9D8F0", "74B8E0"
WATER, WATER_L = "3FA6DA", "7CCBEB"
ROCK, ROCK_D, ROCK_L = "9C9DA6", "7B7C87", "B9BAC2"
RROCK, RROCK_D, RROCK_L = "C2653D", "A34F2E", "D98457"
LEAF, LEAF_D, LEAF_L = "74B545", "558F35", "96CC5A"
PINE, PINE_D = "3F7D47", "2D5F38"
CHERRY, CHERRY_D = "F4AECB", "E58AB6"
STONE, STONE_D = "DCD5C2", "B6AE98"
MOSS = "86AE4E"
ROOF_D, ROOF_DD = "3B3F4D", "2A2D38"
RED, RED_D, WHITE, CREAM = "C93A30", "9E2B24", "F5F2EA", "EFE3C6"
HAY, HAY_D = "EAC24C", "C99E30"
CACTUS, CACTUS_D = "5FA845", "478A35"
METAL, METAL_D = "8E949C", "5E636B"
BLACK = "2A2A2E"
ORANGE, YELLOW = "F08A2A", "FFD23F"
PINK, PURPLE, BLUE = "F07AA8", "9A6BD0", "4C7FD6"


# ---------------- primitives (bmesh) ----------------
def _link(name, hexc, bm):
    me = bpy.data.meshes.new(name + "__" + hexc); bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name + "__" + hexc, me); bpy.context.scene.collection.objects.link(o)
    o["hex"] = hexc; o["label"] = name
    return o

def _bevel(bm, off, limit_deg=35):
    if off <= 0: return
    edges = [e for e in bm.edges if e.is_manifold and e.calc_face_angle(0) > math.radians(limit_deg)]
    if edges:
        bmesh.ops.bevel(bm, geom=edges, offset=off, offset_type="OFFSET", segments=1, profile=0.5, affect="EDGES", clamp_overlap=True)

def _place(bm, loc, rot):
    if rot and any(rot): bmesh.ops.rotate(bm, verts=bm.verts, cent=(0, 0, 0), matrix=Euler(rot).to_matrix())
    bmesh.ops.translate(bm, verts=bm.verts, vec=Vector(loc))

def box(name, hexc, loc, size, rot=(0, 0, 0), bev=0.12):
    """Bloc biseaute. loc = centre ; size = (x, y, z) ; bev = fraction de la plus petite dimension (chanfrein)."""
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, verts=bm.verts, vec=Vector(size))
    _bevel(bm, min(size) * bev * 0.5)
    _place(bm, loc, rot); return _link(name, hexc, bm)

def boxb(name, hexc, x, y, z0, sx, sy, sz, rot=(0, 0, 0), bev=0.12):
    """Bloc pose sur z0 (pratique pour empiler)."""
    return box(name, hexc, (x, y, z0 + sz / 2), (sx, sy, sz), rot, bev)

def cyl(name, hexc, loc, r, h, sides=8, rot=(0, 0, 0), bev=0.1, r2=None):
    """Prisme / tronc de cone d'axe Z centre en loc (r2 = rayon du haut)."""
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=sides, radius1=r, radius2=r if r2 is None else r2, depth=h)
    _bevel(bm, min(r, h) * bev, limit_deg=50)
    _place(bm, loc, rot); return _link(name, hexc, bm)

def cone(name, hexc, loc, r, h, sides=8, rot=(0, 0, 0), r2=0.0):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=True, segments=sides, radius1=r, radius2=r2, depth=h)
    _place(bm, loc, rot); return _link(name, hexc, bm)

def beam(name, hexc, p0, p1, w, d=None, bev=0.15):
    """Poutre de section w x d entre deux points."""
    a, b = Vector(p0), Vector(p1); v = b - a; ln = v.length
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, verts=bm.verts, vec=Vector((w, d or w, ln)))
    _bevel(bm, min(w, d or w) * bev * 0.5)
    q = v.normalized().to_track_quat("Z", "Y")
    bmesh.ops.rotate(bm, verts=bm.verts, cent=(0, 0, 0), matrix=q.to_matrix())
    bmesh.ops.translate(bm, verts=bm.verts, vec=(a + b) / 2)
    return _link(name, hexc, bm)

def rock(name, hexc, loc, size, seed=0, jit=0.12, sub=1):
    """Rocher « voxel arrondi » : bloc fortement chanfreine, sommets legerement decales, base plate (pose sur loc.z)."""
    r = random.Random(seed)
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.bevel(bm, geom=list(bm.edges), offset=0.22, offset_type="OFFSET", segments=1, profile=0.5, affect="EDGES", clamp_overlap=True)
    for v in bm.verts:
        if v.co.z > -0.45:
            v.co.x *= 1 + r.uniform(-jit, jit); v.co.y *= 1 + r.uniform(-jit, jit); v.co.z += r.uniform(-jit, jit) * 0.5
        if v.co.z > 0.2: v.co.x *= 0.88; v.co.y *= 0.88
    bmesh.ops.scale(bm, verts=bm.verts, vec=Vector(size))
    zmin = min(v.co.z for v in bm.verts)
    bmesh.ops.translate(bm, verts=bm.verts, vec=Vector((0, 0, -zmin)))
    bmesh.ops.rotate(bm, verts=bm.verts, cent=(0, 0, 0), matrix=Euler((0, 0, r.uniform(-0.6, 0.6))).to_matrix())
    bmesh.ops.translate(bm, verts=bm.verts, vec=Vector(loc))
    return _link(name, hexc, bm)

def poly(name, hexc, pts2d, z0, h, rot=(0, 0, 0), loc=(0, 0, 0), axis="Y", bev=0.0):
    """Extrusion d'un profil 2D (pts dans le plan XZ si axis='Y' : pignons, toits ; plan XY si axis='Z')."""
    bm = bmesh.new()
    if axis == "Y":
        vs = [bm.verts.new((x, -h / 2, z)) for x, z in pts2d]
    else:
        vs = [bm.verts.new((x, y, z0)) for x, y in pts2d]
    f = bm.faces.new(vs)
    ext = bmesh.ops.extrude_face_region(bm, geom=[f])
    vv = [e for e in ext["geom"] if isinstance(e, bmesh.types.BMVert)]
    bmesh.ops.translate(bm, verts=vv, vec=(0, h, 0) if axis == "Y" else (0, 0, h))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    _bevel(bm, bev)
    _place(bm, loc, rot); return _link(name, hexc, bm)

def gable(name, hexc, cx, cy, z0, w, d, h, over=0.25, thick=0.22, rot_z=0.0):
    """Toit a deux pans (faitage selon Y) : deux plaques inclinees, debord `over`."""
    ang = math.atan2(h, w / 2); ln = math.hypot(w / 2, h) + over
    nx, nz = math.sin(ang), math.cos(ang)  # normale du pan gauche (vers -x, +z) : (-sin, cos)
    for k in (-1, 1):
        # milieu du pan (du bord x=k*w/2,z=0 au faitage x=0,z=h), decale du debord vers le bas et de thick/2 vers l'exterieur
        mx_ = k * w / 4 + k * over * 0.5 * math.cos(ang); mz = h / 2 - over * 0.5 * math.sin(ang)
        mx_ += k * nx * thick / 2; mz += nz * thick / 2
        box(name, hexc, (cx + mx_, cy, z0 + mz), (ln, d + 2 * over, thick), (0, k * ang, 0), bev=0.2)
    box(name, hexc, (cx, cy, z0 + h + thick * 0.55), (thick * 1.3, d + 2 * over + 0.02, thick * 1.1), bev=0.2)

def tri_wall(name, hexc, cx, cy, z0, w, h, t):
    """Pignon triangulaire (plan XZ) d'epaisseur t centre en (cx, cy)."""
    return poly(name, hexc, [(-w / 2, 0), (w / 2, 0), (0, h)], 0, t, loc=(cx, cy, z0))


# ---------------- composants reutilisables (decor de course, enclos, batiments) ----------------
def _clump(name, c, cl, x, y, z, sx, sy, sz):
    """Touffe de feuillage voxel : bloc + bloc clair plus petit dessus, decale."""
    boxb(name, c, x, y, z, sx, sy, sz, bev=0.35)
    boxb(name + "Clair", cl, x + sx * 0.08, y - sy * 0.06, z + sz * 0.92, sx * 0.62, sy * 0.6, sz * 0.62, bev=0.35)

def acacia(x, y, s=1.0, var=0, z=0.0):
    """Acacia a houppier plat fait de touffes voxel (planche cible). s=1 : ~10 studs."""
    if var == 0:
        beam("Tronc", TRUNK, (x, y, z), (x + 0.2 * s, y, z + 4.8 * s), 1.0 * s)
        beam("Tronc", TRUNK, (x + 0.2 * s, y, z + 4.3 * s), (x - 2.6 * s, y + 0.6 * s, z + 6.9 * s), 0.6 * s)
        beam("Tronc", TRUNK, (x + 0.2 * s, y, z + 4.5 * s), (x + 2.8 * s, y - 0.4 * s, z + 7.3 * s), 0.6 * s)
        beam("Tronc", TRUNK, (x + 0.2 * s, y, z + 4.7 * s), (x + 0.3 * s, y + 1.6 * s, z + 7.4 * s), 0.5 * s)
        _clump("Feuillage", LEAF, LEAF_L, x - 2.6 * s, y + 0.5 * s, z + 6.8 * s, 4.6 * s, 4.2 * s, 1.3 * s)
        _clump("Feuillage", LEAF, LEAF_L, x + 2.6 * s, y - 0.4 * s, z + 7.2 * s, 5.0 * s, 4.4 * s, 1.35 * s)
        _clump("Feuillage", LEAF, LEAF_L, x + 0.2 * s, y + 1.4 * s, z + 7.5 * s, 4.4 * s, 3.8 * s, 1.3 * s)
        boxb("Feuillage", LEAF_D, x - 0.2 * s, y - 0.2 * s, z + 6.9 * s, 7.6 * s, 4.6 * s, 0.6 * s, bev=0.35)
    else:
        beam("Tronc", TRUNK, (x, y, z), (x - 0.4 * s, y, z + 4.2 * s), 1.05 * s)
        beam("Tronc", TRUNK, (x - 0.4 * s, y, z + 3.8 * s), (x + 2.2 * s, y + 0.6 * s, z + 6.3 * s), 0.6 * s)
        beam("Tronc", TRUNK, (x - 0.4 * s, y, z + 4.0 * s), (x - 2.6 * s, y - 0.6 * s, z + 5.6 * s), 0.55 * s)
        _clump("Feuillage", LEAF, LEAF_L, x + 2.0 * s, y + 0.5 * s, z + 6.1 * s, 5.4 * s, 4.8 * s, 1.4 * s)
        _clump("Feuillage", LEAF, LEAF_L, x - 2.7 * s, y - 0.6 * s, z + 5.4 * s, 3.8 * s, 3.6 * s, 1.2 * s)
        boxb("Feuillage", LEAF_D, x - 0.2 * s, y, z + 5.7 * s, 6.4 * s, 3.4 * s, 0.6 * s, bev=0.35)

def baobab(x, y, s=1.0, z=0.0):
    """Baobab : tronc massif evase, branches courtes, petites touffes plates."""
    cyl("Tronc", TRUNK, (x, y, z + 3.2 * s), 1.8 * s, 6.4 * s, sides=8, r2=1.2 * s, bev=0.08)
    for a, l in ((0.3, 2.6), (2.4, 2.4), (4.4, 2.7)):
        beam("Tronc", TRUNK, (x + math.cos(a) * 0.8 * s, y + math.sin(a) * 0.8 * s, z + 6.0 * s), (x + math.cos(a) * l * s, y + math.sin(a) * l * s, z + 7.9 * s), 0.55 * s)
        _clump("Feuillage", LEAF, LEAF_L, x + math.cos(a) * l * s, y + math.sin(a) * l * s, z + 7.7 * s, 3.2 * s, 3.0 * s, 1.2 * s)
    boxb("Feuillage", LEAF_D, x, y, z + 7.2 * s, 3.4 * s, 3.4 * s, 1.0 * s, bev=0.35)

def pine(x, y, s=1.0, snow=False, z=0.0, c1=PINE, c2=PINE_D):
    """Sapin low-poly : tronc + 3 etages coniques ; si snow, calotte blanche sur la moitie haute de chaque etage. s=1 : ~8 studs."""
    cyl("Tronc", TRUNK, (x, y, z + 0.9 * s), 0.45 * s, 1.8 * s, sides=6)
    tiers = [(1.4, 3.4, 3.6), (3.4, 2.7, 3.2), (5.2, 1.9, 2.9)]
    for i, (z0, r, h) in enumerate(tiers):
        cone("Aiguilles", c1 if i % 2 == 0 else c2, (x, y, z + (z0 + h / 2) * s), r * s, h * s, sides=8)
        if snow:
            t0 = 0.4 if i < 2 else 0.25  # fraction de hauteur ou commence la neige
            hs = h * (1 - t0) * 1.08; rs = r * (1 - t0) * 1.22
            cone("Neige", SNOW, (x, y, z + (z0 + h * t0 + hs / 2) * s), rs * s, hs * s, sides=8)

def palm(x, y, s=1.0, lean=0.18, z=0.0, ang=0.0):
    """Palmier : tronc en segments penches, 7 palmes retombantes, noix de coco. s=1 : ~8 studs."""
    pts = []
    n = 5
    for i in range(n + 1):
        t = i / n; pts.append(Vector((x + math.cos(ang) * lean * 7 * s * t * t, y + math.sin(ang) * lean * 7 * s * t * t, z + 6.6 * s * t)))
    for i in range(n):
        beam("Tronc", TRUNK if i % 2 == 0 else WOOD_L, pts[i], pts[i + 1] + (pts[i + 1] - pts[i]) * 0.06, (0.9 - 0.07 * i) * s)
    top = pts[-1]
    for k in range(7):
        a = k * 2 * math.pi / 7 + 0.3
        d = Vector((math.cos(a), math.sin(a), 0))
        mid = top + d * 1.6 * s + Vector((0, 0, 0.35 * s)); tip = top + d * 3.4 * s + Vector((0, 0, -0.9 * s))
        col = LEAF if k % 2 == 0 else LEAF_D
        beam("Palme", col, top, mid, 1.25 * s, 0.2 * s)
        beam("Palme", col, mid, tip, 1.0 * s, 0.18 * s)
    for k in range(3):
        a = k * 2.1
        box("Coco", TRUNK_D, (top.x + math.cos(a) * 0.45 * s, top.y + math.sin(a) * 0.45 * s, top.z - 0.35 * s), (0.5 * s,) * 3, bev=0.4)

def cactus(x, y, s=1.0, z=0.0, arms=2, flower=True):
    """Cactus saguaro en blocs biseautes. s=1 : ~6 studs."""
    boxb("Cactus", CACTUS, x, y, z, 1.2 * s, 1.2 * s, 5.6 * s, bev=0.45)
    if arms >= 1:
        boxb("Cactus", CACTUS, x + 0.9 * s, y, z + 2.0 * s, 1.4 * s, 0.85 * s, 0.85 * s, bev=0.45)
        boxb("CactusClair", CACTUS_D, x + 1.45 * s, y, z + 2.4 * s, 0.85 * s, 0.85 * s, 2.0 * s, bev=0.45)
    if arms >= 2:
        boxb("Cactus", CACTUS, x - 0.85 * s, y, z + 3.0 * s, 1.3 * s, 0.8 * s, 0.8 * s, bev=0.45)
        boxb("CactusClair", CACTUS_D, x - 1.35 * s, y, z + 3.4 * s, 0.8 * s, 0.8 * s, 1.5 * s, bev=0.45)
    boxb("CactusClair", CACTUS_D, x, y - 0.5 * s, z + 0.6 * s, 0.3 * s, 0.3 * s, 4.4 * s, bev=0.3)
    if flower:
        boxb("Fleur", PINK, x, y, z + 5.55 * s, 0.6 * s, 0.6 * s, 0.35 * s, bev=0.3)

def bush(x, y, s=1.0, z=0.0, c1=LEAF, c2=LEAF_L):
    boxb("Buisson", c1, x, y, z, 1.6 * s, 1.4 * s, 1.0 * s, bev=0.45)
    boxb("BuissonClair", c2, x + 0.25 * s, y - 0.1 * s, z + 0.7 * s, 1.0 * s, 0.9 * s, 0.6 * s, bev=0.45)

def tuft(x, y, s=1.0, z=0.0, c1=GRASS_D, c2=GRASS_L):
    """Touffe d'herbe : 5 brins pyramidaux."""
    for k, (dx, dy, h, lean) in enumerate([(0, 0, 1.1, 0), (0.28, 0.1, 0.8, 0.35), (-0.26, 0.05, 0.85, -0.35), (0.08, 0.28, 0.7, 0.3), (-0.05, -0.27, 0.75, -0.3)]):
        cone("Herbe", c1 if k % 2 == 0 else c2, (x + dx * s, y + dy * s, z + h * s / 2), 0.2 * s, h * s, sides=4, rot=(lean * 0.5 * (1 if dy >= 0 else -1), lean, 0.0))

def pebbles(x, y, s=1.0, z=0.0, c1=ROCK, c2=ROCK_L, seed=3):
    rock("Caillou", c1, (x, y, z), (0.9 * s, 0.75 * s, 0.5 * s), seed=seed)
    rock("Caillou", c2, (x + 0.75 * s, y + 0.35 * s, z), (0.55 * s, 0.5 * s, 0.35 * s), seed=seed + 1)
    rock("Caillou", c1, (x - 0.55 * s, y + 0.55 * s, z), (0.45 * s, 0.4 * s, 0.28 * s), seed=seed + 2)

def boulder(x, y, s=1.0, z=0.0, c1=ROCK, c2=ROCK_D, seed=11):
    rock("Rocher", c1, (x, y, z), (3.2 * s, 2.6 * s, 2.2 * s), seed=seed, jit=0.14)
    rock("RocherSombre", c2, (x + 1.6 * s, y + 0.8 * s, z), (1.6 * s, 1.4 * s, 1.1 * s), seed=seed + 1, jit=0.14)

def stepped_rock(x, y, s=1.0, z=0.0, c1=RROCK, c2=RROCK_D, c3=RROCK_L, size=2):
    """Termitiere / rocher rouge en escalier voxel (reference course). size 1..3."""
    if size == 1:
        boxb("Roche", c1, x, y, z, 2.6 * s, 2.4 * s, 1.4 * s, bev=0.18)
        boxb("RocheSombre", c2, x + 0.3 * s, y + 0.2 * s, z + 1.4 * s, 1.6 * s, 1.5 * s, 1.2 * s, bev=0.18)
        boxb("RocheClaire", c3, x - 0.7 * s, y - 0.6 * s, z + 1.4 * s, 0.8 * s, 0.7 * s, 0.6 * s, bev=0.18)
    elif size == 2:
        boxb("Roche", c1, x, y, z, 3.6 * s, 3.2 * s, 1.8 * s, bev=0.15)
        boxb("RocheSombre", c2, x + 0.4 * s, y + 0.3 * s, z + 1.8 * s, 2.4 * s, 2.2 * s, 2.2 * s, bev=0.15)
        boxb("Roche", c1, x + 0.6 * s, y + 0.5 * s, z + 4.0 * s, 1.3 * s, 1.2 * s, 1.9 * s, bev=0.15)
        boxb("RocheClaire", c3, x - 1.1 * s, y - 0.9 * s, z + 1.8 * s, 1.0 * s, 1.0 * s, 0.8 * s, bev=0.15)
        boxb("RocheClaire", c3, x - 0.5 * s, y + 0.9 * s, z + 4.0 * s, 0.7 * s, 0.6 * s, 0.9 * s, bev=0.15)
    else:
        boxb("Roche", c1, x, y, z, 4.6 * s, 4.2 * s, 2.0 * s, bev=0.12)
        boxb("RocheSombre", c2, x + 0.5 * s, y + 0.3 * s, z + 2.0 * s, 3.2 * s, 3.0 * s, 2.6 * s, bev=0.12)
        boxb("Roche", c1, x + 0.2 * s, y + 0.6 * s, z + 4.6 * s, 2.2 * s, 2.0 * s, 2.4 * s, bev=0.12)
        boxb("RocheSombre", c2, x + 0.6 * s, y + 0.8 * s, z + 7.0 * s, 1.1 * s, 1.0 * s, 1.8 * s, bev=0.12)
        boxb("RocheClaire", c3, x - 1.5 * s, y - 1.3 * s, z + 2.0 * s, 1.3 * s, 1.2 * s, 1.0 * s, bev=0.12)
        boxb("RocheClaire", c3, x - 0.8 * s, y - 0.2 * s, z + 4.6 * s, 0.9 * s, 0.9 * s, 1.3 * s, bev=0.12)
        boxb("RocheClaire", c3, x + 1.9 * s, y - 1.0 * s, z + 2.0 * s, 0.9 * s, 0.8 * s, 0.7 * s, bev=0.12)

def cherry(x, y, s=1.0, z=0.0):
    """Cerisier : tronc fourchu sombre, houppier en touffes roses (deux tons)."""
    beam("Tronc", TRUNK_D, (x, y, z), (x + 0.2 * s, y, z + 2.4 * s), 0.65 * s)
    beam("Tronc", TRUNK_D, (x + 0.2 * s, y, z + 2.1 * s), (x - 1.5 * s, y + 0.3 * s, z + 3.4 * s), 0.42 * s)
    beam("Tronc", TRUNK_D, (x + 0.2 * s, y, z + 2.2 * s), (x + 1.6 * s, y - 0.3 * s, z + 3.6 * s), 0.42 * s)
    _clump("Fleurs", CHERRY_D, CHERRY, x - 1.5 * s, y + 0.3 * s, z + 3.0 * s, 2.6 * s, 2.6 * s, 1.5 * s)
    _clump("Fleurs", CHERRY_D, CHERRY, x + 1.5 * s, y - 0.4 * s, z + 3.2 * s, 2.6 * s, 2.4 * s, 1.5 * s)
    _clump("Fleurs", CHERRY_D, CHERRY, x + 0.1 * s, y + 0.5 * s, z + 3.9 * s, 3.0 * s, 2.8 * s, 1.6 * s)

def column(x, y, s=1.0, z=0.0, h=4.0, broken=False, c1=STONE, c2=STONE_D):
    boxb("Pierre", c2, x, y, z, 1.4 * s, 1.4 * s, 0.4 * s, bev=0.2)
    cyl("Colonne", c1, (x, y, z + 0.4 * s + h * s / 2), 0.5 * s, h * s, sides=8, bev=0.05)
    if not broken:
        boxb("Pierre", c2, x, y, z + (0.4 + h) * s, 1.4 * s, 1.4 * s, 0.45 * s, bev=0.2)

def _disc(name, hexc, x, y, rx, ry, z, h, sides=12):
    bm = bmesh.new(); bmesh.ops.create_circle(bm, cap_ends=True, segments=sides, radius=1.0)
    bmesh.ops.scale(bm, verts=bm.verts, vec=Vector((rx, ry, 1)))
    bm.faces.ensure_lookup_table(); f = bm.faces[0]; ext = bmesh.ops.extrude_face_region(bm, geom=[f])
    vv = [e for e in ext["geom"] if isinstance(e, bmesh.types.BMVert)]
    bmesh.ops.translate(bm, verts=vv, vec=(0, 0, h)); bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    _bevel(bm, min(h, 0.08), limit_deg=60)
    bmesh.ops.translate(bm, verts=bm.verts, vec=(x, y, z)); return _link(name, hexc, bm)

def pond(x, y, rx, ry, z=0.0, c=WATER, rim=ROCK_L, sides=12, stones=4, seed=0):
    """Mare : berge (rim) en disque plat, eau legerement en retrait, reflet clair, quelques pierres."""
    _disc("Berge", rim, x, y, rx + 0.35, ry + 0.35, z - 0.04, 0.14, sides)
    _disc("Eau", c, x, y, rx, ry, z, 0.16, sides)
    boxb("Reflet", WATER_L if c == WATER else ICE, x - rx * 0.25, y + ry * 0.2, z + 0.16, rx * 0.6, 0.14, 0.02, bev=0.0)
    r = random.Random(seed + int(abs(x) * 7))
    for k in range(stones):
        a = k * 2 * math.pi / stones + r.uniform(0, 1.2)
        rock("Margelle", ROCK, (x + math.cos(a) * (rx + 0.25), y + math.sin(a) * (ry + 0.25), z), (0.7, 0.6, 0.45), seed=k + seed)

def flowers(x, y, s=1.0, z=0.0, c=PINK):
    for dx, dy in ((0, 0), (0.45, 0.25), (-0.35, 0.35)):
        boxb("Tige", GRASS_D, x + dx * s, y + dy * s, z, 0.08 * s, 0.08 * s, 0.5 * s, bev=0.0)
        boxb("Fleur", c, x + dx * s, y + dy * s, z + 0.5 * s, 0.28 * s, 0.28 * s, 0.18 * s, bev=0.3)

def haybale(x, y, s=1.0, z=0.0, rot=0.0):
    boxb("Foin", HAY, x, y, z, 1.4 * s, 0.9 * s, 0.9 * s, rot=(0, 0, rot), bev=0.25)
    for k in (-0.3, 0.3):
        dx, dy = math.cos(rot) * k * s, math.sin(rot) * k * s
        boxb("FoinLien", HAY_D, x + dx, y + dy, z - 0.01, 0.12 * s, 0.94 * s, 0.94 * s, rot=(0, 0, rot), bev=0.1)

def barrel(x, y, s=1.0, z=0.0):
    cyl("Tonneau", WOOD, (x, y, z + 0.6 * s), 0.45 * s, 1.2 * s, sides=10, r2=0.45 * s, bev=0.15)
    for zz in (0.22, 0.98):
        cyl("Cercle", METAL_D, (x, y, z + zz * s), 0.475 * s, 0.1 * s, sides=10, bev=0.0)

def crate(x, y, s=1.0, z=0.0, rot=0.0):
    boxb("Caisse", WOOD_L, x, y, z, 1.0 * s, 1.0 * s, 1.0 * s, rot=(0, 0, rot), bev=0.1)
    for k in (-1, 1):
        dx, dy = math.cos(rot) * k * 0.44 * s, math.sin(rot) * k * 0.44 * s
        boxb("CaisseCadre", WOOD, x + dx, y + dy, z - 0.01, 0.14 * s, 1.03 * s, 1.03 * s, rot=(0, 0, rot), bev=0.1)


# ---------------- registre, fusion par couleur, export, rendu ----------------
def _hex_lin(h):
    def c(v):
        v /= 255.0
        return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4
    return (c(int(h[0:2], 16)), c(int(h[2:4], 16)), c(int(h[4:6], 16)), 1.0)

def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)

def merge_by_color():
    groups = {}
    for o in list(bpy.context.scene.objects):
        if o.type != "MESH": continue
        groups.setdefault(o.get("hex"), []).append(o)
    out = []
    for hexc, objs in groups.items():
        label = objs[0].get("label")
        if len(objs) > 1:
            bm = bmesh.new()
            for o in objs:
                tmp = o.data.copy(); tmp.transform(o.matrix_world); bm.from_mesh(tmp); bpy.data.meshes.remove(tmp)
            for o in objs[1:]: bpy.data.objects.remove(o, do_unlink=True)
            keep = objs[0]; keep.matrix_world = Matrix.Identity(4); bm.to_mesh(keep.data); bm.free()
        else:
            keep = objs[0]
        keep.name = "%s__%s" % (label, hexc); keep.data.name = keep.name
        out.append(keep)
    return out

def recenter(objs):
    pts = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
    cx = (min(p.x for p in pts) + max(p.x for p in pts)) / 2; cy = (min(p.y for p in pts) + max(p.y for p in pts)) / 2
    zmin = min(p.z for p in pts)
    for o in objs:
        o.data.transform(Matrix.Translation((-cx, -cy, -zmin))); o.data.update()
    pts = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
    return [round(min(p[i] for p in pts), 2) for i in range(3)], [round(max(p[i] for p in pts), 2) for i in range(3)]

def export_fbx(path):
    # memes reglages que scripts/blender_lib.export (axes et unites par defaut, apply_unit_scale)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.fbx(filepath=path, use_selection=True, apply_unit_scale=True, mesh_smooth_type="FACE", add_leaf_bones=False, bake_anim=False)

def tris_of(objs):
    return sum(len(p.vertices) - 2 for o in objs for p in o.data.polygons)

def render(path, mn, mx, ground=True):
    """Rendu de controle EEVEE : soleil chaud + ciel bleute, fond clair uni, vues 3/4 haut et dessus (640 px)."""
    scene = bpy.context.scene
    for o in list(scene.objects):
        if o.type != "MESH": continue
        h = o.name.split("__")[-1][:6]
        m = bpy.data.materials.new(o.name); m.use_nodes = True
        bsdf = m.node_tree.nodes.get("Principled BSDF")
        bsdf.inputs["Base Color"].default_value = _hex_lin(h); bsdf.inputs["Roughness"].default_value = 0.85
        if h in (WATER, WATER_L, ICE): bsdf.inputs["Roughness"].default_value = 0.35
        o.data.materials.append(m)
    scene.render.engine = "BLENDER_EEVEE"
    if os.environ.get("RENDER") == "quick":  # iteration rapide : Workbench (couleurs plates + ombres), le rendu final reste EEVEE
        scene.render.engine = "BLENDER_WORKBENCH"
        sh = scene.display.shading; sh.light = "STUDIO"; sh.studio_light = "outdoor.sl"; sh.color_type = "MATERIAL"
        sh.show_shadows = True; sh.shadow_intensity = 0.3; sh.show_cavity = True; sh.cavity_type = "WORLD"
        for o in scene.objects:
            for m in (o.data.materials if o.type == "MESH" else []):
                m.diffuse_color = _hex_lin(o.name.split("__")[-1][:6])
    try:
        scene.eevee.taa_render_samples = 8; scene.eevee.use_shadows = True
    except Exception: pass
    scene.view_settings.view_transform = "Standard"; scene.view_settings.look = "None"
    scene.view_settings.exposure = 0.0
    w = bpy.data.worlds.new("W"); w.use_nodes = True
    bg = w.node_tree.nodes.get("Background"); bg.inputs[0].default_value = (0.62, 0.72, 0.88, 1); bg.inputs[1].default_value = 1.0
    scene.world = w
    ld = bpy.data.lights.new("Soleil", "SUN"); ld.energy = 3.2; ld.color = (1.0, 0.94, 0.84); ld.angle = math.radians(8)
    sun = bpy.data.objects.new("Soleil", ld); scene.collection.objects.link(sun)
    sun.rotation_euler = Euler((math.radians(40), math.radians(18), math.radians(25)))
    tmp = [sun]
    if ground:
        bm = bmesh.new(); bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=300)
        bmesh.ops.translate(bm, verts=bm.verts, vec=(0, 0, -0.01)); g = _link("SolApercu", "EDE8DE", bm)
        gm = bpy.data.materials.new("sol"); gm.use_nodes = True
        gm.node_tree.nodes.get("Principled BSDF").inputs["Base Color"].default_value = _hex_lin("D9D3C7")
        g.data.materials.append(gm); tmp.append(g)
    cd = bpy.data.cameras.new("Cam"); cam = bpy.data.objects.new("Cam", cd); scene.collection.objects.link(cam); scene.camera = cam
    cd.type = "ORTHO"; cd.clip_end = 2000; tmp.append(cam)
    scene.render.resolution_x = 640; scene.render.resolution_y = 640
    sx, sy, sz = mx[0] - mn[0], mx[1] - mn[1], mx[2] - mn[2]
    tgt = Vector(((mn[0] + mx[0]) / 2, (mn[1] + mx[1]) / 2, sz * 0.42))
    files = []
    for nm, dirv, scale in (("3q", (0.62, -1.0, 0.95), max(math.hypot(sx, sy) * 0.95, sz * 1.25, 1.0) * 1.1),
                            ("top", (0.0, -0.0001, 1.0), max(sx, sy, 1.0) * 1.15)):
        d = Vector(dirv).normalized(); cam.location = tgt + d * 500
        cam.rotation_euler = (tgt - cam.location).to_track_quat("-Z", "Y").to_euler()
        cd.ortho_scale = scale
        fp = path + "_" + nm + ".png"; scene.render.filepath = fp; bpy.ops.render.render(write_still=True); files.append(fp)
    for o in tmp: bpy.data.objects.remove(o, do_unlink=True)
    return files

def model(mid, family="Decor", kind=None, biome=None, target=None, level=None, meta=None):
    """Decorateur : construit, fusionne par couleur, recentre, exporte, rend et inscrit au manifest."""
    def deco(fn):
        if ONLY and mid not in ONLY and not any(mid.startswith(p.rstrip("*")) for p in ONLY if p.endswith("*")):
            return fn
        _COUNT[0] += 1
        if SHARD:
            i, n = (int(v) for v in SHARD.split("/"))
            if (_COUNT[0] - 1) % n != i: return fn
        reset(); fn()
        objs = merge_by_color()
        mn, mx = recenter(objs)
        export_fbx(os.path.join(OUT, mid + ".fbx"))
        e = {"parts": len(objs), "tris": tris_of(objs), "height": round(mx[2] - mn[2], 2), "min": mn, "max": mx,
             "family": family, "names": sorted(o.name for o in objs)}
        if kind: e["kind"] = kind
        if biome: e["biome"] = biome
        if target: e["target_h"] = target
        if level: e["level"] = level
        if meta: e.update(meta)
        if kind == "Pen":
            # place libre pour l'animal : aucun sommet a plus de 0,3 stud au-dessus du plancher (et sous 4,5) dans le disque central de rayon 2,6
            e["center_blocked"] = sum(1 for o in objs for v in o.data.vertices
                                      if v.co.x * v.co.x + v.co.y * v.co.y < 2.6 * 2.6 and 1.8 < v.co.z < 4.5)
        M[mid] = e
        lim = {"Decor": 8, "Structure": 2000, "Icon": 60}.get(family, 2000)
        flag = "  !!! TROP DE PIECES" if e["parts"] > lim else ""
        print("%-28s %-9s parts=%2d tris=%5d size=%.1fx%.1fx%.1f%s" % (mid, family, e["parts"], e["tris"], mx[0] - mn[0], mx[1] - mn[1], e["height"], flag), flush=True)
        if PREVIEW: render(os.path.join(PREVIEW, mid), mn, mx)
        return fn
    return deco

def finish(lot):
    if SHARD:
        json.dump(M, open(os.path.join(OUT, ".shard_%s_%s.json" % (lot, SHARD.split("/")[0])), "w"), indent=1); return
    p = os.path.join(OUT, "manifest_%s.json" % lot)
    old = {}
    if os.path.exists(p):
        try: old = json.load(open(p))
        except Exception: old = {}
    old.update(M)
    old.pop("kinds", None)
    out = dict(sorted(old.items()))
    kinds = {v["kind"]: {"model": k, "target_h": v.get("target_h"), "biome": v.get("biome"), "height": v["height"]}
             for k, v in out.items() if k.startswith("decor_") and v.get("kind")}
    if kinds: out["kinds"] = dict(sorted(kinds.items()))  # table des decors de course (Scenery.Kinds -> modele)
    json.dump(out, open(p, "w"), indent=1)
    print("manifest", p, len(old), "modeles")


# ---------------- batiments (s=1 : ~8 a 10 studs de large ; reutilises en petit dans les enclos) ----------------
def _win(x, y, z, w, h, frame=WHITE, glass="4A6F8F", face=-1, depth=0.12):
    """Fenetre plaquee sur une facade perpendiculaire a Y (face=-1 : facade avant)."""
    boxb("Cadre", frame, x, y + face * depth * 0.5, z, w + 0.16, depth, h + 0.16, bev=0.2)
    boxb("Vitre", glass, x, y + face * depth, z + 0.08, w, depth, h - 0.08, bev=0.1)

def shelter(x, y, s=1.0, z=0.0, wall=WOOD_L, roof=ROOF_D, rotz=0.0):
    """Abri d'enclos a toit sombre (planche zoo) : murs de planches, porte sombre en facade (-Y), toit a deux pans."""
    w, d, h = 3.0 * s, 2.6 * s, 1.9 * s
    boxb("Socle", STONE_D, x, y, z, w + 0.3 * s, d + 0.3 * s, 0.25 * s, bev=0.2)
    boxb("Murs", wall, x, y, z + 0.25 * s, w, d, h, bev=0.06)
    for k in (-1, 1):
        boxb("Poteau", WOOD_D, x + k * (w / 2 - 0.05 * s), y - d / 2 + 0.05 * s, z + 0.25 * s, 0.32 * s, 0.32 * s, h, bev=0.2)
        boxb("Poteau", WOOD_D, x + k * (w / 2 - 0.05 * s), y + d / 2 - 0.05 * s, z + 0.25 * s, 0.32 * s, 0.32 * s, h, bev=0.2)
    for k in (-1, 1):
        tri_wall("Pignon", wall, x, y + k * (d / 2 - 0.06 * s), z + 0.25 * s + h, w, 1.1 * s, 0.12 * s)
    boxb("Porte", ROOF_DD, x, y - d / 2 - 0.02 * s, z + 0.25 * s, 1.1 * s, 0.12 * s, 1.35 * s, bev=0.1)
    boxb("Linteau", WOOD_D, x, y - d / 2 - 0.06 * s, z + 0.25 * s + 1.35 * s, 1.4 * s, 0.16 * s, 0.22 * s, bev=0.2)
    gable("Toit", roof, x, y, z + 0.25 * s + h - 0.05 * s, w + 0.2 * s, d, 1.15 * s, over=0.3 * s, thick=0.24 * s)

def barn(x, y, s=1.0, z=0.0):
    """Grange rouge : corps rouge, chainage blanc, grande porte en X, toit sombre a deux pans, lucarne."""
    w, d, h = 7.0 * s, 6.0 * s, 4.2 * s
    boxb("Socle", STONE_D, x, y, z, w + 0.4 * s, d + 0.4 * s, 0.35 * s, bev=0.2)
    boxb("Murs", RED, x, y, z + 0.35 * s, w, d, h, bev=0.04)
    for k in (-1, 1):
        tri_wall("Pignon", RED, x, y + k * (d / 2 - 0.08 * s), z + 0.35 * s + h, w, 2.6 * s, 0.16 * s)
        for kk in (-1, 1):
            boxb("Chainage", WHITE, x + kk * (w / 2), y + k * (d / 2), z + 0.35 * s, 0.4 * s, 0.4 * s, h, bev=0.2)
    zf = z + 0.35 * s; yf = y - d / 2 - 0.08 * s
    boxb("Porte", RED_D, x, yf, zf, 3.0 * s, 0.14 * s, 3.0 * s, bev=0.1)
    for k in (-1, 1):
        boxb("Chainage", WHITE, x + k * 1.55 * s, yf - 0.05 * s, zf, 0.25 * s, 0.18 * s, 3.1 * s, bev=0.2)
    beam("Chainage", WHITE, (x - 1.35 * s, yf - 0.12 * s, zf + 0.2 * s), (x + 1.35 * s, yf - 0.12 * s, zf + 2.8 * s), 0.22 * s, 0.1 * s)
    beam("Chainage", WHITE, (x + 1.35 * s, yf - 0.12 * s, zf + 0.2 * s), (x - 1.35 * s, yf - 0.12 * s, zf + 2.8 * s), 0.22 * s, 0.1 * s)
    boxb("Chainage", WHITE, x, yf - 0.05 * s, zf + 3.0 * s, 3.4 * s, 0.18 * s, 0.25 * s, bev=0.2)
    boxb("Lucarne", WHITE, x, yf - 0.02 * s, zf + h + 0.55 * s, 1.3 * s, 0.14 * s, 1.1 * s, bev=0.2)
    boxb("Vitre", BLACK, x, yf - 0.08 * s, zf + h + 0.68 * s, 0.9 * s, 0.1 * s, 0.75 * s, bev=0.1)
    gable("Toit", ROOF_D, x, y, z + 0.35 * s + h - 0.08 * s, w + 0.2 * s, d, 2.7 * s, over=0.45 * s, thick=0.3 * s)

def windmill(x, y, s=1.0, z=0.0, rot=0.35):
    """Eolienne de ferme en bois : pylone a 4 pieds entretoise, plateforme, roue a pales, gouvernail."""
    H = 8.0 * s; b = 1.6 * s; t = 0.45 * s
    for kx in (-1, 1):
        for ky in (-1, 1):
            beam("Pylone", WOOD, (x + kx * b, y + ky * b, z), (x + kx * t, y + ky * t, z + H), 0.3 * s)
    for zz in (0.3, 0.6):
        f = b + (t - b) * zz; ze = z + H * zz
        for k in (-1, 1):
            boxb("Entretoise", WOOD_D, x, y + k * f, ze, 2 * f + 0.2 * s, 0.18 * s, 0.22 * s, bev=0.2)
            boxb("Entretoise", WOOD_D, x + k * f, y, ze, 0.18 * s, 2 * f + 0.2 * s, 0.22 * s, bev=0.2)
    boxb("Plateforme", WOOD_D, x, y, z + H, 1.4 * s, 1.4 * s, 0.25 * s, bev=0.2)
    hub = Vector((x, y - 0.9 * s, z + H + 0.9 * s))
    boxb("Nacelle", METAL_D, x, y, z + H + 0.25 * s, 0.7 * s, 1.6 * s, 0.7 * s, bev=0.25)
    beam("Gouvernail", WOOD_L, (x, y + 0.6 * s, z + H + 0.6 * s), (x, y + 2.6 * s, z + H + 0.9 * s), 0.12 * s, 1.0 * s)
    for k in range(8):
        a = rot + k * math.pi / 4
        d = Vector((math.cos(a), 0, math.sin(a)))
        beam("Pale", WOOD_L if k % 2 == 0 else CREAM, hub + d * 0.3 * s, hub + d * 2.4 * s, 0.55 * s, 0.08 * s)
    cyl("Moyeu", RED, tuple(hub), 0.35 * s, 0.3 * s, sides=8, rot=(math.pi / 2, 0, 0))

def watchtower(x, y, s=1.0, z=0.0):
    """Tour de guet : 4 pieds, croix de saint Andre, plateforme avec garde-corps, toit en pyramide sombre."""
    H = 6.0 * s; b = 1.5 * s
    for kx in (-1, 1):
        for ky in (-1, 1):
            beam("Pied", WOOD, (x + kx * b * 1.1, y + ky * b * 1.1, z), (x + kx * b, y + ky * b, z + H + 1.6 * s), 0.38 * s)
    for k in (-1, 1):
        beam("Croix", WOOD_D, (x - b, y + k * b, z + 0.4 * s), (x + b, y + k * b, z + H - 0.4 * s), 0.2 * s)
        beam("Croix", WOOD_D, (x + b, y + k * b, z + 0.4 * s), (x - b, y + k * b, z + H - 0.4 * s), 0.2 * s)
        beam("Croix", WOOD_D, (x + k * b, y - b, z + 0.4 * s), (x + k * b, y + b, z + H - 0.4 * s), 0.2 * s)
        beam("Croix", WOOD_D, (x + k * b, y + b, z + 0.4 * s), (x + k * b, y - b, z + H - 0.4 * s), 0.2 * s)
    boxb("Plancher", WOOD_D, x, y, z + H, 2 * b + 1.0 * s, 2 * b + 1.0 * s, 0.3 * s, bev=0.15)
    for k in (-1, 1):
        boxb("GardeCorps", WOOD_L, x, y + k * (b + 0.4 * s), z + H + 0.3 * s, 2 * b + 0.9 * s, 0.14 * s, 0.9 * s, bev=0.15)
        boxb("GardeCorps", WOOD_L, x + k * (b + 0.4 * s), y, z + H + 0.3 * s, 0.14 * s, 2 * b + 0.9 * s, 0.9 * s, bev=0.15)
    r = (2 * b + 1.6 * s) * 0.72
    cone("Toit", ROOF_D, (x, y, z + H + 1.6 * s + 0.8 * s), r, 1.6 * s, sides=4, rot=(0, 0, math.pi / 4))
    for k in (-1, 1):
        boxb("Echelle", WOOD_L, x + k * 0.38 * s, y - b - 0.25 * s, z, 0.12 * s, 0.12 * s, H, bev=0.1)
    for zz in range(1, 9):
        boxb("Echelle", WOOD_L, x, y - b - 0.25 * s, z + zz * H / 9, 0.8 * s, 0.1 * s, 0.1 * s, bev=0.1)

def lighthouse(x, y, s=1.0, z=0.0):
    """Phare a bandes rouges et blanches sur socle de pierre, lanterne vitree, galerie, coupole rouge."""
    rock("Socle", ROCK, (x, y, z), (5.0 * s, 4.6 * s, 1.4 * s), seed=5, jit=0.08)
    H = 7.0 * s; n = 5
    for i in range(n):
        r0 = 1.5 * s - 0.35 * s * i / n; r1 = 1.5 * s - 0.35 * s * (i + 1) / n
        cyl("Tour", RED if i % 2 == 0 else WHITE, (x, y, z + 1.1 * s + (i + 0.5) * H / n), r0, H / n, sides=10, r2=r1, bev=0.0)
    zt = z + 1.1 * s + H
    cyl("Galerie", ROOF_D, (x, y, zt + 0.12 * s), 1.6 * s, 0.25 * s, sides=10, bev=0.1)
    cyl("Lanterne", "FFE79A", (x, y, zt + 0.25 * s + 0.6 * s), 0.85 * s, 1.2 * s, sides=8, bev=0.0)
    for k in range(4):
        a = k * math.pi / 2 + math.pi / 8
        boxb("Montant", ROOF_D, x + math.cos(a) * 0.85 * s, y + math.sin(a) * 0.85 * s, zt + 0.25 * s, 0.14 * s, 0.14 * s, 1.2 * s, bev=0.1)
    cone("Coupole", RED, (x, y, zt + 1.45 * s + 0.45 * s), 1.1 * s, 0.9 * s, sides=8)
    _win(x, y - 1.3 * s, z + 3.4 * s, 0.5 * s, 0.7 * s, frame=ROOF_D, glass="4A6F8F", depth=0.14 * s)
    boxb("Porte", ROOF_DD, x, y - 1.42 * s, z + 1.1 * s, 0.8 * s, 0.2 * s, 1.3 * s, bev=0.1)

def ruin_arch(x, y, s=1.0, z=0.0, c1=STONE, c2=STONE_D, moss=MOSS):
    """Arche de ruines : deux piliers de blocs irreguliers, linteau, mousse, blocs tombes."""
    for k in (-1, 1):
        for i in range(5):
            jx = 0.12 * s * ((i * 7 + (k + 1)) % 3 - 1)
            boxb("Pierre", c1 if (i + (k > 0)) % 2 == 0 else c2, x + k * 2.4 * s + jx, y, z + i * 1.0 * s, 1.5 * s - 0.08 * s * (i % 2), 1.4 * s, 1.0 * s, bev=0.12)
    boxb("Pierre", c1, x, y, z + 5.0 * s, 6.6 * s, 1.5 * s, 1.0 * s, bev=0.12)
    boxb("Pierre", c2, x - 1.2 * s, y, z + 6.0 * s, 3.2 * s, 1.3 * s, 0.8 * s, bev=0.12)
    boxb("Mousse", moss, x - 1.0 * s, y - 0.1 * s, z + 6.8 * s, 2.4 * s, 1.1 * s, 0.25 * s, bev=0.3)
    boxb("Mousse", moss, x + 2.4 * s, y - 0.75 * s, z + 3.3 * s, 0.9 * s, 0.2 * s, 1.4 * s, bev=0.3)
    boxb("Pierre", c2, x + 3.9 * s, y - 1.2 * s, z, 1.2 * s, 1.0 * s, 0.8 * s, rot=(0, 0, 0.4), bev=0.15)
    boxb("Mousse", moss, x - 2.4 * s, y - 0.75 * s, z, 1.2 * s, 0.25 * s, 0.9 * s, bev=0.3)

def temple(x, y, s=1.0, z=0.0, c1=STONE, c2=STONE_D):
    """Temple antique : emmarchement, 4 colonnes en facade et 2 a l'arriere, architrave, fronton."""
    boxb("Marche", c2, x, y, z, 9.0 * s, 6.4 * s, 0.4 * s, bev=0.12)
    boxb("Marche", c1, x, y + 0.2 * s, z + 0.4 * s, 8.2 * s, 5.8 * s, 0.4 * s, bev=0.12)
    boxb("Marche", c2, x, y + 0.4 * s, z + 0.8 * s, 7.4 * s, 5.2 * s, 0.4 * s, bev=0.12)
    for i in range(4):
        cx = x + (-2.7 + i * 1.8) * s
        for yy in (-1.8, 2.6):
            if yy > 0 and i in (1, 2): continue
            column(cx, y + yy * s, s * 0.9, z=z + 1.2 * s, h=3.6, c1=c1, c2=c2)
    boxb("Cella", c2, x, y + 1.0 * s, z + 1.2 * s, 3.4 * s, 2.6 * s, 3.3 * s, bev=0.06)
    boxb("Porte", ROOF_DD, x, y - 0.32 * s, z + 1.2 * s, 1.2 * s, 0.1 * s, 2.0 * s, bev=0.1)
    zt = z + 1.2 * s + 0.36 * s + 3.6 * 0.9 * s + 0.4 * s
    boxb("Architrave", c1, x, y + 0.4 * s, zt, 7.6 * s, 5.4 * s, 0.6 * s, bev=0.1)
    gable("Toit", "C9714A", x, y + 0.4 * s, zt + 0.6 * s, 7.2 * s, 5.0 * s, 1.2 * s, over=0.35 * s, thick=0.28 * s)
    tri_wall("Fronton", c1, x, y + 0.4 * s - 2.5 * s, zt + 0.6 * s, 7.2 * s, 1.2 * s, 0.25 * s)

def pyramid(x, y, s=1.0, z=0.0):
    """Pyramide a degres en gres, porte sombre, escalier central."""
    for i in range(6):
        w = (9.0 - i * 1.4) * s
        boxb("Gres", SAND if i % 2 == 0 else SAND_D, x, y, z + i * 0.9 * s, w, w, 0.9 * s, bev=0.08)
    boxb("Sommet", "D9A84E", x, y, z + 5.4 * s, 1.0 * s, 1.0 * s, 0.7 * s, bev=0.2)
    for i in range(5):
        boxb("Escalier", SAND_L, x, y - (4.5 - i * 0.7) * s + 0.25 * s, z + i * 0.9 * s, 1.6 * s, 0.6 * s, 0.9 * s, bev=0.1)
    boxb("Porte", ROOF_DD, x, y - 2.35 * s, z + 2.7 * s, 1.0 * s, 0.4 * s, 1.1 * s, bev=0.1)

def market_stall(x, y, s=1.0, z=0.0, c1=RED, c2=WHITE):
    """Etal de marche : comptoir en bois, 4 poteaux, auvent a rayures, cageots de fruits."""
    boxb("Comptoir", WOOD, x, y, z, 4.4 * s, 1.6 * s, 1.2 * s, bev=0.1)
    boxb("Plateau", WOOD_L, x, y - 0.1 * s, z + 1.2 * s, 4.6 * s, 1.9 * s, 0.18 * s, bev=0.2)
    for kx in (-1, 1):
        for ky in (-1, 1):
            boxb("Poteau", WOOD_D, x + kx * 2.15 * s, y + ky * 0.8 * s, z, 0.25 * s, 0.25 * s, 3.2 * s + (0.4 * s if ky > 0 else 0), bev=0.2)
    n = 7; wv = 5.0 * s / n
    for i in range(n):
        xx = x - 2.5 * s + (i + 0.5) * wv
        box("Auvent", c1 if i % 2 == 0 else c2, (xx, y - 0.25 * s, z + 3.5 * s), (wv, 2.6 * s, 0.16 * s), rot=(-0.28, 0, 0), bev=0.15)
        box("Auvent", c1 if i % 2 == 0 else c2, (xx, y - 1.53 * s, z + 3.0 * s), (wv, 0.12 * s, 0.5 * s), bev=0.15)
    for i, c in enumerate((ORANGE, RED, "8FC23E")):
        crate(x + (-1.4 + i * 1.4) * s, y - 0.2 * s, s * 0.8, z=z + 1.38 * s)
        boxb("Fruits", c, x + (-1.4 + i * 1.4) * s, y - 0.2 * s, z + 1.38 * s + 0.8 * s, 0.7 * s, 0.7 * s, 0.22 * s, bev=0.4)

def saloon(x, y, s=1.0, z=0.0):
    """Saloon / ranch : facade a fronton plat (fausse facade), porche couvert, panneau a etoile, fenetres."""
    w, d, h = 7.0 * s, 5.5 * s, 3.4 * s
    boxb("Plancher", WOOD_D, x, y - 0.8 * s, z, w + 0.6 * s, d + 1.6 * s, 0.4 * s, bev=0.15)
    boxb("Murs", WOOD_L, x, y, z + 0.4 * s, w, d, h, bev=0.04)
    for i in range(6):
        boxb("Planche", WOOD, x, y - d / 2 - 0.02 * s, z + 0.4 * s + 0.3 * s + i * 0.55 * s, w - 0.1 * s, 0.06 * s, 0.08 * s, bev=0.0)
    boxb("Facade", WOOD_L, x, y - d / 2 + 0.1 * s, z + 0.4 * s + h, w, 0.25 * s, 1.6 * s, bev=0.08)
    boxb("Corniche", WOOD_D, x, y - d / 2 + 0.05 * s, z + 0.4 * s + h + 1.6 * s, w + 0.3 * s, 0.4 * s, 0.25 * s, bev=0.2)
    boxb("Enseigne", "D9A441", x, y - d / 2 - 0.08 * s, z + 0.4 * s + h + 0.2 * s, 3.2 * s, 0.12 * s, 1.1 * s, bev=0.15)
    poly("Etoile", RED, [(math.cos(a) * (0.42 if k % 2 == 0 else 0.18) * s, math.sin(a) * (0.42 if k % 2 == 0 else 0.18) * s + 0.5 * s)
                          for k, a in enumerate([math.pi / 2 + i * math.pi / 5 for i in range(10)])], 0, 0.08 * s,
         loc=(x, y - d / 2 - 0.18 * s, z + 0.4 * s + h + 0.25 * s))
    gable("Toit", WOOD_D, x, y + 0.3 * s, z + 0.4 * s + h - 0.1 * s, w, d - 0.6 * s, 1.0 * s, over=0.25 * s, thick=0.22 * s)
    boxb("Porche", WOOD_D, x, y - d / 2 - 0.9 * s, z + 0.4 * s + 2.5 * s, w + 0.4 * s, 1.9 * s, 0.2 * s, bev=0.15)
    for k in (-1, -0.33, 0.33, 1):
        boxb("Poteau", WOOD_D, x + k * (w / 2), y - d / 2 - 1.7 * s, z + 0.4 * s, 0.25 * s, 0.25 * s, 2.5 * s, bev=0.2)
    boxb("Porte", ROOF_DD, x, y - d / 2 - 0.03 * s, z + 0.4 * s, 1.3 * s, 0.1 * s, 1.9 * s, bev=0.1)
    for k in (-1, 1):
        _win(x + k * 2.2 * s, y - d / 2 - 0.02 * s, z + 1.4 * s, 1.0 * s, 1.0 * s, frame=WOOD_D, depth=0.1 * s)

def rock_arch(x, y, s=1.0, z=0.0, c1=RROCK, c2=RROCK_D, c3=RROCK_L):
    """Arche de roche du desert (blocs voxel empiles)."""
    for k in (-1, 1):
        boxb("Roche", c1, x + k * 2.2 * s, y, z, 1.8 * s, 1.6 * s, 2.0 * s, bev=0.15)
        boxb("RocheSombre", c2, x + k * 2.0 * s, y + 0.1 * s, z + 2.0 * s, 1.5 * s, 1.4 * s, 1.6 * s, bev=0.15)
    boxb("Roche", c1, x, y, z + 3.6 * s, 5.8 * s, 1.6 * s, 1.1 * s, bev=0.15)
    boxb("RocheClaire", c3, x + 0.6 * s, y - 0.1 * s, z + 4.7 * s, 3.2 * s, 1.2 * s, 0.6 * s, bev=0.15)
    boxb("RocheClaire", c3, x - 2.3 * s, y - 0.9 * s, z, 0.8 * s, 0.6 * s, 0.6 * s, bev=0.15)

def cave_rock(x, y, s=1.0, z=0.0, falls=True, c1=ROCK, c2=ROCK_D, c3=ROCK_L):
    """Rocher-grotte en blocs gris avec cascade (falls) qui tombe dans une vasque devant."""
    boxb("Rocher", c1, x, y, z, 4.4 * s, 2.6 * s, 2.4 * s, bev=0.12)
    boxb("RocherSombre", c2, x - 0.9 * s, y + 0.2 * s, z + 2.4 * s, 2.4 * s, 2.0 * s, 1.6 * s, bev=0.12)
    boxb("RocherClair", c3, x + 1.2 * s, y + 0.3 * s, z + 2.4 * s, 1.6 * s, 1.6 * s, 1.0 * s, bev=0.12)
    boxb("Grotte", ROOF_DD, x - 1.0 * s, y - 1.25 * s, z, 1.3 * s, 0.2 * s, 1.5 * s, bev=0.15)
    if falls:
        boxb("Cascade", WATER_L, x + 0.9 * s, y - 1.25 * s, z + 0.3 * s, 1.1 * s, 0.25 * s, 3.4 * s, bev=0.2)
        boxb("Cascade", WATER, x + 0.9 * s, y - 1.38 * s, z + 0.3 * s, 0.55 * s, 0.1 * s, 3.2 * s, bev=0.2)
        boxb("Ecume", WHITE, x + 0.9 * s, y - 1.55 * s, z, 1.5 * s, 0.6 * s, 0.4 * s, bev=0.4)

def stone_lantern(x, y, s=1.0, z=0.0):
    boxb("Lanterne", STONE_D, x, y, z, 0.7 * s, 0.7 * s, 0.25 * s, bev=0.2)
    boxb("Lanterne", STONE, x, y, z + 0.25 * s, 0.3 * s, 0.3 * s, 0.9 * s, bev=0.2)
    boxb("Feu", "FFD36B", x, y, z + 1.15 * s, 0.45 * s, 0.45 * s, 0.4 * s, bev=0.2)
    cone("Lanterne", STONE_D, (x, y, z + 1.55 * s + 0.2 * s), 0.55 * s, 0.4 * s, sides=4, rot=(0, 0, math.pi / 4))

def ice_block(x, y, sx, sy, sz, z=0.0, rot=0.0):
    boxb("Glace", ICE, x, y, z, sx, sy, sz, rot=(0, 0, rot), bev=0.2)
    boxb("Neige", SNOW, x, y, z + sz, sx * 0.9, sy * 0.9, 0.22, rot=(0, 0, rot), bev=0.4)

def broadleaf(x, y, s=1.0, z=0.0, c1=LEAF, c2=LEAF_L):
    """Feuillu rond voxel (planche : arbre vert)."""
    beam("Tronc", TRUNK, (x, y, z), (x, y, z + 2.4 * s), 0.6 * s)
    _clump("Feuillage", c1, c2, x, y, z + 2.0 * s, 3.0 * s, 3.0 * s, 2.0 * s)
    boxb("Feuillage", c1, x - 1.0 * s, y + 0.3 * s, z + 2.4 * s, 1.6 * s, 1.8 * s, 1.3 * s, bev=0.35)
