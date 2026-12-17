# Icônes 3D modélisées (couronne, pièce) : or PBR, gemmes en verre, éclairage de studio. Usage : python3 icons3d.py <out> [crown|coin]
import bpy, bmesh, math, os, sys, random
from mathutils import Vector
OUT = sys.argv[1]; WHICH = sys.argv[2:] or ["crown", "coin"]; SAMPLES = int(os.environ.get("SAMPLES", "128"))
def clean(): bpy.ops.wm.read_factory_settings(use_empty=True)
def gold(rough=0.22, tint=(1.0, 0.74, 0.22)):
    m = bpy.data.materials.new("gold"); m.use_nodes = True; nt = m.node_tree; pb = nt.nodes["Principled BSDF"]; L = nt.links
    pb.inputs["Base Color"].default_value = tint + (1,); pb.inputs["Metallic"].default_value = 1.0; pb.inputs["Roughness"].default_value = rough
    n = nt.nodes.new("ShaderNodeTexNoise"); n.inputs["Scale"].default_value = 90; n.inputs["Detail"].default_value = 6; bp = nt.nodes.new("ShaderNodeBump"); bp.inputs["Strength"].default_value = 0.04; bp.inputs["Distance"].default_value = 0.01
    tc = nt.nodes.new("ShaderNodeTexCoord"); L.new(tc.outputs["Object"], n.inputs["Vector"]); L.new(n.outputs["Fac"], bp.inputs["Height"]); L.new(bp.outputs[0], pb.inputs["Normal"])
    return m
def gem(col, ior=1.77):
    m = bpy.data.materials.new("gem"); m.use_nodes = True; pb = m.node_tree.nodes["Principled BSDF"]
    pb.inputs["Base Color"].default_value = col + (1,); pb.inputs["Roughness"].default_value = 0.02; pb.inputs["Transmission Weight"].default_value = 0.9; pb.inputs["IOR"].default_value = ior
    pb.inputs["Coat Weight"].default_value = 1.0; pb.inputs["Emission Color"].default_value = col + (1,); pb.inputs["Emission Strength"].default_value = 0.35
    return m
def pearl():
    m = bpy.data.materials.new("pearl"); m.use_nodes = True; pb = m.node_tree.nodes["Principled BSDF"]; pb.inputs["Base Color"].default_value = (0.96, 0.95, 0.92, 1); pb.inputs["Roughness"].default_value = 0.12; pb.inputs["Coat Weight"].default_value = 0.8
    pb.inputs["Subsurface Weight"].default_value = 0.3
    return m
def velvet():
    m = bpy.data.materials.new("velvet"); m.use_nodes = True; pb = m.node_tree.nodes["Principled BSDF"]; pb.inputs["Base Color"].default_value = (0.25, 0.01, 0.04, 1); pb.inputs["Roughness"].default_value = 0.8; pb.inputs["Sheen Weight"].default_value = 0.3
    return m
def studio(res=512, tilt=14):
    sc = bpy.context.scene; sc.render.engine = "CYCLES"; sc.cycles.samples = SAMPLES; sc.cycles.use_denoising = True; sc.cycles.device = "CPU"; sc.render.resolution_x = sc.render.resolution_y = res
    sc.render.film_transparent = True; sc.render.image_settings.file_format = "PNG"; sc.render.image_settings.color_mode = "RGBA"; sc.view_settings.view_transform = "Standard"
    w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True; nt = w.node_tree; nt.nodes.clear(); out = nt.nodes.new("ShaderNodeOutputWorld"); bg = nt.nodes.new("ShaderNodeBackground")
    tc = nt.nodes.new("ShaderNodeTexCoord"); sp = nt.nodes.new("ShaderNodeSeparateXYZ"); gr = nt.nodes.new("ShaderNodeMapRange"); gr.inputs["From Min"].default_value = -0.3; gr.inputs["From Max"].default_value = 0.9; gr.clamp = True
    mx = nt.nodes.new("ShaderNodeMix"); mx.data_type = "RGBA"; mx.inputs[6].default_value = (0.05, 0.07, 0.12, 1); mx.inputs[7].default_value = (0.95, 0.97, 1.0, 1)
    nt.links.new(tc.outputs["Generated"], sp.inputs[0]) if False else None
    nt.links.new(tc.outputs["Window"], sp.inputs[0]) if False else None
    ge = nt.nodes.new("ShaderNodeNewGeometry") if False else None
    nt.nodes.clear(); out = nt.nodes.new("ShaderNodeOutputWorld"); bg = nt.nodes.new("ShaderNodeBackground"); bg.inputs[0].default_value = (0.5, 0.6, 0.8, 1); bg.inputs[1].default_value = 0.6; nt.links.new(bg.outputs[0], out.inputs[0])
    def area(loc, rot, e, size):
        l = bpy.data.lights.new("a", "AREA"); l.energy = e; l.size = size; o = bpy.data.objects.new("a", l); sc.collection.objects.link(o); o.location = loc; o.rotation_euler = rot
    area((-3.5, -4, 4.5), (math.radians(55), 0, math.radians(-35)), 520, 3.5); area((4.5, -3, 1.5), (math.radians(80), 0, math.radians(50)), 260, 2.5); area((0, 3, 5), (math.radians(-60), 0, 0), 180, 4)
    cam = bpy.data.cameras.new("c"); cam.type = "ORTHO"; cam.ortho_scale = 4.4; co = bpy.data.objects.new("c", cam); sc.collection.objects.link(co); sc.camera = co
    t = math.radians(tilt); co.location = (0, -10 * math.cos(t), 10 * math.sin(t)); co.rotation_euler = (math.radians(90) - t, 0, 0); return co
def smooth(o, bevel=0.0, subs=1):
    if bevel:
        b = o.modifiers.new("b", "BEVEL"); b.width = bevel; b.segments = 4; b.limit_method = "ANGLE"; b.angle_limit = math.radians(40)
    if subs:
        s = o.modifiers.new("s", "SUBSURF"); s.levels = 1; s.render_levels = subs
    for p in o.data.polygons: p.use_smooth = True
def add(o, mat): o.data.materials.append(mat); return o
def prim_cyl(r, h, loc, seg=64, r2=None, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cone_add(vertices=seg, radius1=r, radius2=r if r2 is None else r2, depth=h, location=loc, rotation=rot); return bpy.context.active_object
def sphere(r, loc, seg=32): bpy.ops.mesh.primitive_uv_sphere_add(radius=r, segments=seg, ring_count=seg // 2, location=loc); o = bpy.context.active_object; bpy.ops.object.shade_smooth(); return o

def crown():
    clean(); studio(tilt=16); G = gold(); R = gem((0.9, 0.04, 0.1)); B = gem((0.1, 0.35, 1.0)); E = gem((0.1, 0.8, 0.45)); P = pearl(); V = velvet()
    # bandeau
    ring = prim_cyl(1.55, 0.7, (0, 0, 0.35), 96); 
    bm = bmesh.new(); bm.from_mesh(ring.data)
    smooth(ring, 0.05); add(ring, G)
    inner = prim_cyl(1.40, 0.72, (0, 0, 0.35), 96); smooth(inner, 0.0, 0); add(inner, V)  # velours visible par l'ouverture haute
    # pointes : 5 lames effilées, la frontale plus haute, chacune coiffée d'une perle
    N = 5; hs = [1.65, 1.2, 1.35, 1.35, 1.2]; pts = []
    for k in range(N):
        ang = math.radians(-90 + 360 * k / N); x = 1.5 * math.cos(ang); y = 1.5 * math.sin(ang); h = hs[k]
        t = prim_cyl(0.42, h, (x, y, 0.65 + h / 2), 48, r2=0.06); t.scale = (0.55, 1.0, 1.0); t.rotation_euler = (0, 0, ang + math.radians(90)); smooth(t, 0.02); add(t, G)
        ball = sphere(0.2 if k else 0.26, (x, y, 0.65 + h + 0.1)); add(ball, P); pts.append((x, y, h))
    # arceaux : deux arcs croisés qui montent des pointes latérales vers un globe central
    top = 0.65 + 1.9
    for (i, j) in ((1, 4), (2, 3)):
        x0, y0, h0 = pts[i]; x1, y1, h1 = pts[j]
        bpy.ops.curve.primitive_bezier_curve_add(); c = bpy.context.active_object; c.data.dimensions = "3D"; sp = c.data.splines[0]
        sp.bezier_points[0].co = (x0, y0, 0.65 + h0 * 0.7); sp.bezier_points[0].handle_left = sp.bezier_points[0].co; sp.bezier_points[0].handle_right = (x0 * 0.5, y0 * 0.5, top)
        sp.bezier_points[1].co = (x1, y1, 0.65 + h1 * 0.7); sp.bezier_points[1].handle_right = sp.bezier_points[1].co; sp.bezier_points[1].handle_left = (x1 * 0.5, y1 * 0.5, top)
        c.data.bevel_depth = 0.075; c.data.bevel_resolution = 8; c.data.resolution_u = 32; c.data.materials.append(G)
    gl = sphere(0.26, (0, 0, top - 0.12)); add(gl, G)
    cr1 = prim_cyl(0.06, 0.5, (0, 0, top + 0.28), 24); add(cr1, G); cr2 = prim_cyl(0.06, 0.34, (0, 0, top + 0.38), 24, rot=(0, math.radians(90), 0)); add(cr2, G)
    # joyaux : gros rubis frontal, saphirs et émeraudes sur le bandeau
    gems = [(0, 1.5), (-0.95, 1.2), (0.95, 1.2), (-1.4, 0.55), (1.4, 0.55)]
    cols = [R, B, B, E, E]
    for (gx, gy), gm in zip(gems, cols):
        pass
    front = [(-1.0, -1.15, B, 0.2), (0.0, -1.5, R, 0.34), (1.0, -1.15, B, 0.2), (-1.45, -0.45, E, 0.16), (1.45, -0.45, E, 0.16)]
    for (x, y, m, r) in front:
        ln = math.hypot(x, y); nx, ny = x / ln, y / ln; xx, yy = nx * (1.58), ny * (1.58)
        g = sphere(r, (xx, yy, 0.38)); g.scale = (1, 1, 1.15); add(g, m)
        # sertissage
        bz = prim_cyl(r * 1.35, 0.08, (nx * 1.56, ny * 1.56, 0.38), 32, rot=(math.radians(90), 0, math.atan2(ny, nx) + math.radians(-90) + math.radians(180))); smooth(bz, 0.01, 0); add(bz, G)
    # filets de bandeau (haut et bas)
    for z in (0.02, 0.68):
        tor = bpy.ops.mesh.primitive_torus_add(major_radius=1.55, minor_radius=0.05, major_segments=96, minor_segments=16, location=(0, 0, z)); t = bpy.context.active_object; bpy.ops.object.shade_smooth(); add(t, G)
    # petite croix au sommet de l'arceau central
    pass
    bpy.context.scene.camera.data.ortho_scale = 5.3; bpy.context.scene.camera.location.z += 0.9
    bpy.context.scene.render.filepath = os.path.join(OUT, "icon_crown.png"); bpy.ops.render.render(write_still=True)

def coin():
    clean(); studio(tilt=22); G = gold(0.18); G2 = gold(0.3, (0.9, 0.6, 0.15))
    body = prim_cyl(1.6, 0.34, (0, 0, 0), 128, rot=(math.radians(90), 0, 0)); smooth(body, 0.08, 2); add(body, G)
    # rebord surélevé + cannelures
    rim = bpy.ops.mesh.primitive_torus_add(major_radius=1.38, minor_radius=0.075, major_segments=128, minor_segments=24, location=(0, -0.2, 0), rotation=(math.radians(90), 0, 0)); r_ = bpy.context.active_object; bpy.ops.object.shade_smooth(); add(r_, G)
    for k in range(60):
        a = 2 * math.pi * k / 60; x = 1.6 * math.cos(a); z = 1.6 * math.sin(a)
        bpy.ops.mesh.primitive_cube_add(size=1, location=(x, 0, z), rotation=(0, -a, 0)); c = bpy.context.active_object; c.scale = (0.02, 0.17, 0.06); add(c, G2)
    # champ en creux + étoile en relief
    disc = prim_cyl(1.28, 0.05, (0, -0.19, 0), 128, rot=(math.radians(90), 0, 0)); smooth(disc, 0.01, 1); add(disc, G2)
    bm = bmesh.new(); pts = []
    for i in range(10):
        r = 0.95 if i % 2 == 0 else 0.42; a = math.pi / 2 + i * math.pi / 5; pts.append((r * math.cos(a), r * math.sin(a)))
    vs = [bm.verts.new((x, 0, z)) for (x, z) in pts]; f = bm.faces.new(vs); res = bmesh.ops.extrude_face_region(bm, geom=[f]); ex = [v for v in res["geom"] if isinstance(v, bmesh.types.BMVert)]; bmesh.ops.translate(bm, vec=(0, -0.16, 0), verts=ex)
    me = bpy.data.meshes.new("star"); bm.to_mesh(me); bm.free(); st = bpy.data.objects.new("star", me); bpy.context.collection.objects.link(st); st.location = (0, -0.22, 0); smooth(st, 0.05, 2); add(st, G)
    # reflets doux supplémentaires
    bpy.context.scene.camera.data.ortho_scale = 4.0
    bpy.context.scene.render.filepath = os.path.join(OUT, "icon_coin.png"); bpy.ops.render.render(write_still=True)
if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for k in WHICH: {"crown": crown, "coin": coin}[k]()
