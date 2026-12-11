# Planche contact : python3 prev_lot.py <sortie.png> <fbx...>  (rendu Cycles CPU, 3/4 avant -Y + vue de dessus optionnelle)
import bpy, sys, os, math, tempfile
from mathutils import Vector
from PIL import Image, ImageDraw
HERE = os.path.dirname(os.path.abspath(__file__)); TEX = os.path.join(HERE, "..", "textures")
out = sys.argv[1]; fbxs = sys.argv[2:]; tiles = []; tmp = tempfile.mkdtemp()
def shot(fbx, path, yaw, elev):
    bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.fbx(filepath=fbx)
    objs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    for o in objs:
        parts = o.name.split(".")[0].split("__"); key = parts[-1] if len(parts) > 2 else None
        try: r, g, b = (int(parts[1][i:i+2], 16) / 255 for i in (0, 2, 4))
        except Exception: r = g = b = .8
        m = bpy.data.materials.new(o.name); m.use_nodes = True; bs = m.node_tree.nodes["Principled BSDF"]; bs.inputs["Roughness"].default_value = .85
        if key and os.path.exists(os.path.join(TEX, key + ".png")):
            im = m.node_tree.nodes.new("ShaderNodeTexImage"); im.image = bpy.data.images.load(os.path.join(TEX, key + ".png"))
            mix = m.node_tree.nodes.new("ShaderNodeMix"); mix.data_type = "RGBA"; mix.blend_type = "MULTIPLY"; mix.inputs[0].default_value = 1
            mix.inputs[7].default_value = (r ** 2.2, g ** 2.2, b ** 2.2, 1)
            m.node_tree.links.new(im.outputs[0], mix.inputs[6]); m.node_tree.links.new(mix.outputs[2], bs.inputs["Base Color"])
        else: bs.inputs["Base Color"].default_value = (r ** 2.2, g ** 2.2, b ** 2.2, 1)
        if parts[0].startswith(("Ecume", "Flamme", "Runes", "Lueur", "Aureole", "Yeux")): bs.inputs["Emission Color"].default_value = (r, g, b, 1); bs.inputs["Emission Strength"].default_value = 0.6
        if parts[0] in ("Vitre",): bs.inputs["Roughness"].default_value = .2
        o.data.materials.clear(); o.data.materials.append(m)
    lo = Vector((1e9,) * 3); hi = Vector((-1e9,) * 3)
    for o in objs:
        for c in o.bound_box:
            w = o.matrix_world @ Vector(c); lo = Vector(map(min, lo, w)); hi = Vector(map(max, hi, w))
    ctr = (lo + hi) / 2; rad = (hi - lo).length / 2
    sc = bpy.context.scene; sc.render.engine = "CYCLES"; sc.cycles.device = "CPU"; sc.cycles.samples = 20; sc.cycles.use_denoising = False
    sc.render.resolution_x = 560; sc.render.resolution_y = 440
    sc.world = bpy.data.worlds.new("w"); sc.world.use_nodes = True; bg = sc.world.node_tree.nodes["Background"]; bg.inputs[0].default_value = (.62, .8, .95, 1); bg.inputs[1].default_value = 1.1
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN")); sun.data.energy = 4.5; sun.rotation_euler = (math.radians(50), 0, math.radians(-35)); sc.collection.objects.link(sun)
    bpy.ops.mesh.primitive_plane_add(size=400, location=(0, 0, 0)); fl = bpy.context.active_object; fm = bpy.data.materials.new("f"); fm.use_nodes = True
    fm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (.14, .32, .1, 1); fl.data.materials.append(fm)
    cam = bpy.data.cameras.new("c"); cam.lens = 40; cam.clip_end = 2000; co = bpy.data.objects.new("c", cam); sc.collection.objects.link(co); sc.camera = co
    d = rad * float(os.environ.get("DIST", 2.6)); ya = math.radians(yaw); ea = math.radians(elev)
    co.location = ctr + Vector((math.sin(ya) * math.cos(ea), -math.cos(ya) * math.cos(ea), math.sin(ea))) * d
    co.rotation_euler = (ctr - co.location).to_track_quat("-Z", "Y").to_euler()
    sc.render.filepath = path; bpy.ops.render.render(write_still=True)
ims = []
for f in fbxs:
    p = os.path.join(tmp, os.path.basename(f) + ".png"); shot(f, p, float(os.environ.get("YAW", 30)), float(os.environ.get("ELEV", 28)))
    im = Image.open(p).convert("RGB"); ImageDraw.Draw(im).text((8, 6), os.path.basename(f), fill=(255, 255, 255)); ims.append(im)
cols = 2 if len(ims) < 7 else 3; rows = (len(ims) + cols - 1) // cols
sheet = Image.new("RGB", (560 * cols, 440 * rows), (30, 30, 30))
for i, im in enumerate(ims): sheet.paste(im, ((i % cols) * 560, (i // cols) * 440))
sheet.save(out); print("OK", out)
