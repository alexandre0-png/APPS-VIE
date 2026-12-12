# Jeu 2 : ART BIBLE V3 (Blender) — règles communes à tous les ateliers

Écrit le 2026-12-12. L'utilisateur veut « de vrais graphismes, faits avec Blender, pour tout ; marre des trucs moyens ». Cible de style : `reference-rodeo/art_planche_style_cible.jpg` (REGARDE-LA avec Read avant de modéliser), complétée par `reference-rodeo/ref*_planche.jpg` (jeu de course) et `zoo_ref_*.jpg` (zoo). La DA V2 (`Jeu-2-Rodeo-DIRECTION-ARTISTIQUE-V2.md`) reste valable pour la palette.

## Style
- Low-poly stylisé, volumes arrondis et propres (bevels discrets), silhouettes lisibles à petite taille, grandes têtes/yeux simples, palette saturée mais douce, ombrage lumineux chaud. Pas de textures : COULEUR PAR PIÈCE (voir « Nommage »). Pas de bruit, pas de détails minuscules.
- Chaque modèle doit être RECONNAISSABLE en vue de dessus inclinée à ~60° et à 12 % de la largeur d'écran.
- NE COPIE aucun asset d'un jeu existant (ni modèle, ni nom, ni logo) : mêmes principes de style, formes propres à nous.

## Outils
- Blender via `/tmp/bpyenv/bin/python` (bpy 5.3.0 installé ; sinon `python3 -m venv /tmp/bpyenv && /tmp/bpyenv/bin/pip install bpy`). Scripts versionnés dans `jeu-2-rodeo/blender/` avec préfixe `v5_` (un script par lot de modèles, fonctions partagées dans `v5_kit.py` : si un autre atelier l'a déjà créé, crée plutôt ton propre `v5_kit_<ton_lot>.py` pour éviter les conflits).
- Partir des fonctions de `jeu-2-rodeo/blender/rodeo_kit.py` et de `jeu-2-rodeo/tools/blender/make_islands_v1.py` (export FBX, nommage, couleurs) : réutilise leurs RÉGLAGES D'EXPORT À L'IDENTIQUE (axes, unités). Les FBX sont normalisés à l'import par `AssetGauge` (taille, pivot), mais ne dépends pas de la taille absolue : modélise en mètres réalistes (1 unité = 1 m), pieds à z=0, centre en x=y=0, avant du modèle vers -Y Blender comme les modèles existants (vérifie dans make_islands_v1.py quel axe est « avant » et garde le même).
- RENDU DE CONTRÔLE OBLIGATOIRE : rends chaque modèle en PNG (Workbench ou EEVEE, fond uni clair, vue 3/4 haut + vue de dessus, 640 px) dans `jeu-2-rodeo/art/out/preview/<lot>/`, LIS les images avec l'outil Read, compare à la planche cible et ITÈRE jusqu'à un résultat propre. Fais une planche contact par lot (`<lot>_planche.png`) que tu relis aussi. Un modèle « moyen » doit être refait.

## Nommage et rig (contrat avec le code)
- Chaque pièce est un objet maillage séparé, nommé `NomPièce__RRGGBB` (couleur hex en suffixe : `Corps__8B5A2B`). Roblox ignore les couleurs FBX : le jeu lit ce suffixe (PartColor) et le convertit en `Color`.
- Animaux : pièces nommées pour l'animation par parties (lis `jeu-2-rodeo/src/ReplicatedStorage/WildRush/AnimGroups.lua`, `AnimProfiles.lua`, `AnimalRig.lua` et `obsidian-studio/Jeux/Jeu-2-Rodeo-ANIMAUX-CABLAGE.md`) : au minimum `Corps`, `Tete`, `Cou` (si long), `Queue`, quatre pattes `Patte_AvG`, `Patte_AvD`, `Patte_ArG`, `Patte_ArD` (bipèdes : `Jambe_G`, `Jambe_D`, ailes `Aile_G`/`Aile_D` pour les oiseaux), oreilles/cornes/crinière/trompe/défenses comme pièces séparées ; l'ORIGINE de chaque pièce mobile est à son articulation (épaule/hanche/base du cou) pour que le rig tourne autour du bon point. Vérifie avec le fixture `jeu-2-rodeo/tests/data/voxel_v1_parts.json` et les mots-clés d'AnimGroups que chaque pièce est classée correctement (test fourni plus bas).
- Limites AssetGauge (`AssetGauge.lua`) : animal ≤ 80 pièces, ≤ ~3 500 triangles ; décor (arbres, rochers, tonneaux...) ≤ 8 PIÈCES (fusionne les objets de même couleur) ; structure/enclos/bâtiment ≤ 2 000 pièces ; icône ≤ 60 pièces. Les longueurs maximales d'animal : ≤ 11,5 studs après mise à l'échelle.
- Chaque lot produit `jeu-2-rodeo/art/out/<lot>/manifest_<lot>.json` : `{ "id_du_modèle": { "parts": n, "tris": n, "height": h, "min": [..], "max": [..] } }`.

## Téléversement
- Suis `jeu-2-rodeo/tools/blender/upload_islands.py` et `obsidian-studio/Jeux/Jeu-2-Rodeo-IMPL-MODELES-ILES.md` (Open Cloud Assets API via le proxy déjà connecté apis.roblox.com, userId 11905484366). N'enregistre un id QUE si la réponse de l'API est « Approved » ; sinon garde l'ancien modèle ou le repli procédural et note-le. Écris `jeu-2-rodeo/art/out/<lot>/ids_<lot>.json`. Ne téléverse rien d'autre que tes modèles/images de lot. Aucun produit, aucun game pass, aucun prix.
- Branche les ids dans `jeu-2-rodeo/src/ReplicatedStorage/WildRush/Assets.lua` (seulement TES entrées : `Assets.Animals[...]`, `Assets.Decor...`, etc., sans toucher aux autres) ; l'orchestrateur résout les conflits de fusion.
- Garde les anciens ids dans un commentaire ou un tableau `Assets.Legacy` pour revenir en arrière.

## Tests (sans Roblox)
- Ajoute `jeu-2-rodeo/tests/art_<lot>.luau` : le manifest existe, chaque modèle respecte les limites AssetGauge (pièces, triangles), les noms de pièces suivent `Nom__RRGGBB`, les animaux ont les pièces minimales du rig, chaque id de `Assets.lua` pour ton lot est présent dans `ids_<lot>.json` avec `Approved`.
- `cd jeu-2-rodeo && PATH=$HOME/.roblox-tools/bin:$PATH tools/run_tests.sh` vert (rc=0), `stylua --check src`, `rojo build default.project.json` OK à chaque commit.

## Qualité attendue
Dis ce que tu as VU dans tes rendus (pas seulement « généré ») ; liste ce qui est encore faible ; ne prétends pas qu'un modèle est bon sans l'avoir relu en image. Ressources : on peut y passer beaucoup de temps et de calcul ; privilégie la qualité.
