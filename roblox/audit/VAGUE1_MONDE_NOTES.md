# VAGUE 1 « MONDE » : notes d'intégration (branche `vague1-monde`)

Rien n'a été vu dans Studio. Tout ce qui suit est établi par le code et par des tests sur runtime factice (`tests/monde.luau`, `run_monde.py`).

## Lignes à ajouter par l'intégrateur (fichiers hors de mon périmètre)

1. **Main.server.lua, `fastTravel` (ligne ~1305)** : l'arrivée est posée à `y = 4` FIXE. Toutes les destinations actuelles sont sur un sol plat
   (y = 0, vérifié par le test « Voyages rapides » de `monde.luau`), donc aucun bug aujourd'hui ; pour un futur déplacement sur une colline ou le
   plateau, remplacer par :
   ```lua
   local gy = require(ReplicatedStorage.Shared.MapGeo).new(Config).groundY(x, z)
   root.CFrame = CFrame.new(x, gy + 4, z)
   ```
2. **Client (nouveau script ou Ambience.client.lua) : animation de l'eau (0 Part)**. Les plaques d'eau portent une `Texture` nommée `Tile_water`
   (posée par `Builder.dressTextures`). Défilement doux côté client :
   ```lua
   local RunService = game:GetService("RunService")
   RunService.Heartbeat:Connect(function()
       local t = os.clock()
       for _, tx in ipairs(workspace.World:GetDescendants()) do -- à mettre en cache une fois (liste des Tile_water) plutôt qu'à chaque image
           if tx:IsA("Texture") and tx.Name == "Tile_water" then
               tx.OffsetStudsU = (t * 0.6) % tx.StudsPerTileU
               tx.OffsetStudsV = (t * 0.25) % tx.StudsPerTileV
           end
       end
   end)
   ```
3. **Aucune autre ligne Main / Client n'est nécessaire** : pivot des pets (levage 0, pivot au bas de la boîte), suiveurs (pivot relevé de 0,8),
   sauvetage poche / eau (SpawnGuard), contrôle des étiquettes (Builder.groundSafety) restent compatibles avec les appels existants
   (`Builder.pet`, `Builder.follower`, `SpawnGuard.attach`).

## Décisions et écarts

- **Mur médian de la rivière du Nord SUPPRIMÉ** (`Config.Map2.riverWall = false`) au lieu d'être déplacé sur les rives : deux murs de rive auraient
  créé un chenal fermé du même type. La rivière se passe à gué, comme les ruisseaux et les lacs (incohérence B3 de A1 réglée du même coup). Les
  plumes « au-delà du pont de bois » restent atteignables par le pont ; elles le sont aussi à gué.
- **Détecteur de poche** `MapGeo.pockets / enclosed` : grille de 4 studs remplie depuis la place ; pont de pierre traité prudemment (entrée par ses
  bouts seulement). Avec le mur remis (copie de Config), il retrouve la poche du château (228 cases). Moins de 4 millions d'instructions (le
  runtime factice refuse une boucle plus longue sans rendre la main).
- **Arène** : la cause n'est pas établie avec certitude. Prouvé par le code : le disque de sable procédural `ArenaSand` (opaque, dessus à 0,27,
  rayon 28) recouvrait les 0,27 premiers studs du colisée Blender posé à y = 0 → `arena_colosseum.y0 = 0,3`. La « double addition de y0 » de l'audit
  est **réfutée** : les ancres utilisent `s.y` seul (`Decor.lua`, branche `s.anchor`), seules les familles non ancrées ajoutent `y0` une fois.
  Filet : `Builder.groundSafety` relève toute étiquette / tout panneau / drapeau sous le sol local + 1 (après la carte, le décor et l'arène).
- **Bancs** : l'audit A5 propose de les GARDER (aucune fonction, mais habillage de la place) : gardés, sans collider (moins de 2,5 de haut). Les bancs
  de repli du village (A3 de A1) sont posés au sol.
- **Chemins B3 / B5 en diagonale** : non modifiés (données de chemin lues par Placement, Traps, Guard et les tests de trajets) ; les dalles s'arrêtent
  au bord des plateformes et une marche est posée devant chaque base. Raccord en équerre à reprendre avec un rendu.
- **Config.petHeight** reste une valeur morte (hors de mon bloc de Config) : la hauteur des pets vient de `Config.petTargetHeight`.
- **Combat** : la mutation n'est pas appliquée à la copie légère publiée pour le combat (`Builder.lightPetCopy`, une copie par espèce) : P3, à faire
  côté BattleScene (autre agent).
- **Eau niveau 2 (Terrain)** : non fait (proposé dans A1 G2.4) : `workspace.Terrain:FillBlock` pour lacs et rivières impose de creuser le sol (Part
  `Ground` de 2 studs) ; à faire seulement maintenant que la poche est réglée.

## Budgets mesurés (runtime factice, démarrage réel, modèles factices)

- Colliders : 76 (arbres 50, rochers 19, cabanes 3, puits / étals 4), plafond 50 par catégorie (commun monde + décor).
- Parts de la scène : 4 344 (plafond mobile 7 000). Carte procédurale : environ 1 175 (budget 1 200 ; les murs de rivière retirés libèrent ~9 Parts).
