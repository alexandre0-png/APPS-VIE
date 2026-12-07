# Rodéo : proposition de valeurs de gameplay, 5 espèces savane (à valider)

Statut : PROPOSITION. Rien n'est câblé. Les valeurs sont à valider ou corriger par l'utilisateur avant toute modification de `Catalog.lua`, `AnimalConfig.lua`, `ZooData.lua` ou `Dex.lua`.

Identifiants des modèles : version v4 approuvée (2026-12-07). Déjà inscrits dans `Assets.Animals` (commit f87ecf7), inertes tant que les espèces ne sont pas au catalogue.

## Format (identique aux espèces existantes)

Catalogue (`Catalog.lua`) : `Speed` (vitesse, 30 à 55 dans l'existant), `Capture` (difficulté 1 à 5), `ZooPerMin` (revenu zoo par minute, 2 à 14), `AngerTime` (temps avant colère, 9 à 16), `CapacityId` / `CapacityValue` / `CapacityDuration` / `CapacityLabel`.

Local (`AnimalConfig.lua`) : `Color` (RGB), `RideHeight` (hauteur de monte), `Reward` (pièces, 25 à 110 dans l'existant), `Power`, `Breaks`, `AngerRateMult`, `Behaviour` (wander | flee | charge | stay).

Capacités existantes utilisables : CoinBonus, LateralSpeed, HighJump, BreakWood, StartBoost, BreakObstacle, LeapSprint, ChargeBreak, WaterCrossing.

## Propositions

| Espèce | Rareté | Speed | Capture | ZooPerMin | AngerTime | Capacité | Color | RideHeight | Reward | Power | Behaviour |
|---|---|---|---|---|---|---|---|---|---|---|---|
| Autruche | Uncommon | 50 | 3 | 4 | 11 | LeapSprint 0.20 / 3 s | 150,120,85 | 5.2 | 35 | Sprint | flee |
| Vautour | Rare | 44 | 4 | 8 | 14 | à trancher (voir ci-dessous) | 95,75,60 | 4.4 | 55 | Jump | wander |
| Léopard | Rare | 52 | 4 | 8 | 9 | ChargeBreak 0.5 | 200,160,80 | 5.0 | 60 | Sprint | wander |
| Hyène | Uncommon | 40 | 3 | 4 | 12 | BreakObstacle 0.5 | 150,125,95 | 4.8 | 40 | Strength | wander |
| Guépard | Epic | 58 | 5 | 14 | 10 | LeapSprint 0.35 / 4 s | 215,175,95 | 5.0 | 100 | Boost | charge |

## Justification par valeur

- **Autruche, Speed 50** : course très rapide mais pas un sprint de félin ; sous le Lion (52) et le Guépard (58). Capture 3 car la rareté est Uncommon.
- **Autruche, capacité LeapSprint 0.20 / 3 s** : la spec dit « très rapide après une période de course » ; LeapSprint est l'existant le plus proche (sprint temporaire). Valeur réduite à 0.20 pour rester sous le Lion et le Guépard. Limite : la spec parle d'une course préalable, pas d'un bond ; un nouveau type de capacité (`RunUp`) serait plus fidèle et demanderait du code.
- **Autruche, Behaviour flee** : elle s'enfuit, cohérent avec sa méfiance. Power Sprint.
- **Vautour, Speed 44** : vol plané, pas de course rapide au sol. Capture 4 et ZooPerMin 8, comme les espèces Rare (Éléphant, Rhinocéros).
- **Vautour, capacité à trancher** : la spec dit « planeur, survol ». Aucune capacité existante ne représente le survol. Options : (a) `WaterCrossing` (traverse sans chute, déjà présent, proche du survol de rivière) ; (b) un nouveau type `FlyOver` à coder. Je propose (a) pour l'instant, à valider.
- **Vautour, RideHeight 4.4 et échelle** : le modèle est très large (ratio 2,4 pour 1). La mise à l'échelle se règle dans la config de l'espèce, pas dans le modèle, comme indiqué par la session Blender.
- **Vautour, Power Jump, Behaviour wander** : il plane sans fuir ni charger.
- **Léopard, Speed 52** : félin très rapide sur courte distance, égal au Lion (52). Anger 9, le plus court de la savane : il réagit vite.
- **Léopard, ChargeBreak 0.5** : attaque en charge, brise un obstacle sur deux, comme les espèces de charge du catalogue.
- **Hyène, Speed 40, Capture 3** : charognarde, rapide sans être fine, rareté Uncommon.
- **Hyène, BreakObstacle 0.5, Power Strength** : force de meute, cassage d'obstacles comme le Gorille.
- **Guépard, Speed 58 et Capture 5** : espèce la plus rapide du catalogue. Capture 5 comme le Lion, rareté Epic.
- **Guépard, ZooPerMin 14 et Reward 100** : revenu maximal du zoo (Lion = 14). Reward 100, proche du Lion (110), car rareté Epic.
- **Guépard, LeapSprint 0.35 / 4 s** : bond et sprint plus fort que l'Autruche, durée plus longue, comme le Lion en démarrage.
- **Guépard, Behaviour charge** : chasseur de vitesse.
- **Couleurs** : tons proches des modèles v4 (pelage ocre, brun, tacheté). Vérifier à l'écran après câblage.
- **RideHeight** : entre 4,4 (vautour, plus bas) et 5,2 (autruche, long cou) selon la morphologie. À régler en Studio.

## Points à trancher avant câblage

1. Capacité du vautour : `WaterCrossing` (proposé) ou nouveau type `FlyOver`.
2. Capacité de l'autruche : `LeapSprint` 0.20 (proposé) ou nouveau type `RunUp`.
3. Valeurs chiffrées : toutes à valider ou corriger.
4. Ajout au catalogue : cela modifie le test « île 1 : 5 espèces » (`tests/catalog.luau`) et la progression des niveaux, à mettre à jour en même temps.
