#!/usr/bin/env python3
"""Retouche de la neige des toits des bâtiments : remplace la dalle blanche uniforme par une neige partielle et irrégulière.

La bibliothèque qui a généré les bâtiments (lib_ski / bld_lib) est absente du dépôt : ce script ne régénère rien, il RETOUCHE les
FBX existants. Pour chaque modèle (pris dans assets/fbx_v2, sinon assets/fbx) :
  1. import du FBX (1 unité = 1 stud, Z en haut, devant = -Y ; toutes les pièces sont à l'origine, sans rotation ni échelle) ;
  2. repérage des pans de toit : faces inclinées tournées vers le haut des pièces non-neige, sur lesquelles repose une « île »
     (composante connexe) de la pièce `Neige__…` ; les autres îles (chapeau de cheminée, terrasse, sol) sont gardées à l'identique ;
  3. chaque île de toit est remplacée par une neige calculée sur le pan : champ de bruit basse fréquence seuillé (couverture
     visée : versant chargé 60 %, versant soufflé 26 %, pan isolé 45 %), bas de pente dégagé par glissement sauf une ou deux
     langues glissées qui débordent en corniche à l'égout, bande nue au faîtage, tour de cheminée fondu, épaisseur variable,
     contour par « marching squares » (bords organiques), rives retombantes, puis décimation au budget de triangles ;
  4. stalactites `Glace__CFE3F2` (cônes, 14 au plus) sous les corniches, LOD0 seulement ;
  5. export dans assets/fbx_v4/<nom>.fbx avec les réglages par défaut de l'exporteur FBX de Blender (ceux des FBX d'origine :
     FBX 7.4, UpAxis Y, UnitScaleFactor 1), lissage par face ; toutes les autres pièces ne sont pas touchées ;
  6. contrôle par réimport : pièces, triangles, boîte englobante, origine, pièces non-neige inchangées, couverture du toit.
Les fichiers `<nom>_LOD1.fbx` / `_LOD2.fbx`, s'ils existent, reçoivent la même neige simplifiée (maille plus large, budget de
triangles = original, pas de glace). Aucun des bâtiments actuels n'a de LOD.

Vent : le vent dominant du jeu vient de l'azimut 290° mais les bâtiments sont tournés dans le monde ; chaque modèle reçoit donc
un versant chargé et un versant soufflé fixes (tirés du nom du modèle), en repère du modèle.

Déterministe : aucun tirage aléatoire, bruit par hachage entier, graines tirées du nom du modèle.
Dépendances : bpy (Blender en module) et ce qu'il embarque (mathutils, bmesh, numpy). La planche (--planche) demande en plus
Pillow, `lune` et assets/src/apercu_realisme.py (matériaux PBR du jeu par le vrai DecorMaterials.resolve).

Usage :
    <python-avec-bpy> assets/src/retouche_neige_toits.py [noms…]        # sans nom : la liste PRIORITAIRES
    <python-avec-bpy> assets/src/retouche_neige_toits.py --controle [noms…]   # recontrôle seul des FBX déjà produits
    <python-avec-bpy> assets/src/retouche_neige_toits.py --planche      # assets/apercu/realisme/toits.jpg (avant / après)
"""
import math
import os
import sys
import zlib
from pathlib import Path

import bpy  # avant bmesh et mathutils (fournis par le module bpy)
import bmesh
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

JEU = Path(__file__).resolve().parents[2]  # jeu-ski/
ASSETS = JEU / "assets"
SORTIE = ASSETS / "fbx_v4"
SOURCES = ("fbx_v2", "fbx")  # du plus récent au plus ancien (fbx_v3 ne contient que des arbres)
PRIORITAIRES = [
    "Chalet_A", "Chalet_B", "Chalet_C", "Hotel_A", "Hotel_B", "Restaurant_Terrasse", "Gondola_StationBottom",
    "Gondola_StationTop", "Lodge_VIP", "Refuge_Sommet", "Mazot_A", "Mazot_B",
    "Shop_Rental", "Office_Pistes", "Ecole_Ski",
]
GLACE = "Glace__CFE3F2"
MAX_GLACE = 14
TRIS_PLUS = 600  # triangles ajoutés au plus en LOD0 (glace comprise)
TOL_BOITE = 0.3  # studs
COUV = {"charge": 0.60, "souffle": 0.26, "isole": 0.45}  # fraction de pan couverte visée
EPAIS = {"charge": 0.95, "souffle": 0.62, "isole": 0.80}  # épaisseur maximale (studs)

# ------------------------------------------------------------------------------------------------------------ bruit déterministe


def _hash(ix, iy, seed):
    h = (ix.astype(np.int64) * 374761393 + iy.astype(np.int64) * 668265263 + int(seed) * 2246822519) & 0xFFFFFFFF
    h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
    h = h ^ (h >> 16)
    return h.astype(np.float64) / 4294967295.0


def bruit(x, y, seed):
    """Bruit de valeur 2D lissé, dans [-1, 1]."""
    x, y = np.asarray(x, float), np.asarray(y, float)
    x0, y0 = np.floor(x), np.floor(y)
    fx, fy = x - x0, y - y0
    fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    x0, y0 = x0.astype(np.int64), y0.astype(np.int64)
    a, b = _hash(x0, y0, seed), _hash(x0 + 1, y0, seed)
    c, d = _hash(x0, y0 + 1, seed), _hash(x0 + 1, y0 + 1, seed)
    return ((a + (b - a) * fx) * (1 - fy) + (c + (d - c) * fx) * fy) * 2 - 1


def lisse(t):
    t = np.clip(t, 0.0, 1.0)
    return t * t * (3 - 2 * t)


# ------------------------------------------------------------------------------------------------------------ lecture des modèles


def source(nom):
    for d in SOURCES:
        p = ASSETS / d / f"{nom}.fbx"
        if p.exists():
            return p
    return None


def importer(chemin):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=str(chemin))
    return sorted((o for o in bpy.context.scene.objects if o.type == "MESH"), key=lambda o: o.name)


def est_neige(o):
    return o.name.startswith("Neige__")


def sommets_monde(o):
    m = np.array(o.matrix_world)
    co = np.empty(len(o.data.vertices) * 3)
    o.data.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    return co @ m[:3, :3].T + m[:3, 3]


def nb_tris(me):
    return sum(len(p.vertices) - 2 for p in me.polygons)


def mesurer(objs):
    """{nom: (sommets, triangles, min, max, position, rotation, échelle)} et boîte, triangles du modèle."""
    pieces, tout = {}, []
    for o in objs:
        co = sommets_monde(o)
        tout.append(co)
        pieces[o.name] = (len(co), nb_tris(o.data), co.min(0), co.max(0), tuple(o.location), tuple(o.rotation_euler), tuple(o.scale))
    tout = np.vstack(tout)
    return pieces, tout.min(0), tout.max(0), sum(p[1] for p in pieces.values())


def iles(me):
    """Composantes connexes : liste de listes d'indices de sommets."""
    n = len(me.vertices)
    parent = list(range(n))

    def find(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a

    for e in me.edges:
        a, b = find(e.vertices[0]), find(e.vertices[1])
        if a != b:
            parent[max(a, b)] = min(a, b)
    groupes = {}
    for v in range(n):
        groupes.setdefault(find(v), []).append(v)
    return [groupes[k] for k in sorted(groupes)]


def pans_de_toit(objs):
    """Faces inclinées tournées vers le haut des pièces non-neige : repère (u horizontal, w montant, n normale) et rectangle."""
    pans = []
    for o in objs:
        if est_neige(o) or o.name.startswith("Glace__"):
            continue
        co = sommets_monde(o)
        for p in o.data.polygons:
            pts = co[list(p.vertices)]
            n = np.zeros(3)
            for k in range(len(pts)):  # normale de Newell
                a, b = pts[k], pts[(k + 1) % len(pts)]
                n += np.cross(a, b)
            aire = np.linalg.norm(n) / 2
            if aire < 12:
                continue
            n = n / np.linalg.norm(n)
            if n[2] < 0:
                continue
            if not (0.30 < n[2] < 0.995):
                continue
            u = np.cross([0, 0, 1.0], n)
            u /= np.linalg.norm(u)
            w = np.cross(n, u)  # montant (w.z > 0)
            pu, pw = pts @ u, pts @ w
            pans.append({
                "piece": o.name, "u": u, "w": w, "n": n, "d": float(pts[0] @ n), "poly": np.stack([pu, pw], 1),
                "u0": pu.min(), "u1": pu.max(), "w0": pw.min(), "w1": pw.max(), "aire": aire,
            })
    return pans


def dans_poly(poly, x, y):
    dedans = np.zeros(np.shape(x), bool)
    for k in range(len(poly)):
        (x0, y0), (x1, y1) = poly[k], poly[(k + 1) % len(poly)]
        if abs(y1 - y0) < 1e-12:
            continue
        coupe = ((y0 > y) != (y1 > y)) & (x < (x1 - x0) * (y - y0) / (y1 - y0) + x0)
        dedans ^= coupe
    return dedans


def ile_sur_pan(co, pan):
    """Hauteur médiane de l'île (sommets monde) au-dessus du pan si elle repose dessus (proche du plan, dans son rectangle), sinon None."""
    h = co @ pan["n"] - pan["d"]
    pu, pw = co @ pan["u"], co @ pan["w"]
    m = 1.6
    dedans = (pu > pan["u0"] - m) & (pu < pan["u1"] + m) & (pw > pan["w0"] - m) & (pw < pan["w1"] + m) & (np.abs(h) < 2.2)
    med = float(np.median(h))
    return med if dedans.mean() >= 0.8 and -0.3 < med < 1.6 else None


def neige_de_toit(objs, pans):
    """Associe chaque île de neige au pan le plus proche sous elle (un pignon parallèle sous le toit est ainsi écarté).
    Renvoie ({indice de pan: [sommets monde des îles]}, {pièce de neige: indices de sommets à retirer})."""
    sur, retrait = {}, {}
    for o in objs:
        if not est_neige(o):
            continue
        co = sommets_monde(o)
        for ile in iles(o.data):
            cand = [(h, k) for k, pan in enumerate(pans) for h in [ile_sur_pan(co[ile], pan)] if h is not None]
            if cand:
                k = min(cand, key=lambda c: abs(c[0]))[1]
                sur.setdefault(k, []).append(co[ile])
                retrait.setdefault(o.name, set()).update(ile)
    return sur, retrait


def arbre(objs):
    """BVH de toutes les pièces non-neige (occlusion : cheminée, toit traversant, tour)."""
    verts, polys, base = [], [], 0
    for o in objs:
        if est_neige(o) or o.name.startswith("Glace__"):
            continue
        co = sommets_monde(o)
        verts.extend(map(tuple, co))
        polys.extend([tuple(base + v for v in p.vertices) for p in o.data.polygons])
        base += len(co)
    return BVHTree.FromPolygons(verts, polys)


def point(pan, u, w, h=0.0):
    return pan["u"] * u + pan["w"] * w + pan["n"] * (pan["d"] + h)


def occulte(pan, bvh, U, W):
    """Nœuds du pan recouverts par une autre pièce (rayon vertical depuis le pan) ou hors du polygone de la face."""
    occ = np.zeros((len(U), len(W)), bool)
    haut = Vector((0, 0, 1))
    for i, u in enumerate(U):
        for j, w in enumerate(W):
            p = point(pan, u, w, 0.08)
            occ[i, j] = bvh.ray_cast(Vector(p), haut, 80.0)[0] is not None
    uu, ww = np.meshgrid(U, W, indexing="ij")
    e = 1e-4
    hors = ~dans_poly(pan["poly"], np.clip(uu, pan["u0"] + e, pan["u1"] - e), np.clip(ww, pan["w0"] + e, pan["w1"] - e))
    return occ | hors


# ------------------------------------------------------------------------------------------------------------ champ de neige


def champ(pan, bvh, maille, role, graine, besoin, debord):
    """Champ f (> 0 : neige) et épaisseur T sur la grille du pan. `besoin` : débords imposés par la boîte englobante."""
    L, S = pan["u1"] - pan["u0"], pan["w1"] - pan["w0"]
    nu, nw = max(4, int(round(L / maille)) + 1), max(4, int(round(S / maille)) + 1)
    U, W = np.linspace(pan["u0"], pan["u1"], nu), np.linspace(pan["w0"], pan["w1"], nw)
    occ = occulte(pan, bvh, U, W)
    uu, ww = np.meshgrid(U, W, indexing="ij")
    wr = ww - pan["w0"]  # distance à l'égout le long de la pente
    # distance au plus proche nœud occulté (fonte autour des cheminées, pas de neige contre un toit traversant)
    dist = np.full(uu.shape, 1e9)
    if occ.any():
        ou, ow = uu[occ], ww[occ]
        for k in range(0, len(ou), 256):
            d = np.sqrt((uu[..., None] - ou[k : k + 256]) ** 2 + (ww[..., None] - ow[k : k + 256]) ** 2).min(-1)
            dist = np.minimum(dist, d)
    # plaques allongées le long des rangs de couverture (la neige part par bandes), contours déformés par un second bruit
    du_, dw_ = 1.6 * bruit(uu / 5.0, ww / 5.0, graine + 11), 1.1 * bruit(uu / 5.0, ww / 5.0, graine + 12)
    ud, wd = uu + du_, ww + dw_
    g = 0.85 * bruit(ud / 12.0, wd / 5.5, graine) + 0.45 * bruit(ud / 4.6, wd / 2.7, graine + 1) + 0.20 * bruit(uu / 1.7, ww / 1.5, graine + 2)
    egout = np.clip((0.17 + 0.09 * bruit(uu / 5.0, 0 * uu, graine + 3)) * S, 1.3, 0.4 * S)
    g -= 1.9 * (1 - lisse(wr / egout))  # bas de pente dégagé par glissement
    faite = np.clip(1.7 + 1.1 * bruit(uu / 6.0, 0 * uu, graine + 4), 0.8, 0.3 * S)
    g -= 2.2 * (1 - lisse((S - wr) / faite))  # bande nue au faîtage
    g -= 2.4 * np.exp(-dist / 1.1)  # fonte autour de ce qui traverse le toit
    if role == "souffle":
        g += 0.45 * (1 - wr / S)  # ce qui reste sur le versant soufflé se tient plutôt en bas
    valide = ~occ
    if not valide.any():
        return None
    f = g - np.quantile(g[valide], 1 - COUV[role])
    T = EPAIS[role] * (0.72 + 0.28 * bruit(uu / 6.0, ww / 6.0, graine + 5)) * (1 - np.exp(-np.maximum(f, 0) / 0.16))
    # langues glissées à l'égout (corniches) : une ou deux par pan, hors zones occultées
    langues, libre = [], valide[:, : max(2, int(3.0 / maille) + 1)].all(1)
    for k in range(1 if L < 26 else 2):
        cible = pan["u0"] + L * ((0.30, 0.72)[k] if L >= 26 else 0.42) + 2.0 * bruit(np.float64(k * 7.3), np.float64(0.5), graine + 6)
        cand = [i for i in range(nu) if libre[i] and 3.0 < U[i] - pan["u0"] < L - 3.0]
        if not cand:
            continue
        uc = U[min(cand, key=lambda i: abs(U[i] - cible))]
        a = float(np.clip(0.14 * L, 2.4, 5.5)) * (1.0 + 0.2 * bruit(np.float64(k * 3.1), np.float64(1.5), graine + 7))
        b = float(np.clip(0.17 * S, 1.9, 3.2))
        blob = 1 - ((uu - uc) / a) ** 2 - (wr / b) ** 2 + 0.40 * bruit(uu / 2.1, ww / 1.6, graine + 8)
        f = np.where(valide, np.maximum(f, blob), f)
        T = np.maximum(T, (EPAIS[role] * 0.55 + 0.42) * (1 - np.exp(-np.maximum(blob, 0) / 0.3)))
        langues.append((uc, a))
    # congère de faîtage si la hauteur du modèle dépendait de la neige du faîte (mazots sans cheminée)
    if besoin.get("faite", 0) > 0 and role != "souffle":
        uc, a, b = pan["u0"] + L * 0.56, max(2.6, 0.2 * L), max(2.4, 0.3 * S)
        blob = 1 - ((uu - uc) / a) ** 2 - ((S - wr) / b) ** 2
        f = np.where(valide, np.maximum(f, blob), f)
        T = np.maximum(T, besoin["faite"] * np.sqrt(np.clip(blob * 1.6, 0, 1)))
    f = np.where(valide, f, np.minimum(f, -0.6))
    # retire les miettes (moins de 5 nœuds)
    dedans, vu = f > 0, np.zeros(f.shape, bool)
    for i in range(nu):
        for j in range(nw):
            if dedans[i, j] and not vu[i, j]:
                pile, comp = [(i, j)], []
                vu[i, j] = True
                while pile:
                    a_, b_ = pile.pop()
                    comp.append((a_, b_))
                    for da, db in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                        x, y = a_ + da, b_ + db
                        if 0 <= x < nu and 0 <= y < nw and dedans[x, y] and not vu[x, y]:
                            vu[x, y] = True
                            pile.append((x, y))
                if len(comp) < 5:
                    for a_, b_ in comp:
                        f[a_, b_] = -0.1
    # bouche les trous d'épingle (moins de 4 nœuds nus entourés de neige)
    nus, vu = (f <= 0) & valide, np.zeros(f.shape, bool)
    for i in range(nu):
        for j in range(nw):
            if nus[i, j] and not vu[i, j]:
                pile, comp, bord = [(i, j)], [], False
                vu[i, j] = True
                while pile:
                    a_, b_ = pile.pop()
                    comp.append((a_, b_))
                    for da, db in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                        x, y = a_ + da, b_ + db
                        if not (0 <= x < nu and 0 <= y < nw) or not valide[x, y]:
                            bord = True
                        elif nus[x, y] and not vu[x, y]:
                            vu[x, y] = True
                            pile.append((x, y))
                if len(comp) < 4 and not bord:
                    for a_, b_ in comp:
                        f[a_, b_] = 0.2
    T = np.where(f > 0, np.maximum(T, 0.14), 0.0)
    nh = math.hypot(pan["n"][0], pan["n"][1])
    T[:, 0] = np.minimum(T[:, 0], max(0.2, (debord - 0.15) / nh))  # la neige posée à l'égout ne dépasse pas la corniche
    return U, W, f, T, langues, valide


# ------------------------------------------------------------------------------------------------------------ maillage


def mailler(pan, U, W, f, T, debord, simple=False):
    """Maillage de la neige d'un pan : dessus (marching squares, contour enfoncé de 0,06 sous la couverture) et rives retombantes.
    Renvoie (sommets monde, faces)."""
    nu, nw = len(U), len(W)
    verts, index, info, faces = [], {}, [], []
    pente = math.atan2(math.hypot(pan["n"][0], pan["n"][1]), pan["n"][2])
    wh = np.array([pan["w"][0], pan["w"][1], 0.0])
    wh /= np.linalg.norm(wh)  # horizontale vers le faîte
    Z = np.array([0, 0, 1.0])

    def sommet(cle, u, w, h, bu, bw):
        if cle not in index:
            index[cle] = len(verts)
            verts.append(point(pan, u, w, h))
            info.append((u, w, h, bu, bw))
        return index[cle]

    def noeud(i, j):
        return sommet(("n", i, j), U[i], W[j], T[i, j], -1 if i == 0 else (1 if i == nu - 1 else 0), -1 if j == 0 else (1 if j == nw - 1 else 0))

    def croisement(i, j, i2, j2):
        if (i2, j2) < (i, j):
            i, j, i2, j2 = i2, j2, i, j
        t = float(np.clip(f[i, j] / (f[i, j] - f[i2, j2]), 0.2, 0.8))
        bu = (-1 if i == 0 else (1 if i == nu - 1 else 0)) if i == i2 else 0
        bw = (-1 if j == 0 else (1 if j == nw - 1 else 0)) if j == j2 else 0
        return sommet(("c", i, j, i2, j2), U[i] + (U[i2] - U[i]) * t, W[j] + (W[j2] - W[j]) * t, -0.06, bu, bw)

    for i in range(nu - 1):
        for j in range(nw - 1):
            coins = [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)]
            d = [f[c] > 0 for c in coins]
            if not any(d):
                continue
            poly = []
            for k in range(4):
                a, b = coins[k], coins[(k + 1) % 4]
                if d[k]:
                    poly.append(noeud(*a))
                if d[k] != d[(k + 1) % 4]:
                    poly.append(croisement(*a, *b))
            if len(poly) >= 3:
                faces.append(poly)

    # rives : arêtes du dessus posées sur un bord du rectangle
    rangs = {}

    def rive(v, genre, k):
        u, w, h, bu, bw = info[v]
        if h <= 0:
            return v
        cle = ("r", v, genre, k)
        if cle not in index:
            base = point(pan, u, w, 0.0)
            if genre == "egout":
                # corniche : (avancée horizontale a, hauteur b) depuis le bord du toit ; ne dépasse jamais `debord`
                tp, hn = math.tan(pente), h * math.sin(pente)
                ov = max(debord * min(1.0, h / 0.4), hn + 0.05)
                a1 = hn + 0.55 * (ov - hn)
                prof = [(a1, 0.8 * h * math.cos(pente) - 0.7 * a1 * tp), (ov, -ov * tp - 0.16 + 0.1 * h), (0.03, -0.45)][k]
                p = base - wh * prof[0] + Z * prof[1]
            elif genre == "faite":
                p = [base + wh * 0.16 + pan["n"] * 0.45 * h, base + wh * 0.32 - Z * (0.32 * math.tan(pente) + 0.1)][k]
            else:  # pignon (rive latérale), sens = signe de bu
                s = min(1.0, h / 0.3)
                p = [base + pan["u"] * bu * 0.2 * s + pan["n"] * 0.35 * h, base - pan["n"] * 0.3][k]
            index[cle] = len(verts)
            verts.append(p)
            info.append((u, w, 0.0, 0, 0))
        return index[cle]

    for poly in list(faces):
        for k in range(len(poly)):
            a, b = poly[k], poly[(k + 1) % len(poly)]
            ia, ib = info[a], info[b]
            if ia[4] == -1 and ib[4] == -1:
                genre, n = "egout", 3
            elif ia[4] == 1 and ib[4] == 1:
                genre, n = "faite", 2
            elif ia[3] != 0 and ia[3] == ib[3]:
                genre, n = "pignon", 2
            else:
                continue
            if simple and genre == "pignon":
                continue
            pa, pb = a, b
            for r in range(n):
                qa, qb = rive(a, genre, r), rive(b, genre, r)
                quad = [pb, pa, qa, qb]
                quad = [v for m, v in enumerate(quad) if v not in quad[:m]]
                if len(quad) >= 3:
                    faces.append(quad)
                pa, pb = qa, qb
    return verts, faces


def vers_mesh(nom, verts, faces):
    me = bpy.data.meshes.new(nom)
    me.from_pydata([tuple(v) for v in verts], [], faces)
    me.update()
    return me


def decimer(me, cible):
    """Triangule puis réduit par effondrement d'arêtes jusqu'à `cible` triangles au plus."""
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bm.to_mesh(me)
    bm.free()
    if len(me.polygons) <= cible:
        return me
    ob = bpy.data.objects.new("_tmp_neige", me)
    bpy.context.scene.collection.objects.link(ob)
    ratio = cible / len(me.polygons)
    for _ in range(30):  # grands toits : le plafond peut demander plus de passes
        mod = ob.modifiers.new("d", "DECIMATE")
        mod.decimate_type, mod.ratio = "COLLAPSE", ratio
        res = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
        ob.modifiers.remove(mod)
        if len(res.polygons) <= cible:
            break
        bpy.data.meshes.remove(res)
        ratio *= 0.96
    bpy.data.objects.remove(ob)
    return res


def cones_de_glace(pans_langues, graine, debords):
    """Stalactites sous les corniches : cônes à 5 pans, pointe en bas. Renvoie (sommets, faces)."""
    places = []
    for k, (pan, langues) in enumerate(pans_langues):
        pente = math.atan2(math.hypot(pan["n"][0], pan["n"][1]), pan["n"][2])
        ov = debords[k] / math.cos(pente)
        for (uc, a) in langues:
            for m in range(4):
                du = (m - 1.5) * 0.62 * a / 2.0 + 0.22 * bruit(np.float64(m * 2.7 + uc), np.float64(3.3), graine + 9)
                rel = 1 - (du / a) ** 2
                haut = point(pan, uc + du, pan["w0"], 0.0) - pan["w"] * (0.72 * ov * rel) - np.array([0, 0, 0.2])
                lon = 0.7 + 0.75 * (0.5 + 0.5 * bruit(np.float64(m * 5.1 + uc), np.float64(7.7), graine + 10)) + (0.5 if m in (1, 2) else 0.0)
                lon *= min(1.0, (pan["w1"] - pan["w0"]) / 14.0)  # plus courtes sur les petits toits
                places.append((haut, lon, 0.10 + 0.045 * lon))
    # répartition équitable entre les langues si plus de MAX_GLACE
    if len(places) > MAX_GLACE:
        pas = len(places) / MAX_GLACE
        places = [places[int(i * pas)] for i in range(MAX_GLACE)]
    verts, faces = [], []
    for haut, lon, r in places:
        b = len(verts)
        for s in range(5):
            ang = 2 * math.pi * s / 5
            verts.append(haut + np.array([r * math.cos(ang), r * math.sin(ang), 0.0]))
        verts.append(haut - np.array([0, 0, lon]))
        for s in range(5):
            faces.append([b + (s + 1) % 5, b + s, b + 5])
    return verts, faces


# ------------------------------------------------------------------------------------------------------------ retouche d'un modèle


def retoucher(fichier, sortie, lod=0, journal=print):
    """Retouche un FBX (modèle ou LOD) et l'écrit dans `sortie`. Renvoie False si rien à faire."""
    nom = fichier.stem
    base = nom.split("_LOD")[0]
    objs = importer(fichier)
    neiges = [o for o in objs if est_neige(o)]
    if not neiges:
        journal(f"   {nom} : aucune pièce Neige__, modèle non traité")
        return False
    _, bmin0, bmax0, _ = mesurer(objs)
    pans = pans_de_toit(objs)
    bvh = arbre(objs)
    # îles de neige posées sur un pan de toit
    pans_utiles, retrait = neige_de_toit(objs, pans)
    tris_retires = sum(len(p.vertices) - 2 for o in neiges if o.name in retrait for p in o.data.polygons if p.vertices[0] in retrait[o.name])
    if not pans_utiles:
        journal(f"   {nom} : aucune île de neige sur un pan de toit, modèle non traité")
        return False
    # boîte du modèle sans la neige de toit : ce que la nouvelle neige doit encore atteindre
    reste = [sommets_monde(o) for o in objs if not est_neige(o)]
    for o in neiges:
        co = sommets_monde(o)
        garde = [v for v in range(len(co)) if v not in retrait.get(o.name, ())]
        if garde:
            reste.append(co[garde])
    reste = np.vstack(reste)
    rmin, rmax = reste.min(0), reste.max(0)
    # rôle de chaque pan : versant chargé (sous le vent) ou soufflé, fixe par modèle
    graine = zlib.crc32(base.encode()) % 100000
    sous_le_vent = np.array([0.35, 1.0 if graine % 2 == 0 else -1.0, 0.0])
    inclines = [k for k in pans_utiles]
    ids = sorted(inclines, key=lambda k: -pans[k]["aire"])
    aire_tot = sum(pans[k]["aire"] for k in ids)
    budget = tris_retires + (TRIS_PLUS - MAX_GLACE * 5 - 6 if lod == 0 else 0) - 2
    maille = float(np.clip(math.sqrt(aire_tot * 0.45 * 2 / max(budget, 60)) * (0.62 if lod == 0 else 0.9), 0.75, 3.0))
    verts, faces, pl, debords = [], [], [], []
    for k in ids:
        pan = pans[k]
        co = np.vstack(pans_utiles[k])
        # un pan est « isolé » s'il n'a pas de pan opposé parmi les pans enneigés (appentis, toit à un pan)
        opp = [j for j in ids if j != k and pans[j]["n"][:2] @ pan["n"][:2] < -0.2 and abs(pans[j]["aire"] - pan["aire"]) < 0.5 * pan["aire"]]
        role = "isole" if not opp else ("charge" if pan["n"] @ sous_le_vent > 0 else "souffle")
        # débord de corniche : celui de la neige d'origine au-delà de l'égout (tient la boîte englobante en plan)
        hd = -np.array([pan["w"][0], pan["w"][1], 0.0])
        hd /= np.linalg.norm(hd)
        bord = float((point(pan, pan["u0"], pan["w0"]) @ hd))
        debord = float(np.clip((co @ hd).max() - bord, 0.35, 1.2))
        besoin = {}
        sommet_toit = point(pan, pan["u0"], pan["w1"])[2]
        if bmax0[2] - rmax[2] > 0.2 and co[:, 2].max() > bmax0[2] - 0.05:
            besoin["faite"] = float(np.clip((bmax0[2] - 0.05 - sommet_toit) / pan["n"][2] / 0.72, 0.3, 1.6))
        res = champ(pan, bvh, maille, role, graine + 31 * len(pl), besoin, debord)
        if res is None:
            continue
        U, W, f, T, langues, _ = res
        v, fa = mailler(pan, U, W, f, T, debord, simple=lod > 0)
        faces.extend([[len(verts) + i for i in poly] for poly in fa])
        verts.extend(v)
        pl.append((pan, langues))
        debords.append(debord)
    neuf = decimer(vers_mesh("_neige_neuve", verts, faces), budget)
    # remplace les îles de toit dans la pièce de neige (les autres îles restent telles quelles, normales comprises)
    hote = max(retrait, key=lambda n_: len(retrait[n_]))
    for o in neiges:
        if o.name not in retrait:
            continue
        me = o.data
        normales = {}
        for p in me.polygons:  # normales d'origine des coins gardés
            c = tuple(round(x, 3) for x in p.center)
            for li in p.loop_indices:
                normales[(c, tuple(round(x, 3) for x in me.vertices[me.loops[li].vertex_index].co))] = tuple(me.corner_normals[li].vector)
        bm = bmesh.new()
        bm.from_mesh(me)
        bm.verts.ensure_lookup_table()
        bmesh.ops.delete(bm, geom=[bm.verts[i] for i in sorted(retrait[o.name])], context="VERTS")
        if o.name == hote:
            inv = np.array(o.matrix_world.inverted())
            for v in neuf.vertices:
                v.co = Vector(inv[:3, :3] @ np.array(v.co) + inv[:3, 3])
            bm.from_mesh(neuf)
        for fc in bm.faces:
            fc.smooth = True
        bm.to_mesh(me)
        bm.free()
        me.update()
        perso = []
        for p in me.polygons:
            c = tuple(round(x, 3) for x in p.center)
            for li in p.loop_indices:
                perso.append(normales.get((c, tuple(round(x, 3) for x in me.vertices[me.loops[li].vertex_index].co)), (0.0, 0.0, 0.0)))
        me.normals_split_custom_set(perso)  # (0,0,0) : normale lissée calculée
        me.update()
    bpy.data.meshes.remove(neuf)
    # glace
    if lod == 0:
        gv, gf = cones_de_glace(pl, graine, debords)
        if gv:
            gm = vers_mesh(GLACE, gv, gf)
            for p in gm.polygons:
                p.use_smooth = True
            mat = bpy.data.materials.new("glace")
            mat.diffuse_color = (0.81, 0.89, 0.95, 1.0)
            gm.materials.append(mat)
            go = bpy.data.objects.new(GLACE, gm)
            bpy.context.scene.collection.objects.link(go)
    sortie.mkdir(parents=True, exist_ok=True)
    for o in bpy.context.scene.objects:
        o.select_set(o.type == "MESH")
    bpy.ops.export_scene.fbx(filepath=str(sortie / f"{nom}.fbx"), object_types={"MESH"}, mesh_smooth_type="FACE", add_leaf_bones=False, bake_anim=False)
    return True


# ------------------------------------------------------------------------------------------------------------ contrôle par réimport


def couverture(objs, pans_ref, bvh_ref):
    """Fraction des pans de toit enneigés d'origine couverte par la neige de `objs` (rayons tirés vers le toit, pas de 0,5)."""
    verts, polys, base = [], [], 0
    for o in objs:
        if est_neige(o):
            co = sommets_monde(o)
            verts.extend(map(tuple, co))
            polys.extend([tuple(base + v for v in p.vertices) for p in o.data.polygons])
            base += len(co)
    neige = BVHTree.FromPolygons(verts, polys)
    tot = couv = 0
    for pan in pans_ref:
        U = np.arange(pan["u0"] + 0.25, pan["u1"], 0.5)
        W = np.arange(pan["w0"] + 0.25, pan["w1"], 0.5)
        occ = occulte(pan, bvh_ref, U, W)
        for i, u in enumerate(U):
            for j, w in enumerate(W):
                if occ[i, j]:
                    continue
                tot += 1
                if neige.ray_cast(Vector(point(pan, u, w, 3.0)), Vector(-pan["n"]), 3.04)[0] is not None:
                    couv += 1
    return couv / max(tot, 1)


def reglages_fbx(chemin):
    """(UpAxis, FrontAxis, CoordAxis, UnitScaleFactor) lus dans l'en-tête du FBX."""
    from io_scene_fbx import parse_fbx

    racine, _ = parse_fbx.parse(str(chemin))
    out = {}
    for e in racine.elems:
        if e.id == b"GlobalSettings":
            for p70 in e.elems:
                if p70.id == b"Properties70":
                    for p in p70.elems:
                        cle = p.props[0].decode()
                        if cle in ("UpAxis", "FrontAxis", "CoordAxis", "UnitScaleFactor"):
                            out[cle] = p.props[4]
    return tuple(out.get(k) for k in ("UpAxis", "FrontAxis", "CoordAxis", "UnitScaleFactor"))


def controler(fichier, produit, lod=0, journal=print):
    """Compare le FBX produit à l'original, par réimport. Renvoie (ligne de tableau, liste d'anomalies)."""
    o0 = importer(fichier)
    p0, bmin0, bmax0, t0 = mesurer(o0)
    pans = pans_de_toit(o0)
    pans = [pans[k] for k in sorted(neige_de_toit(o0, pans)[0])]
    bvh = arbre(o0)
    c0 = couverture(o0, pans, bvh)
    o1 = importer(produit)
    p1, bmin1, bmax1, t1 = mesurer(o1)
    c1 = couverture(o1, pans, bvh)
    pb = []
    for n, a in p0.items():
        if n not in p1:
            pb.append(f"pièce disparue : {n}")
            continue
        b = p1[n]
        if n.startswith("Neige__"):
            continue
        if a[0] != b[0] or a[1] != b[1] or np.abs(a[2] - b[2]).max() > 1e-3 or np.abs(a[3] - b[3]).max() > 1e-3:
            pb.append(f"pièce modifiée : {n} ({a[0]} s/{a[1]} t -> {b[0]} s/{b[1]} t)")
    for n, b in p1.items():
        if n not in p0 and n != GLACE:
            pb.append(f"pièce inattendue : {n}")
        if max(abs(x) for x in b[4]) > 1e-5 or max(abs(x) for x in b[5]) > 1e-5 or max(abs(x - 1) for x in b[6]) > 1e-5:
            pb.append(f"origine ou transformation non nulle : {n} {b[4]} {b[5]} {b[6]}")
    if len(p1) > len(p0) + (1 if lod == 0 else 0):
        pb.append(f"trop de pièces : {len(p0)} -> {len(p1)}")
    if t1 > t0 + (TRIS_PLUS if lod == 0 else 0):
        pb.append(f"trop de triangles : {t0} -> {t1}")
    ecart = max(np.abs(bmin1 - bmin0).max(), np.abs(bmax1 - bmax0).max())
    if ecart > TOL_BOITE:
        pb.append(f"boîte englobante hors tolérance : écart {ecart:.2f}")
    if GLACE in p1 and (lod > 0 or p1[GLACE][1] > MAX_GLACE * 5):
        pb.append("glace hors règle")
    r0, r1 = reglages_fbx(fichier), reglages_fbx(produit)
    if r0 != r1:
        pb.append(f"réglages FBX différents : {r0} -> {r1}")
    lisses = all(p.use_smooth for o in o1 if est_neige(o) or o.name == GLACE for p in o.data.polygons)
    if not lisses:
        pb.append("faces de neige non lissées")
    tn0 = sum(v[1] for n, v in p0.items() if n.startswith("Neige__"))
    tn1 = sum(v[1] for n, v in p1.items() if n.startswith("Neige__"))
    dim = lambda a, b: "×".join(f"{x:.2f}" for x in (b - a))
    journal(f"== {produit.stem}  (source assets/{fichier.parent.name})")
    journal(f"   pièces {len(p0)} -> {len(p1)} | triangles {t0} -> {t1} (neige {tn0} -> {tn1}, glace {p1.get(GLACE, (0, 0))[1]})")
    journal(f"   boîte {dim(bmin0, bmax0)} -> {dim(bmin1, bmax1)} | min {np.round(bmin0, 2)} -> {np.round(bmin1, 2)} | max {np.round(bmax0, 2)} -> {np.round(bmax1, 2)} | écart max {ecart:.3f}")
    journal(f"   origine : toutes les pièces en (0,0,0), rotation 0, échelle 1 : {'oui' if not any('origine' in x for x in pb) else 'NON'} | FBX {r1}")
    journal(f"   pièces non-neige identiques (sommets, triangles, boîte) : {sum(1 for n in p0 if not n.startswith('Neige__'))} contrôlées, {sum(1 for x in pb if 'modifiée' in x or 'disparue' in x)} écart(s)")
    journal(f"   couverture de neige du toit : {c0 * 100:.0f} % -> {c1 * 100:.0f} %  (toit à nu : {100 - c1 * 100:.0f} %)")
    for x in pb:
        journal("   !! " + x)
    ligne = f"| {produit.stem} | {fichier.parent.name} | {len(p0)} → {len(p1)} | {t0} → {t1} | {dim(bmin0, bmax0)} → {dim(bmin1, bmax1)} (écart {ecart:.2f}) | {c0 * 100:.0f} → {c1 * 100:.0f} % | {'OK' if not pb else '; '.join(pb)} |"
    return ligne, pb


# ------------------------------------------------------------------------------------------------------------ planche avant / après


def planche(samples=48):
    """assets/apercu/realisme/toits.jpg : FBX d'origine / FBX retouché, matériaux PBR du jeu, même cadrage, même lumière."""
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    import tempfile

    import apercu_realisme as ar
    from PIL import Image, ImageDraw

    modeles = [("Chalet_A", "Chalet en rondins"), ("Hotel_A", "Hôtel"), ("Gondola_StationBottom", "Gare de télécabine (aval)"), ("Mazot_A", "Mazot")]
    w, h = 800, 520
    lignes = []
    with tempfile.TemporaryDirectory() as tmp:
        for nom, titre in modeles:
            src, neuf = source(nom), SORTIE / f"{nom}.fbx"
            images, cadre = [], None
            for phase, chemin in (("avant", src), ("apres", neuf)):
                scene, cam, sol = ar.setup_scene(samples)
                scene.view_settings.exposure = -0.45  # la neige au soleil ne sature plus (même réglage avant et après)
                avant = set(scene.objects)
                bpy.ops.import_scene.fbx(filepath=str(chemin))
                objs = [o for o in scene.objects if o not in avant and o.type == "MESH"]
                parts = {o: ar.game_part_name(o.name) for o in objs}
                looks, variants = ar.resolve_all(sorted({(nom, p) for p in parts.values()}))
                for o in objs:
                    o.data.materials.clear()
                    o.data.materials.append(ar.mat_after(looks[(nom, parts[o])], ar.name_color(parts[o]), variants))
                if cadre is None:  # cadrage calculé sur l'original, réutilisé tel quel pour l'après
                    coins = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
                    zmin, zmax = min(c.z for c in coins), max(c.z for c in coins)
                    cadre = [Vector((c.x, c.y, max(c.z, zmin + 0.30 * (zmax - zmin)))) for c in coins]
                sol.location.z = 0.0
                scene.render.resolution_x, scene.render.resolution_y, scene.render.resolution_percentage = w, h, 100
                vue = Vector((0.55, 1.0, -0.62)).normalized()  # plongeante : on regarde le toit
                cam.rotation_euler = (-vue).to_track_quat("Z", "Y").to_euler()
                bpy.context.view_layer.update()
                loc, _ = cam.camera_fit_coords(bpy.context.evaluated_depsgraph_get(), [x for p in cadre for x in p])
                centre = sum(cadre, Vector()) / len(cadre)
                cam.location = centre + (Vector(loc) - centre) * 1.05
                scene.render.filepath = str(Path(tmp) / f"{nom}_{phase}.png")
                bpy.ops.render.render(write_still=True)
                images.append(Image.open(scene.render.filepath).convert("RGB"))
            lignes.append((f"{titre} : {nom}", f"(assets/{src.parent.name} → assets/fbx_v4)", images))
    M, GAP, BAND, HEAD, LAB = 12, 10, 38, 44, 30
    Wt, Ht = 2 * w + GAP + 2 * M, BAND + HEAD + len(lignes) * (h + LAB) + M
    sh = Image.new("RGB", (Wt, Ht), (22, 24, 28))
    d = ImageDraw.Draw(sh)
    d.rectangle([0, 0, Wt, BAND], fill=(196, 120, 20))
    d.text((Wt // 2, BAND // 2), ar.BANDEAU, font=ar.font(21, True), fill=(255, 255, 255), anchor="mm")
    d.text((M, BAND + 5), "Neige des toits : dalle d'origine / neige retouchée (retouche_neige_toits.py)", font=ar.font(17, True), fill=(235, 238, 242))
    d.text((M, BAND + 26), "Les deux colonnes : matériaux PBR du jeu (DecorMaterials.resolve), même cadrage, même lumière. AVANT = FBX d'origine, APRÈS = assets/fbx_v4.", font=ar.font(13), fill=(170, 176, 186))
    y = BAND + HEAD
    for titre, detail, images in lignes:
        d.text((M, y + 6), titre, font=ar.font(15, True), fill=(255, 255, 255))
        d.text((M + d.textlength(titre + "  ", font=ar.font(15, True)), y + 8), detail, font=ar.font(13), fill=(170, 176, 186))
        y += LAB
        for k, (img, tag) in enumerate(zip(images, ("AVANT", "APRÈS"))):
            x = M + k * (w + GAP)
            sh.paste(img, (x, y))
            tw = d.textlength(tag, font=ar.font(15, True))
            d.rectangle([x + 8, y + 8, x + 22 + tw, y + 34], fill=(0, 0, 0))
            d.text((x + 15, y + 12), tag, font=ar.font(15, True), fill=(255, 210, 120) if k == 0 else (150, 230, 170))
        y += h
    out = ASSETS / "apercu" / "realisme" / "toits.jpg"
    q, ech = 84, 1.0
    while True:
        im = sh if ech == 1.0 else sh.resize((int(Wt * ech), int(Ht * ech)), Image.LANCZOS)
        im.save(out, "JPEG", quality=q, optimize=True, progressive=True, subsampling=2)
        if out.stat().st_size <= 590_000 or (q <= 60 and ech <= 0.6):
            break
        if q > 60:
            q -= 4
        else:
            ech -= 0.08
    print(f">> {out} : {im.size[0]}x{im.size[1]} px, qualité {q}, {out.stat().st_size / 1000:.0f} ko")


# ------------------------------------------------------------------------------------------------------------ programme


def main():
    args = sys.argv[1:]
    if "--planche" in args:
        return planche()
    seul_controle = "--controle" in args
    sortie = SORTIE
    if "--sortie" in args:  # essais : écrire ailleurs que dans assets/fbx_v4
        sortie = Path(args[args.index("--sortie") + 1])
        del args[args.index("--sortie") : args.index("--sortie") + 2]
    noms = [a for a in args if not a.startswith("--")] or PRIORITAIRES
    lignes, absents, anomalies = [], [], 0
    lignes_txt = []
    for nom in noms:
        src = source(nom)
        if src is None:
            absents.append(nom)
            continue
        for lod, fichier in enumerate([src] + [src.with_name(f"{nom}_LOD{k}.fbx") for k in (1, 2)]):
            if not fichier.exists():
                continue
            if not seul_controle and not retoucher(fichier, sortie, lod, journal=lignes_txt.append):
                continue
            produit = sortie / fichier.name
            if not produit.exists():
                continue
            ligne, pb = controler(fichier, produit, lod, journal=lignes_txt.append)
            lignes.append(ligne)
            anomalies += len(pb)
    print("\n".join(lignes_txt))
    print("\n| Modèle | Source | Pièces | Triangles | Boîte englobante (X×Y×Z, Z en haut) | Couverture de neige du toit | Contrôle |\n|---|---|---|---|---|---|---|")
    print("\n".join(lignes))
    if absents:
        print("\nModèles introuvables (ni assets/fbx_v2 ni assets/fbx) :", ", ".join(absents))
    print(f"\n{len(lignes)} fichier(s) contrôlé(s), {anomalies} anomalie(s)")
    return 1 if anomalies else 0


if __name__ == "__main__":
    sys.exit(main())
