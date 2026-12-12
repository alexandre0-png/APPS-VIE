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

# Palette (ZooDeck.Colors, DA V2 pastel)
DECK = "E4CCA0"
SEAM = "CFB487"
LANE = "F0DDB4"
BAND = "5C649C"
HULL2 = "7680B6"
HULL3 = "929CCB"
KEEL = "656DA4"
WHITE = "F7F6F0"
WOOD = "9C704A"
DKWOOD = "6E4A32"
GOLD = "F2C648"
WALL = "F0E8D6"
ROOF = "3A3C4C"
DOOR = "684C3C"
GLASS = "A0D0EC"
BLIMP = "F2E6AC"
BBAND = "845E42"
CAP = "9698A6"
BLADE = "ECE4CC"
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


def deck(rows):
    zF = -PEN / 2 - FRONT_PAD
    zB = (rows - 1) * PITCH + PEN / 2 + STERN_PAD
    return zF, zB, zB - zF, (zF + zB) / 2


def blimps_per_side(L):
    return max(1, min(3, math.ceil(L / 55)))


# BATEAU -----------------------------------------------------------------------------------------------------------------


def rail_run(x0, z0, x1, z1, y=0.0, wall_h=1.0):
    """Rambarde blanche crenelee (muret + merlons tous les 2,8 studs) entre deux points du pont (horizontale)."""
    dx, dz = x1 - x0, z1 - z0
    ln = math.hypot(dx, dz)
    if ln < 0.3:
        return
    yaw = math.atan2(dx, dz)
    cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
    box("Rambarde", WHITE, (cx, y + wall_h / 2, cz), (0.9, wall_h, ln), bevel=0.15, rot_y=yaw)
    n = max(1, int(ln // 2.8))
    for k in range(n):
        t = (k + 0.5) / n
        box("Rambarde", WHITE, (x0 + dx * t, y + wall_h + 0.42, z0 + dz * t), (1.15, 0.85, 1.35), bevel=0.18, rot_y=yaw)


def porthole(x, y, z, side):
    prism("Hublot", WALL, (x, y, z), (x + side * 0.35, y, z), 0.95, sides=10)
    prism("Vitre", GLASS, (x + side * 0.2, y, z), (x + side * 0.45, y, z), 0.62, sides=10)


def blimp(tag, x, y, z, hull_edge=None, length=16.0, r=5.0, body=BLIMP, band=BBAND, cap=CAP, fin=BBAND, gondola=False):
    """Dirigeable octogonal le long de z (nez vers -Z) ; helice a l'arriere (+Z), pieces Helice_<tag> separees."""
    h = length / 2
    prism("Ballon", body, (x, y, z - h), (x, y, z + h), r, sides=8, bevel=0.25)
    for dz in (-h * 0.55, h * 0.55):
        prism("Sangle", band, (x, y, z + dz - 0.6), (x, y, z + dz + 0.6), r * 1.07, sides=8, bevel=0.15)
    prism("Nez", cap, (x, y, z - h), (x, y, z - h - 2.6), r * 0.98, r * 0.52, sides=8, bevel=0.2)
    prism("Nez", cap, (x, y, z - h - 2.6), (x, y, z - h - 3.2), r * 0.52, r * 0.3, sides=8)
    prism("Queue", cap, (x, y, z + h), (x, y, z + h + 2.4), r * 0.98, r * 0.42, sides=8, bevel=0.2)
    # empennage en croix
    fz = z + h + 0.6
    box("Aileron", fin, (x, y + r + 0.9, fz), (0.45, 2.6, 3.4), bevel=0.15)
    box("Aileron", fin, (x, y - r - 0.9, fz), (0.45, 2.6, 3.4), bevel=0.15)
    box("Aileron", fin, (x + r + 0.9, y, fz), (2.6, 0.45, 3.4), bevel=0.15)
    box("Aileron", fin, (x - r - 0.9, y, fz), (2.6, 0.45, 3.4), bevel=0.15)
    # helice : moyeu fixe, pales et bouts gris SEPARES (tournent autour de l'axe z)
    hz = z + h + 3.0
    prism("Arbre", DARK, (x, y, z + h + 2.2), (x, y, hz + 0.3), 0.35, sides=6)
    ball("Moyeu", cap, (x, y, hz + 0.35), 0.8, seg=8, rings=5)
    for k in range(4):
        a = math.pi / 4 + k * math.pi / 2
        ca, sa = math.cos(a), math.sin(a)
        q = r / 5.0
        box("Helice_" + tag, BLADE, (x + ca * 2.7 * q, y + sa * 2.7 * q, hz), (3.6 * q, 0.8 * q, 0.24), bevel=0.08, rot_z=a)
        box("HeliceBout_" + tag, CAP, (x + ca * 4.85 * q, y + sa * 4.85 * q, hz), (0.9 * q, 0.85 * q, 0.28), bevel=0.08, rot_z=a)
    # fanion sur le dos
    box("Mat", WHITE, (x, y + r + 1.3, z - 2.5), (0.22, 2.6, 0.22), bevel=0)
    wedge("Fanion", PENNANTS[sum(map(ord, tag)) % len(PENNANTS)], (x, y + r + 2.05, z - 1.65), (0.12, 1.1, 1.6), slope="flag", rot_y=math.pi / 2)
    if gondola:
        box("Nacelle", WOOD, (x, y - r - 0.9, z), (2.6, 1.6, 5.0), bevel=0.25)
        for dz in (-1.4, 0, 1.4):
            box("NacelleVitre", GLASS, (x, y - r - 0.75, z + dz), (2.7, 0.6, 0.8), bevel=0.05)
        box("Suspente", DKWOOD, (x, y - r - 0.05, z), (0.3, 0.5, 3.6), bevel=0)
    if hull_edge is not None:
        side = 1 if x > 0 else -1
        inner, outer = side * hull_edge, x - side * (r - 0.3)
        for dz in (-3.6, 3.6):
            box("Hauban", DKWOOD, ((inner + outer) / 2, y - 1.6, z + dz), (abs(outer - inner), 0.9, 0.9), bevel=0.12)
            box("Hauban", DKWOOD, ((inner + outer) / 2, y + 1.4, z + dz), (abs(outer - inner) * 0.9, 0.6, 0.6), bevel=0.1)


def boat(rows, pens_preview=True):
    zF, zB, L, cz = deck(rows)
    W = HALF_X
    # pont et allees de liaison (planches claires entre les colonnes et entre les rangees)
    box("Pont", DECK, (0, -0.5, cz), (2 * W, 1, L), bevel=0.15)
    for x in [i * 3.5 - 26.25 for i in range(16)]:
        box("Joint", SEAM, (x, 0.01, cz), (0.16, 0.05, L - 0.6), bevel=0)
    for x in (-8.5, 8.5):
        box("Allee", LANE, (x, 0.04, cz), (1.9, 0.08, L - 1.0), bevel=0.02)
    for r in range(rows - 1):
        z = r * PITCH + PITCH / 2
        box("Allee", LANE, (0, 0.04, z), (2 * W - 2.0, 0.08, 1.9), bevel=0.02)
    box("Allee", LANE, (0, 0.04, -PEN / 2 - FRONT_PAD / 2), (2 * W - 2.0, 0.08, FRONT_PAD - 0.4), bevel=0.02)
    # bordage bleu nuit, liseré dore, coque en gradins pastel
    box("Bordage", BAND, (0, -1.5, cz), (2 * W + 1.2, 1.6, L + 1.2), bevel=0.2)
    box("Lisere", GOLD, (0, -2.45, cz), (2 * W + 1.4, 0.32, L + 1.4), bevel=0.05)
    box("Coque", HULL2, (0, -3.85, cz), (2 * W - 0.6, 2.6, L - 0.6), bevel=0.3)
    box("Coque2", HULL3, (0, -6.25, cz), (2 * W - 8, 2.2, L - 8), bevel=0.3)
    box("Quille", KEEL, (0, -8.25, cz), (2 * W - 20, 1.8, L - 20), bevel=0.3)
    # hublots sur les flancs
    n = max(2, int((L - 10) // 8.5))
    for k in range(n):
        z = zF + 5 + k * (L - 10) / (n - 1)
        for side in (-1, 1):
            porthole(side * (W - 0.35), -3.85, z, side)
    # proue en gradins (pointe vers -Z), meme decoupage que ZooDeck (pointe a zF - 20)
    steps = [(0, 4, 24.5), (4, 8, 21), (8, 11.5, 17), (11.5, 15, 12.5), (15, 17.5, 8), (17.5, 20, 4)]
    for idx, (a, b, h) in enumerate(steps):
        z0, z1 = zF - a, zF - b
        zc, ln = (z0 + z1) / 2, abs(z1 - z0)
        box("Pont", DECK, (0, -0.5, zc), (2 * h, 1, ln + 0.02), bevel=0.15)
        box("Bordage", BAND, (0, -1.5, zc - 0.3), (2 * h + 1.2, 1.6, ln + 0.6), bevel=0.2)
        box("Lisere", GOLD, (0, -2.45, zc - 0.35), (2 * h + 1.4, 0.32, ln + 0.7), bevel=0.05)
        if idx <= 4:
            box("Coque", HULL2, (0, -3.85, zc + 0.6), (2 * h - 1.2, 2.6, ln), bevel=0.3)
        if idx <= 2:
            box("Coque2", HULL3, (0, -6.25, zc + 2.0), (2 * h - 7, 2.2, ln), bevel=0.3)
        if idx <= 0:
            box("Quille", KEEL, (0, -8.25, zc + 4.0), (2 * h - 16, 1.8, ln), bevel=0.3)
        # rambardes des gradins : flancs puis retours avant
        for side in (-1, 1):
            rail_run(side * (h - 0.45), z0, side * (h - 0.45), z1)
            nxt = steps[idx + 1][2] if idx + 1 < len(steps) else 0
            rail_run(side * (h - 0.45), z1 + 0.45, side * max(nxt - 0.45, 0), z1 + 0.45)
    # retours avant du pont principal (de la largeur de la proue au bord)
    for side in (-1, 1):
        rail_run(side * (steps[0][2] - 0.45), zF + 0.45, side * (W - 0.45), zF + 0.45)
    # embleme dore a la pointe
    star("Etoile", GOLD, (0, -1.5, zF - 20 - 0.75), 1.6, 0.5)
    # bouees de sauvetage sur les flancs, boulets et lanternes sur la proue
    nb = max(1, int(L // 26))
    for k in range(nb):
        z = zF + (k + 0.5) * L / nb
        for side in (-1, 1):
            torus("Bouee", WHITE, (side * (W + 0.25), 0.9, z), 0.85, 0.28, axis="x")
            for j in range(4):
                a = j * math.pi / 2 + math.pi / 4
                box("BoueeBande", "E65A50", (side * (W + 0.25), 0.9 + math.sin(a) * 0.85, z + math.cos(a) * 0.85), (0.62, 0.42, 0.42), bevel=0.05, rot_x=a)
    for bx, bz, by in ((-7.6, -12.6, 0.55), (-6.6, -12.6, 0.55), (-7.1, -13.45, 0.55), (-7.1, -12.9, 1.35)):
        ball("Boulet", DARK, (bx, by, zF + bz + 2.0), 0.55, seg=8, rings=6)
    for side in (-1, 1):
        box("Lampadaire", DKWOOD, (side * 15.5, 1.6, zF - 9.5), (0.35, 3.2, 0.35), bevel=0.05)
        box("Lanterne", GOLD, (side * 15.5, 3.5, zF - 9.5), (0.8, 0.9, 0.8), bevel=0.15)
        box("LanterneToit", ROOF, (side * 15.5, 4.1, zF - 9.5), (1.0, 0.3, 1.0), bevel=0.05)
    # plateau tournant du canon de depart (ZooDeck.deck().CannonZ = zF - 11)
    cz_cannon = zF - 11
    prism("Plateau", WOOD, (0, 0, cz_cannon), (0, 0.38, cz_cannon), 4.6, sides=12)
    prism("PlateauBord", GOLD, (0, 0, cz_cannon), (0, 0.26, cz_cannon), 4.95, sides=12)
    # rambardes des flancs et de la poupe
    for side in (-1, 1):
        rail_run(side * (W - 0.45), zF, side * (W - 0.45), zB)
    rail_run(-W + 0.45, zB - 0.45, W - 0.45, zB - 0.45)
    # maison de poupe (murs creme, toit sombre en gradins, porte et fenetres face a la camera)
    hz = zB - 7
    box("Socle", WOOD, (0, 0.3, hz), (16.8, 0.6, 8.8), bevel=0.15)
    box("Maison", WALL, (0, 3.3, hz), (16, 6, 8), bevel=0.25)
    for sx in (-1, 1):
        for sz in (-1, 1):
            box("Poteau", WOOD, (sx * 8, 3.3, hz + sz * 4), (0.9, 6.0, 0.9), bevel=0.15)
    box("Linteau", WOOD, (0, 6.15, hz), (16.8, 0.5, 8.8), bevel=0.1)
    for y, sx, sz in ((6.9, 18, 10), (7.9, 13.6, 7.6), (8.9, 9.0, 5.2), (9.75, 4.2, 2.6)):
        box("Toit", ROOF, (0, y, hz), (sx, 1.0, sz), bevel=0.2)
    box("Porte", DOOR, (0, 2.3, hz + 4.05), (2.6, 3.8, 0.3), bevel=0.08)
    box("Cadre", WOOD, (0, 4.35, hz + 4.12), (3.4, 0.4, 0.3), bevel=0.05)
    box("Poignee", GOLD, (0.8, 2.2, hz + 4.25), (0.25, 0.25, 0.2), bevel=0)
    box("Marche", WOOD, (0, 0.25, hz + 4.9), (4.2, 0.5, 1.6), bevel=0.12)
    for side in (-1, 1):
        for fz, nz in ((hz + 4.05, 1), (hz - 4.05, -1)):
            box("CadreFenetre", WHITE, (side * 4.8, 3.9, fz), (2.9, 2.3, 0.25), bevel=0.06)
            box("Fenetre", GLASS, (side * 4.8, 3.9, fz + nz * 0.08), (2.2, 1.6, 0.25), bevel=0.03)
            box("Volet", BAND, (side * 4.8 - 1.75, 3.9, fz + nz * 0.05), (0.55, 2.2, 0.25), bevel=0.04)
            box("Volet", BAND, (side * 4.8 + 1.75, 3.9, fz + nz * 0.05), (0.55, 2.2, 0.25), bevel=0.04)
        box("CadreFenetre", WHITE, (side * 8.05, 3.9, hz), (0.25, 2.3, 2.9), bevel=0.06)
        box("Fenetre", GLASS, (side * 8.12, 3.9, hz), (0.25, 1.6, 2.2), bevel=0.03)
        box("Lanterne", GOLD, (side * 2.1, 3.6, hz + 4.35), (0.5, 0.8, 0.5), bevel=0.1)
    box("Cheminee", WALL, (5.2, 9.6, hz - 1.5), (1.5, 2.8, 1.5), bevel=0.15)
    box("CheminChapeau", ROOF, (5.2, 11.1, hz - 1.5), (1.9, 0.4, 1.9), bevel=0.08)
    # mat et guirlandes de fanions jusqu'aux coins de poupe
    top = (0, 15.5, hz)
    box("Mat", WHITE, (0, 12.6, hz), (0.45, 6.0, 0.45), bevel=0.05)
    ball("Pommeau", GOLD, (0, 15.7, hz), 0.45, seg=8, rings=5)
    wedge("Drapeau", "E65A50", (0, 14.6, hz + 1.4), (0.14, 1.6, 2.4), slope="flag", rot_y=math.pi / 2)
    corners = [(-W + 1.0, zB - 1.0), (W - 1.0, zB - 1.0), (-W + 1.0, hz - 6), (W - 1.0, hz - 6)]
    for cx, czc in corners:
        box("Mat", WHITE, (cx, 3.0, czc), (0.35, 6.0, 0.35), bevel=0.05)
        ball("Pommeau", GOLD, (cx, 6.1, czc), 0.32, seg=8, rings=5)
        p0, p1 = Vector(top) - Vector((0, 0.6, 0)), Vector((cx, 5.8, czc))
        prism("Cordon", DKWOOD, tuple(p0), tuple(p1), 0.06, sides=4)
        d = p1 - p0
        yaw = math.atan2(d.x, d.z)
        for k in range(1, 8):
            t = k / 8
            p = p0 + d * t
            sag = math.sin(t * math.pi) * 0.6
            wedge(
                "Fanion",
                PENNANTS[k % len(PENNANTS)],
                (p.x, p.y - 0.55 - sag, p.z),
                (0.9, 1.0, 0.08),
                slope="flag",
                rot_y=yaw + math.pi / 2,
            )
    # caisses, tonneaux et foin a cote de la maison (hors des places des visiteurs)
    for side in (-1, 1):
        box("Caisse", WOOD, (side * 10.6, 0.9, hz + 1.2), (1.8, 1.8, 1.8), bevel=0.15)
        box("Caisse", WOOD, (side * 10.9, 2.5, hz + 1.4), (1.4, 1.4, 1.4), bevel=0.12)
        box("CaisseBande", DKWOOD, (side * 10.6, 0.9, hz + 1.2), (1.9, 0.3, 1.9), bevel=0.05)
        prism("Tonneau", DKWOOD, (side * 12.6, 0, hz - 1.4), (side * 12.6, 1.8, hz - 1.4), 0.8, sides=8)
        prism("TonneauCercle", GOLD, (side * 12.6, 0.5, hz - 1.4), (side * 12.6, 0.7, hz - 1.4), 0.84, sides=8)
        box("Foin", "ECCE6C", (side * 10.4, 0.6, hz - 2.6), (2.0, 1.2, 1.3), bevel=0.15)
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
    a = math.radians(PITCH_DEG)
    d = Vector((0, math.sin(a), -math.cos(a)))
    pv = Vector((0, 3.0, 0))

    def along(k, up=0.0):
        p = pv + d * k
        return (p.x, p.y + up, p.z)

    # affut : flasques inclinees, semelle, fleche vers l'arriere, ferrures
    box("Affut", WOOD, (0, 0.55, 0.4), (3.6, 0.7, 5.6), bevel=0.15)
    box("Affut", WOOD, (0, 0.55, 3.9), (2.0, 0.6, 2.6), bevel=0.15)
    for sx in (-1, 1):
        box("Affut", WOOD, (sx * 1.55, 1.9, 0.6), (0.6, 2.2, 4.6), bevel=0.12, rot_x=-a * 0.6)
        box("Ferrure", DARK, (sx * 1.88, 1.9, -0.6), (0.12, 2.0, 0.35), bevel=0.02, rot_x=-a * 0.6)
        box("Ferrure", DARK, (sx * 1.88, 1.7, 1.8), (0.12, 1.6, 0.35), bevel=0.02, rot_x=-a * 0.6)
    box("Ferrure", DARK, (0, 1.4, 0.4), (4.6, 0.4, 0.4), bevel=0.05)  # essieu
    # roues (bois sombre, cerclage fer, moyeu dore)
    for sx in (-1, 1):
        x = sx * 2.75
        prism("Roue", "A8784C", (x - 0.36, 1.8, 0.4), (x + 0.36, 1.8, 0.4), 1.65, sides=12)
        prism("Ferrure", DARK, (x - 0.25, 1.8, 0.4), (x + 0.25, 1.8, 0.4), 1.82, sides=12)
        for k in range(3):
            box("Rayon", "6E4A32", (x + sx * 0.4, 1.8, 0.4), (0.14, 3.0, 0.32), bevel=0, rot_x=k * math.pi / 3)
        prism("Moyeu", GOLD, (x + sx * 0.3, 1.8, 0.4), (x + sx * 0.62, 1.8, 0.4), 0.45, sides=8)
    # tube metal sombre (culasse, volee, bouche evasee), bagues dorees, meche
    prism("Tube", STEEL, along(-2.4), along(4.4), 1.35, 1.12, sides=12, bevel=0.06)
    prism("Tube", STEEL, along(4.4), along(5.6), 1.22, 1.5, sides=12, bevel=0.06)
    ball("Tube", STEEL, along(-2.4), 1.3, seg=12, rings=8)
    ball("Tube", STEEL, along(-3.7), 0.55, seg=8, rings=6)
    prism("TubeAme", "1A1C24", along(5.45), along(5.62), 0.95, sides=12)
    for k in (-1.2, 1.6, 4.3):
        prism("Bague", GOLD, along(k - 0.22), along(k + 0.22), 1.42 - (k + 1.2) * 0.02, sides=12)
    prism("Ferrure", DARK, (-1.45, 3.0, 0), (1.45, 3.0, 0), 0.38, sides=8)
    prism("Meche", FUSE, along(-1.9, 1.0), along(-2.1, 1.85), 0.17, sides=6)
    ball("MecheBout", "F5C446", along(-2.12, 1.95), 0.22, seg=6, rings=4)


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
        blimp("A", 0, 6.8, 0, length=12, r=4, gondola=True)
    elif kind == "farship_b":  # rayé bleu pastel, empennage rouge
        blimp("B", 0, 6.8, 0, length=13, r=4, body="9CC2EC", band=WHITE, cap="E8ECF4", fin="E65A50", gondola=True)
        box("Bande", "E65A50", (0, 6.8 - 3.9, 0), (1.2, 0.5, 7.0), bevel=0.1)
    else:  # petit dirigeable rond rose a bandes dorees
        blimp("C", 0, 6.0, 0, length=7, r=4.2, body="F2A6B8", band=GOLD, cap="F7F6F0", fin="B068DE", gondola=True)


# PRODUCTION -------------------------------------------------------------------------------------------------------------

MANIFEST = {}
STAGES = {"boat_s1": 2, "boat_s2": 5, "boat_s3": 8}


def produce(name, build, views, extra=None):
    if ONLY and name not in ONLY:
        return
    reset()
    info = build() or {}
    merge_by_name()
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

p = os.path.join(OUT, "manifest_bateau.json")
old = json.load(open(p)) if os.path.exists(p) else {}
old.update(MANIFEST)
json.dump(old, open(p, "w"), indent=1, sort_keys=True)
print("manifest", p, len(old))
