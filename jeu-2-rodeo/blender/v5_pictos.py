# Wild Rush (Jeu 2) : PICTOGRAMMES d'interface (lot pictos, retours T9/T10/T11 : « plus d'images parlantes, pas de
# simples carres et ronds »). Meme pipeline que les icones (v5_icones.py) : rendu brut RGBA 2x dans
# art/out/preview/pictos/raw/<nom>.png, puis blender/v5_pictos_post.py (contour sombre + ombre douce, reduction 2x)
# ecrit art/out/pictos/<nom>.png, la planche de controle et les mesures de lisibilite (manifest_pictos.json).
# Usage : /tmp/bpyenv/bin/python blender/v5_pictos.py [nom ...]
import sys, os, math, json, random
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from v5_kit_pictos import *  # noqa
from mathutils import Vector

RAW = os.path.join(HERE, "..", "art", "out", "preview", "pictos", "raw")
PICTOS = {}
FONT = "/usr/share/fonts/opentype/inter/Inter-Black.otf"
if not os.path.exists(FONT):
    FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
PI = math.pi
FRONT = (0.22, -1.0, 0.22)
TQ = (0.42, -1.0, 0.5)
HIGH = (0.5, -1.0, 0.85)  # ile miniature vue d'assez haut

OR, OR2, OR3 = "FFBE2E", "FFE27A", "E89A1A"
VERT, VERT2 = "3FC56B", "2E9E50"
ROUGE, BLEU, VIOLET = "E8324A", "3FA9F5", "9B5CF0"
BOIS, BOIS2 = "B5642A", "8A4419"
CORDE = "D9A45E"


def picto(size=256, view=FRONT, margin=0.12, group="statut"):
    def deco(fn):
        PICTOS[fn.__name__] = dict(fn=fn, size=size, view=view, margin=margin, group=group)
        return fn
    return deco


def _check(hexc, loc, s, depth=0.2, **mk):
    pts = [(-0.95, 0.1), (-0.55, 0.48), (-0.22, 0.16), (0.62, 0.98), (1.0, 0.6), (-0.22, -0.62)]
    return poly(hexc, scale_pts(pts, s), depth, loc, bevel=depth * 0.3, rough=0.3, coat=0.5, **mk)


def _star(hexc, loc, s, depth=0.3, ri=0.5, **mk):
    return poly(hexc, star_pts(5, s, s * ri), depth, loc, bevel=depth * 0.3, seg=4, **mk)


def _arrow_up(hexc, loc, s, depth=0.3, **mk):
    return poly(hexc, scale_pts(arrow_up_pts(1.0, 1.0, 0.44, 0.5), s), depth, loc, bevel=depth * 0.3, seg=4, **mk)


def _coin(loc, r=0.5, rot=(PI / 2, 0, 0)):
    cyl(OR, loc, r, r * 0.26, rot, v=48, bevel=r * 0.08, **GOLD)
    poly(OR2, star_pts(5, r * 0.5, r * 0.23), r * 0.08, (loc[0], loc[1] - r * 0.15, loc[2]), bevel=r * 0.03, **GOLD)


def _num(s, loc, size, hexc="FFFFFF", depth=0.08, bevel=0.025):
    return text3d(hexc, s, loc, size, depth=depth, bevel=bevel, font=FONT, rough=0.35)


# ======================= STATUTS DES ILES (carte) =======================
@picto(view=TQ, group="ile")
def ile_actuelle():
    # motte d'ile (sable + herbe) avec drapeau rouge plante : « tu es ici »
    lathe("E9C27A", [(0.0, -0.35), (0.95, -0.35), (1.1, -0.12), (1.05, 0.0), (0.0, 0.0)], v=40, rough=0.7)
    lathe("6DBE45", [(0.0, -0.01), (1.0, -0.01), (0.95, 0.08), (0.6, 0.16), (0.0, 0.18)], v=40, rough=0.6)
    cyl("F2EEE6", (-0.1, 0, 0.95), 0.06, 1.6, v=16, bevel=0.02, rough=0.4)
    sph(OR, (-0.1, 0, 1.78), 0.1, **GOLD)
    pts = [(0, 0), (0.25, 0.06), (0.55, 0.0), (0.95, -0.06), (0.95, -0.62), (0.55, -0.56), (0.25, -0.5), (0, -0.56)]
    poly(ROUGE, pts, 0.08, (-0.05, 0, 1.7), bevel=0.03, rough=0.35, coat=0.4)
    poly("FFFFFF", star_pts(5, 0.15, 0.07), 0.04, (0.42, -0.05, 1.42), bevel=0.01)


@picto(group="ile")
def ile_terminee():
    # etoile doree a rubans avec coche blanche : « ile terminee »
    for k in (-1, 1):
        poly("2E9E50", [(0, 0), (0.32, 0), (0.32, -0.75), (0.16, -0.6), (0, -0.75)], 0.08, (k * 0.32 - 0.16, 0.12, -0.35), (0, 0, 0),
             bevel=0.02, rough=0.45)
    _star(OR, (0, 0, 0.05), 1.0, depth=0.4, ri=0.55, rough=0.3, coat=0.6)
    _check("FFFFFF", (0.02, -0.24, 0.02), 0.36, depth=0.08)


@picto(group="ile")
def ile_a_venir():
    # nuage de brume gris-bleu avec gros point d'interrogation : « pas encore decouverte »
    for (x, z, r) in ((-0.62, -0.2, 0.45), (-0.15, 0.2, 0.62), (0.45, 0.05, 0.52), (0.85, -0.25, 0.36), (0.1, -0.32, 0.5)):
        sph("D7E2EE", (x, 0, z), r, (1.0, 0.55, 0.92), rough=0.8)
    poly("4A5D80", circle_pts(0.5, 40), 0.1, (0.08, -0.38, -0.08), bevel=0.04, rough=0.4)
    _num("?", (0.08, -0.48, -0.1), 0.78, hexc="FFFFFF", depth=0.06, bevel=0.015)


# ======================= OBJECTIFS ET RECOMPENSES =======================
@picto(group="objectif")
def objectif_termine():
    # case blanche a bord vert, grande coche verte qui deborde
    poly("2E9E50", rrect_pts(1.5, 1.5, 0.3), 0.25, (-0.15, 0, -0.1), bevel=0.06)
    poly("FFFDF5", rrect_pts(1.22, 1.22, 0.2), 0.1, (-0.15, -0.12, -0.1), bevel=0.03, rough=0.7)
    _check(VERT, (0.1, -0.26, 0.05), 0.82, depth=0.26)


@picto(group="objectif")
def objectif_en_cours():
    # sablier en bois, sable qui coule : « en cours »
    for z in (-0.95, 0.95):
        cyl(BOIS, (0, 0, z), 0.72, 0.16, v=32, bevel=0.04, rough=0.5)
    for (x, y) in ((-0.56, -0.25), (0.56, -0.25), (0, 0.5)):
        cyl(BOIS2, (x, y, 0), 0.06, 1.8, v=12, bevel=0.02, rough=0.5)
    lathe("CFEFFF", [(0.0, -0.87), (0.5, -0.87), (0.48, -0.5), (0.1, -0.05), (0.08, 0.0), (0.1, 0.05), (0.48, 0.5), (0.5, 0.87), (0.0, 0.87)],
          v=32, rough=0.08, coat=1.0)
    lathe("F2B33D", [(0.0, -0.86), (0.47, -0.86), (0.4, -0.55), (0.0, -0.4)], v=32, rough=0.6)
    lathe("F2B33D", [(0.0, 0.2), (0.22, 0.2), (0.33, 0.35), (0.0, 0.35)], v=32, rough=0.6)
    cyl("F2B33D", (0, -0.02, -0.12), 0.03, 0.55, v=8, bevel=0.0, rough=0.6)


@picto(view=(0.35, -1.0, 0.45), group="objectif")
def recompense_prete():
    # cadeau rouge, ruban dore et gros noeud
    box(ROUGE, (0, 0, -0.25), (1.5, 1.3, 1.0), bevel=0.06, rough=0.35, coat=0.4)
    box("F0485E", (0, 0, 0.32), (1.66, 1.44, 0.28), bevel=0.06, rough=0.35, coat=0.4)
    box(OR, (0, 0, 0.0), (0.26, 1.48, 1.6), bevel=0.04, **GOLD)
    box(OR, (0, 0, -0.25), (1.54, 0.26, 1.04), bevel=0.04, **GOLD)
    box(OR, (0, 0, 0.32), (1.7, 0.26, 0.3), bevel=0.04, **GOLD)
    for k in (-1, 1):
        sph(OR, (k * 0.32, 0, 0.66), 0.3, (1.2, 0.5, 0.75), rot=(0, k * 0.5, 0), **GOLD)
    sph(OR2, (0, -0.05, 0.6), 0.14, **GOLD)


@picto(view=(0.25, -1.0, 0.25), group="objectif")
def boss_crane():
    # crane cornu : le boss de l'ile
    for k in (-1, 1):
        rope("EFE6D2", [(k * 0.5, 0, 0.45), (k * 0.95, 0, 0.6), (k * 1.25, 0, 0.95), (k * 1.25, 0, 1.35), (k * 1.05, 0, 1.6)], 0.15, rough=0.5)
        cone_tip = (k * 1.02, 0, 1.62)
        sph("BFB39A", cone_tip, 0.1, rough=0.5)
    sph("F4EEDD", (0, 0, 0.3), 0.75, (1.0, 0.8, 0.95), rough=0.5)
    box("F4EEDD", (0, -0.05, -0.45), (0.8, 0.6, 0.5), bevel=0.18, rough=0.5)
    for k in (-1, 1):
        sph("3A1E2A", (k * 0.3, -0.52, 0.25), 0.2, (1.0, 0.5, 1.1), rough=0.6)
        sph("FF5A3A", (k * 0.3, -0.62, 0.25), 0.07, (1, 0.5, 1), emit=2.0)
    poly("3A1E2A", [(-0.1, 0), (0.1, 0), (0, 0.16)], 0.06, (0, -0.66, -0.1), bevel=0.02)
    for i in range(4):
        box("FFFFFF", (-0.27 + i * 0.18, -0.36, -0.6), (0.13, 0.06, 0.16), bevel=0.03, rough=0.4)


# ======================= COMPTEURS (carte, zoo) =======================
@picto(view=TQ, group="compteur")
def explorations():
    # panneau indicateur a deux fleches sur un sentier : « explorations »
    lathe("6DBE45", [(0.0, -0.18), (1.0, -0.18), (1.05, -0.05), (0.0, 0.0)], v=36, rough=0.7)
    for i, (x, y) in enumerate(((-0.6, -0.55), (-0.25, -0.3), (0.15, -0.05), (0.5, 0.25))):
        cyl("E9C27A", (x, y, -0.02), 0.16, 0.06, v=16, bevel=0.02, rough=0.8)
    cyl(BOIS2, (0, 0.1, 0.75), 0.08, 1.6, v=12, bevel=0.02, rough=0.55)
    poly(BOIS, [(-0.75, -0.18), (0.5, -0.18), (0.75, 0.0), (0.5, 0.18), (-0.75, 0.18)], 0.12, (0.25, 0.0, 1.25), bevel=0.04, rough=0.5)
    poly("D07A3A", [(0.75, -0.16), (-0.45, -0.16), (-0.7, 0.0), (-0.45, 0.16), (0.75, 0.16)], 0.12, (-0.22, 0.0, 0.85), (0, 0, 0.0), bevel=0.04, rough=0.5)
    sph(OR, (0, -0.1, 1.25), 0.05, **GOLD)


@picto(view=(0.3, -1.0, 0.4), group="compteur")
def especes_rencontrees():
    # jumelles : « especes rencontrees (vues) »
    for k in (-1, 1):
        cyl("2F5D3A", (k * 0.45, 0, 0.1), 0.38, 1.0, (PI / 2, 0, 0), v=32, bevel=0.06, rough=0.45)
        cyl("1E3A26", (k * 0.45, -0.55, 0.1), 0.42, 0.22, (PI / 2, 0, 0), v=32, bevel=0.05, rough=0.45)
        cyl("5EC8FF", (k * 0.45, -0.67, 0.1), 0.3, 0.04, (PI / 2, 0, 0), v=32, bevel=0.01, rough=0.05, coat=1.0, emit=0.15)
        sph("FFFFFF", (k * 0.45 - 0.1, -0.7, 0.2), 0.06, (1.2, 0.3, 0.8), emit=1.2)
        cyl("1E3A26", (k * 0.45, 0.55, 0.1), 0.3, 0.2, (PI / 2, 0, 0), v=32, bevel=0.04, rough=0.45)
    box("9AA4B2", (0, 0, 0.1), (0.5, 0.5, 0.22), bevel=0.06, **SILVER)
    cyl("9AA4B2", (0, -0.1, 0.32), 0.1, 0.5, (PI / 2, 0, 0), v=16, **SILVER)


@picto(view=(0.25, -1.0, 0.3), group="compteur")
def especes_capturees():
    # lasso : « especes capturees »
    lasso(CORDE, (0, 0, 0.25), R=0.8, wire=0.15, rough=0.6)


@picto(view=(0.25, -1.0, 0.35), group="compteur")
def distance():
    # regle jaune graduee + grosse fleche rouge : « distance parcourue »
    box("FFD24A", (0, 0, -0.55), (1.8, 0.2, 0.6), bevel=0.06, rough=0.45)
    for i in range(9):
        h = 0.28 if i % 4 == 0 else 0.16
        box("5A3E2E", (-0.72 + i * 0.18, -0.11, -0.3 - h / 2 + 0.05), (0.05, 0.02, h), bevel=0.0)
    pts = [(-0.9, -0.24), (0.2, -0.24), (0.2, -0.62), (0.95, 0.0), (0.2, 0.62), (0.2, 0.24), (-0.9, 0.24)]
    poly(ROUGE, pts, 0.26, (0, -0.06, 0.4), bevel=0.08, seg=4, rough=0.35, coat=0.5)


@picto(view=(0.25, -1.0, 0.2), group="compteur")
def pieces_minute():
    # piece d'or + petite horloge devant : « pieces par minute »
    _coin((-0.3, 0.1, 0.2), r=0.85)
    cyl(BLEU, (0.55, -0.35, -0.4), 0.55, 0.2, (PI / 2, 0, 0), v=48, bevel=0.05, rough=0.35, coat=0.5)
    cyl("FFFDF5", (0.55, -0.47, -0.4), 0.43, 0.06, (PI / 2, 0, 0), v=48, bevel=0.015, rough=0.6)
    box("2E3542", (0.55, -0.52, -0.24), (0.07, 0.03, 0.34), bevel=0.015)
    box("2E3542", (0.68, -0.52, -0.4), (0.27, 0.03, 0.07), bevel=0.015)
    sph("E8324A", (0.55, -0.53, -0.4), 0.05)
    for z in (0.18,):
        box(BLEU, (0.55, -0.35, -0.4 + 0.55 + 0.05), (0.18, 0.12, 0.12), bevel=0.03, rough=0.35)


@picto(group="compteur")
def jeton_amelioration():
    # jeton hexagonal violet a fleche doree vers le haut : « jeton d'amelioration »
    poly("6B3FC0", ngon_pts(6, 1.0, 90), 0.3, bevel=0.1, seg=4, rough=0.3, coat=0.6)
    poly(VIOLET, ngon_pts(6, 0.8, 90), 0.1, (0, -0.15, 0), bevel=0.04, rough=0.3, coat=0.6)
    _arrow_up(OR, (0, -0.24, 0.0), 0.95, depth=0.12, **GOLD)


@picto(view=(0.55, -1.0, 0.45), group="compteur")
def niveau_habitat():
    # trois marches qui montent + etoile en haut : « niveau d'habitat »
    cols = ("7CC85A", "4FB0E8", "9B5CF0")
    for i, c in enumerate(cols):
        h = 0.35 + 0.35 * i
        box(c, (-0.6 + i * 0.6, 0, h / 2), (0.58, 0.8, h), bevel=0.05, rough=0.4, coat=0.3)
        box("FFFFFF", (-0.6 + i * 0.6, 0, h + 0.005), (0.5, 0.72, 0.02), bevel=0.0, rough=0.5)
    _star(OR, (0.6, 0, 1.55), 0.42, depth=0.16, rough=0.3, coat=0.6)


# ======================= AVANTAGES (perks d'habitat) =======================
@picto(group="avantage")
def perk_eclair():
    pts = [(0.15, 1.0), (-0.6, -0.08), (-0.05, -0.08), (-0.25, -1.0), (0.62, 0.18), (0.08, 0.18), (0.4, 1.0)]
    poly("FFD02A", pts, 0.35, bevel=0.1, seg=4, rough=0.3, coat=0.6, emit=0.1)
    sph("FFFFFF", (0.1, -0.2, 0.6), 0.05, (1.2, 0.3, 1.6), emit=1.0)


@picto(view=(0.25, -1.0, 0.3), group="avantage")
def perk_aimant():
    torus(ROUGE, (0, 0, 0.1), 0.6, 0.27, (PI / 2, 0, 0), arc=(180, 360), maj=32, rough=0.3, coat=0.5)
    for k in (-1, 1):
        cyl(ROUGE, (k * 0.6, 0, 0.35), 0.27, 0.5, v=32, bevel=0.0, rough=0.3, coat=0.5)
        cyl("D7DCE3", (k * 0.6, 0, 0.8), 0.27, 0.4, v=32, bevel=0.06, **SILVER)
    for (x, z, a) in ((-0.35, 1.35, 0.3), (0.0, 1.45, 0.0), (0.35, 1.35, -0.3)):
        box("FFE27A", (x, -0.1, z), (0.06, 0.04, 0.28), (0, a, 0), bevel=0.02, emit=0.5)


@picto(view=(0.25, -1.0, 0.3), group="avantage")
def perk_lasso_grand():
    lasso(CORDE, (-0.1, 0, 0.0), R=0.75, wire=0.14, tail=False, rough=0.6)
    for (x, z, a) in ((-1.3, 0.0, -PI / 2), (1.1, 0.0, PI / 2), (-0.1, 0.95, 0), (-0.1, -0.95, PI)):
        poly(VERT, scale_pts(arrow_up_pts(1.0, 1.0, 0.44, 0.55), 0.55), 0.16, (x, -0.1, z), (0, a, 0), bevel=0.05, rough=0.35, coat=0.5)


@picto(view=(0.3, -1.0, 0.35), group="avantage")
def perk_saut():
    # ressort argente sur socle vert + fleche vers le haut : « saut plus haut »
    cyl(VERT2, (0, 0, -0.85), 0.75, 0.2, v=40, bevel=0.06, rough=0.4)
    helix("C9CED6", 0.45, 1.0, 4.5, 0.08, loc=(0, 0, -0.75), rough=0.25, metal=0.6)
    cyl("D7DCE3", (0, 0, 0.32), 0.6, 0.14, v=40, bevel=0.05, **SILVER)
    _arrow_up(VERT, (0, 0, 0.95), 0.8, depth=0.2, rough=0.35, coat=0.5)


@picto(group="avantage")
def perk_bouclier():
    poly("D7DCE3", shield_pts(1.7, 2.0), 0.3, bevel=0.1, seg=4, **SILVER)
    poly(BLEU, shield_pts(1.36, 1.64), 0.1, (0, -0.15, -0.02), bevel=0.04, rough=0.3, coat=0.6)
    poly("FFFFFF", star_pts(5, 0.38, 0.17), 0.06, (0, -0.22, 0.08), bevel=0.02, rough=0.3)


@picto(view=(0.3, -1.0, 0.35), group="avantage")
def perk_sac_pieces():
    lathe("B7834A", [(0.0, -0.9), (0.6, -0.85), (0.85, -0.5), (0.82, 0.0), (0.45, 0.4), (0.22, 0.55), (0.3, 0.75), (0.0, 0.78)], v=36, rough=0.7)
    torus("7A4A20", (0, 0, 0.52), 0.25, 0.06, maj=24, rough=0.6)
    sph("F2E6C2", (0, -0.78, -0.25), 0.32, (1, 0.3, 1))
    poly(OR, star_pts(5, 0.24, 0.11), 0.05, (0, -0.86, -0.25), bevel=0.015, **GOLD)
    for (x, z, a) in ((-0.75, -0.85, 0.4), (0.7, -0.8, -0.3), (0.95, -0.55, 0.9)):
        cyl(OR, (x, -0.3, z), 0.24, 0.07, (PI / 2 + a, 0, a), v=24, bevel=0.02, **GOLD)


# ======================= ETATS D'AMELIORATION =======================
@picto(group="etat")
def amelioration_possible():
    _arrow_up(VERT, (0, 0, 0), 2.0, depth=0.42, rough=0.3, coat=0.6)
    sph("FFFFFF", (-0.2, -0.24, 0.55), 0.06, (1.3, 0.3, 0.8), emit=1.0)


@picto(group="etat")
def niveau_max():
    _star(OR, (0, 0, 0.25), 1.0, depth=0.4, ri=0.52, rough=0.3, coat=0.6)
    poly(ROUGE, [(-1.15, -0.3), (1.15, -0.3), (0.98, 0.0), (1.15, 0.3), (-1.15, 0.3), (-0.98, 0.0)], 0.16, (0, -0.25, -0.55), bevel=0.04, rough=0.35)
    _num("MAX", (0, -0.36, -0.57), 0.5, depth=0.03, bevel=0.008)


# ======================= RARETES (gemmes) =======================
@picto(view=(0.25, -1.0, 0.5), group="rarete")
def rarete_commun():
    # gemme grise ronde (taille brillant, 12 facettes) : commun
    lathe("A8B2C0", [(0.0, -0.75), (0.95, 0.0), (0.95, 0.1), (0.6, 0.42), (0.0, 0.42)], v=12, rough=0.2, coat=0.8, spec=0.8)
    lathe("D5DCE5", [(0.0, 0.41), (0.58, 0.41), (0.58, 0.44), (0.0, 0.44)], v=12, rough=0.2, coat=0.8)
    sph("FFFFFF", (-0.3, -0.5, 0.25), 0.07, (1.3, 0.4, 0.7), emit=0.9)


@picto(view=(0.25, -1.0, 0.55), group="rarete")
def rarete_rare():
    lathe("2F8BEA", [(0.0, -0.95), (1.0, 0.0), (1.0, 0.12), (0.62, 0.5), (0.0, 0.5)], v=8, rough=0.1, coat=1.0, spec=1.0)
    lathe("7CC6FF", [(0.0, 0.49), (0.6, 0.49), (0.6, 0.52), (0.0, 0.52)], v=8, rough=0.1, coat=1.0, emit=0.15)
    sph("FFFFFF", (-0.3, -0.55, 0.3), 0.08, (1.2, 0.5, 0.8), emit=1.5)


@picto(view=(0.25, -1.0, 0.25), group="rarete")
def rarete_epique():
    o = lathe("8A3FE0", [(0.0, -1.1), (0.62, -0.35), (0.62, 0.35), (0.0, 1.1)], v=6, rough=0.1, coat=1.0, spec=1.0)
    lathe("C49BFF", [(0.0, -0.75), (0.36, -0.2), (0.36, 0.2), (0.0, 0.75)], loc=(0, -0.3, 0), v=6, rough=0.1, coat=1.0, emit=0.2)
    sph("FFFFFF", (-0.2, -0.6, 0.45), 0.07, (1.2, 0.5, 0.9), emit=1.5)


@picto(view=(0.2, -1.0, 0.3), group="rarete")
def rarete_legendaire():
    poly("FFAE1A", star_pts(4, 1.1, 0.42, 90), 0.5, bevel=0.2, seg=5, rough=0.15, coat=1.0, metal=0.3, emit=0.1)
    poly("FFF2A0", star_pts(4, 0.55, 0.22, 90), 0.1, (0, -0.28, 0), bevel=0.05, rough=0.1, coat=1.0, emit=0.5)
    for (x, z, s) in ((0.85, 0.8, 0.25), (-0.85, -0.75, 0.2)):
        poly("FFFFFF", star_pts(4, s, s * 0.3, 90), 0.05, (x, -0.2, z), bevel=0.015, emit=1.5)


# ======================= CAISSE, CALENDRIER, MISSIONS =======================
@picto(size=512, view=(0.45, -1.0, 0.55), group="menu")
def caisse():
    # caisse de recompense en bois, coins et bandes dorees, etoile sur la face
    W = 1.6
    box(BOIS, (0, 0, 0), (W, W, W), bevel=0.06, rough=0.55, coat=0.1)
    for z in (-0.4, 0.0, 0.4):
        box(BOIS2, (0, -W / 2 - 0.005, z), (W - 0.1, 0.02, 0.03), bevel=0.005, rough=0.6)
    for sx in (-1, 1):
        for sz in (-1, 1):
            for sy in (-1, 1):
                box(OR, (sx * (W / 2 - 0.12), sy * (W / 2 - 0.12), sz * (W / 2 - 0.12)), (0.3, 0.3, 0.3), bevel=0.06, **GOLD)
    box(OR, (0, 0, 0), (W + 0.04, W + 0.04, 0.16), bevel=0.04, **GOLD)
    poly(OR2, star_pts(5, 0.42, 0.2), 0.08, (0, -W / 2 - 0.05, 0.38), bevel=0.03, **GOLD)
    poly(OR2, star_pts(5, 0.3, 0.14), 0.08, (W / 2 + 0.05, 0, 0.38), (0, 0, PI / 2), bevel=0.03, **GOLD)


def _page(top_hex, grid=True):
    poly("FFFDF5", rrect_pts(1.8, 1.9, 0.18, cz=-0.1), 0.18, bevel=0.05, rough=0.7)
    poly(top_hex, rrect_pts(1.8, 0.5, 0.14, cz=0.62), 0.26, (0, -0.02, 0), bevel=0.06, rough=0.35, coat=0.4)
    for x in (-0.5, 0.5):
        torus("9AA4B2", (x, -0.05, 0.92), 0.14, 0.05, (0, PI / 2, 0), **SILVER)
    if grid:
        for r in range(3):
            for c in range(4):
                box("D9DEE6", (-0.6 + c * 0.4, -0.1, 0.15 - r * 0.38), (0.26, 0.03, 0.26), bevel=0.04, rough=0.6)


@picto(view=(0.25, -1.0, 0.3), group="menu")
def calendrier():
    _page(ROUGE)
    _check(VERT, (-0.05, -0.2, -0.25), 0.55, depth=0.14)


@picto(group="menu")
def mission_journaliere():
    # soleil : mission du jour
    for i in range(12):
        a = 2 * PI * i / 12
        poly("FFB21E", [(-0.16, 0), (0.16, 0), (0, 0.42)], 0.16, (math.cos(a + PI / 2) * 0.72, 0, math.sin(a + PI / 2) * 0.72), (0, -a, 0), bevel=0.05, rough=0.35)
    cyl("FFD02A", (0, 0, 0), 0.68, 0.3, (PI / 2, 0, 0), v=48, bevel=0.1, seg=4, rough=0.3, coat=0.6, emit=0.1)
    for k in (-1, 1):
        sph("7A3A10", (k * 0.22, -0.17, 0.1), 0.07, (1, 0.5, 1.3))
    torus("7A3A10", (0, -0.15, -0.02), 0.25, 0.04, (PI / 2, 0, 0), arc=(200, 340), maj=16)


@picto(view=(0.25, -1.0, 0.3), group="menu")
def mission_hebdo():
    _page(BLEU, grid=False)
    _num("7", (0, -0.14, -0.2), 1.25, hexc="2F5DA8", depth=0.08)


@picto(view=(0.2, -1.0, 0.25), group="menu")
def succes():
    # medaille d'or sur ruban bleu et rouge : succes
    poly(BLEU, [(-0.55, 1.15), (-0.12, 1.15), (0.25, 0.0), (-0.1, 0.0)], 0.08, (0, 0.15, 0), bevel=0.02, rough=0.45)
    poly(ROUGE, [(0.12, 1.15), (0.55, 1.15), (0.1, 0.0), (-0.25, 0.0)], 0.08, (0, 0.1, 0), bevel=0.02, rough=0.45)
    poly(OR, burst_pts(14, 0.72, 0.64), 0.26, (0, 0, -0.35), bevel=0.06, **GOLD)
    poly(OR3, circle_pts(0.5, 40), 0.06, (0, -0.15, -0.35), bevel=0.02, **GOLD)
    poly(OR2, star_pts(5, 0.36, 0.16), 0.06, (0, -0.2, -0.35), bevel=0.02, **GOLD)


# ======================= TYPES D'OBJECTIF =======================
@picto(view=(0.45, -1.0, 0.3), group="objectif")
def obj_courir():
    # botte de cowboy a eperon + traits de vitesse : « courir »
    poly("9A5522", [(-0.35, 1.0), (0.35, 1.0), (0.38, -0.25), (1.0, -0.45), (1.1, -0.75), (-0.42, -0.75), (-0.4, -0.25)], 0.55,
         bevel=0.12, seg=4, rough=0.5)
    box("6B3A1A", (0.3, 0, -0.82), (1.55, 0.6, 0.12), bevel=0.04, rough=0.5)
    poly(OR, star_pts(5, 0.18, 0.08), 0.04, (0, -0.3, 0.55), bevel=0.01, **GOLD)
    cyl("C9CED6", (-0.48, 0, -0.55), 0.18, 0.06, (0, PI / 2, 0), v=10, bevel=0.0, **SILVER)
    for i, z in enumerate((0.55, 0.15, -0.25)):
        box("FFFFFF", (-0.95 - 0.12 * i, 0, z), (0.45 - 0.08 * i, 0.08, 0.09), bevel=0.04, rough=0.4)


@picto(view=(0.25, -1.0, 0.3), group="objectif")
def obj_sauter():
    # rondin-obstacle + trajectoire en arc + fleche : « sauter »
    cyl(BOIS, (0, 0, -0.6), 0.28, 1.0, (0, PI / 2, 0), v=24, bevel=0.05, rough=0.6)
    for k in (-1, 1):
        cyl("E9C27A", (k * 0.5, 0, -0.6), 0.22, 0.03, (0, PI / 2, 0), v=24, bevel=0.0, rough=0.7)
    f = lambda t: (-1.25 + 2.3 * t, -0.7 + 1.7 * 4 * t * (1 - t))
    arc = [(f(t)[0], -0.1, f(t)[1]) for t in [i / 10 for i in range(9)]]
    rope(VERT, arc, 0.11, rough=0.35, coat=0.5)
    (x1, z1), (x0, z0) = f(0.8), f(0.76)
    ang = math.atan2(z1 - z0, x1 - x0)  # direction de la fin de l'arc dans le plan (x, z)
    tri = [(0.42, 0.0), (-0.12, 0.3), (-0.12, -0.3)]
    pts = [(x1 + math.cos(ang) * px - math.sin(ang) * pz, z1 + math.sin(ang) * px + math.cos(ang) * pz) for px, pz in tri]
    poly(VERT, pts, 0.2, (0, -0.1, 0), bevel=0.05, rough=0.35, coat=0.5)


@picto(group="objectif")
def obj_variantes():
    # trois pattes de couleurs differentes : « collectionner des variantes »
    import v5_icones as I  # reutilise _patte
    I._patte("4FB0E8", (-0.62, -0.0, -0.3), 0.5, depth=0.2, rough=0.35, coat=0.5)
    I._patte("FF8FC0", (0.62, -0.0, -0.3), 0.5, depth=0.2, rough=0.35, coat=0.5)
    I._patte(OR, (0.0, -0.25, 0.35), 0.6, depth=0.24, rough=0.3, coat=0.6)


# ======================= BIOMES (mini iles) =======================
def _acacia(x, y, z, s=1.0):
    cyl("6B3A1A", (x, y, z + 0.32 * s), 0.06 * s, 0.64 * s, v=8, bevel=0.0, rough=0.6)
    sph("5E9E32", (x, y, z + 0.68 * s), 0.4 * s, (1.5, 1.3, 0.22), seg=10, rings=6, smooth=False, rough=0.6)


def _palmier(x, y, z, s=1.0):
    cyl("8A5A24", (x, y, z + 0.35 * s), 0.06 * s, 0.7 * s, (0.15, 0, 0), v=8, bevel=0.0, rough=0.6)
    for i in range(6):
        a = 2 * PI * i / 6
        sph("3E9E3A", (x + math.cos(a) * 0.22 * s, y + math.sin(a) * 0.22 * s - 0.1 * s, z + 0.72 * s), 0.26 * s, (1.3, 0.5, 0.25),
            rot=(0, 0, a), rough=0.6)


@picto(size=512, view=HIGH, margin=0.08, group="biome")
def biome_savane():
    island_base("E9C27A", "B07A45", blob_pts(1.0, 3, 0.08, sx=1.25, sy=0.95))
    for (x, y, r) in ((-0.3, 0.1, 0.4), (0.5, -0.25, 0.3)):
        cyl("A7C957", (x, y, 0.12), r, 0.03, v=24, bevel=0.0, rough=0.7)
    _acacia(-0.45, 0.2, 0.12, 1.0)
    _acacia(0.55, 0.3, 0.12, 0.75)
    sph("C2553A", (0.35, -0.45, 0.2), 0.18, (1.3, 1.0, 0.7), seg=8, rings=5, smooth=False, rough=0.6)


@picto(size=512, view=HIGH, margin=0.08, group="biome")
def biome_jungle():
    island_base("4FA83A", "7A5230", blob_pts(1.0, 3, 0.22, rot=0.5))
    rope("4FB0E8", [(-1.0, -0.2, 0.13), (-0.4, -0.05, 0.13), (0.1, -0.3, 0.13), (0.6, -0.1, 0.13), (1.05, -0.3, 0.13)], 0.1, rough=0.1, coat=1.0)
    _palmier(-0.45, 0.25, 0.12, 1.1)
    _palmier(0.45, 0.35, 0.12, 0.9)
    sph("2E7D32", (0.1, 0.55, 0.32), 0.3, (1.2, 1.0, 0.8), rough=0.6)
    sph("FF5A8A", (0.35, -0.55, 0.2), 0.08)


@picto(size=512, view=HIGH, margin=0.08, group="biome")
def biome_montagne():
    island_base("8FA0AE", "5E6B7D", blob_pts(1.0, 4, 0.1, sx=1.15))
    for (x, y, r, h) in ((-0.35, 0.15, 0.55, 1.2), (0.35, 0.25, 0.45, 0.95), (0.0, -0.35, 0.35, 0.6)):
        cyl("7D8C9A", (x, y, 0.12 + h / 2), r, h, v=6, r2=0.0, bevel=0.0, rough=0.6, smooth=False)
        cyl("FFFFFF", (x, y, 0.12 + h * 0.83), r * 0.36, h * 0.34, v=6, r2=0.0, bevel=0.0, rough=0.4, smooth=False)
    cyl("9FDDFF", (0.6, -0.45, 0.13), 0.22, 0.03, v=20, bevel=0.0, rough=0.1, coat=1.0)


@picto(size=512, view=HIGH, margin=0.08, group="biome")
def biome_banquise():
    island_base("C6E4F8", "6FAEDD", ngon_pts(7, 1.05, 10), top_h=0.1)
    cyl("2F8BEA", (0.35, -0.35, 0.11), 0.3, 0.03, v=7, bevel=0.0, rough=0.1, coat=1.0, smooth=False)  # trou d'eau
    lathe("FFFFFF", [(0.0, 0.1), (0.5, 0.1), (0.48, 0.28), (0.36, 0.46), (0.0, 0.55)], loc=(-0.3, 0.2, 0.0), v=24, rough=0.4)
    for z in (0.22, 0.36):  # joints de blocs de l'igloo
        torus("B9DDF5", (-0.3, 0.2, z), 0.48 - (z - 0.22) * 0.6, 0.02, maj=32, mino=6, rough=0.5)
    box("FFFFFF", (-0.3, -0.25, 0.24), (0.32, 0.36, 0.3), bevel=0.1, rough=0.4)
    box("2A4A66", (-0.3, -0.44, 0.22), (0.18, 0.02, 0.2), bevel=0.06)
    for (x, y, s_) in ((0.62, 0.3, 0.3), (0.0, 0.7, 0.2)):
        cyl("9FD8FF", (x, y, 0.1 + s_ * 0.6), s_, s_ * 1.2, v=5, r2=s_ * 0.35, bevel=0.03, rough=0.15, coat=0.8, smooth=False)


@picto(size=512, view=HIGH, margin=0.08, group="biome")
def biome_ruines():
    island_base("E2C38A", "A67C4E", rrect_ptsxy(2.1, 1.7, 0.35))
    box("CDB894", (0, 0.2, 0.2), (1.5, 0.8, 0.16), bevel=0.04, rough=0.6)
    for (x, h) in ((-0.55, 0.9), (-0.18, 0.9), (0.18, 0.55), (0.55, 0.9)):
        cyl("E8DCC0", (x, 0.25, 0.28 + h / 2), 0.1, h, v=12, bevel=0.02, rough=0.55)
    box("E8DCC0", (-0.36, 0.25, 1.25), (0.62, 0.26, 0.14), bevel=0.03, rough=0.55)
    box("E8DCC0", (0.55, 0.25, 1.25), (0.3, 0.26, 0.14), bevel=0.03, rough=0.55)
    box("CDB894", (0.45, -0.45, 0.2), (0.35, 0.25, 0.18), (0, 0, 0.4), bevel=0.04, rough=0.6)
    sph("6DBE45", (-0.7, -0.45, 0.18), 0.14, (1.2, 1.2, 0.6), rough=0.6)


def rrect_ptsxy(w, h, r):
    return rrect_pts(w, h, r)


# ======================= CADRES DE RARETE (portraits) =======================
RARETES = {"commun": ("A8B2C0", "6E7A8A", 0), "rare": ("3FA9F5", "1F6FB8", 1), "epique": ("A45CF0", "6B2FB8", 2),
           "legendaire": ("FFBE2E", "C9861A", 3)}


def _cadre(key):
    c, c2, lvl = RARETES[key]

    def fn():
        mk = GOLD if key == "legendaire" else dict(rough=0.3, coat=0.6, metal=0.15)
        poly_holed(c2, rrect_pts(2.0, 2.0, 0.34, 8), rrect_pts(1.62, 1.62, 0.2, 8), 0.2, bevel=0.04, **mk)
        poly_holed(c, rrect_pts(1.92, 1.92, 0.3, 8), rrect_pts(1.7, 1.7, 0.22, 8), 0.08, (0, -0.12, 0), bevel=0.02, **mk)
        # gemmes en bas, autant que le rang de rarete (commun : aucune)
        for i in range(lvl):
            x = (i - (lvl - 1) / 2) * 0.34
            lathe(c, [(0.0, -0.17), (0.17, 0.0), (0.17, 0.03), (0.1, 0.08), (0.0, 0.08)], loc=(x, -0.18, -0.92), rot=(PI / 2, 0, 0), v=8,
                  rough=0.1, coat=1.0, emit=0.2)
        if key == "legendaire":
            poly("FFE27A", star_pts(5, 0.3, 0.14), 0.12, (0, -0.16, 0.96), bevel=0.03, **GOLD)
    fn.__name__ = "cadre_" + key
    return fn


for _k in RARETES:
    PICTOS["cadre_" + _k] = dict(fn=_cadre(_k), size=512, view=(0.0, -1.0, 0.0), margin=0.04, group="cadre")


# ======================= MEDAILLONS DE NIVEAU 1-9 =======================
def _medaillon(n):
    def fn():
        poly(OR, burst_pts(12, 1.0, 0.88), 0.3, bevel=0.08, seg=4, **GOLD)
        poly("2F6FD1", circle_pts(0.74, 48), 0.14, (0, -0.12, 0), bevel=0.05, rough=0.3, coat=0.6)
        _num(str(n), (0, -0.24, -0.02), 1.15, depth=0.07)
    fn.__name__ = "niveau_%d" % n
    return fn


for _n in range(1, 10):
    PICTOS["niveau_%d" % _n] = dict(fn=_medaillon(_n), size=256, view=(0.12, -1.0, 0.12), margin=0.08, group="niveau")


# ======================= PASTILLES D'ETAT (formes distinctes) =======================
@picto(view=(0.12, -1.0, 0.12), group="pastille")
def etat_pret():
    # sceau vert a festons + « ! » : recompense a reclamer
    poly(VERT2, burst_pts(10, 1.0, 0.8), 0.3, bevel=0.08, seg=4, rough=0.3, coat=0.6)
    poly(VERT, circle_pts(0.68, 40), 0.1, (0, -0.15, 0), bevel=0.04, rough=0.3, coat=0.6)
    _num("!", (0, -0.26, -0.02), 1.15, depth=0.07)


@picto(view=(0.12, -1.0, 0.12), group="pastille")
def etat_bloque():
    # octogone gris + cadenas sombre : bloque
    poly("8C96A4", ngon_pts(8, 1.0, 22.5), 0.3, bevel=0.08, seg=4, rough=0.35, coat=0.4)
    poly("B7C0CC", ngon_pts(8, 0.82, 22.5), 0.1, (0, -0.15, 0), bevel=0.04, rough=0.35, coat=0.4)
    torus("3E4756", (0, -0.24, 0.12), 0.25, 0.08, (PI / 2, 0, 0), arc=(0, 180), maj=24, rough=0.4)
    for k in (-1, 1):
        box("3E4756", (k * 0.25, -0.24, 0.06), (0.16, 0.12, 0.14), bevel=0.02, rough=0.4)
    box("3E4756", (0, -0.26, -0.22), (0.78, 0.12, 0.58), bevel=0.08, rough=0.4)
    sph("B7C0CC", (0, -0.34, -0.18), 0.07, (1, 0.4, 1))


@picto(view=(0.12, -1.0, 0.12), group="pastille")
def etat_termine():
    # ecusson dore + coche blanche : termine
    poly(OR3, shield_pts(1.7, 2.0), 0.3, bevel=0.08, seg=4, **GOLD)
    poly(OR, shield_pts(1.4, 1.68), 0.1, (0, -0.15, 0.0), bevel=0.04, **GOLD)
    _check("FFFFFF", (0.02, -0.26, 0.05), 0.5, depth=0.08)


def main(names):
    todo = names or list(PICTOS)
    meta = {}
    for n in todo:
        d = PICTOS[n]
        reset()
        setup_scene()
        d["fn"]()
        render(os.path.join(RAW, n + ".png"), res=d["size"] * 2, aspect=1.0, view=d["view"], margin=d["margin"],
               samples=int(os.environ.get("SAMPLES", "48")))
        meta[n] = {"size": d["size"], "aspect": 1.0, "group": d["group"]}
    p = os.path.join(RAW, "_meta.json")
    old = json.load(open(p)) if os.path.exists(p) else {}
    old.update(meta)
    json.dump(old, open(p, "w"), indent=1, sort_keys=True)


if __name__ == "__main__":
    a = sys.argv[1:]
    if "--" in a:
        a = a[a.index("--") + 1:]
    main(a)
