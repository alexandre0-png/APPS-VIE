-- Scenery : scenographie par biome (logique PURE, aucun service Roblox : testable sous Lune).
-- Le decor est purement cosmetique, calcule et construit COTE CLIENT (SceneryClient.lua), jamais replique.
-- Il est deterministe : meme graine de course + meme index de segment + meme qualite => memes objets.
-- Repere piste (comme Segments) : le joueur court vers -Z ; le segment i couvre Z de -i*L a -(i+1)*L ; X = ecart au centre.
--
-- Plans de profondeur :
--   0  details de sol : chemin de terre irregulier, patches de couleur, bords irreguliers (dalles plates, dans le couloir permis)
--   1  bord du chemin (arete a 36..50 studs du centre) : touffes, buissons, petits rochers, souches
--   2  plan moyen (50..90) : acacias, arbres, termitieres, grands rochers, points d'eau, rivieres
--   3  lointain (90..200) : collines, mesas, bosquets
--   4  horizon : anneau de montagnes qui suit le joueur (Scenery.horizon)
-- Aucun objet non plat (plans 1 a 3) n'entre dans le couloir de jeu (GroundWidth / 2 = 35) : voir Scenery.Corridor.
local Segments
local GameConfig
if script and script.Parent then
	Segments = require(script.Parent:WaitForChild("Segments"))
	GameConfig = require(script.Parent:WaitForChild("GameConfig"))
else
	Segments = require("./Segments")
	GameConfig = require("./GameConfig")
end

local Scenery = {}

-- COULOIR DE JEU ------------------------------------------------------------------------------------------------

Scenery.Corridor = GameConfig.GroundWidth / 2 -- 35 : le sol de jeu va de -35 a +35
Scenery.EdgeMargin = 1 -- un objet de decor garde au moins 1 stud de marge au-dela du sol de jeu
Scenery.BlendLength = 30 -- melange de deux biomes a la frontiere (studs)
Scenery.VergeSlope = 0.03 -- pente douce de l'accotement (identique pour tous les biomes : aucune marche entre segments)
Scenery.VergeWidth = 195 -- accotement : de 35 a 230 studs
Scenery.VergeThickness = 12

-- Hauteur du terrain a l'ecart x (0 dans le couloir, pente douce au-dela). Les objets s'y posent.
function Scenery.groundY(x: number): number
	local d = math.abs(x) - Scenery.Corridor
	if d <= 0 then
		return 0
	end
	return math.min(d, Scenery.VergeWidth) * Scenery.VergeSlope
end

-- BUDGETS --------------------------------------------------------------------------------------------------------
-- Parts : pieces de decor vivantes en meme temps (accotements, sol et horizon compris). Tris : estimation.
Scenery.Budgets = {
	High = { Parts = 400, Tris = 60000, PerFrame = 25, Cull = 520, Horizon = 8, HorizonKind = "Mountain" },
	Low = { Parts = 180, Tris = 25000, PerFrame = 12, Cull = 330, Horizon = 5, HorizonKind = "MountainLow" },
}
Scenery.ShapeTris = { Block = 12, Cyl = 80, Ball = 600 } -- estimations (a mesurer dans Studio)
Scenery.MaxAssetParts = 8 -- un modele approuve plus lourd n'est jamais pose en masse (repli procedural)

-- Mobile : ecran tactile sans clavier.
function Scenery.isMobile(touch, keyboard): boolean
	return touch == true and keyboard ~= true
end

function Scenery.qualityFor(mobile: boolean): string
	return mobile and "Low" or "High"
end

-- PALETTES ---------------------------------------------------------------------------------------------------------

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

local function ground(zone: string, accent, light, verge)
	local base = GameConfig.ZoneColors[zone]
	return {
		Base = base,
		Path = mix(base, { 255, 246, 224 }, 0.32), -- chemin plus clair que le sol
		Dark = mix(base, { 20, 18, 14 }, 0.16),
		Light = light or mix(base, { 255, 255, 255 }, 0.14),
		Accent = accent,
		Verge = verge,
	}
end

-- Listes de types par plan : { { nom, poids }, ... }
Scenery.Biomes = {
	Savanna = {
		Ground = ground("Savanna", { 150, 150, 70 }, nil, { 160, 140, 72 }),
		Palette = palette({
			Leaf = { 118, 128, 54 }, -- olive
			Leaf2 = { 152, 142, 64 },
			Trunk = { 94, 68, 46 },
			Rock = { 172, 138, 96 }, -- ocre
			Rock2 = { 198, 166, 118 },
			Mound = { 178, 128, 86 },
			Sand = { 218, 194, 134 },
			Water = { 72, 152, 172 },
			Hill = { 156, 150, 80 },
			Far = { 150, 120, 82 },
			Far2 = { 178, 144, 94 },
			Cap = { 198, 168, 112 },
		}),
		Plane1 = { { "GrassTuft", 4 }, { "DryBush", 3 }, { "RockSmall", 3 }, { "Stump", 1 }, { "Bones", 1 } },
		Plane2 = {
			{ "AcaciaA", 3 },
			{ "AcaciaB", 3 },
			{ "AcaciaSmall", 2 },
			{ "TermiteMound", 2 },
			{ "RockBig", 2 },
			{ "WaterHole", 1 },
		},
		Plane3 = { { "Hill", 3 }, { "Mesa", 1 }, { "TreeGroup", 2 } },
		River = 0.12,
		Assets = {
			AcaciaA = "acacia_a",
			AcaciaB = "acacia_b",
			RockBig = "rock_a",
			RockSmall = "rock_b",
			TermiteMound = "termite_mound",
		},
	},
	Jungle = {
		Ground = ground("Jungle", { 36, 84, 46 }, { 78, 138, 70 }, { 44, 96, 48 }),
		Palette = palette({
			Leaf = { 36, 108, 50 }, -- verts denses
			Leaf2 = { 62, 140, 62 },
			Trunk = { 82, 58, 38 },
			Rock = { 104, 112, 96 },
			Rock2 = { 128, 136, 112 },
			Water = { 58, 142, 150 },
			Sand = { 168, 150, 100 },
			Hill = { 44, 102, 52 },
			Far = { 56, 100, 92 },
			Far2 = { 72, 120, 102 },
			Cap = { 98, 152, 112 },
		}),
		Plane1 = { { "Fern", 4 }, { "Bush", 3 }, { "FallenLog", 2 }, { "RockSmall", 2 }, { "GrassTuft", 1 } },
		Plane2 = { { "JungleTree", 4 }, { "JungleTreeTall", 3 }, { "RockBig", 1 }, { "WaterHole", 1 } },
		Plane3 = { { "Hill", 3 }, { "TreeGroup", 3 } },
		River = 0.5,
		Assets = { RockBig = "rock_a", RockSmall = "rock_b" },
	},
	-- Montagnes glacees (ile 3) : granit bleu-gris, glace de glacier, epiceas sombres, falaises.
	Glacier = {
		Ground = ground("Glacier", { 132, 150, 166 }, { 214, 228, 238 }, { 150, 166, 178 }),
		Palette = palette({
			Leaf = { 48, 88, 74 }, -- epicea
			Leaf2 = { 70, 112, 92 },
			Trunk = { 86, 66, 52 },
			Rock = { 118, 128, 142 }, -- granit
			Rock2 = { 150, 160, 174 },
			Crystal = { 150, 204, 236 }, -- glace de glacier
			Crystal2 = { 196, 228, 248 },
			Cap = { 240, 246, 252 },
			Sand = { 206, 214, 222 },
			Water = { 96, 160, 210 },
			Hill = { 120, 134, 140 },
			Far = { 108, 120, 140 },
			Far2 = { 140, 152, 172 },
		}),
		Plane1 = { { "RockSmall", 4 }, { "PineSmall", 3 }, { "Snowdrift", 2 }, { "GrassTuft", 1 } },
		Plane2 = { { "Pine", 4 }, { "RockBig", 3 }, { "IceSpike", 2 } },
		Plane3 = { { "Mesa", 3 }, { "Hill", 2 }, { "TreeGroup", 1 } },
		River = 0.08,
		Assets = { RockBig = "rock_a", RockSmall = "rock_b" },
	},
	-- Terrains polaires (ile 4) : reprend le biome visuel Neige (blanc bleute), toundra plus ouverte et banquise.
	Polar = {
		Ground = ground("Polar", { 200, 218, 240 }, { 248, 252, 255 }, { 218, 232, 246 }),
		Palette = palette({
			Leaf = { 70, 110, 96 },
			Leaf2 = { 96, 136, 118 },
			Trunk = { 92, 70, 56 },
			Rock = { 176, 190, 208 },
			Rock2 = { 206, 220, 236 },
			Crystal = { 170, 216, 244 },
			Crystal2 = { 214, 238, 252 },
			Cap = { 248, 251, 255 },
			Sand = { 238, 244, 252 },
			Water = { 120, 176, 220 },
			Hill = { 230, 240, 250 },
			Far = { 176, 196, 220 },
			Far2 = { 206, 220, 238 },
		}),
		Plane1 = { { "Snowdrift", 4 }, { "RockSmall", 3 }, { "Crystal", 1 } },
		Plane2 = { { "IceSpike", 4 }, { "RockBig", 2 }, { "Pine", 1 } },
		Plane3 = { { "Hill", 3 }, { "Dune", 2 } },
		River = 0,
		Assets = {},
	},
	-- Antique, Olympe (ile 5) : marbre creme, colonnes, portiques, oliviers, collines seches.
	Olympus = {
		Ground = ground("Olympus", { 196, 176, 132 }, { 240, 232, 214 }, { 186, 170, 124 }),
		Palette = palette({
			Leaf = { 112, 132, 72 }, -- olivier
			Leaf2 = { 140, 156, 92 },
			Trunk = { 104, 86, 64 },
			Rock = { 232, 226, 212 }, -- marbre
			Rock2 = { 246, 242, 230 },
			Crystal = { 222, 186, 92 }, -- chapiteaux dores
			Crystal2 = { 240, 214, 130 },
			Cap = { 196, 104, 70 }, -- terre cuite
			Sand = { 226, 210, 170 },
			Water = { 70, 150, 200 },
			Hill = { 168, 160, 104 },
			Far = { 150, 140, 120 },
			Far2 = { 180, 170, 150 },
		}),
		Plane1 = { { "GrassTuft", 3 }, { "RockSmall", 3 }, { "DryBush", 2 } },
		Plane2 = { { "Pillar", 4 }, { "AcaciaSmall", 3 }, { "Arch", 2 }, { "RockBig", 1 } },
		Plane3 = { { "Hill", 3 }, { "Mesa", 1 }, { "TreeGroup", 1 } },
		River = 0.05,
		Assets = {},
	},
	-- Antique, Grande Muraille (ile 5) : collines jade, pierre grise de la muraille (mesas en gradins), portes laquees,
	-- bambous (arbres hauts) et pins.
	GreatWall = {
		Ground = ground("GreatWall", { 110, 140, 96 }, { 196, 192, 176 }, { 104, 136, 88 }),
		Palette = palette({
			Leaf = { 70, 128, 82 }, -- jade
			Leaf2 = { 104, 156, 96 },
			Trunk = { 120, 140, 70 }, -- bambou
			Rock = { 136, 132, 120 }, -- pierre de la muraille
			Rock2 = { 164, 158, 144 },
			Cap = { 172, 58, 44 }, -- laque rouge
			Sand = { 190, 180, 150 },
			Water = { 76, 148, 168 },
			Hill = { 92, 136, 84 },
			Far = { 96, 120, 108 },
			Far2 = { 124, 148, 128 },
		}),
		Plane1 = { { "Bush", 3 }, { "GrassTuft", 3 }, { "RockSmall", 2 } },
		Plane2 = { { "JungleTreeTall", 3 }, { "Pine", 3 }, { "Arch", 2 }, { "RockBig", 1 } },
		Plane3 = { { "Mesa", 3 }, { "Hill", 3 } },
		River = 0.1,
		Assets = { RockBig = "rock_a", RockSmall = "rock_b" },
	},
	-- EN SOMMEIL (plus en course ; biomes gardes pour les archives et une eventuelle reprise).
	Desert = {
		Ground = ground("Desert", { 170, 98, 58 }, { 224, 160, 104 }, { 188, 108, 64 }),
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
		}),
		Plane1 = { { "RockSmall", 4 }, { "CactusSmall", 3 }, { "Bones", 2 }, { "DryBush", 2 } },
		Plane2 = { { "Cactus", 3 }, { "RockBig", 3 }, { "Arch", 1 } },
		Plane3 = { { "Mesa", 4 }, { "Dune", 3 }, { "Hill", 1 } },
		River = 0,
		Assets = { RockBig = "rock_b" },
	},
	PurpleCanyon = {
		-- lavande / amethyste : distinct du violet saturé du guide (Theme.Palette.GuidePurple)
		Ground = ground("PurpleCanyon", { 150, 122, 202 }, { 204, 184, 236 }, { 154, 130, 198 }),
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
		}),
		Plane1 = { { "Crystal", 4 }, { "RockSmall", 3 }, { "GrassTuft", 1 } },
		Plane2 = { { "CrystalCluster", 3 }, { "Pillar", 3 }, { "Mushroom", 3 }, { "RockBig", 1 } },
		Plane3 = { { "Mesa", 3 }, { "Hill", 2 } },
		River = 0,
		Assets = {},
	},
	Snow = {
		Ground = ground("Snow", { 196, 214, 238 }, { 246, 250, 255 }, { 214, 228, 242 }),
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
		}),
		Plane1 = { { "Snowdrift", 3 }, { "RockSmall", 3 }, { "PineSmall", 3 } },
		Plane2 = { { "Pine", 5 }, { "IceSpike", 2 }, { "RockBig", 2 } },
		Plane3 = { { "Hill", 3 }, { "TreeGroup", 2 } },
		River = 0,
		Assets = {},
	},
}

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
local function P(shape, o, z, r, c)
	return { S = shape, O = o, Z = z, R = r or { 0, 0, 0 }, C = c }
end

local K = {}

-- plan 1 : bord du chemin
K.GrassTuft = {
	Plane = 1,
	Parts = {
		P("Block", { 0, 0.9, 0 }, { 0.5, 1.8, 0.5 }, { 12, 0, 10 }, "Leaf"),
		P("Block", { 0.5, 0.7, 0.3 }, { 0.4, 1.4, 0.4 }, { -15, 40, -12 }, "Leaf2"),
	},
}
K.DryBush = {
	Plane = 1,
	Parts = {
		P("Block", { 0, 1, 0 }, { 3, 2, 3 }, { 0, 45, 0 }, "Leaf2"),
		P("Block", { 0.3, 2.1, 0 }, { 2, 1.4, 2 }, { 0, 20, 0 }, "Leaf"),
	},
}
K.Bush = {
	Plane = 1,
	Parts = {
		P("Block", { 0, 1.1, 0 }, { 3.4, 2.2, 3.4 }, { 0, 45, 0 }, "Leaf"),
		P("Block", { -0.3, 2.3, 0.2 }, { 2.4, 1.6, 2.4 }, { 0, 15, 0 }, "Leaf2"),
	},
}
K.RockSmall =
	{ Plane = 1, Parts = { P("Block", { 0, 0.8, 0 }, { 2.6, 1.8, 2.2 }, { 8, 30, 12 }, "Rock") }, Asset = true }
K.Stump = { Plane = 1, Parts = { P("Cyl", { 0, 1.1, 0 }, { 2.2, 1.8, 1.8 }, { 0, 0, 90 }, "Trunk") } }
K.Bones = {
	Plane = 1,
	Parts = {
		P("Block", { 0, 0.3, 0 }, { 3.4, 0.5, 0.5 }, { 0, 0, 0 }, "Bone"),
		P("Block", { 0.3, 0.3, 0.6 }, { 0.5, 0.5, 2 }, { 0, 20, 0 }, "Bone"),
	},
}
K.Fern = {
	Plane = 1,
	Parts = {
		P("Block", { 0, 1, 0 }, { 0.3, 2.2, 3.4 }, { 20, 0, 0 }, "Leaf2"),
		P("Block", { 0, 1, 0 }, { 3.4, 2.2, 0.3 }, { 0, 0, 20 }, "Leaf"),
	},
}
K.FallenLog = { Plane = 1, Parts = { P("Cyl", { 0, 0.9, 0 }, { 7, 1.8, 1.8 }, { 0, 0, 0 }, "Trunk") } }
K.CactusSmall = {
	Plane = 1,
	Parts = {
		P("Block", { 0, 1.8, 0 }, { 1, 3.6, 1 }, { 0, 0, 0 }, "Leaf"),
		P("Block", { 0.9, 2.2, 0 }, { 1.2, 0.7, 0.7 }, { 0, 0, 0 }, "Leaf"),
	},
}
K.Crystal = {
	Plane = 1,
	Parts = {
		P("Block", { 0, 3, 0 }, { 1.4, 6, 1.4 }, { 8, 30, 8 }, "Crystal"),
		P("Block", { 1, 2, 0.5 }, { 1, 4, 1 }, { -12, 10, 15 }, "Crystal2"),
	},
}
K.PineSmall = {
	Plane = 1,
	Parts = {
		P("Block", { 0, 1, 0 }, { 0.9, 2, 0.9 }, { 0, 0, 0 }, "Trunk"),
		P("Block", { 0, 3, 0 }, { 4.6, 2.4, 4.6 }, { 0, 45, 0 }, "Leaf"),
		P("Block", { 0, 5, 0 }, { 2.8, 2.4, 2.8 }, { 0, 45, 0 }, "Leaf2"),
	},
}
K.Snowdrift = { Plane = 1, Parts = { P("Ball", { 0, 0.4, 0 }, { 8, 2.4, 5 }, { 0, 0, 0 }, "Cap") } }

-- plan 2 : milieu
K.AcaciaA = {
	Plane = 2,
	Asset = true,
	Scale = { 0.8, 1.5 },
	Parts = {
		P("Block", { 0, 3.5, 0 }, { 1.2, 7, 1.2 }, { 0, 0, 4 }, "Trunk"),
		P("Block", { 0, 8, 0 }, { 14, 1.8, 12 }, { 0, 20, 0 }, "Leaf"),
		P("Block", { 1, 9.4, 0 }, { 9, 1.4, 8 }, { 0, 55, 0 }, "Leaf2"),
	},
}
K.AcaciaB = {
	Plane = 2,
	Asset = true,
	Scale = { 0.8, 1.4 },
	Parts = {
		P("Block", { 0, 4, 0 }, { 1.4, 8, 1.4 }, { 0, 0, -8 }, "Trunk"),
		P("Block", { -1.5, 9, 0 }, { 11, 2, 11 }, { 0, 45, 0 }, "Leaf"),
		P("Block", { -1, 10.4, 0.5 }, { 6, 1.4, 6 }, { 0, 10, 0 }, "Leaf2"),
	},
}
K.AcaciaSmall = {
	Plane = 2,
	Parts = {
		P("Block", { 0, 2, 0 }, { 0.9, 4, 0.9 }, { 0, 0, 0 }, "Trunk"),
		P("Block", { 0, 4.6, 0 }, { 6, 1.2, 6 }, { 0, 30, 0 }, "Leaf"),
	},
}
K.TermiteMound = {
	Plane = 2,
	Asset = true,
	Parts = {
		P("Block", { 0, 1.5, 0 }, { 4.5, 3, 4.5 }, { 0, 15, 0 }, "Mound"),
		P("Block", { 0, 3.6, 0 }, { 2.6, 2.6, 2.6 }, { 0, 40, 0 }, "Mound"),
	},
}
K.RockBig = {
	Plane = 2,
	Asset = true,
	Parts = {
		P("Block", { 0, 2.5, 0 }, { 8, 5, 7 }, { 6, 25, -8 }, "Rock"),
		P("Block", { 2, 5, 1 }, { 4.5, 3.5, 4 }, { 15, 60, 10 }, "Rock2"),
	},
}
K.WaterHole = {
	Plane = 2,
	Flat = true,
	Parts = {
		P("Cyl", { 0, 0, 0 }, { 0.6, 19, 19 }, { 0, 0, 90 }, "Sand"),
		P("Cyl", { 0, 0.04, 0 }, { 0.6, 15, 15 }, { 0, 0, 90 }, "Water"),
	},
}
K.River = {
	Plane = 2,
	Flat = true,
	Rx = 8.5,
	Rz = 40,
	NoRotate = true,
	Parts = {
		P("Block", { 0, 0, 0 }, { 17, 0.6, 80 }, { 0, 0, 0 }, "Sand"),
		P("Block", { 0, 0.04, 0 }, { 13, 0.6, 76 }, { 0, 0, 0 }, "Water"),
	},
}
K.JungleTree = {
	Plane = 2,
	Parts = {
		P("Block", { 0, 6, 0 }, { 2, 12, 2 }, { 0, 0, 0 }, "Trunk"),
		P("Block", { 0, 14, 0 }, { 12, 5, 12 }, { 0, 20, 0 }, "Leaf"),
		P("Block", { 2, 17, 1 }, { 8, 3.5, 8 }, { 0, 60, 0 }, "Leaf2"),
	},
}
K.JungleTreeTall = {
	Plane = 2,
	Parts = {
		P("Block", { 0, 9, 0 }, { 1.8, 18, 1.8 }, { 0, 0, 0 }, "Trunk"),
		P("Block", { 0, 19, 0 }, { 10, 4.5, 10 }, { 0, 35, 0 }, "Leaf"),
		P("Block", { 0, 22, 0 }, { 6, 3, 6 }, { 0, 10, 0 }, "Leaf2"),
	},
}
K.Cactus = {
	Plane = 2,
	Parts = {
		P("Block", { 0, 3, 0 }, { 1.1, 6, 1.1 }, { 0, 0, 0 }, "Leaf"),
		P("Block", { 1.3, 3.6, 0 }, { 2, 0.8, 0.8 }, { 0, 0, 0 }, "Leaf"),
		P("Block", { 2.2, 4.6, 0 }, { 0.8, 2.2, 0.8 }, { 0, 0, 0 }, "Leaf2"),
	},
}
K.Arch = {
	Plane = 2,
	Parts = {
		P("Block", { -5, 5, 0 }, { 3.5, 10, 4 }, { 0, 0, 3 }, "Rock"),
		P("Block", { 5, 5, 0 }, { 3.5, 10, 4 }, { 0, 0, -3 }, "Rock"),
		P("Block", { 0, 11, 0 }, { 14, 3, 4.5 }, { 0, 0, 0 }, "Rock2"),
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
K.Pillar = {
	Plane = 2,
	Parts = {
		P("Block", { 0, 9, 0 }, { 5, 18, 5 }, { 3, 20, -3 }, "Rock"),
		P("Block", { 0, 18.5, 0 }, { 3.5, 3, 3.5 }, { 0, 45, 0 }, "Crystal"),
	},
}
K.Mushroom = {
	Plane = 2,
	Parts = {
		P("Block", { 0, 3.5, 0 }, { 2, 7, 2 }, { 0, 0, 0 }, "Stem"),
		P("Block", { 0, 8, 0 }, { 9, 2.2, 9 }, { 0, 45, 0 }, "Cap"),
		P("Block", { 0, 9.6, 0 }, { 6, 1.4, 6 }, { 0, 20, 0 }, "Cap"),
	},
}
K.Pine = {
	Plane = 2,
	Parts = {
		P("Block", { 0, 1.5, 0 }, { 1.2, 3, 1.2 }, { 0, 0, 0 }, "Trunk"),
		P("Block", { 0, 5, 0 }, { 8, 3, 8 }, { 0, 45, 0 }, "Leaf"),
		P("Block", { 0, 8, 0 }, { 5.8, 3, 5.8 }, { 0, 45, 0 }, "Leaf2"),
		P("Block", { 0, 10.8, 0 }, { 3.4, 3, 3.4 }, { 0, 45, 0 }, "Leaf"),
	},
}
K.IceSpike = {
	Plane = 2,
	Parts = {
		P("Block", { 0, 4, 0 }, { 2.2, 8, 2.2 }, { 5, 30, 6 }, "Crystal"),
		P("Block", { 1.8, 2.5, 0.5 }, { 1.4, 5, 1.4 }, { -10, 0, 12 }, "Crystal2"),
	},
}

-- plan 3 : lointain
K.Hill = { Plane = 3, Scale = { 0.8, 1.5 }, Parts = { P("Ball", { 0, 2, 0 }, { 50, 18, 44 }, { 0, 0, 0 }, "Hill") } }
K.Dune = { Plane = 3, Scale = { 0.8, 1.5 }, Parts = { P("Ball", { 0, 0.5, 0 }, { 56, 12, 40 }, { 0, 0, 0 }, "Sand") } }
K.Mesa = {
	Plane = 3,
	Scale = { 0.8, 1.4 },
	Parts = {
		P("Block", { 0, 7, 0 }, { 30, 14, 24 }, { 0, 10, 0 }, "Rock"),
		P("Block", { 0, 17, 0 }, { 24, 8, 20 }, { 0, 25, 0 }, "Rock2"),
		P("Block", { 0, 23.5, 0 }, { 18, 5, 15 }, { 0, 5, 0 }, "Cap"),
	},
}
K.TreeGroup = {
	Plane = 3,
	Scale = { 0.9, 1.5 },
	Parts = {
		P("Block", { 0, 4, 0 }, { 9, 8, 9 }, { 0, 25, 0 }, "Leaf2"),
		P("Block", { 7, 3.2, 3 }, { 7, 6.4, 7 }, { 0, 50, 0 }, "Leaf"),
		P("Block", { -6, 2.8, 4 }, { 6, 5.6, 6 }, { 0, 10, 0 }, "Leaf"),
	},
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

-- sol (plan 0) : une piece plate ; taille et couleur viennent de l'objet
K.Verge = { Plane = 0, Ground = true, Parts = { P("Block", { 0, 0, 0 }, { 1, 1, 1 }, { 0, 0, 0 }, "Verge") } }
K.PathStrip =
	{ Plane = 0, Ground = true, Inside = true, Parts = { P("Block", { 0, 0, 0 }, { 1, 1, 1 }, { 0, 0, 0 }, "Path") } }
K.Patch =
	{ Plane = 0, Ground = true, Inside = true, Parts = { P("Block", { 0, 0, 0 }, { 1, 1, 1 }, { 0, 0, 0 }, "Dark") } }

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
	kind.Rx = kind.Rx or r
	kind.Rz = kind.Rz or r
	kind.H = h
	kind.Tris = tris
	kind.Scale = kind.Scale or { 0.85, 1.25 }
end
Scenery.Kinds = K

-- Pieces et triangles d'un objet.
function Scenery.partsOf(item): number
	return #(K[item.Kind] and K[item.Kind].Parts or {})
end

function Scenery.trisOf(item): number
	local kind = K[item.Kind]
	if not kind then
		return 0
	end
	if kind.Ground then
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
	if kind.Ground then
		local color = item.Color or kind.Parts[1].C
		if item.Kind == "Verge" then
			-- accotement incline : bord interieur au niveau du sol de jeu, pente douce vers l'exterieur
			local theta = math.atan(Scenery.VergeSlope)
			local side = item.Side
			local half = item.W / 2
			local t = Scenery.VergeThickness
			local cx = Scenery.Corridor + half * math.cos(theta) + (t / 2) * math.sin(theta)
			local cy = half * math.sin(theta) - (t / 2) * math.cos(theta)
			table.insert(out, {
				Shape = "Block",
				Pos = { side * cx, cy, item.Z },
				Size = { item.W, t, item.D },
				Rot = { 0, 0, math.deg(theta) * side },
				Yaw = 0,
				Color = color,
			})
		else
			table.insert(out, {
				Shape = "Block",
				Pos = { item.X, item.Top - item.Thick / 2, item.Z },
				Size = { item.W, item.Thick, item.D },
				Rot = { 0, 0, 0 },
				Yaw = item.Rot,
				Color = color,
			})
		end
		return out
	end
	local s = item.Scale
	local cosY, sinY = math.cos(item.Rot), math.sin(item.Rot)
	for _, part in ipairs(kind.Parts) do
		local ox, oz = part.O[1] * s, part.O[3] * s
		-- CFrame.Angles(0, yaw, 0) : x' = x cos + z sin ; z' = -x sin + z cos
		local px = ox * cosY + oz * sinY
		local pz = -ox * sinY + oz * cosY
		table.insert(out, {
			Shape = part.S,
			Pos = { item.X + px, item.Y + part.O[2] * s, item.Z + pz },
			Size = { part.Z[1] * s, part.Z[2] * s, part.Z[3] * s },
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

-- Index des segments a garder vivants autour du segment courant (meme fenetre que Track:Update).
function Scenery.liveRange(cur: number, cfg)
	local c = cfg or GameConfig
	return math.max(0, cur - c.SegmentsBehind), cur + c.SegmentsAhead
end

-- BUDGET PAR SEGMENT ---------------------------------------------------------------------------------------------------

local function horizonCost(quality: string)
	local b = Scenery.Budgets[quality]
	local kind = K[b.HorizonKind]
	return b.Horizon * #kind.Parts, b.Horizon * kind.Tris
end

-- Pieces et triangles autorises par segment (anneau de segments vivants, horizon deduit).
function Scenery.segmentBudget(quality: string, cfg)
	local c = cfg or GameConfig
	local b = Scenery.Budgets[quality]
	local ring = Segments.ringSize(c)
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

local PLANE_EDGE = { [1] = { 36, 50 }, [2] = { 50, 90 }, [3] = { 90, 200 } }
local DENSITY = {
	High = { [1] = { 6, 8 }, [2] = { 2, 4 }, [3] = { 1, 2 }, Patches = 8, Strips = 4 },
	Low = { [1] = { 3, 4 }, [2] = { 1, 2 }, [3] = { 1, 1 }, Patches = 3, Strips = 3 },
}

local function overlaps(placed, side, x, z, rx, rz, factor)
	for _, o in ipairs(placed) do
		if o.Side == side then
			local dx = math.abs(o.X - x)
			local dz = math.abs(o.Z - z)
			if dx < (o.Rx + rx) * factor and dz < (o.Rz + rz) * factor then
				return true
			end
		end
	end
	return false
end

-- Plan d'un segment : liste d'objets { Kind, Plane, Zone, Side, X, Z, Y, Rot, Scale, Shade, Rx, Rz, ... }.
-- opts : { Quality = "High"|"Low", Zones = liste des zones de la course }.
function Scenery.segmentPlan(seed: number, index: number, cfg, opts)
	local c = cfg or GameConfig
	opts = opts or {}
	local quality = opts.Quality or "High"
	local zones = opts.Zones or c.Zones
	local L = c.SegmentLength
	local dens = DENSITY[quality] or DENSITY.High
	local ownZone = zoneAtIndex(index, zones, c)
	local items = {}
	local placed = {}

	local function zpos(off)
		return -(index * L + off)
	end

	-- accotements (terrain en pente douce de chaque cote)
	local verge = {}
	for _, side in ipairs({ -1, 1 }) do
		table.insert(verge, {
			Kind = "Verge",
			Plane = 0,
			Zone = ownZone,
			Side = side,
			X = side * (Scenery.Corridor + Scenery.VergeWidth / 2),
			Z = zpos(L / 2),
			Y = 0,
			Rot = 0,
			Scale = 1,
			Shade = 1,
			W = Scenery.VergeWidth,
			D = L + 0.3,
			Rx = Scenery.VergeWidth / 2,
			Rz = L / 2,
			Color = "Verge",
		})
	end

	-- chemin de terre : bandes qui serpentent (fonction continue de la distance absolue : aucun raccord visible)
	local strips = {}
	do
		local rng = newRng(seed, index, 1)
		local phase = (math.floor(math.abs(seed)) % 628) / 100
		local n = dens.Strips
		local per = L / n
		for k = 0, n - 1 do
			local off = (k + 0.5) * per
			local a = index * L + off
			local x = 9 * math.sin(a / 70 + phase)
			local slope = 9 / 70 * math.cos(a / 70 + phase)
			local w = 15 + 6 * rng:NextNumber()
			table.insert(strips, {
				Kind = "PathStrip",
				Plane = 0,
				Zone = blendedZone(index, off, zones, c, 1),
				Side = 0,
				X = x,
				Z = zpos(off),
				Y = 0,
				Rot = -math.atan(slope),
				Scale = 1,
				Shade = 1,
				W = w,
				D = per + 4,
				Rx = w / 2 + 3,
				Rz = per / 2 + 2,
				Top = 0.04 + 0.01 * (k % 2),
				Thick = 0.3,
				Color = "Path",
			})
		end
	end

	-- patches de couleur et bords irreguliers
	local patches = {}
	do
		local rng = newRng(seed, index, 2)
		for i = 1, dens.Patches do
			local off = rng:NextNumber() * L
			local zone = blendedZone(index, off, zones, c, rng:NextNumber())
			local roll = rng:NextNumber()
			local color, x
			if roll < 0.25 then
				color = "Dark"
				x = (rng:NextNumber() * 2 - 1) * 32
			elseif roll < 0.5 then
				color = "Light"
				x = (rng:NextNumber() * 2 - 1) * 32
			elseif roll < 0.7 then
				color = "Accent"
				x = (rng:NextNumber() * 2 - 1) * 32
			elseif roll < 0.85 then
				color = "Verge" -- avance de l'accotement sur le sol (bord irregulier)
				x = (rng:NextNumber() < 0.5 and -1 or 1) * (29 + 5 * rng:NextNumber())
			else
				color = "Base" -- avance du sol sur l'accotement
				x = (rng:NextNumber() < 0.5 and -1 or 1) * (36 + 4 * rng:NextNumber())
			end
			local w = 4 + 8 * rng:NextNumber()
			local d = 6 + 16 * rng:NextNumber()
			local rot = (rng:NextNumber() - 0.5) * 1.2
			local far = math.abs(x) + math.max(w, d) / 2
			table.insert(patches, {
				Kind = "Patch",
				Plane = 0,
				Zone = zone,
				Side = x < 0 and -1 or 1,
				X = x,
				Z = zpos(off),
				Y = 0,
				Rot = rot,
				Scale = 1,
				Shade = 0.96 + 0.08 * rng:NextNumber(),
				W = w,
				D = d,
				Rx = math.max(w, d) / 2,
				Rz = math.max(w, d) / 2,
				Top = Scenery.groundY(far) + 0.05 + 0.007 * i,
				Thick = 0.5,
				Color = color,
			})
		end
	end

	-- plans 1 a 3 : objets de decor
	local objects = {}
	local planeOrder = { 3, 2, 1 }
	for _, plane in ipairs(planeOrder) do
		for si, side in ipairs({ -1, 1 }) do
			local rng = newRng(seed, index, 10 + plane * 2 + si)
			local range = dens[plane]
			local count = rng:NextInteger(range[1], range[2])
			-- riviere : au plus une par cote, posee avant le reste du plan 2 (les autres objets l'evitent)
			if plane == 2 then
				local biome = Scenery.Biomes[ownZone]
				if rng:NextNumber() < (biome.River or 0) * (quality == "Low" and 0.6 or 1) then
					local kind = K.River
					local lo = kind.Rx + 52
					local x = side * (lo + rng:NextNumber() * 14)
					local zlo, zhi = kind.Rz, L - kind.Rz
					local off = zlo + rng:NextNumber() * math.max(0, zhi - zlo)
					local obj = {
						Kind = "River",
						Plane = 2,
						Zone = ownZone,
						Side = side,
						X = x,
						Z = zpos(off),
						Y = Scenery.groundY(math.abs(x) + kind.Rx),
						Rot = 0,
						Scale = 1,
						Shade = 1,
						Rx = kind.Rx,
						Rz = kind.Rz,
					}
					table.insert(objects, obj)
					table.insert(placed, obj)
				end
			end
			for _ = 1, count do
				local off0 = rng:NextNumber() * L
				local zone = blendedZone(index, off0, zones, c, rng:NextNumber())
				local biome = Scenery.Biomes[zone]
				local name = pickWeighted(biome["Plane" .. plane], rng)
				local kind = K[name]
				local scale = kind.Scale[1] + (kind.Scale[2] - kind.Scale[1]) * rng:NextNumber()
				scale = math.min(scale, 70 / kind.R)
				local rot = kind.NoRotate and 0 or rng:NextNumber() * math.pi * 2
				local shade = 0.9 + 0.2 * rng:NextNumber()
				local var = rng:NextInteger(0, 2)
				local rx, rz = kind.Rx * scale, kind.Rz * scale
				local edge = PLANE_EDGE[plane]
				local factor = plane == 3 and 0.55 or 1
				local obj
				for _ = 1, 8 do
					local ex = edge[1] + rng:NextNumber() * (edge[2] - edge[1])
					-- arete interieure >= Corridor + marge ; le centre est donc a edge + rayon
					local x = side * (math.max(ex, Scenery.Corridor + Scenery.EdgeMargin) + rx)
					local zlo, zhi = rz, L - rz
					-- reste pres de la position tiree (off0) : la zone choisie plus haut correspond a l'endroit reel
					local off = zhi > zlo and math.clamp(off0 + (rng:NextNumber() - 0.5) * 20, zlo, zhi) or L / 2
					local z = zpos(off)
					if not overlaps(placed, side, x, z, rx, rz, factor) then
						obj = {
							Kind = name,
							Plane = plane,
							Zone = zone,
							Side = side,
							X = x,
							Z = z,
							Y = Scenery.groundY(kind.Flat and (math.abs(x) + rx) or x),
							Rot = rot,
							Scale = scale,
							Shade = shade,
							Var = var,
							Rx = rx,
							Rz = rz,
						}
						break
					end
				end
				if obj then
					table.insert(objects, obj)
					table.insert(placed, obj)
				end
			end
		end
	end

	-- budget : on retient par priorite (accotements, chemin, lointain, milieu, bord, patches) ce qui tient
	local maxParts, maxTris = Scenery.segmentBudget(quality, c)
	local parts, tris = 0, 0
	local keep = {}
	local function try(list)
		for _, it in ipairs(list) do
			local p, t = Scenery.partsOf(it), Scenery.trisOf(it)
			if parts + p <= maxParts and tris + t <= maxTris then
				parts += p
				tris += t
				keep[it] = true
			end
		end
	end
	local byPlane = { [1] = {}, [2] = {}, [3] = {} }
	for _, o in ipairs(objects) do
		table.insert(byPlane[o.Plane], o)
	end
	try(verge)
	try(strips)
	try(byPlane[3])
	try(byPlane[2])
	try(byPlane[1])
	try(patches)
	for _, list in ipairs({ verge, strips, objects, patches }) do
		for _, it in ipairs(list) do
			if keep[it] then
				table.insert(items, it)
			end
		end
	end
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

return Scenery
