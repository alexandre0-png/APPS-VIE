# Rodeo V7 (test v114 « Ameliore le DETAIL des animaux ») : lot « animaux autres », passe de detail sur les especes les plus
# vues en course hors savane de base : loup, ours, panda, chameau, bison, vautour, mouflon, jaguar (modeles v6 de
# blender/v5_animaux_autres.py). Yeux a liseré + reflet FUSIONNES (Pupille / Reflet / Oeil), trait de bouche, doigts,
# 2-3 tons (dos / flancs / ventre), et les defauts connus : vautour mince -> ailes et corps epais ; mouflon haut sur pattes ->
# pattes raccourcies ; ronds du jaguar -> rosettes en anneaux ouverts a point central ; bison -> meches plus claires et
# visibles ; ours -> bosse et doigts ; loup -> collerette et selle sombre. Noms de pieces du rig inchanges.
# Usage : /tmp/bpyenv/bin/python blender/v7_animaux_autres.py art/out/animaux_autres --preview <dossier> [animal_xxx ...]
import os, sys, math, random
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import v5_kit_autres as K
from v5_kit_autres import *  # noqa: F401,F403

_ONLY = list(K.ONLY)
K.ONLY[:] = ["__aucun__"]
from v5_animaux_autres import (body, head, snout, tail, nose, legs4, neck, ungulate_head, hooved, spiral_horn, horn,  # noqa: E402
                               tuft_tail, surf, spots, ear as _ear)
from v7_animaux_felins import merge, eyes_merged, rosettes, cat_legs7, mouth  # noqa: E402
from v5_animaux_felins import scatter, SIDES  # noqa: E402
K.ONLY[:] = _ONLY


def top_shell(src, name, hexc, planes, d=0.01):
    """Couche collee a la surface d'une piece (copie gonflee de d, decoupee par des plans [(point, normale)] : on garde le cote
    OPPOSE a la normale), meme pivot que la source."""
    import bpy, bmesh
    from mathutils import Vector as Vv
    bpy.context.view_layer.update()
    mw = src.matrix_world

    def build(bm):
        tmp = bmesh.new(); tmp.from_mesh(src.data); tmp.normal_update()
        for v in tmp.verts:
            v.co = mw @ (v.co + v.normal * d)
        for co, no in planes:
            geom = list(tmp.verts) + list(tmp.edges) + list(tmp.faces)
            bmesh.ops.bisect_plane(tmp, geom=geom, plane_co=Vv(co), plane_no=Vv(no).normalized(), clear_outer=True)
        K._merge(bm, tmp)
    return make(name, hexc, build, pivot=tuple(mw.translation))


def toes_paw(name, col, x, y, ra, pl, pivot):
    """Pied a coussinet + trois doigts (une piece), remplace le pied ovale."""
    r = ra * 1.25

    def build(bm):
        ell_bm(bm, (x, y - pl * 0.25, r * 0.55), (r * 1.05, pl * 0.62, r * 0.58), seg=8, rings=4)
        for i in (-1, 0, 1):
            ell_bm(bm, (x + i * r * 0.55, y - pl * 0.72, r * 0.42), (r * 0.36, r * 0.4, r * 0.42), seg=5, rings=3)
    make(name, col, build, pivot=pivot)


def retoe(C=None):
    """Remplace chaque piece « *_Pied » (pied ovale du kit) par un pied a doigts de meme nom, couleur et pivot."""
    import bpy
    bpy.context.view_layer.update()
    for o in [o for o in K.REG if o.name.split("__")[0].endswith("_Pied")]:
        nm, hx = o.name.split("__")
        bb = [o.matrix_world @ V(c) for c in o.bound_box]
        mn = V((min(p.x for p in bb), min(p.y for p in bb), min(p.z for p in bb)))
        mx = V((max(p.x for p in bb), max(p.y for p in bb), max(p.z for p in bb)))
        pv = o.location.copy()
        ra = (mx.x - mn.x) / 2 / 1.25 / 1.05
        pl = (mx.y - mn.y) / 2 / 0.75 * 1.0
        K.REG.remove(o); me = o.data; bpy.data.objects.remove(o); bpy.data.meshes.remove(me)
        toes_paw(nm, hx, (mn.x + mx.x) / 2, (mn.y + mx.y) / 2 + pl * 0.3, ra, pl, pv)


# ================================================================ LOUP : selle sombre, collerette, joues blanches, queue touffue
@animal
def animal_wolf():
    C, Cr, D, N = "8E929C", "E2E3E6", "4E5260", "1E1E24"
    S = "6E727E"
    L = 1.0
    corps = body(C, -0.56 * L, 0.5 * L, 0.74, 0.29, 0.3, hump=0.06, chest=1.12, rump=0.88, sag=0.03)
    # selle sombre sur le dos (2e ton) : couche collee au corps au-dessus d'un plan incline (suit la courbe du dos)
    top_shell(corps, "Dos", S, [((0, 0, 0.9), (0, 0.12, -1)), ((0, 0.46, 0), (0, 1, 0)), ((0, -0.42, 0), (0, -1, 0))], d=0.01)
    loft("Poitrail", Cr, [(V((0, -0.6 * L, 0.84)), 0.14, 0.15), (V((0, -0.53 * L, 0.68)), 0.22, 0.23), (V((0, -0.36 * L, 0.56)), 0.19, 0.15)], n=10, dome=0.5)
    neck(C, [(0, -0.38 * L, 0.86), (0, -0.58 * L, 1.0), (0, -0.72 * L, 1.08)], [0.26, 0.25, 0.19])
    # collerette : meches claires autour du cou (piece du cou)
    def ruff(bm):
        for i in range(9):
            a = -1.9 + 3.8 * i / 8
            p0 = V((math.sin(a) * 0.22, -0.62, 1.0 + math.cos(a) * 0.2))
            d = V((math.sin(a) * 0.6, 0.7, math.cos(a) * 0.4 - 0.2)).normalized()
            loft_bm(bm, [(p0, 0.07, 0.05), (p0 + d * 0.1, 0.06, 0.04), (p0 + d * 0.18, 0.015, 0.012)], n=5, dome=0.4)
    make("Cou_Fourrure", C, ruff, pivot=(0, -0.58, 1.0))
    hc = V((0, -0.8 * L, 1.12))
    d = head(C, hc, 0.24, 0.21, 0.2, pitch=0.06, n=12)
    snout(Cr, hc, d, 0.1, 0.27, 0.115, 0.09, drop=0.05, taper=0.68)
    nose(N, hc + d * (0.1 + 0.27 + 0.005) + V((0, 0, -0.035)), (0.05, 0.035, 0.038))
    mouth(N, [(-0.09, hc.y - 0.24, 1.01), (0, hc.y - 0.33, 1.02), (0.09, hc.y - 0.24, 1.01)])
    for k in (1, -1):
        loft("Joue_" + G(k), Cr, [(V((k * 0.12, -0.84 * L, 1.06)), 0.07, 0.06), (V((k * 0.23, -0.79 * L, 1.0)), 0.07, 0.07), (V((k * 0.3, -0.74 * L, 0.96)), 0.02, 0.03)], n=8)
        eye(k, (k * 0.125, hc.y - 0.175, 1.17), (0.044, 0.026, 0.044), col="2A2420")
        _ear(k, (k * 0.12, hc.y + 0.03, 1.29), (k * 0.35, 0.12, 1), 0.2, 0.15, 0.04, C, inner=D, curl=-0.05)
    eyes_merged("C8A040")
    legs4(C, -0.38 * L, 0.34 * L, 0.15, 0.74, 0.11, 0.075, 0.068, 0.0, paw=(D, 0.13), kb=0.02)
    retoe()
    tail(C, [(0, 0.5 * L, 0.88), (0, 0.66 * L, 0.78), (0, 0.78 * L, 0.6), (0, 0.83 * L, 0.42)], [0.08, 0.13, 0.12, 0.06], tip=D)
    variants("animal_wolf", {"main": [C, S], "dark": [D], "light": [Cr]}, [
        ("Base", "Loup gris", "8E929C", "4E5260", "E2E3E6"),
        ("Arctique", "Loup arctique", "E8E8EE", "A9AEBB", "FFFFFF"),
        ("Noir", "Loup noir", "3A3B42", "1E1E24", "8A8C96"),
        ("Roux", "Loup roux", "B8774A", "6A4028", "EAD7C0"),
    ])


# ================================================================ OURS : bosse marquee, pattes plus sombres, doigts, museau clair
def bear7(C, Cd, Mz, N, hump=0.04, L=1.0, legc=None, inner=None):
    body(C, -0.6 * L, 0.58 * L, 0.68, 0.37, 0.38, hump=hump, chest=1.02, rump=1.04, humpy=0.15)
    neck(C, [(0, -0.42 * L, 0.8), (0, -0.66 * L, 0.88), (0, -0.8 * L, 0.9)], [0.29, 0.25, 0.21])
    hc = V((0, -0.9 * L, 0.93))
    d = head(C, hc, 0.23, 0.2, 0.19, pitch=0.12, n=12)
    tip = snout(Mz, hc, d, 0.1, 0.2, 0.125, 0.1, drop=0.05, taper=0.78)
    nose(N, tip + d * 0.01 + V((0, 0, 0.03)), (0.065, 0.042, 0.042))
    mouth(N, [(-0.08, tip.y + 0.07, tip.z - 0.06), (0, tip.y + 0.01, tip.z - 0.05), (0.08, tip.y + 0.07, tip.z - 0.06)])
    for k in (1, -1):
        eye(k, (k * 0.12, hc.y - 0.16, hc.z + 0.07), (0.038, 0.026, 0.04))
        ell("Oreille_" + G(k), C, (k * 0.17, hc.y + 0.06, hc.z + 0.19), (0.075, 0.045, 0.07), pivot=(k * 0.15, hc.y + 0.06, hc.z + 0.14), seg=10, rings=6)
        ell("OreilleInt_" + G(k), inner or Cd, (k * 0.17, hc.y + 0.025, hc.z + 0.19), (0.048, 0.02, 0.045), pivot=(k * 0.15, hc.y + 0.06, hc.z + 0.14), seg=8, rings=5)
    eyes_merged(Mz)
    legs4(legc or C, -0.38 * L, 0.38 * L, 0.22, 0.66, 0.16, 0.135, 0.125, 0.0, paw=(Cd, 0.22), kb=0.02)
    retoe()
    ell("Queue", C, (0, 0.62 * L, 0.8), (0.07, 0.07, 0.07), pivot=(0, 0.56 * L, 0.82), seg=8, rings=5)


@animal
def animal_bear():
    bear7("8A5A36", "4A2E1C", "B8916A", "1E1814", hump=0.2, legc="74482A", inner="5A3A22")
    variants("animal_bear", {"main": ["8A5A36", "74482A"], "dark": ["4A2E1C", "5A3A22"], "light": ["B8916A"]}, [
        ("Base", "Ours brun", "8A5A36", "5A3A22", "B8916A"),
        ("Grizzly", "Grizzly", "A07A52", "5A4430", "D2B48C"),
        ("Noir", "Ours noir", "34302E", "1A1816", "A88A6A"),
        ("Miel", "Ours Miel", "D49A4A", "8A5A26", "F2D49A"),
    ])


# ================================================================ PANDA : masque en goutte incline, museau blanc, doigts
@animal
def animal_panda():
    W, Kc, P = "F4F2EA", "26262C", "3A3A42"
    body(W, -0.55, 0.55, 0.64, 0.43, 0.39, hump=0.03, chest=1.02, rump=1.0, sag=0.02, humpy=0.2)
    loft("Epaules", Kc, [(V((0, -0.42, 0.68)), 0.405, 0.375), (V((0, -0.32, 0.69)), 0.45, 0.41), (V((0, -0.16, 0.68)), 0.445, 0.405),
                         (V((0, -0.06, 0.66)), 0.41, 0.375)], n=12, p=2.3, cap0=False, cap1=False)
    hc = V((0, -0.74, 1.02))
    d = head(W, hc, 0.37, 0.32, 0.27, pitch=0.12, n=12, p=2.2, back=0.6, front=0.7)
    tip = snout(W, hc, d, 0.13, 0.21, 0.155, 0.12, drop=0.08, taper=0.8)
    nose(Kc, hc + d * 0.37 + V((0, 0, -0.035)), (0.08, 0.05, 0.05))
    mouth(Kc, [(-0.07, tip.y + 0.06, tip.z - 0.09), (0, tip.y + 0.0, tip.z - 0.07), (0.07, tip.y + 0.06, tip.z - 0.09)], r=0.011)

    def masks(bm):
        for k in (1, -1):
            # goutte inclinee : large sous l'oeil, pointe vers le haut et l'exterieur
            ell_bm(bm, (k * 0.155, -0.972, 1.035), (0.1, 0.055, 0.125), seg=10, rings=5, rot=(0.25, 0.0, -k * 0.6))
            ell_bm(bm, (k * 0.2, -0.95, 1.12), (0.06, 0.045, 0.07), seg=8, rings=4, rot=(0.2, 0.0, -k * 0.6))
    make("MasqueOeil", Kc, masks, pivot=(0, -0.95, 1.06))
    for k in (1, -1):
        eye(k, (k * 0.16, -1.018, 1.06), (0.048, 0.03, 0.054))
        ell("Oreille_" + G(k), Kc, (k * 0.28, -0.66, 1.3), (0.12, 0.07, 0.11), pivot=(k * 0.24, -0.66, 1.22), seg=10, rings=6)
    eyes_merged("4A4A54")
    legs4((Kc, Kc), -0.33, 0.33, 0.26, 0.62, 0.17, 0.145, 0.14, 0.0, paw=(P, 0.2), top_up=0.15, kb=0.03)
    retoe()
    ell("Queue", W, (0, 0.63, 0.74), (0.085, 0.075, 0.085), pivot=(0, 0.56, 0.76), seg=8, rings=5)
    variants("animal_panda", {"main": [W], "dark": [Kc, P]}, [
        ("Base", "Panda géant", "F4F2EA", "26262C", "F4F2EA"),
        ("Brun", "Panda brun (Qinling)", "EFE3D0", "6B4A33", "EFE3D0"),
        ("Bambou", "Panda Bambou", "F1F5E6", "3F6B3A", "F1F5E6"),
        ("Sakura", "Panda Sakura", "FBEFF2", "C9668A", "FBEFF2"),
    ])


# ================================================================ CHAMEAU : bosse a toison, cils, levre fendue, genoux calleux
@animal
def animal_camel():
    S, Sd, Hf, Cr = "DDAE6C", "B5834A", "6A5040", "F0D8B0"
    body(S, -0.5, 0.5, 1.22, 0.25, 0.27, chest=1.0, rump=0.9, sag=0.02)
    loft("Bosse", S, [(V((0, -0.28, 1.36)), 0.12, 0.05), (V((0, -0.12, 1.52)), 0.2, 0.15), (V((0, 0.08, 1.56)), 0.21, 0.16),
                      (V((0, 0.24, 1.44)), 0.14, 0.08), (V((0, 0.32, 1.36)), 0.06, 0.03)], n=10, dome=0.5)
    neck(S, [(0, -0.38, 1.26), (0, -0.58, 1.2), (0, -0.74, 1.32), (0, -0.8, 1.55), (0, -0.82, 1.66)], [0.16, 0.12, 0.1, 0.095, 0.09])
    loft("Cou_Fourrure", Sd, [(V((0, -0.56, 1.12)), 0.07, 0.05), (V((0, -0.7, 1.18)), 0.07, 0.06), (V((0, -0.78, 1.36)), 0.05, 0.04)], n=6, dome=0.5)
    hc = V((0, -0.88, 1.72))
    ungulate_head(S, hc, 0.1, 0.1, 0.14, 0.18, 0.1, 0.19, 0.075, 0.075, 0.03, "5A4232", sncol=Cr, eyer=0.034, ear_len=0.07, ear_w=0.06,
                  ear_dir=(1, 0.3, 0.6), eyez=0.035)
    mouth("5A4232", [(-0.05, -1.12, 1.6), (0, -1.15, 1.59), (0, -1.17, 1.64), (0, -1.15, 1.59), (0.05, -1.12, 1.6)], r=0.01)
    for k in (1, -1):
        ell("Sourcil_" + G(k), Sd, (k * 0.085, hc.y - 0.04, hc.z + 0.07), (0.035, 0.04, 0.015), seg=8, rings=4, rot=(0, k * 0.3, 0))
    eyes_merged(Cr)
    merge(("Sourcil_G", "Sourcil_D"), "Sourcil", Sd, (0, hc.y, hc.z))
    legs4((S, S), -0.32, 0.32, 0.14, 1.14, 0.105, 0.06, 0.05, 0.05, hoof=(Hf, 0.05))
    tuft_tail(S, Sd, (0, 0.5, 1.3), [(0, 0.55, 1.2), (0, 0.57, 1.05)], 0.025)
    variants("animal_camel", {"main": [S], "dark": [Sd], "light": [Cr]}, [
        ("Base", "Dromadaire", "DDAE6C", "B5834A", "F0D8B0"),
        ("Blanc", "Dromadaire blanc", "F2E8D4", "CDB894", "FFF8EA"),
        ("Brun", "Dromadaire brun", "9A6A42", "6A4428", "C8A07A"),
        ("Dore", "Dromadaire doré", "EBC050", "B8862A", "FFF0B0"),
    ])


# ================================================================ BISON : toison a meches CLAIRES visibles, barbe, cornes a pointe
@animal
def animal_bison():
    C, Wl, Wd, Hf, Hn, Ml = "8C5C38", "553522", "3E2618", "1E1A18", "2A2420", "7A4E30"
    body(C, -0.52, 0.6, 0.82, 0.33, 0.35, hump=0.2, chest=1.12, rump=0.82, humpy=0.12)
    loft("Toison", Wl, [(V((0, -0.66, 0.84)), 0.27, 0.3), (V((0, -0.54, 0.94)), 0.36, 0.42), (V((0, -0.4, 1.04)), 0.36, 0.44),
                        (V((0, -0.2, 0.98)), 0.33, 0.37), (V((0, 0.02, 0.86)), 0.27, 0.28)], n=12, p=2.1, dome=0.4)

    def meches(bm):
        rnd = random.Random(4)
        for i in range(16):
            y = -0.6 + 0.6 * (i % 8) / 7 + rnd.uniform(-0.03, 0.03)
            th = (0.25 if i < 8 else 2.9) + rnd.uniform(-0.2, 0.2) + (0.5 if i % 2 else 0)
            q, nrm = surf(y, th, 0.35, 0.4, 0.93, p=2.1)
            dd = (nrm + V((0, 0.4, -0.9))).normalized()
            ell_bm(bm, q + dd * 0.035, (0.07, 0.06, 0.12), seg=6, rings=4, rot=dd.to_track_quat("Z", "Y").to_euler())
        for i in range(5):
            q = V((0, -0.62 + 0.13 * i, 0.88 + 0.36 * math.sin(math.pi * (0.25 + 0.16 * i))))
            ell_bm(bm, q, (0.07, 0.09, 0.07), seg=6, rings=4)
    # meches d'un ton plus clair que la toison (visibles a distance, sans effet « haricots » : meme famille de brun)
    make("Toison_Meches", Ml, meches, pivot=(0, -0.3, 0.95))
    hc = V((0, -0.84, 0.66))
    d = head(Wl, hc, 0.23, 0.23, 0.19, pitch=1.0, n=12)
    tip = snout(Wd, hc, d, 0.1, 0.12, 0.16, 0.13, drop=0.0, taper=0.9)
    nose("1A1414", tip + V((0, -0.03, -0.02)), (0.12, 0.05, 0.06))
    loft("Barbe", Wd, [(V((0, -0.92, 0.5)), 0.12, 0.08), (V((0, -0.94, 0.38)), 0.1, 0.07), (V((0, -0.93, 0.27)), 0.05, 0.04)], n=8, dome=0.5)
    loft("Toupet", Ml, [(V((0, -0.9, 0.78)), 0.16, 0.08), (V((0, -0.98, 0.86)), 0.15, 0.08), (V((0, -1.0, 0.8)), 0.08, 0.05)], n=8)
    for k in (1, -1):
        eye(k, (k * 0.17, -0.99, 0.7), (0.038, 0.03, 0.04), col="1A1410", look=(k * 0.5, -1, 0))
        horn("Corne_" + G(k), Hn, [(k * 0.17, -0.86, 0.82), (k * 0.27, -0.88, 0.85), (k * 0.31, -0.9, 0.95), (k * 0.29, -0.91, 1.02)], 0.05, 0.014)
        ell("Oreille_" + G(k), Wd, (k * 0.26, -0.8, 0.78), (0.06, 0.035, 0.04), pivot=(k * 0.22, -0.8, 0.78), seg=8, rings=5)
    eyes_merged("8A6A4A")
    legs4((Wl, C), -0.38, 0.4, 0.2, 0.72, 0.15, 0.095, 0.08, 0.07, hoof=(Hf, 0.07))
    tuft_tail(C, Wd, (0, 0.6, 0.98), [(0, 0.66, 0.88), (0, 0.68, 0.72)], 0.03)
    variants("animal_bison", {"main": [C, Ml], "dark": [Wl, Wd], "light": []}, [
        ("Base", "Bison", "8C5C38", "553522", "D8C0A0"),
        ("Blanc", "Bison blanc", "EDE6D8", "BDAE98", "FFFFFF"),
        ("Nuit", "Bison de nuit", "4A4048", "26222A", "9A90A0"),
        ("Cuivre", "Bison cuivré", "B86B3A", "6E3A1E", "F0C89A"),
    ])


# ================================================================ VAUTOUR EN VOL : corps et ailes EPAIS (plus « mince »), collerette
@animal
def animal_vulture():
    B, Dk, Cr, Sk, Bk = "7A5A44", "4A3426", "F2E6D2", "E7A99A", "3A3A3A"
    loft("Corps", B, [(V((0, -0.47, 0.42)), 0.17, 0.17), (V((0, -0.3, 0.42)), 0.33, 0.28), (V((0, -0.05, 0.42)), 0.36, 0.29),
                      (V((0, 0.25, 0.43)), 0.26, 0.2), (V((0, 0.44, 0.45)), 0.12, 0.09)], pivot=(0, 0, 0.42), n=12, dome=0.5)
    loft("Ventre", Cr, [(V((0, -0.3, 0.3)), 0.2, 0.06), (V((0, -0.05, 0.28)), 0.24, 0.07), (V((0, 0.2, 0.32)), 0.16, 0.05)], n=10, dome=0.4)
    loft("Collerette", Cr, [(V((0, -0.36, 0.45)), 0.28, 0.24), (V((0, -0.47, 0.49)), 0.3, 0.26), (V((0, -0.56, 0.51)), 0.17, 0.15)], n=12, dome=0.3, p=2.0)
    neck(Sk, [(0, -0.5, 0.49), (0, -0.62, 0.53), (0, -0.7, 0.57)], [0.09, 0.085, 0.09], n=8)
    hc = V((0, -0.78, 0.59))
    head(Sk, hc, 0.14, 0.13, 0.12, pitch=0.12, n=10)
    loft("Bec", "E8D9A8", [(V((0, -0.87, 0.595)), 0.065, 0.07), (V((0, -0.96, 0.585)), 0.05, 0.055), (V((0, -1.03, 0.57)), 0.035, 0.04)], n=8, dome=0.2)
    loft("BecPointe", Bk, [(V((0, -1.025, 0.57)), 0.033, 0.038), (V((0, -1.065, 0.54)), 0.022, 0.025), (V((0, -1.07, 0.505)), 0.009, 0.011)],
         pivot=(0, -1.03, 0.57), n=6, dome=0.2)
    for k in (1, -1):
        eye(k, (k * 0.095, -0.84, 0.635), (0.04, 0.034, 0.04), col="20160F")
        ell("Sourcil_" + G(k), Dk, (k * 0.09, -0.845, 0.68), (0.05, 0.04, 0.017), seg=8, rings=4, rot=(0, k * 0.4, 0))
        sh = V((k * 0.22, -0.12, 0.47))
        # aile EPAISSE : bord d'attaque bombe, corde large, extremite relevee
        pts = [sh, V((k * 0.44, -0.12, 0.53)), V((k * 0.72, -0.08, 0.64)), V((k * 0.96, -0.03, 0.78))]
        chord = [0.36, 0.42, 0.38, 0.28]
        thick = [0.09, 0.075, 0.055, 0.035]
        loft("Aile_" + G(k), B, [(q + V((0, 0.03 * i, 0)), t, c) for i, (q, c, t) in enumerate(zip(pts, chord, thick))], pivot=sh, n=10, p=2.0, dome=0.2, upref=(0, -1, 0))
        loft("AileCouverture_" + G(k), Cr, [(V((k * 0.22, -0.24, 0.51)), 0.045, 0.085), (V((k * 0.5, -0.24, 0.555)), 0.04, 0.1),
                                            (V((k * 0.76, -0.19, 0.68)), 0.03, 0.07)], pivot=sh, n=8, p=2.0, dome=0.3, upref=(0, -1, 0))

        def pennes(bm, k=k):
            for j in range(5):
                r0 = V((k * 0.94, -0.14 + j * 0.06, 0.77))
                d = V((k * (0.26 - j * 0.03), 0.02 + j * 0.04, 0.16 - j * 0.025))
                loft_bm(bm, [(r0, 0.024, 0.055), (r0 + d * 0.6, 0.02, 0.05), (r0 + d, 0.01, 0.022)], n=6, p=2.0, dome=0.3, upref=(0, -1, 0))
        make("AilePennes_" + G(k), Dk, pennes, pivot=sh)
        hip = V((k * 0.1, 0.1, 0.3))
        loft("Jambe_" + G(k), "C9B8A0", [(hip, 0.06, 0.06), (hip + V((k * 0.01, 0.1, -0.07)), 0.045, 0.045), (hip + V((k * 0.01, 0.2, -0.1)), 0.035, 0.035)], pivot=hip, n=8)
        ell("Jambe_Serre_" + G(k), Bk, hip + V((k * 0.01, 0.24, -0.1)), (0.045, 0.05, 0.025), pivot=hip, seg=8, rings=4)
    eyes_merged("C9A050")
    merge(("Sourcil_G", "Sourcil_D"), "Sourcil", Dk, (0, -0.84, 0.66))

    def queue(bm):
        for j in range(5):
            a = (j - 2) * 0.22
            d = V((math.sin(a), math.cos(a), -0.05))
            r0 = V((0, 0.36, 0.45))
            loft_bm(bm, [(r0, 0.06, 0.025), (r0 + d * 0.24, 0.07, 0.022), (r0 + d * 0.32, 0.045, 0.012)], n=6, p=2.0, dome=0.3, upref=(0, 0, 1))
    make("Queue", Dk, queue, pivot=(0, 0.36, 0.45))
    variants("animal_vulture", {"main": [B], "dark": [Dk], "light": [Cr]}, [
        ("Base", "Vautour", "7A5A44", "4A3426", "F2E6D2"),
        ("Fauve", "Vautour fauve", "B08A5C", "5C4128", "F4EBDC"),
        ("Moine", "Vautour moine", "4A4246", "26222A", "BDB3AD"),
        ("Royal", "Vautour royal", "2E2E36", "1A1A20", "F0F0F0"),
    ])


# ================================================================ MOUFLON : pattes RACCOURCIES (corps plus bas), museau et miroir clairs
@animal
def animal_mouflon():
    C, Cr, D, Hf, Hn = "A0603A", "F2E8D8", "3E2A1E", "2A2018", "CDB990"
    z = 0.66
    body(C, -0.4, 0.4, z, 0.18, 0.21, hump=0.04, chest=1.1, rump=0.92, sag=0.02)
    loft("Ventre", Cr, [(V((0, -0.28, z - 0.15)), 0.1, 0.045), (V((0, 0.0, z - 0.18)), 0.13, 0.05), (V((0, 0.28, z - 0.15)), 0.09, 0.045)], n=10, dome=0.4)
    ell("Croupe", Cr, (0, 0.4, z - 0.01), (0.12, 0.05, 0.12), seg=10, rings=5)
    neck(C, [(0, -0.32, z + 0.1), (0, -0.46, z + 0.22), (0, -0.54, z + 0.29)], [0.14, 0.12, 0.11])
    hc = V((0, -0.6, z + 0.34))
    ungulate_head(C, hc, 0.095, 0.1, 0.13, 0.5, 0.07, 0.13, 0.058, 0.06, 0.035, D, sncol=Cr, eyer=0.038, ear_len=0.09, ear_dir=(1, 0.3, 0.0))
    for k in (1, -1):
        spiral_horn("Corne_" + G(k), Hn, k, (k * 0.06, hc.y + 0.1, hc.z - 0.02), R0=0.15, shrink=0.35, w0=0.05, w1=0.22, a0=95, a1=430, r0=0.075, r1=0.02, steps=14)
    eyes_merged("D8C0A0")
    hooved(C, Hf, -0.28, 0.28, 0.11, z - 0.06, 0.08, 0.045, 0.038, colf=C)
    loft("Queue", D, [(V((0, 0.44, z + 0.1)), 0.04, 0.035), (V((0, 0.49, z + 0.06)), 0.025, 0.025)], n=7, dome=0.6)
    variants("animal_mouflon", {"main": [C], "dark": [D], "light": [Cr]}, [
        ("Base", "Mouflon", "A0603A", "3E2A1E", "F2E8D8"),
        ("Corse", "Mouflon de Corse", "7E4A2E", "2E1E14", "E6D8C2"),
        ("Argali", "Argali", "B8A080", "5E4C3A", "F4ECE0"),
        ("Rubis", "Mouflon Rubis", "A0303E", "4A141C", "F4D8DC"),
    ])


# ================================================================ JAGUAR : rosettes en anneaux ouverts a POINT central (plus de ronds)
@animal
def animal_jaguar():
    C, Cr, D, Rg = "E0A848", "FBF0D8", "2E2620", "C98A34"
    z = 0.7; L = 1.0
    body(C, -0.55 * L, 0.5 * L, z, 0.27, 0.28, hump=0.03, chest=1.05, rump=0.97, sag=0.04)
    loft("Ventre", Cr, [(V((0, -0.36 * L, z - 0.2)), 0.16, 0.08), (V((0, 0.0, z - 0.23)), 0.2, 0.08), (V((0, 0.3 * L, z - 0.2)), 0.16, 0.07)], n=10, dome=0.4)
    neck(C, [(0, -0.3 * L, z + 0.06), (0, -0.4 * L, z + 0.1), (0, -0.58 * L, z + 0.22), (0, -0.68 * L, z + 0.28)], [0.25, 0.22, 0.2, 0.18])
    hc = V((0, -0.76 * L, z + 0.33))
    d = head(C, hc, 0.23, 0.2, 0.17, pitch=0.05, n=12, back=0.6, front=0.72)
    tip = snout(Cr, hc, d, 0.1, 0.09, 0.12, 0.075, drop=0.04, taper=0.85)
    nose("D27A7A", tip + d * 0.03 + V((0, 0, 0.035)), (0.045, 0.025, 0.028))
    mouth(D, [(-0.08, tip.y + 0.05, tip.z - 0.05), (0, tip.y + 0.0, tip.z - 0.04), (0.08, tip.y + 0.05, tip.z - 0.05)])
    for k in (1, -1):
        eye(k, (k * 0.105, hc.y - 0.17, hc.z + 0.05), (0.047, 0.026, 0.049), col="2A2016", look=(k * 0.25, -1, 0.1))
        _ear(k, (k * 0.15, hc.y + 0.04, hc.z + 0.15), (k * 0.45, 0.12, 1), 0.13, 0.15, 0.035, C, inner=Cr, curl=-0.02)
    eyes_merged("B88A2E")
    cat_legs7(C, Cr, -0.36 * L, 0.34 * L, 0.15, z, 0.11, 0.08, 0.075)
    tail(C, [(0, 0.5 * L, z + 0.12), (0, 0.72 * L, z + 0.02), (0, 0.9 * L, z - 0.14), (0, 1.0 * L, z - 0.2)], [0.06, 0.055, 0.05, 0.04], tip=D)
    pts = scatter(18, -0.42, 0.42, SIDES, 7)
    rosettes("Taches", D, Rg, pts, 0.07)
    # point noir au centre d'une rosette sur deux (signature du jaguar)
    from v5_animaux_felins import marks
    marks("TachesPoint", D, pts[::2], 0.022, flat=0.35)
    variants("animal_jaguar", {"main": [C, Rg], "dark": [D], "light": [Cr]}, [
        ("Base", "Jaguar", "E0A848", "2E2620", "FBF0D8"),
        ("Noir", "Jaguar noir", "34302E", "1A1816", "6A6460"),
        ("Ocre", "Jaguar ocre", "C9803A", "4A2A1A", "F4DEC0"),
        ("Jade", "Jaguar de Jade", "58B888", "1E4A36", "E0F6EA"),
    ])


if __name__ == "__main__":
    finish("manifest_animaux_autres")
