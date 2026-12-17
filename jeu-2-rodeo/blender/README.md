# Scripts Blender du Jeu 2 (Wild Rush)

Règles communes : `obsidian-studio/Jeux/Jeu-2-Rodeo-ART-BIBLE-V3.md` (Blender via `/tmp/bpyenv/bin/python`, bpy 5.x ; 1 unité = 1 stud, devant = -Y, origine au sol, pièces nommées `Nom__RRGGBB`). Chaque script indique son usage en en-tête. Blender n'est pas installé par défaut dans l'environnement de travail.

Aucun script n'est supprimé : ceux marqués **historique** ont produit des assets déjà téléversés (ids dans `art/out/**/ids_*.json`, `art/out/assets_ids*.json`, `Assets.lua` et `Assets.Legacy`) ; ils restent pour pouvoir les régénérer ou revenir en arrière.

## Chaîne actuelle (ART BIBLE V3, préfixe `v5_`)

| Lot | Modèles | Boîte à outils | Téléversement |
|---|---|---|---|
| Animaux de base | `v5_animaux_base.py` | `v5_kit_animaux_base.py` | `tools/blender/upload_animaux_base.py` |
| Animaux autres | `v5_animaux_autres.py` | `v5_kit_autres.py` | `tools/blender/v5_upload_autres.py` |
| Félins | `v5_animaux_felins.py` | `v5_kit_autres.py` | `tools/blender/upload_felins.py` |
| Animaux v7 (détail, test v114) : base, félins, 8 « autres » | `v7_animaux_base.py`, `v7_animaux_felins.py`, `v7_animaux_autres.py` | `v7_kit_animaux.py` (+ kits v5) | `upload_animaux_base.py` (`V7=1`), `upload_felins.py`, `v5_upload_autres.py` |
| Bateau, canon, ciel | `v5_bateau.py` | `v5_kit_bateau.py` | `tools/blender/upload_bateau.py` |
| Décor, enclos | `v5_decor.py`, `v5_pens.py` | `v5_kit_decor.py` | `v5_upload_decor.py` |
| Graphismes 2 (décor de course) | `v5_graphismes2.py` | `v5_kit_decor.py` | `v5_upload_graphismes2.py` |
| Icônes d'interface (art4) | `v5_icones.py` puis `v5_icones_post.py` | `v5_kit_icones.py` | `tools/blender/upload_icones.py` |

Outils : `v5_run.py` (rendus en parallèle + fusion des manifestes), `v5_contact.py`, `v5_bateau_planche.py`, `tools/blender/v5_planche.py`, `tools/blender/planche_animaux_base.py`, `tools/blender/v7_planche.py` (planches contact dans `art/out/preview/`), `v5_assets_lua.py` (bloc « Art V3 décor » d'`Assets.lua`), `tools/blender/gen_uiimages.py` (`UIImages.lua`), `tools/blender/gen_variant_palettes.py` (`VariantPalettes.lua`).

## Historique (v1 à v4, assets encore référencés ou ids de retour arrière)

- `make_structures.py` : bateau (3 étapes), enclos, canon v1 (FBX `assets/structures/`), remplacés par `v5_bateau.py` / `ZooDeck` (voir l'en-tête de `BoatFactory.lua`).
- `make_visitors_decor.py` : visiteurs et décor de savane v1 (FBX `assets/`), dépend de `scripts/blender_lib.py`.
- `make_animals.py`, `make_lion_map.py` : animaux provisoires R1 et lion / carte v2 (`art/out/models/`), dépend de `scripts/blender_lib.py`.
- `make_jungle_v1.py`, `make_desert_v1.py`, `make_canyon_v1.py`, `make_snow_v1.py`, `tools/blender/make_islands_v1.py` + `rodeo_kit.py` : animaux voxel v1 (`art/out/models*/`). Encore lus par `tools/blender/dump_voxel_parts.py`, qui produit `tests/data/voxel_v1_parts.json`.
- `upload_models.py` (îles 1 et 2) et `tools/blender/upload_islands.py` (îles 3 à 5) : téléversement des FBX v1.

Rendus : seules les planches contact (`*_planche.png`, `graphismes2/course_plan_6iles.png`) sont versionnées dans `art/out/preview/` ; les vues unitaires se régénèrent avec les scripts ci-dessus (elles restent dans l'historique git avant le nettoyage v107).
