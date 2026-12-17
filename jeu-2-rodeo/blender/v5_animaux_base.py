# Rodeo V5 (ART BIBLE V3) : lot « animaux de base » (les plus vus du jeu de base), refaits en Blender.
# Buffle, Zebre, Elephant, Girafe, Lion (male a criniere), Rhinoceros, Hippopotame, Autruche (bipede), Crocodile,
# Gorille, Tigre. Style planche cible (art_planche_style_cible.jpg) : volumes arrondis, grosse tete, yeux noirs a reflet,
# pattes courtes et epaisses, couleur par piece (suffixe __RRGGBB). Pieces nommees pour AnimGroups (Corps, Tete, Cou,
# Queue, Patte_AvG/Patte_AvD/Patte_ArG/Patte_ArD, Jambe_G/D, Bras_G/D, Oreille, Corne, Criniere, Trompe, Defense,
# Machoire...), origine a l'articulation. Palettes de VARIANTES (Variants.lua) : table hexBase -> hexVariante par
# variante, ecrite dans le manifest et dans src/ReplicatedStorage/WildRush/VariantPalettes.lua (recoloration par piece).
# Usage : /tmp/bpyenv/bin/python blender/v5_animaux_base.py art/out/animaux_base --preview art/out/preview/animaux_base [animal_buffalo ...]
import os, sys, re, json, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from v5_kit_animaux_base import *
from v5_kit_animaux_base import _cr

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))


# ---------------------------------------------------------------- variantes (source unique : Variants.lua)
def _read_variants():
    src = open(os.path.join(ROOT, "src", "ReplicatedStorage", "WildRush", "Variants.lua"), encoding="utf-8").read()
    out = {}
    cur = None
    for line in src.splitlines():
        m = re.match(r"^\t(\w+) = \{\s*$", line)
        if m:
            cur = m.group(1); out[cur] = []; continue
        m = re.match(r'^\t\t\{ "(\w+)", "[^"]*", "(\w+)", \{ (\d+), (\d+), (\d+) \}, \{ (\d+), (\d+), (\d+) \} \},', line)
        if m and cur:
            g = m.groups()
            out[cur].append((g[0], g[1], tuple(int(v) for v in g[2:5]), tuple(int(v) for v in g[5:8])))
    return out


VARIANTS = _read_variants()


def _hx(rgb):
    return "%02X%02X%02X" % tuple(max(0, min(255, int(round(v)))) for v in rgb)


def _rgb(h):
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16))


def _mix(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


GOLD, PEARL = (242, 196, 70), (250, 246, 232)


def palettes_for(species, roles, override=None):
    """roles : {hexBase: role}. Roles : main, dark, light (main eclairci), deep (dark assombri), mid (entre main et dark),
    horn (cornes/defenses/sabots clairs : dore pour Legendary, nacre pour Epic), keep (inchange).
    override : {cle_variante: {role: (r,g,b)}} pour forcer une couleur (ex. buffle Nocturne presque noir).
    Retour : {cle_variante: {hexBase: hexVariante}} (Base = identite, pour verification)."""
    out = {}
    for key, rarity, main, dark in VARIANTS[species]:
        o = (override or {}).get(key, {})
        main = o.get("main", main); dark = o.get("dark", dark)
        col = {
            "main": main, "dark": dark,
            "light": o.get("light", _mix(main, (255, 250, 240), 0.45)),
            "deep": o.get("deep", _mix(dark, (0, 0, 0), 0.35)),
            "mid": o.get("mid", _mix(main, dark, 0.5)),
        }
        mp = {}
        for hexb, role in roles.items():
            if key == "Base":
                mp[hexb] = hexb; continue
            if role == "keep":
                mp[hexb] = hexb
            elif role == "horn":
                if rarity == "Legendary":
                    mp[hexb] = _hx(o.get("horn", GOLD))
                elif rarity == "Epic":
                    mp[hexb] = _hx(o.get("horn", PEARL))
                else:
                    mp[hexb] = _hx(o.get("horn", _rgb(hexb)))
            else:
                mp[hexb] = _hx(col[role])
        out[key] = mp
    return out


# ---------------------------------------------------------------- briques communes
def off(c, rot, v):
    """Point c + R(rot) v (repere local d'une piece tournee)."""
    return tuple(Vector(c) + Euler(rot, "XYZ").to_matrix() @ Vector(v))


def legs4(c, hoof, xs, yf, yb, top, bottom, w, d, hoof_h=0.12, back_scale=1.05, hoof_name="Sabot", taper=0.82,
          fy=0.0, toes=None):
    """Quatre pattes epaisses (origine en haut = epaule/hanche) + sabots/pieds. Patte_AvG/AvD (avant), Patte_ArG/ArD.
    Retour : {"AvG": objet, ...} (pour les rayures)."""
    out = {}
    for k in (1, -1):
        for av, y, s in (("Av", yf, 1.0), ("Ar", yb, back_scale)):
            h = top - bottom
            out[av + G(k)] = box("Patte_" + av + G(k), c, (k * xs, y, bottom + h / 2), (w * s, d * s, h), btaper=(taper, taper),
                                 piv=(0, 0, 0.5), bevel=0.55, seg=2)
            if hoof:
                box(hoof_name + "_" + av + G(k), hoof, (k * xs, y - fy, hoof_h / 2), (w * s * taper * 1.12, d * s * taper * 1.2, hoof_h),
                    piv=(0, 0, 0.5), bevel=0.45, seg=1)
            if toes:
                join("Ongle_" + av + G(k), toes, [ell("o", toes, (k * xs + t * w * s * 0.27, y - d * s * taper * 0.47, 0.07),
                                                    (w * 0.1, 0.05, 0.07), seg=6, rings=4) for t in (-1, 0, 1)],
                     origin=(k * xs, y, 0.07))
    return out


def tail(c, tuft, pts, r0=0.05, r1=0.035, tuft_r=(0.09, 0.09, 0.14)):
    sweep("Queue", c, spline(pts, 2), (r0, r1), verts=6)
    if tuft:
        ell("Queue_Touffe", tuft, pts[-1], tuft_r, seg=8, rings=5, piv=pts[-2])


def nostrils(c, x, y, z, r=0.04, gap=0.08):
    for k in (1, -1):
        ell("Narine" + G(k), c, (x + k * gap, y, z), (r, r * 0.6, r * 0.8), seg=6, rings=4)


def leg_rings(legs, hexc, zs, thick=0.05, name="Rayure_Patte_"):
    """Anneaux colles aux pattes (rayures du zebre / du tigre) : une piece par patte (suit la patte)."""
    for key, o in legs.items():
        parts = [shell(o, "r", hexc, band_planes(2, z - thick / 2, z + thick / 2), d=0.012) for z in zs]
        join(name + key[:2] + "_" + key[2:], hexc, parts, origin=tuple(o.location))


# =====================================================================================================================
# BUFFLE (base brune ; « Nocturne » presque noir = la variante noire demandee)
BUF = dict(main="6E5038", mid="5C4230", dark="3B2B20", light="9A7A5C", horn="DCCFB4", hoof="2A211B", nose="2B211A")


def pal_buffalo():
    b = BUF
    return palettes_for("Buffalo", {b["main"]: "main", b["mid"]: "mid", b["dark"]: "dark", b["light"]: "light", b["horn"]: "horn",
                                    b["hoof"]: "deep", b["nose"]: "keep"},
                        override={"Nocturne": {"main": (44, 44, 54), "mid": (34, 34, 42), "dark": (24, 24, 30), "light": (82, 84, 98)},
                                  "Cendre": {"light": (170, 170, 176)}})


@animal(pal_buffalo)
def animal_buffalo():
    b = BUF; c, dk = b["main"], b["dark"]
    # corps en loft : poitrail profond, garrot bossu, ventre rentre, croupe ronde (plus de « boite »)
    loft("Corps", c, [(0, -0.92, 1.0, 0.36, 0.32, 0.32), (0, -0.66, 1.06, 0.56, 0.44, 0.44), (0, -0.2, 1.04, 0.62, 0.42, 0.46),
                      (0, 0.3, 1.02, 0.58, 0.36, 0.4), (0, 0.72, 1.04, 0.5, 0.34, 0.36)],
         verts=14, n=2.3, dome=(0.3, 0.75))
    loft("Bosse", b["mid"], [(0, -0.9, 1.22, 0.26, 0.16, 0.16), (0, -0.6, 1.3, 0.5, 0.3, 0.2), (0, -0.22, 1.3, 0.52, 0.26, 0.2),
                             (0, 0.12, 1.22, 0.44, 0.18, 0.16)], verts=12, dome=(0.5, 0.7))
    hy, hz = -1.02, 1.0
    # tete basse et lourde : un seul volume du front au mufle (plus de tete et museau en deux blocs)
    loft("Tete", c, [(0, hy + 0.12, hz + 0.08, 0.3, 0.3, 0.3), (0, hy - 0.12, hz + 0.02, 0.37, 0.31, 0.3),
                     (0, hy - 0.38, hz - 0.14, 0.31, 0.25, 0.27), (0, hy - 0.52, hz - 0.26, 0.26, 0.2, 0.22)],
         verts=12, n=2.4, dome=(0.4, 0.2), origin=(0, hy + 0.15, hz + 0.05))
    loft("Museau", b["light"], [(0, hy - 0.5, hz - 0.26, 0.265, 0.2, 0.22), (0, hy - 0.66, hz - 0.35, 0.27, 0.18, 0.19)],
         verts=12, n=2.6, per=1, dome=(0.0, 0.5))
    nostrils(b["nose"], 0, hy - 0.77, hz - 0.29, r=0.055, gap=0.13)
    # bosse frontale (« boss ») et cornes en crochet : tombent sur les cotes puis remontent
    loft("Corne_Front", b["horn"], [(-0.36, hy + 0.04, hz + 0.3, 0.1, 0.08, 0.08), (0, hy + 0.0, hz + 0.36, 0.14, 0.12, 0.1),
                                     (0.36, hy + 0.04, hz + 0.3, 0.1, 0.08, 0.08)], verts=10, dome=(0.3, 0.3))
    for k in (1, -1):
        sweep("Corne" + G(k), b["horn"], spline([(k * 0.3, hy + 0.04, hz + 0.32), (k * 0.6, hy + 0.06, hz + 0.24),
                                                (k * 0.78, hy - 0.0, hz + 0.0), (k * 0.82, hy - 0.14, hz - 0.12),
                                                (k * 0.88, hy - 0.3, hz + 0.08)], 2), (0.13, 0.03), verts=8)
        ell("Oreille" + G(k), c, (k * 0.48, hy + 0.12, hz - 0.04), (0.16, 0.06, 0.09), seg=8, rings=5, rot=(0, k * 0.35, 0),
            piv=(k * 0.33, hy + 0.12, hz - 0.0))
        ell("Oreille_Dedans" + G(k), b["light"], (k * 0.5, hy + 0.09, hz - 0.05), (0.11, 0.03, 0.055), seg=8, rings=5,
            rot=(0, k * 0.35, 0), piv=(k * 0.33, hy + 0.12, hz - 0.0))
    eye_pair(0, hy - 0.2, hz + 0.06, 0.25, r=0.07, look=(0.7, -0.7, 0))
    # pattes articulees : epaule/avant-bras muscles -> genou -> canon fin -> boulet -> sabot evase
    for k in (1, -1):
        x = k * 0.36
        hoof_leg("Av", k, c, b["hoof"], (x, -0.55, 1.15), (x, -0.53, 0.46), (x, -0.57, 0.2), (x, -0.6, 0.0),
                 0.22, 0.135, 0.11, hoof_h=0.13, muscle=((x * 1.05, -0.53, 0.82), (0.2, 0.25, 0.32)))
        hoof_leg("Ar", k, c, b["hoof"], (x, 0.5, 1.15), (x * 0.95, 0.72, 0.5), (x * 0.95, 0.64, 0.2), (x * 0.95, 0.6, 0.0),
                 0.22, 0.13, 0.105, hoof_h=0.13, muscle=((x * 1.06, 0.5, 0.92), (0.22, 0.34, 0.36)))
    tail(c, dk, [(0, 0.98, 1.22), (0, 1.12, 1.0), (0, 1.15, 0.66)], 0.06, 0.04, tuft_r=(0.09, 0.09, 0.15))


# =====================================================================================================================
# ZEBRE
ZEB = dict(main="EEEBE0", dark="26221F", nose="3A3633", hoof="1E1B19", inner="E8B9B0")


def pal_zebra():
    z = ZEB
    return palettes_for("Zebra", {z["main"]: "main", z["dark"]: "dark", z["nose"]: "deep", z["hoof"]: "keep", z["inner"]: "keep"})


@animal(pal_zebra)
def animal_zebra():
    z = ZEB; c, dk = z["main"], z["dark"]
    corps = loft("Corps", c, [(0, -0.6, 1.12, 0.22, 0.24, 0.26), (0, -0.4, 1.12, 0.34, 0.3, 0.34), (0, 0.05, 1.12, 0.38, 0.3, 0.36),
                              (0, 0.45, 1.14, 0.36, 0.3, 0.32), (0, 0.72, 1.14, 0.3, 0.26, 0.28)], verts=14, n=2.2, dome=(0.4, 0.75))
    cb = (0, -0.48, 1.26)
    neck = [(0, -0.36, 1.14, 0.24, 0.3, 0.3), (0, -0.6, 1.5, 0.19, 0.23, 0.2), (0, -0.76, 1.8, 0.15, 0.18, 0.15),
            (0, -0.84, 1.98, 0.14, 0.16, 0.14)]
    cou = loft("Cou", c, neck, verts=10, n=2.1, dome=(0.0, 0.3), origin=cb)
    # criniere dressee le long du bord superieur du cou
    nrm = Vector((0, 0.91, 0.41))
    mane = [tuple(Vector(p[:3]) + nrm * (p[4] * 1.05)) + (0.045, 0.14, 0.05) for p in neck[1:]]
    mane = [(0, -0.47, 1.42, 0.04, 0.06, 0.04)] + mane + [(0, -0.9, 2.16, 0.04, 0.09, 0.04)]
    loft("Criniere", dk, mane, verts=8, n=2.0, dome=(0.4, 0.5), origin=cb)
    hb = Vector((0, -0.86, 2.04)); hf = Vector((0, -1.36, 1.64))
    head = [tuple(hb) + (0.19, 0.17, 0.17), tuple(hb.lerp(hf, 0.35)) + (0.22, 0.18, 0.19), tuple(hb.lerp(hf, 0.75)) + (0.16, 0.14, 0.15)]
    tete = loft("Tete", c, head, verts=12, n=2.3, dome=(0.5, 0.0), origin=tuple(hb))
    loft("Museau", z["nose"], [tuple(hb.lerp(hf, 0.74)) + (0.162, 0.142, 0.152), tuple(hf) + (0.15, 0.13, 0.13)],
         verts=12, n=2.3, per=1, dome=(0.0, 0.6))
    axh = (hf - hb).normalized()
    nz = hf + axh * 0.06 + Vector((0, 0, 0.04))
    nostrils("1A1715", 0, nz.y, nz.z, r=0.035, gap=0.08)
    for k in (1, -1):
        e = tuple(hb + Vector((k * 0.13, 0.04, 0.12)))
        ear = box("Oreille" + G(k), c, e, (0.15, 0.08, 0.3), taper=(0.4, 0.55), btaper=(0.8, 0.9), rot=(-0.15, k * 0.35, 0),
                  piv=(0, 0, -0.5), bevel=0.6, seg=1)
        shell(ear, "Oreille_Bout" + G(k), dk, [((0, 0, e[2] + 0.08), (0, 0, -1))], d=0.01, origin=tuple(ear.location))
    ec = hb.lerp(hf, 0.22) + Vector((0, 0, 0.06))
    eye_pair(0, ec.y, ec.z, 0.19, r=0.06, look=(0.8, -0.6, 0))
    # rayures collees au corps (le ventre reste blanc), au cou et sur le chanfrein ; croupe en chevrons
    rs = [shell(corps, "r", dk, wedge_planes(y, 0.9, lean=ln, spread=sp)) for y, ln, sp in
          ((-0.44, -0.15, 0.075), (-0.24, -0.08, 0.08), (-0.04, 0.0, 0.08), (0.16, 0.1, 0.08), (0.36, 0.25, 0.075), (0.56, 0.45, 0.07),
           (0.74, 0.7, 0.06))]
    join("Rayure", dk, rs)
    ax = Vector((0, -0.36, 0.83)).normalized()
    cn = []
    for t in (0.18, 0.4, 0.62, 0.84):
        p0 = Vector(cb) + ax * (t * 0.9)
        cn.append(shell(cou, "r", dk, [(p0 - ax * 0.042, -ax), (p0 + ax * 0.042, ax)], d=0.012))
    join("Rayure_Cou", dk, cn, origin=cb)
    tr = []
    for t in (0.12, 0.3, 0.48):
        p0 = hb.lerp(hf, t)
        tr.append(shell(tete, "r", dk, [(p0 - axh * 0.035, -axh), (p0 + axh * 0.035, axh), (p0 + Vector((0, 0, -0.02)), Vector((0, 0, -1)))], d=0.012))
    join("Tete_Raies", dk, tr, origin=tuple(hb))
    legs = {}
    for k in (1, -1):
        x = k * 0.21
        legs["Av" + G(k)] = hoof_leg("Av", k, c, z["hoof"], (x, -0.42, 1.15), (x, -0.4, 0.5), (x, -0.44, 0.2), (x, -0.46, 0.0),
                                     0.13, 0.075, 0.06, hoof_h=0.11, muscle=((x * 0.92, -0.42, 0.92), (0.12, 0.16, 0.25)))
        legs["Ar" + G(k)] = hoof_leg("Ar", k, c, z["hoof"], (x, 0.48, 1.2), (x, 0.64, 0.55), (x, 0.57, 0.2), (x, 0.54, 0.0),
                                     0.13, 0.07, 0.06, hoof_h=0.11, muscle=((x * 0.95, 0.46, 1.0), (0.14, 0.22, 0.29)))
    leg_rings(legs, dk, (0.3, 0.46, 0.66))
    tail(c, dk, [(0, 0.86, 1.32), (0, 1.0, 1.1), (0, 1.03, 0.84)], 0.04, 0.03, tuft_r=(0.06, 0.06, 0.13))


# =====================================================================================================================
# GIRAFE
GIR = dict(main="E2A548", dark="8A5226", light="F3DDB0", hoof="3A2A1E", horn="6A4024", nose="7A5238")


def pal_giraffe():
    g = GIR
    return palettes_for("Giraffe", {g["main"]: "main", g["dark"]: "dark", g["light"]: "light", g["hoof"]: "keep",
                                    g["horn"]: "deep", g["nose"]: "mid"})


@animal(pal_giraffe)
def animal_giraffe():
    g = GIR; c, dk = g["main"], g["dark"]
    # dos en pente (garrot haut, croupe basse), long cou raccorde au poitrail, pattes fines a genoux marques
    corps = loft("Corps", c, [(0, -0.58, 1.9, 0.24, 0.26, 0.28), (0, -0.38, 1.9, 0.35, 0.34, 0.34), (0, 0.08, 1.82, 0.37, 0.3, 0.32),
                              (0, 0.46, 1.74, 0.33, 0.27, 0.28), (0, 0.64, 1.72, 0.27, 0.23, 0.24)], verts=14, n=2.2, dome=(0.3, 0.7))
    cb = (0, -0.42, 2.0)
    neck = [(0, -0.36, 1.9, 0.22, 0.3, 0.28), (0, -0.54, 2.35, 0.16, 0.18, 0.17), (0, -0.72, 2.85, 0.12, 0.13, 0.12),
            (0, -0.86, 3.32, 0.1, 0.11, 0.1), (0, -0.9, 3.46, 0.1, 0.1, 0.1)]
    cou = loft("Cou", c, neck, verts=10, n=2.0, dome=(0.0, 0.3), origin=cb)
    nrm = Vector((0, 0.94, 0.33))
    mane = [(0, -0.5, 2.2, 0.035, 0.05, 0.03)] + [tuple(Vector(p[:3]) + nrm * (p[4] * 0.92)) + (0.035, 0.08, 0.035) for p in neck[1:]]
    loft("Criniere", dk, mane, verts=8, n=2.0, dome=(0.4, 0.5), origin=cb)
    hb = Vector((0, -0.92, 3.5)); hf = Vector((0, -1.36, 3.3))
    tete = loft("Tete", c, [tuple(hb) + (0.17, 0.17, 0.17), tuple(hb.lerp(hf, 0.35)) + (0.195, 0.17, 0.18),
                            tuple(hb.lerp(hf, 0.75)) + (0.145, 0.13, 0.14)], verts=12, n=2.3, dome=(0.5, 0.0), origin=tuple(hb))
    loft("Museau", g["light"], [tuple(hb.lerp(hf, 0.74)) + (0.152, 0.135, 0.145), tuple(hf) + (0.145, 0.125, 0.125)],
         verts=12, n=2.3, per=1, dome=(0.0, 0.6))
    axh = (hf - hb).normalized()
    nz = hf + axh * 0.05 + Vector((0, 0, 0.04))
    nostrils(g["nose"], 0, nz.y, nz.z, r=0.03, gap=0.07)
    for k in (1, -1):
        b0 = hb + Vector((k * 0.08, 0.02, 0.1))
        sweep("Ossicone" + G(k), c, [tuple(b0), tuple(b0 + Vector((k * 0.03, 0.04, 0.24)))], (0.045, 0.035), verts=6)
        ell("Ossicone_Bout" + G(k), g["horn"], tuple(b0 + Vector((k * 0.03, 0.04, 0.26))), (0.06, 0.06, 0.055), seg=8, rings=5)
        box("Oreille" + G(k), c, tuple(hb + Vector((k * 0.24, 0.04, 0.05))), (0.22, 0.07, 0.1), taper=(0.6, 1), rot=(0.3, k * -0.35, 0),
            piv=(-k * 0.5, 0, 0), bevel=0.6, seg=1)
    ec = hb.lerp(hf, 0.25) + Vector((0, 0, 0.05))
    eye_pair(0, ec.y, ec.z, 0.18, r=0.062, look=(0.8, -0.6, 0))
    # taches irregulieres (7 cotes, rayon variable) : flancs, dos, cou
    sp = []
    for k in (1, -1):
        for (y, z, r) in ((-0.36, 1.98, 0.11), (-0.12, 1.72, 0.12), (0.02, 2.0, 0.1), (0.28, 1.8, 0.12), (0.5, 1.96, 0.09),
                          (-0.34, 1.68, 0.08), (0.5, 1.6, 0.08), (0.12, 1.56, 0.07)):
            sp.append(shell(corps, "s", dk, patch_planes((0, y, z), (k, 0, 0), r, sides=7, rot=y * 3 + z)))
    for (x, y, r) in ((0.14, -0.2, 0.1), (-0.15, 0.14, 0.11), (0.1, 0.44, 0.09)):
        sp.append(shell(corps, "s", dk, patch_planes((x, y, 2.1), (0, 0, 1), r, sides=7, rot=x * 5)))
    join("Tache", dk, sp)
    nk = []
    for t, k in ((0.15, 1), (0.3, -1), (0.45, 1), (0.6, -1), (0.75, 1), (0.22, -1), (0.52, -1), (0.38, 1), (0.68, -1), (0.85, -1), (0.9, 1)):
        p = Vector(neck[0][:3]).lerp(Vector(neck[-1][:3]), t)
        nk.append(shell(cou, "s", dk, patch_planes(tuple(p), (k, 0, 0), 0.07 * (1 - 0.3 * t), sides=7, rot=t * 7, depth=0.0)))
    join("Tache_Cou", dk, nk, origin=cb)
    for k in (1, -1):
        x = k * 0.21
        hoof_leg("Av", k, c, g["hoof"], (x, -0.38, 1.82), (x, -0.36, 0.78), (x, -0.39, 0.22), (x, -0.41, 0.0),
                 0.12, 0.07, 0.058, hoof_h=0.11, muscle=((x * 0.92, -0.38, 1.56), (0.11, 0.14, 0.27)))
        hoof_leg("Ar", k, c, g["hoof"], (x, 0.44, 1.76), (x, 0.6, 0.82), (x, 0.52, 0.22), (x, 0.5, 0.0),
                 0.12, 0.068, 0.056, hoof_h=0.11, muscle=((x * 0.95, 0.44, 1.64), (0.12, 0.19, 0.24)))
    tail(c, dk, [(0, 0.76, 1.86), (0, 0.9, 1.6), (0, 0.93, 1.3)], 0.035, 0.028, tuft_r=(0.06, 0.06, 0.13))


# =====================================================================================================================
# ELEPHANT
ELE = dict(main="8E8F96", dark="6E6F77", inner="D9A3A8", tusk="F2ECDC", nail="E3DCCB")


def pal_elephant():
    e = ELE
    return palettes_for("Elephant", {e["main"]: "main", e["dark"]: "dark", e["inner"]: "keep", e["tusk"]: "horn", e["nail"]: "light"})


@animal(pal_elephant)
def animal_elephant():
    e = ELE; c, dk = e["main"], e["dark"]
    # gros tonneau arrondi (dos voute, croupe ronde), tete en dome, trompe annelee, pattes en colonnes evasees au pied
    loft("Corps", c, [(0, -0.82, 1.55, 0.48, 0.48, 0.48), (0, -0.5, 1.6, 0.7, 0.64, 0.6), (0, 0.08, 1.6, 0.76, 0.64, 0.62),
                      (0, 0.58, 1.56, 0.68, 0.58, 0.58), (0, 0.86, 1.5, 0.5, 0.46, 0.46)], verts=14, n=2.2, dome=(0.3, 0.65))
    hb = Vector((0, -0.78, 2.02))
    loft("Tete", c, [(0, -0.72, 2.02, 0.42, 0.44, 0.42), (0, -0.98, 2.02, 0.48, 0.44, 0.46), (0, -1.2, 1.86, 0.38, 0.34, 0.4),
                     (0, -1.3, 1.72, 0.28, 0.24, 0.28)], verts=14, n=2.2, dome=(0.3, 0.2), origin=tuple(hb))
    for k in (1, -1):
        ec = (k * 0.82, -0.82, 1.98)
        ell("Oreille" + G(k), c, ec, (0.52, 0.07, 0.62), seg=12, rings=6, rot=(0, k * 0.25, k * 0.5), piv=(k * 0.44, -0.82, 2.08))
        ell("Oreille_Dedans" + G(k), e["inner"], (k * 0.84, -0.88, 1.96), (0.38, 0.03, 0.46), seg=10, rings=6, rot=(0, k * 0.25, k * 0.5),
            piv=(k * 0.44, -0.82, 2.08))
        sweep("Defense" + G(k), e["tusk"], spline([(k * 0.26, -1.22, 1.6), (k * 0.31, -1.48, 1.44), (k * 0.29, -1.72, 1.56)], 2),
              (0.085, 0.03), verts=8)
    tp = spline([(0, -1.28, 1.74), (0, -1.5, 1.46), (0, -1.56, 1.02), (0, -1.48, 0.62), (0, -1.62, 0.42)], 3)
    trunk = sweep("Trompe", c, tp, (0.24, 0.11), verts=10)
    rings = []
    for i in range(2, len(tp) - 2, 3):
        a0, a1 = Vector(tp[i - 1]), Vector(tp[i + 1]); d = (a1 - a0).normalized(); m = Vector(tp[i])
        rings.append(shell(trunk, "r", dk, [(m - d * 0.022, -d), (m + d * 0.022, d)], d=0.012))
    join("Trompe_Plis", dk, rings, origin=tp[0])
    eye_pair(0, -1.18, 2.08, 0.3, r=0.075, look=(0.5, -0.86, 0))
    for k in (1, -1):
        x = k * 0.46
        for av, y, s_ in (("Av", -0.48, 1.0), ("Ar", 0.56, 1.04)):
            ex = [ell("m", c, (x * 0.95, y, 1.2), (0.3 * s_, 0.34 * s_, 0.42), seg=8, rings=6)]
            limb("Patte_" + av + G(k), c, [(x, y, 1.5), (x, y + (0.04 if av == "Ar" else 0), 0.72), (x, y, 0.2), (x, y - 0.02, 0.0)],
                 [0.3 * s_, 0.24 * s_, 0.24 * s_, 0.28 * s_], verts=10, dome=(0.4, 0.0), extra=ex)
            join("Ongle_" + av + G(k), e["nail"], [ell("o", e["nail"], (x + t * 0.11, y - 0.24 * s_, 0.07), (0.055, 0.045, 0.065), seg=6, rings=4)
                                                   for t in (-1, 0, 1)], origin=(x, y, 0.07))
    tail(c, dk, [(0, 1.0, 1.82), (0, 1.18, 1.5), (0, 1.21, 1.12)], 0.05, 0.035, tuft_r=(0.07, 0.07, 0.12))


# =====================================================================================================================
# LION (male, criniere)
LIO = dict(main="DCA44A", dark="8C4E1E", mane2="A9622A", light="F3DFB0", nose="4A2C22", paw="EBC27C")


def pal_lion():
    l = LIO
    return palettes_for("Lion", {l["main"]: "main", l["dark"]: "dark", l["mane2"]: "mid", l["light"]: "keep", l["nose"]: "keep", l["paw"]: "light"})


def feline_body(c, y0, y1, z, w, h, chest=1.18, waist=0.86):
    """Corps de felin : poitrail profond, taille fine, croupe ronde (loft)."""
    L = y1 - y0
    return loft("Corps", c, [(0, y0 - 0.12, z + 0.16, w * 0.5, h * 0.55, h * 0.6), (0, y0, z + 0.03, w * 0.78, h * 0.85, h * 0.9), (0, y0 + L * 0.2, z, w * chest, h * 1.0, h * 1.1),
                             (0, y0 + L * 0.55, z + 0.02, w * waist, h * 0.86, h * 0.76), (0, y0 + L * 0.85, z + 0.02, w, h * 0.92, h * 0.86),
                             (0, y1, z, w * 0.72, h * 0.7, h * 0.7)], verts=14, n=2.2, dome=(0.3, 0.7))


def feline_legs(c, pawc, x, yf, yb, ztop, rf=0.15, rb=0.16, legs_out=None):
    """Pattes de felin : epaule et cuisse musclees qui s'affinent vers le poignet, pied ovale."""
    out = legs_out if legs_out is not None else {}
    for k in (1, -1):
        xx = k * x
        out["Av" + G(k)] = paw_leg("Av", k, c, pawc, (xx, yf, ztop), (xx, yf + 0.03, ztop * 0.48), (xx, yf - 0.01, 0.14),
                                   rf, rf * 0.66, rf * 0.56, muscle=((xx * 0.94, yf + 0.02, ztop * 0.78), (rf * 0.85, rf * 1.2, ztop * 0.3)))
        out["Ar" + G(k)] = paw_leg("Ar", k, c, pawc, (xx, yb, ztop), (xx, yb + 0.18, ztop * 0.45), (xx, yb + 0.08, 0.14),
                                   rb, rb * 0.6, rb * 0.5, muscle=((xx * 0.96, yb, ztop * 0.8), (rb * 0.9, rb * 1.7, ztop * 0.32)))
    return out


def tufts(name, hexc, center, radius, n, z_scale=1.0, size=0.14, tilt=0.0, y_off=0.0, arc=(0, 2 * math.pi), origin=None,
          phase=0.0, seg=6):
    """Couronne de touffes en goutte (meches arrondies) autour de `center` dans le plan XZ, pointes vers l'exterieur."""
    cs = []
    C = Vector(center)
    for i in range(n):
        a = arc[0] + (arc[1] - arc[0]) * (i + 0.5 + phase) / n
        d = Vector((math.sin(a), tilt, math.cos(a) * z_scale)).normalized()
        p0 = C + Vector((math.sin(a) * radius, y_off, math.cos(a) * radius * z_scale)) + d * size * 0.5
        cs.append(ell("t", hexc, tuple(p0), (size * 0.62, size * 0.5, size * 1.15), seg=seg, rings=4,
                      rot=tuple(d.to_track_quat("Z", "Y").to_euler())))
    return join(name, hexc, cs, origin=origin or center)


@animal(pal_lion)
def animal_lion():
    l = LIO; c, dk = l["main"], l["dark"]
    feline_body(c, -0.5, 0.78, 1.0, 0.37, 0.34)
    hy, hz = -0.76, 1.38
    # criniere en touffes : collerette pleine + deux couronnes de meches en goutte + bavette sur le poitrail
    ell("Criniere", dk, (0, hy + 0.14, hz - 0.06), (0.6, 0.44, 0.62), seg=10, rings=6)
    tufts("Criniere_Meches", l["mane2"], (0, hy + 0.02, hz - 0.04), 0.5, 10, size=0.2, tilt=0.35, origin=(0, hy + 0.14, hz))
    tufts("Criniere_Touffes", dk, (0, hy + 0.2, hz - 0.06), 0.52, 8, size=0.22, tilt=0.6, phase=0.5, origin=(0, hy + 0.14, hz))
    tufts("Criniere_Bas", l["mane2"], (0, hy + 0.32, hz - 0.5), 0.28, 4, size=0.2, tilt=0.4, arc=(math.pi * 0.65, math.pi * 1.35),
          origin=(0, hy + 0.14, hz))
    for k in (1, -1):
        ell("Oreille" + G(k), c, (k * 0.29, hy - 0.08, hz + 0.34), (0.11, 0.065, 0.11), seg=8, rings=5, piv=(k * 0.29, hy - 0.08, hz + 0.25))
    loft("Tete", c, [(0, hy + 0.05, hz, 0.33, 0.33, 0.31), (0, hy - 0.22, hz + 0.02, 0.36, 0.33, 0.33), (0, hy - 0.42, hz - 0.04, 0.3, 0.24, 0.28)],
         verts=12, n=2.3, dome=(0.3, 0.4), origin=(0, hy + 0.1, hz))
    loft("Museau", l["light"], [(0, hy - 0.4, hz - 0.1, 0.22, 0.14, 0.17), (0, hy - 0.55, hz - 0.12, 0.21, 0.13, 0.16)],
         verts=12, n=2.4, per=1, dome=(0.0, 0.55))
    ell("Menton", l["light"], (0, hy - 0.44, hz - 0.3), (0.13, 0.11, 0.08), seg=8, rings=5)
    box("Nez", l["nose"], (0, hy - 0.66, hz - 0.03), (0.16, 0.06, 0.1), taper=(1.2, 1), btaper=(0.5, 1), bevel=0.6, seg=1)
    eye_pair(0, hy - 0.49, hz + 0.1, 0.16, r=0.068, look=(0.3, -0.95, 0))
    feline_legs(c, l["paw"], 0.25, -0.28, 0.56, 1.02, rf=0.17, rb=0.18)
    tail(c, dk, [(0, 0.82, 1.16), (0, 1.16, 1.0), (0, 1.36, 0.72), (0, 1.48, 0.86)], 0.045, 0.035, tuft_r=(0.1, 0.1, 0.13))


# =====================================================================================================================
# TIGRE
TIG = dict(main="EC8A2E", dark="231C18", white="F7F1E6", nose="D9747A", paw="F2E6D2")


def pal_tiger():
    t = TIG
    return palettes_for("Tiger", {t["main"]: "main", t["dark"]: "dark", t["white"]: "keep", t["nose"]: "keep", t["paw"]: "keep"})


@animal(pal_tiger)
def animal_tiger():
    t = TIG; t_ = t; c, dk = t["main"], t["dark"]
    corps = feline_body(c, -0.55, 0.82, 0.98, 0.38, 0.34)
    shell(corps, "Ventre", t["white"], [((0, 0, 0.78), (0, 0, 1))], d=0.01)
    hy, hz = -0.8, 1.34
    tete = loft("Tete", c, [(0, hy + 0.12, hz, 0.33, 0.33, 0.31), (0, hy - 0.14, hz + 0.02, 0.38, 0.33, 0.33), (0, hy - 0.36, hz - 0.04, 0.31, 0.25, 0.28)],
                verts=12, n=2.3, dome=(0.3, 0.4), origin=(0, hy + 0.15, hz))
    for k in (1, -1):
        # joues en collerette : touffe blanche en goutte vers l'arriere et l'exterieur
        ell("Joue" + G(k), t_["white"], (k * 0.26, hy - 0.12, hz - 0.12), (0.17, 0.16, 0.14), seg=8, rings=5)
        d = Vector((k * 0.8, 0.45, -0.35)).normalized()
        ell("Joue_Touffe" + G(k), t_["white"], tuple(Vector((k * 0.34, hy - 0.06, hz - 0.17)) + d * 0.03), (0.06, 0.05, 0.11), seg=6, rings=4,
            rot=tuple(d.to_track_quat("Z", "Y").to_euler()))
        ear = ell("Oreille" + G(k), c, (k * 0.26, hy + 0.02, hz + 0.31), (0.1, 0.06, 0.1), seg=8, rings=5, piv=(k * 0.26, hy + 0.02, hz + 0.23))
        ell("Oreille_Dedans" + G(k), t["white"], (k * 0.26, hy - 0.03, hz + 0.3), (0.06, 0.02, 0.06), seg=6, rings=4, piv=(k * 0.26, hy + 0.02, hz + 0.23))
    loft("Museau", t["white"], [(0, hy - 0.34, hz - 0.1, 0.21, 0.14, 0.17), (0, hy - 0.5, hz - 0.12, 0.2, 0.13, 0.16)],
         verts=12, n=2.4, per=1, dome=(0.0, 0.55))
    box("Nez", t["nose"], (0, hy - 0.61, hz - 0.03), (0.15, 0.06, 0.09), taper=(1.2, 1), btaper=(0.5, 1), bevel=0.6, seg=1)
    eye_pair(0, hy - 0.43, hz + 0.1, 0.17, r=0.066, look=(0.3, -0.95, 0))
    tr = [shell(tete, "r", dk, wedge_planes(hy + yy, hz + 0.2, lean=0, spread=0.12)) for yy in (-0.08, 0.06)]
    for k in (1, -1):
        tr.append(shell(tete, "r", dk, wedge_planes(hy - 0.02, hz - 0.04, lean=0.3, spread=0.09, axis_x=(k, 0.28))))
    join("Tete_Raies", dk, tr, origin=(0, hy + 0.3, hz))
    rs = []
    for y, ln in ((-0.36, -0.1), (-0.16, 0.0), (0.04, 0.1), (0.24, 0.15), (0.44, 0.2), (0.62, 0.3), (0.78, 0.45)):
        rs.append(shell(corps, "r", dk, wedge_planes(y, 0.84, lean=ln, spread=0.065)))
    join("Rayure", dk, rs)
    legs = feline_legs(c, t["paw"], 0.25, -0.33, 0.6, 1.0, rf=0.17, rb=0.18)
    leg_rings(legs, dk, (0.36, 0.56))
    pts = spline([(0, 0.84, 1.12), (0, 1.2, 0.98), (0, 1.42, 1.1), (0, 1.54, 1.35)], 3)
    q = sweep("Queue", c, pts, (0.065, 0.05), verts=6)
    join("Queue_Anneau", dk, [shell(q, "r", dk, [(tuple(Vector(pts[i]) - (Vector(pts[i + 1]) - Vector(pts[i - 1])).normalized() * 0.03), tuple(-(Vector(pts[i + 1]) - Vector(pts[i - 1])).normalized())),
                                                 (tuple(Vector(pts[i]) + (Vector(pts[i + 1]) - Vector(pts[i - 1])).normalized() * 0.03), tuple((Vector(pts[i + 1]) - Vector(pts[i - 1])).normalized()))], d=0.01)
                              for i in (2, 5, 8)] + [ell("r", dk, pts[-1], (0.07, 0.07, 0.07), seg=8, rings=4)], origin=pts[0])


# =====================================================================================================================
# RHINOCEROS
RHI = dict(main="8E9197", dark="6A6D74", horn="D8CDB4", hoof="4A4C52", inner="C9989C")


def pal_rhino():
    r = RHI
    return palettes_for("Rhino", {r["main"]: "main", r["dark"]: "dark", r["horn"]: "horn", r["hoof"]: "deep", r["inner"]: "keep"})


@animal(pal_rhino)
def animal_rhino():
    r = RHI; c, dk = r["main"], r["dark"]
    # garrot bossu, croupe ronde ; plis de peau en RELIEF (bourrelets sombres derriere l'epaule, devant la cuisse, au cou)
    corps = loft("Corps", c, [(0, -0.92, 1.12, 0.4, 0.38, 0.36), (0, -0.62, 1.2, 0.6, 0.52, 0.5), (0, -0.1, 1.16, 0.66, 0.48, 0.52),
                              (0, 0.45, 1.14, 0.62, 0.46, 0.48), (0, 0.82, 1.14, 0.48, 0.4, 0.4)], verts=14, n=2.3, dome=(0.3, 0.7))
    pl = []
    for y0, zc in ((-0.45, 1.62), (0.48, 1.58)):
        for k in (1, -1):
            pl.append(shell(corps, "p", dk, band_planes(1, y0 - 0.06, y0 + 0.06) + [((k * 0.25, 0, 0), (-k, 0, 0)), ((0, 0, zc - 0.1), (0, 0, 1))], d=0.045))
    pl.append(shell(corps, "p", dk, band_planes(1, -0.86, -0.76), d=0.05))
    join("Pli", dk, pl)
    hb = Vector((0, -0.9, 1.3))
    tete = loft("Tete", c, [(0, -0.86, 1.3, 0.36, 0.33, 0.35), (0, -1.12, 1.18, 0.39, 0.31, 0.33), (0, -1.4, 1.0, 0.31, 0.25, 0.28),
                            (0, -1.6, 0.88, 0.25, 0.19, 0.22)], verts=12, n=2.3, dome=(0.3, 0.35), origin=tuple(hb))
    shell(tete, "Pli_Joue", dk, band_planes(1, -1.08, -1.03) + [((0, 0, 1.25), (0, 0, 1))], d=0.03, origin=tuple(hb))
    ell("Levre", c, (0, -1.69, 0.8), (0.19, 0.13, 0.11), seg=8, rings=5)
    hb1 = Vector((0, -1.46, 1.16))
    sweep("Corne_Avant", r["horn"], spline([tuple(hb1), tuple(hb1 + Vector((0, -0.1, 0.36))), tuple(hb1 + Vector((0, 0.04, 0.72)))], 3), (0.2, 0.035), verts=8)
    hb2 = Vector((0, -1.18, 1.38))
    sweep("Corne_Arriere", r["horn"], [tuple(hb2), tuple(hb2 + Vector((0, -0.02, 0.15))), tuple(hb2 + Vector((0, 0.03, 0.3)))], (0.13, 0.03), verts=8)
    for k in (1, -1):
        e = (k * 0.22, -0.86, 1.56)
        ear = loft("Oreille" + G(k), c, [(k * 0.21, -0.86, 1.5, 0.07, 0.06, 0.06), (k * 0.25, -0.85, 1.66, 0.08, 0.06, 0.06), (k * 0.27, -0.84, 1.78, 0.05, 0.04, 0.04)],
                   verts=8, per=1, dome=(0.0, 0.5), origin=(k * 0.21, -0.86, 1.48))
        ell("Oreille_Dedans" + G(k), r["inner"], (k * 0.25, -0.9, 1.68), (0.045, 0.02, 0.07), seg=6, rings=4)
    eye_pair(0, -1.24, 1.18, 0.345, r=0.065, look=(1, -0.3, 0))
    nostrils("3C3E44", 0, -1.7, 0.95, r=0.035, gap=0.13)
    for k in (1, -1):
        x = k * 0.4
        hoof_leg("Av", k, c, r["hoof"], (x, -0.58, 1.2), (x, -0.56, 0.5), (x, -0.59, 0.18), (x, -0.61, 0.0),
                 0.24, 0.17, 0.15, hoof_h=0.13, muscle=((x * 0.98, -0.57, 0.88), (0.22, 0.28, 0.34)))
        hoof_leg("Ar", k, c, r["hoof"], (x, 0.52, 1.2), (x, 0.7, 0.55), (x, 0.62, 0.18), (x, 0.59, 0.0),
                 0.25, 0.16, 0.15, hoof_h=0.13, muscle=((x, 0.5, 0.95), (0.24, 0.36, 0.38)))
    tail(c, dk, [(0, 0.98, 1.42), (0, 1.12, 1.18), (0, 1.14, 0.96)], 0.045, 0.035, tuft_r=(0.06, 0.06, 0.1))


# =====================================================================================================================
# HIPPOPOTAME
HIP = dict(main="8E7C99", dark="6E5E7A", light="D9A2B0", tooth="F6F1E4", inner="C77E8E")


def pal_hippo():
    h = HIP
    return palettes_for("Hippo", {h["main"]: "main", h["dark"]: "dark", h["light"]: "light", h["tooth"]: "keep", h["inner"]: "keep"})


@animal(pal_hippo)
def animal_hippo():
    h = HIP; c, dk = h["main"], h["dark"]
    corps = loft("Corps", c, [(0, -0.82, 0.98, 0.5, 0.45, 0.42), (0, -0.52, 1.0, 0.7, 0.55, 0.55), (0, 0.1, 1.0, 0.75, 0.56, 0.56),
                              (0, 0.6, 0.98, 0.68, 0.52, 0.52), (0, 0.9, 0.96, 0.5, 0.42, 0.42)], verts=14, n=2.3, dome=(0.3, 0.7))
    shell(corps, "Ventre", h["light"], [((0, 0, 0.56), (0, 0, 1))], d=0.01)
    # UNE tete continue : crane -> mufle large et bombe (plus de tete et museau en deux blocs)
    hb = Vector((0, -0.8, 1.2))
    loft("Tete", c, [(0, -0.78, 1.2, 0.46, 0.4, 0.37), (0, -1.04, 1.18, 0.45, 0.33, 0.35), (0, -1.3, 1.08, 0.55, 0.3, 0.33),
                     (0, -1.52, 1.05, 0.58, 0.29, 0.31), (0, -1.64, 1.03, 0.52, 0.25, 0.27)], verts=14, n=2.4, dome=(0.2, 0.35), origin=tuple(hb))
    loft("Machoire", h["light"], [(0, -0.98, 0.79, 0.36, 0.08, 0.1), (0, -1.3, 0.75, 0.5, 0.09, 0.12), (0, -1.58, 0.76, 0.48, 0.08, 0.1)],
         verts=12, n=2.6, dome=(0.3, 0.4), origin=(0, -0.95, 0.86))
    for k in (1, -1):
        sweep("Dent" + G(k), h["tooth"], [(k * 0.36, -1.6, 0.82), (k * 0.38, -1.66, 1.0)], (0.05, 0.02), verts=6)
        ell("Bosse_Oeil" + G(k), c, (k * 0.27, -0.98, 1.5), (0.16, 0.16, 0.13), seg=8, rings=5)
        ell("Bosse_Narine" + G(k), c, (k * 0.21, -1.5, 1.3), (0.13, 0.13, 0.08), seg=8, rings=5)
        ell("Narine" + G(k), dk, (k * 0.21, -1.55, 1.37), (0.06, 0.05, 0.03), seg=6, rings=4)
        box("Oreille" + G(k), c, (k * 0.32, -0.76, 1.6), (0.12, 0.08, 0.13), taper=(0.7, 0.8), piv=(0, 0, -0.5), bevel=0.7, seg=1)
        box("Oreille_Dedans" + G(k), h["inner"], (k * 0.32, -0.805, 1.6), (0.065, 0.02, 0.08), bevel=0.4, seg=1)
    eye_pair(0, -1.09, 1.53, 0.28, r=0.068, look=(0.3, -0.95, 0))
    for k in (1, -1):
        x = k * 0.48
        for av, y in (("Av", -0.48), ("Ar", 0.58)):
            ex = [ell("m", c, (x * 0.95, y, 0.72), (0.28, 0.32, 0.32), seg=8, rings=6)]
            limb("Patte_" + av + G(k), c, [(x, y, 0.95), (x, y, 0.42), (x, y - 0.02, 0.0)], [0.27, 0.22, 0.25], verts=10,
                 dome=(0.4, 0.0), extra=ex)
            join("Ongle_" + av + G(k), h["light"], [ell("o", h["light"], (x + t * 0.11, y - 0.24, 0.06), (0.05, 0.04, 0.055), seg=6, rings=4)
                                                    for t in (-1, 0, 1)], origin=(x, y, 0.06))
    loft("Queue", c, [(0, 1.18, 1.05, 0.05, 0.05, 0.05), (0, 1.26, 0.9, 0.06, 0.03, 0.03), (0, 1.3, 0.78, 0.08, 0.02, 0.02)], verts=6, per=1,
         dome=(0.0, 0.3), origin=(0, 1.16, 1.08))


# =====================================================================================================================
# AUTRUCHE (bipede : Jambe_G / Jambe_D, ailes Aile_G / Aile_D)
OST = dict(main="2C2A2E", white="F4F0E6", skin="E2B4A2", beak="E6A574", eye="FFFFFF")


def pal_ostrich():
    o = OST
    return palettes_for("Ostrich", {o["main"]: "main", o["white"]: "keep", o["skin"]: "keep", o["beak"]: "keep"})


@animal(pal_ostrich)
def animal_ostrich():
    o = OST
    # corps en oeuf, plumes en touffes (ailes et queue), cou fin en S, cuisses dodues, jambes a talon marque
    loft("Corps", o["main"], [(0, -0.42, 1.48, 0.28, 0.28, 0.3), (0, -0.18, 1.46, 0.42, 0.38, 0.4), (0, 0.2, 1.5, 0.4, 0.36, 0.34),
                              (0, 0.48, 1.58, 0.26, 0.24, 0.22)], verts=14, n=2.1, dome=(0.5, 0.6))
    for k in (1, -1):
        ell("Aile" + G(k), o["white"], (k * 0.4, 0.22, 1.52), (0.1, 0.38, 0.24), seg=10, rings=6, rot=(-0.3, 0, k * 0.08), piv=(k * 0.32, -0.05, 1.6))
        join("Aile_Plume" + G(k), o["white"], [ell("p", o["white"], (k * (0.42 - 0.03 * i), 0.46 + 0.08 * i, 1.58 + 0.06 * i), (0.1, 0.2, 0.13), seg=8, rings=5,
                                                   rot=(-0.5 - 0.25 * i, 0, 0)) for i in range(2)], origin=(k * 0.32, -0.05, 1.6))
    join("Queue", o["white"], [ell("q", o["white"], (x * 0.8, 0.6 + abs(x) * 0.2, 1.74 + (0.04 if x == 0 else 0)), (0.15, 0.2, 0.15), seg=8, rings=5,
                                   rot=(-0.6, 0, x * 2)) for x in (-0.12, 0.0, 0.12)], origin=(0, 0.48, 1.6))
    neck = spline([(0, -0.3, 1.66), (0, -0.44, 2.05), (0, -0.38, 2.42), (0, -0.48, 2.66)], 3)
    sweep("Cou", o["skin"], neck, (0.11, 0.07), verts=8)
    hy, hz = -0.54, 2.76
    loft("Tete", o["skin"], [(0, hy + 0.12, hz, 0.13, 0.13, 0.12), (0, hy - 0.04, hz + 0.01, 0.16, 0.14, 0.13), (0, hy - 0.16, hz - 0.03, 0.11, 0.09, 0.1)],
         verts=10, per=2, dome=(0.5, 0.2), origin=(0, hy + 0.12, hz - 0.05))
    ell("Huppe", o["main"], (0, hy + 0.04, hz + 0.15), (0.07, 0.1, 0.05), seg=6, rings=4)
    loft("Bec", o["beak"], [(0, hy - 0.14, hz - 0.04, 0.1, 0.05, 0.05), (0, hy - 0.34, hz - 0.07, 0.085, 0.035, 0.035)], verts=10, n=2.8, per=1,
         dome=(0.0, 0.6))
    eye_pair(0, hy - 0.04, hz + 0.04, 0.13, r=0.065, look=(0.8, -0.6, 0), white=o["eye"])
    for k in (1, -1):
        x = k * 0.2
        ell("Cuisse" + G(k), o["skin"], (x * 1.1, 0.18, 1.12), (0.15, 0.2, 0.24), seg=8, rings=6, piv=(x, 0.18, 1.3))
        limb("Jambe" + G(k), o["skin"], [(x, 0.2, 1.0), (x, 0.32, 0.6), (x, 0.08, 0.1)], [0.07, 0.075, 0.05], verts=8, dome=(0.3, 0.3))
        join("Pied" + G(k), o["skin"], [ell("p", o["skin"], (x + dx, -0.05, 0.05), (0.06, 0.15, 0.05), seg=6, rings=4) for dx in (-0.04, 0.06)],
             origin=(x, 0.08, 0.1))


# =====================================================================================================================
# CROCODILE
CRO = dict(main="4E8A43", dark="356B33", light="D8D59C", tooth="FAF7EE", eye="F2E8A0", mouth="C76E6E")


def pal_crocodile():
    k_ = CRO
    return palettes_for("Crocodile", {k_["main"]: "main", k_["dark"]: "dark", k_["light"]: "light", k_["tooth"]: "keep",
                                      k_["eye"]: "keep", k_["mouth"]: "keep"})


@animal(pal_crocodile)
def animal_crocodile():
    k_ = CRO; c, dk = k_["main"], k_["dark"]
    # silhouette effilee : corps aplati plus large au milieu, queue qui s'affine en ondulant, museau fin a bout renfle
    corps = loft("Corps", c, [(0, -0.74, 0.42, 0.28, 0.17, 0.15), (0, -0.45, 0.44, 0.46, 0.22, 0.2), (0, 0.05, 0.44, 0.52, 0.22, 0.2),
                              (0, 0.5, 0.42, 0.4, 0.2, 0.18), (0, 0.72, 0.4, 0.3, 0.17, 0.16)], verts=14, n=2.7, dome=(0.2, 0.3))
    shell(corps, "Ventre", k_["light"], [((0, 0, 0.32), (0, 0, 1))], d=0.01)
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
    loft("Tete", c, [(0, -0.68, 0.46, 0.3, 0.17, 0.12), (0, -0.9, 0.47, 0.28, 0.15, 0.1), (0, -1.14, 0.43, 0.17, 0.08, 0.07),
                     (0, -1.32, 0.41, 0.15, 0.07, 0.06), (0, -1.44, 0.41, 0.17, 0.08, 0.06)], verts=12, n=2.6, dome=(0.0, 0.35), origin=tuple(hb))
    loft("Machoire", k_["light"], [(0, -0.7, 0.33, 0.28, 0.05, 0.07), (0, -1.1, 0.33, 0.16, 0.04, 0.05), (0, -1.4, 0.33, 0.16, 0.04, 0.05)],
         verts=10, n=2.6, dome=(0.0, 0.35), origin=(0, -0.66, 0.36))
    teeth = []
    for k in (1, -1):
        for j in range(5):
            y = -0.85 - j * 0.13
            w = 0.27 - 0.13 * min(1, (j * 0.14 + 0.15) / 0.5) + (0.02 if j == 4 else 0)
            teeth.append(box("d", k_["tooth"], (k * w * 0.92, y, 0.37), (0.04, 0.04, 0.07), taper=(0.35, 0.35), rot=(math.pi, 0, 0), bevel=0.0))
    join("Dent", k_["tooth"], teeth)
    for k in (1, -1):
        ell("Arcade" + G(k), c, (k * 0.15, -0.88, 0.6), (0.11, 0.12, 0.09), seg=8, rings=5)
        ell("Narine" + G(k), dk, (k * 0.06, -1.44, 0.49), (0.035, 0.035, 0.025), seg=6, rings=4)
    eye_pair(0, -0.94, 0.64, 0.15, r=0.06, look=(0.4, -0.9, 0.2), white=k_["eye"])
    # pattes repliees sur le cote (coude vers l'exterieur), pied a doigts ecartes
    for k in (1, -1):
        for av, y in (("Av", -0.42), ("Ar", 0.48)):
            s_ = 1.0 if av == "Av" else 1.12
            limb("Patte_" + av + G(k), c, [(k * 0.3, y, 0.44), (k * 0.58, y + 0.04, 0.34), (k * 0.62, y - 0.04, 0.08)],
                 [0.12 * s_, 0.1 * s_, 0.075 * s_], verts=8, dome=(0.4, 0.3))
            join("Pied_" + av + G(k), dk, [ell("o", dk, (k * 0.62 + math.sin(a) * 0.12, y - 0.06 - math.cos(a) * 0.12, 0.04), (0.04, 0.07, 0.035),
                                               seg=6, rings=4, rot=(0, 0, -a)) for a in (-0.7, 0.0, 0.7)]
                 + [ell("o", dk, (k * 0.62, y - 0.04, 0.05), (0.08, 0.08, 0.05), seg=6, rings=4)], origin=(k * 0.62, y - 0.04, 0.08))


# =====================================================================================================================
# GORILLE (primate bipede : Jambe_G/D, Bras_G/D, appui sur les poings)
GOR = dict(main="55555F", dark="3A3A42", light="A8A8B4", face="6E5A52", eye="FFFFFF")


def pal_gorilla():
    g = GOR
    # variantes Epic/Legendary : le dos argente prend la couleur vive de la variante (neon, magma, spectral)
    return palettes_for("Gorilla", {g["main"]: "main", g["dark"]: "dark", g["light"]: "light", g["face"]: "keep"},
                        override={"Neon": {"light": (80, 240, 120)}, "Magma": {"light": (250, 110, 30)}, "Spectral": {"light": (255, 255, 255)},
                                  # v6 : base eclaircie (gorille moins sombre) -> mousse plus franche pour rester distincte
                                  "Mousse": {"main": (58, 112, 58)}})


@animal(pal_gorilla)
def animal_gorilla():
    g = GOR; c, dk = g["main"], g["dark"]
    # torse en V (epaules larges, dos argente), bras longs coudes plies et avant-bras epais, jambes courtes flechies
    corps = loft("Corps", c, [(0, 0.4, 0.92, 0.34, 0.3, 0.3), (0, 0.24, 1.22, 0.46, 0.38, 0.36), (0, 0.0, 1.52, 0.6, 0.4, 0.34),
                              (0, -0.14, 1.7, 0.52, 0.3, 0.26)], verts=14, n=2.3, dome=(0.5, 0.5))
    shell(corps, "Dos", g["light"], [((0, 0.05, 0), (0, -1, 0)), ((0, 0, 1.0), (0, 0, -1))], d=0.02)
    shell(corps, "Ventre", g["face"], [((0, -0.12, 0), (0, 1, 0)), ((0.3, 0, 0), (1, 0, 0)), ((-0.3, 0, 0), (-1, 0, 0)), ((0, 0, 1.6), (0, 0, 1)),
                                       ((0, 0, 1.05), (0, 0, -1))], d=0.015)
    hb = Vector((0, -0.2, 1.92))
    loft("Tete", c, [(0, -0.12, 1.96, 0.24, 0.26, 0.24), (0, -0.3, 1.96, 0.29, 0.27, 0.27), (0, -0.44, 1.88, 0.24, 0.2, 0.24)],
         verts=12, n=2.3, dome=(0.5, 0.2), origin=tuple(hb))
    ell("Crete", c, (0, -0.2, 2.18), (0.13, 0.2, 0.14), seg=8, rings=5)
    loft("Visage", g["face"], [(0, -0.42, 1.88, 0.24, 0.19, 0.23), (0, -0.52, 1.85, 0.22, 0.17, 0.21)], verts=12, per=1, dome=(0.0, 0.45))
    loft("Front", dk, [(-0.21, -0.48, 2.0, 0.06, 0.05, 0.04), (0, -0.53, 2.02, 0.07, 0.06, 0.04), (0.21, -0.48, 2.0, 0.06, 0.05, 0.04)],
         verts=8, dome=(0.4, 0.4))
    ell("Museau", g["face"], (0, -0.6, 1.77), (0.17, 0.11, 0.11), seg=8, rings=5)
    nostrils(dk, 0, -0.69, 1.8, r=0.03, gap=0.05)
    for k in (1, -1):
        ell("Oreille" + G(k), g["face"], (k * 0.29, -0.26, 1.94), (0.04, 0.06, 0.07), seg=6, rings=4)
    eye_pair(0, -0.58, 1.93, 0.11, r=0.055, look=(0, -1, 0), white=g["eye"])
    for k in (1, -1):
        sh = (k * 0.56, -0.12, 1.62)
        el = (k * 0.78, 0.02, 1.02)
        wr = (k * 0.72, -0.36, 0.36)
        ex = [ell("m", c, (k * 0.62, -0.08, 1.4), (0.22, 0.22, 0.26), seg=8, rings=6),
              ell("m", c, (k * 0.76, -0.14, 0.76), (0.19, 0.2, 0.32), seg=8, rings=6, rot=(0.5, k * 0.1, 0))]
        limb("Bras" + G(k), c, [sh, el, wr, (k * 0.72, -0.4, 0.26)], [0.2, 0.15, 0.17, 0.15], verts=10, dome=(0.5, 0.2), extra=ex)
        box("Poing" + G(k), dk, (k * 0.72, -0.42, 0.13), (0.3, 0.32, 0.26), bevel=0.85, seg=2, piv=(0, 0, 0.5))
        limb("Jambe" + G(k), c, [(k * 0.3, 0.36, 0.95), (k * 0.36, 0.16, 0.52), (k * 0.32, 0.36, 0.16)], [0.2, 0.17, 0.13], verts=10,
             dome=(0.4, 0.3), extra=[ell("m", c, (k * 0.32, 0.3, 0.72), (0.2, 0.24, 0.26), seg=8, rings=6)])
        box("Pied" + G(k), dk, (k * 0.32, 0.26, 0.06), (0.26, 0.42, 0.12), piv=(0, 0.3, 0.5), bevel=0.7, seg=1)


if __name__ == "__main__":
    finish("manifest_animaux_base")
