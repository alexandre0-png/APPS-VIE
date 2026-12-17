# Visuels de présentation v2 : village organisé le long d'une rue, forêt par règles (altitude, pente, bosquets, clairières, lisières, couloirs),
# roche plus claire avec coulées de neige, LOD selon la distance à la caméra. S'appuie sur keyart.py (terrain, matériaux, modèles).
# Usage : python3 keyart2.py <out_dir> <plan>...   (SAMPLES, SCALE comme keyart.py)
import sys, os, math, random
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np, bpy, bmesh
from mathutils import Vector
import keyart as K

rnd = random.Random(11)
# relief plus fin : crêtes et arêtes à petite échelle, surtout en altitude
rise = np.clip((K.HF - 60) / 500, 0, 1)
K.HF = K.HF + rise * (38 * (1 - np.abs(2 * K.fbm(K.N, 28, 71, 5) - 1)) ** 2 + 9 * K.fbm(K.N, 70, 83, 3))
K.HF = K.HF * (1 - K.PLATE) + K.blur(K.HF, 5) * K.PLATE  # le plateau du village reste plat

_ORIG = K.mat_terrain
def mat_terrain2():
    m = _ORIG(); nt = m.node_tree
    for n in nt.nodes:
        if n.bl_idname == "ShaderNodeMapRange" and abs(n.inputs["From Min"].default_value - 0.56) < 1e-4: n.inputs["From Min"].default_value = 0.42; n.inputs["From Max"].default_value = 0.66
        if n.bl_idname == "ShaderNodeMapRange" and abs(n.inputs["From Min"].default_value - 0.5) < 1e-4: n.inputs["From Min"].default_value = 0.46; n.inputs["From Max"].default_value = 0.72
        if n.bl_idname == "ShaderNodeBsdfPrincipled" and abs(n.inputs["Base Color"].default_value[0] - 0.2) < 1e-3: n.inputs["Base Color"].default_value = (0.36, 0.33, 0.30, 1)
    return m
K.mat_terrain = mat_terrain2

def dims(name):
    o = K.load_model(name); return o.dimensions.x, o.dimensions.y, o.dimensions.z

def density(x, y, z, sl):
    """Densité de forêt 0..1 : mêmes facteurs que Config/Forest.luau (altitude, pente, bosquets, clairières)."""
    alt = 1 - K.np.clip((z - 330) / 150, 0, 1) if True else 1
    s = 1 - np.clip((sl - 0.32) / 0.38, 0, 1)
    clump = K.fbm(64, 5, 5)[int(np.clip((y / K.SIZE + .5) * 63, 0, 63)), int(np.clip((x / K.SIZE + .5) * 63, 0, 63))]
    clear = K.fbm(64, 3, 9)[int(np.clip((y / K.SIZE + .5) * 63, 0, 63)), int(np.clip((x / K.SIZE + .5) * 63, 0, 63))]
    d = alt * s * np.clip((clump - 0.22) * 4.0, 0, 1) * (0 if clear > 0.7 else 1)
    return d

def corridor_dist(x, y, cam):
    """Distance aux couloirs à dégager : piste, remontée, village, rue."""
    run_x = 150 + 0.26 * y
    d_run = abs(x - run_x) - 120 if y > -60 else 9999
    top = np.array([520, 700.0]); bot = np.array([250, -90.0]); p = np.array([x, y]); v = top - bot; t = np.clip(np.dot(p - bot, v) / np.dot(v, v), 0, 1); d_lift = np.linalg.norm(p - (bot + v * t)) - 46
    vx = ((x + 40) / 400) ** 2 + ((y + 130) / 175) ** 2
    d_vil = (math.sqrt(vx) - 1.0) * 170
    return min(d_run, d_lift, d_vil), d_run

def build_forest(cam, count=9000):
    species = [("Tree_Spruce_D", 3, 0.85, 1.25), ("Tree_Spruce_F", 2, 0.8, 1.15), ("Tree_Spruce_E", 3, 0.9, 1.3), ("Tree_Fir_A", 2, 0.9, 1.25), ("Tree_Pine_A", 1, 1.0, 1.4), ("Tree_Birch_A", 1, 1.0, 1.3), ("Tree_Birch_B", 1, 1.0, 1.4), ("Sapling_Spruce", 2, 0.9, 1.6), ("Shrub_Snow_A", 2, 1.0, 1.6), ("Shrub_Snow_B", 2, 1.0, 1.6), ("Log_Fallen", 1, 0.9, 1.2)]
    w = [s[1] for s in species]; cell = 12.0; made = 0
    xs = np.arange(-1100, 1100, cell); ys = np.arange(-700, 650, cell)
    pts = [(x + rnd.uniform(-.45, .45) * cell, y + rnd.uniform(-.45, .45) * cell) for x in xs for y in ys]; rnd.shuffle(pts)
    for x, y in pts:
        if made >= count: break
        z = K.hz(x, y); sl = K.slope(x, y)
        if K.grid_at(K.PLATE, x, y) > 0.9: continue
        dmin, drun = corridor_dist(x, y, cam)
        if dmin < 0: continue
        d = density(x, y, z, sl)
        if dmin < 55: d = min(1, d * 1.5 + 0.25)  # lisière plus dense au bord du dégagement
        if z < -2 or rnd.random() > d: continue
        sp = rnd.choices(species, w)[0]; nm, _, a, b = sp
        if sp[0].startswith(("Shrub", "Log")) and rnd.random() < 0.5: continue
        dist = math.hypot(x - cam[0], y - cam[1])
        lod = "" if dist < 420 else "_LOD1" if dist < 1000 else "_LOD2"
        if nm in ("Shrub_Snow_A", "Shrub_Snow_B", "Log_Fallen") and dist > 700: continue
        if lod == "_LOD2" and nm in ("Tree_Fir_A",) : lod = "_LOD1"
        if lod == "_LOD2" and nm.startswith(("Sapling", "Tree_Birch", "Tree_Pine")): lod = "_LOD2"
        K.inst(nm + lod if not nm.startswith(("Shrub", "Log")) else nm, x, y, z - 0.8, rnd.uniform(0, 6.28), rnd.uniform(a, b)); made += 1
    print("arbres", made, flush=True)

def build_village():
    """Rue principale est-ouest (y ≈ -130), bâtiments face à la rue, mobilier urbain, fontaine au centre."""
    y0 = -130.0; xs0, xs1 = -330.0, 250.0
    # tapis de neige tassée de la rue
    bm = bmesh.new(); n = 40; rows = []
    for i in range(n + 1):
        x = xs0 + (xs1 - xs0) * i / n; row = []
        for yy in (-11, 11): row.append(bm.verts.new((x, y0 + yy + 6 * math.sin(x / 90), K.hz(x, y0) + 0.35)))
        rows.append(row)
    for i in range(n): bm.faces.new((rows[i][0], rows[i + 1][0], rows[i + 1][1], rows[i][1]))
    me = bpy.data.meshes.new("rue"); bm.to_mesh(me); bm.free(); ob = bpy.data.objects.new("rue", me); bpy.context.collection.objects.link(ob)
    mt = bpy.data.materials.new("rue"); mt.use_nodes = True; pb = mt.node_tree.nodes["Principled BSDF"]; pb.inputs["Base Color"].default_value = (0.62, 0.66, 0.72, 1); pb.inputs["Roughness"].default_value = 0.75
    K.noise_bump(mt.node_tree, pb, 1.2, 0.4, 0.3); me.materials.append(mt)
    north = ["Chalet_A", "Hotel_A", "Mazot_A", "Chalet_B", "Restaurant_Terrasse", "Mazot_B", "Chalet_C", "Ecole_Ski"]
    south = ["Shop_Rental", "Chalet_B", "Hotel_B", "Mazot_B", "Chalet_A", "Restaurant_Terrasse", "Mazot_A", "Chalet_C"]
    placed = []
    for side, names in ((1, north), (-1, south)):
        x = xs0 + 60 + (0 if side == 1 else 35)
        for nm in names:
            w, d, h = dims(nm); gap = rnd.uniform(12, 26)
            if x + w > xs1 - 80: break
            ym = y0 + 6 * math.sin((x + w / 2) / 90) + side * (d / 2 + 15 + rnd.uniform(0, 4)); yaw = 0.0 if side == 1 else math.pi
            yaw += rnd.uniform(-0.05, 0.05); K.inst(nm, x + w / 2, ym, None, yaw, 1.0, -0.5); placed.append((nm, x + w / 2, ym)); x += w + gap
    # fontaine et mobilier
    K.inst("Fontaine", -40, y0, None, 0.0)
    for k in range(-6, 6):
        x = -40 + k * 42
        if abs(x + 40) < 25: continue
        for side in (-1, 1): K.inst("Lampadaire", x, y0 + 6 * math.sin(x / 90) + side * 12.5, None, 0.0)
    for x in (-150, -90, 30, 90): K.inst("Banc", x, y0 + 6 * math.sin(x / 90) - 12.5, None, math.pi / 2 * 2)
    for x in (-100, 60): K.inst("BonhommeNeige", x, y0 - 24, None, rnd.uniform(0, 6))
    for x in (-210, 110): K.inst("Buches", x, y0 + 38, None, rnd.uniform(0, 3))
    for x in (-175, 150): K.inst("RatelierSkis", x, y0 - 34, None, rnd.uniform(-.3, .3))
    K.inst("Dameuse", 120, y0 - 70, None, 0.4); K.inst("Gondola_StationBottom", 250, -90, 0.0, math.radians(60))
    return placed

def scene(night, cam):
    K.bpy.ops.wm.read_factory_settings(use_empty=True) if False else None
    mt = K.mat_terrain(); bm = bmesh.new(); N = K.N; vs = [[bm.verts.new((K.X[i, j], K.Y[i, j], K.HF[i, j])) for j in range(N)] for i in range(N)]
    for i in range(N - 1):
        for j in range(N - 1): bm.faces.new((vs[i][j], vs[i][j + 1], vs[i + 1][j + 1], vs[i + 1][j]))
    me = bpy.data.meshes.new("terrain"); bm.to_mesh(me); bm.free(); T = bpy.data.objects.new("terrain", me); bpy.context.collection.objects.link(T)
    for p in me.polygons: p.use_smooth = True
    sd = T.modifiers.new("s", "SUBSURF"); sd.levels = 1; sd.render_levels = 2; me.materials.append(mt)
    build_village(); build_forest(cam)
    # remontée et piquets : repris de keyart (pylônes, câble, cabines)
    top = Vector((520, 700)); bot = Vector((250, -90)); d = top - bot; L_ = d.length; dirv = d / L_; pts = []; n = int(L_ // 120)
    for k in range(n + 1):
        p = bot + dirv * (L_ * k / n); z = K.hz(p.x, p.y)
        if 0 < k < n: K.inst("Pylon_Lift_A", p.x, p.y, z - 1, math.atan2(dirv.x, -dirv.y) + math.pi / 2)
        pts.append(Vector((p.x, p.y, z + (36 if 0 < k < n else 22))))
    for lane, off in enumerate((-4.0, 4.0)):
        nrm = Vector((-dirv.y, dirv.x)) * off; cur = bpy.data.curves.new("cab", "CURVE"); cur.dimensions = "3D"; sp = cur.splines.new("POLY"); sp.points.add(len(pts) - 1)
        for k, p in enumerate(pts): sp.points[k].co = (p.x + nrm.x, p.y + nrm.y, p.z, 1)
        cur.bevel_depth = 0.35; co = bpy.data.objects.new("cable", cur); bpy.context.collection.objects.link(co)
        cm = bpy.data.materials.new("cable"); cm.use_nodes = True; cm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.03, 0.03, 0.035, 1); cm.node_tree.nodes["Principled BSDF"].inputs["Metallic"].default_value = 0.8; cur.materials.append(cm)
        for c in range(14):
            t = (c + 0.5 + 0.2 * lane) / 14; s = t * (len(pts) - 1); k = min(int(s), len(pts) - 2); f = s - k; p = pts[k] * (1 - f) + pts[k + 1] * f
            K.inst("Gondola_Cabin", p.x + nrm.x, p.y + nrm.y, p.z - 8.8, math.atan2(dirv.x, -dirv.y) + math.pi / 2, 1.0, 0.0)
    for k in range(40):
        y = -40 + k * 22; x = 150 + 0.26 * y
        for sd_ in (-95, 95): K.inst("Pole_Marker", x + sd_, y, None, 0.0, 1.4)

SHOTS = {
    "hero_day":      dict(cam=(-290, -450, 110), tgt=(60, -20, 120), lens=24, sun=(34, 128), exp=-2.2, fog=0.00002, night=False),
    "hero_sunset":   dict(cam=(-290, -450, 110), tgt=(60, -20, 120), lens=24, sun=(7, 112), exp=-1.6, fog=0.00006, night=False),
    "hero_night":    dict(cam=(-290, -450, 110), tgt=(60, -20, 120), lens=24, sun=(26, 120), exp=0.6, fog=0.00005, night=True),
    "village_day":   dict(cam=(-330, -420, 45), tgt=(-30, -140, 30), lens=26, sun=(30, 135), exp=-2.0, fog=0.0, night=False),
    "village_night": dict(cam=(-330, -420, 45), tgt=(-30, -140, 30), lens=26, sun=(26, 120), exp=0.9, fog=0.00004, night=True),
    "piste_day":     dict(cam=(330, 420, 170), tgt=(90, -60, 40), lens=28, sun=(34, 120), exp=-2.0, fog=0.00002, night=False),
}
if __name__ == "__main__":
    os.makedirs(K.OUT, exist_ok=True)
    for name in K.WHICH:
        S = SHOTS[name]; K.clean(); K.GLOWS.clear(); K.CACHE.clear(); rnd.seed(11)
        cz = max(S["cam"][2], K.hz(S["cam"][0], S["cam"][1]) + 40); cam = (S["cam"][0], S["cam"][1], cz)
        scene(S["night"], cam); K.world(S["sun"][0] if not S["night"] else -14, S["sun"][1], 1.0 if not S["night"] else 0.9, S["night"]); K.setup_render(1920, 1080)
        for pb in K.GLOWS: pb.inputs["Emission Strength"].default_value = 6.0 if S["night"] or S["sun"][0] < 10 else 0.5
        bpy.context.scene.view_settings.exposure = S["exp"]
        if S["fog"]: K.fog(S["fog"])
        el = math.radians(S["sun"][0]); rot = math.radians(S["sun"][1]); sl = bpy.data.lights.new("sun", "SUN")
        sl.energy = 1.1 if S["night"] else 9.0 if S["sun"][0] > 10 else 8.0; sl.angle = math.radians(1.2)
        sl.color = (1.0, 0.97, 0.9) if S["sun"][0] > 12 and not S["night"] else (1.0, 0.5, 0.24) if not S["night"] else (0.5, 0.62, 1.0)
        so = bpy.data.objects.new("sun", sl); bpy.context.collection.objects.link(so)
        so.rotation_euler = (Vector((math.cos(el) * math.sin(rot), math.cos(el) * math.cos(rot), math.sin(el))) * -1).to_track_quat("-Z", "Y").to_euler()
        K.camera(cam, S["tgt"], S["lens"]); bpy.context.scene.render.filepath = os.path.join(K.OUT, name + ".png"); bpy.ops.render.render(write_still=True); print("RENDU", name, flush=True)
