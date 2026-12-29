#!/usr/bin/env python3
"""Conifères v5 (alpha mapping) : cartes de branches courbées texturées par l'atlas de make_branches_alpha.py. Déterministe, bpy seul.

Usage (interpréteur Python muni de bpy) :
    python assets/src/make_trees_v5.py [noms...]     génère assets/fbx_v5/<nom>.fbx (tous par défaut)
    python assets/src/make_trees_v5.py --verif       réimporte chaque FBX : noms, triangles, dimensions, UV, normales
    python assets/src/make_trees_v5.py --rendus [d]  rendus de contrôle (10, 60, 150 studs, groupe de 15 arbres, avant / après) dans le dossier d

Conventions : comme fbx_v3 (1 unité = 1 stud, Z vertical, pied à z = 0, une pièce par maillage nommée Clé__RRGGBB), mêmes boîtes englobantes.
Pièces : Tronc (écorce PBR du jeu), Rameaux (toutes les cartes + l'intérieur sombre, une seule SurfaceAppearance : Ski_Rameaux), Neige (amas,
LOD0 seulement). Le moteur ne dessine qu'une face : chaque carte a son endroit (rameau enneigé) et son envers (aiguilles nues), géométrie
dédoublée, pas de DoubleSided. Normales gonflées vers l'extérieur du houppier : éclairage doux, sans facettes.
"""
import math
import os
import random
import re
import sys

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from make_branches_alpha import CELLS, CELLS_NUS, SIZE  # noqa: E402

ASSETS = os.path.normpath(os.path.join(HERE, ".."))
OUT = os.path.join(ASSETS, "fbx_v5")
TEX = os.path.join(ASSETS, "textures_pbr")
SNOW = "F4F8FF"
UP = Vector((0, 0, 1))
ECART = 0.015  # demi-écart (studs) entre l'endroit et l'envers d'une carte

# Boîtes (X, Y, Z en studs) des modèles remplacés (Config/DecorSizes) et triangles à ne pas dépasser (Config/PerfBudget.Tris avant v5).
CIBLES = {
    "Tree_Spruce_A": ((8.0, 8.0, 30.0), 2484), "Tree_Spruce_A_LOD1": ((8.0, 8.0, 30.0), 352),
    "Tree_Spruce_B": ((10.0, 10.0, 36.0), 2984), "Tree_Spruce_B_LOD1": ((10.0, 10.0, 36.0), 444),
    "Tree_Spruce_D": ((14.129, 13.422, 34.680), 5909), "Tree_Spruce_D_LOD1": ((14.073, 14.594, 34.680), 1631), "Tree_Spruce_D_LOD2": ((13.647, 13.348, 34.680), 823),
    "Tree_Spruce_E": ((11.888, 12.728, 21.923), 3479), "Tree_Spruce_E_LOD1": ((11.574, 11.265, 22.197), 1163), "Tree_Spruce_E_LOD2": ((10.758, 10.248, 22.467), 599),
    "Tree_Spruce_F": ((15.409, 15.724, 38.760), 7665), "Tree_Spruce_F_LOD1": ((14.363, 14.146, 38.760), 2051), "Tree_Spruce_F_LOD2": ((13.808, 13.311, 38.865), 883),
    "Tree_Fir_A": ((11.333, 11.620, 30.600), 4217), "Tree_Fir_A_LOD1": ((10.110, 10.778, 30.600), 1217), "Tree_Fir_A_LOD2": ((10.024, 11.702, 30.600), 589),
    "Tree_Pine_A": ((17.590, 16.366, 29.613), 1094), "Tree_Pine_A_LOD1": ((16.6, 15.4, 29.613), 270), "Tree_Pine_A_LOD2": ((16.6, 15.4, 29.613), 270),
    "Sapling_Spruce": ((6.170, 6.316, 10.378), 1455), "Sapling_Spruce_LOD1": ((5.889, 5.943, 10.511), 555), "Sapling_Spruce_LOD2": ((5.737, 5.909, 10.779), 495),
    # lot 2 : sous-bois, mélèzes nus, bosquets (Tree_Spruce_C et les bosquets ne sont posés nulle part : DecorLoad.UNUSED)
    "Pin_Nain": ((7.840, 8.586, 5.337), 664), "Shrub_Snow_A": ((7.558, 7.698, 4.742), 480), "Shrub_Snow_B": ((4.559, 5.619, 3.223), 480),
    "Tree_Larch_A": ((9.0, 9.0, 28.0), 2876), "Tree_Larch_A_LOD1": ((9.0, 9.0, 28.0), 430),
    "Tree_Larch_B": ((9.0, 9.0, 28.0), 2348), "Tree_Larch_B_LOD1": ((9.0, 9.0, 28.0), 464),
    "Tree_Spruce_C": ((7.0, 7.0, 24.0), 2044), "Tree_Spruce_C_LOD1": ((7.0, 7.0, 24.0), 432),
    "Bosquet_A": ((36.907, 40.054, 35.053), 5816), "Bosquet_B": ((47.966, 41.119, 38.516), 7162), "Bosquet_C": ((31.272, 30.015, 38.062), 4490),
}
# Espèces. nw : étages ; bb / bt : branches par étage en bas / en haut ; p : exposant du profil (petit = colonnaire) ; droop : retombée ;
# vee : pliage de la palme autour de son axe (degrés) ; rid : part de branches portant un rideau de ramilles ; dou : rameaux courts
# et pendants de la doublure intérieure, par branche ; base : bas du houppier.
ESPECES = {
    "Tree_Spruce_A": dict(seed=131, nw=15, bb=5, bt=4, p=0.62, droop=1.15, vee=38, rid=0.8, dou=0.7, base=0.10, green="2C5A44"),
    "Tree_Spruce_B": dict(seed=137, nw=17, bb=5, bt=4, p=0.62, droop=1.2, vee=40, rid=0.8, dou=0.7, base=0.09, green="2C5A44"),
    "Tree_Spruce_C": dict(seed=139, nw=13, bb=5, bt=4, p=0.62, droop=1.1, vee=38, rid=0.8, dou=0.7, base=0.09, green="2C5A44"),
    "Tree_Spruce_D": dict(seed=31, nw=16, bb=8, bt=5, p=0.70, droop=1.0, vee=36, rid=0.85, dou=0.75, base=0.10, green="2C5A44"),
    "Tree_Spruce_E": dict(seed=37, nw=12, bb=8, bt=5, p=0.55, droop=0.95, vee=34, rid=0.8, dou=0.7, base=0.12, green="24493A", casse=True),
    "Tree_Spruce_F": dict(seed=43, nw=18, bb=9, bt=5, p=0.66, droop=1.15, vee=40, rid=0.9, dou=0.75, base=0.09, green="2C5A44"),
    "Tree_Fir_A": dict(seed=41, nw=17, bb=7, bt=5, p=0.50, droop=0.45, vee=24, rid=0.6, dou=0.8, base=0.09, green="2A5E52"),
    "Tree_Pine_A": dict(seed=53, pin=True, green="2F5A4A"),
    "Sapling_Spruce": dict(seed=47, nw=13, bb=7, bt=5, p=0.72, droop=0.7, vee=34, rid=0.55, dou=0.75, base=0.05, green="2C5A44"),
}
# Sous-bois et mélèzes : forme propre à chaque fonction.
AUTRES = {"Pin_Nain": 61, "Shrub_Snow_A": 67, "Shrub_Snow_B": 71, "Tree_Larch_A": 73, "Tree_Larch_B": 79}
# Bosquets : (modèle LOD1, x, y, lacet, échelle), un seul objet pour tout le groupe.
BOSQUETS = {
    "Bosquet_A": (("Tree_Spruce_D_LOD1", -9, 5, 0.3, 1.0), ("Tree_Fir_A_LOD1", 7, 9, 1.4, 1.0), ("Tree_Spruce_E_LOD1", 3, -11, 2.2, 1.0), ("Tree_Pine_A_LOD1", 11, -3, 0.8, 0.9), ("Tree_Pine_A_LOD1", -4, 14, 2.9, 0.8), ("Sapling_Spruce_LOD1", -10, -9, 1.0, 1.1)),
    "Bosquet_B": (("Tree_Spruce_F_LOD1", -13, 4, 0.3, 1.0), ("Tree_Spruce_D_LOD1", 12, 9, 1.4, 1.0), ("Tree_Fir_A_LOD1", 15, -8, 2.2, 1.0), ("Tree_Spruce_E_LOD1", -3, -12, 0.5, 1.0), ("Tree_Pine_A_LOD1", 1, 4, 0.8, 1.0), ("Tree_Pine_A_LOD1", -15, -10, 2.0, 0.85), ("Tree_Pine_A_LOD1", 4, 14, 2.9, 0.8), ("Sapling_Spruce_LOD1", 6, -13, 1.0, 1.1)),
    "Bosquet_C": (("Tree_Spruce_F_LOD1", -4, 3, 0.3, 0.98), ("Tree_Spruce_D_LOD1", 7, -4, 1.4, 1.0), ("Tree_Pine_A_LOD1", 7, 7, 0.8, 0.75), ("Sapling_Spruce_LOD1", -9, -8, 1.0, 1.1)),
}
# Par niveau de détail : étages, branches, segments en longueur, largeur des palmes, rideaux, côtés du tronc, côtés du cœur.
LODS = {
    0: dict(kw=1.0, kb=1.0, seg=3, wide=1.0, rid=1.0, tr=8, co=7),
    1: dict(kw=0.86, kb=0.80, seg=2, wide=1.25, rid=0.55, tr=6, co=6),
    2: dict(kw=0.74, kb=1.0, seg=1, wide=1.55, rid=0.0, tr=4, co=5),
}


def lerp(a, b, t):
    return a + (b - a) * t


def cell(name, u, v):
    """Coordonnée (u, v) de 0 à 1 dans une cellule de l'atlas (v = 0 en bas) -> UV Blender, avec un demi-pixel de garde."""
    x, y, w, h = {**CELLS, **CELLS_NUS}[name]
    taille = 512 if name in CELLS_NUS else SIZE
    return ((x + 0.5 + u * (w - 1)) / taille, 1 - (y + h - 0.5 - v * (h - 1)) / taille)


class Mesh:
    def __init__(self):
        self.v, self.n, self.uv, self.f = [], [], [], []

    def grid(self, rows, norms, uvs, flip=False, recul=0.0):
        """Nappe de sommets (liste de rangées) ; norms et uvs de même forme. flip : face opposée. recul : décalage (studs) du côté visible,
        pour que l'endroit et l'envers d'une carte ne soient jamais exactement confondus."""
        i0, w = len(self.v), len(rows[0])
        if recul:
            e = (rows[-1][0] - rows[0][0]).cross(rows[0][-1] - rows[0][0]).normalized() * (-recul if flip else recul)
            rows = [[p + e for p in r] for r in rows]
        for r, n, t in zip(rows, norms, uvs):
            self.v += [Vector(p) for p in r]
            self.n += [x.normalized() for x in n]
            self.uv += t
        for i in range(len(rows) - 1):
            for j in range(w - 1):
                a, b, c, d = i0 + i * w + j, i0 + i * w + j + 1, i0 + (i + 1) * w + j + 1, i0 + (i + 1) * w + j
                self.f.append((a, b, c, d) if flip else (a, d, c, b))

    def tris(self):
        return sum(len(f) - 2 for f in self.f)


class Branche:
    """Axe d'une branche : départ, pente, retombée, pointe relevée."""

    def __init__(self, base, az, L, s0, droop, up, bend):
        self.base, self.L, self.s0, self.droop, self.up, self.bend = base, L, s0, droop, up, bend
        self.dir = Vector((math.cos(az), math.sin(az), 0))
        self.perp = Vector((-math.sin(az), math.cos(az), 0))

    def pos(self, u):
        h = self.L * (self.s0 * u - self.droop * u ** 1.7 + self.up * max(0.0, (u - 0.5) / 0.5) ** 2)
        return self.base + self.dir * (self.L * u * (1 - 0.10 * self.droop * u)) + self.perp * (self.bend * self.L * u * u) + Vector((0, 0, h))

    def frame(self, u):
        t = (self.pos(min(1, u + 0.04)) - self.pos(max(0, u - 0.04))).normalized()
        b = UP.cross(t).normalized()  # vers la gauche de la branche
        return self.pos(u), t, b, t.cross(b)


def gonfle(p, extra, kr=0.85, ku=0.45):
    """Normale douce : s'écarte de l'axe de l'arbre et remonte, avec une part de la normale de la carte."""
    r = Vector((p.x, p.y, 0))
    r = r / (r.length + 0.6)
    return r * kr + UP * ku + extra


def palme(M, br, W, vee, seg, name, roll, u0=0.0):
    """Palme pliée en toit autour de l'axe : dessus enneigé, dessous nu."""
    c, s = math.cos(vee), math.sin(vee)
    cr, sr = math.cos(roll), math.sin(roll)
    rows, nt, nb, uvt, uvb = [], [], [], [], []
    for i in range(seg + 1):
        u = i / seg
        p, _, b, n = br.frame(u0 + (1 - u0) * u)
        b, n = b * cr + n * sr, n * cr - b * sr
        rows.append([p - b * (W / 2 * c) - n * (W / 2 * s), p, p + b * (W / 2 * c) - n * (W / 2 * s)])
        side = [n * c - b * s, n, n * c + b * s]
        nt.append([gonfle(q, k * 0.55) for q, k in zip(rows[-1], side)])
        nb.append([gonfle(q, k * -0.30, 0.9, -0.05) for q, k in zip(rows[-1], side)])
        uvt.append([cell(name, u, v) for v in (0, 0.5, 1)])
        uvb.append([cell("Dessous", u, v) for v in (0, 0.5, 1)])
    M.grid(rows, nt, uvt, flip=False, recul=ECART)
    M.grid(rows, nb, uvb, flip=True, recul=ECART)


def nappe(M, br, W, name, roll):
    """Carte plate à deux faces le long d'une branche (4 triangles) : niveau de détail lointain."""
    p0, p1 = br.pos(0), br.pos(1)
    b = (br.perp + UP * roll).normalized() * (W / 2)
    n = (p1 - p0).cross(b).normalized()
    rows = [[p0 - b, p0 + b], [p1 - b, p1 + b]]
    for nm, fl, k, ku in ((name, False, 0.55, 0.45), ("Dessous", True, -0.3, -0.05)):
        M.grid(rows, [[gonfle(q, n * k, 0.9, ku) for q in r] for r in rows], [[cell(nm, u, 0), cell(nm, u, 1)] for u in (0, 1)], flip=fl, recul=ECART)


def rideau(M, br, h, seg, name, lean):
    """Rideau vertical de ramilles sous la branche (axe à 19 % du haut de la cellule), visible des deux côtés."""
    rows, n1, n2, uv = [], [], [], []
    for i in range(seg + 1):
        u = i / seg
        p, _, b, n = br.frame(u * 0.97)
        d = (UP + b * lean).normalized()
        rows.append([p - d * (h * 0.80), p + d * (h * 0.20)])
        n1.append([gonfle(q, b * 0.45) for q in rows[-1]])
        n2.append([gonfle(q, b * -0.45) for q in rows[-1]])
        uv.append([cell(name, u, 0), cell(name, u, 1)])
    M.grid(rows, n1, uv, flip=True, recul=ECART)
    M.grid(rows, n2, uv, flip=False, recul=ECART)


def carte(M, c, ax, ay, name, centre, flat=0.35):
    """Carte plane centrée en c, demi-axes ax (u) et ay (v), deux faces, normales gonflées depuis `centre`."""
    nn = ax.cross(ay).normalized()
    rows = [[c - ax - ay, c - ax + ay], [c + ax - ay, c + ax + ay]]
    uv = [[cell(name, 0, 0), cell(name, 0, 1)], [cell(name, 1, 0), cell(name, 1, 1)]]
    for sg, fl in ((1, False), (-1, True)):
        n = [[((q - centre).normalized() + UP * 0.35 + nn * (sg * flat)) for q in r] for r in rows]
        M.grid(rows, n, uv, flip=fl, recul=ECART)


def tube(M, pts, radii, sides, cap=False):
    """Tube fermé (tronc, charpentière). UV en studs (le matériau du jeu est projeté, elles ne servent pas)."""
    rows, nn, uv = [], [], []
    for k, (p, r) in enumerate(zip(pts, radii)):
        t = (pts[min(k + 1, len(pts) - 1)] - pts[max(k - 1, 0)]).normalized()
        a = t.cross(Vector((0.31, 0.95, 0.05))).normalized()
        b = t.cross(a)
        row, nr = [], []
        for j in range(sides + 1):
            an = 6.2832 * j / sides
            d = a * math.cos(an) + b * math.sin(an)
            row.append(p + d * r)
            nr.append(d)
        rows.append(row)
        nn.append(nr)
        uv.append([(j / sides, p.z / 8) for j in range(sides + 1)])
    M.grid(rows, nn, uv, flip=True)
    if cap:
        i = len(M.v)
        M.v += [v.copy() for v in rows[-1][:-1]]
        M.n += [UP.copy()] * sides
        M.uv += [(0, 0)] * sides
        M.f.append(tuple(range(i, i + sides)))


def coussin(M, br, u, a, b_, h, rng):
    """Amas de neige posé sur une branche : dôme bas et irrégulier, à demi enfoncé dans les aiguilles, qui épouse la retombée de la branche."""
    k, i = 9, len(M.v)
    ph = rng.uniform(0, 6.28)
    jit = [rng.uniform(0.70, 1.25) for _ in range(k)]
    c, _, _, _ = br.frame(u)

    def pt(q, an, z):
        p, _, b, n = br.frame(min(1.0, max(0.0, u + math.cos(an) * a * q / br.L)))
        return p + b * (math.sin(an) * b_ * q) + n * (h * z)

    for q, z in ((1.0, -0.45), (0.80, 0.40), (0.42, 0.88)):
        for j in range(k):
            an = ph + 6.2832 * j / k
            M.v.append(pt(q * (jit[j] if q > 0.5 else 1), an, z * rng.uniform(0.85, 1.12)))
    M.v.append(pt(0, 0, 1.0))
    n = br.frame(u)[3]
    for v in M.v[i:]:
        e = v - c
        e -= n * e.dot(n)
        M.n.append((e / max(a, b_) * 0.8 + n * 0.8 + UP * 0.2).normalized())
        M.uv.append((0, 0))
    for j in range(k):
        j2 = (j + 1) % k
        for m in (0, k):
            M.f.append((i + m + j, i + m + j2, i + m + k + j2, i + m + k + j))
        M.f.append((i + 2 * k + j, i + 2 * k + j2, i + 3 * k))


def epicea(base, lod, det):
    sp, lk = ESPECES[base], LODS[lod]
    rng = random.Random(sp["seed"] * 1000 + lod)
    (X, Y, H), _ = CIBLES[base]
    Rm = (X + Y) / 4
    sap = base.startswith("Sapling")
    casse = sp.get("casse")
    T, F, N = Mesh(), Mesh(), Mesh()
    rt = 0.021 * H + 0.12 if not sap else 0.17
    top = 0.955 * H if casse else 0.93 * H
    tz = (0, 0.035, 0.11, 0.5, 1.0) if lod == 0 else (0, 0.06, 0.5, 1.0) if lod == 1 else (0, 1.0)
    fl = {0: 1.75, 0.035: 1.2, 0.06: 1.15, 0.11: 1.0, 0.5: 0.68 if casse else 0.52, 1.0: 0.40 if casse else 0.08}
    lean = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), 0)) * 0.006 * H
    axe = lambda z: lean * math.sin(z / H * 3.0)
    tube(T, [Vector((0, 0, z * top)) + axe(z * top) for z in tz], [rt * fl[z] * (0.62 if lod == 2 else 1) for z in tz], lk["tr"], cap=bool(casse))

    prof = lambda t: (1 - t) ** sp["p"] * (1 - 0.16 * max(0.0, (0.10 - t) / 0.10))
    z0, z1 = sp["base"] * H, (0.95 if casse else 0.905) * H
    tmax = 0.72 if casse else 1.0
    # intérieur sombre et opaque : ferme le houppier, un arbre n'est jamais transparent comme un squelette
    nr = (5, 4, 3)[lod]
    rows, nn, uv = [], [], []
    kc = (0.11, 0.12, 0.20)[lod]
    for i in range(nr + 1):
        t = i / nr
        z = lerp(z0 + 0.02 * H, lerp(z0, z1, 0.97), t)
        r = Rm * prof(t * tmax) * kc + 0.02 * Rm
        row, nrow = [], []
        for j in range(lk["co"] + 1):
            an = 6.2832 * j / lk["co"] + 0.45 * i
            d = Vector((math.cos(an), math.sin(an), 0))
            row.append(d * r * (1.0 if i % 2 else 0.8) + Vector((0, 0, z)) + axe(z))
            nrow.append(d + UP * 0.3)
        rows.append(row)
        nn.append(nrow)
        uv.append([cell("Coeur", 0.06 + 0.88 * (j % 2), 0.06 + 0.88 * (i % 2)) for j in range(lk["co"] + 1)])
    F.grid(rows, nn, uv, flip=True)

    nw = max(5, round(sp["nw"] * lk["kw"] * math.sqrt(det)))
    az = rng.uniform(0, 6.28)
    for i in range(nw):
        t = i / (nw - 0.35) if not casse else i / (nw - 1)
        R = Rm * prof(t * tmax)
        nb = max(3, round(lerp(sp["bb"], sp["bt"], t) * lk["kb"] * math.sqrt(det)))
        az += 2.39996 / 2 + rng.uniform(-0.2, 0.2)
        for j in range(nb):
            a = az + 6.2832 * (j + rng.uniform(-0.22, 0.22)) / nb
            z = lerp(z0, z1, t) + rng.uniform(-0.45, 0.45) * (z1 - z0) / nw
            L = max(R * rng.uniform(0.80, 1.06) * (rng.uniform(0.6, 0.8) if rng.random() < 0.10 and lod < 2 else 1), 0.05 * H)
            fir = sp["droop"] < 0.5
            s0 = lerp(-0.26 if fir else -0.56, -0.02 if fir else -0.08, t ** (1.8 if fir else 2.6)) + rng.uniform(-0.10, 0.10)
            droop = lerp(0.40, 0.05, t) * sp["droop"] * rng.uniform(0.75, 1.25)
            up = lerp(0.26, 0.10, t) * rng.uniform(0.6, 1.3)
            br = Branche(Vector((0, 0, z)) + axe(z), a, L * 1.04, s0, droop, up, rng.uniform(-0.09, 0.09))
            bas = min(br.pos(1.0).z, br.pos(0.7).z) - 0.22 * L
            if bas < 0.35:  # les branches basses frôlent la neige sans la traverser
                br.s0 += (0.35 - bas) / L
            W = L * 0.80 * lk["wide"] * rng.uniform(0.9, 1.12) + 0.03 * Rm
            if L < 0.35 * Rm:
                W *= 1.15
            seg = lk["seg"] if L > (0.45 if lod == 0 else 0.62) * Rm else max(1, lk["seg"] - 1)
            if sap:  # petit arbre : moins de segments, plus de branches
                seg = max(1, seg - 1)
            if lod == 2:  # au loin : une nappe plate par branche, assez large pour toucher ses voisines (jupes étagées)
                br.s0 -= 0.16 if bas > 0.16 * L + 0.35 else 0
                br.L *= 1.08 + 0.35 * t
                nappe(F, br, max(W, br.L * 6.2832 / nb * 0.95), rng.choice(("Palme1", "Palme2")), rng.uniform(-0.12, 0.12))
                continue
            palme(F, br, W, math.radians(sp["vee"] + rng.uniform(-7, 7)), seg, rng.choice(("Palme1", "Palme2")), rng.uniform(-0.22, 0.22))
            if rng.random() < sp["rid"] * lk["rid"] and t < 0.86:
                rideau(F, br, L * 0.5 * rng.uniform(0.85, 1.15), max(1, seg - 1), rng.choice(("Rideau1", "Rideau2")), rng.uniform(-0.3, 0.3))
            if rng.random() < sp["dou"] and lod < 2 and L > 0.25 * Rm and z > 0.5 * L:
                Li = L * rng.uniform(0.50, 0.66)
                bi = Branche(Vector((0, 0, z + rng.uniform(-0.5, 0.5) * (z1 - z0) / nw)) + axe(z), a + 3.1416 / nb + rng.uniform(-0.2, 0.2), Li, -0.55 if not fir else -0.32, 0.35, 0.12, rng.uniform(-0.1, 0.1))
                palme(F, bi, Li * 0.95 * lk["wide"], math.radians(34), max(1, seg - 1), rng.choice(("Palme1", "Palme2")), rng.uniform(-0.3, 0.3))
            if lod == 0 and rng.random() < (0.11 if not sap else 0.10) and L > 0.4 * Rm:
                coussin(N, br, rng.uniform(0.38, 0.72), L * rng.uniform(0.12, 0.20), L * rng.uniform(0.06, 0.09), L * rng.uniform(0.035, 0.055), rng)
    if not casse:  # flèche : deux cartes croisées
        hl = (0.175 if not sap else 0.24) * H
        c = Vector((0, 0, H - hl * 0.5)) + axe(H)
        for k in range(2):
            a = 0.6 + k * 1.5708
            carte(F, c, Vector((math.cos(a), math.sin(a), 0)) * (hl * 0.23), UP * (hl * 0.5), "Leader", c - UP * hl)
    return {"Tronc__5A4636": T, "Rameaux__" + sp["green"]: F, "Neige__" + SNOW: N}


def pinsylvestre(base, lod):
    """Pin : fût nu et rougeâtre, charpentières, masses de touffes étagées en nuages dans la moitié haute."""
    sp = ESPECES[base]
    rng = random.Random(sp["seed"])
    (X, Y, H), _ = CIBLES[base]
    T, F, N = Mesh(), Mesh(), Mesh()
    axe = lambda z: Vector((0.55 * math.sin(z / H * 3.4), 0.4 * math.sin(z / H * 2.6 + 0.5) - 0.19, 0))
    zs = (0, 0.04, 0.2, 0.42, 0.62, 0.8, 0.92) if lod == 0 else (0, 0.45, 0.9)
    rr = {0: 1.5, 0.04: 1.1, 0.2: 0.92, 0.42: 0.8, 0.45: 0.78, 0.62: 0.62, 0.8: 0.4, 0.92: 0.16, 0.9: 0.2}
    tube(T, [Vector((0, 0, z * H)) + axe(z * H) for z in zs], [0.82 * rr[z] for z in zs], (8, 5, 4)[lod])
    masses = [(0.955, 0.0, 0.0, 0.80)]
    nm = 17
    for i in range(nm):
        t = (i + 0.5) / nm
        zr = lerp(0.50, 0.93, t) + rng.uniform(-0.015, 0.015)
        d = lerp(0.80, 0.30, t ** 1.4) * rng.uniform(0.72, 1.0)
        masses.append((zr, 2.39996 * i + rng.uniform(-0.3, 0.3), d, lerp(1.0, 0.82, t) * rng.uniform(0.85, 1.15)))
    if lod == 2:
        masses = [m for i, m in enumerate(masses) if i % 2 == 0]
    for zr, a, d, k in masses:
        S = 3.5 * k * (1.0, 1.06, 1.30)[lod]
        c = Vector((math.cos(a) * d * X / 2 * 0.80, math.sin(a) * d * Y / 2 * 0.80, zr * H)) + axe(zr * H)
        if d > 0 and (lod == 0):
            zb = zr * H - d * 2.6
            b0 = Vector((0, 0, zb)) + axe(zb)
            tube(T, [b0, b0.lerp(c, 0.55) - UP * 0.4, c - UP * 0.3], [0.26, 0.17, 0.07], 3)
        a0 = rng.uniform(0, 3.14)
        o = c - UP * S * 0.45
        nv = 4 if lod == 0 else 3
        for q in range(nv):  # coque de cartes tournées vers l'extérieur, penchées en arrière : jamais toutes vues par la tranche
            an = a0 + 6.2832 * (q + rng.uniform(-0.12, 0.12)) / nv
            out = Vector((math.cos(an), math.sin(an), 0))
            tilt = rng.uniform(0.38, 0.62)
            ax = Vector((-math.sin(an), math.cos(an), rng.uniform(-0.14, 0.14))).normalized()
            ay = (UP * math.cos(tilt) - out * math.sin(tilt)).normalized()
            carte(F, c + out * S * 0.30 + UP * S * 0.02, ax * S * 0.88, ay * S * 0.74, "Pin", o, 0.45)
        if lod == 0:  # nappe presque horizontale : tient la vue de dessus et de dessous
            ax = Vector((math.cos(a0 + 0.5), math.sin(a0 + 0.5), 0.10)).normalized()
            carte(F, c + UP * S * 0.02, ax * S * 0.92, UP.cross(ax).normalized() * S * 0.92, "Pin", o, 0.3)
        if lod == 0 and rng.random() < 0.42:
            br = Branche(c + UP * S * 0.27 - Vector((math.cos(a0), math.sin(a0), 0)) * S / 2, a0, S, 0.1, 0.1, 0, 0)
            coussin(N, br, 0.5, S * rng.uniform(0.26, 0.36), S * rng.uniform(0.15, 0.22), S * 0.10, rng)
    return {"Tronc__8A5A3C": T, "Rameaux__" + sp["green"]: F, "Neige__" + SNOW: N}


def pin_nain(base):
    """Pin mugo : tiges couchées puis redressées, touffes serrées près du sol."""
    rng = random.Random(AUTRES[base])
    (X, Y, H), _ = CIBLES[base]
    T, F = Mesh(), Mesh()
    for i in range(13):
        a, d = 2.39996 * i, 0.12 + 0.80 * math.sqrt(i / 12.5)
        k = lerp(1.0, 0.74, d) * rng.uniform(0.9, 1.1)
        S = 1.75 * k
        c = Vector((math.cos(a) * d * X * 0.36, math.sin(a) * d * Y * 0.36, lerp(0.66, 0.20, d ** 1.3) * H * rng.uniform(0.92, 1.08)))
        if i % 2 == 0:
            tube(T, [Vector((0, 0, 0.02)), Vector((c.x * 0.55, c.y * 0.55, c.z * 0.45)), c], [0.24, 0.16, 0.06], 3)
        a0, o = rng.uniform(0, 3.14), c - UP * S * 0.6
        for q in range(3):
            an = a0 + 2.0944 * q
            out = Vector((math.cos(an), math.sin(an), 0))
            tilt = rng.uniform(0.5, 0.8)
            ax = Vector((-math.sin(an), math.cos(an), rng.uniform(-0.12, 0.12))).normalized()
            carte(F, c + out * S * 0.28, ax * S * 0.95, (UP * math.cos(tilt) - out * math.sin(tilt)).normalized() * S * 0.80, "Pin", o, 0.45)
        ax = Vector((math.cos(a0), math.sin(a0), 0.08)).normalized()
        carte(F, c + UP * S * 0.05, ax * S * 0.9, UP.cross(ax).normalized() * S * 0.9, "Pin", o, 0.3)
    return {"Tronc__5A4636": T, "Rameaux__2F5A4A": F}


def buisson(base):
    """Genévrier bas : dôme de palmes retombantes en trois étages, comme écrasé par la neige, quelques pousses qui dépassent."""
    rng = random.Random(AUTRES[base])
    (X, Y, H), _ = CIBLES[base]
    R = (X + Y) / 4
    F = Mesh()
    for nb, z, kl, s0, droop in ((9, 0.36, 1.0, 0.10, 0.42), (8, 0.60, 0.80, 0.22, 0.72), (5, 0.78, 0.50, 0.40, 1.05)):
        a0 = rng.uniform(0, 6.28)
        for j in range(nb):
            L = R * kl * rng.uniform(0.82, 1.12)
            br = Branche(Vector((0, 0, z * H * rng.uniform(0.9, 1.1))), a0 + 6.2832 * (j + rng.uniform(-0.25, 0.25)) / nb, L, s0 + rng.uniform(-0.08, 0.12), droop * H / R * rng.uniform(0.8, 1.1), 0.12, rng.uniform(-0.12, 0.12))
            palme(F, br, L * rng.uniform(0.85, 1.05), math.radians(26), 2 if kl > 0.6 else 1, rng.choice(("Palme1", "Palme2")), rng.uniform(-0.2, 0.2))
    for k in range(3):
        a, d = 0.7 + 2.0944 * k, R * rng.uniform(0.15, 0.4)
        c = Vector((math.cos(a) * d, math.sin(a) * d, H * rng.uniform(0.70, 0.78)))
        carte(F, c, Vector((-math.sin(a), math.cos(a), 0)) * H * 0.13, (UP + Vector((math.cos(a), math.sin(a), 0)) * 0.3).normalized() * H * 0.24, "Leader", c - UP * H * 0.5)
    return {"Rameaux__3F6A4B": F}


def meleze(base, lod, det):
    """Mélèze d'hiver : fût droit, branches nues presque horizontales, chacune en deux cartes croisées (verticale et à plat)."""
    rng = random.Random(AUTRES[base] * 10 + lod)
    (X, Y, H), _ = CIBLES[base]
    Rm = (X + Y) / 4
    T, F = Mesh(), Mesh()
    zs = (0, 0.03, 0.12, 0.5, 0.97) if lod == 0 else (0, 0.97)
    rr = {0: 0.80, 0.03: 0.58, 0.12: 0.46, 0.5: 0.29, 0.97: 0.05}
    axe = lambda z: Vector((math.sin(z / H * 3) * 0.22, math.sin(z / H * 2.2) * 0.16, 0))
    tube(T, [Vector((0, 0, z * H)) + axe(z * H) for z in zs], [rr[z] * (0.62 if lod and z == 0 else 1) for z in zs], 8 if lod == 0 else 4)
    n = int((120 if lod == 0 else 70) * det)
    for i in range(n):
        t = i / (n - 1)
        z = lerp(0.11, 0.965, t ** 0.92) * H
        L = Rm * ((1 - t) ** 0.72 * 0.96 + 0.07) * rng.uniform(0.72, 1.06) * (0.7 if rng.random() < 0.15 else 1)
        br = Branche(Vector((0, 0, z)) + axe(z), 2.39996 * i + rng.uniform(-0.3, 0.3), L, lerp(-0.08, 0.40, t ** 1.6) + rng.uniform(-0.1, 0.1), 0.22, 0.20, rng.uniform(-0.1, 0.1))
        seg = 2 if lod == 0 and L > 0.4 * Rm else 1
        nm = rng.choice(("Nu1", "Nu2"))
        h = L * 0.62 * (1.0 if lod == 0 else 1.2)
        for plat in ((False, True) if lod == 0 or i % 4 == 0 else (False,)):
            rows, n1, n2, uv = [], [], [], []
            for k in range(seg + 1):
                u = k / seg
                p, _, b, m = br.frame(u * 0.97)
                d = (b + m * 0.25).normalized() if plat else (UP + b * rng.uniform(-0.2, 0.2)).normalized()
                nn = m if plat else b
                rows.append([p - d * (h * 0.55), p + d * (h * 0.45)])
                n1.append([gonfle(q, nn * 0.45) for q in rows[-1]])
                n2.append([gonfle(q, nn * -0.45) for q in rows[-1]])
                uv.append([cell(nm, u, 0), cell(nm, u, 1)])
            M_flip = not plat
            F.grid(rows, n1, uv, flip=M_flip, recul=ECART)
            F.grid(rows, n2, uv, flip=not M_flip, recul=ECART)
    return {"Tronc__6E5C4C": T, "Ramilles__8E7A66": F}


def bosquet(base):
    out = {}
    for nom, x, y, yaw, k in BOSQUETS[base]:
        P, _ = generer(nom)
        c, s = math.cos(yaw), math.sin(yaw)
        for name, m in P.items():
            if name.startswith("Rameaux"):
                name = "Rameaux__2C5A44"
            M = out.setdefault(name, Mesh())
            i0 = len(M.v)
            M.v += [Vector(((v.x * c - v.y * s) * k + x, (v.x * s + v.y * c) * k + y, v.z * k)) for v in m.v]
            M.n += [Vector((v.x * c - v.y * s, v.x * s + v.y * c, v.z)) for v in m.n]
            M.uv += m.uv
            M.f += [tuple(i + i0 for i in f) for f in m.f]
    return out


def construire(base, lod, det):
    if base in BOSQUETS:
        return bosquet(base)
    if base == "Pin_Nain":
        return pin_nain(base)
    if base in AUTRES:
        return meleze(base, lod, det) if "Larch" in base else buisson(base)
    return pinsylvestre(base, lod) if ESPECES[base].get("pin") else epicea(base, lod, det)


def generer(nom):
    base = re.sub(r"_LOD\d$", "", nom)
    lod = int(nom[-1]) if nom != base else 0
    if base in ("Tree_Spruce_A", "Tree_Spruce_B", "Tree_Spruce_C") and lod == 1:
        lod = 2  # espèces à deux niveaux : leur LOD1 sert aussi au loin
    dims, budget = CIBLES[nom]
    vise = min(budget, 300) if lod == 2 else budget
    det = 1.0
    while True:  # densité de branches réduite jusqu'à tenir dans le budget
        P = construire(base, lod, det)
        if det < 0.4 or sum(m.tris() for m in P.values()) <= vise:
            break
        det -= 0.03
    P = {k: m for k, m in P.items() if m.f}
    vs = [v for m in P.values() for v in m.v]
    mn, mx = [min(v[i] for v in vs) for i in range(3)], [max(v[i] for v in vs) for i in range(3)]
    for v in vs:  # boîte exacte de l'ancien modèle, centrée sur le tronc, pied à z = 0
        v.x *= (dims[0] / 2) / (mx[0] if v.x > 0 else -mn[0])
        v.y *= (dims[1] / 2) / (mx[1] if v.y > 0 else -mn[1])
        v.z = max(0.0, v.z) * dims[2] / mx[2]
    t = sum(m.tris() for m in P.values())
    assert t <= budget, (nom, t, budget)
    return P, t


def vider():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def exporter(nom):
    vider()
    P, t = generer(nom)
    for name, m in P.items():
        me = bpy.data.meshes.new(name)
        me.from_pydata([tuple(v) for v in m.v], [], m.f)
        uv = me.uv_layers.new(name="UVMap")
        for lp in me.loops:
            uv.data[lp.index].uv = m.uv[lp.vertex_index]
        for p in me.polygons:
            p.use_smooth = True
        me.normals_split_custom_set_from_vertices([tuple(n) for n in m.n])
        me.materials.append(bpy.data.materials.new(name.split("__")[0].lower()))
        bpy.context.scene.collection.objects.link(bpy.data.objects.new(name, me))
    os.makedirs(OUT, exist_ok=True)
    bpy.ops.export_scene.fbx(filepath=os.path.join(OUT, nom + ".fbx"), object_types={"MESH"}, mesh_smooth_type="FACE", add_leaf_bones=False, bake_anim=False)
    print("%-22s %5d triangles (avant %5d), %d pièces : %s" % (nom, t, CIBLES[nom][1], len(P), ", ".join("%s %d" % (k.split("__")[0], m.tris()) for k, m in P.items())), flush=True)


# ------------------------------------------------------------------ contrôle ------------------------------------------------
def importer(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.fbx(filepath=path)
    return [o for o in bpy.data.objects if o not in before and o.type == "MESH"]


def verif():
    ok = True
    for nom, (dims, budget) in CIBLES.items():
        vider()
        objs = importer(os.path.join(OUT, nom + ".fbx"))
        bpy.context.view_layer.update()
        vs = [o.matrix_world @ v.co for o in objs for v in o.data.vertices]
        d = [max(v[i] for v in vs) - min(v[i] for v in vs) for i in range(3)]
        t = sum(len(p.vertices) - 2 for o in objs for p in o.data.polygons)
        dehors = 0
        for o in objs:
            if o.name.startswith("Rameaux"):
                nm = o.matrix_world.to_3x3()
                L = o.data.loops
                for lp in L:
                    v = o.matrix_world @ o.data.vertices[lp.vertex_index].co
                    n = nm @ lp.normal
                    dehors += (n.x * v.x + n.y * v.y) < -0.15 * math.hypot(v.x, v.y) * n.length
                dehors /= len(L)
        if nom.startswith("Bosquet"):
            dehors = 0  # plusieurs troncs : la mesure par rapport à l'origine n'a pas de sens
        good = t <= budget and max(abs(a / b - 1) for a, b in zip(d, dims)) < 0.01 and len(objs) <= 4 and all(re.match(r"^[A-Za-z]+__[0-9A-F]{6}$", o.name) and o.data.uv_layers for o in objs) and dehors < (0.16 if nom == "Pin_Nain" else 0.12)  # pin nain : touffes loin de l'axe, leur côté intérieur regarde le centre
        ok &= good
        print("%-22s %.2f x %.2f x %.2f  %5d / %5d tri  %d pièces  normales rentrantes %.1f %%  %s" % (nom, *d, t, budget, len(objs), 100 * dehors, "OK" if good else "ÉCHEC"))
    print("RÉSULTAT :", "tout est conforme" if ok else "NON CONFORME")
    return ok


# ------------------------------------------------------------------ rendus --------------------------------------------------
def lin(h):
    return [((x + 0.055) / 1.055) ** 2.4 if x > 0.04045 else x / 12.92 for x in (int(h[i : i + 2], 16) / 255 for i in (0, 2, 4))] + [1.0]


def matiere(key, hexc):
    """Matière de contrôle : atlas pour Rameaux, aplat (teinte du nom) sinon ; une seule face dessinée, comme dans le moteur."""
    nm = key + hexc
    if nm in bpy.data.materials:
        return bpy.data.materials[nm]
    m = bpy.data.materials.new(nm)
    m.use_nodes = True
    nt = m.node_tree
    N = nt.nodes
    bs = next(n for n in N if n.type == "BSDF_PRINCIPLED")
    out = next(n for n in N if n.type == "OUTPUT_MATERIAL")
    bs.inputs["Specular IOR Level"].default_value = 0.2
    bs.inputs["Roughness"].default_value = 0.85
    geo, tr, mix, sub = N.new("ShaderNodeNewGeometry"), N.new("ShaderNodeBsdfTransparent"), N.new("ShaderNodeMixShader"), N.new("ShaderNodeMath")
    sub.operation, sub.use_clamp = "SUBTRACT", True
    nt.links.new(geo.outputs["Backfacing"], sub.inputs[1])
    if key in ("Rameaux", "Ramilles"):
        def img(f, cs):
            t = N.new("ShaderNodeTexImage")
            t.image = bpy.data.images.load(os.path.join(TEX, f), check_existing=True)
            t.image.colorspace_settings.name = cs
            return t
        a, n = img("rameaux_albedo.png" if key == "Rameaux" else "rameaux_nus_albedo.png", "sRGB"), img("rameaux_normal.png" if key == "Rameaux" else "rameaux_nus_normal.png", "Non-Color")
        nm_ = N.new("ShaderNodeNormalMap")
        nt.links.new(a.outputs[0], bs.inputs["Base Color"])
        nt.links.new(n.outputs[0], nm_.inputs["Color"])
        nt.links.new(nm_.outputs[0], bs.inputs["Normal"])
        nt.links.new(a.outputs[1], sub.inputs[0])
    else:
        bs.inputs["Base Color"].default_value = lin(hexc)
        sub.inputs[0].default_value = 1
        if key == "Tronc":  # grain vertical, seulement pour juger le rendu (le jeu a son écorce PBR)
            tc, mp, nz, rp = N.new("ShaderNodeTexCoord"), N.new("ShaderNodeMapping"), N.new("ShaderNodeTexNoise"), N.new("ShaderNodeValToRGB")
            mp.inputs["Scale"].default_value = (3, 3, 0.5)
            nz.inputs["Scale"].default_value = 2.5
            nz.inputs["Detail"].default_value = 6
            nt.links.new(tc.outputs["Object"], mp.inputs[0])
            nt.links.new(mp.outputs[0], nz.inputs["Vector"])
            c = lin(hexc)
            rp.color_ramp.elements[0].position, rp.color_ramp.elements[0].color = 0.35, [x * 0.3 for x in c[:3]] + [1]
            rp.color_ramp.elements[1].position, rp.color_ramp.elements[1].color = 0.65, [x * 1.3 for x in c[:3]] + [1]
            nt.links.new(nz.outputs[0], rp.inputs[0])
            nt.links.new(rp.outputs[0], bs.inputs["Base Color"])
    nt.links.new(sub.outputs[0], mix.inputs[0])
    nt.links.new(tr.outputs[0], mix.inputs[1])
    nt.links.new(bs.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], out.inputs["Surface"])
    return m


def scene(arbres, eye, look, path, res=(960, 720), fov=60, samples=20):
    """arbres : liste de (chemin FBX, x, y, lacet, échelle)."""
    vider()
    cache = {}
    for f, x, y, yaw, k in arbres:
        if f not in cache:
            cache[f] = importer(f)
            for o in cache[f]:
                p = o.name.split(".")[0].split("__")
                o.data.materials.clear()
                o.data.materials.append(matiere(p[0], p[1]))
                o["base"] = 1
        for o in cache[f]:
            c = o.copy()
            c["base"] = 0
            bpy.context.scene.collection.objects.link(c)
            from mathutils import Matrix
            c.matrix_world = Matrix.Translation((x, y, 0)) @ Matrix.Rotation(yaw, 4, "Z") @ Matrix.Scale(k, 4) @ o.matrix_world
    for l in cache.values():
        for o in l:
            bpy.data.objects.remove(o)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples, sc.cycles.use_denoising, sc.cycles.max_bounces, sc.cycles.transparent_max_bounces = samples, True, 3, 32
    sc.render.threads_mode, sc.render.threads = "FIXED", 2
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.view_settings.view_transform = "Standard"
    w = bpy.data.worlds.new("ciel")
    sc.world = w
    w.use_nodes = True
    bg = next(n for n in w.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs[0].default_value, bg.inputs[1].default_value = (0.42, 0.60, 0.92, 1), 0.75
    sun = bpy.data.objects.new("soleil", bpy.data.lights.new("soleil", "SUN"))
    sun.data.energy, sun.data.color, sun.data.angle = 3.2, (1, 0.94, 0.84), 0.02
    sun.rotation_euler = (math.radians(52), 0, math.radians(-42))
    sc.collection.objects.link(sun)
    bpy.ops.mesh.primitive_plane_add(size=3000)
    bpy.context.active_object.data.materials.append(matiere("sol", "E6EDF6"))
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.sensor_fit = "VERTICAL"
    cam.data.angle = math.radians(fov)
    cam.data.clip_end = 4000
    cam.location = eye
    cam.rotation_euler = (Vector(look) - Vector(eye)).to_track_quat("-Z", "Y").to_euler()
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)


def dossier(nom):
    for d in ("fbx_v4", "fbx_v3", "fbx_v2", "fbx"):
        p = os.path.join(ASSETS, d, nom + ".fbx")
        if os.path.exists(p):
            return p


def rendus(d, quoi):
    neuf = lambda n: os.path.join(OUT, n + ".fbx")
    esp = list(ESPECES)
    rng = random.Random(7)
    groupe = []
    for i in range(15):
        n = rng.choice(["Tree_Spruce_D", "Tree_Spruce_F", "Tree_Fir_A", "Tree_Spruce_E", "Tree_Pine_A", "Sapling_Spruce", "Tree_Spruce_B", "Tree_Spruce_D"])
        groupe.append((n, (i % 5 - 2) * 14 + rng.uniform(-5, 5), 55 + (i // 5) * 17 + rng.uniform(-5, 5), rng.uniform(0, 6.28), rng.uniform(0.85, 1.15)))
    if "portrait" in quoi:
        for n in esp:
            H = CIBLES[n][0][2]
            scene([(neuf(n), 0, 0, 0.4, 1)], (0, -1.35 * H, 0.22 * H), (0, 0, 0.49 * H), os.path.join(d, "p_%s.png" % n), (540, 720), 50)
    if "pres" in quoi:
        for n in ("Tree_Spruce_D", "Tree_Fir_A", "Tree_Pine_A"):
            r = CIBLES[n][0][1] / 2
            z = 9 if n != "Tree_Pine_A" else 6
            scene([(neuf(n), 0, 0, 0.4, 1)], (0, -r - 10, 6), (0, 0, z + (4 if n == "Tree_Pine_A" else 0)), os.path.join(d, "10_%s.png" % n), (1100, 800), 70, 28)
    if "lods" in quoi:
        for n in esp:
            l = [n] + [n + s for s in ("_LOD1", "_LOD2") if n + s in CIBLES]
            H = CIBLES[n][0][2]
            scene([(neuf(m), i * 0.55 * H, 0, 0.4, 1) for i, m in enumerate(l)], (0.55 * H, -1.5 * H, 0.2 * H), (0.55 * H, 0, 0.49 * H), os.path.join(d, "lod_%s.png" % n), (900, 590), 50)
    if "loin" in quoi:
        for dist, s in ((60, ""), (110, "_LOD1"), (150, "_LOD2")):
            for tag, src in (("apres", neuf), ("avant", dossier)):
                l = []
                for i, n in enumerate(("Tree_Spruce_D", "Tree_Fir_A", "Tree_Spruce_F", "Tree_Pine_A", "Tree_Spruce_E")):
                    l.append((src(n + s), (i - 2) * 17, 0, 0.7 * i, 1))
                scene(l, (0, -dist, 7), (0, 0, 15), os.path.join(d, "%d_%s.png" % (dist, tag)), (960, 540), 60)
    if "groupe" in quoi:
        for tag, src in (("apres", neuf), ("avant", dossier)):
            scene([(src(n), x, y, a, k) for n, x, y, a, k in groupe], (0, 0, 7), (0, 60, 15), os.path.join(d, "groupe_%s.png" % tag), (1280, 720), 62, 24)


if __name__ == "__main__":
    args = sys.argv[1:]
    if "--verif" in args:
        sys.exit(0 if verif() else 1)
    if "--rendus" in args:
        args.remove("--rendus")
        d = args[0] if args else os.path.join(ASSETS, "apercu", "v5")
        os.makedirs(d, exist_ok=True)
        rendus(d, args[1:] or ["portrait", "pres", "lods", "loin", "groupe"])
        sys.exit(0)
    for n in args or list(CIBLES):
        exporter(n)
