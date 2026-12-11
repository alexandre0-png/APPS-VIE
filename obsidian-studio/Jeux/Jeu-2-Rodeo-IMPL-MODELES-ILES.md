# Rodéo : modèles 3D des îles 3 à 5 (2026-12-11)

Branche `claude/jeu2-modeles-iles` (base `claude/jolly-cannon-w2wx5h`). 31 espèces des îles Montagnes glacées, Terrains polaires et Antique avaient une forme de remplacement ; elles ont maintenant un modèle voxel / low-poly approuvé.

## Résultat
- 31 FBX générés, 31 téléversés (Assets API, userId 11905484366), 31 `Approved` dans la réponse de l'API, 0 en attente, 0 refusé. Les ids viennent des réponses de l'API (`art/out/assets_ids_iles.json`), aucun n'est deviné.
- Branchés dans `Assets.Animals` et `Assets.AnimalHeight` (`src/ReplicatedStorage/WildRush/Assets.lua`).
- Hauteur : RideHeight x 1.14, plafonnée pour que la plus grande dimension horizontale reste <= ~11.5 studs (Yak 6.3, Ours polaire 5.5, Hydre 4.7, Dragon chinois 3.5).
- Ids : Glacier : Goat 126993938591908, Llama 109083155443548, Fox 106573952282449, Wolf 127038441476579, Yak 78574293699581, Moose 78946154882591, Bear 109527575288192, Lynx 89026006325884, Eagle 90970523099310. Polar : Seal 97025866398528, ArcticFox 92128058801497, Reindeer 74000867972828, Hare 100978779104502, KingPenguin 121878912989404, Walrus 89467067279770, MuskOx 136854814907345, EmperorPenguin 113948571556953, SnowOwl 138206515746150, PolarBear 86417728852156. Antique : Deer 103525296951786, Tortoise 135736287001187, Minotaur 102011923703645, Hydra 91964031044054, Horse 83460920256366, Monkey 94325547241168, Rooster 116476451136015, Crane 139010578344213, Pangolin 122406465250587, Panda 88514789987135, Kirin 76737660469660, ChineseDragon 75620082139914.

## Fabrication (reproductible)
- Script : `tools/blender/make_islands_v1.py` (s'appuie sur `blender/rodeo_kit.py`, mêmes conventions que les modèles voxel : devant -Y, origine au sol, hauteur normalisée à 1, <= 40 pièces, noms `Nom__RRGGBB` avec la couleur d'`AnimalConfig`, sans animation).
- Génération : `/tmp/bpyenv/bin/python tools/blender/make_islands_v1.py art/out/models_iles [--preview <dossier>] [animal_xxx ...]` (bpy 5.3.0). Sortie : `art/out/models_iles/animal_<id en minuscules>.fbx` + `manifest_iles_v1.json` (pièces, faces, boîte englobante).
- Téléversement : `python3 tools/blender/upload_islands.py [animal_xxx ...]` (copie de `blender/upload_models.py` : reprise sur 429, interrogation de l'opération jusqu'à `done`). Le proxy injecte l'authentification.
- Pièces : 18 à 40, 560 à 1860 faces. Noms conformes à `AnimGroups` (Corps, Cou, Tete, Oreille, Queue, PatteAv/PatteAr, Aile, Bras, Corne, Serre...). Pièges évités : `Moustache` (contient « tache »), `Ecaille` (contient « aile »).

## Limites et suite
1. Le rig Motor6D (AnimalRig) ne s'active que pour les espèces ayant un profil dans `AnimProfiles.Species` (14 + boss) : les 31 nouveaux modèles restent rigides tant que ces profils manquent. Archétypes proposés : Quad (Goat, Llama, Fox, Wolf, Yak, Moose, Lynx, Reindeer, Deer, Horse, Kirin, MuskOx), Heavy (Bear, PolarBear, Walrus, Panda), Feline (Lynx), Bird (Rooster, Crane, KingPenguin, EmperorPenguin, SnowOwl, Eagle), Reptile (Tortoise, Hydra, ChineseDragon, Pangolin, Seal), Primate (Monkey, Minotaur). Les oiseaux et bipèdes devront aussi être ajoutés à `AnimGroups` BIPED (sinon jambes classées LegFL/LegBR au lieu de LegL/LegR). Hors périmètre de cette tâche.
2. Non vérifié en Studio : orientation (avant = -Z), échelles, lisibilité en jeu. Les rendus de contrôle Blender (3 vues) ont été revus ; aucune correction de proportion n'a été jugée bloquante.
3. Style : cohérent avec les 17 modèles voxel v1 ; l'Hydre (3 têtes) et le Dragon chinois sont les plus denses (40 pièces).
4. Anaconda-like (long et bas) : Dragon chinois, Pangolin et Phoque sont plus longs que hauts, d'où des hauteurs basses.

## Suite faite : profils d'animation (2026-12-11, branche `claude/jeu2-anim-profils`)
- `AnimProfiles.Species` couvre maintenant les 31 especes des iles 3 a 5 + les 17 modeles voxel v1 des iles 1 et 2 (Hippo, Jaguar, Parrot...) : toute espece de `Assets.Animals` a un profil. Archetypes : Seal, Tortoise, Hydra, Pangolin, ChineseDragon -> Reptile ; Minotaur, Monkey -> Primate ; Eagle, SnowOwl -> Flyer (ailes) ; pingouins, Rooster, Crane -> Bird ; Panda, Bear, PolarBear, Walrus -> Heavy ; Lynx -> Feline ; le reste Quad.
- `AnimGroups.Biped` (exporte) : oiseaux, pingouins, Minotaur, Monkey, plus Parrot/Toucan/Falcon/Bat/Ptarmigan. `nageoire` classe en jambe (Seal, Walrus : NageoireAv/Ar -> LegF/LegB) ; la criniere du Horse suit le cou.
- Degradation : une piece absente donne un groupe absent, ignore par le rig. Reglages bornes par `AnimProfiles.Bounds`.
- Test : `tests/animrig.luau` (couverture, bornes, coherence biped/archetype, poses finies). Non verifie en Studio : rendu reel des Motor6D, sens des rotations sur ces FBX, amplitude visuelle.
