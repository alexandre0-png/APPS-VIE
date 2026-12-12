---
type: capitalisation
jeu: Rodeo Stampede / WILD RUSH (Jeu 2, univers 10776615016, lieu 92973490999349, PRIVE)
maj: 2026-12-12
---
# REX Jeu 2 Rodéo : à relire avant de lancer un nouveau jeu

Périmètre lu : `obsidian-studio/` (00-INDEX, Studio/*, Journal/Decisions, Jeux/Jeu-2-Rodeo-*, AUDIT-V2-*, audit-final/F), `jeu-2-rodeo/` (PROJECT_STATUS, CHANGELOG, src, tests, tools, blender) sur la branche d'intégration `claude/jolly-cannon-w2wx5h` (HEAD 73bcdbe). Les branches `origin/claude/jeu2-zoo-eco`, `jeu2-zoo`, `jeu2-animaux`, `jeu2-decisions-v66` sont déjà fusionnées ou dépassées (0 commit d'avance, vérifié `git rev-list`). Restent seulement hors HEAD : `jeu2-achats` (1 commit : teintes des 4 passes), `rodeo-boss-lion` (1 commit : Lion v4), `jeu2-merge-v66` (15 commits, sauvegarde par delta D2 ; le delta existe dans HEAD sous une autre forme, `SaveMerge.lua`). Ampleur : 218 commits touchant `jeu-2-rodeo/` du 2026-12-05 au 2026-12-12, 86 fichiers `tests/*.luau`, versions privées jusqu'à v87 au moins.
Les tests Lune n'ont PAS été relancés pour ce document (Lune, rojo, stylua absents du conteneur) : tout chiffre de tests vient des notes, marqué « note ».

---
## 1. Ce qui a fonctionné

### 1.1 Architecture
- **Logique pure séparée du rendu** : `src/ReplicatedStorage/WildRush/*.lua` (≈100 modules purs sans `game`), serveur dans `src/ServerScriptService/Services/` (Progress, ZooService, DataService, Track, AssetLoader), client dans `src/StarterPlayer/StarterPlayerScripts/`. Presque chaque règle a un module pur + un test Lune : `Flight`, `Rules`, `Segments`, `Spawner`, `Boss`/`LionBoss`, `CameraStabilizer`, `HudLayout`, `HubCamera`, `HubScene`, `ShopModel`, `MapModel`, `ZooUIModel`.
- **Le serveur décide, le client dessine** : le client n'envoie que true/false ou un identifiant borné (remotes à cadence limitée, liste fermée d'actions `ZooAction`). Vu dans `Flight.lua`, `Purchases.lua`, `PROJECT_STATUS.md`.
- **Banc « faux runtime Roblox »** : `tests/runtime.luau` (6 117 lignes) exécute le vrai `WildRushServer.server.lua` sur un faux DataModel (DataStore en mémoire, horloge virtuelle, faux client). Attrape les erreurs d'exécution et les flux incohérents. Limites listées en §2.2.
- **Données séparées du code** : `ZooData`, `ProgressionTables`, `Catalog`/`Dex`, `ShopCatalog`, `GameConfig` ; l'équilibrage se change dans les données (décision ZOO-DECISIONS).
- **Simulateur d'économie** : `tools/economy_sim.py` recalcule tous les tableaux de `Jeu-2-Rodeo-ECONOMIE-PROGRESSION-V2.md` (6 profils joueur, 6 simulations) ; garde de test « part passive du zoo ≤ 30 % » dans `tests/zooincome.luau`.

### 1.2 Modules réutilisables (chemins dans `jeu-2-rodeo/src/ReplicatedStorage/WildRush/` sauf mention)
| Besoin | Module(s) | Tests |
|---|---|---|
| Revenu passif d'un zoo/base : formule serveur unique (rareté × île × niveau × variantes × services), strictement croissante | `ZooIncome.lua` (+ `Visitors.offline` : 50 %, plafond 4 h, coffre 5/6 h) | `zooincome`, `zooeconomy` |
| Course infinie par segments recyclés, chemin libre garanti | `Segments.lua`, `Spawner.lua` (plan d'apparitions déterministe par graine), `Rules.lua` | `run`, `spawn` |
| Saut / lasso / vol validé serveur | `Flight.lua` | `flight`, `ridefeel` |
| Caméra stable malgré la réplication à 20 Hz | `RideSmooth.lua` + `CameraStabilizer.lua` + `CameraRig.lua` | `camerastab` |
| Habitats (9 niveaux, perks) | `Habitats.lua`, `HabitatPerks.lua`, `ZooLayout.lua`, `ZooState.lua` | `habitats`, `habitatperks`, `zoolayout` |
| Achats : reçu idempotent, annulé si sauvegarde KO, file de reçus gelés | `Purchases.lua`, `ShopCatalog.lua` (drapeau `Sale` par produit), `ShopRotation.lua` (rotation déterministe par jour UTC) | `purchases`, `shop`, `passverify` |
| Boutique 3D avec aperçus | `ShopModel.lua`, `ShopPreview.lua`, `Services/ShopPreviewService.lua`, `ShopUI.lua` | `shopmodel` |
| Caisses de niveau (contenu fixe, compteur décrémenté AVANT crédit) | `LevelCrates.lua`, `LevelRewards.lua`, `CrateUI.lua` | `levelcrates` |
| Progression par îles/niveaux/objectifs | `ProgressionTables.lua`, `Objectives.lua`, `IslandProgress.lua`, `Levels.lua` | `objectives`, `islandprogress` |
| Missions quotidiennes/hebdo, calendrier 30 jours | `Missions.lua`, `MissionBoard.lua`, `MissionCycle.lua`, `ZooCalendar.lua` | `missions`, `missioncycle`, `zoocalendar` |
| Sauvegarde : fusion monotone + delta pour monnaies, jeton d'écriture, retry | `SaveMerge.lua`, `SaveRetry.lua`, `Profile.lua`, `Services/DataService.lua` | `savemerge`, `saveretry`, `writeid`, `d2merge`, `d2repeat` |
| Verrou de session MemoryStore + gel des crédits | `SessionLock.lua`, `LockGuard.lua` (états held/degraded/lost/kicked) | `sessionlock`, `sessionguard` |
| Repli Studio sans accès API (profil mémoire + pastille) | `StudioFallback.lua` | `studiofallback` |
| Boss à phases avec épreuves, 24 boss générés | `LionBoss.lua`, `BossDefs.lua`, `BossRoster.lua` | `lionboss`, `boss`, `bossreplay` |
| Tutoriel court (course dédiée) | `TutorialCourse.lua`, `Guide.lua`, `TutorialUI.lua` | `tutorialcourse`, `guide` |
| HUD/hub lisibles (rectangles purs, insets, tactile) | `HudLayout.lua`, `HudText.lua`, `HubCamera.lua` | `hublisible`, `vuev3` |
| Animation procédurale sur FBX sans rig | `AnimGroups.lua`, `AnimPivots.lua`, `AnimProfiles.lua`, `Services/AnimalRig.lua`, client `AnimalAnimator.lua` | `animrig` |
| Couleur par suffixe de nom `Nom__RRGGBB` | `PartColor.lua`, `Services/AssetLoader.lua` | `assets` |
| Mode test débloqué | `TestUnlock.lua` | `testunlock` |

### 1.3 Outils et méthode
- `jeu-2-rodeo/tools/run_tests.sh` (boucle sur `tests/*.luau`), `tools/publish.sh --confirmed` (tests, `rojo build`, contrôle univers PRIVATE, POST Open Cloud ; refuse sans `--confirmed`), `tools/check_art.sh`, `tools/economy_sim.py`. Procédure Open Cloud : `obsidian-studio/Studio/Procedure-publication.md`.
- **Cycle gestion/sessions thématiques** (`Jeux/Jeu-2-Rodeo-SESSIONS-THEMES.md`, `PLAN-ASSEMBLAGE.md`) : une session intégratrice unique fusionne, les sessions thème (zoo, achats, animaux, boss, personnalisation) poussent une branche `claude/jeu2-<theme>` et rendent compte en 5 lignes. Ça a tenu : fusions sans perte, conflits de tests résolus (commit 6c06177).
- **Notes IMPL-* par lot** avec rubrique obligatoire « Vérifié par mocks / non vérifié » : la liste « à tester dans Studio » se reconstruit sans relire le code.
- **Revues QA + sécurité systématiques après chaque lot** : elles ont trouvé de vrais défauts (cf. §2.3) avant publication.

---
## 2. Ce qui n'a pas fonctionné ou a coûté cher

### 2.1 Tests verts, jeu cassé en vrai (le coût n°1)
Preuve : `AUDIT-V2-JOUABILITE.md` §0 et retours Studio v76, v80, v87 (CHANGELOG, `IMPL-HUB-LISIBLE`, `IMPL-COLERE-CAMERA`, `IMPL-HUB-ZOO-VISIBLE`, `IMPL-GAMEPLAY-SAUT`).
| Symptôme vu par l'utilisateur | Cause | Règle |
|---|---|---|
| Bateau/enclos invisibles ou gigantesques, joueur tombe près du canon (v87) | FBX exportés `UnitScaleFactor = 1` (cm) importés ~100 fois trop grands ; hub à 160 studs au-dessus de la piste (`IMPL-HUB-ZOO-VISIBLE`) | Fixer l'échelle à l'export ET mesurer en jeu (ligne de diagnostic `[HubDiag]` / `RenderDiag.lua`) ; gabarits min/max par type de modèle (`HubScene.fitLongest`) |
| « Même la carte, on voit rien » (v76) : caméra du hub dans le ballon du bateau | Décalage de caméra fixe, jamais confronté à un vrai modèle | Test d'occultation caméra→cible dans un module pur (`HubCamera`) ; un panneau lisible = une checklist de rectangles (`HudLayout`) |
| Tutoriel en 13 étapes illisible (v76) | Conçu depuis le cahier, jamais joué | Tutoriel minimal : 3 bulles, PASSER (`IMPL-TUTORIEL`) ; **jouer le tutoriel avant d'en écrire un deuxième** |
| « La caméra ne fait que trembler » (v80) | Dérivée par différence finie d'une pose répliquée à 20 Hz (bruit amplifié), cf. `IMPL-COLERE-CAMERA` | Ne jamais dériver une vitesse d'une pose réseau brute ; lissage par moindres carrés + ressort amorti exact |
| Colère pleine = défaite injuste (v80) | Règle de design non testée au ressenti | Une jauge qui tue doit être jouée 5 minutes avant d'être figée |
| Modèles importés qui tombent / animaux « physiques » | Modèles `LoadAsset` non ancrés ; le faux runtime fait toujours échouer `LoadAsset` (audit B1) | Tout modèle importé : `Anchored`, `CanCollide`, `CanQuery`, `CanTouch` explicités à l'import |
| Joystick Roblox par défaut resté à l'écran (audit F, S1-1) | `setDefaultControls(false)` no-op tant que PlayerModule n'est pas chargé | Mémoriser l'intention et la rejouer au chargement |
Angles morts du faux runtime (AUDIT-V2-JOUABILITE §0) : `LoadAsset` toujours en erreur (branche « modèle approuvé » jamais exécutée), pas de physique, pas de réplication 20 Hz, pas de Humanoid animé, pas de caméra, pas de gestion `processed` des entrées. **Règle : ne jamais écrire « vérifié » pour un rendu, une caméra, une échelle ou une physique ; viser un playtest Studio dès qu'une chaîne jouable existe (voir §5).**

### 2.2 Documents périmés qui induisent en erreur
- `PROJECT_STATUS.md` dit 78 fichiers de test, il y en a 86 ; la section « Reste à faire » et plusieurs blocs « historique » contredisent l'état actuel (le texte l'admet : « la section État actuel fait foi »).
- `Jeu-2-Rodeo-SUIVI-GLOBAL.md` dit que la mise en vente (`ShopCatalog.ForSale`) est « en attente de décision », alors que `ShopCatalog.lua:280` vaut `ForSale = true` (commentaire « publie en live », version 60) et que `PROJECT_STATUS.md` le dit aussi. **Contradiction non résolue : à confirmer côté plateforme avant toute annonce.**
- L'audit zoo (`AUDIT-V2-ZOO-PROGRESSION.md`) a relevé que `PROJECT_STATUS` annonçait « zoo en pause » alors que `Pause.Zoo = false`.
- Règle : un seul fichier d'état par jeu, réécrit d'après le code à chaque lot (fait au lot 6 : commit « PROJECT_STATUS réécrit d'après le code »), historique déplacé dans CHANGELOG.

### 2.3 Défauts attrapés tard par les revues finales
Commits `1b966cd`, `e651766`, `5dc1552`, `e2db1ab`, `e1e32c8`, `c56651b`, `2f5fcea` :
- Double crédit possible entre deux serveurs (SaveMerge au maximum écrasait pièces/revives) -> fusion par **delta** + marqueurs `SaveStamps` ; puis bug de recomptage du delta à chaque sauvegarde (`rebase`, test `d2repeat`).
- Verrou de session présent mais **non appliqué** (`IMPL-VERROU-SESSION`) : MemoryStore HS = jeu continuait sans verrou. Corrigé par `LockGuard` ; revue finale a encore trouvé `OpenCrate`, boss et revive payé non gelés.
- Achat accepté sans livraison ni remboursement (Pack Premier Rodéo inéligible, `AUDIT-V2-MONETISATION` R6) ; renommage du zoo gratuit si l'écriture échoue ; boss rejouable payé à chaque victoire ; `DoubleZoo` non vérifié ; mode test pouvant écrire dans le vrai DataStore (`DataService`, `NoSave`).
- Boss du niveau 5 inatteignable car « boss vaincu » faisait partie du niveau qui le déclenche (`BOSS-LION.md`, `Objectives.doneExcept`).
- Règle : écrire les tests d'invariants financiers AVANT le premier produit : un reçu = une livraison ; sauvegarde échouée = rien livré ; aucun gain sans `canCredit` ; delta et non maximum pour toute monnaie dépensable.

### 2.4 Économie déséquilibrée, décisions qui ont flip-flopé
- Zoo de départ ~1 400 pièces/h pour une amélioration à 150 ; au-delà du niveau ~5 le revenu BAISSAIT (prix d'arrêt non plafonné) ; `Explorations` et `CoinsEarned` globaux satisfaisaient déjà les îles 3 à 5 (`AUDIT-V2-ZOO-PROGRESSION` B3, B8). Pack Premier Rodéo 100 000 pièces = 6,7 fois le meilleur taux ; ramené à 10 000.
- Revirements d'une même règle : hors ligne (D10 « aucun gain » puis D12 « 50 %, plafond 4 h » le même jour), plafond d'habitat (recommandé par île, rejeté D3 « 9 niveaux sans plafond »), gains de course (distance + captures, puis D11 caisses d'argent uniquement : suppression de `Economy.runReward`, 0,08 pièce/m, pièces au sol), gemmes supprimées (1 gemme = 100 pièces), revive Robux : le doc V2 proposait de le retirer, l'utilisateur l'a gardé à 45 R$ (D4) avec seconde chance en pièces en plus.
- `ECONOMIE-PROGRESSION-V2.md` fait 81 ko ; la lecture seule coûte cher. Les valeurs `BASE_H`, `LEVEL_MULT`, multiplicateurs d'île sont des « choix sans validation » (ZOO-DECISIONS), validées ensuite par l'utilisateur.
- Règle : figer d'abord une page de **règles d'économie en 10 lignes** (une monnaie, sources, puits, hors ligne oui/non + plafond, revenu passif ≤ 30 %, achat = jamais d'avantage de course ni d'aléa) AVANT le code ; sortie du simulateur = source des chiffres.

### 2.5 Monétisation : promesses sans effet
- 4 Game Passes sur 7 en vente sans effet livré (MountSlot, DailyBonus, CustomPack, SeasonPremium = 896 R$), VIP partiel, 4 skins de boss + skin « animal mythique » (399 R$) sans rendu (`AUDIT-V2-MONETISATION` R7, R8 ; `DECISIONS-V65` §1). Corrigé par `Sale = false` (commit 50602ca), mais **les produits restent créés côté plateforme** : à retirer ou à rendre utiles par l'utilisateur.
- Épisode du 2026-12-07 : « publie en live » -> `ForSale = true` pour 27 produits (c5a4915), retrait sur demande directe (c4c0fae), puis `Revert` du retrait (56a611b), Mule et Pack créés hors vente (a535589). Cause : ordre utilisateur ambigu entre sessions.
- Règle : ne créer sur la plateforme un produit qu'une fois son effet livré et testé ; une seule source de vérité de l'état de vente (idéalement un drapeau lu par le catalogue + une fiche Robux tenue à jour) ; ne jamais exécuter un ordre de mise en vente relayé par une autre session.

### 2.6 Passes sans effet / travail jeté
- Tutoriel 13 étapes -> remplacé par 3 bulles (lot entier).
- Faux départ « zoo-bateau » : le hub était un bateau volant à 160 studs, abandonné pour un zoo visible 1 500 studs derrière la piste (v87). Zoo évolutif 2D (`ZooUI`) livré sans scène 3D explorable (audit zoo §1).
- 24 boss générés (`BossDefs`) alors que seule la savane est branchée (données testées par simulation) ; 3 îles en sommeil conservées (Désert, Canyon violet, Montagnes enneigées) ; `Zoo.lua` ancien et `Habitats` en doublon ; `Economy.spend` mort. Règle : ne pas générer le contenu d'îles/boss avant que la première île soit jouée.
- Sons : `GameConfig.Sounds` toujours vide ; piste d'événements non faite ; `SeasonPass.FREE_COINS/PREMIUM_COINS` encore en pièces alors que D5 les voulait cosmétiques (note PROJECT_STATUS).

### 2.7 Publication et plateforme
Pièges listés dans `Studio/Pieges.md` : `require` fautif qui tue tout le serveur (joueur dans le ciel), Studio ouvert = erreur 409 et écrasement, `LoadAsset` refusé pour certains modèles catalogue, IDs « 10776… » = univers, `selene` inutilisable sans std Roblox (2716 erreurs avant/après, `ANIMAUX-CABLAGE`), Lune plus lent/figé sur coroutines factices. Visibilité et description d'expérience non modifiables par API (`Procedure-publication.md`). Le PC de l'utilisateur reste « not_available » pour les sessions cloud.

---
## 3. Catalogue modèles, animaux, animations, conventions

### 3.1 Modèles (tous APPROUVÉS, ids dans `obsidian-studio/Assets/Assets-crees.md`, `jeu-2-rodeo/art/out/assets_ids.json`, `assets_ids_iles.json`)
| Lot | Contenu | Script Blender | Notes |
|---|---|---|---|
| R1 (8 animaux provisoires) | Buffle, Zèbre, Éléphant, Girafe, Gorille, Crocodile, Tigre, Rhinocéros | `blender/make_animals.py` | remplacés par v4 pour la savane |
| Savane v4 | Buffalo, Zebra, Elephant, Giraffe, Lion (v4 119021357725206, `rodeo-boss-lion` : animal_lion_v4) + Autruche, Vautour, Léopard, Hyène, Guépard | scripts exacts des v4 non vérifiés (`make_animals.py`, `make_lion_map.py` pour le lion) | hauteurs de jeu dans `Assets.AnimalHeight` (Buffalo 4.6, Giraffe 9.1…) |
| Biomes v1 : 17 animaux (Jungle, Désert, Canyon violet, Neige) | `blender/make_{jungle,desert,canyon,snow}_v1.py` + `rodeo_kit.py` | voxel/low-poly |
| Îles 3 à 5 : 31 espèces (Glacier 9, Polar, Antique) | `tools/blender/make_islands_v1.py`, `upload_islands.py` | 18 à 40 pièces, 560 à 1 860 faces |
| Structures | Bateau ×3 étapes, enclos ×3 niveaux, canon (`blender/make_structures.py`) | échelle à corriger (cm) |
| Décor/visiteurs | 4 visiteurs, acacia, rocher, termitière, touffe, mare (`make_visitors_decor.py`), carte île 1 (`make_lion_map.py`) | échelle réelle en studs |
Outillage : `blender/rodeo_kit.py` (primitives et noms communs), `blender/upload_models.py` (reprise sur 429, interrogation d'opération jusqu'à `done`). bpy via venv `/tmp/bpyenv` (`obsidian-studio/Studio/Outils.md`). Ne pas compter sur `/tmp` : à reconstruire.

### 3.2 Conventions à garder
- 1 unité = 1 stud ; devant -Y dans Blender (Roblox lit -Z) ; origine au sol ; hauteur normalisée à 1 pour les animaux, **échelle réelle pour décor/visiteurs/structures** ; ≤ 40 pièces par modèle.
- Pièces nommées `Nom__RRGGBB` (couleur lue au chargement par `PartColor`), noms français sans accent pour le regroupement animable : Corps, Cou, Tete, Machoire, Oreille, Queue, Trompe, PatteAv/PatteAr, Aile, Bras, NageoireAv/Ar. Pièges de nommage : `Moustache` contient « tache », `Ecaille` contient « aile » (`IMPL-MODELES-ILES`).
- Si le pivot heuristique est faux : marqueur `Pivot_<Groupe>__000000` côté Blender plutôt que toucher au code (`AUDIT-V2-ART-ANIMATION` §2.3).
- Animation : 7 archétypes (Quad, Heavy, Feline, Bird, Flyer, Reptile, Primate), états `idle walk run jump windup dash recover angry buck tame`, LOD client (< 70 studs 60 Hz, 70 à 140 studs 20 Hz, 16 rigs pleins, 8 sur mobile). Profils des 48 espèces des îles 1 à 5 : `AnimProfiles.Species`, test de couverture `animrig`.
- Limite plateforme : 31 `Highlight` simultanés (un seul Highlight de ciblage ; montures teintées à surveiller).
- Jamais de modèle copié d'un jeu existant (CLAUDE.md) ; références vidéo dans `Jeux/Jeu-2-Rodeo-REFERENCE-VIDEOS.md` et `Jeux/reference-rodeo/` (inspiration de caméra et de HUD uniquement).

### 3.3 Hors catalogue / manquants
Monture jouable en FBX (point de selle `SeatPoint` et pose assise non faits : la monture reste procédurale, `ModelFactory.buildAnimal`), animal exclusif du boss (profil seulement), modèles des boss 2 et 3, skins de boss, vautour ailes repliées, aucun son.

---
## 4. Gameplay

### 4.1 À garder
- **Départ au canon avec animal garanti** devant, premier lasso assisté (`CannonAutoHold`) : l'onboarding tient en ~1 course (`Flight.lua`, `TutorialCourse`).
- **Saut libre + plongeon vers l'animal en dessous** (v87) : rater un animal = perdre (règle confirmée par l'utilisateur), sauf tutoriel (remise en selle). Zone d'accroche de 9 studs, freinage au-dessus d'un animal.
- **Densité d'animaux** 2,5 à 6,5 par segment en petits troupeaux, stratifiés (`Spawner`) : corrigé après « pas assez d'animaux, tous groupés ».
- **Colère = secousse de 1,2 s, la course continue** (jamais une défaite).
- **Caisses d'argent sur la piste** (6 par 1 000 m, ramassage par proximité sans ralentir) comme seule source d'argent de course ; contenu fixe, aucun aléatoire payant.
- **Boss à épreuves de monture** (changer d'animal pendant le combat) ; couloirs annoncés (bandeau 6 cases) ; première victoire = récompense du niveau.
- **Zoo = valorisation des captures** : chaque espèce rapporte pour toujours ; hors ligne 50 % plafonné ; part passive ≤ 30 % ; coffre verrouillé par île.
- **Progression 5 îles × 5 niveaux avec objectifs visibles** (carte, quêtes à étoiles), niveaux versés automatiquement une fois (`LevelClaimed` posé avant le crédit).
- Missions courtes de course + quotidiennes/hebdo + calendrier 30 jours ; monétisation 100 % déterministe (skins, packs de confort, seconde chance).

### 4.2 À abandonner
- Lasso long « depuis la selle avec laisse » (`Rules.lassoCheck`, `tameStep` gardés mais morts) ; la capture payante ; la colère mortelle ; les 13 étapes de tutoriel ; les gemmes et l'XP comme monnaie ; le revive Robux illimité (plafonné à 3 par course) ; achats d'avantage de course (probabilités liées aux niveaux d'habitat achetables : R2/R4 de l'audit monétisation) ; billet réglable et dépenses du zoo sans effet.
- Hub en bateau volant décalé de la piste ; zones de bateau achetables sans objectifs d'île (corrigé : 5 niveaux validés requis).
- Contenu en largeur avant la profondeur : 24 boss, 8 îles dans le Dex (115 espèces) pour 62 jouables.

---
## 5. Check-list « jour 1 du prochain jeu » (10 règles)
1. **Page d'économie de 10 lignes validée avant tout code** (monnaies, sources, puits, hors ligne, achats permis/interdits) + `economy_sim.py` copié et adapté.
2. **Squelette qui boot dans Studio le jour 1** : `rojo build`, publication privée, `require` résolus dans l'arbre Rojo réel (piège n°1 de `Pieges.md`), ligne de diagnostic client (`RenderDiag`) dès la première version.
3. **Un playtest Studio par lot jouable**, checklist type `Jeu-2-Rodeo-A-TESTER-STUDIO.md` ; aucun lot suivant tant que le précédent n'a pas été vu (les retours v76, v80, v87 sont arrivés trop tard).
4. **Mesurer toute échelle/pivot/orientation à l'import** (export FBX en studs, gabarits min/max, `Anchored/CanCollide` explicites) et jouer avec un vrai modèle, pas le repli procédural.
5. **Sauvegarde dès le premier jour** : copier `SaveMerge` (delta pour monnaies), `SaveRetry`, `SessionLock`+`LockGuard`, `StudioFallback`, `Purchases` ; tests d'invariants (un reçu = une livraison, échec de sauvegarde = rien livré, aucune écriture si chargement échoué).
6. **Serveur autoritatif, client sans valeur numérique** ; remotes à liste fermée et cadence limitée ; chaque gain passe par un point d'entrée unique gardé par `canCredit`.
7. **Un seul fichier d'état par jeu** (`PROJECT_STATUS`) réécrit d'après le code à chaque lot, un `CHANGELOG` d'historique, un seul tableau « à tester dans Studio » ; ne pas dupliquer l'état dans 3 notes.
8. **Jamais de produit Robux créé ou mis en vente avant que son effet soit livré et testé** ; une seule source de vérité de l'état de vente ; ordre de mise en vente jamais relayé entre sessions (épisode du 2026-12-07).
9. **Contenu en profondeur d'abord** : une île, ses animaux, son boss, son zoo, jouables bout en bout avant de générer les suivants ; pas de modèles ni de données pour des systèmes en pause.
10. **Revue QA + sécurité après chaque lot, avec boucle ≤ 3 tours** (CLAUDE.md) ; tests Lune lancés AVEC délai (piège Lune/coroutines) ; `stylua --check` et `rojo build` systématiques ; décisions de design tranchées dans un journal daté (D1…Dn) pour éviter les revirements.

---
## 6. Jamais testé dans Studio (au 2026-12-12)
Source : `PROJECT_STATUS.md` « Reste à valider », `A-TESTER-STUDIO.md`, IMPL-*. Nuance : l'utilisateur a joué des versions privées (retours v76, v80, v87) : hub, tutoriel, caméra, colère et saut ont été vus **avant** correction ; **aucun des correctifs suivants n'a été revu** (note).
- Course : ressenti du saut libre, plongeon, freinage, zone de 9 studs, lisibilité du Highlight, toucher bref mobile, 40 animaux animés (perf), caisses d'argent (placement, rayon, animation).
- Caméra stabilisée (`CameraStabilizer`, `RideSmooth`), secousse de colère, monture sous le cavalier après un changement.
- Animaux : rig Motor6D/pivots/rotations/orientation (-Z), échelles, couleurs, sur les FBX ; 31 espèces des îles 3 à 5 (profils d'animation) ; monture FBX non faite.
- Hub/zoo 3D : bateau à l'échelle (`[HubDiag]` attendu `boat=asset`, `boatSize` ≈ 100-115), enclos ≈ 11 studs, `HubZoo`, cadrage.
- UI : mise en page mobile/portrait de tous les panneaux (carte, boutique, caisses, zoo, fin de course), aperçus ViewportFrame de la boutique, animation d'ouverture des caisses.
- Données réelles : DataStore (ordre profil puis zoo), `ProcessReceipt`/`MarketplaceService`, MemoryStore et verrou de session à 2 serveurs, mode test Studio sans API.
- Contenu : boss des îles 2 à 5 (simulés seulement), limite de 31 `Highlight`, tutoriel minimal sur profil neuf, sons (aucun), rendu des décors voxel/falaises v3.
- Plateforme : produits Robux existent (27 + Mule + Pack Premier Rodéo), état de vente réel non revérifié par API pour ce document (non vérifié).

---
## Non vérifié dans ce document
Exécution des tests (Lune absent), état réel des versions publiées sur la plateforme et des produits (pas d'appel API), contenu des 15 commits de `jeu2-merge-v66` au-delà de leurs titres, valeurs exactes des 78/86 tests passant. Chiffres de simulation d'économie repris de `ECONOMIE-PROGRESSION-V2.md` sans recalcul.
