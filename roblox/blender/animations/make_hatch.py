# Eclosion 3D : coupe chaque oeuf en capuchon haut + base basse (+ 6 eclats). usage: blender-python make_hatch.py OUT
import bpy, bmesh, sys, os, math, random
from mathutils import Vector
OUT = sys.argv[1]; os.makedirs(OUT, exist_ok=True); EGG = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "eggs")
for n in range(1, 11):
    bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.fbx(filepath=os.path.join(EGG, "oeuf_r%d.fbx" % n))
    o = [x for x in bpy.data.objects if x.type == "MESH"][0]; nm = o.name; zs = [v.co.z for v in o.data.vertices]; zc = min(zs) + (max(zs) - min(zs)) * .58
    res = []
    for keep_top in (True, False):
        c = o.copy(); c.data = o.data.copy(); bpy.context.collection.objects.link(c); bm = bmesh.new(); bm.from_mesh(c.data)
        for v in bm.verts: v.co.z += math.sin(v.co.x * 14 + v.co.y * 9) * .025 * (1 if abs(v.co.z - zc) < .08 else 0)
        g = bm.verts[:] + bm.edges[:] + bm.faces[:]; r = bmesh.ops.bisect_plane(bm, geom=g, plane_co=(0, 0, zc), plane_no=(0, 0, 1), clear_inner=keep_top, clear_outer=not keep_top)
        cut = [e for e in r["geom_cut"] if isinstance(e, bmesh.types.BMEdge)]
        bmesh.ops.edgenet_fill(bm, edges=cut) if cut else None
        bm.to_mesh(c.data); bm.free(); c.name = nm.replace("Coquille", "Coquille_haut" if keep_top else "Coquille_bas"); res.append(c)
    random.seed(n)
    for i in range(6):
        t = i / 6 * 6.283; bpy.ops.mesh.primitive_cone_add(vertices=3, radius1=.12, radius2=.01, depth=.02, location=(math.cos(t) * .45, math.sin(t) * .45, zc * .6)); s = bpy.context.object; s.name = nm.replace("Coquille", "Eclat")
        s.rotation_euler = (random.random(), random.random(), random.random()); bpy.ops.object.transform_apply(rotation=True)
        s.data.materials.clear(); s.data.materials.append(o.data.materials[0]) if o.data.materials else None
    o.select_set(False); bpy.data.objects.remove(o)
    bpy.ops.object.select_all(action="SELECT"); bpy.ops.export_scene.fbx(filepath=os.path.join(OUT, "oeuf_r%d_eclosion.fbx" % n), use_selection=True, global_scale=1, apply_unit_scale=True, axis_forward="-Z", axis_up="Y")
