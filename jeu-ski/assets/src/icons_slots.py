# Icônes 3D des 18 emplacements d'équipement (Config/Items.Slots) : studio Cycles, fond transparent, 256x256, matériaux PBR.
# Usage : python3 icons_slots.py <out_dir> [slot ...]   (variable SAMPLES, défaut 48)
import bpy, math, os, sys
from mathutils import Vector
OUT = sys.argv[1]; WHICH = sys.argv[2:]; SAMPLES = int(os.environ.get("SAMPLES", "48")); RES = int(os.environ.get("RES", "256"))
def lin(c): return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
def hx(h): return tuple(lin(int(h[i:i + 2], 16) / 255.0) for i in (0, 2, 4))
MATS = {}
def mat(kind, col="888888", **kw):
    key = (kind, col, tuple(sorted(kw.items())))
    if key in MATS: return MATS[key]
    m = bpy.data.materials.new(kind + col); m.use_nodes = True; pb = m.node_tree.nodes["Principled BSDF"]; c = hx(col) + (1,); pb.inputs["Base Color"].default_value = c
    if kind == "paint": pb.inputs["Roughness"].default_value = 0.32; pb.inputs["Coat Weight"].default_value = 0.7; pb.inputs["Coat Roughness"].default_value = 0.08
    elif kind == "metal": pb.inputs["Metallic"].default_value = 1.0; pb.inputs["Roughness"].default_value = kw.get("r", 0.25)
    elif kind == "rubber": pb.inputs["Roughness"].default_value = 0.75
    elif kind == "fabric": pb.inputs["Roughness"].default_value = 0.9; pb.inputs["Sheen Weight"].default_value = 0.6; pb.inputs["Sheen Roughness"].default_value = 0.5
    elif kind == "glass": pb.inputs["Roughness"].default_value = 0.03; pb.inputs["Metallic"].default_value = 0.6; pb.inputs["Coat Weight"].default_value = 1.0
    elif kind == "snow": pb.inputs["Roughness"].default_value = 0.5; pb.inputs["Subsurface Weight"].default_value = 0.4; pb.inputs["Subsurface Radius"].default_value = (1.0, 0.85, 0.7); pb.inputs["Subsurface Scale"].default_value = 0.4
    elif kind == "glow": pb.inputs["Emission Color"].default_value = c; pb.inputs["Emission Strength"].default_value = 2.0; pb.inputs["Roughness"].default_value = 0.4
    elif kind == "gold": pb.inputs["Base Color"].default_value = (1.0, 0.74, 0.22, 1); pb.inputs["Metallic"].default_value = 1.0; pb.inputs["Roughness"].default_value = 0.25
    MATS[key] = m; return m
OBJS = []
def fin(o, m, smooth=True, bevel=0.0):
    if bevel:
        b = o.modifiers.new("b", "BEVEL"); b.width = bevel; b.segments = 3; b.limit_method = "ANGLE"; b.angle_limit = math.radians(35)
    if smooth:
        for p in o.data.polygons: p.use_smooth = True
    o.data.materials.append(m); OBJS.append(o); return o
def box(size, loc, m, rot=(0, 0, 0), bevel=0.04):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot); o = bpy.context.active_object; o.scale = size; bpy.ops.object.transform_apply(scale=True); return fin(o, m, bevel=bevel)
def cyl(r, h, loc, m, rot=(0, 0, 0), r2=None, seg=40, bevel=0.0):
    bpy.ops.mesh.primitive_cone_add(vertices=seg, radius1=r, radius2=r if r2 is None else r2, depth=h, location=loc, rotation=rot); return fin(bpy.context.active_object, m, bevel=bevel)
def sph(r, loc, m, scale=(1, 1, 1), seg=40):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=r, segments=seg, ring_count=seg // 2, location=loc); o = bpy.context.active_object; o.scale = scale; return fin(o, m)
def tor(R, r, loc, m, rot=(0, 0, 0), scale=(1, 1, 1)):
    bpy.ops.mesh.primitive_torus_add(major_radius=R, minor_radius=r, major_segments=64, minor_segments=16, location=loc, rotation=rot); o = bpy.context.active_object; o.scale = scale; return fin(o, m)
def tube(pts, r, m, taper=False):
    c = bpy.data.curves.new("t", "CURVE"); c.dimensions = "3D"; sp = c.splines.new("BEZIER"); sp.bezier_points.add(len(pts) - 1)
    for p, q in zip(sp.bezier_points, pts): p.co = q; p.handle_left_type = p.handle_right_type = "AUTO"
    c.bevel_depth = r; c.bevel_resolution = 8; c.resolution_u = 24; c.use_fill_caps = True
    if taper:
        tp = bpy.data.curves.new("tp", "CURVE"); tp.dimensions = "3D"; s2 = tp.splines.new("POLY"); s2.points.add(1); s2.points[0].co = (0, 0, 0, 1); s2.points[1].co = (1, 0, 0, 1); to = bpy.data.objects.new("tp", tp); bpy.context.collection.objects.link(to); c.taper_object = to
        to.hide_render = True
    o = bpy.data.objects.new("tube", c); bpy.context.collection.objects.link(o); c.materials.append(m); OBJS.append(o); return o
def disc(pts2, depth, loc, m, rot=(0, 0, 0), bevel=0.03):
    """Extrusion d'un polygone 2D (plan XZ, extrudé en Y)."""
    import bmesh
    bm = bmesh.new(); vs = [bm.verts.new((x, 0, z)) for x, z in pts2]; f = bm.faces.new(vs); r = bmesh.ops.extrude_face_region(bm, geom=[f]); ex = [v for v in r["geom"] if isinstance(v, bmesh.types.BMVert)]
    bmesh.ops.translate(bm, vec=(0, depth, 0), verts=ex); bmesh.ops.translate(bm, vec=(0, -depth / 2, 0), verts=list(bm.verts))
    me = bpy.data.meshes.new("d"); bm.to_mesh(me); bm.free(); o = bpy.data.objects.new("d", me); bpy.context.collection.objects.link(o); o.location = loc; o.rotation_euler = rot; return fin(o, m, bevel=bevel)

# ---------------------------------------------------------------- objets (unités ~ 1 = 1 pas, Z haut, avant = -Y)
def skis():
    for dx, col in ((-0.55, "1E6FE0"), (0.55, "1E6FE0")):
        box((0.42, 4.4, 0.09), (dx, 0, 0), mat("paint", col), bevel=0.04)
        box((0.43, 0.9, 0.095), (dx, -2.35, 0.2), mat("paint", col), rot=(math.radians(-24), 0, 0), bevel=0.04)
        box((0.2, 3.4, 0.1), (dx, 0.1, 0.06), mat("paint", "F4F7FB"), bevel=0.02)
        box((0.5, 0.75, 0.2), (dx, 0.3, 0.17), mat("metal", "30343B"), bevel=0.05); box((0.38, 0.5, 0.2), (dx, -0.35, 0.18), mat("paint", "E23B2E"), bevel=0.05); box((0.38, 0.4, 0.22), (dx, 1.0, 0.18), mat("paint", "E23B2E"), bevel=0.05)
    return (math.radians(0), 24)
def snowboard():
    body = box((1.3, 4.8, 0.12), (0, 0, 0), mat("paint", "FF7A1A"), bevel=0.06); body.data.update()
    sph(0.65, (0, 2.4, 0), mat("paint", "FF7A1A"), (1, 1, 0.1)); sph(0.65, (0, -2.4, 0), mat("paint", "FF7A1A"), (1, 1, 0.1))
    box((0.5, 3.0, 0.14), (0, 0, 0.01), mat("paint", "FFF3E4"), bevel=0.02)
    for y in (-0.9, 0.9):
        box((0.9, 0.55, 0.18), (0, y, 0.15), mat("rubber", "20242B"), bevel=0.06); box((0.88, 0.14, 0.5), (0, y + 0.3, 0.3), mat("rubber", "20242B"), rot=(math.radians(-12), 0, 0), bevel=0.05)
        box((0.9, 0.12, 0.1), (0, y, 0.31), mat("fabric", "E9EDF2"), bevel=0.03)
    return (0, 20)
def poles():
    for dx, rz in ((-0.7, 10), (0.7, -10)):
        cx = dx; ro = (math.radians(0), math.radians(rz * 0.6), 0)
        cyl(0.07, 4.4, (cx, 0, 0), mat("metal", "C5CAD3", r=0.2), rot=ro)
        z0 = 2.2; gx = cx + math.sin(math.radians(rz * 0.6)) * 0
        cyl(0.17, 1.0, (cx + math.sin(math.radians(rz * 0.6)) * 2.0, 0, 2.2), mat("rubber", "E23B2E"), rot=ro)
        cyl(0.19, 0.12, (cx + math.sin(math.radians(rz * 0.6)) * 2.0, 0, 2.7), mat("rubber", "20242B"), rot=ro)
        bx = cx - math.sin(math.radians(rz * 0.6)) * 1.8
        cyl(0.55, 0.1, (bx, 0, -1.8), mat("rubber", "20242B"), r2=0.1, rot=(0, 0, 0)); tor(0.52, 0.04, (bx, 0, -1.8), mat("rubber", "20242B"))
        tor(0.4, 0.04, (cx + math.sin(math.radians(rz * 0.6)) * 1.6, 0, 1.6), mat("fabric", "E23B2E"), rot=(math.radians(90), 0, 0), scale=(0.7, 1.4, 1))
    return (0, 18)
def bindings_ski():
    box((0.9, 3.2, 0.1), (0, 0, 0), mat("paint", "1E6FE0"), bevel=0.04)
    box((0.85, 0.9, 0.45), (0, -0.9, 0.28), mat("rubber", "20242B"), bevel=0.08); box((0.7, 0.35, 0.3), (0, -1.35, 0.52), mat("paint", "E23B2E"), bevel=0.06); box((0.9, 0.25, 0.16), (0, -0.7, 0.55), mat("metal", "D7DCE3"), bevel=0.04)
    box((0.85, 0.9, 0.5), (0, 1.0, 0.3), mat("rubber", "20242B"), bevel=0.08); box((0.75, 0.4, 0.4), (0, 1.3, 0.6), mat("paint", "E23B2E"), bevel=0.06); cyl(0.12, 0.9, (0, 0.75, 0.62), mat("metal", "D7DCE3"), rot=(0, math.radians(90), 0))
    for x in (-0.3, 0.3):
        cyl(0.07, 0.12, (x, -0.9, 0.52), mat("metal", "D7DCE3"), seg=16); cyl(0.07, 0.12, (x, 1.0, 0.56), mat("metal", "D7DCE3"), seg=16)
    return (0, 28)
def bindings_board():
    box((2.2, 3.0, 0.12), (0, 0, 0), mat("paint", "FF7A1A"), bevel=0.05); cyl(0.85, 0.16, (0, 0, 0.14), mat("rubber", "20242B"), seg=48)
    box((1.4, 0.4, 0.7), (0, 0.7, 0.55), mat("rubber", "20242B"), rot=(math.radians(-14), 0, 0), bevel=0.1)
    for sx in (-1, 1): box((0.28, 1.3, 0.14), (sx * 0.75, -0.1, 0.3), mat("rubber", "20242B"), bevel=0.05)
    box((1.5, 0.5, 0.14), (0, -0.55, 0.5), mat("fabric", "E9EDF2"), bevel=0.05); box((1.3, 0.34, 0.14), (0, -0.0, 0.52), mat("fabric", "E9EDF2"), bevel=0.05)
    for y in (-0.55, 0.0): cyl(0.1, 0.18, (0, y, 0.6), mat("metal", "D7DCE3"), seg=20)
    return (0, 28)
def boots_ski():
    s = mat("paint", "1E6FE0"); k = mat("rubber", "20242B"); w = mat("paint", "F4F7FB")
    box((1.1, 3.0, 0.25), (0, -0.2, -1.0), k, bevel=0.08)
    box((1.1, 2.4, 1.0), (0, -0.55, -0.45), s, bevel=0.3)
    cyl(0.62, 2.1, (0, 0.5, 0.45), s, r2=0.55, rot=(math.radians(-8), 0, 0), seg=48); cyl(0.5, 0.2, (0, 0.62, 1.55), w, seg=40)
    box((0.95, 0.2, 0.25), (0, -0.4, -0.02), w, bevel=0.04)
    for i, z in enumerate((-0.3, 0.2, 0.7)):
        box((0.5, 0.12, 0.22), (0, -0.75 + i * 0.1 + 0.18, z + 0.1), mat("metal", "D7DCE3"), rot=(math.radians(-8), 0, 0), bevel=0.03)
    box((0.9, 0.5, 1.2), (0, 0.4, 1.2), w, bevel=0.15, rot=(math.radians(-8), 0, 0))
    return (math.radians(-35), 18)
def boots_board():
    f = mat("fabric", "F4F7FB"); o = mat("paint", "FF7A1A"); k = mat("rubber", "20242B")
    box((1.05, 3.0, 0.3), (0, -0.2, -1.0), k, bevel=0.1); box((1.0, 1.0, 0.18), (0, 0.9, -0.82), o, bevel=0.06)
    box((1.0, 2.4, 1.0), (0, -0.55, -0.45), f, bevel=0.3)
    cyl(0.58, 2.0, (0, 0.5, 0.35), f, r2=0.62, rot=(math.radians(-7), 0, 0), seg=48); tor(0.6, 0.12, (0, 0.62, 1.38), mat("fabric", "FF7A1A"), scale=(1, 1, 0.6))
    for i in range(6):
        y = -1.0 + i * 0.35; z = -0.05 + i * 0.28
        box((0.55, 0.1, 0.07), (0, y + 0.05, z + 0.55 + 0.0), mat("fabric", "20242B"), rot=(math.radians(-35), 0, 0), bevel=0.02)
        cyl(0.06, 0.1, (-0.28, y + 0.03, z + 0.55), mat("metal", "C5CAD3"), rot=(math.radians(55), 0, 0), seg=12); cyl(0.06, 0.1, (0.28, y + 0.03, z + 0.55), mat("metal", "C5CAD3"), rot=(math.radians(55), 0, 0), seg=12)
    return (math.radians(-35), 18)
def helmet():
    r = 1.6; s = mat("paint", "E23B2E"); w = mat("paint", "F4F7FB")
    sph(r, (0, 0, 0), s, (1.0, 1.15, 0.9)); box((3.4, 3.4, 1.4), (0, 0, -1.1), mat("paint", "E23B2E"), bevel=0.0).hide_render = True
    # coupe basse : cône du bas en plan de coupe visuel
    sph(r * 0.96, (0, 0, -0.1), mat("rubber", "20242B"), (1.0, 1.12, 0.78)).location.z = -0.35
    sph(r, (0, 0, 0.12), s, (1.0, 1.15, 0.9))
    box((2.4, 0.18, 0.5), (0, -1.55, 0.05), mat("rubber", "20242B"), bevel=0.06, rot=(math.radians(8), 0, 0)); cyl(1.65, 0.12, (0, 0, -0.35), mat("rubber", "20242B"), seg=64).scale = (1, 1.15, 1)
    for x in (-0.55, 0, 0.55): box((0.22, 1.6, 0.14), (x, 0.0, 1.38), w, bevel=0.04, rot=(0, 0, 0))
    for sx in (-1, 1): box((0.22, 0.5, 0.7), (sx * 1.62, 0.0, -0.2), mat("rubber", "20242B"), bevel=0.06); tor(0.4, 0.05, (sx * 1.25, -0.2, -0.65), mat("fabric", "20242B"), rot=(math.radians(90), 0, 0), scale=(0.7, 1, 1))
    return (0, 14)
def goggles():
    st = mat("fabric", "20242B"); fr = mat("paint", "20242B"); L = mat("glass", "FF8A2A")
    tor(1.7, 0.16, (0, 0.2, 0), st, rot=(math.radians(90), 0, 0), scale=(1.12, 0.52, 1)).location.y = 0.7
    box((3.0, 0.5, 1.5), (0, -0.3, 0), fr, bevel=0.35); box((2.7, 0.3, 1.25), (0, -0.6, 0), L, bevel=0.3)
    box((0.3, 0.3, 0.5), (0, -0.62, -0.2), fr, bevel=0.08)
    box((2.2, 0.12, 0.28), (0, -0.7, 0.45), mat("glow", "FFE6B0"), bevel=0.05).scale.x = 0.9
    box((0.3, 0.4, 0.6), (-1.5, -0.1, 0.0), mat("rubber", "E23B2E"), bevel=0.05); box((0.3, 0.4, 0.6), (1.5, -0.1, 0.0), mat("rubber", "E23B2E"), bevel=0.05)
    return (0, 10)
def gloves():
    b = mat("fabric", "E23B2E"); c = mat("rubber", "20242B"); g = mat("fabric", "20242B")
    box((1.4, 0.8, 1.6), (0, 0, 0), b, bevel=0.3)
    for i, x in enumerate((-0.52, -0.17, 0.18, 0.52)):
        h = 1.1 - abs(i - 1.5) * 0.12 - (0.1 if i == 3 else 0.0); cyl(0.19, h, (x, 0, 0.8 + h / 2 - 0.1), b, seg=24); sph(0.19, (x, 0, 0.8 + h - 0.1), b, seg=24)
    cyl(0.22, 0.9, (-0.85, 0, 0.3), b, rot=(0, math.radians(35), 0), seg=24); sph(0.22, (-1.12, 0, 0.62), b, seg=24)
    box((1.6, 0.95, 1.0), (0, 0, -1.2), c, bevel=0.2); box((1.65, 1.0, 0.22), (0, 0, -0.78), mat("fabric", "F4F7FB"), bevel=0.05)
    box((0.9, 0.12, 0.7), (0, -0.4, 0.0), g, bevel=0.1)
    return (0, 14)
def jacket():
    b = mat("fabric", "1E6FE0"); w = mat("fabric", "F4F7FB"); k = mat("fabric", "20242B")
    box((2.6, 1.4, 3.0), (0, 0, 0), b, bevel=0.35)
    for sx in (-1, 1): cyl(0.55, 3.0, (sx * 1.75, 0, 0.0), b, r2=0.48, rot=(0, math.radians(sx * -22), 0), seg=32); cyl(0.5, 0.35, (sx * 2.35, 0, -1.4), k, seg=32, rot=(0, math.radians(sx * -22), 0))
    sph(0.95, (0, 0.4, 1.45), b, (1.1, 0.9, 0.7)); tor(0.85, 0.27, (0, 0.0, 1.5), mat("fabric", "FF7A1A"), scale=(1, 1, 0.6))
    box((0.1, 0.1, 3.0), (0, -0.74, 0.0), mat("metal", "D7DCE3"), bevel=0.02); box((2.6, 1.42, 0.5), (0, 0, -1.35), w, bevel=0.2)
    for sx in (-1, 1): box((0.9, 0.14, 0.12), (sx * 0.8, -0.74, -0.4), k, bevel=0.03)
    box((0.5, 0.15, 0.5), (0.8, -0.75, 0.7), mat("paint", "FF7A1A"), bevel=0.06)
    return (0, 14)
def pants():
    b = mat("fabric", "20242B"); w = mat("fabric", "FF7A1A")
    box((2.5, 1.2, 0.8), (0, 0, 1.6), b, bevel=0.2); box((2.5, 1.22, 0.14), (0, 0, 1.35), w, bevel=0.03)
    for sx in (-1, 1): cyl(0.7, 3.1, (sx * 0.65, 0, -0.1), b, r2=0.62, seg=32); cyl(0.66, 0.4, (sx * 0.65, 0, -1.55), w, seg=32); box((0.55, 0.1, 0.5), (sx * 0.65, -0.62, 0.7), w, bevel=0.03)
    box((0.18, 0.12, 0.45), (0, -0.62, 1.3), mat("metal", "D7DCE3"), bevel=0.02)
    return (0, 14)
def bag():
    b = mat("fabric", "FF7A1A"); k = mat("fabric", "20242B"); w = mat("fabric", "F4F7FB")
    box((2.3, 1.2, 3.0), (0, 0, 0), b, bevel=0.45); box((1.8, 0.6, 1.2), (0, -0.85, -0.55), k, bevel=0.22); box((1.8, 0.2, 0.7), (0, -0.78, 0.9), mat("fabric", "E23B2E"), bevel=0.12)
    sph(0.5, (0, 0.0, 1.62), b, (1.3, 0.7, 0.5)); tor(0.45, 0.1, (0, 0, 1.75), k, rot=(math.radians(90), 0, 0))
    box((0.22, 0.14, 2.4), (-0.8, -0.7, 0.2), w, bevel=0.03); box((0.22, 0.14, 2.4), (0.8, -0.7, 0.2), w, bevel=0.03)
    for sx in (-1, 1): cyl(0.1, 0.16, (sx * 1.18, -0.2, 0.5), mat("metal", "D7DCE3"), rot=(0, math.radians(90), 0), seg=16)
    cyl(0.07, 0.16, (0.0, -0.9, 0.2), mat("metal", "D7DCE3"), rot=(math.radians(90), 0, 0), seg=16)
    return (0, 14)
def accessory():
    r = mat("fabric", "E23B2E"); w = mat("fabric", "F4F7FB")
    sph(1.5, (0, 0, 0), r, (1, 1, 1.0)); cyl(1.55, 0.75, (0, 0, -0.95), w, seg=56); tor(1.52, 0.09, (0, 0, -0.62), w)
    for i in range(10):
        a = math.radians(i * 36); box((0.08, 0.1, 1.9), (math.cos(a) * 1.45 * 0.62, math.sin(a) * 1.45 * 0.62, 0.55), r, rot=(math.sin(a) * 0.5, -math.cos(a) * 0.5, 0), bevel=0.0)
    for k in range(9): box((0.9, 0.07, 0.2), (0, 0.0, -1.2 + 0.0), w, bevel=0.0).hide_render = True
    for i in range(14):
        a = math.radians(i * 360 / 14); box((0.14, 0.14, 0.5), (math.cos(a) * 1.58, math.sin(a) * 1.58, -0.95), mat("fabric", "D9DEE6"), bevel=0.0)
    sph(0.55, (0, 0, 1.55), w, seg=24)
    return (0, 14)
def trail():
    ice = mat("glow", "5FD4FF"); sn = mat("snow", "F4F9FF"); g = mat("glow", "FFFFFF")
    pts = [(-2.4, 0, -0.9), (-1.2, 0, -0.45), (0.0, 0, 0.35), (1.0, 0, 0.8), (2.2, 0, 1.0)]
    tube(pts, 0.3, mat("glow", "7FDBFF")); tube([(x, 0.05, z + 0.12) for x, _, z in pts], 0.16, mat("snow", "FFFFFF"))
    import random; rr = random.Random(3)
    for i in range(18):
        t = rr.random(); x = -2.2 + t * 4.4; z = -0.8 + t * 1.8 + rr.uniform(-0.9, 0.9); sph(rr.uniform(0.08, 0.22), (x, rr.uniform(-0.3, 0.3), z), sn, seg=16)
    for (x, z, s) in ((1.5, 1.6, 0.42), (-0.6, 1.2, 0.3), (0.2, -0.9, 0.28)):
        box((0.1 * s * 4, 0.05, s * 2), (x, 0, z), g, bevel=0.0); box((s * 2, 0.05, 0.1 * s * 4), (x, 0, z), g, bevel=0.0)
    return (0, 12)
def emote():
    sk = mat("rubber", "F2C79A"); sk.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.55; ar = mat("glow", "5FD4FF"); cf = mat("fabric", "1E6FE0")
    box((1.5, 0.6, 1.6), (0, 0, -0.2), sk, bevel=0.3)
    for i, (x, h, rz) in enumerate(((-0.62, 1.2, 8), (-0.2, 1.5, 3), (0.22, 1.45, -3), (0.62, 1.1, -8))):
        cyl(0.18, h, (x, 0, 0.6 + h / 2), sk, rot=(0, math.radians(rz), 0), seg=24); sph(0.18, (x + math.sin(math.radians(rz)) * h / 2 * 0.0, 0, 0.6 + h), sk, seg=24)
    cyl(0.22, 1.0, (-1.0, 0, 0.0), sk, rot=(0, math.radians(55), 0), seg=24); sph(0.22, (-1.38, 0, 0.42), sk, seg=24)
    box((1.6, 0.8, 0.9), (0, 0, -1.6), cf, bevel=0.2); box((1.65, 0.85, 0.2), (0, 0, -1.2), mat("fabric", "F4F7FB"), bevel=0.05)
    for r_, a0 in ((2.1, 0), (2.7, 1)):
        c = tube([(math.cos(math.radians(a)) * r_ + 0.0, 0, math.sin(math.radians(a)) * r_ + 0.2) for a in (20 + a0 * 0, 45, 70)], 0.07, ar); c.location = (1.3, 0, 0) if False else (0, 0, 0)
    for r_ in (2.3, 2.9):
        tube([(1.0 + math.cos(math.radians(a)) * r_ * 0.55, 0, 0.5 + math.sin(math.radians(a)) * r_ * 0.8) for a in (-30, 0, 30)], 0.07, ar)
    return (0, 12)
def title():
    rb = mat("fabric", "E23B2E"); dk = mat("fabric", "9C2118"); gd = mat("gold")
    disc([(-1.9, -1.0), (1.9, -1.0), (1.9, 1.0), (-1.9, 1.0)], 0.3, (0, 0, 0), rb, bevel=0.1)
    for sx in (-1, 1):
        disc([(0, -1.0), (1.0 * sx, -1.0), (1.4 * sx, 0.0), (1.0 * sx, 1.0), (0, 1.0)], 0.22, (sx * 2.05, 0.14, -0.55), dk, bevel=0.06)
        disc([(0, 0.7), (0.0, 0.0), (0.45 * sx, 0.0)], 0.3, (sx * 2.45, 0.1, -0.7), mat("fabric", "6B130C"), bevel=0.0)
    box((3.6, 0.1, 0.12), (0, -0.2, 0.75), gd, bevel=0.0); box((3.6, 0.1, 0.12), (0, -0.2, -0.75), gd, bevel=0.0)
    pts = []
    for i in range(10): r = 0.58 if i % 2 == 0 else 0.25; a = math.pi / 2 + i * math.pi / 5; pts.append((r * math.cos(a), r * math.sin(a)))
    disc(pts, 0.14, (0, -0.2, 0.0), gd, bevel=0.03)
    return (0, 8)
def badge():
    gd = mat("gold"); bl = mat("paint", "1E6FE0"); dk = mat("paint", "0F3D91"); w = mat("paint", "F4F7FB")
    outer = [(-1.7, 1.6), (1.7, 1.6), (1.7, -0.2), (1.3, -1.0), (0.0, -2.1), (-1.3, -1.0), (-1.7, -0.2)]
    disc(outer, 0.3, (0, 0, 0), gd, bevel=0.1)
    inner = [(-1.4, 1.3), (1.4, 1.3), (1.4, -0.1), (1.1, -0.8), (0.0, -1.75), (-1.1, -0.8), (-1.4, -0.1)]
    disc(inner, 0.4, (0, -0.02, 0), bl, bevel=0.06)
    pts = []
    for i in range(10): r = 0.95 if i % 2 == 0 else 0.4; a = math.pi / 2 + i * math.pi / 5; pts.append((r * math.cos(a), r * math.sin(a)))
    disc(pts, 0.14, (0, -0.28, 0.2), w, bevel=0.03)
    for x in (-0.9, 0.9): box((0.18, 0.1, 0.18), (x, -0.3, 0.95), gd, bevel=0.0).hide_render = False
    return (0, 8)
ICONS = {"skis": skis, "snowboard": snowboard, "poles": poles, "bindings_ski": bindings_ski, "bindings_board": bindings_board, "boots_ski": boots_ski, "boots_board": boots_board, "helmet": helmet,
         "goggles": goggles, "gloves": gloves, "jacket": jacket, "pants": pants, "bag": bag, "accessory": accessory, "trail": trail, "emote": emote, "title": title, "badge": badge}
# orientation du groupe autour de Z (degrés) : certains objets sont posés en diagonale pour tenir dans le carré
YAW = {"skis": -28, "snowboard": -28, "poles": 20, "bindings_ski": -22, "bindings_board": -18, "boots_ski": -32, "boots_board": -32, "helmet": -20, "goggles": -12, "gloves": -14, "jacket": -10, "pants": -10, "bag": -26, "accessory": -22, "trail": 0, "emote": -8, "title": 0, "badge": 0}
PITCH = {"skis": 68, "snowboard": 66, "poles": 85, "bindings_ski": 60, "bindings_board": 58, "boots_ski": 80, "boots_board": 80, "helmet": 76, "goggles": 78, "gloves": 82, "jacket": 82, "pants": 82, "bag": 80, "accessory": 78, "trail": 86, "emote": 84, "title": 80, "badge": 82}
ROLL = {"skis": -50, "snowboard": -50, "bindings_ski": -35}

def studio():
    sc = bpy.context.scene; sc.render.engine = "CYCLES"; sc.cycles.samples = SAMPLES; sc.cycles.use_denoising = True; sc.cycles.device = "CPU"; sc.render.resolution_x = sc.render.resolution_y = RES
    sc.render.film_transparent = True; sc.render.image_settings.file_format = "PNG"; sc.render.image_settings.color_mode = "RGBA"; sc.view_settings.view_transform = "Standard"
    w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True; nt = w.node_tree; nt.nodes.clear(); out = nt.nodes.new("ShaderNodeOutputWorld"); bg = nt.nodes.new("ShaderNodeBackground"); bg.inputs[0].default_value = (0.62, 0.7, 0.85, 1); bg.inputs[1].default_value = 0.7; nt.links.new(bg.outputs[0], out.inputs[0])
    def area(loc, e, size):
        l = bpy.data.lights.new("a", "AREA"); l.energy = e; l.size = size; o = bpy.data.objects.new("a", l); sc.collection.objects.link(o); o.location = loc
        c = o.constraints.new("TRACK_TO"); c.target = bpy.data.objects["pivot"]; c.track_axis = "TRACK_NEGATIVE_Z"; c.up_axis = "UP_Y"
    area((-5, -6, 7), 900, 5); area((7, -4, 3), 400, 4); area((0, 6, 6), 300, 6)
def render(name, fn):
    bpy.ops.wm.read_factory_settings(use_empty=True); MATS.clear(); OBJS.clear()
    piv = bpy.data.objects.new("pivot", None); bpy.context.collection.objects.link(piv)
    fn()
    pm = Vector((1e9, 1e9, 1e9)); pM = Vector((-1e9, -1e9, -1e9))
    # pivot = centre de la boîte englobante ; on tourne les objets autour via un parent
    for o in OBJS: o.parent = piv
    piv.rotation_euler = (0, math.radians(ROLL.get(name, 0)) * 0, math.radians(YAW.get(name, 0)))
    bpy.context.view_layer.update()
    for o in OBJS:
        if o.type == "CURVE": continue
        for c in o.bound_box:
            p = o.matrix_world @ Vector(c); pm = Vector((min(pm[i], p[i]) for i in range(3))); pM = Vector((max(pM[i], p[i]) for i in range(3)))
    for o in OBJS:
        if o.type == "CURVE":
            for sp in o.data.splines:
                for bp in sp.bezier_points:
                    p = o.matrix_world @ bp.co; pm = Vector((min(pm[i], p[i]) for i in range(3))); pM = Vector((max(pM[i], p[i]) for i in range(3)))
    ctr = (pm + pM) / 2; size = pM - pm
    studio()
    tgt = bpy.data.objects.new("tgt", None); bpy.context.collection.objects.link(tgt); tgt.location = ctr
    for l in [o for o in bpy.data.objects if o.type == "LIGHT"]:
        for c in l.constraints: c.target = tgt
    pitch = math.radians(PITCH.get(name, 78)); d = 20
    cam = bpy.data.cameras.new("c"); cam.type = "ORTHO"; co = bpy.data.objects.new("c", cam); bpy.context.collection.objects.link(co)
    co.location = ctr + Vector((0, -d * math.sin(pitch), d * math.cos(pitch)))
    if name in ("skis", "snowboard", "bindings_ski", "bindings_board"): co.location = ctr + Vector((0, -d * math.sin(math.radians(62)), d * math.cos(math.radians(62))))
    c = co.constraints.new("TRACK_TO"); c.target = tgt; c.track_axis = "TRACK_NEGATIVE_Z"; c.up_axis = "UP_Y"; bpy.context.scene.camera = co
    # projeter la boîte pour cadrer
    bpy.context.view_layer.update(); inv = co.matrix_world.inverted(); xs = []; ys = []
    for x in (pm.x, pM.x):
        for y in (pm.y, pM.y):
            for z in (pm.z, pM.z): q = inv @ Vector((x, y, z)); xs.append(q.x); ys.append(q.y)
    cam.ortho_scale = max(max(xs) - min(xs), max(ys) - min(ys)) * 1.12
    bpy.context.scene.render.filepath = os.path.join(OUT, f"slot_{name}.png"); bpy.ops.render.render(write_still=True); print("RENDU", name, flush=True)

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for n in (WHICH or list(ICONS)): render(n, ICONS[n])
