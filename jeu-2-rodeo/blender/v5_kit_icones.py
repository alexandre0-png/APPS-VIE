# Rodeo / Wild Rush : boite a outils des ICONES d'interface (lot art4). Rendu Cycles de petits objets low-poly brillants
# sur fond transparent, eclairage chaud (cle chaude haut-gauche, contre-jour froid, liseré arriere), ciel en degrade pour
# les reflets metalliques. Le contour sombre et l'ombre portee douce sont ajoutes ensuite par v5_icones_post.py (PIL).
# Convention : l'objet regarde -Y (vers la camera), Z en haut. Couleurs en hexadecimal sRGB.
import bpy, bmesh, math, os
from mathutils import Vector, Matrix, Euler

_MATS = {}


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _MATS.clear()


def hexlin(h):
    def c(v):
        v /= 255.0
        return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4
    return (c(int(h[0:2], 16)), c(int(h[2:4], 16)), c(int(h[4:6], 16)), 1.0)


def mat(hexc, rough=0.38, metal=0.0, emit=0.0, coat=0.25, spec=0.5):
    key = (hexc, rough, metal, emit, coat, spec)
    if key in _MATS:
        return _MATS[key]
    m = bpy.data.materials.new("M_" + hexc)
    m.use_nodes = True
    p = m.node_tree.nodes.get("Principled BSDF")
    p.inputs["Base Color"].default_value = hexlin(hexc)
    p.inputs["Roughness"].default_value = rough
    p.inputs["Metallic"].default_value = metal
    if "Coat Weight" in p.inputs:
        p.inputs["Coat Weight"].default_value = coat
        p.inputs["Coat Roughness"].default_value = 0.15
    if "Specular IOR Level" in p.inputs:
        p.inputs["Specular IOR Level"].default_value = spec
    if emit > 0:
        p.inputs["Emission Color"].default_value = hexlin(hexc)
        p.inputs["Emission Strength"].default_value = emit
    _MATS[key] = m
    return m


GOLD = dict(rough=0.3, metal=0.4, coat=0.5)
SILVER = dict(rough=0.3, metal=0.5, coat=0.4)


def _fin(o, hexc, bevel=0.0, seg=3, smooth=True, angle=50, **mk):
    o.data.materials.clear()
    o.data.materials.append(mat(hexc, **mk))
    if bevel > 0:
        m = o.modifiers.new("bev", "BEVEL")
        m.width = bevel
        m.segments = seg
        m.limit_method = "ANGLE"
        m.angle_limit = math.radians(30)
        m.harden_normals = False
    if smooth:
        for p in o.data.polygons:
            p.use_smooth = True
        try:
            m2 = o.modifiers.new("ws", "WEIGHTED_NORMAL")
            m2.keep_sharp = True
        except Exception:
            pass
        try:
            bpy.context.view_layer.objects.active = o
            bpy.ops.object.shade_auto_smooth(angle=math.radians(angle))
        except Exception:
            pass
    return o


def _place(o, loc, rot):
    o.location = loc
    o.rotation_euler = rot
    return o


def box(hexc, loc, size, rot=(0, 0, 0), bevel=None, seg=3, **mk):
    bpy.ops.mesh.primitive_cube_add(location=(0, 0, 0))
    o = bpy.context.active_object
    o.scale = (size[0] / 2, size[1] / 2, size[2] / 2)
    bpy.ops.object.transform_apply(scale=True)
    _place(o, loc, rot)
    b = min(size) * 0.18 if bevel is None else bevel
    return _fin(o, hexc, b, seg, **mk)


def cyl(hexc, loc, r, h, rot=(0, 0, 0), v=40, bevel=None, seg=3, r2=None, **mk):
    if r2 is None:
        bpy.ops.mesh.primitive_cylinder_add(vertices=v, radius=r, depth=h)
    else:
        bpy.ops.mesh.primitive_cone_add(vertices=v, radius1=r, radius2=r2, depth=h)
    o = bpy.context.active_object
    _place(o, loc, rot)
    b = min(r, h) * 0.2 if bevel is None else bevel
    return _fin(o, hexc, b, seg, **mk)


def sph(hexc, loc, r, sc=(1, 1, 1), rot=(0, 0, 0), seg=32, rings=16, smooth=True, **mk):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=seg, ring_count=rings, radius=r)
    o = bpy.context.active_object
    o.scale = sc
    bpy.ops.object.transform_apply(scale=True)
    _place(o, loc, rot)
    return _fin(o, hexc, 0, smooth=smooth, angle=80, **mk)


def torus(hexc, loc, R, r, rot=(0, 0, 0), maj=48, mino=16, arc=None, **mk):
    if arc is None:
        bpy.ops.mesh.primitive_torus_add(major_segments=maj, minor_segments=mino, major_radius=R, minor_radius=r)
        o = bpy.context.active_object
    else:
        # arc de tore (anse de cadenas, poignee) : de arc[0] a arc[1] degres dans le plan XZ local (XY du tore)
        bm = bmesh.new()
        a0, a1 = math.radians(arc[0]), math.radians(arc[1])
        rings = []
        for i in range(maj + 1):
            a = a0 + (a1 - a0) * i / maj
            c = Vector((math.cos(a) * R, math.sin(a) * R, 0))
            n = Vector((math.cos(a), math.sin(a), 0))
            ring = []
            for j in range(mino):
                b = 2 * math.pi * j / mino
                ring.append(bm.verts.new(c + n * math.cos(b) * r + Vector((0, 0, 1)) * math.sin(b) * r))
            rings.append(ring)
        for i in range(maj):
            for j in range(mino):
                bm.faces.new((rings[i][j], rings[i][(j + 1) % mino], rings[i + 1][(j + 1) % mino], rings[i + 1][j]))
        for ring in (rings[0], rings[-1]):
            bm.faces.new(ring)
        me = bpy.data.meshes.new("arc")
        bm.to_mesh(me)
        bm.free()
        o = bpy.data.objects.new("arc", me)
        bpy.context.scene.collection.objects.link(o)
        bpy.context.view_layer.objects.active = o
    _place(o, loc, rot)
    return _fin(o, hexc, 0, angle=80, **mk)


def poly(hexc, pts, depth, loc=(0, 0, 0), rot=(0, 0, 0), bevel=0.06, seg=4, **mk):
    """Polygone 2D (x, z) extrude en profondeur le long de Y (face vers -Y, la camera)."""
    bm = bmesh.new()
    vs = [bm.verts.new((x, -depth / 2, z)) for x, z in pts]
    f = bm.faces.new(vs)
    bmesh.ops.recalc_face_normals(bm, faces=[f])
    r = bmesh.ops.extrude_face_region(bm, geom=[f])
    nv = [e for e in r["geom"] if isinstance(e, bmesh.types.BMVert)]
    bmesh.ops.translate(bm, verts=nv, vec=(0, depth, 0))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    me = bpy.data.meshes.new("poly")
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new("poly", me)
    bpy.context.scene.collection.objects.link(o)
    bpy.context.view_layer.objects.active = o
    _place(o, loc, rot)
    return _fin(o, hexc, bevel, seg, **mk)


def lathe(hexc, prof, loc=(0, 0, 0), rot=(0, 0, 0), v=48, **mk):
    """Solide de revolution autour de Z a partir d'un profil [(rayon, z), ...] (du bas vers le haut)."""
    bm = bmesh.new()
    rings = []
    for r, z in prof:
        ring = []
        for i in range(v):
            a = 2 * math.pi * i / v
            ring.append(bm.verts.new((math.cos(a) * max(r, 1e-4), math.sin(a) * max(r, 1e-4), z)))
        rings.append(ring)
    for k in range(len(rings) - 1):
        for i in range(v):
            bm.faces.new((rings[k][i], rings[k][(i + 1) % v], rings[k + 1][(i + 1) % v], rings[k + 1][i]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    me = bpy.data.meshes.new("lathe")
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new("lathe", me)
    bpy.context.scene.collection.objects.link(o)
    bpy.context.view_layer.objects.active = o
    _place(o, loc, rot)
    return _fin(o, hexc, 0, angle=60, **mk)


def text3d(hexc, s, loc, size, depth=0.08, bevel=0.02, font=None, rot=(math.pi / 2, 0, 0), **mk):
    cu = bpy.data.curves.new("txt", "FONT")
    cu.body = s
    cu.align_x = "CENTER"
    cu.align_y = "CENTER"
    cu.size = size
    cu.extrude = depth
    cu.bevel_depth = bevel
    cu.bevel_resolution = 3
    if font and os.path.exists(font):
        cu.font = bpy.data.fonts.load(font)
    o = bpy.data.objects.new("txt", cu)
    bpy.context.scene.collection.objects.link(o)
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    _place(o, loc, rot)
    bpy.ops.object.convert(target="MESH")
    o = bpy.context.active_object
    return _fin(o, hexc, 0, angle=40, **mk)


def star_pts(n=5, ro=1.0, ri=0.45, rot=90):
    pts = []
    for i in range(2 * n):
        r = ro if i % 2 == 0 else ri
        a = math.radians(rot) + math.pi * i / n
        pts.append((math.cos(a) * r, math.sin(a) * r))
    return pts


def circle_pts(r, n=48, cx=0, cz=0, a0=0, a1=360):
    return [(cx + math.cos(math.radians(a0 + (a1 - a0) * i / n)) * r, cz + math.sin(math.radians(a0 + (a1 - a0) * i / n)) * r) for i in range(n)]


def join(objs, hexc=None):
    """Fusionne des objets (applique les modificateurs) ; garde les materiaux par face."""
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    return bpy.context.active_object


# ---------------- scene, lumieres, camera, rendu ----------------
def _world():
    w = bpy.data.worlds.new("Ciel")
    w.use_nodes = True
    nt = w.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputWorld")
    bg = nt.nodes.new("ShaderNodeBackground")
    tc = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    mr = nt.nodes.new("ShaderNodeMapRange")
    mr.inputs["From Min"].default_value = -1
    mr.inputs["From Max"].default_value = 1
    nt.links.new(tc.outputs["Generated"], sep.inputs[0])
    nt.links.new(sep.outputs["Z"], mr.inputs["Value"])
    nt.links.new(mr.outputs["Result"], ramp.inputs["Fac"])
    cr = ramp.color_ramp
    cr.elements[0].position = 0.0
    cr.elements[0].color = hexlin("5A3E2E")
    cr.elements[1].position = 1.0
    cr.elements[1].color = hexlin("9FD3FF")
    e = cr.elements.new(0.5)
    e.color = hexlin("FFE9C4")
    e2 = cr.elements.new(0.42)
    e2.color = hexlin("A87A52")
    nt.links.new(ramp.outputs["Color"], bg.inputs["Color"])
    bg.inputs["Strength"].default_value = 0.9
    nt.links.new(bg.outputs[0], out.inputs[0])
    bpy.context.scene.world = w


def _sun(name, direction, color, strength, angle=12):
    ld = bpy.data.lights.new(name, "SUN")
    ld.energy = strength
    ld.color = color
    ld.angle = math.radians(angle)
    o = bpy.data.objects.new(name, ld)
    bpy.context.scene.collection.objects.link(o)
    d = Vector(direction).normalized()
    o.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    return o


def setup_scene(res=512, samples=64):
    s = bpy.context.scene
    s.render.engine = "CYCLES"
    s.cycles.device = "CPU"
    s.cycles.samples = samples
    s.cycles.use_denoising = True
    s.cycles.max_bounces = 6
    s.render.film_transparent = True
    s.render.resolution_x = res
    s.render.resolution_y = res
    s.render.resolution_percentage = 100
    s.render.image_settings.file_format = "PNG"
    s.render.image_settings.color_mode = "RGBA"
    s.view_settings.view_transform = "Standard"
    s.view_settings.look = "None"
    s.view_settings.exposure = 0.0
    _world()
    # cle chaude (haut gauche avant), contre-jour froid (droite), liseré arriere
    _sun("Cle", (-0.55, -0.8, 1.0), (1.0, 0.9, 0.76), 3.2, 14)
    _sun("Remplissage", (1.0, -0.5, 0.25), (0.72, 0.84, 1.0), 1.1, 30)
    _sun("Lisere", (0.3, 1.0, 0.7), (1.0, 0.97, 0.92), 2.6, 10)


def _mesh_points():
    dg = bpy.context.evaluated_depsgraph_get()
    pts = []
    for o in bpy.context.scene.objects:
        if o.type != "MESH":
            continue
        oe = o.evaluated_get(dg)
        me = oe.to_mesh()
        mw = o.matrix_world
        pts.extend(mw @ v.co for v in me.vertices)
        oe.to_mesh_clear()
    return pts


def frame_camera(view=(0.35, -1.0, 0.42), margin=0.16, aspect=1.0, lens=None):
    """Camera orthographique cadree sur tous les maillages ; aspect = largeur / hauteur de l'image."""
    s = bpy.context.scene
    pts = _mesh_points()
    c = sum(pts, Vector()) / len(pts)
    mn = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    mx = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    c = (mn + mx) / 2
    cd = bpy.data.cameras.new("Cam")
    cam = bpy.data.objects.new("Cam", cd)
    s.collection.objects.link(cam)
    s.camera = cam
    cd.type = "ORTHO"
    d = Vector(view).normalized()
    cam.location = c + d * 50
    cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    cd.clip_end = 200
    bpy.context.view_layer.update()
    inv = cam.matrix_world.inverted()
    loc = [inv @ p for p in pts]
    xs = [p.x for p in loc]
    ys = [p.y for p in loc]
    w = max(xs) - min(xs)
    h = max(ys) - min(ys)
    # recentrer
    off = cam.matrix_world.to_3x3() @ Vector(((max(xs) + min(xs)) / 2, (max(ys) + min(ys)) / 2, 0))
    cam.location = cam.location + off
    if aspect >= 1:
        cd.sensor_fit = "HORIZONTAL"
        cd.ortho_scale = max(w, h * aspect) * (1 + 2 * margin)
    else:
        cd.sensor_fit = "VERTICAL"
        cd.ortho_scale = max(h, w / aspect) * (1 + 2 * margin)
    return cam


def render(path, res=512, aspect=1.0, view=(0.35, -1.0, 0.42), margin=0.16, samples=64):
    s = bpy.context.scene
    if aspect >= 1:
        s.render.resolution_x = int(res * aspect)
        s.render.resolution_y = res
    else:
        s.render.resolution_x = res
        s.render.resolution_y = int(res / aspect)
    s.cycles.samples = samples
    frame_camera(view, margin, aspect)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    s.render.filepath = path
    bpy.ops.render.render(write_still=True)
    return path
