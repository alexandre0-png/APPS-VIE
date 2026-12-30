# Fontaine gelée et souche : la neige épouse les formes rondes (la plaque carrée d'avant dépassait dans le vide). Mêmes dimensions hors tout.
# Usage : python3 make_decor_v6.py [Fontaine Souche] -> assets/fbx_v6/
import math, os, random, sys
import lib_ski as L
L.FBXDIR = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "fbx_v6")); os.makedirs(L.FBXDIR, exist_ok=True)
from lib_ski import reset, lathe, cyl, rod, export
from mathutils import noise, Vector
import bpy

def bossele(ob, amp, freq, seed, keep=lambda v: False):
    """Neige irrégulière : décale les sommets d'un bruit doux, sauf ceux que `keep` retient (contact avec la pierre)."""
    for v in ob.data.vertices:
        if keep(v.co): continue
        n = noise.noise(Vector((v.co.x * freq + seed, v.co.y * freq, v.co.z * freq)))
        r = math.hypot(v.co.x, v.co.y)
        v.co.z += amp * n
        if r > 1e-3:
            k = 1 + 0.35 * amp * n / r; v.co.x *= k; v.co.y *= k

def fontaine():
    reset()
    lathe("Bassin", "9A968F", "pierre", [(0, 0.0), (6.5, 0.0), (6.8, 1.0), (6.2, 3.0), (5.3, 3.0), (5.4, 1.6), (0, 1.5)], seg=40)
    lathe("Colonne", "9A968F", "pierre", [(0, 1.5), (1.5, 1.6), (0.9, 3.4), (0.95, 4.4), (2.9, 5.5), (3.0, 5.75), (0.0, 5.7)], seg=28)
    cyl("Glace", "BFE0F2", None, (0, 0, 2.35), 5.35, 0.3, seg=40)
    # bourrelet de neige sur la margelle, neige tassée contre la colonne, dôme dans la vasque
    s = lathe("Neige", "FAFAFA", "neige", [(5.35, 2.98), (5.3, 3.25), (5.55, 3.62), (5.95, 3.68), (6.28, 3.4), (6.3, 3.02), (6.1, 2.98), (5.35, 2.98)], seg=56); bossele(s, 0.16, 0.55, 3, lambda c: c.z < 3.0)
    s = lathe("Neige", "FAFAFA", "neige", [(0, 2.45), (4.3, 2.48), (3.4, 2.62), (2.2, 2.95), (1.3, 3.2), (0, 3.2)], seg=40); bossele(s, 0.14, 0.5, 9, lambda c: c.z < 2.5)
    s = lathe("Neige", "FAFAFA", "neige", [(3.02, 5.62), (3.0, 5.85), (2.6, 6.2), (1.5, 6.5), (0, 6.6)], seg=36); bossele(s, 0.10, 0.6, 5, lambda c: c.z > 6.55 or c.z < 5.7)
    # eau figée : stalactites sous la vasque, de longueurs inégales
    r = random.Random(12)
    for i in range(20):
        a = i * 2 * math.pi / 20 + r.uniform(-0.1, 0.1); h = r.choice((0.7, 1.0, 1.4, 1.9, 2.4)); q = 2.86
        rod("Stalactite" if False else "Glace", "BFE0F2", None, (q * math.cos(a), q * math.sin(a), 5.62), (q * 1.0 * math.cos(a), q * math.sin(a), 5.62 - h), 0.15 + 0.03 * h, 0.02, seg=6)
    export("Fontaine", None)

def souche():
    reset()
    cyl("Souche", "7A5A3E", "ecorce", (0, 0, 1.2), 1.7, 2.4, seg=14, r2=1.35); cyl("Coupe", "C9A878", "bois", (0, 0, 2.42), 1.3, 0.05, seg=16)
    s = lathe("Neige", "FAFAFA", "neige", [(1.42, 2.30), (1.52, 2.42), (1.4, 2.62), (0.85, 2.78), (0, 2.8)], seg=24); bossele(s, 0.09, 1.1, 4, lambda c: c.z > 2.79)
    export("Souche", None)

ALL = {"Fontaine": fontaine, "Souche": souche}
for k in (sys.argv[1:] or ALL): ALL[k]()
