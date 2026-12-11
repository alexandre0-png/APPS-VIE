# Modèles Blender téléversés (2026-12-09, Open Cloud, Modèles, créateur userId 11905484366, tous Approved)

| clé | id | état |
|---|---|---|
| base_level1 | 121394691159850 | Approved |
| base_level8 | 111442716786087 | Approved |
| egg_crate | 126488117770093 | Approved |
| egg_display | 97319750681430 | Approved |
| egg_shop | 107263083590167 | Approved |
| house_l2 | 96615966916677 | Approved |
| house_l3 | 129684217087261 | Approved |
| house_l4 | 132124306238744 | Approved |
| house_l5 | 95545169266548 | Approved |
| house_l6 | 86818728093484 | Approved |
| house_l7 | 76468178756182 | Approved |
| hub_kiosk | 70980048007785 | Approved |
| pet_mouton | 116452629680348 | Approved |
| price_sign | 102383457496281 | Approved |
| stall_5AAAF0 | 107959240680372 | Approved |
| stall_E65050 | 114200926405547 | Approved |
| stall_FFBE3C | 114829168110707 | Approved |
| tree_birch | 115548731050430 | Approved |
| tree_oak_a | 97098329431975 | Approved |
| tree_oak_b | 92036707123052 | Approved |
| tree_pine | 111801206523875 | Approved |
| tree_round | 130645483422314 | Approved |
| tree_sakura | 99616163973251 | Approved |

Source : roblox/blender/*/*.fbx (branche claude/blender-chipe-oeufs, tête c5d4f03). Pas encore branchés dans Config.Assets (intégration après la vague 1 : pivots au sol, face -Z, panneaux du kiosque 5×3,2, nouvelles clés egg_shop/egg_display/price_sign/egg_crate/stall_*).

## Textures (Decal, tuiles 512²) et maisons v2 (2026-12-09)

| clé | id | état |
|---|---|---|
| house_l2_v2 | 97776279276758 | Approved |
| tex_bois | 86073055670526 | Approved |
| tex_coquille | 100917487332735 | Approved |
| tex_crepi | 84877902628183 | Approved |
| tex_ecorce | 75447102408261 | Approved |
| tex_herbe | 106137902707112 | Approved |
| tex_metal | 124258798760604 | Approved |
| tex_pierre | 139087657363856 | Approved |
| tex_rocher | 136294181330000 | Approved |
| tex_terre | 108780952429433 | Approved |
| tex_tissu | 109007345333819 | Approved |
| tex_tuile | 84956760814466 | Approved |

Note : les textures sont des assets **Decal** ; pour `MeshPart.TextureID` / `SurfaceAppearance.ColorMap` il faut l'id de l'IMAGE sous-jacente : le serveur la résout par `InsertService:LoadAsset(decalId)` puis lecture de `Decal.Texture` (même mécanisme que les icônes du lot 10), avec cache.

## Décor texturé (Modèles, 2026-12-09)

| clé | id | état |
|---|---|---|
| barrel_pair | 107428155557673 | Approved |
| bench_park | 111026022818017 | Approved |
| bridge | 114934420086785 | Approved |
| bush_round | 75626376381000 | Approved |
| crate_stack | 106748682704762 | Approved |
| fence | 140408442856138 | Approved |
| fence_gate | 133979831256339 | Approved |
| flag_banner | 138453260076216 | Approved |
| flowerbed | 101510385871814 | Approved |
| fountain | 133738679673834 | Approved |
| hay_bale | 128082340241032 | Approved |
| lantern_post | 91410728826528 | Approved |
| nest | 132642365701184 | Approved |
| path_tile | 76244445239247 | Approved |
| rock_cluster_a | 85900053186042 | Approved |
| rock_cluster_b | 95986431822172 | Approved |
| rock_small | 99101393472055 | Approved |
| sign_base | 94092682688830 | Approved |
| well_roofed | 109171277598148 | Approved |

## Maisons v2 (Modèles) et œufs (Modèles + textures Decal) (2026-12-09)

| clé | id | état |
|---|---|---|
| oeuf_r1 | 111904183449057 | Approved |
| oeuf_r10 | 84598926585570 | Approved |
| oeuf_r2 | 109950751406218 | Approved |
| oeuf_r3 | 119496203126593 | Approved |
| oeuf_r4 | 70817557713110 | Approved |
| oeuf_r5 | 116725676654682 | Approved |
| oeuf_r6 | 90465925227595 | Approved |
| oeuf_r7 | 113788190401512 | Approved |
| oeuf_r8 | 135520093792266 | Approved |
| oeuf_r9 | 114175969922276 | Approved |
| tex_oeuf_r1 | 139083065508048 | Approved |
| tex_oeuf_r10 | 133380601162538 | Approved |
| tex_oeuf_r2 | 111041468550422 | Approved |
| tex_oeuf_r3 | 126872849259393 | Approved |
| tex_oeuf_r4 | 73905498237405 | Approved |
| tex_oeuf_r5 | 137535993940093 | Approved |
| tex_oeuf_r6 | 123981712616870 | Approved |
| tex_oeuf_r7 | 111406206599013 | Approved |
| tex_oeuf_r8 | 121329842203849 | Approved |
| tex_oeuf_r9 | 139656184516692 | Approved |

## Arbres v3, végétation, bosquets (Modèles) et texture feuille v2 (Decal) (2026-12-09)

Les ids `*_v3` REMPLACENT les arbres de la première table.

| clé | id | état |
|---|---|---|
| berry_bush_v3 | 136536086400440 | Approved |
| clearing | 75260537370268 | Approved |
| fern_v3 | 131435437129918 | Approved |
| forest_border | 131458531065484 | Approved |
| grass_tuft_v3 | 75664114013607 | Approved |
| grove_mixed | 78514954506080 | Approved |
| grove_pine | 119877418923038 | Approved |
| grove_sakura | 105141433628253 | Approved |
| log_v3 | 112003214612428 | Approved |
| mushroom_v3 | 98444543085476 | Approved |
| stump_v3 | 87227064315207 | Approved |
| sunflower_v3 | 84046266858714 | Approved |
| tex_feuille | 123886749424942 | Approved |
| tree_birch_v3 | 125092638223521 | Approved |
| tree_dead_v3 | 132512193499331 | Approved |
| tree_oak_a_v3 | 139034292998486 | Approved |
| tree_oak_b_v3 | 119910983953478 | Approved |
| tree_pine_v3 | 79831519651590 | Approved |
| tree_round_v3 | 106537343800575 | Approved |
| tree_sakura_v3 | 111804786843055 | Approved |

## Révision r2 : maisons/bases refaites (SlotPet, niches), intérieur du château, kit de sécurité (2026-12-09)

Les ids `*_r2` REMPLACENT les maisons et bases `*_v2` des tables précédentes.

| clé | id | état |
|---|---|---|
| base_level1_v2_r2 | 76774178435362 | Approved |
| base_level8_v2_r2 | 126847345980038 | Approved |
| castle_interior_r2 | 110242432541818 | Approved |
| house_l2_v2_r2 | 113590485630411 | Approved |
| house_l3_v2_r2 | 107259067930361 | Approved |
| house_l4_v2_r2 | 121586425595951 | Approved |
| house_l5_v2_r2 | 113650801071838 | Approved |
| house_l6_v2_r2 | 140243630302705 | Approved |
| house_l7_v2_r2 | 87431509837322 | Approved |
| sec_alarm_r2 | 103356881323483 | Approved |
| sec_camera_r2 | 108607306197875 | Approved |
| sec_electric_fence_r2 | 75996698306971 | Approved |
| sec_guard_post_r2 | 74082901625674 | Approved |
| sec_laser_gate_r2 | 107371739606146 | Approved |

## Arche de l'arène, pilote de 3 pets semi-réalistes, textures fourrure/laine/écailles (2026-12-10)

| clé | id | état |
|---|---|---|
| arena_gate | 138412124783112 | Approved |
| pet_dragon_v2 | 135049940261751 | Approved |
| pet_loup_v2 | 115861238371635 | Approved |
| pet_mouton_v2 | 138371932629510 | Approved |
| tex_ecailles | 93820642860204 | Approved |
| tex_fourrure | 86791749182450 | Approved |
| tex_laine | 136403113666452 | Approved |

## Bestiaire v2 (91 créatures, Approved)
Ids dans `uploaded_ids_bestiaire.json` (clé = nom FBX sans extension).

## PNJ v2 (4 FBX, Approved)
Ids dans `uploaded_ids_pnj.json` : enfant 128855965774598, fermier 90776600504932, garde 82147975925970, marchand 80445008196571.

## Icônes (105 Decal), éclosion (10 FBX), 4 oiseaux corrigés
Ids dans `uploaded_ids_icons_eclosion.json`. Les icônes sont des Decal : résoudre l image via InsertService:LoadAsset côté serveur. Les 4 oiseaux remplacent leurs entrées dans `uploaded_ids_bestiaire.json`.

## Combat FX, mobs, gardiens, décor 8B (62 FBX + 47 icônes Decal)
Ids dans `uploaded_ids_combatfx_decor8b.json` (clé = nom du fichier).

## Lot final Blender (FBX + icônes + texture pierre_clair)
Ids dans `uploaded_ids_final_blender.json` (conveyor, grand_oeuf, colisée refait, aura/mutation Céleste, gardiens et méduse retouchés, texture pierre_clair).
