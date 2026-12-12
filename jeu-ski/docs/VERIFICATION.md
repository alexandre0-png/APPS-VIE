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
