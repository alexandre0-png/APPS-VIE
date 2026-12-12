# Wild Rush (Jeu 2) : icones d'interface rendues avec Blender (lot art4). Rendu brut RGBA (2x la taille finale) dans
# art/out/preview/icones/raw/<nom>.png ; v5_icones_post.py ajoute contour + ombre et ecrit art/out/icones/<nom>.png.
# Usage : /tmp/bpyenv/bin/python blender/v5_icones.py [nom ...]
import sys, os, math, json
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from v5_kit_icones import *  # noqa
from mathutils import Vector

RAW = os.path.join(HERE, "..", "art", "out", "preview", "icones", "raw")
ICONS = {}
FONT = "/usr/share/fonts/opentype/inter/Inter-ExtraBold.otf"
if not os.path.exists(FONT):
    FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
PI = math.pi
FRONT = (0.22, -1.0, 0.22)  # vue presque de face (objets plats)
TQ = (0.42, -1.0, 0.5)  # vue trois-quarts haute


def icon(size=256, view=TQ, aspect=1.0, margin=0.16, group="menu"):
    def deco(fn):
        ICONS[fn.__name__] = dict(fn=fn, size=size, view=view, aspect=aspect, margin=margin, group=group)
        return fn
    return deco


# ======================= MONNAIES ET RECOMPENSES =======================
@icon(view=(0.3, -1.0, 0.18), group="recompense")
def piece():
    rot = (PI / 2, 0, 0)
    cyl("FFBE2E", (0, 0, 0), 1.0, 0.26, rot, v=64, bevel=0.08, **GOLD)
    cyl("FFD24A", (0, -0.12, 0), 0.8, 0.06, rot, v=64, bevel=0.02, **GOLD)
    lathe("FFD54A", [(0.0, -0.14), (0.86, -0.14), (0.86, -0.15), (0.0, -0.15)], rot=(PI / 2, 0, 0), v=64, **GOLD)
    torus("FFE27A", (0, -0.13, 0), 0.9, 0.06, (PI / 2, 0, 0), maj=64, **GOLD)
    # embleme : etoile en relief
    poly("FFE27A", star_pts(5, 0.5, 0.23), 0.1, (0, -0.16, 0.0), bevel=0.03, **GOLD)


@icon(view=FRONT, group="recompense")
def etoile():
    poly("FFC928", star_pts(5, 1.0, 0.5), 0.42, bevel=0.14, seg=5, rough=0.3, coat=0.6)
    poly("FFE98A", star_pts(5, 0.55, 0.28), 0.1, (0, -0.24, 0.02), bevel=0.04, rough=0.3)
    # reflets
    sph("FFFFFF", (-0.25, -0.33, 0.28), 0.07, (1.3, 0.5, 0.8), emit=1.0)


@icon(view=(0.25, -1.0, 0.55), group="recompense")
def gemme():
    # gemme taillee : couronne plate + pavillon pointu, facettes nettes
    n = 8
    lathe("E8324A", [(0.0, -0.95), (1.0, 0.0), (1.0, 0.12), (0.62, 0.5), (0.0, 0.5)], v=n, rough=0.12, coat=1.0, spec=1.0)
    lathe("FF7A8C", [(0.0, 0.49), (0.6, 0.49), (0.6, 0.52), (0.0, 0.52)], loc=(0, 0, 0.0), v=n, rough=0.1, coat=1.0, emit=0.15)
    sph("FFFFFF", (-0.3, -0.55, 0.3), 0.08, (1.2, 0.5, 0.8), emit=1.5)


@icon(view=(0.3, -1.0, 0.35), group="recompense")
def couronne():
    g = dict(GOLD)
    # bandeau
    lathe("FFBE2E", [(0.95, 0.0), (1.0, 0.05), (1.0, 0.42), (0.95, 0.47), (0.85, 0.47), (0.85, 0.0)], v=56, **g)
    # pointes (triangles courbes tout autour) + perles
    for i in range(8):
        a = -PI / 2 + 2 * PI * i / 8
        x, y = math.cos(a) * 0.975, math.sin(a) * 0.975
        poly("FFBE2E", [(-0.36, 0.0), (0.36, 0.0), (0.0, 0.62)], 0.1, (x, y, 0.42), (0, 0, a + PI / 2), bevel=0.035, **g)
        sph("FFE27A", (math.cos(a) * 0.98, math.sin(a) * 0.98, 1.08), 0.1, **g)
    # pierres
    sph("E8324A", (0, -1.0, 0.24), 0.14, (1, 0.6, 1), rough=0.1, coat=1.0)
    sph("3FA9F5", (-0.62, -0.8, 0.24), 0.1, (1, 0.6, 1), rough=0.1, coat=1.0)
    sph("3FC56B", (0.62, -0.8, 0.24), 0.1, (1, 0.6, 1), rough=0.1, coat=1.0)


@icon(view=(0.3, -1.0, 0.3), group="recompense")
def trophee():
    g = dict(GOLD)
    lathe("FFBE2E", [(0.0, 1.0), (0.75, 1.0), (0.78, 1.08), (0.72, 1.1), (0.68, 0.7), (0.5, 0.35), (0.2, 0.18), (0.12, 0.05), (0.12, -0.3), (0.0, -0.3)], v=48, **g)
    lathe("8A4A1E", [(0.0, -0.95), (0.62, -0.95), (0.62, -0.62), (0.5, -0.62), (0.5, -0.5), (0.0, -0.5)], v=4, rot=(0, 0, PI / 4), rough=0.45)
    lathe("FFBE2E", [(0.0, -0.52), (0.36, -0.52), (0.28, -0.32), (0.0, -0.32)], v=48, **g)
    for k in (-1, 1):
        torus("FFBE2E", (k * 0.78, 0, 0.72), 0.26, 0.06, (PI / 2, 0, 0), arc=(-90, 90) if k > 0 else (90, 270), **g)
    box("FFE27A", (0, -0.62, -0.78), (0.6, 0.04, 0.14), bevel=0.02, **g)
    poly("FFE27A", star_pts(5, 0.22, 0.1), 0.06, (0, -0.62, 0.62), bevel=0.015, **g)


@icon(view=(0.25, -1.0, 0.3), group="recompense")
def cle():
    g = dict(GOLD)
    torus("FFBE2E", (-0.75, 0, 0), 0.42, 0.15, (PI / 2, 0, 0), **g)
    box("FFBE2E", (0.45, 0, 0), (1.6, 0.22, 0.24), bevel=0.06, **g)
    box("FFBE2E", (1.0, 0, -0.3), (0.18, 0.2, 0.4), bevel=0.05, **g)
    box("FFBE2E", (0.65, 0, -0.24), (0.16, 0.2, 0.3), bevel=0.05, **g)
    sph("FFE27A", (-0.75, -0.05, 0), 0.13, (1, 0.6, 1), **g)


def _coffre(ouvert=False):
    bois, bois2, fer = "B5642A", "8A4419", "FFBE2E"
    W, D, H = 2.0, 1.3, 1.0
    box(bois, (0, 0, H / 2), (W, D, H), bevel=0.08, rough=0.55, coat=0.1)
    # planches
    for z in (0.33, 0.66):
        box(bois2, (0, -D / 2 - 0.005, z), (W - 0.1, 0.02, 0.03), bevel=0.008, rough=0.6)
    # bandes metal
    for x in (-0.68, 0.68):
        box(fer, (x, 0, H / 2), (0.16, D + 0.06, H + 0.04), bevel=0.04, **GOLD)
    box(fer, (0, 0, 0.05), (W + 0.06, D + 0.06, 0.12), bevel=0.04, **GOLD)
    # couvercle demi-cylindre, pivote autour de la charniere arriere
    hinge = Vector((0, D / 2, H))
    lid = [cyl(bois, (0, 0, H), D / 2, W, (0, PI / 2, 0), v=24, bevel=0.06, rough=0.55, coat=0.1)]
    for x in (-0.68, 0.68):
        lid.append(cyl(fer, (x, 0, H), D / 2 + 0.03, 0.17, (0, PI / 2, 0), v=24, bevel=0.03, **GOLD))
    for o in lid:
        bpy.ops.object.select_all(action="DESELECT")
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.mesh.bisect(plane_co=(0, 0, H), plane_no=(0, 0, 1), use_fill=True, clear_inner=True)
        bpy.ops.object.mode_set(mode="OBJECT")
        if ouvert:
            o.matrix_world = Matrix.Translation(hinge) @ Matrix.Rotation(-1.95, 4, "X") @ Matrix.Translation(-hinge) @ o.matrix_world
    # serrure
    if not ouvert:
        box(fer, (0, -D / 2 - 0.06, H - 0.02), (0.36, 0.12, 0.42), bevel=0.05, **GOLD)
        sph("3A2410", (0, -D / 2 - 0.125, H - 0.02), 0.06, (1, 0.4, 1.3))
    else:
        box(fer, (0, -D / 2 - 0.06, H - 0.14), (0.36, 0.12, 0.22), bevel=0.04, **GOLD)
        # tresor
        box("3A2410", (0, 0, H - 0.04), (W - 0.16, D - 0.16, 0.06), bevel=0.01)
        import random
        rnd = random.Random(4)
        for i in range(26):
            x = rnd.uniform(-0.8, 0.8)
            y = rnd.uniform(-0.45, 0.45)
            z = H + 0.02 + (0.32 - abs(x) * 0.25 - abs(y) * 0.2) * rnd.uniform(0.6, 1.0)
            cyl("F7C23A", (x, y, z), 0.16, 0.05, (rnd.uniform(-0.5, 0.5), rnd.uniform(-0.5, 0.5), 0), v=24, bevel=0.015, **GOLD)
        lathe("E8324A", [(0.0, -0.18), (0.2, 0.0), (0.2, 0.03), (0.12, 0.1), (0.0, 0.1)], loc=(-0.35, -0.2, H + 0.42), rot=(0.3, 0.2, 0), v=8, rough=0.1, coat=1.0)
        lathe("3FA9F5", [(0.0, -0.15), (0.17, 0.0), (0.17, 0.03), (0.1, 0.09), (0.0, 0.09)], loc=(0.42, -0.15, H + 0.38), rot=(-0.2, 0.3, 0), v=8, rough=0.1, coat=1.0)
        sph("FFF2B0", (0, 0, H + 0.3), 0.55, (1.6, 1.0, 0.5), emit=0.0, rough=1.0) if False else None


@icon(size=512, view=(0.45, -1.0, 0.55), group="recompense")
def coffre_ferme():
    _coffre(False)


@icon(size=512, view=(0.45, -1.0, 0.65), group="recompense")
def coffre_ouvert():
    _coffre(True)


@icon(size=512, view=(0.45, -1.0, 0.7), group="recompense")
def caisse_argent():
    bois, bois2 = "B7773D", "8E5426"
    W, D, H = 1.9, 1.3, 0.9
    box(bois, (0, 0, H / 2), (W, D, H), bevel=0.05, rough=0.6, coat=0.05)
    for z in (0.12, H - 0.12):
        box(bois2, (0, -D / 2 - 0.02, z), (W + 0.02, 0.06, 0.16), bevel=0.03, rough=0.6)
        box(bois2, (0, D / 2 + 0.02, z), (W + 0.02, 0.06, 0.16), bevel=0.03, rough=0.6)
    for x in (-W / 2 + 0.12, W / 2 - 0.12):
        box(bois2, (x, -D / 2 - 0.03, H / 2), (0.16, 0.06, H - 0.1), bevel=0.03, rough=0.6)
    box(bois2, (0, -D / 2 - 0.03, H / 2), (W * 0.95, 0.05, 0.13), (0, math.atan2(H - 0.3, W - 0.4), 0), bevel=0.02, rough=0.6)
    box("3A2410", (0, 0, H - 0.03), (W - 0.12, D - 0.12, 0.05), bevel=0.01)
    # liasses de billets (vert) + bande
    import random
    rnd = random.Random(7)
    for i, (x, y) in enumerate([(-0.5, -0.25), (0.05, -0.28), (0.55, -0.2), (-0.35, 0.25), (0.3, 0.27)]):
        z = H + 0.06 + 0.06 * (i % 2)
        r = rnd.uniform(-0.35, 0.35)
        box("4CB648", (x, y, z), (0.62, 0.32, 0.14), (0, 0, r), bevel=0.02, rough=0.5)
        box("8BE07A", (x, y, z + 0.072), (0.56, 0.27, 0.004), (0, 0, r), bevel=0.0, rough=0.5)
        box("F2E6C2", (x, y, z), (0.1, 0.34, 0.16), (0, 0, r), bevel=0.01, rough=0.5)
    for i in range(10):
        x = rnd.uniform(-0.75, 0.75)
        y = rnd.uniform(-0.45, 0.45)
        cyl("F7C23A", (x, y, H + 0.24 + rnd.uniform(0, 0.08)), 0.15, 0.05, (rnd.uniform(-0.6, 0.6), rnd.uniform(-0.6, 0.6), 0), v=24, bevel=0.015, **GOLD)


@icon(view=(0.25, -1.0, 0.35), group="recompense")
def billet_zoo():
    # ticket rose a encoches, perforation et patte en relief
    W, H = 2.0, 1.1
    pts = []
    n = 10
    # contour avec encoches semi-circulaires a gauche et a droite
    pts += [(-W / 2, -H / 2), (W / 2, -H / 2)]
    for i in range(n + 1):
        a = -PI / 2 + PI * i / n
        pts.append((W / 2 - math.cos(a) * 0.2, math.sin(a) * 0.2))
    pts += [(W / 2, H / 2), (-W / 2, H / 2)]
    for i in range(n + 1):
        a = PI / 2 - PI * i / n
        pts.append((-W / 2 + math.cos(a) * 0.2, math.sin(a) * 0.2))
    # supprime les points en double aux coins des encoches
    clean = []
    for p in pts:
        if not clean or (abs(clean[-1][0] - p[0]) + abs(clean[-1][1] - p[1])) > 1e-4:
            clean.append(p)
    poly("FF8FC0", clean, 0.18, (0, 0, 0), bevel=0.05, rough=0.45)
    # cadre interieur
    poly("FFD1E6", [(-0.62, -0.38), (0.62, -0.38), (0.62, 0.38), (-0.62, 0.38)], 0.04, (-0.1, -0.1, 0.0), bevel=0.02, rough=0.5)
    # perforation
    for i in range(6):
        box("E05A98", (0.8, -0.1, -0.42 + i * 0.168), (0.05, 0.04, 0.08), bevel=0.01)
    _patte("E05A98", (-0.1, -0.14, 0.0), 0.3, depth=0.06)


def _patte(hexc, loc, s, depth=0.12, rot=(0, 0, 0), **mk):
    objs = []
    x0, y0, z0 = loc
    objs.append(poly(hexc, circle_pts(1.0, 32), depth, (0, 0, 0), bevel=depth * 0.35, **mk))
    objs[-1].scale = (0.62 * s, 1, 0.5 * s)
    objs[-1].location = (x0, y0, z0 - 0.22 * s)
    for (dx, dz, r) in ((-0.62, 0.32, 0.22), (-0.22, 0.62, 0.24), (0.22, 0.62, 0.24), (0.62, 0.32, 0.22)):
        o = poly(hexc, circle_pts(1.0, 24), depth, (0, 0, 0), bevel=depth * 0.35, **mk)
        o.scale = (r * s, 1, r * 1.2 * s)
        o.location = (x0 + dx * s, y0, z0 + dz * s)
        objs.append(o)
    if rot != (0, 0, 0):
        bpy.context.view_layer.update()
        for o in objs:
            M = Matrix.Translation(Vector(loc)) @ Euler(rot).to_matrix().to_4x4() @ Matrix.Translation(-Vector(loc))
            o.matrix_world = M @ o.matrix_world
    return objs


# ======================= ICONES DE MENU =======================
@icon(view=(0.5, -1.0, 0.45))
def zoo_maison():
    box("F4E3C1", (0, 0, 0.5), (1.6, 1.3, 1.0), bevel=0.05, rough=0.6)
    # toit rouge a deux pans
    for k in (-1, 1):
        box("D9473A", (k * 0.47, 0, 1.28), (1.12, 1.55, 0.16), (0, k * 0.72, 0), bevel=0.05, rough=0.45)
    box("B8352B", (0, 0, 1.68), (0.22, 1.6, 0.18), bevel=0.05, rough=0.45)
    poly("F4E3C1", [(-0.8, 1.0), (0.8, 1.0), (0.0, 1.6)], 1.3, (0, 0, 0), bevel=0.02, rough=0.6)
    box("8A4A1E", (0, -0.66, 0.34), (0.42, 0.06, 0.68), bevel=0.04, rough=0.5)
    sph("FFBE2E", (0.12, -0.7, 0.34), 0.04, **GOLD)
    for x in (-0.55, 0.55):
        box("7FC8F0", (x, -0.66, 0.6), (0.3, 0.05, 0.3), bevel=0.03, rough=0.15, coat=1.0)
        box("FFFFFF", (x, -0.68, 0.6), (0.36, 0.03, 0.05), bevel=0.01)
    _patte("8A4A1E", (0, -0.66, 1.25), 0.16, depth=0.05)
    box("6DBE45", (0, 0, -0.06), (2.0, 1.7, 0.12), bevel=0.05, rough=0.7)


@icon(view=(0.3, -1.0, 0.35))
def missions():
    box("B9773C", (0, 0, 0), (1.5, 0.14, 1.9), bevel=0.06, rough=0.5)
    box("FFFDF5", (0, -0.09, -0.08), (1.25, 0.04, 1.55), bevel=0.01, rough=0.7)
    box("C9CED6", (0, -0.12, 0.92), (0.7, 0.16, 0.24), bevel=0.06, **SILVER)
    for i, z in enumerate((0.38, 0.0, -0.38)):
        box("D7DCE3", (-0.38, -0.12, z), (0.22, 0.03, 0.22), bevel=0.03, rough=0.5)
        box("9BA6B5", (0.22, -0.12, z), (0.68, 0.03, 0.08), bevel=0.02, rough=0.6)
    # coche verte sur la premiere case + grande coche
    _coche("3FC56B", (0.1, -0.24, -0.22), 0.55, depth=0.16)


def _coche(hexc, loc, s, depth=0.3, **mk):
    pts = [(-0.95, 0.1), (-0.55, 0.48), (-0.22, 0.16), (0.62, 0.98), (1.0, 0.6), (-0.22, -0.62)]
    return poly(hexc, [(x * s, z * s) for x, z in pts], depth, loc, bevel=depth * 0.3, rough=0.3, coat=0.5, **mk)


@icon(view=(0.45, -1.0, 0.4))
def album():
    # livre ferme vu de 3/4 avec photo encadree et coin dore
    box("2F7FD1", (0, 0, 0), (1.5, 0.42, 1.9), bevel=0.07, rough=0.4, coat=0.4)
    box("FFF6E0", (0.06, 0.0, 0), (1.36, 0.34, 1.8), bevel=0.02, rough=0.8)
    box("2F7FD1", (0, -0.17, 0), (1.5, 0.08, 1.9), bevel=0.04, rough=0.4, coat=0.4)
    box("1F5FA6", (-0.72, 0, 0), (0.14, 0.44, 1.92), bevel=0.06, rough=0.4)
    box("FFFFFF", (0.05, -0.22, 0.15), (0.92, 0.04, 0.8), (0, 0.1, 0), bevel=0.02, rough=0.6)
    box("7CD06A", (0.05, -0.245, 0.06), (0.78, 0.02, 0.36), (0, 0.1, 0), bevel=0.01, rough=0.6)
    box("8CD4FF", (0.05, -0.245, 0.34), (0.78, 0.02, 0.26), (0, 0.1, 0), bevel=0.01, rough=0.6)
    sph("FFD84A", (0.3, -0.26, 0.38), 0.08, (1, 0.4, 1), emit=0.3)
    _patte("8A5A24", (-0.06, -0.26, 0.05), 0.1, depth=0.03, rot=(0, 0.1, 0))
    for (x, z) in ((0.68, 0.88), (0.68, -0.88)):
        box("FFBE2E", (x, -0.2, z), (0.22, 0.06, 0.22), (0, PI / 4, 0), bevel=0.03, **GOLD)
    box("E8324A", (0.3, -0.21, -0.75), (0.14, 0.02, 0.5), bevel=0.01, rough=0.5)


@icon(view=(0.2, -1.0, 0.55))
def carte():
    # boussole doree avec rose des vents
    rot = (PI / 2, 0, 0)
    cyl("FFBE2E", (0, 0, 0), 1.0, 0.3, rot, v=64, bevel=0.08, **GOLD)
    cyl("FFF6E0", (0, -0.1, 0), 0.82, 0.14, rot, v=64, bevel=0.02, rough=0.6)
    torus("FFBE2E", (0, 0, 1.08), 0.16, 0.06, (0, 0, 0), **GOLD)
    for i in range(8):
        a = 2 * PI * i / 8
        box("8A6A4A", (math.cos(a) * 0.7, -0.18, math.sin(a) * 0.7), (0.05, 0.02, 0.12 if i % 2 else 0.18), (0, -a + PI / 2, 0), bevel=0.01)
    poly("E8324A", [(-0.16, 0), (0.16, 0), (0, 0.72)], 0.08, (0, -0.2, 0), bevel=0.02, rough=0.3)
    poly("4A5568", [(-0.16, 0), (0, -0.72), (0.16, 0)], 0.08, (0, -0.2, 0), bevel=0.02, rough=0.3)
    sph("FFBE2E", (0, -0.26, 0), 0.08, **GOLD)
    sph("FFFFFF", (-0.42, -0.25, 0.42), 0.12, (1.4, 0.3, 0.7), emit=0.8)


@icon(view=(0.4, -1.0, 0.3))
def boutique():
    # sac de boutique avec anses et etiquette patte
    lathe("F28C28", [(0.0, -0.9), (0.95, -0.9), (1.0, -0.8), (0.88, 0.6), (0.0, 0.6)], v=4, rot=(0, 0, PI / 4), rough=0.5)
    box("F28C28", (0, 0, -0.15), (0.01, 0.01, 0.01))
    box("D96E14", (0, 0, 0.62), (1.3, 1.06, 0.08), bevel=0.03, rough=0.5)
    for y in (-0.44, 0.44):
        torus("8A4A1E", (0, y, 0.64), 0.36, 0.06, (PI / 2, 0, 0), arc=(0, 180), rough=0.5)
    box("FFF2D6", (0, -0.66, -0.1), (0.6, 0.04, 0.6), (0, 0.1, 0), bevel=0.05, rough=0.6)
    _patte("F28C28", (0, -0.7, -0.08), 0.2, depth=0.05, rot=(0, 0.1, 0))


@icon(view=(0.25, -1.0, 0.4))
def parametres():
    rot = (PI / 2, 0, 0)
    g = dict(rough=0.3, metal=0.7, coat=0.3)
    cyl("AEB8C6", (0, 0, 0), 0.78, 0.36, rot, v=48, bevel=0.06, **g)
    for i in range(8):
        a = 2 * PI * i / 8
        box("AEB8C6", (math.cos(a) * 0.85, 0, math.sin(a) * 0.85), (0.34, 0.36, 0.36), (0, -a, 0), bevel=0.07, **g)
    cyl("5E6B7D", (0, -0.12, 0), 0.32, 0.2, rot, v=40, bevel=0.04, **g)
    cyl("2E3542", (0, -0.15, 0), 0.2, 0.2, rot, v=40, bevel=0.03, rough=0.6)


@icon(view=FRONT)
def patte():
    _patte("FFC928", (0, 0, 0), 1.0, depth=0.35, rough=0.35, coat=0.5)


@icon(view=(0.3, -1.0, 0.3))
def chapeau_cowboy():
    brun, ruban = "B06A30", "6B3A1A"
    # bord releve (lathe de profil courbe), aplati en Y
    o = lathe(brun, [(0.0, 0.0), (1.25, 0.0), (1.42, 0.08), (1.5, 0.22), (1.46, 0.26), (1.3, 0.1), (0.0, 0.08)], v=48, rough=0.55)
    o.scale = (1.0, 0.72, 1.0)
    o2 = lathe(brun, [(0.0, 0.05), (0.72, 0.05), (0.74, 0.6), (0.66, 1.0), (0.34, 1.1), (0.0, 0.95)], v=40, rough=0.55)
    o2.scale = (1.0, 0.8, 1.0)
    o3 = lathe(ruban, [(0.0, 0.1), (0.745, 0.1), (0.75, 0.32), (0.0, 0.32)], v=40, rough=0.5)
    o3.scale = (1.0, 0.8, 1.0)
    # pli du dessus
    sph("8E5426", (0, 0, 1.0), 0.26, (0.45, 1.3, 0.35))
    poly("FFBE2E", star_pts(5, 0.15, 0.07), 0.04, (0, -0.61, 0.21), bevel=0.01, **GOLD)


@icon(view=(0.35, -1.0, 0.85))
def pot_peinture():
    lathe("C9CED6", [(0.0, -0.8), (0.7, -0.8), (0.8, 0.5), (0.86, 0.54), (0.86, 0.62), (0.78, 0.62), (0.0, 0.62)], v=48, **SILVER)
    lathe("3FA9F5", [(0.0, 0.5), (0.79, 0.5), (0.79, 0.64), (0.0, 0.64)], v=48, rough=0.12, coat=1.0)
    lathe("FFC928", [(0.0, -0.45), (0.74, -0.45), (0.775, 0.2), (0.0, 0.2)], v=48, rough=0.45)
    # coulures bleues sur le devant
    for (a, ln) in ((-1.75, 0.55), (-1.35, 0.32), (-2.15, 0.4)):
        x, y = math.cos(a) * 0.82, math.sin(a) * 0.82
        cyl("3FA9F5", (x, y, 0.6 - ln / 2), 0.075, ln, v=16, bevel=0.02, rough=0.12, coat=1.0)
        sph("3FA9F5", (x, y, 0.6 - ln), 0.09, rough=0.12, coat=1.0)
    torus("6B7686", (0, 0, 0.6), 0.86, 0.06, (PI / 2, 0, 0.35), arc=(0, 180), rough=0.35, metal=0.5)
    _patte("F28C28", (0, -0.79, -0.13), 0.22, depth=0.05)


@icon(view=FRONT)
def coeur():
    pts = []
    for i in range(64):
        t = 2 * PI * i / 64
        x = 16 * math.sin(t) ** 3
        z = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)
        pts.append((x / 16, z / 16))
    poly("F0384F", pts, 0.5, bevel=0.2, seg=6, rough=0.25, coat=0.8)
    sph("FFFFFF", (-0.45, -0.32, 0.38), 0.11, (1.3, 0.4, 0.8), emit=1.2)


@icon(view=(0.3, -1.0, 0.3))
def cadenas():
    torus("BFC7D2", (0, 0, 0.45), 0.5, 0.14, (PI / 2, 0, 0), arc=(0, 180), **SILVER)
    for k in (-1, 1):
        cyl("BFC7D2", (k * 0.5, 0, 0.3), 0.14, 0.32, v=24, bevel=0.0, **SILVER)
    box("FFBE2E", (0, 0, -0.25), (1.5, 0.6, 1.15), bevel=0.14, **GOLD)
    box("E89A1A", (0, -0.31, -0.25), (1.3, 0.02, 0.95), bevel=0.01, **GOLD)
    sph("3A2410", (0, -0.33, -0.15), 0.13, (1, 0.4, 1))
    poly("3A2410", [(-0.06, 0), (0.06, 0), (0.1, -0.35), (-0.1, -0.35)], 0.04, (0, -0.32, -0.15), bevel=0.01)


def _fleche(sens):
    pts = [(-1.0, 0.0), (-0.05, 0.95), (-0.05, 0.42), (0.95, 0.42), (0.95, -0.42), (-0.05, -0.42), (-0.05, -0.95)]
    if sens > 0:
        pts = [(-x, z) for x, z in reversed(pts)]
    poly("FFFFFF", pts, 0.4, bevel=0.13, seg=5, rough=0.35, coat=0.5)


@icon(view=FRONT)
def fleche_gauche():
    _fleche(-1)


@icon(view=FRONT)
def fleche_droite():
    _fleche(1)


@icon(view=FRONT)
def croix():
    t, L = 0.38, 1.0
    q = [(t, 0), (L, L - t), (L - t, L), (0, t), (-(L - t), L), (-L, L - t), (-t, 0), (-L, -(L - t)), (-(L - t), -L), (0, -t), (L - t, -L), (L, -(L - t))]
    poly("F0384F", q, 0.45, bevel=0.15, seg=5, rough=0.3, coat=0.6)


@icon(view=FRONT)
def coche():
    _coche("3FC56B", (0, 0, 0), 1.0, depth=0.42)


def _pastille(fond, bord, glyph, gcol="FFFFFF"):
    rot = (PI / 2, 0, 0)
    cyl(bord, (0, 0, 0), 1.0, 0.36, rot, v=64, bevel=0.12, seg=4, rough=0.3, coat=0.6)
    cyl(fond, (0, -0.06, 0), 0.84, 0.32, rot, v=64, bevel=0.12, seg=4, rough=0.3, coat=0.6)
    if glyph:
        text3d(gcol, glyph, (0, -0.26, -0.02), 1.35, depth=0.06, bevel=0.03, font=FONT, rough=0.35)


@icon(view=FRONT)
def question():
    _pastille("3FA9F5", "FFFFFF", "?")


@icon(view=FRONT)
def exclamation():
    _pastille("FFB21E", "FFFFFF", "!")


@icon(view=FRONT, group="notif")
def notif_pastille():
    _pastille("F0384F", "FFFFFF", None)
    sph("FFFFFF", (-0.38, -0.3, 0.4), 0.14, (1.3, 0.3, 0.8), emit=0.8)


@icon(view=FRONT, group="notif")
def notif_alerte():
    _pastille("F0384F", "FFFFFF", "!")


@icon(view=FRONT, group="notif")
def notif_nouveau():
    _pastille("F0384F", "FFFFFF", "+")


# ======================= LOGO ET BANNIERE =======================
# police voxel maison 5x7 (W et M sur 7 colonnes)
GLYPHS = {
    "W": ["XX...XX", "XX...XX", "XX...XX", "XX.X.XX", "XXXXXXX", "XXX.XXX", "XX...XX"],
    "I": ["XXXX", ".XX.", ".XX.", ".XX.", ".XX.", ".XX.", "XXXX"],
    "L": ["XX...", "XX...", "XX...", "XX...", "XX...", "XX...", "XXXXX"],
    "D": ["XXXX.", "XX.XX", "XX.XX", "XX.XX", "XX.XX", "XX.XX", "XXXX."],
    "R": ["XXXX.", "XX.XX", "XX.XX", "XXXX.", "XXXX.", "XX.XX", "XX.XX"],
    "U": ["XX.XX", "XX.XX", "XX.XX", "XX.XX", "XX.XX", "XX.XX", ".XXX."],
    "S": [".XXXX", "XX...", "XXX..", ".XXX.", "..XXX", "...XX", "XXXX."],
    "H": ["XX.XX", "XX.XX", "XX.XX", "XXXXX", "XX.XX", "XX.XX", "XX.XX"],
}


def _voxel_word(word, x0, z0, palette, sombre, vox=0.2, tilt=0.0, seed=0):
    import random
    rnd = random.Random(seed)
    x = x0
    objs = []
    widths = [len(GLYPHS[c][0]) for c in word]
    total = sum(widths) + (len(word) - 1)
    x = x0 - total * vox / 2
    for li, ch in enumerate(word):
        g = GLYPHS[ch]
        w = len(g[0])
        bounce = (0.09 if li % 2 == 0 else -0.03) * vox / 0.2 + rnd.uniform(-0.02, 0.02)
        rz = rnd.uniform(-0.07, 0.07)
        cx = x + w * vox / 2
        for r, row in enumerate(g):
            for c, ch2 in enumerate(row):
                if ch2 != "X":
                    continue
                lx = x + (c + 0.5) * vox
                lz = z0 + (3 - r) * vox + bounce
                # rotation legere de chaque lettre autour de son centre
                dx, dz = lx - cx, lz - (z0 + bounce)
                rx = cx + dx * math.cos(rz) - dz * math.sin(rz)
                rzz = (z0 + bounce) + dx * math.sin(rz) + dz * math.cos(rz)
                col = palette[min(r, len(palette) - 1)]
                objs.append(box(col, (rx, 0, rzz), (vox * 1.0, vox * 0.9, vox * 1.0), (0, -rz, 0), bevel=vox * 0.07, seg=2, rough=0.3, coat=0.5))
                # extrusion sombre (decalee vers le bas et l'arriere)
                objs.append(box(sombre, (rx + vox * 0.2, vox * 0.7, rzz - vox * 0.42), (vox * 1.02, vox * 0.9, vox * 1.02), (0, -rz, 0), bevel=vox * 0.06, seg=2, rough=0.6))
        x += (w + 1) * vox
    return objs


@icon(size=512, view=(0.0, -1.0, 0.12), aspect=2.0, margin=0.07, group="titre")
def logo_wild_rush():
    glace = ["F2FBFF", "D2F0FF", "B0E3FF", "8FD3FF", "6CC0FA", "4FA8F0", "3B8FE0"]
    soleil = ["FFF27A", "FFE14A", "FFCB2E", "FFB21E", "FF981A", "FF7F16", "F26A12"]
    _voxel_word("WILD", 0.0, 0.95, glace, "1B2A55", vox=0.24, seed=3)
    _voxel_word("RUSH", 0.35, -0.98, soleil, "4A1F12", vox=0.24, seed=11)


@icon(size=256, view=(0.0, -1.0, 0.15), aspect=4.0, margin=0.05, group="titre")
def banniere_evenement():
    rouge, rouge2, or_ = "E8513A", "B8352B", "FFBE2E"
    W, H = 5.0, 1.0
    box(rouge, (0, 0, 0), (W, 0.25, H), bevel=0.1, rough=0.4, coat=0.4)
    for z in (H / 2 - 0.08, -H / 2 + 0.08):
        box(or_, (0, -0.13, z), (W - 0.1, 0.06, 0.1), bevel=0.03, **GOLD)
    for k in (-1, 1):
        # queues pliees derriere, extremites en V
        pts = [(0, -0.42), (1.1, -0.42), (0.85, 0.0), (1.1, 0.42), (0, 0.42)]
        if k < 0:
            pts = [(-x, z) for x, z in reversed(pts)]
        poly(rouge2, pts, 0.2, (k * (W / 2 - 0.15), 0.35, -0.28), bevel=0.05, rough=0.45)
        poly("7E2119", [(0, 0.42), (k * 0.35, 0.42), (0, 0.15)] if k > 0 else [(0, 0.42), (0, 0.15), (k * 0.35, 0.42)], 0.18, (k * (W / 2 - 0.15), 0.2, -0.72), (0, 0, 0), bevel=0.02)
        sph(or_, (k * (W / 2 - 0.3), -0.15, 0), 0.1, (1, 0.5, 1), **GOLD)


# ======================= ESPECES (vignettes d'album) =======================
ANIMALS_DIRS = [os.path.join(HERE, "..", "assets", "animals"), os.path.join(HERE, "..", "art", "out", "models")]
# candidats par ordre de preference : modeles v5 des ateliers animaux (noms anglais, via ICON_ANIMAL_DIRS), puis anciens FBX
SPECIES = {
    "buffle": ["animal_buffalo", "buffle"], "zebre": ["animal_zebra", "zebre"], "elephant": ["animal_elephant", "elephant"],
    "girafe": ["animal_giraffe", "girafe"], "lion": ["animal_lion"], "rhinoceros": ["animal_rhino", "animal_rhinoceros", "rhinoceros"],
    "hippopotame": ["animal_hippo", "animal_hippopotamus"], "crocodile": ["animal_crocodile", "crocodile"],
    "gorille": ["animal_gorilla", "gorille"], "tigre": ["animal_tiger", "tigre"], "autruche": ["animal_ostrich"],
    "vautour": ["animal_vulture"],
}
SPECIES_DIRS_EXTRA = [d for d in os.environ.get("ICON_ANIMAL_DIRS", "").split(os.pathsep) if d]


def _import_animal(fbxname):
    for d in SPECIES_DIRS_EXTRA + ANIMALS_DIRS:
        p = os.path.join(d, fbxname + ".fbx")
        if os.path.exists(p):
            bpy.ops.import_scene.fbx(filepath=p)
            for o in list(bpy.context.scene.objects):
                if o.type != "MESH":
                    if o.type == "EMPTY":
                        continue
                    continue
                h = o.name.split("__")[-1].split(".")[0]
                try:
                    hexlin(h)
                except Exception:
                    h = "999999"
                o.data.materials.clear()
                o.data.materials.append(mat(h, rough=0.5, coat=0.15))
                for p_ in o.data.polygons:
                    p_.use_smooth = False
            return p
    return None


def _autruche():
    corps, plume, peau, bec = "2A2A2E", "F4F1EA", "E7A98F", "E3B36A"
    sph(corps, (0, 0.05, 1.05), 0.42, (0.9, 1.25, 0.75), seg=12, rings=8, smooth=False, rough=0.6)
    sph(plume, (0, 0.5, 1.15), 0.2, (1.1, 0.8, 0.9), seg=10, rings=6, smooth=False, rough=0.7)
    for k in (-1, 1):
        sph(plume, (k * 0.36, 0.1, 1.08), 0.16, (0.45, 1.3, 0.7), seg=10, rings=6, smooth=False, rough=0.7)
        cyl(peau, (k * 0.13, 0.05, 0.42), 0.05, 0.84, v=8, bevel=0.0, r2=0.08, rough=0.5)
        box(peau, (k * 0.13, -0.06, 0.03), (0.13, 0.26, 0.06), bevel=0.02, rough=0.5)
    cyl(peau, (0, -0.32, 1.55), 0.06, 0.9, (0.35, 0, 0), v=8, bevel=0.0, r2=0.05, rough=0.5)
    sph(peau, (0, -0.48, 2.02), 0.13, (0.9, 1.1, 0.9), seg=10, rings=8, smooth=False, rough=0.5)
    cyl(bec, (0, -0.64, 1.99), 0.06, 0.16, (PI / 2, 0, 0), v=6, r2=0.03, bevel=0.0, rough=0.5)
    for k in (-1, 1):
        sph("FFFFFF", (k * 0.09, -0.56, 2.06), 0.045, seg=10, rings=6)
        sph("111111", (k * 0.1, -0.595, 2.065), 0.024, seg=8, rings=6)


def _vautour():
    corps, col, peau, bec = "6B4A36", "EEE6D8", "D9836B", "E8D2A0"
    sph(corps, (0, 0.05, 0.75), 0.38, (0.9, 1.0, 1.05), seg=12, rings=8, smooth=False, rough=0.6)
    for k in (-1, 1):
        sph("4E3426", (k * 0.38, 0.12, 0.8), 0.3, (0.3, 1.2, 1.0), seg=10, rings=6, smooth=False, rough=0.6, rot=(0.2, 0, 0))
        cyl("C9A06A", (k * 0.12, 0.0, 0.2), 0.04, 0.4, v=6, bevel=0.0, rough=0.5)
        box("C9A06A", (k * 0.12, -0.08, 0.02), (0.14, 0.2, 0.05), bevel=0.02)
    sph("3E2A1E", (0, 0.42, 0.42), 0.16, (0.9, 1.2, 0.5), seg=8, rings=6, smooth=False, rot=(0.6, 0, 0))
    torus(col, (0, -0.12, 1.08), 0.2, 0.09, (0.3, 0, 0), maj=14, mino=8, rough=0.8)
    cyl(peau, (0, -0.2, 1.2), 0.07, 0.3, (0.4, 0, 0), v=8, bevel=0.0, rough=0.5)
    sph(peau, (0, -0.3, 1.42), 0.15, (0.9, 1.1, 0.9), seg=10, rings=8, smooth=False, rough=0.5)
    cyl(bec, (0, -0.47, 1.4), 0.07, 0.22, (PI / 2 + 0.3, 0, 0), v=6, r2=0.02, bevel=0.0, rough=0.4)
    for k in (-1, 1):
        sph("FFFFFF", (k * 0.1, -0.4, 1.48), 0.05, seg=10, rings=6)
        sph("111111", (k * 0.11, -0.44, 1.49), 0.026, seg=8, rings=6)


def _species_icon(key):
    def fn():
        for src in SPECIES[key]:
            p = _import_animal(src)
            if p:
                print("ESPECE", key, "<-", p)
                return
        if key == "autruche":
            _autruche()
        elif key == "vautour":
            _vautour()
    fn.__name__ = "espece_" + key
    return fn


for _k in SPECIES:
    ICONS["espece_" + _k] = dict(fn=_species_icon(_k), size=512, view=(0.95, -1.0, 0.42), aspect=1.0, margin=0.1, group="espece")


def main(names):
    todo = names or list(ICONS)
    meta = {}
    for n in todo:
        d = ICONS[n]
        reset()
        setup_scene()
        d["fn"]()
        res = d["size"] * 2
        render(os.path.join(RAW, n + ".png"), res=res, aspect=d["aspect"], view=d["view"], margin=d["margin"], samples=int(os.environ.get("SAMPLES", "48")))
        meta[n] = {"size": d["size"], "aspect": d["aspect"], "group": d["group"]}
    p = os.path.join(RAW, "_meta.json")
    old = json.load(open(p)) if os.path.exists(p) else {}
    old.update(meta)
    json.dump(old, open(p, "w"), indent=1, sort_keys=True)


if __name__ == "__main__":
    a = sys.argv[1:]
    if "--" in a:
        a = a[a.index("--") + 1:]
    main(a)
