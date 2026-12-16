# Jeu 2 : Rodéo / WILD RUSH — Graphismes 2 : rendu global des courses

Demande répétée : « Améliorer les graphismes » (courses, éléments, bateau ; « qualité graphique moyenne »). Les animaux, le bateau et les obstacles venaient d'être refaits. Cette passe porte sur le **rendu global des courses** avec la caméra v98 S5 (40°, FOV 38, ~253 studs de sol visibles devant en portrait).
Base : `claude/jolly-cannon-w2wx5h` (e231146), branche `graphismes2`. **Rien n'a été vu dans Studio** : les valeurs viennent du plan pur (tests Lune), des mesures CIELAB et d'un rendu Blender en boîtes (`jeu-2-rodeo/art/out/preview/graphismes2/course_plan_6iles.png`), sans l'éclairage Roblox.

## Contraintes tenues
- La lisibilité passe avant tout : obstacles et animaux restent les éléments les plus contrastés. `tests/obstaclelook.luau` est inchangé et vert. Les nouvelles teintes de sol sont ajoutées à `ObstacleLook.floorTones`, donc **ce test les contrôle aussi**.
- Rien dans le couloir à part du plat (dalles ≤ 0,12) et des détails minuscules du plan 1. Rien dans un mur de falaise (test géométrique pièce par bloc).
- Budgets : PC 600 et mobile 180, inchangés. Bloom toujours coupé. Brume plafonnée (RunCaps inchangés). Verdict RenderDiag OK sur les 6 zones de course (5 îles), en portrait et en paysage, en qualité haute et basse.
- `Assets.Decor` n'est pas redéclaré : les 5 nouveaux modèles sont branchés par affectation de clés, avec un repli procédural.
- Fichiers d'interface (UiKit, MissionsUI, AlbumUI, ZooUI, ShopUI, CalendarUI, CrateUI, HudLayout) : non touchés. Le client racine (`WildRushClient.client.lua`) n'est pas modifié non plus.

## 1. Sol : dégradé par île, chemin de galop, dalles (`Scenery.lua`)
Le dégradé va du centre vers les falaises : **chemin de galop** (Lane, centre) → sol de base → **bande de bord** (Edge, 5 studs, vers l'herbe, la neige ou la pierre) → **bordure assombrie** au pied (Verge × 0,9 : ombre douce, sans pièce de plus).
- `Lane` : bande de 13 studs plus un débord irrégulier de 3,5 × 40-80 studs d'un côté. Son décalage latéral est une fonction continue (±1,2 stud), et le raccord entre deux segments reste ≤ 1,2 stud. Hauteur 0,03. Le chemin s'arrête au mur transversal du tutoriel.
- Les traces de galop (Trail) suivent désormais le chemin, à ±4 studs de son axe, comme des ornières. Leur dessus passe de 0,025 à 0,05 pour rester au-dessus du chemin.
- `Slabs` : motif de dalles de l'île en 2 × 2, deux tons, joints dans la couleur du sol. Un motif par segment sur PC, aucun sur mobile.
- PC : 4 → 3 taches d'herbe et 8-12 → 6-10 détails par segment, pour faire de la place.

| Île | Chemin (Lane) | Bord (Edge) | Dalles (Tile / Tile2) | ΔL* mini contre obstacles (seuil pierre 25) |
|---|---|---|---|---|
| Savane | terre battue rousse 187,164,111 | herbe 185,186,120 | boue séchée 182,157,107 / 207,197,143 | 29 (dalle sombre / ardoise) |
| Jungle | boue tassée 107,119,73 | 80,124,72 | pierres moussues 94,127,89 / 123,143,93 | 32 |
| Montagnes glacées | neige tassée ~197,211,223 | pierre 163,181,196 | plaques de glace 191,210,225 / 159,179,198 | 37 |
| Terrains polaires | neige damée ~224,236,250 | 203,224,245 | banquise 212,231,250 / 186,213,240 | ≥ 47 |
| Olympe | voie poudreuse ~207,187,149 | 211,198,162 | marbre 232,223,200 / 211,198,166 | ≥ 40 |
| Grande Muraille | route de terre 160,148,119 | herbe jade 136,143,116 | pavage 163,158,140 / 138,134,118 | 30 |

## 2. Falaises
- Strates plus contrastées : la strate du milieu est plus claire et la plus haute plus sombre (≥ 8 de L* entre les extrêmes, sur chaque île). Valeurs d'avant gardées en commentaire dans `Scenery.lua`.
- **Arêtes éclaircies** (`Lip`) : bande claire de 1,3 × 0,4 posée **sur** le dessus de la première strate, au bord intérieur (35 % des tranches sur PC). **Franges de terrasse** (`Fringe`) : 1,8 × 0,55 au bord de l'herbe du sommet, végétation plus sombre ou corniche de neige bleutée (30 %). Elles sont plus étroites que le recul de la strate suivante (≥ 3), donc jamais dans un mur.
- **Variété de hauteur** sur les sommets : rochers de fond en strates (BackRock, ~10 à 13 studs) en Montagnes glacées, Terrains polaires, Olympe et Grande Muraille, et colonnes brisées en Olympe.
- Non retenu : modifier `Canyon` (hauteurs, tranches). La géométrie des murs reste couverte par les tests `canyon` et `refonteb`, inchangés.

## 3. Horizon, soleil, grading (`LightingProfiles.lua`, `BiomeLighting.lua`)
Nouveau champ `Sun { Latitude, Size }`, appliqué à `Lighting.GeographicLatitude` et `Sky.SunAngularSize`. Les valeurs neutres sont celles par défaut de Roblox (41,73 / 21). Au hub, le lieu garde ses valeurs, relevées au démarrage. Heures et luminosités inchangées (épinglées).

| Île | Saturation av. → ap. | Contraste | Teinte (Tint) | Exposition | Nuages Cover | Soleil lat. / taille |
|---|---|---|---|---|---|---|
| Savane | 0,15 → 0,17 | 0,05 → 0,07 | 255,247,230 → 255,244,224 | 0,12 → 0,10 | 0,50 → 0,45 | 28 / 16 |
| Jungle | 0,18 → 0,19 | 0,05 → 0,07 | 232,255,228 → 236,255,228 | 0,08 | 0,62 | 12 / 14 |
| Montagnes glacées | 0,10 → 0,12 | 0,05 → 0,07 | inchangée | 0,05 | 0,55 | 50 / 12 |
| Terrains polaires | 0,08 → 0,10 | 0,04 → 0,06 | 236,240,255 → 240,240,255 | 0,05 | 0,45 | 64 / 24 (soleil bas, ombres longues) |
| Olympe | 0,14 → 0,16 | 0,05 → 0,07 | 255,249,234 → 255,247,230 | 0,08 | 0,38 | 37 / 16 |
| Grande Muraille | 0,14 → 0,16 | 0,05 → 0,07 | 255,242,226 → 255,238,218 | 0,10 | 0,50 | 40 / 20 |

- Le dégradé du ciel et les nuages restent ceux de v95 (Atmosphere et Terrain.Clouds, PC seulement). Brume : RunCaps inchangés (Density 0,06, Haze 0,2), Bloom coupé.
- Lointain : inchangé (plaine basse + 8 collines, PC).
- Ombres : `ShadowSoftness` reste à 0,65 sur PC (valeur épinglée) et à 0 sur mobile. Les ombres sont rendues plus lisibles par le soleil propre à chaque île et le contraste à 0,07, pas par la netteté des bords.

## 4. Vie
- **Herbes qui bougent** (PC) : touffes, herbes, fougères et touffes fleuries s'inclinent au plus de 5,2° autour de leur pied. Le mouvement suit une rafale lente, avec une phase propre à chaque touffe. Au plus 40 touffes animées, à 15 Hz, dans un rayon de 160 studs. Les touffes Blender sont déplacées avec `PivotTo` autour du pied. Désactivé sur mobile (`DeviceProfile.QUALITY.Low.GrassSway = false`).
- **Oiseaux d'ambiance en vol** (PC) : 3 oiseaux de 2 ailes plates sombres, en cercles lents de 14 à 26 studs, 70 à 190 studs devant le cavalier, entre 44 et 60 studs d'altitude (toujours au moins 10 studs au-dessus des falaises les plus hautes). Battements par salves, cap tangent au vol. Ils comptent dans l'horizon (6 pièces). Aucun sur mobile.
- Météo (IslandFx) : +1 particule/s par île (5 / 7 / 11 / 14 / 4 / 6), pollen plus doré, feuilles plus opaques (Alpha 0,15 → 0,10). Plafonds tenus : PC 14/s et 84 particules vivantes, mobile 5/s et 30.

## 5. Modèles Blender (lot `graphismes2`, `blender/v5_graphismes2.py`)
Tous sont « Approved » (`art/out/graphismes2/ids_graphismes2.json`) et branchés par affectation dans `Assets.lua`.

| Modèle | Id | Type / îles | Pièces / triangles | Hauteur |
|---|---|---|---|---|
| decor_flower_tuft | 87815394984489 | FlowerTuft (plan 1) : Savane, Jungle, Olympe, Grande Muraille | 6 / 284 | 1,25 |
| decor_rock_back | 78792109949817 | BackRock (sommets) : Olympe, Grande Muraille | 5 / 440 | 9,8 |
| decor_rock_snow | 126170200616434 | BackRock : Montagnes glacées, Terrains polaires | 4 / 528 | 9,9 |
| decor_ice_crystal | 71716025553759 | IceSpike : Montagnes glacées, Terrains polaires | 4 / 204 | 6,4 (mis à 6,6 × échelle : `AssetH`) |
| decor_column_broken | 130269783763726 | BrokenColumn : Olympe | 3 / 520 | 7,5 |

Rendus relus (`art/out/preview/graphismes2/graphismes2_planche.png`) :
- les touffes fleuries sont lisibles (trois fleurs voxel) ;
- les cristaux de glace sont propres ;
- la première version des rochers ressemblait à une « pièce montée » : elle a été refaite avec des strates décalées, une aiguille latérale et des rebords de mousse ou de neige ;
- les cannelures de la colonne sont peu visibles (point faible).

Chaque modèle tient dans l'emprise que réserve sa recette, à toutes les échelles, et passe le garde-fou Decor.

## 6. Budgets (mesures Lune, 6 îles)
| | PC (High) | Mobile (Low) |
|---|---|---|
| Budget | 600 (inchangé) | 180 (inchangé) |
| Horizon + lointain + oiseaux | 32 + 24 + **6** = 62 | 15 + 6 + 0 = 21 |
| Pièces par segment (moyenne) | 122,1 → **130,4** | 38,5 → 38,6 |
| Pire fenêtre + horizon | 544 + 56 → 536 + 62 = **598** | 156 + 21 = **177** |

Sur mobile, le chemin de galop (1 pièce) est posé en priorité (juste après les falaises) : un caillou ou une touffe en moins dans les segments pleins. Sur PC, ordre de priorité : falaises, terrasses, chemin, plaine, bordures, bandes, taches, fissures, sommets, arêtes, traces, dalles, détails, lianes.

## 7. Tests
- `tests/graphismes2.luau` (338 contrôles) :
  - éclairage borné par île, soleil, grading, repli mobile, plafonds de course ;
  - chemin présent dans chaque segment, centré, plat et continu ;
  - bandes de bord, dalles, arêtes et franges posées sur un bloc ;
  - aucun décor dans un mur (pièce par bloc) ni dans le couloir ;
  - ΔL* des 4 nouvelles teintes ≥ 25 (seuil « pierre » d'ObstacleLook) contre **tous** les obstacles, et chemin visible sur le sol (ΔE ≥ 6) ;
  - budgets 600 / 180 par île ;
  - herbes et oiseaux bornés, repli mobile ;
  - modèles (Approved, affectation, garde-fou, emprise) ;
  - verdict RenderDiag simulé : 6 zones × portrait / paysage × PC / mobile.
- Tests élargis, sans les affaiblir :
  - `ObstacleLook.floorTones` inclut Lane, Edge, Tile et Tile2, donc `obstaclelook.luau` contrôle plus de teintes ;
  - `art_decor.luau` accepte aussi les ids « Approved » du fichier d'ids du lot graphismes2. L'exigence est la même (Approved dans le fichier d'ids d'un lot).
- Tous les autres tests sont inchangés et verts : `tools/run_tests.sh` rc=0, `stylua --check src`, `rojo build`.
- Dans `graphismes2.luau`, une tolérance est documentée : la congère de sommet (demi-boule existante) s'enfonce de moins d'un stud dans la terrasse qui la porte.

## 8. Risques / à vérifier dans Studio
- **Scintillement (z-fighting)** de couches plates proches à ~230 studs : chemin 0,03, traces 0,05, fissures 0,04, bordure 0,06, dalles 0,07, taches 0,08-0,12. Si le chemin scintille avec le sol du serveur, monter `Scenery.Lane.Top` à 0,05.
- **Latitude du soleil** : la direction réelle (sud ou nord par rapport à la caméra qui regarde vers -Z) n'a pas été vue. Si les ombres tombent mal (dans l'œil, ou cachées derrière les obstacles), ajuster `Sun.Latitude` dans `LightingProfiles`.
- Contraste 0,07 et saturation + 0,02 : la savane peut paraître un peu dure. Revenir à 0,05 île par île si besoin. L'exposition de la savane est déjà baissée à 0,10.
- Le chemin de terre battue de la savane (roux) peut paraître trop marqué. On l'atténue en baissant le mélange 0,45 dans `ground()` ou la teinte `Lane`.
- Oiseaux : 2,4 studs d'envergure, vus à 200-250 studs, ils peuvent sembler minuscules ou trop sombres sur la neige. Ils sont cosmétiques et coupés sur mobile.
- Herbes animées : `PivotTo` sur au plus 40 modèles à 15 Hz. Coût CPU à mesurer sur un PC modeste.
- « Contours sombres légers » de la planche : rien de plus que les ombres de pied des obstacles (ObstacleLook) et le contraste. Pas de Highlight (limite de 31, coût mobile).
- Les modèles coûtent leur vrai nombre de pièces côté client. Le budget est tenu par construction (`state.Alive`), mais quelques détails de plus peuvent être coupés.
