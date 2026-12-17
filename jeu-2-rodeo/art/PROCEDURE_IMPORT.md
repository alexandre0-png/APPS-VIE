# Procédure d'import (Blender -> Roblox)

1. Modèles : générer les FBX avec les scripts `blender/make_*.py` (historique v1 ; chaîne actuelle `v5_*`, voir `blender/README.md`), échelle 1 unité = 1 stud, devant = -Y, vers `art/out/models/` (îles 1 et 2) ou `art/out/models_iles/` (îles 3 à 5).
2. Import Roblox : `blender/upload_models.py` ou `tools/blender/upload_islands.py` (Assets API) ; les ids sont écrits dans `art/out/assets_ids*.json` puis reportés dans `Assets.lua` / `Catalog` ; noter l'ID dans obsidian-studio/Assets/Assets-crees.md.
3. Decals : téléverser le PNG via l'API Decal (même procédure que les lots existants) ; noter l'ID. Pour afficher l'image : lire Decal.Texture après InsertService:LoadAsset (voir Assets-crees.md, note sur les Decal). Liste des décals à produire : `art/MANIFEST.json` et `art/briefs/`.
4. Rien n'est publié publiquement : publication privée seulement, après accord de l'utilisateur pour le lieu 92973490999349.
