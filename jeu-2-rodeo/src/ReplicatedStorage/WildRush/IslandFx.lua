-- IslandFx : FX d'ambiance legers des courses, par ile (logique PURE, testable sous Lune ; retours v95, R10).
--   * Poussiere de galop : couleur des cubes de la trainee de la monture (FlightFX:Ambient) selon le sol de l'ile
--     (sable dore, terre de jungle, neige, marbre...).
--   * Meteo d'ambiance : UN emetteur de particules au-dessus et devant le cavalier (BiomeLighting) : pollen dore (Savane),
--     feuilles (Jungle), neige (Montagnes glacees, Terrains polaires), petales (Olympe, Grande Muraille).
-- Purement cosmetique : aucune collision, aucune regle de jeu. Textures : particules fournies par Roblox (rbxasset://),
-- aucun asset tiers.
-- Budgets (verifies par tests/graphismes.luau) : debit <= Budgets[q].MaxRate particules/s, vie <= MaxLifetime s, donc au
-- plus MaxRate * MaxLifetime particules vivantes (PC 84, mobile 30) ; mobile = debit x RateScale.
-- Graphismes 2 : debits releves d'une particule/s par ile (camera plus reculee : la meteo couvre plus de sol visible),
-- toujours sous les plafonds (PC 14/s, mobile 5/s) ; pollen plus dore, feuilles un peu plus opaques.
local IslandFx = {}

-- Plaque d'emission (studs : largeur X, profondeur Z), hauteur au-dessus du cavalier et avance vers -Z (devant lui).
IslandFx.Area = { 90, 120 }
IslandFx.Height = 34
IslandFx.Ahead = 40

IslandFx.Budgets = {
	High = { RateScale = 1, MaxRate = 14, MaxLifetime = 6 },
	Low = { RateScale = 0.4, MaxRate = 5, MaxLifetime = 6 },
}

local SOFT = "rbxasset://textures/particles/smoke_main.dds" -- tache douce (flocon, pollen, feuille floue)
local SPARK = "rbxasset://textures/particles/sparkles_main.dds" -- scintillement (glace)

-- Par ile : Dust = couleur de la trainee de galop ; Weather = emetteur (nil = aucun).
--   Rate (/s, qualite PC), Lifetime {min,max}, Speed {min,max} (vers le bas), Fall (gravite), Drift (vent lateral),
--   Spread (degres), Spin (degres/s), Size (studs : lisible depuis la camera de course, 50 a 160 studs), Alpha (transparence au milieu de vie), Light (LightEmission 0..1).
IslandFx.Zones = {
	Savanna = {
		Dust = { 228, 204, 150 },
		Weather = {
			Kind = "Pollen",
			Texture = SOFT,
			Rate = 5,
			Lifetime = { 4, 6 },
			Speed = { 1, 3 },
			Fall = 0.6,
			Drift = 1.2,
			Spread = 50,
			Spin = 30,
			Size = 0.6,
			Alpha = 0.35,
			Light = 0.3,
			Color = { 255, 224, 130 }, -- graphismes 2 : pollen plus dore (avant 255,232,150)
			Color2 = { 255, 246, 196 },
		},
	},
	Jungle = {
		Dust = { 150, 122, 84 },
		Weather = {
			Kind = "Leaves",
			Texture = SOFT,
			Rate = 7,
			Lifetime = { 4, 6 },
			Speed = { 2, 4 },
			Fall = 2.2,
			Drift = 1.5,
			Spread = 40,
			Spin = 120,
			Size = 1.0,
			Alpha = 0.1, -- graphismes 2 : feuilles un peu plus lisibles (avant 0,15)
			Light = 0,
			Color = { 96, 168, 64 },
			Color2 = { 170, 196, 70 },
		},
	},
	Glacier = {
		Dust = { 236, 244, 252 },
		Weather = {
			Kind = "Snow",
			Texture = SOFT,
			Rate = 11,
			Lifetime = { 4, 6 },
			Speed = { 3, 5 },
			Fall = 2.5,
			Drift = 0.8,
			Spread = 25,
			Spin = 40,
			Size = 0.8,
			Alpha = 0.1,
			Light = 0.4,
			Color = { 255, 255, 255 },
			Color2 = { 224, 238, 255 },
		},
	},
	Polar = {
		Dust = { 244, 248, 255 },
		Weather = {
			Kind = "Snow",
			Texture = SOFT,
			Rate = 14,
			Lifetime = { 4, 6 },
			Speed = { 3, 6 },
			Fall = 3,
			Drift = 2,
			Spread = 30,
			Spin = 60,
			Size = 0.9,
			Alpha = 0.05,
			Light = 0.4,
			Color = { 255, 255, 255 },
			Color2 = { 236, 240, 255 },
		},
	},
	Olympus = {
		Dust = { 236, 226, 200 },
		Weather = {
			Kind = "Petals",
			Texture = SOFT,
			Rate = 4,
			Lifetime = { 4, 6 },
			Speed = { 1, 3 },
			Fall = 1.4,
			Drift = 1.6,
			Spread = 45,
			Spin = 140,
			Size = 0.8,
			Alpha = 0.2,
			Light = 0.1,
			Color = { 250, 244, 226 },
			Color2 = { 246, 200, 214 },
		},
	},
	GreatWall = {
		Dust = { 196, 182, 150 },
		Weather = {
			Kind = "Petals",
			Texture = SOFT,
			Rate = 6,
			Lifetime = { 4, 6 },
			Speed = { 1, 3 },
			Fall = 1.4,
			Drift = 2,
			Spread = 45,
			Spin = 150,
			Size = 0.9,
			Alpha = 0.15,
			Light = 0.1,
			Color = { 248, 190, 212 },
			Color2 = { 255, 226, 236 },
		},
	},
	-- regions en sommeil : poussiere seule (sable rouge, cristaux, neige)
	Desert = { Dust = { 214, 150, 100 } },
	PurpleCanyon = { Dust = { 200, 180, 226 } },
	Snow = { Dust = { 244, 248, 255 } },
}
IslandFx.SparkTexture = SPARK

IslandFx.DefaultDust = { 240, 232, 190 } -- beige pale d'origine de la trainee

-- Couleur RGB de la poussiere de galop d'une zone (beige d'origine si zone inconnue).
function IslandFx.dustColor(zone: string?)
	local z = zone and IslandFx.Zones[zone]
	return (z and z.Dust) or IslandFx.DefaultDust
end

-- Emetteur d'ambiance d'une zone pour une qualite ("High" PC / "Low" mobile) : copie avec debit mis a l'echelle et borne,
-- vie bornee ; nil si l'ile n'en a pas.
function IslandFx.weatherFor(zone: string?, quality: string?)
	local z = zone and IslandFx.Zones[zone]
	local w = z and z.Weather
	if not w then
		return nil
	end
	local b = IslandFx.Budgets[quality or "High"] or IslandFx.Budgets.High
	local out = {}
	for k, v in pairs(w) do
		out[k] = type(v) == "table" and table.clone(v) or v
	end
	out.Rate = math.min(w.Rate * b.RateScale, b.MaxRate)
	out.Lifetime = { math.min(w.Lifetime[1], b.MaxLifetime), math.min(w.Lifetime[2], b.MaxLifetime) }
	return out
end

-- Particules vivantes au pire (debit x vie maximale) pour une zone et une qualite.
function IslandFx.maxLive(zone: string?, quality: string?): number
	local w = IslandFx.weatherFor(zone, quality)
	if not w then
		return 0
	end
	return math.ceil(w.Rate * w.Lifetime[2])
end

return IslandFx
