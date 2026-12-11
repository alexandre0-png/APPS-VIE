---
type: implementation
jeu: jeu-2-rodeo
lot: 5 (Gains de course et variantes, règles M1 9 et 10)
date: 2026-12-11
statut: livré, tools/run_tests.sh entièrement vert (63 fichiers de test)
---

# Lot 5 : gains de course, raretés, variantes

## Fichiers modifiés
- `src/ReplicatedStorage/WildRush/Economy.lua` : constantes et fonctions pures (formule de gain).
- `src/ReplicatedStorage/WildRush/GameConfig.lua` : bloc `Variants`.
- `src/ReplicatedStorage/WildRush/Catalog.lua` : libellé « Différent » devenu « Peu commun ».
- `src/ServerScriptService/WildRushServer.server.lua` : `require` d'Economy, `finishCapture`, pièces ramassées, suivi des tronçons d'île (`run.ZoneLog`), `endRun`, charge `RunEnded`. Edit ciblés uniquement.
- `src/ServerScriptService/Services/Progress.lua` : UNE ligne dans `onRunEnd` (`local reward = info.Reward or Economy.runReward(info.Distance, {})`). Aucun compteur de progression touché.
- Tests : `tests/courses.luau` (nouveau, 174 contrôles), `tests/economy.luau` et `tests/variants.luau` (ajustés, voir plus bas).

## Formules (côté serveur, `Economy`)
- Bonus de distance : `0,08 pièce/m × mult. d'île`, distance totale plafonnée à 5 000 m. Si la course traverse plusieurs zones, chaque tronçon est payé au multiplicateur de sa zone (`run.ZoneLog` → `legs` → `Economy.runReward(distance, {}, legs)`).
- Pièces ramassées : `Capacity.coinMultiplier(monture) × mult. d'île` par pièce, fraction cumulée comme avant (`Economy.pickupValue`).
- Capture : `base(rareté d'espèce) × RewardMult(variante) × mult. d'île`, ×0,25 si la variante est déjà connue (`Economy.captureReward`). Bases : Commun 25, Peu commun 40, Rare 60, Épique 100, Légendaire 200. L'île retenue est la zone de l'animal (`animal.Zone`).
- Multiplicateurs : Savane 1 ; Jungle 1,4 ; Montagne 1,9 ; Neige 2,5 ; Antique 3,2. Tableau `IslandMult` indexé par id de zone : ids actuels par rang (Desert = 1,9 ; PurpleCanyon = 2,5 ; Snow = 3,2, conformément à la conversion de `UnlockedIslands`) ET ids cibles (Glacier, Polar, Olympus, GreatWall). Zone inconnue = 1.
- Garde-fou par course : `MaxCoinsPerRunBase (2 000) × mult.` = 2 000 / 2 800 / 3 800 / 5 000 / 6 400 (`Economy.maxCoinsPerRun(zone)`). Environ 1,8 fois la course de 5 000 m d'un intermédiaire du document, caisses et missions comprises. Il borne distance + captures listées dans `runReward` et le cumul de pièces ramassées par course côté serveur.
- `RunEnded.Breakdown` (nouveau, calculé par le serveur) : `Zone, Mult, Distance, DistanceCoins, DistanceBonus, PickupCoins, CaptureCoins, PerkCoins, Total`. Les champs historiques (`Bonus`, `CoinsRun` = nombre de pièces ramassées, `PerkCoins`, etc.) restent inchangés.

## Raretés (§10)
Les poids de rencontre du `Spawner` valaient déjà 60 / 25 / 10 / 4 / 1 : aucune modification de gameplay, verrouillés par test (probabilités par espèce du §10.3 : Buffle 30 %, Lion 2 %, Hippopotame 26 %, Aigle 4 %, Hydre 0,5 %). Aucune espèce ajoutée (31 espèces testées).

## Variantes (§11)
- `RarityGain` 0 / 0,5 / 1 / 1,5 / 2 (avant 0 / 1 / 3 / 8 / 20) : probabilités début de course 42,4 / 33,9 / 19,1 / 4,2 / 0,4 %, Mythique 0,7 % à 3 000 m et 0,9 % à 6 000 m et plus.
- `RewardMult` 1 / 1,5 / 2 / 4 / 10 (avant 1 / 1,5 / 3 / 6 / 15).
- `OwnedBoost` 2 → 1 (recommandation M1 10 : une variante possédée n'est plus sur-proposée).
- Noms des paliers : Normale, Insolite, Rare, Précieuse, Mythique (`RarityNames`).
- Données pour le lot zoo (non branchées) : `Variants.ZooBonus` 0 / 3 / 6 / 10 / 20 %, `ZooBonusCap` 50 % par habitat. Cumul : les bonus s'additionnent par espèce uniquement ; côté course, variante et île se multiplient une seule fois.

## Résultats de test (écarts avec le document)
`tests/courses.luau` recalcule, avec les vrais modules, bonus de distance, pièces ramassées et captures des 15 combinaisons île × profil (loi de distance d'Erlang, courses ratées comprises) et les compare à `economy_sim.py`. Tolérance : 10 % par composante, 7 % sur la somme. Tous passent. Le document présente des totaux qui incluent missions et caisses (lots 6 et 7, hors périmètre) : les tests comparent donc distance + ramassées + captures (ex. Savane débutant 130, Jungle intermédiaire 378, Antique avancé 1 470).

## Ajustements de tests existants (justifiés)
- `economy.luau` : l'ancienne formule (0,2 pièce/m, Rare = 75, plafond fixe 500) est remplacée ; « gain = distance + captures » attend 80 + 25 + 60 ; le plafond testé est celui de l'île ; « au moins 10 courses pour la fin » devient « au moins 3 courses plafonnées » car le garde-fou de la Savane passe de 500 à 2 000 (un débutant ne gagne qu'environ 130 par course).
- `variants.luau` : seuils de progression abaissés (Légendaire ×2 au lieu de ×5, Épique ×1,5 au lieu de ×3) et « variante possédée plus fréquente » remplacé par « jamais sur-proposée » (nouveaux gains et `OwnedBoost` 1).
- Tests runtime existants : inchangés et verts.

## Écarts et choix
- `Economy.CONFIG.MaxCoinsPerRun` (500) est conservé : il reste le plafond des pièces bonus d'habitat (`PerkRuntime`, domaine zoo, testé par habitatruntime/runtime). Le garde-fou de gain par île est un nouveau champ (`MaxCoinsPerRunBase`, `maxCoinsPerRun`).
- Le garde-fou ne couvre pas les captures réelles : une Mythique d'Légendaire en Antique vaut 6 400 par définition du document (0,5 % × 0,9 %). Les captures sont limitées par le cooldown du lasso.
- Missions de course (40 × mult.) et caisses : lots 7 et 6, non faits ; `RunMissions.DEFAULT_REWARD` inchangé. `Breakdown.Total` n'inclut donc pas les pièces de missions.
- Tutoriel : les captures du tutoriel sont payées avec la nouvelle formule (comportement existant conservé, entraînement libre toujours à 0).
- `Profile.MAX_VARIANTS` 128 → 512 (B11) : hors périmètre (Profile).
- `Catalog.Rarities.Uncommon.DisplayName` modifié (libellé affiché seulement).

## Non testable hors Studio
Passage réel d'une zone à l'autre pendant une course (journal `ZoneLog`), affichage de `Breakdown` côté client (non branché sur l'interface), valeurs mesurées de pièces par 1 000 m, distance moyenne et durée d'exploration (hypothèses à remplacer dans `PROFILES` après playtest), `Animal.Zone` des animaux issus des futures îles.
