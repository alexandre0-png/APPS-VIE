-- Scenery : scenographie par biome (logique PURE, aucun service Roblox : testable sous Lune). Decor v3 « plaine a falaises ».
-- Le decor est purement cosmetique, calcule et construit COTE CLIENT (SceneryClient.lua), jamais replique.
-- Il est deterministe : meme graine de course + meme index de segment + meme qualite => memes objets.
-- Repere piste (comme Segments) : le joueur court vers -Z ; le segment i couvre Z de -i*L a -(i+1)*L ; X = ecart au centre.
--
-- Composition d'un segment (reference : jeu mobile voxel low poly, plaine large entre deux falaises en strates) :
--   5  falaises laterales (Canyon.lua) : strates empilees colorees par biome, bord interieur sinueux en gradins voxel,
--      terrasse d'herbe au sommet ; lianes sur la paroi (Jungle) ; mur transversal en fin de course scriptee (tutoriel)
--   0  sol plat : taches d'herbe pixelisees, fissures de terre craquelee (dalles <= 12 cm, partout dans la plaine)
--   1  details minuscules : cailloux, touffes en croix (<= 2,5 studs : autorises dans les couloirs, sans collision)
--   2  plaine hors couloirs : arbres voxel (acacias, baobabs), termitieres en escalier, rochers, colonnes... entre la borne
--      du joueur (Scenery.Field) et le pied de la falaise
--   3  sommet des falaises : arbres et rochers sur la terrasse d'herbe
--   4  horizon : anneau de montagnes qui suit le joueur (Scenery.horizon) ; lointain (Scenery.farLands, v95) : plaine basse
--      au-dela des falaises (|x| >= FarInner) et collines, recycles autour du joueur (aucun vide derriere les terrasses)
-- v95 (R10, « qualite graphique des courses moyenne ») : bordures herbeuses au pied des falaises (Verge), traces de galop
-- (Trail), plaine plus dense et terrasses habitees, variete par ile avec les modeles Blender approuves ; budget PC releve
-- de 400 a 600 pieces (mobile inchange : 180).
-- Aucun objet des plans 2, 3 et 5 n'entre dans la zone de jeu (|x| < Scenery.Field) : voir tests/environment.luau.
local Segments
local GameConfig
local Canyon
local AssetGauge
local Assets
if script and script.Parent then
	Segments = require(script.Parent:WaitForChild("Segments"))
	GameConfig = require(script.Parent:WaitForChild("GameConfig"))
	Canyon = require(script.Parent:WaitForChild("Canyon"))
	AssetGauge = require(script.Parent:WaitForChild("AssetGauge"))
	Assets = require(script.Parent:WaitForChild("Assets"))
else
	Segments = require("./Segments")
	GameConfig = require("./GameConfig")
	Canyon = require("./Canyon")
	AssetGauge = require("./AssetGauge")
	Assets = require("./Assets")
end

local Scenery = {}
Scenery.Canyon = Canyon

-- ZONE DE JEU ------------------------------------------------------------------------------------------------------
-- Le joueur est borne a +-FieldHalf (Rules.stepLateral) ; son corps deborde de PlayerRadius. Les plans 2, 3 et 5 restent
-- au-dela de Field (marge d'un stud) ; les falaises au-dela de Canyon.CONFIG.WallMin.
Scenery.Field = GameConfig.FieldHalf + GameConfig.PlayerRadius + 1 -- 26
-- Plaine etroite (48 studs de couloirs, pied des falaises a 29..32) : la bande decor entre Field et le pied ne fait que 3 a 6
-- studs. Refonte B (R13, R51 : « jamais un arbre dans un mur ») : FootOverlap = 0, l'emprise d'un decor de plan 2 s'arrete
-- AVANT le bord interieur de la falaise (test geometrique : tests/refonteb.luau) ; les objets trop larges sont reduits
-- (PlainMinScale) ou ne sont pas poses.
Scenery.FootOverlap = 0
Scenery.PlainMinScale = 0.3 -- echelle minimale d'un objet de plaine reduit a la place disponible (audit final E10)
Scenery.BlendLength = 30 -- melange de deux biomes a la frontiere (studs)
Scenery.TinyHeight = 2.5 -- hauteur max d'un detail du plan 1 (autorise dans les couloirs)
Scenery.TinyReach = 2.5
Scenery.FlatTop = 0.12 -- dessus max d'une dalle de sol (aucune marche dans la zone de jeu)
-- Fenetre de segments du decor (plus courte que celle du serveur : 2 segments devant = 300 a 450 studs, brume au-dela).
Scenery.Behind = 1
Scenery.Ahead = 2

-- BUDGETS --------------------------------------------------------------------------------------------------------
-- Parts : pieces de decor vivantes en meme temps (falaises, sol et horizon compris). Tris : estimation.
-- FarTiles = dalles de plaine lointaine par cote (Scenery.farLands), FarAhead = avance de leur fenetre devant le joueur,
-- Hills = collines lointaines (2 cotes confondus).
Scenery.Budgets = {
	High = {
		Parts = 600,
		Tris = 60000,
		PerFrame = 25,
		Cull = 520,
		Horizon = 8,
		HorizonKind = "Mountain",
		FarTiles = 4,
		FarAhead = 450,
		Hills = 8,
		Birds = 3, -- graphismes 2 : oiseaux d'ambiance en vol (2 pieces chacun), PC seulement
	},
	Low = {
		Parts = 180,
		Tris = 25000,
		PerFrame = 12,
		Cull = 330,
		Horizon = 5,
		HorizonKind = "MountainLow",
		FarTiles = 3,
		FarAhead = 330,
		Hills = 0,
		Birds = 0,
	},
}
Scenery.ShapeTris = { Block = 12, Cyl = 80, Ball = 600 } -- estimations (a mesurer dans Studio)
Scenery.MaxAssetParts = 8 -- un modele approuve plus lourd n'est jamais pose en masse (repli procedural)

-- Gabarit d'un modele approuve APRES mise a l'echelle (SceneryClient) : hauteur ~ celle de la recette, emprise au sol bornee
-- (3x le diametre de la recette, jamais plus de AssetMaxFootprint studs). Hors gabarit => forme procedurale.
Scenery.AssetMaxFootprint = 40
function Scenery.assetSizeOk(kind, scale: number, x: number, y: number, z: number): boolean
	for _, v in ipairs({ x, y, z, scale }) do
		if type(v) ~= "number" or v ~= v or v == math.huge or v < 0 then
			return false
		end
	end
	if not kind or type(kind.H) ~= "number" or type(kind.R) ~= "number" then
		return false
	end
	-- decision unique : AssetGauge (famille Decor), avec l'emprise propre a la recette
	local ok = AssetGauge.check("Decor", { X = x, Y = y, Z = z }, {
		Target = kind.H * scale,
		MaxLen = Scenery.assetMaxFoot(kind, scale),
	})
	return ok
end

-- Emprise maximale d'un modele de decor : 3x le diametre de la recette, au moins 6, jamais plus de AssetMaxFootprint.
function Scenery.assetMaxFoot(kind, scale: number): number
	return math.min(math.max(kind.R * 2 * scale * 3, 6), Scenery.AssetMaxFootprint)
end

-- Hauteur visee par le garde-fou pour le modele d'un type (AssetH : tuile enfoncee ; sinon hauteur de la recette).
function Scenery.assetTarget(kind, scale: number): number
	return (kind.AssetH or kind.H) * scale
end

-- Enfoncement du modele sous le sol de l'objet (studs) : 0 sauf tuiles de sol (Sink).
function Scenery.assetSink(kind, scale: number): number
	return (kind.Sink or 0) * scale
end

-- Nom du modele approuve d'un type dans ReplicatedStorage.WildRushDecor pour une zone, ou nil (forme procedurale) :
-- Assets.Decor (Biomes[zone].Assets : nom = cle), Assets.Props (PropAssets : "prop_" .. cle) ou Assets.Tiles (GroundTile,
-- Tile : "tile_" .. cle). Les copies sont faites par le serveur (WildRushServer, dossier WildRushDecor).
function Scenery.assetFor(zone: string?, kindName: string?): string?
	local biome = zone and Scenery.Biomes[zone]
	local kind = kindName and Scenery.Kinds[kindName]
	if not biome or not kind or not kind.Asset then
		return nil
	end
	-- id approuve requis (sinon le serveur n'a rien copie : recette procedurale, sans attente inutile)
	local function approved(group, key)
		return key ~= nil and type(group) == "table" and type(group[key]) == "number"
	end
	local key = biome.Assets and biome.Assets[kindName]
	if key then
		return approved(Assets.Decor, key) and key or nil
	end
	key = biome.PropAssets and biome.PropAssets[kindName]
	if key then
		return approved(Assets.Props, key) and "prop_" .. key or nil
	end
	if kindName == "GroundTile" and approved(Assets.Tiles, biome.Tile) then
		return "tile_" .. biome.Tile
	end
	return nil
end

-- Mobile : ecran tactile sans clavier.
function Scenery.isMobile(touch, keyboard): boolean
	return touch == true and keyboard ~= true
end

function Scenery.qualityFor(mobile: boolean): string
	return mobile and "Low" or "High"
end

-- PALETTES ---------------------------------------------------------------------------------------------------------
-- Couleurs pastel desaturees (reference) : peu de contraste entre plaine, strates et vegetation.

local function mix(a, b, t)
	return {
		math.floor(a[1] + (b[1] - a[1]) * t + 0.5),
		math.floor(a[2] + (b[2] - a[2]) * t + 0.5),
		math.floor(a[3] + (b[3] - a[3]) * t + 0.5),
	}
end

local BASE_PALETTE = {
	Leaf = { 90, 120, 60 },
	Leaf2 = { 110, 140, 70 },
	Trunk = { 92, 66, 44 },
	Rock = { 150, 140, 130 },
	Rock2 = { 176, 166, 154 },
	Mound = { 176, 126, 84 },
	Water = { 70, 150, 190 },
	Sand = { 214, 190, 130 },
	Hill = { 120, 130, 80 },
	Far = { 130, 120, 110 },
	Far2 = { 160, 150, 140 },
	Cap = { 220, 220, 220 },
	Crystal = { 200, 180, 240 },
	Crystal2 = { 230, 215, 250 },
	Stem = { 226, 214, 200 },
	Bone = { 232, 226, 206 },
	-- falaises : trois strates, terrasse du sommet, lianes ; cailloux de la plaine
	Wall1 = { 176, 92, 62 },
	Wall2 = { 198, 114, 74 },
	Wall3 = { 160, 80, 54 },
	WallTop = { 156, 204, 96 },
	Vine = { 52, 100, 48 },
	Pebble = { 170, 84, 58 },
	-- props de course (repli procedural des modeles Assets.Props / Tiles, lot art3) : bois, foin, toile, braises, metal,
	-- fleurs de cerisier
	Wood = { 150, 104, 64 },
	Wood2 = { 182, 134, 84 },
	Hay = { 226, 196, 110 },
	Cloth = { 206, 72, 60 },
	Ember = { 244, 150, 62 },
	Metal = { 104, 108, 120 },
	Blossom = { 236, 170, 196 },
	Blossom2 = { 248, 204, 218 },
	-- graphismes 2 : fleurs des touffes (FlowerTuft), oiseaux d'ambiance en vol ; Lip (arete eclaircie des strates) et
	-- Fringe (frange de vegetation / neige au bord des terrasses) sont derives des falaises de chaque ile (voir plus bas)
	Bloom = { 252, 214, 76 },
	Bloom2 = { 250, 246, 232 },
	Bird = { 46, 40, 40 },
}

local function palette(overrides)
	local out = {}
	for k, v in pairs(BASE_PALETTE) do
		out[k] = v
	end
	for k, v in pairs(overrides) do
		out[k] = v
	end
	return out
end

-- Sol d'une zone : Base = GameConfig.ZoneColors ; Patch = taches pixelisees (teinte patchTint), Crack = fissures.
-- Graphismes 2 (camera 40 deg, plus plate : on voit ~250 studs de sol) : `g2` = teintes du degrade de sol par ile :
--   Lane = chemin de galop / terre battue au centre du couloir, Edge = bande de bord (vers l'herbe, le sable, la neige ou la
--   pierre des falaises), Tile / Tile2 = dalles du motif de l'ile (Slabs). Toutes restent a l'ecart des obstacles mortels
--   (ObstacleLook.floorTones les inclut : DL* >= seuils, tests/obstaclelook.luau et tests/graphismes2.luau).
-- La bordure (Verge) est assombrie de VergeShade : ombre douce au pied des falaises, sans piece de plus.
Scenery.VergeShade = 0.1
local function ground(zone: string, accent, light, verge, patchTint, crackTint, g2)
	local base = GameConfig.ZoneColors[zone]
	local tint = patchTint or { 112, 132, 60 }
	g2 = g2 or {}
	return {
		Base = base,
		Path = mix(base, { 255, 246, 224 }, 0.32), -- poussiere claire (traces)
		Dark = mix(base, { 20, 18, 14 }, 0.16),
		Light = light or mix(base, { 255, 255, 255 }, 0.14),
		Accent = accent,
		Verge = verge and mix(verge, { 24, 22, 18 }, Scenery.VergeShade),
		Patch = mix(base, tint, 0.42),
		Patch2 = mix(base, tint, 0.26),
		Crack = mix(base, crackTint or { 70, 58, 44 }, 0.2),
		Lane = mix(base, g2.Lane or { 176, 140, 96 }, 0.45),
		Edge = mix(base, g2.Edge or verge or base, 0.3),
		Tile = mix(base, g2.Tile or { 230, 222, 200 }, 0.5),
		Tile2 = mix(base, g2.Tile2 or { 150, 140, 120 }, 0.5),
	}
end

-- Listes de types par plan : { { nom, poids }, ... }. Plan 1 = details minuscules (Tiny), plan 2 = plaine hors couloirs,
-- plan 3 = sommet des falaises. Dense = multiplicateur du nombre d'objets du plan 2.
Scenery.Biomes = {
	-- Savane : falaises rouge-brun et orange en strates, herbe vert clair au sommet, acacias et baobabs voxel, termitieres.
	Savanna = {
		Ground = ground("Savanna", { 150, 150, 70 }, nil, { 150, 168, 82 }, nil, nil, {
			Lane = { 170, 128, 80 }, -- terre battue rousse
			Edge = { 150, 168, 82 }, -- herbe vers les falaises
			Tile = { 164, 120, 78 }, -- plaques de boue sechee
			Tile2 = { 214, 200, 150 },
		}), -- bordure herbeuse au pied des falaises
		Palette = palette({
			Leaf = { 150, 200, 86 }, -- vert tendre des houppiers voxel
			Leaf2 = { 126, 178, 72 },
			Trunk = { 118, 82, 54 },
			Rock = { 182, 104, 70 },
			Rock2 = { 200, 124, 84 },
			Mound = { 190, 102, 66 }, -- termitiere rouge-orange
			Sand = { 218, 204, 150 },
			Water = { 72, 152, 172 },
			Hill = { 156, 150, 80 },
			Far = { 170, 112, 80 },
			Far2 = { 192, 136, 96 },
			Cap = { 160, 206, 100 },
			Wall1 = { 182, 96, 64 }, -- graphismes 2 : strates plus contrastees (avant 178,94,64 / 200,116,76 / 160,82,56)
			Wall2 = { 214, 134, 86 },
			Wall3 = { 154, 76, 52 },
			WallTop = { 160, 206, 100 },
			Pebble = { 180, 172, 128 }, -- retours3 : caillou de DECOR discret (proche du sol, neutre) ; les rochers mortels sont ardoise
		}),
		Plane1 = { { "Pebble", 4 }, { "Tuft", 3 }, { "GrassTuft", 3 }, { "FlowerTuft", 2 } },
		Plane2 = {
			{ "AcaciaA", 3 },
			{ "AcaciaB", 3 },
			{ "Baobab", 2 },
			{ "TermiteMound", 4 }, -- fluidite (A) : VultureMound (vautour decoratif perche, non capturable) retire
			{ "RockBig", 1 },
			{ "DryBush", 2 },
			-- lot art3 : petite termitiere, ranch du rodeo (cloture, foin, panneau), poids faibles (decor sobre)
			{ "TermiteSmall", 2 },
			{ "Fence", 1 },
			{ "Haybales", 1 },
			{ "Sign", 1 },
			{ "Bush", 2 }, -- v95 : buissons (modele bush) entre les acacias
		},
		Plane3 = {
			{ "AcaciaSmall", 3 },
			{ "AcaciaA", 2 }, -- v95 : acacias approuves sur la terrasse (silhouettes sur le ciel)
			{ "DryBush", 2 },
			{ "TermiteMound", 2 }, -- fluidite (A) : VultureMound retire (aucun animal decoratif au sol)
			{ "TermiteTall", 1 },
			{ "GroundTile", 2 },
			-- ranch sur la terrasse (place suffisante) : angle de cloture et charrette de foin
			{ "FenceCorner", 1 },
			{ "Cart", 1 },
		},
		Dense = 1,
		PropAssets = {
			Fence = "fence",
			Haybales = "haybales",
			Sign = "sign",
			FenceCorner = "fence_corner",
			Cart = "cart",
		},
		Tile = "sand",
		Assets = {
			AcaciaA = "acacia_a",
			AcaciaB = "acacia_b",
			RockBig = "rock_a",
			RockSmall = "rock_b",
			TermiteMound = "termite_mound",
			-- Art V3 (decor Blender, lot decor) : modeles approuves, repli procedural conserve
			Baobab = "baobab",
			GrassTuft = "grass_tuft",
			FlowerTuft = "flower_tuft", -- graphismes 2
			TermiteSmall = "termite_small",
			TermiteTall = "termite_tall",
			Bush = "bush",
		},
	},
	-- Jungle : parois vertes et vegetales, lianes, arbres denses.
	Jungle = {
		Ground = ground("Jungle", { 36, 84, 46 }, { 78, 138, 70 }, { 44, 96, 48 }, { 40, 90, 40 }, nil, {
			Lane = { 120, 98, 62 }, -- boue tassee
			Edge = { 44, 96, 48 },
			Tile = { 92, 118, 96 }, -- pierres moussues
			Tile2 = { 150, 150, 104 },
		}),
		Palette = palette({
			Leaf = { 60, 132, 62 },
			Leaf2 = { 84, 156, 74 },
			Trunk = { 92, 66, 44 },
			Rock = { 110, 120, 98 },
			Rock2 = { 132, 142, 116 },
			Water = { 58, 142, 150 },
			Sand = { 168, 150, 100 },
			Hill = { 44, 102, 52 },
			Far = { 66, 110, 96 },
			Far2 = { 84, 128, 106 },
			Cap = { 98, 152, 112 },
			Wall1 = { 92, 118, 66 }, -- graphismes 2 (avant Wall2 112,140,78 / Wall3 76,100,58)
			Wall2 = { 120, 150, 82 },
			Wall3 = { 70, 94, 54 },
			WallTop = { 86, 152, 72 },
			Vine = { 44, 96, 44 },
			Pebble = { 100, 122, 88 }, -- retours3 : caillou moussu discret
		}),
		Plane1 = { { "Tuft", 4 }, { "Fern", 3 }, { "Pebble", 2 }, { "GrassTuft", 3 }, { "FlowerTuft", 1 } },
		Plane2 = {
			{ "JungleTree", 4 },
			{ "JungleTreeTall", 3 },
			{ "Bush", 3 },
			{ "RockBig", 1 },
			{ "Crates", 1 },
			{ "Barrel", 1 },
		},
		Plane3 = { { "JungleTree", 3 }, { "Bush", 2 }, { "GroundTile", 1 }, { "JungleTreeTall", 2 } },
		Dense = 1.6,
		Vines = true,
		PropAssets = { Crates = "crates", Barrel = "barrel" },
		Tile = "grass",
		Assets = {
			RockBig = "rock_a",
			RockSmall = "rock_b",
			JungleTreeTall = "palm",
			Bush = "bush",
			GrassTuft = "grass_tuft", -- v95 : herbes approuvees (les cailloux restent proceduraux : teinte de la jungle)
			FlowerTuft = "flower_tuft", -- graphismes 2
		},
	},
	-- Montagnes glacees : roche grise bleutee en strates, neige au sommet, epiceas, pics de glace.
	Glacier = {
		Ground = ground(
			"Glacier",
			{ 132, 150, 166 },
			{ 214, 228, 238 },
			{ 150, 166, 178 },
			{ 236, 244, 252 },
			{ 90, 104, 122 },
			{
				Lane = { 232, 238, 246 }, -- neige tassee
				Edge = { 150, 166, 178 }, -- pierre au pied
				Tile = { 214, 232, 246 }, -- plaques de glace
				Tile2 = { 150, 170, 192 },
			}
		),
		Palette = palette({
			Leaf = { 58, 98, 82 }, -- epicea
			Leaf2 = { 80, 120, 100 },
			Trunk = { 86, 66, 52 },
			Rock = { 122, 134, 150 }, -- granit
			Rock2 = { 150, 162, 178 },
			Crystal = { 160, 210, 238 }, -- glace de glacier
			Crystal2 = { 200, 230, 248 },
			Cap = { 240, 246, 252 },
			Sand = { 206, 214, 222 },
			Water = { 96, 160, 210 },
			Hill = { 120, 134, 140 },
			Far = { 118, 130, 150 },
			Far2 = { 150, 162, 182 },
			Wall1 = { 120, 132, 152 }, -- graphismes 2 (avant 124,136,154 / 146,158,176 / 108,120,140)
			Wall2 = { 152, 166, 186 },
			Wall3 = { 100, 112, 134 },
			WallTop = { 238, 244, 252 },
			Pebble = { 150, 166, 182 }, -- retours3 : caillou de decor discret (les eboulis mortels sont brun sombre)
		}),
		Plane1 = { { "Pebble", 4 }, { "IceChip", 3 }, { "Tuft", 1 } },
		Plane2 = {
			{ "Pine", 4 },
			{ "RockBig", 3 },
			{ "IceSpike", 2 },
			{ "Snowdrift", 1 },
			{ "Minecart", 1 },
			-- camp minier : la lanterne sur poteau eclaire la plaine (ancien feu de camp de remplacement) ; le feu de
			-- camp reste au sommet, avec une voie de wagonnet
			{ "Lantern", 1 },
		},
		Plane3 = {
			{ "Pine", 3 },
			{ "RockBig", 1 },
			{ "GroundTile", 2 },
			{ "Campfire", 1 },
			{ "Rails", 1 },
			{ "BackRock", 2 }, -- graphismes 2 : rochers de fond enneiges (silhouettes plus hautes)
			{ "IceSpike", 1 },
		},
		Dense = 1,
		TopMaterial = "Snow",
		PropAssets = { Minecart = "minecart", Campfire = "campfire", Lantern = "lantern", Rails = "rails" },
		Tile = "ice",
		Assets = {
			RockBig = "rock_a",
			RockSmall = "rock_b",
			Pine = "pine_snow",
			IceSpike = "ice_crystal", -- graphismes 2
			BackRock = "rock_snow",
		},
	},
	-- Terrains polaires : banquise blanche et bleu clair, congeres, pics de glace.
	Polar = {
		Ground = ground(
			"Polar",
			{ 200, 218, 240 },
			{ 248, 252, 255 },
			{ 218, 232, 246 },
			{ 246, 250, 255 },
			{ 120, 160, 200 },
			{
				Lane = { 252, 253, 255 }, -- piste de neige damee
				Edge = { 218, 232, 246 },
				Tile = { 228, 242, 255 }, -- plaques de banquise
				Tile2 = { 176, 206, 236 },
			}
		),
		Palette = palette({
			Leaf = { 80, 120, 104 },
			Leaf2 = { 104, 142, 124 },
			Trunk = { 92, 70, 56 },
			Rock = { 178, 196, 216 },
			Rock2 = { 208, 222, 238 },
			Crystal = { 176, 218, 244 },
			Crystal2 = { 216, 238, 252 },
			Cap = { 248, 251, 255 },
			Sand = { 238, 244, 252 },
			Water = { 120, 176, 220 },
			Hill = { 230, 240, 250 },
			Far = { 186, 204, 226 },
			Far2 = { 212, 226, 242 },
			Wall1 = { 196, 218, 238 }, -- graphismes 2 (avant 202,222,240 / 226,238,250 / 182,206,230)
			Wall2 = { 228, 240, 252 },
			Wall3 = { 170, 198, 226 },
			WallTop = { 250, 252, 255 },
			Pebble = { 168, 194, 220 },
		}),
		Plane1 = { { "IceChip", 4 }, { "Pebble", 3 }, { "Tuft", 1 } },
		Plane2 = {
			{ "Snowdrift", 4 },
			{ "IceSpike", 4 },
			{ "RockBig", 2 },
			{ "Pine", 1 },
			{ "Campfire", 1 },
			{ "Flag", 1 },
			-- camp d'expedition : lanterne sur poteau et caisse de vivres a cote du feu de camp
			{ "Lantern", 1 },
			{ "Crate", 1 },
		},
		Plane3 = { { "Snowdrift", 3 }, { "IceSpike", 2 }, { "GroundTile", 2 }, { "BackRock", 1 } },
		Dense = 1,
		WallMaterial = "Glacier",
		TopMaterial = "Snow",
		PropAssets = { Campfire = "campfire", Flag = "flag", Lantern = "lantern", Crate = "crate" },
		Tile = "ice",
		Assets = { Pine = "pine_snow", IceSpike = "ice_crystal", BackRock = "rock_snow" }, -- graphismes 2 : cristaux, rochers
	},
	-- Antique, Olympe : marbre beige en strates, colonnes et portiques, oliviers.
	Olympus = {
		Ground = ground("Olympus", { 196, 176, 132 }, { 240, 232, 214 }, { 186, 170, 124 }, { 150, 160, 96 }, nil, {
			Lane = { 192, 164, 120 }, -- voie poudreuse
			Edge = { 186, 170, 124 },
			Tile = { 242, 236, 222 }, -- dalles de marbre
			Tile2 = { 200, 186, 154 },
		}),
		Palette = palette({
			Leaf = { 132, 156, 84 }, -- olivier
			Leaf2 = { 156, 176, 100 },
			Trunk = { 110, 90, 66 },
			Rock = { 236, 230, 216 }, -- marbre
			Rock2 = { 248, 244, 232 },
			Crystal = { 222, 186, 92 }, -- chapiteaux dores
			Crystal2 = { 240, 214, 130 },
			Cap = { 196, 104, 70 }, -- terre cuite
			Sand = { 226, 210, 170 },
			Water = { 70, 150, 200 },
			Hill = { 168, 160, 104 },
			Far = { 168, 158, 136 },
			Far2 = { 196, 186, 164 },
			Wall1 = { 222, 208, 178 }, -- graphismes 2 (avant 224,212,184 / 238,230,210 / 206,192,162)
			Wall2 = { 242, 234, 214 },
			Wall3 = { 198, 182, 150 },
			WallTop = { 158, 178, 104 },
			Pebble = { 204, 188, 152 },
		}),
		Plane1 = { { "Pebble", 4 }, { "Tuft", 3 }, { "GrassTuft", 1 }, { "FlowerTuft", 2 } },
		Plane2 = {
			{ "Pillar", 4 },
			{ "BrokenColumn", 2 }, -- graphismes 2 : colonnes brisees
			{ "AcaciaSmall", 3 },
			{ "Arch", 2 },
			{ "RockBig", 1 },
			{ "Barrels", 1 },
			{ "Bush", 2 }, -- v95 : maquis (modele bush) et cypres (modele pine)
			{ "Pine", 1 },
		},
		Plane3 = {
			{ "Pillar", 2 },
			{ "AcaciaSmall", 3 },
			{ "GroundTile", 2 },
			{ "Bush", 2 },
			{ "BrokenColumn", 1 },
			{ "BackRock", 1 },
		},
		Dense = 1,
		PropAssets = { Barrels = "barrels" },
		Tile = "grass",
		Assets = {
			GrassTuft = "grass_tuft",
			Bush = "bush",
			Pine = "pine",
			FlowerTuft = "flower_tuft", -- graphismes 2
			BrokenColumn = "column_broken",
			BackRock = "rock_back",
		},
	},
	-- Antique, Grande Muraille : pierre claire en strates (gradins de la muraille), herbe jade, bambous et pins.
	GreatWall = {
		Ground = ground("GreatWall", { 110, 140, 96 }, { 196, 192, 176 }, { 104, 136, 88 }, { 80, 130, 76 }, nil, {
			Lane = { 172, 150, 108 }, -- route de terre
			Edge = { 104, 136, 88 }, -- herbe jade
			Tile = { 176, 170, 152 }, -- pavage
			Tile2 = { 126, 122, 108 },
		}),
		Palette = palette({
			Leaf = { 80, 138, 88 }, -- jade
			Leaf2 = { 112, 162, 100 },
			Trunk = { 124, 142, 74 }, -- bambou
			Rock = { 176, 170, 154 }, -- pierre de la muraille
			Rock2 = { 196, 190, 174 },
			Cap = { 172, 58, 44 }, -- laque rouge
			Sand = { 190, 180, 150 },
			Water = { 76, 148, 168 },
			Hill = { 92, 136, 84 },
			Far = { 106, 128, 116 },
			Far2 = { 132, 154, 136 },
			Wall1 = { 170, 164, 148 }, -- graphismes 2 (avant 172,166,150 / 194,188,172 / 152,146,132)
			Wall2 = { 198, 192, 176 },
			Wall3 = { 142, 136, 122 },
			WallTop = { 108, 160, 98 },
			Pebble = { 132, 128, 118 },
		}),
		Plane1 = { { "Tuft", 3 }, { "GrassTuft", 3 }, { "Pebble", 2 }, { "FlowerTuft", 2 } },
		Plane2 = {
			{ "JungleTreeTall", 3 },
			{ "Pine", 3 },
			{ "Arch", 2 },
			{ "RockBig", 1 },
			{ "Cherry", 2 },
			{ "Flag", 1 },
			{ "Lantern", 1 },
		},
		Plane3 = {
			{ "Mesa", 2 },
			{ "Pine", 3 },
			{ "Cherry", 1 },
			{ "GroundTile", 1 },
			{ "Bush", 1 },
			{ "BackRock", 2 },
		},
		Dense = 1,
		PropAssets = { Flag = "flag", Lantern = "lantern" },
		Tile = "grass",
		Assets = {
			RockBig = "rock_a",
			RockSmall = "rock_b",
			Pine = "pine",
			Cherry = "cherry",
			Bush = "bush",
			GrassTuft = "grass_tuft",
			FlowerTuft = "flower_tuft", -- graphismes 2
			BackRock = "rock_back",
		},
	},
	-- EN SOMMEIL (plus en course ; biomes gardes pour les archives et une eventuelle reprise).
	Desert = {
		Ground = ground("Desert", { 170, 98, 58 }, { 224, 160, 104 }, { 188, 108, 64 }, { 150, 120, 60 }),
		Palette = palette({
			Leaf = { 98, 130, 62 }, -- cactus
			Leaf2 = { 122, 142, 72 },
			Trunk = { 112, 78, 52 },
			Rock = { 186, 98, 62 }, -- brique
			Rock2 = { 214, 134, 86 }, -- ocre
			Sand = { 228, 186, 124 },
			Water = { 80, 150, 170 },
			Hill = { 212, 150, 98 },
			Far = { 176, 86, 56 },
			Far2 = { 202, 116, 74 },
			Cap = { 228, 164, 106 },
			Wall1 = { 182, 96, 62 },
			Wall2 = { 210, 130, 84 },
			Wall3 = { 160, 82, 52 },
			WallTop = { 226, 170, 110 },
		}),
		Plane1 = { { "Pebble", 4 }, { "Tuft", 2 }, { "GrassTuft", 1 } },
		Plane2 = { { "Cactus", 3 }, { "RockBig", 3 }, { "Arch", 1 }, { "CactusSmall", 2 }, { "Cart", 1 } },
		Plane3 = { { "Cactus", 2 }, { "RockBig", 2 } },
		Dense = 1,
		PropAssets = { Cart = "cart" },
		Tile = "sand",
		Assets = { RockBig = "rock_b", Cactus = "cactus", CactusSmall = "cactus_small" },
	},
	PurpleCanyon = {
		-- lavande / amethyste : distinct du violet saturé du guide (Theme.Palette.GuidePurple)
		Ground = ground("PurpleCanyon", { 150, 122, 202 }, { 204, 184, 236 }, { 154, 130, 198 }, { 140, 120, 200 }),
		Palette = palette({
			Leaf = { 132, 152, 204 },
			Leaf2 = { 158, 176, 220 },
			Trunk = { 120, 100, 150 },
			Rock = { 152, 132, 188 },
			Rock2 = { 178, 160, 216 },
			Crystal = { 212, 186, 252 },
			Crystal2 = { 238, 216, 255 },
			Stem = { 228, 216, 238 },
			Cap = { 206, 124, 190 },
			Sand = { 198, 178, 222 },
			Water = { 122, 162, 224 },
			Hill = { 140, 120, 178 },
			Far = { 122, 102, 172 },
			Far2 = { 148, 126, 198 },
			Wall1 = { 152, 130, 190 },
			Wall2 = { 178, 158, 214 },
			Wall3 = { 134, 114, 174 },
			WallTop = { 204, 184, 236 },
			Pebble = { 150, 128, 186 },
		}),
		Plane1 = { { "IceChip", 3 }, { "Pebble", 3 }, { "Tuft", 1 } },
		Plane2 = { { "CrystalCluster", 3 }, { "Pillar", 3 }, { "Mushroom", 3 }, { "RockBig", 1 } },
		Plane3 = { { "CrystalCluster", 2 }, { "Mushroom", 2 } },
		Dense = 1,
		Assets = {},
	},
	Snow = {
		Ground = ground("Snow", { 196, 214, 238 }, { 246, 250, 255 }, { 214, 228, 242 }, { 250, 252, 255 }, {
			120,
			150,
			190,
		}),
		Palette = palette({
			Leaf = { 56, 98, 84 }, -- epicea sombre
			Leaf2 = { 82, 124, 106 },
			Trunk = { 92, 70, 56 },
			Rock = { 170, 184, 202 },
			Rock2 = { 202, 216, 232 },
			Crystal = { 168, 214, 242 },
			Crystal2 = { 212, 236, 252 },
			Cap = { 246, 250, 255 },
			Sand = { 236, 242, 250 },
			Water = { 140, 190, 228 },
			Hill = { 226, 236, 248 },
			Far = { 170, 190, 216 },
			Far2 = { 200, 216, 234 },
			Wall1 = { 176, 190, 208 },
			Wall2 = { 204, 216, 232 },
			Wall3 = { 156, 172, 194 },
			WallTop = { 246, 250, 255 },
			Pebble = { 150, 166, 188 },
		}),
		Plane1 = { { "IceChip", 3 }, { "Pebble", 3 }, { "Tuft", 1 } },
		Plane2 = { { "Pine", 5 }, { "IceSpike", 2 }, { "RockBig", 2 }, { "Snowdrift", 2 } },
		Plane3 = { { "Pine", 3 }, { "Snowdrift", 2 } },
		Dense = 1,
		TopMaterial = "Snow",
		Assets = { Pine = "pine_snow" },
	},
}

-- Graphismes 2 : couleurs derivees des falaises de chaque ile (si la palette ne les donne pas) : Lip = arete eclaircie des
-- strates (Wall2 vers un blanc chaud), Fringe = frange du bord des terrasses (vegetation plus sombre que l'herbe du sommet,
-- neige plus claire sur les iles froides).
for _, biome in pairs(Scenery.Biomes) do
	local pal = biome.Palette
	pal.Lip = pal.Lip or mix(pal.Wall2, { 255, 248, 232 }, 0.38)
	if biome.TopMaterial == "Snow" then
		pal.Fringe = pal.Fringe or mix(pal.WallTop, pal.Wall1, 0.35) -- corniche de neige ombree (bleutee)
	else
		pal.Fringe = pal.Fringe or mix(pal.WallTop, { 34, 62, 28 }, 0.28)
	end
end
-- fleurs des touffes par ile (repli procedural ; le modele garde ses propres couleurs)
Scenery.Biomes.Olympus.Palette.Bloom = { 250, 246, 236 }
Scenery.Biomes.Olympus.Palette.Bloom2 = { 236, 132, 168 }
Scenery.Biomes.GreatWall.Palette.Bloom = { 244, 150, 186 }
Scenery.Biomes.Jungle.Palette.Bloom = { 244, 128, 70 }

-- Couleur RGB d'une cle de palette (nuance `shade` autour de 1).
function Scenery.partColor(zone: string, key: string, shade: number?)
	local biome = Scenery.Biomes[zone] or Scenery.Biomes.Savanna
	local c = biome.Palette[key] or biome.Ground[key] or { 128, 128, 128 }
	local s = shade or 1
	return {
		math.clamp(math.floor(c[1] * s + 0.5), 0, 255),
		math.clamp(math.floor(c[2] * s + 0.5), 0, 255),
		math.clamp(math.floor(c[3] * s + 0.5), 0, 255),
	}
end

-- TYPES D'OBJETS ---------------------------------------------------------------------------------------------------
-- Recette : liste de pieces { S = forme, O = decalage {x,y,z} (y depuis le sol), Z = taille, R = rotation locale (degres), C = cle de palette }.
-- Formes : Block, Ball (SpecialMesh sphere), Cyl (cylindre d'axe X ; R = {0,0,90} pour le dresser).
-- Style voxel : blocs alignes (rotations nulles), orientation par quart de tour seulement (Scenery.segmentPlan).
-- Box = bloc unique dont taille, position et couleur viennent de l'objet (falaises, lianes).
local function P(shape, o, z, r, c)
	return { S = shape, O = o, Z = z, R = r or { 0, 0, 0 }, C = c }
end

local K = {}

-- plan 1 : details minuscules (Tiny : autorises dans les couloirs, sans collision)
-- retours3 (« les pierres ne sont pas assez voyantes ») : le caillou de DECOR (non mortel) reste discret pour ne jamais
-- passer pour un rocher-obstacle : petit et plat (<= 0,6 x 0,27 stud), teinte proche du sol (ObstacleLook.Thresholds
-- .Pebble), sans contour ni ombre ; plus de modele « pebbles » (cailloux rouges du kit) dans les couloirs.
K.Pebble = {
	Plane = 1,
	Asset = true,
	Scale = { 0.5, 0.85 },
	Parts = { P("Block", { 0, 0.16, 0 }, { 0.7, 0.32, 0.6 }, nil, "Pebble") },
}
K.IceChip =
	{ Plane = 1, Scale = { 0.7, 1.3 }, Parts = { P("Block", { 0, 0.45, 0 }, { 0.9, 0.9, 0.9 }, nil, "Crystal") } }
K.Tuft = {
	Plane = 1,
	Parts = {
		P("Block", { 0, 0.4, 0 }, { 1.8, 0.8, 0.6 }, nil, "Leaf2"),
		P("Block", { 0, 0.6, 0 }, { 0.6, 1.2, 1.8 }, nil, "Leaf"),
	},
}
K.GrassTuft = {
	Asset = true, -- modele Art V3 (Assets.Decor) si le biome le mappe, sinon cette recette (repli)
	Plane = 1,
	Parts = {
		P("Block", { 0, 0.9, 0 }, { 0.5, 1.8, 0.5 }, { 12, 0, 10 }, "Leaf"),
		P("Block", { 0.5, 0.7, 0.3 }, { 0.4, 1.4, 0.4 }, { -15, 40, -12 }, "Leaf2"),
	},
}
K.Fern = {
	Plane = 1,
	Parts = {
		P("Block", { 0, 1, 0 }, { 0.3, 2, 3.4 }, { 20, 0, 0 }, "Leaf2"),
		P("Block", { 0, 1, 0 }, { 3.4, 2, 0.3 }, { 0, 0, 20 }, "Leaf"),
	},
}
-- graphismes 2 : touffe fleurie (modele Blender flower_tuft si approuve, sinon cette recette) ; detail minuscule du plan 1
K.FlowerTuft = {
	Asset = true,
	Plane = 1,
	Parts = {
		P("Block", { 0, 0.45, 0 }, { 1.6, 0.9, 1.6 }, nil, "Leaf2"),
		P("Block", { 0.35, 1.05, 0.25 }, { 0.5, 0.3, 0.5 }, nil, "Bloom"),
		P("Block", { -0.4, 0.95, -0.3 }, { 0.45, 0.3, 0.45 }, nil, "Bloom2"),
	},
}

-- plan 2 : plaine hors couloirs
K.DryBush = {
	Plane = 2,
	Parts = {
		P("Block", { 0, 1, 0 }, { 3, 2, 3 }, nil, "Leaf2"),
		P("Block", { 0.3, 2.4, 0.2 }, { 2, 1, 2 }, nil, "Leaf"),
	},
}
K.Bush = {
	Asset = true, -- modele Art V3 (Assets.Decor) si le biome le mappe, sinon cette recette (repli)
	Plane = 2,
	Parts = {
		P("Block", { 0, 1.1, 0 }, { 3.4, 2.2, 3.4 }, nil, "Leaf"),
		P("Block", { -0.3, 2.7, 0.2 }, { 2.4, 1.2, 2.4 }, nil, "Leaf2"),
	},
}
K.RockSmall = { Plane = 2, Parts = { P("Block", { 0, 0.8, 0 }, { 2.6, 1.6, 2.2 }, nil, "Rock") }, Asset = true }
K.Stump = { Plane = 2, Parts = { P("Cyl", { 0, 1.1, 0 }, { 2.2, 1.8, 1.8 }, { 0, 0, 90 }, "Trunk") } }
K.Bones = {
	Plane = 2,
	Parts = {
		P("Block", { 0, 0.3, 0 }, { 3.4, 0.5, 0.5 }, nil, "Bone"),
		P("Block", { 0.3, 0.3, 0.6 }, { 0.5, 0.5, 2 }, nil, "Bone"),
	},
}
K.FallenLog = { Plane = 2, Parts = { P("Cyl", { 0, 0.9, 0 }, { 7, 1.8, 1.8 }, nil, "Trunk") } }
K.CactusSmall = {
	Asset = true, -- modele Art V3 (Assets.Decor) si le biome le mappe, sinon cette recette (repli)
	Plane = 2,
	Parts = {
		P("Block", { 0, 1.8, 0 }, { 1, 3.6, 1 }, nil, "Leaf"),
		P("Block", { 0.9, 2.2, 0 }, { 1.2, 0.7, 0.7 }, nil, "Leaf"),
	},
}
K.Crystal = {
	Plane = 2,
	Parts = {
		P("Block", { 0, 3, 0 }, { 1.4, 6, 1.4 }, { 8, 30, 8 }, "Crystal"),
		P("Block", { 1, 2, 0.5 }, { 1, 4, 1 }, { -12, 10, 15 }, "Crystal2"),
	},
}
K.PineSmall = {
	Plane = 2,
	Parts = {
		P("Block", { 0, 1, 0 }, { 0.9, 2, 0.9 }, nil, "Trunk"),
		P("Block", { 0, 3, 0 }, { 4.6, 2.4, 4.6 }, nil, "Leaf"),
		P("Block", { 0, 5, 0 }, { 2.8, 2.4, 2.8 }, nil, "Leaf2"),
	},
}
K.Snowdrift = { Plane = 2, Parts = { P("Ball", { 0, 0.4, 0 }, { 8, 2.4, 5 }, nil, "Cap") } }
-- acacias voxel : tronc fin, houppier plat en deux etages decales (reference)
K.AcaciaA = {
	Plane = 2,
	Asset = true,
	Scale = { 0.8, 1.3 },
	Parts = {
		P("Block", { 0, 3.5, 0 }, { 1.4, 7, 1.4 }, nil, "Trunk"),
		P("Block", { 1, 6.6, 0 }, { 1, 1.6, 1 }, nil, "Trunk"),
		P("Block", { 0.5, 7.9, 0 }, { 11, 1.6, 9 }, nil, "Leaf"),
		P("Block", { 0.5, 9.2, -0.5 }, { 7, 1.2, 6 }, nil, "Leaf2"),
	},
}
K.AcaciaB = {
	Plane = 2,
	Asset = true,
	Scale = { 0.8, 1.3 },
	Parts = {
		P("Block", { 0, 4, 0 }, { 1.6, 8, 1.6 }, nil, "Trunk"),
		P("Block", { -1, 8.8, 0 }, { 12, 1.8, 10 }, nil, "Leaf"),
		P("Block", { -1, 10.2, 0.5 }, { 6, 1.2, 7 }, nil, "Leaf2"),
	},
}
K.AcaciaSmall = {
	Plane = 2,
	Parts = {
		P("Block", { 0, 2, 0 }, { 1, 4, 1 }, nil, "Trunk"),
		P("Block", { 0, 4.6, 0 }, { 6, 1.2, 5 }, nil, "Leaf"),
	},
}
-- baobab voxel : tronc massif, petit houppier
K.Baobab = {
	Asset = true, -- modele Art V3 (Assets.Decor) si le biome le mappe, sinon cette recette (repli)
	Plane = 2,
	Scale = { 0.8, 1.2 },
	Parts = {
		P("Block", { 0, 3.5, 0 }, { 3.6, 7, 3.6 }, nil, "Trunk"),
		P("Block", { 0, 7.7, 0 }, { 2.2, 1.4, 2.2 }, nil, "Trunk"),
		P("Block", { 0, 9.2, 0 }, { 9, 2.2, 8 }, nil, "Leaf"),
		P("Block", { 0.8, 10.8, 0.4 }, { 5, 1.2, 5 }, nil, "Leaf2"),
	},
}
-- termitiere rouge en escalier voxel (trois etages decales)
K.TermiteMound = {
	Plane = 2,
	Asset = true,
	Parts = {
		P("Block", { 0, 1.6, 0 }, { 4.6, 3.2, 4.6 }, nil, "Mound"),
		P("Block", { 0.5, 4.4, 0.4 }, { 3, 2.6, 3 }, nil, "Mound"),
		P("Block", { 0.9, 6.6, 0.6 }, { 1.6, 2, 1.6 }, nil, "Mound"),
	},
}
-- fluidite (A) : K.VultureMound (vautour decoratif perche sur une termitiere, non capturable) supprime : en course, plus
-- aucun animal qu'on ne peut pas dompter (retour v114 « troupeaux noirs pas domptables »).
K.RockBig = {
	Plane = 2,
	Asset = true,
	Parts = {
		P("Block", { 0, 2, 0 }, { 7, 4, 6 }, nil, "Rock"),
		P("Block", { 1.5, 4.8, 0.5 }, { 4, 2, 3.5 }, nil, "Rock2"),
	},
}
K.JungleTree = {
	Plane = 2,
	Parts = {
		P("Block", { 0, 6, 0 }, { 2, 12, 2 }, nil, "Trunk"),
		P("Block", { 0, 14, 0 }, { 12, 5, 12 }, nil, "Leaf"),
		P("Block", { 2, 17.5, 1 }, { 8, 3, 8 }, nil, "Leaf2"),
	},
}
K.JungleTreeTall = {
	Asset = true, -- modele Art V3 (Assets.Decor) si le biome le mappe, sinon cette recette (repli)
	Plane = 2,
	Parts = {
		P("Block", { 0, 9, 0 }, { 1.8, 18, 1.8 }, nil, "Trunk"),
		P("Block", { 0, 19, 0 }, { 10, 4.5, 10 }, nil, "Leaf"),
		P("Block", { 0, 22.5, 0 }, { 6, 3, 6 }, nil, "Leaf2"),
	},
}
K.Cactus = {
	Asset = true, -- modele Art V3 (Assets.Decor) si le biome le mappe, sinon cette recette (repli)
	Plane = 2,
	Parts = {
		P("Block", { 0, 3, 0 }, { 1.1, 6, 1.1 }, nil, "Leaf"),
		P("Block", { 1.3, 3.6, 0 }, { 2, 0.8, 0.8 }, nil, "Leaf"),
		P("Block", { 2.2, 4.6, 0 }, { 0.8, 2.2, 0.8 }, nil, "Leaf2"),
	},
}
K.Arch = {
	Plane = 2,
	Parts = {
		P("Block", { -5, 5, 0 }, { 3.5, 10, 4 }, nil, "Rock"),
		P("Block", { 5, 5, 0 }, { 3.5, 10, 4 }, nil, "Rock"),
		P("Block", { 0, 11.5, 0 }, { 14, 3, 4.5 }, nil, "Rock2"),
	},
}
K.CrystalCluster = {
	Plane = 2,
	Parts = {
		P("Block", { 0, 5, 0 }, { 2.4, 10, 2.4 }, { 6, 20, 5 }, "Crystal"),
		P("Block", { 2.5, 3.5, 1 }, { 1.8, 7, 1.8 }, { -10, 50, 14 }, "Crystal2"),
		P("Block", { -2.2, 3, -0.8 }, { 1.6, 6, 1.6 }, { 12, 10, -16 }, "Crystal"),
	},
}
-- colonne antique : fut, base et chapiteau (une colonne sur deux penche legerement : ruines)
K.Pillar = {
	Plane = 2,
	Parts = {
		P("Block", { 0, 0.6, 0 }, { 5.6, 1.2, 5.6 }, nil, "Rock2"),
		P("Block", { 0, 9, 0 }, { 4, 15.6, 4 }, nil, "Rock"),
		P("Block", { 0, 17.6, 0 }, { 5.4, 1.6, 5.4 }, nil, "Crystal"),
	},
}
K.Mushroom = {
	Plane = 2,
	Parts = {
		P("Block", { 0, 3.5, 0 }, { 2, 7, 2 }, nil, "Stem"),
		P("Block", { 0, 8, 0 }, { 9, 2.2, 9 }, nil, "Cap"),
		P("Block", { 0, 9.6, 0 }, { 6, 1.4, 6 }, nil, "Cap"),
	},
}
K.Pine = {
	Asset = true, -- modele Art V3 (Assets.Decor) si le biome le mappe, sinon cette recette (repli)
	Plane = 2,
	Parts = {
		P("Block", { 0, 1.5, 0 }, { 1.2, 3, 1.2 }, nil, "Trunk"),
		P("Block", { 0, 4.5, 0 }, { 8, 3, 8 }, nil, "Leaf"),
		P("Block", { 0, 7.5, 0 }, { 5.6, 3, 5.6 }, nil, "Leaf2"),
		P("Block", { 0, 10.5, 0 }, { 3.2, 3, 3.2 }, nil, "Leaf"),
	},
}
K.IceSpike = {
	Asset = true, -- graphismes 2 : cristaux de glace Blender (ice_crystal) si le biome le mappe, sinon cette recette
	AssetH = 6.6, -- le modele (plus trapu que la recette) est mis a 6,6 x echelle : il tient dans l'emprise reservee
	Plane = 2,
	Parts = {
		P("Block", { 0, 4, 0 }, { 2.2, 8, 2.2 }, nil, "Crystal"),
		P("Block", { 1.8, 2.5, 0.5 }, { 1.4, 5, 1.4 }, nil, "Crystal2"),
	},
}
K.Mesa = {
	Plane = 2,
	Scale = { 0.8, 1.2 },
	Parts = {
		P("Block", { 0, 7, 0 }, { 30, 14, 24 }, nil, "Rock"),
		P("Block", { 0, 17, 0 }, { 24, 6, 20 }, nil, "Rock2"),
		P("Block", { 0, 21.5, 0 }, { 18, 3, 15 }, nil, "Cap"),
	},
}
-- graphismes 2 : rocher de fond en strates (sommets des falaises : silhouettes plus hautes, variete de hauteur) ; modeles
-- rock_back (pierre et mousse) / rock_snow (granit enneige) ; la recette reserve l'emprise du modele (R >= demi-diagonale)
K.BackRock = {
	Asset = true,
	Plane = 2,
	Scale = { 0.9, 1.3 },
	Parts = {
		P("Block", { 0, 2.6, 0 }, { 6.6, 5.2, 6.6 }, nil, "Rock"),
		P("Block", { 0.4, 6.8, 0.2 }, { 4.4, 3.2, 4.4 }, nil, "Rock2"),
		P("Block", { 0.6, 9.4, 0.3 }, { 3, 2, 3 }, nil, "Cap"),
	},
}
-- graphismes 2 : colonne brisee (Olympe : plaine et terrasses), modele column_broken
K.BrokenColumn = {
	Asset = true,
	Plane = 2,
	Scale = { 0.85, 1.15 },
	Parts = {
		P("Block", { 0, 0.45, 0 }, { 4.6, 0.9, 4.6 }, nil, "Rock2"),
		P("Block", { 0, 4.2, 0 }, { 3, 6.6, 3 }, nil, "Rock"),
		P("Block", { 2.6, 0.8, 1.6 }, { 1.6, 1.6, 1.6 }, nil, "Rock"),
	},
}

-- Lot art3 (decor Blender) : nouveaux types du plan 2 poses par les biomes ; chaque recette est le REPLI procedural (mobile,
-- modele absent) et reserve l'emprise du modele : rayon de recette >= demi-diagonale du modele a la hauteur H de la recette
-- (tests/art_pose.luau), donc un modele ne deborde jamais de la place reservee (ni dans un mur, ni dans la zone de jeu).
K.TermiteSmall = {
	Asset = true,
	Plane = 2,
	Parts = {
		P("Block", { 0, 0.9, 0 }, { 2.7, 1.8, 2.7 }, nil, "Mound"),
		P("Block", { 0.2, 2.3, 0.1 }, { 1.4, 1, 1.4 }, nil, "Mound"),
	},
}
K.TermiteTall = {
	Asset = true,
	Plane = 2,
	Scale = { 0.85, 1.05 },
	Parts = {
		P("Block", { 0, 2, 0 }, { 5.6, 4, 5.6 }, nil, "Mound"),
		P("Block", { 0.3, 5.6, 0.2 }, { 3.6, 3.2, 3.6 }, nil, "Mound"),
		P("Block", { 0.5, 9, 0.3 }, { 2, 4, 2 }, nil, "Mound"),
	},
}
K.Cherry = {
	Asset = true,
	Plane = 2,
	Parts = {
		P("Block", { 0, 2.5, 0 }, { 1, 5, 1 }, nil, "Trunk"),
		P("Block", { 0, 5.8, 0 }, { 7.2, 2.4, 4.6 }, nil, "Blossom"),
		P("Block", { 0, 7.4, 0 }, { 4, 1.2, 3 }, nil, "Blossom2"),
	},
}
-- props (Assets.Props, cles par biome : Biomes[zone].PropAssets)
K.Barrels = {
	Asset = true,
	Plane = 2,
	Scale = { 0.9, 1.1 },
	Parts = {
		P("Block", { -0.6, 0.8, 0 }, { 1.1, 1.6, 1.1 }, nil, "Wood"),
		P("Block", { 0.5, 0.8, 0.1 }, { 1.1, 1.6, 1.1 }, nil, "Wood"),
		P("Block", { 0, 2.3, 0 }, { 1, 1.4, 1 }, nil, "Wood2"),
	},
}
K.Crates = {
	Asset = true,
	Plane = 2,
	Scale = { 0.9, 1.1 },
	Parts = {
		P("Block", { -0.7, 0.7, 0 }, { 1.4, 1.4, 1.4 }, nil, "Wood"),
		P("Block", { 0.7, 0.7, 0 }, { 1.4, 1.4, 1.4 }, nil, "Wood2"),
		P("Block", { -0.3, 1.95, 0 }, { 1.3, 1.3, 1.3 }, nil, "Wood2"),
	},
}
K.Haybales = {
	Asset = true,
	Plane = 2,
	Scale = { 0.9, 1.1 },
	Parts = {
		P("Block", { 0, 0.6, 0 }, { 3.5, 1.2, 1.3 }, nil, "Hay"),
		P("Block", { 0.4, 1.7, 0 }, { 1.6, 1, 1.2 }, nil, "Hay"),
	},
}
K.Fence = {
	Asset = true,
	Plane = 2,
	Scale = { 0.9, 1.1 },
	Parts = {
		P("Block", { -2.6, 1, 0 }, { 0.4, 2, 0.4 }, nil, "Wood"),
		P("Block", { 2.6, 1, 0 }, { 0.4, 2, 0.4 }, nil, "Wood"),
		P("Block", { 0, 1.3, 0 }, { 5.6, 0.3, 0.25 }, nil, "Wood2"),
	},
}
K.Sign = {
	Asset = true,
	Plane = 2,
	Scale = { 0.9, 1.1 },
	Parts = {
		P("Block", { 0, 1.1, 0 }, { 0.35, 2.2, 0.35 }, nil, "Wood"),
		P("Block", { 0, 2.3, 0 }, { 3.4, 1.4, 0.3 }, nil, "Wood2"),
	},
}
-- feu de camp (lumiere chaude des iles froides : sommet du glacier, camp de la banquise)
K.Campfire = {
	Asset = true,
	Plane = 2,
	Scale = { 0.9, 1.1 },
	Parts = {
		P("Block", { 0, 0.25, 0 }, { 2.7, 0.5, 2.7 }, nil, "Rock"),
		P("Block", { 0, 0.9, 0 }, { 0.9, 1.4, 0.9 }, nil, "Ember"),
	},
}
-- lanterne sur poteau (prop_lantern) : poteau, potence, lanterne vitree decalee sur le cote
K.Lantern = {
	Asset = true,
	Plane = 2,
	Scale = { 0.9, 1.1 },
	Parts = {
		P("Block", { -0.35, 1.8, 0 }, { 0.3, 3.6, 0.3 }, nil, "Wood"),
		P("Block", { 0.2, 3.3, 0 }, { 1.2, 0.15, 0.15 }, nil, "Metal"),
		P("Block", { 0.55, 2.45, 0 }, { 0.6, 0.8, 0.6 }, nil, "Ember"),
	},
}
-- tonneau seul et caisse seule (prop_barrel, prop_crate)
K.Barrel = {
	Asset = true,
	Plane = 2,
	Scale = { 0.9, 1.1 },
	Parts = { P("Block", { 0, 0.7, 0 }, { 1.1, 1.4, 1.1 }, nil, "Wood") },
}
K.Crate = {
	Asset = true,
	Plane = 2,
	Scale = { 0.9, 1.1 },
	Parts = { P("Block", { 0, 0.6, 0 }, { 1.2, 1.2, 1.2 }, nil, "Wood2") },
}
-- angle de cloture en L (prop_fence_corner) : deux lisses et le poteau d'angle
K.FenceCorner = {
	Asset = true,
	Plane = 2,
	Scale = { 0.9, 1.1 },
	Parts = {
		P("Block", { 0, 1.3, -2 }, { 4.4, 0.3, 0.3 }, nil, "Wood2"),
		P("Block", { 2, 1.3, 0 }, { 0.3, 0.3, 4.4 }, nil, "Wood2"),
		P("Block", { 2, 0.8, -2 }, { 0.4, 1.6, 0.4 }, nil, "Wood"),
	},
}
-- troncon de voie (prop_rails, 0,38 de haut) : le modele est mis a AssetH = 0,7 (jamais sous AssetGauge.MinY = 0,2,
-- meme reduit a 0,3), d'ou une emprise de ~4 x 11 studs : pose sur les terrasses seulement (plan 3 des biomes)
K.Rails = {
	Asset = true,
	Plane = 2,
	Scale = { 0.9, 1.1 },
	AssetH = 0.7,
	Parts = {
		P("Block", { 0, 0.06, 0 }, { 3.6, 0.12, 11.2 }, nil, "Wood"),
		P("Block", { -0.75, 0.2, 0 }, { 0.2, 0.2, 11.4 }, nil, "Metal"),
		P("Block", { 0.75, 0.2, 0 }, { 0.2, 0.2, 11.4 }, nil, "Metal"),
	},
}
K.Minecart = {
	Asset = true,
	Plane = 2,
	Scale = { 0.9, 1.1 },
	Parts = {
		P("Block", { 0, 0.4, 0 }, { 2.6, 0.8, 5.6 }, nil, "Metal"),
		P("Block", { 0, 1.6, 0 }, { 3.1, 1.6, 6.1 }, nil, "Wood"),
	},
}
K.Cart = {
	Asset = true,
	Plane = 2,
	Scale = { 0.9, 1.1 },
	Parts = {
		P("Block", { 0, 1.6, 0 }, { 3.2, 1, 6 }, nil, "Wood"),
		P("Block", { 0, 0.8, -1 }, { 3.5, 1.6, 1.6 }, nil, "Trunk"),
		P("Block", { 0, 2.4, -2.8 }, { 3, 1.2, 0.3 }, nil, "Wood2"),
	},
}
K.Flag = {
	Asset = true,
	Plane = 2,
	Scale = { 0.9, 1.1 },
	Parts = {
		P("Block", { 0, 2.5, 0 }, { 0.3, 5, 0.3 }, nil, "Wood"),
		P("Block", { 0.9, 4.2, 0 }, { 1.6, 1, 0.12 }, nil, "Cloth"),
	},
}
-- tuile de sol du biome (Assets.Tiles, cle Biomes[zone].Tile) : dalle plate au ras du sol (repli : une dalle de 0,3) ; le
-- modele (bloc biseaute de ~3 studs) est mis a la hauteur AssetH puis enfonce de Sink : seul son dessus (0,3) depasse.
K.GroundTile = {
	Asset = true,
	Plane = 2,
	Flat = true,
	Scale = { 0.9, 1.1 },
	AssetH = 3,
	Sink = 2.7,
	Parts = { P("Block", { 0, 0.15, 0 }, { 6.2, 0.3, 6.2 }, nil, "Sand") },
}

-- plan 4 : horizon (anneau qui suit le joueur)
K.Mountain = {
	Plane = 4,
	Parts = {
		P("Block", { 0, 8, 0 }, { 70, 16, 60 }, { 0, 15, 0 }, "Far"),
		P("Block", { 0, 22, 0 }, { 48, 14, 42 }, { 0, 32, 0 }, "Far2"),
		P("Block", { 0, 34, 0 }, { 28, 12, 24 }, { 0, 10, 0 }, "Far"),
		P("Block", { 0, 42, 0 }, { 14, 6, 12 }, { 0, 40, 0 }, "Cap"),
	},
}
K.MountainLow = {
	Plane = 4,
	Parts = {
		P("Block", { 0, 8, 0 }, { 70, 16, 60 }, { 0, 15, 0 }, "Far"),
		P("Block", { 0, 22, 0 }, { 44, 14, 38 }, { 0, 32, 0 }, "Far2"),
		P("Block", { 0, 31, 0 }, { 20, 6, 16 }, { 0, 10, 0 }, "Cap"),
	},
}

-- plan 0 : sol plat. Taches d'herbe pixelisees (croix de dalles) et fissures de terre craquelee (traits fins).
K.GrassPatch = {
	Plane = 0,
	Flat = true,
	Scale = { 0.8, 1.6 },
	Parts = {
		P("Block", { 0, 0.04, 0 }, { 10, 0.08, 6 }, nil, "Patch"),
		P("Block", { 1, 0.05, 0 }, { 5, 0.1, 11 }, nil, "Patch"),
		P("Block", { -4, 0.06, 3.5 }, { 3, 0.12, 3 }, nil, "Patch2"),
	},
}
K.Crack = {
	Plane = 0,
	Flat = true,
	Scale = { 0.8, 1.5 },
	Parts = {
		P("Block", { 0, 0.02, 0 }, { 0.35, 0.04, 8 }, nil, "Crack"),
		P("Block", { 1.6, 0.02, 5.2 }, { 0.35, 0.04, 4 }, { 0, 35, 0 }, "Crack"),
		P("Block", { -1.4, 0.02, -5 }, { 0.35, 0.04, 4 }, { 0, -40, 0 }, "Crack"),
	},
}

-- v95 : traces de galop (deux bandes de terre tassee, au ras du sol, sous les fissures et les taches d'herbe)
K.Trail = {
	Plane = 0,
	Flat = true,
	Aligned = true, -- toujours dans l'axe de la course
	Scale = { 0.8, 1.3 },
	Parts = {
		-- graphismes 2 : dessus 0,05 (au-dessus du chemin de galop Lane, 0,03)
		P("Block", { -0.9, 0.025, 0 }, { 1.1, 0.05, 16 }, nil, "Dark"),
		P("Block", { 0.9, 0.025, 2.5 }, { 1.1, 0.05, 13 }, nil, "Dark"),
	},
}
-- v95 : bordure herbeuse au pied des falaises (bloc Box plat : largeur et longueur portees par l'objet, dessus 6 cm)
K.Verge = { Plane = 0, Flat = true, Box = true, Parts = { P("Block", { 0, 0, 0 }, { 1, 1, 1 }, nil, "Verge") } }
Scenery.VergeWidth = 3.2
Scenery.VergeTop = 0.06

-- GRAPHISMES 2 : sol en degrade (camera 40 deg plus plate : ~250 studs de sol visibles devant) ---------------------------
-- Chemin de galop / terre battue au centre du couloir (Lane : bande principale + debord irregulier), bande de bord vers
-- les falaises (EdgeBand), motif de dalles de l'ile (Slabs : 2 x 2 dalles plates, joints = sol de base). Tout est plat
-- (dessus <= FlatTop) : aucune marche dans la zone de jeu, aucune collision.
K.Lane = { Plane = 0, Flat = true, Box = true, Parts = { P("Block", { 0, 0, 0 }, { 1, 1, 1 }, nil, "Lane") } }
K.EdgeBand = { Plane = 0, Flat = true, Box = true, Parts = { P("Block", { 0, 0, 0 }, { 1, 1, 1 }, nil, "Edge") } }
K.Slabs = {
	Plane = 0,
	Flat = true,
	Scale = { 0.85, 1.2 },
	Parts = {
		P("Block", { -2, 0.035, -2 }, { 3.5, 0.07, 3.5 }, nil, "Tile"),
		P("Block", { 2, 0.035, -2 }, { 3.5, 0.07, 3.5 }, nil, "Tile2"),
		P("Block", { -2, 0.035, 2 }, { 3.5, 0.07, 3.5 }, nil, "Tile2"),
		P("Block", { 2.1, 0.035, 2.2 }, { 3.3, 0.07, 3.1 }, nil, "Tile"),
	},
}
Scenery.Lane = {
	Width = 13, -- bande principale (couloirs : 48 studs ; le chemin couvre le tiers central)
	Top = 0.03,
	SpurWidth = 3.5, -- debord irregulier d'un cote (bord de chemin non rectiligne)
	SpurMin = 40,
	SpurMax = 80,
	Drift = 1.2, -- decalage lateral maximal de la bande principale (fonction continue de la distance)
	DriftLength = 200,
}
Scenery.Edge = { Width = 5, Top = 0.03 }
-- Falaises : arete eclaircie (Lip, sur la premiere strate) et frange de terrasse (Fringe, au bord de l'herbe / la neige du
-- sommet) : bandes posees SUR le dessus d'un bloc, au bord interieur, plus etroites que le recul de la strate suivante
-- (Canyon.CONFIG.SetbackMin) : jamais dans un mur, jamais dans la zone de jeu.
K.Lip = { Plane = 5, Box = true, Parts = { P("Block", { 0, 0, 0 }, { 1, 1, 1 }, nil, "Lip") } }
Scenery.Lip = { Width = 1.3, H = 0.4, FringeWidth = 1.8, FringeH = 0.55 }

-- plan 4 (v95) : lointain. Plaine basse au-dela des falaises (Box : dalles <= 190 studs, jamais « geantes » pour
-- RenderDiag) et collines arrondies posees dessus.
K.FarLand = { Plane = 4, Box = true, Parts = { P("Block", { 0, 0, 0 }, { 1, 1, 1 }, nil, "Hill") } }
K.Hill = {
	Plane = 4,
	Parts = {
		P("Block", { 0, 4, 0 }, { 44, 8, 36 }, nil, "Hill"),
		P("Block", { 2, 10, -2 }, { 26, 6, 22 }, nil, "WallTop"),
	},
}

-- plan 5 : falaises (blocs Box : taille et couleur portees par l'objet)
K.WallBlock = { Plane = 5, Box = true, Parts = { P("Block", { 0, 0, 0 }, { 1, 1, 1 }, nil, "Wall1") } }
K.WallTop = { Plane = 5, Box = true, Parts = { P("Block", { 0, 0, 0 }, { 1, 1, 1 }, nil, "WallTop") } }
K.Vine = { Plane = 5, Box = true, Parts = { P("Block", { 0, 0, 0 }, { 1, 1, 1 }, nil, "Vine") } }

-- Rayon d'emprise (cercle englobant, invariant par rotation) et hauteur calcules sur la recette.
for name, kind in pairs(K) do
	kind.Name = name
	local r, h, tris = 0, 0, 0
	for _, part in ipairs(kind.Parts) do
		local reach = math.sqrt(part.O[1] ^ 2 + part.O[3] ^ 2) + math.sqrt(part.Z[1] ^ 2 + part.Z[3] ^ 2) / 2
		r = math.max(r, reach)
		h = math.max(h, part.O[2] + part.Z[2] / 2)
		tris += Scenery.ShapeTris[part.S] or 12
	end
	kind.R = r
	kind.H = h
	kind.Tris = tris
	kind.Scale = kind.Scale or { 0.85, 1.25 }
	-- detail minuscule : autorise dans les couloirs (plan 1 seulement)
	kind.Tiny = kind.Plane == 1 and h * kind.Scale[2] <= Scenery.TinyHeight and r * kind.Scale[2] <= Scenery.TinyReach
end
Scenery.Kinds = K

-- GRAPHISMES 2 : herbes qui bougent (PC seulement : DeviceProfile.QUALITY[q].GrassSway). Inclinaison douce autour du pied,
-- angle borne par Sway.Max (radians), frequence lente, phase propre a chaque touffe (position) : aucune regle de jeu,
-- aucune collision ; au plus Sway.Limit touffes animees, mises a jour a Sway.Hz.
-- Fluidite (C) : 40 -> 30 touffes, 15 -> 12 Hz, et seulement dans le champ (Reach devant, Behind derriere ; la camera voit
-- ~72 studs derriere le cavalier), plus rien hors champ ; mobile : coupe (DeviceProfile.QUALITY.Low.GrassSway = false).
Scenery.Sway = { Max = 0.09, Freq = 0.55, Limit = 30, Hz = 12, Reach = 160, Behind = 60 }
for _, name in ipairs({ "Tuft", "GrassTuft", "Fern", "FlowerTuft" }) do
	K[name].Sway = true
end
function Scenery.swayAngles(t: number, x: number, z: number): (number, number)
	local S = Scenery.Sway
	local phase = (x * 0.37 + z * 0.11) % (2 * math.pi)
	local gust = 0.65 + 0.35 * math.sin(t * 0.23 + z * 0.013)
	local w = 2 * math.pi * S.Freq
	local ax = S.Max * gust * math.sin(t * w + phase)
	local az = S.Max * 0.45 * gust * math.sin(t * w * 0.7 + phase * 1.3)
	return ax, az
end

-- Accents (props du lot art3, tuiles, termitieres et cerisiers isoles) : au plus MaxAccents par segment, plaine et sommet
-- confondus (v95 : la plaine plus dense reste sobre ; au-dela, on retire un type de vegetation / roche).
Scenery.MaxAccents = 5
for _, name in ipairs({
	"TermiteSmall",
	"TermiteTall",
	"Cherry",
	"Barrels",
	"Crates",
	"Haybales",
	"Fence",
	"Sign",
	"Campfire",
	"Minecart",
	"Cart",
	"Flag",
	"GroundTile",
	"Lantern",
	"Barrel",
	"Crate",
	"FenceCorner",
	"Rails",
}) do
	K[name].Accent = true
end

-- Pieces et triangles d'un objet.
function Scenery.partsOf(item): number
	return #(K[item.Kind] and K[item.Kind].Parts or {})
end

function Scenery.trisOf(item): number
	local kind = K[item.Kind]
	if not kind then
		return 0
	end
	if kind.Box then
		return 12
	end
	return kind.Tris
end

-- Pieces d'un objet en repere piste : { Shape, Pos = {x,y,z}, Size = {x,y,z}, Rot = {rx,ry,rz degres}, Yaw (rad), Color (cle) }.
-- Le client pose chaque piece a CFrame.new(origine + Pos) * Angles(0, Yaw, 0) * Angles(rad(Rot)).
function Scenery.parts(item)
	local kind = K[item.Kind]
	local out = {}
	if not kind then
		return out
	end
	if kind.Box then
		table.insert(out, {
			Shape = "Block",
			Pos = { item.X, item.Top - item.H / 2, item.Z },
			Size = { item.W, item.H, item.D },
			Rot = { 0, 0, 0 },
			Yaw = 0,
			Color = item.Color or kind.Parts[1].C,
		})
		return out
	end
	local s = item.Scale
	local cosY, sinY = math.cos(item.Rot), math.sin(item.Rot)
	for _, part in ipairs(kind.Parts) do
		local ox, oz = part.O[1] * s, part.O[3] * s
		-- CFrame.Angles(0, yaw, 0) : x' = x cos + z sin ; z' = -x sin + z cos
		local px = ox * cosY + oz * sinY
		local pz = -ox * sinY + oz * cosY
		local sy = kind.Flat and 1 or s -- une dalle plate garde son epaisseur (dessus <= FlatTop)
		table.insert(out, {
			Shape = part.S,
			Pos = { item.X + px, item.Y + part.O[2] * sy, item.Z + pz },
			Size = { part.Z[1] * s, part.Z[2] * sy, part.Z[3] * s },
			Rot = part.R,
			Yaw = item.Rot,
			Color = part.C,
		})
	end
	return out
end

-- ZONES ---------------------------------------------------------------------------------------------------------------

-- Liste des zones de la course : chaine "A,B,C" (attribut RunZones) -> liste de zones connues (defaut : GameConfig.Zones).
function Scenery.parseZones(text)
	local out = {}
	if type(text) == "string" then
		for name in string.gmatch(text, "[^,]+") do
			if Scenery.Biomes[name] then
				table.insert(out, name)
			end
		end
	end
	if #out == 0 then
		for _, z in ipairs(GameConfig.Zones) do
			table.insert(out, z)
		end
	end
	return out
end

local function zoneAtIndex(index: number, zones, cfg)
	return Segments.zoneAtIndex(index, { Zones = zones, ZoneSegments = (cfg or GameConfig).ZoneSegments })
end
Scenery.zoneAtIndex = zoneAtIndex

function Scenery.zoneAtZ(z: number, zones, cfg)
	local c = cfg or GameConfig
	return zoneAtIndex(Segments.indexAt(z, c), zones, c)
end

-- Index des segments de decor a garder vivants autour du segment courant (Behind derriere, Ahead devant).
function Scenery.liveRange(cur: number, _cfg)
	return math.max(0, cur - Scenery.Behind), cur + Scenery.Ahead
end

-- BUDGET PAR SEGMENT ---------------------------------------------------------------------------------------------------

-- Segments de decor vivants en meme temps (Behind + courant + Ahead).
function Scenery.ringSize(): number
	return Scenery.Behind + Scenery.Ahead + 1
end

Scenery.BirdParts = 2 -- deux ailes par oiseau d'ambiance (Scenery.birdPose)
-- Horizon = anneau de montagnes + lointain v95 (dalles de plaine lointaine des deux cotes, collines) + oiseaux en vol.
local function horizonCost(quality: string)
	local b = Scenery.Budgets[quality]
	local kind = K[b.HorizonKind]
	local farParts = 2 * (b.FarTiles or 0) + (b.Hills or 0) * #K.Hill.Parts + (b.Birds or 0) * Scenery.BirdParts
	local farTris = 2 * (b.FarTiles or 0) * 12 + (b.Hills or 0) * K.Hill.Tris + (b.Birds or 0) * Scenery.BirdParts * 12
	return b.Horizon * #kind.Parts + farParts, b.Horizon * kind.Tris + farTris
end

-- Pieces et triangles autorises par segment (anneau de segments vivants, horizon deduit).
function Scenery.segmentBudget(quality: string, _cfg)
	local b = Scenery.Budgets[quality]
	local ring = Scenery.ringSize()
	local hParts, hTris = horizonCost(quality)
	return math.floor((b.Parts - hParts) / ring), math.floor((b.Tris - hTris) / ring)
end

-- PLAN D'UN SEGMENT ------------------------------------------------------------------------------------------------------

local function newRng(seed: number, index: number, salt: number)
	local s = math.floor(math.abs(seed)) % 2147483647
	return Segments.newRng((s * 48271 + index * 69621 + salt * 12345 + 1) % 2147483647)
end

local function pickWeighted(list, rng)
	local total = 0
	for _, e in ipairs(list) do
		total += e[2]
	end
	local r = rng:NextNumber() * total
	for _, e in ipairs(list) do
		r -= e[2]
		if r <= 0 then
			return e[1]
		end
	end
	return list[#list][1]
end

-- Zone du decor a la position `off` (studs depuis le debut du segment) : melange sur BlendLength avec la zone voisine.
local function blendedZone(index, off, zones, cfg, roll)
	local own = zoneAtIndex(index, zones, cfg)
	local L = cfg.SegmentLength
	local other, d = own, math.huge
	if index > 0 and off < Scenery.BlendLength then
		local prev = zoneAtIndex(index - 1, zones, cfg)
		if prev ~= own then
			other, d = prev, off
		end
	end
	if L - off < Scenery.BlendLength then
		local nxt = zoneAtIndex(index + 1, zones, cfg)
		if nxt ~= own and (L - off) < d then
			other, d = nxt, L - off
		end
	end
	if other ~= own and roll < 0.5 * (1 - d / Scenery.BlendLength) then
		return other
	end
	return own
end

-- Densites par qualite : Plain = objets du plan 2 par cote, Tiny = details du plan 1 (toute la plaine), Top = objets
-- du plan 3 par cote, Patches / Cracks = dalles de sol, Vines = chance d'une liane par tranche de paroi (si le biome en a).
-- v95 : Trails = traces de galop par segment ; Verge = bordure herbeuse au pied de chaque tranche de falaise.
-- Graphismes 2 : Lanes = bandes du chemin de galop (1 = bande principale, 2 = + debord irregulier), Edges = bandes de bord
-- vers les falaises, Lips / Fringes = chance d'une arete eclaircie (premiere strate) / d'une frange de terrasse par tranche
-- de falaise, Slabs = motifs de dalles de l'ile par segment. PC : taches 4 -> 3 et details 8-12 -> 6-10 pour faire place
-- (budget 600 inchange) ; mobile : chemin principal seulement (budget 180 inchange).
local DENSITY = {
	High = {
		Plain = { 3, 4 },
		Tiny = { 6, 10 },
		Top = { 1, 2 },
		Patches = 3,
		Cracks = 2,
		Vines = 0.5,
		Trails = 2,
		Verge = true,
		Lanes = 2,
		Edges = true,
		Lips = 0.35,
		Fringes = 0.3,
		Slabs = 1,
	},
	Low = {
		Plain = { 1, 2 },
		Tiny = { 2, 3 },
		Top = { 0, 0 },
		Patches = 1,
		Cracks = 1,
		Vines = 0,
		Trails = 0,
		Verge = true,
		Lanes = 1,
		Edges = false,
		Lips = 0,
		Fringes = 0,
		Slabs = 0,
	},
}
Scenery.Density = DENSITY

local TIER_COLORS = { "Wall1", "Wall2", "Wall3" }

-- Tirage d'un type avec plafond d'accents : un accent au-dela du plafond est retire (3 essais), sinon nil (rien pose).
local function pickCapped(list, rng, accents)
	for _ = 1, 4 do
		local name = pickWeighted(list, rng)
		if not K[name].Accent or accents.N < Scenery.MaxAccents then
			if K[name].Accent then
				accents.N += 1
			end
			return name
		end
	end
	return nil
end

local function overlaps(placed, x, z, rx, rz)
	for _, o in ipairs(placed) do
		if math.abs(o.X - x) < o.Rx + rx and math.abs(o.Z - z) < o.Rz + rz then
			return true
		end
	end
	return false
end

-- Bord interieur des falaises vu depuis le centre, sur l'emprise [d0, d1] : (gauche, droite) en |x|.
local function plainBounds(blocks, d0, d1)
	return Canyon.innerOver(blocks, -1, d0, d1), Canyon.innerOver(blocks, 1, d0, d1)
end

-- Decalage lateral du chemin de galop a la distance dist (fonction continue, |x| <= Lane.Drift) : le chemin n'est jamais
-- une regle droite, et deux segments voisins se raccordent a moins de Drift * L / DriftLength studs pres.
function Scenery.laneX(seed: number, dist: number): number
	local LN = Scenery.Lane
	local phase = ((math.floor(math.abs(seed)) % 997) / 997) * 2 * math.pi
	return LN.Drift * math.sin(dist / LN.DriftLength + phase)
end

-- Plan d'un segment : liste d'objets { Kind, Plane, Zone, Side, X, Z, Y, Rot, Scale, Shade, Rx, Rz, ... }.
-- Objets Box (falaises, lianes) : W, H, D, Top, Color (cle de palette), Material (nom d'Enum.Material, optionnel).
-- opts : { Quality = "High"|"Low", Zones = liste des zones de la course, CloseAt = distance du mur transversal (tutoriel) }.
function Scenery.segmentPlan(seed: number, index: number, cfg, opts)
	local c = cfg or GameConfig
	opts = opts or {}
	local quality = opts.Quality or "High"
	local zones = opts.Zones or c.Zones
	local L = c.SegmentLength
	local start = index * L
	local dens = DENSITY[quality] or DENSITY.High
	local ownZone = zoneAtIndex(index, zones, c)
	local ownBiome = Scenery.Biomes[ownZone] or Scenery.Biomes.Savanna
	local closeAt = opts.CloseAt

	local function zpos(off)
		return -(start + off)
	end

	-- 5. falaises (et mur transversal en fin de course scriptee)
	local blocks = Canyon.segmentBlocks(seed, index, c, quality, { CloseAt = closeAt })
	for _, b in ipairs(Canyon.closingBlocks(seed, index, c, quality, closeAt)) do
		table.insert(blocks, b)
	end
	local walls, tops, vines, verges = {}, {}, {}, {}
	do
		local rng = newRng(seed, index, 3)
		for _, b in ipairs(blocks) do
			local isTop = b.Tier == "Top"
			local w = b.Side == 0 and 2 * b.Outer or (b.Outer - b.Inner)
			local x = b.Side == 0 and 0 or b.Side * (b.Inner + w / 2)
			local d = b.D1 - b.D0
			local item = {
				Kind = isTop and "WallTop" or "WallBlock",
				Plane = 5,
				Zone = ownZone,
				Side = b.Side,
				X = x,
				Z = -(b.D0 + b.D1) / 2,
				Y = b.Bottom,
				Rot = 0,
				Scale = 1,
				Shade = 0.96 + 0.08 * rng:NextNumber(),
				W = w,
				H = b.Top - b.Bottom,
				D = d,
				Top = b.Top,
				Inner = b.Side == 0 and 0 or b.Inner,
				Rx = w / 2,
				Rz = d / 2,
				Color = isTop and "WallTop" or TIER_COLORS[b.Tier],
				Material = isTop and ownBiome.TopMaterial or ownBiome.WallMaterial,
				Block = b,
			}
			table.insert(isTop and tops or walls, item)
			-- v95 : bordure herbeuse au pied de la premiere strate (cote plaine), toujours devant le mur (jamais dedans)
			if dens.Verge and b.Tier == 1 and b.Side ~= 0 then
				local inner = Canyon.innerOver(blocks, b.Side, b.D0, b.D1)
				if inner < math.huge then
					local vw = Scenery.VergeWidth
					table.insert(verges, {
						Kind = "Verge",
						Plane = 0,
						Zone = ownZone,
						Side = b.Side,
						X = b.Side * (inner - vw / 2 - 0.02),
						Z = -(b.D0 + b.D1) / 2,
						Y = 0,
						Rot = 0,
						Scale = 1,
						Shade = 0.94 + 0.12 * rng:NextNumber(),
						W = vw,
						H = Scenery.VergeTop,
						D = d,
						Top = Scenery.VergeTop,
						Rx = vw / 2,
						Rz = d / 2,
						Color = "Verge",
					})
				end
			end
			-- lianes : sur la premiere strate, cote plaine (bande fine collee a la paroi)
			if ownBiome.Vines and b.Tier == 1 and b.Side ~= 0 and rng:NextNumber() < dens.Vines then
				local h = b.Top * (0.45 + 0.25 * rng:NextNumber())
				local vz = b.D0 + 1 + rng:NextNumber() * math.max(0, d - 2)
				table.insert(vines, {
					Kind = "Vine",
					Plane = 5,
					Zone = ownZone,
					Side = b.Side,
					X = b.Side * (b.Inner - 0.35),
					Z = -vz,
					Y = b.Top - 0.3 - h,
					Rot = 0,
					Scale = 1,
					Shade = 0.9 + 0.2 * rng:NextNumber(),
					W = 0.7,
					H = h,
					D = 1.4,
					Top = b.Top - 0.3,
					Inner = b.Inner - 0.7,
					Rx = 0.35,
					Rz = 0.7,
					Color = "Vine",
				})
			end
		end
	end

	-- 5 bis (graphismes 2). aretes eclaircies des strates et franges des terrasses (graine propre : le reste du plan ne change
	-- pas) ; bande posee SUR le dessus du bloc, au bord interieur, plus etroite que le recul de la strate suivante.
	local lips = {}
	do
		local rng = newRng(seed, index, 4)
		local LP = Scenery.Lip
		for _, b in ipairs(blocks) do
			if b.Side ~= 0 then
				local roll = rng:NextNumber()
				local isTop = b.Tier == "Top"
				local want = (b.Tier == 1 and roll < (dens.Lips or 0)) or (isTop and roll < (dens.Fringes or 0))
				if want then
					local w = isTop and LP.FringeWidth or LP.Width
					local h = isTop and LP.FringeH or LP.H
					local d = b.D1 - b.D0
					table.insert(lips, {
						Kind = "Lip",
						Plane = 5,
						Zone = ownZone,
						Side = b.Side,
						X = b.Side * (b.Inner + w / 2),
						Z = -(b.D0 + b.D1) / 2,
						Y = b.Top,
						Rot = 0,
						Scale = 1,
						Shade = 0.97 + 0.06 * rng:NextNumber(),
						W = w,
						H = h,
						D = d,
						Top = b.Top + h,
						Inner = b.Inner,
						Rx = w / 2,
						Rz = d / 2,
						Color = isTop and "Fringe" or "Lip",
					})
				end
			end
		end
	end

	-- 0 bis (graphismes 2). chemin de galop au centre du couloir et bandes de bord vers les falaises (plats, graine propre)
	local lanes, edges = {}, {}
	do
		local d0, d1 = start, start + L
		if closeAt then
			d1 = math.min(d1, closeAt)
		end
		if d1 - d0 > 1 and (dens.Lanes or 0) > 0 then
			local LN = Scenery.Lane
			local rng = newRng(seed, index, 43)
			local mid = (d0 + d1) / 2
			local x = Scenery.laneX(seed, mid)
			local function band(bx, bz, w, d)
				table.insert(lanes, {
					Kind = "Lane",
					Plane = 0,
					Zone = ownZone,
					Side = 0,
					X = bx,
					Z = -bz,
					Y = 0,
					Rot = 0,
					Scale = 1,
					Shade = 1,
					W = w,
					H = LN.Top,
					D = d,
					Top = LN.Top,
					Rx = w / 2,
					Rz = d / 2,
					Color = "Lane",
				})
			end
			band(x, mid, LN.Width, d1 - d0)
			if dens.Lanes >= 2 then
				local len = math.min(LN.SpurMin + rng:NextNumber() * (LN.SpurMax - LN.SpurMin), d1 - d0)
				local s0 = d0 + rng:NextNumber() * (d1 - d0 - len)
				local sd = rng:NextNumber() < 0.5 and -1 or 1
				-- meme teinte et meme hauteur que la bande principale (chevauchement de 0,5 : aucun scintillement visible)
				band(x + sd * (LN.Width / 2 + LN.SpurWidth / 2 - 0.5), s0 + len / 2, LN.SpurWidth, len)
			end
		end
		if d1 - d0 > 1 and dens.Edges then
			local E = Scenery.Edge
			for _, side in ipairs({ -1, 1 }) do
				local inner = Canyon.innerOver(blocks, side, d0, d1)
				local outer = inner - Scenery.VergeWidth - 0.04
				if inner < math.huge and outer - E.Width >= Scenery.Lane.Width / 2 + Scenery.Lane.SpurWidth + 2 then
					table.insert(edges, {
						Kind = "EdgeBand",
						Plane = 0,
						Zone = ownZone,
						Side = side,
						X = side * (outer - E.Width / 2),
						Z = -(d0 + d1) / 2,
						Y = 0,
						Rot = 0,
						Scale = 1,
						Shade = 1,
						W = E.Width,
						H = E.Top,
						D = d1 - d0,
						Top = E.Top,
						Rx = E.Width / 2,
						Rz = (d1 - d0) / 2,
						Color = "Edge",
					})
				end
			end
		end
	end

	-- 2. plaine hors couloirs : entre Field et le pied de la falaise de chaque cote
	local plain = {}
	local placedSide = { [-1] = {}, [1] = {} }
	local accents = { N = 0 }
	for si, side in ipairs({ -1, 1 }) do
		local rng = newRng(seed, index, 20 + si)
		local range = dens.Plain
		local count = math.floor(rng:NextInteger(range[1], range[2]) * (ownBiome.Dense or 1) + 0.5)
		for _ = 1, count do
			local off0 = rng:NextNumber() * L
			local zone = blendedZone(index, off0, zones, c, rng:NextNumber())
			local biome = Scenery.Biomes[zone]
			local name = pickCapped(biome.Plane2, rng, accents) or "RockBig"
			local kind = K[name]
			local scale = kind.Scale[1] + (kind.Scale[2] - kind.Scale[1]) * rng:NextNumber()
			local rot = rng:NextInteger(0, 3) * math.pi / 2
			local shade = 0.92 + 0.16 * rng:NextNumber()
			for _ = 1, 6 do
				local r = kind.R * scale
				local off = math.clamp(off0 + (rng:NextNumber() - 0.5) * 30, r, L - r)
				local inner = Canyon.innerOver(blocks, side, start + off - r, start + off + r)
				local avail = inner + Scenery.FootOverlap - 0.5 - Scenery.Field
				-- audit final E10 : diametre <= place disponible (acacias de 12-14 studs dans une bande de 8,5-11,5) :
				-- on reduit l'echelle a la place, sans descendre sous PlainMinScale
				local fit = (avail / 2) / kind.R
				if inner < math.huge and avail < 2 * r and fit >= Scenery.PlainMinScale then
					scale = fit
					r = kind.R * scale
				end
				if inner < math.huge and avail >= 2 * r - 1e-9 then
					local x = side * (Scenery.Field + r + rng:NextNumber() * (avail - 2 * r))
					local z = zpos(off)
					if not overlaps(placedSide[side], x, z, r, r) then
						local obj = {
							Kind = name,
							Plane = 2,
							Zone = zone,
							Side = side,
							X = x,
							Z = z,
							Y = 0,
							Rot = rot,
							Scale = scale,
							Shade = shade,
							Rx = r,
							Rz = r,
						}
						table.insert(plain, obj)
						table.insert(placedSide[side], obj)
						break
					end
				end
				scale = math.max(kind.Scale[1] * 0.7, scale * 0.85) -- plaine etroite : on retente plus petit
			end
		end
	end

	-- 3. sommet des falaises : sur la terrasse d'herbe d'une tranche
	local summit = {}
	if #tops > 0 then
		for si, side in ipairs({ -1, 1 }) do
			local rng = newRng(seed, index, 30 + si)
			local count = rng:NextInteger(dens.Top[1], dens.Top[2])
			for _ = 1, count do
				local candidates = {}
				for _, t in ipairs(tops) do
					if t.Side == side then
						table.insert(candidates, t)
					end
				end
				if #candidates == 0 then
					break
				end
				local t = candidates[rng:NextInteger(1, #candidates)]
				local b = t.Block
				local name = pickCapped(ownBiome.Plane3, rng, accents) or "RockBig"
				local kind = K[name]
				local scale = kind.Scale[1] + (kind.Scale[2] - kind.Scale[1]) * rng:NextNumber()
				scale = math.min(scale, ((b.D1 - b.D0) / 2 - 0.5) / kind.R)
				local r = kind.R * scale
				local lo, hi = b.Inner + r + 1, math.min(b.Outer - r, b.Inner + 30)
				if hi > lo and scale > 0.3 then
					local off = (b.D0 + b.D1) / 2 - start
					table.insert(summit, {
						Kind = name,
						Plane = 3,
						Zone = ownZone,
						Side = side,
						X = side * (lo + rng:NextNumber() * (hi - lo)),
						Z = zpos(off),
						Y = b.Top,
						Rot = rng:NextInteger(0, 3) * math.pi / 2,
						Scale = scale,
						Shade = 0.92 + 0.16 * rng:NextNumber(),
						Rx = r,
						Rz = r,
					})
				end
			end
		end
	end

	-- 0 et 1. sol : taches d'herbe, fissures, cailloux et touffes (n'importe ou dans la plaine, jamais sous une falaise)
	-- quart de tour aleatoire ; un type Aligned (traces de galop) reste dans l'axe de la course (0 ou demi-tour)
	local function floorRot(kind, rng)
		local q = rng:NextInteger(0, 3)
		if kind.Aligned then
			q = (q % 2) * 2
		end
		return q * math.pi / 2
	end
	local function placeFloor(list, kindName, rng, plane, zoneRoll)
		local kind = K[kindName]
		local scale = kind.Scale[1] + (kind.Scale[2] - kind.Scale[1]) * rng:NextNumber()
		local r = kind.R * scale
		local off = r + rng:NextNumber() * math.max(0, L - 2 * r)
		local left, right = plainBounds(blocks, start + off - r, start + off + r)
		if left == math.huge or right == math.huge then
			return
		end
		local lo, hi = -left + r + 0.5, right - r - 0.5
		if hi <= lo then
			return
		end
		table.insert(list, {
			Kind = kindName,
			Plane = plane,
			Zone = blendedZone(index, off, zones, c, zoneRoll),
			Side = 0,
			X = lo + rng:NextNumber() * (hi - lo),
			Z = zpos(off),
			Y = 0,
			Rot = floorRot(kind, rng),
			Scale = scale,
			Shade = 0.95 + 0.1 * rng:NextNumber(),
			Rx = r,
			Rz = r,
		})
	end
	local patches, cracks, tiny, trails = {}, {}, {}, {}
	do
		local rng = newRng(seed, index, 40)
		for _ = 1, dens.Patches do
			placeFloor(patches, "GrassPatch", rng, 0, rng:NextNumber())
		end
		for _ = 1, dens.Cracks do
			placeFloor(cracks, "Crack", rng, 0, rng:NextNumber())
		end
		local trng = newRng(seed, index, 41) -- graine propre : les autres dalles restent celles d'avant v95
		for _ = 1, dens.Trails or 0 do
			placeFloor(trails, "Trail", trng, 0, trng:NextNumber())
			-- graphismes 2 : les traces de galop suivent le chemin de terre battue (ornieres), a +-4 studs de son axe
			local tr = trails[#trails]
			if tr and not tr.OnLane then
				tr.OnLane = true
				tr.X = Scenery.laneX(seed, -tr.Z) + (trng:NextNumber() * 2 - 1) * 4
			end
		end
		local n = rng:NextInteger(dens.Tiny[1], dens.Tiny[2])
		for _ = 1, n do
			local roll = rng:NextNumber()
			local zone = blendedZone(index, rng:NextNumber() * L, zones, c, roll)
			placeFloor(tiny, pickWeighted(Scenery.Biomes[zone].Plane1, rng), rng, 1, roll)
		end
	end
	local slabs = {}
	do
		local srng = newRng(seed, index, 42) -- graphismes 2 : motif de dalles de l'ile (graine propre)
		for _ = 1, dens.Slabs or 0 do
			placeFloor(slabs, "Slabs", srng, 0, srng:NextNumber())
		end
	end

	-- budget : on retient par priorite (falaises, terrasses, plaine, sol, details, sommet, lianes) ce qui tient
	local maxParts, maxTris = Scenery.segmentBudget(quality, c)
	local parts, tris = 0, 0
	local items = {}
	local function try(list)
		for _, it in ipairs(list) do
			local p, t = Scenery.partsOf(it), Scenery.trisOf(it)
			if parts + p <= maxParts and tris + t <= maxTris then
				parts += p
				tris += t
				it.Block = nil
				table.insert(items, it)
			end
		end
	end
	try(walls)
	try(tops)
	try(lanes) -- graphismes 2 : le chemin de galop passe avant le reste du sol (toujours pose, mobile compris)
	try(plain)
	try(verges)
	try(edges)
	try(patches)
	try(cracks)
	try(summit)
	try(lips)
	try(trails)
	try(slabs)
	try(tiny)
	try(vines)
	return items
end

-- HORIZON ----------------------------------------------------------------------------------------------------------------

-- Anneau de montagnes qui suit le joueur (plan 4) : { Kind, Angle (rad), Dist, Scale, Rot, Shade }. Meme graine => meme anneau ;
-- la zone ne change que les couleurs (cles Far / Far2 / Cap de la palette).
function Scenery.horizon(seed: number, quality: string)
	local b = Scenery.Budgets[quality] or Scenery.Budgets.High
	local rng = newRng(seed, 0, 99)
	local out = {}
	for i = 1, b.Horizon do
		table.insert(out, {
			Kind = b.HorizonKind,
			Angle = (i - 1) * (2 * math.pi / b.Horizon) + (rng:NextNumber() - 0.5) * 0.4,
			Dist = 280 + rng:NextNumber() * 50,
			Scale = 1.8 + rng:NextNumber() * 0.9,
			Rot = rng:NextNumber() * math.pi,
			Shade = 0.92 + 0.16 * rng:NextNumber(),
		})
	end
	return out
end

function Scenery.horizonCost(quality: string)
	return horizonCost(quality)
end

-- OISEAUX D'AMBIANCE EN VOL (graphismes 2) ------------------------------------------------------------------------------
-- Quelques oiseaux planent en cercles lents devant le cavalier et l'accompagnent (repere relatif au cavalier : ils suivent
-- sa course, comme des rapaces qui planent au-dessus du troupeau). Toujours AU-DESSUS des falaises (Alt >= sommet le plus
-- haut + marge) : jamais dans un mur ni dans la zone de jeu ; aucune collision ; PC seulement (Budgets.Low.Birds = 0).
-- Pose : { X, Y, Z } relatifs au cavalier (Y au-dessus du sol), Yaw (rad, cap de vol), Flap (rad, angle des ailes).
Scenery.Birds = {
	AltMin = 44,
	AltVar = 14,
	AheadMin = 70, -- centre du cercle devant le cavalier (-Z), dans le champ de la camera (~250 studs devant)
	AheadVar = 120,
	SideMax = 60, -- |x| du centre du cercle (au-dessus de la plaine ou des falaises)
	Radius = { 14, 26 },
	Speed = 0.22, -- rad/s sur le cercle
	FlapMax = 0.55,
	Span = 2.4, -- longueur d'une aile (studs)
	Chord = 1.0,
	Thick = 0.18,
}
local function birdHash(seed: number, i: number, k: number): number
	local v = math.sin((seed % 9973) * 0.731 + i * 12.9898 + k * 78.233) * 43758.5453
	return v - math.floor(v)
end
function Scenery.birdPose(seed: number, i: number, t: number)
	local B = Scenery.Birds
	local r = B.Radius[1] + birdHash(seed, i, 1) * (B.Radius[2] - B.Radius[1])
	local cx = (birdHash(seed, i, 2) * 2 - 1) * B.SideMax
	local cz = -(B.AheadMin + birdHash(seed, i, 3) * B.AheadVar)
	local dir = birdHash(seed, i, 4) < 0.5 and -1 or 1
	local a = birdHash(seed, i, 5) * 2 * math.pi + dir * B.Speed * t
	local alt = B.AltMin + birdHash(seed, i, 6) * B.AltVar + 2 * math.sin(t * 0.4 + i)
	-- battements par salves (planer la plupart du temps) : |Flap| <= FlapMax
	local burst = math.max(0, math.sin(t * 0.5 + i * 1.7))
	local flap = B.FlapMax * (0.15 + 0.85 * burst) * math.sin(t * 7 + i)
	return {
		X = cx + math.cos(a) * r,
		Y = alt,
		Z = cz + math.sin(a) * r,
		Yaw = dir == 1 and (math.pi - a) or -a, -- cap = tangente au cercle (avant du modele : -Z)
		Flap = flap,
	}
end

-- LOINTAIN (v95) ------------------------------------------------------------------------------------------------------------
-- Plaine basse au-dela des falaises (|x| >= FarInner, dessus a FarY : sous le sommet le plus bas des falaises, donc cachee
-- sous les terrasses la ou elles existent) et collines posees dessus. Les objets sont ANCRES dans le monde et recycles :
-- leur Z suit une grille de periode Period autour du joueur (Scenery.wrapZ), sans glisser avec lui.
Scenery.Far = {
	Inner = 148, -- bord interieur de la plaine lointaine (falaises : Outer = 150)
	Tile = 190, -- cote d'une dalle (< RenderDiag.GiantSize = 200)
	Y = 9, -- dessus de la plaine lointaine (< Canyon.CONFIG.HMin = 14)
	Thick = 2,
	HillMin = 176, -- |x| des collines
	HillMax = 300,
	HillPeriod = 640,
}

-- Couleur d'une piece du lointain : couleur de la zone melangee a la teinte des montagnes (Far2) : perspective
-- atmospherique sans brume (la brume de course reste plafonnee, LightingProfiles.RunCaps).
Scenery.FarMix = 0.25
function Scenery.farColor(zone: string, key: string, shade: number?)
	local c = Scenery.partColor(zone, key, shade)
	local biome = Scenery.Biomes[zone] or Scenery.Biomes.Savanna
	return mix(c, biome.Palette.Far2 or c, Scenery.FarMix)
end

-- Z monde d'un objet recycle : base modulo period, ramene dans la fenetre [pz - ahead, pz - ahead + period).
function Scenery.wrapZ(base: number, pz: number, ahead: number, period: number): number
	local lo = pz - ahead
	return lo + ((base - lo) % period)
end

-- Objets du lointain : { Kind, X, Base (Z de la grille), Period, Ahead, Y, Scale, Rot, Shade, W, H, D (dalles) }.
-- La fenetre de chaque objet couvre [z - Ahead, z - Ahead + Period] (devant le joueur surtout : Budgets[q].FarAhead).
function Scenery.farLands(seed: number, quality: string)
	local b = Scenery.Budgets[quality] or Scenery.Budgets.High
	local F = Scenery.Far
	local out = {}
	local n = b.FarTiles or 0
	for _, side in ipairs({ -1, 1 }) do
		for i = 1, n do
			table.insert(out, {
				Kind = "FarLand",
				X = side * (F.Inner + F.Tile / 2),
				Base = (i - 1) * F.Tile + F.Tile / 2,
				Period = n * F.Tile,
				Ahead = b.FarAhead,
				Y = F.Y - F.Thick / 2,
				W = F.Tile,
				H = F.Thick,
				D = F.Tile,
				Scale = 1,
				Rot = 0,
				Shade = side < 0 and 0.97 or 1.0,
			})
		end
	end
	local rng = newRng(seed, 0, 97)
	local hills = b.Hills or 0
	local perSide = math.max(1, math.ceil(hills / 2))
	for i = 1, hills do
		local side = i % 2 == 0 and 1 or -1
		local j = math.ceil(i / 2) - 1
		local scale = 0.8 + rng:NextNumber() * 0.7
		local r = K.Hill.R * scale
		-- jamais au-dessus des falaises : |x| - r >= Inner
		local lo = math.max(F.HillMin, F.Inner + r)
		table.insert(out, {
			Kind = "Hill",
			X = side * (lo + rng:NextNumber() * math.max(0, F.HillMax - lo)),
			Base = j * (F.HillPeriod / perSide) + rng:NextNumber() * 0.5 * (F.HillPeriod / perSide),
			Period = F.HillPeriod,
			Ahead = b.FarAhead,
			Y = F.Y,
			Scale = scale,
			Rot = rng:NextInteger(0, 3) * math.pi / 2,
			Shade = 0.9 + 0.15 * rng:NextNumber(),
			R = r,
		})
	end
	return out
end

return Scenery
