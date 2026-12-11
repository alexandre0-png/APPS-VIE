# AUDIT V2 : tutoriel, interface, transitions (Rodéo / Wild Rush)

Date : 2026-12-11. Audit en lecture seule du code de `jeu-2-rodeo` (aucun fichier source modifié). Référence : `Jeu-2-Rodeo-CAHIER-DES-CHARGES-V2.md` (§3, §10, §12, §15 P2, §16) et `Jeu-2-Rodeo-DIRECTION-ARTISTIQUE-V2.md`.
Méthode : lecture de `Guide.lua`, `WildRushServer.server.lua`, `WildRushClient.client.lua`, `Profile.lua`, `SaveMerge.lua`, `DataService.lua`, `Progress.lua`, `ZooService.lua`, `ZooActions.lua`, `ZooUI.lua`, `Track.lua`, `Segments.lua`, `Spawner.lua`, `Flight.lua`, `GameConfig.lua`, `Hub.lua`. Les 55 tests Lune existants passent tous (`lune run tests/*.luau`). Sondes écrites dans `/tmp/claude-0/s/308825940193/scratchpad/probe1.luau` et `probe2.luau`.
Notation : `S:` = `src/ServerScriptService/WildRushServer.server.lua`, `C:` = `src/StarterPlayer/StarterPlayerScripts/WildRushClient.client.lua`.

---

## 0. Résumé en dix lignes

1. Le « tutoriel » actuel n'est pas un tutoriel : ce sont 4 bulles (`Guide.lua` : Lasso, Ride, Tame, Photo) validées par le CLIENT (`C:1177`). Le serveur croit le client sur parole (`S:855-876`).
2. L'étape « Lasso » est validée à l'appui sur la touche (`C:1226`), pas quand un lasso réussit. « Ride » est validée au simple démarrage d'une course (`C:1613`). « Photo » valide un bouton gadget. Rien ne couvre le saut, l'obstacle, le changement de monture, le zoo ni la première amélioration.
3. Les étapes ne se valident que dans l'ordre : une capture faite avant l'étape « Ride » est ignorée, et « Ride » ne peut se valider qu'au départ de la course suivante. Résultat : un joueur peut avoir tout réussi et voir la bulle réclamer encore une action.
4. Quatre événements forgés suffisent à terminer le guide (testé, sonde 1). Aucune garde sur l'ordre réel des actions.
5. Un nouveau joueur arrive sur le bateau (hub), pas dans une plaine. Il possède déjà le buffle et 4 habitats auto-placés : « récupérer un buffle » et « placer un animal dans l'habitat » n'existent pas aujourd'hui.
6. La première course n'est pas contrôlée : l'animal « garanti » du segment 0 est une espèce aléatoire (de Commun à Épique) à une distance aléatoire de 12 à 138 studs, et la 1re rangée d'obstacles est à 90 studs (≈ 2,4 s). Les restes de l'ancien « premier vol assisté » (`Track:PlaceStarter`, `CannonAutoHold`, `StarterFactor`, `Flight.Assist`) sont du code mort réutilisable.
7. Écran de fin : n'affiche pas rencontrés, capturés, récompenses réelles ni missions. Le « +N PIÈCES » est un nombre de pièces ramassées, pas un gain en pièces.
8. HUD en course : bulle du guide, barre de dompte, étiquette de cible et message persistant se chevauchent au centre-haut et masquent le parcours. Le texte d'aide des commandes est écrasé 1 ms après son affichage.
9. Le menu ZOO ouvre l'ancien panneau (liste) avant le vrai ZooUI, et l'amélioration faite dans ZooUI ne déclenche pas l'événement de mission `habitat_upgrade` (deux systèmes parallèles, contraire à §16).
10. Un joueur qui meurt dans une course de tutoriel recevrait l'offre Robux « REVIVRE » (`ShopCatalog.ForSale = true`) : à supprimer pour les courses de tutoriel.

---

## 1. Cartographie de l'existant

### 1.1 Déclenchement, persistance, validation du guide

| Élément | Où | Comportement |
|---|---|---|
| Définition | `ReplicatedStorage/WildRush/Guide.lua` (40 l.) | 4 étapes `{Id, Event, Text}`; `Guide.nextStep(done)`, `Guide.complete(done, eventId)` (ne valide que l'étape courante), `Guide.finished`. Logique pure testée par `tests/guide.luau` (10 contrôles, ne testent que la pure logique). |
| Remote | `S:87` `createRemote("Guide")`, client `C:48` | Client -> serveur uniquement, chaîne `eventId`. |
| Réception | `S:855-876` | Cadence 5/s (`remoteAllowed`), reconstruit `done` depuis `data.GuideDone`, appelle `Guide.complete`, écrit `data.GuideDone` + `markDirty` (sauvegarde au prochain autosave 60 s, fin de course, départ du joueur). Aucune vérification que l'action a eu lieu. |
| Profil | `Profile.lua:57` (SERVER_ONLY), `:205` (défaut `{}`), `:379` (`cleanNames(src.GuideDone, nil, 8)`) ; `SaveMerge.lua:90` (union, max 8) ; `Progress.lua:159` (envoyé dans `Progress`) | Liste d'identifiants ; plafond 8 entrées de ≤ 32 caractères. |
| Affichage | `C:182-199` (bulle violette `GuideBubble`, `showGuide`), `C:1175-1190` (`guideEvent`), `C:1546-1552` (réception de `Progress.GuideDone`) | Bulle toujours affichée tant que `Guide.nextStep` n'est pas nil, y compris sur le bateau. |
| Événements client | `Lasso` : `C:1226` (appui du maintien, `active`) ; `Ride` : `C:1613` (message `RunStarted`) ; `Tamed` : `C:1661` (message `Captured`) ; `Photo` : `C:1196` (début du mode photo) | Tous émis par le client. |

Fin du guide : quand les 4 identifiants sont dans `GuideDone`, la bulle disparaît et plus jamais rien : pas de drapeau « tutoriel terminé », pas de menu d'aide, pas de rappel.

### 1.2 Flux réel d'un profil vide (première connexion)

1. `PlayerAdded` -> `onPlayerAdded` (`S:1906`) : piste privée créée, `refreshPasses`, `DataService.load` (profil `Profile.default()` si rien en base : `Coins 0`, `Discovered {Buffalo}`, `Variants {Buffalo_Base}`, `GuideDone {}`), `Progress.attach` (`Progress.lua:67`) puis `ZooService.attach`.
2. `Progress.attach` / `ZooService.attach` (`ZooService.lua:221-231`) débloquent d'office les 4 habitats `Hub.StarterSpecies` (Buffle, Zèbre, Éléphant, Girafe) et appellent `Layout.autoPlaceAll` : 4 enclos sont déjà posés dans le zoo. Mesuré (sonde 1) : le zoo d'un profil vide produit ≈ 254 pièces en 10 minutes de jeu.
3. `CharacterAdded` -> `onCharacter` (`S:1851-1893`) : le joueur apparaît sur le sol de secours (`LOBBY_POS = (0,400,900)`), puis `enterHub` (`S:812-835`) construit le bateau (peut yielder) et téléporte le joueur dessus. Message client : `BIENVENUE ! RECORD : 0`, puis `LE BATEAU : MARCHE, OUVRE LE ZOO OU JOUE` (l'ordre de ces deux messages dépend de la course entre `Loaded` et `Hub`).
4. Le premier `Progress` fait apparaître la bulle « Maintiens le doigt (ou E) pour lancer le lasso sur un animal. » alors que le joueur est sur le bateau, sans animal.
5. Premier clic JOUER (`C:1230`, `RunRemote`, `S:1706-1717`) -> `startRun` (`S:1598`) : `chooseStartMount` (`S:1188`) -> Buffle (variante de base), `Track:Reset` avec graine `os.time() + UserId + Runs*977`, `placeAtStart`, `RunStarted`, `launchFromCannon` (`S:1200`, envoie `Cannon` : le cavalier est téléporté sur la monture au début de la piste ; pas de vol). L'animal « garanti » vient du générateur (`Segments.lua:210`, `MinCount = 1` au segment 0).
6. Première capture : `Flight` (`S:1235`) -> `finishCapture` (`S:1090-1158`) : pièces, découverte, `Progress.onCapture`, `ZooService.onCapture` (habitat + enclos auto), `Captured` envoyé.
7. Mort : `endRun` (`S:988`) -> offre Robux si `ShopCatalog.ForSale` (vrai) et produit `Revive` branché ; sinon `RunEnded` -> écran de fin (`C:1427`), `Progress` demandé pour le tableau de quêtes.

### 1.3 Interface et transitions actuelles

Zoo : bouton `ZOO` (`C:1110`) -> `HubEnterRemote` + `openPanel("zoo")` = ancien panneau (liste : rang du bateau, zones payantes, `ENCAISSER`, `NIV+`) avec une ligne `ZOO ÉVOLUTIF ... OUVRIR` pour atteindre `ZooUI` (`C:888-892`). `ZooUI` (1012 l.) : 5 onglets (ZOO, HABITATS, CONSTRUIRE, BOUTIQUE, CALENDRIER), envoie `ZooAction` (`S:99-104` -> `ZooService.handle`). Missions : `MissionsUI` (bloc-notes), Carte : `MapUI`. Fin de course : `endScreen` (`C:411-469`) avec boutons ZOO et RETRY.

---

## 2. Conforme (vérifié)

- Serveur autoritaire et revalidation : les remotes de course (`Move/Jump/Tame`) sont bornés (`S:1290-1341`), `StartMount` est revalidé (`S:1692`), les actions zoo passent par une liste fermée (`ZooActions.Known`) et ne lisent jamais un montant client (vérifié `ZooActions.lua:84-183`).
- Sauvegarde : `DataService` (verrou de session, réessais, fusion monotone `SaveMerge`, jeton d'écriture, jamais d'écriture d'un profil en échec ni de version future). Une déconnexion appelle `endRun("Left")` puis `DataService.flush` (`S:1983-2005`). Les captures sont écrites immédiatement (`task.spawn(DataService.save)` `S:1127`). Conforme à §13.
- Les captures sont toujours enregistrées dans la collection (`finishCapture` écrit `Discovered`, `Variants`, habitat avant tout retour au zoo) : conforme à §4F.
- Début de course sur une monture qui avance seule + direction latérale + saut en selle + lasso en l'air + cercle de ciblage jaune (`FlightFX`, `Flight.pickTarget`) + atterrissage sur la nouvelle monture : conforme aux étapes 5, 6, 7 dans leur mécanique de base (validé par `tests/flight.luau`, `tests/run.luau`, `tests/runtime.luau`).
- Première amélioration abordable avec le zoo : coût niveau 2 = 150 (Buffle, Zèbre), 250 (Girafe), 450 (Éléphant) (sonde 1) ; le zoo rapporte ≈ 25 pièces/min en moyenne sur 10 minutes de jeu : la boucle économique est atteignable sans achat.
- `ZooUI` n'envoie que des intentions et grise les boutons impossibles ; la structure Theme/palette est centralisée (`Theme.lua`).
- Tous les tests Lune existants passent (55 fichiers).

---

## 3. Écarts avec le cahier des charges

| § cahier | Attendu | État actuel |
|---|---|---|
| §3 intro | Tutoriel de 13 étapes, validées par action réelle | 4 étapes client-validées, 3 sur 4 sans lien avec le gameplay validé. |
| §3.1 / demande utilisateur | Premier lancement : plaine, on récupère un buffle | Arrivée sur le bateau (hub) ; le buffle est déjà possédé et la première course est aléatoire. |
| §3.2 | Placer un animal dans un habitat, consulter ses animaux | Aucune action de placement : les enclos sont posés automatiquement (`ZooService.onCapture` 300-309, `attach` 230). |
| §3.3 | Économie expliquée (gains/dépenses), pas de multitude de monnaies | `GEMMES : 0` affiché en permanence (`C:360`) ; les gemmes ne s'obtiennent que par quelques missions et n'ont aucun usage visible. |
| §3.5 | Commandes : PC ZQSD/WASD + Espace ; mobile : joystick virtuel, bouton de saut, commande tactile de lasso ; commandes configurables, manette | PC : seulement A/D/flèches (`C:1301-1306`), pas Z/Q/W/S ; mobile : gestes uniquement (glisser, swipe haut, appui prolongé), aucun bouton visible ; pas de reconfiguration. Manette : ButtonA/R2 saut, ButtonX lasso, stick (OK). |
| §3.6 | Obstacle simple, saut lisible, collisions dangereuses | Les obstacles sont aléatoires ; pas d'obstacle de démonstration ; pas de mécanisme de pardon. |
| §3.7 | Un animal capturable apparaît, le jeu l'indique, saut + lasso | Animal aléatoire, indication via `targetLabel` seulement une fois en l'air (`C:1410`). |
| §3.8 | Changement de monture, stats progressives | Aucune explication des stats ; seule la bulle `animalLabel` (2,5 s). |
| §3.9 | Première course complète, courte | Course infinie ; fin uniquement par mort. |
| §3.10 | Récapitulatif guidé (distance, rencontrés, capturés, récompenses, objectifs) | Voir 5. |
| §3.13 | Ne se répète pas, menu d'aide | Pas de menu d'aide ; seul le drapeau implicite « 4 identifiants » évite la répétition. |
| §4F | Écran de résultats complet | Voir 5. |
| §12 | En course : infos utiles seulement, rien ne cache le parcours | Voir 5. |
| §16 | Pas de systèmes parallèles | Ancien panneau zoo + `ZooUI` ; deux chemins d'amélioration (`ZooUpgradeRemote` -> `Progress.upgrade`, `ZooAction` -> `ZooService.handle`). |

---

## 4. Bugs probables (fichier:ligne, scénario, correctif)

Légende gravité : C critique, E élevé, M moyen, B bas.

| # | Gravité | Où | Scénario | Correctif |
|---|---|---|---|---|
| B1 | C | `C:1177-1190`, `S:855-876` | Le guide est « terminé » dès que le client envoie 4 chaînes dans l'ordre (sonde 1 : 4 événements forgés => `finished == true`). Aucun événement serveur ne conditionne la validation. Cause directe du retour utilisateur « tutoriel terminé alors que des mécaniques ne marchent pas ». | Valider côté serveur à partir d'événements réels (voir §6) ; supprimer l'entrée `eventId` du client (remote `Guide` limité à `Ack`/`Skip`/`Help`). |
| B2 | E | `C:1226` | `guideEvent("Lasso")` part à l'appui (`setHold(true)`), même sans animal, et même si le saut finit en chute (`Missed`). L'étape « lasso » est donc validée par un échec. | Valider sur l'événement serveur `Rope` ou `Captured` (`S:1272`, `S:1279`). |
| B3 | E | `Guide.lua:23-34`, `C:1613`, `C:1661` | Validation stricte dans l'ordre : `Ride` à `RunStarted` n'est prise en compte que si `Lasso` est déjà faite ; une capture avant `Ride` est ignorée (`Tamed` perdu). Le joueur qui capture dès sa 1re course doit refaire une 2e course puis une 2e capture. | Machine à états serveur avec événements idempotents mémorisés par étape, ou ordre garanti par une course scriptée. |
| B4 | E | `C:1177-1182` | Désynchronisation client/serveur : le client marque l'étape faite localement puis `FireServer`. Si le serveur ignore l'appel (profil pas chargé `S:859`, cadence `S:856`, déconnexion), le client croit l'étape faite, ne la renverra jamais, et le serveur reste bloqué à cette étape : à la reconnexion la même bulle revient. | Le serveur est la seule source de vérité ; le client ne fait que lire `Progress.Tutorial` / l'événement `Tutorial`. |
| B5 | M | `C:1546-1552` | `showGuide` à chaque `Progress` : la bulle de félicitations (« Bien joué », 6 s, `C:1183-1188`) est écrasée au prochain `Progress` ; la bulle de l'étape « Lasso » est affichée sur le bateau avant toute course. | Texte tutoriel piloté par l'événement serveur et par le contexte (bateau / course). |
| B6 | M | `Profile.lua:379`, `SaveMerge.lua:90` | `cleanNames(..., 8)` limite à 8 entrées de ≤ 32 caractères : insuffisant pour 13 étapes + drapeaux, et une fusion `union` ne sait pas exprimer une progression monotone. | Nouveau champ `Tutorial` (voir §6). |
| B7 | M | `S:1001-1009` | Mort dans une course de tutoriel avec `ShopCatalog.ForSale = true` : `offerRevive` affiche l'offre Robux « REVIVRE : 49 R$ » en plein apprentissage (`C:217-285`). | Si `run.Tutorial` : jamais d'offre, relance gratuite (position de reprise). |
| B8 | M | `C:1617-1619` puis `C:1630-1634` | `RunStarted` affiche l'aide des commandes, puis le serveur envoie `Cannon` dans la foulée (`S:1675` puis `S:1687`) : « BOUM ! EN SELLE ! » remplace aussitôt le texte. Les commandes ne sont jamais lisibles, surtout sur mobile où il n'y a aucun bouton. | Aide des commandes affichée par le tutoriel (persistante tant que l'étape n'est pas validée) et consultable dans le menu d'aide. |
| B9 | M | `ZooService.lua:332-415` (via `ZooUI` -> `ZooActionRemote` `S:99-104`) | L'amélioration d'un habitat via `ZooUI` passe par `ZooService.handle` (`ZooService.lua:332`) et ne déclenche jamais `Progress.event({type="habitat_upgrade"})` (seulement dans l'ancien `Progress.upgrade`, `Progress.lua:324,337`). Les missions `habitat_upgrade` (`Missions.lua:19,76`) ne progressent donc pas quand le joueur utilise la vraie interface. Le hook de validation de l'étape « première amélioration » doit être placé au même endroit (`ZooService.handle`). | Ajouter un rappel `onZooAction(player, request, result)` injecté (même motif que `ZooService.init(sender)` `S:94`) qui envoie `habitat_upgrade` et l'événement de tutoriel. |
| B10 | M | `C:1467`, `S:1061-1070` | `endCoins` affiche `+CoinsRun PIÈCES`, or `run.CoinsRun` est un nombre de pièces ramassées (`S:1512`), pas le gain (multiplicateurs, récompenses de capture, bonus de fin `Bonus`, pièces d'habitat `PerkCoins`). `Captures`, `Bonus` et `PerkCoins` sont envoyés mais jamais lus par le client. Le joueur ne voit pas ce qu'il a réellement gagné. | Voir 5.2 : calculer et envoyer un détail des gains. |
| B11 | M | `S:1040-1043`, `S:1881-1883` | Dans `onCharacter`, un joueur qui réapparaît pendant une course termine la course (`Respawn`) puis est renvoyé au hub : pour le tutoriel, cela ne doit pas faire avancer ni perdre l'étape ; l'écran « fin de course » ne s'affiche pas (`RunEnded` part, mais le client est au hub). | Cas à traiter dans la machine d'états (retour à la dernière étape validée). |
| B12 | B | `C:1454` / `C:455` | Libellés incohérents : bouton `REJOUER` (hub) contre `RETRY` (fin de course, anglais) contre `ZOO`. | Harmoniser en français (« REJOUER », « ZOO »). |
| B13 | B | `C:360`, `C:1604-1611` | `gemsLabel` n'est pas masqué au départ de la course (il reste affiché), `hubViewButton` est masqué mais `gemsLabel` non. | Supprimer le libellé ou le masquer en course. |
| B14 | B | `GameConfig.lua:214-216`, `S:1240`, `Track.lua:279` | Code mort lié à l'ancien « canon avec premier vol assisté » : `CannonAutoHold`, `StarterFactor`, `CannonSpeed`, `Flight.Assist` (jamais écrit), `Track:PlaceStarter` (seulement utilisé par `tests/runtime.luau:2936`). `PROJECT_STATUS.md` décrit toujours l'ancien canon (« cavalier tiré sans monture »). | Réutiliser `PlaceStarter`/`Assist` pour le tutoriel ou les supprimer ; mettre à jour la doc. |
| B15 | B | `Segments.lua:210`, `Spawner.lua:130-215` | Première course : l'espèce garantie est tirée par rareté (Commun 60 %, Peu commun 25 %, Rare 10 %, Épique 4 %, Légendaire 1 %) parmi les espèces de la Savane (sonde 2 : Buffle, Zèbre, Girafe, Hyène, Autruche, Éléphant, Léopard, Vautour, Lion, Guépard) à 12-138 studs. 14 % de chance d'un premier animal Rare ou mieux (à capturer avec une lasso difficile), possiblement placé avant la 1re rangée (90 studs). Pas reproductible. | Segment 0 scripté en mode tutoriel. |
| B16 | B | `ZooUI.lua:143-167`, `C:361-386` | Cibles tactiles trop petites sur téléphone : onglets 0,065 de la hauteur (≈ 23 px pour 360 px) et boutons du hub 0,07 (≈ 25 px) ; recommandation Roblox ≥ 44 px. | `UISizeConstraint.MinSize` (hauteur ≥ 44 px) et `UITextSizeConstraint`. |
| B17 | B | `C:162-163` | `coinsLabel` à (0,02 ; 0,02) et `distanceLabel`, sans marge sous la barre Roblox : sur mobile, le coin haut-gauche est occupé par le menu Roblox (`IgnoreGuiInset = true`, `C:91`). | Décaler le HUD sous la zone de sécurité (`GuiService:GetGuiInset()`) ou activer `ScreenInsets`. À vérifier en Studio (émulateur). |

---

## 5. Audit de l'interface

### 5.1 Encombrement en course (coordonnées normalisées, `C:162-409`)

Éléments visibles pendant une course (en haut du bas) :

| Élément | Zone (x ; y) | Visible en course | Problème |
|---|---|---|---|
| `Coins` PIÈCES | 0,02-0,17 ; 0,02-0,065 | Oui | Utile. Sous le menu Roblox sur mobile (B17). |
| `Distance` | 0,42-0,58 ; 0,02-0,065 | Oui | Utile. |
| `Anger` COLÈRE (barre) | 0,70-0,98 ; 0,11-0,145 | Oui | Utile ; inexplicable pour un nouveau joueur (rien n'explique qu'elle éjecte). À introduire au tutoriel. |
| `Message` | 0,25-0,75 ; 0,115-0,165 | Oui, en permanence | Dernier message jamais effacé (ex. « MONTURE : BUFFLE AFRICAIN [COMMUN] (+6) » reste toute la course), chevauche `Animal` (0,38-0,62 ; 0,075-0,115) et `Anger`. |
| `Animal` (nom de monture) | 0,38-0,62 ; 0,075-0,115 | 2,5 s | OK. |
| `Gems` GEMMES | 0,02-0,22 ; 0,11-0,16 | Oui (non masqué) | Inutile (B13, §3.3). |
| `GuideBubble` | 0,10-0,90 ; 0,22-0,31 (80 % de la largeur) | Oui tant que le guide n'est pas fini | Cache le centre de l'écran, c'est-à-dire le parcours et les animaux. Chevauche `TameBar` (0,30-0,70 ; 0,22-0,26) exactement et `Target` (0,35-0,65 ; 0,30-0,36). |
| `TameBar` | 0,30-0,70 ; 0,22-0,26 | Pendant le maintien | Chevauche la bulle. |
| `Target` « AUCUNE CIBLE » | 0,35-0,65 ; 0,30-0,36 | En l'air | Au milieu de l'écran. |
| `Photo` | 0,02-0,11 ; 0,36-0,43 | Oui | Gadget (hors des 13 étapes). Zone des gestes tactiles : acceptable mais inutile. |
| Offre `ReviveOffer` | 0,25-0,75 ; 0,25-0,65 | Après la mort | Cache tout l'écran pendant 25 s (voulu) ; à supprimer en tutoriel (B7). |
| Boss : `LaneStrip`, `BossInfo` | 0,3-0,7 ; 0,10-0,22 | En combat de boss | Hors périmètre. |

Autres constats d'interface :
- Tous les textes sont `TextScaled` sans `UITextSizeConstraint` dans `WildRushClient` (`createLabel`, `createButton`), alors que `ZooUI`/`MissionsUI` en ont : sur téléphone les libellés du HUD deviennent illisibles ou énormes selon la taille du cadre.
- Hub (bateau) : 6 boutons + JOUER + BOSS + sélecteur de monture visibles dès la 1re seconde (ZOO, MISSIONS, COLLECTION, CARTE, BOUTIQUE ; rangée y = 0,18-0,25, `GuideBubble` y = 0,22-0,31 passe dessous). Aucun gating par progression : un nouveau joueur voit la boutique et le boss « 0/1 (NIVEAU 5) » avant sa première capture.
- Commandes mobile : aucune indication d'écran (cahier §3.5 demande joystick, bouton de saut, lasso).
- La même information est répétée : `messageLabel` ré-affiche la fin de course (`C:1473-1479`) sous `endScreen`.

### 5.2 Écran de résultats (`C:411-469`, `C:1427-1480`) par rapport à §4F

| Attendu | Présent ? | Détail |
|---|---|---|
| Distance | Oui | `DISTANCE : Nm   RECORD : n`. |
| Meilleure distance | Oui | « RECORD » dans la même ligne ; pas de mise en évidence d'un nouveau record. |
| Animaux rencontrés | Non | Aucun compteur serveur : à ajouter (`run.Seen`, animaux passés ou entrés dans le cercle). |
| Animaux capturés | Non | `data.Captures` est envoyé (`S:1067`) mais ignoré par le client (aucun `endCaptures`). |
| Récompenses | Faux | Affiche `CoinsRun` (pièces ramassées) ; gains de capture, bonus de fin (`Bonus`), `PerkCoins` ignorés (B10). |
| Objectifs de course | Non | Les missions en partie (`RunMissions`) ne sont signalées que par `Message` (`Progress.lua:266-270`), écrasé immédiatement par le message final (`C:1473`). |
| Progression des missions | Non | `MissionsDone` est un simple message. Le `questBoard` montre les objectifs de niveau (progression permanente, pas les missions). |
| Boutons Zoo / Retry | Oui, mal câblés | `ZOO` : ferme l'écran, `HubEnterRemote` + ouvre l'ancien panneau (`C:1114-1120`), pas `ZooUI` : 2 clics supplémentaires. `RETRY` redémarre sur la piste sans repasser par le bateau (§4.A du cahier : « transition rapide », donc acceptable, mais incohérent avec « chaque course part du bateau »). Le bouton hub `REJOUER` est caché derrière l'écran. |
| Taille mobile | À risque | `endScreen` 0,6 x 0,7 de l'écran avec 6 zones empilées ; les rangées ne font que 9 à 12 % de hauteur, texte `TextScaled` sans plancher. |

Proposition : `endScreen` en deux colonnes (gauche : distance, record, rencontrés/capturés ; droite : gains détaillés + objectifs et missions avancés), boutons « ZOO » (ouvre directement `ZooUI`) et « REJOUER » en bas, tous avec `MinSize` 44 px. Données supplémentaires dans `RunEnded` : `Encountered`, `CapturedNames`, `CaptureRewards`, `Bonus`, `PerkCoins`, `RunMissions` (liste des identifiants validés), `NewBest` (booléen).

### 5.3 Cohérence PC / mobile

- PC : A/D/flèches + Espace + E/clic maintenu ; pas de Z/Q/W/S (cahier §3.5) ; pas de reconfiguration.
- Mobile : tout au geste (`C:1237-1294`), non découvrable ; ni bouton de saut ni bouton de lasso. Le message d'aide (B8) est écrasé.
- Manette : saut A/R2, lasso X, stick gauche : OK mais jamais indiqué.
- Éléments inutiles à retirer ou masquer : `GEMMES`, bouton `PHOTO` en course, bandeau `animalLabel` redondant avec le nom de la monture sous l'animal, `messageLabel` permanent.

---

## 6. Conception proposée du tutoriel (étend l'existant, sans système parallèle)

### 6.1 Principes

- Le module `Guide.lua` (pur) devient la machine à états du tutoriel (même nom, même remote `Guide`, même champ de sauvegarde étendu), testée sous Lune. Plus aucun événement validé par le client.
- Validation uniquement par des événements serveur réels déjà présents dans le code (ou 4 hooks à ajouter).
- Course d'entraînement : la même `startRun`, avec un mode `"Tutorial"` (segment 0 scripté), jamais un second moteur.
- Un seul chemin d'amélioration : `ZooService.handle` ; l'ancien panneau zoo est retiré (ou limité aux zones payantes).

### 6.2 Correspondance avec les 13 étapes du cahier

L'ordre suit votre consigne (plaine + buffle d'abord, ensuite course depuis le bateau) ; les étapes 1 à 4 du cahier sont réparties entre la plaine (T01) et l'arrivée au zoo (T09, T11).

| Id | Cahier | Action demandée au joueur | Événement serveur qui valide | Hook (fichier : fonction) |
|---|---|---|---|---|
| T01 | 1, 4 | Arriver dans la plaine, voir un buffle sauvage | Départ de la course tutoriel (`RunStarted` mode Tutorial) | `S:startRun` (mode `"Tutorial"`) |
| T02 | 5 | Se déplacer sur la voie indiquée (PC : A/D/Q ; mobile : glisser ; manette : stick) | `run.X` à moins de 3 studs de la voie cible, après un `Move` reçu | `S:stepRun` (après `stepLateral`, `S:1423`) |
| T03 | 6 | Sauter une barrière simple | Obstacle `Jumpable` franchi en `y > 0` (déjà détecté, `S:1492-1503`) => événement `ObstacleJumped` | `S:stepRun` 1492-1503 |
| T04 | 7 | Lancer le lasso en l'air sur le buffle (cercle jaune) | `Rope` (corde lancée, `S:1272`) avec cible `Tutorial` | `S:stepFlight` 1272 |
| T05 | 7 | Atterrir sur le buffle = première monture | `Captured` (`finishCapture`, `S:1090`) sur l'animal tutoriel | `S:finishCapture` |
| T06 | 8 | Changer de monture : lasso sur un 2e animal (espèce différente), lire ses stats (vitesse, résistance) | `Captured` d'une espèce différente de la monture courante, `run.Swaps >= 1` | `S:finishCapture`, `setMount` (`S:407`) |
| T07 | 9 | Terminer la course courte (≈ 250 m, 2 obstacles, pièces) | Distance atteinte `>= TutorialLength` : fin « réussie » (raison `"TutorialDone"`) | `S:stepRun` fin / `endRun` |
| T08 | 10 | Lire le récapitulatif ; bouton « SUITE » | Remote `Guide("Ack")` acceptée seulement si la dernière course tutoriel est terminée | `S` handler `Guide` (remplace 855-876) |
| T09 | 1-3 | Arriver au zoo (bateau) : habitat, pièces, visiteurs | `HubEnter` ouvert ET `ZooAction view` reçu (le joueur a ouvert `ZooUI`) | `S:HubEnterRemote` 837 + `ZooService.handle` `view` |
| T10 | 11 | Placer le nouvel animal dans son habitat | `ZooActions.autoPlace` (ou `place`) réussi pour l'espèce capturée et `Layout.penOf(state, species) ~= nil` | `ZooService.handle` ; `ZooService.onCapture` 300-309 : ne pas auto-placer l'enclos d'une espèce nouvelle pendant le tutoriel |
| T11 | 3 | Encaisser la caisse du zoo | `collect` réussi avec `gained > 0` | `ZooService.handle` |
| T12 | 12 | Première amélioration (≥ 150 pièces garanties) | `upgrade` réussi | `ZooService.handle` (corrige aussi B9) |
| T13 | 13 | Message de fin ; déblocage complet de l'interface ; menu d'aide | `Tutorial.Step = 14` (terminé) | machine d'états |

Décision à valider (D1) : le Buffle est déjà « possédé » par défaut (`Profile.default`, `Discovered {Buffalo}`). Recommandation : le garder (aucune migration, la monture de repli du serveur en dépend, `Profile.STARTER_ANIMAL`), faire capturer le buffle en T04-T05 pour expliquer le principe, puis utiliser en T06 une espèce SAVANE NON POSSÉDÉE (par exemple l'Autruche, rareté Peu commun, ou la Hyène) : c'est elle qui crée un habitat neuf et alimente T10 « placer un animal ». Sans cela, le « nouvel animal va au zoo » ne peut pas être démontré (les 4 espèces de départ ont déjà leur habitat).

### 6.3 Course de tutoriel (courte, assistée, vraies mécaniques)

- Mode `"Tutorial"` dans `RunRemote` (`S:1706`) : accepté seulement si `Tutorial.Step` est dans [T01..T07] (le client ne peut pas forcer le mode hors tutoriel). Rejouer l'entraînement plus tard : mode `"Practice"` depuis le menu d'aide, sans aucune récompense.
- Piste scriptée : nouvelle fonction pure `Segments.tutorialSegment(cfg)` (segment 0 déterministe : barrière à 60 studs, buffle sauvage immobile `Behaviour = "stay"` devant le joueur à 30 studs, 2e animal (espèce non possédée) à ≈ 160 studs, 2e barrière, pièces, ligne d'arrivée à 250 studs). Branchée dans `Track:Reset` (`Track.lua:418-428`) via un paramètre `seed = "Tutorial"` ; validée par `Segments.validateChain` (test Lune).
- Départ à pied dans la plaine : `run.OnFoot = true` avec `run.Speed = 0` jusqu'au T05. `Flight.new` accepte `Speed = 0` (durée `AirBase`, pas de déplacement) : le lasso fonctionne sur place avec une cible dans le cercle (`Flight.pickTarget`, rayon min 14). Garde à ajouter dans `startLeap` (`S:1161`, clone du `run.Mount` pour la monture fantôme) et dans `stepRun` (`S:1408-1415`, la vitesse monte vers la vitesse de la monture). Risque M, à valider en Studio.
- Pardon : en mode Tutorial, un choc, une colère pleine ou un lasso raté ne terminent pas la partie. On réutilise `reviveRun` (`S:929-959`, recul de 25 studs, obstacle effacé, colère remise à zéro) sans consommer de crédit ni afficher l'offre Robux ; compteur d'essais pour adapter le texte d'aide (« Saute plus tôt », « Maintiens plus longtemps »).
- Colère de la monture suspendue tant que `run.Tutorial` n'a pas expliqué la barre (T06) ; vitesse plafonnée (≈ 70 % de la vitesse normale).
- Pas de boss, pas de `PerkRuntime` (`run.Perks = {}`), zone Savane seule (`Access.config`).
- Récompenses : pièces ramassées et capture comptent pour le profil (une fois), la distance de fin n'est pas créditée (évite d'exploiter le tutoriel) ; indicateurs de progression missions : pas d'incrément (drapeau `run.Tutorial` dans `Progress.event`).
- Dotation de première amélioration : au passage T11 -> T12, si `Coins < coût` du niveau 2 de l'habitat choisi, le serveur crédite exactement la différence une seule fois (drapeau `Tutorial.Flags` = « CoinGrant ») pour que l'étape ne soit jamais impossible (premier coût 150 ; une course tutoriel + captures rapporte moins de 100).

### 6.4 Champs de profil (additifs, `Profile.lua`)

```
Tutorial = {
  Step = 1..14,        -- étape en cours ; 14 = terminé ; ne recule jamais
  Flags = { "CoinGrant", "HelpSeen" },  -- noms (<= 8, <= 32 car.), union à la fusion
  Replays = n          -- nombre d'entraînements rejoués (statistique, optionnel)
}
```
- `Profile.default()` : `Tutorial = { Step = 1, Flags = {} }` ; `Profile.sanitize` : `cleanTutorial(src.Tutorial, src)` (borne `Step`, nettoie `Flags`). Absent dans un ancien profil : si `src.Explorations > 0` ou `src.Captures > 0` ou `src.CoinsEarned > 0` ou `src.GuideDone` non vide ou `BestDistance > 0` => `Step = 14` (tutoriel déjà vu, même règle que `FirstSeen` `Progress.lua:82-85`) ; sinon `Step = 1`. Version du profil inchangée (additif).
- `Profile.SERVER_ONLY.Tutorial = true` (ligne 24-65), `Profile.diff` voit le champ.
- `SaveMerge.merge` : `Step = max`, `Flags` en union, `Replays = max`. `GuideDone` conservé tel quel pour ne rien casser (lu seulement pour la migration).
- `Progress.view` : ajoute `Tutorial` (ligne 159, avec les autres).
- Sauvegarde immédiate (`task.spawn(DataService.save, player)`) à chaque étape validée : la reprise après déconnexion repart de la dernière étape validée (T01-T07 : relance une course d'entraînement ; T08 : réaffiche le récapitulatif ; T09-T12 : ouvre le zoo à l'étape).

### 6.5 Interface

- Remplacer `GuideBubble` par un module `TutorialUI.lua` (même motif que `MapUI` / `MissionsUI` : `new(gui, deps)`) : une seule bande d'objectif, 1 ligne, largeur 0,5, hauteur 0,06 à y = 0,17 (sous `Coins`/`Distance`), fond violet (`Theme.Palette.GuidePurple`), texte jaune ; elle REMPLACE `messageLabel` pendant le tutoriel au lieu de s'empiler. Plus de bulle de 80 % de large au centre.
- Marqueurs 3D (BillboardGui sur la voie/l'animal cible) plutôt que du texte pour « va ici » et « lasse celui-ci ».
- Texte différent PC / mobile / manette (`UserInputService.TouchEnabled`, `GamepadEnabled`).
- Boutons de contrôle tactiles ajoutés pendant le tutoriel (et ensuite optionnels dans le menu d'aide) : `SAUT` et `LASSO` (cahier §3.5) ; geste conservé.
- Menu d'aide : bouton `AIDE` dans la rangée du hub (avant `BOUTIQUE`), panneau liste des 13 étapes (titre + texte + commande PC/mobile), bouton « REVOIR L'ENTRAÎNEMENT » (mode Practice sans récompense) ; jamais affiché automatiquement après T13.
- Gating de l'interface par `Tutorial.Step` : T01-T08 : seuls JOUER/Continuer visibles ; T09-T12 : zoo ; T13 : tout (MISSIONS, CARTE, COLLECTION, BOUTIQUE, BOSS). Évite l'écran de 8 boutons au premier lancement.
- Bouton « PASSER » (étape T01-T08 après 2 échecs ou depuis le menu d'aide) qui marque l'étape comme franchie sans récompense : filet anti-blocage.

### 6.6 Points d'accroche complets (fichier : fonction)

| Besoin | Fichier : fonction / ligne |
|---|---|
| Machine à états pure | `ReplicatedStorage/WildRush/Guide.lua` (réécrit : 13 étapes, `Guide.advance(state, eventId, ctx)`, `Guide.view(state)`), `tests/guide.luau` mis à jour |
| Champ de profil | `Profile.lua` : `SERVER_ONLY` (24-65), `default` (189-229), `sanitize` (348-415) ; `SaveMerge.lua:90` ; `Progress.lua:159` (vue) et `:82` (migration) |
| Événement serveur unique | `S`: nouvelle fonction `tutorialEvent(player, eventId, info)` (appelle `Guide.advance`, `markDirty`, `DataService.save`, `UpdateRemote:FireClient(player, "Tutorial", payload)`) ; remplace le handler `S:855-876` |
| Départ tutoriel / reprise | `S:onPlayerAdded` 1960-1963 et `S:onCharacter` 1881-1883 : `if Tutorial.Step <= T08 then startRun(player, "Tutorial") else enterHub` ; `S:startRun` 1598-1689 ; `S:RunRemote` 1706-1717 |
| Transition course -> zoo | `S:endRun` 988 (raison `"TutorialDone"` : pas de mort, pas d'éjection, pas de `RunEnded` standard mais un récapitulatif) ; `S:enterHub` 812 ; `S:HubEnterRemote` 837 (refuser avant T09) |
| Pardon / pas d'offre Robux | `S:endRun` 1001-1009 (court-circuiter si `run.Tutorial`), `S:stepRun` 1475-1491 (choc), 1459 (colère), `S:stepFall` 1359-1361 |
| Événements de validation | `S:stepRun` 1423 (X), 1492-1503 (saut), `S:stepFlight` 1272 (Rope), `S:finishCapture` 1146 (Captured) |
| Zoo | `ZooService.handle` (332-415, appeler un rappel après `result.ok`), `ZooService.onCapture` (300-309), `ZooActionRemote` (`S:99-104`), `Progress.upgrade` 316-344 (retirer) |
| Piste scriptée | `Segments.lua` (nouvelle `Segments.tutorialSegment`), `Track.lua:Reset` 418-428, `Track:PlaceStarter` 279-289 (réutilisable) |
| Client | `C:182-199` (bulle) -> `TutorialUI`; `C:1175-1190`, `1196`, `1226`, `1546-1552`, `1613`, `1661` (supprimer les `guideEvent`) ; `UpdateRemote.OnClientEvent` 1536+ : action `"Tutorial"` ; rangée hub 360-386 (gating + bouton AIDE) |

---

## 7. Transitions tutoriel <-> zoo <-> course et risques de blocage

| Transition | Aujourd'hui | Risque / correctif |
|---|---|---|
| Connexion -> plaine | Hub d'abord | Voir 6.3 : lancer directement la course tutoriel tant que `Step <= T08` ; sinon bateau. Si le profil échoue (`profile.Failed`/`LockBusy`) : pas de tutoriel persistant, ne jamais créditer de dotation (drapeau non sauvegardable). |
| Course tutoriel -> récapitulatif | N/A | `endRun` spécial (`"TutorialDone"`) sans éjection ni `PlatformStand` (`S:1052-1059`). |
| Récapitulatif -> zoo | `ZOO` ouvre l'ancien panneau | Appel direct de `zooUI:Open()` à l'onglet HABITATS ; `HubEnterRemote` avant T09 est refusé. |
| Zoo -> course | `JOUER` ferme `ZooUI` (`C:1593-1595`) | À partir de T13, `JOUER` : départ depuis le bateau sur la monture choisie (déjà le cas). Pendant T09-T12, `JOUER` est grisé (le joueur ne peut pas partir avec une étape en attente). |
| Mort -> rejouer | `RETRY` repart de la piste | Conforme à §4A (« transition rapide ») ; documenter. Le bateau n'est vu qu'à l'arrivée du zoo. |

Blocages identifiés :
1. Étape impossible faute de pièces (150 requis pour T12) : dotation unique (6.3).
2. `ZooUI` indisponible (`view.Failed`, `ZooUI.lua:345`, verrou de session) : T09-T12 impossibles => proposer « PASSER » après 20 s, jamais bloquer.
3. Joueur qui ferme le jeu en T07 : reprise en T01-T07 (course relancée).
4. Joueur qui meurt en boucle : pardon (6.3) ; après 3 échecs sur une étape, aide renforcée (marqueur + texte).
5. Joueur qui quitte pendant la capture (`Left`) : `endRun("Left")` crédite les gains de la course : la dotation doit rester conditionnée au drapeau `CoinGrant`, pas au passage dans `onRunEnd`.
6. Collision avec l'ancien tutoriel : les 4 `GuideDone` existants servent à la migration (Step = 14) ; les joueurs actuels ne voient pas le nouveau tutoriel mais trouvent le menu d'aide.
7. Reset de caméra : `hubMode` n'est remis à vrai que par l'événement `Hub` (`C:1576`) ; en cas d'échec de `enterHub` (`refreshHub` lève une erreur, `S:780`), le joueur reste sur la piste avec un écran de fin sans bateau. Prévoir un nouvel essai (déjà `hub.Dirty = true`) et un filet « retour au bateau ».
8. Clic sur `MISSIONS`/`CARTE` pendant le tutoriel : gating (6.5) ; sinon `Visits` et les objectifs de niveau progressent hors tutoriel (cumul de visites sans intention).

---

## 8. Backlog priorisé

| Prio | Tâche | Taille | Fichiers | Modèle conseillé |
|---|---|---|---|---|
| P0 | Champ `Tutorial` (default/sanitize/migration/merge/vue) + tests Lune de migration d'anciens profils | S | `Profile.lua`, `SaveMerge.lua`, `Progress.lua`, `tests/profile.luau`, `tests/savemerge.luau` | Sonnet |
| P0 | `Guide.lua` : machine à états pure 13 étapes + `tutorialEvent` serveur ; supprimer la validation client ; tests Lune (étapes, idempotence, reprise, événements forgés refusés) | M | `Guide.lua`, `WildRushServer.server.lua` (handler Guide), `tests/guide.luau` | Opus (conception) puis Sonnet |
| P0 | Hooks de validation réels (saut franchi, Rope, Captured, `ZooService.handle` : view/autoPlace/collect/upgrade) + correctif de l'événement `habitat_upgrade` (B9) | M | `WildRushServer.server.lua`, `ZooService.lua`, `Progress.lua` | Sonnet |
| P0 | Mode course `"Tutorial"` : segment scripté, départ à pied, pardon, pas d'offre Robux, fin `"TutorialDone"`, reprise (`onPlayerAdded`/`onCharacter`) | L | `Segments.lua`, `Track.lua`, `WildRushServer.server.lua`, `tests/run.luau` | Opus |
| P1 | `TutorialUI` (bande d'objectif unique, marqueurs 3D, textes PC/mobile/manette), suppression de `GuideBubble` et des `guideEvent` client | M | nouveau `TutorialUI.lua`, `WildRushClient.client.lua` | Sonnet |
| P1 | Gating de l'interface par étape + bouton AIDE (menu 13 étapes, entraînement sans récompense, bouton PASSER) | M | `WildRushClient.client.lua`, `TutorialUI.lua` | Sonnet |
| P1 | Écran de résultats complet (rencontrés, capturés, gains détaillés, missions, nouveau record) + données `RunEnded` + boutons ZOO direct / REJOUER 44 px | M | `WildRushServer.server.lua` (endRun, compteur `Seen`), `WildRushClient.client.lua` (endScreen) | Sonnet |
| P1 | Zoo : un seul chemin (supprimer l'ancien panneau zoo ou n'y garder que les zones payantes, sinon déplacer `ZoneUnlock` dans ZooUI) ; `ZOO` ouvre `ZooUI` | M | `WildRushClient.client.lua` (renderPanel 864-918, 1110-1120), `ZooUI.lua`, `Progress.lua` | Sonnet |
| P1 | Dotation unique pour T12 + règle économique (150 pièces) | S | `WildRushServer.server.lua`, `Progress.lua` | Haiku/Sonnet |
| P2 | HUD de course : message auto-effacé, retrait de `GEMMES` et de `PHOTO` en course, `UITextSizeConstraint` et marges de zone sûre, touches Z/Q/W/S, libellés français | S | `WildRushClient.client.lua`, `Theme.lua` | Haiku |
| P2 | Boutons tactiles SAUT et LASSO (option) + indicateurs de commandes | M | `WildRushClient.client.lua` | Sonnet |
| P2 | Nettoyage du code mort du canon assisté (`CannonAutoHold`, `StarterFactor`, `Flight.Assist`, `PROJECT_STATUS.md`) ou réutilisation par le tutoriel | S | `GameConfig.lua`, `Flight.lua`, `Track.lua`, `PROJECT_STATUS.md` | Haiku |
| P2 | Plan de test Studio du tutoriel complet (voir §9) | S | doc | Haiku |

---

## 9. Non testable hors Studio

- Sensation du saut (franchissement d'une barrière de 2,5 studs avec saut de 7), lisibilité du cercle de ciblage, marge de temps du lasso à l'arrêt (`Speed = 0`, T04) et de la montée en vitesse après la capture du buffle.
- Que le personnage à pied et la monture fantôme (`startLeap` clone `run.Mount`) restent corrects sans monture visible au départ (T01-T04).
- Tailles, lisibilité et chevauchements réels des interfaces sur téléphone (zone sûre Roblox, cibles tactiles ≥ 44 px, `TextScaled`), sur tablette et en 16:9.
- Clavier AZERTY : mapping de `Enum.KeyCode.A`/`Q` (Z/Q/S/D), manette (R2/ButtonX), `UserInputService.TouchEnabled` sur appareils hybrides.
- Construction du bateau (`BoatFactory.build` et chargement d'assets) et téléportation du joueur lors de la première connexion ; comportement avec latence ou profil lent.
- Reprise réelle après déconnexion (kick, fermeture du serveur, `BindToClose`) pendant une étape de tutoriel, avec DataStore réel et verrou de session.
- Réaction du `ZooUI` à `autoPlace` (T10) et animation des visiteurs.
- Offre Robux (`MarketplaceService`) : à vérifier qu'elle n'apparaît jamais pendant le tutoriel.

Plan de test conseillé en Studio : profil vide, profil avec 1 course, profil avec tutoriel terminé (aucune bulle), déconnexion à chaque étape, clavier / tactile / manette, mode `GameConfig.TestUnlockAll = false`.
