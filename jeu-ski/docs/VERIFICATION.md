# Vérification — jeu-ski (socle technique)

Commande unique : `scripts/check-game.sh jeu-ski` (outils installés par `scripts/setup-roblox-toolchain.sh` dans `~/.roblox-tools/bin`).

| Contrôle | Outil | État au 2026-12-12 |
|---|---|---|
| Format | stylua 2.x (`--features luau`), `stylua.toml` | exécuté, OK |
| Lint | selene 0.33, std `roblox_offline.yml` | exécuté, OK — limite : le dump d'API Roblox (setup.rbxcdn.com) est bloqué par le réseau du conteneur ; le std hors-ligne vérifie variables indéfinies/inutilisées, API dépréciées (wait/spawn/delay), mais **pas** les membres des classes Roblox |
| Build | rojo 7.7.1, `default.project.json` | exécuté, OK |
| Tests logiques | lune 0.11.2, `tests/*.luau` | exécutés, tous verts (voir détail ci-dessous) |
| Résolution des `require` dans l'arbre Rojo, valeurs économiques en dur, API dépréciées, séparation client/serveur | `tests/static.luau` | exécuté, OK |
| Perf CPU | `tests/perf.luau` → `docs/PERF.md` | exécuté |

Suites : `playerdata` (verrou, réessais, déconnexion brutale, zombie, doubles écritures, migration, fermeture…), `economy` (plafonds, idempotence, dépenses atomiques…), `qa_extra` (QA indépendante), `remotes`, `anti_exploit`, `config` (rien en vente, pas de pay-to-win, prix dans les paliers), `static`, `perf`.

Tests de mutation faits à la main : retirer le contrôle de verrou à la sauvegarde, le blocage des modifications pendant la libération, la boucle de fusion des écritures, un `require` ou ajouter une valeur en dur → les suites échouent comme attendu.

NON TESTÉ (Studio / serveur live requis) : colle Roblox (`init.luau` des services, `Main.server.luau`, `PerfReporter.client.luau`), vrai DataStore (latence, budgets, UpdateAsync concurrent entre serveurs réels), réplication/propriété réseau pour l'anti-triche, kicks et messages localisés, BindToClose réel, perf à 40-100 joueurs.

## État de l'intégration (claude/ski-integration 7ca37fe, 2026-12-17)
`scripts/check-game.sh jeu-ski` : vert, 113 contrôles (stylua, selene, rojo build, suites Lune). Build figé actuel : `build/SkiSnowBattle_34eeb81.rbxl`.
Démarrage à froid (`tests/cold_start.luau`) : les 15 services de Main démarrent avec leur vrai code ; 8 joueurs entrent, agissent puis partent sans laisser d'état.

**Publiée :** version 4 de la place 89525919353800 (2026-12-17), code `claude/ski-integration` 3e5342c3, build `SkiSnowBattle_b965167.rbxl` (identique au rojo build, retiré de build/ depuis : récupérable dans l'historique git). Expérience PRIVÉE ; produits en vente. Publication faite par Pilotage sur ordre de l'utilisateur.

**Ménage (2026-12-17)** : branches « nettoyage » des 7 sessions fusionnées ; check-game vert après chacune, cold_start 21/21. Corrigé à l'intégration : Live.wrapMultiplier perdait le joueur (tous les versements auraient échoué).

### Passe de finition (claude/ski-finition-robustesse, 2026-12-17)
`scripts/check-game.sh jeu-ski` vert (exit 0) avant et après ; 119 contrôles après (suites ajoutées : lift_remotes, board_resilience, purchase_authority).
| Point | État | Preuve |
|---|---|---|
| Tempête : phase `warning` et `validate` | corrigé | `stormPhaseAt` suit l'annonce même si le préavis dépasse l'étape précédente ; `validate` refuse un préavis plus long que l'étape précédente ; les 2 `H.known` sont des tests (`ambience_qa`) |
| Défauts bas d'ambiance | liste périmée corrigée dans `AMBIANCE-STUDIO.md` ; le reste est visuel (Studio) | relecture du code |
| Remotes de LiftService | corrigé : aucune remote créée ni connectée par le service, envois par `RemoteRouter.fire`, `LiftCancel` par `RemoteRouter.on` ; `fire` avant `init` ignoré sans erreur | `tests/lift_remotes.luau`, `lift_ux`, `lift_antiexploit` |
| Verrou de session | corrigé : `lockTtl` 60 s (180 avant) + battement de cœur 15 s sans réécriture des données ; reprise après crash en 60 à 65 s ; aucune double écriture (contrôle de session à chaque écriture et battement) | `tests/playerdata.luau` (crash/reconnexion, zombie, écriture entrelacée, panne courte, budget, mutation : sans battement 2 tests échouent) |
| `TOO_LARGE` | accepté : journal et `recentTx` sont déjà bornés, aucune section ne peut approcher 4 Mo en jeu ; pas de troncature automatique (risque de perte de données plus grand que le bénéfice) | relecture |
| Classements OrderedDataStore, course hebdomadaire | corrigé : écritures asynchrones en file bornée, budgets, lectures dédoublonnées, attente après échec, repli local, vidage à la fermeture ; un DataStore en panne ne bloque plus la fin de course (avant : jusqu'à ~21 s par coureur) ; revue indépendante : écriture en vol marquée (pas de double passe au vidage), retrait par identité, budget épuisé = report sans essai consommé, victoires de bataille au plus une fois (pas de rejeu après erreur), heartbeat concurrent d'une libération ignoré, tableaux lus purgés, bandeau d'attente de remontée effacé au respawn | `tests/board_resilience.luau`, `live`, `boards`, `controllers` |
| Pack déjà possédé acheté par script local | accepté et documenté (`BOUTIQUE.md`) ; vérifié : aucun code client ne référence MarketplaceService ni n'attribue ; un seul `ProcessReceipt` | `tests/purchase_authority.luau` |
| Revue transversale | `VipLounge` passe par RemoteRouter et sa boucle est isolée par `pcall` ; boucles Lifts (par remontée et par passager), Événements, Descente, Analytique isolées ; R6 : repli de soudure des skis, animation de glisse ignorée (joints R15 absents) | tests statiques et cold_start (21/21) |

### Reste (Studio ou décision)
| Sév. | Point | Suivi |
|---|---|---|
| faible | Chute freestyle déclarée par le client, délai de paie propre à chaque serveur, fenêtre de remontée large, historique de passe avant confirmation | routé, inchangé |
| faible | Battements de verrou : horloge murale `os.time` comparée entre serveurs (décalage supposé inférieur à quelques secondes, marge : 60 s de TTL pour 15 s de battement) | à observer en production |
| faible | Fondus audio/givre par paliers, `render()` d'ambiance sans diff, rayon de brume sans filtre CanCollide | Studio |
| moyen | Forêt locale au client : coût client non mesuré | MicroProfiler en Studio |
| moyen | Mobile et manette, R6 réel, 8 joueurs réels, DataStore réel (budgets UpdateAsync avec battements : 4 par minute et par joueur), classements réels, achats réels | Studio, voir `CHECKLIST-TEST-STUDIO.md` |

Écran d'achat livré par Interface (PromptPurchase, SaveOutfit, ApplyOutfit, PurchaseHistory appelés côté client).
Fusion finale (2026-12-17) : Économie 7751433f, Boutique 68cdcdc0, Compétitions dfc54837, Glisse a5bf9ab3, Ambiances f02d8e41, Interface 4af7ba0c, Montagne 275c43ae. Un seul ForestPlan, aucune remote en double ; 40 clés LocaleUI dupliquées par les fusions retirées (dernière définition gardée) + test anti-doublon.
Corrigés après l'audit de sécurité : vol au-dessus de la carte en glisse (M4, sol exigé), jobId Studio partagé (F3) ; classements (M6, M7 : Compétitions c147ae24) ; Boutique 235c60d1 : achat en attente unique (M1), fin de saison (M2), prix réel via GetProductInfo (M3), F4, F5 ; Glisse : descente payée seulement avec canEnterTrack (M5) ; Montagne : désynchronisation de remontée à 3 échantillons (F7).
Corrigés pendant la revue transversale : remontées arrêtées après la 1re arrivée (C1), piste d'essai et SpawnLocation en production (C2), apparition avant le monde (CharacterSpawn), particules mobiles, pcall de MountainBootstrap, swapAll ciblé, lampadaires (Montagne), GamePassCore.gone (Boutique).

**Finition du monde (2026-12-17, claude/ski-finition-monde)** : panneaux et piquets en modèles Blender, skieurs PNJ, passagers, avalanche de signalisation, piétons, revue des 18 pistes ; `check-game` vert, tests Lune `world_signs`, `npc_skiers`, `avalanche`, `pedestrians`, `world_review`. Rien de tout cela n'a tourné dans Studio.

### Non testé dans Studio
Tout le jeu : rien n'a tourné dans le moteur Roblox. En priorité :
- chargement des modèles (LoadAsset, propriété du créateur) ;
- physique client (PositionCorrected, sorties de remontée) ;
- DataStore avec l'accès API activé ;
- achats réels (produits en vente) ;
- performances mobiles (éclairage Future, streaming, forêt) ;
- réglage visuel des ambiances.

### Finition VIP (2026-12-17, claude/ski-finition-vip)
Sous Lune : `tests/vip_colors_e2e.luau` (passe / sans passe / achat non confirmé / remboursement détecté sans reconnexion / spam / persistance par tenue / réponse API périmée), `tests/colors.luau` (preuves de chaque promesse du passe), `tests/avatar_look.luau` (fixations, bottes R6, budget par groupes, traînée), `tests/trail_kit.luau` (plafond de particules, valeurs hostiles), `tests/avatar_contract.luau` (attributs serveur/client de la traînée). Non testé : tout rendu dans Studio (fixations, bottes R6, traînée, section Couleurs, salon VIP), délai réel de `UserOwnsGamePassAsync` après remboursement.

### Emotes (2026-12-17, claude/ski-emotes)
Sous Lune : `tests/emotes.luau` (24 : config et remote, un seul écrivain des attributs et un seul gestionnaire, règles pures (slot, possession, équipement dans CE slot, états, cooldown, hystérésis), animations (poses finies et bornées, identité au départ et à la fin, continuité à 60 Hz, salto = un tour, ange des neiges couché), noyau serveur sur faux environnement (cooldown par joueur, refus sans effet de bord, fin par durée ou mouvement, respawn et départ sans fuite, 1000 demandes en rafale, journal borné), modèle d'interface, placement du bouton et de la barre à 800×360, 390×844, 1280×720, 1920×1080 (insets 100/124/160, tactile 56 px et clavier), clés de langue) et `tests/emotes_arbre.luau` (4 : scripts du bon type, require résolus dans l'arbre Rojo, classes, enums, propriétés dans la base de réflexion de Lune, remote déclarée) ; `cold_start` démarre le service Emotes avec les autres. `check-game` : 120 contrôles verts.
NON vérifié (Studio requis) : signes des articulations R15 et R6, position de la tasse, lecture réelle de l'Humanoid (`GetState`, `SeatPart`), réplication des attributs, ordre d'écriture `PreSimulation` face à l'Animator, perception de l'interruption, placement réel du bouton face aux vraies cartes du HUD (les cartes sont estimées), mobile et manette.


### Récompense de rang de la course hebdomadaire (2026-12-17, claude/ski-rang-hebdo)
`scripts/check-game.sh jeu-ski` vert (exit 0) avant et après (résultat final en fin de session). Sous Lune : `tests/live.luau` (34, dont 15 nouveaux : étiquette ISO 8601, config sans pay-to-win, paliers, archivage au changement de semaine, états settling / ready, profils altérés et bornes, classement confirmé seulement après une vraie lecture, top 1 / top 3 / top 10 / participation avec txId, rangs pas définitifs, sans participation, classement illisible sans repli local, classement lisible mais vide, joueur absent plusieurs semaines, joueur non chargé et réentrée, échec de versement / d'objet / d'inventaire avec rang figé, vue en lecture seule, budget < 40 %), `tests/ui_achievements_live.luau` (28 : forme reçue, charge hostile, réponse de réclamation, lignes par état, rectangles 6 langues x 5 états x 5 largeurs x 2 échelles, longueurs de textes). Mutations faites à la main : retirer le contrôle de confirmation du classement et retirer le verrou `busy` font échouer respectivement la suite « classement illisible » et la suite « réentrée ». `tools/simulate_economy.luau` section 7 : part hors activité principale 36,9 % (novice, rang = participation) à 37,3 % (top 1 chaque semaine), seuil 40 %.
NON vérifié (Studio requis) : lecture réelle de l'`OrderedDataStore` du palmarès d'une semaine passée (délai, budget, plus de 100 coureurs), `Boutique.Inventory.grant` réel, rendu de la carte (largeurs réelles, TextScaled, manette), changement de semaine réel (lundi 00:00 UTC), fermeture de serveurs pendant la fenêtre `settleSeconds`.

### Performance client (2026-12-18, claude/ski-perf-client)
`scripts/check-game.sh jeu-ski` : 130 contrôles verts avant ; après le lot, 131 (nouveau `tests/perf_client.luau`, 24 tests : plafonds et LOD par qualité, pire cas de triangles, registre de libération des blocs, planificateur à budget ms (fausse horloge), adaptation automatique simulée (warmup, p10, hystérésis, anti-oscillation sur 1 h, réglage joueur), sonde et format `[PerfSys]`, PerfDebug jamais actif par défaut, pas de préchargement de masse, signalisation ≥ 150 studs). `tests/forest.luau` mis à jour (deux marqueurs de source), `tools/perf_forest_estimate.luau` donne l'estimation avant / après.
NON vérifié (Studio requis) : fps réels (p50 ≥ 30 visé au défaut, ≥ 45 en qualité basse), mémoire après 3 et 10 min, coût réel de `Clone` + `ScaleTo` par arbre, effet visuel de `RenderFidelity = Performance`, pop LOD0 → LOD1 à 80-150 studs, fréquence de reconstruction des blocs en roulant, toast d'adaptation, mémoire graphique.

### Audit du monde (2026-12-18, claude/ski-audit-monde)
Problème : monde vide vu en Studio (neige, montagnes, quelques piquets, un portique). Aucun log ne disait ce qui avait été construit.
**Livré** : `Shared/WorldAudit` (logique PURE : catégories, seuils « trouvé N / attendu ≥ M », causes probables, résumé « [Monde] OK » / « [Monde] INCOMPLET : liste », calendrier 45 s puis 120 s, 5 passes, attendus calculés depuis Config/Tracks, Village, Lifts, Arenas, FreestyleZones, WorldLife, SignPlan, ParkPlan et DepartureBoards.plan) ; service serveur `ServerScriptService/WorldAudit` (désactivable par l'attribut Workspace `WorldAudit` = false) ; `World/WorldAuditClient` pour le local (forêt, piquets, PNJ, porteurs, modèles de décor, traînées).
**Chaîne de construction durcie** : `MountainBootstrap` isole chaque étape (`stage`), journalise `[Monde] étape « … » en échec` et publie `Workspace.WorldStages`, `TerrainBlocks`, `AllowDevContent` (publié AVANT la construction : la forêt cliente n'attend plus 30 s) ; un module cassé ne coûte plus que son étape (le village se construit même si le terrain échoue) ; `swapAll`, le chargeur de modèles et le démarrage du chargement n'avalent plus leurs erreurs. `CharacterSpawn` : hook `afterLoad` + `Placement` (replace au village un personnage apparu hors du plateau ou sous le plateau, par `AntiExploit.reposition` raison `spawn`) et reprise tardive si le joueur est apparu avant `TerrainReady`. `LiftService` : abri de repli visible (4 poteaux, toit rouge, neige) sur chaque gare sans modèle Blender (une gare n'était qu'une dalle de 14 studs). `DecorSwap` masque aussi les pièces enfants du repère remplacé.
**Constats de l'audit statique** (ce qui peut échouer en silence) : voir la liste dans le message de livraison à Pilotage. Hors périmètre, relevé : `Competitions/init.luau:106` utilise `RunService:IsStudio()` pour inclure les pistes de dev (piste d'essai) dans la config des compétitions seulement ; le monde, lui, dépend de l'attribut `DevTracks`.
**Tests** : `tests/world_audit.luau` (11 : calendrier, format des lignes, attendus lus dans la config réelle — 18 pistes, bâtiments, gares, pylônes, câbles, arènes —, monde complet = OK, village vide = INCOMPLET avec cause, modèles absents = manque souple, cause dédiée pour chaque catégorie, forêt vide / plafond / désactivée, noms de modèles manquants, apparition au village, contrats statiques des services).
NON vérifié (Studio requis) : tout ce qui touche au moteur : comptage réel des instances, `Terrain:ReadVoxels`, rendu des abris de gare, `Placement` face à une vraie SpawnLocation, ordre de démarrage réel entre MountainBootstrap, LiftService et les clients, `InsertService:LoadAsset` en Studio.

### Animations par clips (2026-12-18, claude/ski-animations)
Base : 132 contrôles verts (`claude/ski-jeu3`). Ajout : `tests/animkit.luau` (30 tests : + signes d'axes par FK, `AnimTakeover`, `FootLogic`) ; `tests/emotes.luau` +1 (clip par emote, champ `clip` autorisé).
**Exécuté** : `lune run tests/animkit` (57 clips : durée, quaternions unitaires, continuité à 120 Hz < 12° par pas, fermeture des boucles < 1,5°, drapeaux additif/partiel ; mélange, masque, additif, miroir, double miroir,
événements y compris au bouclage ; contrôleur : fondu sans saut, paramètres lissés/bornés, arbre 1D, surcouche, clip manquant ; graphe d'états de glisse ; LOD, plafonds par qualité, budget ; coût du moteur ≈ 0,006-0,009 ms
par personnage sous Lune ; reconstruction de pose sur 5 clips × 4 images × 6 pièces < 0,01 stud contre les données d'or Python), `build.py --verify` (export → FK : 0,0059 stud au pire ; armature Blender = FK : 0 stud),
planches de contact par famille lues à l'œil (`assets/animations/apercu/planche_*.png`, 0,9 Mo), `stylua`, `selene` (0 erreur), `check-game.sh jeu-ski`.
**Analysé seulement** : signes des axes (dérivés des conventions Roblox, jamais vus dans Studio), intégration `GlisseAnimator`, `EmoteController`, `NpcSkiers`, `Pedestrians`, `AnimBinding`, `AnimDoll`, `AnimActor`, `FootAnim`, intégrations `RaceScenery` / `BattleClient` / `ProductsScreen` (aperçu).
**NON vérifié (Studio requis)** : tout rendu Motor6D, conflit avec `Animate` / l'Animator, glissement des pieds, coût réel par image, mémoire des 15 pièces par figurant, lisibilité à la distance de jeu.

### Exécution réelle (2026-12-23, claude/ski-execution-reelle)
Problème : jeu écrit et testé sous Lune avec des faux moteurs permissifs ; erreurs d'exécution découvertes seulement en Studio. Détail : `docs/EXECUTION-REELLE.md`.

| Contrôle | État | Résultat |
|---|---|---|
| `python3 tools/api_check.py` (API Roblox contre le dump officiel 0.751) | Exécuté | 346 fichiers, 620 enums, 225 `Instance.new`, 3 834 appels de méthode, 2 551 accès typés : 0 erreur, 4 alertes de dépréciation, 3 exceptions justifiées |
| `lune run tests/api_static.luau` | Exécuté | 4 réussis, dont la détection sur un fichier volontairement faux |
| `lune run tests/execution_reelle.luau` (émulateur, scénario complet) | Exécuté | 4 réussis ; 0 erreur de script sur environ 270 s simulées, 0 problème sur 41 étapes |
| `bash tools/emu_replay.sh 60c36ff^` (révision du premier test Studio) | Exécuté | échoue comme attendu : joueur en (0, 404, 30) à 4 832 studs du village, aucun rapport `[Monde]`, 0 piquet |
| `bash scripts/check-game.sh jeu-ski` | Exécuté | exit 0, 135 contrôles `[OK]` (133 avant, plus `api_static` et `execution_reelle`) |
| Arbre de l'émulateur comparé à `rojo sourcemap` | Exécuté | 442 nœuds identiques (classe et chemin) |
| Tout ce qui précède dans Roblox Studio | NON testé | section 18 de `docs/CHECKLIST-TEST-STUDIO.md` |

Corrections : `SignBuilder.makeTrail` (argument manquant, 18 pistes sans panneaux), `ForestClient` (faux « INCOMPLET : forêt locale »), `MapScreen` (bouton retour), `GlisseServer` (`RequestGoToStart`, tables au lieu de Vector3).
### Ressenti de glisse, lot 1 : banc et réglage (2026-12-23, claude/ski-ressenti)
Base : 133 contrôles verts. Ajout : `tests/glisse_ressenti.luau` (27 règles), `tools/banc_ressenti.luau`, `tools/lib/feel_bench.luau`, `tools/lib/feel_baseline.luau`, `tools/plot_ressenti.py`.
**Exécuté** : `bash scripts/check-game.sh jeu-ski` (135 [OK], 0 [ECHEC]), `python3 tools/api_check.py` (0 erreur), banc complet origine + actuel (18 pistes, 2 disciplines, 6 pilotes, jusqu'à 10 graines), 19 courbes PNG.
Bancs de triche et tests serveur inchangés et verts (`glisse_securite` 129, `glisse_freestyle` 123, `glisse_descente` 56, `anti_exploit`, `qa_descent`, `qa_freestyle`, `track_times`).
**Analysé seulement** : effet des nouveaux réglages sur le client réel (`GlisseClient`, `Controls`) : mêmes modules purs, non exécutés dans Roblox.
**NON vérifié (Studio requis)** : toute sensation (voir `docs/RESSENTI_GLISSE.md`), arbres et rochers (absents du banc), tactile réel.

### Ressenti de glisse, lot 2 : caméra (2026-12-23, claude/ski-ressenti)
Ajout : `tests/glisse_camera.luau` (14 règles), `tools/banc_camera.luau`, `tools/lib/camera_bench.luau`, `tools/lib/camera_baseline.luau` (ancienne caméra figée pour la comparaison).
**Exécuté** : banc caméra (18 pistes × 3 pilotes × 4 caméras), tests, 3 mutations (plancher dur retiré, anticipation nulle, retour de saut brutal : chacune fait échouer au moins une règle), `api_check.py` (0 erreur), `check-game.sh`.
**Analysé seulement** : `CameraSystem` (rayons verticaux, `Workspace:Spherecast`, mémorisation des obstacles fins, fondu d'entrée par `CFrame:Lerp`) : jamais exécuté dans Roblox.
**NON vérifié (Studio requis)** : comportement en forêt et près des bâtiments, relief en voxels, mal des transports, coût des lancers sur mobile, sortie de glisse.

### Ressenti de glisse, correctifs des revues du lot 1 (2026-12-23, claude/ski-ressenti)
Revue QA : 3 défauts moyens de freinage corrigés (`skidSteerCut`, `skidLongDecel`, `skidFullAt`, arrêt tenu plein dès frein 0,75), `tests/glisse_ressenti_edges.luau` (19 règles). Revue sécurité : aucun défaut critique ou élevé ; marge des planchers de temps rétablie par le recalage de l'or sur 17 pistes (`tools/recalibrate_times.luau`).
**Exécuté** : `check-game.sh jeu-ski` vert, `api_check.py` 0 erreur, bancs ressenti et caméra régénérés.
**NON vérifié (Studio requis)** : limite verticale de l'anti-triche sur les tremplins à ~119 studs/s (relevé F2 de la revue), sensation du freinage.

### Ressenti de glisse, correctifs de la revue QA du lot 2 (2026-12-23, claude/ski-ressenti)
Revue : 0 critique, 2 élevés, 4 moyens, 7 faibles. Corrigés : confort plus brusque verticalement (E1), toit pris pour du sol (E2), amortissement vertical saturé en descente rapide (M1, tendance verticale), travelling après téléportation (M2, `enterCutDistance`), bascule en marche arrière (M3), mur masqué par des pièces fines (M4), réécritures du filtre (F1), vrille sur place (F2). Restent en `H.known` : falaise verticale sous la caméra, mur à moins de 3,8 studs.
**Exécuté** : `tests/glisse_camera_edges.luau` (33 règles + 2 défauts connus, dont 6 sur le vrai `CameraSystem` avec Workspace factice), 12 mutations de `GlisseCameraMath` toutes détectées (revue), banc caméra relancé.
**NON vérifié (Studio requis)** : tout le comportement réel de `Workspace:Spherecast`/`Raycast`, village, forêt (arbres non interrogeables : la caméra les traverse).

### Ressenti de glisse, lot 3 : liaison animation-physique et retours sensoriels (2026-12-23, claude/ski-ressenti)
Fondus entre systèmes (`AnimHandoff`), inclinaison et carre pilotées par la physique, skis posés par cinématique inverse, lèvre, réception, chute (`GlisseAnimLink`, `AnimIK`), retours sensoriels et budget (`GlisseFeedback`, `PerfBudget.Glisse`). Détail et chiffres : `docs/RESSENTI_GLISSE.md`, lot 3.
**Exécuté** (tours 2 et 3 compris) : `tests/anim_handoff.luau` (7 règles, priorité fixe), `tests/glisse_anim_liaison.luau` (18), `tests/glisse_anim_edges.luau` (33 ; les défauts connus des revues sont corrigés et repassés en tests, plus aucun H.known « ski-ressenti » sur le lot 3), `tests/glisse_anim_sol.luau` (10, 18 pistes × 2 pilotes × 2 disciplines, dont pas d'articulation ≤ 45° et part de fausses annonces de lèvre ≤ 35 %), `tests/glisse_feedback.luau` (6, 18 pistes), `tests/glisse_anim_validateur.luau` (18 : CFrame de la racine composée par le code du client, exacte depuis le tour 3, relue par `FreestyleValidator` ; 0 rejet pour l'honnête, 120 rotations de 90 à 720° sans aucun écart de score, mêmes rejets qu'avant pour les tricheurs) ; `tools/banc_anim.luau` avec des rayons à portée limitée comme en jeu (ski : pénétration max 2,42 → 0,20 stud, images en défaut 98,69 % → 0,08 %, pas d'articulation max 35,1°, 0 image au-delà de 45° ; snowboard : 99,69 % → 0,00 %, pas max 30,0° ; le banc passe par `GlisseRootPose.compose` et `GlisseAnimLink.body`, comme le client) ; `tests/glisse_client_start.luau` (21, dont personnage sans Motor6D Root) : vrai client sur moteur factice avec un R15 factice (15 Motor6D), faux émetteurs, faux sons, faux `HapticService` : écriture des Motor6D par la liaison, un seul écrivain par image et reprise par l'autre système, vibration (envoi, cadence, arrêt, dernière entrée, accessibilité), débit des gerbes et boucles sonores sous le budget, budget relu au changement de qualité ; `check-game.sh jeu-ski` ; `api_check.py`.
Mutations du tour 3 (3 détectées) : filtre remis dans la racine, bascule visuelle retirée, bascule non écrite dans l'articulation Root. Mutations de câblage rejouées à la main au tour 2 (10 détectées) : plafond de débit neutralisé, compteur d'images figé, `setMotors` retiré, `_applyLink` retiré, arbitrage retiré d'`AnimBinding`, budget non relu, dernière entrée ignorée, plafond de boucles retiré, roulis de la racine retiré, `gy == nil` → `gy = 0`. Non détectée car sans effet observable : `stopHaptics` retiré de `unmountRide` seul (la sortie anticipée de la boucle d'image arrête les moteurs dans la même image ; les deux retirés ensemble : détecté).
**Analysé seulement** : les Motor6D, émetteurs, sons et moteurs de manette sont factices ; le lecteur de sol `GlisseGround.newProbe` est exécuté contre un `Workspace:Raycast` factice (pente plane). Aucune exécution avec un vrai rig ni un vrai terrain.
**NON vérifié (Studio requis)** : tout le rendu (pose des skis sur le terrain en voxels, fondus, chute, anticipation), avatars hors échelle par défaut, vibration sur une vraie manette, coût des rayons sur mobile, autres joueurs à plusieurs. Vibration sur téléphone : non faite.

### Émulateur étendu (2026-12-26)
20 campagnes jouées par les vrais scripts (`docs/EXECUTION-REELLE.md`, sections 3 et 4 : liste des scénarios et des défauts trouvés puis corrigés), dont `remontees`, `vie` et `peripheriques`. Deux contre-revues indépendantes (sécurité / économie, glisse / client) ; leurs défauts élevés et moyens sont corrigés avec un test chacun, sauf la berme au bord gauche de « Retour au Village » (gardée, hors axe).
**Exécuté** : contrôle complet et `tools/emu_long.sh` sur l'état publié (résultats : message du commit de build).
**NON vérifié (Studio requis)** : image, fluidité, sensation ; le comportement réel des reçus Roblox entre deux serveurs ; voir « Test court » de la checklist.

### Phase finale (2026-12-28)
Quatre audits (nouveau joueur, fluidité, économie, textes), quatre lots de corrections, deux contre-revues indépendantes : 0 défaut critique ou élevé restant. Parcours du débutant rejouable (`tools/emu/campaigns/debut.luau`), objectifs faisables seul vérifiés sur 60 jours (`tests/solo_objectives.luau`), rendu client compté avant / après (`tests/perf_rendu.luau`, `docs/PERF.md`).
**Exécuté** : 158 contrôles sur l'état publié ; 21 campagnes sur l'état réuni (166 OK, 1 KO corrigé), puis 8 campagnes rejouées sur l'état publié (r6, debut, peripheriques, remontees, pistes_1, decor, saison, vie : 65 OK).
**Accepté** : première baisse automatique du décor (3 vers 2) = environ deux tiers des arbres en moins (corrigé le 2026-12-29 : palier allégé) ; défi du jour bleu hors de portée sous le niveau 5 ; missions hebdomadaires renouvelées une fois à la bascule jeudi vers lundi.
**NON vérifié (Studio requis)** : images par seconde, rendu, sensation.

### Vrais serveurs Roblox (2026-12-29)
Version 31, code b965167. Exécuté sur de vrais serveurs Roblox (Open Cloud) : chargement des 90 modèles, construction du monde entier, relief des 18 pistes, trajets à pied, 334 modules, squelettes R15 et R6, 35 sons ; détail et défauts corrigés : `docs/EXECUTION-REELLE.md` §0. Exécuté dans le conteneur : 159 contrôles, 21 campagnes d'émulation (peripheriques, decor, remontees, debut, pistes_1 et vie rejouées sur l'état final). Non testé : image, fluidité, physique et glisse réelles, rendu des animations (Studio).

### Version 42 (2026-12-29, privée, code 2834dfa)
**Exécuté** : 164 contrôles sur l'état publié. Émulation : 22 campagnes sur c481747a (168 scénarios OK, 4 KO), puis pistes_2, freestyle, r6, endurance et multi rejouées sur l'état publié (33 OK, 2 KO). Vrai serveur, version 41 enregistrée (avant le déplacement de `box2`) : 340 modules, monde en 12,7 s, trajets à pied tous trouvés.
**KO restants, intermittents** : `freestyle/libre2` et `r6/figures`. Le pilote simulé zigzague à grande vitesse et manque parfois les tremplins ; les mêmes scénarios passent sur d'autres essais du même code (freestyle : 4 sur 4 lors de la comparaison de hauteur). Cause exacte du zigzag non établie. À juger en Studio : prendre les trois tremplins du Park avec une saisie.
**Corrigé grâce à ces campagnes** : neige dans la gare haute de la télécabine ; premier tremplin du Park sous le seuil de notation ; boîte `box2` percutée de face après le troisième tremplin.
**NON vérifié (Studio requis)** : image, images par seconde, coût des branches transparentes sur mobile, glisse, animations.

### Version 63 (2026-12-30, privée, code 34eeb81)
**Exécuté** : 179 contrôles ; 25 campagnes, 191 scénarios OK, 0 KO (course, debut et premiers_pas rejouées sur l'état final) ; vrai serveur, version 63 : 18 pistes sans trou, 39 trajets à pied, 353 modules sans erreur.
**Changé depuis la 55** : audit mesuré du premier quart d'heure, 11 constats corrigés (missions perdues à minuit, pastille, faux échecs, licences annoncées, objectif après le tutoriel, bataille à 1-3 joueurs, touches au snowpark, premier achat, leçons, distances, rafale de messages) ; une seule carte en fin de course ; patineurs, rochers et filets du freeride, lac gelé, scènes des lieux à découvrir, fontaine gelée.
**Relecture sécurité** : environ 6 100 versements simulés (deux serveurs, pannes, retour à l'ancienne version), aucun double, aucune perte ; 3 défauts faibles corrigés.
**Émulateur corrigé** : arrivée et départ des autres joueurs chez le client ; modèles `Persistent` posés après coup (portes de chrono).
**Tests modifiés** : `onboarding` et la campagne `debut` laissent aux leçons le temps de s'afficher ; `perf_mobile` garde le meilleur de deux chronométrages.
**NON vérifié (Studio requis)** : image, images par seconde, glisse, animations, bataille à plusieurs vrais joueurs, manette et téléphone réels.

### Version 55 (2026-12-30, privée, code 9186a5f)
**Exécuté** : 173 contrôles ; 24 campagnes, 186 scénarios OK, 0 KO ; vrai serveur, version 55 : 18 pistes sans trou, 38 trajets à pied, 346 modules sans erreur, congères, pieds du mobilier et bosses mesurés.
**Changé depuis la 45** : 12 défauts d'écrans (dont le snowboard inaccessible au téléphone), carte du tutoriel sur téléphone couché, congères, patinoire, champ de bosses, mobilier posé sur la neige, panneaux de limite réduits, caméra confort, décor allégé en qualité 1 et 2.
**Tests modifiés** : `glisse_ressenti` (équité jugée sur 8 descentes sur la piste à bosses, un tirage isolé varie de ± 1 s) et `signs` (rappel de limite tous les 300 studs, choix voulu).
**Calculé, non mesuré** : triangles autour du joueur −31 à −47 % en qualité 1 et 2 (`tools/perf_village_estimate.luau`). Aucune image par seconde relevée.
**NON vérifié (Studio requis)** : image, images par seconde, glisse, animations, bataille à plusieurs vrais joueurs, manette et téléphone réels.

### Version 45 (2026-12-29, privée, code 34fc065)
**Exécuté** : 168 contrôles ; 23 campagnes, 179 scénarios OK, 0 KO ; vrai serveur : monde, trajets à pied, modules (version 45), pose de la gare haute et des murs d'arène (version 45 enregistrée).
**Corrigé depuis la 43** : deux audits indépendants, 23 défauts (commandes perdues, manette, tactile, éclairage de nuit, fin et abandon de course et de bataille, classements, slalom, freestyle, touche aux jambes, équipes), camps fantômes du roi de la montagne, plaques de roche en T.
**NON vérifié (Studio requis)** : image, images par seconde, glisse, animations, bataille à plusieurs vrais joueurs, manette et téléphone réels.

### Version 43 (2026-12-29, privée, code 2a20c7a)
**Exécuté** : 164 contrôles sur l'état publié ; 22 campagnes, 172 scénarios OK, 0 KO, sur le code eed68c4c (seuls des identifiants d'images et de ciels ont changé ensuite dans `src/`). Vrai serveur, version 43 : monde construit, trajets à pied, modules et arbres relevés.
**NON vérifié (Studio requis)** : image, images par seconde, glisse, animations, alignement du soleil avec le ciel.

### Saut tardif (2026-12-29)
**Cause établie des KO intermittents `freestyle/libre2` et `r6/figures`** : la physique déclare l'envol naturel 0,12 s avant la lèvre (`world.liftLookahead`). Un saut chargé relâché pile sur la lèvre arrivait donc « en l'air » et était effacé. À 81 studs/s, le skieur restait à 0,3 stud du sol au lieu de décoller. Un vrai joueur rapide avait le même défaut.
**Correctif** : `world.lateJumpTime` = 0,2 s, une fois par envol naturel, jamais après un saut ou un rail (`GlissePhysics.airStep`). Deuxième tremplin du Park à 4,5 studs (à 4,0, un vol propre était mesuré à 0,667 s, sous le seuil de 0,68 s). Le pilote de l'émulateur regarde plus loin quand il va vite.
**Tests** : `glisse_freestyle` (saut tardif, trop tardif, pas de double saut, accepté par le serveur, ski et planche) ; `freestyle` et `r6` verts sur 8 essais consécutifs.

### Changements du moteur Roblox (2026-12-29, publié en version 42)
Prix régionaux lus côté client et garde serveur adaptée, `TextChatService`, contrôles de marche résolus une fois hors de la physique (`Glisse/PlayerControls`), zone de destination chargée avant chaque téléportation de compétition et d'apparition (`Competitions/Teleport`, au plus 3 s, sans bloquer la manche), verrou souris coupé (Maj = figure), budgets DataStore par les nouveaux types (`DataStoreBudget`), vibration du téléphone (`HapticEffect`). `PlayerScriptsUseInputActionSystem` et `UseFixedSimulation` = Disabled.
**Choix** : `StreamingIntegrityMode` reste à sa valeur par défaut. À 125 studs/s, les 256 studs garantis représentent 2 s d'avance : un réseau mobile lent suffirait à déclencher une pause en pleine descente, chrono serveur en marche. Le chargement préalable couvre le vrai cas à risque (téléportation).
**Tests** : `tests/moteur_2026.luau`, compléments dans `controllers`, `freestyle`, `glisse_client_start`, `boutique_ui`, `receipts`, `purchase_authority`.
**NON vérifié (Studio ou appareil requis)** : prix régional réel d'un compte, vibration d'un vrai téléphone, durée réelle de `RequestStreamAroundAsync`, valeurs réelles des nouveaux budgets.
### Accès à pied et premier cran de qualité (2026-12-29)
Avant, chaque piste traversée à pied dressait une bordure de 3 studs et un talus de 9 à 11 studs. Sentiers `open` (`Config/World.paths`) : `docs/INTERFACES.md`. Pire inclinaison du trajet le plus doux possible (maille de 4 studs), avant → après : village → tapis 34° → 8° ; haut du tapis → départ du Petit Pas 18° → 7° ; village → téléski des Écureuils 44° → 7° ; haut des Mélèzes → Cime et Mélèze Doré 50° → 9°, Panorama 52° → 9°.
**Exécuté** sous Lune : `tests/acces_pied.luau`, `tests/perf_palier.luau`, contrôle complet, campagnes `remontees` et `debut`.
**NON vérifié** : vrai serveur Roblox (relancer `tools/reel/monde.luau` et `chemins.luau` sur une version enregistrée), aspect des ouvertures dans les talus, effet du palier sur les images par seconde.
**Corrigé depuis** : le talus des pistes n'entre plus sur le plateau du village (il touchait 11 bâtiments).

### Compétitions de bout en bout (2026-12-29)
Huit défauts nés de tests faits côté par côté : abandon sans réponse, résultat d'une course quittée, temps divisés deux fois par 1000, départs du slalom, clôture du slalom nombreux, une seule descente comptée par manche de freestyle, motifs muets, décor de course figé.
**Exécuté** : `tests/competitions_parcours.luau` et `tests/freestyle_parcours.luau` (vrai serveur et vrais écrans dans l'émulateur, monde allégé ; banc `tests/lib/parcours.luau`). Sur l'ancien code (`EMU_ROOT`), 7 et 4 tests échouent. 164 contrôles ; campagnes `course`, `course_abus`, `freestyle`, `multi`.
**Équilibrage (freestyle)** : montants, plafonds et seuils inchangés, mais la qualité d'une manche est maintenant celle du score CUMULÉ de ses descentes. À 1 500 points par descente, deux descentes par manche font passer la part variable de 0,25 à 0,5 (environ +18 pièces avant anti-répétition). Totaux, records du parc, classement et missions à score minimal montent aussi. `MaxSuspicious` (2) couvre désormais plus de sessions.
**NON vérifié (Studio requis)** : lisibilité des nouvelles lignes sur téléphone, ressenti de la descente depuis un télésiège au début d'une manche.

### Interface au doigt, téléphone couché (2026-12-30)
Douze défauts d'audit, tous confirmés puis corrigés : discipline du menu sans effet ni sauvegarde, aperçu produit et carte inutilisables en 800×360, sons de bataille hors du curseur « Effets », taille du texte sans effet, curseurs déplacés en faisant défiler, invite des remontées figée dans une langue, couleurs de tenue fausses ou perdues, « Aller au départ » muet, produit bloqué affiché « Acheter », passe absent de l'historique. En plus : liste d'objets de la Boutique sans hauteur en 800×360, piste des curseurs et onglets de la Boutique trop étroits en portrait, noms de navigation coupés.
**Exécuté** : `tests/ui_tactile.luau` (rectangles en 800×360, 844×390 et 390×844, français ×1 et allemand ×1,3) et `tests/ui_tactile_actions.luau` (vrais boutons, vrai serveur, DataStore factice), dans l'émulateur. Sur l'ancien code (`EMU_ROOT`), 24 des 25 premiers rectangles et 15 des 17 actions échouent.
**NON vérifié (Studio ou appareil requis)** : rendu réel des textes (largeurs estimées, `B.fitSize`), prise du geste de défilement par le vrai `ScrollingFrame` pendant un réglage, aspect de l'aperçu 3D, bouton de discipline sous le pouce.

### Premiers pas (2026-12-30)
Constats 5, 7, 8 et 9 de l'audit « pourquoi un débutant décroche ».
- **Leçons** : `GlisseBridge` validait « Tourner » et « Freiner » sur une seule image de carving ou de chasse-neige, même sur le plat. Seul le geste tenu (`GlisseClientRules`) compte, sur une piste (`LessonZone`), menu fermé. Carte visible au moins 2,5 s ; si la descente finit avant, elle se lit ensuite et passe seule. Freiner jusqu'à l'arrêt valide la leçon : à la vitesse d'un débutant, le frein arrête les skis en 0,4 s.
- **Après le tutoriel** : bouton « Essayer La Prairie », ligne d'objectif (`GoalModel`, `GoalLine`), récapitulatif « piste répétée » qui nomme une piste.
- **Aide des touches** : une course envoie `RaceResult` ET `DescentResult` ; une seule descente comptée (`HelpModel`). Rallumée au snowpark.
- **Boutique** : « Tous » montre d'abord ce qui est à portée ; « Équiper » après l'achat (`EquipItem`).
**Émulateur corrigé** : un modèle passé en `Persistent` après sa mise en place restait « Atomic » ; les portes de chrono (`Markers`) n'arrivaient jamais chez le client. `chrono_start` et `chrono_finish` sont désormais joués.
**Exécuté** : `tests/premiers_pas.luau`, `tests/premiers_pas_ui.luau`, campagne `premiers_pas`. Sur l'ancien code (`EMU_ROOT`, `--root`), ils échouent.
**NON vérifié (Studio ou appareil requis)** : rendu réel des textes, confort de lecture en glissant, place de la ligne d'objectif avec la barre Roblox.
