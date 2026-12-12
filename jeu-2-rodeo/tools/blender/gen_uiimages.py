# Genere src/ReplicatedStorage/WildRush/UIImages.lua a partir de art/out/icones/ids_icones.json (lot art4).
# Seuls les ids dont la moderation est « Approved » sont ecrits ; les autres restent absents (repli nil cote UI).
# Usage : python3 tools/blender/gen_uiimages.py
import json, os

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
IDS = json.load(open(os.path.join(ROOT, "art", "out", "icones", "ids_icones.json")))
OUT = os.path.join(ROOT, "src", "ReplicatedStorage", "WildRush", "UIImages.lua")
SPECIES = {
    "Buffalo": "buffle", "Zebra": "zebre", "Elephant": "elephant", "Giraffe": "girafe", "Lion": "lion", "Rhino": "rhinoceros",
    "Hippo": "hippopotame", "Ostrich": "autruche", "Crocodile": "crocodile", "Gorilla": "gorille", "Tiger": "tigre",
    "Vulture": "vautour",
}

ok = {k: v for k, v in IDS.items() if v.get("moderation") == "Approved" and v.get("assetId")}
lines = [
    "-- UIImages : images d'interface rendues avec Blender (lot art4, blender/v5_icones.py) et televersees en Image (Open Cloud).",
    "-- FICHIER GENERE par tools/blender/gen_uiimages.py depuis art/out/icones/ids_icones.json : ne pas editer a la main.",
    "-- Seuls les ids « Approved » figurent ici. Repli : UIImages.get(nom) renvoie nil si l'image manque ; l'UI garde",
    "-- alors sa forme dessinee (texte, emoji, Frame). Les grandes images (coffres, caisse, especes) sont en 512 px ;",
    "-- le logo est en 1024x512, la banniere d'evenement en 1024x256 (centre vide pour le texte).",
    "local UIImages = {}",
    "",
    "UIImages.Icons = {",
]
for k in sorted(ok):
    lines.append('\t%s = "rbxassetid://%s",' % (k, ok[k]["assetId"]))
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
print("UIImages.lua :", len(ok), "ids approuves sur", len(IDS))
