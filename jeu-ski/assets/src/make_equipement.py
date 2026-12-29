#!/usr/bin/env python3
"""Équipement du joueur (skis, planche, bâton, casque, masque, sac, tour de cou, fixation, botte R6) modélisé sous Blender -> assets/fbx_equip/.

Usage : <python avec bpy> assets/src/make_equipement.py [nom ...]
1 unité = 1 stud, Z en haut, devant = -Y ; import Roblox : (x, y, z) -> (-x, z, y). Origine Blender = point d'attache documenté pour chaque
objet ; le pivot du modèle importé est cette origine (relevé réel), sa place par rapport au pavé de secours est dans Config/Equipment.
Pièces `Clé__RRGGBB` : la clé choisit le matériau (Shared/DecorMaterials, règles Equip_) ; `Coque` est la SEULE clé teintée par la boutique.
"""
import math, os, sys
import bpy, bmesh
from mathutils import Vector as V, Matrix

ICI = os.path.dirname(os.path.abspath(__file__))
SORTIE = os.path.join(ICI, "..", "fbx_equip")
COQUE, NOIR, ACIER, BLANC = "Coque__C8282D", "Noir__17181B", "Carre__B9BEC4", "Motif__E9EBED"
GOMME, TOILE, ECRAN = "Gomme__222326", "Sangle__1D1E22", "Ecran__2B3440"


class Objet:
    def __init__(self):
        self.p = {}

    def bm(self, cle):
        if cle not in self.p:
            self.p[cle] = bmesh.new()
        return self.p[cle]

    def face(self, cle, pts):
        b = self.bm(cle)
        try:
            b.faces.new([b.verts.new(q) for q in pts])
        except ValueError:
            pass

    def bande(self, cle, a, b, ferme=False):
        """quads entre deux suites de points de même longueur"""
        n = len(a)
        for i in range(n if ferme else n - 1):
            j = (i + 1) % n
            self.face(cle, (a[i], a[j], b[j], b[i]))

    def loft(self, cle, anneaux, bouts=(True, True)):
        for a, b in zip(anneaux, anneaux[1:]):
            self.bande(cle, a, b, True)
        if bouts[0]: self.face(cle, anneaux[0][::-1])
        if bouts[1]: self.face(cle, anneaux[-1])

    def boite(self, cle, c, t, ch=0.02, rot=None, fuite=(1, 1)):
        """boîte chanfreinée, centre c, taille t ; fuite = échelle (x, y) du dessus"""
        b = bmesh.new(); bmesh.ops.create_cube(b, size=1.0)
        for v in b.verts:
            k = fuite if v.co.z > 0 else (1, 1)
            v.co = V((v.co.x * t[0] * k[0], v.co.y * t[1] * k[1], v.co.z * t[2]))
        if ch > 0: bmesh.ops.bevel(b, geom=b.edges[:], offset=ch, segments=1, affect="EDGES")
        m = Matrix.Translation(c) @ (rot.to_4x4() if rot else Matrix.Identity(4))
        self.ajoute(cle, b, m)

    def ajoute(self, cle, b, m=None):
        if m: bmesh.ops.transform(b, matrix=m, verts=b.verts)
        d = self.bm(cle)
        for f in b.faces: self.face(cle, [v.co.copy() for v in f.verts])
        b.free(); return d

    def tube(self, cle, pts, r, seg=6, bouts=True, plat=1.0, haut=None):
        """tube le long d'une ligne ; r = rayon ou liste ; plat = rapport d'aplatissement le long de `haut`"""
        pts = [V(p) for p in pts]; rs = r if isinstance(r, (list, tuple)) else [r] * len(pts); anneaux = []; n = None
        for i, p in enumerate(pts):
            d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            if haut is not None: n = V(haut) - d * d.dot(V(haut))
            elif n is None: n = V((0, 0, 1)) if abs(d.z) < 0.9 else V((1, 0, 0)); n = n - d * d.dot(n)
            else: n = n - d * d.dot(n)
            n.normalize(); c = d.cross(n)
            anneaux.append([p + (n * math.sin(a) * plat + c * math.cos(a)) * rs[i] for a in (2 * math.pi * k / seg for k in range(seg))])
        self.loft(cle, anneaux, (bouts, bouts))

    def ruban(self, cle, pts, larg, ep, axe=(0, 0, 1)):
        """sangle plate : largeur le long de `axe`, épaisseur vers l'extérieur"""
        pts = [V(p) for p in pts]; A = V(axe); anneaux = []
        for i, p in enumerate(pts):
            d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized(); o = d.cross(A).normalized()
            w = larg[i] if isinstance(larg, (list, tuple)) else larg
            anneaux.append([p + A * w / 2, p + A * w / 2 + o * ep, p - A * w / 2 + o * ep, p - A * w / 2])
        self.loft(cle, anneaux)

    def tour(self, cle, profil, seg, c=(0, 0, 0)):
        self.loft(cle, [[V((c[0] + r * math.cos(a), c[1] + r * math.sin(a), c[2] + z)) for a in (2 * math.pi * k / seg for k in range(seg))] for r, z in profil])


def lisse(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a))); return t * t * (3 - 2 * t)


# ------------------------------------------------------------------------------------------------------------ glisse (ski, planche)
def planche_lame(o, st, demi, base, ep, motif, carre=0.022, retrait=0.03):
    """lame le long de -Y (spatule) à +Y (talon). st : abscisses ; demi(s) demi-largeur, base(s) hauteur de semelle, ep(s) épaisseur ;
    motif(s) -> (f1, f2) : le décor sombre occupe la largeur entre f2 et 1, le filet clair entre f1 et f2 (0..1 de gauche à droite)."""
    lignes = []
    for s in st:
        w, z, t = demi(s), base(s), ep(s); r = min(retrait, w * 0.5); c = min(carre, t * 0.4); f1, f2 = motif(s)
        th = w - r
        lignes.append(dict(
            sg=V((-w + 0.6 * r, s, z)), sd=V((w - 0.6 * r, s, z)), eg=V((-w, s, z)), ed=V((w, s, z)), hg=V((-w, s, z + c)), hd=V((w, s, z + c)),
            fg=V((-w + 0.25 * r, s, z + t * 0.72)), fd=V((w - 0.25 * r, s, z + t * 0.72)), tg=V((-th, s, z + t)), td=V((th, s, z + t)),
            m1=V((-th + 2 * th * f1, s, z + t)), m2=V((-th + 2 * th * f2, s, z + t))))
    for a, b in zip(lignes, lignes[1:]):
        def q(cle, i, j): o.face(cle, (a[i], b[i], b[j], a[j]))
        q(NOIR, "sg", "sd")
        for x, y in (("eg", "sg"), ("hg", "eg"), ("sd", "ed"), ("ed", "hd")): q(ACIER, x, y)
        q(NOIR, "fg", "hg"); q(NOIR, "hd", "fd"); q(COQUE, "tg", "fg"); q(NOIR if a["m2"] != a["td"] else COQUE, "fd", "td")
        q(COQUE, "m1", "tg")
        if (a["m1"] - a["m2"]).length + (b["m1"] - b["m2"]).length > 1e-4: q(BLANC, "m2", "m1")
        if (a["m2"] - a["td"]).length + (b["m2"] - b["td"]).length > 1e-4: q(NOIR, "td", "m2")
    for l in (lignes[0], lignes[-1]):
        o.face(ACIER, (l["eg"], l["ed"], l["hd"], l["hg"])); o.face(NOIR, (l["hg"], l["hd"], l["fd"], l["fg"])); o.face(COQUE, (l["fg"], l["fd"], l["td"], l["tg"]))


def ski():
    """origine : centre de la semelle au sol (dessous du pavé 0,5 x 0,12 x 6,2). Pied centré à y = +0,4, semelle de chaussure à z = 0,12."""
    o = Objet(); L = 3.1
    st = [-3.1, -3.085, -3.05, -2.99, -2.9, -2.78, -2.62, -2.42, -2.2, -1.9, -1.4, -0.9, -0.45, 0.0, 0.6, 1.2, 1.7, 2.2, 2.6, 2.85, 2.98, 3.06, 3.1]
    def demi(s):
        if s < -2.42: k = (-2.42 - s) / (L - 2.42); return max(0.05, 0.25 * (1 - k ** 2.6) ** 0.55)
        if s > 2.85: k = (s - 2.85) / (L - 2.85); return 0.232 * (1 - 0.55 * k ** 3)
        m = 0.3; return 0.172 + ((0.25 - 0.172) * ((m - s) / (m + 2.42)) ** 2 if s < m else (0.232 - 0.172) * ((s - m) / (2.85 - m)) ** 2)
    def base(s):
        z = 0.02 * (1 - (min(abs(s - 0.15), 2.3) / 2.3) ** 2)
        if s < -2.15: z += 0.40 * ((-2.15 - s) / 0.95) ** 1.9
        if s > 2.75: z += 0.07 * ((s - 2.75) / 0.35) ** 2
        return z
    ep = lambda s: 0.040 + 0.060 * (1 - (abs(s - 0.3) / 3.4) ** 2)
    def motif(s):
        if s < -0.45: k = lisse(-2.7, -0.45, s); f = 1 - 0.62 * k; return (f - 0.09 * (k > 0), f) if s > -2.7 else (1, 1)
        if s > 1.7: k = lisse(1.7, 2.9, s); f = 0.38 + 0.62 * k; return (max(0, f - 0.09 * (k < 1)), f)
        return (0.29, 0.38)
    planche_lame(o, st, demi, base, ep, motif)
    # plaque et butée avant (orteils à y = -0,10)
    z = 0.115
    o.boite(NOIR, (0, 0.42, z + 0.004), (0.30, 1.75, 0.02), 0.006)
    o.boite(NOIR, (0, -0.33, z + 0.075), (0.27, 0.34, 0.15), 0.035, fuite=(0.8, 0.72))
    o.boite(ACIER, (0, -0.40, z + 0.165), (0.15, 0.17, 0.045), 0.015, fuite=(0.8, 0.8))
    o.tube(ACIER, [(0, -0.50, z + 0.08), (0, -0.56, z + 0.08)], 0.045, 8)
    for s in (-1, 1):  # mâchoires qui prennent l'avant de la chaussure
        o.tube(NOIR, [(s * 0.09, -0.24, z + 0.13), (s * 0.20, -0.17, z + 0.13), (s * 0.27, -0.06, z + 0.13)], [0.05, 0.055, 0.035], 6)
    # talonnière (talon à y = 0,90) : rail, corps, levier de déchaussage
    o.boite(ACIER, (0, 1.12, z + 0.02), (0.22, 0.50, 0.03), 0.008)
    o.boite(NOIR, (0, 1.06, z + 0.13), (0.26, 0.28, 0.20), 0.04, fuite=(0.82, 0.7))
    o.boite(COQUE, (0, 1.09, z + 0.245), (0.17, 0.20, 0.05), 0.018, fuite=(0.8, 0.8))
    lev = Matrix.Rotation(math.radians(-32), 3, "X")
    o.boite(NOIR, (0, 1.26, z + 0.22), (0.15, 0.30, 0.04), 0.014, lev)
    o.boite(NOIR, (0, 0.92, z + 0.17), (0.24, 0.10, 0.06), 0.02)
    for s in (-1, 1):  # freins
        o.tube(ACIER, [(s * 0.14, 0.72, z + 0.02), (s * 0.235, 0.80, z + 0.03), (s * 0.245, 1.32, z + 0.11)], 0.012, 4)
        o.boite(NOIR, (s * 0.245, 1.36, z + 0.115), (0.035, 0.13, 0.05), 0.01)
    return o


def snowboard():
    """origine : centre de la semelle au sol (dessous du pavé 6,4 x 0,18 x 1,9), longueur le long de X ; fixations à x = ±0,85, talons vers +Y."""
    o = Objet(); L = 3.2
    st = [-3.2, -3.18, -3.12, -3.02, -2.88, -2.7, -2.45, -2.15, -1.7, -1.1, -0.4, 0.4, 1.1, 1.7, 2.15, 2.45, 2.7, 2.88, 3.02, 3.12, 3.18, 3.2]
    def demi(s):
        a = abs(s)
        if a > 2.3: k = (a - 2.3) / (L - 2.3); return max(0.16, 0.95 * (1 - k ** 2.5) ** 0.5)
        return 0.77 + 0.18 * (a / 2.3) ** 2
    def base(s):
        a = abs(s); return 0.03 * (1 - min(a / 2.2, 1) ** 2) + (0.42 * ((a - 2.2) / 1.0) ** 1.8 if a > 2.2 else 0)
    ep = lambda s: 0.05 + 0.055 * (1 - (abs(s) / 3.3) ** 2)
    def motif(s):
        f = 0.42 + 0.22 * math.sin(s * 1.15 + 0.6); return (f - 0.05, f)
    planche_lame(o, st, demi, base, ep, motif, 0.024, 0.04)
    tourne = Matrix.Rotation(math.radians(90), 4, "Z")  # la lame est construite le long de Y : la coucher le long de X
    for b in o.p.values(): bmesh.ops.transform(b, matrix=tourne, verts=b.verts)
    for cx in (-0.85, 0.85):
        z = 0.13
        o.boite(NOIR, (cx, 0.03, z + 0.025), (0.74, 1.16, 0.05), 0.02)
        for s in (-1, 1): o.boite(NOIR, (cx + s * 0.535, 0.10, z + 0.10), (0.05, 0.92, 0.20), 0.02, fuite=(0.8, 0.7))
        for s in (-1, 1): o.boite(NOIR, (cx + s * 0.44, 0.10, z + 0.03), (0.20, 0.92, 0.04), 0.012)
        arc = lambda zz, r=0.545, y0=0.12, n=8: [(cx - r * math.cos(math.pi * k / n), y0 + 0.46 * math.sin(math.pi * k / n), zz) for k in range(n + 1)]
        # spoiler (highback) : coque cintrée derrière le mollet
        bas, mil, haut = arc(z + 0.16), arc(z + 0.52), arc(z + 0.92, 0.50)
        ex = lambda l, e: [V(p) + V((p[0] - cx, p[1] - 0.12, 0)).normalized() * e for p in l]
        haut = [(p[0], p[1] + 0.05, p[2] - 0.34 * abs(p[0] - cx) ** 1.5) for p in haut]
        for a, b in ((bas, mil), (mil, haut)): o.bande(NOIR, ex(a, 0.045), ex(b, 0.045)); o.bande(NOIR, b, a)
        o.bande(NOIR, ex(haut, 0.045), haut); o.bande(NOIR, bas, ex(bas, 0.045))
        for l in (0, -1): o.bande(NOIR, [ex(bas, .045)[l], ex(mil, .045)[l], ex(haut, .045)[l]], [bas[l], mil[l], haut[l]])
        o.ruban(ACIER, ex(arc(z + 0.23), 0.043), 0.06, 0.02)  # arceau
        # sangles de cheville et d'orteils, cliquets
        n = 8
        for zz, av, lg in ((z + 0.44, 0.55, 0.15), (z + 0.17, 0.60, 0.11)):
            pts = [(cx + 0.555 * math.cos(math.pi * k / n) * (1 if 0 < k < n else 1.0), 0.05 - av * abs(math.sin(math.pi * k / n)) ** 0.5, zz + 0.04 * math.sin(math.pi * k / n)) for k in range(n + 1)]
            o.ruban(COQUE if lg > 0.12 else NOIR, pts[::-1], lg, 0.035)
            o.boite(ACIER, (cx + 0.585, -0.13, zz + 0.01), (0.05, 0.16, lg * 0.8), 0.012)
    return o


def baton():
    """origine : pointe du bâton. Main à z = 2,10 (pavé d'origine : pointe à 2,1 sous la main)."""
    o = Objet()
    o.tour(ACIER, [(0.008, 0), (0.026, 0.05), (0.03, 0.16)], 8)
    o.tour(COQUE, [(0.030, 0.16), (0.034, 0.9), (0.042, 1.86)], 10)
    o.tour(NOIR, [(0.0445, 1.60), (0.0445, 1.66)], 10)
    o.tour(NOIR, [(0.05, 0.20), (0.055, 0.26), (0.05, 0.32)], 8)
    n = 16  # rondelle ajourée
    c = lambda r, z: [V((r * (1 + 0.05 * math.cos(6 * 2 * math.pi * k / n)) * math.cos(2 * math.pi * k / n), r * (1 + 0.05 * math.cos(6 * 2 * math.pi * k / n)) * math.sin(2 * math.pi * k / n), z)) for k in range(n)]
    a, b, d, e = c(0.16, 0.225), c(0.205, 0.235), c(0.205, 0.255), c(0.16, 0.255)
    for x, y in ((a, b), (b, d), (d, e), (e, a)): o.bande(NOIR, x, y, True)
    for k in range(4): t = math.pi / 2 * k; o.tube(NOIR, [(0.04 * math.cos(t), 0.04 * math.sin(t), 0.26), (0.17 * math.cos(t), 0.17 * math.sin(t), 0.24)], 0.016, 4)
    # poignée ergonomique et pommeau
    prof = [(0.043, 1.80), (0.066, 1.86), (0.058, 1.94), (0.066, 2.02), (0.057, 2.10), (0.066, 2.18), (0.060, 2.27), (0.075, 2.34), (0.088, 2.40), (0.080, 2.46), (0.045, 2.50)]
    o.loft(GOMME, [[V((r * math.cos(t), r * 1.25 * math.sin(t) - (0.02 if z > 2.3 else 0), z)) for t in (2 * math.pi * k / 10 for k in range(10))] for r, z in prof])
    pts = [(0, 0.06, 2.42), (0.015, 0.19, 2.38), (0.03, 0.27, 2.20), (0.02, 0.27, 1.98), (0, 0.20, 1.86), (-0.02, 0.15, 1.98), (-0.02, 0.14, 2.20), (0, 0.06, 2.38)]
    o.ruban(NOIR, pts, 0.07, 0.012, (1, 0, 0))
    return o


# ------------------------------------------------------------------------------------------------------------ tête
RX, RY, ZH = 0.70, 0.735, 0.86


def coque_pt(a, z, e=0.0):
    """point de la coque du casque : a = azimut (0 = devant, -Y), z = hauteur depuis le centre de la tête ; e = surépaisseur"""
    h = max(0.0, min(1.0, z / ZH)); k = (1 - h ** 3.0) ** (1 / 2.3) if z > 0 else 1 - 0.10 * (z / 0.3) ** 2
    s, c = math.sin(a), math.cos(a); r = (abs(s) ** 2.25 + abs(c) ** 2.25) ** (-1 / 2.25)
    arete = 0.012 * math.cos(6 * a) * h * (1 - h) * 4
    return V((-s * (RX * r * k + e + arete), -c * (RY * r * k + e + arete) + 0.02, z))


def casque():
    """origine : centre de la tête (Head)."""
    o = Objet(); N = 36
    def bord(a):  # ligne basse : au-dessus du masque devant, couvre les oreilles et la nuque
        d = abs((a + math.pi) % (2 * math.pi) - math.pi); return 0.27 - 0.47 * lisse(0.95, 1.45, d) + 0.03 * lisse(2.2, 3.1, d)
    ang = [2 * math.pi * k / N for k in range(N)]; fr = [0.0, 0.06, 0.2, 0.36, 0.52, 0.67, 0.8, 0.9, 0.965]
    haut = [[coque_pt(a, bord(a) + (ZH - 0.001 - bord(a)) * math.sin(f * math.pi / 2) ** 1.0) for a in ang] for f in fr]
    # aérations : longues fentes en creux sur deux rangs ; bas de coque (oreilles, nuque) noir mat, comme un casque hybride
    fentes = {(3, k) for k in (2, 6, 29, 33, 12, 15, 20, 23)} | {(6, k) for k in (0, 35)}; pris = fentes | {(i + 1, k) for i, k in fentes if i == 3}
    for i in range(len(fr) - 1):
        for k in range(N):
            j = (k + 1) % N; q = [haut[i][k], haut[i][j], haut[i + 1][j], haut[i + 1][k]]; d = min(ang[k] + math.pi / N, 2 * math.pi - ang[k] - math.pi / N)
            if (i, k) not in pris: o.face(NOIR if i < 2 and d > 1.45 else COQUE, q); continue
            if (i, k) not in fentes: continue
            if i == 3: q = [haut[3][k], haut[3][j], haut[4][j], haut[5][j], haut[5][k], haut[4][k]]
            c = sum(q, V()) / len(q); n = (q[1] - q[0]).cross(q[-1] - q[0]).normalized(); n = n if n.dot(c) > 0 else -n
            m = [c + (p - c) * 0.80 for p in q]; f = [c + (p - c) * 0.66 - n * 0.05 for p in q]
            o.bande(COQUE, q, m, True); o.bande(NOIR, m, f, True); o.face(NOIR, f)
    o.face(COQUE, haut[-1])
    # jonc noir et intérieur
    ex = [coque_pt(a, bord(a) - 0.045, 0.012) for a in ang]; ei = [coque_pt(a, bord(a) - 0.045, -0.075) for a in ang]; hi = [coque_pt(a, bord(a) + 0.10, -0.08) for a in ang]
    he = [coque_pt(a, bord(a) + 0.012, 0.012) for a in ang]
    o.bande(NOIR, haut[0], he, True); o.bande(NOIR, he, ex, True); o.bande(NOIR, ex, ei, True); o.bande(NOIR, ei, hi, True)
    # oreillettes rembourrées
    for s in (-1, 1):
        o.loft(GOMME, [[V((s * x, 0.05 + ry * math.cos(t), -0.27 + rz * math.sin(t))) for t in (2 * math.pi * k / 16 for k in range(16))]
                       for x, ry, rz in ((0.585, 0.29, 0.21), (0.665, 0.29, 0.21), (0.695, 0.24, 0.165), (0.70, 0.15, 0.09))])
    # molette et attache de sangle à la nuque
    o.boite(NOIR, (0, 0.755, -0.11), (0.20, 0.07, 0.10), 0.02)
    # visière courte
    vz = [k / 10 * 1.5 - 0.75 for k in range(11)]
    vi = [coque_pt(a, 0.285, 0.004) for a in vz]; ve = [coque_pt(a, 0.262, 0.012 + 0.06 * math.cos(a * 2.0) ** 1) for a in vz]; vb = [coque_pt(a, 0.235, 0.004) for a in vz]
    o.bande(NOIR, vi, ve); o.bande(NOIR, ve, vb)
    return o


def masque():
    """origine : centre du pavé Masque d'origine, soit tête + (0, 0,05, -0,62)."""
    o = Objet(); cy = 0.62 + 0.02; n = 14; A = 1.12  # cy : axe de la tête dans ce repère ; demi-ouverture de l'écran
    def pt(t, z, e=0.0):
        a = A * t; r = (abs(math.sin(a)) ** 2.25 + abs(math.cos(a)) ** 2.25) ** (-1 / 2.25)
        return V((-math.sin(a) * (0.665 * r + e), -math.cos(a) * (0.70 * r + e) + cy, z))
    T = [-1 + 2 * k / n for k in range(n + 1)]
    h = lambda t: 0.185 * (1 - 0.5 * abs(t) ** 4); b = lambda t: -0.185 * (1 - 0.45 * abs(t) ** 4) + 0.075 * math.exp(-(t / 0.13) ** 2)
    k = 0.76
    ext_h, ext_b = [pt(t, h(t), 0.02) for t in T], [pt(t, b(t), 0.02) for t in T]
    av_h, av_b = [pt(t * 0.985, h(t) * 0.94, 0.085) for t in T], [pt(t * 0.985, b(t) * 0.94, 0.085) for t in T]
    in_h, in_b = [pt(t * 0.94, h(t) * k, 0.085) for t in T], [pt(t * 0.94, b(t) * k, 0.085) for t in T]
    o.bande(COQUE, ext_h, av_h); o.bande(COQUE, av_h, in_h); o.bande(COQUE, in_b, av_b); o.bande(COQUE, av_b, ext_b)
    for i in (0, -1): o.face(COQUE, (ext_h[i], av_h[i], av_b[i], ext_b[i])); o.face(COQUE, (av_h[i], in_h[i], in_b[i], av_b[i]))
    # mousse côté visage
    mh, mb = [pt(t * 0.96, h(t) * 0.92, -0.06) for t in T], [pt(t * 0.96, b(t) * 0.92, -0.06) for t in T]
    o.bande(GOMME, ext_h, mh); o.bande(GOMME, mb, ext_b)
    # écran sphérique bombé
    lig = [[pt(t * 0.94, b(t) * k + (h(t) - b(t)) * k * f, 0.085 + 0.035 * math.sin(math.pi * f) * (1 - abs(t) ** 6)) for t in T] for f in (0, 0.25, 0.5, 0.75, 1)]
    for x, y in zip(lig, lig[1:]): o.bande(ECRAN, x, y)
    # sangle élastique autour du casque (passe sur la coque) et pattes
    m = 18; a0 = A * 0.97
    pts = []
    for i in range(m + 1):
        a = a0 + (2 * math.pi - 2 * a0) * i / m; p = coque_pt(a, 0.05 + 0.0, 0.018); pts.append((p.x, p.y + 0.62, 0.0))
    o.ruban(TOILE, pts, [0.20 if i in (0, m) else 0.17 for i in range(m + 1)], 0.022)
    return o


# ------------------------------------------------------------------------------------------------------------ corps
def rrect(w, d, r, y0, z, n=3):
    pts = []
    for cx, cy, a0 in ((w - r, d - r, 0), (-w + r, d - r, 90), (-w + r, -d + r, 180), (w - r, -d + r, 270)):
        for k in range(n + 1): a = math.radians(a0 + 90 * k / n); pts.append(V((cx + r * math.cos(a), y0 + cy + r * math.sin(a), z)))
    return pts


def sac():
    """origine : centre du pavé Sac (1,2 x 1,4 x 0,6) ; le dos du skieur est à y = -0,25."""
    o = Objet()
    o.loft(COQUE, [rrect(0.50, 0.22, 0.12, 0, -0.68), rrect(0.57, 0.27, 0.13, 0, -0.60), rrect(0.59, 0.285, 0.14, 0, -0.2), rrect(0.57, 0.275, 0.14, 0, 0.25), rrect(0.53, 0.25, 0.13, 0, 0.42)], (True, False))
    o.loft(NOIR, [rrect(0.53, 0.25, 0.13, 0, 0.42), rrect(0.545, 0.265, 0.13, 0, 0.395), rrect(0.555, 0.28, 0.14, 0, 0.46), rrect(0.54, 0.27, 0.14, 0, 0.58), rrect(0.44, 0.19, 0.12, 0, 0.68)], (False, True))
    # poche avant, zip, sangles de compression, porte-skis, boucle
    m = Matrix.Rotation(0, 3, "X")
    o.boite(COQUE, (0, 0.285, -0.27), (0.80, 0.10, 0.62), 0.04, m); o.boite(NOIR, (0, 0.338, 0.005), (0.66, 0.012, 0.025), 0.0)
    for s in (-1, 1):
        o.ruban(TOILE, [(s * 0.34, 0.30, 0.55), (s * 0.34, 0.30, 0.30), (s * 0.34, 0.345, 0.0), (s * 0.34, 0.345, -0.5), (s * 0.34, 0.25, -0.66)], 0.07, 0.014 * (-1 if s else 1), (1, 0, 0))
        o.boite(GOMME, (s * 0.34, 0.315, 0.22), (0.11, 0.03, 0.09), 0.01)
        for z in (-0.42, 0.12): o.ruban(TOILE, [(s * 0.45, 0.292, z), (s * 0.575, 0.22, z), (s * 0.60, 0.0, z), (s * 0.59, -0.2, z)][:: 1 if s < 0 else -1], 0.06, 0.012)
        o.ruban(TOILE, [(s * 0.30, -0.20, 0.52), (s * 0.34, -0.30, 0.64), (s * 0.38, -0.45, 0.76)], 0.16, 0.03, (1, 0, 0))
    o.ruban(TOILE, [(-0.10, -0.12, 0.66), (-0.06, -0.12, 0.755), (0.06, -0.12, 0.755), (0.10, -0.12, 0.66)], 0.05, 0.015, (0, 1, 0))
    return o


def cou():
    """tour de cou ; origine : centre du pavé Accessoire (1,1 x 0,35 x 0,9)."""
    o = Objet(); N, M = 28, 9; an = []
    for i in range(N):
        a = 2 * math.pi * i / N; l = []
        for j in range(M):
            b = 2 * math.pi * j / M; pli = 0.016 * math.sin(5 * a + 2.2 * math.sin(b)) + 0.012 * math.sin(3 * b + 4 * a)
            r = 0.085 + pli; l.append(V(((0.455 + r * math.cos(b)) * math.sin(a), (0.36 + r * math.cos(b)) * -math.cos(a), 0.165 * math.sin(b) * (1 + 0.12 * math.sin(4 * a)))))
        an.append(l)
    for i in range(N): o.bande(COQUE, an[i], an[(i + 1) % N], True)
    return o


def fixation():
    """origine : centre du pavé Fixation (0,9 x 0,18 x 1,1), sous le pied ; dessous relevé de 0,02 pour ne jamais passer sous la semelle du ski."""
    o = Objet()
    o.boite(COQUE, (0, 0, -0.02), (0.88, 1.08, 0.07), 0.025)
    for s in (-1, 1): o.boite(NOIR, (s * 0.41, 0, 0.03), (0.07, 0.86, 0.11), 0.02, fuite=(0.7, 0.85))
    o.boite(NOIR, (0, -0.49, 0.03), (0.62, 0.11, 0.11), 0.025, fuite=(0.85, 0.7)); o.boite(NOIR, (0, 0.49, 0.03), (0.62, 0.11, 0.11), 0.025, fuite=(0.85, 0.7))
    for x in (-0.3, 0.3):
        for y in (-0.36, 0.36): o.tour(ACIER, [(0.05, 0.010), (0.05, 0.026), (0.03, 0.03)], 8, (x, y, 0))
    return o


def botte():
    """botte R6 ; origine : centre du pavé Botte (1,05 x 0,55 x 1,15). La jambe R6 (1 x 1) la traverse."""
    o = Objet()
    o.loft(NOIR, [rrect(0.50, 0.55, 0.10, 0, -0.275), rrect(0.525, 0.575, 0.12, 0, -0.25), rrect(0.525, 0.575, 0.12, 0, -0.17)], (True, False))
    o.loft(COQUE, [rrect(0.525, 0.575, 0.12, 0, -0.17), rrect(0.523, 0.572, 0.13, 0, -0.02), rrect(0.520, 0.545, 0.13, 0.0, 0.10), rrect(0.516, 0.530, 0.12, 0, 0.235)], (False, False))
    o.loft(GOMME, [rrect(0.516, 0.530, 0.12, 0, 0.235), rrect(0.522, 0.536, 0.12, 0, 0.255), rrect(0.505, 0.515, 0.12, 0, 0.275)], (False, True))
    for z in (-0.09, 0.03, 0.15):
        y = -0.575 if z < 0.1 else -0.545
        o.boite(ACIER, (0.06, y, z), (0.42, 0.03, 0.035), 0.008); o.boite(ACIER, (0.27, y - 0.004, z), (0.11, 0.045, 0.07), 0.012)
    return o


OBJETS = {"Equip_Ski": (ski, 1200), "Equip_Snowboard": (snowboard, 2400), "Equip_Baton": (baton, 700), "Equip_Casque": (casque, 2000), "Equip_Masque": (masque, 700),
          "Equip_Sac": (sac, 900), "Equip_Cou": (cou, 600), "Equip_Fixation": (fixation, 500), "Equip_Botte": (botte, 600)}


def construit(nom, vide=True):
    if vide: bpy.ops.wm.read_factory_settings(use_empty=True)
    # normales orientées sur l'objet ENTIER (Roblox n'affiche pas l'envers des faces), puis séparation par pièce
    o = OBJETS[nom][0](); objs = []; tout = bmesh.new(); cles = list(o.p)
    for i, cle in enumerate(cles):
        for f in o.p[cle].faces: tout.faces.new([tout.verts.new(v.co) for v in f.verts]).material_index = i
        o.p[cle].free()
    bmesh.ops.remove_doubles(tout, verts=tout.verts, dist=2e-4); bmesh.ops.dissolve_degenerate(tout, dist=1e-4, edges=tout.edges[:])
    bmesh.ops.triangulate(tout, faces=tout.faces[:]); bmesh.ops.recalc_face_normals(tout, faces=tout.faces)
    for i, cle in enumerate(cles):
        b = tout.copy(); bmesh.ops.delete(b, geom=[f for f in b.faces if f.material_index != i], context="FACES")
        for f in b.faces: f.material_index = 0
        me = bpy.data.meshes.new(cle); b.to_mesh(me); b.free()
        ob = bpy.data.objects.new(cle, me); bpy.context.collection.objects.link(ob); ob["cle"] = cle; objs.append(ob)
        bpy.ops.object.select_all(action="DESELECT"); ob.select_set(True); bpy.context.view_layer.objects.active = ob
        bpy.ops.object.shade_smooth(); bpy.ops.object.shade_smooth_by_angle(angle=math.radians(38))
    tout.free()
    return objs


def main():
    os.makedirs(SORTIE, exist_ok=True)
    for nom in sys.argv[1:] or OBJETS:
        objs = construit(nom); vs = [v.co for ob in objs for v in ob.data.vertices]; tris = sum(len(ob.data.polygons) for ob in objs)
        lo = [min(v[i] for v in vs) for i in range(3)]; hi = [max(v[i] for v in vs) for i in range(3)]
        assert tris <= OBJETS[nom][1] and len(objs) <= 5, (nom, tris, len(objs))
        bpy.ops.object.select_all(action="SELECT")
        bpy.ops.export_scene.fbx(filepath=os.path.join(SORTIE, nom + ".fbx"), use_selection=True, apply_unit_scale=True, mesh_smooth_type="FACE", add_leaf_bones=False, bake_anim=False)
        print(f"{nom:16} tris={tris:5} pièces={len(objs)} taille Roblox=({hi[0]-lo[0]:.3f}, {hi[2]-lo[2]:.3f}, {hi[1]-lo[1]:.3f})", {ob["cle"]: len(ob.data.polygons) for ob in objs}, flush=True)


if __name__ == "__main__":
    main()
