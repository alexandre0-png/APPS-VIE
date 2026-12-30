# Plan général du domaine skiable — Ski & Snow Battle

Statut : **validé par l'agent central** (échelle réduite incluse). Phase B en cours : village, LiftService et signalétique écrits ; secteurs/pistes suivantes selon l'ordre qualité (village + piste d'essai, puis ~10 pistes excellentes couvrant vert/bleu/rouge/noir/snowpark, le reste planifié sans pièce vide). Auteur : session Montagne, village & remontées (`claude/ski-montagne`).
Tout ce qui est chiffré ici est un point de départ ; les temps seront recalés après le prototype de glisse.

## 1. Repères et échelle
- Unité : stud. Repère monde : **X = est, Z = sud, Y = altitude**. La pente descend vers **+Z** (cohérent avec la piste test). Le sommet est au nord (Z faible), le village au sud (Z fort).
- Échelle de référence : 1 stud ≈ 0,28 m (personnage ≈ 5 studs). Vitesse de glisse visée 30-60 studs/s : une descente doit durer 40-120 s, une remontée 20-110 s.
- **Compromis assumé** : dénivelé de la station ≈ 1 400 studs (≈ 390 m réels). Une vraie station fait 1 000 m+ ; à cette échelle les descentes durent des heures. Décision demandée à l'agent central : valider cette échelle réduite (recommandé) ou la rejeter.
- Zone d'essai réservée : rectangle X ∈ [-300, 300], Z ∈ [-150, 1 350], Y 80-350. Rien d'autre n'y est construit ; elle reste en dev.
- Station : X ∈ [900, 5 700], Z ∈ [-400, 4 100], Y 100-1 500. Limite jouable = rectangle + crête infranchissable (même mécanique que `bounds` des pistes).
- Terrain : généré par script reproductible (TrackBuilder pour les pistes, générateur de massif en Phase B), `StreamingEnabled = true` (proposé à la session Technique pour `default.project.json`, avec `StreamingMinRadius` ≈ 256, `StreamingTargetRadius` ≈ 1 024). Les objets logiques (portes, remontées) sont `Persistent`, le décor est `Atomic` par tronçon de ~150 studs.

## 2. Carte (plein écran uniquement, pas de minimap)

```
 Nord (Z -400)
        ▲ Pic Blanc (3 700, 1 500, -200)
        │  Secteur EXPERT (Y 800-1 500) : 4 noires, 4 freeride (face est)
        │      Télésiège Crête Blanche ▲        Téléski Le Couloir ▲
        │  ─ ─ ─ Gare haute (3 500, 820, 1 200) ─ ─ ─
        │  Secteur INTERMÉDIAIRE (Y 280-800) : 7 bleues, 6 rouges, snowpark
        │      Télésiège Mélèzes ▲      Gare intermédiaire (3 300, 480, 1 900)
        │  ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─ ─
        │  Secteur DÉBUTANT (Y 120-280) : 5 vertes, 2 nocturnes
        │      Télécabine Express du Village ▲   Tapis ×2, Téléski Écureuils
        ▼ VILLAGE (3 200, 120, 3 600)   Lac Gelé (4 700, 150, 3 300)
 Sud (Z 4 100)
```

## 3. Zones

| Zone | Centre (x, y, z) | Emprise | Contenu | Priorité |
|---|---|---|---|---|
| Zone d'essai | (0, 300, 600) | 600×1 500 | piste_test (dev) | P0 |
| Village central | (3 200, 120, 3 600) | 500×400, plateau Y=120 | place, office des pistes, location/boutique (hub UI), salon VIP, patinoire, gares bas des remontées, spawn | P1 |
| Secteur débutant « Prairie » | (2 700, 190, 3 200) | 700×700 | 4 vertes + 1 retour village, 2 tapis, téléski Écureuils, zone tutoriel | P1 |
| Secteur intermédiaire « Mélèzes » | (3 300, 480, 2 000) | 1 400×1 300 | 7 bleues, 6 rouges, gare intermédiaire, forêt | P1 |
| Snowpark « Le Park » | (2 600, 430, 2 450) | 450×700 | 1 piste snowpark (modules sauts/rails/box/halfpipe), télésiège Le Park | P2 |
| Secteur expert « Aiguille » | (3 600, 1 000, 900) | 1 300×1 200 | 4 noires, gare haute, crêtes | P2 |
| Hors-piste / freeride « Face Est » | (4 800, 1 000, 1 000) | 1 000×1 500 | 4 freeride, couloirs, zones d'exploration (récompenses d'exploration via Economy) | P2 |
| Sommet « Pic Blanc » | (3 700, 1 500, -200) | 300×300 | belvédère, point de vue, arrivée Le Couloir | P2 |
| Lac Gelé | (4 700, 150, 3 300) | rayon 260 | lac gelé praticable, pêche/patinage à l'étude, arène de bataille de neige n°1 | P2 |
| Arènes de bataille | (1 700, 300, 2 800) et lac | 350×350 chacune | `BattleArenas`, hors des pistes, jamais traversées par une piste | P2 |
| Zones d'événement | (3 300, 140, 3 950) | 400×200 | `EventZones` : départ de courses, podium | P2 |

Règle d'accès : un secteur n'est accessible aux joueurs que quand toutes ses pistes sont validées. Sinon : barrière physique + panneau « Fermé », et les remontées qui y mènent sont désactivées (`enabled = false` dans Config). Aucune zone inachevée ne doit être atteignable.

## 4. Remontées (4 types, 8 appareils)

Vitesse en studs/s (6 m/s ≈ 21), durée = longueur / vitesse + 10 s d'embarquement.

| Id | Nom | Type | Bas (x,y,z) | Haut (x,y,z) | Longueur | Vitesse | Trajet | Capacité | Phase |
|---|---|---|---|---|---|---|---|---|---|
| `tapis_petitpas` | Le Petit Pas | tapis | (2 750, 125, 3 500) | (2 750, 150, 3 380) | 123 | 7 | 18 s | 12 | B |
| `tapis_flocon` | Le Flocon | tapis | (2 900, 135, 3 350) | (2 900, 165, 3 200) | 153 | 7 | 22 s | 12 | B |
| `teleski_ecureuils` | Les Écureuils | téléski | (2 600, 150, 3 300) | (2 650, 270, 2 800) | 517 | 11 | 47 s | 1 par plateau, intervalle 6 s | B |
| `telecabine_village` | Express du Village | télécabine 8 | (3 150, 120, 3 500) | (3 300, 480, 1 900) | 1 645 | 21 | 78 s | 8/cabine, 1 cabine/10 s | B |
| `telesiege_melezes` | Les Mélèzes | télésiège 4 | (3 300, 480, 1 900) | (3 500, 820, 1 200) | 804 | 18 | 45 s | 4/siège, 1 siège/6 s | B |
| `telesiege_park` | Le Park | télésiège 3 | (2 500, 330, 2 900) | (2 650, 430, 2 450) | 485 | 14 | 35 s | 3/siège | B |
| `telesiege_crete` | Crête Blanche | télésiège 6 | (3 500, 820, 1 200) | (3 650, 1 250, 500) | 835 | 18 | 46 s | 6/siège | B |
| `teleski_couloir` | Le Couloir | téléski | (3 650, 1 250, 500) | (3 700, 1 500, -150) | 700 | 12 | 58 s | 1 par plateau | B |

Valeurs de capacité = plafond par appareil ; le nombre de joueurs réel est borné par le serveur (quota décidé après tests, visée 40-50 joueurs/serveur). Chaque remontée est un module de config `Config/Lifts` (id, type, `path` en points, vitesse, intervalle, `enabled`, stations).

## 5. Pistes (budget de lancement : 29)

| Secteur | Nombre | Répartition | Départ → arrivée (Y) | Longueur type (studs) | Temps moyen |
|---|---|---|---|---|---|
| Débutant | 5 | 5 vertes (1 = retour village) | 280 → 125 | 600-1 100 | 30-50 s |
| Intermédiaire | 7 bleues + 6 rouges | | 820 → 480 / 280 | 900-2 000 | 40-90 s |
| Expert | 4 noires | | 1 500 → 820 | 1 400-2 200 | 55-100 s |
| Freeride | 4 | hors balisage damé | 1 300 → 700 | libres | libre |
| Nocturnes | 2 | 1 verte (Veillée), 1 bleue (Étoile) éclairées | 280 → 125 / 480 → 125 | 800-1 400 | 40-70 s |
| Snowpark | 1 | | 430 → 300 | 700 | 40-60 s |

Chaque piste = un fichier `Config/Tracks/<id>.luau` au schéma de `INTERFACES.md`, validé par `tests/tracks.luau` avant tout chargement. Ordre de production : (1) `piste_test`, (2) 2 vertes + 1 retour village (Prairie), (3) 3 bleues, (4) rouges, (5) noires, (6) freeride, (7) park.
Chaque secteur a au moins une piste de retour vers le village jusqu'au bas (aucun cul-de-sac sans remontée).

## 6. Phase B (après validation)
1. **Village** : plateau, bâtiments modulaires, place centrale, spawn, signalétique (panneaux de secteur et de piste aux couleurs de difficulté, plans d'orientation = ouvre la carte plein écran). Modèles Blender demandés ci-dessous.
2. **LiftService** (`ServerScriptService/Lifts`) :
   - Mouvement **déterministe en fonction du temps serveur** (`t0` + `Workspace:GetServerTimeNow()`) : position d'un siège = `path(s0 + vitesse·t mod L)`. Aucune physique par siège ni mise à jour réseau par siège.
   - Embarquement par `ProximityPrompt`/zone d'attente : le serveur attribue un siège libre (file par appareil, quota), pose l'état `Riding` côté `PlayerData` transitoire (jamais sauvegardé).
   - Le client anime localement sièges et câble à partir de `t0` ; le personnage du passager est positionné **par le client propriétaire** sur la position attendue (pas de CFrame serveur à 60 Hz), le serveur vérifie toutes les secondes l'écart attendu/réel (tolérance 12 studs) et éjecte au besoin.
   - Débarquement automatique à l'arrivée avec vitesse de sortie vers la piste ; déconnexion en trajet : le serveur libère le siège immédiatement (événement `PlayerRemoving`), aucun état résiduel, aucune sauvegarde de position.
   - Anti-exploit : embarquement refusé si trop loin (>15 studs de la station), si déjà en trajet, si remontée `enabled = false` ; rate limit sur les remotes.
   - Tests Lune : logique pure (`LiftLogic` : position à t, file/attribution des sièges, libération à la déconnexion, quota) ; le reste en checklist Studio.
3. **Signalétique** : panneaux de piste (nom, difficulté, longueur), flèches de direction, balisage, panneaux de danger (hors-piste, avalanche décorative), filets/piquets (déjà générés pour la piste test).

## 7. Modèles Blender demandés à l'agent central (liste précise)
Style : photoréaliste, pas de low poly ; origine au sol, 1 unité Blender = 1 stud ; LOD1/LOD2 si > 5 k triangles.

| Nom | Taille (studs, L×H×P) | Notes |
|---|---|---|
| `Tree_Spruce_A/B/C` | 8×30×8 / 10×36×10 / 7×24×7 | épicéas enneigés, ≤ 3 k tri LOD0, LOD1 ≤ 600 |
| `Tree_Larch_A/B` | 9×28×9 | mélèzes automne/hiver |
| `Chalet_A/B/C` | 40×28×32 / 32×24×28 / 56×30×40 | bois, toit enneigé, fenêtres lumineuses nuit |
| `Shop_Rental`, `Office_Pistes`, `Lodge_VIP` | 60×30×44 | bâtiments fonctionnels du village |
| `Gondola_Cabin`, `Gondola_StationBottom/Top` | 8×9×8 · 70×30×40 | cabine à 8 places |
| `Chair_4`, `Chair_6`, `Chair_3` | 9×7×4 / 13×7×4 / 7×7×4 | fixes, avec pince |
| `Pylon_Lift_A/B` | 4×40×4 / 5×55×5 | pylône à poulies |
| `Dragline_Plate`, `Carpet_Belt`, `Carpet_Canopy` | 2×6×2 · 6×1×30 · 8×4×30 | tapis couvert |
| `Sign_Trail_Green/Blue/Red/Black/Freeride` | 4×8×0,5 | panneaux de piste |
| `Pole_Marker`, `Net_Fence_8` | 0,5×5×0,5 · 8×4×0,2 | piquets, filet |
| `Lamp_Night` | 2×18×2 | éclairage nocturne |

En attendant, la génération utilise des **repères de remplacement** (piquets en Part ; les arbres sont planifiés par `Shared/ForestPlan` et instanciés par `ForestClient`) remplaçables sans changer les positions.

## 8. Checklist Studio (non exécutée — rien n'a été testé dans Studio)
- [ ] `rojo serve`/plugin : la place se charge, `Workspace.Tracks.piste_test` apparaît, aucune erreur dans Output.
- [ ] Le terrain correspond à `TrackKit.heightAt` (pas de trous, pas de marches visibles hors médaillon de crête ; vérifier l'axe de médiane des virages 4 et 5).
- [ ] La piste est lisible : bosse (s≈160), saut (s≈480-540), neige profonde (s≈960-1050, côté droit), 4 points de contrôle, porte d'arrivée.
- [ ] Impossible de quitter la zone jouable en skiant (crête), les piquets orange marquent la limite.
- [ ] Temps de génération < 20 s, pas de perte de tick serveur ; mémoire raisonnable ; streaming actif sans pop visible.
- [ ] Mobile : `StreamingEnabled` actif, FPS stables sur le tronçon de départ.
- [ ] Village : plateau plat, cuvette infranchissable, apparition sur la place, panneaux lisibles, bâtiments sans chevauchement.
- [ ] `teleski_test` (dev) : bouton « Monter » à la gare, attente < 15 s, trajet fluide (pas de saccade du personnage), arrivée à la sortie haute ; la ligne ne traverse pas le terrain (régler `arch`) ; pylônes posés au sol.
- [ ] Remontées : embarquement/débarquement à 1, 10, 40 joueurs ; déconnexion en trajet (siège libre aussitôt) ; mort en trajet ; rejoindre un serveur pendant que les porteurs bougent (mêmes positions pour tous) ; mobile/manette (ProximityPrompt accessible).
- [ ] Signalétique : panneaux orientés vers l'amont, texte lisible à 60 studs, aucun panneau sur le ruban de piste.

## 9. Risques
- Terrain par voxels de 4 studs : bosses de moins de 2 studs approximées (occupation partielle) ; la physique de glisse doit lire la hauteur réelle (raycast), pas `heightAt`.
- Médiane des virages serrés : la hauteur hors zone jouable peut présenter une légère marche (invisible sous la crête/forêt).
- Aucune validation Roblox : `WriteVoxels` et `Region3` utilisés selon la documentation, à exécuter dans Studio avant toute confiance.

## 10. Avancement (mise à jour)
- **Prairie, étape 1 faite** : 3 vertes + retour village + téléski des Écureuils (coordonnées réelles dans `Config/Tracks/*.luau`, `Config/Lifts.luau`, `Config/World.luau` ; elles remplacent l'approximation du §3-4 : plateau de départ (2 700, 235, 2 600), plaine de base (2 700, 135, 3 345), téléski (2 900, 135, 3 345) → (2 860, 235, 2 580)).
- **Prairie terminée (étape 2)** : nursery (`verte_petitpas` + tapis Le Petit Pas), nocturne verte Veillée + tapis Le Flocon (coordonnées dans `Config/*`). La nocturne bleue Étoile suit avec les Mélèzes. Puis Mélèzes (7 bleues + 6 rouges, télécabine + télésiège), Park, Expert (noires), Freeride : ordre qualité (~10 pistes excellentes d'abord).
- **Décor Blender** : voir `Config/DecorModels.luau` (40 pièces max par modèle, `Nom__RRGGBB`).
- **Demandes en attente** : (Compétitions) pistes avec `gates` (slalom) et au moins une arène de bataille taguée NoGlide avec apparitions d'équipes et zones ; (Interface) MapLayout fourni pour la Prairie ; (Économie) `Progression.canEnterTrack` branché dans LiftService (`gateTrack`).
- **Mélèzes (étape 4)** : gare (3 320, 480, 1 900), sommet (3 640, 700, 780), télécabine + télésiège, 3 bleues + retour vallée ouverts. Restent : 6 rouges, nocturne Étoile, snowpark, télésiège Le Park, secteurs Aiguille/Face Est (aucune zone vide accessible tant qu'ils ne sont pas validés).

## 11. Vie ambiante (dameuses, canons à neige) : checklist Studio (rien testé)
- [ ] Dameuses : sur `verte_prairie`, `verte_ecureuils`, `bleue_meleze`, `bleue_vallee`, aller-retour continu, demi-tour aux extrémités, jamais hors piste ; positions identiques pour deux joueurs (comparer deux clients).
- [ ] Projection de neige derrière la dameuse en descente seulement ; phares allumés la nuit (`Lighting.ClockTime` < 6 ou ≥ 18).
- [ ] Canons : en quinconce au bord des pistes (≥ 12), jet qui monte et retombe en douceur, cycle 110 s, pas tous en phase ; ≤ 14 actifs autour de la caméra, aucun pic de FPS mobile.
- [ ] Modèles Blender `Dameuse` et `CanonNeige` (copiés côté client par DecorLoader) : orientation, pivot, bouche du canon (`Attachment` à (0, 10, 4)) à ajuster si besoin.

## 12. Lot 3 « zones skiables » (2026-12-17) — générées par `tools/gen_tracks_lot3.py`, rien testé dans Studio
- Secteur Mélèzes élargi : plateaux `melezes_sommet` (x 3 130-4 660) et `melezes_gare` (x 2 995-4 410) ; 7 nouvelles pistes entre le sommet (y 700) et la gare (y 480), desservies par le télésiège des Mélèzes.
- Rouges : Panorama des Mélèzes (voie Ouest, copie décalée de 135 studs de `bleue_meleze`), Piste du Chamois, Descente du Lac (largeur 60-68, pente max 0,27, sauts et bosses). Noires : Couloir de l'Aiguille (étroit, demi-largeur 14) et Mur des Bosses (deux champs de bosses, zones `moguls`), pente max 0,43-0,44, neige non damée (`groomed = false`). Freeride : Combe Est et Couloir des Marmottes (`unmarked = true`, neige profonde, zones de rochers avec filets, porte d'entrée, avertissement et sortie de secours signalés).
- Les voies Est suivent la ligne du télésiège décalée de 125 à 750 studs (couloir de remontée > 42 studs, séparation ≥ 100 studs mesurée par `tests/world.luau`).
- Jardin des neiges : 5 portes de slalom sur Le Petit Pas, 6 bonshommes de neige ; Refuge du Sommet (Refuge_Sommet, fenêtres NightWindow, lampe NightLamp) sur le plateau du sommet ; 3 points d'exploration (refuge, belvédère du Panorama, combe secrète).
- À vérifier en Studio : lisibilité des voies Est (très larges plateaux plats), jonction des rouges avec la gare, bosses de `moguls` (rugosité 1,6), filets, flux des skieurs entre le télésiège et les 8 voies, performances de génération du terrain (plateaux plus larges).

## Accès et marche (claude/ski-finition-monde)
**Accessible aujourd'hui** (remontées `enabled`) : tapis Petit Pas, tapis Flocon (nuit), téléski des Écureuils, télécabine du village, télésiège des Mélèzes, télésiège du Park. **Fermées** : télésiège Crête Blanche et téléski du Couloir (secteur Aiguille) : aucune piste n'en dépend, toutes les pistes rouges, noires et freeride partent du plateau des Mélèzes (y 700, x 3130 à 4660) que dessert le télésiège des Mélèzes (sommet x 3830).
Les 18 pistes ouvertes : 6 vertes (Écureuils, Prairie, Sous-Bois, Retour, Petit Pas, Veillée), 4 bleues (Mélèze Doré, Cime, Combe Blanche, Vallée), 3 rouges (Panorama, Chamois, Lac), 2 noires (Couloir, Mur des Bosses), 2 freeride (Combe Est, Couloir des Marmottes), 1 snowpark.

**Marche mesurée** (`tests/lift_walk.luau`, ligne droite sommet de remontée → départ de piste) : 13 départs sur 18 dépassent la cible de 120 studs : Écureuils 291, Prairie 178, Mélèze Doré 410, Cime 281, Combe Blanche 151, Vallée 361, Panorama 545, Couloir de l'Aiguille 755, Chamois 132, Mur des Bosses 256, Lac 381, Combe Est 505, Marmottes 630. Cause : les pistes d'un secteur partent en rangée parallèle (écart 125 studs) à la même altitude, donc à plat, sans pente de liaison possible et sans qu'une seule remontée puisse en être proche. **Décision (Pilotage) : « Aller au départ »** (carte plein écran et panneau « Départs » à l'arrivée de 6 remontées) place le joueur au départ de la piste choisie, sous conditions serveur (licence, état libre, zone : ≤ 120 studs de l'arrivée d'une remontée ouverte qui dessert le départ, ou plateau du départ). La marche reste possible, facultative ; `tests/lift_walk.luau` est informatif (cliquet de dérive) et garantit qu'une zone d'accès existe pour les 18 pistes. Contrat : `docs/INTERFACES.md` « Aller au départ ».

**Lac gelé (2026-12-30)** : plateau `lac_gele` (x 3974, z 2078, y 480) au sud de l'arrivée de « Descente du Lac », qui portait ce nom sans lac. Cuvette `WorldField.lakeAt` + plaque de glace (`LandmarkBuilder`), rochers et bancs (`WorldLife.Lake`), lieu à découvrir `lac_gele`.

**Scènes des lieux à découvrir (2026-12-30)** : `Tracks/PoiBuilder` pose une scène par lieu (`WorldLife.PoiScenes`) : 3 belvédères, 2 bivouacs avec feu, cabane de la Combe Secrète, sommet balisé, bancs et écriteaux. Accès à pied revérifié sur un vrai serveur (39 trajets sur 39).
