# Génère Config/SlotIcons.luau depuis assets/icons_slots/ids.json (icônes 3D des emplacements d'équipement).
import json, os
A = os.path.join(os.path.dirname(__file__), ".."); d = json.load(open(os.path.join(A, "icons_slots", "ids.json")))
L = ["--!strict", "-- GÉNÉRÉ par assets/src/gen_slot_icons.py : ne pas éditer. Icône par emplacement d'équipement (Config/Items.Slots), rendu Blender 256 px.", "local SlotIcons = {", "\tImages = {"]
for k in sorted(d):
    if d[k].get("id") and d[k].get("mod") == "Approved": L.append(f'\t\t{k[5:]} = "rbxassetid://{d[k]["id"]}",')
L += ["\t} :: { [string]: string },", "}", "", "return SlotIcons", ""]
open(os.path.join(A, "..", "src", "ReplicatedStorage", "Config", "SlotIcons.luau"), "w").write("\n".join(L))
