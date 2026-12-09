import bpy, sys, os, math
from mathutils import Vector
fbx, tex, out, cx, cy, cz, tz, sz = sys.argv[-8], sys.argv[-7], sys.argv[-6], *map(float, sys.argv[-5:])
bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.fbx(filepath=fbx)
for o in [o for o in bpy.context.scene.objects if o.type == "MESH"]:
    parts = o.name.split(".")[0].split("__"); key = parts[-1] if len(parts) > 2 else None
    try: r, g, b = (int(parts[1][i:i+2], 16) / 255 for i in (0, 2, 4))
    except Exception: r = g = b = .8
    m = bpy.data.materials.new(o.name); m.use_nodes = True; bs = m.node_tree.nodes["Principled BSDF"]; bs.inputs["Roughness"].default_value = .8
    if key and os.path.exists(os.path.join(tex, key + ".png")):
        im = m.node_tree.nodes.new("ShaderNodeTexImage"); im.image = bpy.data.images.load(os.path.join(tex, key + ".png"))
        mix = m.node_tree.nodes.new("ShaderNodeMix"); mix.data_type = "RGBA"; mix.blend_type = "MULTIPLY"; mix.inputs[0].default_value = 1
        mix.inputs[7].default_value = (r ** 2.2 * 1.0 + .0, g ** 2.2, b ** 2.2, 1) if False else (min(1, r * 1.0), min(1, g), min(1, b), 1)
        m.node_tree.links.new(im.outputs[0], mix.inputs[6]); m.node_tree.links.new(mix.outputs[2], bs.inputs["Base Color"])
    else: bs.inputs["Base Color"].default_value = (r ** 2.2, g ** 2.2, b ** 2.2, 1)
    o.data.materials.clear(); o.data.materials.append(m)
for o in [o for o in bpy.context.scene.objects if o.name.startswith(("Toit","Faitage","Pignon"))]: bpy.data.objects.remove(o)
sc = bpy.context.scene; sc.render.engine = "CYCLES"; sc.cycles.device = "CPU"; sc.cycles.samples = 24; sc.cycles.use_denoising = False
sc.render.resolution_x = 900; sc.render.resolution_y = 700
sc.world = bpy.data.worlds.new("w"); sc.world.use_nodes = True; bg = sc.world.node_tree.nodes["Background"]; bg.inputs[0].default_value = (.55, .75, .95, 1); bg.inputs[1].default_value = 1.0
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN")); sun.data.energy = 4; sun.rotation_euler = (math.radians(45), 0, math.radians(30)); sc.collection.objects.link(sun)
bpy.ops.mesh.primitive_plane_add(size=300); fl = bpy.context.active_object; fm = bpy.data.materials.new("f"); fm.use_nodes = True
fm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (.12, .3, .08, 1); fl.data.materials.append(fm)
cam = bpy.data.cameras.new("c"); cam.lens = 35; cam.clip_end = 1000; co = bpy.data.objects.new("c", cam); sc.collection.objects.link(co); sc.camera = co
co.location = (cx, cy, cz); co.rotation_euler = (Vector((0, 0, tz)) - Vector((cx, cy, cz))).to_track_quat("-Z", "Y").to_euler()
sc.render.filepath = out; bpy.ops.render.render(write_still=True)
