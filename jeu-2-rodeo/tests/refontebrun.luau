-- Tests Lune de la REFONTE B (course) : mouvement continu des sauvages et oiseaux (WildMotion), capture par maintien
-- (Capture), colere par espece (AngerProfiles), boss tardif capture a l'anneau (LionBoss), palettes de variantes
-- (VariantPalette, Variants). Simulations PURES par graine : le rendu, la replication et l'animation reelle ne sont PAS verifies.
local process = require("@lune/process")
local GameConfig = require("../src/ReplicatedStorage/WildRush/GameConfig")
local AnimalConfig = require("../src/ReplicatedStorage/WildRush/AnimalConfig")
local WildMotion = require("../src/ReplicatedStorage/WildRush/WildMotion")
local Capture = require("../src/ReplicatedStorage/WildRush/Capture")
local AngerProfiles = require("../src/ReplicatedStorage/WildRush/AngerProfiles")
local LionBoss = require("../src/ReplicatedStorage/WildRush/LionBoss")
local Variants = require("../src/ReplicatedStorage/WildRush/Variants")
local VariantColor = require("../src/ReplicatedStorage/WildRush/VariantColor")
local Rules = require("../src/ReplicatedStorage/WildRush/Rules")
local SpawnProgression = require("../src/ReplicatedStorage/WildRush/SpawnProgression")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local Animals = AnimalConfig.Animals

-- 1. MOUVEMENT CONTINU (R2) ---------------------------------------------------------------------------------------------
do
	local P = 40 -- vitesse du joueur (studs/s)
	local fracOk, alwaysMoving, forwardOnly, lateralOk, boundsOk = true, true, true, true, true
	local speeds = {}
	for seed = 1, 300 do
		local st = WildMotion.newState(seed * 977, (seed % 9) * 4 - 16, -100, { SpeedRatio = 1 })
		speeds[st.frac] = true
		if st.frac < 0.2 - 1e-9 or st.frac > 0.5 + 1e-9 then
			fracOk = false
		end
		local z0 = st.z
		for _ = 1, 300 do -- 5 s a 60 Hz
			local zPrev, xPrev = st.z, st.x
			WildMotion.step(st, 1 / 60, P)
			if st.z >= zPrev then
				alwaysMoving = false
			end
			if math.abs(st.x - xPrev) > WildMotion.CONFIG.AvoidLateral / 60 + 1e-9 then
				lateralOk = false
			end
			if math.abs(st.x) > WildMotion.CONFIG.XHalf + 1e-9 then
				boundsOk = false
			end
		end
		local v = (z0 - st.z) / 5
		if v < 0.2 * P - 1e-6 or v > 0.5 * P + 1e-6 then
			forwardOnly = false
		end
	end
	local distinct = 0
	for _ in pairs(speeds) do
		distinct += 1
	end
	-- retours v95 (R1) : 10-30 % -> 20-45 % (animaux « un peu trop lents ») ; equilibrage v112 (T3) : enveloppe relevee a
	-- 50 % pour les coureurs (joueur toujours >= 1,25 x, controle dans equilibrage.luau)
	check("vitesse propre = 20-50 % de celle du joueur (300 individus)", fracOk and forwardOnly)
	check(
		"R1 v95 / T3 v112 : bornes 20 % / 50 %",
		WildMotion.CONFIG.FracMin == 0.2 and WildMotion.CONFIG.FracMax == 0.5
	)
	check("jamais immobile : chaque pas avance vers l'avant", alwaysMoving)
	check("vitesses differentes par individu", distinct > 250)
	check("derive laterale douce (bornee)", lateralOk)
	check("toujours dans la plaine (+-20)", boundsOk)
	-- jamais d'esquive ni de fuite : step ne recoit pas la position du joueur ; meme trajectoire quel que soit le joueur
	local a = WildMotion.newState(42, 0, -50)
	local b = WildMotion.newState(42, 0, -50)
	for _ = 1, 200 do
		WildMotion.step(a, 1 / 60, 40)
		WildMotion.step(b, 1 / 60, 40)
	end
	check("aucune reaction au joueur (trajectoire deterministe, sans entree joueur)", a.x == b.x and a.z == b.z)
	check(
		"joueur lent : vitesse plancher (jamais immobile)",
		WildMotion.forwardSpeed(a, 0) >= WildMotion.CONFIG.MinSpeed
	)
	-- separation : un animal plus rapide ne traverse jamais un plus lent juste devant
	local slow = WildMotion.newState(1, 0, -60)
	slow.frac = 0.2
	local fast = WildMotion.newState(2, 0, -52)
	fast.frac = 0.45
	fast.amp, slow.amp = 0, 0
	local minGap = math.huge
	for _ = 1, 600 do
		local caps = WildMotion.caps({ slow, fast }, 40)
		WildMotion.step(slow, 1 / 60, 40, nil, caps[slow])
		WildMotion.step(fast, 1 / 60, 40, nil, caps[fast])
		minGap = math.min(minGap, fast.z - slow.z)
	end
	check(("separation : jamais de chevauchement (ecart mini %.1f)"):format(minGap), minGap > 5)
	-- contournement d'un obstacle droit devant (pas du joueur)
	local st = WildMotion.newState(5, 0, -28)
	st.amp = 0
	local obstacle = { X = 0, Z = -50, W = 6 }
	local hit = false
	for _ = 1, 240 do
		WildMotion.step(st, 1 / 60, 40, { obstacle })
		if math.abs(st.x - obstacle.X) < 3 + 2 and math.abs(st.z - obstacle.Z) < 2.5 + 2 then
			hit = true
		end
	end
	check("contourne un obstacle droit devant", not hit)
end

-- 2. OISEAUX (R3) ---------------------------------------------------------------------------------------------------------
do
	local altOk, diagOk = true, true
	for seed = 1, 100 do
		local st = WildMotion.newState(seed, -10, -80, { Flyer = true })
		local x0 = st.x
		local minX, maxX = st.x, st.x
		for _ = 1, 300 do
			WildMotion.step(st, 1 / 60, 40)
			if st.alt < 10 - WildMotion.CONFIG.FlyBob - 1e-6 or st.alt > 16 + WildMotion.CONFIG.FlyBob + 1e-6 then
				altOk = false
			end
			minX, maxX = math.min(minX, st.x), math.max(maxX, st.x)
		end
		if maxX - minX < 10 and math.abs(st.x - x0) < 10 then
			diagOk = false
		end
	end
	check("oiseaux : altitude 10-16 studs (+ oscillation)", altOk)
	check("oiseaux : traversee en diagonale", diagOk)
	check(
		"vautour et aigle sont des oiseaux volants",
		SpawnProgression.isFlyer("Vulture") and SpawnProgression.isFlyer("Eagle")
	)
	check("buffle n'est pas un oiseau", not SpawnProgression.isFlyer("Buffalo"))
end

-- 3. CAPTURE PAR MAINTIEN (R21) ---------------------------------------------------------------------------------------------
do
	local buff = Animals.Buffalo
	check("TameTime du Buffle = 3 s (difficulte 2 + 1)", Capture.tameTime(buff) == 3)
	local allOk = true
	for id, a in pairs(Animals) do
		local t = Capture.tameTime(a)
		if t < 2 or t >= a.AngerTime then
			allOk = false
			print("  TameTime incoherent : " .. id)
		end
	end
	check("toutes les especes : 2 s <= TameTime < AngerTime (capturable avant la colere)", allOk)
	-- duree : rester dessus TameTime s
	local st = Capture.start({ Species = "Buffalo", Serial = 7 }, Capture.tameTime(buff))
	local done, t = nil, 0
	while not done and t < 10 do
		done = Capture.step(st, 1 / 60, { Mounted = true, Serial = 7 })
		t += 1 / 60
	end
	check(("capture complete apres ~3 s (%.2f s)"):format(t), done == "done" and math.abs(t - 3) < 0.05)
	check(
		"aucune capture instantanee (premier pas)",
		(function()
			local s2 = Capture.start({ Species = "Zebra", Serial = 1 }, 0)
			return Capture.step(s2, 1 / 60, { Mounted = true, Serial = 1 }) == nil and s2.Need >= 2
		end)()
	)
	-- annulations
	local function cancelled(ctx)
		local s3 = Capture.start({ Species = "Buffalo", Serial = 3 }, 3)
		Capture.step(s3, 1, { Mounted = true, Serial = 3 })
		local r = Capture.step(s3, 0.1, ctx)
		return r == "cancelled", s3.Reason
	end
	local okRel, rRel = cancelled({ Mounted = false, Serial = 3 })
	local okSw, rSw = cancelled({ Mounted = true, Serial = 4 })
	local okDead, rDead = cancelled({ Mounted = true, Serial = 3, Dead = true })
	check("lacher (saut) avant la fin annule", okRel and rRel == "released")
	check("changer de monture annule", okSw and rSw == "switched")
	check("mourir annule", okDead and rDead == "death")
	check("une capture terminee ne se repete pas", Capture.step(st, 1, { Mounted = true, Serial = 7 }) == nil)
	local r1, g1 = Capture.ringColor(0)
	local r2, g2 = Capture.ringColor(1)
	check("couleur du cercle : rouge -> vert", r1 > g1 and g2 > r2)
end

-- 4. COLERE PAR ESPECE (R20) -----------------------------------------------------------------------------------------------
do
	local expect = {
		Buffalo = "buck",
		Zebra = "buck",
		Elephant = "throw",
		Giraffe = "throw",
		Ostrich = "sprint",
		Vulture = "wobble",
		Lion = "eat",
	}
	for sp, eff in pairs(expect) do
		check("colere " .. sp .. " = " .. eff, AngerProfiles.get(sp, Animals[sp]).Effect == eff)
	end
	check("avertissement 1,5 s avant la colere", AngerProfiles.WARN == 1.5)
	-- l'avertissement tombe 1,5 s (temps reel) avant la colere, pour chaque espece (taux de colere compris)
	local warnOk = true
	for id, a in pairs(Animals) do
		local anger, t, warnT, angryT = 0, 0, nil, nil
		while not angryT and t < 60 do
			local now
			anger, now = Rules.stepAnger(anger, 1 / 60, a)
			t += 1 / 60
			if not warnT and not now and AngerProfiles.shouldWarn(anger, a) then
				warnT = t
			end
			if now then
				angryT = t
			end
		end
		if not warnT or not angryT or math.abs((angryT - warnT) - 1.5) > 0.05 then
			warnOk = false
			print("  avertissement hors delai : " .. id)
		end
	end
	check("toutes les especes : avertissement 1,5 s avant la colere", warnOk)
	-- v98 S13 (reference : une monture qui projette ne le fait jamais avant d'etre apprivoisee) : pour chaque espece, la
	-- capture (TameTime) se termine avant l'avertissement de colere, meme a la jauge la plus rapide
	local tameOk = true
	for id, a in pairs(Animals) do
		local warnReal = (a.AngerTime - AngerProfiles.WARN * (a.AngerRateMult or 1)) / (a.AngerRateMult or 1)
		if (a.TameTime or 0) >= warnReal then
			tameOk = false
			print(("  %s : capture %.1f s >= avertissement %.1f s"):format(id, a.TameTime or 0, warnReal))
		end
	end
	check("toutes les especes : capture possible avant la colere", tameOk)
	-- chaque espece de course a un comportement de colere propre (pas le defaut), borne dans le temps, jamais mortel
	local SP = require("../src/ReplicatedStorage/WildRush/SpawnProgression")
	local profOk = true
	for id, e in pairs(SP.Table) do
		local p = AngerProfiles.Table[id]
		if not e.Dormant and (not p or p.Duration <= 0 or p.Duration > 3 or not p.Label) then
			profOk = false
			print("  colere manquante ou hors bornes : " .. id)
		end
	end
	check("toutes les especes de course : colere propre, bornee (<= 3 s), avec texte", profOk)
	-- effets
	-- v98 S13 : l'autruche « accelere de plus en plus » (reference) : montee progressive (Ramp), donc mesure apres 1 s
	local sprint = AngerProfiles.start("Ostrich", Animals.Ostrich)
	check("autruche : part de sa vitesse normale (aucun a-coup)", AngerProfiles.speedMult(sprint) == 1)
	AngerProfiles.step(sprint, 1)
	local m1 = AngerProfiles.speedMult(sprint)
	AngerProfiles.step(sprint, 1)
	check("autruche : accelere de plus en plus", m1 > 1 and AngerProfiles.speedMult(sprint) > m1)
	local fx, ev = AngerProfiles.step(sprint, 10)
	check("autruche : l'acceleration s'arrete", fx == nil and ev == nil and AngerProfiles.speedMult(fx) == 1)
	local lion = AngerProfiles.start("Lion", Animals.Lion)
	check("lion : ralentit", AngerProfiles.speedMult(lion) < 1)
	-- v98 S13 : dans la reference, le predateur en colere ralentit, desarconne puis mange le cavalier ; la colere ne tue
	-- jamais ici : il ralentit puis DESARCONNE (projection courte « toss », vol Thrown non mortel)
	local _, evLion = AngerProfiles.step(lion, 10)
	check("lion : puis desarconne (toss)", evLion == "toss" and AngerProfiles.get("Lion").TossMult > 0)
	local prey = AngerProfiles.nearestPrey({
		{ X = 0, Z = -8, Name = "Zebra" },
		{ X = 0, Z = -30, Name = "Zebra" },
		{ X = 0, Z = 10, Name = "Zebra" },
	}, 0, 0, 16)
	check("lion : mange l'animal le plus proche devant", prey ~= nil and prey.Z == -8)
	local vul = AngerProfiles.start("Vulture", Animals.Vulture)
	check("vautour : oscille lateralement", AngerProfiles.wobbleVel(vul) ~= 0)
	local ele = AngerProfiles.get("Elephant")
	local gir = AngerProfiles.get("Giraffe")
	check(
		"elephant / girafe : projection vers l'avant (girafe plus loin)",
		ele.DistanceMult > 1 and gir.DistanceMult > ele.DistanceMult
	)
	-- la colere n'est jamais une defaite : aucun effet ne produit de raison de fin
	check("la colere n'est jamais une fin de course", Rules.endReason(false) == nil)
end

-- 5. BOSS (R22) ----------------------------------------------------------------------------------------------------------
do
	check("boss : jamais avant 1 500 m (config livree)", GameConfig.Boss.MissionDistance >= 1500)
	check(
		"boss : condition de progression (ni mission ni niveau 5 => jamais)",
		LionBoss.startDistance(GameConfig, false, 4, true) == math.huge
			and LionBoss.startDistance(GameConfig, false, 5, false) == math.huge
	)
	check("boss : mission active => 1 500 m", LionBoss.startDistance(GameConfig, true, 1, false) >= 1500)
	check("boss : niveau 5 + boss disponible => 1 500 m", LionBoss.startDistance(GameConfig, false, 5, true) >= 1500)
	check("boss : capture >= 8 s", LionBoss.CAPTURE_TIME >= 8)
	-- combat simule : joueur parfait ; la capture demande de rester en selle CAPTURE_TIME s, un saut remet a zero
	local cfg = GameConfig
	local st = LionBoss.newState(3, 0)
	local ctx = { X = 0, Category = "Steady", Mount = "Buffalo", Mounted = true }
	local t, captureAt, defeatAt, resets = 0, nil, nil, 0
	local jumped = false
	while t < 400 and not LionBoss.finished(st) do
		for _, e in ipairs(LionBoss.step(st, 2000, 1 / 30, ctx, cfg)) do
			if e.type == "Telegraph" or e.type == "Feint" then
				local best, bd = nil, math.huge
				for i = 1, cfg.LaneCount do
					if not table.find(e.Lanes, i) then
						local d = math.abs(LionBoss.laneCenter(i, cfg) - ctx.X)
						if d < bd then
							best, bd = i, d
						end
					end
				end
				ctx.X = LionBoss.laneCenter(best, cfg)
			elseif e.type == "Trial" or e.type == "TrialStep" then
				ctx.Category, ctx.Mount = e.Need, "M_" .. e.Need
			elseif e.type == "CaptureStart" then
				captureAt = t
			elseif e.type == "CaptureReset" then
				resets += 1
			elseif e.type == "Defeated" then
				defeatAt = t
			end
		end
		-- un saut pendant la capture (a 3 s) remet le cercle a zero
		if captureAt and not jumped and t - captureAt >= 3 then
			ctx.Mounted = false
			jumped = true
		elseif jumped and ctx.Mounted == false then
			ctx.Mounted = true
		end
		t += 1 / 30
	end
	check("boss : phase de capture apres les points de vie", captureAt ~= nil)
	check("boss : un saut remet le cercle de capture a zero", resets == 1)
	check(
		("boss : capture au plus tot CAPTURE_TIME s apres (%.1f s)"):format((defeatAt or 0) - (captureAt or 0)),
		defeatAt ~= nil and defeatAt - captureAt >= LionBoss.CAPTURE_TIME + 3 - 0.1
	)
	check("boss : combat bien plus long que 2 s", defeatAt ~= nil and defeatAt > 30)
end

-- 6. VARIANTES (R23) ------------------------------------------------------------------------------------------------------
do
	local gold = Variants.ById.Buffalo_Dore
	local base = Variants.ById.Buffalo_Base
	local gr, gg, gb = VariantColor.colorFor(gold, "Corps", 105, 78, 55)
	check("buffle dore : corps dore (rouge et vert eleves, bleu bas)", gr > 180 and gg > 130 and gb < 100)
	check("buffle dore : eclat", VariantColor.glows(gold) and not VariantColor.glows(base))
	local br, bg, bb = VariantColor.colorFor(base, "Corps", 105, 78, 55)
	check("variante de base : couleurs d'origine", br == 105 and bg == 78 and bb == 55)
	local er, eg, eb = VariantColor.colorFor(gold, "Oeil", 20, 20, 20)
	check("yeux jamais recolores", er == 20 and eg == 20 and eb == 20)
	local hr = VariantColor.colorFor(gold, "Corne", 230, 230, 220)
	check("cornes : couleur d'accent (Dark) de la variante", hr == gold.Colors.Dark[1])
	local fr = VariantColor.fallback(gold, 105, 78, 55)
	check("repli sans pieces nommees : teinte visible", math.abs(fr - 105) > 40)
	check("palette encodee pour le client", VariantColor.encode(gold) ~= "" and VariantColor.encode(base) == "")
	VariantColor.Overrides.Buffalo_Dore = { Corps = { 1, 2, 3 } }
	local orr = VariantColor.colorFor(gold, "Corps", 0, 0, 0)
	VariantColor.Overrides.Buffalo_Dore = nil
	check("palette des ateliers d'art prioritaire", orr == 1)
	-- rarete croissante avec la distance (Variants.pick)
	local function rareShare(distance)
		local rare, n = 0, 4000
		local progress = Variants.progress(distance, 0, GameConfig)
		for i = 1, n do
			local v = Variants.pick("Buffalo", Variants.roll(99, i, 1), progress, nil, GameConfig)
			if Variants.rarityIndex(v.Rarity, GameConfig) >= 3 then
				rare += 1
			end
		end
		return rare / n
	end
	local near, far = rareShare(0), rareShare(6000)
	check(("variantes rares plus frequentes loin (%.3f -> %.3f)"):format(near, far), far > near)
end

print(("refontebrun : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
