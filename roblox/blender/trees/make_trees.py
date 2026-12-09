# Chipe-Oeufs B2 : 6 arbres. 1 unite = 1 stud, pivot = pied du tronc au sol (0,0,0), devant -Y (= -Z Roblox).
import sys, os, math, random
sys.path.insert(0, "/home/user/APPS-VIE/scripts")
from blender_lib import *
import bpy
OUT = sys.argv[1]; os.makedirs(OUT, exist_ok=True)

from mathutils import Vector
def fit(H):
    o=[x for x in bpy.context.scene.objects if x.type=="MESH"]
    zt=max((x.matrix_world@Vector(c)).z for x in o for c in x.bound_box)
    f=H/zt
    for x in o:
        x.location=x.location*f; x.scale=(x.scale.x*f,)*3
    bpy.ops.object.select_all(action="SELECT"); bpy.ops.object.transform_apply(location=True,scale=True)

def tree(name, H, trunk_h, trunk_d, trunk_c, lights, blobs, seed):
    reset(); random.seed(seed)
    cyl("Tronc", trunk_c, (0, 0, trunk_h / 2), trunk_d / 2, trunk_h, v=12)
    cone("Racines", trunk_c, (0, 0, 0.35), trunk_d * 0.85, trunk_d * 0.5, 0.7, v=12)
    for i, (x, y, z, r, k) in enumerate(blobs):
        sph("Feuillage" if k == 0 else "Feuillage2", lights[k], (x, y, z), r, (1, 1, 0.9), seg=12, rings=8)
    fit(H)
    return export(os.path.join(OUT, name + ".fbx"))

res = {}
G1, G2 = "3E8E44", "5CB256"
def oak(s, name, seed):
    H = 10
    b = [(0,0,7.0,3.0,0),(-2.6,0.4,6.2,2.3,1),(2.5,-0.5,6.4,2.4,0),(0.3,2.4,6.6,2.2,1),(-0.3,-2.5,6.8,2.2,0),
         (0,0,8.8,2.1,1),(-1.6,-1,8.4,1.7,0),(1.7,1,8.3,1.7,1)]
    return tree(name, H, 4.4, 1.4, "6E4C2E", [G1, G2], b, seed)
res["tree_oak_a"] = oak(1, "tree_oak_a", 1)
b = [(0,0,6.8,3.2,1),(-2.8,0,6.0,2.2,0),(2.8,0.3,6.1,2.3,0),(0,2.7,6.3,2.1,1),(0,-2.7,6.3,2.1,0),
     (-1.2,0.5,8.6,2.0,0),(1.3,-0.4,8.7,1.9,1),(0,0,9.0,1.0,0)]
res["tree_oak_b"] = tree("tree_oak_b", 10, 4.0, 1.4, "6E4C2E", [G1, G2], b, 2)
b = [(0,0,7.2,2.2,0),(0,0,9.0,1.6,1),(-1.5,0.3,6.0,1.7,1),(1.5,-0.3,6.4,1.7,0),(0,1.5,6.2,1.5,1),
     (0.2,-1.5,7.6,1.5,0),(-0.8,0.5,8.4,1.4,1)]
res["tree_birch"] = tree("tree_birch", 10, 5.0, 1.0, "E8E4D8", ["4E9E4A", "7CC468"], b, 3)
# sapin : 3 etages de cones empiles
reset()
cyl("Tronc", "6E4C2E", (0, 0, 1.5), 0.7, 3.0, v=12)
cone("Racines", "6E4C2E", (0, 0, 0.35), 1.2, 0.8, 0.7, v=12)
for k, (z, r, h, c) in enumerate([(4.0, 3.4, 3.4, "2F7A3C"), (6.4, 2.6, 3.0, "3E8E44"), (8.6, 1.7, 2.8, "4FA352")]):
    cone("Feuillage" if k != 1 else "Feuillage2", c, (0, 0, z + h / 2 - 0.0), r, 0.25, h, v=14)
sph("Feuillage2", "5CB256", (0, 0, 10.6), 0.45, seg=10, rings=6)
fit(11)
res["tree_pine"] = export(os.path.join(OUT, "tree_pine.fbx"))
b = [(0,0,7.0,3.0,0),(-2.7,0.3,6.3,2.3,1),(2.6,-0.3,6.5,2.4,0),(0.2,2.5,6.7,2.1,1),(-0.2,-2.5,6.7,2.1,0),
     (0,0,8.9,2.0,1),(-1.5,-1.1,8.5,1.6,0),(1.6,1,8.4,1.6,1)]
res["tree_sakura"] = tree("tree_sakura", 10, 4.4, 1.4, "5A3C28", ["F5A9C0", "FAC8D8"], b, 5)
b = [(0,0,5.0,2.8,0),(-1.8,0.4,4.4,1.9,1),(1.8,-0.4,4.5,1.9,0),(0,1.8,4.6,1.7,1),(0,-1.8,4.6,1.7,0),(0,0,6.6,1.5,1)]
res["tree_round"] = tree("tree_round", 8, 3.0, 1.4, "6E4C2E", [G1, G2], b, 6)
print(res)
