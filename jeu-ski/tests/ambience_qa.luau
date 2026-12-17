-- QA ambiances (trous restants de ambience.luau / ambience_sky.luau) : validate (NaN, inf, seuils, bornes incohérentes),
-- blend (NaN, horloge circulaire, plafond de neige), resolve (qualité invalide, ReduceEffects hors plage),
-- isNight / stepToward / selectNearest (cas extrêmes), scheduleAt (t négatif, NaN), cohérence des profils 1..4.
-- Les défauts de code source confirmés sont suivis par H.known (visibles, sans casser la suite).
local H = require("./lib/harness")
local Config = require("../src/ReplicatedStorage/Config/Ambiences")
local Core = require("../src/ReplicatedStorage/Shared/AmbienceCore")

local IDS = { "day", "high_altitude", "sunset", "fog", "snowfall", "night" }
local NAN, INF = 0 / 0, math.huge

local function clone(mut)
	local c = table.clone(Config)
	c.Presets = table.clone(Config.Presets)
	for id, p in Config.Presets do
		c.Presets[id] = table.clone(p)
		for _, g in Core.Groups do
			c.Presets[id][g] = table.clone(p[g])
		end
	end
	c.Rotation = {}
	for i, s in Config.Rotation do
		c.Rotation[i] = table.clone(s)
	end
	c.Night = table.clone(Config.Night)
	c.Bounds = table.clone(Config.Bounds)
	c.ReduceEffects = table.clone(Config.ReduceEffects)
	c.QualityProfiles = {}
	for q, p in Config.QualityProfiles do
		c.QualityProfiles[q] = table.clone(p)
	end
	mut(c)
	return c
end
local function rejects(mut): boolean
	local ok, res = pcall(function()
		return Core.validate(clone(mut))
	end)
	return ok and #res > 0
end

-- validate : valeurs non finies ---------------------------------------------------------------------------------
H.test("validate refuse une durée de rotation NaN ou infinie", function()
	H.ok(
		rejects(function(c)
			c.Rotation[1].minutes = NAN
		end),
		"minutes NaN accepté"
	)
	H.ok(
		rejects(function(c)
			c.Rotation[1].minutes = INF
		end),
		"minutes inf accepté"
	)
end)
H.test("validate refuse TransitionSeconds NaN ou infini", function()
	H.ok(
		rejects(function(c)
			c.TransitionSeconds = NAN
		end),
		"NaN accepté"
	)
	H.ok(
		rejects(function(c)
			c.TransitionSeconds = INF
		end),
		"inf accepté"
	)
end)
H.test("validate refuse des seuils de nuit hors 0..1 (Ski_Night jamais vrai / jamais faux)", function()
	H.ok(
		rejects(function(c)
			c.Night.OnThreshold = 1.5
		end),
		"OnThreshold > 1 : nuit jamais détectée"
	)
	H.ok(
		rejects(function(c)
			c.Night.OffThreshold = -0.2
		end),
		"OffThreshold < 0 : nuit jamais quittée"
	)
end)
H.test("validate refuse ReduceEffects.snowScale hors 0..1 (dépasserait le plafond de flocons)", function()
	H.ok(
		rejects(function(c)
			c.ReduceEffects.snowScale = 3
		end),
		"snowScale 3 accepté"
	)
	H.ok(
		rejects(function(c)
			c.ReduceEffects.snowScale = NAN
		end),
		"snowScale NaN accepté"
	)
end)
H.test("validate signale (sans lever d'erreur) un profil sans table post ou une Rotation absente", function()
	local ok1 = pcall(
		Core.validate,
		clone(function(c)
			c.QualityProfiles[2].post = nil
		end)
	)
	H.ok(ok1, "post nil : validate lève une erreur au lieu de la signaler")
	local ok2 = pcall(
		Core.validate,
		clone(function(c)
			c.Rotation = nil
		end)
	)
	H.ok(ok2, "Rotation nil : validate lève une erreur au lieu de la signaler")
end)
H.test("validate signale une borne min > max (via les valeurs des presets)", function()
	H.ok(
		rejects(function(c)
			c.Bounds.Brightness = { 5, 1 }
		end),
		"borne inversée acceptée"
	)
end)

-- validate : rejets déjà garantis (non-régression) ---------------------------------------------------------------
H.test("validate refuse seuils inversés/égaux, UpdateHz 0/NaN/>4, Snow durées inversées, profil 5 ignoré", function()
	H.ok(
		rejects(function(c)
			c.Night.OffThreshold = c.Night.OnThreshold
		end),
		"seuils égaux"
	)
	H.ok(
		rejects(function(c)
			c.Night.OnThreshold = NAN
		end),
		"On NaN"
	)
	H.ok(
		rejects(function(c)
			c.Night.UpdateHz = 0
		end),
		"Hz 0"
	)
	H.ok(
		rejects(function(c)
			c.Night.UpdateHz = NAN
		end),
		"Hz NaN"
	)
	H.ok(
		rejects(function(c)
			c.Night.UpdateHz = 5
		end),
		"Hz 5"
	)
	H.ok(
		rejects(function(c)
			c.Night.FadeSeconds = INF
		end),
		"Fade inf"
	)
	H.ok(
		rejects(function(c)
			c.Snow = { LifetimeMin = 6, LifetimeMax = 4, Texture = "rbxasset://x" }
		end),
		"durées inversées"
	)
	H.ok(
		rejects(function(c)
			c.Snow = { LifetimeMin = 4, LifetimeMax = 6, Texture = "rbxassetid://123" }
		end),
		"texture non intégrée"
	)
	H.ok(
		rejects(function(c)
			c.QualityProfiles[3].snowMaxParticles = 5001
		end),
		"plafond > 5000"
	)
	H.ok(
		rejects(function(c)
			c.QualityProfiles[4].snowScale = NAN
		end),
		"snowScale NaN"
	)
	H.ok(
		rejects(function(c)
			c.QualityProfiles[1].clouds = 1
		end),
		"clouds non booléen"
	)
	H.ok(
		rejects(function(c)
			c.QualityProfiles[1].post = { godrays = true }
		end),
		"post inconnu"
	)
	H.ok(
		rejects(function(c)
			c.Presets.day.lamps = NAN
		end),
		"lamps NaN"
	)
	H.ok(
		rejects(function(c)
			c.Presets.day.lighting.ClockTime = 25
		end),
		"ClockTime 25"
	)
	H.ok(
		rejects(function(c)
			c.Presets.day.lighting.ClockTime = NAN
		end),
		"ClockTime NaN"
	)
	H.ok(
		rejects(function(c)
			c.Presets.day.snow.rate = 401
		end),
		"rate 401"
	)
	H.ok(
		rejects(function(c)
			c.Presets.day.sky.StarCount = -1
		end),
		"StarCount -1"
	)
	H.ok(
		rejects(function(c)
			c.QualityProfiles[4] = nil
		end),
		"profil 4 absent"
	)
end)
H.test("tout champ numérique de Fields a une borne dans Bounds (aucune valeur infinie acceptée)", function()
	-- un champ sans entrée dans Bounds accepte +inf : on vérifie qu'aucun champ numérique n'est sans borne
	for group, fields in Config.Fields do
		for field, kind in fields do
			if kind == "number" then
				H.ok(Config.Bounds[group .. "." .. field] or Config.Bounds[field], group .. "." .. field .. " sans borne")
			end
		end
	end
end)

-- blend ------------------------------------------------------------------------------------------------------------
local function res(id, q, reduce)
	return Core.resolve(Config, id, q, reduce)
end
local function finiteTree(t, path): string?
	for k, v in t do
		if type(v) == "number" and (v ~= v or v == INF or v == -INF) then
			return path .. "." .. tostring(k)
		elseif type(v) == "table" then
			local bad = finiteTree(v, path .. "." .. tostring(k))
			if bad then
				return bad
			end
		end
	end
	return nil
end

H.test("blend avec t = NaN ne produit aucune valeur NaN", function()
	local out = Core.blend(res("day", 3), res("night", 3), NAN)
	H.eq(finiteTree(out, "blend"), nil, "valeur non finie")
end)
H.test("blend : t = +/-inf et hors 0..1 ramenés aux extrémités, toutes valeurs finies", function()
	for _, t in { INF, -INF, 5, -5 } do
		local out = Core.blend(res("day", 3), res("night", 3), t)
		H.eq(finiteTree(out, "blend"), nil, "t=" .. tostring(t))
		H.eq(out.id, if t > 0 then "night" else "day")
	end
end)
H.test("blend : paires de toutes les ambiances x 4 qualités, t 0..1 : finies, bornées, neige <= plafond, ClockTime dans [0,24)", function()
	for q = 1, 4 do
		local cap = Config.QualityProfiles[q].snowMaxParticles
		for _, ia in IDS do
			for _, ib in IDS do
				local a, b = res(ia, q), res(ib, q)
				for i = 0, 10 do
					local o = Core.blend(a, b, i / 10)
					H.eq(finiteTree(o, "o"), nil, ia .. ">" .. ib)
					H.ok(o.lighting.ClockTime >= 0 and o.lighting.ClockTime < 24, "ClockTime " .. o.lighting.ClockTime)
					H.ok(o.snow.rate <= math.max(a.snow.rate, b.snow.rate), "neige au-dessus du max des extrémités")
					H.ok(o.snow.rate * Config.Snow.LifetimeMax <= cap, "plafond de flocons dépassé")
					H.ok(o.lamps >= 0 and o.lamps <= 1, "lamps hors 0..1")
					H.ok(o.sky.StarCount >= 0 and o.sky.StarCount <= 5000, "étoiles")
				end
			end
		end
	end
end)
H.test("blend horloge : frontière d'avance 16 h, minuit, 24 = 0, aller-retour sans saut", function()
	local function clock(a, b, t)
		local ra, rb = res("day", 3), res("day", 3)
		ra.lighting.ClockTime, rb.lighting.ClockTime = a, b
		return Core.blend(ra, rb, t).lighting.ClockTime
	end
	H.eq(clock(0, 16, 0.5), 8, "écart 16 h = avance")
	H.eq(clock(0, 17, 0.5) > 12, true, "écart 17 h = recule (passe par 20,5 h)")
	H.eq(math.abs(clock(0, 17, 0.5) - 20.5) < 1e-9, true, "recul 7 h/2")
	H.eq(math.abs(clock(23, 1, 0.5) - 0) < 1e-9 or math.abs(clock(23, 1, 0.5) - 24) < 1e-9, true, "23 h -> 1 h passe par minuit")
	H.eq(clock(24, 0, 0.5), 0, "24 h == 0 h : pas de tour complet")
	H.eq(clock(12, 12, 0.3), 12, "même heure")
	-- continuité : aucun saut > 0,5 h entre deux pas de 1 % (nuit -> jour, jour -> nuit)
	for _, pair in { { 22.5, 11.5 }, { 11.5, 22.5 }, { 17.6, 22.5 }, { 22.5, 17.6 } } do
		local prev = clock(pair[1], pair[2], 0)
		for i = 1, 100 do
			local cur = clock(pair[1], pair[2], i / 100)
			local d = math.abs(cur - prev)
			H.ok(math.min(d, 24 - d) < 0.5, "saut d'horloge " .. d)
			prev = cur
		end
	end
end)
H.test("blend ne modifie pas ses entrées et ne partage aucune table avec elles", function()
	local a, b = res("day", 3), res("fog", 3)
	local ca, cb = a.lighting.Ambient[1], b.lighting.Ambient[1]
	local o = Core.blend(a, b, 0.5)
	o.lighting.Ambient[1] = -1
	o.snow.rate = -1
	o.post.bloom.values.Intensity = -1
	H.eq(a.lighting.Ambient[1], ca)
	H.eq(b.lighting.Ambient[1], cb)
	H.ok(a.snow.rate ~= -1 and b.post.bloom.values.Intensity ~= -1, "entrée modifiée")
end)

-- resolve ----------------------------------------------------------------------------------------------------------
H.test("resolve : qualité invalide (0, 5, 2.5, NaN, inf, chaîne) retombe sur le profil 2", function()
	local ref = res("snowfall", 2)
	for _, q in { 0, 5, 2.5, -1, NAN, INF, "3" :: any } do
		local o = Core.resolve(Config, "snowfall", q :: any, false)
		H.eq(o.snow.rate, ref.snow.rate, "qualité " .. tostring(q))
		H.eq(o.limits.snowMaxParticles, ref.limits.snowMaxParticles)
	end
	H.eq(Core.resolve(Config, nil, nil, nil).id, Config.Default)
end)
H.test("resolve : Ski_ParticleScale extrême (NaN, négatif, inf, énorme) n'augmente jamais la neige", function()
	for q = 1, 4 do
		local base = res("snowfall", q).snow.rate
		for _, s in { NAN, -1, 0, 0.5, 1, 2, INF, 1e300 } do
			local o = Core.resolve(Config, "snowfall", q, false, s)
			H.ok(o.snow.rate <= base, "q" .. q .. " scale " .. tostring(s))
			H.ok(o.snow.rate >= 0)
			H.ok(o.snow.rate * Config.Snow.LifetimeMax <= Config.QualityProfiles[q].snowMaxParticles)
		end
		H.eq(Core.resolve(Config, "snowfall", q, false, 0).snow.rate, 0, "échelle 0 = aucune neige")
	end
end)
H.test("resolve : grand beau (rate 0) reste à 0 sur 4 qualités x accessibilité x échelle", function()
	for q = 1, 4 do
		for _, r in { true, false } do
			H.eq(Core.resolve(Config, "day", q, r, 1).snow.rate, 0)
		end
	end
end)
H.test("resolve : le plafond de flocons tient même avec ReduceEffects.snowScale > 1 (config éditée)", function()
	local cfg = clone(function(c)
		c.ReduceEffects.snowScale = 4
	end)
	for q = 1, 4 do
		local o = Core.resolve(cfg, "snowfall", q, true)
		H.ok(o.snow.rate * cfg.Snow.LifetimeMax <= cfg.QualityProfiles[q].snowMaxParticles, "q" .. q .. " plafond dépassé : " .. o.snow.rate)
	end
end)
H.test("resolve : accessibilité cumulée avec chaque qualité : jamais plus de neige, aucune réduction double sous Ski_ParticleScale", function()
	for q = 1, 4 do
		local normal = Core.resolve(Config, "snowfall", q, false).snow.rate
		local reduced = Core.resolve(Config, "snowfall", q, true).snow.rate
		H.ok(reduced <= normal and reduced == math.floor(normal * Config.ReduceEffects.snowScale), "q" .. q)
	end
end)
H.test("resolve : toutes valeurs résolues finies et dans les bornes (6 ambiances x 4 qualités x accessibilité)", function()
	for _, id in IDS do
		for q = 1, 4 do
			for _, r in { false, true } do
				local o = res(id, q, r)
				H.eq(finiteTree(o, id), nil)
				for _, g in { "lighting", "atmosphere", "sky", "clouds", "snow" } do
					for k, v in o[g] do
						local b = Config.Bounds[g .. "." .. k] or Config.Bounds[k]
						if type(v) == "number" and b then
							H.ok(v >= b[1] and v <= b[2], id .. "." .. g .. "." .. k)
						end
					end
				end
			end
		end
	end
end)
H.test("resolve : un preset sans lamps ou avec lamps NaN/énorme donne un niveau 0..1", function()
	for _, v in { NAN, 7, -3, INF } do
		local cfg = clone(function(c)
			c.Presets.day.lamps = v
		end)
		local l = Core.resolve(cfg, "day", 2, false).lamps
		H.ok(l >= 0 and l <= 1, "lamps " .. tostring(v) .. " -> " .. tostring(l))
	end
	local cfg = clone(function(c)
		c.Presets.day.lamps = nil :: any
	end)
	H.eq(Core.resolve(cfg, "day", 2, false).lamps, 0)
end)

-- cohérence config / profils qualité 1..4 -------------------------------------------------------------------------
H.test("profils 1..4 : valeurs croissantes avec la qualité, post-traitements cumulatifs, plafonds cohérents", function()
	local P = Config.QualityProfiles
	for _, k in { "specular", "diffuse", "snowScale", "haze", "snowMaxParticles", "snowRadius", "nightLightsMax", "nightEmissiveMax" } do
		for q = 2, 4 do
			H.ok(P[q][k] >= P[q - 1][k], k .. " décroît de q" .. (q - 1) .. " à q" .. q)
		end
	end
	for q = 2, 4 do
		for g in P[q - 1].post do
			H.ok(P[q].post[g], "post " .. g .. " perdu de q" .. (q - 1) .. " à q" .. q)
		end
		H.ok(not P[q - 1].clouds or P[q].clouds, "nuages perdus")
	end
	for q = 1, 4 do
		H.ok(P[q].nightEmissiveMax >= P[q].nightLightsMax, "q" .. q .. " moins d'émissifs que de lampes")
		-- le débit maximal de config (rate 400 x scale) est toujours borné par le plafond dur
		local worst = Core.snowBudget(Config.Bounds.rate[2], P[q].snowScale, Config.Snow.LifetimeMax, P[q].snowMaxParticles)
		H.ok(worst * Config.Snow.LifetimeMax <= P[q].snowMaxParticles)
		H.ok(P[q].snowRadius <= 200 and P[q].snowMaxParticles <= 5000)
	end
	H.eq(#P, 4)
	H.eq(P[5], nil)
end)
H.test("ambiance neigeuse : neige effective non nulle sur les 4 qualités (le plafond n'étouffe pas l'effet)", function()
	for q = 1, 4 do
		H.ok(res("snowfall", q).snow.rate >= 10, "q" .. q)
	end
	H.ok(res("snowfall", 1).snow.rate < res("snowfall", 4).snow.rate)
end)
H.test("rotation : chaque ambiance apparaît, durées entières en secondes, toutes des presets valides", function()
	local seen = {}
	for _, s in Config.Rotation do
		seen[s.id] = true
		H.ok(Config.Presets[s.id] ~= nil)
		H.ok(s.minutes * 60 == math.floor(s.minutes * 60), "durée fractionnaire")
	end
	for _, id in IDS do
		H.ok(seen[id], id .. " absente de la rotation")
	end
end)
H.test("scheduleAt : t négatif, 0, énorme, NaN et frontières exactes sans erreur ni intervalle vide", function()
	for _, t in { -1, -86400, 0, 1e9, 1.7e9 + 0.5, 1e15 } do
		local id, s, e = Core.scheduleAt(Config, t)
		H.ok(Config.Presets[id] ~= nil, "id " .. tostring(id))
		H.ok(s <= t and t < e, "t hors intervalle : " .. t)
	end
	local ok, id = pcall(Core.scheduleAt, Config, NAN)
	H.ok(ok and Config.Presets[id] ~= nil, "NaN")
	local id1, _, e1 = Core.scheduleAt(Config, 100)
	local id2, s2 = Core.scheduleAt(Config, e1)
	H.ok(s2 == e1 and id2 ~= nil and id1 ~= nil, "frontière exacte : l'étape suivante commence à stop")
	local empty = clone(function(c)
		c.Rotation = {}
	end)
	local d, s, e = Core.scheduleAt(empty, 5)
	H.eq(d, Config.Default)
	H.eq(s, 5)
	H.eq(e, INF)
end)

-- snowBudget / selectNearest / stepToward / isNight ---------------------------------------------------------------
H.test("snowBudget : entier, monotone en rate/scale/plafond, plafond 0 = 0, durée de vie minuscule bornée", function()
	local prev = -1
	for r = 0, 400, 20 do
		local b = Core.snowBudget(r, 1, 6, 500)
		H.eq(b, math.floor(b))
		H.ok(b >= prev and b * 6 <= 500)
		prev = b
	end
	H.eq(Core.snowBudget(100, 1, 6, 0), 0)
	H.eq(Core.snowBudget(100, 1, 0, 500), 100, "life 0 -> 0,1 s")
	H.eq(Core.snowBudget(100, 1, 1e-300, 500), 100)
	H.eq(Core.snowBudget(100, 1, -5, 500), 100)
	H.eq(Core.snowBudget(100, 1, 6, 500.9), 83, "plafond fractionnaire")
	H.eq(Core.snowBudget("100" :: any, 1, 6, 500), 0, "chaîne = invalide")
	H.eq(Core.snowBudget(nil :: any, nil :: any, nil :: any, nil :: any), 0)
	H.eq(Core.snowBudget(-0, 1, 6, 500), 0)
	H.eq(1 / Core.snowBudget(0, 1, 6, 500) > 0, true, "pas de -0")
	for _, bad in { NAN, INF, -INF, 1e308, -1e308 } do
		for _, scale in { NAN, INF, -INF, 1e308, -1 } do
			local b = Core.snowBudget(bad, scale, bad, bad)
			H.ok(b == b and b >= 0 and b < INF, "résultat non fini pour " .. tostring(bad) .. "/" .. tostring(scale))
		end
	end
end)
H.test("selectNearest : n énorme/fractionnaire/inf, table vide, trous, tableau déjà trié, stabilité sur 2000 éléments", function()
	H.eq(#Core.selectNearest({}, 5), 0)
	H.eq(#Core.selectNearest({}, NAN), 0)
	local d = { 5, 1, 3 }
	local function count(l)
		local n = 0
		for _, v in l do
			n += v and 1 or 0
		end
		return n
	end
	H.eq(count(Core.selectNearest(d, 1e308)), 3, "n énorme = tous")
	H.eq(count(Core.selectNearest(d, 2.9)), 2, "n fractionnaire arrondi vers le bas")
	H.eq(count(Core.selectNearest(d, INF)), 0, "n infini traité comme invalide (0)")
	H.eq(count(Core.selectNearest(d, -1)), 0)
	H.eq(count(Core.selectNearest(d, "3" :: any)), 0)
	local lit = Core.selectNearest(d, 2)
	H.ok(lit[2] and lit[3] and not lit[1])
	H.eq(count(Core.selectNearest({ 0, 0, 0 }, 2)), 2, "distance 0 valide")
	H.eq(count(Core.selectNearest({ -0, -1, NAN, INF, -INF }, 5)), 1, "seul -0 (=0) est valide")
	local big = {}
	for i = 1, 2000 do
		big[i] = (i * 7919) % 500
	end
	local a, b = Core.selectNearest(big, 32), Core.selectNearest(big, 32)
	H.eq(count(a), 32)
	for i = 1, 2000 do
		H.eq(a[i], b[i], "non déterministe")
	end
	-- les allumés sont bien les plus proches : aucun éteint plus proche qu'un allumé
	local maxLit, minOff = -1, INF
	for i = 1, 2000 do
		if a[i] then
			maxLit = math.max(maxLit, big[i])
		else
			minOff = math.min(minOff, big[i])
		end
	end
	H.ok(maxLit <= minOff)
	H.eq(#a, 2000)
end)
H.test("stepToward : jamais de dépassement, convergence en temps fini, direction, delta 0/négatif/NaN", function()
	H.eq(Core.stepToward(0, 1, 0), 0)
	H.eq(Core.stepToward(0, 1, -1), 0)
	H.eq(Core.stepToward(0, 1, NAN), 0)
	H.eq(Core.stepToward(1, 0, 0.25), 0.75)
	H.eq(Core.stepToward(0.5, 0.5, 9), 0.5)
	H.eq(Core.stepToward(2, 0.5, 0.1), 0.9, "courant hors 0..1 ramené à 1 avant le pas")
	H.eq(Core.stepToward(-1, 0.5, 0.1), 0.1)
	H.eq(Core.stepToward(0, 5, 1e300), 1, "cible hors plage ramenée à 1")
	local v, n = 0, 0
	local fade, hz = Config.Night.FadeSeconds, 60
	while v < 1 do
		local nv = Core.stepToward(v, 1, 1 / hz / fade)
		H.ok(nv > v and nv <= 1)
		v, n = nv, n + 1
		H.ok(n < hz * fade + 5, "ne converge pas")
	end
	H.eq(v, 1)
end)
H.test("stepToward : un delta infini (dt énorme après un gel) atteint la cible au lieu de rester immobile", function()
	H.eq(Core.stepToward(0, 1, INF), 1)
end)
H.test("isNight : hystérésis complète sur un balayage, seuils exacts, niveau NaN/inf/négatif", function()
	local on, off = Config.Night.OnThreshold, Config.Night.OffThreshold
	H.eq(Core.isNight(on, false, on, off), true, "égal à On = nuit")
	H.eq(Core.isNight(off, true, on, off), false, "égal à Off = jour")
	H.eq(Core.isNight((on + off) / 2, false, on, off), false)
	H.eq(Core.isNight((on + off) / 2, true, on, off), true)
	-- balayage 0 -> 1 -> 0 : exactement deux bascules
	local state, flips = false, 0
	for i = 0, 100 do
		local s = Core.isNight(i / 100, state, on, off)
		if s ~= state then
			flips += 1
		end
		state = s
	end
	for i = 100, 0, -1 do
		local s = Core.isNight(i / 100, state, on, off)
		if s ~= state then
			flips += 1
		end
		state = s
	end
	H.eq(flips, 2, "bascules")
	-- bruit autour du seuil bas/haut : aucune bascule tant qu'on reste dans la bande
	state = true
	for i = 1, 200 do
		state = Core.isNight(off + (on - off) * ((i % 7) / 7) + 1e-9, state, on, off)
		H.eq(state, true)
	end
	H.eq(Core.isNight(NAN, true, on, off), false, "NaN = niveau 0 = jour")
	H.eq(Core.isNight(-5, true, on, off), false)
	H.eq(Core.isNight(nil, false, on, off), false)
end)
H.test("isNight : un niveau infini ou énorme (>1) compte comme nuit, pas comme jour", function()
	H.eq(Core.isNight(INF, false, 0.55, 0.45), true)
	H.eq(Core.isNight(3, false, 0.55, 0.45), true)
end)
H.test("isNight : seuils invalides (NaN) conservent l'état précédent sans erreur", function()
	H.eq(Core.isNight(0.5, true, NAN, NAN), true)
	H.eq(Core.isNight(0.5, false, NAN, NAN), false)
end)

-- Météo vivante : trous restants de ambience_weather.luau ----------------------------------------------------------------------
local Sounds = require("../src/ReplicatedStorage/Config/Sounds")

local function deep(t)
	if type(t) ~= "table" then
		return t
	end
	local o = {}
	for k, v in t do
		o[k] = deep(v)
	end
	return o
end
local function nearly(a, b, eps, msg)
	H.ok(math.abs(a - b) <= eps, (msg or "") .. " : " .. tostring(a) .. " ~ " .. tostring(b))
end

H.test("validate : toute valeur numérique des sections météo mise à NaN / +inf / -inf / énorme est refusée", function()
	local sections = { "Weather", "Wind", "Interior", "LowFog", "Sparkle", "Frost", "Aurora", "Audio" }
	local missed = {}
	local function walk(node, path, name)
		for k, v in node do
			if type(v) == "number" then
				for _, bad in { NAN, INF, -INF, 1e300 } do
					local c = deep(Config)
					local cur = c
					for _, step in path do
						cur = cur[step]
					end
					cur[k] = bad
					local ok, res = pcall(Core.validate, c)
					if ok and #res == 0 then
						table.insert(missed, name .. "." .. tostring(k) .. "=" .. tostring(bad))
					end
				end
			elseif type(v) == "table" then
				local p2 = table.clone(path)
				table.insert(p2, k)
				walk(v, p2, name .. "." .. tostring(k))
			end
		end
	end
	for _, sec in sections do
		walk(Config[sec], { sec }, sec)
	end
	H.eq(#missed, 0, "non refusées : " .. table.concat(missed, ", "))
end)

H.test("validate : champs météo des profils qualité (frost, weatherHz, soundLayers, lowFog) NaN / inf / mauvais type refusés", function()
	for q = 1, 4 do
		for _, field in { "frost", "sparkle", "aurora", "weatherHz", "soundLayers", "lowFog" } do
			for _, bad in { NAN, INF, -INF, "x", {} } do
				local c = deep(Config)
				c.QualityProfiles[q][field] = bad
				local ok, res = pcall(Core.validate, c)
				H.ok(ok and #res > 0, "profil " .. q .. "." .. field .. " = " .. tostring(bad) .. " accepté ou erreur levée")
			end
			local c = deep(Config)
			c.QualityProfiles[q][field] = nil
			local ok, res = pcall(Core.validate, c)
			H.ok(ok and #res > 0, "profil " .. q .. "." .. field .. " absent accepté")
		end
	end
end)

H.test("validate : sections météo absentes ou ambiance sans profil signalées sans lever d'erreur", function()
	for _, sec in { "Weather", "Wind", "Interior", "LowFog", "Sparkle", "Frost", "Aurora", "Audio" } do
		local c = deep(Config)
		c[sec] = nil
		local ok, res = pcall(Core.validate, c)
		H.ok(ok and #res > 0, sec .. " absent : " .. tostring(res))
	end
	for _, id in IDS do
		local c = deep(Config)
		c.Weather.Profiles[id] = nil
		c.Audio.Weights[id] = nil
		local ok, res = pcall(Core.validate, c)
		H.ok(ok and #res > 0, id .. " sans profil météo/audio")
	end
end)

H.test("sons : toutes les couches du Config pointent une clé de Config/Sounds avec id entier > 0 et vol 0..1", function()
	for name, layer in Config.Audio.Layers do
		local id = Core.soundId(Sounds, layer.key)
		H.ok(id, "couche " .. name .. " : clé " .. layer.key .. " sans id utilisable")
		local vol = Sounds[layer.key].vol
		H.ok(type(vol) == "number" and vol > 0 and vol <= 1, "vol " .. layer.key)
	end
	for _, name in { "montagne", "nuit", "ventLeger", "ventFort" } do
		H.ok(Config.Audio.Layers[name], "couche manquante " .. name)
	end
end)

H.known("session-ambiance", "validate devrait refuser deux couches audio sur la même clé de son (volume écrasé)", function()
	local c = deep(Config)
	c.Audio.Layers.ventFort.key = c.Audio.Layers.ventLeger.key
	local ok, res = pcall(Core.validate, c)
	H.ok(ok and #res > 0, "clé dupliquée acceptée par validate")
end)

H.known("session-ambiance", "validate devrait refuser une couche audio dont le nom n'a aucun poids dans mixSounds (couche muette)", function()
	local c = deep(Config)
	c.Audio.Layers.pluie = { key = "vent_fort_loop" }
	local ok, res = pcall(Core.validate, c)
	H.ok(ok and #res > 0, "couche inconnue acceptée")
end)

H.test("mixSounds : id inconnu = poids par défaut, maxLayers fractionnaire / négatif / NaN, poids hostiles bornés", function()
	local w = { windIntensity = 0.6 }
	local a = Core.mixSounds(Config, Sounds, "inconnue", w, 0, 4)
	local b = Core.mixSounds(Config, Sounds, Config.Default, w, 0, 4)
	for k, v in b.volumes do
		nearly(a.volumes[k], v, 1e-12, k)
	end
	local audible = 0
	for _, v in Core.mixSounds(Config, Sounds, "snowfall", w, 0, 2.9).volumes do
		if v > 0 then
			audible += 1
		end
	end
	H.ok(audible <= 2, "2.9 couches = 2 au plus : " .. audible)
	for _, ml in { -5, 0 } do
		for _, v in Core.mixSounds(Config, Sounds, "snowfall", w, 0, ml).volumes do
			H.eq(v, 0, "maxLayers " .. tostring(ml))
		end
	end
	for _, ml in { NAN, "x" } do
		local n = 0
		for _, v in Core.mixSounds(Config, Sounds, "snowfall", w, 0, ml).volumes do
			H.ok(v == v and v >= 0 and v <= 1)
			if v > 0 then
				n += 1
			end
		end
		H.ok(n <= 1, "maxLayers invalide : repli sur 1 couche")
	end
	local hostile = deep(Config)
	hostile.Audio.Weights.snowfall = { montagne = 50, nuit = -3, wind = 9 }
	for _, v in Core.mixSounds(hostile, Sounds, "snowfall", { windIntensity = 1 }, 0, 4).volumes do
		H.ok(v >= 0 and v <= 1, "volume hors 0..1 avec poids hostiles : " .. v)
	end
	for _, v in Core.mixSounds(Config, Sounds, "snowfall", nil, nil, 4).volumes do
		H.ok(v == v and v >= 0 and v <= 1)
	end
end)

H.test("mixSounds : volume du catalogue absent / NaN / négatif / > 1 borné, id flottant ou infini = silence", function()
	local cat = {
		ambiance_montagne_loop = { id = 5 },
		ambiance_nuit_loop = { id = 6, vol = NAN },
		vent_leger_loop = { id = 7, vol = -2 },
		vent_fort_loop = { id = 8, vol = 40 },
	}
	for _, v in Core.mixSounds(Config, cat, "snowfall", { windIntensity = 1 }, 0, 4).volumes do
		H.ok(v >= 0 and v <= 1 and v == v)
	end
	for _, id in { 1.5, INF, -INF, NAN, -3, "9" } do
		H.eq(Core.soundId({ k = { id = id } }, "k"), nil, "id " .. tostring(id))
	end
	H.eq(Core.soundId({ k = { id = 9 } }, "k"), 9)
	H.eq(Core.soundId({ k = 9 }, "k"), nil)
	H.eq(Core.soundId(nil, "k"), nil)
	H.eq(Core.soundId({}, 5), nil)
end)

H.test("mixSounds : transitions de vent continues et vent léger éteint à vent plein", function()
	local prev: any = nil
	for i = 0, 100 do
		local m = Core.mixSounds(Config, Sounds, "snowfall", { windIntensity = i / 100 }, 0, 4)
		local light, strong = m.volumes.vent_leger_loop, m.volumes.vent_fort_loop
		if prev then
			H.ok(math.abs(light - prev[1]) <= 0.08 and math.abs(strong - prev[2]) <= 0.08, "saut de volume au vent " .. i / 100)
		end
		prev = { light, strong }
	end
	local calm = Core.mixSounds(Config, Sounds, "snowfall", { windIntensity = 0 }, 0, 4)
	H.eq(calm.volumes.vent_leger_loop, 0)
	H.eq(calm.volumes.vent_fort_loop, 0)
	local gale = Core.mixSounds(Config, Sounds, "snowfall", { windIntensity = 1 }, 0, 4)
	H.eq(gale.volumes.vent_leger_loop, 0, "vent léger éteint à vent plein")
	H.ok(gale.volumes.vent_fort_loop > 0)
end)

H.test("weatherAt : direction du vent dans [0, 360] même pour t négatif, éclaircie continue aux bords de fenêtre", function()
	for _, id in IDS do
		for _, t in { -1e9, -12345.5, -0.0001, 0, 1e9 } do
			local w = Core.weatherAt(Config, id, t)
			H.ok(w.windDirection >= 0 and w.windDirection <= 360, id .. " direction " .. w.windDirection)
		end
		local prof = Config.Weather.Profiles[id].clearing
		if prof.durationSeconds > 0 then
			for _, edge in { 0, prof.durationSeconds } do
				local base = -prof.offsetSeconds + prof.periodSeconds * 3 + edge
				local a = Core.weatherAt(Config, id, base - 0.01).clearing
				local b = Core.weatherAt(Config, id, base + 0.01).clearing
				H.ok(math.abs(a - b) < 0.01, id .. " saut d'éclaircie au bord " .. edge)
			end
			local mid = -prof.offsetSeconds + prof.periodSeconds * 3 + prof.durationSeconds / 2
			H.ok(Core.weatherAt(Config, id, mid).clearing > 0.5, id .. " éclaircie atteint un maximum")
		end
	end
end)

H.test("weatherAt : éclaircie couvrant toute la période, rampe plus longue que la durée, amplitude de neige 1 : bornes tenues", function()
	local c = deep(Config)
	local cl = c.Weather.Profiles.snowfall.clearing
	cl.durationSeconds, cl.rampSeconds, cl.depth, cl.cloudDepth = cl.periodSeconds, 3600, 1, 1
	c.Weather.Profiles.snowfall.snow.amplitude = 1
	H.eq(#Core.validate(c), 0, table.concat(Core.validate(c), ";"))
	for t = 0, 3 * cl.periodSeconds, 7 do
		local w = Core.weatherAt(c, "snowfall", t)
		for _, k in { "snowFactor", "cloudFactor", "clearing", "windIntensity" } do
			H.ok(w[k] == w[k] and w[k] >= 0 and w[k] <= 1, k .. " hors 0..1 à t=" .. t)
		end
	end
end)

H.test("weatherAt : ambienceId inattendu (nombre, chaîne vide, __index, nil) retombe sur l'ambiance par défaut", function()
	local ref = Core.weatherAt(Config, Config.Default, 777)
	for _, id in { 5, "", "__index" } do
		H.eq(Core.weatherAt(Config, id :: any, 777).windIntensity, ref.windIntensity, tostring(id))
	end
	H.eq(Core.weatherAt(Config, nil, 777).windIntensity, ref.windIntensity)
end)

H.test("smoothWeather : arc 359 -> 1 par le court chemin, cible intacte, clé absente initialisée, dt énorme = cible, dt infini sans NaN", function()
	local target = Core.weatherAt(Config, "snowfall", 100)
	target.windDirection = 1
	local snapshot = deep(target)
	local cur = { windDirection = 359, snowFactor = 0, windIntensity = 0 }
	Core.smoothWeather(cur, target, 1, 6)
	H.ok(cur.windDirection > 359 or cur.windDirection < 1, "traverse 0 : " .. cur.windDirection)
	for k, v in snapshot do
		H.eq(target[k], v, "cible modifiée " .. k)
	end
	H.eq(cur.fogFactor, target.fogFactor, "clé absente = cible")
	Core.smoothWeather(cur, target, 1e9, 6)
	nearly(cur.snowFactor, target.snowFactor, 1e-9)
	nearly(cur.windDirection, 1, 1e-6)
	local copy = Core.smoothWeather(nil, target, 1, 6)
	H.ok(copy ~= target and copy.windDirection == target.windDirection, "copie indépendante")
	local still = { snowFactor = 0.2 }
	Core.smoothWeather(still, { snowFactor = 1 }, INF, 6)
	H.ok(still.snowFactor == still.snowFactor, "NaN avec dt infini")
end)

H.test("interiorUpdate : confirm NaN / inf / 0 / négatif / fractionnaire, lectures alternées sans bascule", function()
	for _, confirm in { NAN, INF, 0, -4, "x" } do
		local s = { covered = false, streak = 0 }
		Core.interiorUpdate(s, true, confirm)
		H.eq(s.covered, true, "confirm " .. tostring(confirm) .. " : repli sur 1 lecture")
	end
	local frac = { covered = false, streak = 0 }
	Core.interiorUpdate(frac, true, 2.5)
	Core.interiorUpdate(frac, true, 2.5)
	H.eq(frac.covered, false, "2.5 : pas encore")
	Core.interiorUpdate(frac, true, 2.5)
	H.eq(frac.covered, true, "2.5 : 3 lectures")
	local alt = { covered = false, streak = 0 }
	for i = 1, 200 do
		Core.interiorUpdate(alt, i % 2 == 1, 2)
	end
	H.eq(alt.covered, false, "lectures alternées : jamais de bascule")
end)

H.test("interiorCovered : distances limites, tag étend à RayLength, RoofDistance > RayLength borné", function()
	local I = Config.Interior
	H.eq(Core.interiorCovered(Config, 0, false), true)
	H.eq(Core.interiorCovered(Config, I.RoofDistance, false), true)
	H.eq(Core.interiorCovered(Config, I.RoofDistance + 1e-6, false), false)
	H.eq(Core.interiorCovered(Config, I.RoofDistance + 1e-6, true), true)
	H.eq(Core.interiorCovered(Config, I.RayLength + 1e-6, true), false)
	H.eq(Core.interiorCovered(Config, -1, true), false)
	H.eq(Core.interiorCovered(Config, INF, true), false)
	H.eq(Core.interiorCovered(Config, nil, true), false)
	H.eq(Core.interiorCovered(Config, NAN, true), false)
	local odd = deep(Config)
	odd.Interior.RoofDistance = 500
	H.eq(Core.interiorCovered(odd, I.RayLength + 1, false), false, "RoofDistance borné par RayLength")
end)

H.test("givre : visible seulement en tempête (snowfall), nul par beau temps, 4 qualités, 2 h simulées ; profil.frost faux au niveau 1", function()
	for _, id in IDS do
		for q = 1, 4 do
			local st = Core.resolve(Config, id, q, false, 1)
			local top = 0
			for t = 0, 7200, 5 do
				local w = Core.weatherAt(Config, id, t)
				local f = Core.applyWeather(Config, st, w, { interior = 0, mist = 0 }, t)
				local lv = Core.frostLevel(Config, f.snow.rate, st.limits.snowMaxParticles / Config.Snow.LifetimeMax, w.windIntensity, 0)
				H.ok(lv >= 0 and lv <= 1 and lv == lv, "niveau hors 0..1")
				top = math.max(top, lv)
			end
			if id == "snowfall" then
				H.ok(top > 0.3, "tempête : givre visible (" .. top .. ") qualité " .. q)
			elseif id ~= "fog" then
				H.eq(top, 0, id .. " qualité " .. q .. " : givre sans neige")
			end
			H.eq(st.limits.frost, q >= 2, "profil " .. q .. ".frost")
		end
	end
end)

H.test("frostLevel : intérieur total = 0, entrées hostiles bornées, plafond < 1 ramené à 1", function()
	for _, bad in { NAN, -5, INF, -INF, 1e300 } do
		local v = Core.frostLevel(Config, bad, bad, bad, bad)
		H.ok(v == v and v >= 0 and v <= 1, "frostLevel(" .. tostring(bad) .. ") = " .. tostring(v))
	end
	H.eq(Core.frostLevel(Config, 1e9, 100, 1, 1), 0)
	H.eq(Core.frostLevel(Config, 1e9, 100, 1, 0), 1)
	H.ok(Core.frostLevel(Config, 5, 0.001, 1, 0) <= 1)
end)

H.test("sparkleLevel / sunElevationDeg : minuit, 24 h, négatif, NaN, nuit, couverture et neige", function()
	nearly(Core.sunElevationDeg(12), 90, 1e-9)
	nearly(Core.sunElevationDeg(6), 0, 1e-9)
	nearly(Core.sunElevationDeg(0), Core.sunElevationDeg(24), 1e-9)
	nearly(Core.sunElevationDeg(-6), Core.sunElevationDeg(18), 1e-9)
	for _, c in { NAN, INF, -INF, 1e12, -1e12 } do
		local e = Core.sunElevationDeg(c)
		H.ok(e == e and e >= -90 and e <= 90, "élévation " .. tostring(c))
	end
	for _, c in { 0, 3, 5.99, 20, 23.99 } do
		H.eq(Core.sparkleLevel(Config, c, 0, 0, true), 0, "nuit ou horizon " .. c)
	end
	H.ok(Core.sparkleLevel(Config, 12, 0, 0, true) > 0.99)
	H.eq(Core.sparkleLevel(Config, 12, 1, 0, true), 0)
	H.eq(Core.sparkleLevel(Config, 12, 0, Config.Sparkle.SnowCutoff, true), 0)
	H.eq(Core.sparkleLevel(Config, 12, 0, -50, true), 1, "débit négatif = pas de neige")
	H.eq(Core.sparkleLevel(Config, 12, NAN, NAN, true), 0, "couverture inconnue = nuageux")
end)

H.test("auroraColor : canaux 0..255 finis pour t extrême, périodique, extrémités = ColorA / ColorB", function()
	for _, t in { 0, -1e12, 1e12, NAN, INF, 12345.678 } do
		for _, ch in Core.auroraColor(Config, t) do
			H.ok(ch == ch and ch >= 0 and ch <= 255, "canal " .. tostring(ch) .. " t=" .. tostring(t))
		end
	end
	local P = Config.Aurora.PeriodSeconds
	local a, b = Core.auroraColor(Config, 3), Core.auroraColor(Config, 3 + P)
	for i = 1, 3 do
		nearly(a[i], b[i], 1e-6, "période")
	end
	local lo, hi = Core.auroraColor(Config, -P / 4), Core.auroraColor(Config, P / 4)
	for i = 1, 3 do
		nearly(lo[i], Config.Aurora.ColorA[i], 1e-6)
		nearly(hi[i], Config.Aurora.ColorB[i], 1e-6)
	end
end)

H.test("applyWeather : météo / environnement hostiles (NaN, hors plage, vides) : bornes d'atmosphère, nuages, neige, Decay", function()
	for _, id in IDS do
		for q = 1, 4 do
			local st = Core.resolve(Config, id, q, false, 1)
			for _, w in
				{
					{ snowFactor = NAN, cloudFactor = NAN, fogFactor = NAN, windIntensity = NAN },
					{ snowFactor = 9, cloudFactor = -9, fogFactor = 99, windIntensity = 9 },
					{ snowFactor = -INF, cloudFactor = INF, fogFactor = -INF, windIntensity = INF },
					{},
				}
			do
				for _, env in { { interior = NAN, mist = NAN }, { interior = 9, mist = 9 }, { interior = -9, mist = -9 }, {} } do
					local out = Core.applyWeather(Config, st, w, env, NAN)
					H.ok(out.atmosphere.Density >= Config.Bounds.Density[1] and out.atmosphere.Density <= Config.Bounds.Density[2], "Density")
					H.ok(out.atmosphere.Haze >= Config.Bounds.Haze[1] and out.atmosphere.Haze <= Config.Bounds.Haze[2], "Haze")
					H.ok(out.clouds.Cover >= 0 and out.clouds.Cover <= 1 and out.clouds.Cover == out.clouds.Cover, "Cover")
					H.ok(out.snow.rate >= 0 and out.snow.rate <= st.limits.snowMaxParticles / Config.Snow.LifetimeMax + 1, "rate")
					H.ok(out.sparkle >= 0 and out.sparkle <= 1 and out.sparkle == out.sparkle, "sparkle")
					for _, ch in out.atmosphere.Decay do
						H.ok(ch == ch and ch >= 0 and ch <= 255, "Decay")
					end
				end
			end
			if id ~= "night" or not st.limits.aurora then
				local out = Core.applyWeather(Config, st, { snowFactor = 1, cloudFactor = 1, fogFactor = 1 }, {}, 10)
				for i = 1, 3 do
					H.eq(out.atmosphere.Decay[i], st.atmosphere.Decay[i], id .. " q" .. q .. " Decay inchangé")
				end
			end
		end
	end
end)

H.test("profils qualité 1..4 : weatherHz, soundLayers, lowFog cohérents, fonctions activées jamais coupées en montant", function()
	local layers = 0
	for _ in Config.Audio.Layers do
		layers += 1
	end
	local last = nil
	for q = 1, 4 do
		local p = Config.QualityProfiles[q]
		H.ok(p.weatherHz <= 4 and p.weatherHz >= 0.5, "weatherHz " .. q)
		H.ok(p.soundLayers >= 1 and p.soundLayers <= layers, "soundLayers " .. q)
		H.ok(p.lowFog >= 0 and p.lowFog <= 1)
		if last then
			H.ok(p.weatherHz >= last.weatherHz and p.soundLayers >= last.soundLayers and p.lowFog >= last.lowFog, "décroissance entre " .. (q - 1) .. " et " .. q)
			for _, f in { "frost", "sparkle", "aurora" } do
				H.ok(p[f] or not last[f], f .. " activé puis coupé à la qualité supérieure")
			end
		end
		last = p
	end
	H.eq(Config.QualityProfiles[1].frost, false)
	H.eq(Config.QualityProfiles[1].sparkle, false)
	H.eq(Config.QualityProfiles[2].sparkle, false, "pas de Bloom à la qualité 2")
end)

H.test("contrôleur : le givre est coupé par « réduire les effets » et par le réglage weather_frost (lecture du source)", function()
	local fs = require("@lune/fs")
	local src = fs.readFile("src/StarterPlayer/StarterPlayerScripts/Ambience/AmbienceController.client.luau")
	H.ok(string.find(src, 'Ski_ReduceEffects") ~= true', 1, true), "givre non coupé par réduire les effets")
	H.ok(string.find(src, 'Ski_WeatherFrost") ~= false', 1, true), "réglage weather_frost non lu")
	H.ok(string.find(src, "profile.frost and", 1, true), "profil qualité ignoré")
end)

H.finish("ambience_qa")
