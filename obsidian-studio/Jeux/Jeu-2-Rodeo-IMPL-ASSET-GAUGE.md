# Jeu 2 Rodéo : garde-fou des modèles importés (AssetGauge)

Branche `claude/jeu2-assets-gauge` (base `claude/jolly-cannon-w2wx5h`). Corrige l'audit `audit-final/E-assets-rendu.md`.

## Ce qui change

| Point | Correctif | Fichiers |
|---|---|---|
| E3/§4 garde-fou | `AssetGauge` (pur) + `AssetLoader.guard` : pivot au centre-bas, avant = -Z (attribut `FrontAxis` ou table `AssetGauge.FrontAxis[id]`), échelle relative, nouvelle mesure, physique par famille, `ModelStreamingMode = Atomic` (Animal, Boss), un seul `warn` par id, ligne `[AssetGauge]` si `Launch.Flags.DIAGNOSTICS` | `AssetGauge.lua`, `AssetLoader.lua` |
| Sites remplacés | canon (`CANNON_TARGET` 12), enclos (ex-`fitLongest`), bateau, visiteurs, décor (`Scenery.assetSizeOk` délègue, `SceneryClient`), montures, boss, animaux sauvages | `Track.lua`, `BoatFactory.lua`, `SceneryClient.lua`, `WildRushServer.server.lua` |
| E1 animation | distance depuis le CAVALIER ; < 90 studs 60 Hz, 90-120 20 Hz, 120-160 8 Hz sans ombre, > 160 figé ; 30 rigs animés au plus | `AnimLod.lua`, `AnimalAnimator.lua` |
| E2 selle | `SeatY` = dos = hauteur réelle x `SeatPose.SeatFraction` (Quad 0,72, Heavy 0,78, Félin 0,80, Reptile 0,85, Primate 0,70, Oiseau 0,55, Rapace 0,70 ; girafe/élan/lama/kirin/minotaure 0,62, cerf/renne/oryx 0,65, cheval 0,68, buffle 0,80, grue 0,50) | `SeatPose.lua` |
| E4 boss | modèle de l'id, sinon de l'espèce ; hauteur bornée à 14 ; repli procédural mesuré (plus de x2,2) ; tourné vers le cavalier ; `AnimalHeight.LionAncestral = 9` | serveur, `Assets.lua` |
| E5 animaux | hauteur >= 2,8 (6 espèces relevées), longueur <= 11,5 (panthère des neiges 4,4, jaguar 4,7, puma 4,6, hippo 5,3, ours polaire 5,4), même couloir >= 12 studs | `Assets.lua`, `Spawner.lua` |
| E6 budget | anneau de piste 5 emplacements (le 6e ne servait jamais) : 8 x 5 = 40 modèles, comme le commentaire | `Track.lua` |
| E8 surbrillances | <= 31 par client : lasso, puis les siennes, puis les autres par distance | `HighlightBudget.lua` |
| E9 zoo | modèle approuvé (<= 10 studs) ou forme par archétype (oiseau générique ajouté) ; promenade bornée (`HubWanderHalf`) | `BoatFactory.lua`, `HubZoo.lua`, `ModelFactory.lua` |
| E10, E14 | acacias réduits à la place (échelle >= 0,55) ; `CaptureAnnounce` non requêtable | `Scenery.lua`, `RaceFX.lua` |

Tests : `tests/assetgauge.luau`, `tests/seatpose.luau`, `tests/animlod.luau`.

## Vérifié seulement par faux modèles (jamais vu en Studio)

- Pivot réel des FBX, orientation réelle (-Z ?), hauteur réelle du dos : à lire dans les lignes `[AssetGauge] id=... size=... fit=... pivot=... front=... head=...` de la console (DIAGNOSTICS). `pivot=` = décalage du pivot d'origine par rapport au centre-bas ; `head=+Z` signale un modèle à l'envers : ajouter `AssetGauge.FrontAxis[id] = "+Z"`.
- Rendu (ombres, Highlight, Motor6D, streaming Atomic), nombre de pièces des modèles v4 (borne Animal : 80).

## Non fait

- `Workspace.StreamingEnabled` explicite (décision de place : risque sur le hub à 1 500 studs).
- Carte `IslandMap` (E12), anneau de cible (E15).
