# Rodeo V5 (art bible V3) : lot « bateau » : bateau-zoo volant en 3 etapes, canon de depart, dirigeables et nuages.
# Plan de reference : src/ReplicatedStorage/WildRush/ZooDeck.lua (memes constantes : 3 colonnes a x = -17/0/17, pas de
# rangee 17, enclos 15, demi-largeur du pont 28, allee avant 4, allee de poupe 14, proue de 20 studs, canon a zF - 11).
# Le bateau est la STRUCTURE autour des parcelles (pont, allees de liaison, coque, proue, rambardes, maison de poupe,
# dirigeables, fanions) : les enclos sont poses par le code (BoatFactory) sur les parcelles.
# Etapes : 2, 5 puis 8 rangees de parcelles (6, 15, 24 enclos). Origine Blender = centre du dessus du pont a la rangee 1
# (repere ZooDeck : x = 0, y = 0, z = 0) ; le manifeste donne la boite englobante pour que le jeu pose le modele.
# Usage : /tmp/bpyenv/bin/python blender/v5_bateau.py art/out/bateau --preview art/out/preview/bateau [boat_s1 ...]
import os, sys, json, math

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from v5_kit_bateau import *

ARGS = sys.argv[1:]
PREVIEW = None
if "--preview" in ARGS:
    i = ARGS.index("--preview")
    PREVIEW = ARGS[i + 1]
    del ARGS[i : i + 2]
OUT = ARGS[0]
ONLY = ARGS[1:]
os.makedirs(OUT, exist_ok=True)
if PREVIEW:
    os.makedirs(PREVIEW, exist_ok=True)

# Palette V6 (retours v98 S14 : plus chaude et plus riche, cf. zoo_ref_titre.jpg / art_planche_style_cible.jpg) : bois de
# pont miel en 3 tons, coque bleu nuit en bordages etages, liserés dores, liston blanc, cabine a colombages et toit rouge.
PLANKS = ["D9A46A", "C8935A", "E4B67E"]
JOINT = "6E4A2E"
RAILWOOD = "8A5530"
GUNWALE = "7A4A2A"
BAND = "2F3C7E"
HULL2 = "3F51A0"
HULL3 = "4C5FB0"
HULL4 = "3A4A98"
KEEL = "28316A"
WHITE = "F7F3E8"
WOOD = "9C6A3E"
DKWOOD = "6B4226"
GOLD = "F2B83A"
BRASS = "D9A33A"
WALL = "F3E7CF"
TIMBER = "7A4A2A"
ROOF = "C8483A"
ROOF_D = "8E2E26"
DOOR = "6B3F2A"
GLASS = "9FD3EE"
SAIL = "F4EBD2"
RED = "C9473B"
NAVY = "2F3C7E"
STONE = "A7A3A0"
ROPE = "C9A46A"
FLOWER = "E86A8A"
LEAFC = "5FA845"
BLIMP = "F4E7B4"
BBAND = "7A4A2A"
BSTRIPE = "E8743B"
CAP = "C98A3A"
BLADE = "F1E6C8"
STEEL = "4E566E"
DARK = "343640"
FUSE = "C8463C"
PENNANTS = ["E65A50", "F5C446", "5A96E8", "64C478", "B068DE"]

COLS = (-17, 0, 17)
PITCH = 17
PEN = 15
HALF_X = 28
FRONT_PAD = 4
STERN_PAD = 14
PROW_LEN = 18.6  # longueur de la proue du pont (pointe de coque) ; le beaupre va jusqu'a zF - 21,4 (ProwTip - 1,4)
STERN_R = 3.2  # arrondi des coins de poupe
PROW_A, PROW_B = 1.7, 0.85  # forme de l'etrave : x = W (1 - t^A)^B


def deck(rows):
    zF = -PEN / 2 - FRONT_PAD
    zB = (rows - 1) * PITCH + PEN / 2 + STERN_PAD
    return zF, zB, zB - zF, (zF + zB) / 2


def blimps_per_side(L):
    return max(1, min(3, math.ceil(L / 55)))


# BATEAU -----------------------------------------------------------------------------------------------------------------


def prow_half(t, w):
    """Demi-largeur de la proue (forme d'etrave pleine) a la fraction t (0 = debut de proue, 1 = pointe)."""
    return max(w * (1 - t ** PROW_A) ** PROW_B, 0.5)


def outline(zF, zB, e=0.0, n_prow=14, n_round=4):
    """Contour du pont (x, z) gonfle de e studs (e < 0 : retrait, coque inferieure)."""
    w = HALF_X + e
    lp = max(PROW_LEN + e * 1.1, 2.0)
    r = max(STERN_R + e * 0.5, 0.6)
    zb = zB + e
    right = []
    # coin de poupe droit (arrondi), puis flanc, puis proue jusqu'a la pointe
    for k in range(n_round + 1):
        a = (math.pi / 2) * k / n_round
        right.append((w - r + r * math.sin(a), zb - r + r * math.cos(a)))
    for k in range(n_prow + 1):
        t = k / n_prow
        right.append((prow_half(t, w), zF - lp * t))
    left = [(-x, z) for x, z in reversed(right)]
    pts = right + left
    out = []
    for p in pts:
        if not out or math.hypot(p[0] - out[-1][0], p[1] - out[-1][1]) > 0.05:
            out.append(p)
    return out


def half_at(z, zF, zB, e=0.0):
    """Demi-largeur du contour a la cote z."""
    w = HALF_X + e
    lp = PROW_LEN + e * 1.1
    if z < zF:
        t = min((zF - z) / lp, 1.0)
        return prow_half(t, w)
    return w


def polyline_samples(pts, step, closed=True):
    """Points regulierement espaces (pas `step`) le long d'une polyligne, avec la tangente."""
    segs = list(zip(pts, pts[1:] + ([pts[0]] if closed else [])))
    total = sum(math.hypot(b[0] - a[0], b[1] - a[1]) for a, b in segs)
    n = max(int(total // step), 1)
    out, acc, si = [], 0.0, 0
    targets = [k * total / n for k in range(n)]
    pos = 0.0
    for a, b in segs:
        ln = math.hypot(b[0] - a[0], b[1] - a[1])
        while si < len(targets) and targets[si] <= pos + ln:
            f = (targets[si] - pos) / ln if ln > 0 else 0
            out.append((a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f, math.atan2(b[0] - a[0], b[1] - a[1])))
            si += 1
        pos += ln
    return out


def hull_layers(zF, zB):
    """Coque en bordages etages (aspect voxel arrondi) : bandeau bleu nuit, liseré dore, bordages, liston blanc, quille."""
    O = lambda e: outline(zF, zB, e)
    slab("Bordage", BAND, O(0.55), -2.2, -0.04)
    slab("Lisere", GOLD, O(0.78), -2.62, -2.2)
    slab("Coque", HULL2, O(0.5), -4.3, -2.62)
    slab("Liston", WHITE, O(0.66), -4.72, -4.3)
    slab("Coque2", HULL3, O(-0.9), -6.4, -4.72)
    slab("Coque3", HULL4, O(-4.2), -8.0, -6.4)
    slab("Quille", KEEL, O(-9.5), -9.4, -8.0)
    # sous-face du pont (sombre) : se voit dans les joints entre les planches
    slab("Joint", JOINT, O(0.0), -0.6, -0.14)


def deck_planks(zF, zB, rows):
    """Planches du pont le long de Z (3 tons de miel) avec joints sombres et aboutements decales."""
    pw, gap = 1.75, 0.13
    n = int((2 * HALF_X - 0.8) // pw)
    x0 = -n * pw / 2 + pw / 2
    for i in range(n):
        x = x0 + i * pw
        ax = abs(x) + pw / 2 + 0.3
        # debut : contour de la proue ; fin : arrondi de poupe
        zs = zF
        lp = PROW_LEN
        if ax < HALF_X:
            t = (1 - (ax / HALF_X) ** (1 / PROW_B)) ** (1 / PROW_A) if ax > 0.5 else 1.0
            zs = zF - lp * t + 0.25
        else:
            continue
        ze = zB - 0.3
        r = STERN_R
        if ax > HALF_X - r:
            ze = zB - r + math.sqrt(max(r * r - (ax - (HALF_X - r)) ** 2, 0)) - 0.3
        z = zs
        k = i * 7
        while z < ze - 0.4:
            ln = 5.5 + ((k * 37) % 9) * 0.45
            if z == zs:
                ln = 2.0 + (i % 4) * 1.6  # aboutements decales d'une planche a l'autre
            z1 = min(z + ln, ze)
            tone = PLANKS[(i * 3 + k) % 3]
            box("Planche_" + tone, tone, (x, -0.22, (z + z1) / 2), (pw - gap, 0.44, z1 - z - gap), bevel=0)
            z = z1
            k += 1


def rail_loop(zF, zB):
    """Plat-bord en bois sombre, balustres blancs, main courante en bois et lisse basse ; pommeaux dores aux angles."""
    path = outline(zF, zB, 0.28)
    segs = list(zip(path, path[1:] + [path[0]]))
    for a, b in segs:
        beam("PlatBord", GUNWALE, (a[0], 0.22, a[1]), (b[0], 0.22, b[1]), 1.05, 0.5, bevel=0.1)
        beam("MainCourante", RAILWOOD, (a[0], 2.05, a[1]), (b[0], 2.05, b[1]), 0.5, 0.32, bevel=0.08)
        beam("Lisse", WHITE, (a[0], 1.05, a[1]), (b[0], 1.05, b[1]), 0.22, 0.22, bevel=0)
    for x, z, yaw in polyline_samples(path, 2.15):
        box("Balustre", WHITE, (x, 1.18, z), (0.34, 1.4, 0.34), bevel=0.08, rot_y=yaw)
    # gros poteaux d'angle (debut de proue, poupe) avec pommeaux dores
    for side in (-1, 1):
        for x, z in ((side * (HALF_X + 0.28), zF), (side * (HALF_X - STERN_R * 0.3), zB + 0.28 - STERN_R * 0.3)):
            box("Poteau", RAILWOOD, (x, 1.3, z), (0.75, 2.6, 0.75), bevel=0.12)
            ball("Pommeau", GOLD, (x, 2.85, z), 0.48, seg=8, rings=5)


def porthole(x, y, z, side):
    prism("Hublot", BRASS, (x, y, z), (x + side * 0.4, y, z), 1.0, sides=10)
    prism("Vitre", GLASS, (x + side * 0.25, y, z), (x + side * 0.5, y, z), 0.66, sides=10)


def anchor(x, z, side):
    """Ancre plaquee sur le flanc de la proue (vue de cote et de dessus en 3/4)."""
    xo = x + side * 0.2
    box("Ancre", DARK, (xo, -1.9, z), (0.3, 2.6, 0.38), bevel=0.05)
    box("Ancre", DARK, (xo, -0.75, z), (0.3, 0.3, 1.6), bevel=0.05)
    for s in (-1, 1):
        beam("Ancre", DARK, (xo, -3.2, z), (xo, -2.5, z + s * 1.2), 0.3, 0.32, bevel=0.05)
        box("Ancre", DARK, (xo, -2.35, z + s * 1.28), (0.3, 0.5, 0.3), bevel=0.05)
    prism("AnneauAncre", BRASS, (xo - 0.15, -0.25, z), (xo + 0.15, -0.25, z), 0.42, sides=8)


def shade(h, f):
    return "%02X%02X%02X" % tuple(max(0, min(255, int(int(h[i : i + 2], 16) * f))) for i in (0, 2, 4))


def blimp(tag, x, y, z, hull_edge=None, length=16.0, r=5.0, body=BLIMP, band=BBAND, cap=CAP, fin=RED, gondola=False, detail=True):
    """Dirigeable octogonal le long de z (nez vers -Z) ; helice a l'arriere (+Z), pieces Helice_<tag> separees. Les pieces
    portent le COTE dans leur nom (G / D) : une piece fusionnee d'un flanc a l'autre couvrirait le pont et serait estompee
    par la camera du zoo (HubCamera.blockers)."""
    S = tag[0]
    h = length / 2
    prism("Ballon" + S, body, (x, y, z - h), (x, y, z + h), r, sides=8, bevel=0.25)
    # coutures (fuseaux) en relief sur le dessus et les flancs
    for k in range(8 if detail else 0):
        a = (k + 0.5) * math.pi / 4
        box("Couture" + S, shade(body, 0.92), (x + math.cos(a) * r * 0.97, y + math.sin(a) * r * 0.97, z), (0.32, 0.32, length - 0.6), bevel=0, rot_z=a)
    for dz in (-h * 0.55, h * 0.55):
        prism("Sangle" + S, band, (x, y, z + dz - 0.6), (x, y, z + dz + 0.6), r * 1.07, sides=8, bevel=0.15)
        if detail:
            prism("Filet" + S, BSTRIPE, (x, y, z + dz - 1.05), (x, y, z + dz - 0.75), r * 1.04, sides=8)
            prism("Filet" + S, BSTRIPE, (x, y, z + dz + 0.75), (x, y, z + dz + 1.05), r * 1.04, sides=8)
    prism("Nez" + S, cap, (x, y, z - h), (x, y, z - h - 2.6), r * 0.98, r * 0.52, sides=8, bevel=0.2)
    prism("Nez" + S, cap, (x, y, z - h - 2.6), (x, y, z - h - 3.2), r * 0.52, r * 0.3, sides=8)
    prism("Queue" + S, cap, (x, y, z + h), (x, y, z + h + 2.4), r * 0.98, r * 0.42, sides=8, bevel=0.2)
    # empennage en croix (rouge, bord dore)
    fz = z + h + 0.6
    for dx, dy, sx, sy in ((0, 1, 0.45, 2.6), (0, -1, 0.45, 2.6), (1, 0, 2.6, 0.45), (-1, 0, 2.6, 0.45)):
        rf = r * 0.5 + 1.3  # pied de l'aileron dans la queue effilee
        box("Aileron" + S, fin, (x + dx * rf, y + dy * rf, fz + 0.4), (sx, sy, 3.4), bevel=0.15)
        if detail:
            box("AileronBord" + S, GOLD, (x + dx * (rf + 1.3), y + dy * (rf + 1.3), fz + 0.6), (0.55, 0.55, 2.8), bevel=0.1)
    # helice : moyeu fixe, pales et bouts SEPARES (tournent autour de l'axe z)
    hz = z + h + 3.0
    prism("Arbre" + S, DARK, (x, y, z + h + 2.2), (x, y, hz + 0.3), 0.35, sides=6)
    ball("Moyeu" + S, cap, (x, y, hz + 0.35), 0.8, seg=8, rings=5)
    for k in range(4):
        a = math.pi / 4 + k * math.pi / 2
        ca, sa = math.cos(a), math.sin(a)
        q = r / 5.0
        box("Helice_" + tag, BLADE, (x + ca * 2.7 * q, y + sa * 2.7 * q, hz), (3.6 * q, 0.8 * q, 0.24), bevel=0.08, rot_z=a)
        box("HeliceBout_" + tag, RED, (x + ca * 4.85 * q, y + sa * 4.85 * q, hz), (0.9 * q, 0.85 * q, 0.28), bevel=0.08, rot_z=a)
    # fanion sur le dos
    box("MatBallon" + S, WHITE, (x, y + r + 1.3, z - 2.5), (0.22, 2.6, 0.22), bevel=0)
    wedge("Fanion" + S, PENNANTS[sum(map(ord, tag)) % len(PENNANTS)], (x, y + r + 2.05, z - 1.65), (0.12, 1.1, 1.6), slope="flag", rot_y=math.pi / 2)
    if gondola:
        box("Nacelle" + S, WOOD, (x, y - r - 0.9, z), (2.6, 1.6, 5.0), bevel=0.25)
        for dz in (-1.4, 0, 1.4):
            box("NacelleVitre" + S, GLASS, (x, y - r - 0.75, z + dz), (2.7, 0.6, 0.8), bevel=0.05)
        box("Suspente" + S, DKWOOD, (x, y - r - 0.05, z), (0.3, 0.5, 3.6), bevel=0)
    if hull_edge is not None:
        side = 1 if x > 0 else -1
        inner, outer = side * hull_edge, x - side * (r - 0.3)
        for dz in (-3.6, 3.6):
            box("Hauban" + S, DKWOOD, ((inner + outer) / 2, y - 1.6, z + dz), (abs(outer - inner), 0.9, 0.9), bevel=0.12)
            box("HaubanBague" + S, BRASS, (outer + side * 0.3, y - 1.6, z + dz), (0.5, 1.1, 1.1), bevel=0.1)
            beam("Cordage" + S, ROPE, (inner, 2.0, z + dz), (outer, y + r * 0.55, z + dz), 0.16, 0.16, bevel=0)


def cabin(zB):
    """Cabine de poupe : socle de bois, murs creme a colombages, toit rouge a deux pans (faitage selon X), facade (+Z,
    vers la camera) avec porte, enseigne doree, fenetres a volets et jardinieres ; cheminee en pierre."""
    hz = zB - 7
    box("Socle", DKWOOD, (0, 0.28, hz), (17.0, 0.56, 9.0), bevel=0.12)
    box("Maison", WALL, (0, 3.2, hz), (16, 5.3, 8), bevel=0.2)
    # colombages : poteaux d'angle, sabliere, montants de facade et croix de Saint-Andre sur les pignons
    for sx in (-1, 1):
        for sz in (-1, 1):
            box("Colombage", TIMBER, (sx * 7.85, 3.2, hz + sz * 3.85), (0.55, 5.3, 0.55), bevel=0.1)
    for sz in (-1, 1):
        box("Colombage", TIMBER, (0, 5.75, hz + sz * 4.05), (16.2, 0.4, 0.22), bevel=0.06)
        box("Colombage", TIMBER, (0, 2.45, hz + sz * 4.05), (16.2, 0.3, 0.2), bevel=0.05)
        for x in (-2.55, 2.55):
            box("Colombage", TIMBER, (x, 3.2, hz + sz * 4.05), (0.32, 5.3, 0.2), bevel=0.05)
    for sx in (-1, 1):
        box("Colombage", TIMBER, (sx * 8.05, 5.75, hz), (0.22, 0.4, 8.2), bevel=0.06)
        for d in (-1, 1):
            beam("Colombage", TIMBER, (sx * 8.06, 0.8, hz - d * 3.3), (sx * 8.06, 5.5, hz + d * 3.3), 0.2, 0.3, bevel=0)
    # toit a deux pans (pente vers +Z et -Z), rives et faitage sombres
    ang = math.radians(33)
    half = 4.0 + 0.9
    ln = half / math.cos(ang)
    rise = half * math.tan(ang)
    for sz in (-1, 1):
        cz = hz + sz * half / 2
        box("Toit", ROOF, (0, 5.95 + rise / 2, cz), (17.6, 0.45, ln), bevel=0.12, rot_x=-sz * ang)
        # tuiles : rangs en relief
        for k in range(1, 4):
            f = k / 4
            box("Tuile", ROOF_D, (0, 5.95 + rise * (1 - f) + 0.25, hz + sz * half * f), (17.7, 0.14, 0.18), bevel=0, rot_x=-sz * ang)
    box("Faitage", ROOF_D, (0, 5.95 + rise + 0.1, hz), (17.9, 0.5, 0.75), bevel=0.12)
    for sx in (-1, 1):
        wedge("Pignon", WALL, (sx * 7.9, 5.95 + rise / 2 - 0.05, hz), (7.9, rise, 0.3), rot_y=math.pi / 2)
    # facade (+Z) : porte, cadre, marche, enseigne a etoile
    fz = hz + 4.0
    box("Porte", DOOR, (0, 2.2, fz + 0.06), (2.4, 3.6, 0.25), bevel=0.06)
    box("Cadre", TIMBER, (0, 4.15, fz + 0.12), (3.2, 0.4, 0.3), bevel=0.05)
    box("Poignee", GOLD, (0.75, 2.1, fz + 0.24), (0.25, 0.25, 0.2), bevel=0)
    box("Marche", DKWOOD, (0, 0.3, fz + 0.9), (3.8, 0.6, 1.5), bevel=0.12)
    box("Enseigne", WOOD, (0, 7.0, fz + 0.75), (4.6, 1.3, 0.3), bevel=0.1, rot_x=-0.25)
    box("EnseigneBord", GOLD, (0, 7.0, fz + 0.68), (4.9, 1.55, 0.18), bevel=0.06, rot_x=-0.25)
    star("Etoile", GOLD, (0, 7.05, fz + 0.98), 0.5, 0.2)
    for side in (-1, 1):
        for wz, nz in ((fz, 1), (hz - 4.0, -1)):
            wx = side * 5.2
            box("CadreFenetre", WHITE, (wx, 3.7, wz + nz * 0.08), (2.7, 2.2, 0.22), bevel=0.06)
            box("Fenetre", GLASS, (wx, 3.75, wz + nz * 0.16), (2.1, 1.6, 0.2), bevel=0.03)
            box("Croisee", WHITE, (wx, 3.75, wz + nz * 0.24), (0.16, 1.6, 0.1), bevel=0)
            box("Volet", NAVY, (wx - 1.7, 3.7, wz + nz * 0.1), (0.6, 2.1, 0.2), bevel=0.04)
            box("Volet", NAVY, (wx + 1.7, 3.7, wz + nz * 0.1), (0.6, 2.1, 0.2), bevel=0.04)
            box("Jardiniere", DKWOOD, (wx, 2.45, wz + nz * 0.45), (2.6, 0.55, 0.6), bevel=0.08)
            for k in range(4):
                box("Fleur", FLOWER if k % 2 == 0 else "F5C446", (wx - 0.9 + k * 0.6, 2.85, wz + nz * 0.45), (0.38, 0.38, 0.38), bevel=0.1)
            box("Feuille", LEAFC, (wx, 2.75, wz + nz * 0.45), (2.4, 0.22, 0.45), bevel=0.05)
        box("CadreFenetre", WHITE, (side * 8.0, 3.7, hz), (0.22, 2.2, 2.7), bevel=0.06)
        box("Fenetre", GLASS, (side * 8.08, 3.75, hz), (0.2, 1.6, 2.1), bevel=0.03)
        # lanternes de part et d'autre de la porte
        box("Lanterne", GOLD, (side * 2.0, 3.6, fz + 0.4), (0.55, 0.8, 0.55), bevel=0.12)
        box("LanterneToit", DARK, (side * 2.0, 4.1, fz + 0.4), (0.75, 0.22, 0.75), bevel=0.05)
    box("Cheminee", STONE, (4.6, 8.8, hz - 1.6), (1.5, 3.0, 1.5), bevel=0.15)
    box("CheminChapeau", DARK, (4.6, 10.4, hz - 1.6), (1.9, 0.4, 1.9), bevel=0.08)
    return hz


def stern_mast(zB, hz):
    """Mat de poupe (entre la facade de la cabine et la rambarde) : vergue, voile carree creme a bande rouge, hune,
    flamme ; haubans et guirlandes de fanions vers les coins de poupe."""
    mz = zB - 0.85
    prism("Mat", RAILWOOD, (0, 0, mz), (0, 17.0, mz), 0.38, 0.3, sides=8)
    prism("Hune", WOOD, (0, 14.9, mz), (0, 15.35, mz), 1.25, sides=8)
    prism("HuneBord", GOLD, (0, 15.35, mz), (0, 15.6, mz), 1.3, sides=8)
    ball("PommeauMat", GOLD, (0, 17.25, mz), 0.42, seg=8, rings=5)
    wedge("Flamme", RED, (0, 16.2, mz - 1.6), (0.12, 1.2, 2.8), slope="flag", rot_y=math.pi / 2)
    box("Vergue", RAILWOOD, (0, 13.9, mz - 0.45), (11.6, 0.34, 0.34), bevel=0.06)
    box("Vergue", RAILWOOD, (0, 9.4, mz - 0.45), (10.2, 0.3, 0.3), bevel=0.06)
    # voile bombee (3 lés inclines), bande rouge
    for k, (dx, dz, rot) in enumerate(((-3.6, -0.75, -0.16), (0, -1.0, 0), (3.6, -0.75, 0.16))):
        box("Voile", SAIL, (dx, 11.65, mz + dz), (3.75, 4.3, 0.16), bevel=0.04, rot_y=rot)
        box("VoileBande", RED, (dx, 11.65, mz + dz - 0.05), (3.76, 0.8, 0.14), bevel=0, rot_y=rot)
    top = Vector((0, 14.8, mz))
    for sx in (-1, 1):
        for cz in (zB - 0.6, hz - 5.5):
            p1 = Vector((sx * (HALF_X - 1.2), 2.2, cz))
            beam("CordageMat", ROPE, tuple(top), tuple(p1), 0.13, 0.13, bevel=0)
    # guirlandes de fanions vers les coins avant de la cabine
    for sx in (-1, 1):
        p0, p1 = Vector((0, 13.6, mz)), Vector((sx * (HALF_X - 1.2), 2.2, hz - 5.5))
        d = p1 - p0
        yaw = math.atan2(d.x, d.z)
        for k in range(1, 9):
            t = k / 9
            p = p0 + d * t
            sag = math.sin(t * math.pi) * 0.5
            wedge("Fanion", PENNANTS[k % len(PENNANTS)], (p.x, p.y - 0.55 - sag, p.z), (0.9, 1.0, 0.08), slope="flag", rot_y=yaw + math.pi / 2)


def prow_ornaments(zF):
    """Proue ouvragee : etrave, volute doree sur la pointe, ecusson, beaupre et sa flamme, lanternes, ancres."""
    tip = zF - PROW_LEN
    beam("Etrave", GUNWALE, (0, -9.0, tip + 3.2), (0, 0.4, tip - 0.6), 0.9, 0.9, bevel=0.15)
    # volute doree (crosse) qui s'enroule vers le haut a la pointe
    pts = [(0.0, -0.2, tip - 0.4), (0, 0.9, tip - 0.9), (0, 1.9, tip - 0.8), (0, 2.5, tip - 0.2), (0, 2.4, tip + 0.5), (0, 1.8, tip + 0.8)]
    for a, b in zip(pts, pts[1:]):
        beam("Volute", GOLD, a, b, 0.75, 0.6, bevel=0.15)
    ball("Volute", GOLD, pts[-1], 0.45, seg=8, rings=5)
    # ecusson rouge a etoile doree sur le dessus de la proue (vu de la camera)
    prism("Ecusson", GOLD, (0, 0.0, tip + 1.7), (0, 0.32, tip + 1.7), 1.25, sides=6)
    prism("EcussonFond", RED, (0, 0.3, tip + 1.7), (0, 0.42, tip + 1.7), 1.0, sides=6)
    # beaupre (vers l'avant et le haut), bague doree, flamme
    b0, b1 = (0, 0.6, tip + 3.0), (0, 3.4, zF - 21.1)
    beam("Beaupre", RAILWOOD, b0, b1, 0.55, 0.55, bevel=0.1)
    prism("BeaupreBague", GOLD, (0, 3.2, zF - 20.3), (0, 3.46, zF - 20.9), 0.42, sides=8)
    beam("CordageProue", ROPE, (0, 3.3, zF - 20.8), (0, -3.0, tip + 0.6), 0.12, 0.12, bevel=0)
    for side in (-1, 1):
        beam("CordageProue", ROPE, (0, 3.3, zF - 20.8), (side * prow_half(0.62, HALF_X), 2.1, zF - PROW_LEN * 0.62), 0.12, 0.12, bevel=0)
    # lanternes sur poteau aux epaules de la proue
    for side in (-1, 1):
        x, z = side * 21.5, zF - 7.5
        box("Lampadaire", DKWOOD, (x, 1.8, z), (0.38, 3.6, 0.38), bevel=0.05)
        box("LanterneProue", GOLD, (x, 3.95, z), (0.85, 0.95, 0.85), bevel=0.15)
        box("LanterneToitProue", DARK, (x, 4.6, z), (1.05, 0.3, 1.05), bevel=0.05)
        anchor(side * (HALF_X + 0.85), zF - 2.2, side)


def boat(rows, pens_preview=True):
    zF, zB, L, cz = deck(rows)
    W = HALF_X
    hull_layers(zF, zB)
    deck_planks(zF, zB, rows)
    rail_loop(zF, zB)
    # hublots cerclés de laiton sur les flancs droits
    n = max(2, int((L - 10) // 8.5))
    for k in range(n):
        z = zF + 5 + k * (L - 10) / (n - 1)
        for side in (-1, 1):
            porthole(side * (W + 0.5), -3.45, z, side)
    prow_ornaments(zF)
    # bouees rouge et blanc accrochees a l'exterieur de la rambarde
    nb = max(1, int(L // 26))
    for k in range(nb):
        z = zF + (k + 0.5) * L / nb
        for side in (-1, 1):
            x = side * (W + 0.95)
            torus("Bouee", WHITE, (x, 1.25, z), 0.95, 0.3, axis="x")
            for j in range(4):
                a = j * math.pi / 2 + math.pi / 4
                box("BoueeBande", RED, (x, 1.25 + math.sin(a) * 0.95, z + math.cos(a) * 0.95), (0.7, 0.46, 0.46), bevel=0.05, rot_x=a)
    # plateau tournant du canon de depart (ZooDeck.deck().CannonZ = zF - 11), anneau bleu nuit et bord dore
    cz_cannon = zF - 11
    prism("Plateau", WOOD, (0, 0, cz_cannon), (0, 0.4, cz_cannon), 5.3, sides=16)
    prism("PlateauAnneau", NAVY, (0, 0, cz_cannon), (0, 0.34, cz_cannon), 5.75, sides=16)
    prism("PlateauBord", GOLD, (0, 0, cz_cannon), (0, 0.24, cz_cannon), 6.05, sides=16)
    for bx, bz, by in ((-7.8, -12.2, 0.55), (-6.8, -12.2, 0.55), (-7.3, -13.05, 0.55), (-7.3, -12.5, 1.35)):
        ball("Boulet", DARK, (bx, by, zF + bz + 2.0), 0.55, seg=8, rings=6)
    torus("RouleauCorde", ROPE, (7.6, 0.25, zF - 9.5), 1.0, 0.3, axis="y")
    torus("RouleauCorde", ROPE, (7.6, 0.6, zF - 9.5), 0.75, 0.28, axis="y")
    hz = cabin(zB)
    stern_mast(zB, hz)
    # caisses, tonneaux, foin et cordages pres de la cabine (hors des places des visiteurs et du decor du pont)
    for side in (-1, 1):
        box("Caisse", WOOD, (side * 10.6, 0.9, hz + 1.2), (1.8, 1.8, 1.8), bevel=0.15)
        box("Caisse", WOOD, (side * 10.9, 2.5, hz + 1.4), (1.4, 1.4, 1.4), bevel=0.12)
        box("CaisseBande", DKWOOD, (side * 10.6, 0.9, hz + 1.2), (1.9, 0.3, 1.9), bevel=0.05)
        prism("Tonneau", DKWOOD, (side * 12.6, 0, hz - 1.4), (side * 12.6, 1.8, hz - 1.4), 0.8, sides=8)
        prism("TonneauCercle", GOLD, (side * 12.6, 0.5, hz - 1.4), (side * 12.6, 0.7, hz - 1.4), 0.84, sides=8)
        prism("TonneauCercle", GOLD, (side * 12.6, 1.2, hz - 1.4), (side * 12.6, 1.4, hz - 1.4), 0.84, sides=8)
        box("Foin", "ECCE6C", (side * 10.4, 0.6, hz - 2.6), (2.0, 1.2, 1.3), bevel=0.15)
        torus("RouleauCorde", ROPE, (side * 12.4, 0.25, hz + 2.6), 0.9, 0.28, axis="y")
    # dirigeables sur les flancs (ZooDeck.blimpsPerSide)
    per = blimps_per_side(L)
    for side, letter in ((-1, "G"), (1, "D")):
        for k in range(1, per + 1):
            z = zF + L * (k - 0.5) / per
            blimp("%s%d" % (letter, k), side * 40.5, 3, z, hull_edge=W + 0.6, length=20, r=6)
    if pens_preview:
        preview_pens(rows)
    return zF, zB, L


def preview_pens(rows):
    """Enclos factices (PV_) pour juger le bateau en contexte : jamais exportes."""
    grounds = ["CABE7A", "7AAE64", "C4D2DC", "B4A4C8", "92C8D0", "CABE7A"]
    leaf = ["9CB656", "549652", "70A080", "A4C070", "6EAA8C", "9CB656"]
    i = 0
    for r in range(rows):
        for x in COLS:
            z = r * PITCH
            g = grounds[i % len(grounds)]
            box(PREVIEW_PREFIX + "Sol", g, (x, 0.3, z), (PEN, 0.6, PEN), bevel=0.05)
            for zz in (-7.5, 7.5):
                box(PREVIEW_PREFIX + "Cloture", "9C704A", (x, 2.0, z + zz), (PEN + 0.4, 0.4, 0.4), bevel=0)
            for xx in (-7.5, 7.5):
                box(PREVIEW_PREFIX + "Cloture", "9C704A", (x + xx, 2.0, z), (0.4, 0.4, PEN + 0.4), bevel=0)
            box(PREVIEW_PREFIX + "Tronc", "7C5A3E", (x + 5.2, 1.8, z - 5.2), (0.8, 2.4, 0.8), bevel=0)
            box(PREVIEW_PREFIX + "Feuilles", leaf[i % len(leaf)], (x + 5.2, 4.1, z - 5.2), (3, 2.2, 3), bevel=0.1)
            if i % 2 == 0:
                box(PREVIEW_PREFIX + "Abri", "F0E8D6", (x - 3.6, 2.3, z - 5.2), (6, 3.4, 3.6), bevel=0.1)
                box(PREVIEW_PREFIX + "AbriToit", "3A3C4C", (x - 3.6, 4.4, z - 5.2), (7, 0.8, 4.6), bevel=0.1)
            i += 1


# CANON DE DEPART --------------------------------------------------------------------------------------------------------
# Meme geometrie que ZooDeck.cannonPlan : pivot du tube a (0, 3, 0), tube incline de 28 degres vers -Z (vers la piste).
PITCH_DEG = 28


def cannon():
    """Canon de depart V6 (retours v98 S14 : plus grand, plus lisible) : tube en laiton (bagues bronze, bouche evasee,
    culasse a bouton), affut en bois rouge-brun a ferrures, grandes roues a rayons, meche rouge et etincelle. Le tourillon
    reste a (0, 3, 0) et la bouche a ZooDeck.CannonMuzzle (7) studs le long de l'axe (LaunchSeq / LaunchCannon)."""
    a = math.radians(PITCH_DEG)
    d = Vector((0, math.sin(a), -math.cos(a)))
    pv = Vector((0, 3.0, 0))

    def along(k, up=0.0):
        p = pv + d * k
        return (p.x, p.y + up, p.z)

    CARR, TRIM, BRZ, BR = "9C4E30", "F2C648", "A8742A", "D9A33A"
    # affut : semelle, fleche vers l'arriere posee sur le pont, flasques en gradins, entretoises
    box("Affut", CARR, (0, 0.5, 0.6), (4.4, 1.0, 6.4), bevel=0.15)
    box("Affut", CARR, (0, 0.45, 4.3), (2.4, 0.9, 2.6), bevel=0.15)
    for sx in (-1, 1):
        box("Affut", CARR, (sx * 1.95, 1.95, 0.3), (0.7, 2.3, 4.2), bevel=0.12, rot_x=0.18)
        box("Affut", CARR, (sx * 1.95, 1.55, 2.6), (0.7, 1.4, 2.0), bevel=0.12)
        box("AffutBord", TRIM, (sx * 2.33, 2.95, -0.2), (0.12, 0.35, 3.0), bevel=0.03, rot_x=0.18)
        box("Ferrure", DARK, (sx * 2.34, 1.9, -1.2), (0.12, 2.0, 0.4), bevel=0.02, rot_x=0.18)
        box("Ferrure", DARK, (sx * 2.34, 1.6, 1.6), (0.12, 1.7, 0.4), bevel=0.02)
        box("Ferrure", DARK, (sx * 2.34, 3.0, 0.0), (0.14, 0.7, 0.9), bevel=0.04)  # sus-bande du tourillon
    box("Ferrure", DARK, (0, 2.2, -0.7), (6.6, 0.42, 0.42), bevel=0.05)  # essieu
    box("AffutBord", TRIM, (0, 1.02, 3.0), (4.5, 0.12, 0.3), bevel=0.02)
    # roues : jante bois, bandage fer, 6 rayons, moyeu laiton
    for sx in (-1, 1):
        x = sx * 3.05
        prism("Roue", "A8784C", (x - 0.4, 2.2, -0.7), (x + 0.4, 2.2, -0.7), 2.0, sides=14)
        prism("Ferrure", DARK, (x - 0.28, 2.2, -0.7), (x + 0.28, 2.2, -0.7), 2.2, sides=14)
        prism("Roue", "6E4A32", (x + sx * 0.36, 2.2, -0.7), (x + sx * 0.46, 2.2, -0.7), 1.45, sides=14)
        for k in range(3):
            box("Rayon", "A8784C", (x + sx * 0.44, 2.2, -0.7), (0.16, 3.1, 0.34), bevel=0, rot_x=k * math.pi / 3)
        prism("Moyeu", BR, (x + sx * 0.4, 2.2, -0.7), (x + sx * 0.78, 2.2, -0.7), 0.5, sides=8)
    # tube en laiton : culasse, renfort, volee, bourrelet et bouche evasee
    prism("Tube", BR, along(-2.6), along(1.2), 1.75, 1.6, sides=14, bevel=0.06)
    prism("Tube", BR, along(1.2), along(5.6), 1.48, 1.36, sides=14, bevel=0.06)
    prism("Tube", BR, along(5.6), along(6.6), 1.4, 1.62, sides=14, bevel=0.06)
    prism("Tube", BR, along(6.6), along(7.05), 1.9, 1.9, sides=14, bevel=0.06)
    ball("Tube", BR, along(-2.6), 1.6, seg=14, rings=8)
    prism("Tube", BR, along(-3.9), along(-4.3), 0.3, 0.3, sides=8)
    ball("Tube", BR, along(-4.45), 0.55, seg=8, rings=6)
    prism("TubeAme", "1A1C24", along(6.9), along(7.08), 1.25, sides=14)
    for k, r in ((-2.4, 1.86), (-0.2, 1.8), (1.2, 1.66), (3.6, 1.52), (5.5, 1.5)):
        prism("Bague", BRZ, along(k - 0.2), along(k + 0.2), r, sides=14)
    prism("Ferrure", DARK, (-2.25, 3.0, 0), (2.25, 3.0, 0), 0.42, sides=8)  # tourillons
    prism("Meche", FUSE, along(-2.0, 1.55), along(-2.3, 2.45), 0.18, sides=6)
    ball("MecheBout", "F5C446", along(-2.35, 2.6), 0.3, seg=6, rings=4)


# CIEL : NUAGES VOXEL ET DIRIGEABLES LOINTAINS ---------------------------------------------------------------------------

CLOUDS = {
    # (x, z, largeur x, profondeur z, hauteur) des blocs empiles en gradins, en studs ; dessous plat a y = 0
    "cloud_a": [(0, 0, 20, 10, 2.5), (-4, 0, 9, 8, 5.5), (4, 1, 8, 7, 4.5), (-3, 0.5, 5, 5, 7.5), (9, -1, 4, 4, 3.5)],
    "cloud_b": [(0, 0, 26, 9, 2.5), (-7, 0, 8, 7, 5), (1, 0.5, 9, 7, 6.5), (9, -0.5, 7, 6, 4.5), (0, 0.5, 5, 5, 8.5), (-12, 1, 4, 4, 3.5)],
    "cloud_c": [(0, 0, 14, 14, 2.5), (0, 0, 10, 10, 5), (-1, 1, 6, 6, 7.5), (4, -4, 4, 4, 4)],
    "cloud_d": [(0, 0, 22, 6, 2), (-6, 0, 7, 5, 3.8), (4, 0.5, 6, 5, 4.6), (11, 1, 4, 4, 3), (-13, -0.5, 3, 3, 2.6)],
}


def cloud(spec):
    for x, z, w, dpt, h in spec:
        box("Nuage", "FCFCFF", (x, h / 2 + 0.6, z), (w, h, dpt), bevel=0.6)
    xs = [x - w / 2 for x, z, w, dpt, h in spec] + [x + w / 2 for x, z, w, dpt, h in spec]
    zs = [z - dpt / 2 for x, z, w, dpt, h in spec] + [z + dpt / 2 for x, z, w, dpt, h in spec]
    # dessous legerement bleute (ombre propre), un peu en retrait
    for x, z, w, dpt, h in spec[:2]:
        box("NuageDessous", "DCE6F6", (x, 0.35, z), (w - 0.6, 0.7, dpt - 0.6), bevel=0.25)


def far_blimp(kind):
    if kind == "farship_a":  # creme classique a bandes brunes, nacelle
        blimp("A", 0, 6.8, 0, length=12, r=4, gondola=True, detail=False)
    elif kind == "farship_b":  # rayé bleu pastel, empennage rouge
        blimp("B", 0, 6.8, 0, length=13, r=4, body="9CC2EC", band=WHITE, cap="E8ECF4", fin="E65A50", gondola=True, detail=False)
        box("Bande", "E65A50", (0, 6.8 - 3.9, 0), (1.2, 0.5, 7.0), bevel=0.1)
    else:  # petit dirigeable rond rose a bandes dorees
        blimp("C", 0, 6.0, 0, length=7, r=4.2, body="F2A6B8", band=GOLD, cap="F7F6F0", fin="B068DE", gondola=True, detail=False)


# PRODUCTION -------------------------------------------------------------------------------------------------------------

MANIFEST = {}
STAGES = {"boat_s1": 2, "boat_s2": 5, "boat_s3": 8}


def blocker_check(name):
    """Garde-fou camera du zoo : aucune piece (apres fusion) dont la boite contient l'axe du pont a 4 studs (point vise
    par HubCamera) sur la longueur des parcelles ; sinon le client la rendrait translucide (fadeBlockers)."""
    for o in export_objects():
        pts = [o.matrix_world @ Vector(c) for c in o.bound_box]
        x0, x1 = min(p.x for p in pts) / K, max(p.x for p in pts) / K
        z0, z1 = min(p.y for p in pts) / K, max(p.y for p in pts) / K
        y0, y1 = min(p.z for p in pts) / K, max(p.z for p in pts) / K
        if x0 < 0 < x1 and y0 < 4 < y1 and z1 > -7.5 and z0 < 7.5:
            print("ATTENTION bloqueur camera :", name, o.name, round(y0, 1), round(y1, 1), round(z0, 1), round(z1, 1))


def produce(name, build, views, extra=None):
    if ONLY and name not in ONLY:
        return
    reset()
    info = build() or {}
    merge_by_name()
    if name.startswith("boat_"):
        blocker_check(name)
    m = export_fbx(os.path.join(OUT, name + ".fbx"))
    m.update(info)
    if extra:
        m.update(extra)
    MANIFEST[name] = m
    if PREVIEW:
        render_views(os.path.join(PREVIEW, name), views(m))
    print(name, m["parts"], m["tris"], m["min"], m["max"], "maxPartTris", m["maxPartTris"])


def boat_views(rows):
    zF, zB, L, cz = deck(rows)

    def v(m):
        span = max(L + 30, 95)
        return [
            ("jeu", (0.15, 1.25, 1.0), span * 1.05, (0, 0, cz - 4)),
            ("proue", (-1.0, 0.65, -1.05), span * 1.0, (0, -2, cz - 6)),
            ("dessus", (0.0, 1.0, 0.0001), span * 1.05, (0, 0, cz - 9)),
            ("profil", (1.0, 0.12, 0.0), span * 1.05, (0, 0, cz - 9)),
        ]

    return v


for name, rows in STAGES.items():

    def build(rows=rows):
        zF, zB, L = boat(rows)
        return {"rows": rows, "deckLength": L, "zFront": zF, "zBack": zB, "studsPerM": STUDS_PER_M}

    produce(name, build, boat_views(rows))


def cannon_views(m):
    return [
        ("3q", (1.0, 0.7, -1.0), 14, (0, 2.6, 0)),
        ("profil", (1.0, 0.1, 0.0), 14, (0, 2.6, 0)),
        ("arriere", (-0.6, 0.9, 1.0), 14, (0, 2.6, 0)),
    ]


produce("launch_cannon", lambda: (cannon(), {"pitch": PITCH_DEG, "studsPerM": STUDS_PER_M})[1], cannon_views)

for name, spec in CLOUDS.items():
    produce(
        name,
        lambda spec=spec: (cloud(spec), {"studsPerM": STUDS_PER_M})[1],
        lambda m: [("3q", (1, 0.8, 1.2), 32, (0, 3, 0)), ("dessus", (0, 1, 0.0001), 32, (0, 3, 0))],
    )

for name in ("farship_a", "farship_b", "farship_c"):
    produce(
        name,
        lambda name=name: (far_blimp(name), {"studsPerM": STUDS_PER_M})[1],
        lambda m: [("3q", (1, 0.6, -0.9), 26, (0, 6, 0)), ("profil", (1, 0.05, 0), 26, (0, 6, 0))],
    )

# ILOTS FLOTTANTS DE L'ARRIERE-PLAN (retours v98 S14 : « ilots de fond simplistes ») -------------------------------------
# Un ilot par tuile du biome (cles de Assets.Tiles : sand, grass, ice, water) : dessus irregulier avec coulure, couche de
# terre, roche en gradins effiles vers une pointe, stalactites, decor du pourtour (le centre, rayon < 5 studs, reste libre
# pour le batiment). Studs : emprise ~16, dessus a ISLET_TOP au-dessus du bas ; le jeu le ramene a ZooDeck.IsletSpan.
ISLET_TOP = 11.2
ISLETS = {
    # top, coulure, terre, roche, roche sombre, decor
    "islet_sand": ("E3C27A", "C9A25E", "B9824E", "C2653D", "A34F2E", "cactus"),
    "islet_grass": ("7DBA4A", "5E9A3A", "9A6440", "9C9DA6", "7B7C87", "bush"),
    "islet_ice": ("F4F8FC", "CFE6F4", "A9D8F0", "8FB4D2", "6F94B8", "pine"),
    "islet_water": ("86BF55", "5E9A3A", "9A6440", "9C9DA6", "7B7C87", "falls"),
}


def blob(rng, r, n=11, jit=0.09):
    out = []
    for k in range(n):
        a = 2 * math.pi * k / n
        rr = r * (1 + rng.uniform(-jit, jit))
        out.append((math.cos(a) * rr, math.sin(a) * rr))
    return out


def islet(key):
    import random as _r

    top, drip, dirt, rock, rockd, deco = ISLETS[key]
    rng = _r.Random(sum(map(ord, key)))
    T = ISLET_TOP
    slab("Dessus", top, blob(rng, 8.0, jit=0.06), T - 0.8, T, bevel=0.25)
    # coulure : languettes du dessus qui debordent sur la terre
    for k in range(7):
        a = 2 * math.pi * k / 7 + rng.uniform(-0.2, 0.2)
        w = rng.uniform(1.4, 2.6)
        h = rng.uniform(0.6, 1.3)
        box("Coulure", drip, (math.cos(a) * 7.75, T - 0.8 - h / 2 + 0.1, math.sin(a) * 7.75), (w, h, 0.5), bevel=0.15, rot_y=math.pi / 2 - a)
    slab("Terre", dirt, blob(rng, 7.7, jit=0.05), T - 2.4, T - 0.8)
    light = "%02X%02X%02X" % tuple(min(255, int(int(top[i : i + 2], 16) * 1.1)) for i in (0, 2, 4))
    for k in range(6):
        a = 2 * math.pi * k / 6 + rng.uniform(-0.3, 0.3)
        rr = rng.uniform(1.5, 6.0)
        w = rng.uniform(1.0, 2.0)
        box("Tache", light, (math.cos(a) * rr, T + 0.02, math.sin(a) * rr), (w, 0.08, w * 0.7), bevel=0, rot_y=a)
    slab("Roche", rock, blob(rng, 7.0, jit=0.1), T - 5.0, T - 2.4, bevel=0.3)
    slab("RocheSombre", rockd, blob(rng, 5.3, jit=0.12), T - 7.6, T - 5.0, bevel=0.3)
    slab("Roche", rock, blob(rng, 3.4, jit=0.14), T - 9.6, T - 7.6, bevel=0.25)
    prism("RocheSombre", rockd, (0, T - 9.6, 0), (0.3, 0.0, -0.2), 1.9, 0.25, sides=6)
    for k in range(5):
        a = 2 * math.pi * k / 5 + 0.4
        rr = rng.uniform(4.0, 5.6)
        x, z = math.cos(a) * rr, math.sin(a) * rr
        y0 = T - 5.0 if rr > 4.6 else T - 7.6
        prism("RocheSombre", rockd, (x, y0, z), (x * 0.9, y0 - rng.uniform(1.6, 2.8), z * 0.9), 0.9, 0.15, sides=5)
    # blocs saillants sur les flancs
    for k in range(4):
        a = 2 * math.pi * k / 4 + 0.9
        box("Roche", rock, (math.cos(a) * 6.9, T - 3.6, math.sin(a) * 6.9), (2.2, 1.6, 1.8), bevel=0.3, rot_y=a)
    # decor du pourtour (rayon >= 5,6 : le centre reste libre pour le batiment)
    spots = [(math.cos(a) * 6.5, math.sin(a) * 6.5) for a in (0.5, 1.6, 2.8, 3.9, 5.1)]
    for i, (x, z) in enumerate(spots):
        if i % 2 == 0:
            box("Roche", rock, (x, T + 0.35, z), (1.2, 0.7, 1.0), bevel=0.3, rot_y=i)
        elif deco == "cactus":
            box("Plante", "5FA845", (x, T + 1.3, z), (0.6, 2.6, 0.6), bevel=0.2)
            box("Plante", "5FA845", (x + 0.55, T + 1.5, z), (0.5, 0.4, 0.4), bevel=0.1)
            box("Plante", "5FA845", (x + 0.75, T + 2.0, z), (0.4, 1.0, 0.4), bevel=0.15)
        elif deco == "pine":
            prism("Plante", "3F7D47", (x, T, z), (x, T + 2.6, z), 1.1, 0.1, sides=6)
            prism("Neige", "F4F8FC", (x, T + 1.6, z), (x, T + 2.7, z), 0.6, 0.05, sides=6)
        else:
            box("Plante", "74B545", (x, T + 0.7, z), (1.6, 1.4, 1.5), bevel=0.4)
            box("Plante", "74B545", (x + 0.3, T + 1.4, z - 0.2), (1.0, 0.8, 1.0), bevel=0.4)
    if deco in ("bush", "falls"):
        # lianes qui pendent sur les flancs
        for k in range(5):
            a = 2 * math.pi * k / 5 + 0.15
            x, z = math.cos(a) * 7.8, math.sin(a) * 7.8
            box("Coulure", drip, (x, T - 2.2, z), (0.35, rng.uniform(2.4, 3.8), 0.35), bevel=0.1)
    if deco == "falls":
        # source au bord et cascade le long du flanc (cote camera, +Z), vasque bleue
        slab("Eau", "3FA6DA", [(x + 2.4, z + 5.2) for x, z in blob(rng, 1.3, n=8, jit=0.1)], T - 0.1, T + 0.08)
        box("Eau", "3FA6DA", (0.9, T + 0.0, 6.6), (1.1, 0.14, 2.6), bevel=0.05, rot_y=-0.5)
        box("Eau", "3FA6DA", (0, T - 1.5, 7.85), (1.3, 1.9, 0.4), bevel=0.15)
        box("Eau", "3FA6DA", (0, T - 3.75, 7.2), (1.2, 2.9, 0.4), bevel=0.15)
        box("Eau", "3FA6DA", (0, T - 6.3, 5.55), (1.1, 2.6, 0.4), bevel=0.15)


for name in ISLETS:
    produce(
        name,
        lambda name=name: (islet(name), {"studsPerM": STUDS_PER_M, "isletTop": ISLET_TOP / STUDS_PER_M})[1],
        lambda m: [("3q", (1, 0.7, 1.1), 26, (0, 6, 0)), ("profil", (1, 0.12, 0.0001), 26, (0, 6, 0))],
    )

p = os.path.join(OUT, "manifest_bateau.json")
old = json.load(open(p)) if os.path.exists(p) else {}
old.update(MANIFEST)
json.dump(old, open(p, "w"), indent=1, sort_keys=True)
print("manifest", p, len(old))
