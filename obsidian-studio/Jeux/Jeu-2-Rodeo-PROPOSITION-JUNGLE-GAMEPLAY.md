# Rodéo : proposition de valeurs de gameplay, Jungle (à valider)

Statut : PROPOSITION. Rien n'est câblé. Les quatre espèces déjà au catalogue (Gorille, Crocodile, Tigre, Rhinocéros) ne changent pas. Cette proposition ajoute les six espèces du Dex encore non jouables.

Identifiants des modèles : aucun modèle approuvé pour ces espèces. Elles restent en forme procédurale (repli Tigre) tant qu'aucun modèle n'est approuvé.

## Format (identique aux espèces existantes)

Catalogue : `Speed` (30 à 55), `Capture` (1 à 5), `ZooPerMin` (2 à 14), `AngerTime` (9 à 16), capacité (`CapacityId` / `CapacityValue` / `CapacityDuration` / `CapacityLabel`).
Local : `Color` (RGB), `RideHeight`, `Reward` (25 à 110), `Power`, `Behaviour` (wander | flee | charge | stay).
Capacités utilisables : CoinBonus, LateralSpeed, HighJump, BreakWood, StartBoost, BreakObstacle, LeapSprint, ChargeBreak, WaterCrossing.

## Propositions

| Espèce | Rareté | Speed | Capture | ZooPerMin | AngerTime | Capacité | Color | RideHeight | Reward | Power | Behaviour |
|---|---|---|---|---|---|---|---|---|---|---|---|
| Hippopotame | Uncommon | 32 | 3 | 4 | 15 | WaterCrossing 1 | 120,120,135 | 5.0 | 40 | Water | wander |
| Jaguar | Rare | 50 | 4 | 8 | 10 | LeapSprint 0.25 / 3 s | 190,150,70 | 5.0 | 60 | Sprint | charge |
| Perroquet | Common | 36 | 2 | 2 | 13 | LateralSpeed 0.10 | 60,170,80 | 3.8 | 25 | Jump | wander |
| Sanglier | Common | 40 | 2 | 3 | 12 | BreakObstacle 0.5 | 90,70,55 | 3.2 | 25 | Strength | charge |
| Toucan | Common | 36 | 2 | 3 | 13 | HighJump 1.3 | 30,30,30 | 3.6 | 30 | Jump | wander |
| Anaconda | Rare | 34 | 4 | 8 | 14 | WaterCrossing 1 | 70,110,50 | 2.0 | 60 | Water | wander |

## Justification par valeur

- **Hippopotame, WaterCrossing et Water** : animal de rivière, capacité de traversée existante. Vitesse basse (32), anger long (15) : il ne charge pas vite. Capture 3 (Uncommon).
- **Jaguar, Speed 50 et LeapSprint 0.25** : félin rapide, bond et sprint plus court que le Lion (0.30) pour ne pas dépasser la savane. Rare, donc Capture 4 et ZooPerMin 8, comme le Vautour et le Léopard. Charge, comme le Léopard.
- **Perroquet, Common et LateralSpeed 0.10** : oiseau agile, vitesse modeste, capture facile (2), rapporte peu (25).
- **Sanglier, BreakObstacle 0.5 et charge** : charge du sanglier, casse un obstacle sur deux, comme l'Hyène. Commun, Capture 2.
- **Toucan, HighJump 1.3 et Jump** : saut amélioré comme la Girafe, sur un oiseau petit et commun.
- **Anaconda, WaterCrossing et stay-like wander** : serpent de rivière, rare, rapporte 60. RideHeight 2.0 : ventre près du sol. Behaviour wander, pas de charge.
- **Couleurs** : ocre et gris pour l'hippopotame, brun pour le sanglier, vert pour le perroquet et l'anaconda, noir pour le toucan. À vérifier à l'écran.

## Points à trancher

1. Le Dex nomme « Alligator » l'espèce « Crocodile » de la Jungle (noms différents, même espèce). À confirmer, pour ne pas dupliquer.
2. La Jungle ne compte aujourd'hui que quatre espèces jouables ; cette proposition en ajoute six. Les niveaux de Jungle (Tables.Jungle) attendent dix espèces : vérifier la progression après câblage.
3. Les boss de la Jungle (24 boss, données seulement) ne sont pas branchés. Ils restent à relier après validation des espèces.
4. Aucun modèle approuvé : les six espèces restent en forme procédurale (repli Tigre).
