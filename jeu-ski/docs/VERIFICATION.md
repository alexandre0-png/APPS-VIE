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
`scripts/check-game.sh jeu-ski` : vert, 98 contrôles (stylua, selene, rojo build, suites Lune). Build figé : `build/SkiSnowBattle_7ca37fe.rbxl`.
Démarrage à froid (`tests/cold_start.luau`) : les 15 services de Main démarrent avec leur vrai code ; 8 joueurs entrent, agissent puis partent sans laisser d'état.

### Non vert (tenu à jour par Technique)
| Sév. | Session | Point | Suivi |
|---|---|---|---|
| moyen | Boutique | Double paiement possible d'un pack ou du Season Pass entre la fenêtre d'achat et ProcessReceipt (M1) ; premium remis à zéro au changement de saison sans date affichée (M2) ; prix affiché et historique issus de la config, pas du prix réel (M3) | audit sécurité 2026-12-17, routé |
| moyen | Compétitions | RequestRaceBoard accepte tout trackId (budget de lecture des classements et mémoire) (M6) ; 3 UpdateAsync de classement par arrivée sans contrôle de budget (M7) | routé |
| moyen | Glisse + Économie | Descente libre payée sans canEnterTrack (M5) | routé |
| faible | Technique | Verrou de session : jusqu'à 3 min de « data_locked » après le crash d'un serveur (lockTtl 180 s) ; TOO_LARGE retenté sans troncature | à traiter |
| faible | Glisse, Montagne, Boutique | Chute freestyle déclarée par le client, délai de paie propre à chaque serveur, fenêtre de remontée large, remotes de LiftService hors routeur, historique de passe avant confirmation | routé |
| faible | Ambiances | `AmbienceCore.validate` accepte deux couches audio sur la même clé et une couche sans poids dans mixSounds | H.known, `tests/ambience_qa.luau` |
| moyen | Montagne | Forêt désormais locale au client (ForestClient, blocs bornés, qualité mobile) : 0 part serveur ; coût client non mesuré | MicroProfiler en Studio |

Écran d'achat livré par Interface (PromptPurchase, SaveOutfit, ApplyOutfit, PurchaseHistory appelés côté client).
Corrigés après l'audit de sécurité : vol au-dessus de la carte en glisse (M4, sol exigé), jobId Studio partagé (F3).
Corrigés pendant la revue transversale : remontées arrêtées après la 1re arrivée (C1), piste d'essai et SpawnLocation en production (C2), apparition avant le monde (CharacterSpawn), particules mobiles, pcall de MountainBootstrap, swapAll ciblé, lampadaires (Montagne), GamePassCore.gone (Boutique).

### Non testé dans Studio
Tout le jeu : rien n'a tourné dans le moteur Roblox. En priorité :
- chargement des modèles (LoadAsset, propriété du créateur) ;
- physique client (PositionCorrected, sorties de remontée) ;
- DataStore avec l'accès API activé ;
- achats réels (produits en vente) ;
- performances mobiles (éclairage Future, streaming, forêt) ;
- réglage visuel des ambiances.
