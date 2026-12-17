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
`scripts/check-game.sh jeu-ski` : vert, 113 contrôles (stylua, selene, rojo build, suites Lune). Build figé : `build/SkiSnowBattle_5885ad7.rbxl`.
Démarrage à froid (`tests/cold_start.luau`) : les 15 services de Main démarrent avec leur vrai code ; 8 joueurs entrent, agissent puis partent sans laisser d'état.

**Publiée :** version 4 de la place 89525919353800 (2026-12-17), code `claude/ski-integration` 3e5342c3, build `SkiSnowBattle_5885ad7.rbxl` (identique au rojo build, retiré de build/ depuis : récupérable dans l'historique git). Expérience PRIVÉE ; produits en vente. Publication faite par Pilotage sur ordre de l'utilisateur.

**Ménage (2026-12-17)** : branches « nettoyage » des 7 sessions fusionnées ; check-game vert après chacune, cold_start 21/21. Corrigé à l'intégration : Live.wrapMultiplier perdait le joueur (tous les versements auraient échoué).

### Non vert (tenu à jour par Technique)
| Sév. | Session | Point | Suivi |
|---|---|---|---|
| faible | Boutique | Reste de M1 : un LocalScript qui appelle PromptProductPurchase en direct (hors serveur) peut payer un pack déjà possédé ; reçu confirmé sans nouvel effet. Le joueur honnête est protégé (PromptGuard) | accepté, documenté |
| faible | Technique | Verrou de session : jusqu'à 3 min de « data_locked » après le crash d'un serveur (lockTtl 180 s) ; TOO_LARGE retenté sans troncature | à traiter |
| faible | Glisse, Montagne, Boutique | Chute freestyle déclarée par le client, délai de paie propre à chaque serveur, fenêtre de remontée large, remotes de LiftService hors routeur, historique de passe avant confirmation | routé |
| faible | Ambiances | Tempête : phase « warning » et validate désynchronisés si warningSeconds dépasse l'étape précédente (2 H.known, tests/ambience_qa) | H.known |
| moyen | Montagne | Forêt désormais locale au client (ForestClient, blocs bornés, qualité mobile) : 0 part serveur ; coût client non mesuré | MicroProfiler en Studio |

Écran d'achat livré par Interface (PromptPurchase, SaveOutfit, ApplyOutfit, PurchaseHistory appelés côté client).
Fusion finale (2026-12-17) : Économie 7751433f, Boutique 68cdcdc0, Compétitions dfc54837, Glisse a5bf9ab3, Ambiances f02d8e41, Interface 4af7ba0c, Montagne 275c43ae. Un seul ForestPlan, aucune remote en double ; 40 clés LocaleUI dupliquées par les fusions retirées (dernière définition gardée) + test anti-doublon.
Corrigés après l'audit de sécurité : vol au-dessus de la carte en glisse (M4, sol exigé), jobId Studio partagé (F3) ; classements (M6, M7 : Compétitions c147ae24) ; Boutique 235c60d1 : achat en attente unique (M1), fin de saison (M2), prix réel via GetProductInfo (M3), F4, F5 ; Glisse : descente payée seulement avec canEnterTrack (M5) ; Montagne : désynchronisation de remontée à 3 échantillons (F7).
Corrigés pendant la revue transversale : remontées arrêtées après la 1re arrivée (C1), piste d'essai et SpawnLocation en production (C2), apparition avant le monde (CharacterSpawn), particules mobiles, pcall de MountainBootstrap, swapAll ciblé, lampadaires (Montagne), GamePassCore.gone (Boutique).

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

