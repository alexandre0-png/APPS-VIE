# Jeu 2 : Rodéo Stampede — IMPLÉMENTATION REFONTE B (animaux et génération de piste)

Branche `claude/jeu2-refonte-b-animaux` (base `claude/jolly-cannon-w2wx5h`, 9e93032). Source : `Jeu-2-Rodeo-REGLES-DE-BASE.md` (sections B, C), mesures `audit-final/J-mesures-videos-reference.md`, règles publiques `audit-final/I-recherche-rodeo-stampede.md`. Gains inchangés (D11 : une capture rapporte 0 pièce ; récompenses de boss D13 inchangées via `LionBoss.applyVictory`).

## Nouveaux modules
| Module | Rôle |
|---|---|
| `ReplicatedStorage/WildRush/SpawnProgression.lua` | Table UNIQUE espèce → MinDist, MinLevel, Bias, MaxGroup, Flyer, Dormant (62 espèces du catalogue). |
| `ReplicatedStorage/WildRush/TrackChunks.lua` | Pool de 6 blocs de piste (style des rangées d'obstacles), tirés par la graine. |
| `ReplicatedStorage/WildRush/WildMotion.lua` | Mouvement continu des sauvages et vol des oiseaux (pur). |
| `ReplicatedStorage/WildRush/Capture.lua` | Capture par maintien (TameTime), annulations, couleur du cercle. |
| `ReplicatedStorage/WildRush/AngerProfiles.lua` | Colère par espèce (avertissement 1,5 s, effets). |
| `ReplicatedStorage/WildRush/VariantPalette.lua` | Recoloration par pièce selon la variante, éclat doré. |
| `StarterPlayerScripts/TameRing.lua` | Cercle de chargement client (capture, boss, avertissement de colère). |

## 1. Apparition progressive (R1, R24)
Une espèce apparaît si distance de course ≥ MinDist ET niveau d'exploration de son île ≥ MinLevel (`Progress.exploreLevels` : île courante = niveau courant 1-5, île terminée = 99, autre île ouverte = 1). Le serveur la passe dans `run.Cfg.ExploreLevels` → `Segments` → `Spawner`. Sans table de niveaux (outils, tests) : aucun filtrage par niveau (le filtrage par distance reste).

| Île | Espèce (MinDist m / MinLevel) |
|---|---|
| Savane | Buffle 0/1 (Bias 1,6), Zèbre 0/1, Éléphant 300/1 (seul), Autruche 500/2, Girafe 1000/2, Hyène 700/2, Vautour 600/3 (vol), Lion 1000/3, Léopard 1500/4, Guépard 2000/4 |
| Jungle (zone ≥ 1 500 m) | Gorille, Crocodile, Sanglier, Perroquet (vol) 0/1 ; Toucan (vol) 0/2 ; Hippopotame 2000/2 ; Tigre 2000/3 ; Rhinocéros, Jaguar 2500/3 ; Anaconda 3000/3 |
| Montagnes glacées | Chèvre, Lama, Renard, Loup 0/1 ; Yack 0/2 ; Élan 2000/2 ; Lynx, Ours 2500/3 ; Aigle (vol) 3000/3 |
| Terrains polaires | Phoque, Renne, Renard arctique, Lièvre 0/1 ; Morse, Manchot royal 0/2 ; Bœuf musqué 2000/2 ; Harfang (vol), Manchot empereur 2500/3 ; Ours polaire 3000/3 |
| Antique | Cerf, Cheval, Singe, Coq 0/1 ; Tortue, Grue (vol), Pangolin 0/2 ; Minotaure, Panda 2500/3 ; Kirin 3000/3 ; Hydre, Dragon chinois 3500/3 |
| En sommeil | Fennec, Chacal, Faucon, Oryx, Puma, Chauve-souris, Varan, Panthère des neiges, Mouflon, Marmotte, Lagopède : Dormant (jamais en course) |

Rareté avec la distance : poids de rareté (60/25/10/4/1) × (1 + RareGain × min(1, d / 4 000 m)), RareGain = Commun 0, Peu commun 0,15, Rare 0,3, Épique 0,5, Légendaire 0,6. Les variantes (Variants.pick) gardent leur propre rampe (RampDistance 6 000). Test : chaque niveau d'île a assez d'espèces disponibles pour ses objectifs « espèces découvertes/capturées » (aucun blocage).

## 2-4. Spawn naturel, mouvement continu, oiseaux (R2-R5)
- Densité : 6 → 7,5 animaux par segment de 150 m (4 → 5 / 100 m) sur 40 segments ; MaxPerSegment 8 × anneau 5 = 40 modèles par joueur (inchangé).
- Groupes (tirage 30/38/21/11 %, mesuré après MaxGroup et placement sur 200 graines) : **seul 49 %, paire 33 %, trio 14 %, groupe de 4 4 %** ; éléphants, oiseaux, félins rares seuls.
- Membres : décalage latéral 3-6 studs, profondeur 6-12, jamais trois alignés (aire mini), espacement ≥ 7 studs entre deux corps, ≥ 12 en file ; X continu ±19,5.
- Atterrissabilité : test sur 200 graines (piste réelle, 6 segments) : depuis le centre de chaque animal ET 8 points à 3 studs, `Flight.pickTarget` et `Flight.diveTarget` choisissent cet animal.
- Mouvement (WildMotion) : vitesse propre = frac × vitesse du joueur, frac ∈ [0,10 ; 0,30] par individu (graine), × vitesse d'espèce/40 bornée, ±0,04 dans un groupe ; plancher 3 studs/s ; dérive sinusoïdale 1,2-3,5 studs, période 3,5-7 s, ≤ 4 studs/s ; contournement doux des obstacles (24 studs devant, 9 studs/s) ; séparation (aucun ne rattrape un autre à < 9 studs). Le joueur n'est JAMAIS lu (ni fuite, ni esquive, ni charge : Behaviour n'est plus utilisé par la piste).
- Animation : état `walk` (< 6 studs/s) ou `run`, AnimSpeed = vitesse / 24 (cadence = vitesse réelle).
- Recyclage : un segment derrière le joueur garde son emplacement tant qu'un de ses animaux est encore devant le cavalier (`Track` : animalsAhead) ; budget inchangé.
- Oiseaux : altitude 10-16 studs, oscillation ±0,8, tangage 0,12 rad, traversée en diagonale 5 studs/s, ombre au sol (`WRShadow`). Ciblage planaire inchangé (la hauteur ne gêne pas l'accroche). Décor : `VultureMound` (vautour perché sur termitière, plans 2 et 3, non capturable).

## 5. Obstacles naturels en blocs (R8, R13, R51)
- Savane : Boulder (rocher bas, se saute), Rock (termitière voxel), Tree (acacia : couronne + tronc) ; plus de clôture.
- Blocs `TrackChunks` : Plaine, Bosquet, Termitières, Éboulis, Clairière, Défilé (Block 0,6-1,1, Cluster 0,15-0,55, Tall 0,3-0,7). Obstacles décalés ±3 en profondeur, ±1 dans leur couloir, petits amas (2,5 studs) dans le même couloir ; écart de rangées +0..6 ; RowBand 6 vérifié par `validateChain`. Le couloir du chemin reste libre aux raccords.
- MinRowSpacing / RowSpacingHard 36 → 46 (rangées épaisses : même temps de manœuvre au pire cas).
- Zone de départ : première rangée ≥ 90 m avec les deux couloirs centraux libres ; aucune caisse avant 30 m.
- Falaises : `Scenery.FootOverlap` 6 → 0 (aucun décor dans un mur), `PlainMinScale` 0,55 → 0,3 ; test géométrique pur (Canyon.innerOver) : 0 intrusion.

## 6. Capture (R21)
TameTime (s) = difficulté catalogue + 1 : Buffle/Zèbre 3 s, Girafe/Autruche/Hyène 4 s, Éléphant/Vautour 5 s, Lion/Guépard 6 s ; boss 10 s (≥ 8). Plancher 2 s, toujours < AngerTime. Atterrissage = `Mounted` (monture changée, cercle démarre) ; complet = `Captured` (Dex, variantes, Progress.onCapture/addCapture, toast, son). Annulé par saut (`released`), changement de monture (`switched`), mort (`death`) → `TameCancel`. `CaptureLevel` garde la difficulté brute pour `Flight.holdTime`.

## 7. Colère par espèce (R20) — AngerProfiles
| Espèce | Effet | Valeurs |
|---|---|---|
| Buffle, Zèbre (défaut) | buck (ruade) | 1,2 s |
| Éléphant | throw (saut forcé vers l'avant) | portée ×1,3 |
| Girafe | throw | portée ×1,5 |
| Autruche | sprint | ×1,4 pendant 3 s |
| Vautour, Aigle, Harfang | wobble | ±6 studs, 1,2 Hz, 2,5 s |
| Perroquet, Toucan, Grue | wobble | ±5 studs |
| Lion | eat | ×0,6 pendant 2,5 s puis mange l'animal le plus proche devant (≤ 16 studs) |
Délai = AngerTime du catalogue (inchangé) ; avertissement `AngerWarn` 1,5 s avant (anneau rouge clignotant, TameRing). La colère n'est jamais une défaite (seul un saut forcé raté applique la règle habituelle « animal raté »).

## 8. Boss (R22)
`LionBoss.startDistance` : jamais avant `GameConfig.Boss.MissionDistance` = 1 500 m (500 avant), et seulement si mission boss active OU (niveau d'exploration ≥ 5 ET boss « new » disponible). Après les points de vie : phase `capture` de `LionBoss.CAPTURE_TIME` = 10 s en selle (un saut remet à zéro), grand anneau client, puis `Defeated` → toast « BOSS CAPTURÉ ! ». Un seul boss par course. Récompenses inchangées.

## 9. Variantes (R23)
`AssetLoader.colorizeVariant` (modèles approuvés, sauvages et montures) : pièces `__RRGGBB` → Main ombrée / Dark pour cornes, sabots, crinière… ; yeux inchangés ; `VariantPalette.Overrides[variantId][pièce]` pour les palettes des ateliers ; sans pièce nommée → teinte de repli 60 %. Attributs `VariantId`, `VariantPalette`, `VariantGlow`. Buffle doré : Main (226,176,48), Dark (255,224,110) + PointLight dorée (aussi les Légendaires et les formes procédurales).

## Tests
`tests/refonteb.luau` (32) et `tests/refontebrun.luau` (57) ; tests mis à jour : spawn (densité 4-5/100 m, écart irrégulier), assetgauge (acacias décor + piste), capacity (TameTime = difficulté + 1), run (rangée épaissie), runtime (bot : attend Mounted puis la fin du cercle ; recherche latérale fine ; ne longe pas le bord ; message Mounted côté client), ReviveView (epsilon d'arrondi du compte à rebours).

## Vérifié seulement par simulation / faux runtime (pas dans Studio)
- Rendu et réplication du mouvement (PivotTo serveur à chaque Heartbeat, sans interpolation client) : saccade possible, à mesurer dans Studio.
- TameRing, ombre des oiseaux, éclat doré, couleurs de variante sur les vrais FBX (faux runtime : objets factices).
- Animation de course des rigs (AnimSpeed) ; colère « throw » et « eat » jouées par le serveur réel ; boss roaming en course normale.
