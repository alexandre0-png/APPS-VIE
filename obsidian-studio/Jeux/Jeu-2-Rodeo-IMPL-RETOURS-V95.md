# Rodéo : implémentation des retours de test v95

Source : `Jeu-2-Rodeo-RETOURS-TEST-V95.md`. Règles : `Jeu-2-Rodeo-REGLES-DE-BASE.md`. Chaque agent complète sa section.

## Progression (R3, R6, R9 fréquence, R11, R12, enclos « ??? »)

Branche `retours-progression` (base `f36955f`). Tout vérifié par tests Lune et simulation (`tools/economy_sim.py`), rien vu dans Studio.

### R3 : monture de départ = animaux capturés seulement
- **Cause trouvée** : le tutoriel faisait lasser une espèce NOUVELLE (`Guide.LESSON_SPECIES` = Autruche, Hyène…). La capture de l'Autruche (animal scripté du tutoriel) l'ajoutait à `Variants` : le sélecteur (qui liste bien les variantes possédées) proposait donc l'Autruche dès la fin du tutoriel. Ni le profil de départ (`Profile.default` : Buffle seul), ni `ProgressionTables`, ni un sélecteur listant le catalogue n'étaient en cause. Le profil « Mode test Studio » (`StudioFallback`) est un profil neuf normal (`TestUnlockAll = false`).
- **Correction à la source** : `Guide.LESSON_SPECIES = { "Buffalo" }` ; `Guide.lessonSpecies` rend toujours le Buffle ; `Guide.validLesson` : un tutoriel en cours qui avait mémorisé une autre espèce repasse au Buffle (`Tutorial.lesson`). Le tutoriel apprend la capture sur un buffle (déjà possédé) et ne débloque aucune espèce.
- Serveur : `chooseStartMount` refuse une monture non possédée (départ sur le buffle, choix invalide effacé) ; `StartMount` (remote) vérifiait déjà la possession.
- Client : un choix absent de la liste retombe sur le Buffle (et non sur la première espèce par ordre alphabétique).

### R6 : apparition par la progression, début léger
- `SpawnProgression` : Savane niveau 1 = Buffle + Zèbre seulement (l'Éléphant passe au niveau 2) ; niveau 2 : Éléphant (300 m), Autruche (500 m), Hyène (700 m) ; niveau 3 : Girafe (1 000 m), Vautour, Flamant ; niveau 4 : Lion, Léopard ; niveau 5 : Guépard. Les niveaux se gagnent par les objectifs : une espèce apparaît par la progression (objectifs passés), plus seulement par la distance. Une île fermée ne génère jamais ses zones (`Access.config`, inchangé).
- Densité : `SpawnProgression.EarlyDensity` = ×0,8 au niveau 1, ×0,9 au niveau 2 (6 → 4,8 animaux par segment de 150 m au départ). Sans table de niveaux (outils, tests) : inchangé.
- Zoo : `Hub.penEntries` (pur, testé) : un enclos « ??? » n'est affiché que pour une espèce débloquable au niveau d'exploration actuel de son île (`SpawnProgression.discoverable`) ; les autres sont cachées. Nouveau joueur : Buffle + Zèbre « ??? » (au lieu de Buffle + Zèbre + Éléphant + Girafe). ZooDeck/BoatFactory inchangés (budgets, parcelles libres).

### R9 : fréquence des variantes (le rendu appartient à l'agent C)
- `Variants.earlyScale` : poids des variantes non communes × (0,12 + 0,88 × progression^1,5) (`GameConfig.Variants.StartScale/StartCurve`). Buffle au départ : base **86 %** (42 % avant), Insolite 8 %, Rare 5 %, Précieuse 1 %, Mythique 0,1 %. À 3 000 m : base 55 % (35 % avant). À progression pleine (6 000 m) : inchangé (base 30 %, Mythique 0,9 %).
- Niveau : `Variants.progress(..., level)` ajoute 0,03 de progression par niveau d'exploration au-delà du 1er (borne 4 niveaux).
- Introduction (complément utilisateur) : `Variants.gateFor` : tant qu'aucune île n'est terminée ET moins de 8 espèces possédées (`FullUnlockSpecies`), seules la base et la PREMIÈRE variante Insolite de chaque espèce peuvent apparaître (base 95 % au départ, aucune Rare ni mieux). Branché par `Progress.variantGate` → `Track:SetContext`.
- Première variante capturée : message unique « VARIANTE ! MÊME ESPÈCE, AUTRE PELAGE : CHAQUE VARIANTE S'AJOUTE À TA COLLECTION » (drapeau `GuideDone` « VariantIntro », `Progress.onCapture`). À la capture, pas à la rencontre (la rencontre est dans le code de capture de l'agent A).

### R11 : prix en pièces
- **Constat** : aucun achat d'ANIMAL en pièces n'existe dans le code. La boutique (`ShopUI`, onglet « Skins » = catégorie « Animaux et skins ») ne vend que des produits Robux (skins, teintes, boss) ; dans Studio, les achats Robux sont simulés et gratuits, d'où l'impression de « tout débloquer ». Produits et prix Robux : **non touchés**.
- Ce qui se débloque en pièces : les zones du bateau (`Hub.Zones`, enclos d'une nouvelle île). Coûts : Jungle 400 → **4 000**, Glacier 1 200 → **10 000**, Polaire 1 900 → **16 000**, Antique 2 400 → **24 000** (zones « bientôt » 30 000 / 70 000). En courses (gain moyen, simulation) : Jungle = ~10 courses Savane intermédiaire (398) / ~27 de débutant (146) ; Glacier = ~16 courses Montagne (630) ; Polaire = ~21 courses Neige (774) ; Antique = ~26 courses Antique (921). La zone exige toujours les 5 niveaux de son île : la capture et les objectifs restent la voie normale.

### R12 : niveaux et îles (intro raide, suite longue)
Recherche (aucun code ni asset copié) : dans Rodeo Stampede, chaque niveau du zoo demande 3 missions de course (« monter N animaux », « courir X m », « capturer »…), qui débloquent l'amélioration suivante ; 5 niveaux par île, puis le boss ; les habitats s'améliorent en pièces jusqu'au niveau 9 et font apparaître des variantes. Jeux idle/tycoon : coûts exponentiels, récompenses linéaires, premières étapes très courtes puis ralentissement (sources ci-dessous).

Choix : objectifs de la Savane 1 à 3 COURTS et clairs (capturer un buffle et un zèbre, courir 300 m, puis 500 m, puis 1 000 m), puis nettement plus longs ; toutes les îles suivantes ~×3,4 en explorations, ×3 en pièces, ×2 en explorations longues. Nouveaux seuils `Profile.RUN_DISTANCES` 300 et 500 m (compteurs additifs, anciennes sauvegardes complétées depuis le meilleur résultat).

| Île | Explorations moyennes (simulation, avant → après) | Détail après |
|---|---|---|
| Savane | 28 → **97** | niv. 1 : 2 ; niv. 2 : 3 ; niv. 3 : 7 ; niv. 4 : 23 ; niv. 5 : 60 |
| Jungle | 54 → **162** | 18 / 40 / 70 / 105 / 160 explorations cumulées |
| Montagnes glacées | 49 → **162** | 18 / 40 / 70 / 110 / 160 |
| Terrains polaires | 57 → **191** | 20 / 50 / 85 / 130 / 190 |
| Antique | 67 → **221** | 22 / 55 / 100 / 150 / 220 |

Total : ~254 → ~830 explorations (≈ 13 h → 42 h de jeu actif, 3 min par exploration). Bloc V2 de `ProgressionTables.lua` régénéré par `python3 tools/economy_sim.py --section luasync --write` (vérifié `luasync : OK`).

Sauvegardes : un niveau déjà validé (`LevelClaimed`) reste acquis (`Progress.forcedDone`) ; une île terminée reste terminée ; aucune donnée retirée. Seul un niveau en cours suit les nouveaux objectifs.

### Tests adaptés (règle changée, expliqué dans chaque test)
`guide` (leçon = Buffle), `runtime` (tutoriel sans nouvelle espèce ; profils « niveau 5 rempli » aux nouveaux chiffres ; zone Jungle 4 000), `refonteb` (Éléphant au niveau 2, Lion au niveau 4, densité de début), `courses` (tableau des variantes au départ ; l'ancien plafond « Mythique < 3× sa chance de départ » remplacé par la borne absolue < 1 % et des tests de gate), `levelsv2` / `migratedlevels` (nouveaux objectifs), `hub` / `raceislands` (coûts des zones, `Hub.penEntries`).

### Risques / à vérifier dans Studio
- Densité ×0,8 au niveau 1 : vérifier qu'on trouve toujours un animal où atterrir.
- Durée réelle des niveaux 4-5 de la Savane (60 explorations pour le 5) pour un vrai débutant qui progresse.
- `VAR` (variantes à posséder) sous le gate d'introduction : atteignable (première Insolite de chaque espèce) mais rare au départ.

### Sources
- [Rodeo Stampedia : Missions](https://rodeo-stampede.fandom.com/wiki/Missions), [Habitats](https://rodeo-stampede.fandom.com/wiki/Habitats), [Zoo Coin](https://rodeo-stampede.fandom.com/wiki/Zoo_Coin)
- [148apps : guide du zoo](https://148apps.com/news/rodeo-stampede-guide-to-running-your-zoo), [Pocket Gamer : débloquer les animaux](https://www.pocketgamer.com/rodeo-stampede/how-to-unlock-every-animal-in-rodeo-stampede)
- [The Math of Idle Games (Game Developer)](https://gamedeveloper.com/design/the-math-of-idle-games-part-i), [Idle Idol : balancing](https://gamedeveloper.com/design/balancing-tips-how-we-managed-math-on-idle-idol), [Idle Game Design Principles](https://ericguan.substack.com/p/idle-game-design-principles)
- [Pet Simulator 99 : zones payantes (bloxodes)](https://bloxodes.com/wiki/pet-simulator-99/areas) : zones achetées en pièces à coût croissant, porte de progression.
