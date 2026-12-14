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
Contrôle : `scripts/check-game.sh jeu-ski` vert (stylua, selene std hors-ligne, rojo build, toutes les suites Lune). Rien n'est testé dans Roblox Studio (décision : pas de test Studio avant la version finale). Rien n'est publié ; aucun produit créé, tout `onSale = false`.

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
| moyenne | Glisse (+ Montagne, Compétitions) | Retour au départ sans condition (pendant une remontée, depuis le village) ; LiftService non libéré. Technique a ajouté la limite « à pied » en zone `NoGlide` / `InMatch` : à poser par Montagne (village) et Compétitions (arènes, attribut en match) |
| moyenne | Boutique | `GamePassCore.multiplier` : `appliesTo == nil` applique le passe à toutes les activités (latent) |
| moyenne | Économie | État anti-farm écrit avant `Economy.grant` (premières fois perdues si échec, répétition comptée sur doublon) |
| moyenne | Économie | Premières fois non exemptées du plafond dur (contrairement aux commentaires) |
| moyenne | Économie | Contre-la-montre / slalom solo : `placeFactor` 1 contourne `SoloQualityCap` (Adapter.luau:33) |
| faible | Économie | Maîtrise calculée sur l'XP multipliée par le passe ; jalon marqué même si le versement échoue ; entrée `recent` sans `t` fait lever Payout ; réputation `pb` jamais versée |
| faible | Boutique | txId de remboursement `shopref:<item>:<compteur>` non unique entre serveurs |
| faible | Glisse | Mode dégradé : fenêtre de 2 s laissée ouverte après « arrived » (inactif : `closeWindow` existe) |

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
