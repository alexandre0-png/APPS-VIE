# Rodéo : habitats et passages de niveau (le wiki, à l'échelle Roblox)

Branche `habitats-niveaux` (base `ac7c161`). Demande : « Regarde sur le wiki quelles sont les améliorations d'habitats, on fait pareil ; et pareil pour les passages de niveau, à l'échelle Roblox. » Recherche : `Jeu-2-Rodeo-RECHERCHE-HABITATS-NIVEAUX.md`. Tout est vérifié par les tests Lune et `tools/economy_sim.py` (Monte-Carlo de 400 joueurs, graine fixe). **Rien n'a été vu dans Studio.**

Écart avec la recherche, voulu par l'utilisateur : les explorations ne baissent **pas** (proposition 7 écartée : il venait de demander plus d'explorations, 800 → 1 298). On **ajoute** le cœur du wiki : les améliorations d'habitats comptent dans le passage de niveau.

Règles fermes tenues : aucun produit ni prix Robux touché, aucun contenu payant aléatoire, sauvegardes anciennes chargeables (un niveau d'habitat ou un niveau d'île acquis reste acquis, rien n'est remboursé ni refacturé).

## 1. Courbe de coût des habitats (P1)

`ZooIncome.COST_FACTOR` = copie de `economy_sim.COST_FACTOR`, vérifiée par `--section luasync` (nouveau contrôle).

| Niveau atteint | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | Total |
|---|---|---|---|---|---|---|---|---|---|
| Facteur avant | 1 | 2 | 3,5 | 6 | 10 | 16 | 25 | 40 | ×103,5 |
| Facteur après | 1 | 2 | 3 | 4,5 | 6,5 | 9 | 13 | 18 | **×57** |

Coût 1 → 9 en Savane : Commun 8 280 → **4 560**, Peu commun 12 420 → 6 840, Rare 20 700 → **11 400**, Épique 33 120 → 18 240. Niveaux 2-3 identiques, 4-9 moins chers pour les 117 espèces (test). Les revenus, capacités et bonus d'habitat ne changent pas. Un joueur qui a payé l'ancien prix garde son niveau ; aucun remboursement.

## 2. Nouveaux objectifs de niveau (P1)

`Objectives.lua` : deux types ajoutés (le type `HabitatsAtLevel` reste reconnu pour la compatibilité).
- `HabitatUpgrades` (Target = N) : somme des améliorations des habitats de l'île (Σ niveau − 1), comme « améliorer les habitats de la Savane 24 fois » du wiki.
- `HabitatLevel` (Species, Target = N) : l'habitat d'une espèce précise au niveau N (comme « habitat Buffle niveau 2 »). Progression affichée = niveau actuel / niveau demandé (0 tant que l'espèce n'est pas capturée).

État : `IslandProgress.state` fournit `HabitatBySpecies` (espèces de l'île seulement) en plus de `HabitatLevels`. Le serveur (`Progress.levelStatus`) ajoute `SpeciesName` à l'objectif pour l'affichage.

Objectifs d'habitat par niveau (générés par `economy_sim.LEVELS` → bloc V2 de `ProgressionTables.lua`, `--section luasync --write`). Avant : `HabitatsAtLevel` (1 à 4 habitats au niveau 2-4) aux niveaux 2 et 4 seulement.

| Île | Niv. 1 | Niv. 2 | Niv. 3 | Niv. 4 | Niv. 5 |
|---|---|---|---|---|---|
| Savane | – | Buffle niv. 2 | – | Éléphant niv. 3 ; 8 amél. | 20 amél. |
| Jungle | 2 amél. | Gorille niv. 3 ; 6 amél. | 12 amél. | Hippopotame niv. 4 ; 18 amél. | 26 amél. |
| Montagnes glacées | 2 amél. | Chèvre niv. 3 ; 6 amél. | 12 amél. | Yak niv. 4 ; 18 amél. | 26 amél. |
| Terrains polaires | 2 amél. | Phoque niv. 3 ; 7 amél. | 13 amél. | Morse niv. 5 ; 20 amél. | 28 amél. |
| Antique | 2 amél. | Cheval niv. 3 ; 7 amél. | 14 amél. | Tortue niv. 5 ; 22 amél. | 30 amél. |

- Intro : Savane 1 à 3 demandent **une seule** amélioration simple (Buffle niveau 2, 80 pièces, espèce de départ).
- Les espèces nommées sont choisies parmi celles qui apparaissent tôt (niveau 1-2 de leur île, `SpawnProgression`) pour ne jamais bloquer sur une capture rare : Yak au lieu de l'Ours, Tortue au lieu du Minotaure (test : espèce de l'île, disponible au niveau demandé).
- Explorations, espèces, distances, variantes, pièces, boss : **inchangés** (1 298 explorations au total, test).

## 3. Simulation : atteignabilité, financement, durée

`python3 tools/economy_sim.py --section habitats` (nouvelle section, code retour 1 si un niveau bloque, si le goulot d'une île dépasse 15 % ou si la durée sort de 70-90 h). Deux Monte-Carlo : « objectifs seuls » (tout payé aussitôt) et « payé avec ses pièces » (gains de course + récompenses de niveau ; zone du bateau payée à l'entrée de chaque île ; le revenu du zoo est ignoré, ce qui couvre les autres dépenses du joueur).

| Île | Dépense d'habitats obligatoire (moy.) | Courses (objectifs seuls) | Courses (payé avec ses pièces) | Goulot |
|---|---|---|---|---|
| Savane | 4 401 | 150 | 150 | +0 % |
| Jungle | 8 041 | 307 | 307 | +0 % |
| Montagnes glacées | 13 630 | 317 | 317 | +0 % |
| Terrains polaires | 19 269 | 341 | 341 | +0 % |
| Antique | 29 205 | 398 | 398 | +0 % |
| **Total** | ≈ 74 500 | 1 514 (**75,7 h**) | 1 514 (75,7 h) | +0 % |

- Les habitats demandés ne ralentissent personne : sur chaque île, le joueur gagne bien plus (Savane ≈ 21 000 pièces de course) que les améliorations exigées. Les explorations restent l'objectif qui fixe le rythme. Durée du chemin principal inchangée : ≈ 76 h (borne haute), ≈ 70 h réelles (courses ratées plus courtes, voir IMPL-RETOURS3).
- Bot Lune (`tests/habitatsniveaux.luau`) : 25 niveaux avec les vraies tables, captures limitées à ce que `SpawnProgression` fait apparaître, gains de course à **60 %** de la moyenne (prudent), zones payées : 128 / 298 / 298 / 352 / 410 courses, identiques avec ou sans compter ses pièces (goulot 0 %) ; dépenses d'habitats 4 280 / 8 040 / 12 660 / 19 260 / 26 640 pièces.

## 4. Effets d'habitat (P2)

Les 5 effets annoncés mais inactifs (seul `PerkRuntime.sanitize` les lisait) :

| Effet | Où | Décision |
|---|---|---|
| `SafeCollision` (Autruche 5) | `PerkRuntime.grazeWidth` / `hitCfg`, `WildRushServer` (chocs d'obstacles et d'animaux) | **Branché** : à ≥ 85 % de la vitesse plafond de la monture, la demi-largeur du cavalier dans les tests de choc mortel est réduite de 0,35 stud (latéral seulement, coeur de corps ≥ 0,8 stud, longueur inchangée). Un choc franc tue toujours : jamais une immunité (tests : de face = mortel, frôlement de 0,1 stud pardonné, recouvrement de 0,6 stud mortel, fenêtre frontale identique). |
| `DiveSteady` (Vautour 5) | `PerkRuntime.leapOpts` | **Branché** : un vol qui part d'un vautour dure ×1,15 (borne `LIMITS.JumpDistanceMult`). Aucune modification de `Flight.lua`. |
| `LowerPerches` (Vautour 2) | – | **Retiré** : nos vautours volent toujours (R3) et restent atterrissables (R7), il n'y a pas de perchoir. Même intention (les attraper plus facilement) avec un effet déjà branché : lasso ciblé ×1,2 sur les vautours. |
| `SmashElephants` (Éléphant 5) | – | **Retiré** : écraser un éléphant sauvage serait une immunité contre la cause de mort (b). Remplacé par la charge à l'atterrissage déjà branchée et bornée (2 s, comme le Buffle). |
| `WaterSpeedBonus` (pouvoir « traversée de l'eau ») | – | **Retiré** : il n'y a aucune eau en course (`Capacity` : « pas d'effet tant qu'il n'y a pas d'eau »). Ces espèces prennent le repli des caisses ×2 / ×3 aux niveaux 3 et 5. |

Les champs retirés restent neutres dans `effectsAt`/`sanitize` (compatibilité), aucune espèce ne les produit (test sur les 117).

Niveau 6 = avantage de **famille** (`HabitatPerks.FAMILY_LEVEL6`, effets déjà branchés) : grands herbivores, aquatiques, fantastiques → aimant en l'air ; grands félins, prédateurs → lasso ×1,25 sur l'espèce ; primates → lasso ×1,5 après un saut ; volants, marsupiaux, insectes → saut ×1,25 ; reptiles, dinosaures → brise les obstacles fragiles. Avant : lasso (Rare), saut (Épique), colère +1/+2 s (autres). Vautour et Éléphant suivent leur famille ; Buffle, Gorille (= primates), Autruche et Lion gardent leur parcours propre.

Niveaux communs vérifiés : 4 (+50 % billets, `TicketMult`, revenu), 8 (rares ×2), 9 (variante rare, ou pièces par chevauchée sans variante rare) : présents et branchés. **Niveau 7 corrigé** : 8 actions sur 17 n'étaient jamais déclenchées par le serveur (ruades, piqué, démarrage, eau, pas lourds, magie, insecte, reptation). Ruades : branchées (`startTantrum` → action « Buck », tous les herbivores dont le Buffle). Les autres familles reçoivent une action déjà déclenchée (`HabitatPerks.WIRED_ACTIONS`) : volants et fantastiques → saut depuis leur dos ; aquatiques, reptiles, insectes, traversée de l'eau → changement de couloir ; démarrage → vitesse max ; dinosaures → obstacles brisés. Test : les 117 espèces ont une action branchée.

## 5. Conformité des textes

`HabitatPerks.lua` ne dit plus « textes reproduits tels quels » : les 6 parcours d'exception (Buffle, Vautour, Éléphant, Gorille, Autruche, Lion) **et** les gabarits génériques (fréquence, colère, caisses, billets, rares, variante rare, pièces) sont réécrits avec nos mots, sens identique (ex. « Les buffles apparaissent 2x plus souvent en course », « Tu tiens 2 secondes de plus sur un buffle avant sa colère », « Les buffles rapportent 50 % de billets en plus au zoo »). Test : plus de « tels quels », plus d'anciennes tournures (cavalcade, s'énerve, Obtiens, perchoirs, eau, rivières, piqué). Aucun code ni asset copié.

## 6. Affichage (sans refonte de mise en page)

- `QuestModel` (carte, écran de fin) : « Habitat Éléphant niveau 3 : 1/3 », « Améliorations d'habitats : 5/8 ».
- `HubGuide` (guide du bateau) : « Habitat Buffle au niveau 2 1/2 », « Améliore 8 fois tes habitats de l'île 5/8 » ; un objectif d'habitat fait pulser le bouton **Zoo** au lieu de Jouer.
- `ZooUIModel.habitatGoal(objectives, espèce, île, islandOf)` : texte court pour la fiche d'un habitat (« Objectif de l'île : niveau 3 (1/3) »). Fonction pure prête ; **pas encore appelée par `ZooUI`** (l'agent « enclos cliquables » travaille dans ZooUI) : voir reste-à-faire.

## 7. Sauvegardes

- Niveau d'habitat sauvegardé (jusqu'à 9) chargé tel quel ; caisse du zoo intacte ; l'amélioration suivante coûte le nouveau prix (test : Éléphant 5 → 6 = 1 300).
- Niveau d'île déjà validé (`LevelClaimed`) : reste validé même sans aucune amélioration (test : Savane 1-4 validées, 0 habitat → rien repris, rien versé). Un niveau **en cours** suit les nouveaux objectifs (le joueur peut devoir améliorer un habitat).
- Ancien état sans `HabitatBySpecies` : objectif à 0, sans erreur. Aucun format de sauvegarde changé.

## 8. Tests

- Nouveau `tests/habitatsniveaux.luau` (80 contrôles) : courbe, objectifs (bornes, NaN, espèces d'autres îles), tables par île/niveau, intro Savane, bot payé avec ses pièces, effets branchés avec plafonds, effets retirés jamais produits, niveau 6 par famille, niveau 7 branché, textes, sauvegardes, libellés.
- Adaptés (aucun contrôle affaibli) : `zooincome`, `habitats` (coûts exacts du Buffle avec la nouvelle courbe) ; `levelsv2` (Savane 2 = habitat Buffle niveau 2 au lieu d'« 1 habitat niveau 2 » ; scénario Savane 4 avec Éléphant 3 et 8 améliorations ; **ajout** : Savane 5 refusé à 18 améliorations, accepté à 20) ; `migratedlevels` (état avec `HabitatBySpecies`) ; `explorations` (le bot paie aussi les nouveaux objectifs ; résultats identiques) ; `runtime` (les profils « niveau 5 rempli » de Savane et Jungle ont un zoo sauvegardé à 20 / 26 améliorations) ; `habitatperks` (textes reformulés comparés exactement ; Ptéranodon niveau 7 = saut) ; `habitatruntime` (le lasso ciblé du niveau 6 se teste sur le Tigre, félin, au lieu du Rhinocéros devenu « aimant »).
- `tools/run_tests.sh` rc=0 sans « ECHEC », `stylua --check src` propre, `rojo build` OK, `economy_sim --section luasync` OK (tables + courbe), `--section retention` OK, `--section habitats` OK.

## Reste à faire

1. **P3 non fait (budget)** :
   - jeton d'amélioration gratuit (niveaux 2 et 4 de chaque île, monte un habitat de l'île jusqu'au niveau 4) : compteur serveur dans `ZooState` + fusion monotone `ZooSave.merge`, action validée `ZooActions.useUpgradeToken` (niveau ≤ 4, espèce de l'île, compteur > 0), versement dans `LevelRewards.CRATES` voisin, bouton dans `ZooUI` (zone de l'agent enclos) ;
   - décor exclusif au niveau 5 de chaque île : 5 décors cosmétiques (`ZooData`, `Attract = 0`) versés une fois à la validation (drapeau `LevelClaimed` existant) ;
   - 4 stades visuels d'enclos (niveaux 1, 4, 7, 9) dans `HubZoo`/`BoatFactory` avec des props existants : laissé à l'agent « enclos cliquables » qui modifie ces fichiers.
2. Brancher `ZooUIModel.habitatGoal` dans la fiche d'habitat de `ZooUI` (une ligne de texte) quand l'agent ZooUI aura fini.
3. Pression d'argent : les habitats demandés ne pèsent pas (goulot 0 %). Si l'on veut que le zoo compte davantage, monter `HUP` dans `economy_sim.LEVELS` (la section `habitats` refuse au-delà de 15 % de goulot).

## Risques / à vérifier dans Studio

- **Frôlement pardonné** : 0,35 stud latéral à pleine vitesse sur l'autruche ; à ressentir (doit rester discret). Les règles de mort ne changent pas.
- **Vol plané** du vautour (+15 % de durée de bond) : vérifier que l'atterrissage reste lisible.
- Le guide du bateau peut maintenant pointer le bouton Zoo : vérifier que le joueur comprend qu'il faut améliorer un habitat (libellé « Habitat Buffle au niveau 2 »).
- Les joueurs en cours de niveau voient apparaître un objectif d'habitat ; les niveaux déjà validés ne bougent pas.
- `WildRushServer` : seulement 3 retouches locales (marge de choc, action « ruades ») ; aucun nouveau local racine. `Flight.lua` non touché.
