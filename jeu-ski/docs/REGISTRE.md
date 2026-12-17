# Registre central — Ski & Snow Battle
Mis à jour par l'agent central ; section « Intégration » tenue par la session Technique (sur demande de l'agent central, 2026-12-14).

## Sessions (7 domaines, regroupement des 14 équipes du cahier pour rester stable)
| Session | Équipes couvertes | Modèle | Branche |
|---|---|---|---|
| Neige › Technique & intégration | M technique, N qualité, sauvegardes, sécurité, perf, intégrateur | opus | claude/ski-integration |
| Neige › Glisse (physique, caméra, contrôles, figures) | A | opus | claude/ski-glisse |
| Neige › Montagne, village & remontées | B, C | sonnet | claude/ski-montagne |
| Neige › Économie, progression & missions | D, E | sonnet | claude/ski-economie |
| Neige › Courses, freestyle & batailles de neige, multijoueur | F, G | sonnet | claude/ski-competitions |
| Neige › Interface, tutoriel, carte & localisation | H | sonnet | claude/ski-interface |
| Neige › Boutique Robux & personnalisation | I, L | sonnet | claude/ski-boutique |
Plus tard (P2, pas encore créées) : PNJ/IA, Audio, Météo/jour-nuit, Social/clubs. Modélisation 3D Blender : cette session de gestion (brief dans `ARCHITECTURE.md`).

## Intégration (branche `claude/ski-integration`) — état au 2026-12-14
Fusionné (dernières versions) : socle Technique, Montagne 0ceb9b5a, Économie 9df0c73d, Compétitions a4a33bd, Boutique be827b0, Interface a59b0389, Glisse 7ff8d05. En attente de fusion : Glisse 3c1c647 (zones deepSnow).
Contrôle : `scripts/check-game.sh jeu-ski` vert (stylua, selene std hors-ligne, rojo build, toutes les suites Lune). Rien n'est testé dans Roblox Studio (décision : pas de test Studio avant la version finale). État produits au 2026-12-17 : 5 produits créés et EN VENTE (ordre utilisateur « publie en live »), expérience privée ; voir A_FAIRE_UTILISATEUR.md.

| Système | Session | Statut |
|---|---|---|
| PlayerData, Economy, Remotes/RemoteRouter, AntiExploit, Analytics, PlayerSettings | Technique | En revue (code écrit + intégré + tests Lune) ; À tester (Studio) |
| Pistes, terrain, remontées, village, signalétique | Montagne | Intégré, tests Lune ; À tester (Studio) |
| Valeurs économiques, Progression, Missions | Économie | Intégré (services branchés dans Main), tests Lune ; À tester (Studio) |
| Courses, batailles, événements, records, matchmaking | Compétitions | Logique intégrée + tests Lune ; **colle Roblox non écrite : aucune course ni bataille ne verse de récompense en jeu** (À développer) |
| Boutique, inventaire, reçus idempotents, Season Pass | Boutique | Intégré, tests Lune ; produits non créés |
| Glisse (physique, caméra, contrôles) | Glisse | Intégré, tests Lune (2 tours QA/sécurité) ; À tester (Studio) |
| HUD, menu, carte, tutoriel, réglages | Interface | Intégré, tests Lune ; À tester (Studio) |

### Défauts connus (revue QA + sécurité de l'intégration, 2026-12-14, tour 1) — aucun critique
Suivis par `H.known` dans `tests/qa_integration.luau` (affichés à chaque exécution, ne bloquent pas la suite).
| Sév. | Session | Défaut |
|---|---|---|
| élevée (fonctionnelle) | Compétitions | Aucun service n'appelle `Progression.reportPlan` / `RaceRewards.plan` / `BattleRewards.plan` ; Competitions et SnowBattle non démarrés dans Main |
| ~~moyenne~~ corrigé 5828a3d + aaf… | Glisse (+ Montagne, Compétitions) | Retour au départ refusé si siège, `InMatch`, zone `NoGlide`, hors piste ou `OnLift` (attribut serveur posé par LiftService, intégration Technique). Reste à poser : tag `NoGlide` (Montagne : village ; Compétitions : arènes) et `InMatch` (Compétitions) |
| ~~moyenne~~ corrigé 94ec398 | Boutique | `GamePassCore.multiplier` : `appliesTo` désormais obligatoire (sinon 1) |
| ~~moyenne~~ corrigé d520f45d | Économie | État anti-farm écrit avant `Economy.grant` (premières fois perdues si échec, répétition comptée sur doublon) |
| ~~moyenne~~ corrigé d520f45d | Économie | Premières fois non exemptées du plafond dur (contrairement aux commentaires) |
| ~~moyenne~~ corrigé d520f45d | Économie | Contre-la-montre / slalom solo : `placeFactor` 1 contourne `SoloQualityCap` (Adapter.luau:33) |
| ~~faible~~ corrigé d520f45d | Économie | Maîtrise calculée sur l'XP multipliée par le passe ; jalon marqué même si le versement échoue ; entrée `recent` sans `t` fait lever Payout ; réputation `pb` jamais versée |
| ~~faible~~ corrigé 94ec398 | Boutique | txId de remboursement : GUID unique entre serveurs |
| ~~faible~~ corrigé 5828a3d | Glisse | Mode dégradé : closeWindow à l'arrivée |

### Tour 2 (2026-12-14, sur d5ca03c2) — aucun critique
| Sév. | Session | Défaut |
|---|---|---|
| élevée (latente : pas encore d'appelant) | Économie | `Progression.reportActivity` : état anti-farm non réservé de façon atomique (Multipliers peut céder la main) → deux rapports simultanés : exploration / first_time payés deux fois |
| moyenne | Économie | `seenC` plein (400, ids de match) : firstOnContent reversé indéfiniment, hors plafond |
| moyenne | Économie | Succès partiel des grants (`race` / `first_time`) : premières fois ou gains d'activité perdus (suivi H.known) |
| faible | Économie | txId `:ft` tronqué à 58 car. ; jalons en attente non repris à la connexion ; `pb` accepté pour toutes les activités |
| ~~faible~~ corrigé 73e06cd | Glisse | Échec de chargement des pistes visible au démarrage |

### Tour 3 (dernier, 2026-12-14, acf65a73 + Économie c987a0ef) — aucun critique ni élevé
Corrigés depuis le tour 2 : verrou par joueur sur `reportActivity`, prime `first_time` en attente et reprise (chargement, rapport), versement principal d'abord, `pb` limité à la descente, `seenC` sans ids de match, txId `:ft` ≤ 64, EconomyCore annule l'écriture `economy` si le solde échoue (Technique).
Restes faibles d'Économie corrigés (c8d8e4eb) : txId de repli déterministe `ft:<activité>:<contenu>:<UserId>`, purge des ids de match dans `seenC`. Reste fonctionnel (Compétitions) : aucun appel à `reportPlan`.

### Compétitions — tour 1 QA + sécurité (2026-12-16, 35a988c6 puis dab91826) — aucun critique
Déjà corrigé par Compétitions depuis 35a988c6 : départ placé par téléportation serveur (Teleport + closeWindow) ; fenêtre libre de 3 s en bataille supprimée.
| Sév. | Session | Défaut |
|---|---|---|
| élevée | Compétitions | RaceCore.luau:357 : `lastPos` mis à jour avant le verdict de vraisemblance + 2 échantillons tolérés → record/victoire par téléportation près des portes (plancher : legMin en ligne droite seulement) |
| moyenne | Compétitions | `finalize` ré-entrant si `reportPlan` cède (RaceResult/records rejoués ; crédit protégé par txId) — suivi H.known |
| moyenne | Compétitions | Délai solo contourné par un 2e compte inactif ; bonus de place plein en duel complice |
| moyenne | Compétitions + Économie | Batailles sans anti-répétition (`content = match:<id>`) : farm à 4 complices jusqu'aux plafonds |
| moyenne | Compétitions | `RaceService.reposition` sans appelant : brancher sur `AntiExploit.Repositioned` (signal ajouté par Technique) et le retour au départ Glisse |
| faible | Compétitions | Arène NoGlide sur les parts solides (inefficace : prévoir une boîte englobante) — suivi H.known ; `lastAction`/`lastReward` non purgés ; saturation de MaxConcurrentRaces par join/leave ; discipline toujours « ski » ; `Arenas = {}` (aucune bataille jouable) |

### Compétitions tour 2 + freestyle / RequestEvents / arène / Mélèzes (2026-12-16, intégration sur Compétitions 46374901, Économie 22a8ebca)
`check-game` vert : 56 contrôles, 0 défaut connu. Tests ajoutés : `qa_freestyle.luau` (13), `qa_descent.luau` réécrit par Économie pour Descent via `Glisse.DescentApi` (27).
| Sév. | Session | Défaut | État |
|---|---|---|---|
| critique | Compétitions (intégration) | `canEnterTrack` lu comme booléen → toute inscription de course refusée | corrigé (Technique 4638b47d, repris par Compétitions) + test de contrat |
| élevée | Compétitions | DQ d'un coureur honnête après gel réseau (référence figée) | corrigé 585745b7 (`lag_recovery`) |
| élevée (latente) | Compétitions + Glisse | Session freestyle non bornée à la manche (figures du lobby comptées ; `place()` = 180 gratuit) | F6 passe : corrigé côté lobby ; `place()`/`startedAt` à confirmer par Glisse |
| moyenne | Compétitions | Double comptage via `Repositioned`, cumul course + bataille | corrigé 585745b7 (déduplication 1 s, exclusion mutuelle `Activity`) |
| moyenne | Glisse | Grab déclaré par le client qualifie seul une figure | ouvert (envoyé) |
| moyenne | Glisse | `GlisseRestart` vers le TrackSpawn le plus proche sans `canEnterTrack` (licence contournée) | ouvert (envoyé) |
| moyenne | Compétitions | `release()` freestyle retire le handler d'un autre concours ; join sans exclusion course/InMatch/OnLift | à vérifier (Activity partagée) |
| faible | Compétitions | `MaxSuspicious` compte tous les rejets ; clés de contenu `snowpark:`/`freestyle:` ; cache RequestEvents | cache fait ; reste à vérifier |
| info | Montagne | `Freestyle.Zones = {}` : concours freestyle inaccessibles en jeu | ouvert |
| info | Interface | Service « events » non déclaré dans UIController : écran Événements « bientôt » | ouvert |

### Tour 3 (dernier) QA + sécurité (2026-12-16) — 0 critique, 0 élevé restant
Intégration : Économie 61e199dc, Glisse 7d75fc21, Compétitions e3fa83f6, Montagne 88009c41, Interface 0e19b6d8. `check-game` vert : 60 contrôles. Tests ajoutés : `qa_tour3.luau` (24 réussis, 2 défauts connus).
Corrigés pendant le tour : 
- É1 (élevé) : 7 pistes vertes au temps d'or ≤ 20 s ne payaient rien. Règle unique désormais : `Economy.minRunSecondsFor(or) = max(8, min(20, floor(0,6 × or)))`, appliquée par Glisse, Compétitions et Payout.
- M1 : délai entre récompenses de descente (157,5 s).
- M2 : licence exigée pour un concours au Park.
- M3 : clé `snowpark` commune.
- F1 : isBusy revérifié au placement.
- F2 : canEnter fermé si Progression est absent.
- F3 : `startedAtServer`.
- F4 : tutorialDone au chargement.
- F5 : difficulté snowpark.
- Freestyle.Zones branchée sur FreestyleZones : les concours sont joignables.
| Sév. | Session | Défaut restant |
|---|---|---|
| ~~moyenne~~ corrigé 8679962 | Glisse | G4 `FreestyleValidator.lineResidual` (79-98) : temps non centré ; si `os.clock()` serveur est grand (~semaines), sauts honnêtes rejetés « ballistic » + signalés. Centrer t comme `fitParabola`. À mesurer en Studio |
| ~~faible~~ corrigé 8679962 | Glisse | D3 arrêt immobile sur la piste compté dans la durée payée (borné par le délai de 157,5 s) |
| info | Glisse / Compétitions | contrat `canEnterTrack` : Glisse exige `{ok=true}`, Compétitions accepte aussi `true` |

### Avant une version testable en Studio (inventaire Technique, 2026-12-16, sur 35a988c6)
Prêt côté code (logique testée sous Lune, rien d'exécuté en Studio) : socle (données, économie, remotes, anti-triche), glisse, 7 pistes (6 vertes Prairie + piste d'essai dev), 3 remontées actives (téléski Écureuils, tapis Petit Pas, tapis Flocon) + 5 fermées, village (bâtiments de remplacement), courses/batailles/événements versant via `reportPlan`, boutique serveur, missions (écran client), réglages et tutoriel.
Manque, par priorité :
1. ~~Descente libre et exploration non récompensées~~ : branchées (Descent via `Glisse.DescentApi`, exploration par POI, Économie 0c6efa92/22a8ebca) ; à vérifier en Studio. Ancien constat : : personne n'appelle `Progression.reportActivity` pour `descent` (fin de piste hors course) ni pour `exploration` (points d'intérêt), ni `Missions.report` pour `descent_finished`, `lift_ridden`, `poi_discovered`, `trick_landed`. → Montagne/Glisse : détection serveur de fin de piste et de point d'intérêt (portes `TrackGate` existantes).
2. ~~Écrans client manquants~~ : les 10 écrans sont montés (Interface 8e59c9f7) ; l'écran Événements attend la remote `RequestEvents` (Compétitions).
3. ~~Tutoriel~~ (fait : prime via `onTutorialState`) : `Progression.completeTutorial` (prime `onboarding`) n'est appelé nulle part ; à brancher quand `SetTutorialState(done)` arrive (Technique peut le faire dans PlayerSettings, sur accord central).
4. ~~Season Pass~~ (points de saison branchés par Économie) : `SeasonPassService.onActivity` n'est appelé par aucune activité (points de saison jamais gagnés).
5. **Rendu** : aucun modèle 3D importé (bâtiments, remontées, décor = parts de remplacement) ; tester d'abord le gameplay avec ces repères.
6. **Produits Robux** : non créés (ids 0, rien en vente) — normal pour un test privé.
7. Checklist de playtest Compétitions existante : `docs/CHECKLIST-PLAYTEST-COMPETITIONS.md` ; points Studio listés dans les tours QA (retour au départ, remontées et AntiExploit, double arrivée avec passe, reconnexion DataStore).

## Systèmes et statuts (cadrage initial)
Jalon Phase 1 : Jalon Phase 1 = prototype de glisse jouable (une piste, ski, snowboard, caméra, commandes PC/mobile/manette, chrono, chute) pour valider les sensations avant de construire la montagne.

## Dépendances principales
PlayerData + Config + Remotes (Technique) → tout le reste. Glisse → Compétitions, Freestyle, Tutoriel. Piste/Tracks (Montagne) → Compétitions, Missions, Carte. Economy → Compétitions, Missions, Boutique. Boutique dépend d'Economy et d'Inventaire.

## Ordre
P0 : Technique (squelette, PlayerData, Remotes, Config, harnais de tests) et Glisse (prototype). En parallèle sans risque : Montagne (tracé de la piste test et zone village), Économie (modèle de données et tableau de valeurs), Interface (spécification du HUD).
P1 ensuite : Compétitions/Batailles, Missions, Boutique. P2 : PNJ, audio, météo, clubs, photo/replays.

## Décisions validées
- Dossier du jeu `jeu-ski/` ; pas de minimap ; carte plein écran seulement.
- Sessions sans autorité de publication ; publication privée/live uniquement sur ordre de l'utilisateur dans la session concernée.
- Questions simples : l'agent central tranche. Questions de fond (économie, prix, direction du jeu) : l'utilisateur.

## Décisions en discussion
- Expérience « jeu-neige » : place 89525919353800, univers 10785783231 (privé ; lu via apis.roblox.com, 2026-12-12). Publication uniquement sur ordre de l'utilisateur.
- Capacité serveur : à décider après tests.
