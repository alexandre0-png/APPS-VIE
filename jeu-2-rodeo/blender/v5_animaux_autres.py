# Rodeo ART BIBLE V3, lot « animaux autres » : panda, oryx, bison, loup, manchots, flamant, ours polaire, chameau, bouquetin,
# mouflon, renne, cerf, singe, vautour (en vol), aigle, oiseau d'ambiance, puis les especes v1 des iles 1 a 3.
# Usage : /tmp/bpyenv/bin/python blender/v5_animaux_autres.py art/out/animaux_autres --preview art/out/preview/animaux_autres [animal_xxx ...]
import os, sys, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from v5_kit_autres import *


# ================================================================ briques de quadrupede
def body(col, yf, yb, z, a, b, hump=0.0, chest=1.0, rump=1.0, sag=0.0, n=12, p=2.3, name="Corps", humpy=0.18, flat=0.0):
    L = yb - yf
    hy = yf + L * humpy
    secs = [
        (V((0, yf - L * 0.02, z + b * 0.12)), a * 0.42 * chest, b * 0.5 * chest),
        (V((0, yf + L * 0.1, z + b * 0.06 + hump * 0.45)), a * 0.86 * chest, b * 0.92 * chest + hump * 0.5),
        (V((0, hy + L * 0.12, z + hump * 0.35)), a * 0.98 * chest, b * chest + hump * 0.55),
        (V((0, yf + L * 0.55, z - sag)), a, b * 0.95),
        (V((0, yf + L * 0.8, z + b * 0.04)), a * 0.95 * rump, b * 0.9 * rump),
        (V((0, yb - L * 0.02, z + b * 0.1)), a * 0.62 * rump, b * 0.62 * rump),
    ]
    return loft(name, col, secs, pivot=(0, (yf + yb) / 2, z), n=n, p=p, dome=0.55, flat=flat)


def head(col, hc, hw, hh, hl, pitch=0.0, name="Tete", n=12, p=2.3, back=0.55, front=0.62):
    d = V((0, -math.cos(pitch), -math.sin(pitch)))
    c = V(hc)
    secs = [(c - d * hl, hw * back, hh * back), (c - d * hl * 0.55, hw * 0.94, hh * 0.95), (c, hw, hh),
            (c + d * hl * 0.55, hw * 0.88, hh * 0.86), (c + d * hl * 0.95, hw * front, hh * front)]
    loft(name, col, secs, pivot=c - d * hl, n=n, p=p, dome=0.6)
    return d


def snout(col, hc, d, start, length, sw, sh, drop=0.0, taper=0.78, name="Museau", n=10, p=2.4, up=0.0):
    c = V(hc)
    dn = V((0, 0, -1))
    s0 = c + d * start + dn * drop * 0.4
    s1 = c + d * (start + length * 0.55) + dn * drop * 0.85 + V((0, 0, up * 0.5))
    s2 = c + d * (start + length) + dn * drop + V((0, 0, up))
    loft(name, col, [(s0, sw, sh), (s1, sw * (1 + taper) / 2, sh * 0.95), (s2, sw * taper, sh * taper * 0.95)], pivot=s0, n=n, p=p, dome=0.55)
    return s2


def tail(col, pts, radii, name="Queue", flat=1.0, n=8, tip=None, tipn=2):
    secs = curve([V(q) for q in pts], radii, flat)
    if tip:
        loft(name, col, secs[:-tipn + 1] if tipn > 1 else secs, n=n, dome=0.4)
        loft(name + "Bout", tip, secs[-tipn - 1:], pivot=secs[0][0], n=n, dome=0.6)
    else:
        loft(name, col, secs, n=n, dome=0.6)


def horn(name, col, pts, r0, r1, n=8, flat=1.0, rot=None):
    k = len(pts)
    secs = [(V(q), lerp(r0, r1, i / (k - 1)), lerp(r0, r1, i / (k - 1)) * flat) for i, q in enumerate(pts)]
    loft(name, col, secs, n=n, dome=0.5, p=2.0)


def nose(col, c, r, name="Nez"):
    ell(name, col, c, r, seg=10, rings=5)


def legs4(col, yf, yb, xs, ztop, r_top, r_knee, r_ank, foot_h, hoof=None, paw=None, ztop_b=None, r_top_b=None, xsb=None,
          lx_out=0.0, top_up=0.12, kf=0.0, kb=0.0, footf=None, footb=None):
    for k in (1, -1):
        leg("Patte_Av" + G(k), col if not isinstance(col, tuple) else col[0], (k * xs, yf, ztop), footf if footf is not None else yf,
            kf, r_top, r_knee, r_ank, foot_h, hoof=hoof, paw=paw, top_up=top_up, lx_out=k * lx_out)
        leg("Patte_Ar" + G(k), col if not isinstance(col, tuple) else col[1], (k * (xsb or xs), yb, ztop_b or ztop),
            footb if footb is not None else yb, kb, r_top_b or r_top * 1.1, r_knee, r_ank, foot_h, hoof=hoof, paw=paw,
            hind=True, top_up=top_up, lx_out=k * lx_out)


def eyes2(c, hw, y, z, r, col="1B1B22", spread=0.78, rot=0.0):
    for k in (1, -1):
        eye(k, (k * hw * spread, y, z), r, col=col, rot=(0, 0, -k * rot))




def neck(col, pts, radii, name="Cou", flat=1.0, n=10, p=2.2):
    loft(name, col, curve([V(q) for q in pts], radii, flat), n=n, dome=0.3, p=p)


def polyline(pts, k):
    """reechantillonne une polyligne en k points (pour les cornes annelees)."""
    pts = [V(q) for q in pts]
    seg = [(pts[i + 1] - pts[i]).length for i in range(len(pts) - 1)]
    tot = sum(seg); out = []
    for j in range(k):
        d = tot * j / (k - 1); i = 0
        while i < len(seg) - 1 and d > seg[i]:
            d -= seg[i]; i += 1
        out.append(pts[i].lerp(pts[i + 1], min(1.0, d / seg[i]) if seg[i] > 0 else 0))
    return out


def ridged_horn(name, col, pts, r0, r1, k=10, ridge=0.12, n=8, pivot=None):
    q = polyline(pts, k)
    secs = []
    for i, c in enumerate(q):
        r = lerp(r0, r1, i / (k - 1)) * (1 + (ridge if i % 2 else 0)) if i < k - 1 else r1
        secs.append((c, r, r))
    loft(name, col, secs, n=n, dome=0.6, p=2.0, pivot=pivot)


def spiral_horn(name, col, k, c, R0=0.16, shrink=0.4, w0=0.02, w1=0.16, a0=80, a1=390, r0=0.07, r1=0.02, steps=11, ridge=0.1):
    pts = []
    for i in range(steps):
        t = i / (steps - 1)
        th = math.radians(a0 + (a1 - a0) * t)
        R = R0 * (1 - shrink * t)
        pts.append(V(c) + V((k * (w0 + (w1 - w0) * t), -R * math.cos(th), R * math.sin(th))))
    secs = []
    for i, q in enumerate(pts):
        r = lerp(r0, r1, i / (steps - 1)) * (1 + (ridge if i % 2 else 0))
        secs.append((q, r, r))
    loft(name, col, secs, n=8, dome=0.6, p=2.0, pivot=pts[0])


def antler_bm(bm, k, base, beam, tines, r0, r1, n=6):
    """bois de cervide : beam = points du merrain (relatifs a base, x deja signe par k), tines = [(index, direction, longueur)]."""
    b = V(base)
    pts = [b + V((k * q[0], q[1], q[2])) for q in beam]
    kk = len(pts)
    loft_bm(bm, [(q, lerp(r0, r1, i / (kk - 1)), lerp(r0, r1, i / (kk - 1))) for i, q in enumerate(pts)], n=n, dome=0.6)
    for idx, dv, ln in tines:
        root = pts[idx]
        d = V((k * dv[0], dv[1], dv[2])).normalized()
        r = lerp(r0, r1, idx / (kk - 1)) * 0.8
        loft_bm(bm, [(root - d * r * 0.5, r, r), (root + d * ln * 0.6, r * 0.75, r * 0.75), (root + d * ln, r * 0.35, r * 0.35)], n=n, dome=0.6)


def wing_folded(k, col, sh, tip, chord, thick, name="Aile", tipcol=None, droop=0.0):
    """aile repliee le long du flanc : epaule -> pointe (vers l'arriere)."""
    sh, tip = V(sh), V(tip)
    mid = sh.lerp(tip, 0.45) + V((k * 0.01, 0, -droop))
    secs = [(sh, thick * 0.8, chord * 0.55), (mid, thick, chord), (sh.lerp(tip, 0.8), thick * 0.7, chord * 0.62), (tip, thick * 0.3, chord * 0.2)]
    if tipcol:
        loft(name + "_" + G(k), col, secs[:3], pivot=sh, n=8, p=2.0, dome=0.3, upref=(k, 0, 0))
        loft(name + "Pointe_" + G(k), tipcol, secs[2:], pivot=sh, n=8, p=2.0, dome=0.3, upref=(k, 0, 0))
    else:
        loft(name + "_" + G(k), col, secs, pivot=sh, n=8, p=2.0, dome=0.3, upref=(k, 0, 0))


def bird_leg(k, col, hip, foot, r, toecol=None, name="Jambe", knee=None, toes=3, toe_len=0.08):
    hip, foot = V(hip), V(foot)
    pts = [hip, knee if knee is not None else hip.lerp(foot, 0.5), foot + V((0, 0, r))]
    loft(name + "_" + G(k), col, [(pts[0], r * 1.6, r * 1.6), (V(pts[1]), r * 1.1, r * 1.1), (pts[2], r, r)], pivot=hip, n=7, dome=0.4)
    tc = toecol or col

    def toes_bm(bm):
        for j in range(toes):
            ang = (j - (toes - 1) / 2) * 0.55
            d = V((math.sin(ang), -math.cos(ang), 0))
            loft_bm(bm, [(foot + V((0, 0, r * 0.8)), r * 0.9, r * 0.7), (foot + d * toe_len + V((0, 0, r * 0.5)), r * 0.6, r * 0.45)], n=6, dome=0.5)
        loft_bm(bm, [(foot + V((0, 0, r * 0.8)), r * 0.7, r * 0.6), (foot + V((0, toe_len * 0.5, r * 0.5)), r * 0.45, r * 0.4)], n=6, dome=0.5)
    make(name + "_Pied_" + G(k), tc, toes_bm, pivot=hip)


def tuft_tail(col, tipcol, base, pts, r, name="Queue"):
    allp = [V(base)] + [V(q) for q in pts]
    loft(name, col, curve(allp, [r * 1.2] + [r] * (len(pts) - 1) + [r * 0.8]), n=7, dome=0.3)
    e = allp[-1]
    ell(name + "Touffe", tipcol, e + (e - allp[-2]).normalized() * r * 2.2, (r * 2.0, r * 2.0, r * 3.2), pivot=allp[0], seg=8, rings=5,
        rot=((e - allp[-2]).to_track_quat("Z", "Y").to_euler()))


# ================================================================ PANDA (Grande Muraille)
@animal
def animal_panda():
    W, K, P = "F4F2EA", "26262C", "3A3A42"
    body(W, -0.55, 0.55, 0.64, 0.43, 0.39, hump=0.03, chest=1.02, rump=1.0, sag=0.02, humpy=0.2)
    loft("Epaules", K, [(V((0, -0.42, 0.68)), 0.405, 0.375), (V((0, -0.32, 0.69)), 0.45, 0.41), (V((0, -0.16, 0.68)), 0.445, 0.405),
                        (V((0, -0.06, 0.66)), 0.41, 0.375)], n=12, p=2.3, cap0=False, cap1=False)
    hc = V((0, -0.74, 1.02))
    d = head(W, hc, 0.37, 0.32, 0.27, pitch=0.12, n=12, p=2.2, back=0.6, front=0.7)
    snout(W, hc, d, 0.13, 0.21, 0.155, 0.12, drop=0.08, taper=0.8)
    nose(K, hc + d * 0.37 + V((0, 0, -0.035)), (0.075, 0.048, 0.048))
    for k in (1, -1):
        ell("MasqueOeil_" + G(k), K, (k * 0.155, -0.975, 1.045), (0.095, 0.055, 0.12), seg=10, rings=6, rot=(0.25, 0.0, -k * 0.6))
        eye(k, (k * 0.16, -1.018, 1.06), (0.045, 0.028, 0.05))
        ell("Oreille_" + G(k), K, (k * 0.28, -0.66, 1.3), (0.115, 0.07, 0.105), pivot=(k * 0.24, -0.66, 1.22), seg=10, rings=6)
    legs4((K, K), -0.33, 0.33, 0.26, 0.62, 0.17, 0.145, 0.14, 0.0, paw=(P, 0.2), top_up=0.15, kb=0.03)
    ell("Queue", W, (0, 0.63, 0.74), (0.085, 0.075, 0.085), pivot=(0, 0.56, 0.76), seg=8, rings=5)
    variants("animal_panda", {"main": [W], "dark": [K, P]}, [
        ("Base", "Panda géant", "F4F2EA", "26262C", "F4F2EA"),
        ("Brun", "Panda brun (Qinling)", "EFE3D0", "6B4A33", "EFE3D0"),
        ("Bambou", "Panda Bambou", "F1F5E6", "3F6B3A", "F1F5E6"),
        ("Sakura", "Panda Sakura", "FBEFF2", "C9668A", "FBEFF2"),
    ])


# ================================================================ LOUP (Montagnes glacees)
def canid(C, Cr, D, N, scale_ear=1.0, L=1.0, legr=1.0, tailbig=1.0, snout_len=0.27, name_extra=None, mane=True, earin=None):
    body(C, -0.56 * L, 0.5 * L, 0.74, 0.29, 0.3, hump=0.06, chest=1.12, rump=0.88, sag=0.03)
    loft("Poitrail", Cr, [(V((0, -0.6 * L, 0.84)), 0.14, 0.15), (V((0, -0.53 * L, 0.68)), 0.22, 0.23), (V((0, -0.36 * L, 0.56)), 0.19, 0.15)], n=10, dome=0.5)
    if mane:
        neck(C, [(0, -0.38 * L, 0.86), (0, -0.58 * L, 1.0), (0, -0.72 * L, 1.08)], [0.26, 0.25, 0.19])
    else:
        neck(C, [(0, -0.4 * L, 0.84), (0, -0.58 * L, 0.96), (0, -0.7 * L, 1.04)], [0.2, 0.18, 0.15])
    hc = V((0, -0.8 * L, 1.12))
    d = head(C, hc, 0.24, 0.21, 0.2, pitch=0.06, n=12)
    snout(Cr, hc, d, 0.1, snout_len, 0.115, 0.09, drop=0.05, taper=0.68)
    nose(N, hc + d * (0.1 + snout_len + 0.005) + V((0, 0, -0.035)), (0.05, 0.035, 0.038))
    for k in (1, -1):
        loft("Joue_" + G(k), Cr, [(V((k * 0.12, -0.84 * L, 1.06)), 0.07, 0.06), (V((k * 0.23, -0.79 * L, 1.0)), 0.07, 0.07), (V((k * 0.3, -0.74 * L, 0.96)), 0.02, 0.03)], n=8)
        eye(k, (k * 0.125, hc.y - 0.175, 1.17), (0.042, 0.026, 0.042), col="2A2420")
        ear(k, (k * 0.12, hc.y + 0.03, 1.29), (k * 0.35, 0.12, 1), 0.2 * scale_ear, 0.15 * scale_ear, 0.04, C, inner=earin or D, curl=-0.05)
    legs4(C, -0.38 * L, 0.34 * L, 0.15, 0.74, 0.11 * legr, 0.075 * legr, 0.068 * legr, 0.0, paw=(D, 0.13), kb=0.02)
    tail(C, [(0, 0.5 * L, 0.88), (0, 0.66 * L, 0.78), (0, 0.78 * L, 0.6), (0, 0.83 * L, 0.42)], [0.08 * tailbig, 0.13 * tailbig, 0.12 * tailbig, 0.06], tip=D)


@animal
def animal_wolf():
    C, Cr, D, N = "8E929C", "E2E3E6", "4E5260", "1E1E24"
    canid(C, Cr, D, N)
    variants("animal_wolf", {"main": [C], "dark": [D], "light": [Cr]}, [
        ("Base", "Loup gris", "8E929C", "4E5260", "E2E3E6"),
        ("Arctique", "Loup arctique", "E8E8EE", "A9AEBB", "FFFFFF"),
        ("Noir", "Loup noir", "3A3B42", "1E1E24", "8A8C96"),
        ("Roux", "Loup roux", "B8774A", "6A4028", "EAD7C0"),
    ])


@animal
def animal_fox():
    C, Cr, D, N = "E0782E", "FBF4EA", "2E2420", "1A1414"
    canid(C, Cr, D, N, scale_ear=1.35, L=0.95, legr=0.85, tailbig=1.45, snout_len=0.25, mane=False, earin=D)
    variants("animal_fox", {"main": [C], "dark": [D], "light": [Cr]}, [
        ("Base", "Renard roux", "E0782E", "2E2420", "FBF4EA"),
        ("Argente", "Renard argenté", "5E6068", "26262C", "E4E4EA"),
        ("Croise", "Renard croisé", "C9934E", "3A2A1E", "F4EAD8"),
        ("Blanc", "Renard des neiges", "F2F2F4", "B6BAC4", "FFFFFF"),
    ])


# ================================================================ VAUTOUR EN VOL (Savane)
@animal
def animal_vulture():
    """Vautour EN VOL : ailes deployees (Aile_G/Aile_D, origine a l'epaule), pattes repliees, queue en eventail, cou nu."""
    B, Dk, Cr, Sk, Bk = "7A5A44", "4A3426", "F2E6D2", "E7A99A", "3A3A3A"
    # retours 2 (S8) : vautour plus TRAPU (corps, collerette et tete plus gros, ailes plus larges) : lisible a petite taille
    loft("Corps", B, [(V((0, -0.47, 0.42)), 0.15, 0.15), (V((0, -0.3, 0.42)), 0.29, 0.24), (V((0, -0.05, 0.42)), 0.32, 0.25),
                      (V((0, 0.25, 0.43)), 0.23, 0.17), (V((0, 0.44, 0.45)), 0.1, 0.08)], pivot=(0, 0, 0.42), n=12, dome=0.5)
    loft("Collerette", Cr, [(V((0, -0.36, 0.45)), 0.25, 0.21), (V((0, -0.47, 0.48)), 0.27, 0.23), (V((0, -0.56, 0.5)), 0.16, 0.14)], n=12, dome=0.3, p=2.0)
    neck(Sk, [(0, -0.5, 0.49), (0, -0.62, 0.53), (0, -0.7, 0.57)], [0.09, 0.08, 0.085], n=8)
    hc = V((0, -0.78, 0.59))
    head(Sk, hc, 0.135, 0.125, 0.12, pitch=0.12, n=10)
    loft("Bec", "E8D9A8", [(V((0, -0.87, 0.595)), 0.06, 0.066), (V((0, -0.96, 0.585)), 0.045, 0.05), (V((0, -1.03, 0.57)), 0.032, 0.036)], n=8, dome=0.2)
    loft("BecPointe", Bk, [(V((0, -1.025, 0.57)), 0.03, 0.035), (V((0, -1.065, 0.54)), 0.02, 0.023), (V((0, -1.07, 0.505)), 0.008, 0.01)], pivot=(0, -1.03, 0.57), n=6, dome=0.2)
    for k in (1, -1):
        eye(k, (k * 0.095, -0.84, 0.635), (0.036, 0.031, 0.036), col="20160F")
        ell("Sourcil_" + G(k), Dk, (k * 0.09, -0.845, 0.675), (0.048, 0.04, 0.016), seg=8, rings=4, rot=(0, k * 0.4, 0))
        sh = V((k * 0.2, -0.12, 0.47))
        # aile : bord d'attaque arrondi, corde qui s'affine, extremite relevee
        pts = [sh, V((k * 0.42, -0.12, 0.53)), V((k * 0.7, -0.08, 0.64)), V((k * 0.94, -0.03, 0.78))]
        chord = [0.3, 0.36, 0.33, 0.25]
        thick = [0.06, 0.05, 0.038, 0.028]
        loft("Aile_" + G(k), B, [(q + V((0, 0.03 * i, 0)), t, c) for i, (q, c, t) in enumerate(zip(pts, chord, thick))], pivot=sh, n=10, p=2.0, dome=0.2, upref=(0, -1, 0))
        loft("AileCouverture_" + G(k), Cr, [(V((k * 0.2, -0.21, 0.5)), 0.035, 0.075), (V((k * 0.48, -0.21, 0.545)), 0.032, 0.085),
                                            (V((k * 0.74, -0.16, 0.67)), 0.024, 0.06)], pivot=sh, n=8, p=2.0, dome=0.3, upref=(0, -1, 0))

        def pennes(bm, k=k):
            for j in range(4):
                r0 = V((k * 0.92, -0.12 + j * 0.065, 0.77))
                d = V((k * (0.24 - j * 0.03), 0.02 + j * 0.035, 0.16 - j * 0.02))
                loft_bm(bm, [(r0, 0.02, 0.05), (r0 + d * 0.6, 0.016, 0.045), (r0 + d, 0.008, 0.02)], n=6, p=2.0, dome=0.3, upref=(0, -1, 0))
        make("AilePennes_" + G(k), Dk, pennes, pivot=sh)
        hip = V((k * 0.1, 0.1, 0.3))
        loft("Jambe_" + G(k), "C9B8A0", [(hip, 0.055, 0.055), (hip + V((k * 0.01, 0.1, -0.07)), 0.04, 0.04), (hip + V((k * 0.01, 0.2, -0.1)), 0.032, 0.032)], pivot=hip, n=8)
        ell("Jambe_Serre_" + G(k), Bk, hip + V((k * 0.01, 0.24, -0.1)), (0.04, 0.045, 0.022), pivot=hip, seg=8, rings=4)

    def queue(bm):
        for j in range(5):
            a = (j - 2) * 0.22
            d = V((math.sin(a), math.cos(a), -0.05))
            r0 = V((0, 0.36, 0.45))
            loft_bm(bm, [(r0, 0.05, 0.02), (r0 + d * 0.22, 0.06, 0.018), (r0 + d * 0.3, 0.04, 0.01)], n=6, p=2.0, dome=0.3, upref=(0, 0, 1))
    make("Queue", Dk, queue, pivot=(0, 0.36, 0.45))
    variants("animal_vulture", {"main": [B], "dark": [Dk], "light": [Cr]}, [
        ("Base", "Vautour", "7A5A44", "4A3426", "F2E6D2"),
        ("Fauve", "Vautour fauve", "B08A5C", "5C4128", "F4EBDC"),
        ("Moine", "Vautour moine", "4A4246", "26222A", "BDB3AD"),
        ("Royal", "Vautour royal", "2E2E36", "1A1A20", "F0F0F0"),
    ])


def surf(y, th, a, b, zc, p=2.3, out=1.0):
    """point (et normale approchee) de la surface d'un corps superellipse a l'abscisse y (th = angle autour de l'axe)."""
    c, s = math.cos(th), math.sin(th)
    x = a * math.copysign(abs(c) ** (2.0 / p), c) * out
    z = zc + b * math.copysign(abs(s) ** (2.0 / p), s) * out
    nrm = V((c / max(a, 1e-3), 0, s / max(b, 1e-3))).normalized()
    return V((x, y, z)), nrm


def spots(name, col, pts, rr=(0.05, 0.045, 0.016), seg=7, rings=4):
    def build(bm):
        for (c, nrm, sc) in pts:
            rot = nrm.to_track_quat("Z", "Y").to_euler()
            ell_bm(bm, c, (rr[0] * sc, rr[1] * sc, rr[2] * sc), seg=seg, rings=rings, rot=rot)
    make(name, col, build, pivot=(0, 0, pts[0][0].z))


def hooved(C, Hf, yf, yb, xs, ztop, rt, rk, ra, fh=0.06, colf=None, colb=None):
    legs4((colf or C, colb or C), yf, yb, xs, ztop, rt, rk, ra, fh, hoof=(Hf, fh))


def ungulate_head(C, hc, hw, hh, hl, pitch, sn_start, sn_len, sw, sh, drop, nosecol, sncol=None, eyer=0.035, eyez=0.03, eyey=None,
                  eyecol="1E1A18", earcol=None, earin=None, ear_len=0.14, ear_w=0.08, ear_dir=(1.0, 0.25, 0.35), ear_x=0.75):
    d = head(C, hc, hw, hh, hl, pitch=pitch, n=12)
    tip = snout(sncol or C, hc, d, sn_start, sn_len, sw, sh, drop=drop, taper=0.82)
    nose(nosecol, tip + d * 0.015 + V((0, 0, sh * 0.1)), (sw * 0.75, sh * 0.35, sh * 0.45))
    hc = V(hc)
    for k in (1, -1):
        ey = eyey if eyey is not None else hc.y - hl * 0.25
        eye(k, (k * hw * 0.82, ey, hc.z + eyez), (eyer * 0.8, eyer * 0.7, eyer), col=eyecol, look=(k * 0.6, -1, 0.1))
        ear(k, (k * hw * ear_x, hc.y + hl * 0.35, hc.z + hh * 0.55), (k * ear_dir[0], ear_dir[1], ear_dir[2]), ear_len, ear_w, 0.025,
            earcol or C, inner=earin, curl=0.0)
    return d


# ================================================================ ORYX (Desert, en sommeil) / antilope
@animal
def animal_oryx():
    C, D, Fl, Hf, Hn = "F1EADB", "2E2828", "B8A68C", "2A2420", "2E2A28"
    body(C, -0.5, 0.48, 1.0, 0.23, 0.26, hump=0.04, chest=1.05, rump=0.95)
    for k in (1, -1):
        loft("Rayure_" + G(k), D, [(V((k * 0.19, -0.36, 0.9)), 0.02, 0.035), (V((k * 0.228, -0.05, 0.86)), 0.02, 0.05), (V((k * 0.215, 0.24, 0.87)), 0.02, 0.04), (V((k * 0.17, 0.4, 0.92)), 0.015, 0.025)],
             n=6, dome=0.5, upref=(k, 0, 0))
        loft("RayureEpaule_" + G(k), Fl, [(V((k * 0.12, -0.34, 0.95)), 0.08, 0.06), (V((k * 0.13, -0.34, 0.82)), 0.085, 0.07)], n=8)
    neck(C, [(0, -0.38, 1.1), (0, -0.55, 1.3), (0, -0.66, 1.42)], [0.16, 0.115, 0.1])
    hc = V((0, -0.72, 1.48))
    d = ungulate_head(C, hc, 0.11, 0.11, 0.12, 0.55, 0.08, 0.13, 0.07, 0.07, 0.02, D, eyer=0.032, ear_len=0.13, ear_dir=(1, 0.2, 0.2))
    for k in (1, -1):
        loft("MasqueJoue_" + G(k), D, [(V((k * 0.085, -0.73, 1.55)), 0.022, 0.02), (V((k * 0.1, -0.8, 1.47)), 0.025, 0.03), (V((k * 0.07, -0.85, 1.37)), 0.02, 0.02)], n=6, upref=(k, 0, 0))
        ridged_horn("Corne_" + G(k), Hn, [(k * 0.045, -0.69, 1.57), (k * 0.07, -0.58, 1.8), (k * 0.1, -0.46, 2.06)], 0.026, 0.008, k=12, ridge=0.18)
    loft("MasqueFront", D, [(V((0, -0.74, 1.58)), 0.05, 0.03), (V((0, -0.8, 1.5)), 0.045, 0.03), (V((0, -0.84, 1.42)), 0.035, 0.03)], n=8)
    hooved(C, Hf, -0.34, 0.32, 0.12, 0.94, 0.085, 0.048, 0.042, colf=C)
    tuft_tail(C, D, (0, 0.48, 1.1), [(0, 0.53, 1.0), (0, 0.55, 0.88)], 0.022)
    variants("animal_oryx", {"main": [C], "dark": [D], "light": [Fl]}, [
        ("Base", "Oryx", "F1EADB", "2E2828", "B8A68C"),
        ("Gemsbok", "Oryx gemsbok", "C9B596", "2A2420", "E8DDCC"),
        ("Sable", "Oryx des sables", "EAD6A8", "6B4A2E", "F6EBD2"),
        ("Lune", "Oryx Lune", "E2E6F4", "3A4268", "FFFFFF"),
    ])


# ================================================================ BISON (espece hors catalogue : modele pret, inerte)
@animal
def animal_bison():
    C, Wl, Wd, Hf, Hn = "8C5C38", "553522", "3E2618", "1E1A18", "2A2420"
    body(C, -0.52, 0.6, 0.82, 0.33, 0.35, hump=0.2, chest=1.12, rump=0.82, humpy=0.12)
    # retours 2 : toison moins « boule » : bosse pointue au garrot qui retombe vers le dos + meches hirsutes
    loft("Toison", Wl, [(V((0, -0.66, 0.84)), 0.27, 0.3), (V((0, -0.54, 0.94)), 0.36, 0.42), (V((0, -0.4, 1.04)), 0.36, 0.44),
                        (V((0, -0.2, 0.98)), 0.33, 0.37), (V((0, 0.02, 0.86)), 0.27, 0.28)], n=12, p=2.1, dome=0.4)

    def meches(bm):
        import random
        rnd = random.Random(4)
        for i in range(16):
            y = -0.6 + 0.6 * (i % 8) / 7 + rnd.uniform(-0.03, 0.03)
            th = (0.25 if i < 8 else 2.9) + rnd.uniform(-0.2, 0.2) + (0.5 if i % 2 else 0)
            q, nrm = surf(y, th, 0.35, 0.4, 0.93, p=2.1)
            dd = (nrm + V((0, 0.4, -0.9))).normalized()
            ell_bm(bm, q + dd * 0.03, (0.07, 0.06, 0.11), seg=6, rings=4, rot=dd.to_track_quat("Z", "Y").to_euler())
        for i in range(5):
            q = V((0, -0.62 + 0.13 * i, 0.88 + 0.36 * math.sin(math.pi * (0.25 + 0.16 * i))))
            ell_bm(bm, q, (0.07, 0.09, 0.07), seg=6, rings=4)
    make("Toison_Meches", Wl, meches, pivot=(0, -0.3, 0.95))
    hc = V((0, -0.84, 0.66))
    d = head(Wl, hc, 0.23, 0.23, 0.19, pitch=1.0, n=12)
    tip = snout(Wd, hc, d, 0.1, 0.12, 0.16, 0.13, drop=0.0, taper=0.9)
    nose("1A1414", tip + V((0, -0.03, -0.02)), (0.12, 0.05, 0.06))
    loft("Barbe", Wd, [(V((0, -0.92, 0.5)), 0.12, 0.08), (V((0, -0.94, 0.38)), 0.1, 0.07), (V((0, -0.93, 0.27)), 0.05, 0.04)], n=8, dome=0.5)
    loft("Toupet", Wd, [(V((0, -0.9, 0.78)), 0.16, 0.08), (V((0, -0.98, 0.86)), 0.15, 0.08), (V((0, -1.0, 0.8)), 0.08, 0.05)], n=8)
    for k in (1, -1):
        eye(k, (k * 0.17, -0.99, 0.7), (0.035, 0.03, 0.036), col="1A1410", look=(k * 0.5, -1, 0))
        horn("Corne_" + G(k), Hn, [(k * 0.17, -0.86, 0.82), (k * 0.27, -0.88, 0.85), (k * 0.31, -0.9, 0.95), (k * 0.29, -0.91, 1.02)], 0.05, 0.014)
        ell("Oreille_" + G(k), Wd, (k * 0.26, -0.8, 0.78), (0.06, 0.035, 0.04), pivot=(k * 0.22, -0.8, 0.78), seg=8, rings=5)
    legs4((Wl, C), -0.38, 0.4, 0.2, 0.72, 0.15, 0.095, 0.08, 0.07, hoof=(Hf, 0.07))
    tuft_tail(C, Wd, (0, 0.6, 0.98), [(0, 0.66, 0.88), (0, 0.68, 0.72)], 0.03)
    variants("animal_bison", {"main": [C], "dark": [Wl, Wd], "light": []}, [
        ("Base", "Bison", "8C5C38", "553522", "D8C0A0"),
        ("Blanc", "Bison blanc", "EDE6D8", "BDAE98", "FFFFFF"),
        ("Nuit", "Bison de nuit", "4A4048", "26222A", "9A90A0"),
        ("Cuivre", "Bison cuivré", "B86B3A", "6E3A1E", "F0C89A"),
    ])


# ================================================================ MANCHOTS (Terrains polaires)
def penguin(name, Bk, W, Pa, Bec, BecB, Ft, sc=1.0, patch="ear", tall=1.0, plastron=True):
    z = lambda v: v * tall
    loft("Corps", Bk, [(V((0, 0.03, z(0.06))), 0.15 * sc, 0.14 * sc), (V((0, 0.02, z(0.24))), 0.27 * sc, 0.25 * sc), (V((0, 0.01, z(0.46))), 0.27 * sc, 0.25 * sc),
                       (V((0, 0.0, z(0.66))), 0.21 * sc, 0.2 * sc), (V((0, 0.0, z(0.8))), 0.15 * sc, 0.14 * sc)], pivot=(0, 0, z(0.4)), n=12, dome=0.5)
    loft("Ventre", W, [(V((0, -0.05, z(0.08))), 0.13 * sc, 0.1 * sc), (V((0, -0.06, z(0.24))), 0.235 * sc, 0.21 * sc), (V((0, -0.06, z(0.46))), 0.235 * sc, 0.21 * sc),
                       (V((0, -0.05, z(0.66))), 0.18 * sc, 0.16 * sc), (V((0, -0.04, z(0.76))), 0.12 * sc, 0.1 * sc)], pivot=(0, 0, z(0.4)), n=12, dome=0.5)
    if plastron:
        loft("Plastron", Pa, [(V((0, -0.095, z(0.62))), 0.15 * sc, 0.12 * sc), (V((0, -0.06, z(0.72))), 0.16 * sc, 0.13 * sc), (V((0, -0.04, z(0.8))), 0.11 * sc, 0.09 * sc)], n=10, dome=0.4)
    hz = z(0.8) + 0.13 * sc
    ell("Tete", Bk, (0, -0.02, hz), (0.155 * sc, 0.16 * sc, 0.15 * sc), pivot=(0, 0.0, z(0.8)), seg=12, rings=8)
    loft("Bec", Bec, [(V((0, -0.15 * sc, hz - 0.01)), 0.04 * sc, 0.045 * sc), (V((0, -0.26 * sc, hz - 0.035)), 0.025 * sc, 0.025 * sc), (V((0, -0.32 * sc, hz - 0.06)), 0.008, 0.008)], n=8, dome=0.3)
    ell("BecBande", BecB, (0, -0.2 * sc, hz - 0.045), (0.025 * sc, 0.06 * sc, 0.016 * sc), seg=8, rings=4, rot=(0.3, 0, 0))
    for k in (1, -1):
        eye(k, (k * 0.09 * sc, -0.12 * sc, hz + 0.03), (0.03 * sc, 0.022 * sc, 0.032 * sc), col="18181E", look=(k * 0.5, -1, 0.1))
        if patch == "ear":
            ell("Joue_" + G(k), Pa, (k * 0.13 * sc, -0.0, hz - 0.03), (0.035 * sc, 0.06 * sc, 0.075 * sc), seg=8, rings=5, rot=(0.4, 0, 0))
        else:
            loft("Joue_" + G(k), Pa, [(V((k * 0.12 * sc, -0.02, hz - 0.02)), 0.03 * sc, 0.05 * sc), (V((k * 0.15 * sc, -0.04, hz - 0.12)), 0.035 * sc, 0.07 * sc)], n=8, upref=(0, -1, 0))
        sh = V((k * 0.23 * sc, 0.0, z(0.64)))
        loft("Aile_" + G(k), Bk, [(sh, 0.035 * sc, 0.09 * sc), (sh + V((k * 0.05, 0.02, -z(0.18))), 0.04 * sc, 0.1 * sc), (sh + V((k * 0.09, 0.05, -z(0.36))), 0.02 * sc, 0.05 * sc)],
             pivot=sh, n=8, p=2.0, dome=0.4)
        bird_leg(k, Ft, (k * 0.09 * sc, -0.02, 0.12), (k * 0.1 * sc, -0.05, 0.0), 0.028 * sc, toes=3, toe_len=0.09 * sc)
    loft("Queue", Bk, [(V((0, 0.2 * sc, z(0.14))), 0.08 * sc, 0.03), (V((0, 0.3 * sc, z(0.06))), 0.06 * sc, 0.02)], n=8, upref=(0, 0, 1))


@animal
def animal_kingpenguin():
    penguin("kingpenguin", "2C2E38", "F6F4EE", "F5A23A", "2A2A30", "F08A3A", "3A3A42", sc=1.0, patch="ear", tall=1.0)
    variants("animal_kingpenguin", {"main": ["2C2E38"], "dark": [], "light": ["F5A23A", "F08A3A"]}, [
        ("Base", "Manchot royal", "2C2E38", "1A1A20", "F5A23A"),
        ("Aube", "Manchot Aube", "3A3F5C", "1A1A2A", "F27AA0"),
        ("Glacier", "Manchot Glacier", "4A6A8C", "263A50", "7FE0F0"),
        ("Or", "Manchot Doré", "3A3020", "1A140A", "F2D040"),
    ])


@animal
def animal_emperorpenguin():
    penguin("emperorpenguin", "262833", "F8F6F0", "F7D27A", "2A2A30", "F28A6A", "33333A", sc=1.1, patch="neck", tall=1.15, plastron=False)
    variants("animal_emperorpenguin", {"main": ["262833"], "dark": [], "light": ["F7D27A", "F28A6A"]}, [
        ("Base", "Pingouin empereur", "262833", "14141A", "F7D27A"),
        ("Minuit", "Empereur de Minuit", "1E2244", "0E1022", "8FA8FF"),
        ("Aurore", "Empereur Aurore", "2E3A4A", "141A22", "7CF0B0"),
        ("Neige", "Empereur des Neiges", "C8CCD8", "8A90A0", "F7E27A"),
    ])


# ================================================================ FLAMANT ROSE (espece hors catalogue : modele pret, inerte)
@animal
def animal_flamingo():
    P, Pd, Bk, Lg, Bw = "F59AB2", "E4688A", "26222A", "EC7E98", "F4E8E0"
    loft("Corps", P, [(V((0, -0.26, 1.02)), 0.09, 0.09), (V((0, -0.16, 1.03)), 0.17, 0.15), (V((0, 0.05, 1.03)), 0.19, 0.16),
                      (V((0, 0.22, 1.05)), 0.13, 0.1), (V((0, 0.32, 1.08)), 0.05, 0.04)], pivot=(0, 0, 1.03), n=12, dome=0.5)
    neck(P, [(0, -0.2, 1.08), (0, -0.3, 1.22), (0, -0.27, 1.38), (0, -0.17, 1.5), (0, -0.19, 1.63), (0, -0.26, 1.72)],
         [0.075, 0.055, 0.048, 0.046, 0.046, 0.05], n=8)
    ell("Tete", P, (0, -0.3, 1.75), (0.07, 0.085, 0.07), pivot=(0, -0.26, 1.72), seg=10, rings=6)
    loft("Bec", Bw, [(V((0, -0.36, 1.76)), 0.035, 0.042), (V((0, -0.43, 1.74)), 0.03, 0.034)], n=8, dome=0.1)
    loft("BecPointe", Bk, [(V((0, -0.43, 1.74)), 0.03, 0.034), (V((0, -0.47, 1.69)), 0.023, 0.026), (V((0, -0.46, 1.64)), 0.01, 0.01)], pivot=(0, -0.43, 1.74), n=8, dome=0.3)
    for k in (1, -1):
        eye(k, (k * 0.055, -0.33, 1.78), (0.02, 0.018, 0.022), col="1A1418", look=(k * 0.6, -1, 0))
        wing_folded(k, Pd, (k * 0.15, -0.12, 1.08), (k * 0.11, 0.3, 1.07), 0.15, 0.05, tipcol=Bk, droop=0.0)
        bird_leg(k, Lg, (k * 0.06, 0.02, 0.96), (k * 0.07, -0.02, 0.0), 0.02, knee=V((k * 0.07, 0.06, 0.5)), toes=3, toe_len=0.09)
    loft("Queue", Pd, [(V((0, 0.28, 1.07)), 0.06, 0.03), (V((0, 0.38, 1.04)), 0.04, 0.015)], n=8, upref=(0, 0, 1))
    variants("animal_flamingo", {"main": [P], "dark": [Pd], "light": [Lg]}, [
        ("Base", "Flamant rose", "F59AB2", "E4688A", "EC7E98"),
        ("Corail", "Flamant corail", "F7906A", "E05A3A", "F4A080"),
        ("Blanc", "Flamant blanc", "F4EEEA", "D8C8C8", "F0B0B8"),
        ("Lilas", "Flamant lilas", "C8A0E8", "9060C0", "D8A8F0"),
    ])


# ================================================================ OURS (polaire, brun)
def bear(C, Cd, Mz, N, hump=0.04, L=1.0):
    body(C, -0.6 * L, 0.58 * L, 0.68, 0.37, 0.38, hump=hump, chest=1.02, rump=1.04, humpy=0.15)
    neck(C, [(0, -0.42 * L, 0.8), (0, -0.66 * L, 0.88), (0, -0.8 * L, 0.9)], [0.29, 0.25, 0.21])
    hc = V((0, -0.9 * L, 0.93))
    d = head(C, hc, 0.23, 0.2, 0.19, pitch=0.12, n=12)
    tip = snout(Mz, hc, d, 0.1, 0.2, 0.125, 0.1, drop=0.05, taper=0.78)
    nose(N, tip + d * 0.01 + V((0, 0, 0.03)), (0.06, 0.04, 0.04))
    for k in (1, -1):
        eye(k, (k * 0.12, hc.y - 0.16, hc.z + 0.07), (0.035, 0.024, 0.038))
        ell("Oreille_" + G(k), C, (k * 0.17, hc.y + 0.06, hc.z + 0.19), (0.07, 0.045, 0.065), pivot=(k * 0.15, hc.y + 0.06, hc.z + 0.14), seg=10, rings=6)
        ell("OreilleInt_" + G(k), Cd, (k * 0.17, hc.y + 0.03, hc.z + 0.19), (0.045, 0.02, 0.042), pivot=(k * 0.15, hc.y + 0.06, hc.z + 0.14), seg=8, rings=5)
    legs4(C, -0.38 * L, 0.38 * L, 0.22, 0.66, 0.16, 0.135, 0.125, 0.0, paw=(Cd, 0.22), kb=0.02)
    ell("Queue", C, (0, 0.62 * L, 0.8), (0.07, 0.07, 0.07), pivot=(0, 0.56 * L, 0.82), seg=8, rings=5)


@animal
def animal_polarbear():
    bear("F4F0E4", "D8D0BC", "F4F0E4", "1E1E24", hump=0.02, L=1.05)
    variants("animal_polarbear", {"main": ["F4F0E4"], "dark": ["D8D0BC"], "light": []}, [
        ("Base", "Ours polaire", "F4F0E4", "D8D0BC", "FFFFFF"),
        ("Creme", "Ours polaire crème", "F2E2C2", "D2B890", "FFF8E8"),
        ("Glace", "Ours des Glaces", "DCEFFA", "9CC4DE", "FFFFFF"),
        ("Aurore", "Ours Aurore", "E8F4EC", "7CD0B0", "FFFFFF"),
    ])


@animal
def animal_bear():
    bear("8A5A36", "5A3A22", "B8916A", "1E1814", hump=0.14)
    variants("animal_bear", {"main": ["8A5A36"], "dark": ["5A3A22"], "light": ["B8916A"]}, [
        ("Base", "Ours brun", "8A5A36", "5A3A22", "B8916A"),
        ("Grizzly", "Grizzly", "A07A52", "5A4430", "D2B48C"),
        ("Noir", "Ours noir", "34302E", "1A1816", "A88A6A"),
        ("Miel", "Ours Miel", "D49A4A", "8A5A26", "F2D49A"),
    ])


# ================================================================ CHAMEAU / DROMADAIRE (hors catalogue : modele pret, inerte)
@animal
def animal_camel():
    S, Sd, Hf, Cr = "DDAE6C", "B5834A", "6A5040", "F0D8B0"
    body(S, -0.5, 0.5, 1.22, 0.25, 0.27, chest=1.0, rump=0.9, sag=0.02)
    loft("Bosse", S, [(V((0, -0.28, 1.36)), 0.12, 0.05), (V((0, -0.12, 1.52)), 0.2, 0.15), (V((0, 0.08, 1.56)), 0.21, 0.16),
                      (V((0, 0.24, 1.44)), 0.14, 0.08), (V((0, 0.32, 1.36)), 0.06, 0.03)], n=10, dome=0.5)
    neck(S, [(0, -0.38, 1.26), (0, -0.58, 1.2), (0, -0.74, 1.32), (0, -0.8, 1.55), (0, -0.82, 1.66)], [0.16, 0.12, 0.1, 0.095, 0.09])
    hc = V((0, -0.88, 1.72))
    ungulate_head(S, hc, 0.1, 0.1, 0.14, 0.18, 0.1, 0.19, 0.075, 0.075, 0.03, "5A4232", sncol=Cr, eyer=0.03, ear_len=0.07, ear_w=0.06,
                  ear_dir=(1, 0.3, 0.6), eyez=0.035)
    for k in (1, -1):
        ell("Sourcil_" + G(k), Sd, (k * 0.085, hc.y - 0.04, hc.z + 0.07), (0.035, 0.04, 0.015), seg=8, rings=4, rot=(0, k * 0.3, 0))
    legs4((S, S), -0.32, 0.32, 0.14, 1.14, 0.105, 0.06, 0.05, 0.05, hoof=(Hf, 0.05))
    tuft_tail(S, Sd, (0, 0.5, 1.3), [(0, 0.55, 1.2), (0, 0.57, 1.05)], 0.025)
    variants("animal_camel", {"main": [S], "dark": [Sd], "light": [Cr]}, [
        ("Base", "Dromadaire", "DDAE6C", "B5834A", "F0D8B0"),
        ("Blanc", "Dromadaire blanc", "F2E8D4", "CDB894", "FFF8EA"),
        ("Brun", "Dromadaire brun", "9A6A42", "6A4428", "C8A07A"),
        ("Dore", "Dromadaire doré", "EBC050", "B8862A", "FFF0B0"),
    ])


# ================================================================ BOUQUETIN (Goat, Montagnes glacees) et MOUFLON
@animal
def animal_goat():
    C, Cr, D, Hf, Hn = "A89A84", "F0E8DA", "4A3E32", "2E2620", "8E7C60"
    body(C, -0.46, 0.44, 0.78, 0.24, 0.27, hump=0.05, chest=1.1, rump=0.95)
    loft("Ventre", Cr, [(V((0, -0.32, 0.6)), 0.15, 0.06), (V((0, 0.0, 0.56)), 0.19, 0.07), (V((0, 0.3, 0.6)), 0.14, 0.06)], n=10, dome=0.4)
    neck(C, [(0, -0.34, 0.9), (0, -0.48, 1.03), (0, -0.56, 1.11)], [0.17, 0.14, 0.13])
    hc = V((0, -0.62, 1.16))
    ungulate_head(C, hc, 0.13, 0.13, 0.13, 0.45, 0.08, 0.13, 0.08, 0.075, 0.03, D, eyer=0.034, ear_len=0.12, ear_dir=(1, 0.3, 0.1))
    loft("Barbe", D, [(V((0, -0.74, 1.02)), 0.04, 0.03), (V((0, -0.76, 0.94)), 0.035, 0.03), (V((0, -0.75, 0.87)), 0.012, 0.012)], n=7)
    for k in (1, -1):
        ridged_horn("Corne_" + G(k), Hn, [(k * 0.05, -0.6, 1.27), (k * 0.09, -0.54, 1.47), (k * 0.12, -0.38, 1.62), (k * 0.14, -0.18, 1.6), (k * 0.15, -0.07, 1.5)],
                    0.052, 0.014, k=16, ridge=0.16)
    hooved(C, Hf, -0.3, 0.3, 0.13, 0.74, 0.09, 0.056, 0.05, colf=C)
    loft("Queue", D, [(V((0, 0.44, 0.92)), 0.045, 0.04), (V((0, 0.5, 0.95)), 0.03, 0.03)], n=7, dome=0.6)
    variants("animal_goat", {"main": [C], "dark": [D], "light": [Cr]}, [
        ("Base", "Bouquetin", "A89A84", "4A3E32", "F0E8DA"),
        ("Alpin", "Bouquetin des Alpes", "8C7660", "3A2C20", "E0D2BE"),
        ("Neige", "Chèvre des neiges", "F2F0EA", "BDB6AA", "FFFFFF"),
        ("Ardoise", "Bouquetin Ardoise", "6E7484", "34384A", "CCD2DE"),
    ])


@animal
def animal_mouflon():
    C, Cr, D, Hf, Hn = "A0603A", "F2E8D8", "3E2A1E", "2A2018", "CDB990"
    # retours 2 : mouflon moins « vache » : corps plus fin et plus court, cou fin, pattes fines, museau clair, cornes plus grosses
    body(C, -0.4, 0.4, 0.78, 0.17, 0.2, hump=0.04, chest=1.1, rump=0.9, sag=0.02)
    loft("Ventre", Cr, [(V((0, -0.28, 0.63)), 0.1, 0.045), (V((0, 0.0, 0.6)), 0.13, 0.05), (V((0, 0.28, 0.63)), 0.09, 0.045)], n=10, dome=0.4)
    # (retours 2 : plus de taches blanches sur les flancs, qui faisaient « vache » ; ventre, croupe et museau clairs suffisent)
    ell("Croupe", Cr, (0, 0.4, 0.77), (0.12, 0.05, 0.12), seg=10, rings=5)
    neck(C, [(0, -0.32, 0.88), (0, -0.46, 1.0), (0, -0.54, 1.07)], [0.14, 0.12, 0.11])
    hc = V((0, -0.6, 1.12))
    ungulate_head(C, hc, 0.095, 0.1, 0.13, 0.5, 0.07, 0.13, 0.058, 0.06, 0.035, D, sncol=Cr, eyer=0.036, ear_len=0.09, ear_dir=(1, 0.3, 0.0))
    for k in (1, -1):
        spiral_horn("Corne_" + G(k), Hn, k, (k * 0.06, hc.y + 0.1, hc.z - 0.02), R0=0.15, shrink=0.35, w0=0.05, w1=0.22, a0=95, a1=430, r0=0.075, r1=0.02, steps=14)
    hooved(C, Hf, -0.28, 0.28, 0.11, 0.72, 0.075, 0.042, 0.036, colf=C)
    loft("Queue", D, [(V((0, 0.44, 0.88)), 0.04, 0.035), (V((0, 0.49, 0.84)), 0.025, 0.025)], n=7, dome=0.6)
    variants("animal_mouflon", {"main": [C], "dark": [D], "light": [Cr]}, [
        ("Base", "Mouflon", "A0603A", "3E2A1E", "F2E8D8"),
        ("Corse", "Mouflon de Corse", "7E4A2E", "2E1E14", "E6D8C2"),
        ("Argali", "Argali", "B8A080", "5E4C3A", "F4ECE0"),
        ("Rubis", "Mouflon Rubis", "A0303E", "4A141C", "F4D8DC"),
    ])


# ================================================================ CERVIDES : renne (Polar), cerf (Olympus), elan (Glacier)
def cervid(C, Cr, D, Hf, Ant, L=1.0, z=0.95, legs_col=None, beam=None, tines=None, ar0=0.035, ar1=0.016, mane=None, sncol=None,
           head_w=0.12, tail_col=None, legr=1.0, neck_len=1.0):
    body(C, -0.5 * L, 0.5 * L, z, 0.25, 0.27, hump=0.05, chest=1.05, rump=0.95)
    nz = z + 0.33 * neck_len
    neck(C, [(0, -0.38 * L, z + 0.1), (0, -0.55 * L, nz - 0.06), (0, -0.64 * L, nz + 0.04)], [0.17, 0.13, 0.12])
    if mane:
        loft("Cou_Fourrure", mane, [(V((0, -0.46 * L, z + 0.06)), 0.14, 0.12), (V((0, -0.58 * L, nz - 0.12)), 0.15, 0.14), (V((0, -0.64 * L, nz - 0.04)), 0.1, 0.08)], n=10, dome=0.5)
    hc = V((0, -0.71 * L, nz + 0.1))
    ungulate_head(C, hc, head_w, 0.12, 0.14, 0.42, 0.08, 0.14, 0.08, 0.075, 0.03, D, sncol=sncol, eyer=0.034, ear_len=0.13, ear_w=0.08, ear_dir=(1, 0.3, 0.35))
    beam = beam or [(0, 0, 0), (0.1, 0.06, 0.16), (0.18, 0.06, 0.36), (0.2, -0.02, 0.54), (0.16, -0.1, 0.66)]
    tines = tines or [(1, (0.1, -1, 0.5), 0.15), (2, (0.2, -1, 0.5), 0.14), (3, (0.3, -0.6, 0.7), 0.12)]
    for k in (1, -1):
        make("Corne_Bois_" + G(k), Ant, lambda bm, k=k: antler_bm(bm, k, (k * 0.06, hc.y + 0.06, hc.z + 0.1), beam, tines, ar0, ar1), pivot=(k * 0.06, hc.y + 0.06, hc.z + 0.1))
    hooved(legs_col or C, Hf, -0.34 * L, 0.34 * L, 0.14, z - 0.05, 0.095 * legr, 0.056 * legr, 0.048 * legr)
    ell("Croupe", Cr, (0, 0.47 * L, z + 0.04), (0.13, 0.05, 0.14), seg=10, rings=5)
    loft("Queue", tail_col or Cr, [(V((0, 0.5 * L, z + 0.12)), 0.05, 0.04), (V((0, 0.56 * L, z + 0.06)), 0.04, 0.03)], n=7, dome=0.6)
    return hc


@animal
def animal_reindeer():
    C, Cr, D, Hf, Ant = "8C705A", "F0EAE0", "463830", "2E2620", "D0BC94"
    hc = cervid(C, Cr, D, Hf, Ant, mane=Cr, sncol="B8A08A",
                beam=[(0, 0, 0), (0.12, 0.08, 0.16), (0.22, 0.08, 0.38), (0.26, -0.02, 0.6), (0.22, -0.14, 0.74)],
                tines=[(0, (0.05, -1, 0.2), 0.16), (2, (0.2, -1, 0.4), 0.17), (3, (0.4, -0.6, 0.6), 0.15), (4, (0.3, -0.6, 0.8), 0.12), (4, (0.6, 0.2, 0.6), 0.1)])
    variants("animal_reindeer", {"main": [C], "dark": [D], "light": [Cr]}, [
        ("Base", "Renne", "8C705A", "463830", "F0EAE0"),
        ("Blanc", "Renne blanc", "EEEAE2", "A8A090", "FFFFFF"),
        ("Fauve", "Renne fauve", "B08458", "5A3E26", "F6E6CC"),
        ("Etoile", "Renne Étoilé", "3A4060", "1E2236", "F2E08A"),
    ])


@animal
def animal_deer():
    C, Cr, D, Hf, Ant = "B8723E", "F4E6CE", "3E2A1E", "2A2018", "DCC79E"
    hc = cervid(C, Cr, D, Hf, Ant, L=0.95, z=0.92, sncol=C, head_w=0.115, tail_col=C, legr=0.92,
                beam=[(0, 0, 0), (0.08, 0.06, 0.18), (0.14, 0.08, 0.38), (0.15, 0.04, 0.58), (0.12, -0.02, 0.7)],
                tines=[(0, (0.1, -1, 0.3), 0.15), (1, (0.15, -1, 0.35), 0.13), (3, (0.3, -0.8, 0.6), 0.12), (4, (-0.4, -0.3, 0.8), 0.09)], ar0=0.03, ar1=0.014)
    variants("animal_deer", {"main": [C], "dark": [D], "light": [Cr]}, [
        ("Base", "Cerf élaphe", "B8723E", "3E2A1E", "F4E6CE"),
        ("Daim", "Daim", "C99A5E", "6A4A2A", "FAF0DC"),
        ("Blanc", "Cerf blanc", "F2EEE6", "B0A898", "FFFFFF"),
        ("Sacre", "Cerf Sacré (Olympe)", "E8C66A", "8A6420", "FFF4D0"),
    ])


@animal
def animal_moose():
    C, Lg, D, Hf, Ant = "5A3E2A", "B49C80", "2E2018", "2A2018", "D8C49C"
    body(C, -0.52, 0.5, 1.12, 0.27, 0.3, hump=0.12, chest=1.1, rump=0.9, humpy=0.12)
    neck(C, [(0, -0.4, 1.2), (0, -0.56, 1.26), (0, -0.66, 1.3)], [0.2, 0.17, 0.15])
    hc = V((0, -0.74, 1.3))
    d = head(C, hc, 0.13, 0.13, 0.15, pitch=0.6, n=12)
    tip = snout(C, hc, d, 0.08, 0.2, 0.11, 0.1, drop=0.02, taper=1.05)
    nose("3A2A20", tip + V((0, -0.015, 0.0)), (0.09, 0.05, 0.06))
    loft("Barbe_Fanon", D, [(V((0, -0.8, 1.13)), 0.035, 0.04), (V((0, -0.8, 1.0)), 0.03, 0.035), (V((0, -0.78, 0.92)), 0.015, 0.015)], n=7)
    for k in (1, -1):
        eye(k, (k * 0.115, hc.y - 0.03, hc.z + 0.04), (0.03, 0.025, 0.034), col="1E1612", look=(k * 0.6, -1, 0.1))
        ear(k, (k * 0.1, hc.y + 0.08, hc.z + 0.09), (k * 1, 0.3, 0.4), 0.13, 0.08, 0.025, C, inner=D)

        def palm(bm, k=k):
            # retours 2 : vrai bois PALME (large plaque en cuillere) avec une rangee d'andouillers sur le bord
            b = V((k * 0.08, hc.y + 0.08, hc.z + 0.1))
            loft_bm(bm, [(b, 0.04, 0.04), (b + V((k * 0.13, 0.0, 0.04)), 0.035, 0.05), (b + V((k * 0.26, 0.02, 0.1)), 0.03, 0.17),
                         (b + V((k * 0.4, 0.03, 0.17)), 0.026, 0.22), (b + V((k * 0.52, 0.04, 0.22)), 0.02, 0.17), (b + V((k * 0.58, 0.05, 0.25)), 0.01, 0.07)],
                    n=8, dome=0.4, upref=(0, -1, 0))
            for j in range(6):
                r = b + V((k * (0.26 + j * 0.06), -0.14 + j * 0.035 + (0.03 if j > 3 else 0), 0.17 + j * 0.03 - (0.04 if j > 3 else 0)))
                dd = V((k * (0.15 + 0.12 * j), -0.5 + 0.2 * j, 0.9)).normalized()
                loft_bm(bm, [(r, 0.024, 0.024), (r + dd * 0.07, 0.016, 0.016), (r + dd * 0.12, 0.006, 0.006)], n=6, dome=0.6)
            # brin d'oeil vers l'avant
            loft_bm(bm, [(b + V((k * 0.12, 0.0, 0.05)), 0.022, 0.022), (b + V((k * 0.16, -0.12, 0.08)), 0.014, 0.014), (b + V((k * 0.17, -0.18, 0.14)), 0.006, 0.006)], n=6, dome=0.6)
        make("Corne_Bois_" + G(k), Ant, palm, pivot=(k * 0.08, hc.y + 0.08, hc.z + 0.1))
    legs4((Lg, Lg), -0.34, 0.34, 0.15, 1.05, 0.1, 0.058, 0.05, 0.065, hoof=(Hf, 0.065))
    loft("Queue", C, [(V((0, 0.5, 1.2)), 0.05, 0.04), (V((0, 0.55, 1.13)), 0.035, 0.03)], n=7, dome=0.6)
    variants("animal_moose", {"main": [C], "dark": [D], "light": [Lg]}, [
        ("Base", "Élan", "5A3E2A", "2E2018", "B49C80"),
        ("Nordique", "Élan nordique", "6E5A4A", "3A2E26", "D0C2B0"),
        ("Blanc", "Élan blanc", "EAE4DA", "A89E90", "FFFFFF"),
        ("Mousse", "Élan des Mousses", "4A5A38", "26301C", "B8C49C"),
    ])


# ================================================================ YAK (Montagnes glacees)
@animal
def animal_yak():
    C, Fr, Mz, Hf, Hn = "4A3628", "3A2A20", "2A1E18", "1E1814", "EEE6D2"
    body(C, -0.55, 0.55, 0.82, 0.33, 0.33, hump=0.16, chest=1.05, rump=0.9, humpy=0.15)
    loft("Frange", Fr, [(V((0, -0.62, 0.62)), 0.3, 0.2), (V((0, -0.45, 0.58)), 0.42, 0.3), (V((0, -0.1, 0.56)), 0.44, 0.31),
                        (V((0, 0.3, 0.58)), 0.41, 0.29), (V((0, 0.58, 0.64)), 0.3, 0.2)], n=12, p=3.2, dome=0.4)
    hc = V((0, -0.82, 0.74))
    d = head(C, hc, 0.21, 0.2, 0.17, pitch=0.75, n=12)
    tip = snout(Mz, hc, d, 0.09, 0.12, 0.13, 0.11, drop=0.0, taper=0.92)
    nose("CFC0A8", tip + V((0, -0.025, 0.0)), (0.1, 0.04, 0.05))
    loft("Toupet", Fr, [(V((0, -0.86, 0.88)), 0.17, 0.08), (V((0, -0.95, 0.9)), 0.15, 0.08), (V((0, -1.0, 0.83)), 0.08, 0.05)], n=8)
    for k in (1, -1):
        eye(k, (k * 0.155, -0.95, 0.8), (0.032, 0.028, 0.034), col="18120E", look=(k * 0.5, -1, 0))
        horn("Corne_" + G(k), Hn, [(k * 0.16, -0.84, 0.88), (k * 0.32, -0.84, 0.9), (k * 0.44, -0.86, 1.0), (k * 0.46, -0.84, 1.14)], 0.055, 0.014)
        ell("Oreille_" + G(k), C, (k * 0.24, -0.78, 0.82), (0.065, 0.03, 0.04), pivot=(k * 0.2, -0.78, 0.82), seg=8, rings=5)
    legs4((C, C), -0.36, 0.38, 0.2, 0.7, 0.13, 0.09, 0.08, 0.07, hoof=(Hf, 0.07))
    tail(Fr, [(0, 0.56, 0.98), (0, 0.66, 0.86), (0, 0.7, 0.66), (0, 0.7, 0.52)], [0.06, 0.1, 0.11, 0.05])
    variants("animal_yak", {"main": [C], "dark": [Fr, Mz], "light": [Hn]}, [
        ("Base", "Yak", "4A3628", "3A2A20", "EEE6D2"),
        ("Blanc", "Yak blanc", "ECE6DA", "CFC4B2", "F8F2E4"),
        ("Pie", "Yak pie", "3A3434", "F0ECE4", "E8E0D0"),
        ("Roux", "Yak roux", "8A4E2E", "5E3420", "F2E2C8"),
    ])


# ================================================================ SINGE DORE (Grande Muraille) : bipede, bras, longue queue
@animal
def animal_monkey():
    Gd, Gk, Fc, Cr, Dk = "E9A640", "B9772A", "8CC8EC", "F7E2B4", "2A2420"
    loft("Corps", Gd, [(V((0, 0.02, 0.44)), 0.15, 0.13), (V((0, 0.0, 0.56)), 0.21, 0.17), (V((0, -0.02, 0.74)), 0.22, 0.17),
                       (V((0, -0.04, 0.88)), 0.17, 0.14)], pivot=(0, 0, 0.6), n=12, dome=0.5)
    ell("Ventre", Cr, (0, -0.12, 0.64), (0.14, 0.07, 0.16), seg=10, rings=6)
    hc = V((0, -0.06, 1.08))
    ell("Tete", Gd, hc, (0.19, 0.17, 0.17), pivot=(0, -0.02, 0.92), seg=12, rings=8)
    ell("Visage", Fc, (0, -0.19, 1.06), (0.13, 0.05, 0.12), seg=12, rings=7)
    ell("Museau", Cr, (0, -0.235, 1.0), (0.07, 0.035, 0.04), seg=8, rings=5)
    ell("Nez", "6A8AA8", (0, -0.255, 1.035), (0.025, 0.012, 0.015), seg=8, rings=4)
    ell("Toupet", Gk, (0, -0.04, 1.24), (0.1, 0.09, 0.04), seg=10, rings=5)
    for k in (1, -1):
        eye(k, (k * 0.065, -0.22, 1.1), (0.032, 0.022, 0.035), col="1A1410")
        ell("Oreille_" + G(k), Fc, (k * 0.19, -0.04, 1.1), (0.035, 0.05, 0.06), pivot=(k * 0.17, -0.04, 1.1), seg=8, rings=5)
        loft("Joue_" + G(k), Gd, [(V((k * 0.14, -0.1, 1.02)), 0.06, 0.06), (V((k * 0.21, -0.06, 0.98)), 0.06, 0.06), (V((k * 0.26, -0.02, 0.94)), 0.02, 0.02)], n=8)
        sh = V((k * 0.18, -0.03, 0.85))
        loft("Bras_" + G(k), Gd, [(sh, 0.07, 0.07), (sh + V((k * 0.06, -0.06, -0.2)), 0.055, 0.055), (sh + V((k * 0.07, -0.1, -0.42)), 0.045, 0.045)], pivot=sh, n=8, dome=0.4)
        ell("Bras_Main_" + G(k), Dk, sh + V((k * 0.07, -0.11, -0.47)), (0.045, 0.05, 0.06), pivot=sh, seg=8, rings=5)
        hip = V((k * 0.1, 0.02, 0.5))
        loft("Jambe_" + G(k), Gd, [(hip, 0.085, 0.085), (hip + V((k * 0.03, -0.08, -0.22)), 0.065, 0.065), (hip + V((k * 0.03, 0.0, -0.42)), 0.05, 0.05)], pivot=hip, n=8, dome=0.4)
        ell("Jambe_Pied_" + G(k), Dk, hip + V((k * 0.03, -0.06, -0.46)), (0.05, 0.09, 0.035), pivot=hip, seg=8, rings=5)
    tail(Gd, [(0, 0.12, 0.48), (0, 0.32, 0.4), (0, 0.48, 0.5), (0, 0.52, 0.72), (0, 0.44, 0.86), (0, 0.36, 0.82)], [0.05, 0.05, 0.045, 0.04, 0.035, 0.03])
    variants("animal_monkey", {"main": [Gd], "dark": [Gk], "light": [Cr]}, [
        ("Base", "Singe doré", "E9A640", "B9772A", "F7E2B4"),
        ("Gris", "Singe gris", "9A9AA4", "5E5E6A", "E2E2E8"),
        ("Neige", "Macaque des neiges", "E2D8CC", "A8988A", "F6F0E8"),
        ("Sacre", "Singe Sacré", "E25A3A", "A02A1A", "F8E0B0"),
    ])


# ================================================================ AIGLE ROYAL (Montagnes glacees) : perche, ailes repliees
@animal
def animal_eagle():
    Br, Bd, Gn, Bk, Yl, Ft = "6E4A2C", "4A3020", "D8A250", "2A2420", "F2C43A", "F2C43A"
    loft("Corps", Br, [(V((0, 0.16, 0.3)), 0.12, 0.1), (V((0, 0.08, 0.44)), 0.24, 0.2), (V((0, -0.02, 0.62)), 0.25, 0.21),
                       (V((0, -0.08, 0.8)), 0.2, 0.17), (V((0, -0.1, 0.9)), 0.13, 0.11)], pivot=(0, 0, 0.55), n=12, dome=0.5)
    hc = V((0, -0.13, 1.02))
    ell("Tete", Gn, hc, (0.15, 0.17, 0.15), pivot=(0, -0.08, 0.9), seg=12, rings=8)
    loft("Bec", Yl, [(V((0, -0.26, 1.02)), 0.06, 0.06), (V((0, -0.34, 1.0)), 0.04, 0.045)], n=8, dome=0.1)
    loft("BecPointe", Bk, [(V((0, -0.34, 1.0)), 0.04, 0.045), (V((0, -0.39, 0.97)), 0.026, 0.03), (V((0, -0.39, 0.92)), 0.01, 0.012)], pivot=(0, -0.34, 1.0), n=8, dome=0.3)
    for k in (1, -1):
        eye(k, (k * 0.085, -0.24, 1.06), (0.03, 0.025, 0.032), col="20160E", look=(k * 0.4, -1, 0))
        ell("Sourcil_" + G(k), Bd, (k * 0.085, -0.25, 1.1), (0.05, 0.04, 0.018), seg=8, rings=4, rot=(0, k * 0.45, 0))
        wing_folded(k, Br, (k * 0.2, -0.06, 0.8), (k * 0.14, 0.36, 0.26), 0.25, 0.07, tipcol=Bd, droop=0.02)
        hip = V((k * 0.1, 0.0, 0.34))
        loft("Jambe_" + G(k), Bd, [(hip, 0.08, 0.08), (hip + V((k * 0.01, -0.02, -0.16)), 0.07, 0.07), (hip + V((k * 0.01, -0.03, -0.24)), 0.04, 0.04)], pivot=hip, n=8, dome=0.3)
        bird_leg(k, Ft, hip + V((k * 0.01, -0.03, -0.22)), (k * 0.11, -0.06, 0.0), 0.026, toes=3, toe_len=0.1, name="Jambe_Bas")
    loft("Poitrail", Bd, [(V((0, -0.14, 0.5)), 0.14, 0.05), (V((0, -0.17, 0.66)), 0.15, 0.05), (V((0, -0.16, 0.8)), 0.1, 0.04)], n=8, dome=0.4)

    def queue(bm):
        for j in range(5):
            a = (j - 2) * 0.18
            r0 = V((0, 0.16, 0.3))
            d = V((math.sin(a) * 0.5, 0.45, -0.35)).normalized()
            loft_bm(bm, [(r0, 0.05, 0.02), (r0 + d * 0.2, 0.06, 0.02), (r0 + d * 0.3, 0.035, 0.012)], n=6, p=2.0, dome=0.3, upref=(0, 0.6, 0.8))
    make("Queue", Bd, queue, pivot=(0, 0.16, 0.3))
    variants("animal_eagle", {"main": [Br], "dark": [Bd], "light": [Gn]}, [
        ("Base", "Aigle royal", "6E4A2C", "4A3020", "D8A250"),
        ("Pygargue", "Pygargue", "4A3A30", "2A201A", "F6F4EE"),
        ("Ciel", "Aigle Céleste", "4A6EA8", "26406A", "E8EEF8"),
        ("Soleil", "Aigle Solaire", "D88A2A", "9A4A16", "FFE27A"),
    ])


# ================================================================ OISEAU D'AMBIANCE (decor : <= 8 pieces, pose perchee)
@animal
def ambient_bird():
    Tq, Yl, Rd, Bk, Gr = "2FA8B8", "F6C944", "D8603A", "1E1E24", "3CA86A"

    def corps(bm):
        loft_bm(bm, [(V((0, 0.12, 0.12)), 0.05, 0.04), (V((0, 0.04, 0.2)), 0.12, 0.11), (V((0, -0.04, 0.32)), 0.12, 0.11), (V((0, -0.06, 0.4)), 0.08, 0.07)], n=10, dome=0.5)
        loft_bm(bm, [(V((0, 0.1, 0.16)), 0.035, 0.012), (V((0, 0.3, 0.06)), 0.045, 0.01), (V((0, 0.36, 0.03)), 0.02, 0.008)], n=6, dome=0.3, upref=(0, 0.4, 1))
    make("Corps", Tq, corps, pivot=(0, 0, 0.25))
    ell("Ventre", Yl, (0, -0.07, 0.27), (0.09, 0.07, 0.11), seg=10, rings=6)
    ell("Tete", Rd, (0, -0.07, 0.48), (0.1, 0.1, 0.095), pivot=(0, -0.05, 0.4), seg=10, rings=7)

    def becpattes(bm):
        loft_bm(bm, [(V((0, -0.16, 0.48)), 0.022, 0.022), (V((0, -0.26, 0.46)), 0.01, 0.01), (V((0, -0.29, 0.44)), 0.003, 0.003)], n=6, dome=0.3)
        for k in (1, -1):
            loft_bm(bm, [(V((k * 0.04, 0.0, 0.14)), 0.012, 0.012), (V((k * 0.04, -0.02, 0.0)), 0.01, 0.01)], n=5, dome=0.3)
            loft_bm(bm, [(V((k * 0.04, 0.0, 0.006)), 0.01, 0.008), (V((k * 0.04, -0.06, 0.006)), 0.008, 0.006)], n=5, dome=0.3)
    make("BecPattes", Bk, becpattes, pivot=(0, -0.16, 0.48))

    def yeux(bm):
        for k in (1, -1):
            ell_bm(bm, (k * 0.06, -0.12, 0.51), (0.022, 0.018, 0.024), seg=8, rings=5)
    make("Yeux", Bk, yeux, pivot=(0, -0.12, 0.51))
    for k in (1, -1):
        wing_folded(k, Gr, (k * 0.1, -0.04, 0.36), (k * 0.07, 0.22, 0.14), 0.1, 0.03)
    variants("ambient_bird", {"main": [Tq], "dark": [Gr], "light": [Yl]}, [
        ("Base", "Guêpier", "2FA8B8", "3CA86A", "F6C944"),
        ("Rouge", "Cardinal", "D83A3A", "9A2020", "F2A070"),
        ("Bleu", "Martin-pêcheur", "2A6ED8", "1A4A9A", "F29A4A"),
    ])


# ================================================================ FELINS : jaguar (Jungle), lynx (Glacier)
def feline(C, Cr, D, N, L=1.0, legr=1.0, z=0.7, earsz=1.0, tail_pts=None, tail_r=None, tail_tip=None, ruff=None, tufts=None,
           spot_col=None, nspots=0, spot_sz=1.0, eyecol="2A2016", rosette=None):
    body(C, -0.55 * L, 0.5 * L, z, 0.27, 0.28, hump=0.03, chest=1.05, rump=0.97, sag=0.04)
    loft("Ventre", Cr, [(V((0, -0.36 * L, z - 0.2)), 0.16, 0.08), (V((0, 0.0, z - 0.23)), 0.2, 0.08), (V((0, 0.3 * L, z - 0.2)), 0.16, 0.07)], n=10, dome=0.4)
    neck(C, [(0, -0.4 * L, z + 0.1), (0, -0.58 * L, z + 0.22), (0, -0.68 * L, z + 0.28)], [0.22, 0.2, 0.18])
    hc = V((0, -0.76 * L, z + 0.33))
    d = head(C, hc, 0.23, 0.2, 0.17, pitch=0.05, n=12, back=0.6, front=0.72)
    tip = snout(Cr, hc, d, 0.1, 0.09, 0.12, 0.075, drop=0.04, taper=0.85)
    nose("D27A7A", tip + d * 0.03 + V((0, 0, 0.035)), (0.04, 0.022, 0.026))
    for k in (1, -1):
        eye(k, (k * 0.105, hc.y - 0.17, hc.z + 0.05), (0.045, 0.026, 0.047), col=eyecol, look=(k * 0.25, -1, 0.1))
        ear(k, (k * 0.15, hc.y + 0.04, hc.z + 0.15), (k * 0.45, 0.12, 1), 0.13 * earsz, 0.15 * earsz, 0.035, C, inner=Cr, curl=-0.02)
        if tufts:
            tip = V((k * 0.15, hc.y + 0.04, hc.z + 0.15)) + V((k * 0.45, 0.12, 1)).normalized() * 0.13 * earsz
            loft("Oreille_Pinceau_" + G(k), tufts, [(tip, 0.012, 0.012), (tip + V((0, 0.0, 0.09)), 0.004, 0.004)], pivot=tip, n=5)
        if ruff:
            # retours 2 : favoris du lynx = collerette fournie qui descend en deux pointes sous la machoire
            def favoris(bm, k=k):
                loft_bm(bm, [(V((k * 0.12, hc.y - 0.06, hc.z - 0.06)), 0.07, 0.07), (V((k * 0.22, hc.y - 0.0, hc.z - 0.12)), 0.08, 0.09),
                             (V((k * 0.3, hc.y + 0.05, hc.z - 0.2)), 0.04, 0.05), (V((k * 0.33, hc.y + 0.07, hc.z - 0.27)), 0.01, 0.012)], n=8, dome=0.4)
                loft_bm(bm, [(V((k * 0.16, hc.y - 0.04, hc.z - 0.16)), 0.05, 0.05), (V((k * 0.2, hc.y + 0.0, hc.z - 0.25)), 0.03, 0.03),
                             (V((k * 0.21, hc.y + 0.02, hc.z - 0.31)), 0.008, 0.008)], n=7, dome=0.4)
            make("Joue_" + G(k), ruff, favoris, pivot=(k * 0.12, hc.y - 0.06, hc.z - 0.06))
    legs4(C, -0.36 * L, 0.34 * L, 0.15, z, 0.11 * legr, 0.08 * legr, 0.075 * legr, 0.0, paw=(Cr, 0.14 * legr), kb=0.02)
    tp = tail_pts or [(0, 0.5 * L, z + 0.12), (0, 0.72 * L, z + 0.02), (0, 0.9 * L, z - 0.14), (0, 1.0 * L, z - 0.2)]
    tail(C, tp, tail_r or [0.06, 0.055, 0.05, 0.04], tip=tail_tip)
    if nspots:
        pts = []
        import random
        rnd = random.Random(7)
        for i in range(nspots):
            y = lerp(-0.42 * L, 0.42 * L, (i + 0.5) / nspots) + rnd.uniform(-0.03, 0.03)
            th = rnd.choice([0.35, 0.95, 1.57, 2.2, 2.8, -0.1, 3.24]) + rnd.uniform(-0.15, 0.15)
            q, nrm = surf(y, th, 0.27 * 0.98, 0.28 * 0.98, z, out=1.0)
            pts.append((q, nrm, spot_sz * rnd.uniform(0.75, 1.15)))
        spots("Taches", spot_col, pts, **({"seg": 7, "rings": 3} if rosette else {}))
        if rosette:
            # retours 2 : ROSETTES (anneau sombre a centre fauve + point) au lieu de taches pleines
            spots("TachesCentre", rosette, [(q + n_ * 0.012, n_, sc_ * 0.55) for (q, n_, sc_) in pts], rr=(0.05, 0.045, 0.014), seg=6, rings=3)
            spots("TachesPoint", spot_col, [(q + n_ * 0.02, n_, sc_ * 0.2) for (q, n_, sc_) in pts[::2]], rr=(0.05, 0.045, 0.012), seg=4, rings=2)
    return hc


@animal
def animal_jaguar():
    C, Cr, D = "E0A848", "FBF0D8", "2E2620"
    feline(C, Cr, D, "2A1E1A", L=1.0, spot_col=D, nspots=22, spot_sz=1.3, tail_tip=D, rosette="C98A34")
    variants("animal_jaguar", {"main": [C, "C98A34"], "dark": [D], "light": [Cr]}, [
        ("Base", "Jaguar", "E0A848", "2E2620", "FBF0D8"),
        ("Noir", "Jaguar noir", "34302E", "1A1816", "6A6460"),
        ("Ocre", "Jaguar ocre", "C9803A", "4A2A1A", "F4DEC0"),
        ("Jade", "Jaguar de Jade", "58B888", "1E4A36", "E0F6EA"),
    ])


@animal
def animal_lynx():
    C, Cr, D = "C9AE88", "F4ECDE", "2E2620"
    feline(C, Cr, D, "2A1E1A", L=0.9, legr=1.15, z=0.76, earsz=1.15, tufts=D, ruff=Cr, spot_col="9A7A58", nspots=18, spot_sz=0.6,
           tail_pts=[(0, 0.44, 0.9), (0, 0.52, 0.84), (0, 0.56, 0.76)], tail_r=[0.06, 0.06, 0.05], tail_tip=D)
    variants("animal_lynx", {"main": [C], "dark": [D, "9A7A58"], "light": [Cr]}, [
        ("Base", "Lynx boréal", "C9AE88", "2E2620", "F4ECDE"),
        ("Gris", "Lynx gris", "A8A8AE", "3A3A40", "F0F0F2"),
        ("Roux", "Lynx roux", "C8804A", "4A2A1A", "F6E4CC"),
        ("Givre", "Lynx Givré", "DCE8F2", "6A8AA8", "FFFFFF"),
    ])


# ================================================================ LAMA (Montagnes glacees)
@animal
def animal_llama():
    W, Wl, D, Hf, Fc, Pm = "EFE2C8", "F8F1E2", "6A5240", "4A3A2E", "E6D6BA", "E0485A"
    body(W, -0.46, 0.46, 0.98, 0.26, 0.28, hump=0.0, chest=1.0, rump=1.0, p=2.0, n=12)
    loft("Laine", Wl, [(V((0, -0.4, 1.02)), 0.24, 0.24), (V((0, -0.25, 1.04)), 0.3, 0.32), (V((0, 0.1, 1.03)), 0.31, 0.32), (V((0, 0.38, 1.04)), 0.25, 0.26)], n=12, p=1.9, dome=0.5)
    neck(W, [(0, -0.36, 1.12), (0, -0.48, 1.3), (0, -0.52, 1.55), (0, -0.53, 1.68)], [0.15, 0.12, 0.11, 0.105])
    hc = V((0, -0.58, 1.76))
    ungulate_head(W, hc, 0.11, 0.11, 0.12, 0.2, 0.08, 0.12, 0.08, 0.075, 0.03, D, sncol=Fc, eyer=0.036, ear_len=0.001, eyez=0.035)
    for k in (1, -1):
        b = V((k * 0.07, hc.y + 0.05, hc.z + 0.09))
        loft("Oreille_Banane_" + G(k), W, [(b, 0.03, 0.022), (b + V((k * 0.06, 0.0, 0.12)), 0.035, 0.02), (b + V((k * 0.02, -0.02, 0.22)), 0.015, 0.012)], pivot=b, n=8, upref=(0, -1, 0))
        ell("Oreille_Pompon_" + G(k), Pm, b + V((k * 0.07, 0.0, 0.08)), (0.03, 0.03, 0.03), pivot=b, seg=8, rings=5)
    loft("Toupet", Wl, [(V((0, -0.56, 1.86)), 0.08, 0.05), (V((0, -0.62, 1.9)), 0.07, 0.05), (V((0, -0.66, 1.86)), 0.03, 0.02)], n=8)
    hooved(W, Hf, -0.28, 0.28, 0.13, 0.9, 0.08, 0.052, 0.046, fh=0.05)
    ell("Queue", Wl, (0, 0.5, 1.12), (0.06, 0.06, 0.07), pivot=(0, 0.45, 1.12), seg=8, rings=5)
    variants("animal_llama", {"main": [W], "dark": [D], "light": [Wl]}, [
        ("Base", "Lama", "EFE2C8", "6A5240", "F8F1E2"),
        ("Brun", "Lama brun", "A0724A", "4A3020", "C8A07A"),
        ("Noir", "Lama noir", "3E3A3A", "1E1C1C", "6A6666"),
        ("Pastel", "Lama Pastel", "F2D2E2", "A86A8A", "FFF2F8"),
    ])


# ================================================================ SANGLIER (Jungle)
@animal
def animal_boar():
    C, Cr, D, Gr, Tk, Hf = "6A5040", "8A6E58", "3A2C22", "D9A898", "F4EEDC", "2A2018"
    body(C, -0.5, 0.48, 0.62, 0.27, 0.3, hump=0.1, chest=1.12, rump=0.88, humpy=0.12)
    loft("Crin", D, [(V((0, -0.52, 0.92)), 0.04, 0.03), (V((0, -0.36, 0.98)), 0.06, 0.07), (V((0, -0.1, 0.96)), 0.05, 0.06), (V((0, 0.2, 0.9)), 0.035, 0.035)], n=7, p=1.6, dome=0.5)
    hc = V((0, -0.64, 0.6))
    d = head(C, hc, 0.21, 0.2, 0.2, pitch=0.35, n=12)
    tip = snout(C, hc, d, 0.12, 0.17, 0.11, 0.1, drop=0.0, taper=0.85)
    loft("Groin", Gr, [(tip - d * 0.01, 0.085, 0.075), (tip + d * 0.035, 0.09, 0.08)], pivot=tip, n=10, dome=0.1)
    for k in (1, -1):
        ell("Narine_" + G(k), "5A3A32", tip + d * 0.04 + V((k * 0.03, 0, 0)), (0.016, 0.01, 0.022), seg=6, rings=4)
        eye(k, (k * 0.13, hc.y - 0.15, hc.z + 0.07), (0.032, 0.022, 0.034), col="1A1210")
        ear(k, (k * 0.12, hc.y + 0.06, hc.z + 0.16), (k * 0.6, 0.3, 1), 0.12, 0.1, 0.03, D, inner="9A6E5A", curl=0.05)
        horn("Defense_" + G(k), Tk, [tip - d * 0.06 + V((k * 0.07, 0, -0.05)), tip - d * 0.02 + V((k * 0.11, 0, 0.0)), tip - d * 0.03 + V((k * 0.12, 0.02, 0.06))], 0.022, 0.008)
    legs4(C, -0.3, 0.3, 0.15, 0.56, 0.1, 0.06, 0.05, 0.05, hoof=(Hf, 0.05))
    tuft_tail(C, D, (0, 0.48, 0.74), [(0, 0.54, 0.66), (0, 0.56, 0.56)], 0.018)
    variants("animal_boar", {"main": [C], "dark": [D], "light": [Cr, Gr]}, [
        ("Base", "Sanglier", "6A5040", "3A2C22", "D9A898"),
        ("Roux", "Sanglier roux", "9A5A34", "5A2E18", "E2B0A0"),
        ("Rayé", "Marcassin", "B08A60", "6A4A2A", "E8C8B0"),
        ("Charbon", "Sanglier Charbon", "3A3634", "1A1816", "B89088"),
    ])


# ================================================================ OISEAUX DE LA JUNGLE (perches) : perroquet (ara), toucan
def perched(B, Bl, Wg, Wt, hcol, sc=1.0, tail_col=None, tail_len=0.4, tail_tip=None):
    loft("Corps", B, [(V((0, 0.14, 0.28)), 0.1, 0.09), (V((0, 0.06, 0.4)), 0.2, 0.17), (V((0, -0.02, 0.58)), 0.21, 0.18),
                      (V((0, -0.06, 0.74)), 0.16, 0.14), (V((0, -0.07, 0.82)), 0.11, 0.1)], pivot=(0, 0, 0.5), n=12, dome=0.5)
    loft("Ventre", Bl, [(V((0, -0.08, 0.36)), 0.12, 0.05), (V((0, -0.13, 0.52)), 0.15, 0.06), (V((0, -0.13, 0.68)), 0.12, 0.05)], n=10, dome=0.5)
    hc = V((0, -0.1, 0.94))
    ell("Tete", hcol, hc, (0.15, 0.16, 0.15), pivot=(0, -0.06, 0.82), seg=12, rings=8)
    for k in (1, -1):
        wing_folded(k, Wg, (k * 0.18, -0.04, 0.74), (k * 0.12, 0.3, 0.26), 0.2, 0.06, tipcol=Wt, droop=0.02)
        bird_leg(k, "4A4A54", (k * 0.08, 0.0, 0.3), (k * 0.09, -0.04, 0.0), 0.026, toes=2, toe_len=0.08)
    tl = tail_len
    tail(tail_col or B, [(0, 0.12, 0.3), (0, 0.18, 0.18), (0, 0.24, 0.3 - tl * 0.7), (0, 0.27, 0.3 - tl)], [0.06, 0.06, 0.05, 0.02], flat=0.4, tip=tail_tip, n=8)
    return hc


@animal
def animal_parrot():
    R, Y, B, Wf = "E03A30", "F6C83E", "2E6ED8", "F6F4EE"
    hc = perched(R, R, R, B, R, tail_col=R, tail_len=0.5, tail_tip=B)
    for k in (1, -1):
        loft("AileBande_" + G(k), Y, [(V((k * 0.2, -0.02, 0.62)), 0.03, 0.08), (V((k * 0.19, 0.08, 0.5)), 0.03, 0.1), (V((k * 0.17, 0.14, 0.42)), 0.02, 0.06)],
             pivot=(k * 0.18, -0.04, 0.74), n=8, upref=(k, 0, 0))
        ell("Joue_" + G(k), Wf, (k * 0.09, hc.y - 0.11, hc.z - 0.01), (0.05, 0.04, 0.06), seg=8, rings=5)
        eye(k, (k * 0.1, hc.y - 0.11, hc.z + 0.04), (0.026, 0.02, 0.028), col="1A1410", look=(k * 0.5, -1, 0))
    loft("Bec", "EDE4D2", [(V((0, hc.y - 0.12, hc.z + 0.02)), 0.07, 0.07), (V((0, hc.y - 0.2, hc.z - 0.02)), 0.05, 0.06), (V((0, hc.y - 0.23, hc.z - 0.1)), 0.02, 0.02)], n=8, dome=0.3)
    ell("BecBas", "2A2A30", (0, hc.y - 0.15, hc.z - 0.07), (0.05, 0.05, 0.035), seg=8, rings=5)
    variants("animal_parrot", {"main": [R], "dark": [B], "light": [Y]}, [
        ("Base", "Ara rouge", "E03A30", "2E6ED8", "F6C83E"),
        ("Bleu", "Ara bleu", "2E7AD8", "1E3E8A", "F6D03E"),
        ("Vert", "Ara militaire", "4AA84A", "2E5ED0", "E8503A"),
        ("Rose", "Ara Rose", "F07AA8", "8A4AD0", "F6E07A"),
    ])


@animal
def animal_toucan():
    Bk, W, Or, Yl, Bl, Rd = "26262E", "F6F0DA", "F59A2A", "F6D23E", "4AA8E0", "E0403A"
    hc = perched(Bk, W, Bk, "17171C", Bk, tail_col=Bk, tail_len=0.42)
    loft("Gorge", W, [(V((0, hc.y - 0.06, hc.z - 0.1)), 0.1, 0.06), (V((0, hc.y - 0.07, hc.z - 0.2)), 0.12, 0.07)], n=10, dome=0.5)

    def bec(bm):
        b0 = V((0, hc.y - 0.12, hc.z + 0.0))
        loft_bm(bm, [(b0, 0.07, 0.1), (b0 + V((0, -0.14, -0.02)), 0.065, 0.095), (b0 + V((0, -0.3, -0.06)), 0.045, 0.07)], n=10, dome=0.2, upref=(0, 0, 1))
    make("Bec", Or, bec, pivot=(0, hc.y - 0.12, hc.z))
    b1 = V((0, hc.y - 0.42, hc.z - 0.06))
    loft("BecPointe", Bk, [(b1, 0.045, 0.07), (b1 + V((0, -0.08, -0.04)), 0.03, 0.045), (b1 + V((0, -0.11, -0.08)), 0.01, 0.012)], pivot=b1, n=10, dome=0.3, upref=(0, 0, 1))
    loft("BecBande", Yl, [(V((0, hc.y - 0.14, hc.z + 0.09)), 0.05, 0.02), (V((0, hc.y - 0.33, hc.z + 0.03)), 0.04, 0.02)], n=8, dome=0.4, upref=(0, 0, 1))
    for k in (1, -1):
        ell("MasqueOeil_" + G(k), Bl, (k * 0.115, hc.y - 0.06, hc.z + 0.04), (0.03, 0.055, 0.05), seg=8, rings=5)
        eye(k, (k * 0.13, hc.y - 0.07, hc.z + 0.045), (0.022, 0.024, 0.026), col="15151A", look=(1 * k, -0.3, 0))
    ell("Croupe", Rd, (0, 0.13, 0.3), (0.08, 0.05, 0.05), seg=8, rings=5)
    variants("animal_toucan", {"main": [Bk], "dark": ["17171C"], "light": [W, Or]}, [
        ("Base", "Toucan toco", "26262E", "17171C", "F59A2A"),
        ("Vert", "Toucan vert", "3A7A4A", "1E4A2A", "F6D23E"),
        ("Ciel", "Toucan Céleste", "2E4A8A", "1A2A5A", "7AE0F6"),
    ])


# ================================================================ ANACONDA (Jungle) : tete dressee, anneaux au sol
@animal
def animal_anaconda():
    Gn, Sp, Bl = "6A9A3E", "2E3A1E", "E2CF7A"
    path = [V((0.0, -0.5, 0.58)), V((0.0, -0.44, 0.44)), V((0.0, -0.34, 0.26)), V((0.06, -0.22, 0.12)),
            V((0.26, -0.12, 0.1)), V((0.3, 0.12, 0.1)), V((0.12, 0.3, 0.1)), V((-0.16, 0.3, 0.1)), V((-0.32, 0.12, 0.1)),
            V((-0.3, -0.12, 0.09)), V((-0.12, -0.24, 0.08)), V((0.06, -0.3, 0.07)), V((0.24, -0.34, 0.06)), V((0.4, -0.3, 0.05))]
    r = [0.075, 0.085, 0.095, 0.1, 0.105, 0.105, 0.1, 0.1, 0.095, 0.09, 0.08, 0.065, 0.045, 0.02]
    flat = 0.85
    loft("Cou", Gn, [(path[i], r[i], r[i] * flat) for i in range(0, 4)], pivot=path[3], n=10, dome=0.3)
    loft("Corps", Gn, [(path[i], r[i], r[i] * flat) for i in range(3, 11)], pivot=path[6], n=10, dome=0.3)
    loft("Queue", Gn, [(path[i], r[i], r[i] * flat) for i in range(10, 14)], pivot=path[10], n=10, dome=0.6)
    loft("Ventre", Bl, [(path[i] + V((0, -0.035, -0.03)), r[i] * 0.7, r[i] * 0.5) for i in range(1, 4)], n=8, dome=0.3)
    hc = V((0, -0.6, 0.62))
    loft("Tete", Gn, [(V((0, -0.5, 0.6)), 0.085, 0.07), (V((0, -0.6, 0.62)), 0.1, 0.07), (V((0, -0.7, 0.61)), 0.085, 0.055), (V((0, -0.76, 0.6)), 0.05, 0.035)], pivot=(0, -0.5, 0.6), n=10, dome=0.5)
    for k in (1, -1):
        eye(k, (k * 0.07, -0.64, 0.665), (0.03, 0.026, 0.028), col="1E2010", look=(k, -0.6, 0.3))
        ell("Narine_" + G(k), Sp, (k * 0.03, -0.76, 0.625), (0.01, 0.008, 0.008), seg=6, rings=4)
    ell("Langue", "D8404A", (0, -0.82, 0.59), (0.012, 0.04, 0.006), seg=6, rings=4)
    import random
    rnd = random.Random(3)
    pts = []
    for i in range(3, 12):
        for j in range(2):
            t = rnd.uniform(0.15, 0.85)
            c = path[i].lerp(path[i + 1], t)
            tang = (path[i + 1] - path[i]).normalized()
            side = tang.cross(V((0, 0, 1))).normalized() * (1 if j else -1)
            nrm = (side * 0.7 + V((0, 0, 0.75))).normalized()
            rr = lerp(r[i], r[i + 1], t)
            pts.append((c + nrm * rr * 0.92, nrm, rr / 0.1 * 0.9))
    spots("Taches", Sp, pts, rr=(0.04, 0.03, 0.012))
    variants("animal_anaconda", {"main": [Gn], "dark": [Sp], "light": [Bl]}, [
        ("Base", "Anaconda vert", "6A9A3E", "2E3A1E", "E2CF7A"),
        ("Jaune", "Anaconda jaune", "D8B84A", "4A3A1E", "F2E6A8"),
        ("Emeraude", "Anaconda Émeraude", "2E9A6A", "0E3A28", "A8F0C8"),
        ("Corail", "Serpent Corail", "E0503A", "26222A", "F6D24A"),
    ])


if __name__ == "__main__":
    finish("manifest_animaux_autres")
