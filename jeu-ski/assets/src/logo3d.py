# Logo « SKI & SNOW BATTLE » en lettres de glace 3D couvertes de neige (Blender Cycles). Usage : python3 logo3d.py <out.png>
import sys, os, math, random
OUTP = sys.argv[1]; sys.argv = [sys.argv[0], os.path.dirname(OUTP) or "."]
import bpy, bmesh
sys.path.insert(0, os.path.dirname(__file__)); import ui_render as U
from mathutils import Vector
FONT = "/tmp/claude-0/s/249879671918/scratchpad/bpyenv/lib/python3.13/site-packages/font_fredoka_one/files/FredokaOne-Regular.ttf"
def text_obj(txt, size, loc, extrude, bevel, offset=0.0):
    bpy.ops.object.text_add(location=loc); t = bpy.context.active_object; t.data.body = txt; t.data.font = bpy.data.fonts.load(FONT); t.data.size = size; t.data.align_x = "CENTER"; t.data.align_y = "CENTER"
    t.data.extrude = extrude; t.data.bevel_depth = bevel; t.data.bevel_resolution = 6; t.data.offset = offset; t.data.resolution_u = 14; t.rotation_euler = (math.radians(90), 0, 0)
    return t
def to_mesh(o):
    bpy.ops.object.select_all(action="DESELECT"); o.select_set(True); bpy.context.view_layer.objects.active = o; bpy.ops.object.convert(target="MESH"); return bpy.context.active_object
def snow_from(obj, seed, thick=0.07):
    bm = bmesh.new(); bm.from_mesh(obj.data); bm.transform(obj.matrix_world); bm.normal_update()
    sel = [f for f in bm.faces if f.normal.z > 0.55]
    b2 = bmesh.new(); vm = {}; r = random.Random(seed)
    for f in sel:
        fv = []
        for v in f.verts:
            k = v.index
            if k not in vm: vm[k] = b2.verts.new(v.co + Vector((0, 0, thick * (0.6 + 1.2 * r.random()))))
            fv.append(vm[k])
        try: b2.faces.new(fv)
        except ValueError: pass
    bmesh.ops.recalc_face_normals(b2, faces=b2.faces)
    bm.free(); me = bpy.data.meshes.new("snow"); b2.to_mesh(me); b2.free(); o = bpy.data.objects.new("snow", me); bpy.context.collection.objects.link(o)
    so = o.modifiers.new("so", "SOLIDIFY"); so.thickness = thick * 1.6; so.offset = -1; so.use_rim = True
    sd = o.modifiers.new("s", "SUBSURF"); sd.levels = 2; sd.render_levels = 2
    for p in me.polygons: p.use_smooth = True
    return o
U.clean(); W, H = 1800, 800
co = U.scene(W, H, 16, 6.7, tilt=12); co.data.ortho_scale = 16
lines = [("SKI & SNOW", 2.6, (0, 0, 1.55)), ("BATTLE", 2.9, (0, 0, -1.35))]
navy = bpy.data.materials.new("navy"); navy.use_nodes = True; pb = navy.node_tree.nodes["Principled BSDF"]; pb.inputs["Base Color"].default_value = (0.01, 0.04, 0.14, 1); pb.inputs["Roughness"].default_value = 0.25; pb.inputs["Coat Weight"].default_value = 0.6
for i, (txt, size, loc) in enumerate(lines):
    back = to_mesh(text_obj(txt, size, (loc[0], 0.28, loc[2]), 0.32, 0.12, offset=0.1)); back.data.materials.append(navy)
    for p in back.data.polygons: p.use_smooth = True
    front = to_mesh(text_obj(txt, size, loc, 0.3, 0.1)); front.data.materials.append(U.mat_ice((0.2, 0.58, 1.0), frost=0.5, seed=3 + i))
    for p in front.data.polygons: p.use_smooth = True
    sn = snow_from(front, 11 + i); sn.data.materials.append(U.mat_snow())
bpy.context.scene.render.filepath = OUTP; bpy.context.scene.cycles.samples = int(os.environ.get("SAMPLES", "96")); bpy.ops.render.render(write_still=True)
