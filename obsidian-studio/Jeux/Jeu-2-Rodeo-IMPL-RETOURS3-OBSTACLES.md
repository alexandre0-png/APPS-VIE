# Jeu 2 : Rodéo / WILD RUSH — Retours 3 : obstacles plus voyants (v103 → v104)

Demande (test v103) : « Mets les obstacles plus voyants », puis « Les PIERRES ne sont pas assez voyantes » (priorité).
Base : branche `claude/jolly-cannon-w2wx5h`, commit `c95d5c9`. Rien n'a été vu dans Studio : toutes les valeurs ci-dessous viennent des couleurs de base (CIELAB D65, test Lune), sans l'éclairage réel.

## Contraintes respectées
- R9 : aucun marqueur « ! » / « ? », aucune icône flottante, aucun Highlight ni SelectionBox (limite de 31 Highlights, coût mobile). DangerFX reste supprimé.
- R14 hitbox honnête : les dimensions de collision (`GameConfig.Obstacles`, amas `TrackChunks.Companion` 2,5, tolérance 0,15) sont **inchangées** (test qui les fige). Pas d'emphase d'échelle, donc les tests hitbox, difficulté et simulation des bots restent valables tels quels.
- Les aides visuelles restent dans la boîte de collision (liseré) ou à plat au sol (ombre de pied, 0,06 stud d'épaisseur, débord 0,4 stud par côté). Elles n'ont aucune collision : CanCollide, CanTouch et CanQuery valent false, donc elles sont aussi invisibles pour les rayons de RenderDiag.
- Aucune pièce en plus : un obstacle garde ses 3 pièces (corps + Tier1 + Tier2). Le liseré réutilise Tier1 et l'ombre réutilise Tier2, qui étaient transparents sur les obstacles en bloc ou en cylindre.

## Leviers retenus
1. **Palette dédiée par île** (`ReplicatedStorage/WildRush/ObstacleLook.lua`) : corps sombre, de teinte opposée au sol. Exemples : ardoise bleu nuit sur sol beige, roche brune sur glace bleue, glace bleu profond sur banquise.
2. **Liseré clair** sur l'arête supérieure avant, la face que voit la caméra à 40°, dans la boîte de collision. Pour un cylindre couché, il suit la génératrice supérieure.
3. **Ombre de pied** : dalle sombre à plat (transparence 0,2), un peu plus large que l'emprise. Elle fait un contour sombre au sol, sans ombre portée propre.
4. **Matière Slate** pour les pierres de roche (facettes lisibles). La glace, le bois et la végétation restent en SmoothPlastic, qui rend la couleur fidèlement.
5. **Pierres en bloc plein** : le rocher de savane et le banc de neige étaient des sphères, qui laissaient invisibles les coins de la boîte mortelle. Ce sont maintenant des blocs W × H × D : l'emprise visible égale l'emprise mortelle.
6. **Décor moins concurrent** : les cailloux de décor (plan 1, seuls objets de décor admis dans les couloirs) sont plus petits et plats (au plus 0,6 × 0,27 stud) et de teinte proche du sol. Le modèle « pebbles » (cailloux rouges C2653D du kit) ne sert plus dans les couloirs (Savane, Olympe, Grande Muraille), on utilise la recette procédurale.
7. Non retenus : Highlight global (limite de 31, coût mobile, contraste déjà suffisant), changement d'éclairage (il toucherait toute la scène, et LightingProfiles est déjà testé dans `graphismes`), emphase d'échelle.

Les termitières voxel et les acacias gardent leurs étages. Ils reçoivent seulement la nouvelle palette : termitière brique sombre, couronne vert sapin, tronc plus sombre.

## Mesures avant / après (obstacle contre le sol de base de son île)
ΔL* = écart de luminance ; ΔE = DeltaE76 ; ΔC = écart chromatique (teinte et saturation). Pour l'acacia, on mesure la couronne.

| Île | Obstacle | ΔL* avant → après | ΔE avant → après | ΔC après |
|---|---|---|---|---|
| Savane (et tutoriel) | Rocher bas (pierre) | 25,0 → **47,5** | 31,4 → 65,3 | 44,8 |
| Savane | Termitière | 26,3 → 42,2 | 47,5 → 58,3 | 40,2 |
| Savane | Acacia | 24,1 → 40,7 | 34,0 → 46,7 | 22,8 |
| Jungle | Tronc couché | 22,3 → 39,4 | 41,3 → 52,3 | 34,4 |
| Jungle | Fourré | 20,6 → 36,9 | 20,9 → 42,8 | 21,6 |
| Glacier | Éboulis (pierre) | 18,2 → **50,7** | 18,6 → 56,0 | 23,8 |
| Glacier | Sérac (glace) | 3,0 → **40,1** | 12,3 → 52,5 | 34,0 |
| Polaire | Banc de neige → rocher à crête de neige | 11,3 → **59,8** | 16,2 → 64,9 | 25,3 |
| Polaire | Bloc de banquise (glace) | 3,0 → **50,0** | 5,4 → 59,4 | 32,2 |
| Olympe | Colonne tombée (pierre) | 6,4 → **53,2** | 10,0 → 58,6 | 24,6 |
| Olympe | Statue (bronze patiné) | 3,4 → **46,6** | 3,6 → 53,8 | 26,9 |
| Grande Muraille | Marche de pierre | 3,8 → **48,9** | 4,3 → 51,0 | 14,5 |
| Grande Muraille | Tour de garde | 17,5 → 34,3 | 56,4 → 56,7 | 45,2 |

Avant, plusieurs pierres étaient presque de la couleur du sol : marche de pierre sur pavé (ΔE 4), statue et colonne sur marbre (ΔE 4 et 10), banquise sur banquise (ΔE 5).

Cailloux de décor contre le sol, ΔL* avant → après : Savane 31,0 → 7,7 ; Jungle 8,3 → 3,9 ; Glacier 21,2 → 7,9 (Polaire, Olympe et Grande Muraille déjà ≤ 9,4).

## Seuils testés (`tests/obstaclelook.luau`, 286 contrôles)
- Pierres : ΔL* ≥ 35, ΔE ≥ 40, ΔC ≥ 10 contre le sol de base ; ΔL* ≥ 25 contre **toutes** les teintes du sol (traces, taches, fissures, clair, sombre) ; ΔE ≥ 25 contre chaque couleur du décor des couloirs ; liseré ΔL* ≥ 25 contre le corps.
- Autres obstacles : ΔL* ≥ 20, ΔE ≥ 30, ΔC ≥ 10 ; contre toutes les teintes du sol ≥ 12 ; contre le décor ≥ 15 ; liseré ≥ 15.
- Cailloux de décor : ΔL* ≤ 15 et ΔE ≤ 22 contre le sol ; ΔE ≥ 30 contre chaque pierre ; au plus 0,7 stud et au moins 4 fois plus petits que le plus petit obstacle (amas de 2,5) ; plats ; 1 pièce ; aucun modèle importé.
- Vérifiés pour les 6 zones de course (5 îles) et pour le tutoriel (zone Savane).
- Géométrie sur 420 segments réels de toutes les îles (amas compris) : liseré toujours dans la boîte, ombre toujours à plat avec un débord ≤ 0,5 stud, aucune pierre en sphère.
- Sources : 3 pièces par obstacle, CanCollide / CanQuery / CanTouch à false sur les 3, aucune `Instance.new` dans le style, aucun Highlight / SelectionBox / BillboardGui dans Track.

## Budgets
- Obstacles (serveur, par piste) : au pire 20 obstacles par segment × 5 segments × 3 pièces = **300**, comme avant (aucune pièce ajoutée).
- Décor client : budgets PC 600 et mobile 180 inchangés (tests `capacity` et `graphismes` verts). Le caillou reste 1 pièce, et la recette procédurale (1 pièce) remplace le modèle importé.
- RenderDiag : les aides ne bloquent aucun rayon (CanQuery = false). La plus grande mesure 6,8 studs, loin du seuil GIANT_PART (200).

## Fichiers
- `jeu-2-rodeo/src/ReplicatedStorage/WildRush/ObstacleLook.lua` (nouveau) : palette, géométrie des aides, mesures CIELAB.
- `jeu-2-rodeo/src/ServerScriptService/Services/Track.lua` : `styleObstacle` applique la palette, la matière et les aides (`styleAids`) ; attribut `Perch`.
- `jeu-2-rodeo/src/StarterPlayer/StarterPlayerScripts/AmbientFauna.lua` : un oiseau ne se perche plus sur un obstacle `Perch = false` (Tier2 y est l'ombre au sol, pas un sommet).
- `jeu-2-rodeo/src/ReplicatedStorage/WildRush/Scenery.lua` : caillou de décor plus petit et plat, teintes Savane / Jungle / Glacier proches du sol, plus de modèle « pebbles » dans les couloirs.
- `jeu-2-rodeo/tests/obstaclelook.luau` (nouveau).

## À vérifier dans Studio
- Rendu réel sous l'éclairage de chaque île : la luminosité 2,6-3,1 et ColorShiftTop peuvent éclaircir les faces supérieures. Les corps sombres devraient tenir, mais c'est à confirmer.
- Aspect de la matière Slate sur les petits rochers vus à 170-250 studs (FOV 38) : grain trop sombre ou trop bruité ?
- Ombre de pied : z-fighting éventuel avec les dalles de décor (posée à y 0,07-0,13, au-dessus des dalles ≤ 0,12).
- Le rocher de savane et le banc de neige en bloc : forme jugée trop « caisse » ? Si oui, on peut chanfreiner dans la boîte, sans toucher la hitbox.
- Zones en sommeil (Désert, Canyon violet, Neige) : style d'origine conservé (repli GameConfig).
