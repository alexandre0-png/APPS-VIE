-- QA (cas limites) des mécanismes de glisse variés : grind (sorties et ré-entrées, saut maintenu, réception à
-- l'envers ou de travers, chute pendant le grind, rails voisins, rail en pente, plafond d'assistance), accord
-- client / serveur (rail mesuré par le serveur, faux grinds à côté du rail, rejets aériens après un grind),
-- aspiration (bornes, entrées invalides), arrêt neige (pas de rafale d'événements), assistance de virage.
-- Logique pure sous Lune. Un échec = défaut réel (voir le message) ; « OBSERVATION » = limite notée, non bloquante.
local roblox = require("@lune/roblox")
local Terrain = require("./lib/Terrain")
local Config = require("../src/ReplicatedStorage/Modules/Glisse/GlisseConfig")
local Physics = require("../src/ReplicatedStorage/Modules/Glisse/GlissePhysics")
local Grind = require("../src/ReplicatedStorage/Modules/Glisse/GlisseGrind")
local Draft = require("../src/ReplicatedStorage/Modules/Glisse/GlisseDraft")
local Tricks = require("../src/ReplicatedStorage/Modules/Glisse/GlisseTricks")
local GlisseInput = require("../src/ReplicatedStorage/Modules/Glisse/GlisseInput")
local Validator = require("../src/ServerScriptService/Glisse/FreestyleValidator")
local V = Terrain.V
local CFrame, Vector3 = roblox.CFrame, roblox.Vector3
local gc = Config.grind

local passed, failed, notes = 0, 0, 0
local function check(name: string, cond: boolean, detail: any?)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name .. (if detail ~= nil then " -> " .. tostring(detail) else ""))
	end
end
local function note(name: string, cond: boolean, detail: any?)
	if cond then
		passed += 1
	else
		notes += 1
		print("OBSERVATION : " .. name .. (if detail ~= nil then " -> " .. tostring(detail) else ""))
	end
end

-- Rail de 28 studs le long de Z, dessus à 1,3 stud de la neige plate (y = 0), centré en z = -50 (comme DevTrack).
local RAIL_TOP = 1.3
local rail = Grind.railFromPart(Config, Vector3, CFrame.new(0, RAIL_TOP - 0.6, -50), Vector3.new(0.6, 1.2, 28), "rail", "r1")
local box = Grind.railFromPart(Config, Vector3, CFrame.new(0, 0.9 - 0.8, -50), Vector3.new(3, 1.6, 24), "box", "b1")
local flat = Terrain.slope(Config, 0)

-- Terrain plat + dessus du rail vu par le rayon vertical (comme GlisseGround.newSampler, qui n'exclut pas les rails).
local function railTerrain(r: any, halfW: number)
	local hf = function(x, z)
		local t = Grind.project(r, Vector3.new(x, 0, z))
		if t >= 0 and t <= 1 and math.abs(x) <= halfW then
			return r.p0.Y
		end
		return 0
	end
	return Terrain.fromHeight(Config, hf), hf
end

local function rider(disc: string, rails: { any }, pos: any, vel: any, grounded: boolean, assist: any?)
	local ctx = Physics.newContext(Config, V, disc, assist or "off")
	Physics.setRails(ctx, rails, Grind)
	local s = Physics.newState(ctx, pos, 0)
	s.grounded = grounded
	s.vel = vel
	return ctx, s
end

local function count(ev: { any }, kind: string): number
	local n = 0
	for _, e in ev do
		if e.type == kind then
			n += 1
		end
	end
	return n
end

-- 1. Sorties de grind : une sortie doit vraiment sortir (pas de ré-entrée immédiate sur le même rail) --------------
do
	-- perte d'équilibre (virage tenu) : poussée de côté de 6 studs/s seulement, le skieur reste dans la zone de capture
	local ctx, s = rider("snowboard", { rail }, V.new(0, 3, -37.5), V.new(0, -2, -22), false)
	local ev = {}
	for _ = 1, 240 do
		for _, e in Physics.step(ctx, s, { steer = if s.grind then 1 else 0, tuck = 0, brake = 0, jump = false }, flat, 1 / 60) do
			table.insert(ev, e)
		end
	end
	check(
		"perte d'équilibre : une seule entrée (pas de ré-entrée immédiate, équilibre remis à zéro gratuitement)",
		count(ev, "grind_start") == 1,
		count(ev, "grind_start") .. " entrées / " .. count(ev, "grind_end") .. " sorties"
	)

	-- saut maintenu (charge d'ollie tenue en arrivant sur le rail) : pas de rafale grind_start / grind_end
	ctx, s = rider("snowboard", { rail }, V.new(0, 3, -37.5), V.new(0, -2, -22), false)
	ev = {}
	for _ = 1, 240 do
		for _, e in Physics.step(ctx, s, { steer = 0, tuck = 0, brake = 0, jump = true }, flat, 1 / 60) do
			table.insert(ev, e)
		end
	end
	-- saut chargé sur la neige puis relâché sur le rail : il part (avant : ignoré sans retour)
	local function release(charge: number)
		local c2, s2 = rider("snowboard", { rail }, V.new(0, 3, -37.5), V.new(0, -2, -22), false)
		s2.jumpHeldPrev, s2.jumpCharge = charge > 0, charge
		local reason, started
		for _ = 1, 60 do
			for _, e in Physics.step(c2, s2, { steer = 0, tuck = 0, brake = 0, jump = charge > 0 and started == nil }, flat, 1 / 60) do
				if e.type == "grind_start" then
					started = true
				elseif e.type == "grind_end" and reason == nil then
					reason = e.reason
				end
			end
		end
		return started, reason
	end
	local on, why = release(0.6)
	check("saut chargé avant le rail, relâché dessus : sortie en saut", on == true and why == "jump", tostring(on) .. " " .. tostring(why))
	local on0, why0 = release(0)
	check("sans charge : aucun saut de sortie", on0 == true and why0 ~= "jump", tostring(on0) .. " " .. tostring(why0))
	check("saut maintenu à l'arrivée : au plus 2 entrées (pas de rebonds en rafale)", count(ev, "grind_start") <= 2, count(ev, "grind_start") .. " entrées")
end

-- 2. Réception sur le rail : mêmes exigences qu'une réception sur la neige -----------------------------------------
do
	-- à l'envers (salto à moitié) : sur la neige c'est une chute ; sur le rail, jamais un grind propre
	local ctx, s = rider("snowboard", { rail }, V.new(0, 2.5, -40), V.new(0, -3, -22), false)
	s.airTime, s.flip, s.airFlip = 0.6, math.pi, math.pi
	local ev = Physics.step(ctx, s, { steer = 0, tuck = 0, brake = 0, jump = false }, flat, 1 / 60)
	check("arrivée à l'envers sur le rail : pas de grind sans chute", count(ev, "grind_start") == 0 or count(ev, "crash") > 0, "grind accepté, salto remis à 0 d'un coup")

	-- de travers (rotation à 120° non terminée) : même règle que sur la neige. Ski (pas de switch) : chute.
	-- (Planche : 120° = 60° en switch, à la limite tolérée maxLandYaw, réception acceptée comme sur la neige.)
	ctx, s = rider("ski", { rail }, V.new(0, 2.5, -40), V.new(0, -3, -22), false)
	s.airTime, s.yaw, s.airYaw = 0.6, math.rad(120), math.rad(120)
	ev = Physics.step(ctx, s, { steer = 0, tuck = 0, brake = 0, jump = false }, flat, 1 / 60)
	check("arrivée de travers (120°, ski) sur le rail : pas de grind sans chute", count(ev, "grind_start") == 0 or count(ev, "crash") > 0, "lacet remis dans l'axe du rail d'un coup")

	-- figure aérienne avant le rail : la phase en l'air doit être close (événement land) comme le fait le serveur
	ctx, s = rider("snowboard", { rail }, V.new(0, 2.5, -40), V.new(0, -3, -22), false)
	s.airTime, s.airYaw = 0.7, 2 * math.pi
	ev = Physics.step(ctx, s, { steer = 0, tuck = 0, brake = 0, jump = false }, flat, 1 / 60)
	check(
		"360 réceptionné sur le rail : événement land (figure notée côté client comme côté serveur)",
		count(ev, "grind_start") == 0 or count(ev, "land") > 0,
		"aucun land : TrickSystem perd la figure"
	)
end

-- 3. Chute pendant le grind (obstacle percuté via Physics.collide, comme GlisseClient) -----------------------------
do
	local ctx, s = rider("snowboard", { rail }, V.new(0, 3, -37.5), V.new(0, -2, -42), false)
	for _ = 1, 10 do
		Physics.step(ctx, s, { steer = 0, tuck = 0, brake = 0, jump = false }, flat, 1 / 60)
	end
	check("préparation : en grind", s.grind ~= nil)
	local ev = {}
	local crashed = Physics.collide(ctx, s, V.new(0, 0, 1), ev)
	for _ = 1, 10 do
		for _, e in Physics.step(ctx, s, { steer = 0, tuck = 0, brake = 0, jump = false }, flat, 1 / 60) do
			table.insert(ev, e)
		end
	end
	check("préparation : collision frontale rapide = chute", crashed, s.speed)
	check("chute pendant le grind : le grind s'arrête (pas de glisse « chuté » le long du rail)", s.grind == nil, "s.grind toujours actif, s.crashed = " .. tostring(s.crashed))
end

-- 4. Rails voisins, boîte large, rail en pente, plafond d'assistance ------------------------------------------------
do
	-- deux rails parallèles à 1,6 stud : le skieur arrive à l'aplomb du second
	local r2 = Grind.railFromPart(Config, Vector3, CFrame.new(1.6, RAIL_TOP - 0.6, -50), Vector3.new(0.6, 1.2, 28), "rail", "r2")
	local ctx, s = rider("snowboard", { rail, r2 }, V.new(1.6, 2.2, -40), V.new(0, -3, -22), false)
	local ev = Physics.step(ctx, s, { steer = 0, tuck = 0, brake = 0, jump = false }, flat, 1 / 60)
	local st = nil
	for _, e in ev do
		if e.type == "grind_start" then
			st = e
		end
	end
	note("rails voisins : le rail le plus proche est choisi", st ~= nil and st.railId == "r2", st and st.railId)

	-- boîte : entrée sur le bord, recalage latéral (téléportation visible d'une image)
	ctx, s = rider("ski", { box }, V.new(2.4, 1.4, -40), V.new(0, -3, -22), false)
	local before = s.pos
	Physics.step(ctx, s, { steer = 0, tuck = 0, brake = 0, jump = false }, flat, 1 / 60)
	local snap = if s.grind then math.abs(s.pos.X - before.X) else 0
	note("boîte large : pas de recalage latéral > 1 stud à l'entrée", snap <= 1, string.format("%.2f studs", snap))

	-- rail en pente (20°, descendant vers -Z) : accélère, sort en bout, réception sans chute sur la pente
	local deg = 20
	local slope = Terrain.slope(Config, deg)
	local t = math.tan(math.rad(deg))
	-- rail parallèle à la pente (dir.Y et dir.Z de même signe : descend vers -Z)
	local sr = nil
	for _, a in { math.rad(deg), -math.rad(deg) } do
		local cand = Grind.railFromPart(Config, Vector3, CFrame.new(0, t * -50 + RAIL_TOP - 0.6, -50) * CFrame.Angles(a, 0, 0), Vector3.new(0.6, 1.2, 28), "rail", "pente")
		if cand and cand.dir.Y * cand.dir.Z > 0 then
			sr = cand
		end
	end
	check("rail en pente : accepté (UpVector.Y ≥ 0,7)", sr ~= nil and sr.dir.Y ~= 0, sr and sr.dir.Y)
	if sr then
		local mid = sr.p0 + sr.dir * 3
		local sgn = if sr.dir.Y < 0 then 1 else -1
		if sgn < 0 then
			mid = sr.p1 - sr.dir * 3
		end
		ctx, s = rider("snowboard", { sr }, mid + sr.up * 0.8, sr.dir * (22 * sgn) - V.new(0, 3, 0), false)
		ev = {}
		local maxSp = 0
		for _ = 1, 300 do
			for _, e in Physics.step(ctx, s, { steer = if s.grind then -s.grind.balance * 2 - s.grind.drift else 0, tuck = 0, brake = 0, jump = false }, slope, 1 / 60) do
				table.insert(ev, e)
			end
			if s.grind then
				maxSp = math.max(maxSp, s.speed)
			end
		end
		local en = nil
		for _, e in ev do
			if e.type == "grind_end" then
				en = e
				break
			end
		end
		check("rail en pente : grind jusqu'au bout", count(ev, "grind_start") >= 1 and en ~= nil and en.reason == "end", en and en.reason)
		check("rail en pente : la descente accélère", maxSp > 22, maxSp)
		check("rail en pente : réception sur la pente sans chute", count(ev, "crash") == 0 and count(ev, "land") >= 1)
	end

	-- assistance débutant (plafond 70 studs/s) : un long rail raide ne doit pas le dépasser
	local steep = Grind.railFromPart(Config, Vector3, CFrame.new(0, -100, -200) * CFrame.Angles(math.rad(40), 0, 0), Vector3.new(0.6, 1.2, 400), "rail", "raide")
	if steep then
		local sgn = if steep.dir.Y < 0 then 1 else -1
		local p = if sgn > 0 then steep.p0 + steep.dir * 20 else steep.p1 - steep.dir * 20
		ctx, s = rider("ski", { steep }, p + steep.up * 0.5, steep.dir * (40 * sgn), false, "strong")
		local maxSp = 0
		for _ = 1, 240 do
			Physics.step(ctx, s, { steer = if s.grind then -s.grind.balance * 2 - s.grind.drift else 0, tuck = 0, brake = 0, jump = false }, Terrain.slope(Config, 40), 1 / 60)
			if s.grind then
				maxSp = math.max(maxSp, s.speed)
			end
		end
		note("assistance active : vitesse de grind ≤ plafond débutant (assist.speedCap)", maxSp <= Config.assist.speedCap + 0.5, string.format("%.1f > %d", maxSp, Config.assist.speedCap))
		check("grind : jamais au-delà de world.maxSpeed", maxSp <= Config.world.maxSpeed + 1e-6, maxSp)
	end
end

-- 5. Entrées invalides du module pur -------------------------------------------------------------------------------
do
	local g = Grind.newState(Config, rail, 1, Vector3.new(0, 1.3, -40), Vector3.new(0, 0, -25))
	check("step : dt NaN sans effet", Grind.step(Config, g, { steer = 0 / 0 }, 0 / 0, 0 / 0) == nil and g.along == g.along)
	check(
		"step : dt énorme borné (0,1 s)",
		(function()
			local a = g.along
			Grind.step(Config, g, {}, 1e9, 0)
			return math.abs(g.along - a) <= Config.world.maxSpeed * 0.1 + 1e-6
		end)()
	)
	check("points : durée NaN / négative / infinie", Grind.points(Config, 0 / 0, "rail") == 0 and Grind.points(Config, -3, "box") == 0 and Grind.points(Config, math.huge, "rail") == 0)
	check("canEnter : vitesse nulle", Grind.canEnter(Config, rail, Vector3.new(0, 1.5, -50), Vector3.new(0, 0, 0)) == nil)
	check("railFromPart : pièce à l'envers refusée", Grind.railFromPart(Config, Vector3, CFrame.Angles(math.pi, 0, 0), Vector3.new(1, 1, 20), "rail", "x") == nil)
	check(
		"onGrind : points NaN / négatifs refusés",
		Tricks.onGrind(Tricks.newSession(Config.tricks), 1, 1, "rail", 0 / 0) == nil and Tricks.onGrind(Tricks.newSession(Config.tricks), 1, 1, "rail", -50) == nil
	)
	local sess = Tricks.newSession(Config.tricks)
	local tr = Tricks.onGrind(sess, 1, 1, "rail", 1e12)
	check("onGrind : points énormes bornés (maxTrickScore)", tr ~= nil and tr.points <= Config.tricks.maxTrickScore)
end

-- 6. Accord client / serveur sur une vraie trajectoire (miroir de FreestyleService.railAt) --------------------------
local function railAt(rails: { any }, feet: any): (any?, number?)
	for _, r in rails do
		local t, lateral, height, along = Grind.project(r, feet)
		local okH
		if gc.serverBelow ~= nil then
			okH = height >= -gc.serverBelow and height <= gc.serverAbove
		else
			okH = math.abs(height) <= gc.serverHeight
		end
		if t >= 0 and t <= 1 and lateral <= r.halfWidth + gc.serverLateral and okH then
			return r, along
		end
	end
	return nil, nil
end
local function serve(run: any, rails: { any }, hf: any, t: number, feet: any, yaw: number, flip: number, crashed: boolean)
	local r, along = railAt(rails, feet)
	return Validator.runPush(run, {
		t = t,
		x = feet.X,
		y = feet.Y,
		z = feet.Z,
		groundY = if r then (r.p0 + r.dir * along).Y else hf(feet.X, feet.Z),
		rail = if r then { id = r.id, kind = r.kind, along = along, slope = r.dir.Y } else nil,
		yaw = yaw,
		flip = flip,
		groundPitch = 0,
		crashed = crashed,
	})
end
do
	-- à côté du rail / de la boîte, sur la neige, sans jamais monter dessus : aucun grind payé
	for _, c in { { "rail", rail, 1.9 }, { "boîte", box, 2.8 } } do
		local run = Validator.newRun(Config, Tricks, "ski", 0, "g")
		local got = 0
		for i = 0, 40 do
			local feet = Vector3.new(c[3], 0, -37 - 25 * i / 30)
			for _, e in
				serve(run, { c[2] }, function()
					return 0
				end, 0.1 + i / 30, feet, 0, 0, false)
			do
				if e.type == "grind" then
					got += 1
				end
			end
		end
		check("serveur : skieur sur la neige à côté (" .. c[1] .. ") -> aucun grind", got == 0, got .. " grind(s) payé(s)")
	end

	-- trajectoire client réelle (ollie, grind, sortie en bout / saut) échantillonnée à 30 Hz : aucun rejet suspect
	local sample, hf = railTerrain(rail, 0.3)
	local function scenario(input: (any, number) -> any)
		local ctx, s = rider("snowboard", { rail }, V.new(0, 0, -20), V.new(0, 0, -26), true)
		local run = Validator.newRun(Config, Tricks, "snowboard", 0, "g")
		local cl, sv = {}, {}
		local t, nextS = 0, 0
		for _ = 1, 60 * 5 do
			for _, e in Physics.step(ctx, s, input(s, t), sample, 1 / 60) do
				table.insert(cl, e)
			end
			t += 1 / 60
			if t >= nextS then
				nextS += 1 / 30
				for _, e in serve(run, { rail }, hf, t, s.pos, s.yaw, s.flip or 0, s.crashed) do
					table.insert(sv, e)
				end
			end
		end
		return cl, sv
	end
	local function suspicious(sv: { any }): string?
		for _, e in sv do
			if e.type == "rejected" then
				return e.reason
			end
		end
		return nil
	end
	local balanced = function(s: any, t: number)
		return { steer = if s.grind then -s.grind.balance * 2 - s.grind.drift else 0, tuck = 0, brake = 0, jump = t > 0.25 and t < 0.45 }
	end
	local cl, sv = scenario(balanced)
	check("intégré : ollie -> rail -> bout : grind client", count(cl, "grind_start") == 1 and count(cl, "crash") == 0)
	check("intégré : ollie -> rail -> bout : grind serveur, aucun rejet", count(sv, "grind") == 1 and suspicious(sv) == nil, suspicious(sv))

	-- saut de sortie : la vitesse le long du rail est conservée, le saut n'ajoute que du vertical -> retombe sur le rail
	local jumped = false
	cl, sv = scenario(function(s: any, t: number)
		local inp = balanced(s, t)
		if s.grind and s.grind.time > 0.4 and not jumped then
			jumped = true
			inp.jump = true
		end
		return inp
	end)
	check("intégré : saut de sortie -> aucun rejet serveur (ballistic, spin_rate)", suspicious(sv) == nil, suspicious(sv))
	note(
		"intégré : le saut de sortie fait quitter le rail (pas un simple saut sur place qui y retombe)",
		count(cl, "grind_start") == 1,
		count(cl, "grind_start") .. " grinds client (combo gonflé) / " .. count(sv, "grind") .. " grind(s) serveur"
	)
end

-- 7. Aspiration : bornes et entrées invalides --------------------------------------------------------------------
do
	local lead = { pos = Vector3.new(0, 0, -100), vel = Vector3.new(0, 0, -60) }
	local me = { pos = Vector3.new(0, 0, -94), vel = Vector3.new(0, 0, -60) }
	check("aspiration : liste vide -> 0", Draft.target(Config, me, {}) == 0)
	check("aspiration : moi sans vitesse -> 0", Draft.target(Config, { pos = me.pos }, { lead }) == 0)
	local nan = Vector3.new(0 / 0, 0, 0)
	local okNaN, vNaN = pcall(Draft.target, Config, { pos = me.pos, vel = nan }, { lead })
	check("aspiration : ma vitesse NaN -> 0 (pas d'erreur)", okNaN and vNaN == 0, vNaN)
	local okInf, vInf = pcall(Draft.target, Config, me, { { pos = lead.pos, vel = Vector3.new(0, 0, -math.huge) } })
	check("aspiration : coureur à vitesse infinie -> borné 0..1", okInf and vInf >= 0 and vInf <= 1, vInf)
	local okNil, vNil = pcall(Draft.target, Config, me, { { pos = lead.pos } })
	check("aspiration : coureur sans vitesse -> 0", okNil and vNil == 0, vNil)
	check("aspiration : plusieurs meneurs -> toujours ≤ 1", Draft.target(Config, me, { lead, lead, lead }) <= 1)
	check("lissage : dt NaN sans effet", Draft.smooth(Config, 0.5, 1, 0 / 0) == 0.5)
	check("lissage : dt énorme borné", Draft.smooth(Config, 0, 1, 1e9) <= Config.draft.rise * 0.1 + 1e-9)
	check(
		"physique : draft hors bornes (1e9, NaN) borné",
		Physics.sanitizeInput({ draft = 1e9 }).draft == 1 and Physics.sanitizeInput({ draft = 0 / 0 }).draft == 0 and Physics.sanitizeInput({ draft = -3 }).draft == 0
	)
	-- pente très raide, aspiration maximale : jamais au-delà du plafond
	local ctx = Physics.newContext(Config, V, "ski", "off")
	local s = Physics.newState(ctx, V.new(0, 0, 0), 0)
	s.grounded = true
	local slope = Terrain.slope(Config, 35)
	local maxSp = 0
	for _ = 1, 60 * 30 do
		Physics.step(ctx, s, { steer = 0, tuck = 1, brake = 0, jump = false, draft = 1 }, slope, 1 / 60)
		maxSp = math.max(maxSp, s.speed)
	end
	check("aspiration maximale sur pente raide : ≤ world.maxSpeed", maxSp <= Config.world.maxSpeed + 1e-6, maxSp)
	-- débutant avec assistance : plafond débutant inchangé par l'aspiration
	ctx = Physics.newContext(Config, V, "ski", "strong")
	s = Physics.newState(ctx, V.new(0, 0, 0), 0)
	s.grounded = true
	maxSp = 0
	for _ = 1, 60 * 30 do
		Physics.step(ctx, s, { steer = 0, tuck = 1, brake = 0, jump = false, draft = 1 }, slope, 1 / 60)
		maxSp = math.max(maxSp, s.speed)
	end
	check("aspiration + assistance : ≤ assist.speedCap", maxSp <= Config.assist.speedCap + 1e-6, maxSp)
end

-- 8. Arrêt neige : un événement par arrêt, jamais de rafale --------------------------------------------------------
do
	local function stops(disc: string, pattern: (number) -> number, seconds: number, slopeDeg: number, v0: number): number
		local ctx = Physics.newContext(Config, V, disc, "off")
		local s = Physics.newState(ctx, V.new(0, 0, 0), 0)
		s.grounded = true
		s.vel = V.new(0, 0, -v0)
		local slope = Terrain.slope(Config, slopeDeg)
		local n = 0
		for i = 1, math.floor(60 * seconds) do
			for _, e in Physics.step(ctx, s, { steer = 0, tuck = 0, brake = pattern(i / 60), jump = false }, slope, 1 / 60) do
				if e.type == "snow_stop" then
					n += 1
				end
			end
		end
		return n
	end
	check("arrêt neige : un seul événement en restant freiné 10 s à l'arrêt", stops("snowboard", function()
		return 1
	end, 10, 0, 45) == 1)
	-- freinage tenu sur une pente qui fait osciller la vitesse autour du seuil d'arrêt
	local n = stops("ski", function()
		return 1
	end, 10, 8, 40)
	check("arrêt neige sur pente (vitesse autour du seuil) : au plus 1 événement", n <= 1, n)
	-- freinages répétés (appui / relâche toutes les 0,1 s) : jamais plus d'un événement par vrai arrêt
	n = stops("snowboard", function(t)
		return if math.floor(t * 10) % 2 == 0 then 1 else 0
	end, 6, 0, 45)
	check("arrêt neige : appuis répétés -> au plus 1 événement", n <= 1, n)
	-- partir de l'arrêt en freinant : rien
	check("arrêt neige : immobile -> rien", stops("snowboard", function()
		return 1
	end, 3, 0, 0) == 0)
end

-- 9. Assistance de virage : bornée aussi avec commande analogique et dt extrêmes ----------------------------------
do
	local s = GlisseInput.new(Config)
	s.turnAssist = true
	local out
	for _ = 1, 200 do
		out = GlisseInput.update(s, { right = true, steerAxis = 5 }, 1 / 60)
	end
	check("assistance de virage : |steer| ≤ maxSteer", math.abs(out.steer) <= Config.turnAssist.maxSteer + 1e-6, out.steer)
	local ok = pcall(GlisseInput.update, s, { left = true }, 0 / 0)
	check("assistance de virage : dt NaN sans erreur, steer fini", ok and s.steer == s.steer, s.steer)
end

print(string.format("glisse_mecanismes_edges : %d réussis, %d échecs, %d observations", passed, failed, notes))
if failed > 0 then
	error("tests en échec")
end
