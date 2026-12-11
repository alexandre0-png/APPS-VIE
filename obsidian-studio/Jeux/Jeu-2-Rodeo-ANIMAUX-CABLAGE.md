# Rodéo : animaux, câblage des FBX et animations (P1, 2026-12-11)

Branche `claude/jeu2-animaux` (base `origin/claude/jolly-cannon-w2wx5h`). Tests Lune : tout vert (`tools/run_tests.sh`, 258 runtime, 46 animrig, 140 fichiers compilés). `stylua --check` et `rojo build` OK. `selene` échoue AVANT et APRÈS ce changement (2716 erreurs d'analyse Luau sur la base) : non significatif.

## Ce qui change
| Sujet | Fichier | Détail |
|---|---|---|
| FBX branchés | `Assets.lua` | Savane v4 : Buffalo, Zebra, Elephant, Giraffe, Lion (v4 119021357725206 à la place du v1). Jungle R1 (v1 approuvés, pas de v4) : Gorilla, Crocodile, Tiger, Rhino. Ostrich, Vulture, Leopard, Hyena, Cheetah, LionAncestral déjà branchés. |
| Échelles | `Assets.AnimalHeight` | Buffalo 4.6 (audit : la bosse masquait le chemin), Zebra 5.9, Elephant 6.8, Giraffe 9.1, Ostrich 5.9, Vulture 3.0 (dimensionné sur l'envergure, ~7 studs), Leopard 4.8, Hyena 5.0, Cheetah 4.8, Gorilla 8.0, Crocodile 2.0, Tiger 5.2, Rhino 5.9. Test : tout animal approuvé a une hauteur. |
| Couleur du suffixe | `PartColor.lua`, `AssetLoader.colorize` | `Nom__RRGGBB` (et `.001`) lu au chargement du gabarit ; matériau Plastic mat. Tous les FBX chargés par `AssetLoader` en profitent (animaux, décor, visiteurs, bateau). |
| Pièces animables | `AnimGroups.lua` | Regroupement par nom français sans accent + position (gauche = +X, avant = −Z) + espèce : Body, Neck, Head, Jaw, EarL/R, Tail, Trunk, LegFL/FR/BL/BR (quadrupèdes) ou LegL/R (Autruche, Vautour, Gorille), ArmL/R, WingL/R. Marquages peints (Tache, Rayure) suivent le corps. Les noms actuels des scripts Blender suffisent : aucun FBX à régénérer. |
| Pivots | `AnimPivots.lua` | Heuristique par boîte englobante du groupe (jambe : haut ; tête : arrière ; aile : racine côté corps...). |
| Rig | `Services/AnimalRig.lua` | À la création d'un animal approuvé (`Track.addAnimal`, sous `pcall`) : Root ancré (pièce Body principale), pièces soudées par groupe, `Motor6D` « J_<Groupe> ». Échec = modèle rigide comme avant. Tag `WRAnimal`, attributs `AnimSpecies/AnimState/AnimSpeed/AnimSeed`. |
| Poses | `AnimProfiles.lua` | 7 archétypes (Quad, Heavy, Feline, Bird, Flyer, Reptile, Primate), profils par espèce (14 + boss), états `idle walk run jump windup dash recover angry buck tame`. Pur, borné, testé. |
| Client | `AnimalAnimator.lua` | `RenderStepped` : écrit `Motor6D.Transform`. LOD : < 70 studs 60 Hz, 70–140 studs 20 Hz, au-delà figé ; 16 rigs pleins (8 mobile). Lancé sous `pcall` depuis `WildRushClient`. |
| Serveur | `Track:Animate` | Écrit l'état depuis `Behaviour` (windup/dash/recover/walk/run/idle, ≤ 1 écriture par changement) et oriente l'animal vers son sens de déplacement (±35°, lissé) au lieu de le faire glisser de face. |

## Orientation FBX
Export Blender : Y haut, `UpAxis 1`, `FrontAxis 2 (+1)`, `CoordAxis 0`, `UnitScaleFactor 1` = convention FBX standard « −Z devant » ; réimport Blender : museau en −Y, queue en +Y. Roblox lit donc l'avant en −Z (comme `ModelFactory`). À CONFIRMER EN STUDIO (aucun moteur Roblox ici).

## Pas fait dans P1 (décisions et suites)
1. **Monture du joueur** : `getMount` utilise toujours `ModelFactory.buildAnimal` (forme procédurale). Brancher le FBX + rig sur la monture demande un point de selle (`SeatPoint`) et la pose assise du cavalier : étape suivante, après validation en Studio du rig sur les sauvages. L'état `buck` (éjection) existe dans `AnimProfiles` mais n'est pas encore piloté.
2. **Zoo** (`BoatFactory`) : toujours procédural, immobile.
3. **Non testable hors Studio** : Motor6D avec Part0 ancré, pivots heuristiques (jambes/tête/ailes), poses lisibles, `Transform` côté client, couleurs en jeu, hauteurs ci-dessus. Si les pivots sont faux, la correction propre est un marqueur `Pivot_<Groupe>__000000` côté Blender (convention du §2.3 de l'audit), sans toucher au code de pose.
4. Vautour très large (2.4 de large pour 1 de haut) : hauteur 3.0 pour ~7 d'envergure ; modèle ailes repliées à produire si cela gêne.
