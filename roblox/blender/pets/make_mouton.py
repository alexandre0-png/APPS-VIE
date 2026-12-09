# Chipe-Oeufs : Mouton normal (laine blanche) (pet). Devant = -Y, origine au centre du sol, hauteur normalisee a 1, gauche = +X.
# Pieces nommees Nom__RRGGBB (couleur lue par le code). Budget : <= 40 pieces, aucune boite.
# Usage : python make_mouton_dore.py <dossier_sortie>
import sys, os, math
sys.path.insert(0, "/home/user/APPS-VIE/scripts")
from blender_lib import *
import bpy
from mathutils import Vector

OUT = sys.argv[1]
os.makedirs(OUT, exist_ok=True)

LAINE, LAINE2, LAINE3 = "FFC21F", "E39A00", "FFD84A"
VISAGE, VISAGE2, OREILLE, SABOT = "6E4C2E", "5A3C28", "8A5A30", "3A2A1C"


def normalize():
    objs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    pts = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
    zmin = min(p.z for p in pts)
    h = max(p.z for p in pts) - zmin
    f = 1.0 / h
    cx = (min(p.x for p in pts) + max(p.x for p in pts)) / 2
    cy = (min(p.y for p in pts) + max(p.y for p in pts)) / 2
    for o in objs:
        o.location = ((o.location.x - cx) * f, (o.location.y - cy) * f, (o.location.z - zmin) * f)
        o.scale = (o.scale.x * f,) * 3
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.transform_apply(location=True, scale=True)


def build():
    W, D = "FAFAFA", "3A3A42"
    sph("Corps", W, (0, 0, 0.50), 1, (0.40, 0.56, 0.34), seg=16, rings=10)
    puffs = [(-0.30,-0.18,0.64,0.19),(0.30,-0.18,0.64,0.19),(-0.34,0.10,0.60,0.21),(0.34,0.10,0.60,0.21),
             (-0.28,0.36,0.56,0.19),(0.28,0.36,0.56,0.19),(0,-0.22,0.80,0.21),(0,0.12,0.82,0.23),
             (0,0.40,0.72,0.19),(-0.20,-0.38,0.50,0.16),(0.20,-0.38,0.50,0.16)]
    for x, y, z, r in puffs:
        sph("Laine", W, (x, y, z), r, (1, 1, 0.95), seg=10, rings=7)
    sph("Laine", W, (0, -0.52, 0.74), 0.13, (1.3, 1.0, 0.7), seg=10, rings=7)
    sph("Tete", D, (0, -0.60, 0.56), 0.17, (0.95, 1.05, 1.0), seg=12, rings=8)
    sph("Nez", D, (0, -0.76, 0.50), 0.07, (1.0, 0.9, 0.8), seg=8, rings=6)
    for k in (-1, 1):
        sph("Yeux", "1A1A1E", (k * 0.075, -0.745, 0.60), 0.034, (0.8, 0.6, 1), seg=8, rings=6)
        sph("Oreilles", D, (k * 0.20, -0.58, 0.52), 0.08, (0.45, 1.1, 0.8), seg=8, rings=6)
    for sx in (-1, 1):
        for y in (-0.34, 0.36):
            cone("Pattes", D, (sx * 0.18, y, 0.13), 0.065, 0.055, 0.26, v=9)
    sph("Queue", W, (0, 0.60, 0.56), 0.08, (1, 1, 1), seg=10, rings=7)


reset()
build()
normalize()
n, t = export(os.path.join(OUT, "pet_mouton.fbx"))
print("PARTS", n, "TRIS", t)
