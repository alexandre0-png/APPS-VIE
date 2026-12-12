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
    box("Corps", c, (0, 0.25, 0.98), (1.3, 1.75, 0.95), taper=(0.84, 0.86), btaper=(0.9, 0.92), shift=(0, -0.04), bevel=0.8, seg=3)
    box("Bosse", b["mid"], (0, -0.42, 1.25), (1.36, 1.05, 1.05), taper=(0.66, 0.6), btaper=(0.92, 1.0), shift=(0, 0.04), bevel=0.75, seg=3)
    hy, hz = -1.1, 0.98
    box("Tete", c, (0, hy, hz), (0.86, 0.72, 0.78), taper=(0.92, 0.88), bevel=0.65, seg=3, piv=(0, 0.5, 0))
    box("Museau", b["light"], (0, hy - 0.42, hz - 0.17), (0.66, 0.36, 0.46), taper=(0.9, 0.85), bevel=0.7, seg=2)
    nostrils(b["nose"], 0, hy - 0.6, hz - 0.1, r=0.055, gap=0.15)
    box("Corne_Front", b["horn"], (0, hy + 0.0, hz + 0.43), (0.74, 0.42, 0.2), taper=(0.82, 0.8), bevel=0.75, seg=2)
    for k in (1, -1):
        sweep("Corne" + G(k), b["horn"], spline([(k * 0.28, hy, hz + 0.44), (k * 0.66, hy - 0.02, hz + 0.36),
                                                (k * 0.86, hy - 0.06, hz + 0.12), (k * 0.9, hy - 0.18, hz - 0.06),
                                                (k * 1.0, hy - 0.3, hz + 0.1)], 3), (0.16, 0.035), verts=8)
        box("Oreille" + G(k), c, (k * 0.56, hy + 0.14, hz + 0.06), (0.3, 0.1, 0.19), rot=(0, k * -0.3, 0),
            piv=(-k * 0.5, 0, 0), bevel=0.6, seg=1)
    eye_pair(0, hy - 0.37, hz + 0.13, 0.25, r=0.085, look=(0, -1, 0))
    legs4(c, b["hoof"], 0.4, -0.5, 0.8, 0.72, 0.12, 0.38, 0.4, hoof_h=0.14, fy=0.02)
    tail(c, dk, [(0, 0.98, 1.22), (0, 1.17, 0.98), (0, 1.2, 0.68)], 0.065, 0.045, tuft_r=(0.1, 0.1, 0.16))


# =====================================================================================================================
# ZEBRE
ZEB = dict(main="EEEBE0", dark="26221F", nose="3A3633", hoof="1E1B19", inner="E8B9B0")


def pal_zebra():
    z = ZEB
    return palettes_for("Zebra", {z["main"]: "main", z["dark"]: "dark", z["nose"]: "deep", z["hoof"]: "keep", z["inner"]: "keep"})


@animal(pal_zebra)
def animal_zebra():
    z = ZEB; c, dk = z["main"], z["dark"]
    corps = box("Corps", c, (0, 0.15, 1.08), (0.8, 1.55, 0.74), taper=(0.86, 0.88), btaper=(0.86, 0.9), bevel=0.8, seg=3)
    cb = (0, -0.46, 1.2); ang, L = 0.5, 0.95
    rotn = (ang, 0, 0)
    cou = box("Cou", c, along(cb, ang, L), (0.38, 0.46, L), taper=(0.82, 0.8), rot=rotn, piv=(0, 0, -0.5), bevel=0.75, seg=2)
    box("Criniere", dk, off(along(cb, ang, L + 0.08), rotn, (0, 0.22, 0)), (0.12, 0.15, L + 0.12), rot=rotn, piv=(0, 0, -0.5), bevel=0.6, seg=1)
    top = Vector(along(cb, ang, L, 1.0))
    hc = tuple(top + Vector((0, -0.2, 0.06))); hr = (0.42, 0, 0)
    tete = box("Tete", c, hc, (0.48, 0.74, 0.5), taper=(0.94, 0.9), rot=hr, piv=(0, 0.45, 0), bevel=0.75, seg=3)
    box("Museau", z["nose"], off(hc, hr, (0, -0.33, -0.06)), (0.42, 0.3, 0.36), rot=hr, bevel=0.75, seg=2)
    m = Vector(off(hc, hr, (0, -0.47, 0.0)))
    nostrils("1A1715", 0, m.y, m.z, r=0.04, gap=0.09)
    for k in (1, -1):
        e = off(hc, hr, (k * 0.16, 0.24, 0.3))
        ear = box("Oreille" + G(k), c, e, (0.19, 0.1, 0.34), taper=(0.45, 0.6), btaper=(0.8, 0.9), rot=(0.0, k * 0.3, 0), piv=(0, 0, -0.5), bevel=0.6, seg=2)
        shell(ear, "Oreille_Bout" + G(k), dk, [((0, 0, e[2] + 0.07), (0, 0, -1))], d=0.01, origin=tuple(ear.location))
    ec = Vector(off(hc, hr, (0, -0.1, 0.14)))
    eye_pair(0, ec.y, ec.z, 0.23, r=0.065, look=(0.75, -0.65, 0))
    # rayures collees au corps (le ventre reste blanc), au cou et sur le chanfrein
    rs = [shell(corps, "r", dk, wedge_planes(y, 0.86, lean=(0.25 if y > 0.25 else -0.1), spread=0.085)) for y in (-0.42, -0.2, 0.02, 0.24, 0.46, 0.68)]
    join("Rayure", dk, rs)
    ax = Vector((0, -math.sin(ang), math.cos(ang)))
    cn = []
    for t in (0.22, 0.45, 0.68):
        p0 = Vector(cb) + ax * (t * L)
        cn.append(shell(cou, "r", dk, [(p0 - ax * 0.045, -ax), (p0 + ax * 0.045, ax)], d=0.012))
    join("Rayure_Cou", dk, cn, origin=cb)
    axh = Euler(hr, "XYZ").to_matrix() @ Vector((0, 1, 0))
    tr = []
    for t in (-0.05, 0.1):
        p0 = Vector(hc) + axh * t
        tr.append(shell(tete, "r", dk, [(p0 - axh * 0.04, -axh), (p0 + axh * 0.04, axh), (Vector(hc) + Vector((0, 0, 0.05)), Vector((0, 0, -1)))], d=0.012))
    join("Tete_Raies", dk, tr, origin=hc)
    legs = legs4(c, z["hoof"], 0.24, -0.36, 0.7, 0.85, 0.11, 0.21, 0.23, hoof_h=0.12, fy=0.01, taper=0.8)
    leg_rings(legs, dk, (0.34, 0.54))
    tail(c, dk, [(0, 0.86, 1.32), (0, 1.0, 1.08), (0, 1.03, 0.82)], 0.045, 0.03, tuft_r=(0.07, 0.07, 0.13))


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
    corps = box("Corps", c, (0, 0.15, 1.72), (0.82, 1.3, 0.8), taper=(0.84, 0.86), btaper=(0.86, 0.88), shift=(0, -0.04), bevel=0.8, seg=3)
    cb = (0, -0.34, 1.86); ang, L = 0.3, 1.75; rotn = (ang, 0, 0)
    cou = box("Cou", c, along(cb, ang, L), (0.36, 0.44, L), taper=(0.66, 0.62), rot=rotn, piv=(0, 0, -0.5), bevel=0.75, seg=2)
    box("Criniere", dk, off(along(cb, ang, L), rotn, (0, 0.19, 0.0)), (0.09, 0.12, L - 0.15), taper=(0.8, 0.8), rot=rotn, piv=(0, 0, -0.5), bevel=0.6, seg=1)
    top = Vector(along(cb, ang, L, 1.0))
    hc = tuple(top + Vector((0, -0.2, 0.06))); hr = (0.3, 0, 0)
    box("Tete", c, hc, (0.44, 0.7, 0.44), taper=(0.92, 0.88), rot=hr, piv=(0, 0.45, 0), bevel=0.8, seg=3)
    box("Museau", g["light"], off(hc, hr, (0, -0.33, -0.05)), (0.38, 0.3, 0.32), rot=hr, bevel=0.8, seg=2)
    m = Vector(off(hc, hr, (0, -0.48, 0.02)))
    nostrils(g["nose"], 0, m.y, m.z, r=0.035, gap=0.08)
    for k in (1, -1):
        b0 = Vector(off(hc, hr, (k * 0.09, 0.16, 0.18)))
        sweep("Ossicone" + G(k), c, [tuple(b0), tuple(b0 + Vector((k * 0.02, 0.03, 0.26)))], (0.05, 0.04), verts=6)
        ell("Ossicone_Bout" + G(k), g["horn"], tuple(b0 + Vector((k * 0.02, 0.03, 0.28))), (0.07, 0.07, 0.06), seg=8, rings=5)
        box("Oreille" + G(k), c, off(hc, hr, (k * 0.3, 0.2, 0.12)), (0.26, 0.08, 0.11), taper=(0.6, 1), rot=(0.3, k * -0.3, 0),
            piv=(-k * 0.5, 0, 0), bevel=0.6, seg=1)
    ec = Vector(off(hc, hr, (0, -0.1, 0.12)))
    eye_pair(0, ec.y, ec.z, 0.21, r=0.062, look=(0.75, -0.65, 0))
    sp = []
    for k in (1, -1):
        for (y, z, r) in ((-0.32, 1.88, 0.11), (-0.05, 1.62, 0.12), (0.04, 1.95, 0.1), (0.33, 1.74, 0.12), (0.55, 1.96, 0.09), (-0.28, 1.52, 0.08), (0.52, 1.5, 0.08)):
            sp.append(shell(corps, "s", dk, patch_planes((0, y, z), (k, 0, 0), r, rot=y * 3 + z)))
    for (x, y, r) in ((0.14, -0.15, 0.11), (-0.15, 0.2, 0.12), (0.1, 0.52, 0.1)):
        sp.append(shell(corps, "s", dk, patch_planes((x, y, 1.9), (0, 0, 1), r, rot=x * 5)))
    join("Tache", dk, sp)
    ax = Vector((0, -math.sin(ang), math.cos(ang)))
    nk = []
    for t, k in ((0.15, 1), (0.3, -1), (0.45, 1), (0.6, -1), (0.75, 1), (0.22, -1) , (0.52, -1), (0.38, 1), (0.68, -1), (0.85, -1)):
        p = Vector(cb) + ax * (t * L)
        nk.append(shell(cou, "s", dk, patch_planes(tuple(p), (k, 0, 0), 0.075 * (1 - 0.3 * t), rot=t * 7, depth=0.0)))
    join("Tache_Cou", dk, nk, origin=cb)
    legs4(c, g["hoof"], 0.25, -0.28, 0.58, 1.5, 0.11, 0.25, 0.26, hoof_h=0.12, fy=0.01, taper=0.78)
    tail(c, dk, [(0, 0.74, 1.95), (0, 0.9, 1.68), (0, 0.92, 1.38)], 0.04, 0.03, tuft_r=(0.07, 0.07, 0.13))


# =====================================================================================================================
# ELEPHANT
ELE = dict(main="8E8F96", dark="6E6F77", inner="D9A3A8", tusk="F2ECDC", nail="E3DCCB")


def pal_elephant():
    e = ELE
    return palettes_for("Elephant", {e["main"]: "main", e["dark"]: "dark", e["inner"]: "keep", e["tusk"]: "horn", e["nail"]: "light"})


@animal(pal_elephant)
def animal_elephant():
    e = ELE; c, dk = e["main"], e["dark"]
    box("Corps", c, (0, 0.18, 1.5), (1.55, 2.0, 1.4), taper=(0.82, 0.84), btaper=(0.88, 0.9), shift=(0, -0.03), bevel=0.85, seg=3)
    hy, hz = -1.0, 1.95
    box("Tete", c, (0, hy, hz), (1.08, 0.86, 1.02), taper=(0.92, 0.86), btaper=(0.82, 0.9), bevel=0.8, seg=3, piv=(0, 0.5, 0))
    for k in (1, -1):
        ec = (k * 0.78, hy + 0.12, hz + 0.0)
        ell("Oreille" + G(k), c, ec, (0.5, 0.075, 0.6), seg=12, rings=8, rot=(0, k * 0.25, k * 0.45), piv=(k * 0.42, hy + 0.12, hz + 0.1))
        ell("Oreille_Dedans" + G(k), e["inner"], (k * 0.8, hy + 0.06, hz - 0.02), (0.36, 0.03, 0.44), seg=12, rings=8, rot=(0, k * 0.25, k * 0.45),
            piv=(k * 0.42, hy + 0.12, hz + 0.1))
        sweep("Defense" + G(k), e["tusk"], spline([(k * 0.27, hy - 0.35, hz - 0.38), (k * 0.32, hy - 0.62, hz - 0.55), (k * 0.3, hy - 0.86, hz - 0.42)], 3),
              (0.09, 0.03), verts=8)
    sweep("Trompe", c, spline([(0, hy - 0.4, hz - 0.12), (0, hy - 0.66, hz - 0.45), (0, hy - 0.74, hz - 0.95), (0, hy - 0.66, hz - 1.35),
                               (0, hy - 0.84, hz - 1.5)], 3), (0.25, 0.12), verts=10)
    eye_pair(0, hy - 0.42, hz + 0.14, 0.32, r=0.08, look=(0.45, -0.89, 0))
    legs4(c, None, 0.46, -0.48, 0.82, 1.0, 0.0, 0.5, 0.52, taper=0.92, toes=e["nail"])
    tail(c, dk, [(0, 1.05, 1.85), (0, 1.24, 1.5), (0, 1.27, 1.15)], 0.05, 0.035, tuft_r=(0.07, 0.07, 0.12))


# =====================================================================================================================
# LION (male, criniere)
LIO = dict(main="DCA44A", dark="8C4E1E", mane2="A9622A", light="F3DFB0", nose="4A2C22", paw="EBC27C")


def pal_lion():
    l = LIO
    return palettes_for("Lion", {l["main"]: "main", l["dark"]: "dark", l["mane2"]: "mid", l["light"]: "keep", l["nose"]: "keep", l["paw"]: "light"})


@animal(pal_lion)
def animal_lion():
    l = LIO; c, dk = l["main"], l["dark"]
    box("Corps", c, (0, 0.28, 0.98), (0.8, 1.55, 0.7), taper=(0.86, 0.88), btaper=(0.84, 0.9), shift=(0, -0.02), bevel=0.85, seg=3)
    box("Poitrail", c, (0, -0.32, 1.0), (0.84, 0.6, 0.8), btaper=(0.85, 0.9), bevel=0.85, seg=2)
    hy, hz = -0.78, 1.38
    # criniere : grosse collerette arrondie autour de la tete (le visage depasse devant)
    ell("Criniere", dk, (0, hy + 0.1, hz - 0.04), (0.64, 0.42, 0.62), seg=14, rings=9)
    join("Criniere_Meches", l["mane2"], [ell("m", l["mane2"], (math.sin(a) * 0.56, hy - 0.06, hz - 0.04 + math.cos(a) * 0.54), (0.2, 0.18, 0.2), seg=8, rings=5)
                                         for a in [i * math.pi / 4 for i in range(8)]], origin=(0, hy + 0.1, hz))
    box("Criniere_Bas", l["mane2"], (0, hy + 0.1, hz - 0.55), (0.7, 0.5, 0.45), btaper=(0.7, 0.8), bevel=0.85, seg=2)
    for k in (1, -1):
        box("Oreille" + G(k), c, (k * 0.3, hy - 0.16, hz + 0.33), (0.18, 0.1, 0.16), taper=(0.7, 0.8), piv=(0, 0, -0.5), bevel=0.8, seg=1)
    box("Tete", c, (0, hy - 0.2, hz), (0.64, 0.5, 0.58), taper=(0.9, 0.86), bevel=0.8, seg=3, piv=(0, 0.5, 0))
    box("Museau", l["light"], (0, hy - 0.47, hz - 0.13), (0.44, 0.22, 0.3), bevel=0.85, seg=2)
    box("Nez", l["nose"], (0, hy - 0.585, hz - 0.03), (0.16, 0.06, 0.1), taper=(1.2, 1), btaper=(0.5, 1), bevel=0.6, seg=1)
    eye_pair(0, hy - 0.46, hz + 0.1, 0.16, r=0.06, look=(0, -1, 0), brow=dk)
    legs4(c, l["paw"], 0.26, -0.3, 0.76, 0.75, 0.0, 0.23, 0.25, hoof_h=0.11, taper=0.9, hoof_name="Pied", fy=0.03)
    tail(c, dk, [(0, 0.95, 1.2), (0, 1.3, 1.02), (0, 1.48, 0.72), (0, 1.6, 0.86)], 0.045, 0.035, tuft_r=(0.1, 0.1, 0.13))


# =====================================================================================================================
# TIGRE
TIG = dict(main="EC8A2E", dark="231C18", white="F7F1E6", nose="D9747A", paw="F2E6D2")


def pal_tiger():
    t = TIG
    return palettes_for("Tiger", {t["main"]: "main", t["dark"]: "dark", t["white"]: "keep", t["nose"]: "keep", t["paw"]: "keep"})


@animal(pal_tiger)
def animal_tiger():
    t = TIG; c, dk = t["main"], t["dark"]
    corps = box("Corps", c, (0, 0.22, 0.95), (0.82, 1.7, 0.72), taper=(0.86, 0.88), btaper=(0.84, 0.9), bevel=0.85, seg=3)
    shell(corps, "Ventre", t["white"], [((0, 0, 0.76), (0, 0, 1))], d=0.01)
    hy, hz = -0.82, 1.22
    tete = box("Tete", c, (0, hy, hz), (0.72, 0.6, 0.62), taper=(0.88, 0.86), bevel=0.8, seg=3, piv=(0, 0.5, 0))
    for k in (1, -1):
        box("Joue" + G(k), t["white"], (k * 0.27, hy - 0.18, hz - 0.13), (0.32, 0.32, 0.3), rot=(0, 0, k * 0.2), bevel=0.85, seg=2)
        box("Oreille" + G(k), c, (k * 0.25, hy + 0.06, hz + 0.34), (0.19, 0.1, 0.17), taper=(0.65, 0.8), piv=(0, 0, -0.5), bevel=0.8, seg=1)
    box("Museau", t["white"], (0, hy - 0.35, hz - 0.12), (0.4, 0.22, 0.28), bevel=0.85, seg=2)
    box("Nez", t["nose"], (0, hy - 0.465, hz - 0.02), (0.15, 0.06, 0.09), taper=(1.2, 1), btaper=(0.5, 1), bevel=0.6, seg=1)
    eye_pair(0, hy - 0.33, hz + 0.11, 0.17, r=0.06, look=(0, -1, 0))
    tr = [shell(tete, "r", dk, wedge_planes(hy + yy, hz + 0.18, lean=0, spread=0.12)) for yy in (0.0, 0.15)]
    for k in (1, -1):
        tr.append(shell(tete, "r", dk, wedge_planes(hy + 0.05, hz - 0.05, lean=0.3, spread=0.09, axis_x=(k, 0.3))))
    join("Tete_Raies", dk, tr, origin=(0, hy + 0.3, hz))
    rs = []
    for y in (-0.42, -0.16, 0.1, 0.36, 0.62, 0.86):
        rs.append(shell(corps, "r", dk, wedge_planes(y, 0.82, lean=0.15, spread=0.07)))
    join("Rayure", dk, rs)
    legs = legs4(c, t["paw"], 0.26, -0.36, 0.78, 0.72, 0.0, 0.23, 0.25, hoof_h=0.1, taper=0.9, hoof_name="Pied", fy=0.03)
    leg_rings(legs, dk, (0.3, 0.48))
    pts = spline([(0, 0.96, 1.12), (0, 1.32, 0.98), (0, 1.55, 1.1), (0, 1.68, 1.35)], 3)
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
    corps = box("Corps", c, (0, 0.22, 1.12), (1.3, 2.0, 1.12), taper=(0.84, 0.88), btaper=(0.86, 0.9), bevel=0.85, seg=3)
    # plis de la peau (armure) : couches collees au corps, epaules et hanches
    pl = []
    for k in (1, -1):
        pl.append(shell(corps, "p", dk, band_planes(1, -0.62, -0.28) + [((k * 0.2, 0, 0), (-k, 0, 0)), ((0, 0, 0.75), (0, 0, -1))], d=0.025))
        pl.append(shell(corps, "p", dk, band_planes(1, 0.72, 1.02) + [((k * 0.2, 0, 0), (-k, 0, 0)), ((0, 0, 0.8), (0, 0, -1))], d=0.025))
    join("Plaque", dk, pl)
    hy, hz = -1.0, 1.02
    hr = (0.2, 0, 0)
    box("Tete", c, (0, hy, hz), (0.8, 1.0, 0.72), taper=(0.84, 0.78), btaper=(0.9, 0.95), rot=hr, bevel=0.8, seg=3, piv=(0, 0.5, 0))
    box("Levre", c, off((0, hy, hz), hr, (0, -0.5, -0.12)), (0.56, 0.32, 0.36), rot=hr, bevel=0.85, seg=2)
    hb = Vector(off((0, hy, hz), hr, (0, -0.38, 0.3)))
    sweep("Corne_Avant", r["horn"], spline([tuple(hb), tuple(hb + Vector((0, -0.12, 0.32))), tuple(hb + Vector((0, -0.02, 0.62)))], 2), (0.18, 0.03), verts=8)
    hb2 = Vector(off((0, hy, hz), hr, (0, -0.05, 0.36)))
    sweep("Corne_Arriere", r["horn"], [tuple(hb2), tuple(hb2 + Vector((0, -0.04, 0.24)))], (0.11, 0.03), verts=8)
    for k in (1, -1):
        box("Oreille" + G(k), c, off((0, hy, hz), hr, (k * 0.26, 0.38, 0.4)), (0.15, 0.09, 0.28), taper=(0.6, 0.8), rot=(0, k * 0.3, 0), piv=(0, 0, -0.5), bevel=0.7, seg=1)
    ec = Vector(off((0, hy, hz), hr, (0, -0.1, 0.06)))
    eye_pair(0, ec.y, ec.z, 0.335, r=0.065, look=(1, -0.25, 0))
    n = Vector(off((0, hy, hz), hr, (0, -0.68, -0.05)))
    nostrils("3C3E44", 0, n.y, n.z, r=0.04, gap=0.13)
    legs4(c, r["hoof"], 0.42, -0.5, 0.9, 0.8, 0.11, 0.4, 0.42, hoof_h=0.13, taper=0.88, fy=0.02)
    tail(c, dk, [(0, 1.12, 1.4), (0, 1.3, 1.15), (0, 1.32, 0.95)], 0.045, 0.035, tuft_r=(0.06, 0.06, 0.1))


# =====================================================================================================================
# HIPPOPOTAME
HIP = dict(main="8E7C99", dark="6E5E7A", light="D9A2B0", tooth="F6F1E4", inner="C77E8E")


def pal_hippo():
    h = HIP
    return palettes_for("Hippo", {h["main"]: "main", h["dark"]: "dark", h["light"]: "light", h["tooth"]: "keep", h["inner"]: "keep"})


@animal(pal_hippo)
def animal_hippo():
    h = HIP; c, dk = h["main"], h["dark"]
    corps = box("Corps", c, (0, 0.2, 0.92), (1.45, 2.0, 1.12), taper=(0.82, 0.86), btaper=(0.84, 0.9), bevel=0.9, seg=3)
    shell(corps, "Ventre", h["light"], [((0, 0, 0.5), (0, 0, 1))], d=0.01)
    hy, hz = -0.95, 1.05
    box("Tete", c, (0, hy, hz), (1.02, 0.8, 0.72), taper=(0.86, 0.86), bevel=0.8, seg=3, piv=(0, 0.5, 0))
    box("Museau", c, (0, hy - 0.5, hz - 0.12), (1.12, 0.62, 0.54), taper=(0.92, 0.85), bevel=0.8, seg=3)
    box("Machoire", h["light"], (0, hy - 0.48, hz - 0.45), (1.0, 0.6, 0.2), bevel=0.7, seg=2, piv=(0, 0.5, 0.5))
    for k in (1, -1):
        box("Dent" + G(k), h["tooth"], (k * 0.33, hy - 0.72, hz - 0.36), (0.09, 0.08, 0.16), taper=(0.5, 0.6), bevel=0.5, seg=1)
        ell("Bosse_Oeil" + G(k), c, (k * 0.29, hy - 0.08, hz + 0.33), (0.17, 0.17, 0.14), seg=10, rings=6)
        box("Oreille" + G(k), c, (k * 0.36, hy + 0.24, hz + 0.37), (0.13, 0.08, 0.13), taper=(0.7, 0.8), piv=(0, 0, -0.5), bevel=0.7, seg=1)
        box("Oreille_Dedans" + G(k), h["inner"], (k * 0.36, hy + 0.195, hz + 0.37), (0.07, 0.02, 0.08), bevel=0.4, seg=1)
        ell("Narine" + G(k), dk, (k * 0.23, hy - 0.62, hz + 0.15), (0.07, 0.06, 0.04), seg=8, rings=4)
    eye_pair(0, hy - 0.2, hz + 0.35, 0.29, r=0.065, look=(0.2, -0.98, 0))
    legs4(c, None, 0.46, -0.48, 0.8, 0.6, 0.0, 0.44, 0.46, taper=0.95, toes=h["light"])
    box("Queue", c, (0, 1.2, 0.98), (0.12, 0.08, 0.3), taper=(0.6, 1), rot=(-0.3, 0, 0), piv=(0, 0, 0.5), bevel=0.6, seg=1)


# =====================================================================================================================
# AUTRUCHE (bipede : Jambe_G / Jambe_D, ailes Aile_G / Aile_D)
OST = dict(main="2C2A2E", white="F4F0E6", skin="E2B4A2", beak="E6A574", eye="FFFFFF")


def pal_ostrich():
    o = OST
    return palettes_for("Ostrich", {o["main"]: "main", o["white"]: "keep", o["skin"]: "keep", o["beak"]: "keep"})


@animal(pal_ostrich)
def animal_ostrich():
    o = OST
    box("Corps", o["main"], (0, 0.1, 1.42), (0.86, 1.1, 0.72), taper=(0.8, 0.8), btaper=(0.78, 0.8), shift=(0, 0.02), bevel=0.95, seg=3)
    for k in (1, -1):
        ell("Aile" + G(k), o["white"], (k * 0.42, 0.25, 1.46), (0.1, 0.42, 0.26), seg=10, rings=6, rot=(-0.3, 0, k * 0.08), piv=(k * 0.32, 0.0, 1.55))
        ell("Aile_Plume" + G(k), o["white"], (k * 0.4, 0.6, 1.58), (0.09, 0.2, 0.14), seg=8, rings=5, rot=(-0.6, 0, 0), piv=(k * 0.32, 0.0, 1.55))
    ell("Queue", o["white"], (0, 0.66, 1.66), (0.24, 0.2, 0.18), seg=10, rings=6, rot=(-0.5, 0, 0), piv=(0, 0.5, 1.55))
    neck = spline([(0, -0.3, 1.62), (0, -0.42, 2.05), (0, -0.4, 2.45), (0, -0.5, 2.68)], 3)
    sweep("Cou", o["skin"], neck, (0.12, 0.085), verts=8)
    hy, hz = -0.56, 2.76
    box("Tete", o["skin"], (0, hy, hz), (0.32, 0.38, 0.3), bevel=0.85, seg=2, piv=(0, 0.5, -0.2))
    box("Huppe", o["main"], (0, hy + 0.05, hz + 0.17), (0.14, 0.18, 0.08), bevel=0.8, seg=1)
    box("Bec", o["beak"], (0, hy - 0.26, hz - 0.05), (0.2, 0.22, 0.09), taper=(0.9, 0.9), btaper=(0.9, 0.9), bevel=0.6, seg=1)
    eye_pair(0, hy - 0.08, hz + 0.04, 0.125, r=0.065, look=(0.8, -0.6, 0), white=o["eye"])
    for k in (1, -1):
        x = k * 0.2
        box("Cuisse" + G(k), o["skin"], (x, 0.2, 1.05), (0.24, 0.28, 0.42), btaper=(0.6, 0.6), piv=(0, 0, 0.5), bevel=0.8, seg=2)
        sweep("Jambe" + G(k), o["skin"], [(x, 0.22, 0.88), (x, 0.28, 0.55), (x, 0.08, 0.12)], (0.065, 0.05), verts=6)
        box("Pied" + G(k), o["skin"], (x, 0.0, 0.05), (0.16, 0.3, 0.1), taper=(0.8, 0.8), piv=(0, 0.3, 0.5), bevel=0.6, seg=1)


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
    corps = box("Corps", c, (0, 0.0, 0.42), (0.92, 1.55, 0.5), taper=(0.84, 0.92), btaper=(0.94, 0.96), bevel=0.8, seg=3)
    shell(corps, "Ventre", k_["light"], [((0, 0, 0.3), (0, 0, 1))], d=0.01)
    join("Plaque_Dos", dk, [ell("p", dk, (x, y, 0.66), (0.09, 0.1, 0.06), seg=6, rings=4) for y in (-0.5, -0.2, 0.1, 0.4) for x in (-0.18, 0.18)])
    tpts = spline([(0, 0.6, 0.42), (0, 1.0, 0.38), (0.1, 1.35, 0.3), (0.04, 1.68, 0.22)], 3)
    rad = [0.3 * (1 - 0.8 * i / (len(tpts) - 1)) for i in range(len(tpts))]
    sweep("Queue", c, tpts, rad, verts=8, squash=0.85)
    join("Queue_Crete", dk, [ell("p", dk, (tpts[i][0], tpts[i][1], tpts[i][2] + rad[i] * 0.92), (0.05, 0.07, 0.05), seg=6, rings=4)
                             for i in range(1, len(tpts) - 1, 2)], origin=tpts[0])
    hy, hz = -0.85, 0.46
    box("Tete", c, (0, hy, hz), (0.7, 0.52, 0.42), taper=(0.9, 0.9), bevel=0.8, seg=2, piv=(0, 0.5, 0))
    box("Museau", c, (0, hy - 0.52, hz - 0.03), (0.52, 0.68, 0.22), taper=(0.92, 0.95), bevel=0.75, seg=2)
    box("Machoire", k_["light"], (0, hy - 0.46, hz - 0.2), (0.48, 0.72, 0.12), bevel=0.6, seg=1, piv=(0, 0.5, 0.5))
    box("Gorge", k_["mouth"], (0, hy - 0.38, hz - 0.13), (0.42, 0.56, 0.04), bevel=0.3, seg=1)
    teeth = []
    for k in (1, -1):
        for j in range(4):
            teeth.append(box("d", k_["tooth"], (k * 0.22, hy - 0.3 - j * 0.13, hz - 0.15), (0.05, 0.05, 0.08), taper=(0.4, 0.4), rot=(math.pi, 0, 0), bevel=0.3, seg=1))
    join("Dent", k_["tooth"], teeth)
    for k in (1, -1):
        box("Arcade" + G(k), c, (k * 0.18, hy - 0.05, hz + 0.25), (0.22, 0.24, 0.17), bevel=0.85, seg=2)
        ell("Narine" + G(k), dk, (k * 0.08, hy - 0.8, hz + 0.09), (0.04, 0.04, 0.03), seg=6, rings=4)
    eye_pair(0, hy - 0.15, hz + 0.29, 0.18, r=0.065, look=(0.5, -0.86, 0), white=k_["eye"])
    for k in (1, -1):
        for av, y in (("Av", -0.45), ("Ar", 0.45)):
            box("Patte_" + av + G(k), c, (k * 0.5, y, 0.22), (0.22, 0.24, 0.4), btaper=(1.1, 1.15), rot=(0, k * 0.55, 0), piv=(-k * 0.0, 0, 0.5), bevel=0.75, seg=2)
            box("Pied_" + av + G(k), dk, (k * 0.6, y - 0.05, 0.05), (0.24, 0.32, 0.1), bevel=0.6, seg=1, piv=(0, 0, 0.5))


# =====================================================================================================================
# GORILLE (primate bipede : Jambe_G/D, Bras_G/D, appui sur les poings)
GOR = dict(main="3C3C42", dark="232327", light="9A9AA4", face="5C4C46", eye="FFFFFF")


def pal_gorilla():
    g = GOR
    # variantes Epic/Legendary : le dos argente prend la couleur vive de la variante (neon, magma, spectral)
    return palettes_for("Gorilla", {g["main"]: "main", g["dark"]: "dark", g["light"]: "light", g["face"]: "keep"},
                        override={"Neon": {"light": (80, 240, 120)}, "Magma": {"light": (250, 110, 30)}, "Spectral": {"light": (255, 255, 255)}})


@animal(pal_gorilla)
def animal_gorilla():
    g = GOR; c, dk = g["main"], g["dark"]
    br = (0.3, 0, 0)
    corps = box("Corps", c, (0, 0.18, 1.2), (1.1, 0.8, 1.0), taper=(1.05, 1.0), btaper=(0.7, 0.8), rot=br, piv=(0, 0, -0.5), bevel=0.85, seg=3)
    shell(corps, "Dos", g["light"], [((0, 0.3, 0), (0, -1, 0)), ((0, 0, 0.95), (0, 0, -1))], d=0.02)
    shell(corps, "Ventre", g["face"], [((0, -0.05, 0), (0, 1, 0)), ((0.28, 0, 0), (1, 0, 0)), ((-0.28, 0, 0), (-1, 0, 0)), ((0, 0, 1.45), (0, 0, 1)), ((0, 0, 0.8), (0, 0, -1))], d=0.015)
    hy, hz = -0.3, 1.9
    box("Tete", c, (0, hy, hz), (0.58, 0.54, 0.58), taper=(0.7, 0.8), bevel=0.85, seg=3, piv=(0, 0.4, -0.3))
    box("Visage", g["face"], (0, hy - 0.25, hz - 0.08), (0.44, 0.12, 0.4), btaper=(1.1, 1), bevel=0.85, seg=2)
    box("Front", dk, (0, hy - 0.3, hz + 0.1), (0.48, 0.12, 0.08), bevel=0.6, seg=1)
    box("Museau", g["face"], (0, hy - 0.33, hz - 0.17), (0.32, 0.12, 0.18), bevel=0.85, seg=1)
    nostrils(dk, 0, hy - 0.4, hz - 0.12, r=0.03, gap=0.05)
    for k in (1, -1):
        box("Oreille" + G(k), g["face"], (k * 0.3, hy, hz - 0.02), (0.06, 0.1, 0.12), bevel=0.7, seg=1)
    eye_pair(0, hy - 0.33, hz + 0.02, 0.1, r=0.05, look=(0, -1, 0), white=g["eye"])
    for k in (1, -1):
        sweep("Bras" + G(k), c, spline([(k * 0.58, -0.1, 1.55), (k * 0.72, -0.3, 1.0), (k * 0.68, -0.42, 0.3)], 2), (0.22, 0.17), verts=10)
        box("Poing" + G(k), dk, (k * 0.68, -0.44, 0.13), (0.3, 0.32, 0.26), bevel=0.85, seg=2, piv=(0, 0, 0.5))
        box("Jambe" + G(k), c, (k * 0.3, 0.38, 0.42), (0.34, 0.38, 0.62), btaper=(0.85, 0.85), piv=(0, 0, 0.5), bevel=0.85, seg=2)
        box("Pied" + G(k), dk, (k * 0.3, 0.32, 0.06), (0.3, 0.42, 0.12), piv=(0, 0, 0.5), bevel=0.7, seg=1)


if __name__ == "__main__":
    finish("manifest_animaux_base")
