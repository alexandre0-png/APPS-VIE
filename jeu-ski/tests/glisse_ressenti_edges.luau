-- Ressenti de la glisse, cas limites du lot 1 (QA) : niveaux d'assistance (nombres intermédiaires, booléen, chaîne
-- inconnue, NaN), cohérence GlissePhysics.assistValue / rampe clavier de GlisseInput, arrêt tenu (inerte hors de son
-- domaine, tenue statique, en l'air, montée, glace, vitesse nulle, frein du menu, marche, événement snow_stop).
-- Tout est SIMULÉ sous Lune (pas de Studio).
local H = require("./lib/harness")
local Config = require("../src/ReplicatedStorage/Modules/Glisse/GlisseConfig")
local Physics = require("../src/ReplicatedStorage/Modules/Glisse/GlissePhysics")
local Input = require("../src/ReplicatedStorage/Modules/Glisse/GlisseInput")
local Rules = require("../src/ReplicatedStorage/Modules/Glisse/GlisseClientRules")
local Terrain = require("./lib/Terrain")

local V = Terrain.V
local DISC = { "ski", "snowboard" }
local DT = 1 / 60

-- Configuration identique SANS arrêt tenu (clés retirées) : référence pour prouver que l'arrêt tenu est inerte.
local function withoutHold(): any
	local cfg = table.clone(Config)
	cfg.disciplines = table.clone(Config.disciplines)
	for _, d in DISC do
		local disc = table.clone(Config.disciplines[d])
		disc.brakeHoldSpeed = nil
		disc.brakeHoldDecel = nil
		cfg.disciplines[d] = disc
	end
	return cfg
end

-- Skieur posé sur une pente plane ; v0 > 0 : lancé dans la pente ; v0 < 0 : lancé vers l'amont (cap inversé).
local function onSlope(cfg: any, d: string, deg: number, snow: string?, v0: number, assist: any): (any, any, any)
	local sample = Terrain.slope(cfg, deg, snow)
	local ctx = Physics.newContext(cfg, V, d, if assist == nil then "off" else assist)
	local g = sample(V.new(0, 0, 0))
	local s = Physics.newState(ctx, g.position, if v0 < 0 then math.pi else 0)
	s.grounded, s.normal = true, g.normal
	if v0 ~= 0 then
		local dir = V.new(0, -math.tan(math.rad(deg)), -1)
		s.vel = dir * (v0 / dir.Magnitude)
		s.speed = math.abs(v0)
	end
	return ctx, s, sample
end

-- Avance de `seconds` avec une entrée constante (ou une fonction du numéro d'image) ; compte les événements.
local function advance(ctx: any, s: any, sample: any, inp: any, seconds: number, each: ((number) -> ())?): { [string]: number }
	local counts: { [string]: number } = {}
	for i = 1, math.floor(seconds / DT + 0.5) do
		local input = if type(inp) == "function" then inp(i) else inp
		for _, e in Physics.step(ctx, s, input, sample, DT) do
			counts[e.type] = (counts[e.type] or 0) + 1
		end
		if each then
			each(i)
		end
	end
	return counts
end

local function brakeOnly(b: number): any
	return { steer = 0, tuck = 0, brake = b, jump = false }
end

-- 1. Niveaux d'assistance ----------------------------------------------------------------------------------------------
H.test("aide : niveau invalide (NaN, chaîne inconnue, nil, table) = sans aide ; true = forte ; nombres bornés", function()
	local nan = 0 / 0
	H.eq(Physics.assistLevel(Config, nan), 0, "NaN")
	H.eq(Physics.assistLevel(Config, "turbo"), 0, "chaîne inconnue")
	H.eq(Physics.assistLevel(Config, nil), 0, "nil")
	H.eq(Physics.assistLevel(Config, {}), 0, "table")
	H.eq(Physics.assistLevel(Config, false), 0, "false")
	H.eq(Physics.assistLevel(Config, true), 1, "true")
	H.eq(Physics.assistLevel(Config, -3), 0, "négatif")
	H.eq(Physics.assistLevel(Config, 1e9), 1, "énorme")
	H.eq(Physics.assistLevel(Config, math.huge), 1, "infini")
	H.eq(Physics.assistLevel(Config, "light"), Config.assist.levels.light, "light")
	-- un contexte créé avec un niveau invalide se comporte exactement comme « off »
	for _, bad in { nan, "turbo", {} } :: { any } do
		local ctx = Physics.newContext(Config, V, "ski", bad)
		local ap = Physics.assistParams(ctx)
		for key, value in Config.assist.byLevel.off do
			if ap[key] ~= nil then
				H.eq(ap[key], value, "niveau invalide, clé " .. key)
			end
		end
	end
end)

H.test("aide : assistValue rend exactement les trois niveaux nommés et interpole entre eux sans NaN ni dépassement", function()
	local lv, by = Config.assist.levels, Config.assist.byLevel
	local neutral = { stabilityRecoverMult = 1, crashThresholdMult = 1, landYawMult = 1, airAutoAlign = 0, carveHelp = 0, airFlipAlign = 0, turnRateMult = 1, steerRampMult = 1 }
	for key, n in neutral do
		H.eq(Physics.assistValue(Config, 0, key, n), by.off[key], "off." .. key)
		H.eq(Physics.assistValue(Config, lv.light, key, n), by.light[key], "light." .. key)
		H.eq(Physics.assistValue(Config, lv.strong, key, n), by.strong[key], "strong." .. key)
		local half = Physics.assistValue(Config, lv.light / 2, key, n)
		H.ok(math.abs(half - (by.off[key] + by.light[key]) / 2) < 1e-9, "mi-chemin off-light faux pour " .. key)
		-- balayage : toujours entre les extrêmes des trois niveaux, variation continue (pas de saut entre deux pas)
		local lo = math.min(by.off[key], by.light[key], by.strong[key])
		local hi = math.max(by.off[key], by.light[key], by.strong[key])
		local prev = by.off[key]
		for i = 0, 200 do
			local v = Physics.assistValue(Config, i / 200, key, n)
			H.ok(v == v and v >= lo - 1e-9 and v <= hi + 1e-9, ("%s à k = %.3f : %s hors de [%s ; %s]"):format(key, i / 200, tostring(v), tostring(lo), tostring(hi)))
			H.ok(math.abs(v - prev) <= (hi - lo) / 50 + 1e-9, ("%s : saut à k = %.3f (%s -> %s)"):format(key, i / 200, tostring(prev), tostring(v)))
			prev = v
		end
	end
	-- clé absente d'un niveau : valeur neutre
	H.eq(Physics.assistValue(Config, 1, "cle_inexistante", 7), 7, "clé absente")
end)

H.test("aide : la rampe clavier de GlisseInput suit exactement assistValue(steerRampMult) à tout niveau", function()
	local function ramp(assist: any): number
		local st = Input.new(Config)
		st.assist = assist
		Input.update(st, { right = true, source = "keyboard" }, 0.01)
		return st.keySteer / 0.01
	end
	local base = Config.input.keyboardSteerRampUp
	for i = 0, 40 do
		local k = i / 40
		local expected = base * Physics.assistValue(Config, k, "steerRampMult", 1)
		H.ok(math.abs(ramp(k) - expected) < 1e-9, ("k = %.3f : rampe %.6f, attendu %.6f"):format(k, ramp(k), expected))
	end
	H.ok(math.abs(ramp(true) - base * Config.assist.byLevel.strong.steerRampMult) < 1e-9, "true = forte")
	H.ok(math.abs(ramp(0 / 0) - base) < 1e-9, "NaN = sans aide")
	H.ok(math.abs(ramp(-5) - base) < 1e-9, "négatif = sans aide")
	H.ok(math.abs(ramp(nil) - base) < 1e-9, "nil = sans aide")
	-- chemin du client : le réglage du menu passe par assistLevel avant d'arriver dans l'état d'entrée
	for _, level in { "off", "light", "strong" } do
		local expected = base * Config.assist.byLevel[level].steerRampMult
		H.ok(math.abs(ramp(Physics.assistLevel(Config, level)) - expected) < 1e-9, "réglage " .. level)
	end
end)

H.test("aide : plafond de vitesse entier pour tout niveau > 0 (0,01 ; 0,25 ; 0,75 ; true), absent à 0 et aux niveaux invalides", function()
	local function top(assist: any): number
		local ctx, s, sample = onSlope(Config, "ski", 32, "damee", 0, assist)
		local best = 0
		advance(ctx, s, sample, { steer = 0, tuck = 1, brake = 0, jump = false }, 12, function()
			best = math.max(best, s.vel.Magnitude)
		end)
		return best
	end
	for _, a in { 0.01, 0.25, 0.75, true, "light", "strong" } :: { any } do
		local v = top(a)
		H.ok(v <= Config.assist.speedCap, ("niveau %s : %.6f au-dessus du plafond d'aide"):format(tostring(a), v))
		H.ok(v > Config.assist.speedCap - 1, ("niveau %s : plafond jamais atteint (%.2f), test sans portée"):format(tostring(a), v))
	end
	for _, a in { 0, 0 / 0, "turbo" } :: { any } do
		H.ok(top(a) > Config.assist.speedCap + 5, "niveau " .. tostring(a) .. " : plafonné comme une aide")
	end
end)

H.test("aide : changer de niveau en pleine descente (setAssist) prend effet au pas suivant, sans paramètres périmés", function()
	local ctx = Physics.newContext(Config, V, "ski", "off")
	H.eq(Physics.assistParams(ctx).turnRateMult, 1, "off")
	Physics.setAssist(ctx, "strong")
	H.eq(Physics.assistParams(ctx).turnRateMult, Config.assist.byLevel.strong.turnRateMult, "strong")
	Physics.setAssist(ctx, 0 / 0)
	H.eq(Physics.assistParams(ctx).turnRateMult, 1, "NaN")
	-- niveau écrit directement dans le contexte (sans setAssist) : le cache suit quand même
	ctx.assistK = Config.assist.levels.light
	H.eq(Physics.assistParams(ctx).turnRateMult, Config.assist.byLevel.light.turnRateMult, "assistK direct")
end)

-- 2. Arrêt tenu : domaine d'action -------------------------------------------------------------------------------------
H.test("arrêt tenu : strictement inerte au frein ≤ 0,5 (trajectoire identique à une configuration sans arrêt tenu)", function()
	local ref = withoutHold()
	for _, d in DISC do
		for _, b in { 0, 0.2, 0.5 } do
			local ctxA, sA, sampleA = onSlope(Config, d, 12, "damee", 10, "off")
			local ctxB, sB, sampleB = onSlope(ref, d, 12, "damee", 10, "off")
			local inp = { steer = 0.3, tuck = 0, brake = b, jump = false }
			for i = 1, 240 do
				Physics.step(ctxA, sA, inp, sampleA, DT)
				Physics.step(ctxB, sB, inp, sampleB, DT)
				H.ok(sA.pos == sB.pos and sA.vel == sB.vel, ("%s frein %.1f : écart à l'image %d"):format(d, b, i))
			end
		end
	end
end)

H.test("arrêt tenu : inerte au-dessus de brakeHoldSpeed, actif en dessous", function()
	local ref = withoutHold()
	for _, d in DISC do
		local hold = Config.disciplines[d].brakeHoldSpeed
		local ctxA, sA, sampleA = onSlope(Config, d, 10, "damee", 60, "off")
		local ctxB, sB, sampleB = onSlope(ref, d, 10, "damee", 60, "off")
		local compared = 0
		for _ = 1, 600 do
			local before = sA.vel.Magnitude
			Physics.step(ctxA, sA, brakeOnly(1), sampleA, DT)
			Physics.step(ctxB, sB, brakeOnly(1), sampleB, DT)
			if before < hold + 3 then
				break -- marge de 3 studs/s : un pas de frein ne fait pas franchir le seuil
			end
			compared += 1
			H.ok(sA.pos == sB.pos and sA.vel == sB.vel, d .. " : arrêt tenu actif au-dessus du seuil")
		end
		H.ok(compared > 10, d .. " : comparaison sans portée (" .. compared .. " images)")
		-- en dessous du seuil : l'arrêt tenu arrête, la référence glisse encore
		advance(ctxA, sA, sampleA, brakeOnly(1), 3)
		H.eq(sA.vel.Magnitude, 0, d .. " : pas à l'arrêt")
	end
end)

-- 3. Arrêt tenu : tenue statique ---------------------------------------------------------------------------------------
H.test("arrêt tenu : à 20° sur piste damée, le skieur s'immobilise puis ne bouge plus d'un millième de stud en 5 s", function()
	for _, d in DISC do
		local ctx, s, sample = onSlope(Config, d, 20, "damee", 10, "off")
		local ev = advance(ctx, s, sample, brakeOnly(1), 1)
		H.eq(s.vel.Magnitude, 0, d .. " : pas arrêté en 1 s depuis 10 studs/s")
		local p0, yaw0 = s.pos, s.yaw
		local ev2 = advance(ctx, s, sample, brakeOnly(1), 5, function()
			H.eq(s.vel.Magnitude, 0, d .. " : vitesse non nulle pendant la tenue")
		end)
		H.ok((s.pos - p0).Magnitude < 1e-3, d .. " : dérive de " .. tostring((s.pos - p0).Magnitude))
		H.eq(s.yaw, yaw0, d .. " : le cap tourne à l'arrêt sans virage demandé")
		H.ok(s.grounded and not s.crashed, d .. " : décollé ou tombé")
		H.eq(ev.crash, nil, d .. " : chute")
		H.eq(ev2.nan_recovered, nil, d .. " : NaN")
		H.eq(ev2.takeoff, nil, d .. " : décollage à l'arrêt")
		H.ok(s.stability > 0.9, d .. " : stabilité entamée à l'arrêt")
	end
end)

H.test("arrêt tenu : vitesse nulle sur le plat (aucun NaN, aucune vitesse créée), frein relâché = on repart", function()
	for _, d in DISC do
		local ctx, s, sample = onSlope(Config, d, 0, "damee", 0, "off")
		local ev = advance(ctx, s, sample, brakeOnly(1), 2, function()
			H.eq(s.vel.Magnitude, 0, d .. " : vitesse créée à l'arrêt")
		end)
		H.eq(ev.nan_recovered, nil, d .. " : NaN à vitesse nulle")
		-- marche / poussée après un arrêt tenu : pas de blocage
		advance(ctx, s, sample, { steer = 0, tuck = 1, brake = 0, jump = false }, 2)
		H.ok(s.vel.Magnitude >= 0.8 * Config.disciplines[d].walkSpeed, ("%s : ne repart pas après l'arrêt (%.2f)"):format(d, s.vel.Magnitude))
		-- et sur une pente : frein relâché, la glisse reprend
		local ctx2, s2, sample2 = onSlope(Config, d, 15, "damee", 5, "off")
		advance(ctx2, s2, sample2, brakeOnly(1), 1)
		H.eq(s2.vel.Magnitude, 0, d .. " : pas arrêté à 15°")
		advance(ctx2, s2, sample2, brakeOnly(0), 2)
		H.ok(s2.vel.Magnitude > 15, ("%s : ne repart pas en relâchant le frein (%.2f)"):format(d, s2.vel.Magnitude))
	end
end)

H.test("arrêt tenu : ne crée jamais de vitesse ni de marche arrière (lancé vers l'amont, frein tenu)", function()
	for _, d in DISC do
		local ctx, s, sample = onSlope(Config, d, 10, "damee", -15, "off")
		local z0 = s.pos.Z
		local last = s.vel.Magnitude
		local ev = advance(ctx, s, sample, brakeOnly(1), 4, function(i)
			local v = s.vel.Magnitude
			H.ok(v <= last + 1e-4, ("%s : vitesse qui augmente frein tenu en montée (image %d : %.4f -> %.4f)"):format(d, i, last, v))
			last = v
		end)
		H.eq(s.vel.Magnitude, 0, d .. " : pas arrêté")
		H.ok(s.pos.Z >= z0 - 1e-3, d .. " : repart en arrière sous le point de départ")
		H.eq(ev.nan_recovered, nil, d .. " : NaN")
	end
end)

H.test("arrêt tenu : sans effet en l'air (même trajectoire avec ou sans frein)", function()
	for _, d in DISC do
		local function fly(b: number): any
			local ctx, s, sample = onSlope(Config, d, 15, "damee", 10, "off")
			s.grounded = false
			s.pos = s.pos + V.new(0, 8, 0)
			local frames = 0
			for _ = 1, 15 do
				Physics.step(ctx, s, brakeOnly(b), sample, DT)
				if s.grounded then
					break
				end
				frames += 1
			end
			return s, frames
		end
		local a, fa = fly(1)
		local b, fb = fly(0)
		H.ok(fa >= 10 and fb >= 10, d .. " : vol trop court pour le test")
		H.ok(a.pos == b.pos and a.vel == b.vel, d .. " : le frein agit en l'air")
	end
end)

H.test("arrêt tenu + recherche de vitesse tenus ensemble : le frein franc l'emporte (pas de marche qui pousse)", function()
	for _, d in DISC do
		local ctx, s, sample = onSlope(Config, d, 0, "damee", 0, "off")
		local worst = 0
		local ev = advance(ctx, s, sample, { steer = 0, tuck = 1, brake = 1, jump = false }, 3, function()
			worst = math.max(worst, s.vel.Magnitude)
		end)
		H.ok(worst < 0.5, ("%s : avance à %.2f studs/s frein à fond"):format(d, worst))
		H.eq(ev.nan_recovered, nil, d .. " : NaN")
	end
end)

H.test("arrêt tenu : seuil ski (skidMinSpeed = brakeHoldSpeed) franchi sans palier, y compris lancé pile au seuil", function()
	for _, d in DISC do
		local hold = Config.disciplines[d].brakeHoldSpeed
		for _, v0 in { hold - 0.01, hold, hold + 0.01, hold + 2 } do
			local ctx, s, sample = onSlope(Config, d, 15, "damee", v0, "off")
			local t = nil
			advance(ctx, s, sample, brakeOnly(1), 3, function(i)
				if not t and s.vel.Magnitude == 0 then
					t = i * DT
				end
			end)
			H.ok(t ~= nil and t <= 1.2, ("%s depuis %.2f studs/s à 15° : arrêt en %s s"):format(d, v0, tostring(t)))
		end
	end
end)

-- 4. Neiges, frein du menu, événement ----------------------------------------------------------------------------------
H.test("arrêt tenu sur glace : tient à 10°, ne tient plus à 30° (la glace se sent), sans NaN", function()
	for _, d in DISC do
		local ctx, s, sample = onSlope(Config, d, 10, "glacee", 8, "off")
		advance(ctx, s, sample, brakeOnly(1), 2)
		H.eq(s.vel.Magnitude, 0, d .. " : ne tient pas sur glace à 10°")
		-- 30° : 120 × sin 30° = 60 studs/s² de pente pour 35 de tenue sur glace (+ chasse-neige au ski) : ça glisse
		local ctx2, s2, sample2 = onSlope(Config, d, 30, "glacee", 0, "off")
		local ev = advance(ctx2, s2, sample2, brakeOnly(1), 6)
		H.ok(s2.distance > 1, d .. " : immobile sur glace à 30° (glace sans effet)")
		H.eq(ev.nan_recovered, nil, d .. " : NaN")
	end
end)

H.test("frein du menu (plafonné à menuBrake.max) : arrêt complet et tenu jusqu'à 20° de pente, sans chute", function()
	H.ok(Config.menuBrake.max > 0.5, "menuBrake.max ≤ 0,5 : le menu n'atteindrait jamais l'arrêt tenu")
	for _, d in DISC do
		for _, deg in { 5, 12, 20 } do
			local ctx, s, sample = onSlope(Config, d, deg, "damee", 45, "off")
			local m = Rules.newMenuBrake()
			local ev = advance(ctx, s, sample, function()
				return Rules.menuInput(m, Config, { steer = 0.8, tuck = 1, brake = 0, jump = false }, true, DT)
			end, 8)
			H.eq(ev.crash, nil, ("%s %d° : chute menu ouvert"):format(d, deg))
			H.ok(m.level <= Config.menuBrake.max + 1e-9, "niveau du frein de menu au-dessus du plafond")
			local p0 = s.pos
			advance(ctx, s, sample, function()
				return Rules.menuInput(m, Config, { steer = 0.8, tuck = 1, brake = 0, jump = false }, true, DT)
			end, 4)
			H.ok(
				s.vel.Magnitude < 0.5 and (s.pos - p0).Magnitude < 1,
				("%s %d° : glisse encore menu ouvert (%.2f studs/s, %.2f studs en 4 s)"):format(d, deg, s.vel.Magnitude, (s.pos - p0).Magnitude)
			)
		end
	end
end)

H.test("événement snow_stop : émis une seule fois sur un freinage franc jusqu'à l'arrêt tenu, jamais répété à l'arrêt", function()
	for _, d in DISC do
		local ctx, s, sample = onSlope(Config, d, 10, "damee", 40, "off")
		local ev = advance(ctx, s, sample, brakeOnly(1), 6)
		H.eq(ev.snow_stop, 1, d .. " : nombre d'événements snow_stop")
		H.eq(s.vel.Magnitude, 0, d .. " : pas à l'arrêt")
		-- départ sous la vitesse minimale : pas de gerbe
		local ctx2, s2, sample2 = onSlope(Config, d, 10, "damee", Config.snowStop.minPeak - 6, "off")
		local ev2 = advance(ctx2, s2, sample2, brakeOnly(1), 4)
		H.eq(ev2.snow_stop, nil, d .. " : gerbe sur un freinage lent")
	end
end)

H.test("arrêt tenu : tient à tout niveau d'assistance, distance d'arrêt à moins de 6 % de « sans aide »", function()
	-- mesuré : l'aide raccourcit l'arrêt de 1 à 5 % (rendement calculé sur carre × turnRateMult) ; borne de non-dérive
	for _, d in DISC do
		local ctx0, s0, sample0 = onSlope(Config, d, 12, "damee", 40, "off")
		advance(ctx0, s0, sample0, brakeOnly(1), 3)
		H.ok(s0.distance > 2, d .. " : distance de référence sans portée")
		for _, level in { "light", "strong", 0.3, true } :: { any } do
			local ctx, s, sample = onSlope(Config, d, 12, "damee", 40, level)
			advance(ctx, s, sample, brakeOnly(1), 3)
			H.eq(s.vel.Magnitude, 0, d .. " " .. tostring(level) .. " : pas arrêté")
			H.ok(math.abs(s.distance - s0.distance) <= 0.06 * s0.distance, ("%s %s : arrêt en %.2f studs contre %.2f sans aide"):format(d, tostring(level), s.distance, s0.distance))
		end
	end
end)

-- 5. Défauts relevés par la QA, corrigés (skidSteerCut, skidLongDecel, skidBite) ------------------
H.test("freinage : frein à fond + virage tenu, la planche s'arrête à 20°", function()
	local ctx, s, sample = onSlope(Config, "snowboard", 20, "damee", 40, "off")
	advance(ctx, s, sample, { steer = 1, tuck = 0, brake = 1, jump = false }, 8)
	H.ok(s.vel.Magnitude < 1, ("snowboard 20°, frein 1 + virage 1 pendant 8 s : %.1f studs/s"):format(s.vel.Magnitude))
end)

H.test("freinage : au ski, le frein à fond n'arrête pas plus long que le frein à 85 %", function()
	local function dist(b: number): number
		local ctx, s, sample = onSlope(Config, "ski", 26, "damee", 60, "off")
		local d0 = s.distance
		for _ = 1, 720 do
			Physics.step(ctx, s, brakeOnly(b), sample, DT)
			if s.vel.Magnitude < 1 then
				break
			end
		end
		return s.distance - d0
	end
	local full, partial = dist(1), dist(0.85)
	H.ok(full <= partial * 1.1, ("ski 26° depuis 60 : %.0f studs frein à fond contre %.0f studs à 85 %%"):format(full, partial))
end)

H.finish("glisse_ressenti_edges")
