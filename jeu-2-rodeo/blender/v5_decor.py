# Rodeo Art V3, lot « decor » : decor de course (famille Decor, <= 8 pieces apres fusion par couleur), props, tuiles
# et batiments (famille Structure). Composants dans v5_kit_decor.py.
# Usage : /tmp/bpyenv/bin/python blender/v5_decor.py art/out/decor --preview art/out/preview/decor [id ...|prefixe*]
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from v5_kit_decor import *

# ================= DECOR DE COURSE (kinds de Scenery.lua) =================
@model("decor_acacia_a", kind="AcaciaA", biome="Savanna", target=10.4)
def _(): acacia(0, 0, 1.0, 0)

@model("decor_acacia_b", kind="AcaciaB", biome="Savanna", target=10.8)
def _(): acacia(0, 0, 1.15, 1)

@model("decor_baobab", kind="Baobab", biome="Savanna", target=11.4)
def _(): baobab(0, 0, 1.25)

@model("decor_termite_s", kind="TermiteSmall", biome="Savanna", target=2.8)
def _(): stepped_rock(0, 0, 1.0, size=1)

@model("decor_termite_m", kind="TermiteMound", biome="Savanna", target=7.6)
def _(): stepped_rock(0, 0, 1.25, size=2)

@model("decor_termite_l", kind="TermiteTall", biome="Savanna", target=11.0)
def _(): stepped_rock(0, 0, 1.25, size=3)

@model("decor_rock_big", kind="RockBig", biome="Any", target=5.8)
def _(): boulder(0, 0, 1.6)

@model("decor_rock_small", kind="RockSmall", biome="Any", target=1.6)
def _():
    rock("Rocher", ROCK, (0, 0, 0), (2.6, 2.2, 1.6), seed=21, jit=0.15)
    rock("RocherSombre", ROCK_D, (1.3, 0.6, 0), (1.1, 1.0, 0.7), seed=22)

@model("decor_grass_tuft", kind="GrassTuft", biome="Any", target=1.8)
def _(): tuft(0, 0, 1.6)

@model("decor_pebbles", kind="Pebble", biome="Any", target=0.9)
def _(): pebbles(0, 0, 1.3, c1=RROCK_D, c2=RROCK)

@model("decor_cactus", kind="Cactus", biome="Desert", target=6.0)
def _(): cactus(0, 0, 1.05)

@model("decor_cactus_small", kind="CactusSmall", biome="Desert", target=3.6)
def _(): cactus(0, 0, 0.62, arms=1, flower=False)

@model("decor_pine", kind="Pine", biome="Glacier", target=12.0)
def _(): pine(0, 0, 1.4)

@model("decor_pine_snow", kind="PineSnow", biome="Snow", target=12.0)
def _(): pine(0, 0, 1.4, snow=True)

@model("decor_palm", kind="JungleTreeTall", biome="Jungle", target=22.0)
def _(): palm(0, 0, 1.0)

@model("decor_bush", kind="Bush", biome="Jungle", target=3.3)
def _():
    bush(0, 0, 2.0)
    bush(1.6, 1.0, 1.2, c1=LEAF_D, c2=LEAF)

@model("decor_cherry", kind="Cherry", biome="GreatWall", target=8.0)
def _(): cherry(0, 0, 1.4)

# ================= PROPS (famille Decor : petits objets poses en nombre) =================
@model("prop_barrel", kind="Barrel", target=1.2)
def _(): barrel(0, 0, 1.0)

@model("prop_barrels", kind="Barrels", target=2.4)
def _():
    barrel(-0.5, 0, 1.0); barrel(0.5, 0.1, 1.0); barrel(0, 0.05, 1.0, z=1.2)

@model("prop_crate", kind="Crate", target=1.0)
def _(): crate(0, 0, 1.0)

@model("prop_crates", kind="Crates", target=2.0)
def _():
    crate(-0.55, 0, 1.0); crate(0.55, 0.1, 1.0, rot=0.15); crate(0, 0.05, 1.0, z=1.0, rot=-0.2)

@model("prop_haybales", kind="HayBales", target=1.8)
def _():
    haybale(-0.75, 0, 1.0); haybale(0.75, 0, 1.0); haybale(0, 0.05, 1.0, z=0.9, rot=0.1)

@model("prop_fence", kind="Fence", target=1.6)
def _():
    for x in (-2, 0, 2): boxb("Poteau", WOOD_D, x, 0, 0, 0.32, 0.32, 1.6, bev=0.25)
    for z in (0.55, 1.15): boxb("Lisse", WOOD, 0, 0, z, 4.4, 0.18, 0.24, bev=0.25)

@model("prop_fence_corner", kind="FenceCorner", target=1.6)
def _():
    for x, y in ((-2, 0), (0, 0), (2, 0), (2, 2), (2, 4)): boxb("Poteau", WOOD_D, x, y, 0, 0.32, 0.32, 1.6, bev=0.25)
    for z in (0.55, 1.15):
        boxb("Lisse", WOOD, 0, 0, z, 4.3, 0.18, 0.24, bev=0.25)
        boxb("Lisse", WOOD, 2, 2, z, 0.18, 4.3, 0.24, bev=0.25)

@model("prop_sign", kind="Sign", target=2.6)
def _():
    boxb("Poteau", WOOD_D, 0, 0, 0, 0.25, 0.25, 2.6, bev=0.25)
    poly("Fleche", WOOD_L, [(-0.2, 0), (1.1, 0), (1.45, 0.25), (1.1, 0.5), (-0.2, 0.5)], 0, 0.14, loc=(0, -0.15, 1.85), bev=0.03)
    poly("Fleche", WOOD, [(0.2, 0), (-1.1, 0), (-1.45, 0.25), (-1.1, 0.5), (0.2, 0.5)], 0, 0.14, loc=(0, -0.15, 1.2), bev=0.03)

@model("prop_flag", kind="Flag", target=4.2)
def _():
    boxb("Socle", ROCK_D, 0, 0, 0, 0.7, 0.7, 0.25, bev=0.2)
    cyl("Mat", METAL, (0, 0, 2.1), 0.08, 4.2, sides=6, bev=0)
    poly("Drapeau", RED, [(0, 0), (1.5, 0.15), (1.1, 0.45), (1.5, 0.8), (0, 0.9)], 0, 0.06, loc=(0.06, 0, 3.15))

@model("prop_campfire", kind="Campfire", target=1.3)
def _():
    for k in range(7):
        a = k * 2 * math.pi / 7
        rock("Pierre", ROCK, (math.cos(a) * 0.85, math.sin(a) * 0.85, 0), (0.5, 0.45, 0.35), seed=k)
    beam("Buche", TRUNK, (-0.6, -0.3, 0.15), (0.6, 0.3, 0.15), 0.25)
    beam("Buche", TRUNK, (-0.5, 0.45, 0.15), (0.5, -0.45, 0.15), 0.25)
    cone("Flamme", ORANGE, (0, 0, 0.3 + 0.5), 0.5, 1.0, sides=5)
    cone("FlammeJaune", YELLOW, (0.05, -0.08, 0.3 + 0.38), 0.3, 0.76, sides=5)

@model("prop_lantern", kind="Lantern", target=3.6)
def _():
    # lanterne sur poteau (camp minier, banquise, muraille) : socle de pierre, poteau de bois coiffe, potence de fer
    # avec jambe de force, lanterne vitree a montants de fer, verre jaune chaud (Feu), chapeau pyramidal et anneau.
    boxb("Socle", ROCK_D, 0, 0, 0, 0.9, 0.9, 0.32, bev=0.2)
    boxb("Poteau", WOOD_D, 0, 0, 0.32, 0.3, 0.3, 3.3, bev=0.25)
    cone("Poteau", WOOD_D, (0, 0, 3.62 + 0.12), 0.26, 0.24, sides=4, rot=(0, 0, math.pi / 4))
    boxb("Potence", METAL_D, 0.55, 0, 3.22, 1.2, 0.12, 0.14, bev=0.2)
    beam("Potence", METAL_D, (0.12, 0, 2.62), (0.72, 0, 3.24), 0.09, bev=0.1)
    lx = 1.0
    boxb("Potence", METAL_D, lx, 0, 3.0, 0.06, 0.06, 0.24, bev=0.0)  # crochet
    boxb("Cadre", METAL_D, lx, 0, 2.05, 0.56, 0.56, 0.1, bev=0.2)  # fond
    for dx in (-0.24, 0.24):
        for dy in (-0.24, 0.24):
            boxb("Cadre", METAL_D, lx + dx, dy, 2.15, 0.07, 0.07, 0.56, bev=0.0)
    boxb("Feu", "FFD36B", lx, 0, 2.15, 0.44, 0.44, 0.56, bev=0.15)
    cone("Cadre", METAL_D, (lx, 0, 2.71 + 0.14), 0.46, 0.28, sides=4, rot=(0, 0, math.pi / 4))

# ================= TUILES DE SOL (blocs biseautes 4 x 4) =================
@model("tile_grass", family="Structure", kind="TileGrass", target=4)
def _():
    boxb("Terre", DIRT, 0, 0, 0, 4, 4, 1.6, bev=0.08)
    boxb("TerreSombre", DIRT_D, 0, 0, 0, 3.96, 3.96, 0.5, bev=0.04)
    boxb("Herbe", GRASS, 0, 0, 1.6, 4.02, 4.02, 0.5, bev=0.15)
    for x, y, h in ((-1.98, -0.8, 0.5), (0.6, -1.98, 0.35), (1.98, 0.9, 0.4), (-1.0, -1.98, 0.3)):
        boxb("Herbe", GRASS, x, y, 1.6 - h, 0.5 if abs(x) > 1.9 else 0.7, 0.7 if abs(x) > 1.9 else 0.5, h, bev=0.1)
    tuft(-0.9, 0.8, 0.6, z=2.1); tuft(1.0, -0.6, 0.5, z=2.1)

@model("tile_sand", family="Structure", kind="TileSand", target=4)
def _():
    boxb("Sable", SAND, 0, 0, 0, 4, 4, 2.1, bev=0.1)
    for z in (0.55, 1.2): boxb("SableSombre", SAND_D, 0, 0, z, 4.02, 4.02, 0.14, bev=0.0)
    boxb("SableClair", SAND_L, -0.6, 0.5, 2.1, 1.6, 1.2, 0.08, bev=0.0)

@model("tile_ice", family="Structure", kind="TileIce", target=4)
def _():
    boxb("Glace", ICE, 0, 0, 0, 4, 4, 1.6, bev=0.1)
    boxb("GlaceSombre", ICE_D, 0, 0, 0, 3.96, 3.96, 0.6, bev=0.05)
    boxb("Neige", SNOW, 0, 0, 1.6, 4.04, 4.04, 0.5, bev=0.25)
    for x, y in ((-1.4, -2.0), (0.9, -2.0), (2.0, 0.4)):
        boxb("Neige", SNOW, x, y, 1.25, 0.9 if abs(x) < 1.9 else 0.4, 0.4 if abs(x) < 1.9 else 0.9, 0.5, bev=0.3)

@model("tile_water", family="Structure", kind="TileWater", target=4)
def _():
    boxb("Berge", SAND_D, 0, 0, 0, 4, 4, 1.6, bev=0.08)
    boxb("Eau", WATER, 0, 0, 1.6, 4.0, 4.0, 0.3, bev=0.1)
    for x, y, w in ((-0.8, 0.6, 1.4), (0.9, -0.9, 1.0)): boxb("Reflet", WATER_L, x, y, 1.9, w, 0.18, 0.03, bev=0.0)

@model("prop_finish_arch", kind="FinishArch", target=7.0)
def _():
    for k in (-1, 1):
        boxb("Poteau", WOOD_D, k * 4.6, 0, 0, 0.6, 0.6, 7.0, bev=0.2)
        boxb("Socle", ROCK_D, k * 4.6, 0, 0, 1.0, 1.0, 0.5, bev=0.2)
    n = 10
    for i in range(n):
        for j in range(2):
            boxb("Damier", WHITE if (i + j) % 2 == 0 else BLACK, -4.3 + (i + 0.5) * 0.86, 0, 5.4 + j * 0.7, 0.86, 0.16, 0.7, bev=0.0)
    boxb("Barre", WOOD_D, 0, 0, 6.8, 9.8, 0.3, 0.3, bev=0.2)

@model("prop_bridge", kind="Bridge", target=1.6)
def _():
    for i in range(9):
        y = -3.2 + i * 0.8
        z = 0.5 + 0.45 * math.cos((y / 3.6) * math.pi / 2)
        boxb("Planche", WOOD_L if i % 2 == 0 else WOOD, 0, y, z - 0.1, 3.0, 0.72, 0.18, bev=0.2)
    for k in (-1, 1):
        for y in (-3.4, 0, 3.4):
            z = 0.5 + 0.45 * math.cos((y / 3.6) * math.pi / 2)
            boxb("Poteau", WOOD_D, k * 1.55, y, 0, 0.26, 0.26, z + 0.95, bev=0.2)
        for y0, y1 in ((-3.4, 0), (0, 3.4)):
            z0 = 0.5 + 0.45 * math.cos((y0 / 3.6) * math.pi / 2); z1 = 0.5 + 0.45 * math.cos((y1 / 3.6) * math.pi / 2)
            beam("Rampe", WOOD, (k * 1.55, y0, z0 + 0.8), (k * 1.55, y1, z1 + 0.8), 0.16, 0.2)

@model("prop_cart", kind="Cart", target=2.2)
def _():
    boxb("Caisse", WOOD_L, 0, 0, 0.75, 2.2, 3.2, 0.9, bev=0.1)
    boxb("Fond", WOOD, 0, 0, 0.62, 2.3, 3.3, 0.16, bev=0.2)
    for k in (-1, 1):
        for y in (-1.0, 1.0):
            cyl("Roue", WOOD_D, (k * 1.25, y, 0.62), 0.62, 0.18, sides=10, rot=(0, math.pi / 2, 0), bev=0.1)
            cyl("Moyeu", METAL_D, (k * 1.36, y, 0.62), 0.18, 0.14, sides=6, rot=(0, math.pi / 2, 0), bev=0.0)
    beam("Timon", WOOD_D, (0, -1.6, 0.8), (0, -3.0, 0.5), 0.18)
    haybale(0, 0.2, 0.9, z=1.65)

@model("prop_rails", kind="Rails", target=0.4)
def _():
    for i in range(6): boxb("Traverse", WOOD, 0, -2.5 + i, 0, 2.2, 0.4, 0.18, bev=0.2)
    for k in (-1, 1): boxb("Rail", METAL, k * 0.7, 0, 0.18, 0.14, 6.2, 0.2, bev=0.2)

@model("prop_minecart", kind="MineCart", target=1.9)
def _():
    for i in range(4): boxb("Traverse", WOOD, 0, -1.8 + i * 1.2, 0, 2.2, 0.4, 0.18, bev=0.2)
    for k in (-1, 1): boxb("Rail", METAL, k * 0.7, 0, 0.18, 0.14, 4.4, 0.2, bev=0.2)
    poly("Wagon", METAL_D, [(-0.75, 0), (0.75, 0), (1.0, 1.0), (-1.0, 1.0)], 0, 2.2, loc=(0, 0, 0.62))
    for k in (-1, 1):
        for y in (-0.7, 0.7):
            cyl("Roue", BLACK, (k * 0.72, y, 0.5), 0.3, 0.14, sides=8, rot=(0, math.pi / 2, 0), bev=0.0)
    boxb("Minerai", "C9A13A", 0, 0, 1.45, 1.6, 1.8, 0.3, bev=0.4)

# ================= BATIMENTS (famille Structure ; petits et modulaires) =================
@model("bld_barn", family="Structure", kind="Barn", target=8)
def _(): barn(0, 0, 1.0)

@model("bld_saloon", family="Structure", kind="Saloon", target=8)
def _(): saloon(0, 0, 1.0)

@model("bld_market_stall", family="Structure", kind="MarketStall", target=5)
def _(): market_stall(0, 0, 1.0)

@model("bld_watchtower", family="Structure", kind="Watchtower", target=5)
def _(): watchtower(0, 0, 1.0)

@model("bld_windmill", family="Structure", kind="Windmill", target=5)
def _(): windmill(0, 0, 1.0)

@model("bld_lighthouse", family="Structure", kind="Lighthouse", target=5)
def _(): lighthouse(0, 0, 1.0)

@model("bld_ruin_arch", family="Structure", kind="RuinArch", target=8)
def _(): ruin_arch(0, 0, 1.0)

@model("bld_temple", family="Structure", kind="Temple", target=9)
def _(): temple(0, 0, 1.0)

@model("bld_pyramid", family="Structure", kind="Pyramid", target=9)
def _(): pyramid(0, 0, 1.0)

@model("bld_shelter", family="Structure", kind="Shelter", target=3.5)
def _(): shelter(0, 0, 1.0)

finish("decor")
