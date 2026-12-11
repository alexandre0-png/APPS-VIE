import bpy, sys, os, math, glob
from mathutils import Vector
args = sys.argv[sys.argv.index('--')+1:]; OUT = args[0]; files = args[1:]
TEX = [os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'textures'), '/tmp/claude-0/wt-blender/roblox/blender/eggs/textures']
os.makedirs(OUT, exist_ok=True)
def findtex(k):
    for d in TEX:
        p = os.path.join(d, k + '.png')
        if os.path.exists(p): return p
for f in files:
    bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.fbx(filepath=f)
    objs = [o for o in bpy.data.objects if o.type == 'MESH']
    for o in objs:
        p = o.name.split('__'); h = p[1][:6] if len(p) > 1 else 'CCCCCC'; k = p[2].split('.')[0] if len(p) > 2 else None
        try: rgb = [(int(h[i:i+2], 16) / 255) ** 2.2 for i in (0, 2, 4)]
        except: rgb = [.8, .8, .8]
        m = bpy.data.materials.new('m'); m.use_nodes = True; nt = m.node_tree; bs = nt.nodes['Principled BSDF']; bs.inputs['Roughness'].default_value = .6
        tp = findtex(k) if k else None
        if tp and o.data.uv_layers:
            ti = nt.nodes.new('ShaderNodeTexImage'); ti.image = bpy.data.images.load(tp); mx = nt.nodes.new('ShaderNodeMix'); mx.data_type = 'RGBA'; mx.blend_type = 'MULTIPLY'; mx.inputs[0].default_value = 1
            mx.inputs[7].default_value = rgb + [1]; nt.links.new(ti.outputs[0], mx.inputs[6]); nt.links.new(mx.outputs[2], bs.inputs['Base Color'])
        else: bs.inputs['Base Color'].default_value = rgb + [1]
        if p[0].split('.')[0] in ('Yeux', 'Lueur', 'Aureole'): bs.inputs['Emission Color'].default_value = rgb + [1]; bs.inputs['Emission Strength'].default_value = 1.5
        o.data.materials.clear(); o.data.materials.append(m)
    pts = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
    lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts))); hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    ctr = (lo + hi) / 2; sz = max(hi.x - lo.x, hi.y - lo.y, hi.z - lo.z)
    cam = bpy.data.cameras.new('c'); cam.type = 'ORTHO'; cam.ortho_scale = sz * 1.3; co = bpy.data.objects.new('c', cam); bpy.context.collection.objects.link(co)
    d = Vector((-.55, -1, .55)).normalized(); co.location = ctr + d * sz * 4; co.rotation_euler = (-d).to_track_quat('-Z', 'Y').to_euler(); bpy.context.scene.camera = co
    sun = bpy.data.lights.new('s', 'SUN'); sun.energy = 3.5; so = bpy.data.objects.new('s', sun); bpy.context.collection.objects.link(so); so.rotation_euler = (.8, .2, -.6)
    w = bpy.data.worlds.new('w'); w.use_nodes = True; w.node_tree.nodes['Background'].inputs[0].default_value = (.85, .88, .95, 1); w.node_tree.nodes['Background'].inputs[1].default_value = 1.2; bpy.context.scene.world = w
    s = bpy.context.scene; s.render.engine = 'CYCLES'; s.cycles.samples = 24; s.cycles.device = 'CPU'; s.render.film_transparent = True
    s.render.resolution_x = s.render.resolution_y = 256; s.render.filepath = os.path.join(OUT, os.path.basename(f).replace('.fbx', '.png')); bpy.ops.render.render(write_still=True)
