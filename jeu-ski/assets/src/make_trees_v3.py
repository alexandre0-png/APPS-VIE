#!/usr/bin/env python3
"""Conifères v3 (épicéas / sapin sous neige) : script autonome (bpy seul, + Pillow pour la planche), déterministe.

Usage (interpréteur Python muni du module bpy) :
    python make_trees_v3.py [noms...]          génère assets/fbx_v3/<nom>.fbx (tous par défaut, LOD0 + _LOD1 + _LOD2)
    python make_trees_v3.py --apercu [noms...] rend assets/apercu/v3/<nom>.png (LOD0, 640x800, Cycles, aplats du suffixe)
    python make_trees_v3.py --planche          planche avant / après assets/apercu/realisme/arbres.jpg
    python make_trees_v3.py --verif            réimporte chaque FBX v3 : noms, triangles, dimensions, origine (tableau)

Conventions relevées sur assets/fbx_v2 (Tree_Spruce_D*.fbx) et reproduites :
  - un objet maillage par pièce, sans parent, transformations neutres ; 1 unité Blender = 1 stud ; Z vertical dans Blender ;
    export FBX Blender par défaut (FBX 7.4, UpAxis Y, FrontAxis Z, UnitScaleFactor 1, Lcl Scaling 100, lissage par face) ;
  - origine = pied du tronc au sol (z min = 0), boîte englobante centrée sur le tronc en X et Y ;
  - pièces : Tronc, Coeur, Feuillage, Feuillage2, Neige, Pointe (Sommet pour la cime cassée de Tree_Spruce_E), 6 par modèle ;
  - nom d'objet `Clé__RRGGBB` (motif lu par le jeu : ^[%w_]+__%x%x%x%x%x%x$). Les FBX v2 portaient en plus un 3e segment
    (`__aiguilles`, `__neige`, `__ecorce`) : mettre SUFFIXE_CLE = True pour le reproduire.
Géométrie pleine (aucun plan alpha), faces orientées vers l'extérieur (le moteur ne dessine qu'une face), tout en lissé.
"""
import math
import os
import random
import re
import sys

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
ASSETS = os.path.normpath(os.path.join(HERE, ".."))
OUT = os.path.join(ASSETS, "fbx_v3")
OLD = os.path.join(ASSETS, "fbx_v2")
APERCU = os.path.join(ASSETS, "apercu", "v3")
PLANCHE = os.path.join(ASSETS, "apercu", "realisme", "arbres.jpg")
SUFFIXE_CLE = False
CIBLE = 0.86  # part du budget de triangles de l'ancien modèle visée (jamais dépassée)

BARK, SNOW, DARK = "5A4636", "F4F8FF", "24493A"
MAT = {"Tronc": "ecorce", "Sommet": "ecorce", "Neige": "neige"}  # défaut : aiguilles

# Relevé des FBX v2 (réimport Blender) : dimensions X, Y, Z en studs et triangles, par LOD.
ANCIEN = {
    "Tree_Spruce_D": ((14.129, 13.422, 34.680), 6872), "Tree_Spruce_D_LOD1": ((14.073, 14.594, 34.680), 1916), "Tree_Spruce_D_LOD2": ((13.647, 13.348, 34.680), 920),
    "Tree_Spruce_E": ((11.888, 12.728, 21.923), 4132), "Tree_Spruce_E_LOD1": ((11.574, 11.265, 22.197), 1392), "Tree_Spruce_E_LOD2": ((10.758, 10.248, 22.467), 676),
    "Tree_Spruce_F": ((15.409, 15.724, 38.760), 9128), "Tree_Spruce_F_LOD1": ((14.363, 14.146, 38.760), 2356), "Tree_Spruce_F_LOD2": ((13.808, 13.311, 38.865), 1096),
    "Tree_Fir_A": ((11.333, 11.620, 30.600), 5168), "Tree_Fir_A_LOD1": ((10.110, 10.778, 30.600), 1496), "Tree_Fir_A_LOD2": ((10.024, 11.702, 30.600), 680),
    "Sapling_Spruce": ((6.170, 6.316, 10.378), 1712), "Sapling_Spruce_LOD1": ((5.889, 5.943, 10.511), 676), "Sapling_Spruce_LOD2": ((5.737, 5.909, 10.779), 552),
}

# Espèces. nw : verticilles ; bb / bt : rameaux par verticille en bas / en haut ; p : exposant du profil (petit = colonnaire) ;
# droop : retombée ; plat : rameaux horizontaux (sapin) ; base : hauteur relative du bas du houppier ; casse : cime cassée.
ESPECES = {
    "Tree_Spruce_D": dict(seed=31, nw=14, bb=7, bt=5, p=0.86, droop=1.0, plat=0.0, snow=0.80, base=0.15, greens=("2C5A44", "3A6B4E"), tip="3A6B4E"),
    "Tree_Spruce_E": dict(seed=37, nw=11, bb=7, bt=6, p=0.9, droop=0.9, plat=0.0, snow=0.70, base=0.17, greens=("24493A", "2C5A44"), tip=None, casse=0.66),
    "Tree_Spruce_F": dict(seed=43, nw=16, bb=8, bt=5, p=0.82, droop=1.1, plat=0.0, snow=0.88, base=0.14, greens=("2C5A44", "3A6B4E"), tip="3A6B4E"),
    "Tree_Fir_A": dict(seed=41, nw=15, bb=6, bt=5, p=0.55, droop=0.3, plat=1.0, snow=0.72, base=0.13, greens=("2A5E52", "35705F"), tip="3A6B4E"),
    "Sapling_Spruce": dict(seed=47, eco=True, nw=8, bb=6, bt=4, p=0.9, droop=0.6, plat=0.0, snow=0.80, base=0.10, greens=("2C5A44", "3A6B4E"), tip="3A6B4E"),
}
LODK = {  # par LOD : facteur verticilles, facteur rameaux, largeur, segments, pousses latérales, cœur, côtés du cœur
    0: dict(kw=1.0, kb=1.0, wide=1.0, seg=4, side=1.0, core=0.26, cs=10),
    1: dict(kw=0.80, kb=0.80, wide=1.45, seg=3, side=0.0, core=0.32, cs=8),
    2: dict(kw=0.62, kb=0.72, wide=1.9, seg=2, side=0.0, core=0.42, cs=6),
}


def lerp(a, b, t):
    return a + (b - a) * t


class Pieces:
    """Géométrie accumulée par pièce : sommets (Vector) et faces (indices), orientées vers l'extérieur."""

    def __init__(self):
        self.p = {}

    def get(self, name):
        return self.p.setdefault(name, ([], []))

    def tris(self):
        return sum(len(f) - 2 for _, fs in self.p.values() for f in fs)

    def loft(self, name, rings, start=None, end=None, cap_start=False, cap_end=False):
        """Peau tendue sur des anneaux de même cardinal, ordonnés dans le sens direct autour de l'axe d'avancée.
        start / end : sommet de fermeture en pointe ; cap_* : fermeture plane."""
        vs, fs = self.get(name)
        n = len(rings[0])
        idx = []
        for r in rings:
            idx.append(list(range(len(vs), len(vs) + n)))
            vs.extend(r)
        for a, b in zip(idx, idx[1:]):
            for j in range(n):
                k = (j + 1) % n
                fs.append((a[j], a[k], b[k], b[j]))
        if start is not None:
            s = len(vs)
            vs.append(start)
            for j in range(n):
                fs.append((s, idx[0][(j + 1) % n], idx[0][j]))
        if end is not None:
            e = len(vs)
            vs.append(end)
            for j in range(n):
                fs.append((idx[-1][j], idx[-1][(j + 1) % n], e))
        if cap_start:
            fs.append(tuple(reversed(idx[0])))
        if cap_end:
            fs.append(tuple(idx[-1]))


class Rameau:
    """Rameau : nervure qui retombe puis se relève à la pointe, corps en losange aplati (crête, flancs, quille), bordé de
    ramilles en arête de poisson (lames pleines à 3 faces) qui dépassent de la neige et dentellent la silhouette."""

    def __init__(self, base, az, L, W, s0, droop, up, bend, roll, frange=0.0):
        self.base, self.az, self.L, self.W, self.s0, self.droop, self.up, self.bend, self.roll, self.frange = base, az, L, W, s0, droop, up, bend, roll, frange
        self.dir = Vector((math.cos(az), math.sin(az), 0))
        self.perp = Vector((-math.sin(az), math.cos(az), 0))

    def pos(self, u):
        L = self.L
        h = L * (self.s0 * u - self.droop * u ** 1.7 + self.up * max(0.0, (u - 0.5) / 0.5) ** 2)
        d = L * u * (1 - 0.10 * self.droop * u)
        return self.base + self.dir * d + self.perp * (self.bend * L * u * u) + Vector((0, 0, h))

    def frame(self, u):
        t = (self.pos(min(1.0, u + 0.03)) - self.pos(max(0.0, u - 0.03))).normalized()
        b = t.cross(Vector((0, 0, 1)))
        b = b.normalized() if b.length > 1e-6 else self.perp.copy()
        n = b.cross(t).normalized()
        c, s = math.cos(self.roll), math.sin(self.roll)
        return self.pos(u), t, n * c + b * s, b * c - n * s

    def width(self, u):
        return self.W * max(0.0, math.sin(math.pi * u ** 0.72)) ** 0.8

    def ramille(self, u):  # longueur des ramilles à l'abscisse u
        return self.frange * self.L * (0.56 - 0.27 * u)

    def ring(self, u, k=1.0):
        p, _, n, b = self.frame(u)
        w = self.width(u) * k
        return [p + n * (0.20 * w + 0.05), p + b * w, p - n * (0.62 * w + 0.10), p - b * w]


US = {4: (0.08, 0.32, 0.57, 0.80), 3: (0.10, 0.42, 0.74), 2: (0.12, 0.52)}
UP = Vector((0, 0, 1))


def add_rameau(P, name, rm, seg, rng, ramilles=0, name2=None):
    P.loft(name, [rm.ring(u, 1 + rng.uniform(-0.1, 0.1)) for u in US[seg]], end=rm.pos(1.0))
    vs, fs = P.get(name2 or name)
    for sgn in (1, -1):
        for i in range(ramilles):
            u = lerp(0.26, 0.93 if seg > 2 else 0.8, (i + rng.uniform(0.15, 0.85)) / ramilles)
            p, t, n, b = rm.frame(u)
            Lt = rm.ramille(u) * rng.uniform(0.7, 1.25)
            phi = rng.uniform(0.35, 0.85)  # inclinaison vers l'avant
            c = p + b * (sgn * 0.22 * rm.width(u)) - n * 0.08  # pied noyé dans le corps du rameau
            apex = c + b * (sgn * 0.3 * rm.width(u)) + (b * (sgn * math.cos(phi)) + t * math.sin(phi)) * Lt - UP * (Lt * rng.uniform(0.12, 0.42)) + n * (0.04 * Lt)
            bw, bh = 0.17 * Lt + 0.07, 0.2 * Lt + 0.10
            base = [c + t * bw, c - t * bw, c - n * bh]
            if sgn < 0:
                base.reverse()
            k0 = len(vs)
            vs.extend(base + [apex])
            # base (avant, arrière, dessous) vue depuis la pointe : sens direct côté +b
            fs.extend([(k0, k0 + 1, k0 + 3), (k0 + 1, k0 + 2, k0 + 3), (k0 + 2, k0, k0 + 3)])


def add_neige(P, rm, seg, rng, th, full, pts=4):
    """Coussin de neige posé sur le dessus du rameau : lentille fermée qui épouse la nervure, recouvre le pied des ramilles,
    s'arrête avant la pointe ; rien sous la branche."""
    us = US[seg]
    if seg == 4:
        inner = us[1:] if full else us[1:3]
        u0, u1 = rng.uniform(0.12, 0.2), (rng.uniform(0.9, 0.95) if full else rng.uniform(0.70, 0.76))
    elif seg == 3:
        inner = us[1:]
        u0, u1 = rng.uniform(0.14, 0.22), rng.uniform(0.88, 0.94)
    else:
        inner = us[1:]
        u0, u1 = rng.uniform(0.16, 0.22), rng.uniform(0.84, 0.9)
    rings = []
    for u in inner:
        p, _, n, b = rm.frame(u)
        w = rm.width(u)
        ht = 0.20 * w + 0.05
        fr = rm.ramille(u)
        ww = (w + 0.36 * fr) * rng.uniform(0.9, 1.12)
        t = th * rng.uniform(0.8, 1.25) * (0.6 + 0.4 * min(1.0, w / max(rm.W, 1e-6)))
        bord = UP * (0.2 * t - 0.10 * fr)
        if pts == 5:  # dessus aplati
            rings.append([p + n * (ht * 0.7) + UP * t + b * (0.45 * ww), p + b * ww + bord, p - n * (0.14 * w), p - b * ww + bord, p + n * (ht * 0.7) + UP * t - b * (0.45 * ww)])
        elif pts == 4:
            rings.append([p + n * ht + UP * t, p + b * ww + bord, p - n * (0.14 * w), p - b * ww + bord])
        else:  # LOD2 : simple toit à deux pans, fond plat noyé dans le rameau
            rings.append([p + n * ht + UP * t, p + b * ww + bord, p - b * ww + bord])
    pa, _, na, _ = rm.frame(u0)
    pb, _, nb, _ = rm.frame(u1)
    ka = 0.1 if pts == 5 else 0.2  # LOD : extrémités remontées sur la crête pour que le coussin reste visible
    P.loft("Neige", rings, start=pa + na * (ka * rm.width(u0)) + UP * (0.0 if pts == 5 else 0.25 * th), end=pb + nb * ((ka + 0.02) * rm.width(u1)) + UP * (0.05 if pts == 5 else 0.25 * th))


def construire(nom_base, lod, detail):
    """Construit les pièces d'un arbre (studs, Z vertical, tronc à l'origine), avant ajustement à la boîte cible."""
    sp, lk = ESPECES[nom_base], LODK[lod]
    (dx, dy, H), _ = ANCIEN[nom_base]
    rng = random.Random(sp["seed"] * 100 + lod)
    P = Pieces()
    casse = sp.get("casse")
    Hv = H / casse if casse else H  # hauteur virtuelle (arbre entier avant la casse)
    R = 0.5 * min(dx, dy)
    zb, zt = sp["base"] * H, (0.985 * H if casse else 0.90 * H)
    k = H / 34.68  # échelle des détails
    ph1, ph2 = rng.uniform(0, 6.28), rng.uniform(0, 6.28)

    def tv(z):  # position relative dans le houppier virtuel
        return (z - zb) / (0.93 * Hv - zb)

    def rayon(z, az=None):
        t = min(1.0, max(0.0, tv(z)))
        r = R * ((1 - t) ** sp["p"] * 0.9 + 0.1 * (1 - t)) + 0.014 * H * (1 - t) ** 0.3
        if az is not None:
            r *= 1 + 0.10 * math.sin(az + ph1) + 0.06 * math.sin(2 * az + ph2)
        return r

    # --- Tronc : empattement, fût conique, branches mortes basses -------------------------------------------------------------
    ns = (8, 6, 5)[lod] - (2 if sp.get("eco") and lod == 0 else 0)
    r0 = 0.021 * Hv + 0.12
    lob = [1 + 0.22 * rng.random() for _ in range(ns)]
    Hr = min(H, 30.0)
    prof = [(0.0, 1.9), (0.018 * Hr, 1.38), (0.05 * Hr, 1.1), (0.13 * Hr, 0.98), (0.5 * H, 0.62)] if lod == 0 else [(0.0, 1.8), (0.04 * Hr, 1.12), (0.5 * H, 0.62)]
    rings = []
    for i, (z, kr) in enumerate(prof):
        fl = min(1.0, i * 0.5)  # les lobes de l'empattement s'effacent en montant
        rings.append([Vector((math.cos(6.2832 * j / ns) * r0 * kr * lerp(lob[j], 1, fl), math.sin(6.2832 * j / ns) * r0 * kr * lerp(lob[j], 1, fl), z)) for j in range(ns)])
    P.loft("Tronc", rings, cap_start=True, end=Vector((0, 0, (0.9 if casse else 0.8) * H)))
    if lod == 0:
        for i in range(4 if H > 15 else 2):
            a, z = rng.uniform(0, 6.28), rng.uniform(0.07, sp["base"] - 0.01) * H
            Lm = rng.uniform(0.07, 0.13) * Hr
            d = Vector((math.cos(a), math.sin(a), 0))
            q, zu = d.cross(Vector((0, 0, 1))), Vector((0, 0, 1))
            c0, c1, tipm = d * (r0 * 0.5) + zu * z, d * (r0 + Lm * 0.6) + zu * (z - Lm * 0.08), d * (r0 + Lm) + zu * (z - Lm * 0.3)
            rr = 0.011 * Hr + 0.04
            P.loft("Tronc", [[c + zu * (rr * f), c + q * (rr * f * 0.87) - zu * (rr * f * 0.5), c - q * (rr * f * 0.87) - zu * (rr * f * 0.5)] for c, f in ((c0, 1.0), (c1, 0.6))], end=tipm)

    # --- Cœur sombre : étages de jupes irrégulières (large en bas, resserré dessous l'étage suivant) qui bouchent les trous ------
    eco = sp.get("eco", False)  # petit sujet : rameaux moins détaillés, cœur allégé
    cs = max(4, lk["cs"] - (3 if eco else 0))
    nsk = (4, 3, 2)[lod] if eco else (8, 5, 4)[lod]
    rings = []
    ztop = zt - 0.02 * H if not casse else 0.9 * H
    gapc = (ztop - zb) / nsk
    for i in range(nsk):
        f = i / nsk
        a0 = rng.uniform(0, 6.2832)
        for wide in (True, False):
            ring = []
            for j in range(cs):
                a = a0 + 6.2832 * j / cs
                z = zb + i * gapc + ((rng.uniform(-0.22, 0.12) - (0.3 if i == 0 else 0)) * gapc if wide else rng.uniform(0.74, 0.86) * gapc)
                r = lk["core"] * (0.8 if eco else 1.0) * rayon(max(z, zb), a) * (rng.uniform(1.15, 1.5) * (1.0, 1.0, 0.85)[lod] if wide else rng.uniform(0.5, 0.62)) * (1 - 0.5 * f ** 3 if casse else 1) + 0.006 * H
                ring.append(Vector((math.cos(a) * r, math.sin(a) * r, z)))
            rings.append(ring)
    P.loft("Coeur", rings, start=Vector((0, 0, zb + 0.25 * gapc)), end=Vector((0, 0, ztop + (0.02 if casse else 0.05) * H)))

    if lod < 2:  # rameaux intérieurs dans l'ombre : lames sombres qui hérissent le cœur
        vs, fs = P.get("Coeur")
        for i in range(int((56, 22)[lod] * (0.3 if eco else 1.0))):
            a, z = rng.uniform(0, 6.2832), lerp(zb, ztop, rng.random() ** 1.25)
            r, d = lk["core"] * rayon(z, a), Vector((math.cos(a), math.sin(a), 0))
            q, Ls = d.cross(UP), rayon(z, a) * rng.uniform(0.34, 0.52) * (1.0, 1.25)[lod]
            c, bw = d * (r * 0.35) + UP * z, 0.14 * Ls + 0.12
            k0 = len(vs)
            vs.extend([c - q * bw, c + q * bw, c - UP * (bw * 1.3), d * (r * 0.8 + Ls) + UP * (z - Ls * rng.uniform(0.25, 0.6) * (1 - 0.7 * tv(z)))])
            fs.extend([(k0, k0 + 1, k0 + 3), (k0 + 1, k0 + 2, k0 + 3), (k0 + 2, k0, k0 + 3)])

    # --- Verticilles de rameaux ----------------------------------------------------------------------------------------------
    nw = max(3, int(round(sp["nw"] * lk["kw"] * detail ** 0.5)))
    if lod:  # LOD : même nombre de rameaux, mais répartis en hélice serrée (3 par tour) pour ne laisser aucun étage vide
        nw = max(4, int(round(nw * lerp(sp["bb"], sp["bt"], 0.4) * lk["kb"] * detail ** 0.5 / 3)))
    th = (0.34 * k ** 0.5 + 0.06) * (1.0, 1.25, 1.5)[lod]
    rot = rng.uniform(0, 6.28)
    zmax = zt - (0.0 if casse else 0.035 * H)
    for i in range(nw):
        f = i / (nw - 1)
        zc = lerp(zb, zmax, f ** (0.92 if lod == 0 else 1.3))
        t = min(1.0, max(0.0, tv(zc)))
        m = max(3, int(round(lerp(sp["bb"], sp["bt"], t) * lk["kb"] * detail ** 0.5))) if lod == 0 else 3
        rot += 2.39996 + rng.uniform(-0.3, 0.3)
        gap = (zmax - zb) / nw
        kw_ = rng.uniform(0.86, 1.08)
        for j in range(m):
            az = rot + 6.2832 * j / m + rng.uniform(-0.28, 0.28)
            z = zc + rng.uniform(-0.36, 0.36) * gap * (1.0 if lod == 0 else 1.3)
            t = min(1.0, max(0.0, tv(z)))
            L = rayon(z, az) * kw_ * rng.uniform(0.8, 1.12)
            if rng.random() < 0.08:
                L *= rng.uniform(0.55, 0.7)  # rameau court (trouée)
            plat = sp["plat"]
            s0 = lerp(lerp(-0.22, 0.85, t ** 1.25), lerp(-0.04, 0.45, t ** 1.4), plat) + rng.uniform(-0.09, 0.09)
            droop = lerp(0.50, 0.02, t ** 0.75) * sp["droop"] * rng.uniform(0.75, 1.25)
            up = lerp(0.30, 0.10, t) * lerp(1.0, 0.5, plat) * rng.uniform(0.6, 1.3)
            L /= max(0.75, math.sqrt(1 + min(0.0, s0 - droop * 0.5) ** 2) * 0.96)  # la retombée ne rallonge pas la portée
            big = L > 0.5 * R
            W = (lerp(0.19, 0.23, plat) * L + 0.25 * k ** 0.5, lerp(0.24, 0.28, plat) * L + 0.3 * k ** 0.5, lerp(0.30, 0.36, plat) * L + 0.36 * k ** 0.5)[lod] * rng.uniform(0.88, 1.15)
            seg = (2 if eco else 4 if big else 3, 2, 2)[lod]
            nram = ((2 if eco else 4 if big else 3 if L > 0.28 * R else 2), 1, 0)[lod]
            rm = Rameau(Vector((0, 0, z)), az, L * (0.9, 0.93, 1.0)[lod], W, s0, droop, up, rng.uniform(-0.09, 0.09), rng.uniform(-0.2, 0.2), frange=(1.0, 0.9, 0.0)[lod])
            g = "Feuillage" if rng.random() < 0.5 else "Feuillage2"
            add_rameau(P, g, rm, seg, rng, nram, "Feuillage2" if g == "Feuillage" else "Feuillage")
            if rng.random() < sp["snow"] * (0.8 + 0.3 * t) * (1.0, 1.15, 1.3)[lod]:
                add_neige(P, rm, seg, rng, th, rng.random() < 0.6, (5 if seg >= 3 else 4, 4, 3)[lod])

    # --- Flèche (ou chicot de cime cassée) -----------------------------------------------------------------------------------
    if casse:
        rs_ = 0.021 * Hv * 0.62 + 0.1
        n5 = 5
        ring = lambda z, kr, jag=0.0: [Vector((math.cos(6.2832 * j / n5) * rs_ * kr, math.sin(6.2832 * j / n5) * rs_ * kr, z + jag * rng.random())) for j in range(n5)]
        P.loft("Sommet", [ring(0.86 * H, 1.0), ring(0.955 * H, 0.86), ring(0.965 * H, 0.7, 0.035 * H)], end=Vector((rs_ * 0.2, 0, 0.972 * H)))
    else:
        n5 = 5
        ring = lambda z, r: [Vector((math.cos(6.2832 * j / n5) * r, math.sin(6.2832 * j / n5) * r, z)) for j in range(n5)]
        lean = Vector((rng.uniform(-0.01, 0.01) * H, rng.uniform(-0.01, 0.01) * H, 0))
        P.loft("Pointe", [ring(0.855 * H, 0.017 * H + 0.08), [v + lean * 0.4 for v in ring(0.925 * H, 0.008 * H + 0.04)]], end=Vector((0, 0, H)) + lean)
        if lod == 0:
            a0 = rng.uniform(0, 6.28)
            for zr, n_, Lr in ((0.87, 4, 0.04), (0.91, 3, 0.022)) if lod == 0 and not eco else ((0.88, 3, 0.04),):
                for j in range(n_):
                    rm = Rameau(Vector((0, 0, zr * H)) + lean * 0.3, a0 + 6.2832 * j / n_ + rng.uniform(-0.3, 0.3), Lr * H * rng.uniform(0.85, 1.15) + 0.2, (0.007 * H + 0.07) * lk["wide"], rng.uniform(0.45, 0.8), 0.0, 0.35, 0.0, 0.0)
                    add_rameau(P, "Pointe", rm, 2, rng)
                    if rng.random() < sp["snow"]:
                        add_neige(P, rm, 2, rng, th * 0.7, True)
                a0 += 0.9
    return P


def ajuster(P, dims):
    """Met la boîte englobante exactement aux dimensions de l'ancien modèle, centrée sur le tronc (X, Y), pied à z = 0."""
    vs = [v for a, _ in P.p.values() for v in a]
    mn = [min(v[i] for v in vs) for i in range(3)]
    mx = [max(v[i] for v in vs) for i in range(3)]
    for v in vs:
        v.x *= (dims[0] / 2) / (mx[0] if v.x > 0 else -mn[0])
        v.y *= (dims[1] / 2) / (mx[1] if v.y > 0 else -mn[1])
        v.z = max(0.0, v.z) * dims[2] / mx[2]


def generer(nom):
    """Choisit le niveau de détail le plus élevé qui tient dans CIBLE x triangles de l'ancien, puis ajuste la boîte."""
    base = re.sub(r"_LOD\d$", "", nom)
    lod = int(nom[-1]) if nom != base else 0
    dims, budget = ANCIEN[nom]
    d = 1.7
    while True:
        P = construire(base, lod, d)
        if P.tris() <= (CIBLE + 0.02 * lod) * budget or d <= 0.2:
            break
        d -= 0.02
    assert P.tris() <= budget, (nom, P.tris(), budget)
    ajuster(P, dims)
    return P, base


def vider():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def hexlin(h):
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return [x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c] + [1.0]


def couleurs(base):
    sp = ESPECES[base]
    return {"Tronc": BARK, "Sommet": BARK, "Coeur": DARK, "Feuillage": sp["greens"][0], "Feuillage2": sp["greens"][1], "Neige": SNOW, "Pointe": sp["tip"] or "3A6B4E"}


def en_objets(P, base):
    cols = couleurs(base)
    objs = []
    for key in ("Tronc", "Coeur", "Feuillage", "Feuillage2", "Neige", "Pointe", "Sommet"):
        if key not in P.p:
            continue
        vs, fs = P.p[key]
        mk = MAT.get(key, "aiguilles")
        name = "%s__%s" % (key, cols[key]) + ("__" + mk if SUFFIXE_CLE else "")
        me = bpy.data.meshes.new(name)
        me.from_pydata([tuple(v) for v in vs], [], fs)
        for p in me.polygons:
            p.use_smooth = True
        if key in ("Tronc", "Sommet"):  # arête vive utile : pourtour du pied du tronc / de la cassure
            big = max(me.polygons, key=lambda p: len(p.vertices)) if key == "Tronc" else None
            if big is not None and len(big.vertices) > 4:
                ek = set(big.edge_keys)
                for e in me.edges:
                    if e.key in ek:
                        e.use_edge_sharp = True
        # UV de projection en studs (axe dominant de la face, 8 studs par tuile) : inutilisée par le jeu, gardée par parité avec la v2
        uv = me.uv_layers.new(name="UVMap")
        for p in me.polygons:
            n = p.normal
            ax = max(range(3), key=lambda i: abs(n[i]))
            ia, ib = [(1, 2), (0, 2), (0, 1)][ax]
            for li in p.loop_indices:
                co = me.vertices[me.loops[li].vertex_index].co
                uv.data[li].uv = (co[ia] / 8.0, co[ib] / 8.0)
        m = bpy.data.materials.get(mk) or bpy.data.materials.new(mk)
        me.materials.append(m)
        me.update()
        o = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(o)
        objs.append(o)
    return objs


def exporter(nom):
    vider()
    P, base = generer(nom)
    en_objets(P, base)
    os.makedirs(OUT, exist_ok=True)
    bpy.ops.export_scene.fbx(filepath=os.path.join(OUT, nom + ".fbx"), object_types={"MESH"}, mesh_smooth_type="FACE", add_leaf_bones=False, bake_anim=False)
    print("%-22s %5d triangles (ancien %5d)" % (nom, P.tris(), ANCIEN[nom][1]))


# ------------------------------------------------------------------ contrôle ------------------------------------------------
def importer(path, dx=0.0):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.fbx(filepath=path)
    objs = [o for o in bpy.data.objects if o not in before]
    for o in objs:
        o.location.x += dx
    return objs


def mesure(objs):
    bpy.context.view_layer.update()
    mn, mx, tris = [1e9] * 3, [-1e9] * 3, 0
    for o in objs:
        if o.type != "MESH":
            continue
        tris += sum(len(p.vertices) - 2 for p in o.data.polygons)
        for v in o.data.vertices:
            w = o.matrix_world @ v.co
            for i in range(3):
                mn[i], mx[i] = min(mn[i], w[i]), max(mx[i], w[i])
    return mn, mx, tris


def verif():
    motif = re.compile(r"^[A-Za-z0-9]+__[0-9A-F]{6}$")
    ok = True
    print("| Modèle | Triangles ancien → nouveau | Dimensions X×Y×Z ancien → nouveau (studs) | Pièces ancien → nouveau | Origine |")
    print("|---|---|---|---|---|")
    for nom in sorted(ANCIEN, key=lambda n: list(ANCIEN).index(n)):
        vider()
        o1 = importer(os.path.join(OLD, nom + ".fbx"))
        mn1, mx1, t1 = mesure(o1)
        n1 = len([o for o in o1 if o.type == "MESH"])
        vider()
        o2 = importer(os.path.join(OUT, nom + ".fbx"))
        mn2, mx2, t2 = mesure(o2)
        m2 = [o for o in o2 if o.type == "MESH"]
        bad = [o.name for o in o2 if o.type != "MESH" or not motif.match(o.name)]
        lisse = all(p.use_smooth for o in m2 for p in o.data.polygons)
        tr = all(o.parent is None and o.location.length < 1e-5 and max(abs(s - 1) for s in o.scale) < 1e-5 for o in m2)
        d1, d2 = [mx1[i] - mn1[i] for i in range(3)], [mx2[i] - mn2[i] for i in range(3)]
        ecart = max(abs(d2[i] / d1[i] - 1) for i in range(3))
        centre = max(abs(mn2[0] + mx2[0]), abs(mn2[1] + mx2[1])) / 2
        good = t2 <= t1 and ecart <= 0.05 and not bad and lisse and tr and len(m2) <= n1 and abs(mn2[2]) < 1e-3 and centre < 0.01
        ok &= good
        print("| %s | %d → %d (%+.0f %%) | %.2f×%.2f×%.2f → %.2f×%.2f×%.2f | %d → %d | z min %.3f, centre XY %.3f %s |" % (
            nom, t1, t2, 100.0 * (t2 / t1 - 1), d1[0], d1[1], d1[2], d2[0], d2[1], d2[2], n1, len(m2), mn2[2], centre,
            "OK" if good else "ÉCHEC " + str(bad) + (" non lissé" if not lisse else "") + (" transfo" if not tr else "")))
        if nom in ("Tree_Spruce_D", "Tree_Spruce_E"):
            print("|  | pièces : %s | | | |" % ", ".join(sorted(o.name for o in m2)))
    print("RÉSULTAT :", "tout est conforme" if ok else "NON CONFORME")
    return ok


# ------------------------------------------------------------------ rendus --------------------------------------------------
def mat_aplat(hexc, rough=0.92):
    name = "aplat_" + hexc
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = hexlin(hexc)
    bsdf.inputs["Roughness"].default_value = rough
    for k_ in ("Specular IOR Level",):
        if k_ in bsdf.inputs:
            bsdf.inputs[k_].default_value = 0.25
    # une seule face dessinée, comme dans le moteur : les faces vues de dos sont transparentes
    out = next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL")
    geo, tr, mix = nt.nodes.new("ShaderNodeNewGeometry"), nt.nodes.new("ShaderNodeBsdfTransparent"), nt.nodes.new("ShaderNodeMixShader")
    nt.links.new(geo.outputs["Backfacing"], mix.inputs[0])
    nt.links.new(bsdf.outputs[0], mix.inputs[1])
    nt.links.new(tr.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], out.inputs["Surface"])
    return m


def habiller(objs):
    for o in objs:
        if o.type == "MESH":
            parts = o.name.split(".")[0].split("__")
            o.data.materials.clear()
            o.data.materials.append(mat_aplat(parts[1] if len(parts) > 1 and len(parts[1]) == 6 else "888888"))


def scene(res, cible, haut, large, samples=40):
    """Sol de neige, ciel, soleil bas ; caméra à hauteur d'homme cadrée sur une boîte de hauteur `haut` et de largeur `large`."""
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = samples
    sc.cycles.use_denoising = True
    sc.cycles.max_bounces = 4
    sc.render.threads_mode = "FIXED"
    sc.render.threads = 3
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.render.image_settings.file_format = "PNG"
    try:
        sc.view_settings.view_transform = "Standard"
    except Exception:
        pass
    w = bpy.data.worlds.new("ciel")
    sc.world = w
    w.use_nodes = True
    nt = w.node_tree
    bg = next(n for n in nt.nodes if n.type == "BACKGROUND")
    grad, ramp, tc, mp = nt.nodes.new("ShaderNodeTexGradient"), nt.nodes.new("ShaderNodeValToRGB"), nt.nodes.new("ShaderNodeTexCoord"), nt.nodes.new("ShaderNodeMapping")
    mp.inputs["Rotation"].default_value = (0, -math.pi / 2, 0)
    nt.links.new(tc.outputs["Generated"], mp.inputs[0])
    nt.links.new(mp.outputs[0], grad.inputs[0])
    nt.links.new(grad.outputs["Fac"], ramp.inputs[0])
    ramp.color_ramp.elements[0].position, ramp.color_ramp.elements[0].color = 0.0, (0.62, 0.74, 0.92, 1)
    ramp.color_ramp.elements[1].position, ramp.color_ramp.elements[1].color = 0.55, (0.10, 0.27, 0.62, 1)
    nt.links.new(ramp.outputs[0], bg.inputs["Color"])
    bg.inputs["Strength"].default_value = 0.9
    sun = bpy.data.objects.new("soleil", bpy.data.lights.new("soleil", "SUN"))
    sun.data.energy, sun.data.color, sun.data.angle = 4.2, (1.0, 0.86, 0.70), math.radians(1.5)
    sun.rotation_euler = (math.radians(71), 0, math.radians(-128))  # 19 degrés au-dessus de l'horizon, de trois quarts avant gauche
    sc.collection.objects.link(sun)
    bpy.ops.mesh.primitive_plane_add(size=3000)
    sol = bpy.context.active_object
    sol.name = "sol"
    sol.data.materials.append(mat_aplat("EEF3FA", 0.75))
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.lens = 50
    cam.data.sensor_fit = "VERTICAL"
    cam.data.sensor_height = 24
    asp = res[0] / res[1]
    dist = max(haut * 1.18, large * 1.12 / asp) * 50 / 24
    eye = Vector((cible[0] + 0.30 * dist, cible[1] - 0.954 * dist, 0.07 * haut + 1.5))
    look = Vector((cible[0], cible[1], 0.47 * haut))
    cam.location = eye
    cam.rotation_euler = (look - eye).to_track_quat("-Z", "Y").to_euler()
    cam.data.clip_end = 5000
    return sc


def rendre(fichiers, path, res=(640, 800), ecart=0.0, samples=40):
    """Rend un ou plusieurs FBX côte à côte (écart en studs) avec les aplats du suffixe."""
    vider()
    haut, xs = 0.0, []
    for i, f in enumerate(fichiers):
        objs = importer(f, i * ecart)
        habiller(objs)
        mn, mx, _ = mesure(objs)
        haut = max(haut, mx[2])
        xs += [mn[0], mx[0]]
    sc = scene(res, ((min(xs) + max(xs)) / 2, 0, 0), haut, max(xs) - min(xs), samples)
    sc.render.filepath = path
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.render.render(write_still=True)


def planche():
    from PIL import Image, ImageDraw, ImageFont

    tmp = os.path.join(APERCU, "_planche")
    cw, ch = 380, 475
    try:
        font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 17)
        small = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 14)
    except Exception:
        font = small = ImageFont.load_default()
    noms = ("Tree_Spruce_D", "Tree_Fir_A", "Tree_Spruce_E")
    W, top = 6 * cw + 7 * 8, 40
    lodw, lodh = 1500, 560
    sheet = Image.new("RGB", (W, top + ch + 30 + lodh + 34 + 16), (22, 24, 28))
    d = ImageDraw.Draw(sheet)
    d.text((10, 9), "Conifères v3 : ancien modèle (fbx_v2) à gauche, nouveau (fbx_v3) à droite. Rendu Blender hors moteur (aplats du suffixe RRGGBB, sans textures du jeu).", fill=(240, 240, 240), font=font)
    for i, n in enumerate(noms):
        for j, (src, lab) in enumerate(((OLD, "ancien"), (OUT, "nouveau"))):
            p = os.path.join(tmp, "%s_%s.png" % (n, lab))
            rendre([os.path.join(src, n + ".fbx")], p, (cw, ch))
            x = 8 + (2 * i + j) * (cw + 8)
            sheet.paste(Image.open(p).convert("RGB"), (x, top))
            vider()
            _, _, t = mesure(importer(os.path.join(src, n + ".fbx")))
            d.text((x + 4, top + ch + 6), "%s, %s : %d triangles" % (n, lab, t), fill=(225, 225, 225), font=small)
    p = os.path.join(tmp, "lods.png")
    rendre([os.path.join(OUT, "Tree_Spruce_D%s.fbx" % s) for s in ("", "_LOD1", "_LOD2")], p, (lodw, lodh), ecart=19.0)
    y = top + ch + 30
    sheet.paste(Image.open(p).convert("RGB"), ((W - lodw) // 2, y))
    tr = []
    for s in ("", "_LOD1", "_LOD2"):
        vider()
        tr.append(mesure(importer(os.path.join(OUT, "Tree_Spruce_D%s.fbx" % s)))[2])
    d.text(((W - lodw) // 2 + 4, y + lodh + 8), "Nouveau Tree_Spruce_D : LOD0 (%d triangles), LOD1 (%d), LOD2 (%d), de gauche à droite. Rendu Blender hors moteur." % tuple(tr), fill=(225, 225, 225), font=small)
    os.makedirs(os.path.dirname(PLANCHE), exist_ok=True)
    q = 86
    while True:
        sheet.save(PLANCHE, quality=q, optimize=True)
        if os.path.getsize(PLANCHE) <= 500_000 or q <= 40:
            break
        q -= 5
    for f in os.listdir(tmp):
        os.remove(os.path.join(tmp, f))
    os.rmdir(tmp)
    print(PLANCHE, os.path.getsize(PLANCHE), "octets, qualité", q)


if __name__ == "__main__":
    args = sys.argv[1:]
    opts = [a for a in args if a.startswith("--")]
    noms = [a for a in args if not a.startswith("--")]
    for n in noms:
        if n not in ANCIEN:
            sys.exit("modèle inconnu : %s (connus : %s)" % (n, ", ".join(ANCIEN)))
    if "--verif" in opts:
        sys.exit(0 if verif() else 1)
    elif "--planche" in opts:
        planche()
    elif "--apercu" in opts:
        for n in noms or list(ESPECES):
            rendre([os.path.join(OUT, n + ".fbx")], os.path.join(APERCU, n + ".png"))
    else:
        for n in noms or list(ANCIEN):
            exporter(n)
