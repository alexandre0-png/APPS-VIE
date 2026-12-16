# Reimporte chaque FBX et mesure taille (studs), pieces, triangles, pivot.  Usage : python3 measure.py > ../MESURES.txt
import bpy, os, glob
from mathutils import Vector
D = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "fbx")
print("fichier;L(x);H(z);P(y);zmin;pieces;triangles")
for f in sorted(glob.glob(D + "/*.fbx")):
    bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.fbx(filepath=f)
    ms = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    pts = [o.matrix_world @ Vector(c) for o in ms for c in o.bound_box]
    lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts))); hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in ms)
    print("%s;%.2f;%.2f;%.2f;%.3f;%d;%d" % (os.path.basename(f)[:-4], hi.x - lo.x, hi.z - lo.z, hi.y - lo.y, lo.z, len(ms), tris))
