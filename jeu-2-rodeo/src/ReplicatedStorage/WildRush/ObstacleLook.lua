-- ObstacleLook : LISIBILITE des obstacles mortels (retour v103 « mets les obstacles plus voyants », puis « les PIERRES ne
-- sont pas assez voyantes »). Logique PURE (tests Lune) ; Track (serveur) applique le style aux pieces d'obstacle.
-- Regles tenues : aucun marqueur « ! » / « ? » ni icone flottante (R9), aucun Highlight (limite de 31, mobile) ; HITBOX
-- HONNETE (R14) : la collision reste la boite W x D x H des donnees (GameConfig.Obstacles, inchangee) ; les aides visuelles
-- restent DANS cette boite (liseré) ou a plat au sol (ombre de pied, 0,06 stud, marge <= FootMargin) et n'ont aucune
-- collision (CanCollide / CanTouch / CanQuery = false). Les pierres sont en bloc plein (W x H x D) : plus de sphere qui
-- laissait les coins de la boite mortelle invisibles.
-- Leviers retenus (voir obsidian-studio/Jeux/Jeu-2-Rodeo-IMPL-RETOURS3-OBSTACLES.md) :
--   1. palette dediee par ile : corps SOMBRE et de teinte opposee au sol (ardoise bleutee sur sol beige, basalte sur glace,
--      glace bleu profond sur banquise...), mesure par L* / DeltaE / ecart chromatique (fonctions ci-dessous) ;
--   2. liseré clair sur l'arete superieure avant (face vue par la camera 40 deg), DANS la boite ;
--   3. ombre de pied sombre a plat, un peu plus large que l'emprise : contour sombre au sol ;
--   4. matiere Slate (facettes lisibles) pour les pierres ; le reste garde SmoothPlastic (couleur fidele).
-- Aucune piece en plus : le liseré et l'ombre reutilisent les etages Tier1 / Tier2 deja crees par obstacle (3 pieces).
local ObstacleLook = {}

ObstacleLook.RimH = 0.2 -- epaisseur du liseré (studs), pose sous le sommet : hauteur totale = H
ObstacleLook.RimDepth = 0.45 -- profondeur du liseré sur la face superieure, cote camera (+Z)
ObstacleLook.FootMargin = 0.4 -- debord de l'ombre de pied autour de l'emprise (par cote, a plat : aucun volume)
ObstacleLook.FootH = 0.06
ObstacleLook.FootY = 0.1 -- centre de l'ombre de pied : au-dessus des dalles de sol du decor (<= 0,12), jamais un volume
ObstacleLook.FootAlpha = 0.2 -- transparence de l'ombre de pied

-- Seuils de lisibilite (CIELAB D65) : obstacle contre le SOL de son ile (Base : DL / DE / DC ; toutes les teintes du sol :
-- DLFloor), contre le DECOR des couloirs (Plane1 : DEDecor). Les pierres ont des seuils plus exigeants.
ObstacleLook.Thresholds = {
	Stone = { DL = 35, DE = 40, DC = 10, DLFloor = 25, DEDecor = 25, DLRim = 25 },
	Other = { DL = 20, DE = 30, DC = 10, DLFloor = 12, DEDecor = 15, DLRim = 15 },
	-- cailloux de DECOR (non mortels, plan 1) : discrets = proches du sol, neutres, petits, sans contour
	Pebble = { MaxDL = 15, MaxDE = 22, MinDEStone = 30, MaxSize = 0.7 },
}

-- Palette par ile et par type (cles de GameConfig.Obstacles). Body = corps ; Rim = liseré clair ; Foot = ombre de pied ;
-- Accent = couronne d'acacia / gradins (selon le type) ; Material = nom d'Enum.Material ; Stone = pierre (seuils forts) ;
-- Mesh = forme forcee (Brick : bloc plein = boite de collision). Zones absentes (en sommeil) : style d'origine.
ObstacleLook.Zones = {
	-- Savane : sol beige-olive clair (L* ~78). Rocher bas en ardoise bleu nuit (teinte froide opposee), termitiere
	-- rouge brique sombre, acacia a couronne vert sapin (le decor d'acacias est vert tendre).
	Savanna = {
		Boulder = {
			Body = { 66, 70, 92 },
			Rim = { 176, 182, 204 },
			Foot = { 52, 44, 30 },
			Material = "Slate",
			Stone = true,
			Mesh = "Brick",
		},
		Rock = { Body = { 140, 58, 34 }, Material = "SmoothPlastic" },
		Tree = { Body = { 76, 50, 30 }, Accent = { 50, 98, 34 }, Material = "SmoothPlastic" },
	},
	-- Jungle : sol vert mousse (L* ~52). Tronc presque noir, fourre vert-noir a liseré jaune-vert.
	Jungle = {
		Log = { Body = { 48, 30, 18 }, Rim = { 196, 160, 110 }, Foot = { 18, 26, 14 }, Material = "SmoothPlastic" },
		Thicket = { Body = { 20, 44, 30 }, Rim = { 170, 206, 90 }, Foot = { 14, 24, 12 }, Material = "SmoothPlastic" },
	},
	-- Montagnes glacees : sol granit bleu-gris clair (L* ~75). Eboulis de roche brun-rouille sombre (teinte chaude opposee), serac de glace bleu profond.
	Glacier = {
		Scree = {
			Body = { 74, 54, 42 },
			Rim = { 200, 204, 214 },
			Foot = { 40, 46, 60 },
			Material = "Slate",
			Stone = true,
		},
		Serac = {
			Body = { 34, 82, 150 },
			Rim = { 190, 226, 250 },
			Foot = { 36, 50, 80 },
			Material = "SmoothPlastic",
			Stone = true,
		},
	},
	-- Terrains polaires : banquise blanc bleute (L* ~87). Le banc de neige devient un rocher de granit sombre a crete de
	-- neige (neige sur neige : invisible), granit BRUN chaud (teinte opposee au bleu), le bloc de banquise un bloc de glace bleu profond.
	Polar = {
		SnowBank = {
			Body = { 78, 60, 50 },
			Rim = { 246, 250, 255 },
			Foot = { 70, 86, 116 },
			Material = "Slate",
			Stone = true,
			Mesh = "Brick",
		},
		IceFloe = {
			Body = { 30, 86, 158 },
			Rim = { 210, 236, 255 },
			Foot = { 70, 86, 116 },
			Material = "SmoothPlastic",
			Stone = true,
		},
	},
	-- Olympe : marbre creme (L* ~84). Colonne tombee en marbre gris anthracite veine, statue de bronze patine vert-de-gris.
	Olympus = {
		FallenColumn = {
			Body = { 74, 72, 84 },
			Rim = { 226, 222, 232 },
			Foot = { 84, 70, 46 },
			Material = "Slate",
			Stone = true,
		},
		Statue = {
			Body = { 42, 98, 90 },
			Rim = { 168, 214, 196 },
			Foot = { 84, 70, 46 },
			Material = "Slate",
			Stone = true,
		},
	},
	-- Grande Muraille : pierre grise et herbe jade (L* ~60, sol moyen : on descend tres sombre). Marche de pierre noire,
	-- tour de garde laquee rouge sang.
	GreatWall = {
		StoneStep = {
			Body = { 30, 30, 36 },
			Rim = { 196, 194, 186 },
			Foot = { 26, 28, 22 },
			Material = "Slate",
			Stone = true,
		},
		Watchtower = {
			Body = { 120, 26, 22 },
			Rim = { 236, 190, 90 },
			Foot = { 30, 28, 22 },
			Material = "SmoothPlastic",
		},
	},
}

-- Style d'un obstacle : table fusionnee (Body, Rim, Foot, Accent, Material, Stone, Mesh, Aids) ; repli = GameConfig.
-- Aids = liseré + ombre de pied (types blocs / cylindres : les termitieres voxel et les acacias gardent leurs etages).
function ObstacleLook.get(zone: string, kindName: string, kind)
	local entry = ObstacleLook.Zones[zone] and ObstacleLook.Zones[zone][kindName]
	local k = kind or {}
	if not entry then
		return {
			Body = k.Color or { 128, 128, 128 },
			Accent = k.Canopy,
			Material = "SmoothPlastic",
			Stone = false,
			Mesh = k.Mesh,
			Aids = false,
		}
	end
	return {
		Body = entry.Body,
		Rim = entry.Rim,
		Foot = entry.Foot,
		Accent = entry.Accent or k.Canopy,
		Material = entry.Material or "SmoothPlastic",
		Stone = entry.Stone == true,
		Mesh = entry.Mesh or k.Mesh,
		Aids = entry.Rim ~= nil and not k.Voxel and not k.Tree,
	}
end

-- Geometrie PURE des aides d'un obstacle o (X, Z, W, D, H ; repere piste, sol a y = 0) : centres et tailles.
-- Rim : liseré DANS la boite (sommet a H, face avant +Z) ; Foot : dalle a plat (FootH), emprise + FootMargin par cote.
-- cylinder = obstacle couche (CylinderX : diametre H, axe X) : liseré centre sur la genératrice superieure.
function ObstacleLook.aids(o, cylinder: boolean?)
	local rimH, rimD = ObstacleLook.RimH, math.min(ObstacleLook.RimDepth, o.D)
	local rim
	if cylinder then
		local d = math.min(rimD, o.H * 0.35)
		rim = { Pos = { o.X, o.H - rimH / 2, o.Z }, Size = { o.W * 0.92, rimH, d } }
	else
		rim = { Pos = { o.X, o.H - rimH / 2, o.Z + o.D / 2 - rimD / 2 }, Size = { o.W, rimH, rimD } }
	end
	local m = ObstacleLook.FootMargin
	local foot = { Pos = { o.X, ObstacleLook.FootY, o.Z }, Size = { o.W + 2 * m, ObstacleLook.FootH, o.D + 2 * m } }
	return { Rim = rim, Foot = foot }
end

-- COULEUR : sRGB 0-255 -> CIELAB (D65).
local function lin(c: number): number
	c /= 255
	if c <= 0.04045 then
		return c / 12.92
	end
	return ((c + 0.055) / 1.055) ^ 2.4
end
local function f(t: number): number
	if t > 216 / 24389 then
		return t ^ (1 / 3)
	end
	return (24389 / 27 * t + 16) / 116
end
function ObstacleLook.lab(c: { number }): (number, number, number)
	local r, g, b = lin(c[1]), lin(c[2]), lin(c[3])
	local x = (0.4124 * r + 0.3576 * g + 0.1805 * b) / 0.95047
	local y = 0.2126 * r + 0.7152 * g + 0.0722 * b
	local z = (0.0193 * r + 0.1192 * g + 0.9505 * b) / 1.08883
	local fx, fy, fz = f(x), f(y), f(z)
	return 116 * fy - 16, 500 * (fx - fy), 200 * (fy - fz)
end

-- Ecarts entre deux couleurs : |DL*|, DeltaE76, ecart chromatique (teinte + saturation : sqrt(Da*^2 + Db*^2)).
function ObstacleLook.diff(c1: { number }, c2: { number }): (number, number, number)
	local l1, a1, b1 = ObstacleLook.lab(c1)
	local l2, a2, b2 = ObstacleLook.lab(c2)
	local dc = math.sqrt((a1 - a2) ^ 2 + (b1 - b2) ^ 2)
	return math.abs(l1 - l2), math.sqrt((l1 - l2) ^ 2 + dc ^ 2), dc
end

-- Teintes du sol vues autour des obstacles (Scenery.Biomes[zone].Ground) : base, traces, taches, fissures ; graphismes 2 :
-- chemin de galop (Lane), bande de bord (Edge) et dalles du motif de l'ile (Tile, Tile2).
function ObstacleLook.floorTones(ground): { { number } }
	local out = {}
	for _, key in ipairs({
		"Base",
		"Path",
		"Dark",
		"Light",
		"Patch",
		"Patch2",
		"Crack",
		"Lane",
		"Edge",
		"Tile",
		"Tile2",
	}) do
		if ground[key] then
			table.insert(out, ground[key])
		end
	end
	return out
end

return ObstacleLook
