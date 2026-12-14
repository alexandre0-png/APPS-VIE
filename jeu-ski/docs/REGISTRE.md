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
Fusionné : socle Technique, Montagne (87fa9bf), Économie (2447a4c), Compétitions (a4a33bd), Boutique (68415bc). Non fusionné : Glisse (attente correction de 3 défauts de sécurité), Interface.
Contrôle : `scripts/check-game.sh jeu-ski` vert (stylua, selene std hors-ligne, rojo build, toutes les suites Lune). Rien n'est testé dans Roblox Studio (décision : pas de test Studio avant la version finale). Rien n'est publié ; aucun produit créé, tout `onSale = false`.

| Système | Session | Statut |
|---|---|---|
| PlayerData, Economy, Remotes/RemoteRouter, AntiExploit, Analytics, PlayerSettings | Technique | En revue (code écrit + intégré + tests Lune) ; À tester (Studio) |
| Pistes, terrain, remontées, village, signalétique | Montagne | Intégré, tests Lune ; À tester (Studio) |
| Valeurs économiques, Progression, Missions | Économie | Intégré, tests Lune ; liaison Missions → Economy.grant à écrire |
| Courses, batailles, événements, records, matchmaking | Compétitions | Intégré, tests Lune ; À tester (Studio) |
| Boutique, inventaire, reçus idempotents, Season Pass | Boutique | Intégré, tests Lune ; produits non créés |
| Glisse (physique, caméra, contrôles) | Glisse | En attente (sécurité) |
| HUD, menu, carte, tutoriel, réglages | Interface | En attente de fusion |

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
