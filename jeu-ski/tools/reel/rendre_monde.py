# Rend le monde RÉEL (export d'un vrai serveur Roblox + terrain et forêt calculés par le code du jeu) avec Blender Cycles.
# Usage : <python avec bpy> tools/reel/rendre_monde.py <export> <terrain> <sortie.png> <x,y,z caméra> <x,y,z cible> [focale] [échantillons]
# Aplats de couleur, sans textures : sert à juger placement, échelle, orientation et composition, pas l'image finale de Roblox.
import bpy, json, math, os, re, sys
from mathutils import Matrix, Vector
exp, ter, out, cam, tgt = sys.argv[1:6]; foc = float(sys.argv[6]) if len(sys.argv) > 6 else 24; spp = int(sys.argv[7]) if len(sys.argv) > 7 else 24
J = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))); A = J + "/assets"
T = Matrix(((-1, 0, 0), (0, 0, 1), (0, 1, 0)))  # Roblox -> Blender
v = lambda s: T @ Vector([float(x) for x in s.split(",")])
C, L = v(cam), v(tgt); FAR = 900
bpy.ops.wm.read_factory_settings(use_empty=True); sc = bpy.context.scene
mats = {}
def mat(h, kind=""):
    k = h + kind
    if k not in mats:
        m = mats[k] = bpy.data.materials.new(k); m.use_nodes = True; b = m.node_tree.nodes["Principled BSDF"]
        c = [(int(h[i:i + 2], 16) / 255) ** 2.2 for i in (0, 2, 4)]
        b.inputs["Base Color"].default_value = (*c, 1); b.inputs["Roughness"].default_value = 0.15 if kind == "verre" else 0.75
        if kind == "neon": b.inputs["Emission Color"].default_value = (*c, 1); b.inputs["Emission Strength"].default_value = 1.5
    return mats[k]
files = {}
for d in ("fbx", "fbx_v2", "fbx_v3", "fbx_v4"):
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
                verre = re.match(r"Vitre|Glace|Fenetres", o.name)
                o.data.materials.clear(); o.data.materials.append(mat(m.group(1) if m else "999999", "verre" if verre else ""))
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
        if (M.translation - C).length > FAR: continue
        if f[1] == "Pylon" and f[8]:
            h = float(f[3].split(",")[1]); M.translation.z -= h / 2; inst(f[8], M); continue
        me = prim(f[6]).copy(); me.materials.clear(); me.materials.append(mat(f[4], "neon" if f[5] == "Neon" else "verre" if f[5] == "Glass" else ""))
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
o = bpy.data.objects.new("sol", me); sc.collection.objects.link(o)
for l in L_[2 * n + 2:]:
    f = l.split("|")
    if f[0] == "A":
        yaw, sca = float(f[5]), float(f[6]); R = T @ Matrix.Rotation(yaw, 3, "Y") @ T.inverted(); M = R.to_4x4() @ Matrix.Scale(sca, 4); M.translation = T @ Vector([float(x) for x in f[2:5]]); inst(f[1], M)
sun = bpy.data.objects.new("s", bpy.data.lights.new("s", "SUN")); sun.data.energy = 4; sun.data.angle = 0.02; sun.data.color = (1, .95, .87); sun.rotation_euler = (math.radians(52), 0, math.radians(35)); sc.collection.objects.link(sun)
w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True; w.node_tree.nodes["Background"].inputs[0].default_value = (.42, .6, .9, 1); w.node_tree.nodes["Background"].inputs[1].default_value = .8
ca = bpy.data.objects.new("c", bpy.data.cameras.new("c")); ca.data.lens = foc; ca.data.clip_end = 6000; ca.data.clip_start = 0.5; ca.location = C; ca.rotation_euler = (L - C).to_track_quat("-Z", "Y").to_euler(); sc.collection.objects.link(ca); sc.camera = ca
sc.render.engine = "CYCLES"; sc.cycles.samples = spp; sc.cycles.use_denoising = True; sc.cycles.max_bounces = 4; sc.view_settings.view_transform = "Standard"
sc.render.resolution_x, sc.render.resolution_y = 1280, 720; sc.render.filepath = out; sc.render.threads_mode = "FIXED"; sc.render.threads = int(os.environ.get("THREADS", 4))
bpy.ops.render.render(write_still=True); print("rendu", out, "pièces", np_)
