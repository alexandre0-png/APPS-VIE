# Rend le monde RÉEL (export d'un vrai serveur Roblox + terrain et forêt calculés par le code du jeu) avec Blender Cycles.
# Usage : <python avec bpy> tools/reel/rendre_monde.py <export> <terrain> <sortie.png> <x,y,z caméra> <x,y,z cible> [focale] [échantillons]
# Aplats de couleur par défaut. Avec TEX=<dossier des textures> ASPECTS=<tools/reel/aspects.luau> VARIANTES=<json {variante: [texture, studs]}> : mêmes
# matériaux PBR que le jeu (couleur × texture, relief, rugosité). Ce n'est pas le moteur de Roblox : lumière et ombres diffèrent.
# Image de présentation : SCENE=<json {"poses": fichier, "skieurs": [{"pose", "at": [x, hauteur sur le sol, z], "dir": [x, z], "T": couleurs}], "ciel": "day",
# "soleil": [azimut, élévation, énergie], "res": [l, h]}> ajoute des personnages équipés (assets/src/apercu_equipement.py) et le ciel du jeu ; dans la
# caméra et la cible, une hauteur « +h » se compte depuis le sol.
import bpy, json, math, os, re, sys
from mathutils import Matrix, Vector
exp, ter, out, cam, tgt = sys.argv[1:6]; foc = float(sys.argv[6]) if len(sys.argv) > 6 else 24; spp = int(sys.argv[7]) if len(sys.argv) > 7 else 24
J = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))); A = J + "/assets"
T = Matrix(((-1, 0, 0), (0, 0, 1), (0, 1, 0)))  # Roblox -> Blender
v = lambda s: T @ Vector([float(x) for x in s.split(",")])
SCN = json.loads(os.environ["SCENE"]) if os.environ.get("SCENE") else {}
_t = open(ter, encoding="utf8").read().split("\n"); _h = _t[0].split("|"); _cx, _cz, _st, _n = float(_h[1]), float(_h[2]), float(_h[3]), int(_h[4]); GR = [[float(c.split(":")[0]) for c in l.split(" ")] for l in _t[1:2 * _n + 2]]
def sol(x, z):
    a, b = (x - _cx) / _st + _n, (z - _cz) / _st + _n; i, k = int(a), int(b); u, w_ = a - i, b - k
    return GR[i][k] * (1 - u) * (1 - w_) + GR[i + 1][k] * u * (1 - w_) + GR[i][k + 1] * (1 - u) * w_ + GR[i + 1][k + 1] * u * w_
def point(s_):
    a = s_.split(","); return a if not a[1].startswith("+") else [a[0], str(sol(float(a[0]), float(a[2])) + float(a[1])), a[2]]
C, L = v(",".join(point(cam))), v(",".join(point(tgt))); FAR = 900
bpy.ops.wm.read_factory_settings(use_empty=True); sc = bpy.context.scene
mats = {}
TEX = os.environ.get("TEX"); ASP = json.load(open(os.environ["ASPECTS"])) if TEX else {"pieces": {}, "base": {}}; VAR = json.load(open(os.environ["VARIANTES"])) if TEX else {}
def pbr(m, variant, tint):
    """Branche les cartes d'une variante (projection en boîte, pas en studs) sur le matériau `m` ; tint : couleur linéaire ou nœud."""
    if not TEX or variant not in VAR or not VAR[variant][0]: return
    tex, studs = VAR[variant]; tex = tex.replace("_albedo", ""); nt = m.node_tree; b = nt.nodes["Principled BSDF"]
    if not os.path.exists(f"{TEX}/{tex}_albedo.png"): return
    geo = nt.nodes.new("ShaderNodeNewGeometry"); mp = nt.nodes.new("ShaderNodeVectorMath"); mp.operation = "SCALE"; mp.inputs[3].default_value = 1 / studs; nt.links.new(geo.outputs["Position"], mp.inputs[0])
    def img(suffix, data):
        n = nt.nodes.new("ShaderNodeTexImage"); n.image = bpy.data.images.load(f"{TEX}/{tex}_{suffix}.png", check_existing=True); n.projection = "BOX"; n.projection_blend = .25
        if data: n.image.colorspace_settings.name = "Non-Color"
        nt.links.new(mp.outputs[0], n.inputs[0]); return n
    mix = nt.nodes.new("ShaderNodeMix"); mix.data_type = "RGBA"; mix.blend_type = "MULTIPLY"; mix.inputs[0].default_value = 1
    nt.links.new(img("albedo", False).outputs[0], mix.inputs[6])
    if isinstance(tint, tuple): mix.inputs[7].default_value = (*tint, 1)
    else: nt.links.new(tint, mix.inputs[7])
    nt.links.new(mix.outputs[2], b.inputs["Base Color"])
    if os.path.exists(f"{TEX}/{tex}_roughness.png"): nt.links.new(img("roughness", True).outputs[0], b.inputs["Roughness"])
    if os.path.exists(f"{TEX}/{tex}_metalness.png"): nt.links.new(img("metalness", True).outputs[0], b.inputs["Metallic"])
    if os.path.exists(f"{TEX}/{tex}_normal.png"):
        sep = nt.nodes.new("ShaderNodeSeparateColor"); nt.links.new(img("normal", True).outputs[0], sep.inputs[0]); bp = nt.nodes.new("ShaderNodeBump"); bp.inputs["Strength"].default_value = .35; bp.inputs["Distance"].default_value = .3
        nt.links.new(sep.outputs[1], bp.inputs["Height"]); nt.links.new(bp.outputs[0], b.inputs["Normal"])  # approximation : relief tiré du canal vert
def mat(h, kind="", variant=""):
    k = h + kind + variant
    if k not in mats:
        m = mats[k] = bpy.data.materials.new(k); m.use_nodes = True; b = m.node_tree.nodes["Principled BSDF"]
        c = [(int(h[i:i + 2], 16) / 255) ** 2.2 for i in (0, 2, 4)]
        b.inputs["Base Color"].default_value = (*c, 1); b.inputs["Roughness"].default_value = 0.15 if kind == "verre" else 0.75
        if kind == "neon": b.inputs["Emission Color"].default_value = (*c, 1); b.inputs["Emission Strength"].default_value = 1.5
        if variant: pbr(m, variant, tuple(c))
    return mats[k]
def rameaux(nus=False):
    """Branches découpées par la transparence de leur texture (SurfaceAppearance Ski_Rameaux) : UV du modèle."""
    cle = "rameaux_nus" if nus else "rameaux"
    if cle not in mats:
        m = mats[cle] = bpy.data.materials.new("rameaux"); m.use_nodes = True; nt = m.node_tree; b = nt.nodes["Principled BSDF"]; b.inputs["Roughness"].default_value = .8
        n = nt.nodes.new("ShaderNodeTexImage"); n.image = bpy.data.images.load(A + f"/textures_pbr/{cle}_albedo.png"); nt.links.new(n.outputs[0], b.inputs["Base Color"]); nt.links.new(n.outputs[1], b.inputs["Alpha"])
    return mats[cle]
def allume(force):
    k = f"allume{force}"
    if k not in mats: m = mats[k] = bpy.data.materials.new(k); m.use_nodes = True; b = m.node_tree.nodes["Principled BSDF"]; b.inputs["Emission Color"].default_value = (1, .62, .28, 1); b.inputs["Emission Strength"].default_value = force
    return mats[k]
files = {}
for d in ("fbx", "fbx_v2", "fbx_v3", "fbx_v4", "fbx_v5", "fbx_v6"):
    if os.path.isdir(f"{A}/{d}"):
        for f in os.listdir(f"{A}/{d}"):
            if f.endswith(".fbx"): files[f[:-4]] = f"{A}/{d}/{f}"
cols = {}
def model(name):
    if name not in cols:
        before = set(bpy.data.objects); bpy.ops.import_scene.fbx(filepath=files[name]); new = [o for o in bpy.data.objects if o not in before]
        c = cols[name] = bpy.data.collections.new(name)
        for o in new:
            for u in list(o.users_collection): u.objects.unlink(o)
            if o.type == "MESH":
                c.objects.link(o); m = re.search(r"__([0-9A-Fa-f]{6})", o.name)
                if SCN.get("nuit") and re.match(r"Fenetres|Lueur", o.name):  # éclairages de nuit du jeu (NightLights) : fenêtres et lampadaires allumés
                    o.data.materials.clear(); o.data.materials.append(allume(2.2 if o.name.startswith("Fen") else 14)); continue
                verre = re.match(r"Vitre|Glace|Fenetres", o.name)
                look = ASP["pieces"].get(name + "|" + re.sub(r"\.\d{3}$", "", o.name)); h = "%02x%02x%02x" % tuple(int(x) for x in look["c"]) if look and look["c"] else (m.group(1) if m else "999999")
                o.data.materials.clear(); o.data.materials.append(rameaux(o.name.startswith("Ramilles")) if o.name.startswith(("Rameaux", "Ramilles")) else mat(h, "verre" if verre else "", look["v"] if look else ""))
    return cols[name]
def inst(name, M):
    if name not in files: return
    o = bpy.data.objects.new(name, None); o.instance_type = "COLLECTION"; o.instance_collection = model(name); o.matrix_world = M; sc.collection.objects.link(o)
raw = open(exp, encoding="utf8").read(); rows = "\n".join(json.loads(raw[raw.index("\n[") + 1:])[0]).split("\n")
def mtx(s):
    f = [float(x) for x in s.split(",")]; R = Matrix((f[3:6], f[6:9], f[9:12])); M = (T @ R @ T.inverted()).to_4x4(); M.translation = T @ Vector(f[:3]); return M
base = {}
def prim(shape):
    if shape not in base:
        if shape == "Ball": bpy.ops.mesh.primitive_uv_sphere_add(radius=0.5)
        elif shape == "Cylinder": bpy.ops.mesh.primitive_cylinder_add(radius=0.5, depth=1, rotation=(0, math.pi / 2, 0)); bpy.ops.object.transform_apply(rotation=True)
        else: bpy.ops.mesh.primitive_cube_add(size=1)
        o = bpy.context.object; base[shape] = o.data; bpy.data.objects.remove(o)
    return base[shape]
np_ = 0
for r in rows:
    f = r.split("|")
    if f[0] == "M":
        M = mtx(f[2])
        if (M.translation - C).length < FAR: inst(f[1], M)
    elif f[0] == "P":
        M = mtx(f[2])
        if (M.translation - C).length > FAR or f[1] in SCN.get("sans", []): continue
        if f[1] == "Pylon" and f[8]:
            h = float(f[3].split(",")[1]); M.translation.z -= h / 2; inst(f[8], M); continue
        me = prim(f[6]).copy(); me.materials.clear(); me.materials.append(allume(10) if SCN.get("nuit") and f[1] == "Bulb" else mat(f[4], "neon" if f[5] == "Neon" else "verre" if f[5] == "Glass" else "", ASP["base"].get(f[5], "")))
        o = bpy.data.objects.new(f[1], me); s = [float(x) for x in f[3].split(",")]
        o.matrix_world = M @ Matrix.Diagonal((s[0], s[2], s[1], 1)); sc.collection.objects.link(o); np_ += 1
L_ = open(ter, encoding="utf8").read().split("\n"); _, cx, cz, st, n = L_[0].split("|"); cx, cz, st, n = float(cx), float(cz), float(st), int(n)
vs, cs, idx = [], [], {}
for i in range(2 * n + 1):
    for k, cell in enumerate(L_[1 + i].split(" ")):
        h, c = cell.split(":"); h = float(h)
        if h > -900: idx[(i, k)] = len(vs); vs.append(T @ Vector((cx + (i - n) * st, h, cz + (k - n) * st))); cs.append([(int(c[j:j + 2], 16) / 255) ** 2.2 for j in (0, 2, 4)] + [1])
fs = [(idx[(i, k)], idx[(i + 1, k)], idx[(i + 1, k + 1)], idx[(i, k + 1)]) for i in range(2 * n) for k in range(2 * n) if all(q in idx for q in ((i, k), (i + 1, k), (i + 1, k + 1), (i, k + 1)))]
me = bpy.data.meshes.new("sol"); me.from_pydata(vs, [], fs); at = me.color_attributes.new("c", "FLOAT_COLOR", "POINT")
for j, c in enumerate(cs): at.data[j].color = c
me.shade_smooth(); m = bpy.data.materials.new("sol"); m.use_nodes = True; nt = m.node_tree; a = nt.nodes.new("ShaderNodeVertexColor"); a.layer_name = "c"
nt.links.new(a.outputs[0], nt.nodes["Principled BSDF"].inputs["Base Color"]); nt.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.6; me.materials.append(m)
if TEX: pbr(m, "Ski_Poudreuse", a.outputs[0])
o = bpy.data.objects.new("sol", me); sc.collection.objects.link(o)
for l in L_[2 * n + 2:]:
    f = l.split("|")
    if f[0] == "A":
        yaw, sca = float(f[5]), float(f[6]); R = T @ Matrix.Rotation(yaw, 3, "Y") @ T.inverted(); M = R.to_4x4() @ Matrix.Scale(sca, 4); M.translation = T @ Vector([float(x) for x in f[2:5]]); inst(f[1], M)
sun = bpy.data.objects.new("s", bpy.data.lights.new("s", "SUN")); sun.data.energy = 4; sun.data.angle = 0.02; sun.data.color = (1, .95, .87); sun.rotation_euler = (math.radians(52), 0, math.radians(35)); sc.collection.objects.link(sun)
w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True; w.node_tree.nodes["Background"].inputs[0].default_value = (.42, .6, .9, 1); w.node_tree.nodes["Background"].inputs[1].default_value = .8
ca = bpy.data.objects.new("c", bpy.data.cameras.new("c")); ca.data.lens = foc; ca.data.clip_end = 6000; ca.data.clip_start = 0.5; ca.location = C; ca.rotation_euler = (L - C).to_track_quat("-Z", "Y").to_euler(); sc.collection.objects.link(ca); sc.camera = ca
if SCN:
    sys.dont_write_bytecode = True; sys.path.insert(0, A + "/src"); import apercu_equipement as eq
    P_ = {d["name"]: d for d in json.load(open(SCN["poses"]))}
    for k in SCN.get("skieurs", []):
        x, h, z = k["at"]; fx, fz = k["dir"]; n_ = math.hypot(fx, fz); fx, fz = fx / n_, fz / n_; d = P_[k["pose"]]
        pente = (sol(x + fx * 4, z + fz * 4) - sol(x - fx * 4, z - fz * 4)) / 8 * (0.4 if h > 1 else 1)
        f = Vector((fx, pente, fz)).normalized()
        r = f.cross(Vector((0, 1, 0))).normalized(); u = r.cross(f); R = Matrix((r, u, -f)).transposed()  # repère Roblox : droite, haut, arrière
        if d["board"]: R = R @ Matrix.Rotation(math.radians(-90), 3, "Y")  # planche : la descente est -X de la racine
        W = (T @ R @ T.inverted()).to_4x4(); W.translation = T @ (Vector((x, sol(x, z) + h, z)) + u * (3.0 if d["board"] else 3.12))
        ob = eq.personnage(d, k["T"]); bpy.context.view_layer.update()
        for o in ob: o.matrix_world = W @ o.matrix_world
    for m in bpy.data.materials:  # le contrôle des faces à l'envers (magenta) n'a pas sa place dans une image de présentation
        for nd in (list(m.node_tree.nodes) if m.node_tree else []):
            if nd.type == "EMISSION": nd.inputs[1].default_value = 0
    az, el, en = SCN.get("soleil", [200, 50, 4]); az, el = math.radians(az), math.radians(el); sd = T @ Vector((math.sin(az) * math.cos(el), math.sin(el), -math.cos(az) * math.cos(el)))
    sun.rotation_euler = sd.to_track_quat("Z", "Y").to_euler(); sun.data.energy = en
    if "teinte" in SCN: sun.data.color = SCN["teinte"]
    if "ambiance" in SCN: w.node_tree.nodes["Background"].inputs[0].default_value = (*SCN["ambiance"][:3], 1); w.node_tree.nodes["Background"].inputs[1].default_value = SCN["ambiance"][3]
    sc.render.film_transparent = True; ca.data.dof.use_dof = "nette" in SCN
    if "nette" in SCN: ca.data.dof.focus_distance = SCN["nette"]; ca.data.dof.aperture_fstop = SCN.get("f", 0.12)
sc.render.engine = "CYCLES"; sc.cycles.samples = spp; sc.cycles.use_denoising = True; sc.cycles.max_bounces = 4; sc.view_settings.view_transform = "Standard"
sc.render.resolution_x, sc.render.resolution_y = SCN.get("res", [1280, 720]); sc.render.filepath = out; sc.render.threads_mode = "FIXED"; sc.render.threads = int(os.environ.get("THREADS", 4))
bpy.ops.render.render(write_still=True); print("rendu", out, "pièces", np_)
if SCN:  # ciel du jeu (assets/sky) derrière l'image, pixel par pixel
    import numpy as np; from PIL import Image
    im = np.asarray(Image.open(out).convert("RGBA")).astype(float) / 255; hh, ww = im.shape[:2]; k = max(ww, hh); t = ca.data.sensor_width / 2 / ca.data.lens
    px = (np.arange(ww) + .5 - ww / 2) / (k / 2) * t; py = -(np.arange(hh) + .5 - hh / 2) / (k / 2) * t; gx, gy = np.meshgrid(px, py); M3 = np.array(ca.matrix_world.to_3x3())
    d = np.stack([gx, gy, -np.ones_like(gx)], -1) @ M3.T; X, Y, Z = -d[..., 0], d[..., 2], d[..., 1]; back = np.zeros((hh, ww, 3)); ax, ay, az_ = abs(X), abs(Y), abs(Z)
    F = {"Ft": ((az_ >= ax) & (az_ >= ay) & (Z < 0), X, -Y, az_), "Bk": ((az_ >= ax) & (az_ >= ay) & (Z >= 0), -X, -Y, az_), "Rt": ((ax > az_) & (ax >= ay) & (X > 0), Z, -Y, ax), "Lf": ((ax > az_) & (ax >= ay) & (X <= 0), -Z, -Y, ax), "Up": ((ay > ax) & (ay > az_) & (Y > 0), X, -Z, ay), "Dn": ((ay > ax) & (ay > az_) & (Y <= 0), X, Z, ay)}
    for f_, (msk, uu, vv, q) in F.items():
        if msk.any():
            t_ = np.asarray(Image.open(f"{A}/sky/{SCN.get('ciel', 'day')}_{f_}.jpg").convert("RGB")).astype(float) / 255; N = t_.shape[0]
            back[msk] = t_[np.clip(((vv[msk] / q[msk] + 1) / 2 * N).astype(int), 0, N - 1), np.clip(((uu[msk] / q[msk] + 1) / 2 * N).astype(int), 0, N - 1)]
    al = im[..., 3:]; Image.fromarray((np.clip(im[..., :3] * al + back * (1 - al), 0, 1) * 255).astype("uint8")).save(out)
