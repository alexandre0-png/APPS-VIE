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

H.finish("ambience_qa")
