#!/usr/bin/env python3
"""Atlas de branches de conifères enneigées (alpha mapping) : modélise des rameaux avec leurs aiguilles et leur neige, puis les rend.

Usage (interpréteur Python muni de bpy, numpy et Pillow) : python assets/src/make_branches_alpha.py [cellules...]
Sorties (1024 x 1024) : assets/textures_pbr/rameaux_albedo.png (couleur + alpha), rameaux_normal.png (OpenGL, Y vers le haut), rameaux_roughness.png.
Cellules (CELLS, relues par make_trees_v5.py) : x, y (coin haut gauche), largeur, hauteur en pixels. Dans chaque cellule le rameau part de
la gauche (attache au tronc) vers la droite (pointe) ; la flèche (Leader) monte. Tout est modélisé ici : aucune photo, aucun contenu tiers.
"""
import math
import os
import random
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.normpath(os.path.join(HERE, "..", "textures_pbr"))
SIZE = 1024
PX = 128  # pixels par unité de rameau (une palme fait 4 unités de long)
CELLS = {
    "Palme1": (0, 0, 512, 384),  # vue de dessus, chargée de neige
    "Palme2": (512, 0, 512, 384),
    "Rideau1": (0, 384, 512, 256),  # vue de côté : ramilles pendantes sous la branche enneigée
    "Rideau2": (512, 384, 512, 256),
    "Dessous": (0, 640, 512, 384),  # vue de dessous : aiguilles nues
    "Pin": (512, 640, 384, 384),  # touffes de pin sylvestre / cembro
    "Leader": (896, 640, 128, 256),  # flèche
    "Coeur": (896, 896, 128, 128),  # intérieur sombre, opaque
}
# Second atlas, 512 x 512 (rameaux_nus_*.png) : branches de mélèze nues en hiver, givrées, neige sur le dessus.
CELLS_NUS = {
    "Nu1": (0, 0, 512, 256),
    "Nu2": (0, 256, 512, 256),
}
GREENS = [(0.030, 0.080, 0.038), (0.044, 0.108, 0.050), (0.064, 0.138, 0.058), (0.036, 0.092, 0.054)]
PINE = [(0.052, 0.118, 0.050), (0.078, 0.160, 0.064), (0.044, 0.106, 0.060)]


def V(*a):
    return np.array(a, float)


def unit(v):
    return v / (np.linalg.norm(v) + 1e-9)


class Rig:
    """Géométrie d'une cellule : aiguilles (cônes à 3 faces, couleur par sommet), bois (tubes), neige (boules fondues par remaillage)."""

    def __init__(self, seed):
        self.r = random.Random(seed)
        self.nv, self.nf, self.nc = [], [], []
        self.balls = []
        self.dust = None  # poudrage : (position, direction) -> probabilité qu'une aiguille soit givrée

    def cone(self, a, d, L, w, col, col2=None):
        d = unit(d)
        s = unit(np.cross(d, V(0.13, 0.31, 0.94)))
        t = np.cross(d, s)
        i = len(self.nv)
        for k in range(3):
            an = 2.0944 * k
            self.nv.append(a + (s * math.cos(an) + t * math.sin(an)) * w)
            self.nc.append(col)
        self.nv.append(a + d * L)
        self.nc.append(col2 or col)
        self.nf += [(i, i + 1, i + 3), (i + 1, i + 2, i + 3), (i + 2, i, i + 3)]

    def tube(self, pts, w0, w1, col=(0.075, 0.045, 0.028, 1.0)):
        n = len(pts)
        for k in range(n - 1):
            w = w0 + (w1 - w0) * k / (n - 1)
            self.cone(pts[k], pts[k + 1] - pts[k], np.linalg.norm(pts[k + 1] - pts[k]) * 1.6, w, col)

    def needles(self, pts, step, L, w, pal, flat=0.6, sweep=0.75, sides=3):
        """Aiguilles le long d'une ramille : inclinées vers la pointe, plutôt étalées dans le plan (flat)."""
        r = self.r
        seg = np.linalg.norm(np.diff(pts, axis=0), axis=1)
        tot = seg.sum()
        cum = np.concatenate([[0], np.cumsum(seg)])
        for i in range(int(tot / step)):
            s = i * step
            k = min(len(seg) - 1, int(np.searchsorted(cum, s, side="right")) - 1)
            p = pts[k] + (pts[k + 1] - pts[k]) * ((s - cum[k]) / (seg[k] + 1e-9))
            d = unit(pts[k + 1] - pts[k])
            b = unit(np.cross(V(0, 0, 1), d) + V(0, 0, 1e-6))
            n = np.cross(d, b)
            u = s / tot
            for j in range(sides):
                an = r.uniform(0, 6.2832)
                q = b * math.cos(an) + n * math.sin(an) * flat
                c = pal[r.randrange(len(pal))]
                g = r.uniform(0.75, 1.3) * (0.85 + 0.45 * u)  # jeunes pousses plus claires au bout
                c = tuple(x * g for x in c) + (1.0,)
                if self.dust and r.random() < self.dust(p) * (0.55 + 0.45 * q[2] / flat):
                    w0 = r.uniform(0.45, 0.8)
                    c = (w0 * 0.93, w0 * 0.97, w0 * 1.04, 1.0)
                self.cone(p, q + d * sweep * r.uniform(0.7, 1.3), L * r.uniform(0.75, 1.15) * (1 - 0.35 * max(0, u - 0.8) / 0.2), w, c, tuple(x * 1.35 for x in c[:3]) + (1.0,))
        for _ in range(5):  # bourgeon
            d = unit(pts[-1] - pts[-2])
            self.cone(pts[-1], d + V(r.uniform(-0.5, 0.5), r.uniform(-0.5, 0.5), r.uniform(-0.3, 0.3)), L * 0.9, w, tuple(x * 1.3 for x in pal[1]) + (1.0,))

    def snow(self, p, rad, sx=1.0, sy=1.0, sz=0.7):
        self.balls.append((p, rad, sx, sy, sz))


def curve(a, d, L, bend, n=7):
    """Ligne partant de a dans la direction d, déviée progressivement par bend."""
    pts = [a]
    d = unit(d)
    for i in range(n):
        d2 = unit(d + bend * ((i + 1) / n))
        pts.append(pts[-1] + d2 * L / n)
    return np.array(pts)


def at(pts, u):
    x = u * (len(pts) - 1)
    k = min(len(pts) - 2, int(x))
    return pts[k] + (pts[k + 1] - pts[k]) * (x - k), unit(pts[k + 1] - pts[k])


def palme(seed, neige):
    """Branche d'épicéa vue de dessus : axe, ramilles en arête, sous-ramilles, aiguilles serrées ; coussins de neige irréguliers."""
    R = Rig(seed)
    r = R.r
    load = [r.uniform(0, 6.28) for _ in range(6)]

    def charge(x, y):  # charge de neige : plaques séparées par des trous, plus forte vers l'axe
        return 0.52 + 0.42 * math.sin(2.1 * x + load[0]) * math.sin(2.7 * y + load[1]) + 0.30 * math.sin(5.3 * x + load[2] + 2 * y) + 0.22 * math.sin(11 * y + 4 * x + load[3]) - 0.16 * abs(y)

    if neige:
        R.dust = lambda p: max(0.0, min(0.75, charge(p[0], p[1]) * 0.75))
    ax = curve(V(-0.05, 0, 0), V(1, r.uniform(-0.04, 0.04), 0), 3.78, V(0, r.uniform(-0.10, 0.10), 0), 12)
    R.tube(ax, 0.045, 0.012)
    R.needles(ax, 0.016, 0.13, 0.0095, GREENS)

    n = 19
    for i in range(n):
        for side in (-1, 1):
            u = (i + 0.35 + r.uniform(-0.25, 0.25) + (0.25 if side > 0 else 0)) / n
            if u > 0.985:
                continue
            p, d = at(ax, u)
            prof = min(1.0, 0.45 + 2.4 * u) * (1 - u) ** 0.62 * 1.62 + 0.10
            L = prof * r.uniform(0.62, 1.12) * (0.62 if r.random() < 0.14 else 1)
            L = min(L, 1.42)
            ang = math.radians(r.uniform(44, 62))
            dr = V(math.cos(ang), side * math.sin(ang), r.uniform(-0.10, 0.12))
            tw = curve(p, dr, L, V(0.45, -side * 0.10, -0.28), 7)
            tw[:, 1] = np.clip(tw[:, 1], -1.40, 1.40)
            R.tube(tw, 0.022, 0.008)
            R.needles(tw, 0.0145, 0.125, 0.009, GREENS)
            if L > 0.3:
                m = max(2, int(L / 0.16))
                for j in range(m):
                    for s2 in (-1, 1):
                        uu = (j + 0.6 + r.uniform(-0.2, 0.2)) / m
                        if uu > 0.93:
                            continue
                        q, dq = at(tw, uu)
                        a2 = math.radians(r.uniform(38, 55)) * s2
                        c, s = math.cos(a2), math.sin(a2)
                        d2 = V(dq[0] * c - dq[1] * s, dq[0] * s + dq[1] * c, r.uniform(-0.16, 0.05))
                        tt = curve(q, d2, (0.17 + 0.30 * (1 - uu)) * r.uniform(0.7, 1.15) * min(1, L / 0.8 + 0.25), V(0.2, 0, -0.2), 4)
                        tt[:, 1] = np.clip(tt[:, 1], -1.42, 1.42)
                        R.needles(tt, 0.015, 0.11, 0.0085, GREENS)
                        if neige:
                            for k in range(4):
                                pp, _ = at(tt, (k + 0.4) / 4.6)
                                if charge(pp[0], pp[1]) + r.uniform(-0.2, 0.2) > 0.60 + 0.10 * k:
                                    R.snow(pp + V(0, 0, 0.030), r.uniform(0.028, 0.058))
            if neige:
                m = int(L / 0.032)
                poids = r.uniform(-0.28, 0.22)  # certaines ramilles se sont secouées
                for k in range(m):
                    uu = (k + 0.5) / m
                    pp, _ = at(tw, uu * 0.94)
                    if charge(pp[0], pp[1]) + poids > 0.34 + 0.36 * uu:
                        R.snow(pp + V(r.uniform(-0.025, 0.025), r.uniform(-0.025, 0.025), 0.045), r.uniform(0.036, 0.080) * (1 - 0.3 * uu))
    if neige:
        for k in range(70):
            u = (k + 0.5) / 70
            pp, _ = at(ax, u * 0.965)
            if charge(pp[0], pp[1]) > 0.12 + 0.2 * u:
                R.snow(pp + V(0, r.uniform(-0.06, 0.06), 0.07), r.uniform(0.05, 0.125) * (1 - 0.5 * u))
    return R


def rideau(seed):
    """Branche vue de côté : axe qui retombe puis se relève, ramilles pendantes en rideau, bourrelet de neige posé dessus."""
    R = Rig(seed)
    r = R.r
    X = np.linspace(-0.05, 3.72, 14)
    y0 = 0.62
    R.dust = lambda p: max(0.0, 0.42 + 0.45 * (p[1] - 0.2))
    ax = np.array([V(x, y0 - 0.16 * math.sin(x / 3.72 * 3.1) + 0.03 * math.sin(3 * x + seed), 0) for x in X])
    R.tube(ax, 0.05, 0.012)
    R.needles(ax, 0.016, 0.13, 0.0095, GREENS, flat=1.0)
    n = 44
    for i in range(n):
        u = (i + r.uniform(0.1, 0.9)) / n
        p, d = at(ax, u)
        L = (0.42 + 0.95 * math.sin(math.pi * min(1, u * 1.05 + 0.13)) ** 0.8 * (1 - 0.35 * u)) * r.uniform(0.55, 1.1)
        L = min(L, p[1] + 0.93)
        tw = curve(p + V(0, 0, r.uniform(-0.12, 0.12)), V(r.uniform(0.15, 0.8), -1, r.uniform(-0.25, 0.25)), L, V(r.uniform(-0.25, 0.3), -0.5, 0), 7)
        R.tube(tw, 0.016, 0.007)
        R.needles(tw, 0.0145, 0.115, 0.0088, GREENS, flat=1.0)
        for j in range(int(L / 0.2)):
            q, dq = at(tw, min(0.9, (j + r.uniform(0.3, 0.8)) / max(1, int(L / 0.2))))
            tt = curve(q, V(r.choice((-1, 1)) * r.uniform(0.4, 0.9), -0.8, r.uniform(-0.3, 0.3)), r.uniform(0.14, 0.32), V(0, -0.5, 0), 4)
            tt[:, 1] = np.maximum(tt[:, 1], -0.92)
            R.needles(tt, 0.015, 0.105, 0.0085, GREENS, flat=1.0)
            if r.random() < 0.55:
                for k in range(3):
                    pp, _ = at(tt, k / 4 + 0.05)
                    R.snow(pp + V(0, 0.035, 0.05), r.uniform(0.022, 0.046))
        for k in range(int(L / 0.045)):
            if math.sin(9 * p[0] + k * 0.55 + i) > 0.15 + 0.7 * k * 0.045 / L:
                pp, _ = at(tw, k * 0.045 / L)
                R.snow(pp + V(r.uniform(-0.015, 0.015), 0.025, 0.05), r.uniform(0.026, 0.055))
    for k in range(150):
        u = (k + 0.5) / 150
        pp, _ = at(ax, u * 0.97)
        h = 0.5 + 0.5 * math.sin(7 * u * 3.7 + seed) * math.sin(2.3 * u * 3.7 + 1)
        if h > 0.14:
            R.snow(pp + V(0, 0.045 + 0.05 * h + r.uniform(-0.02, 0.02), r.uniform(-0.05, 0.06)), (0.045 + 0.07 * h) * r.uniform(0.7, 1.15) * (1 - 0.4 * u))
    return R


def pin(seed):
    """Masse de touffes de pin (longues aiguilles en bouquet), neige coiffant chaque touffe."""
    R = Rig(seed)
    r = R.r
    tufts = []
    for i in range(400):
        a, q = r.uniform(0, 6.2832), math.sqrt(r.random()) * 1.03
        p = V(1.5 + q * math.cos(a) * 1.02, q * math.sin(a) * 0.98 - 0.02, r.uniform(-0.2, 0.2))
        if all(np.linalg.norm((p - t)[:2]) > 0.255 for t in tufts):
            tufts.append(p)
    c0 = V(1.5, -0.35, -0.3)
    for p in tufts:
        out = unit(V(p[0] - 1.5, (p[1] + 0.55) * 1.0, 0) + V(0, 0.25, 0.35))
        tw = curve(c0 + (p - c0) * 0.25, p - c0, np.linalg.norm(p - c0) * 0.75, V(0, 0.2, 0), 5)
        R.tube(tw, 0.028, 0.014)
        for _ in range(135):
            d = unit(out * 0.62 + V(r.gauss(0, 0.62), r.gauss(0, 0.62), r.gauss(0, 0.5)))
            c = PINE[r.randrange(3)]
            g = r.uniform(0.7, 1.35)
            c = tuple(x * g for x in c) + (1.0,)
            if d[1] > 0.25 and r.random() < 0.30:
                w0 = r.uniform(0.4, 0.75)
                c = (w0 * 0.93, w0 * 0.97, w0 * 1.04, 1.0)
            a = p - out * r.uniform(0, 0.14)
            L = r.uniform(0.30, 0.44)
            e = a + d * L
            if e[0] < 0.07 or e[0] > 2.93 or abs(e[1]) > 1.43:
                L *= 0.55
            R.cone(a, d, L, 0.0105, c, tuple(x * 1.3 for x in c[:3]) + (1.0,))
        if r.random() < 0.86:
            w = r.uniform(0.75, 1.2)
            for _ in range(26):
                e = r.gauss(0, 0.085) * w
                R.snow(p + out * 0.08 + V(e, 0.07 - 2.2 * e * e + r.gauss(0, 0.030), 0.06 + r.uniform(0, 0.10)), r.uniform(0.022, 0.060) * w, 1.2, 0.85, 0.8)
    return R


def leader(seed):
    """Flèche : pousse terminale verticale et petits verticilles redressés. Ici x = largeur, y = hauteur (0 au centre)."""
    R = Rig(seed)
    r = R.r
    R.dust = lambda p: 0.35
    ax = curve(V(0.5, -1.0, 0), V(0.02, 1, 0), 1.86, V(0.03, 0, 0), 10)
    R.tube(ax, 0.03, 0.009)
    R.needles(ax, 0.011, 0.105, 0.009, GREENS, flat=1.0, sweep=1.1)
    for u, L in ((0.02, 0.50), (0.12, 0.47), (0.22, 0.44), (0.33, 0.40), (0.45, 0.33), (0.58, 0.25), (0.70, 0.17), (0.80, 0.11)):
        for side in (-1, 1, -0.55, 0.5, 0.1):
            p, _ = at(ax, min(0.97, max(0, u + r.uniform(-0.03, 0.03))))
            tw = curve(p, V(side, r.uniform(0.35, 0.8), 0.3 if abs(side) < 1 else 0), L * r.uniform(0.75, 1.08) * (1 if abs(side) == 1 else 0.8), V(0, 0.5, 0), 5)
            tw[:, 0] = np.clip(tw[:, 0], 0.09, 0.91)
            R.needles(tw, 0.0125, 0.09, 0.0088, GREENS, flat=1.0)
            for k in range(6):
                if r.random() < 0.62 - 0.07 * k:
                    pp, _ = at(tw, k / 7)
                    R.snow(pp + V(0, 0.035, 0.045), r.uniform(0.022, 0.05))
    return R


def nu(seed):
    """Branche de mélèze sans aiguilles, vue de côté : axe, rameaux fins des deux côtés, petits bourgeons serrés, givre et neige dessus."""
    R = Rig(seed)
    r = R.r
    bois = [(0.115, 0.078, 0.050, 1.0), (0.150, 0.105, 0.068, 1.0), (0.090, 0.060, 0.040, 1.0), (0.42, 0.45, 0.50, 1.0)]
    ax = np.array([V(x, 0.18 - 0.14 * math.sin(x / 3.72 * 3.1) + 0.03 * math.sin(3 * x + seed), 0) for x in np.linspace(-0.05, 3.72, 14)])
    R.tube(ax, 0.052, 0.014, bois[0])

    def brin(pts, w0, w1):
        R.tube(pts, w0, w1, bois[r.randrange(3)])
        for k in range(int(len(pts) * 5)):
            p, d = at(pts, r.random())
            R.cone(p, V(r.uniform(-1, 1), r.uniform(-1, 1), 0.4), 0.034, 0.014, bois[r.randrange(4)])

    n = 46
    for i in range(n):
        u = (i + r.uniform(0.1, 0.9)) / n
        p, _ = at(ax, u)
        sg = -1 if r.random() < 0.72 else 1
        L = (0.25 + 0.75 * math.sin(math.pi * min(1, u + 0.12)) ** 0.8) * r.uniform(0.5, 1.1) * (1 if sg < 0 else 0.55)
        L = min(L, 0.92 + sg * -p[1] if sg > 0 else p[1] + 0.90)
        tw = curve(p, V(r.uniform(0.4, 1.0), sg * 0.9, r.uniform(-0.2, 0.2)), L, V(r.uniform(-0.1, 0.4), -0.25, 0), 7)
        brin(tw, 0.021, 0.010)
        for j in range(int(L / 0.13)):
            q, d = at(tw, min(0.92, (j + r.uniform(0.2, 0.8)) / max(1, int(L / 0.13))))
            tt = curve(q, V(d[0] + r.choice((-1, 1)) * 0.8, d[1] - 0.2, 0), r.uniform(0.12, 0.34), V(0, -0.2, 0), 4)
            tt[:, 1] = np.clip(tt[:, 1], -0.93, 0.93)
            brin(tt, 0.0125, 0.0075)
        for k in range(int(L / 0.05)):
            if math.sin(11 * p[0] + k * 0.6) > 0.25 + 0.6 * k * 0.05 / L:
                pp, _ = at(tw, k * 0.05 / L)
                R.snow(pp + V(0, 0.022, 0.03), r.uniform(0.018, 0.038))
    for k in range(140):
        u = (k + 0.5) / 140
        pp, _ = at(ax, u * 0.97)
        if math.sin(7 * u * 3.7 + seed) > -0.45:
            R.snow(pp + V(0, 0.05 + r.uniform(-0.01, 0.02), r.uniform(-0.03, 0.05)), r.uniform(0.032, 0.066) * (1 - 0.4 * u))
    return R


SPECS = {
    "Nu1": lambda: nu(5),
    "Nu2": lambda: nu(12),
    "Palme1": lambda: palme(11, True),
    "Palme2": lambda: palme(29, True),
    "Dessous": lambda: palme(47, False),
    "Rideau1": lambda: rideau(3),
    "Rideau2": lambda: rideau(8),
    "Pin": lambda: pin(5),
    "Leader": lambda: leader(4),
}


def render(name, tmp, ss=2):
    """Trois rendus orthographiques face à la cellule : couleur éclairée par un ciel blanc uniforme (occlusion douce), normale, masque neige."""
    import bpy

    x, y, w, h = {**CELLS, **CELLS_NUS}[name]
    R = SPECS[name]()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene

    def mat(nm, build):
        m = bpy.data.materials.new(nm)
        m.use_nodes = True
        nt = m.node_tree
        nt.nodes.clear()
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        nt.links.new(build(nt), out.inputs[0])
        return m

    def diff_attr(nt):
        a = nt.nodes.new("ShaderNodeVertexColor")
        a.layer_name = "Col"
        d = nt.nodes.new("ShaderNodeBsdfDiffuse")
        nt.links.new(a.outputs[0], d.inputs[0])
        return d.outputs[0]

    def diff_snow(nt):
        d = nt.nodes.new("ShaderNodeBsdfDiffuse")
        d.inputs[0].default_value = (0.80, 0.84, 0.90, 1)
        return d.outputs[0]

    def normal(nt):
        g = nt.nodes.new("ShaderNodeNewGeometry")
        m = nt.nodes.new("ShaderNodeVectorMath")
        m.operation = "MULTIPLY_ADD"
        m.inputs[1].default_value = (0.5, 0.5, 0.5)
        m.inputs[2].default_value = (0.5, 0.5, 0.5)
        nt.links.new(g.outputs["Normal"], m.inputs[0])
        e = nt.nodes.new("ShaderNodeEmission")
        nt.links.new(m.outputs[0], e.inputs[0])
        return e.outputs[0]

    me = bpy.data.meshes.new("aiguilles")
    me.from_pydata(np.array(R.nv).tolist(), [], R.nf)
    ca = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    ca.data.foreach_set("color", np.array(R.nc, dtype=np.float32).ravel())
    o = bpy.data.objects.new("aiguilles", me)
    sc.collection.objects.link(o)
    green = mat("vert", diff_attr)
    me.materials.append(green)
    objs = [(o, green)]
    if R.balls:
        ico = []
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=1)
        t = bpy.context.active_object
        tv = np.array([v.co[:] for v in t.data.vertices])
        tf = [tuple(p.vertices) for p in t.data.polygons]
        bpy.data.objects.remove(t)
        vs, fs = [], []
        for p, rad, sx, sy, sz in R.balls:
            i = len(vs) * len(tv)
            vs.append(tv * np.array([sx, sy, sz]) * rad + p)
            fs += [tuple(a + i for a in f) for f in tf]
        ms = bpy.data.meshes.new("neige")
        ms.from_pydata(np.concatenate(vs).tolist(), [], fs)
        s = bpy.data.objects.new("neige", ms)
        sc.collection.objects.link(s)
        rm = s.modifiers.new("fond", "REMESH")
        rm.mode, rm.voxel_size, rm.use_smooth_shade = "VOXEL", 0.011, True
        sm = s.modifiers.new("doux", "SMOOTH")
        sm.factor, sm.iterations = 0.5, 5
        tx = bpy.data.textures.new("grain", "CLOUDS")
        tx.noise_scale = 0.045
        dm = s.modifiers.new("grain", "DISPLACE")
        dm.texture, dm.strength, dm.mid_level = tx, 0.035, 0.5
        white = mat("neige", diff_snow)
        ms.materials.append(white)
        objs.append((s, white))
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 48
    sc.cycles.use_denoising = False
    sc.cycles.max_bounces = 3
    sc.render.threads_mode, sc.render.threads = "FIXED", 2
    sc.render.film_transparent = True
    sc.render.resolution_x, sc.render.resolution_y = w * ss, h * ss
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    sc.render.image_settings.color_depth = "16"
    wd = bpy.data.worlds.new("ciel")
    sc.world = wd
    wd.use_nodes = True
    bg = next(n for n in wd.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs[0].default_value, bg.inputs[1].default_value = (1, 1, 1, 1), 1.0
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = max(w, h) / PX
    cam.location = (w / PX / 2, 0, 10)
    sc.view_settings.view_transform = "Standard"
    sc.render.filepath = os.path.join(tmp, name + "_c.png")
    bpy.ops.render.render(write_still=True)
    nm = mat("normale", normal)
    black = mat("noir", lambda nt: nt.nodes.new("ShaderNodeEmission").outputs[0])
    next(n for n in black.node_tree.nodes if n.type == "EMISSION").inputs[0].default_value = (0, 0, 0, 1)
    wht = mat("blanc", lambda nt: nt.nodes.new("ShaderNodeEmission").outputs[0])
    next(n for n in wht.node_tree.nodes if n.type == "EMISSION").inputs[0].default_value = (1, 1, 1, 1)
    sc.view_settings.view_transform = "Raw"
    sc.cycles.samples = 16
    for suf, mats in (("_n", (nm, nm)), ("_s", (black, wht))):
        for (ob, _), m in zip(objs, mats):
            ob.data.materials[0] = m
        sc.render.filepath = os.path.join(tmp, name + suf + ".png")
        bpy.ops.render.render(write_still=True)
    print(name, len(R.nf), "faces d'aiguilles,", len(R.balls), "boules de neige", flush=True)


def load16(path):
    """PNG 16 bits RGBA -> float (Pillow ne lit pas le RGBA 16 bits sans perte : passage par bpy, sans gestion de couleur)."""
    import bpy

    im = bpy.data.images.load(path)
    im.colorspace_settings.name = "Non-Color"
    im.alpha_mode = "CHANNEL_PACKED"
    w, h = im.size
    a = np.empty(w * h * 4, dtype=np.float32)
    im.pixels.foreach_get(a)
    bpy.data.images.remove(im)
    return a.reshape(h, w, 4)[::-1].copy()


def reduce2(rgb, a):
    """Réduction 2x pondérée par l'alpha (pas de liseré sombre)."""
    h, w = a.shape
    f = lambda m: m.reshape(h // 2, 2, w // 2, 2, -1).mean(axis=(1, 3))
    pa = f(a)
    pc = f(rgb * a[..., None])
    return pc / np.maximum(pa, 1e-4), pa[..., 0]


def bleed(rgb, a, n=48):
    """Étend la couleur des bords dans la zone transparente : les mipmaps ne tirent pas vers le noir."""
    c = np.where(a[..., None] > 0.05, rgb, 0.0)
    m = (a > 0.05).astype(float)
    for _ in range(n):
        s, k = np.zeros_like(c), np.zeros_like(m)
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (-1, -1), (1, -1), (-1, 1)):
            s += np.roll(c, (dy, dx), (0, 1)) * np.roll(m, (dy, dx), (0, 1))[..., None]
            k += np.roll(m, (dy, dx), (0, 1))
        new = (m == 0) & (k > 0)
        c[new] = s[new] / k[new][:, None]
        m[new] = 1
    mean = (rgb * a[..., None]).sum((0, 1)) / max(a.sum(), 1e-6)
    c[m == 0] = mean
    return c


def assemble(tmp, cells=CELLS, SIZE=SIZE, prefixe="rameaux"):
    col, nor = np.zeros((SIZE, SIZE, 4)), np.zeros((SIZE, SIZE, 3))
    rough = np.zeros((SIZE, SIZE))
    nor[:] = (0.5, 0.5, 1.0)
    for name, (x, y, w, h) in cells.items():
        if name == "Coeur":
            continue
        c, n, s = (load16(os.path.join(tmp, name + k + ".png")) for k in ("_c", "_n", "_s"))
        rgb, a = reduce2(c[..., :3], c[..., 3])
        nn, na = reduce2(n[..., :3], n[..., 3])
        ns, _ = reduce2(s[..., :1], s[..., 3])
        a = np.clip((a - 0.04) * 1.45, 0, 1)  # aiguilles un peu épaissies : elles tiennent dans les mipmaps
        m = 5  # marge transparente entre cellules (le côté de l'attache reste plein pour toucher le tronc)
        a[:m] = 0
        a[-m:] = 0
        a[:, -m:] = 0
        if name == "Pin":
            a[:, :m] = 0
        v = nn * 2 - 1
        v[..., 2] = np.abs(v[..., 2]) + 0.35  # relief adouci
        v /= np.linalg.norm(v, axis=-1, keepdims=True)
        v = np.where(a[..., None] > 0.05, v, (0, 0, 1))
        S = np.s_[y : y + h, x : x + w]
        col[S][..., :3] = bleed(rgb, a)
        col[S][..., 3] = a
        nor[S] = v * 0.5 + 0.5
        rough[S] = 0.62 + 0.20 * np.clip(ns[..., 0], 0, 1)
    if "Coeur" in cells:
        interieur(col, nor, rough)
    os.makedirs(OUT, exist_ok=True)
    from PIL import Image

    u8 = lambda m: (np.clip(m, 0, 1) * 255 + 0.5).astype(np.uint8)
    Image.fromarray(u8(col), "RGBA").save(os.path.join(OUT, prefixe + "_albedo.png"), optimize=True)
    Image.fromarray(u8(nor), "RGB").save(os.path.join(OUT, prefixe + "_normal.png"), optimize=True)
    Image.fromarray(u8(rough), "L").save(os.path.join(OUT, prefixe + "_roughness.png"), optimize=True)
    for name, (x, y, w, h) in cells.items():
        print("%-8s couverture %.0f %%" % (name, 100 * (col[y : y + h, x : x + w, 3] > 0.5).mean()))


def interieur(col, nor, rough):
    """Intérieur du houppier : aiguilles nues, assombries, opaques."""
    x, y, w, h = CELLS["Coeur"]
    dx, dy, _, dh = CELLS["Dessous"]
    src = np.s_[dy + dh // 2 - h // 2 : dy + dh // 2 + h // 2, dx + 120 : dx + 120 + w]
    a = col[src][..., 3:]
    S = np.s_[y : y + h, x : x + w]
    col[S][..., :3] = (col[src][..., :3] * a + np.array([0.05, 0.085, 0.06]) * (1 - a)) * 0.62
    col[S][..., 3] = 1
    nor[S] = nor[src]
    rough[S] = 0.8


if __name__ == "__main__":
    tmp = os.environ.get("RAMEAUX_TMP") or os.path.join(OUT, "_rameaux_tmp")
    os.makedirs(tmp, exist_ok=True)
    voulu = sys.argv[1:] or list(SPECS)
    for c in voulu:
        render(c, tmp)
    if any(c in CELLS for c in voulu):
        assemble(tmp)
    if any(c in CELLS_NUS for c in voulu):
        assemble(tmp, CELLS_NUS, 512, "rameaux_nus")
