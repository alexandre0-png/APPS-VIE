# Jeu 2 Rodéo : rétention peu coûteuse (animal de la semaine, coffre gratuit)

Branche `fin-retention` (base 2bd98c4). Demande : « finir le jeu avec des idées de rétention peu coûteuses ». Choix retenus : (1) **Animal de la semaine**, (2) **Coffre gratuit toutes les 4 heures**. Aucun nouveau DataStore, aucune nouvelle texture, aucun produit, aucun prix Robux touché, aucune offre payante, aucun tirage.

Rien n'a été vu dans Studio. Tout est vérifié par les tests Lune (et `tools/economy_sim.py --section retention`).

## 1. Animal de la semaine
- **Semaine UTC** : du lundi 00:00 au lundi suivant (`Retention.weekIndex`, `MONDAY_EPOCH` = lundi 5 janvier 1970).
- **Choix** : déterministe, `pool[(semaine × 7919 + 17) mod #pool]`. Le pool contient les espèces que le progrès du joueur permet de rencontrer :
  - `SpawnProgression.discoverable` au niveau d'exploration de **son** île (`Progress.exploreLevels`) ;
  - île ouverte seulement (une île fermée est absente de la table), jamais une espèce en sommeil.
  - Le Buffle est retiré dès qu'une autre espèce existe (il fait déjà ~85 % des animaux). Un nouveau joueur a donc le **Zèbre**.
  - Si le joueur débloque une espèce en cours de semaine, le choix peut changer. Le bonus reste unique par semaine.
- **Fréquence** : poids ×2,5 (`WEEK_WEIGHT`) ajouté aux poids du zoo (`ZooService.spawnWeights`), plafonné à 3 (`MAX_WEIGHT` = `PerkRuntime.MAX_WEIGHT` = `MaxWeight` de Segments, déjà appliqué par Spawner).
  - Le nombre d'animaux par segment ne dépend pas des poids : densité et `MaxPerSegment` sont inchangés.
  - Spawner ne tire que parmi les espèces disponibles (distance et niveau).
  - Branchement : `Progress.weekWeights(data, ZooService.spawnWeights(...))` au départ d'une course (serveur), aucune locale racine en plus.
- **« NOUVEAU »** : rien n'est ajouté. L'étiquette reste celle des espèces non capturées (`NewBadge`).
- **Bonus de capture** : à la première capture de l'animal dans la semaine, un montant fixe par île de 100 / 130 / 160 / 200 / 240 pièces. Cela fait environ 0,7 course de débutant (146 / 186 / 231 / 285 / 340), jamais plus d'une course.
  - Le montant est validé par le serveur (`Progress.weeklyCapture` dans `onCapture`) et soumis à `DataService.canCredit`. Sous verrou, rien n'est payé ni marqué.
  - Le seul champ écrit est `WeeklyPickClaimed`, qui contient le numéro de la semaine payée. Une semaine plus récente déjà payée (horloge revenue en arrière) ne repaie jamais.
- **Bandeau** (`HubMenu`, `WeeklyBanner`) : une ligne collée au tracker d'objectif.
  - En portrait, il est juste au-dessus du tracker. En paysage, il est juste dessous, à la hauteur de la ligne du boss.
  - Textes possibles, du plus long au plus court selon la place : « Animal de la semaine : Zèbre ! Plus fréquent jusqu'à lundi », puis « Animal de la semaine : Zèbre ! », puis « Semaine : Zèbre ».
  - Il est absent sur un écran de moins de 360 px de large, ou quand le tracker partage la ligne du message (paysage serré).
  - Il est masqué en course, sous un panneau et sur l'écran de fin, comme les tuiles.

## 2. Coffre gratuit
- **Bouton** `FreeChestButton` dans la barre du haut, entre le « + » des pièces et « ? Aide ».
  - Sa hauteur est celle de l'aide : au moins 44 px, 56 px sur un grand écran ou une TV, donc au moins 48 px sur console.
  - Il utilise les images existantes `coffre_ferme` (prêt) et `coffre_ouvert` (en attente). Sans image approuvée, un petit coffre est dessiné.
  - Un minuteur « 3 h 59 », « 12 min » ou « Prêt ! » s'affiche, avec une **pastille rouge** quand le coffre est prêt.
  - Disposition : sur téléphone, icône en haut et minuteur de 14 px dessous ; au-delà de 100 px de large, icône à gauche et minuteur à droite.
  - Le compteur de pièces laisse environ 70 px au coffre (jamais moins de min(8 × texte, 96) px). En paysage, le coffre se resserre jusqu'à 100 px pour que la pastille « sauvegarde indisponible » garde sa ligne.
  - C'est un TextButton : la navigation native à la manette le sélectionne (PadNav garde JOUER comme bouton principal).
- **Règles** (`Retention.claimChest`) :
  - un coffre toutes les 4 h, au plus 1 en attente ;
  - la réclamation repart de **maintenant** (pas de cumul : 13 h d'absence = 1 coffre) ;
  - le premier coffre est prêt tout de suite.
- **Montant fixe** par île : 60 / 80 / 100 / 120 / 140, soit 0,41 à 0,43 course de débutant (entre 1/3 et 1/2). Il n'y a aucun tirage, aucun achat et aucune offre Robux.
- **Serveur** : le client envoie seulement `{ action = "freeChest" }` sur la remote `ZooAction` existante. Le serveur l'aiguille vers `Progress.claimChest`, sans locale racine en plus. Il applique ces contrôles :
  - il ignore tout montant envoyé par le client (testé avec `amount = 999999`) ;
  - cadence propre de 1 s par joueur (`CLAIM_INTERVAL`) ;
  - verrou de session (`creditsPaused` → `DataService.canCredit`) : sous verrou, rien n'est consommé ;
  - horloge serveur seule ; **anti-recul** : si l'horloge est en arrière de `FreeChestAt`, le refus est `clock_back`, comme `ReturnCalendar.lastAt` ;
  - au chargement, un `FreeChestAt` plus d'un jour dans le futur est ramené à maintenant (`clampFuture`).
- **Écriture puis crédit** : `FreeChestAt` est écrit **avant** les pièces. Si une étape échoue après cette écriture, `Retention.undo` annule exactement la réclamation.
  - Différence avec le calendrier : le coffre et les pièces vivent dans le **même** document de profil. Une sauvegarde les écrit donc ensemble : il n'y a pas d'écart possible entre deux stores, contrairement au zoo.
  - La sauvegarde est ensuite lancée (`task.spawn(DataService.save)`).

## Accueil, tracker, pastilles
- `HubGuide.CARDS` : nouvelle carte « Coffre gratuit » (« Des pièces gratuites toutes les 4 heures. Le point rouge dit qu'il est prêt. »), cible `Chest`. Elle vient après Calendrier et avant Pièces : l'accueil passe de **8 à 9 cartes**.
- Tracker : « Ton coffre gratuit est prêt ! », après zoo, missions, caisses et calendrier.
- `MenuModel.hubBadges` gagne la clé `Chest` (`FreeChest.Ready`, compté par le serveur).

## Économie (`python3 tools/economy_sim.py --section retention`, code retour 1 hors bornes)
| Île | Course débutant | Coffre | Coffre / course | Bonus semaine | Coffres max / jour | Jours de coffres pour la zone suivante | 7 jours / prix de la zone |
|---|---|---|---|---|---|---|---|
| Savane | 146 | 60 | 0,41 | 100 | 360 | 11,1 | 63 % |
| Jungle | 186 | 80 | 0,43 | 130 | 480 | 20,8 | 34 % |
| Montagne | 231 | 100 | 0,43 | 160 | 600 | 26,7 | 26 % |
| Neige | 285 | 120 | 0,42 | 200 | 720 | 33,3 | 21 % |
| Antique | 340 | 140 | 0,41 | 240 | 840 | 35,7 | 20 % |

- La colonne « Coffres max / jour » suppose un joueur qui réclame les 6 coffres possibles chaque jour. Même dans ce cas, le coffre seul ne paie jamais la zone suivante en moins de 10 jours.
- Les zones exigent aussi les 5 niveaux de leur île. Les pièces seules n'ouvrent rien.

## Sauvegardes
- Deux champs plats sont ajoutés au profil : `FreeChestAt` et `WeeklyPickClaimed`. Ils font partie de `SERVER_ONLY`, valent 0 par défaut et sont assainis par `boundedInt`.
- Une ancienne sauvegarde se charge avec 0.
- `SaveMerge` garde le **maximum** des deux champs : un coffre déjà pris n'est jamais ressuscité, et un bonus n'est jamais payé deux fois la même semaine.
- Les pièces suivent le delta habituel (`SPENDABLE`).

## Fichiers
- Nouveaux :
  - `ReplicatedStorage/WildRush/Retention.lua` : logique pure, vue, textes ;
  - `tests/retention.luau` : 164 vérifications.
- Modifiés :
  - `Profile` et `SaveMerge` : champs plats ;
  - `Progress` : vue `WeekAnimal` et `FreeChest`, `weekWeights`, `weeklyCapture`, `claimChest`, `clampFuture` à l'attache ;
  - `WildRushServer` : aiguillage `freeChest`, poids de course ;
  - `HudLayout.hub` : rectangles `Chest`, `ChestWide`, `ChestTextSize`, `Weekly`, `WeeklyTextSize` ; compteur de pièces et pastille ajustés ;
  - `HubMenu` : bouton, minuteur, bandeau ;
  - `MenuModel` : pastille `Chest` ;
  - `HubGuide` : carte et tracker ;
  - `WildRushClient` : clic du coffre, cible `Chest` du guide (0 locale racine en plus : client 95, serveur 168) ;
  - `tools/economy_sim.py` : section `retention`.
- Non touchés (travail parallèle) : BoatFactory, ZooDeck, ZooData.

## Tests adaptés (expliqués dans les fichiers)
- `interface.luau` :
  - l'accueil passe de 8 à 9 cartes : 8e = « Coffre gratuit », 9e = Pièces, et c'est la 9e qui dit « Compris ! » ;
  - la carte « Coffre gratuit » vise `H.Chest` dans la vérification « cible connue / carte hors de la cible ».
  - Aucune exigence n'est relâchée.
- `artwiring.luau` : « sans logo, pile JOUER inchangée ». Le haut de la pile comprend maintenant le bandeau de la semaine quand il est présent (en portrait, il est au-dessus du tracker). L'égalité exigée reste la même.
- `stylua` a reformaté deux lignes longues existantes dans `artwiring.luau`, sans changement de sens.

## tests/retention.luau (164 vérifications)
- **Semaine** :
  - bornes du lundi UTC, déterminisme quel que soit l'ordre des tables ;
  - 720 semaines × 6 profils : jamais d'espèce non débloquée, en sommeil ou d'une île fermée ;
  - Savane 2 : ni Girafe, ni Lion, ni Guépard ;
  - poids : copie, plafond 3, valeurs hostiles ;
  - Spawner sur 1 080 segments : plafond par segment respecté, espèces disponibles seulement, même nombre d'animaux (à 5 % près), animal de la semaine ×1,5 à ×3,5 ;
  - bonus unique par semaine, retour d'horloge, annulation exacte, montant ≤ une course.
- **Coffre** :
  - prêt d'emblée, 60 pièces, double réclamation refusée, 4 h moins 1 s refusée, 4 h pile acceptée ;
  - pas de cumul après 13 h ;
  - `clock_back`, `clampFuture`, annulation, plafond de pièces ;
  - montants 1/3 à 1/2, zones jamais contournées, `economy_sim` lancé ;
  - source sans Marketplace, Robux ni tirage ; catalogue sans produit ajouté.
- **Sauvegardes** : ancien profil, valeurs hostiles, fusion.
- **Vrai serveur** (faux runtime) :
  - remote `freeChest` avec un montant forgé ;
  - double réclamation, spam, horloge en arrière, verrou de session (gel) ;
  - bonus de la semaine gelé puis payé une fois ;
  - vue et poids ;
  - aucune erreur de thread.
- **Mise en page** : 360×640, 390×844, 844×390 (encoches), 1366×768 et console 1920×1080 (marge TV).
  - Coffre ≥ cible de l'appareil, sous la barre ; minuteur ≥ texte minimum.
  - Bandeau sur une ligne, texte qui tient.
  - Aucun chevauchement (pièces, +, aide, pastille, tuiles, JOUER, monture, boss, tracker, message, logo), vue 3D libre.
  - Pas de bandeau sous 360 px ; masqué hors du bateau.

## À vérifier dans Studio
- Lisibilité du minuteur sur téléphone (bouton de 66 px, texte de 14 px) et rendu des images `coffre_ferme` / `coffre_ouvert` à 30 px.
- Bandeau : contraste du texte doré sur la scène, et place en portrait au-dessus du tracker.
- Message « Coffre gratuit : +60 pièces ! » et pastille rouge qui s'éteint après la réclamation (vue poussée par le serveur).
- Fréquence perçue de l'animal de la semaine en course (×2,5 dans sa rareté).
- Manette : le coffre est atteignable avec la croix depuis JOUER.
