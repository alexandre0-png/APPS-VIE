# Ecrit le bloc « Art V3 decor » de src/ReplicatedStorage/WildRush/Assets.lua a partir de art/out/decor/ids_decor.json.
# Seuls les ids « Approved » sont branches ; sinon l'ancien id (Assets.Legacy) ou rien (repli procedural).
# Usage : python3 blender/v5_assets_lua.py
import json, os, re
R = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
ids = json.load(open(os.path.join(R, "art/out/decor/ids_decor.json")))
LUA = os.path.join(R, "src/ReplicatedStorage/WildRush/Assets.lua")
OK = {k: int(v["assetId"]) for k, v in ids.items() if v.get("moderation") == "Approved" and v.get("assetId")}

LEGACY_DECOR = {"acacia_a": 89724348743135, "acacia_b": 103316058129625, "rock_a": 129844434780610, "rock_b": 138889005115791, "termite_mound": 75306880059404}
LEGACY_PEN = [137854786186684, 127621461697596, 88115787612262]
DECOR = [("acacia_a", "decor_acacia_a"), ("acacia_b", "decor_acacia_b"), ("rock_a", "decor_rock_big"), ("rock_b", "decor_rock_small"),
         ("termite_mound", "decor_termite_m"), ("termite_small", "decor_termite_s"), ("termite_tall", "decor_termite_l"),
         ("baobab", "decor_baobab"), ("cactus", "decor_cactus"), ("cactus_small", "decor_cactus_small"), ("pine", "decor_pine"),
         ("pine_snow", "decor_pine_snow"), ("palm", "decor_palm"), ("bush", "decor_bush"), ("cherry", "decor_cherry"),
         ("grass_tuft", "decor_grass_tuft"), ("pebbles", "decor_pebbles")]
BIOMES = ["Savanna", "Arctic", "Jungle", "Desert", "Mountain", "Ruins", "Farm", "Lake", "Taiga", "Plains", "Cherry", "Meadow"]

def tbl(prefix, keymap=None):
    rows = []
    for mid in sorted(OK):
        if mid.startswith(prefix):
            key = keymap(mid) if keymap else mid[len(prefix):]
            rows.append('\t%s = %d, -- %s' % (key, OK[mid], mid))
    return rows

L = ["-- BEGIN ART3 DECOR (genere par blender/v5_assets_lua.py depuis art/out/decor/ids_decor.json : ids « Approved » seulement)",
     "-- Decor de course (famille Decor, <= 8 pieces) : cles lues par Scenery.Biomes[...].Assets ; copies dans WildRushDecor par le serveur.",
     "Assets.Decor = {"]
for key, mid in DECOR:
    if mid in OK: L.append("\t%s = %d, -- %s" % (key, OK[mid], mid))
    elif key in LEGACY_DECOR: L.append("\t%s = %d, -- ancien modele v1 (%s non approuve)" % (key, LEGACY_DECOR[key], mid))
L.append("}")
L.append("-- Props (tonneaux, caisses, foin, clotures, panneau, drapeau, arche d'arrivee, pont, charrette, feu de camp, lanterne sur poteau, rails, wagon).")
L += ["Assets.Props = {"] + tbl("prop_") + ["}"]
L.append("-- Tuiles de sol 4 x 4 (herbe, sable, glace, eau), blocs biseautes pour le hub et les enclos.")
L += ["Assets.Tiles = {"] + tbl("tile_") + ["}"]
L.append("-- Batiments modulaires (famille Structure).")
L += ["Assets.Buildings = {"] + tbl("bld_") + ["}"]
L.append("-- Enclos-dioramas 11 x 11 par biome et par apparence (1 = niveaux 1-3, 2 = niveaux 4-6, 3 = niveaux 7-9 : Assets.penFor).")
L.append("Assets.PenBiome = {")
for b in BIOMES:
    lv = ["pen_%s_%d" % (b.lower(), i) for i in (1, 2, 3)]
    if all(m in OK for m in lv):
        L.append("\t%s = { %s }," % (b, ", ".join(str(OK[m]) for m in lv)))
L.append("}")
sav = ["pen_savanna_%d" % i for i in (1, 2, 3)]
pen = [OK[m] if m in OK else LEGACY_PEN[i] for i, m in enumerate(sav)]
L.append("-- Enclos generiques par niveau d'amelioration (1 a 3), clones par BoatFactory : enclos savane Art V3.")
L.append("Assets.Pen = { %s }" % ", ".join(str(p) for p in pen))
L.append("-- Anciens ids (retour arriere) : remettre ces valeurs dans Assets.Decor / Assets.Pen.")
L.append("Assets.Legacy = {")
L.append("\tDecor = {")
for k, v in LEGACY_DECOR.items(): L.append("\t\t%s = %d," % (k, v))
L.append("\t},")
L.append("\tPen = { %s }," % ", ".join(str(p) for p in LEGACY_PEN))
L.append("}")
L.append("-- END ART3 DECOR")
block = "\n".join(L) + "\n"

src = open(LUA).read()
if "-- BEGIN ART3 DECOR" in src:
    src = re.sub(r"-- BEGIN ART3 DECOR.*?-- END ART3 DECOR\n", lambda m: block, src, flags=re.S)
else:
    # remplace les anciennes definitions d'Assets.Decor et Assets.Pen par le bloc
    src = re.sub(r"Assets\.Decor = \{.*?\n\}\n", "", src, count=1, flags=re.S)
    src = re.sub(r"-- Enclos par niveau d'amelioration d'habitat \(1 a 3\)\.\nAssets\.Pen = \{[^\n]*\}\n", "", src, count=1)
    src = src.replace("\nAssets.Cannon = ", "\n" + block + "\nAssets.Cannon = ", 1)
open(LUA, "w").write(src)
print("Approved", len(OK), "sur", len(ids))
