# Genere src/ReplicatedStorage/WildRush/UIImages.lua a partir de art/out/icones/ids_icones.json (lot art4) et de
# art/out/pictos/ids_pictos.json (lot pictos, s'il existe). Une seule table UIImages.Icons (jamais redeclaree).
# Seuls les ids dont la moderation est « Approved » sont ecrits ; les autres restent absents (repli nil cote UI).
# Usage : python3 tools/blender/gen_uiimages.py
import json, os

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
IDS = json.load(open(os.path.join(ROOT, "art", "out", "icones", "ids_icones.json")))
_PJ = os.path.join(ROOT, "art", "out", "pictos", "ids_pictos.json")
PIDS = json.load(open(_PJ)) if os.path.exists(_PJ) else {}
_IJ = os.path.join(ROOT, "art", "out", "identite", "ids_identite.json")  # lot identite des menus (v9_identite.py)
IIDS = json.load(open(_IJ)) if os.path.exists(_IJ) else {}
_clash = sorted((set(IDS) & set(PIDS)) | (set(IDS) & set(IIDS)) | (set(PIDS) & set(IIDS)))
assert not _clash, "noms en double entre icones et pictos : %s" % _clash
OUT = os.path.join(ROOT, "src", "ReplicatedStorage", "WildRush", "UIImages.lua")
SPECIES = {
    "Buffalo": "buffle", "Zebra": "zebre", "Elephant": "elephant", "Giraffe": "girafe", "Lion": "lion", "Rhino": "rhinoceros",
    "Hippo": "hippopotame", "Ostrich": "autruche", "Crocodile": "crocodile", "Gorilla": "gorille", "Tiger": "tigre",
    "Vulture": "vautour",
}

ok = {k: v for k, v in IDS.items() if v.get("moderation") == "Approved" and v.get("assetId")}
pok = {k: v for k, v in PIDS.items() if v.get("moderation") == "Approved" and v.get("assetId")}
iok = {k: v for k, v in IIDS.items() if v.get("moderation") == "Approved" and v.get("assetId")}
lines = [
    "-- UIImages : images d'interface rendues avec Blender (lot art4 blender/v5_icones.py, lot pictos blender/v5_pictos.py),",
    "-- televersees en Image (Open Cloud).",
    "-- FICHIER GENERE par tools/blender/gen_uiimages.py depuis art/out/icones/ids_icones.json et art/out/pictos/ids_pictos.json :",
    "-- ne pas editer a la main.",
    "-- Seuls les ids « Approved » figurent ici. Repli : UIImages.get(nom) renvoie nil si l'image manque ; l'UI garde",
    "-- alors sa forme dessinee (texte, emoji, Frame). Les grandes images (coffres, caisse, especes) sont en 512 px ;",
    "-- le logo est en 1024x512, la banniere d'evenement en 1024x256 (centre vide pour le texte).",
    "local UIImages = {}",
    "",
    "UIImages.Icons = {",
]
for k in sorted(ok):
    lines.append('\t%s = "rbxassetid://%s",' % (k, ok[k]["assetId"]))
if pok:
    lines.append("\t-- lot pictos (blender/v5_pictos.py) : statuts, compteurs, avantages, raretes, biomes, cadres, niveaux, pastilles")
    lines.append("\t-- (usage de chaque cle : obsidian-studio/Jeux/Jeu-2-Rodeo-IMPL-PICTOS.md)")
    for k in sorted(pok):
        lines.append('\t%s = "rbxassetid://%s",' % (k, pok[k]["assetId"]))
if iok:
    lines.append("\t-- lot identite des menus (tools/blender/v9_identite.py) : planches, papier, ruban, boutons, tampons, medaillon")
    lines.append("\t-- (usage : obsidian-studio/Jeux/Jeu-2-Rodeo-IDENTITE-MENUS.md, module MenuSkin)")
    for k in sorted(iok):
        lines.append('\t%s = "rbxassetid://%s",' % (k, iok[k]["assetId"]))
lines += [
    "}",
    "",
    "-- Vignettes d'album par identifiant d'espece du jeu (AnimalConfig).",
    "UIImages.Species = {",
]
for sp in sorted(SPECIES):
    lines.append('\t%s = UIImages.Icons.espece_%s,' % (sp, SPECIES[sp]))
lines += [
    "}",
    "",
    "-- Renvoie l'id d'image (« rbxassetid://... ») ou nil si l'icone n'existe pas ou n'est pas approuvee.",
    "function UIImages.get(name: string): string?",
    "\treturn UIImages.Icons[name]",
    "end",
    "",
    "-- Affecte l'image a un ImageLabel/ImageButton si elle existe ; renvoie true si c'est fait (sinon l'UI garde son repli).",
    "function UIImages.apply(target: any, name: string): boolean",
    "\tlocal id = UIImages.Icons[name]",
    "\tif id == nil or target == nil then",
    "\t\treturn false",
    "\tend",
    "\ttarget.Image = id",
    "\treturn true",
    "end",
    "",
    "return UIImages",
    "",
]
open(OUT, "w").write("\n".join(lines))
print("UIImages.lua :", len(ok), "icones approuvees sur", len(IDS), ";", len(pok), "pictos approuves sur", len(PIDS))
