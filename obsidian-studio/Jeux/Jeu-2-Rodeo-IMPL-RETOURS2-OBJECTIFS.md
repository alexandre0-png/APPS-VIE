# Rodéo : retours v98, S4 (missions et objectifs trop simples) + S12 pour ce volet

Source : `Jeu-2-Rodeo-RETOURS-TEST-V95.md`, « Deuxième série de retours », S4. Règles : `Jeu-2-Rodeo-REGLES-DE-BASE.md`. Branche `retours2-objectifs` (base `0e00634`). Tout est vérifié par les tests Lune ; rien n'a été vu dans Studio.

Périmètre : données et logique pure des missions (`MissionCycle.lua`, `Missions.lua`, `MissionBoard.lua`), branchement serveur dans `Progress.lua`, une ligne dans `MissionsModel.lua` (le champ `stars` est transmis). Pas touché : l'interface (`MissionsUI`, agent B), les niveaux et îles (`ProgressionTables`, durcis en v95), l'intro rapide des 12 premières courses, le calendrier (`ZooData.CalendarRewards` : c'est une récompense de connexion, pas un objectif), les missions en partie (`RunMissions` : elles entrent dans le calibrage de `economy_sim`), aucun produit ni prix Robux.

## Constat (v97)
- Quotidiennes : 3 familles sur 6, en rotation fixe ; cibles par île seulement (pas par niveau). En Savane : « Capturer 1 animal de l'île » (affiché 1/1), « Capturer 6 animaux », « Parcourir 3 000 m au total », « Terminer 4 explorations », « Ramasser 6 caisses », « Récolter 400 pièces ». 100 pièces chacune + 150 de bonus.
- Hebdomadaires : mêmes cibles sur les 5 îles (25 explorations, 30 km, 8 espèces…). Résultat : 8 espèces différentes dès la première semaine, alors qu'un nouveau joueur n'en croise que 2 (Buffle et Zèbre, `SpawnProgression`). « Variante rare » impossible pendant l'intro des variantes (`Variants.gateFor` : seulement la base et la première Insolite).
- Succès : 4 objectifs à 1 (« Découvrir un nouvel animal »…).

## Recherche (S12)
- **Rodeo Stampede** : 3 missions actives à la fois, notées de 1 à 3 étoiles ; la récompense dépend de l'étoile (×1, ×2, ×3) et de la zone atteinte (Savane 50/100/150, Jungle 200/400/600, Montagnes 600/1 200/1 800…). Les missions comptent pour débloquer les boss. Exemples d'objectifs : chevaucher N animaux, sauter une certaine distance, deux autruches à la suite, traverser deux buffles sans sauter. Les animaux secrets reprennent ce format « en une seule course » : 750 m sur un même buffle, 7 espèces différentes à la suite, 2 000 m dans la zone, 30 animaux mangés par un même lion. Sources : [Missions (Rodeo Stampedia)](https://rodeo-stampede.fandom.com/wiki/Missions), [Class: Secret](https://rodeo-stampede.fandom.com/wiki/Class:_Secret), [Pocket Gamer : débloquer chaque animal](https://www.pocketgamer.com/rodeo-stampede/how-to-unlock-every-animal-in-rodeo-stampede), [r/RodeoStampede : guide de stratégie](https://www.reddit.com/r/RodeoStampede/comments/4zgn7r/rodeo_stampede_the_strategy_guide), [Aide officielle : missions et récompenses](https://rodeostampede.zendesk.com/hc/en-us/articles/4832130312991-Missions-and-Rewards), [Macworld](https://www.macworld.com/article/228336/rodeo-stampede-is-a-rollicking-romp-with-a-fine-freemium-model.html).
- **Pet Simulator 99** : les quêtes de rang ont des cibles qui montent avec le rang (casser 25 objets au rang 1, plusieurs milliers plus loin), une difficulté en étoiles (1 à 4 étoiles, déverrouillées au fil des rangs), jamais deux quêtes au même objectif actives en même temps, jamais la même quête deux fois de suite. Les quêtes « 1 jour / 3 jours / 7 jours » doublent la cible à chaque palier de durée. Sources : [Ranks (Pet Simulator Wiki)](https://petsimulatorwiki.com/wiki/ranks-pet-simulator-99), [Ranks (Fandom)](https://pet-simulator.fandom.com/wiki/Ranks_(Pet_Simulator_99)), [Quest Machines](https://petsimulatorwiki.com/wiki/quest-machines-pet-simulator-99), [guide MMODude](https://www.mmodude.com/leveling-guides/pet-simulator-99-rank-leveling-guide).
- **Conception** (Roblox Creator Hub) : quotidiennes = objectifs courts d'une session, récompense modeste ; hebdomadaires = plus difficiles et mieux payées ; varier les catégories et la difficulté (facile, moyenne, difficile), éviter les répétitions ; jamais de dépense de monnaie premium. Sources : [Introduction to quest design](https://create.roblox.com/docs/production/game-design/introduction-to-quest-design), [Season pass design](http://create.roblox.com/docs/en-us/production/game-design/season-pass-design), [Designing mission systems for mobile](https://powerupready.substack.com/p/designing-mission-and-quest-systems).

## Ce qui change

### Palier du joueur
`palier = (rang d'île − 1) × 5 + niveau d'exploration de l'île courante`, de 1 (Savane niveau 1) à 25 (Antique niveau 5 ; île terminée = niveau 5). Le serveur le calcule (`Progress` → `tierOf`) avec `exploreLevels` ; il est figé à l'ouverture du jour ou de la semaine et calculé seulement à ce moment-là (fonction passée à MissionCycle, pas de calcul des objectifs tous les 100 m). Chaque cible est donnée par île au niveau 1 et au niveau 5, interpolée entre les deux, puis arrondie à un pas.

### Quotidiennes : une facile, une moyenne, une difficile
Chaque groupe tourne d'un jour à l'autre (groupes disjoints : jamais de doublon dans la journée ; jamais la même mission deux jours de suite dans un groupe ; tirage sans hasard, le même pour tous les joueurs du même palier).

| Mission | Étoiles | Savane niv. 1 → 5 | Jungle | Montagne | Neige | Antique |
|---|---|---|---|---|---|---|
| Terminer N explorations (≥ 300 m) | 1 | 3 → 4 | 4 → 5 | 4 → 5 | 5 | 5 → 6 |
| Ramasser N caisses d'argent | 1 | 8 → 15 | 14 → 20 | 15 → 20 | 16 → 22 | 18 → 24 |
| Sauter sur N animaux (cumul du jour) | 1 | 12 → 25 | 25 → 35 | 28 → 38 | 30 → 40 | 32 → 45 |
| Capturer N animaux | 2 | 3 → 6 | 6 → 8 | 7 → 9 | 8 → 10 | 9 → 12 |
| Récolter N pièces en course | 2 | 500 → 1 400 | 1 800 → 3 500 | 2 200 → 4 400 | 2 700 → 5 400 | 3 200 → 6 500 |
| Parcourir N m **en une seule course** | 2 | 500 → 1 500 | 1 400 → 2 200 | 1 400 → 2 200 | 1 500 → 2 300 | 1 500 → 2 400 |
| Enchaîner N sauts **en une seule course** | 3 | 5 → 12 | 12 → 18 | 14 → 20 | 15 → 22 | 16 → 25 |
| Tenir N s **en une seule course** | 3 | 45 → 100 | 80 → 120 | 80 → 120 | 90 → 130 | 90 → 140 |
| Monter N espèces différentes **en une seule course** (dès Savane niv. 2) | 3 | 3 → 6 | 4 → 6 | 4 → 6 | 4 → 6 | 4 → 7 |
| Capturer N animaux au pelage Insolite ou mieux (dès la Jungle) | 3 | – | 2 → 3 | 2 → 3 | 2 → 3 | 3 → 4 |

« Récolter des pièces » = environ 3,5 courses de l'île (economy_sim : débutant au niveau 1 de la Savane, intermédiaire au niveau 5 ; intermédiaire puis avancé sur les îles suivantes). Avant : 400 / 1 500 / 1 800 / 4 500 / 5 400 quel que soit le niveau.

### Hebdomadaires : 5 sur 9, fenêtre qui tourne chaque semaine
| Mission | Savane niv. 1 → 5 | Jungle | Montagne | Neige | Antique |
|---|---|---|---|---|---|
| Terminer N explorations | 15 → 25 | 25 → 30 | 25 → 30 | 30 → 35 | 30 → 40 |
| Parcourir N m (cumul) | 15 000 → 30 000 | 30 000 → 40 000 | 30 000 → 40 000 | 35 000 → 45 000 | 40 000 → 50 000 |
| Capturer N espèces différentes | 2 → 8 | 4 → 8 | 4 → 8 | 4 → 8 | 4 → 9 |
| Améliorer N habitats | 2 → 3 | 3 → 4 | 3 → 5 | 3 → 5 | 4 → 6 |
| Atteindre N m **en une seule course** | 1 000 → 2 500 | 2 200 → 3 200 | 2 200 → 3 200 | 2 300 → 3 300 | 2 400 → 3 500 |
| Ajouter N nouveaux pelages à la collection | 2 → 4 | 3 → 5 | 3 → 5 | 3 → 5 | 4 → 6 |
| Sauter sur N animaux (cumul) | 60 → 120 | 150 → 200 | 160 → 220 | 180 → 240 | 200 → 260 |
| Obtenir N variantes rares ou mieux (dès la Jungle) | – | 1 → 2 | 1 → 2 | 2 | 2 → 3 |
| Terminer N quotidiennes | 10 → 12 | 12 → 15 | 12 → 15 | 12 → 15 | 12 → 15 |

Les cibles « espèces » ne dépassent jamais le nombre d'espèces de l'île ouvertes au niveau (`SpawnProgression` : Savane 2 / 5 / 8 / 10 / 11, îles suivantes 4 au niveau 1) : c'est vérifié par un test. Les missions « espèces en une course » et « pelage rare » n'apparaissent pas pendant l'intro (palier 1, et avant la Jungle pour le pelage : le gate d'intro des variantes l'empêche).

### Récompenses (pièces, × multiplicateur d'île 1 / 1,4 / 1,9 / 2,5 / 3,2)
| | Avant | Après |
|---|---|---|
| Quotidiennes | 100 + 100 + 100 | 80 (facile) + 120 (moyenne) + 200 (difficile) |
| Bonus « 3 quotidiennes » | 150 | 150 |
| Journée complète, Savane / Antique | 450 / 1 440 | 550 / 1 760 |
| Hebdomadaires + bonus 4/5 et 5/5 | 5 × 400 + 400 + 1 000 | inchangé |

+22 % par jour pour des objectifs qui demandent maintenant 4 à 8 courses (avant : 2 à 3) : les pièces par course venant des missions baissent. Garde-fou testé : les 400 pièces de quotidiennes d'une journée restent sous le gain de 3 courses de débutant (Savane 438, Antique 3 × 1 849). Pour comparaison, la zone Jungle coûte 4 000 pièces et la Savane demande environ 97 explorations (section Progression de `IMPL-RETOURS-V95`).

### Succès (une fois par compte)
Les 4 succès gardent leurs identifiants et leurs chiffres (un succès réclamé le reste). 14 succès par paliers sont ajoutés : capturer 25 / 100 / 300 animaux (300 / 1 000 / 2 500), posséder 8 / 20 / 40 espèces (600 / 1 500 / 3 000), collectionner 15 / 40 pelages (500 / 1 500), 2 000 / 5 000 / 10 000 m en une seule course (400 / 1 500 / 3 500), 25 sauts en une course (600), 6 / 10 espèces différentes en une course (600 / 1 500). Total : 19 000 pièces sur tout le jeu, sous la borne testée de 25 000, soit environ 5 % de ce que rapporte une progression complète en course. En Savane, on peut en gagner environ 3 000.

### Événements serveur ajoutés (Progress)
- `run` à la fin de chaque course hors tutoriel : `{ distance, swaps, distinct, duration }`, valeurs du serveur, chaque champ plafonné (`RUN_CAP` / `FieldCap`).
- `capture` reçoit `fancy` (Insolite ou mieux).
- `collection` après chaque capture : `{ species = #Discovered, variants = #Variants }`.

## Sauvegardes
- **Jour et semaine en cours conservés** : une sauvegarde sans `dGen` / `wGen` (antérieure à la refonte) garde ses missions d'origine (génération 1 : anciens ids, anciennes cibles, ancien tarif 100 / 400 × île) jusqu'à minuit UTC ou jusqu'au lundi. Une mission remplie mais pas encore réclamée reste réclamable, et une réclamation déjà faite reste faite. Les nouvelles missions commencent au jour ou à la semaine suivants.
- Forme sauvegardée : nouveaux champs plats `dGen`, `dTier`, `wGen`, `wTier` (le blob reste à plat, profondeur du profil inchangée). `MissionCycle.merge` (SaveMerge) fusionne aussi la génération et le palier, en gardant la valeur la plus haute.
- **Succès** : au chargement, `Missions.seed` rattrape un joueur existant depuis son profil (`Captures`, `Discovered`, `Variants`, `RunMax.Distance/Swaps/DistinctAnimals`). Un record déjà battu rend le succès réclamable sans rien verser d'office, et rien n'est à refaire.
- Aucune récompense retirée ni versée deux fois : les bonus restent identifiés par la clé du jour ou de la semaine.

## Tests adaptés (et pourquoi)
- `missioncycle.luau` : réécrit pour les nouvelles règles. Les anciens chiffres testés (100 pièces par quotidienne, rotation de 6 familles, `d_coins` par rang, `d_crate` ≤ une course) sont remplacés par leurs équivalents. Le test « 2 à 4 courses du doc » devient plus strict : de 3 à 4 courses du profil attendu, au niveau 1 et au niveau 5. Les caisses doivent tenir dans une journée de 5 km, et le gain d'une journée doit rester sous 3 courses. Ajouts : palier, une mission par difficulté à chaque palier, pas de répétition d'un jour à l'autre, pas de « 1/1 », cibles qui ne baissent jamais avec le niveau, espèces disponibles, record d'une course contre cumul, pelage rare, palier évalué seulement à l'ouverture, migration de la génération 1 (réclamation au tarif d'origine, réclamations conservées, bascule le lendemain et le lundi), fusion de génération. Tous les tests de clés, d'horloge, d'anti-doublon, d'anti-exploit et de fusion sont conservés.
- `missionboard.luau` : quotidienne facile à 80 pièces (100 avant), Mule ×2 sur la moyenne (240), bonus Antique appelé au palier 21 au lieu du rang 5, nombre de succès lu dans la table et plus fixé à 4. Ajout d'un test `seedRecords`.
- `missions.luau` : nombre de succès lu dans la table (18). Ajouts : record d'une course, collection, cumul de captures, `seed` (idempotent, valeurs invalides ignorées, rien de réclamé d'office), total des succès borné.
- `runtime.luau` : la vue complète montre 18 succès, et les quotidiennes portent des étoiles de 1 à 3.
Aucun test n'a été affaibli sans être remplacé par un test équivalent ou plus strict.

## Incertitudes / à vérifier dans Studio
- **Durée de survie** (45 à 140 s) : je l'ai estimée depuis les distances moyennes et la vitesse (`MaxSpeed` 130 studs/s ≈ 40 m/s), sans mesure réelle. À vérifier en jeu.
- **Sauts par course** : `run.Swaps` compte chaque atterrissage sur une autre monture. Les cibles (5 à 25 en une course) ne sont pas mesurées en vrai.
- **Captures** : si l'agent A change S11 (un animal déjà capturé ne déclenche plus `commitCapture`), « Capturer N animaux » ne comptera plus que les nouvelles variantes ou espèces et deviendra beaucoup plus dur. Il faudrait alors baisser `d_capture` et `p_capture_*`, ou les faire compter sur le cercle complété.
- **Seconde chance** : « en une seule course » compte la distance après une seconde chance (comme dans le jeu d'origine). Le revive Robux aide donc ces missions, sans tirage au sort.
- Rendu des étoiles (`stars`) : transmis à l'interface, mais pas encore dessiné (c'est le travail de l'agent B).
- Sessions de versions différentes (mise à jour pendant qu'un serveur ancien tourne) : un ancien serveur ignore les ids de génération 2, la progression du jour peut être perdue une fois, mais aucune récompense n'est versée deux fois.
