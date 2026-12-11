# (d) petits decors (fleurs, touffe, pierres, lanterne, panneau a etoiles)  (e) sign_base avec Planche plane
from lib8 import *
import random
def flower(petal_hex, seed):
    random.seed(seed); stems, pets, cores = [], [], []
    for (x, y, h, tilt) in ((0, 0, 0.95, 0.0), (0.38, 0.22, 0.75, 0.25), (-0.3, 0.3, 0.6, -0.3)):
        stems.append(C("Tige", "3E8E44", (x, y, h / 2), 0.05, h, v=6))
        for k in range(5):
            a = k * 2 * math.pi / 5
            pets.append(S("Petales", petal_hex, (x + math.cos(a) * 0.17, y + math.sin(a) * 0.17, h + 0.04), 0.14, (1.2, 1.2, 0.55), seg=6, rings=4))
        cores.append(S("Coeur", "FFB347", (x, y, h + 0.1), 0.12, (1, 1, 0.8), seg=8, rings=6))
    join(stems, "Tige", "3E8E44"); join(pets, "Petales", petal_hex); join(cores, "Coeur", "FFB347")
def tuft():
    a, b = [], []
    random.seed(7)
    for i in range(9):
        ang = i * 2 * math.pi / 9 + random.uniform(-.2, .2); lean = random.uniform(0.15, 0.45); h = random.uniform(1.1, 1.5) if i % 3 else 1.6
        r = 0.28; o = CN("Brin", "5CA052", (math.cos(ang) * r, math.sin(ang) * r, h / 2), 0.1, 0.0, h, None, v=4, rot=(lean * math.sin(ang), -lean * math.cos(ang), 0))
        (a if i % 2 == 0 else b).append(o)
    join(a, "Brins", "5CA052", "herbe"); join(b, "Brins", "4B8E45", "herbe")
def stone(flat):
    sz = (1.0, 0.85, 0.24) if flat else (0.95, 0.95, 0.3)
    lump("Pierre", "8E93A0", "rocher", (0, 0, 0.3), 1.0, sz, 21 if flat else 22, 0.22, sub=2)
    if not flat: lump("Pierre", "6E7280", "rocher", (1.1, 0.5, 0.12), 0.36, (1.0, 1.0, 0.45), 5, 0.2, sub=1)
    S("Mousse", "5CA052", (-0.1, 0.05, 0.47 if flat else 0.52), 0.62 if flat else 0.55, (1.15, 0.95, 0.28), "herbe", 10, 6)
def lantern():
    objs = [C("Pierre", "8E93A0", (0, 0, 0.1), 0.45, 0.2, "pierre", v=8), C("Pierre", "8E93A0", (0, 0, 0.32), 0.18, 0.25, "pierre", v=8)]
    objs.append(C("Pierre", "8E93A0", (0, 0, 0.5), 0.34, 0.1, "pierre", v=8))
    join(objs, "Pierre", "8E93A0", "pierre")
    B("Flamme", "FFE9A8", (0, 0, 0.68), (0.3, 0.3, 0.26))
    o = [B("Pierre", "6E7280", (0, 0, 0.86), (0.5, 0.5, 0.1), "pierre"), CN("Pierre", "6E7280", (0, 0, 0.95), 0.42, 0.06, 0.2, "pierre", v=8)]
    join(o, "Pierre", "6E7280", "pierre")
    # montants du fut (4 colonnettes)
    cs = [B("Pierre", "A8A8B0", (sx * 0.17, sy * 0.17, 0.68), (0.08, 0.08, 0.28), "pierre") for sx in (-1, 1) for sy in (-1, 1)]
    join(cs, "Pierre", "A8A8B0", "pierre")
def sign_stars():
    ps = []
    for x in (-1.25, 1.25):
        ps.append(C("Poteau", "6E4C2E", (x, 0.15, 2.3), 0.2, 4.6, "ecorce", v=8)); ps.append(S("Poteau", "6E4C2E", (x, 0.15, 4.62), 0.26, (1, 1, 0.6), "ecorce", 8, 6))
    join(ps, "Poteau", "6E4C2E", "ecorce")
    B("Cadre", "6E4C2E", (0, 0.1, 3.8), (3.3, 0.25, 1.35), "bois")
    B("Planche", "96622C", (0, -0.08, 3.8), (3.0, 0.2, 1.1), "bois")
    for i in range(5):
        starpoly("Etoile%d" % (i + 1), "FFCD46", -1.2 + i * 0.6, -0.2, 3.8, 0.26, 0.06)
def sign_base():
    # Planche plane (face lisible vers -Y), pas de details devant ; cadre et poteaux derriere / autour
    for x in (-1.7, 1.7):
        C("Poteau", "6E4C2E", (x, 0.25, 2.1), 0.24, 4.2, "ecorce", v=8); S("Chapeau", "6E4C2E", (x, 0.25, 4.25), 0.3, (1, 1, 0.6), "ecorce", 8, 6)
    B("Cadre", "5A3C28", (0, 0.12, 3.0), (4.1, 0.2, 2.3), "bois")
    B("Planche", "96622C", (0, -0.1, 3.0), (3.7, 0.2, 1.9), "bois")
    for z in (2.1, 3.9): B("Liteau", "6E4C2E", (0, -0.1, z), (3.7, 0.24, 0.12), "bois")
    for x in (-1.7, 1.7): B("Support", "6E4C2E", (x, 0.1, 1.0), (0.18, 0.5, 0.18), "bois", rot=(0.6, 0, 0))
for n, f in [("flower_a", lambda: flower("FF789A", 1)), ("flower_b", lambda: flower("FFD23F", 2)), ("flower_c", lambda: flower("FFFFFF", 3)),
             ("tuft", tuft), ("stone_flat", lambda: stone(True)), ("stone_round", lambda: stone(False)), ("lantern_ground", lantern),
             ("sign_stars", sign_stars), ("sign_base", sign_base)]:
    item(n, f)
