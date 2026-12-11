# IMPL : tutoriel du Rodéo (13 étapes, serveur autoritaire)

Date : 2026-12-11. Jeu : `jeu-2-rodeo`. Références : cahier V2 §3, §12, §16 ; `AUDIT-V2-TUTORIEL-UI.md`.
État des tests : `tools/run_tests.sh` entièrement vert (61 fichiers, code de sortie 0), dont `guide` (77 contrôles), `tutorialcourse` (29) et `runtime` (333, dont le scénario 10 « tutoriel » et les contrôles client). Aucun commit, aucune publication.

## 1. Principe

- Une étape n'est validée que par un ÉVÉNEMENT RÉEL émis par le serveur (`Services/Tutorial.event`) après une action observée par le serveur. Le client ne peut valider aucune étape : la validation client de l'ancien `Guide` est supprimée (bug B1 à B4 de l'audit).
- Le remote `Guide` ne connaît plus que 4 demandes du client : `Ack` (bouton SUITE / COMPRIS, accepté seulement aux étapes 10 et 13), `Skip` (PASSER, accepté seulement si `Guide.canSkip`, mesuré côté serveur), `Practice` (revoir l'entraînement, tutoriel terminé, hors course) et `Help` (renvoie l'état). Toute autre valeur (ancien `Lasso`, `Ride`, `Tamed`, `Photo`, événements forgés, types incorrects) est ignorée.
- Logique pure dans `Guide.lua` et `TutorialCourse.lua` (testables sous Lune) ; branchement sur le profil et le client dans `Services/Tutorial.lua`.
- Mode de course imposé par l'état serveur : `RunRemote` peut transmettre `"Practice"` mais `startRun` décide (`Tutorial.runMode`) ; le client ne peut pas forcer l'entraînement pendant le tutoriel.

## 2. Les 13 étapes et leurs événements

| N | Id | Événement serveur qui valide | Émis par | Contrôle |
|---|---|---|---|---|
| 1 | Arrive | `HubEntered` | `enterHub` (arrivée au bateau) | aucun |
| 2 | ZooTour | `ZooViewed` | `ZooService.handle`, action `view` (hook) | aucun |
| 3 | Economy | `ZooCollected` | `ZooService.handle`, `collect` réussi (hook) | action acceptée par le serveur |
| 4 | Rodeo | `RunStarted` | `startRun`, mode Tutorial | course d'entraînement réellement lancée |
| 5 | Steer | `Steered` | `tutorialStep` (boucle de course) | décalage latéral réel >= 8 studs (`run.X`, qui ne bouge que par `Move`) |
| 6 | Jump | `ObstacleJumped` | `stepRun`, obstacle franchi avec `y > 0` | saut réel au-dessus de la barrière, hors vol |
| 7 | Lasso | `RopeThrown` | `stepFlight`, événement `Rope` de `Flight` | corde réellement lancée sur l'animal |
| 8 | Swap | `MountChanged` | `finishCapture` | espèce différente de la monture d'avant ET égale à l'espèce de la leçon |
| 9 | Course | `CourseFinished` | `stepRun`, ligne d'arrivée | `Length >= 300` mesuré par le serveur |
| 10 | Recap | `RecapAck` | remote `Guide("Ack")` | accepté seulement si l'étape courante est 10 |
| 11 | Install | `PenPlaced` | hook `ZooService.handle` (`place`/`autoPlace`/`view`) | l'enclos de l'espèce de la leçon est réellement posé (`Layout.penOf`) |
| 12 | Upgrade | `HabitatUpgraded` | hook `ZooService.handle`, `upgrade` réussi | action acceptée par le zoo |
| 13 | Finish | `FinishAck` | remote `Guide("Ack")` | accepté seulement à l'étape 13 |

Reprise et non-répétition : l'étape est écrite dans le profil à chaque validation (`task.spawn(DataService.save)`), ne recule jamais (`SaveMerge` = maximum), et `Step = 14` termine définitivement. Reprise après déconnexion : étapes 1 à 3 = bateau ; 4 à 9 = JOUER relance la course d'entraînement (pas de lancement d'office) ; 10 = bouton SUITE ; 11 et 12 = zoo.

Filets anti-blocage (`Guide.canSkip`, côté serveur) : étapes 1, 2, 3, 10, 13 libres ; étapes de course 4 à 9 après 3 échecs comptés par le serveur ; étapes 11 et 12 après 20 s. JOUER pressé avant la fin de la visite (étapes 1 à 3) saute ces étapes. Zoo en pause (`Pause.Zoo`) : étapes 1 à 3, 11 et 12 sautées (`Guide.skipZooSteps`).

Conduite du joueur : après l'étape 3, la course d'entraînement démarre toute seule au bout de 3,5 s (écouteur `Tutorial.setListener`), halo sur JOUER aux étapes 4 sinon.

## 3. Course d'entraînement (`startRun` mode "Tutorial" / "Practice")

- Mécaniques réelles : monture de départ (buffle), canon, saut/lasso de `Flight`, obstacles de `Rules`, captures de `finishCapture`. Pas de second moteur.
- Piste scriptée `TutorialCourse` (généricité : `Track:Reset(..., generator)`) : pièces à droite puis à gauche (invitent à se décaler), barrière pleine largeur sautable à 110 m (obstacle `Fence` de la savane), seconde barrière à 235 m (deux couloirs libres), arrivée à 300 m, terrain vide ensuite. Aucun animal du hasard.
- Animal à lasser : placé par le serveur (`Track:PlaceScripted`) à 80 m devant le cavalier pendant les étapes 7 et 8, immobile (`Still`), variante de base, espèce de la leçon (première non découverte parmi Autruche, Hyène, Vautour, Léopard, Guépard, Lion, repli Hyène). Replacé devant s'il est dépassé : un animal attrapable existe toujours.
- Assistance : allure à 65 % ; la monture ralentit puis s'arrête à un plafond tant que l'étape n'est pas validée (70 m décalage, 140 m saut, 280 m lasso/capture) : l'arrivée reste hors de portée avant la capture ; colère désactivée ; aucun avantage d'habitat (`run.Perks = {}`) ; pas de boss.
- Pardon : choc, lasso raté ou chute ne terminent jamais la course ; `reviveRun(run, data, true)` recule de 45 m, vitesse à zéro, obstacles remis, aucun crédit consommé, aucune offre Robux (bug B7). Chaque échec renforce l'aide ; PASSER se débloque après 3 échecs.
- Fin garantie : `endRun(run, "TutorialDone")` sans éjection, puis `RunEnded` avec `Tutorial`, `Practice` et `Recap` (distance, animaux rencontrés, capturés, pièces gagnées, total).
- Récompenses : la capture de la leçon est enregistrée (collection, zoo, pièces de capture) ; ni record de distance, ni exploration, ni missions de fin de course, ni événement de distance (`Progress.onRunEnd` non appelé). Entraînement libre (Practice, après la fin) : aucune écriture au profil (pièces, collection, record inchangés).
- Étape 11 : l'enclos de l'espèce capturée n'est PAS posé automatiquement (`ZooService.setHooks({ AllowAutoPen })`) ; le joueur le pose (ZOO > CONSTRUIRE > POSER AUTO). Si l'enclos est déjà posé (reprise après déconnexion, `attach` repose les enclos), une consultation du zoo valide l'étape.
- Étape 12 : dotation UNIQUE (drapeau `CoinGrant` persisté) de la différence jusqu'au coût de la première amélioration la moins chère (150 pièces), pour que l'étape ne soit jamais impossible.

## 4. Champs de profil (additifs, version inchangée)

`Tutorial = { Step = 1..14, Flags = { noms (<= 8) }, Replays = n, Species = "..." }`, `Profile.SERVER_ONLY.Tutorial = true`, `Profile.TUTORIAL_DONE = 14`.
- `Profile.default()` : `Step = 1`. `Profile.sanitize` : `Profile.cleanTutorial` borne et nettoie.
- Migration : un profil sans champ `Tutorial` qui montre une progression (`Explorations`, `Captures`, `CoinsEarned`, `BestDistance` > 0 ou `GuideDone` non vide) passe à `Step = 14` ; un profil sans progression recommence à l'étape 1 ; un champ illisible suit la même règle. Un champ valide est conservé tel quel (reprise).
- `SaveMerge` : `Step` = maximum, `Flags` en union, `Replays` = maximum, `Species` = la plus ancienne connue. `GuideDone` est conservé (compatibilité) et n'est lu que pour la migration.
- Réglage : `GameConfig.Tutorial.Enabled` (vrai par défaut ; faux = tutoriel désactivé, utilisé par les scénarios hérités de `tests/runtime.luau`). `TestUnlockAll` désactive aussi le tutoriel.

## 5. Interface (client)

Nouveau module `TutorialUI.lua` (écran séparé, `DisplayOrder` 20, au-dessus du zoo).
- Bulle du guide : une seule consigne à la fois, violet et jaune (direction artistique). En course : EN HAUT, sous les compteurs, largeur 52 %, à gauche de la barre de colère (le parcours reste visible) ; au bateau : en bas. Elle remplace le message de course pendant l'entraînement (plus d'empilement au centre). Hauteur minimale 56 px, texte adapté (taille selon la hauteur d'écran).
- Texte par support : PC (A/D ou flèches, ESPACE, E ou clic maintenu), tactile (glisser gauche/droite, glisser vers le haut = saut, doigt posé = lasso), manette (stick, A ou R2, X). Support détecté par `TouchEnabled` / `GamepadEnabled` / `KeyboardEnabled`.
- Message de réussite de 4 s entre deux étapes ; compteur « ÉTAPE n/13 » ; halo jaune pulsant sur JOUER ou ZOO (`UIStroke`) ; bouton SUITE aux étapes 10 et 13 ; bouton PASSER quand le serveur l'autorise.
- Aux étapes 2, 3, 11 et 12, le bouton ZOO ouvre directement le zoo évolutif (`zooUI:Open()`), qui envoie les vraies actions.
- Récapitulatif de course (distance, animaux rencontrés, capturés, récompenses, explication « les animaux vont au zoo »), bouton SUITE (Ack) ou RETOUR AU BATEAU (entraînement libre).
- Menu d'aide : bouton « ? » discret en haut à droite, panneau avec un rappel par étape (texte du support), bouton REVOIR L'ENTRAÎNEMENT (tutoriel terminé, hors course). Il ne relance jamais le tutoriel ; la bulle ne réapparaît pas après l'étape 13.
- Ancienne bulle `GuideBubble`, `guideEvent`, `showGuide` et la lecture de `Progress.GuideDone` supprimées.

## 6. Bugs de l'audit corrigés dans ce périmètre

B1 (événements forgés), B2 (lasso validé à l'appui), B3 (validation dans l'ordre strict perdue), B4 (désynchronisation client/serveur), B5 (bulle écrasée / affichée au bateau), B6 (champ trop petit), B7 (offre Robux pendant l'apprentissage), B8 (aide des commandes écrasée : portée par la bulle), B9 (mission `habitat_upgrade` non comptée depuis `ZooUI` : `Progress.event` envoyé par le handler `ZooActionRemote` quand une amélioration réussit ; le chemin de l'ancien panneau, `Progress.upgrade`, l'envoyait déjà, donc pas de double compte), B11 (respawn en course d'entraînement : l'étape n'est ni perdue ni avancée), B15 (première course aléatoire : piste et animal scriptés), B14 en partie (l'idée du « premier vol assisté » est reprise par l'assistance de capture ; `CannonAutoHold`, `StarterFactor` et `Flight.Assist` restent du code mort, non supprimé). Non traités (hors périmètre) : B10 et l'écran de fin de course normal, B12, B13, B16, B17.

## 7. Fichiers

Créés : `src/ReplicatedStorage/WildRush/TutorialCourse.lua`, `src/ServerScriptService/Services/Tutorial.lua`, `src/StarterPlayer/StarterPlayerScripts/TutorialUI.lua`, `tests/tutorialcourse.luau`.
Réécrits : `src/ReplicatedStorage/WildRush/Guide.lua`, `tests/guide.luau`.
Modifiés (Edit ciblés) : `Profile.lua`, `SaveMerge.lua`, `GameConfig.lua` (`Tutorial = { Enabled = true }`), `Services/Track.lua` (`Reset` 4e paramètre `generator`, `Track:PlaceScripted`, animaux `Still`), `Services/ZooService.lua` (`ZooService.setHooks` : `Action` après chaque action traitée et `AllowAutoPen` ; 3 points d'accroche, aucune refonte), `WildRushServer.server.lua` (requires, hooks zoo, `ZooAction` + `habitat_upgrade`, `enterHub`, `reviveRun` gratuit, `tutorialRetry`/`tutorialRefresh`/`tutorialAssist`/`tutorialStep`, `finishCapture`, `Rope`, vitesse, colère, obstacle franchi, pièces, `endRun`, `startRun`, `RunRemote`, nouveau handler `Guide` et écouteur, `Loaded`, `PlayerRemoving`), `WildRushClient.client.lua` (bulle remplacée par `TutorialUI`, action `Tutorial`, `RunStarted`, `RunEnded`, `Hub`, `Revived`, bouton ZOO), `tests/runtime.luau` (tutoriel désactivé pour les scénarios hérités, module `TutorialUI` chargé dans le faux client, scénario 10 et contrôles client).

## 8. Non testable hors Studio

- Sensation réelle du saut (barrière de 2,5 studs, saut de 7), fenêtre de capture (animal à 80 m, vol d'environ 22 studs à 65 % de vitesse, cercle de ciblage jaune), ralentissement au plafond d'allure, reprise après chute (recul de 45 m) : à valider à la main avec un vrai joueur.
- Lisibilité et chevauchements de la bulle sur téléphone (zone sûre Roblox, hauteur minimale 56 px, taille du texte), tablette et 16:9 ; position du bouton « ? » par rapport au menu Roblox ; ordre d'affichage au-dessus de `ZooUI`.
- Détection du support (`TouchEnabled`, `GamepadEnabled`, `KeyboardEnabled`) sur appareils hybrides ; clavier AZERTY (le jeu ne gère que A/D et les flèches, pas Z/Q/S/D).
- Reprise réelle après déconnexion avec DataStore et verrou de session, `BindToClose` pendant une étape.
- Pose réelle de l'enclos par `POSER AUTO` dans `ZooUI` (le bouton n'apparaît que si un enclos n'est pas posé : vérifié par lecture du code, pas à l'écran) et pose manuelle.
- Halo (`UIStroke` animé par `TweenService`) et affichage du récapitulatif.
- Démarrage automatique de la course 3,5 s après l'étape 3 quand le zoo évolutif est ouvert (le client ferme le zoo à `RunStarted`).
- `stylua --check src` signale encore `Services/Track.lua` (ligne de sol des biomes, ajoutée par une autre session, hors périmètre) ; `selene` ne peut pas tourner sans le dump d'API Roblox.
