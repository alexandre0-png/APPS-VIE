# Registre central — Ski & Snow Battle
Mis à jour par l'agent central. État au 2026-12-12 : projet vierge (aucun code, aucun modèle ; `jeu-ski/` créé avec les documents de cadrage).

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
IDs lancés le 2026-12-12 (préfixe session_0164z8) : Technique `QQFjL1MjhkVyigh8Lb`, Glisse `QQ5UT6MqjHyZPYR7Q6`, Montagne `QQ33qXkpPQqnka5YRQ`, Économie `QPsugJ1Y1FL7aDQURU`.
Lancées le 2026-12-12 après le socle (claude/ski-integration) : Compétitions `QQSgPyb2WZ8usysJmg`, Interface `QSV2b6LCK8RqbXuo4A`, Boutique `QR6sJsrGhBh9ZRu1vn`.
Plus tard (P2, pas encore créées) : PNJ/IA, Audio, Météo/jour-nuit, Social/clubs. Modélisation 3D Blender : cette session de gestion (brief dans `ARCHITECTURE.md`).

## Systèmes et statuts
Socle technique (Config, Remotes, PlayerData, Economy, AntiExploit, Analytics) : écrit + exécuté en tests Lune (107), non testé en Studio. Modèle économique + Progression/Missions : logique pure testée (393 tests), non câblée. Plan de station : livré, validé. Le reste : « À développer ». Jalon Phase 1 = prototype de glisse jouable (une piste, ski, snowboard, caméra, commandes PC/mobile/manette, chrono, chute) pour valider les sensations avant de construire la montagne.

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
- Roblox : identifiant fourni par l'utilisateur le 2026-12-12 : `89525919353800`, nom « jeu-neige ». Format d'un id de lieu (place) ; l'univers associé reste à déterminer via l'API par la session Technique. Privé. Aucune clé en clair.
- Capacité serveur : à décider après tests.
