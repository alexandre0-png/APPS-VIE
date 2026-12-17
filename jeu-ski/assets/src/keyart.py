# Visuels de présentation (Blender Cycles) : vallée alpine, village, remontée, forêt, brume, ambiances. 1 unité = 1 stud.
# Usage : python3 keyart.py <out_dir> <plan>... ; variables : SAMPLES, SCALE (résolution relative, 1 = 1920x1080).
import bpy, bmesh, math, os, sys, random
import numpy as np
from mathutils import Vector
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); from scipy_free import blur
OUT = sys.argv[1]; WHICH = sys.argv[2:]; SAMPLES = int(os.environ.get("SAMPLES", "48")); SCALE = float(os.environ.get("SCALE", "1.0"))
FB = "/home/user/APPS-VIE/jeu-ski/assets/fbx"; FB2 = "/home/user/APPS-VIE/jeu-ski/assets/fbx_v2"
rnd = random.Random(7); SIZE = 3000.0; N = 360

def vnoise(n, cells, seed):
    r = np.random.default_rng(seed); g = r.random((cells + 2, cells + 2)); x = np.linspace(0, cells, n, endpoint=False); i = x.astype(int); f = x - i; s = f * f * (3 - 2 * f)
    a = g[np.ix_(i, i)]; b = g[np.ix_(i, i + 1)]; c = g[np.ix_(i + 1, i)]; d = g[np.ix_(i + 1, i + 1)]; sx = s[None, :]; sy = s[:, None]
    return (a * (1 - sx) + b * sx) * (1 - sy) + (c * (1 - sx) + d * sx) * sy
def fbm(n, cells, seed, octv=6, gain=0.5):
    t = 0; a = 1; tot = 0
    for k in range(octv): t = t + a * vnoise(n, cells * 2 ** k, seed + k); tot += a; a *= gain
    return t / tot
ys_, xs_ = np.mgrid[0:N, 0:N] / (N - 1); X = (xs_ - 0.5) * SIZE; Y = (ys_ - 0.5) * SIZE
def make_height():
    base = fbm(N, 3, 1); ridge = (1 - np.abs(2 * fbm(N, 4, 20, 5) - 1)) ** 2
    rise = np.clip((Y + 420) / 1250, 0, 1); rise = rise * rise * (3 - 2 * rise)
    H = 640 * rise * (0.3 + 0.7 * ridge) + 100 * rise * base + 30 * fbm(N, 22, 40, 4) * np.clip(rise * 3, 0, 1)
    H += 200 * np.clip((np.abs(X) - 650) / 800, 0, 1) ** 1.3 * (0.4 + base)
    plate = np.exp(-(((X + 40) / 380) ** 6 + ((Y + 130) / 310) ** 6)); H = H * (1 - plate)
    run = np.exp(-(((X - 150 - 0.26 * Y) / 110) ** 2)) * np.clip((Y + 60) / 160, 0, 1); H = H * (1 - 0.85 * run) + blur(H, 7) * 0.85 * run
    return H, plate, run
HF, PLATE, RUN = make_height()
def hz(x, y):
    fx = (x / SIZE + 0.5) * (N - 1); fy = (y / SIZE + 0.5) * (N - 1); i = int(np.clip(fy, 0, N - 2)); j = int(np.clip(fx, 0, N - 2)); u = fx - j; v = fy - i
    return float(HF[i, j] * (1 - u) * (1 - v) + HF[i, j + 1] * u * (1 - v) + HF[i + 1, j] * (1 - u) * v + HF[i + 1, j + 1] * u * v)
def slope(x, y, d=12.0): return math.hypot(hz(x + d, y) - hz(x - d, y), hz(x, y + d) - hz(x, y - d)) / (2 * d)
def grid_at(a, x, y): return float(a[int(np.clip((y / SIZE + 0.5) * (N - 1), 0, N - 1)), int(np.clip((x / SIZE + 0.5) * (N - 1), 0, N - 1))])

def clean(): bpy.ops.wm.read_factory_settings(use_empty=True)
def lin(c): return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
def hex3(h): return tuple(lin(int(h[i:i + 2], 16) / 255.0) for i in (0, 2, 4))
def noise_bump(nt, pb, scale, strength, dist=0.1, coord="Object"):
    tc = nt.nodes.new("ShaderNodeTexCoord"); n = nt.nodes.new("ShaderNodeTexNoise"); n.inputs["Scale"].default_value = scale; n.inputs["Detail"].default_value = 8
    bp = nt.nodes.new("ShaderNodeBump"); bp.inputs["Strength"].default_value = strength; bp.inputs["Distance"].default_value = dist
    nt.links.new(tc.outputs[coord], n.inputs["Vector"]); nt.links.new(n.outputs["Fac"], bp.inputs["Height"]); nt.links.new(bp.outputs[0], pb.inputs["Normal"]); return n
def mat_snow(name="snow", sss=0.5):
    m = bpy.data.materials.new(name); m.use_nodes = True; nt = m.node_tree; pb = nt.nodes["Principled BSDF"]
    pb.inputs["Base Color"].default_value = (0.92, 0.95, 1.0, 1); pb.inputs["Roughness"].default_value = 0.5; pb.inputs["Subsurface Weight"].default_value = sss
    pb.inputs["Subsurface Radius"].default_value = (1.0, 0.8, 0.6); pb.inputs["Subsurface Scale"].default_value = 0.6; pb.inputs["Specular IOR Level"].default_value = 0.7
    noise_bump(nt, pb, 3.0, 0.5, 0.4); return m
def mat_terrain():
    m = bpy.data.materials.new("terrain"); m.use_nodes = True; nt = m.node_tree; nt.nodes.clear(); L = nt.links
    out = nt.nodes.new("ShaderNodeOutputMaterial"); pb = nt.nodes.new("ShaderNodeBsdfPrincipled"); rock = nt.nodes.new("ShaderNodeBsdfPrincipled"); mix = nt.nodes.new("ShaderNodeMixShader")
    tc = nt.nodes.new("ShaderNodeTexCoord"); gm = nt.nodes.new("ShaderNodeNewGeometry"); sep = nt.nodes.new("ShaderNodeSeparateXYZ"); L.new(gm.outputs["Normal"], sep.inputs[0])
    nz = nt.nodes.new("ShaderNodeMapRange"); nz.inputs["From Min"].default_value = 0.56; nz.inputs["From Max"].default_value = 0.8; nz.clamp = True; L.new(sep.outputs["Z"], nz.inputs["Value"])
    nn = nt.nodes.new("ShaderNodeTexNoise"); nn.inputs["Scale"].default_value = 0.012; nn.inputs["Detail"].default_value = 10; L.new(tc.outputs["Object"], nn.inputs["Vector"])
    add = nt.nodes.new("ShaderNodeMath"); add.operation = "ADD"; L.new(nz.outputs[0], add.inputs[0]); L.new(nn.outputs["Fac"], add.inputs[1]); add.inputs[1].default_value = 0; add.use_clamp = False; nm = nt.nodes.new('ShaderNodeMath'); nm.operation = 'MULTIPLY'; nm.inputs[1].default_value = 0.45; L.new(nn.outputs['Fac'], nm.inputs[0]); L.new(nm.outputs[0], add.inputs[1])
    sub = nt.nodes.new("ShaderNodeMapRange"); sub.inputs["From Min"].default_value = 0.5; sub.inputs["From Max"].default_value = 0.8; sub.clamp = True; L.new(add.outputs[0], sub.inputs["Value"])
    pb.inputs["Base Color"].default_value = (0.93, 0.96, 1.0, 1); pb.inputs["Roughness"].default_value = 0.5; pb.inputs["Subsurface Weight"].default_value = 0.4; pb.inputs["Subsurface Radius"].default_value = (1.0, 0.85, 0.7); pb.inputs["Subsurface Scale"].default_value = 0.5
    rock.inputs["Base Color"].default_value = (0.2, 0.185, 0.17, 1); rock.inputs["Roughness"].default_value = 0.85
    noise_bump(nt, pb, 0.9, 0.5, 2.0); noise_bump(nt, rock, 0.35, 1.0, 8.0)
    L.new(sub.outputs[0], mix.inputs[0]); L.new(rock.outputs[0], mix.inputs[1]); L.new(pb.outputs[0], mix.inputs[2]); L.new(mix.outputs[0], out.inputs[0]); return m
GLOWS = []
GLOWS_ = GLOWS
def piece_mat(name):
    parts = name.split("__"); pn = parts[0]; hx = parts[1] if len(parts) > 1 and len(parts[1]) == 6 else "888888"; key = parts[2] if len(parts) > 2 else ""
    if pn.startswith("Neige"): return mat_snow("sn" + hx)
    m = bpy.data.materials.new(name); m.use_nodes = True; nt = m.node_tree; pb = nt.nodes["Principled BSDF"]; c = hex3(hx)
    pb.inputs["Base Color"].default_value = c + (1,); pb.inputs["Roughness"].default_value = 0.6
    if pn in ("Fenetres", "Lueur", "Lueurs"): pb.inputs["Emission Color"].default_value = c + (1,); pb.inputs["Emission Strength"].default_value = 0.0; GLOWS.append(pb); return m
    if pn.startswith("Vitre"): pb.inputs["Roughness"].default_value = 0.05; pb.inputs["Transmission Weight"].default_value = 0.7; pb.inputs["Alpha"].default_value = 1; return m
    if key == "metal": pb.inputs["Metallic"].default_value = 0.85; pb.inputs["Roughness"].default_value = 0.35
    elif key in ("bois", "rondins", "bardeaux"): pb.inputs["Roughness"].default_value = 0.65; noise_bump(nt, pb, 40, 0.35, 0.05)
    elif key in ("pierre", "tuile"): pb.inputs["Roughness"].default_value = 0.8; noise_bump(nt, pb, 25, 0.6, 0.08)
    elif key == "aiguilles": pb.inputs["Roughness"].default_value = 0.7; pb.inputs["Subsurface Weight"].default_value = 0.2; noise_bump(nt, pb, 30, 0.5, 0.08)
    elif key == "caoutchouc": pb.inputs["Roughness"].default_value = 0.8
    elif key == "toile": pb.inputs["Roughness"].default_value = 0.85; pb.inputs["Sheen Weight"].default_value = 0.4
    elif pn in ("Caisse", "Toit", "Peint"): pb.inputs["Roughness"].default_value = 0.28; pb.inputs["Coat Weight"].default_value = 0.6
    return m
CACHE = {}
def load_model(name):
    if name in CACHE: return CACHE[name]
    path = os.path.join(FB2, name + ".fbx");
    if not os.path.exists(path): path = os.path.join(FB, name + ".fbx")
    before = set(bpy.data.objects); bpy.ops.import_scene.fbx(filepath=path); new = [o for o in bpy.data.objects if o not in before and o.type == "MESH"]
    for o in new:
        o.data.materials.clear(); o.data.materials.append(piece_mat(o.name)); o.parent = None
        for p in o.data.polygons: p.use_smooth = True
    bpy.ops.object.select_all(action="DESELECT")
    for o in new: o.select_set(True)
    bpy.context.view_layer.objects.active = new[0]; bpy.ops.object.join(); j = bpy.context.active_object; j.name = "M_" + name
    j.hide_render = True; j.location = (0, 0, -9999); CACHE[name] = j; return j
def inst(name, x, y, z=None, yaw=0.0, sc=1.0, zoff=0.0):
    src = load_model(name); o = src.copy(); bpy.context.collection.objects.link(o); o.hide_render = False
    o.location = (x, y, (hz(x, y) if z is None else z) + zoff); o.rotation_euler = (0, 0, yaw); o.scale = (sc, sc, sc); return o

def build_scene(night=False):
    mt = mat_terrain(); bm = bmesh.new(); vs = [[bm.verts.new((X[i, j], Y[i, j], HF[i, j])) for j in range(N)] for i in range(N)]
    for i in range(N - 1):
        for j in range(N - 1): bm.faces.new((vs[i][j], vs[i][j + 1], vs[i + 1][j + 1], vs[i + 1][j]))
    me = bpy.data.meshes.new("terrain"); bm.to_mesh(me); bm.free(); T = bpy.data.objects.new("terrain", me); bpy.context.collection.objects.link(T)
    for p in me.polygons: p.use_smooth = True
    sd = T.modifiers.new("s", "SUBSURF"); sd.levels = 1; sd.render_levels = 1; me.materials.append(mt)
    # village
    cx, cy = -40.0, -130.0
    spots = [("Lodge_VIP", 20, -30), ("Chalet_A", -190, -80), ("Chalet_B", -110, -215), ("Chalet_C", 60, -230), ("Shop_Rental", 150, -110), ("Chalet_B", -230, -190), ("Chalet_A", 200, -220), ("Office_Pistes", -60, -250)]
    for nme, x, y in spots:
        yaw = math.atan2(cx - x, -(cy - y)); inst(nme, x, y, 0.0, yaw)
    inst("Gondola_StationBottom", 250, -90, 0.0, math.radians(60))
    # arbres
    trees = ["Tree_Spruce_A", "Tree_Spruce_B", "Tree_Spruce_B", "Tree_Spruce_C", "Tree_Larch_A", "Tree_Larch_B"]; made = 0; tries = 0
    while made < 2200 and tries < 30000:
        tries += 1; x = rnd.uniform(-1300, 1300); y = rnd.uniform(-480, 800); z = hz(x, y)
        if grid_at(PLATE, x, y) > 0.02 or grid_at(RUN, x, y) > 0.12 or slope(x, y) > 0.55 or z > 430 - 80 * rnd.random(): continue
        if z < 0 and rnd.random() < 0.2: continue
        far = math.hypot(x - 100, y + 500) > 900
        nm = rnd.choice(trees) + ("_LOD1" if far else ""); inst(nm, x, y, z - 1.0, rnd.uniform(0, 6.28), rnd.uniform(1.0, 2.0)); made += 1
    for _ in range(520):
        x = rnd.uniform(-1200, 1000); y = rnd.uniform(-800, -330)
        if math.hypot(x + 40, (y + 130) * 1.2) < 470: continue
        inst(rnd.choice(trees), x, y, hz(x, y) - 1.0, rnd.uniform(0, 6.28), rnd.uniform(1.2, 2.2))
    # remontée : pylônes, câble, cabines
    top = Vector((520, 700)); bot = Vector((250, -90)); d = (top - bot); L_ = d.length; dirv = d / L_; yawl = math.atan2(dirv.x, -dirv.y) * -1 if False else math.atan2(-dirv.x, dirv.y) + math.pi
    pts = []; n = int(L_ // 120)
    for k in range(n + 1):
        p = bot + dirv * (L_ * k / n); z = hz(p.x, p.y)
        if 0 < k < n: inst("Pylon_Lift_A", p.x, p.y, z - 1, math.atan2(dirv.x, -dirv.y) + math.pi / 2)
        pts.append(Vector((p.x, p.y, z + (36 if 0 < k < n else 22))))
    for lane, off in enumerate((-4.0, 4.0)):
        nrm = Vector((-dirv.y, dirv.x)) * off; cur = bpy.data.curves.new("cab", "CURVE"); cur.dimensions = "3D"; sp = cur.splines.new("POLY"); sp.points.add(len(pts) - 1)
        for k, p in enumerate(pts): sp.points[k].co = (p.x + nrm.x, p.y + nrm.y, p.z, 1)
        cur.bevel_depth = 0.35; co = bpy.data.objects.new("cable", cur); bpy.context.collection.objects.link(co)
        cm = bpy.data.materials.new("cable"); cm.use_nodes = True; cm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.03, 0.03, 0.035, 1); cm.node_tree.nodes["Principled BSDF"].inputs["Metallic"].default_value = 0.8; cur.materials.append(cm)
        for c in range(14):
            t = (c + 0.5 + 0.2 * lane) / 14; s = t * (len(pts) - 1); k = min(int(s), len(pts) - 2); f = s - k; p = pts[k] * (1 - f) + pts[k + 1] * f
            inst("Gondola_Cabin", p.x + nrm.x, p.y + nrm.y, p.z - 8.8, math.atan2(dirv.x, -dirv.y) + math.pi / 2, 1.0, 0.0)
    # piquets et filets de piste
    for k in range(40):
        y = -40 + k * 22; x = 150 + 0.26 * y; 
        for sd_ in (-95, 95): inst("Pole_Marker", x + sd_, y, None, 0.0, 1.4)
    return T

def world(sun_el, sun_rot, strength=1.0, night=False, dens=1.0):
    sc = bpy.context.scene; w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True; nt = w.node_tree; nt.nodes.clear(); out = nt.nodes.new("ShaderNodeOutputWorld"); bg = nt.nodes.new("ShaderNodeBackground")
    sky = nt.nodes.new("ShaderNodeTexSky"); sky.sky_type = "MULTIPLE_SCATTERING"; sky.sun_elevation = math.radians(sun_el); sky.sun_rotation = math.radians(sun_rot); sky.sun_disc = False; sky.air_density = dens if hasattr(sky, "air_density") else None; sky.aerosol_density = 1.0 + 0.5 * (1 if sun_el < 12 else 0) if hasattr(sky, "aerosol_density") else None; sky.altitude = 1500;
    nt.links.new(sky.outputs[0], bg.inputs[0]); bg.inputs[1].default_value = strength; nt.links.new(bg.outputs[0], out.inputs[0])
def setup_render(w, h):
    sc = bpy.context.scene; sc.render.engine = "CYCLES"; sc.cycles.samples = SAMPLES; sc.cycles.use_denoising = True; sc.cycles.device = "CPU"; sc.render.resolution_x = int(w * SCALE); sc.render.resolution_y = int(h * SCALE)
    sc.render.image_settings.file_format = "PNG"; sc.view_settings.view_transform = "AgX"; sc.cycles.max_bounces = 6; sc.cycles.volume_bounces = 1
def camera(loc, target, lens):
    cam = bpy.data.cameras.new("c"); cam.lens = lens; cam.clip_end = 20000; co = bpy.data.objects.new("c", cam); bpy.context.collection.objects.link(co); co.location = loc
    co.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler(); bpy.context.scene.camera = co; return co
def fog(density):
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 200, 300)); c = bpy.context.active_object; c.scale = (3200, 3200, 700); c.display_type = "WIRE"
    m = bpy.data.materials.new("fog"); m.use_nodes = True; nt = m.node_tree; nt.nodes.clear(); out = nt.nodes.new("ShaderNodeOutputMaterial"); v = nt.nodes.new("ShaderNodeVolumePrincipled"); v.inputs["Color"].default_value = (0.85, 0.9, 1.0, 1); v.inputs["Density"].default_value = density
    nt.links.new(v.outputs[0], out.inputs["Volume"]); c.data.materials.append(m)
SHOTS = {
    "lift_day":    dict(size=(1920, 1080), cam=(110, 230, 60), tgt=(400, 330, 150), lens=40, sun=(38, 115), exp=-1.4, fog=0.0, night=False),
    "piste_day":   dict(size=(1920, 1080), cam=(300, 560, 150), tgt=(60, -120, 10), lens=30, sun=(36, 120), exp=-1.4, fog=0.0, night=False),
    "village_night": dict(size=(1920, 1080), cam=(-80, -470, 22), tgt=(-20, -130, 28), lens=30, sun=(24, 110), exp=0.9, fog=0.00004, night=True),
    "hero_day":    dict(size=(1920, 1080), cam=(-330, -650, 85), tgt=(90, 180, 140), lens=22, sun=(38, 125), exp=-2.6, fog=0.0, night=False),
    "hero_sunset": dict(size=(1920, 1080), cam=(-330, -650, 85), tgt=(90, 180, 140), lens=22, sun=(8, 105), exp=-2.0, fog=0.00006, night=False),
    "hero_night":  dict(size=(1920, 1080), cam=(-330, -650, 85), tgt=(90, 180, 140), lens=22, sun=(26, 120), exp=0.6, fog=0.00005, night=True),
}
if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for name in WHICH:
        S = SHOTS[name]; clean(); GLOWS.clear(); CACHE.clear(); build_scene(S["night"]); world(S["sun"][0] if not S["night"] else -14, S["sun"][1], 1.0 if not S["night"] else 0.9, S["night"]); w, h = S["size"]; setup_render(w, h)
        for pb in GLOWS: pb.inputs["Emission Strength"].default_value = 6.0 if S["night"] or S["sun"][0] < 10 else 0.5
        bpy.context.scene.view_settings.exposure = S["exp"]
        if S["fog"]: fog(S["fog"])
        el = math.radians(S["sun"][0]); rot = math.radians(S["sun"][1]); sl = bpy.data.lights.new("sun", "SUN"); sl.energy = (1.1 if S["night"] else 9.0 if S["sun"][0] > 10 else 8.0); sl.angle = math.radians(1.2); sl.color = (1.0, 0.97, 0.9) if S["sun"][0] > 12 and not S["night"] else (1.0, 0.5, 0.24) if not S["night"] else (0.5, 0.62, 1.0)
        so = bpy.data.objects.new("sun", sl); bpy.context.collection.objects.link(so); so.rotation_euler = (math.pi / 2 - el, 0, -rot + math.pi) if False else (Vector((math.cos(el) * math.sin(rot), math.cos(el) * math.cos(rot), math.sin(el))) * -1).to_track_quat("-Z", "Y").to_euler()
        cz = max(S["cam"][2], hz(S["cam"][0], S["cam"][1]) + 45); camera((S["cam"][0], S["cam"][1], cz), S["tgt"], S["lens"]); bpy.context.scene.render.filepath = os.path.join(OUT, name + ".png"); bpy.ops.render.render(write_still=True); print("RENDU", name, flush=True)
