# Chipe-Oeufs DA : bosquets / mini-forets composes (arbres, sous-bois, rochers, souches) au lieu d'arbres isoles.
import sys, os
exec(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "groves_lib.py")).read())
GR = ("C4F07A", "7ED04E", "4AA640"); BI = ("D4F48A", "9EDC64", "6CBE4E"); SA = ("FFC8DC", "FF9CC0", "E0709C"); OK2 = ("B8EC70", "6EC04A", "40963C")
def oak(x, y, H, seed): broadleaf("t", H, H * .56, H * .15, "6E4C2E", GR, H * .36, 3, 0, seed, lite=True, at=(x, y), keep=True)
def oak2(x, y, H, seed): broadleaf("t", H, H * .5, H * .17, "5A3C28", OK2, H * .38, 3, 0, seed, lite=True, at=(x, y), keep=True)
def birch(x, y, H, seed): broadleaf("t", H, H * .6, H * .09, "E8E4D8", BI, H * .26, 3, 0, seed, lite=True, at=(x, y), keep=True)
def sakura(x, y, H, seed): broadleaf("t", H, H * .52, H * .14, "4A3228", SA, H * .37, 3, 0, seed, lite=True, at=(x, y), keep=True)
def pine(x, y, H, seed):
    sc = H / 11.0; random.seed(seed); b = set(bpy.context.scene.objects)
    C("Tronc", "5A3C28", (0, 0, 2.0), 0.7, 4.0, "ecorce", v=10)
    for k, (z, r, h) in enumerate([(2.6, 3.7, 2.8), (4.8, 3.0, 2.6), (6.8, 2.2, 2.4), (8.6, 1.4, 2.2)]):
        CN("Feuillage" if k % 2 == 0 else "Feuillage2", ("2F6A3A", "3E7A44", "4E9552")[k % 3], (0, 0, z + h / 2), r, 0.25, h, "feuille", v=12)
    S("Feuillage", "6EC060", (0, 0, 11.0), .55, (1, 1, 1.5), "feuille", 8, 6)
    for o in [o for o in bpy.context.scene.objects if o not in b and o.type == "MESH"]:
        o.location = o.location * sc + Vector((x, y, 0)); o.scale = (o.scale.x * sc,) * 3
def rock(x, y, r, seed): lump("Rocher", "8A8A92", "rocher", (x, y, r * .45), r, (1.2, 1.0, .7), seed, .6, sub=2, flat=True)
def bush(x, y, r, seed, c="5CB256"):
    lump("Buisson", c, "feuille", (x, y, r * .6), r, (1.2, 1.0, .75), seed, .5)
def fern(x, y, s=1.0):
    for k in range(5):
        a = k * 1.25; CN("Fronde", "4E9E48" if k % 2 else "3E8E44", (x + math.cos(a) * .6 * s, y + math.sin(a) * .6 * s, .55 * s), .22 * s, .02, 1.3 * s, "feuille", v=5, rot=(math.sin(a) * .9, -math.cos(a) * .9, 0))
def tuft(x, y, s=1.0):
    for k in range(3): CN("Herbe", ("5CB256", "7CC468", "4E9E48")[k], (x + (k - 1) * .25 * s, y + (k % 2) * .2 * s, .6 * s), .2 * s, .02, 1.2 * s, "feuille", v=5)
def mush(x, y):
    C("Pied", "F2EAD8", (x, y, .3), .13, .6, v=6); S("Chapeau", "C8323C", (x, y, .65), .42, (1, 1, .6), "tissu", 8, 6)
def stump(x, y): C("Souche", "6E4C2E", (x, y, .6), .9, 1.2, "ecorce", v=10); C("Coupe", "C4A070", (x, y, 1.22), .8, .05, "bois", v=10)
def logp(x, y, rz=0.3): C("Tronc", "6E4C2E", (x, y, .6), .6, 4.4, "ecorce", v=8, rot=(0, math.pi / 2, rz))
def flower(x, y, c="FFCD46"): C("Tige", "3E8E44", (x, y, .45), .05, .9, v=5); S("Fleur", c, (x, y, 1.0), .26, (1, 1, .6), seg=6, rings=4)
def ground(R, name="Sol"):
    C(name, "7ED04E", (0, 0, 0.1), R, 0.2, "herbe", v=28); C("Terre", "A98A64", (R * .2, -R * .1, 0.22), R * .35, 0.06, "terre", v=18)
def piece(name, fn):
    new(); fn(); 
    from mathutils import Vector as V
    objs = [o for o in bpy.context.scene.objects if o.type == "MESH"]; lo = min((o.matrix_world @ V(c)).z for o in objs for c in o.bound_box)
    finish(os.path.join(OUT, name + ".fbx"))
def grove_mixed():
    ground(13); oak(-4, 3, 10, 1); oak2(5, 4, 9, 2); birch(-1, -5, 9, 3); oak(7, -4, 8, 4); birch(-8, -3, 8, 5); oak2(0, 8, 9, 6)
    for i, (x, y) in enumerate([(-6, 7), (3, -8), (9, 0), (-10, 1)]): bush(x, y, 1.1, 20 + i)
    for (x, y) in [(-3, 0), (2, -2), (4, 8), (-7, -7)]: fern(x, y)
    rock(8, 8, 1.1, 31); rock(-9, -8, 0.8, 32); stump(2, 1.5); mush(1.2, 1.1); mush(3.1, 2.0); tuft(-2, 6); tuft(6, -7)
def grove_pine():
    ground(13); pine(-5, 3, 11, 1); pine(4, 5, 12, 2); pine(0, -4, 10, 3); pine(8, -3, 8, 4); pine(-9, -4, 9, 5); pine(-2, 9, 7, 6)
    rock(5, 0, 1.3, 40); rock(-5, -8, 1.0, 41); rock(9, 8, .8, 42); fern(-2, 1); fern(2, 1.5); fern(-7, 8); tuft(7, 5); tuft(-8, 1); mush(0, 2); stump(-4, -2)
def grove_sakura():
    ground(12); sakura(-3, 2, 9, 1); sakura(4, 4, 8, 2); sakura(0, -5, 9, 3); sakura(-7, -4, 7, 4)
    for (x, y, c) in [(-5, -1, "FFC8DC"), (1, 1, "FFFFFF"), (6, -2, "FF9CC0"), (-1, 6, "FFC8DC"), (3, -7, "FFFFFF"), (8, 2, "FF9CC0")]: flower(x, y, c)
    B("Banc", "96622C", (0, 0, .6), (3.4, .9, .35), "bois"); B("Banc", "3A3A42", (-1.4, 0, .3), (.3, .8, .6), "metal"); B("Banc", "3A3A42", (1.4, 0, .3), (.3, .8, .6), "metal")
    bush(7, 7, 1.0, 50, "FF9CC0"); bush(-8, 5, .9, 51, "FFC8DC"); rock(8, -6, .9, 52); tuft(-3, -3); tuft(5, 0)
def clearing():
    ground(10); oak(-5, 3, 10, 7); birch(5, 4, 9, 8); oak2(0, -7, 8, 9)
    logp(-1, 0); stump(3, -1); ring = [(1.6, 3, 5)]; 
    for k in range(6): mush(-2.5 + math.cos(k) * 1.3, 3 + math.sin(k) * 1.3)
    for k, (x, y, c) in enumerate([(2, 2, "FFCD46"), (-3, -2, "FF9CC0"), (4, 5, "FFFFFF"), (-1, 5, "FFCD46"), (1, -3, "FF9CC0")]): flower(x, y, c)
    rock(6, -4, .9, 60); bush(-7, -3, 1.0, 61); fern(-5, -6); tuft(0, 2)
def forest_border():
    for k, x in enumerate([-18, -12, -6, 0, 6, 12, 18]):
        (oak if k % 3 == 0 else (oak2 if k % 3 == 1 else birch))(x, (k % 2) * 3 - 1, 9 + (k % 3), 70 + k)
    for k, x in enumerate([-15, -9, -3, 3, 9, 15]): bush(x, -3 + (k % 2) * 1.5, 1.0, 80 + k)
    for x in (-14, -2, 11): fern(x, -4); 
    rock(-7, -4, 1.0, 90); rock(14, -3, .8, 91); tuft(-4, -4); tuft(8, -4); mush(5, -3.5); stump(-10, -3.5)
for n, f in [("grove_mixed", grove_mixed), ("grove_pine", grove_pine), ("grove_sakura", grove_sakura), ("clearing", clearing), ("forest_border", forest_border)]:
    piece(n, f)
