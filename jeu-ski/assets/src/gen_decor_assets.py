# Régénère Config/DecorAssets.luau depuis assets/models/ids.json.
import json, os
A = os.path.join(os.path.dirname(__file__), ".."); d = json.load(open(os.path.join(A, "models", "ids.json")))
L = ["--!strict", "-- Config/DecorAssets : modèles Blender du décor, téléversés comme Models (Open Cloud) sur le compte du créateur ; tous Approved à l'envoi.",
     "-- Chargement serveur : InsertService:LoadAsset(id) (le modèle appartient au créateur de l'expérience), à ranger dans ServerStorage/DecorModels/<nom>.",
     "-- Les noms sont ceux de Config/DecorModels (+ variantes _LOD1 et le lot « monde vivant » : docs/MONDE-VIVANT-MODELES.md). Pièces `Nom__RRGGBB` : teinte par suffixe.",
     "-- Source des ids : assets/models/ids.json (régénérer : python3 assets/src/models_upload_ski.py puis gen_decor_assets.py). Rien n'est vérifié en jeu.", "local DecorAssets = {"]
for k in sorted(d): L.append(f"\t{k} = {d[k]['id']},")
L += ["}", "", "return DecorAssets", ""]
open(os.path.join(A, "..", "src", "ReplicatedStorage", "Config", "DecorAssets.luau"), "w").write("\n".join(L)); print(len(d))
