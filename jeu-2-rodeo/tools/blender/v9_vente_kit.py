# Kit v9_vente : primitives low-poly (pieces, sacs, coffres, couronne...) et cadrage automatique pour les images de vente.
# Rendu Cycles, fond transparent ; le cadre, le degrade et le contour sont poses ensuite par v9_vente_post.py (Pillow).
import math
import os
import random
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "blender"))
import v8_kit_publication as K  # noqa: E402

hex_lin, rgb_lin, load, look_at = K.hex_lin, K.rgb_lin, K.load, K.look_at

_M = {}


def mat(col, rough=0.5, metal=0.0, emit=0.0, coat=0.0):
    if len(col) == 3:
        col = (*col, 1.0)
    key = (tuple(round(x, 4) for x in col), rough, metal, emit, coat)
    if key in _M:
        return _M[key]
    m = bpy.data.materials.new("V%d" % len(_M))
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = col
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if "Coat Weight" in b.inputs:
        b.inputs["Coat Weight"].default_value = coat
    if emit > 0:
        b.inputs["Emission Color"].default_value = col
        b.inputs["Emission Strength"].default_value = emit
    _M[key] = m
    return m


def reset():
    K.reset()
    _M.clear()


GOLD = hex_lin("F6B91E")
GOLD_D = hex_lin("C98410")
GOLD_M = dict(rough=0.32, metal=0.55, coat=0.3)


def _fin(o, col, bevel=0.0, smooth=True, **kw):
    if bevel > 0:
        md = o.modifiers.new("b", "BEVEL")
        md.width = bevel
        md.segments = 3
    if smooth:
        for p in o.data.polygons:
            p.use_smooth = True
    o.data.materials.append(mat(col, **kw))
    return o


def cube(loc, size, col, rot=(0, 0, 0), bevel=0.04, **kw):
    bpy.ops.mesh.primitive_cube_add(location=loc)
    o = bpy.context.active_object
    o.scale = (size[0] / 2, size[1] / 2, size[2] / 2)
    o.rotation_euler = tuple(math.radians(a) for a in rot)
    return _fin(o, col, bevel=bevel, smooth=False, **kw)


def cyl(loc, r, h, col, rot=(0, 0, 0), seg=28, bevel=0.0, r2=None, **kw):
    if r2 is None:
        bpy.ops.mesh.primitive_cylinder_add(location=loc, radius=r, depth=h, vertices=seg)
    else:
        bpy.ops.mesh.primitive_cone_add(location=loc, radius1=r, radius2=r2, depth=h, vertices=seg)
    o = bpy.context.active_object
    o.rotation_euler = tuple(math.radians(a) for a in rot)
    return _fin(o, col, bevel=bevel, **kw)


def ball(loc, r, col, sc=(1, 1, 1), seg=20, rot=(0, 0, 0), **kw):
    bpy.ops.mesh.primitive_uv_sphere_add(location=loc, radius=r, segments=seg, ring_count=max(6, seg // 2))
    o = bpy.context.active_object
    o.scale = sc
    o.rotation_euler = tuple(math.radians(a) for a in rot)
    return _fin(o, col, **kw)


def torus(loc, R, r, col, rot=(0, 0, 0), **kw):
    bpy.ops.mesh.primitive_torus_add(location=loc, major_radius=R, minor_radius=r, major_segments=36, minor_segments=12)
    o = bpy.context.active_object
    o.rotation_euler = tuple(math.radians(a) for a in rot)
    return _fin(o, col, **kw)


def prism(points, depth, loc, col, rot=(0, 0, 0), bevel=0.06, scale=1.0, **kw):
    """Polygone 2D (x, z) extrude sur Y, bords arrondis : etoile, coeur, panneau."""
    import bmesh

    me = bpy.data.meshes.new("pr")
    bm = bmesh.new()
    vs = [bm.verts.new((x * scale, -depth / 2, z * scale)) for x, z in points]
    f = bm.faces.new(vs)
    r = bmesh.ops.extrude_face_region(bm, geom=[f])
    vv = [v for v in r["geom"] if isinstance(v, bmesh.types.BMVert)]
    bmesh.ops.translate(bm, vec=(0, depth, 0), verts=vv)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new("pr", me)
    bpy.context.scene.collection.objects.link(o)
    o.location = loc
    o.rotation_euler = (0.0, math.radians(rot[2]), math.radians(rot[1]))
    bpy.context.view_layer.objects.active = o
    return _fin(o, col, bevel=bevel, **kw)


def star_pts(R=1.0, r=0.5, n=5):
    pts = []
    for i in range(n * 2):
        a = math.pi / 2 + i * math.pi / n
        rr = R if i % 2 == 0 else r
        pts.append((math.cos(a) * rr, math.sin(a) * rr))
    return pts


def heart_pts(n=48):
    pts = []
    for i in range(n):
        t = 2 * math.pi * i / n
        x = 16 * math.sin(t) ** 3
        z = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)
        pts.append((x / 17.0, z / 17.0))
    return pts


def star(loc, R, col=GOLD, rot=(90, 0, 0), thick=0.35, **kw):
    kw = {**GOLD_M, **kw} if col == GOLD else kw
    return prism(star_pts(1.0, 0.5), thick * R, loc, col, rot=rot, bevel=0.09 * R, scale=R, **kw)


def coin(loc, r=0.5, rot=(0, 0, 0), col=GOLD):
    h = r * 0.2
    o = cyl(loc, r, h, col, rot=rot, seg=32, bevel=h * 0.3, **GOLD_M)
    # relief : bague et disque central en creux/saillie
    rx, ry, rz = (math.radians(a) for a in rot)
    from mathutils import Euler

    e = Euler((rx, ry, rz))
    n = e.to_matrix() @ Vector((0, 0, 1))
    for s in (1, -1):
        p = Vector(loc) + n * (h / 2 + 0.002) * s
        torus(p, r * 0.74, r * 0.045, GOLD_D, rot=rot, rough=0.4, metal=0.5)
        cy = cyl(p + n * 0.003 * s, r * 0.52, h * 0.15, GOLD_D, rot=rot, seg=32, rough=0.4, metal=0.5)
    return o


def coin_heap(center, layers=3, r=0.5, base=5, seed=1, spread=1.0):
    rnd = random.Random(seed)
    cx, cy, cz = center
    th = r * 0.2
    for L in range(layers):
        n = max(1, base - L * 2)
        for i in range(n):
            a = rnd.uniform(0, 6.28)
            d = rnd.uniform(0, r * spread * (n / base)) * (1 if n > 1 else 0)
            coin((cx + math.cos(a) * d, cy + math.sin(a) * d, cz + th * 0.55 + L * th * 1.1),
                 r * rnd.uniform(0.92, 1.05), rot=(rnd.uniform(-12, 12), rnd.uniform(-12, 12), rnd.uniform(0, 360)))


def bag(loc, s=1.0, col="B5834B", sack_front=True, face=0):
    """Sac de pieces : corps arrondi, col froncé, ficelle, pièce sur le devant."""
    x, y, z = loc
    c = hex_lin(col)
    root = []
    root.append(ball((x, y, z + 0.62 * s), 0.62 * s, c, sc=(1, 1, 0.98), rough=0.85))
    root.append(cyl((x, y, z + 1.18 * s), 0.30 * s, 0.34 * s, c, r2=0.20 * s, rough=0.85))
    root.append(cyl((x, y, z + 1.48 * s), 0.19 * s, 0.30 * s, c, r2=0.40 * s, rough=0.85))
    root.append(torus((x, y, z + 1.20 * s), 0.27 * s, 0.045 * s, hex_lin("E4C27A"), rough=0.6))
    root.append(torus((x, y, z + 1.20 * s), 0.27 * s, 0.045 * s, hex_lin("E4C27A"), rot=(0, 0, 0), rough=0.6))
    if sack_front:
        coin((x, y - 0.56 * s, z + 0.62 * s), 0.26 * s, rot=(90, 0, 0))
    # pieces qui depassent du col
    for dx in (-0.12, 0.1, 0.0):
        coin((x + dx * s, y + dx * 0.3 * s, z + 1.68 * s + abs(dx) * s * 0.2), 0.17 * s, rot=(60 + dx * 100, 0, dx * 200))
    return root


def chest(loc, s=1.0, open_deg=0.0, wood="A8683A", band="F6B91E"):
    x, y, z = loc
    w, d, h = 2.0 * s, 1.3 * s, 0.9 * s
    cube((x, y, z + h / 2), (w, d, h), hex_lin(wood), bevel=0.06 * s, rough=0.7)
    for dx in (-0.62, 0.62):
        cube((x + dx * s, y, z + h / 2), (0.16 * s, d + 0.06 * s, h + 0.04 * s), hex_lin(band), bevel=0.03 * s, **GOLD_M)
    if open_deg > 5:
        cube((x, y, z + h - 0.03 * s), (w - 0.2 * s, d - 0.2 * s, 0.06 * s), hex_lin("4A2C18"), bevel=0.0)
    # couvercle (boite arrondie) pivote autour de la charniere arriere ; coordonnees locales au pivot
    grp = bpy.data.objects.new("lid", None)
    bpy.context.scene.collection.objects.link(grp)
    grp.location = (x, y + d / 2, z + h)
    grp.rotation_euler = (math.radians(-open_deg), 0, 0)
    parts = [cube((0, -d / 2, 0.19 * s), (w + 0.04 * s, d + 0.04 * s, 0.38 * s), hex_lin(wood), bevel=0.15 * s, rough=0.7)]
    for dx in (-0.62, 0.62):
        parts.append(cube((dx * s, -d / 2, 0.19 * s), (0.16 * s, d + 0.1 * s, 0.42 * s), hex_lin(band), bevel=0.05 * s, **GOLD_M))
    parts.append(cube((0, -d - 0.03 * s, 0.05 * s), (0.3 * s, 0.1 * s, 0.34 * s), hex_lin(band), bevel=0.03 * s, **GOLD_M))
    for p in parts:
        p.parent = grp
    return grp


def crown(loc, s=1.0, col=GOLD):
    x, y, z = loc
    cyl((x, y, z + 0.28 * s), 0.9 * s, 0.56 * s, col, seg=5 * 6, r2=0.95 * s, bevel=0.02 * s, **GOLD_M)
    # bandeau interieur
    for i in range(5):
        a = i * 2 * math.pi / 5
        px, py = x + math.cos(a) * 0.86 * s, y + math.sin(a) * 0.86 * s
        cyl((px, py, z + 0.98 * s), 0.2 * s, 0.9 * s, col, r2=0.0001 * s, seg=4, **GOLD_M)
        ball((px, py, z + 1.46 * s), 0.12 * s, hex_lin("FF5A4E"), rough=0.2, coat=0.5)
    for i, c in enumerate(("E8374A", "3C8DF0", "2DBE6C", "E8374A", "3C8DF0")):
        a = i * 2 * math.pi / 5 + math.pi / 5
        ball((x + math.cos(a) * 0.93 * s, y + math.sin(a) * 0.93 * s, z + 0.3 * s), 0.1 * s, hex_lin(c), rough=0.15, coat=0.6)
    torus((x, y, z + 0.02 * s), 0.93 * s, 0.07 * s, col, **GOLD_M)
    torus((x, y, z + 0.56 * s), 0.96 * s, 0.06 * s, col, **GOLD_M)


def cowboy_hat(loc, s=1.0, col="9B5B2E", band="F6B91E", rot=(0, 0, 0)):
    x, y, z = loc
    grp = bpy.data.objects.new("hat", None)
    bpy.context.scene.collection.objects.link(grp)
    parts = [
        cyl((0, 0, 0.1 * s), 1.45 * s, 0.12 * s, hex_lin(col), seg=40, bevel=0.03 * s, rough=0.8),
        cyl((0, 0, 0.55 * s), 0.78 * s, 0.9 * s, hex_lin(col), r2=0.62 * s, seg=32, bevel=0.05 * s, rough=0.8),
        cyl((0, 0, 0.22 * s), 0.8 * s, 0.2 * s, hex_lin("5B3418"), seg=32, rough=0.8),
        ball((0, -0.8 * s, 0.24 * s), 0.13 * s, hex_lin(band), rough=0.3, metal=0.5),
    ]
    # pli central
    parts.append(cube((0, 0, 1.0 * s), (0.2 * s, 1.1 * s, 0.16 * s), hex_lin("7C4622"), bevel=0.05 * s, rough=0.8))
    for p in parts:
        p.parent = grp
    for p in parts[:2]:
        pass
    # bords du chapeau releves : on incline legerement
    grp.location = loc
    grp.rotation_euler = tuple(math.radians(a) for a in rot)
    return grp


def heart(loc, s=1.0, col="E8324A", rot=(90, 0, 0)):
    return prism(heart_pts(), 0.7 * s, loc, hex_lin(col), rot=rot, bevel=0.14 * s, scale=1.1 * s, rough=0.25, coat=0.6)


def gem(loc, s=0.5, col="E8374A"):
    bpy.ops.mesh.primitive_ico_sphere_add(location=loc, subdivisions=1, radius=s)
    o = bpy.context.active_object
    o.scale = (1, 1, 1.15)
    return _fin(o, hex_lin(col), smooth=False, rough=0.12, coat=0.8)


def bbox_of(objs):
    mn = Vector((1e9, 1e9, 1e9))
    mx = Vector((-1e9, -1e9, -1e9))
    for o in objs:
        if o.type != "MESH":
            continue
        for c in o.bound_box:
            w = o.matrix_world @ Vector(c)
            mn = Vector(map(min, mn, w))
            mx = Vector(map(max, mx, w))
    return mn, mx


def descendants(root):
    out = []
    st = [root]
    while st:
        o = st.pop()
        out.append(o)
        st.extend(o.children)
    return out


def load_fit(rel, length, loc=(0, 0, 0), rot=0.0, recolor=None):
    """Charge un FBX du jeu, mis a l'echelle pour que sa plus grande dimension horizontale vaille `length`, pose au sol."""
    r = load(rel, (0, 0, 0), rot, 1.0, recolor=recolor)
    bpy.context.view_layer.update()
    mn, mx = bbox_of(descendants(r))
    ln = max(mx.x - mn.x, mx.y - mn.y)
    sc = length / ln
    r.scale = (sc, sc, sc)
    bpy.context.view_layer.update()
    mn, mx = bbox_of(descendants(r))
    r.location = (loc[0] - (mn.x + mx.x) / 2, loc[1] - (mn.y + mx.y) / 2, loc[2] - mn.z)
    bpy.context.view_layer.update()
    return r


def skin_recolor(skin_rgb, keep=()):
    """Recolore comme le jeu applique un skin : chaque piece prend la teinte du skin, modulee par sa luminosite d'origine."""
    sr, sg, sb = skin_rgb
    keep = {k.upper() for k in keep}

    def f(h):
        h = h.upper()
        if h in keep:
            return None
        r, g, b = (int(h[i:i + 2], 16) for i in (0, 2, 4))
        y = (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255.0
        k = 0.5 + 0.7 * y
        return rgb_lin((int(min(255, sr * k)), int(min(255, sg * k)), int(min(255, sb * k))))

    return f


def frame(az=-28.0, el=28.0, margin=1.04, size=900, sun_e=4.6, samples=None):
    """Eclairage chaud + camera orthographique cadree automatiquement sur tout ce qui est en scene."""
    s = bpy.context.scene
    bpy.context.view_layer.update()
    objs = [o for o in s.objects if o.type == "MESH"]
    mn, mx = bbox_of(objs)
    cam = K.setup(res=(size, size), cam_loc=(0, -30, 10), target=(0, 0, 0), lens=50, sun_rot=(46, 0, 28),
                  sun_e=sun_e, sky_e=1.05, ortho=10, samples=samples or 56)
    cd = cam.data
    az_r, el_r = math.radians(az), math.radians(el)
    d = Vector((math.sin(az_r) * math.cos(el_r) * -1, -math.cos(az_r) * math.cos(el_r), math.sin(el_r)))
    fwd = -d
    right = fwd.cross(Vector((0, 0, 1))).normalized()
    up = right.cross(fwd).normalized()
    pts = [Vector((x, y, z)) for x in (mn.x, mx.x) for y in (mn.y, mx.y) for z in (mn.z, mx.z)]
    us = [p.dot(right) for p in pts]
    vs = [p.dot(up) for p in pts]
    ws = [p.dot(fwd) for p in pts]
    cu, cv, cw = (min(us) + max(us)) / 2, (min(vs) + max(vs)) / 2, (min(ws) + max(ws)) / 2
    center = right * cu + up * cv + fwd * cw
    cam.location = center + d * 60
    look_at(cam, center)
    cd.type = "ORTHO"
    cd.ortho_scale = max(max(us) - min(us), max(vs) - min(vs)) * margin
    cd.clip_end = 500
    # contre-jour leger pour detacher la silhouette
    ld = bpy.data.lights.new("Rim", "SUN")
    ld.energy = 1.6
    ld.color = (0.75, 0.85, 1.0)
    rim = bpy.data.objects.new("Rim", ld)
    s.collection.objects.link(rim)
    rim.rotation_euler = (math.radians(55), 0, math.radians(200))
    return cam
