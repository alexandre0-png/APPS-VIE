# Forêt : épicéas détaillés (branches par verticilles, neige par branche), sapins, pins sylvestres, bouleaux d'hiver, arbustes, jeunes plants,
# bois mort, bosquets. Chaque arbre existe en LOD0 / LOD1 / LOD2. Usage : python3 make_forest.py [nom...]
import sys, random
from lib_ski import *
from lib_ski import _mw, reg
import bmesh as BM

class Acc:
    """accumule la géométrie par pièce (nom, couleur, clé) puis l'enregistre en objets"""
    def __init__(self): self.p = {}
    def bm(self, name, hexc, key=None):
        k = (name, hexc, key or "")
        if k not in self.p: self.p[k] = BM.new()
        return self.p[k]
    @staticmethod
    def _merge(b, t, m):
        BM.ops.transform(t, matrix=m, verts=t.verts[:]); vm = {v: b.verts.new(v.co) for v in t.verts}
        for f in t.faces: b.faces.new([vm[v] for v in f.verts])
        t.free()
    def blob(self, name, hexc, key, loc, sc, yaw=0.0, pitch=0.0, seg=6, rings=4):
        b = self.bm(name, hexc, key); t = BM.new(); BM.ops.create_uvsphere(t, u_segments=seg, v_segments=rings, radius=1.0)
        self._merge(b, t, Matrix.Translation(loc) @ Euler((0, pitch, yaw)).to_matrix().to_4x4() @ Matrix.Diagonal((sc[0], sc[1], sc[2], 1)))
    def cone(self, name, hexc, key, loc, r1, r2, h, seg=8):
        b = self.bm(name, hexc, key); t = BM.new(); BM.ops.create_cone(t, cap_ends=True, cap_tris=False, segments=seg, radius1=r1, radius2=r2, depth=h)
        self._merge(b, t, Matrix.Translation((loc[0], loc[1], loc[2] + h / 2)))
    def rod(self, name, hexc, key, p0, p1, r0, r1, seg=6):
        b = self.bm(name, hexc, key); a = Vector(p0); d = Vector(p1) - a; L_ = d.length; t = BM.new()
        BM.ops.create_cone(t, cap_ends=True, cap_tris=False, segments=seg, radius1=r0, radius2=r1, depth=max(L_, 1e-4))
        self._merge(b, t, Matrix.Translation(a + d / 2) @ Vector((0, 0, 1)).rotation_difference(d.normalized()).to_matrix().to_4x4())
    def flush(self):
        for (n, h, k), b in self.p.items(): reg(b, n, h, k, 65, Matrix.Identity(4))
        self.p = {}

G1 = "2C5A44"; G2 = "3A6B4E"; G3 = "24493A"; SNOW = "F4F8FF"; BARK = "5A4636"

def spruce(acc, ox, oy, H, R, whorls, bpw, droop, snow, seed, seg=6, rings=4, broken=False, greens=(G1, G2), lod=0):
    r = random.Random(seed); K = "aiguilles"
    acc.rod("Tronc", BARK, "ecorce", (ox, oy, 0), (ox, oy, H * 0.9), H * 0.04, H * 0.012, 7 if not lod else 5)
    acc.cone("Coeur", G3, "aiguilles", (ox, oy, H * 0.06), R * (0.42, 0.7, 0.9)[lod], R * 0.04, H * 0.92, 10 if not lod else 6)
    for i in range(whorls):
        t = i / max(1, whorls - 1); z = H * (0.1 + 0.84 * t); rr = R * (1 - t) ** 0.8 * (0.9 + 0.2 * r.random()) + 0.3; m = max(4, int(round(bpw * (1.05 - 0.6 * t)))); rot = r.random() * 6.28
        for k in range(m):
            a = rot + k * 2 * math.pi / m + (r.random() - 0.5) * 0.5; L_ = rr * (0.85 + 0.3 * r.random()); dz = -L_ * droop * (0.35 + 0.4 * r.random())
            cx = ox + math.cos(a) * L_ * 0.55; cy = oy + math.sin(a) * L_ * 0.55; cz = z + dz * 0.6
            fm = (1.0, 1.5, 2.1)[lod]; sc = (L_ * 0.62, (L_ * 0.17 + 0.4) * fm, (L_ * 0.075 + 0.3) * fm); hx = greens[(i + k) % 2]
            acc.blob("Feuillage" + ("2" if (i + k) % 2 else ""), hx, K, (cx, cy, cz), sc, yaw=a, pitch=-droop * 0.6, seg=seg, rings=rings)
            if r.random() < snow: acc.blob("Neige", SNOW, "neige", (cx, cy, cz + sc[2] * 0.62), (sc[0] * 0.92, sc[1] * 0.8, sc[2] * 0.5), yaw=a, pitch=-droop * 0.5, seg=seg, rings=max(3, rings - 1))
    if broken: acc.rod("Sommet", BARK, "ecorce", (ox, oy, H * 0.9), (ox + 0.8, oy, H * 0.98), H * 0.012, H * 0.006, 5)
    else: acc.cone("Pointe", G2, "aiguilles", (ox, oy, H * 0.88), H * 0.03, H * 0.002, H * 0.14, 6)

def pine(acc, ox, oy, H, seed, lod=0):
    r = random.Random(seed); acc.rod("Tronc", "8A5A3C", "ecorce", (ox, oy, 0), (ox + 0.4, oy, H * 0.96), H * 0.035, H * 0.012, 7)
    for k in range(5 if lod == 0 else 3):
        z = H * (0.5 + 0.1 * k); a = r.random() * 6.28; d = 1.6 + 1.2 * r.random(); e = (ox + math.cos(a) * d * 2, oy + math.sin(a) * d * 2, z + 1.4)
        acc.rod("Branche", "6B4A32", "ecorce", (ox, oy, z), e, H * 0.012, H * 0.006, 5)
        for j in range(3 if lod == 0 else 1):
            c = (e[0] + r.uniform(-1.5, 1.5), e[1] + r.uniform(-1.5, 1.5), e[2] + r.uniform(0, 1.2)); acc.blob("Cime", "2F5A4A", "aiguilles", c, (3.2 + r.random(), 3.2 + r.random(), 1.5 + r.random() * 0.6), yaw=r.random() * 3, seg=7, rings=4)
            acc.blob("Neige", SNOW, "neige", (c[0], c[1], c[2] + 1.1), (2.6, 2.6, 0.7), yaw=r.random() * 3, seg=6, rings=3)

def birch(acc, ox, oy, H, seed, lod=0):
    r = random.Random(seed); acc.rod("Tronc", "E9E6DD", "ecorce", (ox, oy, 0), (ox, oy, H * 0.8), H * 0.03, H * 0.012, 7)
    for k in range(6): z = H * (0.06 + 0.12 * k); acc.rod("Marque", "26262B", "ecorce", (ox + 0.001, oy - H * 0.02, z), (ox + 0.001, oy + H * 0.02, z + 0.3), H * 0.032, H * 0.031, 6)
    nb = 9 if lod == 0 else 4
    for k in range(nb):
        t = 0.35 + 0.6 * k / nb; z = H * t; a = k * 2.4 + r.random(); L_ = H * (0.34 - 0.2 * t) + 1.5
        e = (ox + math.cos(a) * L_, oy + math.sin(a) * L_, z + L_ * 0.8); acc.rod("Branche", "D9D4C8", "ecorce", (ox, oy, z), e, H * 0.012, H * 0.004, 5)
        if lod == 0:
            for j in range(3):
                f = 0.45 + 0.25 * j; p = (ox + (e[0] - ox) * f, oy + (e[1] - oy) * f, z + (e[2] - z) * f); b = a + (j - 1) * 0.9; q = (p[0] + math.cos(b) * L_ * 0.4, p[1] + math.sin(b) * L_ * 0.4, p[2] + L_ * 0.35)
                acc.rod("Rameau", "6B5A4A", "ecorce", p, q, H * 0.005, H * 0.002, 4)
        acc.blob("Neige", SNOW, "neige", (e[0], e[1], e[2] + 0.3), (1.1, 1.1, 0.35), seg=5, rings=3)

def shrub(acc, ox, oy, S, seed):
    r = random.Random(seed)
    for k in range(7):
        a = r.random() * 6.28; d = r.random() * S * 0.5; c = (ox + math.cos(a) * d, oy + math.sin(a) * d, S * 0.35 + r.random() * S * 0.25)
        acc.blob("Feuillage", "3F6A4B", "aiguilles", c, (S * 0.42, S * 0.42, S * 0.32), seg=6, rings=4); acc.blob("Neige", SNOW, "neige", (c[0], c[1], c[2] + S * 0.22), (S * 0.34, S * 0.34, S * 0.14), seg=6, rings=3)
    for k in range(5): a = k * 1.3; acc.rod("Tige", "A33A32", "ecorce", (ox, oy, 0.1), (ox + math.cos(a) * S * 0.6, oy + math.sin(a) * S * 0.6, S * 0.95), 0.12, 0.05, 4)

def log(acc, L_=18, seed=3):
    r = random.Random(seed); acc.rod("Tronc", BARK, "ecorce", (-L_ / 2, 0, 1.1), (L_ / 2, 0.8, 1.4), 1.3, 1.0, 8)
    for k in range(4): x = -L_ / 2 + 3 + k * 4; acc.rod("Moignon", BARK, "ecorce", (x, 0, 1.5), (x + 0.8, r.uniform(-2, 2), 3.4), 0.3, 0.12, 5)
    acc.blob("Neige", SNOW, "neige", (0, 0.4, 2.2), (L_ * 0.46, 1.1, 0.5), seg=8, rings=4)

def fin(name, acc): acc.flush(); export(name, None)
def mk(name, fn):
    def f(): reset(); a = Acc(); fn(a); fin(name, a)
    return f
LOD = {0: dict(seg=6, rings=4, k=1.0), 1: dict(seg=5, rings=3, k=0.55), 2: dict(seg=4, rings=3, k=0.3)}
def sp(name, H, R, wh, bpw, droop, snow, seed, lod=0, broken=False, greens=(G1, G2)):
    L_ = LOD[lod]; return mk(name, lambda a: spruce(a, 0, 0, H, R, max(4, int(wh * L_["k"] ** 0.7)), max(4, int(bpw * L_["k"] ** 0.6)), droop, snow, seed, L_["seg"], L_["rings"], broken, greens, lod))
def bosquet(name, n, seed, area, lod=1):
    def f(a):
        r = random.Random(seed); L_ = LOD[lod]; pts = []
        while len(pts) < n:
            x, y = r.uniform(-area, area), r.uniform(-area, area)
            if all(math.hypot(x - p[0], y - p[1]) > 6.5 for p in pts): pts.append((x, y))
        for i, (x, y) in enumerate(pts):
            H = r.uniform(22, 36); typ = r.random()
            if typ < 0.8: spruce(a, x, y, H, H * 0.28, int(8 * L_["k"] ** 0.7) + 2, 5, 0.5 + r.random() * 0.3, 0.7, seed + i, L_["seg"], L_["rings"], r.random() < 0.1, (G1, G2) if i % 2 else (G3, G1), lod)
            else: pine(a, x, y, H * 0.85, seed + i, 1)
    return mk(name, f)
ALL = {}
for lod, suf in ((0, ""), (1, "_LOD1"), (2, "_LOD2")):
    ALL["Tree_Spruce_D" + suf] = sp("Tree_Spruce_D" + suf, 34, 6.4, 19, 9, 0.62, 0.75, 31, lod)
    ALL["Tree_Spruce_E" + suf] = sp("Tree_Spruce_E" + suf, 22, 5.2, 14, 8, 0.5, 0.6, 37, lod, True, (G3, G1))
    ALL["Tree_Fir_A" + suf] = sp("Tree_Fir_A" + suf, 30, 4.8, 18, 8, 0.4, 0.5, 41, lod, False, ("2A5E52", "35705F"))
    ALL["Tree_Spruce_F" + suf] = sp("Tree_Spruce_F" + suf, 38, 6.8, 21, 10, 0.66, 0.85, 43, lod)
    ALL["Sapling_Spruce" + suf] = sp("Sapling_Spruce" + suf, 10, 2.6, 7, 5, 0.45, 0.8, 47, lod)
    ALL["Tree_Pine_A" + suf] = mk("Tree_Pine_A" + suf, lambda a, lod=lod: pine(a, 0, 0, 28, 5, lod))
    ALL["Tree_Birch_A" + suf] = mk("Tree_Birch_A" + suf, lambda a, lod=lod: birch(a, 0, 0, 22, 7, lod))
    ALL["Tree_Birch_B" + suf] = mk("Tree_Birch_B" + suf, lambda a, lod=lod: birch(a, 0, 0, 17, 9, lod))
ALL["Shrub_Snow_A"] = mk("Shrub_Snow_A", lambda a: shrub(a, 0, 0, 5, 3)); ALL["Shrub_Snow_B"] = mk("Shrub_Snow_B", lambda a: shrub(a, 0, 0, 3.4, 5))
ALL["Log_Fallen"] = mk("Log_Fallen", lambda a: log(a, 18, 3))
ALL["Bosquet_A"] = bosquet("Bosquet_A", 7, 101, 13); ALL["Bosquet_B"] = bosquet("Bosquet_B", 9, 103, 17); ALL["Bosquet_C"] = bosquet("Bosquet_C", 5, 107, 10)
if __name__ == "__main__":
    for k in (sys.argv[1:] or ALL): ALL[k]()
