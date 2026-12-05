# Procédure d'import (Blender -> Roblox)

1. Modèles : chaque `blender/build_*.py` (ou `make_animals.py`) produit un .blend ; exporter en FBX (échelle 1 unité = 1 stud, axes Y-up) vers `art/out/models/<id>.fbx`.
2. Vérifier : `tools/check_art.sh` liste les assets manquants par rapport à MANIFEST.json.
3. Import Roblox : Model (Creator Hub / Studio, Import 3D) ; noter l'ID de Model dans obsidian-studio/Assets/Assets-crees.md.
4. Decals : téléverser le PNG via l'API Decal (même procédure que les lots existants) ; noter l'ID. Pour afficher l'image : lire Decal.Texture après InsertService:LoadAsset (voir Assets-crees.md, note sur les Decal).
5. Rien n'est publié publiquement : publication privée seulement, après accord de l'utilisateur pour le lieu 92973490999349.
