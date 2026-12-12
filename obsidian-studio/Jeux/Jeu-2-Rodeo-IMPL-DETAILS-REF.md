# Jeu 2 Rodéo : détails de la 2e vidéo de référence

Branche `claude/jeu2-details-ref`. Tout est local au client (rien de nouveau côté serveur), procédural, aucun asset copié.
**Rendu jamais vu : seuls les modules purs sont testés (Lune, `tests/detailsref.luau`) ; le reste est écrit mais à regarder dans Studio.**

| Point | Où | Statut |
|---|---|---|
| 1. Marqueurs de danger « ! » + chevron rouge | `DangerMarker.lua` (pur, testé), `DangerFX.lua` (rendu GUI) | Écrit. Menaces = obstacles de la piste (+ modèles marqués `Threat`/`WRHostile`). Les animaux sauvages actuels ne blessent pas (le serveur ne tue que sur obstacle) : pas de marqueur pour eux. |
| 2. Anneau de lasso jaune | `RiderGear.lua` + `RiderGearMath.lua` | Écrit. S'allume quand `fx.Valid` (cible lassable en saut) ; pas d'éclat en simple course. |
| 3. Selle, chapeau, poncho, bras levé | `ModelFactory.addSaddle` (12 pièces), `RiderGear.lua` | Écrit. Axe réel de l'épaule R15 (`RiderGearMath.ArmRaise`) non vérifié. |
| 4. HUD pièces | `HudText.lua`, `HudLayout.compute` (`CoinsTop`, `CoinsGain`), client | Fait. Total « 122 252 » (espace insécable U+00A0), « (+3) » cumulé 3,5 s. Pas d'icône de pièce. |
| 5. Traînée de cubes | `FlightFX` (réserve 24 cubes, beige pâle, ≤ MaxLive) | Fait. Anneau doré à la capture / caisse : déjà présent (`Burst`, `CrateHit`). |
| 6. « Continuer ? » | client (`reviveFx.setBackdrop`) | Complété : voile sombre, `BlurEffect` temporaire (Lighting), entrée animée, icônes sur les boutons. Le reste venait de `ReviveView`. |
| 7. Faune d'ambiance | `AmbientFauna.lua`, `FaunaPlan.lua` | Écrit : ≤ 9 buffles (2 à 4 par troupeau) hors du terrain de jeu (|x| 25,2 à 27,6), ≤ 2 oiseaux sur termitières voxel. Sans collision, sans `AnimalName`. |

Budgets : balayage danger 12 Hz, 40 menaces max, 4 marqueurs max ; faune 9 buffles x 9 pièces + 2 oiseaux x 4 ; anneau 12 segments.
Limite Luau : le script client est à la limite des 200 locals, d'où `coinsHud` et `reviveFx` (tables) : n'ajoutez pas de `local` de plus au niveau racine.
