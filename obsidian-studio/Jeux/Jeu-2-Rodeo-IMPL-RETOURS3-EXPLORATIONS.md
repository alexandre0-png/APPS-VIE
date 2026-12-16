# Rodéo : retours v103, « Mets plus d'EXPLORATIONS pour passer les étapes »

Branche `explorations` (base `c95d5c9`). Tout est vérifié par les tests Lune et la simulation `tools/economy_sim.py` (Monte-Carlo de 400 joueurs, graine fixe). **Rien n'a été vu dans Studio.**

Règles suivies : `Jeu-2-Rodeo-REGLES-DE-BASE.md` (les zones s'ouvrent une fois les objectifs finis), `IMPL-RETOURS-V95` (intro raide en Savane 1 à 3, puis plus long), `IMPL-RETOURS2-OBJECTIFS` (missions par palier, inchangées), `IMPL-RETOURS2-ANIMAUX` (espèces qui arrivent tard, inchangées), `IMPL-RETENTION` (inchangé).

Périmètre : tables de progression seulement (`economy_sim.LEVELS` → bloc généré de `ProgressionTables.lua`), plus le branchement du seuil d'exploration (`Progress.addExploration`, `IslandProgress.recordRunEnd`, un argument dans `WildRushServer`). Aucune interface, aucun prix, aucune récompense, aucun produit Robux touché.

## 1. Ce qu'est une exploration
- Avant : toute course hors tutoriel comptait (une course de 5 s aussi). Le compteur est cumulé **par île** (`IslandStats[île].Explorations`) ; un niveau demande un total cumulé de l'île (« Explorations 12/18 »).
- Maintenant : une course ne compte que si elle atteint un **seuil de distance**, selon l'île de la course et son niveau courant (`ProgressionTables.ExploreMinDistance`, généré depuis `economy_sim.EXPLORE_MIN`, vérifié par `--section luasync`) :

| Île | Niv. 1 | Niv. 2 | Niv. 3 | Niv. 4 | Niv. 5 (et île terminée) |
|---|---|---|---|---|---|
| Savane | 150 m | 200 m | 250 m | 250 m | 300 m |
| Jungle | 300 | 300 | 350 | 350 | 400 |
| Montagnes glacées | 350 | 350 | 400 | 400 | 450 |
| Terrains polaires | 400 | 400 | 450 | 450 | 500 |
| Antique | 450 | 450 | 500 | 500 | 500 |

- Savane 1 à 150 m : pendant l'intro, presque toute course compte (le zèbre arrive vers 250-300 m, l'objectif du niveau 1 est une course de 300 m). Savane 5 = 300 m, le même seuil que les missions (`MissionCycle.MIN_EXPLORE_DISTANCE`).
- Chaque objectif « course de X m » d'un niveau est au-dessus du seuil de ce niveau (test).
- Une course trop courte garde tout le reste (pièces, captures, rencontres, records) ; seul le compteur d'explorations de l'île ne bouge pas. Message serveur : « Course trop courte : une exploration compte à partir de N m ». Le compteur **global** `Explorations` (statistiques, tutoriel, « a déjà joué ») compte toujours chaque course, comme avant.
- « Courses sans seconde chance » (`CleanRuns`) suit le même seuil (`MinDistance` passé à `recordRunEnd`) : sinon on pourrait les farmer en 5 s.

## 2. Cibles d'explorations : avant / après (cumul de l'île)

Augmentation des **incréments par niveau** : ×1,1 au niveau 1 des îles 2 à 5 ; ×1,5, ×1,55, ×1,75 et ×1,8 aux niveaux 2, 3, 4 et 5. Savane 1 reste à 2 explorations (intro guidée).

| Île | Niv. 1 | Niv. 2 | Niv. 3 | Niv. 4 | Niv. 5 | Total île |
|---|---|---|---|---|---|---|
| Savane | 2 → **2** | 5 → **7** | 12 → **18** | 35 → **52** | 70 → **112** | ×1,6 |
| Jungle | 18 → **20** | 40 → **53** | 70 → **100** | 105 → **161** | 160 → **260** | ×1,63 |
| Montagnes glacées | 18 → **20** | 40 → **53** | 70 → **100** | 110 → **170** | 160 → **260** | ×1,63 |
| Terrains polaires | 20 → **22** | 50 → **67** | 85 → **121** | 130 → **200** | 190 → **308** | ×1,62 |
| Antique | 22 → **24** | 55 → **74** | 100 → **144** | 150 → **232** | 220 → **358** | ×1,63 |

Total : 800 → 1 298 explorations comptées. Les autres objectifs (espèces, captures, distances, variantes, pièces, habitats, boss) **ne changent pas** : avec plus de courses, ils sont remplis avant les explorations, qui fixent le rythme.

## 3. Simulation : courses jouées par niveau et durée

`python3 tools/economy_sim.py --section levels`. « Courses » = courses jouées (temps de jeu, 3 min par course), dont « comptées » = au-dessus du seuil. Avant = même simulation sur les tables v95 (toute course comptait).

| Niveau | Courses avant | Courses après (dont comptées) | Heures cumulées avant → après |
|---|---|---|---|
| Savane 1 | 2,1 | 2,2 (2,1) | 0,1 → 0,1 |
| Savane 2 | 3,0 | 5,7 (5,0) | 0,25 → 0,4 |
| Savane 3 | 7,3 | 13 (11) | 0,6 → 1,1 |
| Savane 4 | 23 | 41 (34) | 1,8 → 3,1 |
| Savane 5 | 61 | 87 (67) | 4,8 → 7,5 |
| Jungle 1 | 18 | 22 (20) | 5,7 → 8,6 |
| Jungle 2 | 22 | 37 (33) | 6,8 → 10 |
| Jungle 3 | 30 | 55 (47) | 8,3 → 13 |
| Jungle 4 | 35 | 71 (61) | 10 → 17 |
| Jungle 5 | 57 | 122 (101) | 13 → 23 |
| Montagnes 1 | 18 | 23 (20) | 14 → 24 |
| Montagnes 2 | 22 | 39 (33) | 15 → 26 |
| Montagnes 3 | 30 | 57 (47) | 16 → 29 |
| Montagnes 4 | 40 | 85 (70) | 18 → 33 |
| Montagnes 5 | 52 | 113 (92) | 21 → 39 |
| Polaires 1 | 20 | 24 (22) | 22 → 40 |
| Polaires 2 | 30 | 49 (45) | 24 → 42 |
| Polaires 3 | 35 | 59 (54) | 25 → 45 |
| Polaires 4 | 45 | 87 (79) | 28 → 50 |
| Polaires 5 | 61 | 121 (110) | 31 → 56 |
| Antique 1 | 22 | 27 (24) | 32 → 57 |
| Antique 2 | 33 | 55 (50) | 33 → 60 |
| Antique 3 | 45 | 78 (70) | 36 → 64 |
| Antique 4 | 50 | 98 (88) | 38 → 69 |
| Antique 5 | 71 | 141 (128) | 42 → **76** |

- **Durée estimée : ~76 h de jeu actif** (avant ~42 h), cible 60-80 h. C'est une borne haute : une course ratée sous le seuil (100-400 m) dure moins de 3 min de cycle, donc la vraie durée est plutôt **~70 h**.
- Rythme voulu : Savane 1 à 3 en ~1 h (13 courses de débutant au niveau 3), puis de plus en plus long (Savane 5 : ~87 courses, Antique 5 : ~141).
- Par île : Savane 4,8 → 7,5 h ; Jungle 8 → 15 h ; Montagnes 8 → 16 h ; Polaires 9,6 → 17 h ; Antique 11 → 20 h.

### Bot Lune (`tests/explorations.luau`)
Joueur régulier qui joue les 25 niveaux avec les vraies tables : distances en boucle (une course ratée de 120 m sur 8), une capture d'espèce nouvelle par course **parmi celles que `SpawnProgression` fait apparaître à ce niveau et à cette distance**, une variante toutes les 4 courses, habitats améliorés au niveau demandé, boss dès que le reste du niveau 5 est fait. Résultat : Savane 128 courses (3 / 5 / 13 / 39 / 68), Jungle 298, Montagnes 298, Polaires 352, Antique 410 ; total ~1 486. Aucun objectif ne bloque ; les explorations fixent le rythme à chaque niveau ; les courses trop courtes ne comptent jamais.

## 4. Économie, récompenses, missions
- **Pièces par heure : inchangées** (le gain d'une course ne dépend pas des objectifs). Plus de courses par niveau = plus de pièces gagnées à chaque niveau (Savane : ~13 000 → ~21 000 pièces de course sur l'île ; total ~886 000 → ~1,62 million). Pas besoin de relever les gains par course : l'économie ne ralentit pas, seule la progression des niveaux ralentit.
- **Récompenses de niveau : inchangées** (150 / 250 / 400 / 600 / 1 500 × multiplicateur d'île, caisses identiques). Elles arrivent plus espacées ; elles n'ont pas été baissées.
- **Prix des zones : inchangés** (Jungle 4 000, Glacier 10 000, Polaire 16 000, Antique 24 000). La zone exige toujours les 5 niveaux de son île : le joueur aura les pièces bien avant (déjà le cas avant).
- Objectifs « pièces gagnées » (`CoinsEarned`) : plus jamais limitants (ils l'étaient rarement).
- **Missions** : palier = (rang d'île − 1) × 5 + niveau d'exploration, formule inchangée ; on reste simplement plus longtemps à chaque palier. Les cibles des missions ne dépendent pas des objectifs de niveau. `missioncycle`, `missionboard`, `missions` passent sans changement.
- Rétention (coffre, animal de la semaine) : inchangée, `--section retention` OK.

## 5. Sauvegardes
- Un niveau déjà validé (`LevelClaimed`) reste validé : `Progress.forcedDone` ne regarde pas les compteurs. Exemple testé : Savane 1 à 4 validées avec 35 explorations (ancienne cible du niveau 4, 52 maintenant) → rien n'est repris, rien n'est repayé, le joueur est au niveau 5 (35/112).
- Compteurs en cours conservés : un joueur en Jungle 2 avec 40 explorations voit « 40/53 » (il lui en restait 0 sur l'ancienne cible : il doit en refaire 13). Aucune donnée retirée, aucun format de sauvegarde changé.
- Île terminée : reste terminée.

## 6. Affichage
Pas de changement de mise en page. La carte et l'écran de fin affichent toujours « Explorations n/m » avec la nouvelle cible (lue dans la table envoyée par le serveur) ; « +1 » n'apparaît que si la course a compté (différence avant / après). Le guide du bateau dit « Fais N courses n/N ». Le nouveau message « Course trop courte… » explique une course non comptée.

## 7. Tests adaptés (et pourquoi)
- `levelsv2` : « Savane 2 : 5 explorations » → 7 (5 de plus que le niveau 1, ×1,67) ; « Antique 5 : 220 » → 358 (pièces 255 000 inchangées) ; scénario `LevelRewards.process` : 5 / 35 / 70 explorations → 7 / 52 / 112 (cibles des niveaux 2, 4, 5). Mêmes vérifications, aucune affaiblie.
- `runtime` : profils « Savane 5 rempli hors boss » 70 → 112 explorations (et compteurs de 300/500 m), « Jungle 5 rempli » 160 → 260. Ajout : le message « course trop courte » n'apparaît que sous 150 m.
- Nouveau `tests/explorations.luau` (47 contrôles) : cibles avant / après, rapports par niveau, seuils croissants, cas limites (149 / 150 m, NaN, île inconnue = aucun filtrage), objectifs de distance ≥ seuil, `CleanRuns` sous le seuil, bot des 25 niveaux, sauvegardes.
- `economy_sim.py` : seuils `EXPLORE_MIN`, courses jouées et comptées séparées dans le Monte-Carlo, bloc Lua généré avec les seuils.
- `courses`, `hub`, `raceislands`, `missioncycle`, `migratedlevels`, `objectives`, `refonteb` : passent sans modification.

## Risques / à vérifier dans Studio
- **Durée réelle** : les 3 min par course et les distances des profils sont des hypothèses (pas de mesure en jeu). Si les joueurs trouvent la Savane 4-5 trop longue (41 et 87 courses), baisser d'abord les cibles des niveaux 4-5 de la Savane dans `economy_sim.LEVELS` puis `--section luasync --write`.
- **Seuils 400-500 m** sur les dernières îles : un joueur qui meurt tôt plusieurs fois de suite ne progresse pas ; le message l'explique, mais à surveiller.
- Un niveau gagné **pendant** une course (capture) peut relever le seuil de cette course (ex. Savane 2 → 3 : 200 → 250 m). Cas rare, sans perte.
- Le guide du bateau (`HubGuide`, hors de ce lot) dit « Fais N courses » sans préciser le seuil.
