# Forêt de Ski & Snow Battle

Source de vérité : `src/ReplicatedStorage/Config/Forest.luau` (règles) et `Shared/ForestPlan.luau` (module pur, testé par `tests/forest.luau`). Rien n'est testé dans Studio.

## Principe
La forêt se calcule, elle ne se sème pas au hasard. `ForestPlan.generate(cfg, env)` produit une liste d'éléments `{kind, species, pos, yaw, scale, tilt}` déterministe pour une seed donnée.

Facteurs de densité (multipliés) :
1. **Altitude** : limite des arbres à y 760 m (fondu sur 260, bruit 70). Au-dessus, plus d'arbres, seulement quelques arbustes.
2. **Pente** : pleine densité sous 0,32, nulle au-delà de 0,7 (pas d'arbres sur les parois).
3. **Bosquets** : bruit fbm → groupes denses séparés de clairières.
4. **Clairières** : trous naturels nets.
5. **Lisière de pistes** : bonus ×1,35 sur 46 studs au bord des couloirs (effet de forêt qui encadre la piste).
6. **Couloirs** : `env.clearance(x,z)` rejette tout point proche des pistes, câbles et pylônes de remontées, gares, bâtiments, eau.

Espacement 9–24 studs par grille de cellules de 16. Sous-bois (arbustes, rondins, jeunes pousses) autour des arbres. Plafond 9000 éléments × `qualityScale` (mobile) avec amincissement uniforme déterministe.

## Modèles (FBX → Open Cloud, ids dans `assets/models/ids.json`, config `Config/DecorAssets.luau`)
| Modèle | LOD0 tris | LOD1 | LOD2 | Dim. (studs) | Bande |
|---|---|---|---|---|---|
| Tree_Spruce_D | 5909 | 1631 | 823 | 14×35×13 | vallée/mi-pente |
| Tree_Spruce_E | 3479 | 1163 | 599 | 12×22×13 | mi-pente |
| Tree_Spruce_F | 7665 | 2051 | 883 | 15×39×16 | vallée (grand) |
| Tree_Fir_A | 4217 | 1217 | 589 | 11×31×12 | mi-pente |
| Sapling_Spruce | 1712 | 676 | 552 | 6×10×6 | lisière haute |
| Tree_Pine_A | 1094 | 270 | 270 | 18×30×16 | basse altitude |
| Tree_Birch_A/B | 792 | 288 | 288 | 16×25 / 14×20 | vallée (feuillus nus d'hiver) |
| Shrub_Snow_A/B | 480 | | | 8×5×8 / 5×3×6 | sous-bois |
| Log_Fallen | 140 | | | 18×4×3 | sous-bois |
| Bosquet_A/B/C | 4490–7162 | | | ~35×38×35 | groupes de 5–7 arbres en un modèle (lointain / remplissage) |

Neige déposée branche par branche, verticilles d'épicéa non uniformes, troncs visibles dans le bas. Teinte en jeu par suffixe hex du nom de pièce (Roblox ignore les couleurs FBX).

Conifères v3 (2026-12-23, `assets/src/make_trees_v3.py`, `assets/fbx_v3/`) : Spruce_D/E/F, Fir_A et Sapling_Spruce refaits (rameaux retombants à ramilles, coussins de neige sur le dessus, tronc à empattement), mêmes noms, mêmes dimensions, 10 à 19 % de triangles en moins. Anciens ids gardés dans `assets/models/ids.json` (`prev`). Planche : `assets/apercu/realisme/arbres.jpg`. Non vus en Studio.

## LOD (`ForestPlan.modelFor(cfg, model, distance)`)
Valeurs de base dans `Config/Forest.luau` (LOD0 < 260 studs, LOD1 < 620, LOD2 < 1 500), utilisées par les tests du plan. Le CLIENT utilise des seuils par qualité (`Config/PerfBudget.Forest`, `PerfKit.forestLodCfg`) : LOD1 de 45 à 100 studs, LOD2 de 90 à 150 studs ; aucun LOD0 de plus de 6 k triangles au-delà de 100 studs ; LOD0 plafonné (12 / 24 / 50 / 120 éléments). Rayon, plafond d'éléments, plafond de triangles estimés : voir `docs/PERF.md`.

## Intégration attendue (Montagne)
- Instancier par `chunk(items, 256)` dans `DecorLoader`, un chunk par frame, parenter tardivement.
- `heightAt` depuis TerrainPlan/TrackKit/VillageKit ; `clearance` = distance minimale aux pistes, câbles, gares, bâtiments, eau.
- `qualityScale` 0,5 sur mobile.
- Anchored, CanCollide false, CanQuery false, CastShadow selon distance.

## Limites connues
- LOD0 d'épicéa 4–9 k tris : 9000 éléments LOD0 simultanés seraient trop lourds ; le streaming et les LOD sont obligatoires.
- Rendu stylisé Roblox (pas de feuillage alpha) : le photoréalisme absolu n'est pas atteignable par ces maillages.
- Non testé dans Studio : perf, collisions, placement réel.
