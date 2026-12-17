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

## État de l'intégration (claude/ski-integration 4a42ba2, 2026-12-17)
`scripts/check-game.sh jeu-ski` : vert, 91 contrôles (stylua, selene, rojo build, suites Lune). Build figé : `build/SkiSnowBattle_4a42ba2.rbxl`.
Démarrage à froid (`tests/cold_start.luau`) : les 15 services de Main démarrent avec leur vrai code ; 8 joueurs entrent, agissent puis partent sans laisser d'état.

### Non vert (tenu à jour par Technique)
| Sév. | Session | Point | Suivi |
|---|---|---|---|
| faible | Ambiances | `AmbienceCore.validate` accepte deux couches audio sur la même clé et une couche sans poids dans mixSounds | H.known, `tests/ambience_qa.luau` |
| moyen (décision) | Interface + Boutique | Produits Robux en vente, mais aucun écran n'appelle PromptPurchase, SaveOutfit, ApplyOutfit ni PurchaseHistory (M4) | à décider |
| moyen | Montagne | Forêt : environ 9 700 parts, dont des houppiers en boule ; budget mobile non mesuré | MicroProfiler en Studio |
| faible | Glisse | Attributs « OnLift » et « RaceLocked » en dur ; lecture de player:GetAttribute(liftAttr) jamais écrit ; Destroying:Once cumulés dans GlisseAnimator | routé |
| info | Interface | Écran de chargement : signal TerrainReady annoncé mais pas encore livré (sortie forcée à 15 s en attendant) | prochain commit Interface |

Corrigés pendant la revue transversale : remontées arrêtées après la 1re arrivée (C1), piste d'essai et SpawnLocation en production (C2), apparition avant le monde (CharacterSpawn), particules mobiles, pcall de MountainBootstrap, swapAll ciblé, lampadaires (Montagne), GamePassCore.gone (Boutique).

### Non testé dans Studio
Tout le jeu : rien n'a tourné dans le moteur Roblox. En priorité :
- chargement des modèles (LoadAsset, propriété du créateur) ;
- physique client (PositionCorrected, sorties de remontée) ;
- DataStore avec l'accès API activé ;
- achats réels (produits en vente) ;
- performances mobiles (éclairage Future, streaming, forêt) ;
- réglage visuel des ambiances.
