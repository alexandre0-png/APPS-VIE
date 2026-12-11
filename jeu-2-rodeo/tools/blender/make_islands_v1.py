# Rodeo modeles Iles 3 a 5 v1 (voxel / low-poly) : 31 especes (Montagnes glacees, Terrains polaires, Antique).
# Meme style et memes conventions que blender/make_*_v1.py (rodeo_kit) : devant = -Y, origine au sol, hauteur normalisee a 1,
# <= 40 pieces, noms Nom__RRGGBB (couleur lue par le chargeur), sans animation. Les noms de pieces suivent AnimGroups
# (Corps, Cou, Tete, Oreille, Queue, PatteAv/PatteAr, Aile, Bras, Corne...) : le futur rig Motor6D les regroupe sans retouche.
# Pieges de nommage (AnimGroups.classify cherche des sous-chaines) : pas de « tache » (Moustache), « aile » (Ecaille), « cou »
# (Couronne) dans un nom qui ne designe pas ce membre.
# Couleurs de base = AnimalConfig.Color de chaque espece.
# Usage : python tools/blender/make_islands_v1.py <dossier_sortie> [--preview <dossier>] [animal_goat ...]   (bpy requis)
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "blender"))
from rodeo_kit import *
import math


def neck(name, c, p0, p1, w):
    """Cou : bloc entre deux points (avant = -Y)."""
    d = Vector(p1) - Vector(p0)
    mid = (Vector(p0) + Vector(p1)) / 2
    blk(name, c, tuple(mid), (w, w * 0.95, d.length), (math.atan2(-d.y, d.z), 0, 0), bevel=0.35)


def ears(kind, c, inner, hx, hy, hz, x=0.62):
    """Oreilles de part et d'autre d'une tete centree en (0, hy, hz) de demi-tailles hx."""
    sz = {"point": (0.1, 0.08, 0.17), "round": (0.14, 0.08, 0.12), "long": (0.1, 0.07, 0.36), "big": (0.15, 0.08, 0.27), "small": (0.08, 0.07, 0.09)}[kind]
    for k in (-1, 1):
        zz = hz[0] + hz[1] + sz[2] / 2 - 0.02
        blk("Oreille" + G(k), c, (k * hx * x, hy, zz), sz, (0, 0.0, k * (0.25 if kind in ("long", "big") else 0.1)), bevel=0.3)
        if inner and kind in ("point", "big", "long"):
            blk("OreilleDedans" + G(k), inner, (k * hx * x, hy - 0.035, zz - 0.01), (sz[0] * 0.55, 0.03, sz[2] * 0.7), (0, 0, k * (0.25 if kind in ("long", "big") else 0.1)), bevel=0.2)


def quad(c, cr, dk, L=1.1, W=0.55, H=0.55, zb=0.6, legtop=0.46, lw=0.16, ld=None, foot=None, fh=0.06,
         head=(0.4, 0.4, 0.36), hdy=0.28, hz=None, nk=None, nw=0.26, muz=(0.22, 0.2, 0.18), muzc=None, nose="2A1E16",
         ear="point", earc=None, earin=None, es=0.09, mood="calm", eyeside=0.62, tail="stub", tc=None, belly=True, y0=0.1,
         eyecol="FFFFFF", pupil="1A1A1A", xs=None, hind=None):
    """Quadrupede generique ; renvoie (centre tete x/y/z, demi-tailles) pour les extras de l'espece."""
    yf, yb = y0 - L / 2, y0 + L / 2
    xs = xs or W * 0.36
    blk("Corps", c, (0, y0, zb), (W, L, H), bevel=0.35)
    if belly:
        blk("Ventre", cr, (0, y0, zb - H / 2 + 0.03), (W * 0.72, L * 0.8, H * 0.28), bevel=0.3)
    hw, hl, hh = head
    hy = yf - hdy
    hzz = hz if hz is not None else zb + H * 0.5 + hh * 0.15
    if nk is not None:
        neck("Cou", c, (0, yf + 0.12, zb + H * 0.25), (0, hy + hl * 0.2, hzz - hh * 0.2), nw)
    blk("Tete", c, (0, hy, hzz), head, bevel=0.35)
    if muz:
        mw, ml, mh = muz
        blk("Museau", muzc or cr, (0, hy - hl / 2 - ml * 0.35, hzz - hh * 0.2), muz, bevel=0.3)
        blk("Nez", nose, (0, hy - hl / 2 - ml * 0.85, hzz - hh * 0.12), (mw * 0.5, 0.05, mh * 0.42), bevel=0.2)
    if ear:
        ears(ear, earc or c, earin, hw / 2, hy + hl * 0.1, (hzz, hh / 2))
    eyes(0, hy, hzz, hw / 2, hl / 2, hh / 2, s=es, mood=mood, side=eyeside, up=0.3, white=eyecol, pupil=pupil)
    quad_legs(c, xs if hind is None else xs, yf + 0.22, yb - 0.2, legtop, lw, ld, foot, fh)
    if tail == "stub":
        blk("Queue", tc or dk, (0, yb + 0.05, zb + H * 0.2), (0.1, 0.14, 0.14), bevel=0.3)
    elif tail == "up":
        blk("Queue", tc or c, (0, yb + 0.04, zb + H * 0.4), (0.1, 0.12, 0.2), (-0.3, 0, 0), bevel=0.3)
    elif tail == "long":
        chain("Queue", c, [(0, yb - 0.02, zb + H * 0.25), (0, yb + 0.25, zb + H * 0.1), (0, yb + 0.5, zb - H * 0.15)], 0.07, 0.05, 6, hexc_tip=tc)
    elif tail == "bush":
        t = tc or c
        sph("Queue", c, (0, yb + 0.3, zb + 0.02), 0.17, (0.9, 1.9, 0.9), seg=8, rings=5)
        sph("QueueBout", t, (0, yb + 0.58, zb - 0.02), 0.13, (0.9, 1.4, 0.9), seg=8, rings=5)
    return (0, hy, hzz), (hw / 2, hl / 2, hh / 2), (yf, yb)


# ================= ILE 3 : MONTAGNES GLACEES =================
@animal
def animal_goat():                  # C8BEAA
    c, cr, dk, hn = "C8BEAA", "F2EDE0", "5A4A3C", "B8A27A"
    (hx, hy, hz), (a, b, d), (yf, yb) = quad(c, cr, dk, L=0.95, W=0.5, H=0.5, zb=0.6, legtop=0.46, lw=0.13, foot=dk, fh=0.07,
                                          head=(0.32, 0.38, 0.32), hdy=0.26, hz=0.98, nk=1, nw=0.24, muz=(0.2, 0.2, 0.18), ear="small", tail="up", mood="sly", es=0.075)
    for k in (-1, 1):
        chain("Corne" + G(k), hn, [(k * 0.1, hy + 0.1, hz + 0.18), (k * 0.14, hy + 0.2, hz + 0.34), (k * 0.14, hy + 0.4, hz + 0.4)], 0.06, 0.03, 6)
    blk("Barbe", dk, (0, hy - b - 0.1, hz - 0.2), (0.09, 0.07, 0.2), (0.15, 0, 0), bevel=0.3)


@animal
def animal_llama():                 # E1D2B4
    c, cr, dk, wl = "E1D2B4", "F6EEDC", "7A5C40", "EDE0C6"
    (hx, hy, hz), (a, b, d), (yf, yb) = quad(c, cr, dk, L=0.95, W=0.56, H=0.52, zb=0.62, legtop=0.52, lw=0.13, foot=dk, fh=0.06,
                                          head=(0.26, 0.34, 0.3), hdy=0.2, hz=1.3, nk=1, nw=0.2, muz=(0.18, 0.18, 0.15), ear="long", earc=c, earin="D8A090",
                                          tail="up", mood="calm", es=0.07, eyeside=0.7)
    blk("LaineDos", wl, (0, 0.1, 0.9), (0.58, 0.8, 0.12), bevel=0.4)
    blk("Toupet", wl, (0, hy + 0.04, hz + 0.2), (0.2, 0.2, 0.12), bevel=0.4)
    blk("Flanc", wl, (0, 0.1, 0.6), (0.62, 0.7, 0.3), bevel=0.4)


@animal
def animal_fox():                   # C8642D
    c, cr, dk = "C8642D", "F6EEE0", "2A1E16"
    quad(c, cr, dk, L=0.9, W=0.42, H=0.4, zb=0.48, legtop=0.36, lw=0.11, foot=dk, fh=0.09, head=(0.38, 0.36, 0.3), hdy=0.2, hz=0.74,
         muz=(0.18, 0.26, 0.14), muzc=cr, ear="point", earc=c, earin=dk, tail="bush", tc=cr, mood="sly", es=0.07)
    blk("Poitrail", cr, (0, -0.28, 0.46), (0.3, 0.2, 0.3), bevel=0.35)


@animal
def animal_wolf():                  # 828287
    c, cr, dk = "828287", "BEBEC4", "3E3E44"
    quad(c, cr, dk, L=1.2, W=0.46, H=0.46, zb=0.62, legtop=0.5, lw=0.13, ld=0.15, foot=dk, fh=0.07, head=(0.38, 0.4, 0.34), hdy=0.3, hz=0.86,
         muz=(0.2, 0.34, 0.16), muzc=cr, nose="111111", ear="point", earc=c, earin=dk, tail="long", tc=dk, mood="angry", es=0.075)
    blk("CrinDos", dk, (0, 0.0, 0.9), (0.3, 0.6, 0.1), bevel=0.4)


@animal
def animal_yak():                   # 46372D
    c, cr, dk, hn = "46372D", "6A5646", "1E1610", "E6DDC4"
    (hx, hy, hz), (a, b, d), (yf, yb) = quad(c, cr, dk, L=1.25, W=0.82, H=0.7, zb=0.62, legtop=0.34, lw=0.2, ld=0.22, foot=dk, fh=0.07,
                                          head=(0.4, 0.42, 0.38), hdy=0.28, hz=0.74, muz=(0.28, 0.2, 0.2), muzc=dk, ear="round", earc=dk,
                                          tail="stub", belly=False, mood="calm", es=0.085, eyeside=0.8)
    blk("Bosse", c, (0, -0.1, 1.0), (0.5, 0.5, 0.3), bevel=0.4)
    blk("Frange", cr, (0, 0.12, 0.38), (0.9, 1.1, 0.34), bevel=0.4)
    blk("FrangeAr", cr, (0, 0.78, 0.5), (0.4, 0.2, 0.4), bevel=0.4)
    for k in (-1, 1):
        chain("Corne" + G(k), hn, [(k * 0.2, hy + 0.05, hz + 0.1), (k * 0.42, hy + 0.05, hz + 0.14), (k * 0.58, hy + 0.0, hz + 0.34)], 0.08, 0.035, 6)


@animal
def animal_moose():                 # 5F4632
    c, cr, dk, hn = "5F4632", "8A6C4E", "2E2016", "C2A674"
    (hx, hy, hz), (a, b, d), (yf, yb) = quad(c, cr, dk, L=1.15, W=0.5, H=0.5, zb=0.78, legtop=0.62, lw=0.12, ld=0.14, foot=dk, fh=0.1,
                                          head=(0.3, 0.38, 0.32), hdy=0.34, hz=1.02, nk=1, nw=0.28, muz=(0.28, 0.3, 0.24), muzc=cr, ear="point",
                                          earc=c, tail="stub", belly=False, mood="calm", es=0.07, eyeside=0.8)
    blk("Bosse", c, (0, yf + 0.3, 1.1), (0.4, 0.4, 0.2), bevel=0.4)
    blk("Fanon", dk, (0, hy + 0.05, hz - 0.28), (0.1, 0.1, 0.2), bevel=0.3)
    for k in (-1, 1):
        blk("CorneBois" + G(k), hn, (k * 0.36, hy + 0.1, hz + 0.28), (0.5, 0.2, 0.05), (0, 0, k * 0.15), bevel=0.3)
        blk("CorneBoisPointe" + G(k), hn, (k * 0.55, hy - 0.02, hz + 0.28), (0.14, 0.24, 0.05), bevel=0.3)
        blk("CorneBoisPointe" + G(k) + "2", hn, (k * 0.38, hy - 0.04, hz + 0.3), (0.1, 0.22, 0.05), bevel=0.3)


@animal
def animal_bear():                  # 64462D
    c, cr, dk = "64462D", "8E6A48", "2E2016"
    (hx, hy, hz), (a, b, d), (yf, yb) = quad(c, cr, dk, L=1.1, W=0.78, H=0.7, zb=0.62, legtop=0.42, lw=0.26, ld=0.3, foot=dk, fh=0.08,
                                          head=(0.46, 0.42, 0.4), hdy=0.26, hz=0.86, muz=(0.28, 0.22, 0.22), muzc=cr, nose="111111", ear="round",
                                          earc=c, tail="stub", belly=False, mood="angry", es=0.08, xs=0.3)
    blk("Bosse", c, (0, yf + 0.3, 0.98), (0.5, 0.5, 0.3), bevel=0.4)
    for k in (-1, 1):
        blk("Ongle" + G(k), "E6DDC4", (k * 0.3, yf + 0.1, 0.025), (0.16, 0.06, 0.05), bevel=0.2)


@animal
def animal_lynx():                  # BEA078
    c, cr, dk = "BEA078", "EBDDBF", "2A1E16"
    (hx, hy, hz), (a, b, d), (yf, yb) = quad(c, cr, dk, L=0.95, W=0.42, H=0.44, zb=0.52, legtop=0.4, lw=0.13, ld=0.16, foot=cr, fh=0.08,
                                          head=(0.4, 0.34, 0.34), hdy=0.2, hz=0.82, muz=(0.18, 0.14, 0.14), muzc=cr, nose="C8808A", ear="point",
                                          earc=c, earin=dk, tail="stub", tc=dk, mood="sly", es=0.075)
    for k in (-1, 1):
        blk("Joue" + G(k), cr, (k * 0.24, hy - 0.02, hz - 0.1), (0.14, 0.2, 0.16), (0, 0, k * 0.4), bevel=0.35)
        blk("OreilleHouppe" + G(k), dk, (k * 0.13, hy + 0.04, hz + 0.34), (0.04, 0.04, 0.12), bevel=0.2)
    for i, yy in enumerate((-0.1, 0.2, 0.5)):
        blk("Rayure%d" % i, dk, (0, yy, 0.77), (0.3, 0.06, 0.04), bevel=0.3)


@animal
def animal_eagle():                 # 5A4128
    c, wh, yl, dk = "5A4128", "F2EEE4", "E8B830", "2A1E16"
    blk("Corps", c, (0, 0.05, 0.5), (0.5, 0.62, 0.7), (0.15, 0, 0), bevel=0.4)
    blk("Poitrine", "7A5A3A", (0, -0.2, 0.48), (0.4, 0.18, 0.46), bevel=0.4)
    blk("Cou", wh, (0, -0.22, 0.86), (0.28, 0.28, 0.2), bevel=0.4)
    blk("Tete", wh, (0, -0.28, 0.98), (0.4, 0.38, 0.32), bevel=0.4)
    blk("Bec", yl, (0, -0.5, 0.94), (0.14, 0.2, 0.16), bevel=0.3)
    blk("BecCrochet", yl, (0, -0.6, 0.88), (0.1, 0.08, 0.14), bevel=0.3)
    blk("Queue", wh, (0, 0.5, 0.3), (0.3, 0.4, 0.06), (-0.5, 0, 0), bevel=0.3)
    blk("QueueBout", dk, (0, 0.66, 0.18), (0.3, 0.08, 0.05), (-0.5, 0, 0), bevel=0.3)
    for k in (-1, 1):
        blk("Aile" + G(k), "4A3420", (k * 0.32, 0.1, 0.5), (0.1, 0.8, 0.6), (0.2, 0, k * 0.1), bevel=0.3)
        blk("AileBout" + G(k), dk, (k * 0.34, 0.45, 0.28), (0.1, 0.24, 0.3), (0.2, 0, k * 0.1), bevel=0.3)
        blk("Patte" + G(k), yl, (k * 0.12, -0.04, 0.14), (0.1, 0.12, 0.28), bevel=0.25)
        blk("Serre" + G(k), dk, (k * 0.12, -0.12, 0.03), (0.16, 0.22, 0.06), bevel=0.2)
    eyes_side(0, -0.3, 1.02, 0.2, s=0.1, mood="angry", white="F6E6A0", pupil="111111")


# ================= ILE 4 : TERRAINS POLAIRES =================
@animal
def animal_seal():                  # 8C8C96
    c, cr, dk = "8C8C96", "C8C8D2", "3E3E48"
    sph("Corps", c, (0, 0.25, 0.32), 0.34, (1.0, 2.6, 0.95), seg=10, rings=6)
    sph("Ventre", cr, (0, 0.1, 0.2), 0.3, (0.9, 2.0, 0.6), seg=8, rings=5)
    sph("Cou", c, (0, -0.6, 0.45), 0.24, (1.0, 1.2, 1.1), seg=8, rings=5)
    sph("Tete", c, (0, -0.8, 0.56), 0.27, (1.0, 1.0, 1.0), seg=8, rings=5)
    blk("Museau", cr, (0, -1.03, 0.5), (0.24, 0.2, 0.18), bevel=0.4)
    blk("Nez", "111111", (0, -1.14, 0.54), (0.12, 0.05, 0.08), bevel=0.2)
    for i, k in enumerate((-1, 1)):
        blk("Moustache" + G(k), cr, (k * 0.16, -1.1, 0.48), (0.14, 0.02, 0.02), (0, 0, k * 0.2), bevel=0.2)
        blk("NageoireAv" + G(k), c, (k * 0.38, -0.4, 0.14), (0.3, 0.3, 0.07), (0, 0, k * 0.5), bevel=0.35)
    blk("NageoireAr", c, (-0.14, 1.15, 0.12), (0.26, 0.4, 0.06), (0, 0, 0.3), bevel=0.35)
    blk("NageoireAr2", c, (0.14, 1.15, 0.12), (0.26, 0.4, 0.06), (0, 0, -0.3), bevel=0.35)
    for i, (x, y) in enumerate(((-0.2, 0.0), (0.18, 0.4), (-0.1, 0.8), (0.22, -0.2))):
        sph("Mouchete%d" % i, dk, (x, y, 0.5 if i % 2 else 0.54), 0.08, (1, 1.3, 0.4), seg=6, rings=4)
    eyes(0, -0.8, 0.56, 0.2, 0.2, 0.2, s=0.085, mood="sad", side=0.7, up=0.25, pupil="111111", white="F0F0F5")


@animal
def animal_arcticfox():             # F0F0F5
    c, cr, dk = "F0F0F5", "FFFFFF", "2A2A32"
    quad(c, cr, dk, L=0.8, W=0.4, H=0.4, zb=0.46, legtop=0.34, lw=0.11, foot=dk, fh=0.07, head=(0.36, 0.34, 0.3), hdy=0.18, hz=0.7,
         muz=(0.16, 0.2, 0.12), muzc=cr, nose="111111", ear="round", earc=c, earin="D8B0B8", tail="bush", tc="DCDCE6", mood="happy", es=0.075, belly=False)


@animal
def animal_reindeer():              # 82644B
    c, cr, dk, hn = "82644B", "E8DCC8", "3A2A1E", "C8B088"
    (hx, hy, hz), (a, b, d), (yf, yb) = quad(c, cr, dk, L=1.05, W=0.46, H=0.46, zb=0.6, legtop=0.48, lw=0.12, foot=dk, fh=0.07,
                                          head=(0.3, 0.36, 0.3), hdy=0.28, hz=0.94, nk=1, nw=0.24, muz=(0.2, 0.22, 0.16), muzc=cr, nose="C84A3A",
                                          ear="point", earc=c, earin=cr, tail="up", tc=cr, mood="happy", es=0.07, eyeside=0.8)
    blk("Fanon", cr, (0, yf + 0.0, 0.72), (0.34, 0.2, 0.24), bevel=0.4)
    for k in (-1, 1):
        chain("Corne" + G(k), hn, [(k * 0.1, hy + 0.1, hz + 0.16), (k * 0.2, hy + 0.2, hz + 0.34), (k * 0.26, hy + 0.1, hz + 0.54)], 0.055, 0.03, 6)
        chain("CorneBranche" + G(k), hn, [(k * 0.18, hy + 0.18, hz + 0.3), (k * 0.26, hy - 0.04, hz + 0.38)], 0.035, 0.025, 6)
        chain("CorneBranche" + G(k) + "2", hn, [(k * 0.24, hy + 0.14, hz + 0.45), (k * 0.4, hy + 0.2, hz + 0.58)], 0.035, 0.025, 6)


@animal
def animal_hare():                  # EBEBF0
    c, cr, dk, gr = "EBEBF0", "FFFFFF", "2A2A32", "C0C4D0"
    blk("Corps", c, (0, 0.2, 0.42), (0.5, 0.8, 0.6), (0.3, 0, 0), bevel=0.4)
    blk("Ventre", cr, (0, 0.05, 0.28), (0.34, 0.5, 0.2), bevel=0.4)
    blk("Tete", c, (0, -0.35, 0.62), (0.38, 0.38, 0.34), bevel=0.4)
    blk("Museau", cr, (0, -0.58, 0.55), (0.2, 0.14, 0.16), bevel=0.3)
    blk("Nez", "E8A0A8", (0, -0.66, 0.58), (0.09, 0.04, 0.06), bevel=0.2)
    blk("Queue", cr, (0, 0.66, 0.5), (0.18, 0.18, 0.18), bevel=0.45)
    for k in (-1, 1):
        blk("Oreille" + G(k), c, (k * 0.1, -0.28, 1.0), (0.1, 0.07, 0.4), (0.05, 0, k * 0.12), bevel=0.3)
        blk("OreilleDedans" + G(k), "E8B0B8", (k * 0.1, -0.31, 1.0), (0.05, 0.03, 0.3), (0.05, 0, k * 0.12), bevel=0.2)
        blk("PatteAr" + G(k), c, (k * 0.24, 0.42, 0.16), (0.16, 0.5, 0.3), bevel=0.4)
        blk("PatteArPied" + G(k), gr, (k * 0.24, 0.3, 0.025), (0.14, 0.4, 0.05), bevel=0.3)
        blk("PatteAv" + G(k), c, (k * 0.14, -0.22, 0.16), (0.1, 0.12, 0.32), bevel=0.3)
    eyes(0, -0.35, 0.62, 0.19, 0.19, 0.17, s=0.075, mood="calm", side=0.68, up=0.3, pupil="111111", white="FFFFFF")
    blk("Gris", gr, (0, 0.3, 0.7), (0.34, 0.5, 0.06), (0.3, 0, 0), bevel=0.3)


def penguin(c, belly, accent, hh_total, beak, ear_patch, bigger=1.0):
    s = bigger
    sph("Corps", c, (0, 0.04, 0.5 * s), 0.34 * s, (1.0, 0.9, 1.45), seg=10, rings=7)
    sph("Poitrine", belly, (0, -0.1 * s, 0.46 * s), 0.3 * s, (0.85, 0.7, 1.3), seg=8, rings=6)
    if accent:
        sph("PoitrineHaut", accent, (0, -0.15 * s, 0.7 * s), 0.18 * s, (1.1, 0.8, 0.9), seg=8, rings=5)
    sph("Tete", c, (0, -0.06, 0.98 * s), 0.21 * s, (1.0, 1.0, 1.0), seg=8, rings=5)
    if ear_patch:
        for k in (-1, 1):
            blk("Joue" + G(k), ear_patch, (k * 0.17 * s, -0.1, 0.96 * s), (0.05, 0.14, 0.14), (0, 0, 0), bevel=0.3)
    blk("Bec", beak, (0, -0.28 * s, 0.94 * s), (0.08 * s, 0.3 * s, 0.07 * s), (0.2, 0, 0), bevel=0.3)
    for k in (-1, 1):
        blk("Aile" + G(k), c, (k * 0.36 * s, 0.05, 0.56 * s), (0.07, 0.3, 0.6 * s), (0, 0, k * 0.15), bevel=0.4)
        blk("Patte" + G(k), "E0A030", (k * 0.12 * s, -0.12 * s, 0.03), (0.15, 0.3, 0.06), bevel=0.3)
    blk("Queue", c, (0, 0.38 * s, 0.1), (0.14, 0.2, 0.08), bevel=0.3)
    eyes(0, -0.06, 0.98 * s, 0.2 * s, 0.2 * s, 0.2 * s, s=0.07, mood="calm", side=0.62, up=0.2, pupil="111111", white="FFFFFF")


@animal
def animal_kingpenguin():           # 282832
    penguin("282832", "F4F2EC", "F2A030", 1, "2E2E3A", "F08A20")


@animal
def animal_emperorpenguin():        # 23232D
    penguin("23232D", "F4F2EC", "F4D030", 1, "3A3A48", "F2C838", 1.12)
    blk("Nuque", "F4D030", (0, 0.0, 0.84), (0.2, 0.14, 0.1), bevel=0.4)


@animal
def animal_walrus():                # 8C6450
    c, cr, dk = "8C6450", "B88A6E", "4A3224"
    sph("Corps", c, (0, 0.2, 0.42), 0.48, (1.15, 1.6, 0.95), seg=10, rings=7)
    sph("Ventre", cr, (0, 0.1, 0.22), 0.4, (1.0, 1.3, 0.5), seg=8, rings=5)
    sph("Tete", c, (0, -0.62, 0.62), 0.3, (1.05, 1.0, 0.95), seg=8, rings=6)
    blk("Museau", cr, (0, -0.86, 0.52), (0.46, 0.26, 0.26), bevel=0.45)
    blk("Nez", "2A1E16", (0, -0.98, 0.58), (0.14, 0.05, 0.08), bevel=0.2)
    for k in (-1, 1):
        blk("Defense" + G(k), "F4EEDC", (k * 0.12, -0.92, 0.28), (0.07, 0.07, 0.4), (-0.12, 0, k * 0.06), bevel=0.3)
        blk("Moustache" + G(k), "E8DCC0", (k * 0.18, -1.0, 0.5), (0.16, 0.03, 0.03), bevel=0.2)
        blk("NageoireAv" + G(k), c, (k * 0.5, -0.25, 0.1), (0.3, 0.34, 0.1), (0, 0, k * 0.5), bevel=0.4)
    blk("NageoireAr", dk, (-0.2, 1.0, 0.1), (0.3, 0.4, 0.08), (0, 0, 0.3), bevel=0.35)
    blk("NageoireAr2", dk, (0.2, 1.0, 0.1), (0.3, 0.4, 0.08), (0, 0, -0.3), bevel=0.35)
    for i, (x, z) in enumerate(((-0.3, 0.6), (0.3, 0.55), (0.0, 0.78))):
        blk("Ride%d" % i, dk, (x, 0.0 + i * 0.2, z), (0.3, 0.04, 0.04), bevel=0.2)
    eyes(0, -0.62, 0.62, 0.28, 0.27, 0.25, s=0.075, mood="sad", side=0.7, up=0.35, pupil="111111", white="F0F0F5")


@animal
def animal_muskox():                # 503C2D
    c, cr, dk, hn = "503C2D", "7A6048", "1E1610", "E6DDC4"
    (hx, hy, hz), (a, b, d), (yf, yb) = quad(c, cr, dk, L=1.2, W=0.8, H=0.66, zb=0.6, legtop=0.3, lw=0.18, foot=cr, fh=0.1,
                                          head=(0.36, 0.38, 0.36), hdy=0.22, hz=0.66, muz=(0.24, 0.18, 0.2), muzc=dk, ear="small", earc=dk,
                                          tail="stub", belly=False, mood="calm", es=0.08, eyeside=0.78)
    blk("Bosse", c, (0, -0.1, 0.98), (0.5, 0.5, 0.26), bevel=0.4)
    blk("Jupe", cr, (0, 0.1, 0.34), (0.86, 1.15, 0.4), bevel=0.4)
    blk("Casque", dk, (0, hy + 0.06, hz + 0.22), (0.44, 0.3, 0.12), bevel=0.4)
    for k in (-1, 1):
        chain("Corne" + G(k), hn, [(k * 0.2, hy + 0.04, hz + 0.2), (k * 0.38, hy + 0.04, hz + 0.12), (k * 0.44, hy + 0.02, hz - 0.1), (k * 0.4, hy - 0.04, hz - 0.2)], 0.07, 0.03, 6)


@animal
def animal_snowowl():               # F5F5F0
    c, gr, yl, dk = "F5F5F0", "D4D4D0", "F2C830", "2A2A32"
    sph("Corps", c, (0, 0.06, 0.48), 0.36, (1.0, 0.95, 1.4), seg=10, rings=7)
    sph("Poitrine", "FFFFFF", (0, -0.1, 0.42), 0.28, (0.85, 0.6, 1.2), seg=8, rings=5)
    sph("Tete", c, (0, -0.1, 0.96), 0.3, (1.1, 0.95, 0.95), seg=10, rings=6)
    blk("Bec", dk, (0, -0.4, 0.88), (0.09, 0.1, 0.12), (0.3, 0, 0), bevel=0.3)
    for k in (-1, 1):
        blk("Aile" + G(k), gr, (k * 0.34, 0.12, 0.5), (0.1, 0.6, 0.7), (0.15, 0, k * 0.08), bevel=0.4)
        blk("Patte" + G(k), c, (k * 0.1, -0.12, 0.08), (0.13, 0.16, 0.16), bevel=0.4)
        blk("Serre" + G(k), dk, (k * 0.1, -0.2, 0.02), (0.14, 0.1, 0.04), bevel=0.2)
        blk("Oeil" + G(k), yl, (k * 0.13, -0.38, 1.0), (0.12, 0.05, 0.14), bevel=0.3)
        blk("Pupille" + G(k), "111111", (k * 0.13, -0.41, 1.0), (0.06, 0.03, 0.08), bevel=0.2)
        blk("Sourcil" + G(k), gr, (k * 0.14, -0.4, 1.1), (0.14, 0.04, 0.04), (0, k * 0.4, 0), bevel=0.3)
    for i, (x, z) in enumerate(((-0.1, 0.62), (0.14, 0.52), (-0.04, 0.4))):
        blk("Barre%d" % i, "8A8A92", (x - 0.0, 0.2 + i * 0.1, 0.72), (0.12, 0.04, 0.04), bevel=0.2)
    blk("Queue", gr, (0, 0.5, 0.3), (0.26, 0.3, 0.06), (-0.5, 0, 0), bevel=0.3)


@animal
def animal_polarbear():             # F0EEE4
    c, cr, dk = "F0EEE4", "FFFFFF", "1E1E24"
    (hx, hy, hz), (a, b, d), (yf, yb) = quad(c, cr, dk, L=1.3, W=0.7, H=0.62, zb=0.62, legtop=0.42, lw=0.24, ld=0.3, foot="D8D4C6", fh=0.07,
                                          head=(0.34, 0.5, 0.3), hdy=0.4, hz=0.84, nk=1, nw=0.3, muz=(0.2, 0.22, 0.17), muzc=cr, nose="111111",
                                          ear="round", earc=c, tail="stub", tc=c, belly=False, mood="calm", es=0.07, eyeside=0.66)
    for k in (-1, 1):
        blk("Ongle" + G(k), "E6DDC4", (k * 0.25, yf + 0.1, 0.025), (0.16, 0.06, 0.05), bevel=0.2)
    blk("Bosse", c, (0, yf + 0.3, 0.95), (0.44, 0.4, 0.22), bevel=0.4)


# ================= ILE 5 : ANTIQUE =================
@animal
def animal_deer():                  # AA7850
    c, cr, dk = "AA7850", "F0E4D0", "3A2A1E"
    (hx, hy, hz), (a, b, d), (yf, yb) = quad(c, cr, dk, L=1.0, W=0.42, H=0.42, zb=0.6, legtop=0.48, lw=0.1, foot=dk, fh=0.07,
                                          head=(0.28, 0.34, 0.28), hdy=0.26, hz=0.96, nk=1, nw=0.2, muz=(0.17, 0.2, 0.14), muzc=cr, nose="111111",
                                          ear="big", earc=c, earin=cr, tail="up", tc=cr, mood="happy", es=0.07, eyeside=0.8)
    for i, (x, y) in enumerate(((-0.14, 0.0), (0.12, 0.25), (-0.1, 0.5), (0.16, 0.0))):
        blk("Tache%d" % i, "F6EEDC", (x, y + 0.1, 0.84), (0.07, 0.07, 0.04), bevel=0.3)


@animal
def animal_tortoise():              # 6E7846
    c, sh, dk, pl = "6E7846", "8A8A4A", "4A5230", "A0A460"
    sph("Carapace", sh, (0, 0.05, 0.5), 0.62, (1.0, 1.15, 0.75), seg=10, rings=6)
    for i, (x, y, z) in enumerate(((0, 0.05, 0.98), (-0.3, -0.15, 0.82), (0.3, -0.15, 0.82), (-0.3, 0.35, 0.8), (0.3, 0.35, 0.8), (0, -0.4, 0.74), (0, 0.6, 0.72))):
        blk("CarapacePlaque%d" % i, pl, (x, y, z * 0.55 + 0.2), (0.26, 0.26, 0.1), bevel=0.4)
    blk("Plastron", dk, (0, 0.05, 0.12), (0.8, 0.95, 0.12), bevel=0.4)
    neck("Cou", c, (0, -0.5, 0.36), (0, -0.78, 0.5), 0.2)
    blk("Tete", c, (0, -0.86, 0.5), (0.26, 0.3, 0.22), bevel=0.4)
    blk("Museau", c, (0, -1.04, 0.46), (0.18, 0.12, 0.14), bevel=0.4)
    blk("Queue", c, (0, 0.78, 0.22), (0.1, 0.16, 0.08), bevel=0.3)
    for k in (-1, 1):
        blk("PatteAv" + G(k), c, (k * 0.42, -0.35, 0.14), (0.22, 0.26, 0.28), bevel=0.4)
        blk("PatteAr" + G(k), c, (k * 0.42, 0.55, 0.14), (0.22, 0.26, 0.28), bevel=0.4)
        blk("PatteAvOngle" + G(k), dk, (k * 0.42, -0.45, 0.03), (0.2, 0.1, 0.05), bevel=0.2)
    eyes(0, -0.86, 0.5, 0.13, 0.15, 0.11, s=0.06, mood="calm", side=0.8, up=0.3, pupil="111111")


@animal
def animal_minotaur():              # 6E462D
    c, cr, dk, sk, hn = "6E462D", "8E6446", "2E2016", "D8B088", "EADBC0"
    blk("Torse", sk, (0, 0.0, 0.88), (0.62, 0.36, 0.5), bevel=0.35)
    blk("Ventre", sk, (0, 0.0, 0.62), (0.5, 0.3, 0.2), bevel=0.35)
    blk("Pagne", "8A3A2A", (0, 0.0, 0.5), (0.54, 0.34, 0.18), bevel=0.35)
    blk("Ceinture", dk, (0, 0.0, 0.58), (0.56, 0.36, 0.06), bevel=0.3)
    blk("Cou", c, (0, -0.06, 1.14), (0.3, 0.3, 0.16), bevel=0.4)
    blk("Tete", c, (0, -0.12, 1.3), (0.4, 0.44, 0.34), bevel=0.4)
    blk("Museau", cr, (0, -0.4, 1.22), (0.26, 0.26, 0.2), bevel=0.35)
    blk("Nez", "111111", (0, -0.54, 1.25), (0.14, 0.05, 0.08), bevel=0.2)
    blk("Anneau", "E8C040", (0, -0.55, 1.14), (0.1, 0.04, 0.12), bevel=0.2)
    for k in (-1, 1):
        chain("Corne" + G(k), hn, [(k * 0.22, -0.1, 1.42), (k * 0.4, -0.12, 1.5), (k * 0.5, -0.2, 1.66)], 0.07, 0.03, 6)
        blk("Oreille" + G(k), c, (k * 0.28, -0.04, 1.32), (0.16, 0.08, 0.08), (0, 0, k * 0.4), bevel=0.3)
        blk("BrasHaut" + G(k), sk, (k * 0.46, 0.0, 0.92), (0.2, 0.22, 0.42), bevel=0.4)
        blk("BrasBas" + G(k), sk, (k * 0.5, -0.08, 0.62), (0.18, 0.22, 0.34), bevel=0.4)
        blk("Poing" + G(k), cr, (k * 0.5, -0.1, 0.42), (0.2, 0.22, 0.18), bevel=0.4)
        blk("Jambe" + G(k), c, (k * 0.17, 0.02, 0.26), (0.24, 0.26, 0.48), bevel=0.35)
        blk("JambePied" + G(k), dk, (k * 0.17, -0.06, 0.03), (0.26, 0.38, 0.06), bevel=0.3)
        blk("Epaulette" + G(k), "E8C040", (k * 0.4, 0.0, 1.12), (0.22, 0.26, 0.06), bevel=0.3)
    eyes(0, -0.12, 1.3, 0.2, 0.22, 0.17, s=0.075, mood="angry", side=0.62, up=0.3, white="F6E6A0", pupil="111111")


@animal
def animal_hydra():                 # 3C785A
    c, cr, dk, hn = "3C785A", "A8D090", "1E3E2E", "E8E0B0"
    blk("Corps", c, (0, 0.5, 0.34), (0.8, 1.3, 0.5), bevel=0.4)
    chain("Queue", c, [(0, 1.1, 0.36), (0, 1.5, 0.28), (0, 1.9, 0.18)], 0.2, 0.06, 6, joints=False, hexc_tip=dk)
    for k in (-1, 1):
        blk("PatteAv" + G(k), c, (k * 0.4, 0.2, 0.15), (0.2, 0.3, 0.3), bevel=0.35)
        blk("PatteAr" + G(k), c, (k * 0.4, 0.95, 0.15), (0.22, 0.3, 0.3), bevel=0.35)
    for k, (x, ty, tz, hy) in enumerate(((-0.3, -0.3, 0.92, -0.5), (0.0, -0.45, 1.0, -0.62), (0.3, -0.3, 0.92, -0.5))):
        nm = str(k + 1)
        chain("Cou" + nm, c, [(x * 0.5, 0.0, 0.5), (x * 0.8, 0.0, 0.7), (x, ty, tz - 0.1)], 0.18, 0.14, 6)
        blk("Tete" + nm, c, (x, hy, tz + 0.04), (0.34, 0.4, 0.28), bevel=0.35)
        blk("Museau" + nm, cr, (x, hy - 0.27, tz - 0.02), (0.24, 0.2, 0.16), bevel=0.3)
        eyes(x, hy, tz + 0.04, 0.17, 0.2, 0.14, s=0.055, mood="angry", side=0.6, up=0.3, white="F6E060", pupil="111111")


@animal
def animal_horse():                 # 785032
    c, cr, dk = "785032", "8E6444", "1E1610"
    (hx, hy, hz), (a, b, d), (yf, yb) = quad(c, cr, dk, L=1.15, W=0.5, H=0.5, zb=0.68, legtop=0.52, lw=0.13, foot=dk, fh=0.08,
                                          head=(0.28, 0.46, 0.3), hdy=0.3, hz=1.0, nk=1, nw=0.26, muz=(0.2, 0.2, 0.18), muzc=c, nose="111111",
                                          ear="point", earc=c, earin=dk, tail="long", tc=dk, mood="calm", es=0.07, eyeside=0.78, belly=False)
    blk("Criniere", dk, (0, hy + 0.3, hz + 0.06), (0.1, 0.5, 0.1), (0.3, 0, 0), bevel=0.3)
    blk("CrinDos", dk, (0, yf + 0.2, 1.0), (0.1, 0.34, 0.14), bevel=0.3)
    blk("Liste", "F4F0E6", (0, hy - 0.14, hz + 0.02), (0.08, 0.1, 0.24), bevel=0.3)
    blk("Selle", "5A3A24", (0, 0.1, 0.96), (0.4, 0.36, 0.06), bevel=0.3)
    blk("Chaussette", "F4F0E6", (0.19, yf + 0.22, 0.1), (0.14, 0.14, 0.14), bevel=0.3)


@animal
def animal_monkey():                # C88C3C
    c, cr, dk, fc = "C88C3C", "E8B870", "5A3A1E", "E8CBA0"
    blk("Corps", c, (0, 0.04, 0.62), (0.5, 0.4, 0.62), (0.2, 0, 0), bevel=0.4)
    blk("Ventre", cr, (0, -0.06, 0.58), (0.34, 0.14, 0.42), bevel=0.4)
    blk("Tete", c, (0, -0.2, 1.0), (0.42, 0.38, 0.38), bevel=0.4)
    blk("Visage", fc, (0, -0.37, 0.96), (0.3, 0.06, 0.26), bevel=0.4)
    blk("Museau", fc, (0, -0.42, 0.88), (0.2, 0.1, 0.12), bevel=0.4)
    blk("Nez", dk, (0, -0.48, 0.9), (0.08, 0.03, 0.05), bevel=0.2)
    chain("Queue", c, [(0, 0.28, 0.5), (0, 0.55, 0.36), (0, 0.7, 0.12), (0, 0.55, -0.0)], 0.07, 0.05, 6, hexc_tip=dk)
    for k in (-1, 1):
        blk("Oreille" + G(k), fc, (k * 0.26, -0.18, 1.0), (0.12, 0.07, 0.16), bevel=0.4)
        blk("BrasHaut" + G(k), c, (k * 0.32, -0.02, 0.66), (0.14, 0.16, 0.36), (0, 0, k * 0.2), bevel=0.4)
        blk("BrasBas" + G(k), c, (k * 0.38, -0.1, 0.38), (0.12, 0.14, 0.3), bevel=0.4)
        blk("Poing" + G(k), dk, (k * 0.4, -0.12, 0.2), (0.14, 0.16, 0.1), bevel=0.4)
        blk("Jambe" + G(k), c, (k * 0.15, 0.1, 0.18), (0.18, 0.28, 0.3), bevel=0.4)
        blk("JambePied" + G(k), dk, (k * 0.15, 0.02, 0.025), (0.18, 0.3, 0.05), bevel=0.3)
    eyes(0, -0.2, 1.0, 0.21, 0.19, 0.19, s=0.075, mood="happy", side=0.55, up=0.18, pupil="111111", white="FFFFFF", fwd=0.0)


@animal
def animal_rooster():               # C84628
    c, cr, dk, rd, yl = "C84628", "E88A30", "2A3A5A", "D82A2A", "E8B830"
    sph("Corps", c, (0, 0.06, 0.48), 0.34, (0.95, 1.2, 1.2), seg=10, rings=6)
    sph("Poitrine", cr, (0, -0.2, 0.5), 0.26, (0.9, 0.8, 1.15), seg=8, rings=5)
    blk("Cou", cr, (0, -0.3, 0.8), (0.24, 0.24, 0.3), bevel=0.4)
    blk("Tete", c, (0, -0.34, 1.0), (0.26, 0.3, 0.26), bevel=0.4)
    blk("Bec", yl, (0, -0.56, 0.96), (0.1, 0.16, 0.08), (0.1, 0, 0), bevel=0.3)
    blk("Crete", rd, (0, -0.32, 1.18), (0.06, 0.36, 0.2), bevel=0.3)
    blk("Barbillon", rd, (0, -0.52, 0.84), (0.08, 0.06, 0.14), bevel=0.3)
    for i, (y, z, s) in enumerate(((0.4, 0.62, 0.3), (0.55, 0.78, 0.34), (0.66, 0.96, 0.3))):
        blk("QueuePlume%d" % i, (dk, "2E7A4A", "C84628")[i], (0, y, z), (0.07, 0.12, s), (-0.5, 0, 0), bevel=0.3)
    for k in (-1, 1):
        blk("Aile" + G(k), "A83A20", (k * 0.3, 0.1, 0.5), (0.08, 0.5, 0.42), (0.1, 0, k * 0.06), bevel=0.35)
        blk("Patte" + G(k), yl, (k * 0.1, -0.02, 0.14), (0.06, 0.06, 0.28), bevel=0.2)
        blk("PattePied" + G(k), yl, (k * 0.1, -0.08, 0.02), (0.16, 0.22, 0.04), bevel=0.2)
    eyes_side(0, -0.4, 1.04, 0.14, s=0.075, mood="angry", white="FFFFFF")


@animal
def animal_crane():                 # F0F0EB
    c, bk, rd, dk = "F0F0EB", "2A2A32", "D82A2A", "3A3A44"
    sph("Corps", c, (0, 0.1, 0.62), 0.3, (0.8, 1.5, 1.0), seg=10, rings=6)
    chain("Cou", c, [(0, -0.2, 0.7), (0, -0.3, 0.98), (0, -0.28, 1.2)], 0.1, 0.075, 6)
    blk("Tete", c, (0, -0.3, 1.26), (0.14, 0.22, 0.14), bevel=0.4)
    blk("Calotte", rd, (0, -0.28, 1.34), (0.1, 0.12, 0.04), bevel=0.3)
    blk("Bec", "E8C880", (0, -0.52, 1.24), (0.06, 0.36, 0.06), (0.05, 0, 0), bevel=0.3)
    blk("Queue", bk, (0, 0.52, 0.64), (0.2, 0.34, 0.06), (-0.2, 0, 0), bevel=0.3)
    for k in (-1, 1):
        blk("Aile" + G(k), c, (k * 0.24, 0.12, 0.66), (0.06, 0.7, 0.4), (0.1, 0, k * 0.05), bevel=0.35)
        blk("AileBout" + G(k), bk, (k * 0.25, 0.48, 0.6), (0.06, 0.2, 0.3), (0.1, 0, k * 0.05), bevel=0.3)
        blk("Cuisse" + G(k), c, (k * 0.1, 0.12, 0.46), (0.08, 0.08, 0.2), bevel=0.3)
        blk("Patte" + G(k), dk, (k * 0.1, 0.1, 0.22), (0.045, 0.045, 0.44), bevel=0.2)
        blk("PattePied" + G(k), dk, (k * 0.1, 0.04, 0.02), (0.12, 0.22, 0.04), bevel=0.2)
    eyes_side(0, -0.34, 1.28, 0.08, s=0.05, mood="calm", white="F6E6A0")


@animal
def animal_pangolin():              # 966E46
    c, sc, dk, cr = "966E46", "B08A5A", "6A4A2E", "D8BC90"
    blk("Corps", c, (0, 0.2, 0.42), (0.6, 1.0, 0.5), bevel=0.4)
    for r in range(4):
        for k in (-1, 0, 1):
            blk("Plaque%d_%d" % (r, k + 1), sc if (r + k) % 2 else "A47C50", (k * 0.2, -0.1 + r * 0.26, 0.68 - abs(k) * 0.05), (0.2, 0.24, 0.12), bevel=0.35)
    blk("Ventre", cr, (0, 0.2, 0.22), (0.46, 0.8, 0.12), bevel=0.3)
    blk("Tete", c, (0, -0.52, 0.44), (0.3, 0.34, 0.28), bevel=0.4)
    blk("Museau", cr, (0, -0.76, 0.4), (0.18, 0.2, 0.16), bevel=0.4)
    blk("Nez", dk, (0, -0.88, 0.42), (0.08, 0.04, 0.06), bevel=0.2)
    chain("Queue", c, [(0, 0.66, 0.4), (0, 1.0, 0.32), (0, 1.3, 0.2)], 0.2, 0.06, 6)
    for k in (-1, 1):
        blk("PatteAv" + G(k), c, (k * 0.24, -0.16, 0.12), (0.16, 0.2, 0.24), bevel=0.4)
        blk("PatteAr" + G(k), c, (k * 0.24, 0.6, 0.12), (0.18, 0.22, 0.24), bevel=0.4)
        blk("Ongle" + G(k), dk, (k * 0.24, -0.26, 0.025), (0.14, 0.08, 0.04), bevel=0.2)
    eyes(0, -0.52, 0.44, 0.15, 0.17, 0.14, s=0.06, mood="calm", side=0.65, up=0.3, pupil="111111")


@animal
def animal_panda():                 # F0F0EB
    c, bk, cr = "F0F0EB", "1E1E24", "FFFFFF"
    (hx, hy, hz), (a, b, d), (yf, yb) = quad(c, cr, bk, L=1.0, W=0.78, H=0.7, zb=0.62, legtop=0.4, lw=0.26, ld=0.28, foot=bk, fh=0.12,
                                          head=(0.52, 0.46, 0.44), hdy=0.2, hz=0.88, muz=(0.24, 0.16, 0.16), muzc=cr, nose="111111", ear="round", earc=bk,
                                          tail="stub", tc=c, belly=False, mood="happy", es=0.1, eyeside=0.55, pupil="F8F8F8")
    blk("BandeEpaules", bk, (0, yf + 0.2, 0.7), (0.84, 0.26, 0.58), bevel=0.4)
    for k in (-1, 1):
        blk("TacheOeil" + G(k), bk, (k * 0.17, hy - b + 0.01, hz + 0.06), (0.14, 0.04, 0.16), (0, 0, k * 0.4), bevel=0.3)
        blk("Pupille2" + G(k), "F8F8F8", (k * 0.17, hy - b - 0.01, hz + 0.07), (0.05, 0.02, 0.05), bevel=0.2)


@animal
def animal_kirin():                 # E6BE5A
    c, cr, dk, fl, hn = "E6BE5A", "F4E4B0", "8A5A20", "D8402A", "F4E8C8"
    (hx, hy, hz), (a, b, d), (yf, yb) = quad(c, cr, dk, L=1.1, W=0.5, H=0.5, zb=0.6, legtop=0.46, lw=0.13, foot=dk, fh=0.08,
                                          head=(0.32, 0.4, 0.3), hdy=0.28, hz=0.98, nk=1, nw=0.24, muz=(0.22, 0.22, 0.17), muzc=cr, nose="8A5A20",
                                          ear="point", earc=c, tail="long", tc=fl, mood="calm", es=0.08, eyeside=0.62, belly=False)
    chain("Corne", hn, [(0, hy + 0.1, hz + 0.16), (0.0, hy + 0.04, hz + 0.4), (0, hy - 0.08, hz + 0.56)], 0.07, 0.03, 6)
    for i, (y, z) in enumerate(((yf + 0.12, 0.98), (yf + 0.34, 0.96), (yf + 0.56, 0.94))):
        blk("CrinFlamme%d" % i, fl, (0, y, z + 0.0), (0.12, 0.24, 0.2), (0.3, 0, 0), bevel=0.3)
    for i, (x, y, z) in enumerate(((-0.28, 0.2, 0.7), (0.28, 0.2, 0.7), (-0.28, -0.1, 0.66), (0.28, -0.1, 0.66))):
        blk("PlaqueEcaille%d" % i, "F4D890", (x, y, z), (0.04, 0.16, 0.14), bevel=0.3)
    for k in (-1, 1):
        blk("JambeFlamme" + G(k), fl, (k * 0.19, yb - 0.2, 0.14), (0.12, 0.12, 0.1), bevel=0.3)


@animal
def animal_chinesedragon():         # C82828
    c, cr, dk, gd = "C82828", "E8C050", "7A1414", "E8C050"
    pts = [(0, 1.7, 0.2), (0.4, 1.3, 0.3), (0.5, 0.8, 0.38), (0.1, 0.3, 0.46), (-0.4, -0.2, 0.52), (-0.35, -0.7, 0.56), (0.0, -1.0, 0.66)]
    rr = [0.07, 0.12, 0.16, 0.2, 0.22, 0.22, 0.2]
    for i in range(len(pts) - 1):
        prism("Corps%d" % i, c, pts[i], pts[i + 1], rr[i], rr[i + 1], 6)
        sph("CorpsJoint%d" % i, c, pts[i + 1], rr[i + 1], seg=6, rings=4)
    sph("Ventre", cr, (-0.2, -0.1, 0.3), 0.14, (1.0, 3.0, 0.5), seg=6, rings=4)
    hp = pts[-1]
    blk("Tete", c, (hp[0], hp[1] - 0.25, 0.8), (0.44, 0.5, 0.34), bevel=0.35)
    blk("Museau", c, (hp[0], hp[1] - 0.6, 0.74), (0.34, 0.3, 0.22), bevel=0.35)
    blk("Perle", "F4F0A0", (hp[0], hp[1] - 0.9, 0.7), (0.1, 0.1, 0.1), bevel=0.45)
    for k in (-1, 1):
        chain("Corne" + G(k), gd, [(hp[0] + k * 0.12, hp[1] - 0.1, 0.96), (hp[0] + k * 0.2, hp[1] + 0.05, 1.12), (hp[0] + k * 0.2, hp[1] + 0.22, 1.2)], 0.06, 0.025, 6)
        chain("Moustache" + G(k), gd, [(hp[0] + k * 0.2, hp[1] - 0.8, 0.72), (hp[0] + k * 0.4, hp[1] - 0.72, 0.62), (hp[0] + k * 0.6, hp[1] - 0.45, 0.46)], 0.035, 0.02, 4, joints=False)
        blk("PatteAv" + G(k), c, (hp[0] + k * 0.3, hp[1] + 0.12, 0.2), (0.14, 0.16, 0.4), bevel=0.4)
        blk("PatteAr" + G(k), c, (-0.1 + k * 0.3, 0.3, 0.2), (0.14, 0.18, 0.4), bevel=0.4)
        blk("Griffe" + G(k), gd, (hp[0] + k * 0.3, hp[1] + 0.05, 0.03), (0.16, 0.2, 0.05), bevel=0.2)
    blk("Crete", dk, (hp[0], hp[1] - 0.15, 1.0), (0.08, 0.5, 0.12), bevel=0.3)
    blk("QueueTouffe", gd, (0, 1.9, 0.2), (0.12, 0.28, 0.2), bevel=0.4)
    eyes(hp[0], hp[1] - 0.25, 0.8, 0.22, 0.25, 0.17, s=0.075, mood="angry", side=0.62, up=0.3, white="F6E060", pupil="111111")


finish("manifest_iles_v1")
