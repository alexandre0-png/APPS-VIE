# IMPL lot 2 : progression par île, espèces rencontrées (Seen)

Statut : code et tests Lune livrés (tools/run_tests.sh entièrement vert, nouveau test `tests/islandprogress.luau`, 43 contrôles). Aucun commit.

## Champs de profil (additifs, bornés, SERVER_ONLY, passés par Profile.sanitize et SaveMerge)
- `Seen` : liste d'espèces RENCONTRÉES (<= 128, noms <= 32). Distincte de `Discovered` et `CapturedSpecies` (captures).
- `IslandStats[île] = { Explorations, Captures, BestRides, CoinsEarned, RunMax = { DistinctAnimals, Distance, Swaps, Survival, CleanRuns } }` : 16 îles au plus, entiers bornés.
- Les compteurs globaux (Explorations, CoinsEarned, Captures, RunMax, BestRides) restent tenus à jour (tutoriel, achats, stats) mais ne servent plus aux objectifs.
- Les compteurs d'espèces par île se déduisent des listes globales via l'île de l'espèce (Dex) : une espèce n'a qu'une île.

## Fichiers
- Nouveau `src/ReplicatedStorage/WildRush/IslandProgress.lua` (pur) : markSeen, inSeenRange (40 m), recordRunEnd, recordExploration, recordCapture, state (état lu par Objectives), summary.
- `Profile.lua` : champs, cleanIslandEntry/cleanIslandStats/cleanSeen, migration, `validateTransition` (Seen ne rétrécit pas).
- `SaveMerge.lua` : Seen en union ; IslandStats maximum par champ et par île (RunMax compris).
- `Services/Progress.lua` : levelStats lit IslandStats de l'île courante ; onRunEnd/addExploration/addCapture écrivent par île ; `markSeen` ; `islandSummary` dans la vue (`IslandStats`) ; une île dont le boss final est vaincu reste « terminée » et un boss déjà vaincu garde son niveau valide (pas de perte de rejeu après migration) ; plafond de CapturedSpecies porté de 64 à 128.
- `WildRushServer.server.lua` (éditions ciblées) : `run.ProgIsland` fixé au départ (île courante), `stepSeen` (toutes les 0,25 s, hors tutoriel/entraînement), île passée à onRunEnd/addExploration/addCapture.
- Client : `QuestModel.islandSummary`, ligne de résumé dans `MapUI`, libellé « Espèces rencontrées » (WildRushClient).
- Objectives et ProgressionTables : inchangés (ils lisent l'état fourni par levelStats, donc l'île courante).

## Règles
- Seen : alimenté côté serveur quand un animal vivant est à moins de 40 m du cavalier ; une fois par espèce (liste + set par course), espèce connue du Dex, liste bornée ; une capture marque aussi Seen. « Découvrir » (SpeciesDiscovered) = Seen de l'île ; « capturer » = CapturedSpecies.
- Compteurs de course (exploration, pièces, meilleurs résultats) crédités à l'île COURANTE au départ de la course (la piste enchaîne plusieurs îles ouvertes ; on ne les sépare pas par zone traversée).

## Migration (profil sans IslandStats)
- Savane : reprend les compteurs globaux. Jungle : idem seulement si ouverte (JungleUnlocked ou UnlockedIslands). Autres îles : zéro (pas de progression gratuite, testé). Jungle fermée : zéro.
- Seen = Discovered ∪ CapturedSpecies (aucune perte). Sanitize idempotent ; un stocké ancien est migré avant fusion.

## Limites / à faire
- `CapRunTargetsToLatentState` conservé : « N explorations de X m » (cible > 1) nécessite un historique par île, prévu au lot 4 (tables).
- Les identifiants d'île suivent Dex (Desert, PurpleCanyon, Snow aujourd'hui) ; le lot 3 (remapping Glacier/Polar/Olympus) devra convertir les clés IslandStats par rang, comme UnlockedIslands.
- Non testable hors Studio : stepSeen sur une vraie piste (portée 40 m, fréquence), affichage de la ligne de résumé dans MapUI (taille/position du libellé), notification Progress à chaque nouvelle espèce rencontrée.
