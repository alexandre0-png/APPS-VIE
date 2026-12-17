# Rendu Cycles (Blender) d'éléments d'interface en glace et neige photoréalistes. Usage : python3 ui_render.py <out_dir> <nom...>
import bpy, bmesh, math, random, sys, os
from mathutils import Vector
OUT = sys.argv[1]; WHICH = sys.argv[2:]
SC = 2  # facteur de résolution par rapport au kit 1x

def clean():
    bpy.ops.wm.read_factory_settings(use_empty=True)

def rrect_points(w, h, r, n=10):
    pts = []
    for cx, cy, a0 in ((w / 2 - r, h / 2 - r, 0), (-w / 2 + r, h / 2 - r, 90), (-w / 2 + r, -h / 2 + r, 180), (w / 2 - r, -h / 2 + r, 270)):
        for i in range(n + 1):
            a = math.radians(a0 + 90 * i / n); pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return pts

def slab_mesh(name, w, h, r, depth, bevel):
    bm = bmesh.new(); vs = [bm.verts.new((x, 0, y)) for (x, y) in rrect_points(w, h, r)]  # plan XZ, épaisseur selon Y
    f = bm.faces.new(vs); res = bmesh.ops.extrude_face_region(bm, geom=[f]); ex = [v for v in res["geom"] if isinstance(v, bmesh.types.BMVert)]
    bmesh.ops.translate(bm, vec=(0, depth, 0), verts=ex)
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free(); o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o)
    bv = o.modifiers.new("b", "BEVEL"); bv.width = bevel; bv.segments = 5; bv.limit_method = "ANGLE"; bv.angle_limit = math.radians(35); bv.harden_normals = False
    sd = o.modifiers.new("s", "SUBSURF"); sd.levels = 1; sd.render_levels = 2
    for p in me.polygons: p.use_smooth = True
    return o

def mat_ice(tint, rough=0.14, frost=0.6, seed=1, glow=0.0, gold=False):
    m = bpy.data.materials.new("ice"); m.use_nodes = True; nt = m.node_tree; nt.nodes.clear(); L = nt.links
    out = nt.nodes.new("ShaderNodeOutputMaterial"); pb = nt.nodes.new("ShaderNodeBsdfPrincipled")
    tc = nt.nodes.new("ShaderNodeTexCoord"); mp = nt.nodes.new("ShaderNodeMapping"); mp.inputs["Location"].default_value = (seed, seed * 2, 0)
    L.new(tc.outputs["Object"], mp.inputs["Vector"])
    n1 = nt.nodes.new("ShaderNodeTexNoise"); n1.inputs["Scale"].default_value = 0.35; n1.inputs["Detail"].default_value = 8; n1.inputs["Roughness"].default_value = 0.6; L.new(mp.outputs[0], n1.inputs["Vector"])
    n2 = nt.nodes.new("ShaderNodeTexNoise"); n2.inputs["Scale"].default_value = 3.0; n2.inputs["Detail"].default_value = 12; L.new(mp.outputs[0], n2.inputs["Vector"])
    vo = nt.nodes.new("ShaderNodeTexVoronoi"); vo.feature = "DISTANCE_TO_EDGE"; vo.inputs["Scale"].default_value = 0.22; L.new(mp.outputs[0], vo.inputs["Vector"])
    cr = nt.nodes.new("ShaderNodeMapRange"); cr.inputs["From Min"].default_value = 0.0; cr.inputs["From Max"].default_value = 0.035; cr.inputs["To Min"].default_value = 1.0; cr.inputs["To Max"].default_value = 0.0; cr.clamp = True; L.new(vo.outputs["Distance"], cr.inputs["Value"])
    fr = nt.nodes.new("ShaderNodeMapRange"); fr.inputs["From Min"].default_value = 0.45; fr.inputs["From Max"].default_value = 0.8; L.new(n1.outputs["Fac"], fr.inputs["Value"])
    mx = nt.nodes.new("ShaderNodeMath"); mx.operation = "MAXIMUM"; L.new(fr.outputs[0], mx.inputs[0]); L.new(cr.outputs[0], mx.inputs[1])
    mxf = nt.nodes.new("ShaderNodeMath"); mxf.operation = "MULTIPLY"; mxf.inputs[1].default_value = frost * 0.7; L.new(mx.outputs[0], mxf.inputs[0])
    col = nt.nodes.new("ShaderNodeMix"); col.data_type = "RGBA"; col.inputs[6].default_value = tint + (1,); col.inputs[7].default_value = (min(1, tint[0] * 0.6 + 0.4), min(1, tint[1] * 0.6 + 0.4), min(1, tint[2] * 0.6 + 0.4), 1); L.new(mxf.outputs[0], col.inputs[0])
    sep = nt.nodes.new("ShaderNodeSeparateXYZ"); L.new(tc.outputs["Object"], sep.inputs[0]); gz = nt.nodes.new("ShaderNodeMapRange"); gz.inputs["From Min"].default_value = -4.0; gz.inputs["From Max"].default_value = 4.0; gz.clamp = True; L.new(sep.outputs["Z"], gz.inputs["Value"])
    dk = nt.nodes.new("ShaderNodeMix"); dk.data_type = "RGBA"; dk.inputs[6].default_value = (tint[0] * 0.35, tint[1] * 0.55, tint[2] * 0.85, 1); L.new(gz.outputs[0], dk.inputs[0]); L.new(col.outputs[2], dk.inputs[7]); col = dk
    bp = nt.nodes.new("ShaderNodeBump"); bp.inputs["Strength"].default_value = 0.35; bp.inputs["Distance"].default_value = 0.4; L.new(n2.outputs["Fac"], bp.inputs["Height"])
    pb.inputs["Roughness"].default_value = rough; pb.inputs["IOR"].default_value = 1.31
    pb.inputs["Transmission Weight"].default_value = 0.08; pb.inputs["Subsurface Weight"].default_value = 0.08; pb.inputs["Subsurface Radius"].default_value = (0.4, 0.9, 1.4); pb.inputs["Subsurface Scale"].default_value = 0.6
    pb.inputs["Coat Weight"].default_value = 0.22; pb.inputs["Coat Roughness"].default_value = 0.12
    L.new(col.outputs[2], pb.inputs["Base Color"]); L.new(col.outputs[2], pb.inputs["Subsurface Radius"]) if False else None
    L.new(bp.outputs[0], pb.inputs["Normal"]); L.new(mxf.outputs[0], pb.inputs["Roughness"]) if False else None
    if glow: pb.inputs["Emission Color"].default_value = tint + (1,); pb.inputs["Emission Strength"].default_value = glow
    L.new(pb.outputs[0], out.inputs[0]); return m

def mat_snow(seed=2):
    m = bpy.data.materials.new("snow"); m.use_nodes = True; nt = m.node_tree; nt.nodes.clear(); L = nt.links
    out = nt.nodes.new("ShaderNodeOutputMaterial"); pb = nt.nodes.new("ShaderNodeBsdfPrincipled")
    tc = nt.nodes.new("ShaderNodeTexCoord"); n = nt.nodes.new("ShaderNodeTexNoise"); n.inputs["Scale"].default_value = 18; n.inputs["Detail"].default_value = 10; L.new(tc.outputs["Object"], n.inputs["Vector"])
    bp = nt.nodes.new("ShaderNodeBump"); bp.inputs["Strength"].default_value = 0.5; bp.inputs["Distance"].default_value = 0.05; L.new(n.outputs["Fac"], bp.inputs["Height"])
    pb.inputs["Base Color"].default_value = (0.97, 0.985, 1.0, 1); pb.inputs["Roughness"].default_value = 0.55
    pb.inputs["Subsurface Weight"].default_value = 0.6; pb.inputs["Subsurface Radius"].default_value = (0.9, 0.95, 1.2); pb.inputs["Subsurface Scale"].default_value = 0.15
    pb.inputs["Specular IOR Level"].default_value = 0.8; pb.inputs["Emission Color"].default_value = (0.9, 0.95, 1.0, 1); pb.inputs["Emission Strength"].default_value = 0.18
    L.new(bp.outputs[0], pb.inputs["Normal"]); L.new(pb.outputs[0], out.inputs[0]); return m

def snow_strip(x0, x1, z, depth, seed, drip=True):
    rnd = random.Random(seed); objs = []
    x = x0
    while x < x1:
        r = depth * (0.55 + 0.6 * rnd.random())
        bpy.ops.mesh.primitive_uv_sphere_add(radius=1, segments=24, ring_count=14, location=(x, -depth * 0.1, z + r * 0.15 * rnd.random())); o = bpy.context.active_object
        o.scale = (r * 1.15, depth * (0.9 + 0.4 * rnd.random()), r * 0.85); objs.append(o); x += r * (0.9 + 0.5 * rnd.random())
    if drip:
        for o in list(objs)[::2]:
            if rnd.random() < 0.6:
                bpy.ops.mesh.primitive_uv_sphere_add(radius=1, segments=16, ring_count=10, location=(o.location.x + rnd.uniform(-0.2, 0.2) * depth, -depth * 0.1, z - o.scale.z * (0.9 + 0.6 * rnd.random()))); d = bpy.context.active_object
                d.scale = (depth * 0.22, depth * 0.5, depth * (0.35 + 0.5 * rnd.random())); objs.append(d)
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs: o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]; bpy.ops.object.join(); s = bpy.context.active_object
    rm = s.modifiers.new("rm", "REMESH"); rm.mode = "VOXEL"; rm.voxel_size = depth * 0.06
    sm = s.modifiers.new("sm", "SMOOTH"); sm.iterations = 6; sm.factor = 0.5
    for p in s.data.polygons: p.use_smooth = True
    return s

def scene(w_px, h_px, cam_w, cam_h, tilt=18):
    sc = bpy.context.scene; sc.render.engine = "CYCLES"; sc.cycles.samples = int(os.environ.get("SAMPLES", "96")); sc.view_settings.exposure = 0.0; sc.cycles.use_denoising = True; sc.cycles.device = "CPU"
    sc.render.resolution_x, sc.render.resolution_y = w_px, h_px; sc.render.film_transparent = True; sc.render.image_settings.file_format = "PNG"; sc.render.image_settings.color_mode = "RGBA"
    sc.view_settings.view_transform = "Standard"
    w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True; nt = w.node_tree; nt.nodes.clear(); out = nt.nodes.new("ShaderNodeOutputWorld"); bg = nt.nodes.new("ShaderNodeBackground")
    sky = nt.nodes.new("ShaderNodeTexSky"); sky.sky_type = "MULTIPLE_SCATTERING"
    bg.inputs[0].default_value = (0.55, 0.7, 0.95, 1); bg.inputs[1].default_value = 0.55; nt.links.new(bg.outputs[0], out.inputs[0])
    sun = bpy.data.lights.new("sun", "SUN"); sun.energy = 2.2; sun.angle = math.radians(6); so = bpy.data.objects.new("sun", sun); sc.collection.objects.link(so); so.rotation_euler = (math.radians(50), math.radians(10), math.radians(-35))
    cam = bpy.data.cameras.new("c"); cam.type = "ORTHO"; cam.ortho_scale = max(cam_w, cam_h); co = bpy.data.objects.new("c", cam); sc.collection.objects.link(co); sc.camera = co
    t = math.radians(tilt); co.location = (0, -20 * math.cos(t), -20 * math.sin(t) * -1); co.rotation_euler = (math.radians(90) - t, 0, 0)
    return co

def render(path): bpy.context.scene.render.filepath = path; bpy.ops.render.render(write_still=True)

def make_panel(name, w, h, r, depth, tint, cap, seed, cap_depth=0.45, frost=0.6, glow=0.0, drips=True, sheen=True):
    PXU = int(os.environ.get("PXU", "64")); clean(); co = scene(int(w * PXU), int((h + cap) * PXU), w, h + cap)
    s_ = slab_mesh("slab", w, h, min(r, h / 2, w / 2), depth, depth * 0.35); s_.data.materials.append(mat_ice(tint, frost=frost, seed=seed, glow=glow)); s_.location = (0, 0, -cap / 2)
    if cap:
        sn = snow_strip(-w / 2 + r * 0.6, w / 2 - r * 0.6, h / 2 - cap / 2 + cap * 0.1, cap * cap_depth, seed, drips); sn.data.materials.append(mat_snow())
    co.data.ortho_scale = max(w, h + cap)
    render(os.path.join(OUT, name + ".png"))

def heart_mesh(kind, mat_red, mat_ice_):
    import math as m
    pts = [(16 * m.sin(t) ** 3, 13 * m.cos(t) - 5 * m.cos(2 * t) - 2 * m.cos(3 * t) - m.cos(4 * t)) for t in [i * 2 * m.pi / 64 for i in range(64)]]
    pts = [(x / 17.0 * 1.55, y / 17.0 * 1.55) for (x, y) in pts]
    def build(clip):
        bm = bmesh.new(); vs = [bm.verts.new((x, 0, y)) for (x, y) in pts]; f = bm.faces.new(vs)
        res = bmesh.ops.extrude_face_region(bm, geom=[f]); ex = [v for v in res["geom"] if isinstance(v, bmesh.types.BMVert)]; bmesh.ops.translate(bm, vec=(0, 0.5, 0), verts=ex)
        if clip:
            bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(0, 0, 0), plane_no=(1, 0, 0), clear_outer=(clip == "left"), clear_inner=(clip == "right"))
        me = bpy.data.meshes.new("h"); bm.to_mesh(me); bm.free(); o = bpy.data.objects.new("h", me); bpy.context.collection.objects.link(o)
        bv = o.modifiers.new("b", "BEVEL"); bv.width = 0.16; bv.segments = 5; bv.limit_method = "ANGLE"; bv.angle_limit = math.radians(40)
        sd = o.modifiers.new("s", "SUBSURF"); sd.levels = 1; sd.render_levels = 2
        for q in me.polygons: q.use_smooth = True
        return o
    if kind == "full": o = build(None); o.data.materials.append(mat_red)
    elif kind == "empty": o = build(None); o.data.materials.append(mat_ice_)
    else:
        a = build("left"); a.data.materials.append(mat_red); b = build("right"); b.data.materials.append(mat_ice_)

def mat_red():
    m = bpy.data.materials.new("red"); m.use_nodes = True; pb = m.node_tree.nodes["Principled BSDF"]
    pb.inputs["Base Color"].default_value = (0.8, 0.04, 0.1, 1); pb.inputs["Roughness"].default_value = 0.08; pb.inputs["Coat Weight"].default_value = 1.0; pb.inputs["Coat Roughness"].default_value = 0.03
    pb.inputs["Subsurface Weight"].default_value = 0.5; pb.inputs["Subsurface Radius"].default_value = (1.0, 0.1, 0.1); pb.inputs["Subsurface Scale"].default_value = 0.4; pb.inputs["Transmission Weight"].default_value = 0.2
    return m

def make_heart(kind):
    clean(); co = scene(512, 512, 4.4, 4.4, tilt=8); mr = mat_red(); mi = mat_ice((0.55, 0.78, 0.95), rough=0.1, frost=0.3, seed=4); heart_mesh(kind, mr, mi); co.data.ortho_scale = 4.4
    co.location.z += 0.0; render(os.path.join(OUT, "heart_" + kind + ".png"))

def make_icon(name, png):
    """relief 3D : le glyphe (PNG blanc cerclé) devient une plaque bombée brillante"""
    clean(); co = scene(512, 512, 4, 4, tilt=0); co.data.ortho_scale = 4
    bpy.ops.mesh.primitive_grid_add(x_subdivisions=255, y_subdivisions=255, size=4); g = bpy.context.active_object; g.rotation_euler = (math.radians(90), 0, 0)
    img = bpy.data.images.load(png); tex = bpy.data.textures.new("d", "IMAGE"); tex.image = img
    # hauteur = alpha flouté (calculé en amont : <png>_h.png)
    himg = bpy.data.images.load(png.replace(".png", "_h.png")); ht = bpy.data.textures.new("h", "IMAGE"); ht.image = himg
    ds = g.modifiers.new("d", "DISPLACE"); ds.texture = ht; ds.strength = 0.35; ds.mid_level = 0.0; ds.texture_coords = "UV"
    bpy.ops.object.shade_smooth()
    m = bpy.data.materials.new("i"); m.use_nodes = True; nt = m.node_tree; pb = nt.nodes["Principled BSDF"]; ti = nt.nodes.new("ShaderNodeTexImage"); ti.image = img
    tr = nt.nodes.new("ShaderNodeBsdfTransparent"); mx = nt.nodes.new("ShaderNodeMixShader"); out = nt.nodes["Material Output"]
    nt.links.new(ti.outputs["Color"], pb.inputs["Base Color"]); nt.links.new(ti.outputs["Alpha"], mx.inputs[0]); nt.links.new(tr.outputs[0], mx.inputs[1]); nt.links.new(pb.outputs[0], mx.inputs[2]); nt.links.new(mx.outputs[0], out.inputs[0])
    pb.inputs["Roughness"].default_value = 0.22; pb.inputs["Coat Weight"].default_value = 0.5; pb.inputs["Coat Roughness"].default_value = 0.08; pb.inputs["Subsurface Weight"].default_value = 0.15
    g.data.materials.append(m); render(os.path.join(OUT, "icon_" + name + ".png"))

CAP = 0.47; TINTS = {"ice": (0.08, 0.36, 0.8), "ice_hover": (0.18, 0.5, 0.95), "ice_press": (0.04, 0.2, 0.55), "gold": (1.0, 0.58, 0.04), "gold_hover": (1.0, 0.72, 0.14), "gold_press": (0.78, 0.36, 0.03),
         "red": (0.69, 0.04, 0.065), "red_hover": (0.9, 0.1, 0.12), "red_press": (0.45, 0.02, 0.04)}
JOBS = {
    "panel_ice": lambda: make_panel("panel_ice", 8, 8, 1.0, 0.5, (0.45, 0.76, 1.0), 0.9, 3, frost=0.5),
    "panel_frost": lambda: make_panel("panel_frost", 8, 8, 1.0, 0.5, (0.62, 0.84, 1.0), 0.9, 13, frost=0.35),
    "panel_dark": lambda: make_panel("panel_dark", 8, 8, 0.95, 0.4, (0.05, 0.16, 0.42), 0.0, 17, frost=0.2),
    "toast": lambda: make_panel("toast", 8, 3, 0.75, 0.3, (0.14, 0.46, 0.9), 0.44, 19),
    "title_bar": lambda: make_panel("title_bar", 16, 3.4, 1.1, 0.4, (0.2, 0.56, 0.95), 0.9, 21, cap_depth=0.28, drips=False, frost=0.25),
    "input": lambda: make_panel("input", 8, 2.25, 0.8, 0.25, (0.78, 0.9, 1.0), 0.0, 29, frost=0.25),
    "tab_off": lambda: make_panel("tab_off", 5, 2, 0.6, 0.25, (0.14, 0.46, 0.9), 0.25, 31),
    "tab_on": lambda: make_panel("tab_on", 5, 2, 0.6, 0.25, (0.82, 0.93, 1.0), 0.3, 33, frost=0.2),
    "bar_track": lambda: make_panel("bar_track", 8, 1.4, 0.7, 0.2, (0.04, 0.12, 0.3), 0.0, 3, frost=0.1),
    "bar_fill": lambda: make_panel("bar_fill", 8, 1.4, 0.7, 0.2, (0.3, 0.85, 1.0), 0.0, 4, frost=0.4, glow=0.35),
    "bar_fill_gold": lambda: make_panel("bar_fill_gold", 8, 1.4, 0.7, 0.2, (1.0, 0.7, 0.18), 0.0, 5, frost=0.3, glow=0.3),
    "bar_fill_red": lambda: make_panel("bar_fill_red", 8, 1.4, 0.7, 0.2, (0.95, 0.25, 0.28), 0.0, 6, frost=0.25, glow=0.3),
    "heart_full": lambda: make_heart("full"), "heart_half": lambda: make_heart("half"), "heart_empty": lambda: make_heart("empty"),
}
for t, c in TINTS.items():
    st = "press" if t.endswith("_press") else "hover" if t.endswith("_hover") else ""
    JOBS["button_" + t] = (lambda t=t, c=c, st=st: make_panel("button_" + t, 8, 3, 0.8, 0.14 if st == "press" else 0.4, c, 0.4 if st == "press" else CAP, 5 + len(t), glow=(0.3 if t.startswith(('gold', 'red')) else 0.0) + (0.12 if st == "hover" else 0.0), frost=0.7 if st == "hover" else (0.25 if t.startswith(('gold', 'red')) else 0.55)))
for st, c in (("", TINTS["ice"]), ("_hover", TINTS["ice_hover"]), ("_press", TINTS["ice_press"])):
    JOBS["round" + st] = (lambda st=st, c=c: make_panel("round" + st, 3, 3, 1.5, 0.14 if st == "_press" else 0.4, c, 0.4 if st == "_press" else 0.45, 61 + len(st), cap_depth=0.4, glow=0.12 if st == "_hover" else 0.0))
if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    ICONS = os.environ.get("ICONS")
    if ICONS:
        for f in sorted(os.listdir(ICONS)):
            if f.startswith("icon_") and f.endswith(".png") and not f.endswith("_h.png") and (not WHICH or f[5:-4] in WHICH): make_icon(f[5:-4], os.path.join(ICONS, f))
        sys.exit(0)
    for k in (WHICH or JOBS): JOBS[k]()
