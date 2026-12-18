# Architecture technique — Ski & Snow Battle

Dossier du jeu : `jeu-ski/` (Rojo : `jeu-ski/default.project.json`, sources `jeu-ski/src`, tests Lune `jeu-ski/tests`). Vérification : `scripts/check-game.sh jeu-ski`. Un jeu = un dossier ; ne jamais mélanger deux jeux dans un commit.

## Arborescence Roblox
- ReplicatedStorage : `Shared` (types, utilitaires), `Config` (UNE source de vérité : Economy, Prices, Rewards, Events, Tracks, Items, Products, Locale), `Remotes` (déclaration unique des RemoteEvents/Functions, noms en constantes), `Modules`.
- ServerScriptService : un dossier par service (`PlayerData`, `Economy`, `Progression`, `Missions`, `Competitions`, `Events`, `SnowBattle`, `Lifts`, `Weather`, `Shop`, `Emotes`, `AntiExploit`, `Leaderboards`, `Analytics`).
- StarterPlayerScripts : `Controls`, `SkiController`, `SnowboardController`, `TrickSystem`, `CameraSystem`, `UIController`, `AudioController`.
- Workspace : `Mountain`, `Resort`, `Lifts`, `Tracks`, `SnowPark`, `BattleArenas`, `EventZones`.

## Règles d'intégration
1. Un service par fichier de responsabilité ; interface publique = table de fonctions documentée dans `docs/INTERFACES.md` (nom, paramètres, retour, erreurs, permissions).
2. Récompenses : seul `Economy.grant(player, reason, amounts)` (serveur) modifie pièces/jetons/XP ; les autres équipes l'appellent, jamais de paiement maison. Plafonds et journal de transactions dans Economy.
3. Données joueur : seul `PlayerData` lit/écrit le DataStore (versionnement, migration, verrou de session, réessais). Les autres services demandent/modifient via son API.
4. Remotes : validation serveur de tout argument, limitation de fréquence, jamais de valeur de monnaie venue du client.
5. Config centralisée : aucun prix, multiplicateur, horaire ou récompense en dur dans un service.
6. Textes via `Config/Locale` (fr, en, es, de, pt, it) ; ne jamais traduire les identifiants internes.
7. Modifier un fichier hors de son périmètre : proposer à l'agent central, pas de modification directe. Deux sessions ne touchent pas le même fichier sans ordre défini.
8. Branches : chaque session sur `claude/ski-<domaine>`, intégration dans `claude/ski-integration` par la session Technique. Le registre `docs/REGISTRE.md` est mis à jour par l'agent central uniquement.

## Rapport de monde (claude/ski-audit-monde)
- `Shared/WorldAudit` : logique pure (attendus tirés de la config, seuils, causes, résumé, calendrier). Testée sous Lune (`tests/world_audit.luau`).
- `ServerScriptService/WorldAudit` (démarré par `Main`) : compte les instances construites (village, remontées, pistes, panneaux, arènes, rails, apparition, modèles de décor) à 45 s après `TerrainReady` puis toutes les 120 s, 5 passes. `World/WorldAuditClient` : forêt, piquets, PNJ, porteurs, modèles reçus, traînées. Les deux sont en lecture seule et se coupent par l'attribut `Workspace.WorldAudit = false`.
- `MountainBootstrap` publie `WorldStages`, `TerrainBlocks`, `AllowDevContent` (avant la construction). `CharacterSpawn/Placement` garantit l'apparition au village.
- Procédure de lecture et de remontée d'un rapport INCOMPLET : `CHECKLIST-TEST-STUDIO.md` section 16.
