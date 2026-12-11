# Bestiaire v2 et PNJ v2 : notes d'intégration

Rien de ce qui suit n'a été vérifié dans Roblox Studio. Le chargement est testé avec un chargeur factice (`tests/bestiaire_v2.luau`), sans rendu.

## 1. Modèles v2 des pets (91 FBX)
- Source : `roblox/blender/uploaded_ids_bestiaire.json` (clé = nom FBX sans extension, tous Approved).
- `Bestiary.MODEL_V2[i]` (nom FBX) et `Bestiary.ASSET_IDS_V2[i]` (id) pour les 91 espèces : `PetXxx_v2` pour les 18 historiques, `pet_xxx_v2` = `Bestiary.PETS[i].model .. "_v2"` pour 19-78, `pet_<nom>_v2` pour 79-91.
- `Config.Assets.petsV2` (indice -> id) est rempli depuis `Bestiary.ASSET_IDS_V2`. Les 3 pilotes (mouton, loup, dragon) sont remplacés.
- **`Config.Assets.petsV2Enabled = false`** : les pets actuels ne changent pas. À activer après vérification dans Studio.
- Drapeau actif : `Assets.loadPets` charge d'abord les v2 (clés `pv:<i>`, plafond `petsV2MaxParts` = 40). Une espèce dont le v2 est chargé ne charge pas l'ancien modèle. Un v2 refusé, trop lourd ou trop lent : l'ancien modèle (`pets` / `petsNew`), puis le repli procédural. `Assets.clonePet` marque la copie v2 (`ModelV2 = true`). Le combat (`Builder.exportPets`) et les suiveurs passent par `clonePet` : rien d'autre à brancher.
- Textures fourrure / laine / écailles : posées par `Textures.lua` sur les pièces `Nom__RRGGBB__cle` au chargement (comme les pilotes).
- Les 13 nouvelles espèces n'ont pas d'ancien modèle : leur v2 est leur SEUL modèle (`Bestiary.ASSET_IDS[79..91]`, donc `petsNew`), chargé même drapeau coupé (sinon repli procédural).

## 2. Les 13 espèces ajoutées (indices 79 à 91, en fin de bestiaire)
| # | Espèce | Rareté | Revenu/s | Type (9) / compétence | Type (6) / compétence |
|---|---|---|---|---|---|
| 79 | Araignée géante | 5 Légendaire | 230 | Ombre / drain | Ombre / drain |
| 80 | Yéti | 5 Légendaire | 390 | Glace / freeze | Eau / stun |
| 81 | Scorpion des abysses | 6 Mythique | 1 650 | Eau / stun | Eau / stun |
| 82 | Minotaure | 6 Mythique | 2 300 | Terre / bulwark | Nature / guard |
| 83 | Kelpie | 6 Mythique | 2 800 | Eau / heal | Eau / heal |
| 84 | Basilic | 7 Ultra Rare | 16 000 | Plante / freeze | Nature / stun |
| 85 | Cerbère | 7 Ultra Rare | 21 000 | Ombre / chain | Ombre / strike |
| 86 | Manticore | 7 Ultra Rare | 24 000 | Terre / strike | Nature / strike |
| 87 | Sphinx | 8 Secret | 95 000 | Lumière / focus | Lumière / focus |
| 88 | Wendigo | 8 Secret | 105 000 | Glace / drain | Eau / drain |
| 89 | Fenrir | 8 Secret | 115 000 | Foudre / chain | Ciel / strike |
| 90 | Dragon squelette | 10 Divin | 600 000 | Ombre / chain | Ombre / strike |
| 91 | Faucheur | 10 Divin | 800 000 | Ombre / drain | Ombre / drain |

Décisions : les fourchettes demandées (5-6, 6-7, 8-9, 9-10) sont tenues sans utiliser la rareté 9 (Exclusif) : elle ne contient que des espèces d'événement (Halloween, Noël, saison 1), une espèce permanente la rendrait tirable hors événement. Revenus dans `Config.INCOME_RANGE`. Collection : plafond +80 % inchangé (atteint à 78 espèces ; les 13 nouvelles n'ajoutent pas de bonus de revenu). Effectifs par rareté : 10, 10, 10, 10, 11, 12, 11, 8, 3, 6.

## 3. Poids de tirage (tapis du marché) : baisse ESSAYÉE puis ANNULÉE
Le tirage se fait en deux temps : rareté (poids du tapis / de l'œuf), puis espèce uniforme dans la rareté (`Rules.rollPet`). Les œufs achetés ont une rareté fixe ; seul le tapis (et les nids, non modifiés : audit C, V6) tire une rareté au hasard. Il n'existe aucun poids par espèce : « baisser les espèces de base » revient à baisser les raretés 1 à 3 du tapis.

Résultat : **la table actuelle est conservée** (aucune valeur changée), car toute baisse essayée casse les bandes de rythme des lots 9/16 de `tests/run.luau` (contrat d'équilibre, audit C D.4 : « économie pure : ne pas toucher »). Les nouvelles espèces sont quand même présentes : elles s'ajoutent aux raretés 5 à 10 et sont tirées dès que ces raretés sortent.

| Rareté | Standard actuel (conservé) | Variante testée et rejetée | Doré actuel | Doré de la variante |
|---|---|---|---|---|
| 1 Commun | 50,037 | 45,0333 | 29,3205 | 18,0118 |
| 2 Peu commun | 25 | 22,5 | 14,55 | 8,9381126 |
| 3 Rare | 14 | 12,6 | 31,5 | 28,35 |
| 4 Épique | 7 | 7 | 15,75 | 15,75 |
| 5 Légendaire | 2,9 | 9,422445 | 6,5 | 21,2005012 |
| 6 Mythique | 0,85 | 2,761751 | 1,9 | 6,2139397 |
| 7 Ultra Rare | 0,20875 | 0,678254 | 0,469925 | 1,5260715 |
| 8 Secret | 0,004 | 0,004 | 0,009 | 0,009 |
| 9 Exclusif | 0 | 0 | 0 | 0 |
| 10 Divin | 0,00025 | 0,00025 | 0,000575 | 0,000575 |

Variantes simulées (`tools/sim_economy.py rythme`, 5 graines) : A = -5 % vers Légendaire..Ultra Rare ; C = -5 % vers Épique..Ultra Rare ; première version = -10 % vers Épique..Ultra Rare ; B (tableau) = -10 % vers Légendaire..Ultra Rare, Épique intact. Toutes poussent la maison 4 de 1 ou 2 graines sur 5 vers 1-2 h (cible 40 min). Suite complète avec B : **18 échecs** (rythme lot 9 : Rare, Épique, Ultra Rare, maison 3 ; rythme lot 16 : maisons 6, 7, 8 ; plancher du tapis doré +1,2 % au lieu de +5 % ; règle (3) : ExclusiveEgg, EggSecret, EggDivine ; compteurs Odds et panneau du kiosque). Pour faire monter les hautes raretés sans casser la progression, il faudrait recalibrer ensemble prix, éclosions et `Config.PRICING` (lot dédié, décision utilisateur).

## 4. PNJ v2 (4 FBX)
- Ids : `Config.Assets.npcV2` (uploaded_ids_pnj.json). Branchement : `Config.Assets.modelsV2[groupe][clé]`, hauteur `modelsV2Height`, drapeau `modelsV2Enabled = true`, plafond `modelsV2MaxParts` = 60.
- Correspondance : marchand -> Pip le Colporteur ; fermier -> Bruno le Costaud ; enfant -> Lina la Dresseuse ; garde -> chevaliers du château (`guards.knight`). Nora et Maître Kaï gardent leur modèle.
- `Assets.loadGroup` charge le v2 d'abord (clé `m:groupe.clé.v2`) ; en échec, l'ancien modèle ; `Assets.cloneModel` rend le v2 avec `ModelV2` et `TargetHeight`. `Main.server.lua` n'est pas modifié : il publie toujours `cloneModel("npc", clé)` dans `NpcTemplates`.
- Client (`L15.buildModel`) : mise à l'échelle sur `TargetHeight` (5 ; Lina 3,75) au lieu de 6 studs / largeur de charrette, pivot au sol du FBX recentré sur la boîte. `Builder.dressKnights` : hauteur du garde 5 au lieu de 4,5.
- À vérifier dans Studio : orientation (devant -Z), hauteur, pas de flottement, garde qui suit la patrouille.
