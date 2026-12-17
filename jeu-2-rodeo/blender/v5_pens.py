# Rodeo Art V3, lot « decor » : ENCLOS-DIORAMAS 11 x 11 studs, 12 biomes x 3 niveaux (famille Structure).
# Sol carre biseaute (dessus du biome + flanc de terre en strates), cloture en bois sombre (pierre pour les ruines),
# decor du biome sur le POURTOUR uniquement : le centre (carre de 6 x 6) reste libre pour l'animal.
# Niveau 1 : simple (sol + cloture + 1 element du biome + details). Niveau 2 : + abri a toit sombre + decor.
# Niveau 3 : enrichi (repere du biome : arche, cascade, grange, moulin..., fleurs, plus de vegetation).
# Avant = -Y (la facade de l'abri regarde l'avant). Usage : python3 blender/v5_run.py blender/v5_pens.py art/out/decor art/out/preview/pens pens 4
import os, sys, math, random
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from v5_kit_decor import *

S = 11.0          # cote du sol
TOP = 1.5         # hauteur du dessus du sol (z du plancher de l'enclos)
FE = 5.15         # position des poteaux (demi-cote)
LIM = 5.55        # aucun element ne depasse ce demi-cote (gabarit PenGauge : le sol fait la mesure XZ)

def patch(x, y, c, sz=1.0):
    """Tache pixelisee (croix de dalles) comme le sol de course de la reference."""
    boxb("Tache", c, x, y, TOP - 0.03, 1.8 * sz, 1.0 * sz, 0.08, bev=0.0)
    boxb("Tache", c, x + 0.3 * sz, y + 0.1 * sz, TOP - 0.03, 0.9 * sz, 1.9 * sz, 0.08, bev=0.0)
    boxb("Tache", c, x - 0.8 * sz, y + 0.6 * sz, TOP - 0.03, 0.6 * sz, 0.6 * sz, 0.08, bev=0.0)

def shade(h, f):
    return "%02X%02X%02X" % tuple(max(0, min(255, int(int(h[i:i + 2], 16) * f))) for i in (0, 2, 4))

def ground_detail(top, top2, seed):
    """Retours v98 S14 : sol texture au lieu d'un aplat. Bordure usee le long de la cloture, taches sombres et claires
    semees (pixels de 2 tons), cailloux au pied de la cloture. Tout est plat (< 0,1) sauf les cailloux (pourtour)."""
    r = random.Random(seed)
    edge = shade(top, 0.88)
    w = 0.55
    for k in (-1, 1):
        boxb("Bordure", edge, 0, k * (FE - 0.2 - w / 2), TOP - 0.02, 2 * FE - 0.4, w, 0.05, bev=0.0)
        boxb("Bordure", edge, k * (FE - 0.2 - w / 2), 0, TOP - 0.02, w, 2 * FE - 0.4 - 2 * w, 0.05, bev=0.0)
    dark, light = shade(top, 0.92), shade(top, 1.08)
    for i in range(7):
        x, y = r.uniform(-4.2, 4.2), r.uniform(-4.2, 4.2)
        sz = r.uniform(0.35, 0.8)
        c = dark if i % 2 == 0 else light
        boxb("Grain", c, x, y, TOP - 0.025, sz, sz * r.uniform(0.6, 1.0), 0.06, bev=0.0)
        boxb("Grain", c, x + sz * 0.45, y + sz * 0.4, TOP - 0.025, sz * 0.5, sz * 0.5, 0.06, bev=0.0)
    for x, y in ((-1.7, FE - 0.55), (FE - 0.55, -1.9), (-FE + 0.55, 2.2), (2.3, -FE + 0.6), (1.2, FE - 0.5)):
        rock("Caillou", ROCK_L, (x + r.uniform(-0.3, 0.3), y, TOP), (0.5, 0.42, 0.28), seed=r.randint(0, 99))

def gate(fence, rail, open_=False, lock=False):
    """Portillon de bois clair au milieu de la cloture avant (-Y, cote camera), poteaux a chapeau dore ; ferme par un
    cadenas dore (lock) ou entrouvert (open_)."""
    y = -FE - 0.2
    for k in (-1, 1):
        boxb("PoteauPortail", fence, k * 1.05, -FE, TOP, 0.5, 0.5, 2.3, bev=0.25)
        boxb("ChapeauPortail", "F2C648", k * 1.05, -FE, TOP + 2.3, 0.62, 0.62, 0.18, bev=0.3)
    rot = 0.9 if open_ else 0.0  # ouvert vers l'interieur (reste dans le gabarit 11 x 11)
    hinge = -0.8
    def leaf(dx, dz, sx, sz, c, name):
        x = hinge + math.cos(rot) * (dx + 0.8)
        yy = y + math.sin(rot) * (dx + 0.8) - (0.0 if not open_ else 0.15)
        boxb(name, c, x, yy, TOP + dz, sx, 0.14, sz, rot=(0, 0, rot), bev=0.2)
    for dz in (0.35, 1.45):
        leaf(0, dz, 1.6, 0.26, WOOD_L, "Portillon")
    for dx in (-0.65, 0.65):
        leaf(dx, 0.3, 0.22, 1.45, WOOD_L, "Portillon")
    leaf(0, 0.85, 1.5, 0.2, WOOD_L, "Portillon")
    if lock:
        boxb("Chaine", "4E566E", 0.9, y, TOP + 0.95, 0.22, 0.18, 0.75, bev=0.2)
        boxb("Chaine", "4E566E", 0.9, y - 0.02, TOP + 1.2, 0.5, 0.14, 0.16, bev=0.2)
        boxb("Cadenas", "F2C648", 0.9, y - 0.05, TOP + 0.45, 0.75, 0.28, 0.65, bev=0.3)
        boxb("Chaine", "4E566E", 0.9, y - 0.17, TOP + 0.65, 0.14, 0.05, 0.22, bev=0.0)

def base(top, top2, side, side_d, fence=WOOD_D, rail=WOOD, stone=False, cap=None, patches=(), detail=True, gate_kind="closed"):
    """Sol en biseau (dessus + flanc en strates) + cloture. patches : [(x, y, taille)] taches de top2.
    detail : sol texture (ground_detail) ; gate_kind : "closed" / "open" / "locked" / None (portillon avant)."""
    boxb("Sol", side, 0, 0, 0, S, S, TOP - 0.35, bev=0.05)
    boxb("SolSombre", side_d, 0, 0, 0, S - 0.04, S - 0.04, 0.45, bev=0.03)
    boxb("Dessus", top, 0, 0, TOP - 0.38, S + 0.04, S + 0.04, 0.38, bev=0.3)
    # coulures du dessus sur les flancs (aspect tuile de la planche)
    for x, w, h in ((-3.4, 1.6, 0.4), (2.2, 1.1, 0.3), (0.2, 0.8, 0.22)):
        boxb("Dessus", top, x, -S / 2 - 0.01, TOP - 0.38 - h, w, 0.12, h, bev=0.2)
        boxb("Dessus", top, S / 2 + 0.01, -x, TOP - 0.38 - h, 0.12, w, h, bev=0.2)
        boxb("Dessus", top, -S / 2 - 0.01, x * 0.7, TOP - 0.38 - h, 0.12, w, h, bev=0.2)
    for x, y, sz in patches:
        patch(x, y, top2, sz)
    if detail:
        ground_detail(top, top2, sum(map(ord, top + side)))
    if gate_kind:
        gate(fence, rail, open_=gate_kind == "open", lock=gate_kind == "locked")
    pts = [-FE, -FE / 2, 0, FE / 2, FE]
    posts = set()
    for v in pts:
        for q in ((v, -FE), (v, FE), (-FE, v), (FE, v)): posts.add(q)
    pw = 0.6 if stone else 0.4
    for x, y in posts:
        corner = abs(x) == FE and abs(y) == FE
        hh = 1.9 + (0.2 if corner else 0)
        boxb("Poteau", fence, x, y, TOP, pw * (1.15 if corner else 1), pw * (1.15 if corner else 1), hh, bev=0.25)
        if cap: boxb("Chapeau", cap, x, y, TOP + hh, pw * 1.3, pw * 1.3, 0.16, bev=0.3)
    for z in ((0.6, 1.4) if not stone else (0.95,)):
        hgt = 0.3 if not stone else 0.95
        th = 0.22 if not stone else 0.45
        for k in (-1, 1):
            boxb("Lisse", rail, 0, k * FE, TOP + z - (hgt / 2 if stone else 0), S - 0.5, th, hgt, bev=0.25)
            boxb("Lisse", rail, k * FE, 0, TOP + z - (hgt / 2 if stone else 0), th, S - 0.5, hgt, bev=0.25)

Z = TOP  # raccourci : decor pose sur le dessus
SH = 0.85  # echelle de l'abri

# ---------------- biomes ----------------
# Le centre (|x| < 3, |y| < 3) reste libre ; les grands elements sont au fond (+Y) et sur les cotes.
def savanna(lv):
    base("D8B565", "9DB84E", "A7683F", "86502F", patches=[(-1.2, 1.4, 1.0), (2.0, -1.6, 0.8), (-3.4, -2.0, 0.7), (3.4, 1.2, 0.6)])
    acacia(-2.6, 2.9, 0.5, 0, z=Z); tuft(4.0, -3.9, 0.7, z=Z); pebbles(-4.0, -3.9, 0.8, z=Z, c1=RROCK_D, c2=RROCK, seed=4)
    tuft(-4.3, 0.4, 0.6, z=Z)
    if lv >= 2:
        shelter(3.4, 3.6, SH, z=Z); stepped_rock(-4.1, -1.6, 0.5, z=Z, size=2); tuft(0.8, 4.3, 0.6, z=Z)
    if lv >= 3:
        acacia(3.0, -2.9, 0.4, 1, z=Z); pond(-0.4, 4.0, 1.4, 0.75, z=Z, rim="B9934F"); boulder(4.2, 0.6, 0.45, z=Z)
        tuft(-1.8, -4.3, 0.6, z=Z); flowers(0.6, -4.3, 1.0, z=Z, c=YELLOW); stepped_rock(-4.2, 4.2, 0.35, z=Z, size=1)

def arctic(lv):
    base(SNOW, "DCEAF5", ICE, ICE_D, patches=[(-1.4, 1.6, 0.8), (2.0, -1.4, 0.7)])
    pine(-3.4, 3.4, 0.6, snow=True, z=Z); ice_block(4.0, -3.9, 1.6, 1.4, 1.1, z=Z, rot=0.2)
    rock("Neige", SNOW, (-4.0, -4.0, Z), (1.5, 1.2, 0.7), seed=9)
    if lv >= 2:
        shelter(3.4, 3.6, SH, z=Z, wall="C9D9E6"); pond(-3.9, -1.7, 0.95, 1.4, z=Z, c=ICE_D, rim=SNOW, seed=3)
        pine(-1.2, 4.0, 0.4, snow=True, z=Z)
    if lv >= 3:
        ice_block(4.2, -0.6, 1.4, 2.0, 2.2, z=Z, rot=0.1); ice_block(4.3, 1.4, 1.0, 1.0, 1.3, z=Z)
        pine(-4.0, 1.2, 0.42, snow=True, z=Z); ice_block(1.4, -4.3, 1.2, 0.9, 0.7, z=Z, rot=-0.2)
        rock("Neige", SNOW, (-1.4, -4.2, Z), (1.2, 0.9, 0.55), seed=10); pine(0.9, 4.3, 0.36, snow=True, z=Z)

def jungle(lv):
    base("5E9E3C", "78B44C", DIRT, DIRT_D, patches=[(-1.2, -1.4, 0.9), (1.8, 1.4, 0.8), (-3.6, 0.6, 0.6)])
    palm(-3.7, 3.7, 0.72, lean=0.32, ang=-0.785, z=Z); bush(4.0, -3.9, 1.1, z=Z); tuft(-4.0, -3.9, 0.8, z=Z, c1=LEAF_D, c2=LEAF)
    bush(-4.2, 1.0, 0.9, z=Z, c1=LEAF_D, c2=LEAF)
    if lv >= 2:
        shelter(3.4, 3.6, SH, z=Z, wall=WOOD); pond(-3.95, -2.1, 0.9, 1.3, z=Z, seed=5)
        bush(-0.6, 4.3, 1.0, z=Z, c1=LEAF_D, c2=LEAF); tuft(4.3, -1.2, 0.7, z=Z, c1=LEAF_D, c2=LEAF_L)
    if lv >= 3:
        palm(3.9, -3.7, 0.6, lean=0.3, ang=2.36, z=Z); palm(-1.6, 3.9, 0.55, lean=0.22, ang=-1.9, z=Z)
        boulder(4.2, 0.9, 0.35, z=Z, c1=ROCK, c2=MOSS); flowers(1.0, -4.3, 1.0, z=Z, c=ORANGE); flowers(-1.6, -4.3, 1.0, z=Z, c=PINK)
        bush(1.4, 4.3, 0.8, z=Z)

def desert(lv):
    base(SAND, SAND_L, SAND_D, "A9803F", patches=[(-1.5, 1.0, 1.0), (2.4, -2.0, 0.8)])
    cactus(-3.8, 3.8, 0.8, z=Z); pebbles(4.0, -3.9, 0.8, z=Z, c1=RROCK_D, c2=RROCK, seed=7)
    tuft(-4.1, -3.9, 0.55, z=Z, c1=CACTUS_D, c2=SAND_D)
    if lv >= 2:
        shelter(3.4, 3.6, SH, z=Z, wall=SAND_D); cactus(-4.2, -1.4, 0.55, z=Z, arms=1, flower=False)
        stepped_rock(4.1, -0.6, 0.5, z=Z, size=1)
    if lv >= 3:
        rock_arch(-0.4, 4.1, 0.62, z=Z); cactus(4.1, -3.7, 0.6, z=Z, arms=2)
        stepped_rock(-4.0, 1.4, 0.4, z=Z, size=2); tuft(1.6, -4.3, 0.55, z=Z, c1=CACTUS_D, c2=CACTUS)
        boxb("Crane", WHITE, -1.6, -4.3, Z, 0.6, 0.45, 0.4, bev=0.4)

def mountain(lv):
    base("79AE48", "93C45B", ROCK_D, "5E5F69", patches=[(-1.0, 1.5, 0.9), (2.0, -1.5, 0.8)])
    pine(-3.4, 3.4, 0.6, z=Z); boulder(3.9, -3.9, 0.55, z=Z); tuft(-4.1, -3.9, 0.6, z=Z)
    if lv >= 2:
        shelter(3.4, 3.6, SH, z=Z); pine(-4.15, 0.8, 0.43, z=Z); pebbles(1.2, -4.3, 0.8, z=Z, seed=12)
    if lv >= 3:
        rock("Rocher", ROCK, (-1.0, 4.1, Z), (3.0, 2.4, 3.6), seed=31, jit=0.1)
        rock("RocherSombre", ROCK_D, (0.8, 4.2, Z), (1.8, 1.8, 2.2), seed=32, jit=0.1)
        rock("Neige", SNOW, (-1.0, 4.1, Z + 3.0), (1.6, 1.3, 0.8), seed=33, jit=0.08)
        pine(4.15, -0.6, 0.43, z=Z); pine(-4.0, -2.0, 0.4, z=Z, c1=PINE_D, c2=PINE); tuft(4.3, 1.4, 0.6, z=Z)

def farm(lv):
    base("86BE4C", "A3D166", DIRT, DIRT_D, patches=[(-1.5, -1.0, 0.8), (1.8, 1.6, 0.9)])
    haybale(-4.0, -3.9, 0.9, z=Z, rot=0.2); broadleaf(-3.7, 3.7, 0.85, z=Z); tuft(4.1, -4.0, 0.6, z=Z)
    if lv >= 2:
        barn(3.4, 3.8, 0.45, z=Z); haybale(-4.1, -2.7, 0.9, z=Z, rot=-0.1); haybale(-4.0, -3.3, 0.9, z=Z + 0.81, rot=0.05)
        boxb("Auge", WOOD, 4.2, -0.8, Z, 1.0, 2.2, 0.6, bev=0.2); boxb("EauAuge", WATER, 4.2, -0.8, Z + 0.45, 0.7, 1.9, 0.18, bev=0.0)
    if lv >= 3:
        windmill(-1.0, 4.2, 0.48, z=Z); crate(4.2, -3.9, 0.9, z=Z); flowers(-1.6, -4.3, 1.0, z=Z, c=YELLOW)
        barrel(2.6, -4.3, 0.9, z=Z); tuft(-4.3, 1.0, 0.6, z=Z)

def lake(lv):
    base("6FAE45", "86BF55", DIRT, DIRT_D, patches=[(2.0, -1.6, 0.8)])
    pond(-3.3, 3.1, 1.5, 1.3, z=Z, seed=8, stones=5); tuft(4.1, -3.9, 0.7, z=Z); pebbles(-4.1, -3.9, 0.8, z=Z, seed=15)
    tuft(-4.5, -0.4, 0.6, z=Z)
    if lv >= 2:
        shelter(3.4, 3.6, SH, z=Z); boulder(4.2, -0.6, 0.45, z=Z); tuft(0.4, 4.4, 0.6, z=Z)
    if lv >= 3:
        cave_rock(-3.0, 4.3, 0.85, z=Z); broadleaf(4.0, -3.7, 0.7, z=Z)
        flowers(-4.3, -1.6, 1.0, z=Z, c=PURPLE); tuft(1.4, -4.3, 0.6, z=Z); bush(-0.2, -4.3, 0.7, z=Z)

def taiga(lv):
    base("5E8E46", "73A557", DIRT, DIRT_D, patches=[(-1.2, 1.2, 0.9), (1.6, -1.6, 0.8)])
    pine(-3.55, 3.55, 0.6, z=Z); pine(-1.2, 4.0, 0.42, z=Z, c1=PINE_D, c2=PINE); tuft(4.1, -4.0, 0.6, z=Z)
    if lv >= 2:
        shelter(3.4, 3.6, SH, z=Z, wall=TRUNK); pine(-4.2, 0.4, 0.42, z=Z)
        beam("Buche", TRUNK, (2.8, -4.2, Z + 0.32), (4.4, -3.6, Z + 0.32), 0.62); pebbles(-4.0, -4.0, 0.8, z=Z, seed=18)
    if lv >= 3:
        pine(4.15, -0.4, 0.42, z=Z); pine(-3.9, -2.8, 0.44, z=Z, c1=PINE_D, c2=PINE); pine(1.5, 4.3, 0.42, z=Z)
        cyl("Souche", TRUNK, (1.0, -4.3, Z + 0.35), 0.5, 0.7, sides=8); bush(4.3, -2.6, 0.7, z=Z, c1=PINE, c2=LEAF)

def plains(lv):
    base("C9B56A", "9DB84E", "A7683F", "86502F", patches=[(-1.0, -1.0, 1.0), (2.2, 1.6, 0.8), (-3.4, 1.8, 0.7)])
    acacia(-3.1, 3.3, 0.46, 1, z=Z); tuft(4.0, -3.9, 0.7, z=Z); tuft(-4.2, -3.8, 0.6, z=Z)
    if lv >= 2:
        shelter(3.4, 3.6, SH, z=Z); pond(-3.95, -1.9, 0.9, 1.4, z=Z, c="8C6A45", rim="7A5A3A", seed=6)
        tuft(1.0, 4.3, 0.6, z=Z)
    if lv >= 3:
        acacia(3.4, -3.3, 0.38, 0, z=Z); baobab(-0.6, 4.45, 0.34, z=Z); boulder(4.2, 0.6, 0.42, z=Z)
        tuft(1.6, -4.3, 0.6, z=Z); pebbles(-1.8, -4.2, 0.7, z=Z, c1=RROCK_D, c2=RROCK, seed=9)

def cherry_pen(lv):
    base("7FBC52", "9ACD6A", DIRT, DIRT_D, patches=[(-1.2, -1.2, 0.8), (1.6, 1.2, 0.8)])
    cherry(-3.6, 3.8, 0.72, z=Z); rock("Pierre", ROCK_L, (4.0, -3.9, Z), (1.2, 1.0, 0.7), seed=40)
    for x, y in ((-1.0, 3.0), (-3.0, 1.2)): boxb("Petale", CHERRY, x, y, Z, 0.8, 0.6, 0.06, bev=0.0)
    if lv >= 2:
        shelter(3.4, 3.6, SH, z=Z, wall=CREAM); pond(-3.9, -2.3, 0.95, 1.3, z=Z, seed=2)
        tuft(4.3, -1.4, 0.6, z=Z)
    if lv >= 3:
        cherry(3.6, -3.5, 0.62, z=Z); cherry(-0.4, 4.3, 0.55, z=Z); stone_lantern(-4.3, 0.6, 1.1, z=Z)
        for x, y in ((0.2, -4.2), (1.6, -3.4), (-1.4, -4.3)): boxb("Petale", CHERRY, x, y, Z, 0.7, 0.6, 0.06, bev=0.0)
        flowers(4.3, -1.0, 1.0, z=Z, c=CHERRY_D)

def ruins(lv):
    base(STONE, "C9C1AA", STONE_D, "958C76", fence=STONE_D, rail=STONE, stone=True,
         patches=[(-1.4, 1.2, 0.9), (1.6, -1.4, 0.9), (-3.6, -1.0, 0.7)])
    column(-3.8, 3.8, 0.85, z=Z, h=4.2); column(4.0, -4.0, 0.85, z=Z, h=1.4, broken=True)
    tuft(-4.1, -3.9, 0.6, z=Z, c1=MOSS, c2=GRASS_L); boxb("Mousse", MOSS, -2.6, 4.2, Z, 1.2, 0.8, 0.12, bev=0.3)
    if lv >= 2:
        shelter(3.4, 3.6, SH, z=Z, wall=STONE_D); column(-4.1, 0.6, 0.85, z=Z, h=2.4, broken=True)
        boxb("Bloc", STONE_D, 4.1, -1.4, Z, 1.2, 1.0, 0.8, rot=(0, 0, 0.3), bev=0.15)
    if lv >= 3:
        ruin_arch(-0.6, 4.2, 0.5, z=Z); broadleaf(-4.0, -3.2, 0.6, z=Z, c1=MOSS, c2=LEAF_L)
        boxb("Mousse", MOSS, 4.0, -4.0, Z + 0.34 + 1.4 * 0.85, 0.95, 0.95, 0.14, bev=0.3); column(4.2, 0.9, 0.7, z=Z, h=3.2)
        tuft(1.6, -4.3, 0.55, z=Z, c1=MOSS, c2=GRASS_L)

def meadow(lv):
    base("88C450", "A6D96C", DIRT, DIRT_D, patches=[(-1.4, 1.4, 0.9), (1.8, -1.6, 0.8), (-1.8, -2.0, 0.6)])
    tuft(-3.9, 3.8, 0.8, z=Z); tuft(4.0, -3.9, 0.7, z=Z); flowers(-4.0, -3.9, 1.1, z=Z, c=YELLOW); flowers(3.6, 4.0, 1.1, z=Z, c=PINK)
    if lv >= 2:
        shelter(3.4, 3.6, SH, z=Z); bush(-4.1, 0.6, 1.0, z=Z); flowers(1.4, -4.3, 1.1, z=Z, c=PINK)
        broadleaf(-3.6, 3.7, 0.7, z=Z)
    if lv >= 3:
        broadleaf(4.1, -0.8, 0.72, z=Z); flowers(-1.6, 4.3, 1.1, z=Z, c=PURPLE); flowers(4.3, -3.0, 1.1, z=Z, c=WHITE)
        pond(-0.2, 4.1, 1.3, 0.7, z=Z, seed=4); bush(-4.2, -2.2, 0.8, z=Z, c1=LEAF_D, c2=LEAF)

BIOMES = [("savanna", "Savanna", savanna), ("arctic", "Arctic", arctic), ("jungle", "Jungle", jungle), ("desert", "Desert", desert),
          ("mountain", "Mountain", mountain), ("ruins", "Ruins", ruins), ("farm", "Farm", farm), ("lake", "Lake", lake),
          ("taiga", "Taiga", taiga), ("plains", "Plains", plains), ("cherry", "Cherry", cherry_pen), ("meadow", "Meadow", meadow)]

for key, biome, fn in BIOMES:
    for lv in (1, 2, 3):
        model("pen_%s_%d" % (key, lv), family="Structure", kind="Pen", biome=biome, level=lv, target=11)(lambda fn=fn, lv=lv: fn(lv))

# ---------------- parcelles sans animal (retours v98 S14 : plus de rectangle sombre) ----------------
CANVAS, CANVAS_D, STRIPE = "F3E6C6", "D9C79E", "C9473B"

def question_mark(eave, half, slope, s=1.0, c="F2C648"):
    """Point d'interrogation dore en relief, couche sur le pan avant de la bache (u selon X, v le long de la pente)."""
    nrm = (0.0, -math.sin(slope), math.cos(slope))
    segs = [(0, 3.6, 1.6, 0.5), (-0.8, 3.2, 0.5, 0.85), (0.8, 2.95, 0.5, 1.35), (0.3, 2.2, 1.05, 0.5), (0, 1.65, 0.5, 0.8), (0, 0.75, 0.6, 0.6)]
    for u, v, w, h in segs:
        v *= s
        x = u * s
        y = -half + v * math.cos(slope) + nrm[1] * 0.12
        z = eave + v * math.sin(slope) + nrm[2] * 0.12
        box("Interro", c, (x, y, z), (w * s, h * s, 0.16), rot=(slope, 0, 0), bev=0.25)

def pen_locked():
    """Parcelle d'une espece pas encore capturee (« ??? ») : enclos ferme elegant. Cloture blanche a chapeaux dores,
    portillon cadenasse, grande bache rayee creme et rouge tendue sur la parcelle (faitage selon X), cordes d'arrimage,
    point d'interrogation dore sur le pan avant (vu de la camera)."""
    base("D8C79C", "CDBB8C", "A7683F", "86502F", fence="F5F2EA", rail="F5F2EA", cap="F2C648",
         patches=[(-2.6, -3.6, 0.7), (3.0, -3.8, 0.6)], gate_kind="locked")
    eave, ridge, half = TOP + 1.75, TOP + 3.9, FE - 0.45
    slope = math.atan2(ridge - eave, half)
    ln = math.hypot(half, ridge - eave) + 0.25
    n = 6
    wv = (2 * FE - 0.6) / n
    for k in (-1, 1):
        for i in range(n):
            x = -FE + 0.3 + wv * (i + 0.5)
            c = CANVAS if i % 2 == 0 else STRIPE
            box("Bache", c, (x, k * half / 2, (eave + ridge) / 2), (wv + 0.01, ln, 0.16), rot=(-k * slope, 0, 0), bev=0.1)
        # ourlet le long du bas du pan
        box("Ourlet", CANVAS_D, (0, k * (half + 0.1), eave - 0.08), (2 * FE - 0.5, 0.2, 0.22), bev=0.2)
    # pignons de toile (triangles) aux deux bouts
    for k in (-1, 1):
        poly("Pignon", CANVAS_D, [(-half, 0), (half, 0), (0, ridge - eave)], 0, 0.14, rot=(0, 0, math.pi / 2), loc=(k * (FE - 0.3), 0, eave))
    box("Faitiere", "8A5530", (0, 0, ridge + 0.05), (2 * FE - 0.2, 0.32, 0.3), bev=0.3)
    for k in (-1, 1):
        box("Faitiere", "8A5530", (k * (FE - 0.3), 0, (eave + ridge) / 2 - 0.4), (0.3, 0.3, ridge - TOP), bev=0.3)
    # cordes d'arrimage : du bas de la bache aux poteaux
    for x in (-FE / 2, FE / 2):
        for k in (-1, 1):
            beam("Corde", "C9A46A", (x, k * (half + 0.15), eave - 0.1), (x, k * FE, TOP + 1.2), 0.08)
    question_mark(eave, half, slope, s=1.05)
    pebbles(-4.0, -4.3, 0.6, z=Z, c1=ROCK, c2=ROCK_L, seed=21)

def pen_free():
    """Parcelle libre (« LIBRE ») : herbe fraiche, terre retournee en sillons, portillon entrouvert, piquets a ruban
    et pile de planches prete pour le futur habitat."""
    base("8CC456", "A6D46E", DIRT, DIRT_D, patches=[(-1.6, 2.6, 0.8), (2.6, 2.0, 0.7)], gate_kind="open")
    for i in range(4):
        boxb("Sillon", "9A6440", -2.2 + i * 1.3, -0.4, TOP - 0.02, 0.75, 4.2, 0.14, bev=0.3)
        boxb("SillonCreux", "7A4C30", -2.2 + i * 1.3 + 0.42, -0.4, TOP - 0.02, 0.22, 4.0, 0.09, bev=0.0)
        for j in range(4):
            boxb("Pousse", GRASS_L, -2.2 + i * 1.3, -2.0 + j * 1.05, TOP + 0.12, 0.3, 0.3, 0.3, bev=0.3)
    for x, y in ((-3.1, -2.8), (2.8, -2.8), (-3.1, 2.0), (2.8, 2.0)):
        boxb("Piquet", WOOD_L, x, y, TOP, 0.18, 0.18, 1.1, bev=0.2)
        boxb("Ruban", "F08A2A", x, y, TOP + 0.85, 0.3, 0.3, 0.16, bev=0.2)
    for i in range(3):
        boxb("Planches", WOOD_L if i % 2 == 0 else WOOD, 3.8, 4.1, TOP + i * 0.22, 2.2, 0.6, 0.2, rot=(0, 0, 0.08 * i), bev=0.2)
    haybale(-4.0, 4.1, 0.85, z=Z, rot=0.15)
    tuft(4.3, -4.2, 0.6, z=Z); flowers(-4.3, -4.2, 0.9, z=Z, c=YELLOW); tuft(-4.4, 1.0, 0.5, z=Z)

model("pen_locked", family="Structure", kind="PenState", target=11)(pen_locked)
model("pen_free", family="Structure", kind="PenState", target=11)(pen_free)

import json as _j
for _k, _v in M.items():
    if max(abs(c) for c in _v["min"][:2] + _v["max"][:2]) > LIM + 0.1: print("ATTENTION emprise", _k, _v["min"], _v["max"])
finish("pens")
