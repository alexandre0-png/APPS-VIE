-- Tests Lune des retours v103 « course » (Jeu-2-Rodeo-IMPL-RETOURS3-COURSE.md) :
--   1. animaux sauvages « juste un peu trop lents AU DEPART » : facteur de depart WildMotion.earlyBoost (x1,4 a 0 m ->
--      x1 a 500 m), bandes SpeciesBand inchangees ensuite ; zebre toujours plus lent que le buffle ; joueur toujours
--      >= 1,25 x l'animal le plus rapide (depart au canon, revive, vol a 75 %, toutes especes) ;
--   2. « saut trop court » : duree d'arc x1,4 (AirBase, AirPerSpeed, AirMax) => portee +30 a +50 % ; vol toujours borne,
--      plancher 75 %, parite des appareils, saut le plus long visible a la camera ;
--   3. simulation sur 200 graines (vrai generateur de piste + WildMotion + Flight) : un sauteur PARFAIT (il ne saute que si
--      l'atterrissage est assure) se pose regulierement et passe 5 000 m ; un bot « sauter et attendre » (saute des que
--      possible, sans viser) meurt (saut rate) avant 5 000 m sur toutes les graines ou presque : rien de trivial.
-- Le critere « bot humain mort avant 5 000 m sur >= 1/3 des graines » (esquive, sans saut) est dans difficulte.luau, passe
-- de 12 a 200 graines.
local fs = require("@lune/fs")
local process = require("@lune/process")
local W = "../src/ReplicatedStorage/WildRush/"
local cfg = require(W .. "GameConfig")
local WildMotion = require(W .. "WildMotion")
local Flight = require(W .. "Flight")
local Rules = require(W .. "Rules")
local Segments = require(W .. "Segments")
local CameraRig = require(W .. "CameraRig")
local SpawnProgression = require(W .. "SpawnProgression")
local Revive = require(W .. "Revive")
local Animals = require(W .. "AnimalConfig").Animals

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local C = WildMotion.CONFIG
local F = cfg.Flight

-- 1. ALLURE DES SAUVAGES -------------------------------------------------------------------------------------------------
do
	-- equilibrage v112 (T5) : le joueur atteint sa vitesse de base plus tot (~450 m) : facteur adouci x1,4 -> x1,25 et fin
	-- 500 -> 400 m (meme forme de controles)
	check("depart : facteur x1,25 a 0 m", math.abs(WildMotion.earlyBoost(0) - 1.25) < 1e-9)
	check("facteur x1 a partir de 400 m", WildMotion.earlyBoost(400) == 1 and WildMotion.earlyBoost(1e6) == 1)
	check(
		"facteur absent / NaN / negatif : x1 ou depart",
		WildMotion.earlyBoost(nil) == 1 and WildMotion.earlyBoost(0 / 0) == 1 and WildMotion.earlyBoost(-10) == 1.25
	)
	local mono, prev = true, math.huge
	for d = 0, 800, 5 do
		local b = WildMotion.earlyBoost(d)
		mono = mono and b <= prev + 1e-12 and b >= 1 and b <= 1.25
		prev = b
	end
	check("facteur decroissant, borne 1..1,25", mono)
	-- equilibrage v112 (T3) : bandes refaites (buffle 0,30-0,40 « trop lent », zebre 0,22-0,28 « trop rapide », enveloppe
	-- 20-50 %) ; le detail par espece est controle dans equilibrage.luau
	check(
		"bandes v112 (buffle 0,30-0,40 ; zebre 0,22-0,28 ; enveloppe 20-50 %)",
		WildMotion.SpeciesBand.Buffalo[1] == 0.30
			and WildMotion.SpeciesBand.Buffalo[2] == 0.40
			and WildMotion.SpeciesBand.Zebra[2] == 0.28
			and C.FracMin == 0.2
			and C.FracMax == 0.5
	)
	-- moyennes par espece a 0, 250 et 500 m (vitesse de joueur 40 studs/s)
	local function meanSpeed(sp, d)
		local s = 0
		for seed = 1, 400 do
			local st = WildMotion.newState(seed * 131, 0, -50, { Species = sp })
			s += WildMotion.forwardSpeed(st, 40, WildMotion.earlyBoost(d)) / 40
		end
		return s / 400
	end
	for _, d in ipairs({ 0, 250, 500 }) do
		print(
			("  allure moyenne a %d m : buffle %.3f, zebre %.3f, autruche %.3f, elephant %.3f, guepard %.3f"):format(
				d,
				meanSpeed("Buffalo", d),
				meanSpeed("Zebra", d),
				meanSpeed("Ostrich", d),
				meanSpeed("Elephant", d),
				meanSpeed("Cheetah", d)
			)
		)
	end
	local zebOk = true
	for d = 0, 800, 50 do
		zebOk = zebOk and meanSpeed("Zebra", d) < meanSpeed("Buffalo", d) - 0.05
	end
	check("zebre toujours plus lent que le buffle de reference (toutes distances)", zebOk)
	check("depart : buffle nettement plus vif qu'avant (>= x1,3)", meanSpeed("Buffalo", 0) >= 0.319 * 1.3)
	-- plancher de rattrapage : joueur >= 1,25 x l'animal le plus rapide, a toute vitesse de joueur realiste
	local start = Rules.speed(Animals.Buffalo.Speed, 0, cfg) * cfg.Protect.CannonSpeedFactor -- tir du canon
	local reviveMin = Rules.speed(Animals.Buffalo.Speed, 0, cfg) * Revive.SPEED_START
	local worst = math.huge
	local floorOk = true
	for id, e in pairs(SpawnProgression.Table) do
		if not e.Dormant then
			for seed = 1, 60 do
				local st = WildMotion.newState(seed * 17 + #id, 0, -50, { Species = id, SpeedRatio = 1.45 })
				for d = 0, 2000, 100 do
					for _, p in ipairs({ C.MinSpeed * C.PlayerMinRatio, start * F.AirMinFrac, reviveMin, 40, 84, 130 }) do
						local v = WildMotion.forwardSpeed(st, p, WildMotion.earlyBoost(d))
						worst = math.min(worst, p / v)
						if p < v * C.PlayerMinRatio - 1e-9 then
							floorOk = false
						end
					end
				end
			end
		end
	end
	print(("  rapport joueur / sauvage le plus rapide (pire cas) : %.2f"):format(worst))
	check("joueur >= 1,25 x tout animal sauvage (canon, revive, vol 75 %, toutes especes)", floorOk)
	check("vitesse de depart au canon assez haute pour ce plancher", start * F.AirMinFrac >= C.MinSpeed * 1.25)
	-- branchement : la piste recoit la distance et applique le facteur
	local track = fs.readFile("src/ServerScriptService/Services/Track.lua")
	local server = fs.readFile("src/ServerScriptService/WildRushServer.server.lua")
	check(
		"piste : facteur de depart applique (Animate recoit la distance)",
		track:find("function Track:Animate(t, px, pz, dt, playerSpeed, distance)", 1, true) ~= nil
			and track:find("WildMotion.earlyBoost(distance)", 1, true) ~= nil
			and track:find("caps[st], boost)", 1, true) ~= nil
	)
	check(
		"serveur : distance passee a Animate",
		server:find("run.Flight and run.Flight.Speed or run.Speed,\n\t\trun.Distance", 1, true) ~= nil
	)
end

-- 2. SAUT PLUS LONG --------------------------------------------------------------------------------------------------------
local OLD = { AirBase = 0.6, AirPerSpeed = 0.012, AirMax = 1.6 } -- valeurs v103
local oldCfg = setmetatable({ Flight = setmetatable(table.clone(OLD), { __index = F }) }, { __index = cfg })
do
	-- equilibrage v112 (T6) : duree NOMINALE plafonnee a 1,7 s (AirNominalMax ; avant AirMax 2,24 s = sauts trop longs a
	-- haute vitesse) ; le saut adaptatif peut aller jusqu'a AirMax 2 s. Le gain +30-50 % sur la v103 reste exige jusqu'a
	-- 2 000 m (vitesses du debut et du milieu) ; au-dela, la portee nominale ne doit jamais redescendre sous la v103.
	check(
		"duree d'arc x1,4 (AirBase 0,84 ; AirPerSpeed 0,0168), nominale <= 1,7 s, adaptative <= 2 s",
		F.AirBase == 0.84 and F.AirPerSpeed == 0.0168 and F.AirNominalMax == 1.7 and F.AirMax == 2
	)
	local gainOk, lateOk = true, true
	for _, d in ipairs({ 0, 300, 700, 1000, 2000, 5000, 8000 }) do
		local v = Rules.speed(Animals.Buffalo.Speed, d, cfg)
		local a, b = Flight.distance(v, oldCfg), Flight.distance(v, cfg)
		print(("  portee du saut (buffle) a %d m : %.1f -> %.1f studs (+%.0f %%)"):format(d, a, b, (b / a - 1) * 100))
		if d <= 2000 then
			gainOk = gainOk and b / a >= 1.3 and b / a <= 1.5
		else
			lateOk = lateOk and b >= a
		end
	end
	check("portee du saut +30 a +50 % jusqu'a 2 000 m (buffle)", gainOk)
	check("portee du saut jamais sous la v103 au-dela", lateOk)
	-- vol borne : retombee a duree finie, quels que soient la vitesse et les avantages
	local fl = Flight.new({ X = 0, Z = 0, Y = 6, Speed = 1e9, Distance = 0 }, cfg, { DistanceMult = 1e9 })
	check("vol borne : Duration <= AirMax x 1,5", fl.Duration <= F.AirMax * Flight.DISTANCE_MULT_MAX + 1e-9)
	local n = 0
	while fl.Phase ~= "done" and n < 10000 do
		Flight.step(fl, 1 / 30, { Dir = 0, Held = true, Specs = {}, Animals = Animals }, cfg)
		n += 1
	end
	check(
		"sauter et attendre : chute (Missed) en temps fini",
		fl.Result == "missed" and n / 30 <= F.AirMax * 1.5 + F.Grace + 0.1
	)
	-- plancher 75 % sur tout l'arc allonge
	local st = Flight.new({ X = 0, Z = 0, Y = 6, Speed = 60, Distance = 0 }, cfg)
	local minFrac = 1
	while st.Phase == "air" do
		Flight.step(st, 1 / 60, { Dir = 0, Held = false, Specs = {}, Animals = Animals }, cfg)
		minFrac = math.min(minFrac, st.Speed / 60)
	end
	check("vitesse en l'air jamais sous 75 % sur l'arc allonge", minFrac >= F.AirMinFrac - 1e-9)
	-- parite : duree, hauteur et zone d'atterrissage identiques sur tous les appareils (seul le plongeon tactile varie)
	local s0 = { X = 0, Z = 0, Y = 6, Speed = 50, Distance = 0 }
	local pc, touch = Flight.new(s0, cfg, { AimMult = 1 }), Flight.new(s0, cfg, { AimMult = 1.15 })
	check(
		"parite : seul le plongeon tactile (x1,15) varie",
		pc.Duration == touch.Duration
			and pc.Radius == touch.Radius
			and pc.Peak == touch.Peak
			and math.abs(touch.DiveRange / pc.DiveRange - 1.15) < 1e-9
	)
	-- fenetre de plongeon / atterrissage : proportionnelle a l'arc (LassoDelay fixe, fin = Duration + Grace)
	check(
		"fenetre d'atterrissage : s'ouvre apres LassoDelay, toujours > 1 s",
		F.AirBase + F.Grace - F.LandingGuard - F.LassoDelay >= 0.85
	)
	-- camera : le saut le plus long sans avantage (espece la plus rapide, MaxSpeed) + le plongeon restent dans la vue
	local rig = CameraRig.rig(390, 844)
	local cam = CameraRig.newState()
	local pose
	for _ = 1, 200 do
		pose = CameraRig.step(cam, { x = 0, y = 0, z = 0 }, 1 / 60, rig)
	end
	local vis = 0
	for ahead = 1, 500 do
		local _, sy = CameraRig.project(pose, rig.Aspect, { x = 0, y = 0, z = -ahead })
		if sy and sy >= 0 then
			vis = ahead
		end
	end
	local fastest = 0
	for _, a in pairs(Animals) do
		fastest = math.max(fastest, Rules.speed(a.Speed or 0, 1e9, cfg))
	end
	local longest = Flight.distance(fastest, cfg)
	local buffaloLong = Flight.distance(Rules.speed(Animals.Buffalo.Speed, 1e9, cfg), cfg)
	print(
		("  camera : %d studs visibles devant ; saut buffle max %.0f, saut le plus long %.0f (%.0f studs/s) + plongeon %.0f"):format(
			vis,
			buffaloLong,
			longest,
			fastest,
			F.DiveRange
		)
	)
	check("camera : >= 188 studs visibles devant", vis >= 188)
	check("camera : saut du buffle au plafond + plongeon visibles", buffaloLong + F.DiveRange <= vis)
	check("camera : saut le plus long (MaxSpeed, sans avantage) visible", longest <= vis)
end

-- 3. SIMULATION SUR 200 GRAINES --------------------------------------------------------------------------------------------
-- Monde : vrai generateur (Segments + Spawner), sauvages animes par WildMotion (facteur de depart, separation), saut par le
-- vrai Flight. Obstacles hors sujet ici (difficulte.luau) : seule la mort « saut rate » est simulee.
local DT = 1 / 30
local function simulate(seed: number, mode: string, maxDist: number, c)
	c = c or cfg
	local gen = Segments.newGenerator(seed, Animals, c)
	local wild = {}
	local generated = 0
	local function ensure(dist)
		while generated < dist + 500 do
			local seg = gen:Next()
			for i, a in ipairs(seg.Animals) do
				a.St = WildMotion.newState(seed * 1000 + seg.Index * 37 + i, a.X, a.Z, {
					Species = a.Name,
					SpeedRatio = Animals[a.Name] and Animals[a.Name].Speed / 40 or 1,
					Flyer = SpawnProgression.isFlyer(a.Name),
				})
				table.insert(wild, a)
			end
			generated += c.SegmentLength
		end
	end
	local x, z, dist, vel = 0, 0, 0, 0
	local mount = "Buffalo"
	local flight = nil
	local cooldown = 1
	local landings, jumps, lastLand, worstGap = 0, 0, 0, 0
	local t = 0
	local nextEval = 0
	local live = {}
	while dist < maxDist do
		ensure(dist)
		t += DT
		-- sauvages proches (fenetre) : separation puis pas WildMotion, a la vitesse du cavalier (vol compris)
		local speed = flight and flight.Speed or Rules.speed(Animals[mount].Speed, dist, c)
		local boost = WildMotion.earlyBoost(dist)
		table.clear(live)
		local states = {}
		for _, a in ipairs(wild) do
			if not a.Taken and a.Z < z + 300 and a.Z > z - 600 then
				table.insert(live, a)
				table.insert(states, a.St)
			end
		end
		local caps = WildMotion.caps(states, speed, boost)
		for _, a in ipairs(live) do
			WildMotion.step(a.St, DT, speed, nil, caps[a.St], boost)
			a.X, a.Z = a.St.x, a.St.z
			a.Speed = a.St.speed -- equilibrage v112 : le saut adaptatif lit l'allure de l'animal vise (Flight.aim)
		end
		if flight then
			local target = flight.Aim
			local dir = 0
			if target and not target.Taken then
				local dx = target.X - flight.X
				dir = math.abs(dx) > 0.5 and (dx > 0 and 1 or -1) or 0
			end
			local evs = Flight.step(flight, DT, {
				Dir = mode == "perfect" and dir or 0,
				Held = true,
				Specs = live,
				Animals = Animals,
			}, c)
			for _, e in ipairs(evs) do
				if e.type == "Captured" then
					e.Spec.Taken = true
					mount = Animals[e.Spec.Name] and e.Spec.Name or mount
					x, z = flight.X, flight.Z
					dist = math.max(dist, -z)
					landings += 1
					worstGap = math.max(worstGap, t - lastLand)
					lastLand = t
					flight = nil
					cooldown = F.Cooldown
					break
				elseif e.type == "Missed" then
					return dist, landings, jumps, worstGap, "missed"
				end
			end
			if flight then
				z = flight.Z
				x = flight.X
				dist = math.max(dist, -z)
			end
		else
			z -= speed * DT
			dist = math.max(dist, -z)
			cooldown -= DT
			if cooldown <= 0 and t >= nextEval then
				nextEval = t + 0.2
				local start = { X = x, Z = z, Y = 6, Speed = speed, LateralVel = vel, Distance = dist }
				-- equilibrage v112 (T6) : comme le serveur, le saut recoit les animaux vivants (saut adaptatif Flight.aim)
				if mode == "blind" then
					flight = Flight.new(start, c, { Specs = live })
					jumps += 1
				else
					-- sauteur parfait : pour chaque animal a portee probable, predit l'arc complet en pilotant vers lui (avenir
					-- exact de tous les sauvages proches) et ne saute que si le vol finit sur un animal
					local reach = Flight.distance(speed, c) + F.DiveRange
					for _, a in ipairs(live) do
						if a.Z < z - 5 and a.Z > z - reach - 60 and math.abs(a.X - x) < 30 then
							local trial = nil -- cree apres les copies (memes animaux que le vrai saut)
							-- avenir de TOUS les sauvages proches (copies WildMotion, derive et separation comprises) : le
							-- freinage au-dessus d'un autre animal et le plongeon vers le plus proche sont pris en compte
							local ghosts, gstates, gmap = {}, {}, {}
							local aim = nil
							for _, b in ipairs(live) do
								if b ~= a and b.Z < z - reach - 120 then
									continue -- trop loin pour compter pendant ce vol
								end
								local gs = table.clone(b.St)
								local g = { X = b.X, Z = b.Z, Name = b.Name, Speed = b.Speed }
								if b == a then
									aim = g
								end
								table.insert(ghosts, g)
								table.insert(gstates, gs)
								gmap[g] = gs
							end
							trial = Flight.new(start, c, { Specs = ghosts })
							local ok, ropeT = false, math.huge
							for _ = 1, 200 do
								local gboost = WildMotion.earlyBoost(math.max(dist, -trial.Z)) -- le facteur suit la distance
								local gcaps = WildMotion.caps(gstates, trial.Speed, gboost)
								for _, g in ipairs(ghosts) do
									local gs = gmap[g]
									WildMotion.step(gs, DT, trial.Speed, nil, gcaps[gs], gboost)
									g.X, g.Z = gs.x, gs.z
								end
								local dx = aim.X - trial.X
								local evs = Flight.step(trial, DT, {
									Dir = math.abs(dx) > 0.5 and (dx > 0 and 1 or -1) or 0,
									Held = true,
									Specs = ghosts,
									Animals = Animals,
								}, c)
								if trial.Phase ~= "air" and ropeT == math.huge then
									ropeT = trial.T
								end
								if trial.Phase == "done" then
									-- marge : la pose doit commencer sur l'arc (pas dans le delai de grace), sinon un ecart d'un
									-- centieme de stud dans le pilotage suffit a la manquer
									ok = trial.Result == "captured" and ropeT <= trial.Duration
									break
								end
								if #evs > 0 and evs[#evs].type == "Missed" then
									break
								end
							end
							if ok then
								flight = Flight.new(start, c, { Specs = live })
								flight.Aim = a
								jumps += 1
								break
							end
						end
					end
				end
			end
			-- au sol : le parfait se place sous l'animal vise le plus proche devant (pas d'obstacles dans ce banc)
			if not flight and mode == "perfect" then
				local best, bd = nil, math.huge
				for _, a in ipairs(live) do
					if a.Z < z - 5 and z - a.Z < bd then
						best, bd = a, z - a.Z
					end
				end
				local dir = 0
				if best and math.abs(best.X - x) > 0.5 then
					dir = best.X > x and 1 or -1
				end
				x, vel = Rules.stepLateral(x, vel, dir, DT, c, Rules.lateralScale(dist, c))
			end
		end
		if t > 2000 then
			break
		end
	end
	return dist, landings, jumps, worstGap, "alive"
end

do
	local SEEDS = 200
	local perfMin, perfLand, perfDeaths, perfMisses, perfGap = math.huge, 0, 0, 0, 0
	local blindDeaths, blindSum = 0, 0
	for s = 1, SEEDS do
		local seed = s * 7919
		local d, land, _, gap, why = simulate(seed, "perfect", 5000)
		perfMin = math.min(perfMin, d)
		perfLand += land
		perfGap = math.max(perfGap, gap)
		if why == "missed" then
			perfMisses += 1
		end
		if d < 5000 then
			perfDeaths += 1
		end
		local bd = simulate(seed, "blind", 5000)
		blindSum += bd
		if bd < 5000 then
			blindDeaths += 1
		end
	end
	print(
		("  200 graines : sauteur parfait >= %.0f m, %d saut(s) rate(s), %.1f poses / course, plus long ecart entre deux poses %.1f s ; bot « sauter et attendre » mort avant 5 000 m sur %d/%d graines (moyenne %.0f m)"):format(
			perfMin,
			perfMisses,
			perfLand / SEEDS,
			perfGap,
			blindDeaths,
			SEEDS,
			blindSum / SEEDS
		)
	)
	check("sauteur parfait : jamais de mort triviale, passe 5 000 m sur les 200 graines", perfDeaths == 0)
	check("sauteur parfait : rattraper un animal reste faisable (>= 20 poses en 5 000 m)", perfLand / SEEDS >= 20)
	-- (un saut plus long dure plus longtemps : le nombre de poses par course ne mesure pas la portee ; on borne l'attente)
	check("rattrapage : jamais plus de 8 s sans pose possible", perfGap <= 8)
	check("sauter et attendre sans viser : mort avant 5 000 m sur >= 95 % des graines", blindDeaths >= SEEDS * 0.95)
end

print(string.format("retours3course : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
