-- Ressenti de la glisse : cibles chiffrées du banc de ressenti (tools/lib/feel_bench), une règle par cible mesurable,
-- avec marges. Les cibles et leur justification sont dans docs/RESSENTI_GLISSE.md (« Lot 1 : banc et réglage »).
-- Vérifie aussi : déterminisme du banc, aucune aide plus rapide que « sans aide », 100 % de descentes terminées pour
-- chaque pilote type sur les pistes de son niveau, aucun NaN. Tout est SIMULÉ sous Lune (pas de Studio).
local H = require("./lib/harness")
local FB = require("../tools/lib/feel_bench")
local Config = require("../src/ReplicatedStorage/Modules/Glisse/GlisseConfig")
local Physics = require("../src/ReplicatedStorage/Modules/Glisse/GlissePhysics")
local Terrain = require("./lib/Terrain")

local cfg = FB.config("actuel")
local origine = FB.config("origine")
local DISC = FB.DISCIPLINES

local function within(x: number?, lo: number, hi: number, what: string)
	H.ok(x ~= nil and x == x and x >= lo and x <= hi, ("%s : %s hors de [%s ; %s]"):format(what, tostring(x), tostring(lo), tostring(hi)))
end

-- 1. Configuration des aides ------------------------------------------------------------------------------------------
H.test("aide : trois niveaux explicites (off / light / strong) avec les mêmes clés", function()
	local by = Config.assist.byLevel
	for _, level in { "off", "light", "strong" } do
		H.ok(type(by[level]) == "table", "niveau absent : " .. level)
	end
	for key in by.strong do
		H.ok(by.light[key] ~= nil, "clé absente du niveau light : " .. key)
		if key ~= "speedCap" then
			H.ok(by.off[key] ~= nil, "clé absente du niveau off : " .. key)
		end
	end
end)

H.test("aide : « off » est neutre et les invariants lus par le serveur sont inchangés", function()
	local off = Config.assist.byLevel.off
	H.eq(off.turnRateMult, 1, "turnRateMult off")
	H.eq(off.steerRampMult, 1, "steerRampMult off")
	H.eq(off.stabilityRecoverMult, 1, "stabilityRecoverMult off")
	H.eq(off.crashThresholdMult, 1, "crashThresholdMult off")
	H.eq(off.airAutoAlign, 0, "airAutoAlign off")
	H.eq(off.carveHelp, 0, "carveHelp off")
	-- plafond et alignement du salto : mêmes valeurs en haut de table (lues par les validateurs) et par niveau
	H.eq(Config.assist.byLevel.strong.speedCap, Config.assist.speedCap, "plafond aide forte")
	H.eq(Config.assist.byLevel.light.speedCap, Config.assist.speedCap, "plafond aide légère")
	H.eq(Config.assist.byLevel.strong.airFlipAlign, Config.assist.airFlipAlign, "airFlipAlign aide forte")
	-- invariants de validation serveur : identiques à l'instantané d'origine
	for _, key in { "gravity", "maxSpeed" } do
		H.eq(cfg.world[key], origine.world[key], "world." .. key)
	end
	for _, d in DISC do
		for _, key in { "jumpMin", "jumpMax", "airSpinRate", "airFlipRate", "airYawRate" } do
			H.eq(cfg.disciplines[d][key], origine.disciplines[d][key], d .. "." .. key)
		end
	end
	H.eq(Config.assist.speedCap, origine.assist.speedCap, "assist.speedCap")
	H.eq(Config.assist.airFlipAlign, origine.assist.airFlipAlign, "assist.airFlipAlign")
end)

H.test("aide : aucun paramètre d'aide n'augmente la vitesse ni l'autorité de virage", function()
	for _, level in { "light", "strong" } do
		local p = Config.assist.byLevel[level]
		H.ok(p.turnRateMult <= 1, level .. " : turnRateMult > 1")
		H.ok(p.steerRampMult <= 1, level .. " : steerRampMult > 1")
		H.ok(p.carveHelp <= 0, level .. " : carveHelp donne un avantage de vitesse en carving")
		H.ok(p.speedCap <= Config.world.maxSpeed, level .. " : plafond au-dessus du maximum")
	end
	H.ok(Config.assist.byLevel.strong.turnRateMult <= Config.assist.byLevel.light.turnRateMult, "aide forte plus vive que la légère")
	-- interpolation : niveau intermédiaire entre deux niveaux nommés
	local mid = Physics.assistValue(Config, (Config.assist.levels.light + Config.assist.levels.strong) / 2, "turnRateMult", 1)
	within(mid, Config.assist.byLevel.strong.turnRateMult, Config.assist.byLevel.light.turnRateMult, "interpolation light-strong")
end)

-- 2. Accélération ------------------------------------------------------------------------------------------------------
local schuss = {}
for _, d in DISC do
	schuss[d] = {}
	for _, deg in { 8, 12, 18, 25 } do
		schuss[d][deg] = FB.schuss(cfg, d, deg)
	end
end

H.test("accélération : 30 studs/s atteints vite sur pente douce (8°)", function()
	within(schuss.ski[8].t30, 0.8, 2.0, "ski t30 à 8°")
	within(schuss.snowboard[8].t30, 0.8, 2.7, "snowboard t30 à 8°")
end)

H.test("accélération : 60 % de la vitesse max en 4 à 6 s sur pente moyenne (12°), 2 à 4 s à 18° (ski)", function()
	within(schuss.ski[12].t75, 3.5, 6.0, "ski t60% à 12°")
	within(schuss.ski[18].t75, 2.0, 4.0, "ski t60% à 18°")
	within(schuss.snowboard[18].t75, 2.5, 5.0, "snowboard t60% à 18°")
end)

H.test("accélération : la recherche de vitesse compte (≥ 30 % de vitesse en plus à 12°), le ski reste devant", function()
	for _, d in DISC do
		local stand = FB.schuss(cfg, d, 12, { tuck = 0 })
		H.ok(schuss[d][12].vEnd >= 1.3 * stand.vEnd, ("%s : %.0f contre %.0f debout"):format(d, schuss[d][12].vEnd, stand.vEnd))
		within(stand.vEnd, 45, 62, d .. " debout à 12°")
	end
	H.ok(schuss.ski[12].vEnd > schuss.snowboard[12].vEnd, "le ski doit rester le plus rapide en ligne droite")
	within(schuss.ski[12].vEnd, 85, 110, "ski en recherche de vitesse à 12° (20 s)")
end)

H.test("accélération : plafond absolu jamais dépassé", function()
	for _, d in DISC do
		for _, deg in { 25, 32, 45 } do
			local r = FB.schuss(cfg, d, deg)
			for _, p in r.series do
				H.ok(p[2] <= Config.world.maxSpeed, ("%s %d° : %.6f"):format(d, deg, p[2]))
			end
		end
	end
end)

-- 3. Virage ------------------------------------------------------------------------------------------------------------
H.test("virage : accélération latérale de jeu d'arcade lisible (120 à 180 studs/s²), pas de virage sur place", function()
	for _, d in DISC do
		local r = FB.turnRadius(cfg, d, 80, 1)
		within(r.latAccel, 120, 180, d .. " accélération latérale à 80")
		within(FB.turnRadius(cfg, d, 20, 1).radius, 6, 14, d .. " rayon à 20 studs/s")
		within(FB.turnRadius(cfg, d, 60, 1).radius, 18, 35, d .. " rayon à 60 studs/s")
		-- demi-braquage : rayon nettement plus grand (commande progressive)
		H.ok(FB.turnRadius(cfg, d, 60, 0.5).radius > 1.5 * FB.turnRadius(cfg, d, 60, 1).radius, d .. " : demi-braquage trop proche du plein")
	end
end)

H.test("virage : à la vitesse de croisière, le rayon tient dans le rayon mini de chaque piste (≤ 60 %)", function()
	local cruise = { green = 45, blue = 55, red = 60, black = 60, freeride = 60, snowpark = 55 }
	for _, t in FB.openTracks() do
		local env = FB.env(t)
		for _, d in DISC do
			local r = FB.turnRadius(cfg, d, cruise[t.difficulty], 1).radius
			H.ok(r <= 0.6 * env.minRadius, ("%s %s : rayon %.0f pour un rayon mini de %.0f"):format(t.id, d, r, env.minRadius))
		end
	end
end)

-- 4. Réponse du braquage -----------------------------------------------------------------------------------------------
H.test("braquage clavier : réponse franche (50 % du lacet ≤ 0,2 s, 10° de cap ≤ 0,3 s) sans être instantanée", function()
	for _, d in DISC do
		local r = FB.steerResponse(cfg, d, "keyboard", 40)
		within(r.t50, 0.08, 0.2, d .. " t50")
		within(r.t90, 0.15, 0.35, d .. " t90")
		within(r.t10deg, 0.1, 0.3, d .. " 10°")
		within(r.reversal.t0, 0.1, 0.25, d .. " inversion (lacet nul)")
		-- la planche change de carre plus lentement (voulu : caractère de la discipline)
		within(r.reversal.t90, 0.25, if d == "ski" then 0.55 else 0.7, d .. " inversion (90 % opposé)")
		local o = FB.steerResponse(origine, d, "keyboard", 40)
		H.ok(r.t50 < o.t50, d .. " : pas plus vif qu'à l'origine")
	end
end)

H.test("braquage manette / tactile : quasi direct (50 % ≤ 0,12 s), pivot maximal borné", function()
	for _, d in DISC do
		for _, dev in { "gamepad", "touch" } do
			local r = FB.steerResponse(cfg, d, dev, 40)
			within(r.t50, 0.02, 0.12, d .. " " .. dev .. " t50")
			within(r.steady, 1.8, 3.0, d .. " " .. dev .. " pivot établi")
		end
	end
end)

H.test("braquage : l'aide adoucit (jamais plus vive que sans aide), l'aide au virage tactile ne ralentit pas la réponse de plus de 0,1 s", function()
	for _, d in DISC do
		local off = FB.steerResponse(cfg, d, "keyboard", 40)
		local light = FB.steerResponse(cfg, d, "keyboard", 40, { assist = "light" })
		local strong = FB.steerResponse(cfg, d, "keyboard", 40, { assist = "strong" })
		H.ok(light.steady <= off.steady + 1e-6 and strong.steady <= light.steady + 1e-6, d .. " : pivot plus fort avec aide")
		H.ok(light.t10deg >= off.t10deg and strong.t10deg >= light.t10deg, d .. " : aide plus vive que sans aide")
		H.ok(strong.t10deg <= 0.4, d .. " : aide forte trop molle (" .. tostring(strong.t10deg) .. ")")
		local touch = FB.steerResponse(cfg, d, "touch", 40)
		local helped = FB.steerResponse(cfg, d, "touch", 40, { turnAssist = true })
		H.ok(helped.t50 <= touch.t50 + 0.1, d .. " : aide au virage trop lente")
	end
end)

-- 5. Freinage ----------------------------------------------------------------------------------------------------------
H.test("freinage : arrêt complet sur piste damée jusqu'à 20° de pente, distances lisibles", function()
	for _, d in DISC do
		local a = FB.stop(cfg, d, 60, 10, "damee")
		H.ok(a.stopped and not a.crashed, d .. " : pas d'arrêt depuis 60 à 10°")
		within(a.time, 0.7, 1.6, d .. " temps d'arrêt 60 -> 0 à 10°")
		within(a.distance, 25, 50, d .. " distance d'arrêt 60 -> 0 à 10°")
		for _, v in { 30, 60, 90, 120 } do
			local b = FB.stop(cfg, d, v, 20, "damee")
			H.ok(b.stopped and not b.crashed, ("%s : pas d'arrêt depuis %d à 20° (mini %.1f)"):format(d, v, b.minSpeed))
		end
		within(FB.stop(cfg, d, 30, 20, "damee").time, 0.4, 1.5, d .. " arrêt 30 -> 0 à 20°")
		within(FB.stop(cfg, d, 120, 10, "damee").distance, 70, 140, d .. " distance d'arrêt depuis 120 à 10°")
	end
end)

H.test("freinage : la glace allonge l'arrêt, le snowboard s'arrête plus court que le ski", function()
	for _, d in DISC do
		local dry = FB.stop(cfg, d, 60, 10, "damee")
		local ice = FB.stop(cfg, d, 60, 10, "glacee")
		H.ok(ice.stopped, d .. " : pas d'arrêt sur glace à 10°")
		H.ok(ice.distance > 1.5 * dry.distance, d .. " : la glace ne se sent pas")
	end
	H.ok(FB.stop(cfg, "snowboard", 60, 10, "damee").distance < FB.stop(cfg, "ski", 60, 10, "damee").distance, "snowboard plus long que le ski")
end)

H.test("freinage : l'arrêt tenu n'agit qu'au frein franc et à basse vitesse (pas de frein fantôme)", function()
	for _, d in DISC do
		-- sans frein : la glisse repart de l'arrêt sur 8° exactement comme à l'origine jusqu'à 30 studs/s
		local now, before = FB.schuss(cfg, d, 8, { tuck = 0, duration = 4 }), FB.schuss(origine, d, 8, { tuck = 0, duration = 4 })
		if d == "ski" then
			H.ok(math.abs(now.vEnd - before.vEnd) < 1e-6, "ski debout : vitesse changée sans frein")
		end
		H.ok(now.vEnd > 20, d .. " : ne repart pas")
	end
end)

-- 6. Sauts -------------------------------------------------------------------------------------------------------------
H.test("sauts : ollie lisible (0,2 à 0,7 s de vol), flottement ≤ 1,7 fois la gravité Roblox, pas de chute", function()
	for _, d in DISC do
		local mini, full = FB.ollie(cfg, d, 0, 50, 12), FB.ollie(cfg, d, 1, 50, 12)
		within(mini.airTime, 0.15, 0.4, d .. " ollie mini")
		within(full.airTime, 0.4, 0.7, d .. " ollie chargé")
		within(full.maxHeight, 2.5, 7, d .. " hauteur ollie chargé")
		H.ok(full.floatRatio <= 1.7, d .. " : flottement " .. tostring(full.floatRatio))
		H.ok(not mini.crashed and not full.crashed, d .. " : chute à la réception d'un ollie droit")
	end
end)

-- 7. Descentes des joueurs types ---------------------------------------------------------------------------------------
local tracks = FB.openTracks()
local runs: { [string]: any } = {}
local function run(track: any, d: string, pilot: string, seed: number?): any
	local key = track.id .. "|" .. d .. "|" .. pilot .. "|" .. tostring(seed or 1)
	if not runs[key] then
		runs[key] = FB.runTrack(cfg, track, d, pilot, seed or 1)
	end
	return runs[key]
end
local function byId(id: string): any
	for _, t in tracks do
		if t.id == id then
			return t
		end
	end
	error("piste absente : " .. id)
end

H.test("descentes : chaque pilote type termine toutes les pistes de son niveau, sans NaN", function()
	local count = 0
	for _, t in tracks do
		for _, p in FB.PILOT_ORDER do
			if FB.PILOTS[p].levels[t.difficulty] then
				for _, d in DISC do
					local r = run(t, d, p)
					count += 1
					H.ok(r.finished, ("%s %s %s : non terminée (progression %.0f %%)"):format(t.id, d, p, r.progress * 100))
					H.eq(r.nan, 0, ("%s %s %s : NaN récupérés"):format(t.id, d, p))
					H.ok(r.maxSpeed <= Config.world.maxSpeed, "vitesse au-dessus du plafond")
					if FB.PILOTS[p].assist ~= "off" then
						H.ok(r.maxSpeed <= Config.assist.speedCap + 1e-3, ("%s %s %s : plafond d'aide dépassé (%.2f)"):format(t.id, d, p, r.maxSpeed))
					end
				end
			end
		end
	end
	H.ok(count > 100, "trop peu de descentes simulées : " .. count)
end)

H.test("descentes : aucune chute injuste sur les pistes vertes et bleues, ≤ 1 chute par descente ailleurs", function()
	for key, r in runs do
		local id = key:match("^([^|]+)")
		local color = byId(id).difficulty
		if color == "green" or color == "blue" then
			H.eq(r.crashCount, 0, key .. " : chute sur piste facile")
		else
			H.ok(r.crashCount <= 1, key .. " : " .. r.crashCount .. " chutes")
		end
	end
end)

H.test("descentes : le joueur moyen au clavier tient la piste (vertes, bleues, rouges : hors piste < 10 % du temps par piste)", function()
	for _, t in tracks do
		if t.difficulty == "green" or t.difficulty == "blue" or t.difficulty == "red" then
			for _, d in DISC do
				for _, p in { "moyen_off", "moyen_light", "tactile" } do
					local r = run(t, d, p)
					H.ok(r.offPiste < 0.10, ("%s %s %s : %.0f %% hors piste"):format(t.id, d, p, r.offPiste * 100))
					H.ok(r.rmsHeading < 30, ("%s %s %s : cap instable (%.0f° RMS)"):format(t.id, d, p, r.rmsHeading))
				end
			end
		end
	end
end)

H.test("descentes : le débutant (aide forte) descend sans zigzag d'arrêt (vertes : ≤ 2,2 fois le temps de l'expert)", function()
	for _, t in tracks do
		if t.difficulty == "green" then
			for _, d in DISC do
				local deb, exp = run(t, d, "debutant"), run(t, d, "expert")
				H.ok(deb.time <= 2.2 * exp.time, ("%s %s : débutant %.0f s, expert %.0f s"):format(t.id, d, deb.time, exp.time))
				H.ok(deb.time >= exp.time, ("%s %s : débutant plus rapide que l'expert"):format(t.id, d))
				H.ok(deb.offPlayable < 0.01, ("%s %s : débutant hors zone jouable"):format(t.id, d))
			end
		end
	end
end)

H.test("descentes : l'expert va vite sans rester collé au plafond (rouges : pointe 70 à 115, < 40 % du temps au plafond)", function()
	for _, t in tracks do
		if t.difficulty == "red" then
			local r = run(t, "ski", "expert")
			within(r.maxSpeed, 70, 115, t.id .. " vitesse de pointe expert")
			H.ok(r.ceilingShare < 0.4, ("%s : %.0f %% du temps au plafond"):format(t.id, r.ceilingShare * 100))
			H.ok(r.maxSpeed < Config.world.maxSpeed - 5, t.id .. " : l'expert touche le plafond absolu")
		end
	end
end)

-- 8. Équité des aides --------------------------------------------------------------------------------------------------
H.test("équité : en schuss, aucune aide ne va plus vite que « sans aide », à aucun instant", function()
	for _, d in DISC do
		for _, deg in { 8, 12, 18, 25, 32 } do
			for _, tuck in { 0, 1 } do
				local off = FB.schuss(cfg, d, deg, { assist = "off", tuck = tuck, duration = 12 })
				for _, level in { "light", "strong" } do
					local a = FB.schuss(cfg, d, deg, { assist = level, tuck = tuck, duration = 12 })
					for i, p in a.series do
						H.ok(p[2] <= off.series[i][2] + 1e-6, ("%s %d° %s : %.3f contre %.3f sans aide à t = %.1f"):format(d, deg, level, p[2], off.series[i][2], p[1]))
					end
				end
			end
		end
	end
end)

H.test("équité : à trajectoire égale en virage, une aide ne conserve pas plus de vitesse que « sans aide »", function()
	-- L'aide réduit le pivot (turnRateMult) : à braquage égal l'assisté tourne moins. On compare donc à VIRAGE égal :
	-- l'assisté braque 0,6 ; le joueur sans aide braque ce qu'il faut pour finir au même cap.
	local V = Terrain.V
	local sample = Terrain.slope(Config, 12)
	for _, d in DISC do
		local function carve(level: string, steer: number): (number, number)
			local ctx = Physics.newContext(Config, V, d, level)
			local s = Physics.newState(ctx, V.new(0, 0, 0), 0)
			local g = sample(V.new(0, 0, 0))
			s.grounded, s.normal = true, g.normal
			local dir = V.new(0, -math.tan(math.rad(12)), -1)
			s.vel = dir * (60 / dir.Magnitude)
			s.speed = 60
			for _ = 1, 90 do
				Physics.step(ctx, s, { steer = steer, tuck = 0, brake = 0, jump = false }, sample, 1 / 60)
			end
			return s.vel.Magnitude, s.yaw
		end
		for _, level in { "light", "strong" } do
			local vA, yawA = carve(level, 0.6)
			-- braquage sans aide qui donne le même cap final (dichotomie : le cap final décroît quand le braquage croît)
			local lo, hi = 0, 1
			local vOff, yawOff = 0, 0
			for _ = 1, 20 do
				local mid = (lo + hi) / 2
				vOff, yawOff = carve("off", mid)
				if math.abs(yawOff) < math.abs(yawA) then
					lo = mid
				else
					hi = mid
				end
			end
			if math.abs(yawA - yawOff) >= 0.01 then
				-- le cap final saute au seuil de carving (bonus d'accélération latérale) : aucun braquage sans aide ne donne
				-- exactement ce cap. On encadre : virage juste plus large et juste plus serré, et on garde le plus rapide.
				local vLo, yawLo = carve("off", lo)
				local vHi, yawHi = carve("off", hi)
				H.ok(math.abs(yawLo) <= math.abs(yawA) and math.abs(yawA) <= math.abs(yawHi), ("%s %s : cap non encadré (%.3f ; %.3f / %.3f rad)"):format(d, level, yawA, yawLo, yawHi))
				vOff = math.max(vLo, vHi)
			end
			-- 0,25 stud/s (0,5 %) : écart de trajectoire résiduel, pas un gain
			H.ok(vA <= vOff + 0.25, ("%s : aide %s plus rapide en virage (%.3f contre %.3f)"):format(d, level, vA, vOff))
		end
	end
end)

H.test("équité : le même pilote expert n'est jamais plus rapide avec une aide (une piste par couleur)", function()
	for _, id in { "verte_ecureuils", "bleue_meleze", "rouge_chamois", "noire_bosses" } do
		local t = byId(id)
		-- Champ de bosses : chaque envol dépend d'une fraction de stud, un tirage isolé varie de ± 1 s. On compare la moyenne de 8 descentes.
		local seeds = 1
		for _, z in t.zones do
			seeds = if z.kind == "moguls" then 8 else seeds
		end
		for _, d in DISC do
			local function mean(level: string?): number
				local sum = 0
				for seed = 1, seeds do
					sum += FB.runTrack(cfg, t, d, "expert", seed, if level then { assist = level } else nil).time
				end
				return sum / seeds
			end
			local off = mean(nil)
			for _, level in { "light", "strong" } do
				local a = mean(level)
				H.ok(a >= off - 0.25, ("%s %s : expert %.2f s avec aide %s contre %.2f s sans"):format(id, d, a, level, off))
			end
		end
	end
end)

-- 9. Banc : déterminisme et fidélité -----------------------------------------------------------------------------------
H.test("banc : déterministe (même graine, mêmes résultats ; graines différentes, résultats différents)", function()
	local t = byId("bleue_meleze")
	local a = FB.runTrack(cfg, t, "ski", "tactile", 3)
	local b = FB.runTrack(cfg, t, "ski", "tactile", 3)
	H.eq(a.time, b.time, "temps")
	H.eq(a.avgSpeed, b.avgSpeed, "vitesse moyenne")
	H.eq(a.rmsHeading, b.rmsHeading, "tenue de cap")
	H.eq(a.offPiste, b.offPiste, "hors piste")
	local c = FB.runTrack(cfg, t, "ski", "tactile", 4)
	H.ok(c.rmsHeading ~= a.rmsHeading, "la graine n'a aucun effet")
	local r1, r2 = FB.rng(42), FB.rng(42)
	for _ = 1, 100 do
		H.eq(r1.next(), r2.next(), "générateur Park-Miller")
	end
end)

H.test("banc : la grille de hauteur suit le terrain exact (écart ≤ 0,35 stud sur l'axe des pistes)", function()
	local worst = 0
	for _, id in { "verte_ecureuils", "rouge_chamois", "noire_bosses", "freeride_combe" } do
		local env = FB.env(byId(id))
		for i = 1, 40 do
			local s = env.prep.length * i / 41
			local p = env.pointAt(s)
			local exact = FB.exactHeight(p.x, p.z)
			if exact then
				worst = math.max(worst, math.abs(exact - FB.height(p.x, p.z)))
			end
		end
	end
	H.ok(worst <= 0.35, ("écart maximal %.3f stud"):format(worst))
end)

H.test("banc : la configuration d'origine est restituée (valeurs de l'instantané, aide convertie par niveau)", function()
	H.eq(origine.disciplines.ski.maxYawRate, 3.6, "maxYawRate ski d'origine")
	H.eq(origine.disciplines.ski.tuckDrag, 0.58, "tuckDrag ski d'origine")
	H.eq(origine.input.keyboardSteerRampUp, 2.6, "rampe clavier d'origine")
	H.eq(origine.disciplines.ski.brakeHoldSpeed, nil, "pas d'arrêt tenu à l'origine")
	H.ok(type(origine.assist.byLevel) == "table", "aide d'origine non convertie")
	-- à l'origine, le ski ne s'arrêtait jamais au frein sur une pente : le banc doit le reproduire
	H.ok(not FB.stop(origine, "ski", 60, 10, "damee").stopped, "défaut d'origine non reproduit")
end)

H.finish("glisse_ressenti")
