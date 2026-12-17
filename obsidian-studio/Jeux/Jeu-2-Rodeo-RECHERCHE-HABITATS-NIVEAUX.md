# Jeu 2 : Rodéo (WILD RUSH) : recherche habitats et passages de niveau, adaptation à l'échelle Roblox

Date : 2026-12-16. Base : `c95d5c9` (branche `claude/jolly-cannon-w2wx5h`). Mission de recherche et de conception : **aucun code ni test modifié**, seul ce document est ajouté.

Demande : « Regarde sur le wiki quelles sont les améliorations d'habitats, on fait pareil ; et pareil pour les passages de niveau, à l'échelle Roblox. »

Contraintes respectées : `Jeu-2-Rodeo-REGLES-DE-BASE.md` prioritaire ; aucun contenu payant aléatoire ; aucun prix ni produit Robux touché ; on reprend des **règles et un rythme**, jamais du code, des assets ou des textes du jeu d'origine.

Niveaux de confiance : **Élevé** = page du wiki lue (citation) ou code lu ; **Moyen** = guide tiers ou recoupement ; **Faible** = déduction ou source unique peu établie.

---

## 1. Accès aux sources

- Le wiki **Rodeo Stampedia** (`rodeo-stampede.fandom.com`) est **accessible** (lu par extraction de pages le 2026-12-16). Pages lues : Habitats, Zoo Coin, Missions, Sky Zoo, Parks, Badges, Savannah 2 à 5, Jungle 1, Jungle 5, Species: Zebra, Species: Buffalo.
- Sources secondaires : guide stratégique Reddit r/RodeoStampede (2016), TalkAndroid (2016), PlayerAssist (2016), Gamermovil (2022), NamuWiki (2024), centre d'aide officiel Rodeo Stampede (zendesk, 2025), Gamerch (wiki japonais, 2022).
- Roblox : GameAnalytics « 2026 Roblox Benchmark Report », Roblox Creator Hub (Onboarding, Engagement, Retention), rolearn.dev (tendances mobiles 2026), Alone Studios (conception de simulateurs), guides Adopt Me (vieillissement des animaux).
- **Non trouvé** : le coût en pièces de chaque niveau d'habitat du Sky Zoo n'est publié sur aucune des pages lues. La durée réelle par île dans le jeu d'origine n'est mesurée par aucune source fiable.

---

## 2. Ce que dit le wiki : les HABITATS

### 2.1 Fonctionnement (confiance : Élevé)

- 9 améliorations par espèce : « Habitats of animal species can be upgraded up to 9 times, with each habitat upgrade boosting the respective species' abilities, or allowing the player to unlock more animals. » ([Habitats](https://rodeo-stampede.fandom.com/wiki/Habitats))
- Sky Zoo : **uniquement des pièces**, coût croissant, aucun prérequis d'animaux ou de variantes : « Habitats are upgraded by spending Zoo Coin. Higher upgrades cost more to upgrade, but it means that the player can fully upgrade their habitat as soon as they tame the base animal. » (même page)
- Il faut d'abord **construire** l'habitat (niveau 0) ; au niveau 0, l'habitat ne rapporte aucun billet (« no ticket money is gained from them »).
- Space Zoo : pas de pièces ; **3 missions terminées = 1 amélioration**, à choisir parmi 3 habitats tirés au hasard (mode gratuit, sans achat). Ocean Zoo : une amélioration tous les X mètres cumulés, X augmentant de 500 m à chaque fois. (même page)

### 2.2 Niveaux fixes communs à toutes les espèces (confiance : Élevé)

| Niveau | Sky Zoo | Space Zoo | Ocean Zoo |
|---|---|---|---|
| 2 | (propre à l'espèce) | +2 variantes rares dans la cavalcade | |
| 4 | **+50 % de billets** de l'espèce | | |
| 5 | (propre à l'espèce) | +2 variantes rares | **+50 % de billets** |
| 7 | **Pièces bonus** en faisant une action sur l'espèce | | |
| 8 | **×2 variantes rares** dans la cavalcade | ×2 variantes rares | |
| 9 | **+1 variante rare** ajoutée à la cavalcade | +1 variante rare | ×2 variantes rares |

Source : tableaux de la page [Habitats](https://rodeo-stampede.fandom.com/wiki/Habitats).

### 2.3 Niveaux propres à l'espèce : types d'effets (confiance : Élevé pour les deux espèces citées, Moyen pour la généralisation)

Exemple Zèbre ([Species: Zebra](https://rodeo-stampede.fandom.com/wiki/Species:_Zebra)) : niveau 1 « Ride for an extra 2s before a zebra gets angry » ; 2 ruades qui repoussent les autres animaux ; 3 « Landing on a zebra doesn't reduce your lasso size » ; 5 ruades moins violentes en colère ; 6 « While you are in the air, zebras move towards your lasso ».

Exemple Buffle ([Species: Buffalo](https://rodeo-stampede.fandom.com/wiki/Species:_Buffalo)) : 1 aimant en l'air ; 2 +2 s avant colère ; 3 charge à l'atterrissage ; 5 charge ×2 ; 6 +1 s avant colère.

Familles d'effets observées (Reddit 2016, TalkAndroid 2016 : confiance Moyen) :
- **temps avant colère** (+1 à +2 s), le plus fréquent : « Most upgrades will just allow you to travel for longer on an animal before it gets angry » ;
- **pouvoir** de l'espèce débloqué au niveau 3, renforcé au niveau 5 (charge, casser les rochers, manger, sprint) ;
- **confort de saut** : aimant vers le lasso, lasso qui ne rétrécit pas, éjection de secours en cas de choc (Autruche niveau 5) ;
- **caisses ×N** pour certaines espèces (Autruche ×3, Vautour ×5 : Gamerch, confiance Moyen) ;
- « All upgrades that actually effect the performance of an animal stop at level 6 » (Reddit) : les niveaux 7 à 9 sont économie et collection.

### 2.4 Effet visuel (confiance : Élevé)

Le wiki montre 10 images d'habitat, du niveau 0 au niveau 9 (« Sky Zoo Level 0.png » à « Level 9.png ») : l'enclos s'enrichit visiblement à chaque niveau.

### 2.5 Revenus du zoo (confiance : Élevé pour le principe, Moyen pour les montants)

- Ouverture du zoo **toutes les 6 h** (sauf tout début : 5 min, 10 min, puis 1 h) ; gain = prix du billet × nombre de familles ([Zoo Coin](https://rodeo-stampede.fandom.com/wiki/Zoo_Coin)).
- Billet : 1 pièce par animal apprivoisé, 2 pour les habitats doubles, avant le bonus du niveau 4 (même page). Reddit : « Opening the zoo automatically gives 10 gold per family » plus 1 ou 2 par animal.
- Autres sources de pièces : missions (1 à 3 étoiles, 50/100/150 en Savane jusqu'à 5 000/7 500/10 000 en Toundra, [Missions](https://rodeo-stampede.fandom.com/wiki/Missions)), caisses en course, bonus d'action du niveau 7.
- Pas de revenu « par minute » continu : c'est un **paquet périodique** (hors ligne de fait, puisque le minuteur tourne sans le joueur).

---

## 3. Ce que dit le wiki : les PASSAGES DE NIVEAU

### 3.1 Structure (confiance : Élevé)

- 5 régions du Sky Zoo × 5 zones = **25 étapes** (Savannah 1…5, Jungle 1…5, Mountains, Outback, Tundra). On passe d'une zone à l'autre en « améliorant le bateau » (NamuWiki ; pages de zone du wiki).
- Pas d'XP de joueur : chaque zone a une **liste de conditions** à remplir puis un **prix en pièces**.

### 3.2 Conditions par zone (confiance : Élevé, pages de zone)

| Zone | Conditions (en plus de la zone précédente) | Débloque |
|---|---|---|
| [Savannah 2](https://rodeo-stampede.fandom.com/wiki/Savannah_2) | apprivoiser 3 animaux ; habitat Buffle niveau 2 ; 100 pièces | Autruche |
| [Savannah 3](https://rodeo-stampede.fandom.com/wiki/Savannah_3) | améliorer les habitats de Savane **6 fois** ; 5 missions ; 300 pièces | Girafe, élevage, bébés |
| [Savannah 4](https://rodeo-stampede.fandom.com/wiki/Savannah_4) | apprivoiser 10 animaux ; habitat Éléphant niveau 3 ; 500 pièces | Vautour, boss, Ocean Zoo |
| [Savannah 5](https://rodeo-stampede.fandom.com/wiki/Savannah_5) | améliorer les habitats de Savane **24 fois** ; 20 missions ; 1 000 pièces | Lion, espèces menacées |
| [Jungle 1](https://rodeo-stampede.fandom.com/wiki/Jungle_1) | améliorer les habitats de Savane **40 fois** ; apprivoiser 25 animaux ; 2 500 pièces | Sanglier |
| [Jungle 5](https://rodeo-stampede.fandom.com/wiki/Jungle_5) | 27 missions ; habitat Hippo niveau 6 ; 8 100 pièces | Toucan |

Constat : **l'amélioration des habitats est la colonne vertébrale du passage de zone** (6, 24 puis 40 améliorations en Savane ; un habitat précis à un niveau précis), à côté des missions et des captures. Aucune condition de distance ou de nombre de courses.

### 3.3 Missions (confiance : Élevé)

« missions give coins and count towards the amount of missions needed to unlock the next boss mission » ; 3 missions en même temps (zendesk : « up to 3 missions at once ») ; nouvelles missions toutes les 6 h (ou publicité) ([Missions](https://rodeo-stampede.fandom.com/wiki/Missions)).

### 3.4 Récompenses de passage (confiance : Élevé)

- Nouvelle espèce et son habitat, parfois un système (élevage, boss, Ocean Zoo).
- Badges (monnaie premium gratuite) : 30 par étape en Savane, 35 Jungle, 40 Montagnes, 45 Outback, 50 Toundra, +30 au changement de région ([Badges](https://rodeo-stampede.fandom.com/wiki/Badges)).

### 3.5 Rythme (confiance : Faible)

Aucune durée mesurée par île. Indices : minuteurs de 6 h (missions, zoo) qui étalent le jeu sur des semaines ; « In remote areas, especially in the tundra, the cost skyrockets » (NamuWiki) ; parcs à 37,5 millions de pièces jugés abusifs (« significant backlash », [Parks](https://rodeo-stampede.fandom.com/wiki/Parks)). Le rythme mobile d'origine repose sur l'attente, **pas transposable tel quel à Roblox**.

---

## 4. L'échelle Roblox

| Donnée | Valeur | Source | Confiance |
|---|---|---|---|
| Session moyenne d'un jeu (jeux > 1 M MAU) | médiane **9,8 min**, p75 12,0, p90 14,7, p99 21,1 | [GameAnalytics 2026](https://www.gameanalytics.com/reports/2026-roblox-report) | Élevé |
| Sessions par jour et par jeu | médiane 1,56 ; top 10 % : 3,22 | GameAnalytics 2026 | Élevé |
| Rétention J1 / J7 / J30 | médiane 10,3 % / 1,6 % / 0,5 % ; top 1 % : 22,2 / 9,1 / 4,7 | GameAnalytics 2026 (via Wrisp) | Élevé |
| Appareils | 44 % mobile + PC, 41 % PC seul, 12 % mobile seul | GameAnalytics 2026 | Élevé |
| Part mobile des sessions | ~70 % des sessions, sessions mobiles 11-14 min ; simulateurs 73 % mobile, 13 min | [rolearn.dev 2026](https://rolearn.dev/trend-reports/roblox-mobile-gaming-trends-2026) | Faible (source unique) |
| Conception | « Keeping thresholds low for a player's early levels allows them to level up quickly » ; « Balance the progression system to not gate off the fun » | [Creator Hub Onboarding](http://create.roblox.com/docs/en-us/production/game-design/onboarding), [Engagement](https://create.roblox.com/docs/production/analytics/engagement) | Élevé |
| Simulateurs | première amélioration dans la 1re minute ; éviter les murs de prix ; temps entre objectifs stable ou en légère hausse | [Alone Studios](https://alonestudios.dev/guides/roblox-simulator-game-design) | Moyen |
| Jeux de collection à succès | Adopt Me : 6 stades par animal, 25 tâches (Commun) à ~60+ (Légendaire) ; Pet Simulator 99 : zones achetées en monnaie à coût croissant, plusieurs centaines de zones | guides Adopt Me (bloxswaps, gameboost), [PS99 wiki](https://pet-simulator.fandom.com/wiki/List_of_Areas_(Pet_Simulator_99)) | Moyen |

Conséquences pour nous :
1. **Une course (≈ 3 min) = l'unité ; une session = 3 à 5 courses** (10-15 min). Chaque session doit valider au moins un objectif ou une amélioration.
2. Pas de minuteur d'attente comme levier de rythme (le jeu d'origine en abuse) ; le rythme vient des objectifs et des prix.
3. La très grande majorité des joueurs ne dépassera pas l'île 2 (J7 médian 1,6 %) : le chemin principal doit être **court et généreux au début**, la longueur doit se trouver dans le **contenu optionnel** (habitats 7-9, variantes, Dex), pas dans des objectifs obligatoires de 100+ courses.

---

## 5. Notre implémentation (lue à `c95d5c9`, sans modification)

| Fichier | Ce qui existe |
|---|---|
| `ZooData.lua` | 117 espèces (14 îles), classe Common…Legendary, 11 groupes (familles). |
| `Habitats.lua` | `MAX_LEVEL = 9` ; débloqué au niveau 1 à la capture (`Habitats.unlock`) ; amélioration **en pièces seulement**, un niveau à la fois ; capacité visiteurs 4…84 ; bonus de rareté de groupe 1 %…9 %. |
| `ZooIncome.lua` | revenu/h = `BASE_H` (24/36/60/96/156) × île × `LEVEL_MULT` (1 → 6,3) × variantes (≤ +50 %) × services/décor ; coût = `UPGRADE_BASE` (80/120/200/320/520) × île (1 → 4) × `COST_FACTOR` (1, 2, 3,5, 6, 10, 16, 25, 40). |
| `Visitors.lua` | gain hors ligne 50 %, plafond 4 h (5 h, 6 h avec le coffre). |
| `HabitatPerks.lua` | 9 niveaux décrits, fixes 4 (+50 % billets), 8 (×2 rares), 9 (+1 variante rare ou pièces par chevauchée) ; génériques : 1 fréquence ×2/×3, 2 colère +1/+2 s, 3 et 5 pouvoir (capacité du catalogue ou caisses ×2…×5), 6 lasso ×1,25 (Rare) / saut ×1,25 (Épique) / colère, 7 pièces d'action par famille ; 6 exceptions (Buffle, Vautour, Éléphant, Gorille, Autruche, Lion). |
| `PerkRuntime.lua` + `WildRushServer` | **branchés** : SpawnMult, AngerBonusSeconds, pouvoir de capacité, Breaks (coups/rochers), RareMult et variante rare, JumpDistanceMult, LassoRangeMult (cible et en l'air), ChargeOnLand/ChargeDuration, AirMagnet, pièces d'action, CoinBonusPerRide, CrateMult, mécanique Manger ; TicketMult côté revenu (`Habitats.incomeWithPerks`). **Déclarés mais non consommés** (seul `PerkRuntime.sanitize` les lit) : `SafeCollision`, `WaterSpeedBonus`, `DiveSteady`, `LowerPerches`, `SmashElephants` (pas de règle propre). |
| `ProgressionTables.lua` (bloc V2 généré par `tools/economy_sim.py`) + `Objectives.lua` | 5 îles × 5 niveaux = 25 ; objectifs : explorations, espèces vues/capturées, variantes, pièces gagnées, distance/échanges/survie par course, courses propres, `HabitatsAtLevel` (N habitats de l'île au niveau ≥ Min), boss. Explorations cumulées : Savane 2/5/12/35/70, Jungle 18/40/70/105/160, Glacier 18/40/70/110/160, Polaire 20/50/85/130/190, Antique 22/55/100/150/220 (≈ 800). |
| `LevelRewards.lua` | 150/250/400/600/1 500 pièces × multiplicateur d'île + caisse fixe (aucune, Améliorée, Rare, Rare, Légendaire), aucune part de hasard. |
| `Hub.lua` | zones du bateau : Jungle 4 000, Glacier 10 000, Polaire 16 000, Antique 24 000 ; exigent les 5 niveaux de l'île. |
| `IMPL-RETOURS-V95.md` | rythme ≈ 830 explorations ≈ **42 h** de jeu actif (3 min par exploration). Le passage annoncé à 60-80 h « en cours » n'est dans aucune note lue à `c95d5c9`. `IMPL-RETOURS3-EXPLORATIONS` : absent. |

Coûts actuels pour monter un habitat de 1 à 9 (Savane) : Commun **8 280**, Peu commun 12 420, Rare **20 700**, Épique **33 120** ; les 11 habitats de la Savane au maximum : **≈ 202 900 pièces**, soit 500 à 1 300 courses de Savane (154 à 398 pièces par course, ECONOMIE-V2 §9).

Visuel : aucun changement d'apparence de l'enclos selon le niveau n'a été trouvé dans `HubZoo.lua` (recherche « level » sans résultat) ; à confirmer dans Studio.

---

## 6. Tableau « wiki vs notre jeu »

| Aspect | Wiki (Sky Zoo) | Notre jeu | Écart |
|---|---|---|---|
| Nombre de niveaux | 9 (+ construction niveau 0) | 9 (niveau 1 à la capture) | aligné |
| Condition d'amélioration | pièces seules, coût croissant | pièces seules, coût croissant | aligné |
| Coût par niveau | non publié | ×1 à ×40, total ×103,5 la base | longue traîne très lourde (voir §5) |
| Niveau 4 | +50 % billets | +50 % billets (`TicketMult`) | aligné |
| Niveau 7 | pièces d'action | pièces d'action par famille | aligné |
| Niveau 8 / 9 | ×2 rares / +1 variante rare | idem (repli pièces si pas de variante rare) | aligné |
| Niveaux 1-3, 5-6 | colère, pouvoir, confort de saut (aimant, lasso, éjection) | colère, pouvoir, fréquence, lasso/saut ; 5 effets non branchés | effets déclarés non actifs |
| Lasso | rétrécit à chaque changement de monture ; perk « ne rétrécit pas » | rétrécit avec la distance (R10, `Flight.lua`) ; aucun perk de lasso conservé | perk à adapter |
| Visuel | 10 stades d'enclos | non trouvé | manque |
| Revenus du zoo | paquet toutes les 6 h | continu par heure + hors ligne 50 % (4-6 h) | adapté à Roblox, à garder |
| Unité de passage | 25 zones, conditions + prix | 25 niveaux (5 × 5), objectifs + prix de zone | aligné en structure |
| Cœur du passage | **améliorations d'habitats** (6/24/40), habitat nommé au niveau N, missions, captures | **nombre d'explorations** (70 à 220 par île), `HabitatsAtLevel` léger (1 à 4 habitats au niveau 2-4) | priorité inversée |
| Missions | 3 à la fois, étoiles, pièces | missions en partie (lot 7) hors objectifs de niveau | acceptable |
| Récompenses de passage | espèce, habitat, badges | pièces + caisse fixe ; espèces par `SpawnProgression` | manque un gain « visible » par niveau |
| Rythme | minuteurs 6 h, coûts qui explosent en fin | ≈ 42 h actives, chemin obligatoire | trop long pour Roblox si 60-80 h obligatoires |

---

## 7. Liste des écarts

1. **E1 (majeur)** : le passage de niveau repose sur le volume d'explorations ; dans le jeu d'origine il repose sur les **améliorations d'habitats**. Résultat : les habitats sont un à-côté au lieu d'être le moteur.
2. **E2 (majeur)** : longue traîne des coûts (×40 au niveau 9) : ~203 000 pièces pour la seule Savane ; les niveaux 7-9 restent hors d'atteinte pendant tout le chemin principal.
3. **E3** : 5 effets d'habitat affichés au joueur mais sans effet en course (`SafeCollision`, `WaterSpeedBonus`, `DiveSteady`, `LowerPerches`, `SmashElephants`) : promesse non tenue dans le panneau Lv 1-9.
4. **E4** : aucun perk de lasso conservé, alors que c'est la famille d'effets la plus utile du jeu d'origine et que R10 fait rétrécir le lasso.
5. **E5** : pas de stade visuel par niveau d'habitat dans le hub (à confirmer).
6. **E6** : pas d'objectif « habitat de telle espèce au niveau N » (le wiki en a un par région : Buffle 2, Éléphant 3, Hippo 6), alors que c'est ce qui apprend au joueur à lire les avantages.
7. **E7** : récompense de niveau = pièces + caisse ; rien qui se voit dans le zoo.
8. **E8 (rythme)** : 42 h de chemin obligatoire (et 60-80 h si l'allongement en cours est fait sur les explorations) contre un public Roblox à J7 médian 1,6 % : le contenu tardif sera vu par très peu de joueurs.
9. **E9 (conformité)** : l'en-tête des exceptions de `HabitatPerks.lua` dit « textes reproduits tels quels » du jeu de référence (traductions des descriptions) ; à reformuler avec nos mots pour rester dans « règles et rythme seulement ».

---

## 8. Proposition chiffrée

### 8.1 Habitats : 9 niveaux conservés, coûts reprofilés

Nouveau `COST_FACTOR` (niveau atteint) : **2:1, 3:2, 4:3, 5:4,5, 6:6,5, 7:9, 8:13, 9:18** (total ×57 au lieu de ×103,5). `UPGRADE_BASE` et `COST_ISLAND` inchangés.

| Classe (Savane) | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | Total 1→9 (actuel) |
|---|---|---|---|---|---|---|---|---|---|
| Commun (80) | 80 | 160 | 240 | 360 | 520 | 720 | 1 040 | 1 440 | **4 560** (8 280) |
| Peu commun (120) | 120 | 240 | 360 | 540 | 780 | 1 080 | 1 560 | 2 160 | 6 840 (12 420) |
| Rare (200) | 200 | 400 | 600 | 900 | 1 300 | 1 800 | 2 600 | 3 600 | **11 400** (20 700) |
| Épique (320) | 320 | 640 | 960 | 1 440 | 2 080 | 2 880 | 4 160 | 5 760 | 18 240 (33 120) |

Repères : les 11 habitats de Savane au niveau 4 = **11 760 pièces** (≈ 40 courses de Savane, dans le budget de l'île avec la zone Jungle à 4 000) ; au niveau 6 = 33 300 ; au maximum = 111 700. Les coûts des vieilles îles ne montent pas alors que les gains de course montent (Jungle 487, Antique 1 935 par course) : finir les habitats de Savane devient naturellement un objectif de milieu de jeu (le wiki fait pareil avec la valeur des missions alignée sur la zone la plus haute).

Conditions d'amélioration : **pièces seules** (comme le wiki), un niveau à la fois, aucun hasard, aucun Robux. Option sans Robux : un **jeton d'amélioration gratuite** (fixe, non achetable) donné par certains niveaux d'île (voir 8.3).

### 8.2 Avantages par niveau et par famille

Niveaux fixes inchangés (4 billets +50 %, 7 pièces d'action, 8 rares ×2, 9 variante rare). Le niveau 6 devient l'avantage de **famille** (au lieu de « colère +1 s » pour Commun/Peu commun), pour que chaque famille ait un style de course :

| Famille (`ZooData.Groups`) | Niveau 6 proposé | État dans `PerkRuntime` |
|---|---|---|
| Grands herbivores | **Lasso retrouvé** : atterrir sur l'espèce rend +15 % du rayon de lasso perdu (borne : jamais au-dessus du rayon de départ) | **nouveau** (`Flight.lua`), adapte « le lasso ne rétrécit pas » à notre règle R10 |
| Grands félins, Prédateurs | lasso ×1,25 pour attraper l'espèce | existe (`LassoRangeMult`, `targetRangeMults`) |
| Espèces volantes | saut ×1,25 depuis l'espèce | existe (`JumpDistanceMult`, `leapOpts`) |
| Espèces aquatiques | +15 % puis +30 % de vitesse dans l'eau | déclaré, **à brancher** (`WaterSpeedBonus`) |
| Reptiles | éjection de secours : un choc frontal éjecte vers l'animal le plus proche au lieu de tuer, 1 fois par course | déclaré, **à brancher** (`SafeCollision`) |
| Primates | grand lasso en l'air ×1,5 | existe (`LassoAirOnly`) |
| Marsupiaux | saut ×1,25 | existe |
| Dinosaures | casse les obstacles | existe (`Breaks`) |
| Fantastiques | aimant en l'air (dérive bornée) | existe (`AirMagnet`, `magnetX`) |
| Insectes | fréquence ×3 | existe (`SpawnMult`) |

Autres effets : brancher `DiveSteady` (Vautour) et `LowerPerches` (Vautour) ou les remplacer dans `HabitatPerks` par des effets déjà branchés ; `SmashElephants` doit autoriser la collision Éléphant contre Éléphant sauvage sans mourir (règle à écrire) ou être retiré du texte. Nouveau facultatif : **ruade adoucie** (`CalmBuck`, amplitude ×0,6 en colère) pour les herbivores au niveau 5 sans capacité au catalogue. Toutes les nouvelles valeurs entrent dans `HabitatPerks.LIMITS` et sont relues côté serveur.

Visuel : 4 stades d'enclos au lieu de 10 (échelle Roblox, coût d'art) : **niveau 1** (clôture simple), **4** (abri + point d'eau), **7** (décor de la famille), **9** (arche dorée + plaque « Max »). Le joueur voit son zoo grandir sans 10 modèles par espèce.

### 8.3 Passage de niveau et d'île

Deux nouveaux types d'objectif (`Objectives.lua`) :
- `HabitatUpgrades` : somme des améliorations des habitats de l'île (Σ niveau − 1), l'équivalent de « améliorer les habitats de Savane 24 fois » ;
- `HabitatLevel` `{ Species, Min }` : un habitat précis au niveau N (habitat « signature »).

`HabitatsAtLevel` reste pour la compatibilité des sauvegardes (`LevelRewards.migrate` garde les niveaux acquis).

Explorations cumulées proposées (3 min par exploration) et objectifs d'habitat :

| Île | Niv. 1 | Niv. 2 | Niv. 3 | Niv. 4 | Niv. 5 (boss) | Durée active | Actuel |
|---|---|---|---|---|---|---|---|
| Savane (11 esp.) | 2 expl. | 5 ; Buffle niv. 2 | 12 ; 4 amél. | 28 ; Éléphant niv. 3 ; 10 amél. | 50 ; 20 amél. ; 3 habitats niv. 4 | **2 h 30** | 70 (3 h 30) |
| Jungle (10) | 15 ; 1 amél. | 35 ; 3 amél. | 60 ; 8 amél. | 90 ; Hippo niv. 4 ; 15 amél. | 130 ; 25 amél. | **6 h 30** | 160 (8 h) |
| Montagnes glacées (10) | 15 ; 1 amél. | 35 ; 3 amél. | 60 ; 8 amél. | 95 ; Ours niv. 4 ; 15 amél. | 140 ; 25 amél. | **7 h** | 160 (8 h) |
| Terrains polaires (10) | 18 ; 1 amél. | 42 ; 3 amél. | 72 ; 9 amél. | 110 ; Morse niv. 5 ; 17 amél. | 160 ; 28 amél. | **8 h** | 190 (9 h 30) |
| Antique (13) | 20 ; 1 amél. | 48 ; 3 amél. | 85 ; 9 amél. | 130 ; Minotaure niv. 5 ; 18 amél. | 190 ; 30 amél. | **9 h 30** | 220 (11 h) |
| **Total** | | | | | | **≈ 33 h 30 (670 expl.)** | ≈ 800 (40-42 h) |

Les autres objectifs (espèces, variantes, distance, courses propres, boss) restent ; on retire seulement les plus répétitifs (cibles « 10 explorations de X m » ramenées à 4-6). Les tables se régénèrent par `tools/economy_sim.py` (`LEVELS`), jamais à la main.

Cible de rythme (session de 12 min = 4 courses) :
- Savane niveau 1 : **première session** ; niveaux 2-3 : sessions 2 à 3 ; jamais plus de **2 sessions sans objectif validé ou habitat amélioré** sur toute la Savane.
- Îles suivantes : un niveau d'île toutes les 5 à 12 sessions, une amélioration d'habitat abordable **à chaque session** (le coût d'une amélioration de niveau 2-4 de l'île courante vaut 1 à 3 courses).

Récompenses de niveau (gratuites, fixes, sans hasard) : pièces et caisses actuelles gardées ; en plus, aux niveaux 2 et 4 de chaque île, **1 jeton d'amélioration gratuite** (monte un habitat de l'île jusqu'au niveau 4 au plus) ; au niveau 5, un décor exclusif de l'île (cosmétique, `Attract = 0`, comme `deco_cycle_day30`). La nouvelle espèce reste la récompense visible principale.

### 8.4 Durée totale à l'échelle Roblox

| Partie | Contenu | Durée active estimée |
|---|---|---|
| Chemin principal (obligatoire) | 25 niveaux, 5 boss, ~45 améliorations par île | **≈ 33 h** |
| Habitats 7 à 9 de toutes les espèces actives (coût ≈ 875 000 pièces au barème proposé, ~1 500 pièces par course en fin de jeu) | optionnel | ≈ 25-30 h |
| Variantes, Dex, décor | optionnel | ≈ 10-20 h |
| **Complétion** | | **≈ 60-80 h** |

Recommandation : si l'allongement « 60-80 h » en cours se fait en montant les explorations obligatoires, le **déplacer vers le contenu optionnel** (habitats 7-9, variantes) : même durée totale pour les joueurs fidèles, chemin principal deux fois plus court pour la majorité. Au barème actuel (×103,5), la complétion des habitats seule dépasserait 55 h en plus du chemin principal (≈ 100 h au total).

---

## 9. Plan d'implémentation (non exécuté)

Classé par priorité, puis par coût (S ≈ ½ j, M ≈ 1-2 j, L ≈ 3 j+). Chaque lot suit le circuit de `CLAUDE.md` (dev, puis QA et revue sécurité ; tests Lune).

| Prio | Coût | Lot | Fichiers | Tests à adapter |
|---|---|---|---|---|
| P1 | S | Reprofiler les coûts d'habitat | `ZooIncome.lua` (`COST_FACTOR`) ; `tools/economy_sim.py` (même barème) | tests du zoo (coûts, `Habitats.upgradeCost`), économie |
| P1 | M | Objectifs `HabitatUpgrades` et `HabitatLevel` | `Objectives.lua` ; `tools/economy_sim.py` (`LEVELS`, puis `--section luasync --write`) → bloc V2 de `ProgressionTables.lua` ; `Services/Progress.lua` (fournir les niveaux d'habitat de l'île) ; `QuestModel.lua`, `MapModel.lua`/`MapUI.lua` (textes, barres) | `levelsv2`, `migratedlevels`, `guide`, `runtime` |
| P1 | S | Explorations réduites (670) | `tools/economy_sim.py` (`LEVELS`) → `ProgressionTables.lua` | `levelsv2`, simulation `economy_sim` |
| P2 | M | Brancher les effets déclarés | `WildRushServer.server.lua` (collision : `SafeCollision` ; eau : `WaterSpeedBonus` ; vol du Vautour : `DiveSteady`), `Services/Track.lua` (`LowerPerches`), `PerkRuntime.lua` (fonctions pures bornées) | `PerkRuntime`/perks, courses |
| P2 | S | Niveau 6 par famille + « lasso retrouvé » | `HabitatPerks.lua` (`genericEntry` niveau 6, nouvelle borne `LassoRestore` dans `LIMITS`), `PerkRuntime.lua` (`sanitize`), `Flight.lua` (rayon) | tests HabitatPerks (textes, bornes), vol |
| P2 | S | Reformuler les 6 textes d'exception | `HabitatPerks.lua` (textes uniquement, effets inchangés) | tests de textes HabitatPerks |
| P3 | M | Jeton d'amélioration gratuite + décor de fin d'île | `LevelRewards.lua`, `ZooState.lua` (compteur serveur), `ZooActions.lua` (action `useUpgradeToken`, validée serveur, niveau ≤ 4), `ZooData.lua` (5 décors exclusifs), `ZooUI.lua` | LevelRewards, ZooActions, sauvegarde (`SaveMerge`) |
| P3 | L | 4 stades visuels d'enclos | `HubZoo.lua` / modèles d'enclos (procéduraux, aucun asset externe) | contrôle visuel dans Studio |
| P3 | S | Ruade adoucie (`CalmBuck`) | `HabitatPerks.lua`, `PerkRuntime.lua`, `WildRushServer.server.lua` | perks |

Aucun lot ne touche `ShopCatalog`, les produits ou les prix Robux.

---

## 10. Sources

- Rodeo Stampedia : [Habitats](https://rodeo-stampede.fandom.com/wiki/Habitats), [Zoo Coin](https://rodeo-stampede.fandom.com/wiki/Zoo_Coin), [Missions](https://rodeo-stampede.fandom.com/wiki/Missions), [Sky Zoo](https://rodeo-stampede.fandom.com/wiki/Sky_Zoo), [Parks](https://rodeo-stampede.fandom.com/wiki/Parks), [Badges](https://rodeo-stampede.fandom.com/wiki/Badges), [Savannah 2](https://rodeo-stampede.fandom.com/wiki/Savannah_2), [Savannah 3](https://rodeo-stampede.fandom.com/wiki/Savannah_3), [Savannah 4](https://rodeo-stampede.fandom.com/wiki/Savannah_4), [Savannah 5](https://rodeo-stampede.fandom.com/wiki/Savannah_5), [Jungle 1](https://rodeo-stampede.fandom.com/wiki/Jungle_1), [Jungle 5](https://rodeo-stampede.fandom.com/wiki/Jungle_5), [Species: Zebra](https://rodeo-stampede.fandom.com/wiki/Species:_Zebra), [Species: Buffalo](https://rodeo-stampede.fandom.com/wiki/Species:_Buffalo).
- Secondaires : [Reddit, The Strategy Guide (2016)](https://www.reddit.com/r/RodeoStampede/comments/4zgn7r/rodeo_stampede_the_strategy_guide), [TalkAndroid (2016)](https://www.talkandroid.com/460351-rodeo-stampede-tips-hints), [PlayerAssist (2016)](https://www.playerassist.com/rodeo-stampede-sky-zoo-safari-guide-tips-and-tricks), [Gamermovil (2022)](https://gamermovil.com/astuces-rodeo-stampede-guide), [NamuWiki](https://en.namu.wiki/w/Rodeo%20Stampede), [Gamerch](https://rodeo-stampede.gamerch.com/%E3%83%AC%E3%83%99%E3%83%AB%E5%88%A5%E6%94%BB%E7%95%A5?agent=sp), [Centre d'aide officiel : Missions and Rewards](https://rodeostampede.zendesk.com/hc/en-us/articles/4832130312991-Missions-and-Rewards), [Your Sky Zoo](https://rodeostampede.zendesk.com/hc/en-us/articles/4832099137567-Your-Sky-Zoo-Build-Your-Animal-Empire).
- Roblox : [GameAnalytics 2026 Roblox Benchmark Report](https://www.gameanalytics.com/reports/2026-roblox-report), [Wrisp : synthèse des benchmarks](https://wrisp.com/research), [Creator Hub : Onboarding](http://create.roblox.com/docs/en-us/production/game-design/onboarding), [Engagement](https://create.roblox.com/docs/production/analytics/engagement), [Retention](https://create.roblox.com/docs/production/analytics/retention), [rolearn.dev : mobile 2026](https://rolearn.dev/trend-reports/roblox-mobile-gaming-trends-2026), [Alone Studios : conception de simulateurs](https://alonestudios.dev/guides/roblox-simulator-game-design), [Adopt Me : vieillissement](https://bloxswaps.com/blog/adopt-me-pet-aging-levels), [Pet Simulator 99 : zones](https://pet-simulator.fandom.com/wiki/List_of_Areas_(Pet_Simulator_99)).
