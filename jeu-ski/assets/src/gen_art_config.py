# Génère Config/ArtAssets.luau depuis assets/art/ids.json (visuels de présentation Blender, sans texte).
import json, os
A = os.path.join(os.path.dirname(__file__), ".."); d = json.load(open(os.path.join(A, "art", "ids.json")))
L = ["--!strict", "-- GÉNÉRÉ par assets/src/gen_art_config.py : ne pas éditer. Visuels de présentation (rendus Blender, 1024 px max, sans texte).", "local ArtAssets = {", "\tImages = {"]
for k in sorted(d):
    if d[k].get("id") and d[k].get("mod") == "Approved": L.append(f'\t\t{k} = "rbxassetid://{d[k]["id"]}",')
L += ["\t},", "}", "", "return ArtAssets", ""]
open(os.path.join(A, "..", "src", "ReplicatedStorage", "Config", "ArtAssets.luau"), "w").write("\n".join(L))
