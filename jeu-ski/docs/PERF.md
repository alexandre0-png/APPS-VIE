# Rapport de performance basique — socle technique

Source : `tests/perf.luau` (Lune 0.11.2, faux DataStore en mémoire, 100 joueurs simulés), exécuté le 2026-12-12 dans le conteneur cloud.
Ce rapport mesure le coût CPU de la logique Luau seule. La latence réelle des DataStore, le réseau et le rendu ne sont pas simulés : ils se mesurent en Studio / serveur live via `Analytics` (console serveur toutes les 60 s).

| Opération | Coût mesuré |
|---|---|
| Chargement profil (verrou + migration + reconcile) | ~13 µs |
| `Economy.grant` (journal plein, idempotence txId, copies défensives) | ~32-40 µs |
| `Economy.spend` | ~4-5 µs |
| Sauvegarde (copie profonde + UpdateAsync simulé) | ~120 µs |
| `Validator.checkArgs` (4 arguments) | ~0,3 µs |
| `RateLimiter.allow` | ~0,1 µs |
| Libération d'un profil | ~78 µs |

Lecture : à 50 joueurs, une vague de sauvegarde auto coûte ~6 ms CPU répartis sur la minute ; un versement de récompense coûte < 0,05 ms. Le coût dominant de `grant` vient des copies défensives (`PlayerData.get` copie `economy`, dont le journal de 30 entrées) : acceptable, optimisable plus tard (lecture ciblée de `daily`/`recentTx`) si les mesures live l'exigent.
Les seuils du test (grant < 500 µs, chargement/sauvegarde < 2 ms, filtre remote < 50 µs) détectent une régression d'un ordre de grandeur, pas une variation de machine.

À mesurer en Studio / live (non fait) : FPS serveur à 40-50 puis 100 joueurs, budget `UpdateAsync` pendant les vagues de sauvegarde, mémoire serveur après plusieurs heures, FPS/ping clients par palier de qualité.
