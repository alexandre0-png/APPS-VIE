# Rodéo : implémentation des retours de test v95

Retours sources : `Jeu-2-Rodeo-RETOURS-TEST-V95.md`. Chaque atelier complète sa section.

## Graphismes

Retour R10 (hors caméra) : « la qualité graphique des courses est moyenne ». Cible : planche `reference-rodeo/art_planche_style_cible.jpg` (style chaud et brillant, couleurs saturées douces, ombres claires, ciel bleu pâle). Aucune règle de jeu changée. **Rien n'a été vu dans Studio** : valeurs de départ à régler à l'œil.

### Rappel de la caméra de course actuelle
Pitch 60°, FOV 55, distance 50 (paysage) à 160 (portrait) : la vue est presque plongeante. On voit surtout le sol de la plaine (±40 studs), le pied et les strates des falaises, les terrasses. Le ciel, les nuages et le lointain ne se voient presque pas avec ce cadrage ; ils serviront si la caméra est abaissée (atelier caméra, R10).

### 1. Éclairage par île (`LightingProfiles.lua`, appliqué par `BiomeLighting.lua`)
Heures inchangées (figées par `tests/environment.luau`). Nouveaux champs : `ColorShiftTop` / `ColorShiftBottom` (Lighting.ColorShift_*), `Exposure` (ExposureCompensation), `SunRays { Intensity, Spread }`, `Clouds { Cover, Density, Color }` (Terrain.Clouds).

| Île | Heure | Brightness (avant) | Ambient / OutdoorAmbient | ColorShiftTop | Expo | Saturation / Contraste | SunRays | Nuages (Cover / Density) |
|---|---|---|---|---|---|---|---|---|
| Savane | 14,0 | 2,9 (2,5) | 140,126,102 / 186,170,142 | 255,232,190 (or) | 0,12 | 0,15 / 0,05 | 0,04 | 0,50 / 0,40 |
| Jungle | 11,0 | 2,6 (2,2) | 72,104,76 / 118,146,108 | 230,250,200 | 0,08 | 0,18 / 0,05 | 0,05 | 0,62 / 0,50 |
| Montagnes glacées | 9,0 | 3,0 (3,0) | 112,126,152 / 156,170,200 | 236,244,255 | 0,05 | 0,10 / 0,05 | 0,05 | 0,55 / 0,45 |
| Terrains polaires | 8,0 | 2,8 (2,7) | 132,144,172 / 176,188,214 | 255,226,214 (aube rosée) | 0,05 | 0,08 / 0,04 | 0,06 | 0,45 / 0,35 |
| Olympe | 13,0 | 3,1 (3,1) | 132,120,100 / 180,168,142 | 255,240,212 | 0,08 | 0,14 / 0,05 | 0,04 | 0,38 / 0,30 |
| Grande Muraille | 17,0 | 2,7 (2,4) | 110,108,92 / 156,150,128 | 255,210,160 (ambre) | 0,10 | 0,14 / 0,05 | 0,06 | 0,50 / 0,40 |

Ombres douces inchangées (ShadowSoftness 0,65). Hub et régions en sommeil : champs v95 neutres (aucun effet) ; au démarrage, le hub relève les valeurs du lieu (ColorShift, exposition, nuages existants) pour y revenir.

**En course** (`LightingProfiles.forRun`, plafonds `RunCaps`) : brume Density ≤ 0,06 (avant 0,04), Haze ≤ 0,2 (avant 0), toujours sous les seuils de RenderDiag (0,1 / 0,5) ; **Bloom toujours coupé** (retour v80 « c'est flou ») ; exposition ≤ 0,25 ; SunRays ≤ 0,08. Correction jamais négative ni éclaircissante.

**Repli mobile** (`forQuality(p, true)`) : ni Bloom, ni SunRays, ni nuages (l'effet SunRays et l'objet Clouds ne sont même pas créés sur mobile) ; la lumière (Brightness, teinte, exposition, saturation) reste identique au PC. RenderDiag ne signale pas les rayons discrets du jeu (`WildRushSunRays`, intensité ≤ 0,1).

### 2. Sol, falaises, lointain (`Scenery.lua`, `SceneryClient.lua`)
- **Bordures herbeuses** (`Verge`) au pied de chaque tranche de falaise (3,2 studs de large, dessus à 6 cm, toujours devant le mur : vérifié géométriquement), couleur `Ground.Verge` de l'île (savane : vert herbe 150,168,82).
- **Traces de galop** (`Trail`) : deux bandes de terre tassée (couleur `Dark` du sol) au ras du sol (2,5 cm), 2 par segment sur PC.
- Taches d'herbe 3 → 4 par segment, détails minuscules (cailloux, touffes) 4-6 → 8-12 (PC).
- **Lointain** (`Scenery.farLands`) : plaine basse au-delà des falaises (|x| ≥ 148, dessus à y = 9, sous le sommet le plus bas des falaises), dalles de 190 studs (jamais « géantes » pour RenderDiag), 4 par côté (PC) / 3 (mobile), et 8 collines (PC seulement). Objets ancrés dans le monde et recyclés (`Scenery.wrapZ`) : déplacés seulement quand ils sortent de la fenêtre, donc aucun coût par image. Couleurs mêlées à 25 % à la teinte des montagnes de l'île (perspective atmosphérique sans brume).

### 3. Densité et variété (modèles Blender approuvés)
- Plaine hors couloirs 2-3 → 3-4 objets par côté (PC) ; terrasses 0-1 → 1-2 objets par côté. Mesure (6 îles × 6 graines × 25 segments) : plaine 4,9 → 6,8 objets/segment, sommets 0,9 → 3,0, détails 5,0 → 10,0.
- Nouveaux emplois de modèles approuvés : savane (buissons `bush`, acacias sur les terrasses, plus d'herbes `grass_tuft`), jungle (herbes `grass_tuft`, palmiers `palm` sur les terrasses), Olympe (maquis `bush`, cyprès `pine`), Grande Muraille (buissons `bush` sur les terrasses). Garde-fous inchangés : rien dans un mur, rien dans la zone de jeu, aucune collision, `AssetGauge.guard` à la pose.
- **Plafond d'accents** (`Scenery.MaxAccents = 5`) : props, tuiles, termitières et cerisiers isolés restent ≤ 5 par segment (la plaine plus dense reste sobre ; `tests/art_pose.luau` inchangé).

### 4. FX de course (`IslandFx.lua`)
- Poussière de galop (traînée de cubes de `FlightFX`) teintée selon l'île : sable doré, terre de jungle, neige, marbre, pierre. Réserve inchangée (24 cubes).
- Météo d'ambiance : **un seul** émetteur de particules (textures fournies par Roblox) sur une plaque invisible au-dessus et devant le cavalier, coupé hors course : pollen (savane), feuilles (jungle), neige (glacier, polaire), pétales (Olympe, Grande Muraille).

| Île | Type | Débit PC / mobile (/s) | Particules vivantes max PC / mobile |
|---|---|---|---|
| Savane | pollen | 4 / 1,6 | 24 / 10 |
| Jungle | feuilles | 6 / 2,4 | 36 / 15 |
| Montagnes glacées | neige | 10 / 4 | 60 / 24 |
| Terrains polaires | neige | 13 / 5 | 78 / 30 |
| Olympe | pétales | 3 / 1,2 | 18 / 8 |
| Grande Muraille | pétales | 5 / 2 | 30 / 12 |

Budgets : PC ≤ 14 particules/s, mobile ≤ 5/s (×0,4), vie ≤ 6 s.

### 5. Budgets de pièces
| | PC (High) | Mobile (Low) |
|---|---|---|
| Budget total | **600** (avant 400) | 180 (inchangé) |
| Horizon + lointain | 32 + 24 = 56 | 15 + 6 = 21 |
| Pièces par segment (moyenne mesurée) | 122 (avant 86) | 38,5 (avant 35) |
| Pire fenêtre (4 segments) + horizon | 544 + 56 = 600 | 156 + 21 = 177 |

Débits de construction inchangés (25 / 12 pièces par image). Sur mobile, les bordures prennent une partie du budget des cailloux (détails 2,5 → 1,2 par segment).

### Tests
`tests/graphismes.luau` (235 contrôles) : bornes d'éclairage par île, plafonds de course sous les seuils de RenderDiag (verdict simulé), repli mobile, FX (débits, particules vivantes, textures), budgets de pièces, bordures et traces (plates, hors des murs), lointain (hors falaises, sous leur sommet, non géant, continu, ancré), plafond d'accents, variété de modèles, branchements dans les sources client. Valeurs épinglées mises à jour (et dites) : `tests/environment.luau` budget PC 400 → 600 ; `tests/runtime.luau` Brightness savane 2,5 → 2,9.

### Contrôle visuel hors Roblox
Rendu Blender (EEVEE, boîtes du plan pur `Scenery.segmentPlan` + `farLands`, caméra pitch 60° / 50 studs et 35° / 90 studs) : bordures vertes nettes au pied des falaises, traces et fissures lisibles, lointain blanc/olive qui ferme le vide derrière les terrasses quand la caméra est basse. Ce rendu n'a ni l'éclairage Roblox, ni les modèles approuvés, ni les particules : il ne remplace pas Studio.

### Risques / à vérifier dans Studio
- Rien n'a été vu en jeu : exposition + teinte + saturation peuvent sur-éclairer le sable de la savane ; baisser `Exposure` en premier.
- Particules : taille et lisibilité depuis la caméra plongeante (0,6 à 1 stud), texture `smoke_main.dds` pour feuilles et pétales (taches douces, pas de vraies feuilles).
- Nuages et lointain invisibles avec le cadrage actuel (pitch 60°) ; utiles seulement si la caméra s'abaisse.
- Les modèles approuvés coûtent leur vrai nombre de pièces côté client (≤ 8) : le budget réel peut couper quelques détails de plus que l'estimation.
