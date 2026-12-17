# Rend les 27 sujets d'images de vente (fond transparent) dans <dossier_brut>/<Cle>.png.
# Usage : /tmp/bpyenv/bin/python tools/blender/v9_vente_rendu.py <dossier_brut> [Cle ...]   (VENTE_SAMPLES=56, VENTE_SIZE=900)
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy  # noqa: E402
import v9_vente_kit as V  # noqa: E402
from v9_vente_kit import *  # noqa: E402,F401,F403

SIZE = int(os.environ.get("VENTE_SIZE", 900))
SMP = int(os.environ.get("VENTE_SAMPLES", 56))
WHITE = hex_lin("FFFFFF")


def rock(loc, s):
    return load("decor/decor_rock_big", loc, 20, s)


def sparkle(loc, s=0.3, col="FFF4B0"):
    # petit eclat a quatre branches (deux prismes croises)
    pts = [(0, 1), (0.18, 0.18), (1, 0), (0.18, -0.18), (0, -1), (-0.18, -0.18), (-1, 0), (-0.18, 0.18)]
    prism(pts, 0.08 * s, loc, hex_lin(col), rot=(0, 0, 0), bevel=0.01, scale=s, rough=0.3, emit=1.2)


def tier_animal(species_rel, rgb, keep, length, kind, loc=(0, 0, 0), rot=-32):
    r = load_fit(species_rel, length, loc, rot, recolor=skin_recolor(rgb, keep))
    for o in descendants(r):
        if o.type == "MESH":
            for m in o.data.materials:
                b = m.node_tree.nodes.get("Principled BSDF")
                if kind == "gold":
                    b.inputs["Metallic"].default_value = 0.65
                    b.inputs["Roughness"].default_value = 0.3
                elif kind == "neon":
                    b.inputs["Emission Color"].default_value = b.inputs["Base Color"].default_value
                    b.inputs["Emission Strength"].default_value = 0.55
                elif kind == "crystal":
                    b.inputs["Roughness"].default_value = 0.08
                    b.inputs["Coat Weight"].default_value = 0.8
                    b.inputs["Metallic"].default_value = 0.1
                elif kind == "mythic":
                    b.inputs["Roughness"].default_value = 0.2
                    b.inputs["Metallic"].default_value = 0.35
                    b.inputs["Coat Weight"].default_value = 0.7
    return r


LION_KEEP = ("1B1712", "FFFFFF", "4A2C22", "B8782E")
ZEB_KEEP = ("1B1712", "FFFFFF", "141210", "3A3633", "1E1B19")
ELE_KEEP = ("1B1712", "FFFFFF")
TIG_KEEP = ("1B1712", "FFFFFF")
A = "animaux_base/animal_"

S = {}


def scene(f):
    S[f.__name__[2:]] = f
    return f


# --- pieces -----------------------------------------------------------------------------------------------------------
@scene
def s_Coins500():
    bag((0, 0, 0), 0.8)
    coin_heap((0.95, -0.5, 0), 2, 0.34, 4, seed=2)
    coin((-0.95, -0.55, 0.3), 0.36, rot=(80, 0, 20))


@scene
def s_Coins2500():
    bag((0, 0, 0), 1.05)
    bag((-1.35, -0.4, 0), 0.62, col="A87B45")
    coin_heap((1.25, -0.5, 0), 3, 0.38, 6, seed=3)


@scene
def s_Coins10000():
    bag((0, 0, 0), 1.35)
    bag((-1.75, -0.5, 0), 0.85, col="A87B45")
    bag((1.7, -0.45, 0), 0.85, col="C0904F")
    coin_heap((0.2, -1.5, 0), 3, 0.4, 7, seed=4, spread=1.6)


@scene
def s_Coins30000():
    bag((0, 0.4, 0), 1.7)
    bag((-2.2, -0.3, 0), 1.1, col="A87B45")
    bag((2.2, -0.2, 0), 1.1, col="C0904F")
    bag((-1.0, -1.9, 0), 0.8, col="B5834B")
    bag((1.1, -1.9, 0), 0.8, col="A87B45")
    coin_heap((0, -2.6, 0), 4, 0.42, 9, seed=5, spread=2.2)


@scene
def s_CoinsStarter():
    chest((0, 0, 0), 1.0, open_deg=70)
    coin_heap((0, 0.0, 0.88), 3, 0.38, 6, seed=6, spread=0.5)
    coin((0.9, -1.2, 0.1), 0.36, rot=(80, 0, 30))
    coin((-1.0, -1.1, 0.1), 0.36, rot=(85, 0, -20))


@scene
def s_CoinsExplorer():
    chest((0, 0, 0), 1.45, open_deg=75)
    coin_heap((0, 0.0, 1.3), 4, 0.5, 8, seed=7, spread=0.7)
    bag((-2.5, -0.6, 0), 0.95, col="A87B45")
    coin_heap((2.5, -0.9, 0), 3, 0.4, 6, seed=8, spread=1.2)


# --- passes -----------------------------------------------------------------------------------------------------------
@scene
def s_VIP():
    crown((0, 0, 0.5), 1.6)
    cyl((0, 0, 0.2), 1.9, 0.4, hex_lin("7A4DC4"), r2=1.7, bevel=0.04, rough=0.4)
    coin((2.1, -0.6, 0.55), 0.55, rot=(80, 0, 10))
    coin((-2.1, -0.5, 0.55), 0.55, rot=(80, 0, -10))
    sparkle((2.0, -1.0, 2.2), 0.45)
    sparkle((-2.0, -1.0, 2.0), 0.35)


@scene
def s_DoubleXP():
    star((-0.9, 0, 1.3), 1.5, rot=(0, 0, 8))
    star((1.2, -0.7, 1.0), 1.3, rot=(0, 0, -10))
    star((0.2, 0.3, 3.2), 0.8, rot=(0, 0, 0))


@scene
def s_DoubleZoo():
    load("decor/pen_savanna_3", (0, 1.2, 0), 0, 0.42)
    load_fit(A + "zebra", 1.5, (0.2, 1.0, 0.63), -30)
    coin((-1.5, -2.4, 1.3), 1.3, rot=(88, 0, 10))
    coin((1.2, -2.8, 1.3), 1.3, rot=(88, 0, -10))


@scene
def s_MountSlot():
    load_fit(A + "buffalo", 3.8, (-0.6, 0, 0), -30)
    P = [(-.3, 1), (.3, 1), (.3, .3), (1, .3), (1, -.3), (.3, -.3), (.3, -1), (-.3, -1), (-.3, -.3), (-1, -.3), (-1, .3), (-.3, .3)]
    prism(P, 0.5, (3.3, -1.6, 2.6), hex_lin("3DC46A"), bevel=0.12, scale=1.2, rough=0.35, coat=0.4)


@scene
def s_CustomPack():
    cowboy_hat((0, 0, 0.2), 1.5, rot=(8, 0, 0))
    cyl((-1.9, -0.2, 0.3), 0.75, 0.5, hex_lin("E8374A"), r2=0.5, rough=0.8)
    cyl((-1.9, -0.2, 0.3), 0.75, 0.52, hex_lin("F6F0E4"), r2=0.5, rough=0.8, seg=3)
    star((1.9, -0.6, 1.0), 0.55, rot=(0, 0, 10))
    ball((1.9, -0.6, 0.2), 0.01, WHITE)


@scene
def s_DailyBonus():
    cube((0, 0, 1.4), (2.6, 0.3, 2.6), hex_lin("FBF6EA"), bevel=0.12, rough=0.6)
    cube((0, -0.02, 2.4), (2.6, 0.34, 0.8), hex_lin("E8374A"), bevel=0.1, rough=0.5)
    for x in (-0.7, 0.7):
        cyl((x, -0.18, 2.85), 0.1, 0.5, hex_lin("D9D9DE"), rot=(0, 0, 0), metal=0.7, rough=0.3)
    star((0, -0.3, 1.0), 0.65, rot=(0, 0, 0))
    coin((1.7, -1.2, 0.4), 0.6, rot=(75, 0, -15))
    cube((-1.9, -0.9, 0.45), (0.9, 0.9, 0.9), hex_lin("3C8DF0"), bevel=0.05)
    cube((-1.9, -0.9, 0.95), (1.0, 1.0, 0.18), hex_lin("2D6EC4"), bevel=0.04)
    cube((-1.9, -0.9, 0.55), (0.16, 0.96, 0.96), hex_lin("F6B91E"), bevel=0.02, **GOLD_M)


@scene
def s_SeasonPremium():
    prism([(-1.6, 1.0), (1.6, 1.0), (1.6, 0.35), (1.35, 0.0), (1.6, -0.35), (1.6, -1.0), (-1.6, -1.0), (-1.6, -0.35),
           (-1.35, 0.0), (-1.6, 0.35)], 0.3, (0, 0, 1.4), hex_lin("7A4DC4"), rot=(0, 0, 0), bevel=0.1, scale=1.1,
          rough=0.35, coat=0.4)
    star((0, -0.25, 1.4), 0.75, rot=(0, 0, 0))
    gem((2.1, -0.9, 0.7), 0.5, "E8374A")
    gem((-2.1, -0.9, 0.55), 0.42, "3C8DF0")
    torus((-0.2, -1.5, 0.15), 0.8, 0.09, hex_lin("E8C27A"), rough=0.6)
    sparkle((1.9, 0.2, 2.9), 0.45)
    sparkle((-1.9, 0.2, 2.7), 0.35)


@scene
def s_ZooPack():
    load("decor/pen_ruins_3", (0, 1.6, 0), 0, 0.42)
    load_fit(A + "lion", 1.5, (0.2, 1.4, 0.63), -30)
    chest((0, -2.4, 0), 1.0, open_deg=65)
    coin_heap((0, -2.4, 0.88), 3, 0.34, 6, seed=9, spread=0.5)


@scene
def s_ZooRename():
    for x in (-1.5, 1.5):
        cube((x, 0, 1.0), (0.3, 0.3, 2.0), hex_lin("7A4A25"), bevel=0.06, rough=0.8)
    cube((0, -0.2, 1.7), (3.7, 0.28, 1.4), hex_lin("D8A55E"), bevel=0.1, rough=0.7)
    cube((0, -0.36, 1.7), (3.1, 0.08, 0.9), hex_lin("F3E3BD"), bevel=0.04, rough=0.7)
    # crayon incline
    cyl((1.9, -1.2, 0.9), 0.14, 2.0, hex_lin("F6B91E"), rot=(0, 30, 20), seg=6, rough=0.5)
    cyl((1.35, -1.12, 1.78), 0.14, 0.32, hex_lin("F0C998"), rot=(0, 30, 20), seg=6, r2=0.01, rough=0.6)
    cyl((2.45, -1.28, 0.02), 0.01, 0.01, WHITE)
    star((-1.0, -0.45, 1.7), 0.28, rot=(0, 0, 0))


# --- confort ----------------------------------------------------------------------------------------------------------
@scene
def s_Revive():
    heart((0, 0, 1.6), 1.7)
    torus((0, 0, 1.55), 2.3, 0.1, hex_lin("FFE680"), rot=(90, 0, 0), rough=0.3, emit=0.8)
    torus((0, 0, 0.25), 1.9, 0.12, hex_lin("FFE680"), rot=(0, 0, 0), rough=0.3, emit=0.8)
    sparkle((2.1, -0.4, 3.0), 0.45)
    sparkle((-2.2, -0.4, 2.4), 0.35)
    sparkle((1.6, -0.4, 0.3), 0.3)


def mule(loc=(0, 0, 0), length=3.6, rot=-35):
    brown = (150, 112, 78)
    r = load_fit(A + "zebra", length, loc, rot, recolor=skin_recolor(brown, ("1B1712", "FFFFFF", "141210", "1E1B19")))
    mn, mx = bbox_of(descendants(r))
    cx, cy = (mn.x + mx.x) / 2, (mn.y + mx.y) / 2
    top = mx.z * 0.64
    ang = math.radians(rot)
    # selle : couverture rouge + sacoches de chaque cote (axe longitudinal = direction -Y tournee)
    ux, uy = -math.sin(ang), math.cos(ang)  # direction « avant » approximative du modele
    side = (math.cos(ang), math.sin(ang))
    cube((cx, cy, top), (1.3, 0.9, 0.18), hex_lin("D9483B"), rot=(0, 0, rot), bevel=0.05, rough=0.8)
    for sgn in (-1, 1):
        bx, by = cx + side[0] * 0.62 * sgn, cy + side[1] * 0.62 * sgn
        cube((bx, by, top - 0.45), (0.38, 0.85, 0.85), hex_lin("B5834B"), rot=(0, 0, rot), bevel=0.08, rough=0.85)
        cube((bx, by, top - 0.1), (0.42, 0.9, 0.16), hex_lin("7A4A25"), rot=(0, 0, rot), bevel=0.04, rough=0.85)
    return r, (cx, cy, top)


@scene
def s_MissionMule():
    r, (cx, cy, top) = mule(length=4.6)
    # parchemin de mission roule sur la selle + coche verte
    cyl((cx, cy, top + 0.35), 0.17, 1.0, hex_lin("F3E3BD"), rot=(0, 90, 200), rough=0.7)
    cube((cx - 3.4, cy - 1.0, 1.6), (1.2, 0.18, 1.5), hex_lin("F3E3BD"), rot=(0, 0, 8), bevel=0.06, rough=0.7)
    cube((cx - 3.4, cy - 1.12, 1.6), (0.75, 0.05, 0.12), hex_lin("3DC46A"), rot=(0, 0, 8), bevel=0.0)
    cube((cx - 3.4, cy - 1.12, 1.3), (0.75, 0.05, 0.12), hex_lin("3DC46A"), rot=(0, 0, 8), bevel=0.0)
    cube((cx - 3.4, cy - 1.12, 1.9), (0.75, 0.05, 0.12), hex_lin("3DC46A"), rot=(0, 0, 8), bevel=0.0)
    star((cx + 3.0, cy - 0.8, 2.6), 0.5, rot=(0, 0, 0))


@scene
def s_FirstRodeoPack():
    chest((0, 0, 0), 1.5, open_deg=75)
    coin_heap((0, 0, 1.35), 4, 0.5, 8, seed=11, spread=0.7)
    cowboy_hat((-3.0, -1.2, 0.0), 0.9, rot=(0, 0, 15))
    r, _ = mule((3.4, -0.4, 0), 2.6, -35)
    star((0.0, -1.9, 0.9), 0.55, rot=(0, 0, 0))


# --- skins ------------------------------------------------------------------------------------------------------------
def pedestal(r=2.4):
    cyl((0, 0, 0.12), r, 0.24, hex_lin("EDE3CF"), r2=r * 0.95, bevel=0.03, rough=0.7)


@scene
def s_SkinGold():
    tier_animal(A + "lion", (255, 205, 60), LION_KEEP, 4.0, "gold")
    sparkle((2.0, -1.2, 3.0), 0.45)
    sparkle((-2.0, -1.2, 2.2), 0.3)


@scene
def s_SkinNeon():
    tier_animal(A + "zebra", (60, 255, 190), ZEB_KEEP, 4.0, "neon")
    sparkle((2.0, -1.2, 3.4), 0.4, "CCFFEE")


@scene
def s_SkinCrystal():
    tier_animal(A + "elephant", (150, 225, 255), ELE_KEEP, 4.0, "crystal")
    sparkle((2.0, -1.2, 3.8), 0.45, "FFFFFF")
    sparkle((-2.2, -1.0, 2.6), 0.3, "FFFFFF")


@scene
def s_MythicAnimal():
    tier_animal(A + "tiger", (255, 70, 200), TIG_KEEP, 4.0, "mythic")
    sparkle((2.0, -1.2, 3.0), 0.45, "FFD0F0")
    sparkle((-2.0, -1.2, 2.4), 0.3, "FFD0F0")


@scene
def s_SkinPack3():
    tier_animal(A + "lion", (255, 205, 60), LION_KEEP, 3.0, "gold", (-2.7, 1.4, 0), -20)
    tier_animal(A + "elephant", (150, 225, 255), ELE_KEEP, 3.0, "crystal", (2.7, 1.4, 0), -40)
    tier_animal(A + "zebra", (60, 255, 190), ZEB_KEEP, 3.2, "neon", (0, -1.6, 0), -32)


def boss(rgb, n_stars):
    rock((0, 0.4, 0), 0.42)
    bpy.context.view_layer.update()
    mn, mx = bbox_of([o for o in bpy.context.scene.objects if o.type == "MESH"])
    r = load_fit(A + "lion", 3.4, (0, 0.4, mx.z - 0.1), -32, recolor=skin_recolor(rgb, LION_KEEP))
    for o in descendants(r):
        if o.type == "MESH":
            for m in o.data.materials:
                b = m.node_tree.nodes.get("Principled BSDF")
                b.inputs["Roughness"].default_value = 0.35
                b.inputs["Metallic"].default_value = 0.25
    w = 0.95
    x0 = -(n_stars - 1) * w / 2
    for i in range(n_stars):
        star((x0 + i * w, -0.4, 4.6), 0.42, rot=(0, 0, 0))


@scene
def s_BossClassique():
    boss((205, 205, 205), 1)


@scene
def s_BossRare():
    boss((70, 140, 255), 2)


@scene
def s_BossEpique():
    boss((180, 90, 255), 3)


@scene
def s_BossLegendaire():
    boss((255, 150, 30), 4)


KEYS = ["VIP", "DoubleXP", "DoubleZoo", "MountSlot", "CustomPack", "DailyBonus", "SeasonPremium", "CoinsStarter",
        "CoinsExplorer", "Coins500", "Coins2500", "Coins10000", "Coins30000", "ZooPack", "Revive", "SkinGold",
        "SkinNeon", "SkinCrystal", "MythicAnimal", "SkinPack3", "BossClassique", "BossRare", "BossEpique",
        "BossLegendaire", "ZooRename", "MissionMule", "FirstRodeoPack"]

if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    out = args[0]
    os.makedirs(out, exist_ok=True)
    keys = args[1:] or KEYS
    for k in keys:
        V.reset()
        S[k]()
        V.frame(size=SIZE, samples=SMP)
        K = V.K
        K.render(os.path.join(out, k + ".png"))
        print("rendu", k, flush=True)
