# Chipe-Oeufs DA semi-realiste : arbres, souches, plantes varies, textures (ecorce, herbe). Pivot au pied, face -Y.
# Usage : TEXDIR=<textures> python3 make_trees_v2.py <sortie>
import sys, os
from lib_tex2 import *
import lib_tex2
OUT = sys.argv[1]; os.makedirs(OUT, exist_ok=True)
def new(): reset(); lib_tex2._m.clear()
def trunk(h, d, col="6E4C2E", lean=0.0):
    C("Tronc", col, (0, 0, h / 2), d / 2, h, "ecorce", v=12)
    CN("Racines", col, (0, 0, 0.6), d * 0.95, d * 0.5, 1.2, "ecorce", v=12)
    for k in range(4):
        a = k * math.pi / 2 + 0.4; S("Racines", col, (math.cos(a) * d * 0.8, math.sin(a) * d * 0.8, 0.35), d * 0.35, (1.6, 0.6, 0.6), "ecorce", 8, 6)
def branch(x, y, z0, z1, d=0.5, col="6E4C2E"):
    import mathutils
    v = mathutils.Vector((x, y, z1 - z0)); mid = (x / 2, y / 2, z0 + (z1 - z0) / 2)
    o = C("Branche", col, mid, d / 2, v.length, "ecorce", v=8)
    o.rotation_euler = v.to_track_quat("Z", "Y").to_euler(); bpy.context.view_layer.objects.active = o; bpy.ops.object.transform_apply(rotation=True); T(o, "ecorce")
def crown(blobs, g1, g2, seed):
    for i, (x, y, z, r) in enumerate(blobs):
        lump("Feuillage" if i % 2 == 0 else "Feuillage2", g1 if i % 2 == 0 else g2, "feuille", (x, y, z), r, (1, 1, 0.85), seed + i, 0.55)
def fit(H):
    from mathutils import Vector
    o = [x for x in bpy.context.scene.objects if x.type == "MESH"]; zt = max((x.matrix_world @ Vector(c)).z for x in o for c in x.bound_box); f = H / zt
    for x in o: x.location = x.location * f; x.scale = (x.scale.x * f,) * 3
    bpy.ops.object.select_all(action="SELECT"); bpy.ops.object.transform_apply(location=True, scale=True)
def tree(name, H, th, td, col, g1, g2, blobs, br=(), seed=1):
    new(); trunk(th, td, col)
    for b in br: branch(*b, col=col)
    crown(blobs, g1, g2, seed); fit(H); finish(os.path.join(OUT, name + ".fbx"))
G1, G2 = "7CC468", "5CB256"
tree("tree_oak_a", 10, 4.4, 1.5, "6E4C2E", G1, G2, [(0,0,7.2,3.0),(-2.8,.4,6.3,2.3),(2.7,-.5,6.5,2.4),(.3,2.5,6.8,2.2),(-.3,-2.6,6.9,2.2),(0,0,9.0,2.1),(-1.7,-1,8.5,1.7),(1.8,1,8.4,1.7)], [], 10)
tree("tree_oak_b", 10, 4.0, 1.6, "5A3C28", "6EB85A", "4E9E48", [(0,0,6.9,3.3),(-3,0,6.0,2.3),(3,.3,6.1,2.4),(0,2.8,6.3,2.2),(0,-2.8,6.3,2.2),(-1.3,.5,8.7,2.0),(1.4,-.4,8.8,1.9)], [], 30)
tree("tree_birch", 10, 5.2, 1.0, "E8E4D8", "9AD070", "7CC468", [(0,0,7.4,2.2),(0,0,9.2,1.6),(-1.6,.3,6.2,1.7),(1.6,-.3,6.5,1.7),(0,1.6,6.3,1.5),(.2,-1.6,7.7,1.5)], [], 50)
# sapin : etages de cones feuillus
new(); trunk(3.2, 1.3, "5A3C28")
for k, (z, r, h) in enumerate([(3.6, 3.6, 3.6), (6.0, 2.8, 3.2), (8.1, 1.9, 3.0)]):
    CN("Feuillage" if k % 2 == 0 else "Feuillage2", "3E7A44" if k % 2 == 0 else "4E9552", (0, 0, z + h / 2), r, 0.3, h, "feuille", v=14)
    CN("Feuillage", "2F6A3A", (0, 0, z + 0.2), r * 1.04, r * 0.85, 0.5, "feuille", v=14)
S("Feuillage2", "5CB256", (0, 0, 11.0), 0.5, (1, 1, 1.4), "herbe"); fit(11); finish(os.path.join(OUT, "tree_pine.fbx"))
tree("tree_sakura", 10, 4.4, 1.4, "5A3C28", "F5A9C0", "FAC8D8", [(0,0,7.0,3.0),(-2.7,.3,6.3,2.3),(2.6,-.3,6.5,2.4),(.2,2.5,6.7,2.1),(-.2,-2.5,6.7,2.1),(0,0,8.9,2.0),(-1.5,-1.1,8.5,1.6)], [], 70)
tree("tree_round", 8, 3.0, 1.4, "6E4C2E", G1, G2, [(0,0,5.0,2.9),(-1.9,.4,4.4,2.0),(1.9,-.4,4.5,2.0),(0,1.9,4.6,1.8),(0,-1.9,4.6,1.8),(0,0,6.6,1.6)], [], 90)
# arbre mort + souche + tronc couche
new(); trunk(7.0, 1.4, "6E5A48"); branch(-2.2, 0, 4.2, 6.6, 0.5, "6E5A48"); branch(2.0, .5, 5.0, 7.2, 0.45, "6E5A48"); branch(.6, -1.6, 5.8, 7.6, 0.35, "6E5A48")
fit(8); finish(os.path.join(OUT, "tree_dead.fbx"))
new(); C("Souche", "6E4C2E", (0, 0, 0.7), 1.2, 1.4, "ecorce", v=14); CN("Racines", "6E4C2E", (0, 0, 0.4), 1.7, 1.2, 0.8, "ecorce", v=14)
C("Coupe", "C4A070", (0, 0, 1.42), 1.1, 0.06, "bois", v=14); finish(os.path.join(OUT, "stump.fbx"))
new(); C("Tronc", "6E4C2E", (0, 0, 0.8), 0.8, 6.0, "ecorce", v=12, rot=(0, math.pi / 2, 0)); C("Coupe", "C4A070", (3.02, 0, 0.8), 0.7, 0.06, "bois", v=12, rot=(0, math.pi / 2, 0))
lump("Mousse", "5CB256", "herbe", (-.5, 0, 1.5), 0.7, (2.0, .8, .35), 5, .3); finish(os.path.join(OUT, "log.fbx"))
# plantes
new()
for i, (x, y, h, c) in enumerate([(0, 0, 2.2, "5CB256"), (.5, .3, 1.8, "7CC468"), (-.5, .2, 2.0, "4E9E48"), (.2, -.5, 1.6, "7CC468"), (-.3, -.4, 1.9, "5CB256"), (.7, -.2, 1.5, "4E9E48")]):
    CN("Herbe", c, (x, y, h / 2), 0.28, 0.02, h, "herbe", v=5)
finish(os.path.join(OUT, "grass_tuft.fbx"))
new()
for k in range(7):
    a = k * 0.9; CN("Fronde", "4E9E48" if k % 2 else "3E8E44", (math.cos(a) * 0.9, math.sin(a) * 0.9, 0.9), 0.3, 0.02, 1.9, "herbe", v=5, rot=(math.sin(a) * 0.9, -math.cos(a) * 0.9, 0))
finish(os.path.join(OUT, "fern.fbx"))
new(); C("Tige", "3E8E44", (0, 0, 1.1), 0.1, 2.2, v=6)
for k in range(8):
    a = k * .785; S("Petale", "FFCD46", (math.cos(a) * .5, math.sin(a) * .5, 2.3), .26, (1, 1, .5), seg=8, rings=6)
S("Coeur", "6E4C2E", (0, 0, 2.3), .35, (1, 1, .6)); S("Feuille", "3E8E44", (.5, 0, 0.8), .45, (1.6, .5, .25))
finish(os.path.join(OUT, "sunflower.fbx"))
new(); C("Pied", "F2EAD8", (0, 0, 0.5), 0.22, 1.0, v=8); S("Chapeau", "C8323C", (0, 0, 1.1), .75, (1, 1, .6), "tissu")
for k in range(5): S("Point", "FFFFFF", (math.cos(k * 1.26) * .45, math.sin(k * 1.26) * .45, 1.3), .12, seg=6, rings=4)
finish(os.path.join(OUT, "mushroom.fbx"))
new(); lump("Buisson", "5CB256", "herbe", (0, 0, 1.0), 1.3, (1.3, 1.0, .8), 4, .5); lump("Buisson", "3E8E44", "herbe", (1.0, .5, .7), .9, (1, 1, .8), 6, .5)
for k in range(6): S("Baie", "C8323C", (-.9 + k * .4, -.9 + (k % 2) * .3, 1.0 + (k % 3) * .3), .15, seg=6, rings=4)
finish(os.path.join(OUT, "berry_bush.fbx"))
