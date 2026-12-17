# Rodeo V7 (test v114 « Ameliore le DETAIL des animaux ») : lot « animaux de base » (les plus vus en course), passe de detail
# sur les modeles v6 (blender/v5_animaux_base.py, volumes en loft et pattes articulees) : details lisibles a 150-250 studs
# (yeux a liseré + reflet, naseaux, trait de bouche, oreilles creuses, cornes a arete et pointe sombre, sabots fendus,
# criniere en meches etagees, rayures plus nombreuses suivant le corps, taches de girafe reticulees, plis contrastes,
# 2-3 tons par zone : dos / ventre / joues / bas des pattes). Budget : <= 80 pieces (et <= pieces v6 + 10 %), <= 3 500 tris.
# Memes noms de pieces pour le rig (AnimGroups), memes origines aux articulations, memes hauteurs ; palettes de variantes
# reecrites (roles des nouvelles couleurs) -> tools/blender/gen_variant_palettes.py.
# Usage : /tmp/bpyenv/bin/python blender/v7_animaux_base.py art/out/animaux_base --preview art/out/preview/animaux_base_v7 [animal_buffalo ...]
import os, sys, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import v5_kit_animaux_base as KB
from v7_kit_animaux import *  # noqa: F401,F403
from v7_kit_animaux import _cr  # noqa: F401

# briques v6 (palettes, queue, corps de felin, touffes) : import SANS reconstruire les animaux v6 (ONLY neutralise)
_ONLY = list(KB.ONLY)
KB.ONLY[:] = ["__aucun__"]
from v5_animaux_base import palettes_for, tail, feline_body, tufts, leg_rings  # noqa: E402
KB.ONLY[:] = _ONLY


# =====================================================================================================================
# BUFFLE : bosse du garrot plus claire, ventre et bas des pattes sombres, cornes a stries et pointes sombres, mufle clair
# a naseaux, oreilles tombantes creuses a frange, sabots fendus, queue a meches.
BUF = dict(main="6E5038", mid="5C4230", dark="3B2B20", light="9A7A5C", horn="DCCFB4", hoof="2A211B", nose="2B211A",
           tip="4A3F35", belly="54402F", rim="A88A6C")


def pal_buffalo():
    b = BUF
    return palettes_for("Buffalo", {b["main"]: "main", b["mid"]: "mid", b["dark"]: "dark", b["light"]: "light", b["horn"]: "horn",
                                    b["hoof"]: "deep", b["nose"]: "keep", b["tip"]: "keep", b["belly"]: "mid", b["rim"]: "light"},
                        override={"Nocturne": {"main": (44, 44, 54), "mid": (34, 34, 42), "dark": (24, 24, 30), "light": (82, 84, 98)},
                                  "Cendre": {"light": (170, 170, 176)}})


@animal(pal_buffalo)
def animal_buffalo():
    b = BUF; c, dk = b["main"], b["dark"]
    corps = loft("Corps", c, [(0, -0.92, 1.0, 0.36, 0.32, 0.32), (0, -0.66, 1.06, 0.56, 0.44, 0.44), (0, -0.2, 1.04, 0.62, 0.42, 0.46),
                              (0, 0.3, 1.02, 0.58, 0.36, 0.4), (0, 0.72, 1.04, 0.5, 0.34, 0.36)], verts=12, n=2.3, dome=(0.3, 0.75))
    # ventre plus sombre (2e ton) : couche collee sous le corps
    shell(corps, "Ventre", b["belly"], [((0, 0, 0.78), (0, 0, 1))], d=0.012)
    loft("Bosse", b["mid"], [(0, -0.9, 1.22, 0.26, 0.16, 0.16), (0, -0.6, 1.3, 0.5, 0.3, 0.2), (0, -0.22, 1.3, 0.52, 0.26, 0.2),
                             (0, 0.12, 1.22, 0.44, 0.18, 0.16)], verts=12, dome=(0.5, 0.7))
    hy, hz = -1.02, 1.0
    tete = loft("Tete", c, [(0, hy + 0.12, hz + 0.08, 0.3, 0.3, 0.3), (0, hy - 0.12, hz + 0.02, 0.37, 0.31, 0.3),
                            (0, hy - 0.38, hz - 0.14, 0.31, 0.25, 0.27), (0, hy - 0.52, hz - 0.26, 0.26, 0.2, 0.22)],
                verts=12, n=2.4, dome=(0.4, 0.2), origin=(0, hy + 0.15, hz + 0.05))
    loft("Museau", b["light"], [(0, hy - 0.5, hz - 0.26, 0.265, 0.2, 0.22), (0, hy - 0.66, hz - 0.35, 0.27, 0.18, 0.19)],
         verts=12, n=2.6, per=1, dome=(0.0, 0.5))
    nostrils7(b["nose"], 0, hy - 0.77, hz - 0.27, r=0.06, gap=0.12, look=(0, -1, 0.5))
    mouth_line(b["nose"], [(-0.2, hy - 0.62, hz - 0.47), (0, hy - 0.73, hz - 0.5), (0.2, hy - 0.62, hz - 0.47)], r=0.022)
    # bosse frontale (« boss ») a stries + cornes en crochet a pointe sombre
    boss = loft("Corne_Front", b["horn"], [(-0.38, hy + 0.04, hz + 0.3, 0.11, 0.09, 0.08), (0, hy + 0.0, hz + 0.37, 0.15, 0.13, 0.1),
                                           (0.38, hy + 0.04, hz + 0.3, 0.11, 0.09, 0.08)], verts=10, dome=(0.3, 0.3))
    st = []
    tips = []
    for k in (1, -1):
        hp = spline([(k * 0.3, hy + 0.04, hz + 0.32), (k * 0.6, hy + 0.06, hz + 0.24), (k * 0.78, hy - 0.0, hz + 0.0),
                     (k * 0.82, hy - 0.14, hz - 0.12), (k * 0.88, hy - 0.3, hz + 0.08)], 2)
        horn = sweep("Corne" + G(k), b["horn"], hp, (0.13, 0.03), verts=8)
        tips.append(shell(horn, "p", b["tip"], [(tuple(Vector(hp[-3])), tuple((Vector(hp[-4]) - Vector(hp[-3])).normalized()))], d=0.006))
        # oreilles tombantes, creuses (coque + interieur clair), frange de poils au bord
        ell("Oreille" + G(k), c, (k * 0.5, hy + 0.12, hz - 0.04), (0.18, 0.07, 0.1), seg=8, rings=5, rot=(0, k * 0.35, 0),
            piv=(k * 0.33, hy + 0.12, hz - 0.0))
        ell("Oreille_Dedans" + G(k), b["light"], (k * 0.52, hy + 0.075, hz - 0.05), (0.13, 0.035, 0.065), seg=8, rings=5,
            rot=(0, k * 0.35, 0), piv=(k * 0.33, hy + 0.12, hz - 0.0))
    join("Corne_Pointes", b["tip"], tips + st, origin=(0, hy + 0.15, hz + 0.05))
    eyes7(0, hy - 0.2, hz + 0.06, 0.255, 0.068, look=(0.72, -0.62, 0.1), rim=b["rim"], origin=(0, hy + 0.15, hz + 0.05),
          surf=tete)
    for k in (1, -1):
        x = k * 0.36
        hoof_leg7("Av", k, c, b["hoof"], (x, -0.55, 1.15), (x, -0.53, 0.46), (x, -0.57, 0.2), (x, -0.6, 0.0),
                  0.22, 0.135, 0.11, hoof_h=0.13, muscle=((x * 1.05, -0.53, 0.82), (0.2, 0.25, 0.32)))
        hoof_leg7("Ar", k, c, b["hoof"], (x, 0.5, 1.15), (x * 0.95, 0.72, 0.5), (x * 0.95, 0.64, 0.2), (x * 0.95, 0.6, 0.0),
                  0.22, 0.13, 0.105, hoof_h=0.13, muscle=((x * 1.06, 0.5, 0.92), (0.22, 0.34, 0.36)))
    tp = [(0, 0.98, 1.22), (0, 1.12, 1.0), (0, 1.15, 0.66)]
    sweep("Queue", c, spline(tp, 2), (0.06, 0.04), verts=6)
    join("Queue_Touffe", dk, [lock(dk, tp[-1], d, 0.22, 0.05, curl=0.2) for d in ((0.25, 0.1, -1), (-0.25, 0.1, -1), (0, -0.15, -1))], origin=tp[-2])


# =====================================================================================================================
# ZEBRE : rayures plus nombreuses et plus fines qui SUIVENT le corps (verticales au flanc, obliques puis presque
# horizontales sur la croupe et la cuisse), ventre blanc, criniere rayee blanc/noir, chanfrein raye, mufle noir a naseaux,
# pattes baguees jusqu'au sabot, oreilles a bout et bord sombres, queue a meche.
ZEB = dict(main="EEEBE0", dark="26221F", nose="3A3633", hoof="1E1B19", inner="E8B9B0")


def pal_zebra():
    z = ZEB
    return palettes_for("Zebra", {z["main"]: "main", z["dark"]: "dark", z["nose"]: "deep", z["hoof"]: "keep", z["inner"]: "keep"})


@animal(pal_zebra)
def animal_zebra():
    z = ZEB; c, dk = z["main"], z["dark"]
    corps = loft("Corps", c, [(0, -0.6, 1.12, 0.22, 0.24, 0.26), (0, -0.4, 1.12, 0.34, 0.3, 0.34), (0, 0.05, 1.12, 0.38, 0.3, 0.36),
                              (0, 0.45, 1.14, 0.36, 0.3, 0.32), (0, 0.72, 1.14, 0.3, 0.26, 0.28)], verts=12, n=2.2, dome=(0.4, 0.75))
    cb = (0, -0.48, 1.26)
    neck = [(0, -0.36, 1.14, 0.24, 0.3, 0.3), (0, -0.6, 1.5, 0.19, 0.23, 0.2), (0, -0.76, 1.8, 0.15, 0.18, 0.15),
            (0, -0.84, 1.98, 0.14, 0.16, 0.14)]
    cou = loft("Cou", c, neck, verts=10, n=2.1, dome=(0.0, 0.3), origin=cb)
    # criniere dressee, BLANCHE a bandes noires (suit les rayures du cou) + bord noir
    nrm = Vector((0, 0.91, 0.41))
    mane = [tuple(Vector(p[:3]) + nrm * (p[4] * 1.05)) + (0.05, 0.14, 0.05) for p in neck[1:]]
    mane = [(0, -0.47, 1.42, 0.045, 0.06, 0.04)] + mane + [(0, -0.9, 2.16, 0.045, 0.09, 0.04)]
    crin = loft("Criniere", c, mane, verts=6, n=2.0, dome=(0.4, 0.5), origin=cb)
    hb = Vector((0, -0.86, 2.04)); hf = Vector((0, -1.36, 1.64))
    head = [tuple(hb) + (0.19, 0.17, 0.17), tuple(hb.lerp(hf, 0.35)) + (0.22, 0.18, 0.19), tuple(hb.lerp(hf, 0.75)) + (0.16, 0.14, 0.15)]
    tete = loft("Tete", c, head, verts=12, n=2.3, dome=(0.5, 0.0), origin=tuple(hb))
    loft("Museau", z["nose"], [tuple(hb.lerp(hf, 0.74)) + (0.162, 0.142, 0.152), tuple(hf) + (0.15, 0.13, 0.13)],
         verts=12, n=2.3, per=1, dome=(0.0, 0.6))
    axh = (hf - hb).normalized()
    nz = hf + axh * 0.07 + Vector((0, 0, 0.03))
    nostrils7("141210", 0, nz.y, nz.z, r=0.035, gap=0.075, look=(0, -0.8, 0.3))
    for k in (1, -1):
        e = tuple(hb + Vector((k * 0.13, 0.04, 0.12)))
        ear = box("Oreille" + G(k), c, e, (0.15, 0.08, 0.3), taper=(0.4, 0.55), btaper=(0.8, 0.9), rot=(-0.15, k * 0.35, 0),
                  piv=(0, 0, -0.5), bevel=0.6, seg=1)
        shell(ear, "Oreille_Bout" + G(k), dk, [((0, 0, e[2] + 0.07), (0, 0, -1))], d=0.01, origin=tuple(ear.location))
    ec = hb.lerp(hf, 0.22) + Vector((0, 0, 0.06))
    eyes7(0, ec.y, ec.z, 0.19, 0.064, look=(0.8, -0.55, 0.1), origin=tuple(hb), surf=tete, rim=c, rim_k=1.45)
    # rayures du corps : coins verticaux au flanc qui s'inclinent vers l'arriere, puis bandes obliques sur la croupe
    rs = []
    for y, ln, sp, zl in ((-0.5, -0.2, 0.05, 0.92), (-0.36, -0.12, 0.06, 0.86), (-0.22, -0.06, 0.06, 0.84), (-0.08, 0.0, 0.065, 0.84),
                          (0.06, 0.05, 0.065, 0.84), (0.2, 0.12, 0.06, 0.86), (0.34, 0.3, 0.06, 0.9), (0.46, 0.55, 0.055, 0.94),
                          (0.58, 0.85, 0.05, 1.0), (0.7, 1.1, 0.045, 1.04)):
        rs.append(shell(corps, "r", dk, wedge_planes(y, zl, lean=ln, spread=sp)))
    join("Rayure", dk, rs)
    ax = Vector((0, -0.36, 0.83)).normalized()
    cn = []
    for t in (0.12, 0.31, 0.5, 0.69, 0.88):
        p0 = Vector(cb) + ax * (t * 0.92)
        cn.append(shell(cou, "r", dk, [(p0 - ax * 0.035, -ax), (p0 + ax * 0.035, ax)], d=0.012))
        cn.append(shell(crin, "r", dk, [(p0 - ax * 0.035, -ax), (p0 + ax * 0.035, ax)], d=0.008))
    join("Rayure_Cou", dk, cn, origin=cb)
    tr = []
    for t in (0.04, 0.36, 0.5, 0.63):
        p0 = hb.lerp(hf, t)
        tr.append(shell(tete, "r", dk, [(p0 - axh * 0.028, -axh), (p0 + axh * 0.028, axh), (p0 + Vector((0, 0, -0.04)), Vector((0, 0, -1)))], d=0.012))
    join("Tete_Raies", dk, tr, origin=tuple(hb))
    legs = {}
    for k in (1, -1):
        x = k * 0.21
        legs["Av" + G(k)] = hoof_leg7("Av", k, c, z["hoof"], (x, -0.42, 1.15), (x, -0.4, 0.5), (x, -0.44, 0.2), (x, -0.46, 0.0),
                                      0.13, 0.075, 0.06, hoof_h=0.11, muscle=((x * 0.92, -0.42, 0.92), (0.12, 0.16, 0.25)), split=False, verts=7)
        legs["Ar" + G(k)] = hoof_leg7("Ar", k, c, z["hoof"], (x, 0.48, 1.2), (x, 0.64, 0.55), (x, 0.57, 0.2), (x, 0.54, 0.0),
                                      0.13, 0.07, 0.06, hoof_h=0.11, muscle=((x * 0.95, 0.46, 1.0), (0.14, 0.22, 0.29)), split=False, verts=7)
    leg_rings(legs, dk, (0.22, 0.4, 0.58, 0.78), thick=0.05)
    tp = [(0, 0.86, 1.32), (0, 1.0, 1.1), (0, 1.03, 0.84)]
    sweep("Queue", c, spline(tp, 2), (0.04, 0.03), verts=6)
    join("Queue_Touffe", dk, [lock(dk, tp[-1], d, 0.2, 0.045, curl=0.2) for d in ((0.2, 0.1, -1), (-0.2, 0.1, -1))],
         origin=tp[-2])


# =====================================================================================================================
# ELEPHANT : oreilles a CONTOUR LISSE (forme d'Afrique, lobe pendant) creusees, interieur rose, plis de peau sombres
# (epaule, hanche, flanc, front), trompe a anneaux fins et bout a deux levres, ventre plus sombre, ongles, queue a meche.
ELE = dict(main="8E8F96", dark="6E6F77", inner="D9A3A8", tusk="F2ECDC", nail="E3DCCB", belly="7A7B83", rim="A9AAB1")


def pal_elephant():
    e = ELE
    return palettes_for("Elephant", {e["main"]: "main", e["dark"]: "dark", e["inner"]: "keep", e["tusk"]: "horn", e["nail"]: "light",
                                     e["belly"]: "mid", e["rim"]: "light"})


EAR = [(0.0, 0.42), (0.3, 0.56), (0.62, 0.46), (0.8, 0.14), (0.76, -0.22), (0.56, -0.46), (0.32, -0.6), (0.14, -0.8),
       (0.03, -0.52), (-0.04, 0.02)]


@animal(pal_elephant)
def animal_elephant():
    e = ELE; c, dk = e["main"], e["dark"]
    corps = loft("Corps", c, [(0, -0.82, 1.55, 0.48, 0.48, 0.48), (0, -0.5, 1.6, 0.7, 0.64, 0.6), (0, 0.08, 1.6, 0.76, 0.64, 0.62),
                              (0, 0.58, 1.56, 0.68, 0.58, 0.58), (0, 0.86, 1.5, 0.5, 0.46, 0.46)], verts=12, n=2.2, dome=(0.3, 0.65))
    shell(corps, "Ventre", e["belly"], [((0, 0, 1.18), (0, 0, 1))], d=0.012)
    # plis de peau : bandes sombres en relief derriere l'epaule, devant la cuisse et sur le flanc
    pl = []
    for y0, w in ((-0.36, 0.045), (-0.26, 0.03), (0.4, 0.045), (0.5, 0.03)):
        for k in (1, -1):
            pl.append(shell(corps, "p", dk, band_planes(1, y0 - w / 2, y0 + w / 2) + [((k * 0.3, 0, 0), (-k, 0, 0)), ((0, 0, 1.92), (0, 0, 1)),
                                                                                       ((0, 0, 1.16), (0, 0, -1))], d=0.03))
    join("Pli", dk, pl)
    hb = Vector((0, -0.78, 2.02))
    tete = loft("Tete", c, [(0, -0.72, 2.02, 0.42, 0.44, 0.42), (0, -0.98, 2.02, 0.48, 0.44, 0.46), (0, -1.2, 1.86, 0.38, 0.34, 0.4),
                            (0, -1.3, 1.72, 0.28, 0.24, 0.28)], verts=12, n=2.2, dome=(0.3, 0.2), origin=tuple(hb))
    # rides du front et de l'oeil (piece de tete)
    fr = [shell(tete, "f", dk, [((0, y - 0.012, 0), (0, -1, 0)), ((0, y + 0.012, 0), (0, 1, 0)), ((0, 0, 2.2), (0, 0, -1)),
                                ((0.26, 0, 0), (1, 0, 0)), ((-0.26, 0, 0), (-1, 0, 0))], d=0.014) for y in (-1.14, -1.2)]
    join("Front_Rides", dk, fr, origin=tuple(hb))
    for k in (1, -1):
        rt = Vector((k * 0.44, -0.84, 2.06))
        U = Vector((k * math.cos(0.42), math.sin(0.42), 0.0)); Vv = Vector((0, 0, k))
        out = [(a * 1.12, b * k * 1.12) for a, b in smooth_outline(EAR, 2)]
        ear_disc("Oreille" + G(k), c, rt, U, Vv, out, thick=0.07, cup=0.05, origin=tuple(rt))
        N = U.cross(Vv).normalized()
        cen = Vector((0.4, -0.13))
        inn = [(cen.x + (a * 1.12 - cen.x) * 0.74, (cen.y + (b * 1.12 - cen.y) * 0.74) * k) for a, b in smooth_outline(EAR, 1)]
        ear_disc("Oreille_Dedans" + G(k), e["inner"], rt + N * 0.034 + U * 0.02, U, Vv, inn, thick=0.03, cup=0.05, origin=tuple(rt))
        sweep("Defense" + G(k), e["tusk"], spline([(k * 0.26, -1.22, 1.6), (k * 0.31, -1.48, 1.44), (k * 0.29, -1.72, 1.56)], 2),
              (0.085, 0.03), verts=8)
    tp = spline([(0, -1.28, 1.74), (0, -1.5, 1.46), (0, -1.56, 1.02), (0, -1.48, 0.62), (0, -1.62, 0.42)], 3)
    trunk = sweep("Trompe", c, tp, (0.24, 0.11), verts=9)
    rings = []
    for i in range(2, len(tp) - 2, 3):
        a0, a1 = Vector(tp[i - 1]), Vector(tp[i + 1]); d = (a1 - a0).normalized(); m = Vector(tp[i])
        rings.append(shell(trunk, "r", dk, [(m - d * 0.016, -d), (m + d * 0.016, d)], d=0.01))
    # bout de trompe : deux « doigts » (levres) sombres
    tip = Vector(tp[-1]); dt = (Vector(tp[-1]) - Vector(tp[-2])).normalized()
    rings.append(ell("b", dk, tuple(tip + dt * 0.06), (0.12, 0.08, 0.05), seg=7, rings=4))
    join("Trompe_Plis", dk, rings, origin=tp[0])
    eyes7(0, -1.18, 2.08, 0.3, 0.072, look=(0.55, -0.83, 0.05), rim=e["rim"], origin=tuple(hb), surf=tete)
    for k in (1, -1):
        x = k * 0.46
        for av, y, s_ in (("Av", -0.48, 1.0), ("Ar", 0.56, 1.04)):
            ex = [ell("m", c, (x * 0.95, y, 1.2), (0.3 * s_, 0.34 * s_, 0.42), seg=7, rings=5)]
            limb("Patte_" + av + G(k), c, [(x, y, 1.5), (x, y + (0.04 if av == "Ar" else 0), 0.72), (x, y, 0.2), (x, y - 0.02, 0.0)],
                 [0.3 * s_, 0.24 * s_, 0.24 * s_, 0.28 * s_], verts=9, dome=(0.4, 0.0), extra=ex)
            join("Ongle_" + av + G(k), e["nail"], [ell("o", e["nail"], (x + t * 0.11, y - 0.24 * s_, 0.07), (0.055, 0.045, 0.065), seg=6, rings=4)
                                                   for t in (-1, 0, 1)], origin=(x, y, 0.07))
    tq = [(0, 1.0, 1.82), (0, 1.18, 1.5), (0, 1.21, 1.12)]
    sweep("Queue", c, spline(tq, 2), (0.05, 0.035), verts=6)
    join("Queue_Touffe", dk, [lock(dk, tq[-1], d, 0.16, 0.04, curl=0.1) for d in ((0.2, 0.1, -1), (-0.2, 0.1, -1))], origin=tq[-2])


# =====================================================================================================================
# GIRAFE : taches RETICULEES (grands polygones bruns serres, separes par un reseau fauve clair) sur le corps et le cou,
# ventre et bas des pattes clairs, ossicones a touffe sombre, oreilles creuses, yeux a liseré, mufle clair a naseaux.
GIR = dict(main="E8B45C", dark="9A5A26", light="F3DDB0", hoof="3A2A1E", horn="6A4024", nose="7A5238", belly="F0D6A0")


def pal_giraffe():
    g = GIR
    return palettes_for("Giraffe", {g["main"]: "main", g["dark"]: "dark", g["light"]: "light", g["hoof"]: "keep",
                                    g["horn"]: "deep", g["nose"]: "mid", g["belly"]: "light"})


def _reticulate(src, hexc, rows, axis, seed, r, sides=6, depth=0.2):
    import random
    rnd = random.Random(seed)
    out = []
    for (y, z) in rows:
        jy, jz = rnd.uniform(-0.02, 0.02), rnd.uniform(-0.02, 0.02)
        out.append(shell(src, "s", hexc, patch_planes((0, y + jy, z + jz), axis, r * rnd.uniform(0.88, 1.08), sides=sides,
                                                      rot=rnd.uniform(0, 1.0), depth=depth)))
    return out


@animal(pal_giraffe)
def animal_giraffe():
    g = GIR; c, dk = g["main"], g["dark"]
    corps = loft("Corps", c, [(0, -0.58, 1.9, 0.24, 0.26, 0.28), (0, -0.38, 1.9, 0.35, 0.34, 0.34), (0, 0.08, 1.82, 0.37, 0.3, 0.32),
                              (0, 0.46, 1.74, 0.33, 0.27, 0.28), (0, 0.64, 1.72, 0.27, 0.23, 0.24)], verts=12, n=2.2, dome=(0.3, 0.7))
    shell(corps, "Ventre", g["belly"], [((0, 0, 1.6), (0, 0, 1))], d=0.008)
    cb = (0, -0.42, 2.0)
    neck = [(0, -0.36, 1.9, 0.22, 0.3, 0.28), (0, -0.54, 2.35, 0.16, 0.18, 0.17), (0, -0.72, 2.85, 0.12, 0.13, 0.12),
            (0, -0.86, 3.32, 0.1, 0.11, 0.1), (0, -0.9, 3.46, 0.1, 0.1, 0.1)]
    cou = loft("Cou", c, neck, verts=10, n=2.0, dome=(0.0, 0.3), origin=cb)
    nrm = Vector((0, 0.94, 0.33))
    mane = [(0, -0.5, 2.2, 0.035, 0.05, 0.03)] + [tuple(Vector(p[:3]) + nrm * (p[4] * 0.92)) + (0.035, 0.08, 0.035) for p in neck[1:]]
    loft("Criniere", dk, mane, verts=6, n=2.0, dome=(0.4, 0.5), origin=cb)
    hb = Vector((0, -0.92, 3.5)); hf = Vector((0, -1.36, 3.3))
    tete = loft("Tete", c, [tuple(hb) + (0.17, 0.17, 0.17), tuple(hb.lerp(hf, 0.35)) + (0.195, 0.17, 0.18),
                            tuple(hb.lerp(hf, 0.75)) + (0.145, 0.13, 0.14)], verts=12, n=2.3, dome=(0.5, 0.0), origin=tuple(hb))
    loft("Museau", g["light"], [tuple(hb.lerp(hf, 0.74)) + (0.152, 0.135, 0.145), tuple(hf) + (0.145, 0.125, 0.125)],
         verts=12, n=2.3, per=1, dome=(0.0, 0.6))
    axh = (hf - hb).normalized()
    nz = hf + axh * 0.06 + Vector((0, 0, 0.05))
    nostrils7(g["nose"], 0, nz.y, nz.z, r=0.03, gap=0.07, look=(0, -0.8, 0.4))
    for k in (1, -1):
        b0 = hb + Vector((k * 0.08, 0.02, 0.1))
        sweep("Ossicone" + G(k), c, [tuple(b0), tuple(b0 + Vector((k * 0.03, 0.04, 0.24)))], (0.045, 0.035), verts=6)
        ell("Ossicone_Bout" + G(k), g["horn"], tuple(b0 + Vector((k * 0.03, 0.04, 0.26))), (0.06, 0.06, 0.06), seg=7, rings=4)
        e = tuple(hb + Vector((k * 0.24, 0.04, 0.05)))
        box("Oreille" + G(k), c, e, (0.22, 0.07, 0.1), taper=(0.6, 1), rot=(0.3, k * -0.35, 0), piv=(-k * 0.5, 0, 0), bevel=0.6, seg=1)
        box("Oreille_Dedans" + G(k), g["light"], tuple(Vector(e) + Vector((k * 0.01, -0.03, 0.0))), (0.17, 0.03, 0.065), taper=(0.5, 1),
            rot=(0.3, k * -0.35, 0), piv=(-k * 0.5, 0, 0), bevel=0.5, seg=1)
    ec = hb.lerp(hf, 0.25) + Vector((0, 0, 0.05))
    eyes7(0, ec.y, ec.z, 0.18, 0.064, look=(0.8, -0.55, 0.1), origin=tuple(hb), surf=tete, rim="5A3A20", rim_k=1.3)
    # taches reticulees : rangees en quinconce sur chaque flanc + dos
    sp = []
    for k in (1, -1):
        rows = []
        for j, z in enumerate((2.02, 1.82, 1.63)):
            for i in range(6):
                y = -0.5 + i * 0.21 + (0.105 if j % 2 else 0.0)
                if y > 0.66 or (z < 1.7 and (y < -0.4 or y > 0.55)):
                    continue
                rows.append((y, z))
        sp += _reticulate(corps, dk, rows, (k, 0, 0), 3 + k, 0.1)
    join("Tache", dk, sp)
    nk = []
    for t, k in ((0.1, 1), (0.1, -1), (0.26, 1), (0.3, -1), (0.42, 1), (0.47, -1), (0.58, 1), (0.63, -1), (0.74, 1), (0.79, -1),
                 (0.88, 1), (0.92, -1)):
        p = Vector(neck[0][:3]).lerp(Vector(neck[-1][:3]), t)
        nk.append(shell(cou, "s", dk, patch_planes(tuple(p), (k, 0, 0), 0.105 * (1 - 0.4 * t), sides=6, rot=t * 7, depth=0.0)))
    join("Tache_Cou", dk, nk, origin=cb)
    for k in (1, -1):
        x = k * 0.21
        hoof_leg7("Av", k, c, g["hoof"], (x, -0.38, 1.82), (x, -0.36, 0.78), (x, -0.39, 0.22), (x, -0.41, 0.0),
                  0.12, 0.07, 0.058, hoof_h=0.11, muscle=((x * 0.92, -0.38, 1.56), (0.11, 0.14, 0.27)), verts=7)
        hoof_leg7("Ar", k, c, g["hoof"], (x, 0.44, 1.76), (x, 0.6, 0.82), (x, 0.52, 0.22), (x, 0.5, 0.0),
                  0.12, 0.068, 0.056, hoof_h=0.11, muscle=((x * 0.95, 0.44, 1.64), (0.12, 0.19, 0.24)), verts=7)
    tq = [(0, 0.76, 1.86), (0, 0.9, 1.6), (0, 0.93, 1.3)]
    sweep("Queue", c, spline(tq, 2), (0.035, 0.028), verts=6)
    join("Queue_Touffe", dk, [lock(dk, tq[-1], d, 0.18, 0.04, curl=0.1) for d in ((0.2, 0.1, -1), (-0.2, 0.1, -1))], origin=tq[-2])


# =====================================================================================================================
# LION : criniere en MECHES ETAGEES (fini l'effet « fleur ») : collerette ronde + deux rangs de meches effilees qui partent
# du tour de la face vers l'arriere et le bas (de plus en plus longues vers le cou et le poitrail, deux tons), toupet sur
# le front ; museau a coussinets clairs, nez sombre, trait de bouche, menton ; yeux ambres a liseré ; ventre clair ;
# pattes articulees (coude, poignet, jarret) a doigts ; queue a touffe en meches.
LIO = dict(main="DCA44A", dark="8C4E1E", mane2="A9622A", light="F3DFB0", nose="4A2C22", paw="EBC27C", rim="B8782E", belly="EED09A")


def pal_lion():
    l = LIO
    return palettes_for("Lion", {l["main"]: "main", l["dark"]: "dark", l["mane2"]: "mid", l["light"]: "keep", l["nose"]: "keep",
                                 l["paw"]: "light", l["rim"]: "mid", l["belly"]: "light"})


def mane_locks(hexc, C, rx, rz, n, y_back, length, dirk, phase=0.0, arc=(0.0, 2 * math.pi), r0=0.07, curl=0.35, grow=0.6):
    """Rang de meches autour de la face (ellipse rx, rz centree en C, reculee de y_back) : direction = vers l'exterieur
    (dirk[0]) + vers l'arriere (dirk[1]) + vers le bas (dirk[2]) ; plus longues en bas (grow)."""
    C = Vector(C); out = []
    for i in range(n):
        a = arc[0] + (arc[1] - arc[0]) * (i + 0.5 + phase) / n
        rad = Vector((math.sin(a), 0, math.cos(a)))
        p = C + Vector((rad.x * rx, y_back, rad.z * rz))
        low = (1 - math.cos(a)) / 2  # 0 en haut, 1 en bas
        d = rad * dirk[0] + Vector((0, dirk[1], 0)) + Vector((0, 0, -dirk[2]))
        out.append(lock(hexc, tuple(p), tuple(d), length * (1 + grow * low), r0 * (1 + 0.3 * low), curl=curl))
    return out


@animal(pal_lion)
def animal_lion():
    l = LIO; c, dk = l["main"], l["dark"]
    corps = cat_body(c, -0.5, 0.78, 1.0, 0.37, 0.34)
    shell(corps, "Ventre", l["belly"], [((0, 0, 0.8), (0, 0, 1))], d=0.01)
    hy, hz = -0.76, 1.38
    F = (0, hy + 0.02, hz - 0.02)
    ell("Criniere", dk, (0, hy + 0.2, hz + 0.0), (0.54, 0.48, 0.64), seg=10, rings=6)
    # rang 1 (pres de la face, ton moyen) et rang 2 (derriere, sombre, plus long) ; bavette sous le menton ; meches epaisses
    # en flammes (pas d'epines) qui se chevauchent
    r1 = mane_locks(l["mane2"], F, 0.38, 0.44, 9, 0.04, 0.24, (1.0, 0.6, 0.2), r0=0.11, curl=0.3)
    r2 = mane_locks(dk, F, 0.46, 0.52, 8, 0.24, 0.3, (0.85, 0.95, 0.3), phase=0.5, r0=0.12, curl=0.35)
    bib = [lock(l["mane2"], (x, hy + 0.12, hz - 0.42), (x * 0.8, 0.25, -1), 0.3, 0.1, curl=0.2) for x in (-0.13, 0.13)]
    top = [lock(dk, (x, hy - 0.02, hz + 0.32), (x * 1.5, 0.55, 0.7), 0.26, 0.1, curl=0.45) for x in (-0.1, 0.1)]
    join("Criniere_Meches", l["mane2"], r1 + bib, origin=(0, hy + 0.14, hz))
    join("Criniere_Touffes", dk, r2 + top, origin=(0, hy + 0.14, hz))
    for k in (1, -1):
        ell("Oreille" + G(k), c, (k * 0.29, hy - 0.06, hz + 0.34), (0.11, 0.065, 0.11), seg=8, rings=5, piv=(k * 0.29, hy - 0.06, hz + 0.25))
        ell("Oreille_Dedans" + G(k), l["light"], (k * 0.29, hy - 0.115, hz + 0.33), (0.065, 0.02, 0.065), seg=6, rings=4,
            piv=(k * 0.29, hy - 0.06, hz + 0.25))
    tete = loft("Tete", c, [(0, hy + 0.05, hz, 0.33, 0.33, 0.31), (0, hy - 0.22, hz + 0.02, 0.36, 0.33, 0.33), (0, hy - 0.42, hz - 0.04, 0.3, 0.24, 0.28)],
                verts=12, n=2.3, dome=(0.3, 0.4), origin=(0, hy + 0.1, hz))
    # museau : deux coussinets clairs + menton
    # coussinets et menton clairs : une seule piece (budget de pieces v6 + 10 %)
    join("Joue", l["light"], [ell("j", l["light"], (k * 0.1, hy - 0.52, hz - 0.12), (0.12, 0.1, 0.1), seg=8, rings=5) for k in (1, -1)]
         + [ell("m", l["light"], (0, hy - 0.46, hz - 0.28), (0.12, 0.1, 0.08), seg=7, rings=4)], origin=(0, hy + 0.1, hz))
    box("Nez", l["nose"], (0, hy - 0.63, hz - 0.02), (0.17, 0.07, 0.1), taper=(1.2, 1), btaper=(0.45, 1), bevel=0.6, seg=1)
    mouth_line(l["nose"], [(-0.15, hy - 0.55, hz - 0.21), (0, hy - 0.63, hz - 0.18), (0.15, hy - 0.55, hz - 0.21)], r=0.015)
    eyes7(0, hy - 0.45, hz + 0.1, 0.16, 0.064, look=(0.35, -0.93, 0.05), rim=l["rim"], rim_k=1.35, origin=(0, hy + 0.1, hz), surf=tete)
    cat_legs(c, l["paw"], 0.25, -0.28, 0.56, 1.02, rf=0.17, rb=0.18)
    tq = [(0, 0.82, 1.16), (0, 1.16, 1.0), (0, 1.36, 0.72), (0, 1.48, 0.86)]
    sweep("Queue", c, spline(tq, 2), (0.045, 0.035), verts=6)
    join("Queue_Touffe", dk, [lock(dk, tq[-1], d, 0.16, 0.06, curl=0.1) for d in ((0.3, 0.6, 0.6), (-0.3, 0.6, 0.6), (0, 0.9, -0.2))],
         origin=tq[-2])


# =====================================================================================================================
# RHINOCEROS : plis de peau CONTRASTES (bourrelets sombres en relief, obliques, derriere l'epaule, devant la cuisse, au cou
# et aux genoux) + ventre sombre, oreilles en cornet creuses (interieur rose), cornes a arete et pointe plus claire,
# levre superieure pointue, yeux a liseré, naseaux, trois doigts par pied, queue a meche.
RHI = dict(main="8E9197", dark="4E5158", horn="D8CDB4", hoof="4A4C52", inner="C9989C", tip="ECE4D0", belly="777A80", rim="B0B3B9")


def pal_rhino():
    r = RHI
    return palettes_for("Rhino", {r["main"]: "main", r["dark"]: "dark", r["horn"]: "horn", r["hoof"]: "deep", r["inner"]: "keep",
                                  r["tip"]: "keep", r["belly"]: "mid", r["rim"]: "light"})


def _slant(y0, w, tilt):
    """Bande oblique (plans inclines de tilt rad vers l'arriere en montant)."""
    n = Vector((0, math.cos(tilt), -math.sin(tilt)))
    a = Vector((0, y0, 1.0))
    return [(tuple(a - n * w / 2), tuple(-n)), (tuple(a + n * w / 2), tuple(n))]


@animal(pal_rhino)
def animal_rhino():
    r = RHI; c, dk = r["main"], r["dark"]
    corps = loft("Corps", c, [(0, -0.92, 1.12, 0.4, 0.38, 0.36), (0, -0.62, 1.2, 0.6, 0.52, 0.5), (0, -0.1, 1.16, 0.66, 0.48, 0.52),
                              (0, 0.45, 1.14, 0.62, 0.46, 0.48), (0, 0.82, 1.14, 0.48, 0.4, 0.4)], verts=12, n=2.3, dome=(0.3, 0.7))
    shell(corps, "Ventre", r["belly"], [((0, 0, 0.8), (0, 0, 1))], d=0.012)
    pl = []
    for y0, tilt, w in ((-0.42, 0.35, 0.1), (-0.27, 0.3, 0.05), (0.42, -0.3, 0.1), (0.56, -0.25, 0.05)):
        for k in (1, -1):
            pl.append(shell(corps, "p", dk, _slant(y0, w, tilt) + [((k * 0.3, 0, 0), (-k, 0, 0)), ((0, 0, 1.48), (0, 0, 1)),
                                                                     ((0, 0, 0.82), (0, 0, -1))], d=0.05))
    pl.append(shell(corps, "p", dk, band_planes(1, -0.86, -0.78), d=0.055))
    pl.append(shell(corps, "p", dk, band_planes(1, -0.74, -0.7) + [((0, 0, 1.3), (0, 0, 1))], d=0.04))
    join("Pli", dk, pl)
    hb = Vector((0, -0.9, 1.3))
    tete = loft("Tete", c, [(0, -0.86, 1.3, 0.36, 0.33, 0.35), (0, -1.12, 1.18, 0.39, 0.31, 0.33), (0, -1.4, 1.0, 0.31, 0.25, 0.28),
                            (0, -1.6, 0.88, 0.25, 0.19, 0.22)], verts=12, n=2.3, dome=(0.3, 0.35), origin=tuple(hb))
    shell(tete, "Pli_Joue", dk, band_planes(1, -1.1, -1.03) + [((0, 0, 1.25), (0, 0, 1))], d=0.035, origin=tuple(hb))
    # levre superieure pointue (rhinoceros noir) + levre inferieure
    loft("Levre", c, [(0, -1.6, 0.86, 0.2, 0.12, 0.12), (0, -1.72, 0.8, 0.12, 0.09, 0.09), (0, -1.78, 0.74, 0.05, 0.05, 0.05)],
         verts=8, per=1, dome=(0.0, 0.5), origin=(0, -1.6, 0.86))
    mouth_line(dk, [(-0.2, -1.5, 0.74), (0, -1.66, 0.72), (0.2, -1.5, 0.74)], r=0.02)
    hb1 = Vector((0, -1.46, 1.16))
    hp = spline([tuple(hb1), tuple(hb1 + Vector((0, -0.1, 0.36))), tuple(hb1 + Vector((0, 0.04, 0.72)))], 3)
    h1 = sweep("Corne_Avant", r["horn"], hp, (0.2, 0.035), verts=8, squash=0.8)
    hb2 = Vector((0, -1.18, 1.38))
    hp2 = [tuple(hb2), tuple(hb2 + Vector((0, -0.02, 0.15))), tuple(hb2 + Vector((0, 0.03, 0.3)))]
    h2 = sweep("Corne_Arriere", r["horn"], hp2, (0.13, 0.03), verts=8, squash=0.8)
    # pointes claires (corne polie) : une piece de tete
    join("Corne_Pointes", r["tip"], [shell(h1, "t", r["tip"], [(hp[4], tuple((Vector(hp[3]) - Vector(hp[4])).normalized()))], d=0.006),
                                     shell(h2, "t", r["tip"], [(tuple(Vector(hp2[1]) + Vector((0, 0, 0.06))), (0, 0, -1))], d=0.006)],
         origin=tuple(hb))
    for k in (1, -1):
        ear_leaf("Oreille" + G(k), c, (k * 0.21, -0.86, 1.5), (k * 0.3, 0.1, 1.0), 0.28, 0.17, 0.06, inner=r["inner"],
                 face=(k * 0.3, -1, 0.0), curl=0.0)
    eyes7(0, -1.24, 1.18, 0.345, 0.066, look=(1, -0.3, 0.1), rim=r["rim"], origin=tuple(hb), surf=tete)
    nostrils7("2E3036", 0, -1.7, 0.96, r=0.04, gap=0.12, look=(0, -1, 0.2))
    for k in (1, -1):
        x = k * 0.4
        hoof_leg7("Av", k, c, None, (x, -0.58, 1.2), (x, -0.56, 0.5), (x, -0.59, 0.18), (x, -0.61, 0.0),
                  0.24, 0.17, 0.16, hoof_h=0.0, muscle=((x * 0.98, -0.57, 0.88), (0.22, 0.28, 0.34)))
        toes("Sabot_Av" + G(k), r["hoof"], x, -0.61 - 0.12, 0.09, n=3, spread=0.1, z=0.06, origin=(x, -0.61, 0.13))
        hoof_leg7("Ar", k, c, None, (x, 0.52, 1.2), (x, 0.7, 0.55), (x, 0.62, 0.18), (x, 0.59, 0.0),
                  0.25, 0.16, 0.16, hoof_h=0.0, muscle=((x, 0.5, 0.95), (0.24, 0.36, 0.38)))
        toes("Sabot_Ar" + G(k), r["hoof"], x, 0.59 - 0.12, 0.09, n=3, spread=0.1, z=0.06, origin=(x, 0.59, 0.13))
    tq = [(0, 0.98, 1.42), (0, 1.12, 1.18), (0, 1.14, 0.96)]
    sweep("Queue", c, spline(tq, 2), (0.045, 0.035), verts=6)
    join("Queue_Touffe", dk, [lock(dk, tq[-1], d, 0.14, 0.04, curl=0.1) for d in ((0.2, 0.1, -1), (-0.2, 0.1, -1))], origin=tq[-2])


# =====================================================================================================================
# HIPPOPOTAME : dos plus sombre, ventre et joues roses (3 tons), gueule a commissure marquee et dents, naseaux et yeux
# sur des bosses (yeux a liseré rose), petites oreilles creuses, quatre doigts, queue aplatie a meche.
HIP = dict(main="8E7C99", dark="6E5E7A", light="D9A2B0", tooth="F6F1E4", inner="C77E8E", rim="D9A2B0")


def pal_hippo():
    h = HIP
    return palettes_for("Hippo", {h["main"]: "main", h["dark"]: "dark", h["light"]: "light", h["tooth"]: "keep", h["inner"]: "keep"})


@animal(pal_hippo)
def animal_hippo():
    h = HIP; c, dk = h["main"], h["dark"]
    corps = loft("Corps", c, [(0, -0.82, 0.98, 0.5, 0.45, 0.42), (0, -0.52, 1.0, 0.7, 0.55, 0.55), (0, 0.1, 1.0, 0.75, 0.56, 0.56),
                              (0, 0.6, 0.98, 0.68, 0.52, 0.52), (0, 0.9, 0.96, 0.5, 0.42, 0.42)], verts=12, n=2.3, dome=(0.3, 0.7))
    shell(corps, "Ventre", h["light"], [((0, 0, 0.6), (0, 0, 1))], d=0.01)
    hb = Vector((0, -0.8, 1.2))
    tete = loft("Tete", c, [(0, -0.78, 1.2, 0.46, 0.4, 0.37), (0, -1.04, 1.18, 0.45, 0.33, 0.35), (0, -1.3, 1.08, 0.55, 0.3, 0.33),
                            (0, -1.52, 1.05, 0.58, 0.29, 0.31), (0, -1.64, 1.03, 0.52, 0.25, 0.27)], verts=12, n=2.4, dome=(0.2, 0.35),
                origin=tuple(hb))
    # joues roses de part et d'autre du mufle (piece de tete)
    join("Joue", h["light"], [shell(tete, "j", h["light"], [((k * 0.36, 0, 0), (-k, 0, 0)), ((0, -1.2, 0), (0, 1, 0)),
                                                           ((0, 0, 1.06), (0, 0, 1))], d=0.008) for k in (1, -1)], origin=tuple(hb))
    loft("Machoire", h["light"], [(0, -0.98, 0.79, 0.36, 0.08, 0.1), (0, -1.3, 0.75, 0.5, 0.09, 0.12), (0, -1.58, 0.76, 0.48, 0.08, 0.1)],
         verts=12, n=2.6, dome=(0.3, 0.4), origin=(0, -0.95, 0.86))
    mouth_line(dk, [(-0.46, -1.04, 0.86), (-0.5, -1.4, 0.84), (0, -1.7, 0.86), (0.5, -1.4, 0.84), (0.46, -1.04, 0.86)], r=0.022)
    for k in (1, -1):
        sweep("Dent" + G(k), h["tooth"], [(k * 0.36, -1.6, 0.82), (k * 0.38, -1.66, 1.0)], (0.05, 0.02), verts=6)
    bo = [ell("b", c, (k * 0.27, -0.98, 1.5), (0.16, 0.16, 0.13), seg=8, rings=5) for k in (1, -1)]
    bn = [ell("b", c, (k * 0.21, -1.5, 1.3), (0.13, 0.13, 0.08), seg=7, rings=4) for k in (1, -1)]
    join("Bosse_Oeil", c, bo, origin=tuple(hb))
    join("Bosse_Narine", c, bn, origin=tuple(hb))
    nostrils7(dk, 0, -1.54, 1.37, r=0.055, gap=0.21, look=(0, -0.3, 1.0))
    for k in (1, -1):
        e = (k * 0.32, -0.76, 1.6)
        box("Oreille" + G(k), c, e, (0.12, 0.08, 0.13), taper=(0.7, 0.8), piv=(0, 0, -0.5), bevel=0.7, seg=1)
        box("Oreille_Dedans" + G(k), h["inner"], (k * 0.32, -0.805, 1.61), (0.07, 0.02, 0.085), bevel=0.4, seg=1)
    eyes7(0, -1.06, 1.54, 0.28, 0.07, look=(0.35, -0.9, 0.25), rim=h["light"], rim_k=1.3, origin=tuple(hb))
    for k in (1, -1):
        x = k * 0.48
        for av, y in (("Av", -0.48), ("Ar", 0.58)):
            ex = [ell("m", c, (x * 0.95, y, 0.72), (0.28, 0.32, 0.32), seg=7, rings=5)]
            limb("Patte_" + av + G(k), c, [(x, y, 0.95), (x, y, 0.42), (x, y - 0.02, 0.0)], [0.27, 0.22, 0.25], verts=9,
                 dome=(0.4, 0.0), extra=ex)
            join("Ongle_" + av + G(k), h["light"], [ell("o", h["light"], (x + t * 0.085, y - 0.24, 0.06), (0.045, 0.04, 0.055), seg=6, rings=4)
                                                    for t in (-1.5, -0.5, 0.5, 1.5)], origin=(x, y, 0.06))
    loft("Queue", c, [(0, 1.18, 1.05, 0.05, 0.05, 0.05), (0, 1.26, 0.9, 0.06, 0.03, 0.03), (0, 1.3, 0.78, 0.08, 0.02, 0.02)], verts=6, per=1,
         dome=(0.0, 0.3), origin=(0, 1.16, 1.08))


# =====================================================================================================================
# AUTRUCHE : plumes en LONGUES PLUMES PLATES qui retombent (ailes et queue en eventail : fini les « perles »), collerette
# blanche a la base du cou, cuisses roses nues, yeux a cils (blanc + pupille), bec plat a commissure, deux doigts dont un
# grand a ongle sombre.
OST = dict(main="2C2A2E", white="F4F0E6", skin="E2B4A2", beak="E6A574", eye="FFFFFF", shade="D8D2C6", nail="4A3A32")


def pal_ostrich():
    o = OST
    return palettes_for("Ostrich", {o["main"]: "main", o["white"]: "keep", o["skin"]: "keep", o["beak"]: "keep", o["shade"]: "keep",
                                    o["nail"]: "keep"})


@animal(pal_ostrich)
def animal_ostrich():
    o = OST
    loft("Corps", o["main"], [(0, -0.42, 1.48, 0.28, 0.28, 0.3), (0, -0.18, 1.46, 0.42, 0.38, 0.4), (0, 0.2, 1.5, 0.4, 0.36, 0.34),
                              (0, 0.48, 1.58, 0.26, 0.24, 0.22)], verts=12, n=2.1, dome=(0.5, 0.6))
    for k in (1, -1):
        sh = (k * 0.32, -0.05, 1.6)
        # aile : couverture noire + longues plumes blanches qui retombent sur le flanc (axe de largeur vertical)
        ell("Aile" + G(k), o["main"], (k * 0.38, 0.12, 1.56), (0.09, 0.3, 0.2), seg=8, rings=5, rot=(-0.3, 0, k * 0.08), piv=sh)
        sp = []
        for i, (dy, dz, ln, w) in enumerate(((0.0, 0.06, 0.5, 0.1), (0.08, -0.02, 0.56, 0.11), (0.16, -0.1, 0.5, 0.1), (0.04, 0.14, 0.42, 0.09))):
            sp.append(((k * 0.46, -0.04 + dy, 1.62 + dz), (k * 0.3, 1.0, 0.15 - 0.1 * i), ln * 1.15, w * 1.2, 0.024, 0.45, (0, 0.2, 1)))
        plumes("Aile_Plume" + G(k), o["white"], sp, sh)
    # queue : eventail de plumes blanches relevees qui retombent (bouffant)
    sp = []
    for i, a in enumerate((-0.55, -0.28, 0.0, 0.28, 0.55)):
        sp.append(((a * 0.12, 0.44, 1.66), (math.sin(a), 0.8, 0.75 - abs(a) * 0.5), 0.46, 0.12, 0.025, 0.9, (math.cos(a), -math.sin(a) * 0.2, 0)))
    for a in (-0.3, 0.3):
        sp.append(((a * 0.1, 0.42, 1.6), (math.sin(a), 1.0, 0.1), 0.38, 0.1, 0.022, 0.8, (1, 0, 0)))
    plumes("Queue", o["white"], sp, (0, 0.48, 1.6))
    # collerette blanche a la base du cou (meches courtes vers le bas)
    loft("Cou_Col", o["white"], [(0, -0.37, 1.9, 0.15, 0.06, 0.05), (0, -0.4, 1.95, 0.16, 0.07, 0.06), (0, -0.43, 2.0, 0.13, 0.05, 0.05)],
         verts=10, n=2.0, per=1, dome=(0.5, 0.5), origin=(0, -0.3, 1.66))
    neck = spline([(0, -0.3, 1.66), (0, -0.44, 2.05), (0, -0.38, 2.42), (0, -0.48, 2.66)], 3)
    sweep("Cou", o["skin"], neck, (0.11, 0.07), verts=8)
    hy, hz = -0.54, 2.76
    tete = loft("Tete", o["skin"], [(0, hy + 0.12, hz, 0.13, 0.13, 0.12), (0, hy - 0.04, hz + 0.01, 0.16, 0.14, 0.13), (0, hy - 0.16, hz - 0.03, 0.11, 0.09, 0.1)],
                verts=10, per=2, dome=(0.5, 0.2), origin=(0, hy + 0.12, hz - 0.05))
    ell("Huppe", o["main"], (0, hy + 0.04, hz + 0.15), (0.07, 0.1, 0.05), seg=6, rings=4)
    loft("Bec", o["beak"], [(0, hy - 0.14, hz - 0.04, 0.1, 0.05, 0.05), (0, hy - 0.34, hz - 0.07, 0.085, 0.035, 0.035)], verts=10, n=2.8, per=1,
         dome=(0.0, 0.6))
    mouth_line("9A6A4A", [(-0.1, hy - 0.14, hz - 0.075), (0, hy - 0.36, hz - 0.085), (0.1, hy - 0.14, hz - 0.075)], r=0.01)
    eyes7(0, hy - 0.04, hz + 0.04, 0.13, 0.062, look=(0.8, -0.55, 0.1), white=o["eye"], origin=(0, hy + 0.12, hz - 0.05), surf=tete,
          sink=0.1)
    # cils : arc sombre au-dessus de chaque oeil (piece de tete « Sourcil »)
    join("Sourcil", o["main"], [sweep("c", o["main"], [(k * 0.12, hy + 0.0, hz + 0.1), (k * 0.155, hy - 0.06, hz + 0.115), (k * 0.13, hy - 0.11, hz + 0.1)],
                                      (0.014, 0.01), verts=4) for k in (1, -1)], origin=(0, hy + 0.12, hz - 0.05))
    for k in (1, -1):
        x = k * 0.2
        ell("Cuisse" + G(k), o["skin"], (x * 1.1, 0.18, 1.12), (0.15, 0.2, 0.24), seg=8, rings=5, piv=(x, 0.18, 1.3))
        limb("Jambe" + G(k), o["skin"], [(x, 0.2, 1.0), (x, 0.32, 0.6), (x, 0.08, 0.1)], [0.07, 0.075, 0.05], verts=7, dome=(0.3, 0.3))
        join("Pied" + G(k), o["skin"], [ell("p", o["skin"], (x + 0.02, -0.06, 0.05), (0.07, 0.17, 0.05), seg=6, rings=4),
                                        ell("p", o["skin"], (x + k * 0.07, -0.02, 0.04), (0.04, 0.1, 0.035), seg=6, rings=4)],
             origin=(x, 0.08, 0.1))
        ell("Pied_Ongle" + G(k), o["nail"], (x + 0.02, -0.22, 0.04), (0.035, 0.04, 0.03), seg=5, rings=3, piv=(x, 0.08, 0.1))


# =====================================================================================================================
# CROCODILE : flancs clairs (dos vert sombre a plaques, ventre creme : 3 tons), commissure sombre, dents en zigzag,
# naseaux au bout du museau, yeux jaunes a pupille fente sur des arcades, doigts sombres, crete de queue.
CRO = dict(main="4E8A43", dark="356B33", light="D8D59C", tooth="FAF7EE", eye="F2E8A0", mouth="C76E6E", flank="7FA85A")


def pal_crocodile():
    k_ = CRO
    return palettes_for("Crocodile", {k_["main"]: "main", k_["dark"]: "dark", k_["light"]: "light", k_["tooth"]: "keep",
                                      k_["eye"]: "keep", k_["mouth"]: "keep", k_["flank"]: "mid"})


@animal(pal_crocodile)
def animal_crocodile():
    k_ = CRO; c, dk = k_["main"], k_["dark"]
    corps = loft("Corps", c, [(0, -0.74, 0.42, 0.28, 0.17, 0.15), (0, -0.45, 0.44, 0.46, 0.22, 0.2), (0, 0.05, 0.44, 0.52, 0.22, 0.2),
                              (0, 0.5, 0.42, 0.4, 0.2, 0.18), (0, 0.72, 0.4, 0.3, 0.17, 0.16)], verts=12, n=2.7, dome=(0.2, 0.3))
    shell(corps, "Ventre", k_["light"], [((0, 0, 0.32), (0, 0, 1))], d=0.01)
    join("Flanc", k_["flank"], [shell(corps, "f", k_["flank"], [((0, 0, 0.32), (0, 0, -1)), ((0, 0, 0.42), (0, 0, 1)), ((k * 0.2, 0, 0), (-k, 0, 0))],
                                      d=0.008) for k in (1, -1)])
    tst = [(0, 0.62, 0.42, 0.3, 0.17, 0.16), (0.08, 0.98, 0.38, 0.22, 0.15, 0.13), (0.26, 1.28, 0.33, 0.14, 0.13, 0.1),
           (0.48, 1.36, 0.27, 0.08, 0.1, 0.06), (0.72, 1.32, 0.23, 0.035, 0.06, 0.03)]
    loft("Queue", c, tst, verts=10, n=2.6, dome=(0.0, 0.4), origin=(0, 0.62, 0.42))
    tp = _cr([t_[:3] for t_ in tst], 3)
    th = _cr([(t_[4],) for t_ in tst], 3)
    join("Queue_Crete", dk, [box("p", dk, (tp[i][0] + sx * 0.05 * (1 - i / len(tp)), tp[i][1], tp[i][2] + th[i][0] * 0.95), (0.05, 0.08, 0.08),
                                 taper=(0.3, 0.5), bevel=0.0) for i in range(1, len(tp) - 2, 2) for sx in ((-1, 1) if i < 6 else (0,))],
         origin=(0, 0.62, 0.42))
    join("Plaque_Dos", dk, [box("p", dk, (x, y, 0.64 - abs(x) * 0.25), (0.09, 0.11, 0.07), taper=(0.45, 0.6), bevel=0.0)
                            for y in (-0.5, -0.28, -0.06, 0.16, 0.38, 0.58) for x in (-0.24, -0.09, 0.09, 0.24)])
    hb = Vector((0, -0.7, 0.46))
    tete = loft("Tete", c, [(0, -0.68, 0.46, 0.3, 0.17, 0.12), (0, -0.9, 0.47, 0.28, 0.15, 0.1), (0, -1.14, 0.43, 0.17, 0.08, 0.07),
                            (0, -1.32, 0.41, 0.15, 0.07, 0.06), (0, -1.44, 0.41, 0.17, 0.08, 0.06)], verts=12, n=2.6, dome=(0.0, 0.35),
                origin=tuple(hb))
    loft("Machoire", k_["light"], [(0, -0.7, 0.33, 0.28, 0.05, 0.07), (0, -1.1, 0.33, 0.16, 0.04, 0.05), (0, -1.4, 0.33, 0.16, 0.04, 0.05)],
         verts=10, n=2.6, dome=(0.0, 0.35), origin=(0, -0.66, 0.36))
    teeth = []
    for k in (1, -1):
        for j in range(5):
            y = -0.85 - j * 0.13
            w = 0.27 - 0.13 * min(1, (j * 0.14 + 0.15) / 0.5) + (0.02 if j == 4 else 0)
            teeth.append(box("d", k_["tooth"], (k * w * 0.95, y, 0.37 if j % 2 else 0.35), (0.04, 0.04, 0.07), taper=(0.35, 0.35),
                             rot=(math.pi if j % 2 else 0, 0, 0), bevel=0.0))
    join("Dent", k_["tooth"], teeth)
    mouth_line(dk, [(-0.29, -0.7, 0.37), (-0.25, -0.95, 0.36), (-0.16, -1.2, 0.355), (-0.17, -1.44, 0.36), (0, -1.5, 0.37),
                    (0.17, -1.44, 0.36), (0.16, -1.2, 0.355), (0.25, -0.95, 0.36), (0.29, -0.7, 0.37)], r=0.016)
    join("Arcade", c, [ell("a", c, (k * 0.15, -0.88, 0.6), (0.11, 0.12, 0.09), seg=8, rings=5) for k in (1, -1)], origin=tuple(hb))
    nostrils7(dk, 0, -1.44, 0.5, r=0.035, gap=0.06, look=(0, -0.2, 1))
    eyes7(0, -0.93, 0.66, 0.15, 0.058, look=(0.45, -0.85, 0.3), white=k_["eye"], origin=tuple(hb), flat=0.5)
    for k in (1, -1):
        for av, y in (("Av", -0.42), ("Ar", 0.48)):
            s_ = 1.0 if av == "Av" else 1.12
            limb("Patte_" + av + G(k), c, [(k * 0.3, y, 0.44), (k * 0.58, y + 0.04, 0.34), (k * 0.62, y - 0.04, 0.08)],
                 [0.12 * s_, 0.1 * s_, 0.075 * s_], verts=8, dome=(0.4, 0.3))
            join("Pied_" + av + G(k), dk, [ell("o", dk, (k * 0.62 + math.sin(a) * 0.12, y - 0.06 - math.cos(a) * 0.12, 0.04), (0.04, 0.07, 0.035),
                                               seg=5, rings=4, rot=(0, 0, -a)) for a in (-0.7, 0.0, 0.7)]
                 + [ell("o", dk, (k * 0.62, y - 0.04, 0.05), (0.08, 0.08, 0.05), seg=6, rings=4)], origin=(k * 0.62, y - 0.04, 0.08))


# =====================================================================================================================
# GORILLE : moins sombre (gris-brun plus clair, poitrail et visage clairs), dos ARRONDI (bosse des epaules) a selle
# argentee ovale (plus de plaque plate), crete sagittale, arcades sourcilieres, museau et naseaux, yeux, bras lisses (plus de
# bosses), poings et pieds sombres.
GOR = dict(main="6A6A77", dark="44444F", light="B8B8C4", face="8A746C", eye="FFFFFF", chest="7A7280")


def pal_gorilla():
    g = GOR
    return palettes_for("Gorilla", {g["main"]: "main", g["dark"]: "dark", g["light"]: "light", g["face"]: "keep", g["chest"]: "mid"},
                        override={"Neon": {"light": (80, 240, 120)}, "Magma": {"light": (250, 110, 30)}, "Spectral": {"light": (255, 255, 255)},
                                  "Mousse": {"main": (58, 112, 58)}})


@animal(pal_gorilla)
def animal_gorilla():
    g = GOR; c, dk = g["main"], g["dark"]
    corps = loft("Corps", c, [(0, 0.4, 0.92, 0.34, 0.3, 0.3), (0, 0.26, 1.22, 0.47, 0.42, 0.36), (0, 0.04, 1.52, 0.6, 0.46, 0.34),
                              (0, -0.12, 1.72, 0.52, 0.34, 0.26)], verts=12, n=2.3, dome=(0.5, 0.5))
    # selle argentee : tache ovale sur le bas du dos (plans en polygone autour de l'axe dos-haut)
    shell(corps, "Dos", g["light"], patch_planes((0, 0.36, 1.32), (0, 0.85, 0.55), 0.36, sides=9, rot=0.2, depth=0.5, sx=1.25), d=0.02)
    shell(corps, "Ventre", g["chest"], [((0, -0.12, 0), (0, 1, 0)), ((0.3, 0, 0), (1, 0, 0)), ((-0.3, 0, 0), (-1, 0, 0)), ((0, 0, 1.62), (0, 0, 1)),
                                        ((0, 0, 1.05), (0, 0, -1))], d=0.015)
    hb = Vector((0, -0.2, 1.92))
    tete = loft("Tete", c, [(0, -0.12, 1.96, 0.24, 0.26, 0.24), (0, -0.3, 1.96, 0.29, 0.27, 0.27), (0, -0.44, 1.88, 0.24, 0.2, 0.24)],
                verts=12, n=2.3, dome=(0.5, 0.2), origin=tuple(hb))
    loft("Crete", c, [(0, -0.36, 2.12, 0.08, 0.06, 0.06), (0, -0.18, 2.26, 0.12, 0.12, 0.08), (0, 0.0, 2.14, 0.1, 0.06, 0.06)], verts=8, per=2,
         dome=(0.5, 0.5), origin=tuple(hb))
    vis = loft("Visage", g["face"], [(0, -0.42, 1.88, 0.24, 0.19, 0.23), (0, -0.52, 1.85, 0.22, 0.17, 0.21)], verts=12, per=1, dome=(0.0, 0.45))
    loft("Front", dk, [(-0.22, -0.47, 2.0, 0.07, 0.06, 0.04), (0, -0.54, 2.03, 0.08, 0.07, 0.04), (0.22, -0.47, 2.0, 0.07, 0.06, 0.04)],
         verts=8, dome=(0.4, 0.4))
    ell("Museau", g["face"], (0, -0.6, 1.77), (0.17, 0.11, 0.11), seg=8, rings=5)
    nostrils7(dk, 0, -0.7, 1.8, r=0.035, gap=0.05, look=(0, -1, 0.2))
    mouth_line(dk, [(-0.12, -0.62, 1.7), (0, -0.68, 1.69), (0.12, -0.62, 1.7)], r=0.014)
    for k in (1, -1):
        ell("Oreille" + G(k), g["face"], (k * 0.29, -0.26, 1.94), (0.04, 0.06, 0.07), seg=6, rings=4)
    eyes7(0, -0.57, 1.93, 0.11, 0.052, look=(0.15, -1, 0.0), white=g["eye"], origin=tuple(hb), surf=[tete, vis], sink=0.15)
    for k in (1, -1):
        sh = (k * 0.56, -0.12, 1.62)
        el = (k * 0.78, 0.02, 1.02)
        wr = (k * 0.72, -0.36, 0.36)
        ex = [ell("m", c, (k * 0.6, -0.1, 1.42), (0.21, 0.21, 0.27), seg=7, rings=5)]
        limb("Bras" + G(k), c, [sh, (k * 0.7, -0.04, 1.3), el, (k * 0.76, -0.16, 0.7), wr, (k * 0.72, -0.4, 0.26)],
             [0.2, 0.18, 0.15, 0.18, 0.16, 0.15], verts=9, dome=(0.5, 0.2), extra=ex, per=1)
        box("Poing" + G(k), dk, (k * 0.72, -0.42, 0.13), (0.3, 0.32, 0.26), bevel=0.85, seg=2, piv=(0, 0, 0.5))
        limb("Jambe" + G(k), c, [(k * 0.3, 0.36, 0.95), (k * 0.36, 0.16, 0.52), (k * 0.32, 0.36, 0.16)], [0.2, 0.17, 0.13], verts=9,
             dome=(0.4, 0.3), extra=[ell("m", c, (k * 0.32, 0.3, 0.72), (0.2, 0.24, 0.26), seg=7, rings=5)])
        box("Pied" + G(k), dk, (k * 0.32, 0.26, 0.06), (0.26, 0.42, 0.12), piv=(0, 0.3, 0.5), bevel=0.7, seg=1)


# =====================================================================================================================
# TIGRE : rayures plus nombreuses et plus fines qui suivent le corps (doubles par endroits, obliques sur la cuisse),
# ventre, joues en collerette et museau blancs, nez rose, trait de bouche, yeux ambres a liseré, oreilles a dos noir et
# tache blanche, pattes articulees (coude, jarret) a doigts et rayees, queue annelee a bout noir.
TIG = dict(main="EC8A2E", dark="231C18", white="F7F1E6", nose="D9747A", paw="F2E6D2", rim="C8862A")


def pal_tiger():
    t = TIG
    return palettes_for("Tiger", {t["main"]: "main", t["dark"]: "dark", t["white"]: "keep", t["nose"]: "keep", t["paw"]: "keep",
                                  t["rim"]: "main"})


@animal(pal_tiger)
def animal_tiger():
    t = TIG; c, dk = t["main"], t["dark"]
    corps = cat_body(c, -0.55, 0.82, 0.98, 0.38, 0.34)
    shell(corps, "Ventre", t["white"], [((0, 0, 0.78), (0, 0, 1))], d=0.01)
    hy, hz = -0.8, 1.34
    tete = loft("Tete", c, [(0, hy + 0.12, hz, 0.33, 0.33, 0.31), (0, hy - 0.14, hz + 0.02, 0.38, 0.33, 0.33), (0, hy - 0.36, hz - 0.04, 0.31, 0.25, 0.28)],
                verts=12, n=2.3, dome=(0.3, 0.4), origin=(0, hy + 0.15, hz))
    jo = []
    for k in (1, -1):
        jo.append(ell("j", t["white"], (k * 0.26, hy - 0.12, hz - 0.12), (0.17, 0.16, 0.14), seg=7, rings=4))
        d = Vector((k * 0.8, 0.45, -0.35)).normalized()
        jo.append(ell("j", t["white"], tuple(Vector((k * 0.34, hy - 0.06, hz - 0.17)) + d * 0.03), (0.06, 0.05, 0.11), seg=5, rings=3,
                      rot=tuple(d.to_track_quat("Z", "Y").to_euler())))
        ell("Oreille" + G(k), dk, (k * 0.26, hy + 0.02, hz + 0.31), (0.1, 0.06, 0.1), seg=8, rings=5, piv=(k * 0.26, hy + 0.02, hz + 0.23))
        ell("Oreille_Dedans" + G(k), t["white"], (k * 0.26, hy - 0.03, hz + 0.3), (0.065, 0.025, 0.065), seg=6, rings=4,
            piv=(k * 0.26, hy + 0.02, hz + 0.23))
    join("Joue", t["white"], jo, origin=(0, hy + 0.15, hz))
    loft("Museau", t["white"], [(0, hy - 0.34, hz - 0.1, 0.21, 0.14, 0.17), (0, hy - 0.5, hz - 0.12, 0.2, 0.13, 0.16)],
         verts=12, n=2.4, per=1, dome=(0.0, 0.55))
    box("Nez", t["nose"], (0, hy - 0.61, hz - 0.03), (0.15, 0.06, 0.09), taper=(1.2, 1), btaper=(0.5, 1), bevel=0.6, seg=1)
    mouth_line(dk, [(-0.15, hy - 0.5, hz - 0.21), (0, hy - 0.6, hz - 0.17), (0.15, hy - 0.5, hz - 0.21)], r=0.014)
    eyes7(0, hy - 0.42, hz + 0.1, 0.17, 0.062, look=(0.35, -0.93, 0.05), rim=t["rim"], rim_k=1.35, origin=(0, hy + 0.15, hz), surf=tete)
    tr = [shell(tete, "r", dk, wedge_planes(hy + yy, hz + 0.2, lean=0, spread=0.1)) for yy in (-0.1, 0.02, 0.12)]
    for k in (1, -1):
        tr.append(shell(tete, "r", dk, wedge_planes(hy - 0.02, hz - 0.04, lean=0.3, spread=0.08, axis_x=(k, 0.28))))
    join("Tete_Raies", dk, tr, origin=(0, hy + 0.3, hz))
    rs = []
    for y, ln, sp, zl in ((-0.42, -0.15, 0.05, 0.86), (-0.28, -0.08, 0.045, 0.84), (-0.16, -0.02, 0.05, 0.84), (-0.04, 0.04, 0.045, 0.85),
                          (0.08, 0.1, 0.05, 0.84), (0.2, 0.16, 0.045, 0.86), (0.32, 0.24, 0.05, 0.86), (0.44, 0.34, 0.045, 0.86),
                          (0.56, 0.48, 0.045, 0.88), (0.68, 0.65, 0.04, 0.9), (0.78, 0.85, 0.04, 0.94)):
        rs.append(shell(corps, "r", dk, wedge_planes(y, zl, lean=ln, spread=sp)))
    join("Rayure", dk, rs)
    legs = cat_legs(c, t["paw"], 0.25, -0.33, 0.6, 1.0, rf=0.17, rb=0.18)
    leg_rings(legs, dk, (0.4, 0.6), thick=0.05)
    pts = spline([(0, 0.84, 1.12), (0, 1.2, 0.98), (0, 1.42, 1.1), (0, 1.54, 1.35)], 3)
    q = sweep("Queue", c, pts, (0.065, 0.05), verts=6)

    def band(i):
        d = (Vector(pts[i + 1]) - Vector(pts[i - 1])).normalized()
        return shell(q, "r", dk, [(tuple(Vector(pts[i]) - d * 0.03), tuple(-d)), (tuple(Vector(pts[i]) + d * 0.03), tuple(d))], d=0.01)
    join("Queue_Anneau", dk, [band(i) for i in (2, 4, 6, 8)] + [ell("r", dk, pts[-1], (0.075, 0.075, 0.08), seg=7, rings=4)], origin=pts[0])


if __name__ == "__main__":
    finish("manifest_animaux_base")
