-- Tests Lune du Lion ancestral (3 phases) : categories de montures, couloirs equitables, phases, epreuves,
-- victoire, defaite, recompenses et acces a la jungle. Logique pure, aucun service Roblox.
local process = require("@lune/process")
local cfg = require("../src/ReplicatedStorage/WildRush/GameConfig")
local AnimalConfig = require("../src/ReplicatedStorage/WildRush/AnimalConfig")
local LionBoss = require("../src/ReplicatedStorage/WildRush/LionBoss")
local Rules = require("../src/ReplicatedStorage/WildRush/Rules")
local Access = require("../src/ReplicatedStorage/WildRush/Access")
local Profile = require("../src/ReplicatedStorage/WildRush/Profile")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local C = LionBoss.CONFIG
local dt = 1 / 60
local animals = AnimalConfig.Animals

-- categories : tirees des capacites reelles du catalogue ---------------------------------------------------------
check(
	"Elephant, Rhino, Gorille = Heavy",
	LionBoss.category(animals.Elephant) == "Heavy"
		and LionBoss.category(animals.Rhino) == "Heavy"
		and LionBoss.category(animals.Gorilla) == "Heavy"
)
check("Girafe = High", LionBoss.category(animals.Giraffe) == "High")
check(
	"Zebre, Tigre, Lion = Swift",
	LionBoss.category(animals.Zebra) == "Swift"
		and LionBoss.category(animals.Tiger) == "Swift"
		and LionBoss.category(animals.Lion) == "Swift"
)
check(
	"Buffle, Crocodile = Steady",
	LionBoss.category(animals.Buffalo) == "Steady" and LionBoss.category(animals.Crocodile) == "Steady"
)
check("monture inconnue = Steady", LionBoss.category(nil) == "Steady" and LionBoss.category({}) == "Steady")
for category, species in pairs(LionBoss.REINFORCEMENT) do
	check(
		"renfort " .. category .. " (" .. species .. ") a la bonne categorie",
		animals[species] ~= nil and LionBoss.category(animals[species]) == category
	)
	check("renfort " .. species .. " dans la savane", animals[species].Zone == "Savanna")
end

-- chaque categorie demandee par une epreuve a une monture de renfort
local needed = {}
for _, phase in ipairs(C.Phases) do
	for _, spec in ipairs(phase.Pattern) do
		if spec.Kind == "trial" then
			for _, need in ipairs(spec.Steps) do
				needed[need] = true
				check("epreuve " .. spec.Id .. " : " .. need .. " a un renfort", LionBoss.REINFORCEMENT[need] ~= nil)
			end
		end
	end
end
check("les trois categories sont demandees", needed.Heavy and needed.High and needed.Swift)
check("3 phases", #C.Phases == 3)

-- couloirs --------------------------------------------------------------------------------------------------------
check(
	"laneAt centre",
	LionBoss.laneAt(-35, cfg) == 1
		and LionBoss.laneAt(35, cfg) == 6
		and LionBoss.laneAt(-7, cfg) == 3
		and LionBoss.laneAt(5, cfg) == 4
)
check(
	"laneAt borne et NaN",
	LionBoss.laneAt(-999, cfg) == 1 and LionBoss.laneAt(999, cfg) == 6 and LionBoss.laneAt(0 / 0, cfg) >= 1
)
local lanesOk, aimedOk = true, true
for seed = 1, 300 do
	local st = LionBoss.newState(seed, 0)
	for count = 1, 4 do
		local lanes = LionBoss.pickLanes(st, count, cfg)
		local seen = {}
		for _, l in ipairs(lanes) do
			lanesOk = lanesOk and l >= 1 and l <= cfg.LaneCount and not seen[l]
			seen[l] = true
		end
		lanesOk = lanesOk and LionBoss.fair(lanes, cfg) and #lanes <= cfg.LaneCount - 2
		local mine = (seed + count) % cfg.LaneCount + 1
		local aimed = LionBoss.pickLanes(st, count, cfg, mine)
		aimedOk = aimedOk and table.find(aimed, mine) ~= nil and LionBoss.fair(aimed, cfg)
	end
end
check("couloirs : valides, distincts, equitables (300 graines)", lanesOk)
check("couloirs vises : contiennent le joueur et restent equitables", aimedOk)
check(
	"fair refuse 3 couloirs bloques",
	not LionBoss.fair({ 1, 2, 3 }, cfg) and not LionBoss.fair({ 1, 2 }, cfg) and LionBoss.fair({ 1, 3, 5 }, cfg)
)
local function lanesText(seed)
	local st = LionBoss.newState(seed, 0)
	local out = {}
	for _ = 1, 8 do
		table.insert(out, table.concat(LionBoss.pickLanes(st, 3, cfg), ","))
	end
	return table.concat(out, "|")
end
check("meme graine, memes couloirs", lanesText(7) == lanesText(7) and lanesText(7) ~= lanesText(8))

-- ESQUIVE TOUJOURS POSSIBLE (physique laterale reelle Rules.stepLateral) : pour chaque boss, chaque charge, des graines et
-- toutes les positions de depart, un joueur qui reagit apres 0,35 s et file vers le couloir libre le plus proche (arrive
-- dans sa zone sure) n'est pas touche a la fin de l'annonce. Recupere de l'ancien test Boss supprime.
do
	local reaction = 0.35
	local function dodgeWorks(lanes, startX, telegraph): boolean
		local function hit(x)
			for _, lane in ipairs(lanes) do
				if math.abs(x - LionBoss.laneCenter(lane, cfg)) <= cfg.LaneWidth / 2 then
					return true
				end
			end
			return false
		end
		local best, bestDist = startX, math.huge
		for cx = -cfg.FieldHalf, cfg.FieldHalf, 0.25 do
			if not hit(cx) and math.abs(cx - startX) < bestDist then
				best, bestDist = cx, math.abs(cx - startX)
			end
		end
		best = math.clamp(best + (best > startX and 0.5 or -0.5), -cfg.FieldHalf, cfg.FieldHalf)
		local x, vel, t = startX, 0, 0
		while t < telegraph do
			local dir = 0
			if t >= reaction then
				dir = best > x + 0.5 and 1 or (best < x - 0.5 and -1 or 0)
			end
			x, vel = Rules.stepLateral(x, vel, dir, dt, cfg)
			t += dt
		end
		return not hit(x)
	end
	local tested, bad, firstBad = 0, 0, nil
	for bossId, boss in pairs(LionBoss.BOSSES) do
		for _, phase in ipairs(boss.Phases) do
			for _, spec in ipairs(phase.Pattern) do
				if spec.Kind == "charge" then
					for seed = 1, 40 do
						local st = LionBoss.newState(seed, 0, bossId)
						for count = 1, 3 do
							local lanes = LionBoss.pickLanes(st, spec.Lanes, cfg)
							for startX = -cfg.FieldHalf, cfg.FieldHalf, 2.3 do
								tested += 1
								if not dodgeWorks(lanes, startX, spec.Telegraph) then
									bad += 1
									firstBad = firstBad
										or ("%s seed %d lanes=%s x=%.1f tel=%.1f"):format(
											bossId,
											seed,
											table.concat(lanes, ","),
											startX,
											spec.Telegraph
										)
								end
							end
						end
					end
				end
			end
		end
	end
	if firstBad then
		print("  non esquivable : " .. firstBad)
	end
	check(
		"esquive possible avec la vraie physique laterale (" .. tested .. " cas, " .. bad .. " echec)",
		bad == 0 and tested > 0
	)
end

-- simulateur : un « joueur » pilote par une politique ---------------------------------------------------------------
-- policy = { dodge = bool (va sur un couloir libre), swap = bool (prend la categorie demandee), mount = categorie de depart }
local function freeLaneNear(lanes, x)
	local best, bestDist
	for i = 1, cfg.LaneCount do
		if not table.find(lanes, i) then
			local d = math.abs(LionBoss.laneCenter(i, cfg) - x)
			if bestDist == nil or d < bestDist then
				best, bestDist = i, d
			end
		end
	end
	return LionBoss.laneCenter(best, cfg)
end

local function fight(seed: number, policy, maxSeconds: number?, bossId: string?)
	local st = LionBoss.newState(seed, 100, bossId)
	local ctx = { X = 0, Category = policy.mount or "Steady", Mount = "Buffalo" }
	local log = { events = {}, counts = {}, stages = {}, order = {} }
	local t = 0
	local lateTrial = nil
	while t < (maxSeconds or 400) and not LionBoss.finished(st) do
		local events = LionBoss.step(st, 150, dt, ctx, cfg)
		for _, e in ipairs(events) do
			table.insert(log.events, e)
			log.counts[e.type] = (log.counts[e.type] or 0) + 1
			if e.type == "StageStart" then
				table.insert(log.stages, e.Stage)
			end
			table.insert(log.order, e.type)
			if (e.type == "Telegraph" or e.type == "Feint") and policy.dodge then
				ctx.X = freeLaneNear(e.Lanes, ctx.X)
			end
			if (e.type == "Trial" or e.type == "TrialStep") and policy.swap then
				if policy.swapDelay then
					lateTrial = { At = t + policy.swapDelay, Need = e.Need }
				else
					ctx.Category = e.Need
					ctx.Mount = "M_" .. e.Need
				end
			end
		end
		if lateTrial and t >= lateTrial.At then
			ctx.Category, ctx.Mount, lateTrial = lateTrial.Need, "M_" .. lateTrial.Need, nil
		end
		t += dt
	end
	log.time, log.state = t, st
	return log
end

-- joueur parfait : vainc le boss sans blessure -----------------------------------------------------------------------
local perfect = fight(11, { dodge = true, swap = true })
check("joueur parfait : Defeated", perfect.counts.Defeated == 1 and perfect.state.State == "won")
check("joueur parfait : aucune blessure", (perfect.counts.Wound or 0) == 0 and perfect.state.Hearts == C.Hearts)
check("joueur parfait : phases 1, 2, 3 dans l'ordre", table.concat(perfect.stages, ",") == "1,2,3")
check("joueur parfait : 2 pauses de phase", perfect.counts.PhaseBreak == 2)
local totalHp = 0
for _, phase in ipairs(C.Phases) do
	totalHp += phase.Hp
end
check(
	"joueur parfait : un degat par point de vie",
	perfect.counts.Damage == totalHp and perfect.state.Damage == totalHp
)
check("joueur parfait : Start une seule fois", perfect.counts.Start == 1)
check("joueur parfait : toutes les epreuves reussies", (perfect.counts.TrialResult or 0) == totalHp)
check("joueur parfait : changements de monture comptes", perfect.state.Swaps >= 3)
check("combat de duree raisonnable (30 a 200 s)", perfect.time > 30 and perfect.time < 200)
check("Defeated est le dernier evenement", perfect.order[#perfect.order] == "Defeated")
check(
	"etat terminal : plus aucun evenement",
	#LionBoss.step(perfect.state, 150, 1, { X = 0 }, cfg) == 0 and LionBoss.finished(perfect.state)
)
for seed = 1, 25 do
	local r = fight(seed, { dodge = true, swap = true })
	check(
		"joueur parfait, graine " .. seed .. " : victoire sans blessure",
		r.counts.Defeated == 1 and (r.counts.Wound or 0) == 0
	)
end

-- immobile et sans changer de monture : perd ----------------------------------------------------------------------
local idle = fight(5, { dodge = false, swap = false })
check(
	"joueur passif : PlayerDown",
	idle.counts.PlayerDown == 1 and idle.state.State == "lost" and (idle.counts.Defeated or 0) == 0
)
check("joueur passif : plus de coeur", idle.state.Hearts <= 0)

-- esquive sans changer de monture : les epreuves le tuent, le boss ne perd jamais de vie ----------------------------
local dodgeOnly = fight(5, { dodge = true, swap = false })
check(
	"esquive seule : perdu par les epreuves",
	dodgeOnly.counts.PlayerDown == 1 and dodgeOnly.events[#dodgeOnly.events - 1].Cause == "trial"
)
check("esquive seule : le boss n'est jamais touche", (dodgeOnly.counts.Damage or 0) == 0)
check("esquive seule : bloque en phase 1", #dodgeOnly.stages == 1)

-- changement de monture sans esquiver : les charges le tuent ------------------------------------------------------------
local swapOnly = fight(5, { dodge = false, swap = true })
check("monture seule : perdu", swapOnly.counts.PlayerDown == 1 and (swapOnly.counts.Defeated or 0) == 0)

-- monture changee trop tard : l'epreuve echoue (resolution a la fin du delai) ----------------------------------------------
local late = fight(5, { dodge = true, swap = true, swapDelay = 99 })
check("monture changee apres le delai : echec", late.counts.PlayerDown == 1 and (late.counts.Damage or 0) == 0)
local justInTime = fight(5, { dodge = true, swap = true, swapDelay = 1.0 })
check("monture changee dans le delai : victoire", justInTime.counts.Defeated == 1)

-- une seule monture lourde : reussit l'epreuve lourde puis echoue au reste ----------------------------------------------------
do
	local st = LionBoss.newState(3, 0)
	local ctx = { X = 0, Category = "Heavy", Mount = "Elephant" }
	local firstTrial, results = nil, {}
	local guard = 0
	while not LionBoss.finished(st) and guard < 60000 do
		guard += 1
		for _, e in ipairs(LionBoss.step(st, 1, dt, ctx, cfg)) do
			if e.type == "Telegraph" or e.type == "Feint" then
				ctx.X = freeLaneNear(e.Lanes, ctx.X)
			end
			if e.type == "TrialResult" then
				table.insert(results, e.Need .. ":" .. tostring(e.Ok))
			end
		end
	end
	check("monture lourde : Eboulement reussi", results[1] == "Heavy:true")
	check("monture lourde : Onde de choc (High) echoue", table.find(results, "High:false") ~= nil)
	check("monture lourde : ne gagne jamais", st.State == "lost")
end

-- comportements de phase --------------------------------------------------------------------------------------------------
do
	local aimedAll, aimedSeen = true, 0
	local feintSeen, feintDiffers = 0, 0
	local randomLanes, playerLane = {}, nil
	local st = LionBoss.newState(21, 0)
	local ctx = { X = LionBoss.laneCenter(2, cfg), Category = "Steady", Mount = "Buffalo" }
	local telegraphLanes
	local guard = 0
	while not LionBoss.finished(st) and guard < 90000 do
		guard += 1
		for _, e in ipairs(LionBoss.step(st, 1, dt, ctx, cfg)) do
			if e.type == "Telegraph" then
				telegraphLanes = e.Lanes
				if e.Stage == 2 then
					aimedSeen += 1
					aimedAll = aimedAll and table.find(e.Lanes, LionBoss.laneAt(ctx.X, cfg)) ~= nil
					check("phase 2 : annonce visee Aim=aimed", e.Aim == "aimed")
				elseif e.Stage == 1 then
					check("phase 1 : annonce au hasard Aim=random", e.Aim == "random")
				end
				ctx.X = freeLaneNear(e.Lanes, ctx.X)
			elseif e.type == "Feint" then
				feintSeen += 1
				if table.concat(e.Lanes, ",") ~= table.concat(telegraphLanes, ",") then
					feintDiffers += 1
				end
				check("feinte : couloirs equitables", LionBoss.fair(e.Lanes, cfg))
				ctx.X = freeLaneNear(e.Lanes, ctx.X)
			elseif e.type == "Trial" or e.type == "TrialStep" then
				ctx.Category = e.Need
			end
		end
	end
	check("phase 2 : charges visees sur le couloir du joueur", aimedSeen >= 2 and aimedAll)
	check("phase 3 : feintes emises", feintSeen >= 1)
	check("phase 3 : la feinte change les couloirs", feintDiffers >= 1)
end

-- hurlement : trois epreuves differentes enchainees ---------------------------------------------------------------------------
do
	local steps = {}
	for _, e in ipairs(perfect.events) do
		if (e.type == "Trial" or e.type == "TrialStep") and e.Id == "Hurlement" then
			table.insert(steps, e.Need)
		end
	end
	check("hurlement : Heavy, High, Swift dans l'ordre", table.concat(steps, ",") == "Heavy,High,Swift")
end

-- invulnerabilite : une seule blessure par charge, et apres une blessure pendant Invuln ---------------------------------------------
do
	local st = LionBoss.newState(9, 0)
	local ctx = { X = 0, Category = "Steady", Mount = "Buffalo" }
	local wounds, lanesNow = 0, nil
	local guard = 0
	-- reste immobile jusqu'a la premiere charge touchant le couloir du joueur, puis compte les blessures de cette charge
	while st.State ~= "lost" and guard < 20000 and wounds == 0 do
		guard += 1
		for _, e in ipairs(LionBoss.step(st, 1, dt, ctx, cfg)) do
			if e.type == "Wound" then
				wounds += 1
			end
		end
	end
	check("immobile : blesse au moins une fois", wounds >= 1 and st.Hearts == C.Hearts - 1)
	check("blessure : invulnerabilite posee", st.Invuln > 0 or st.State ~= "active")
end

-- invulnerabilite directe : une charge ne blesse pas deux fois dans la fenetre Invuln ; une epreuve ratee blesse toujours
do
	local st = LionBoss.newState(1, 0)
	st.State, st.Stage, st.Hp = "active", 1, 3
	local x3 = LionBoss.laneCenter(3, cfg)
	local ctx = { X = x3, Category = "Steady", Mount = "Buffalo" }
	st.Attack, st.Timer = { Kind = "charge", Lanes = { 3 }, Hit = false, Active = 5 }, 5
	LionBoss.step(st, 150, dt, ctx, cfg)
	check("invulnerabilite : premiere charge = 1 coeur perdu", st.Hearts == C.Hearts - 1 and st.Invuln > 0)
	st.Attack.Hit = false
	LionBoss.step(st, 150, dt, ctx, cfg)
	check("invulnerabilite : deuxieme charge dans la fenetre = aucun coeur perdu", st.Hearts == C.Hearts - 1)
	st.Invuln = 0
	st.Attack.Hit = false
	LionBoss.step(st, 150, dt, ctx, cfg)
	check("invulnerabilite terminee : le coeur suivant est perdu", st.Hearts == C.Hearts - 2)
	local t = LionBoss.newState(1, 0)
	t.State, t.Stage, t.Hp, t.Invuln = "trial", 1, 3, 1
	t.Attack, t.Timer = { Kind = "trial", Id = "T", Steps = { "Heavy" }, Step = 1, StepTime = 4 }, 0.01
	LionBoss.step(t, 150, 0.02, { X = 0, Category = "Steady" }, cfg)
	check("epreuve ratee : blesse meme sous invulnerabilite", t.Hearts == C.Hearts - 1)
end

-- victoire : recompenses ---------------------------------------------------------------------------------------------------------------
do
	local data = { Coins = 100, CoinsEarned = 50, Trophies = {}, ExclusiveAnimals = {}, JungleUnlocked = false }
	check("premiere victoire detectee", LionBoss.firstClear(data))
	local r = LionBoss.applyVictory(data, cfg)
	local R = LionBoss.REWARD
	-- lot 4 : la premiere victoire du boss final ne paie rien ici (c'est la recompense du niveau 5, LevelRewards)
	check(
		"premiere victoire : aucun bonus de boss (recompense du niveau 5)",
		r.First and R.FirstBonus == 0 and r.Coins == 0 and data.Coins == 100
	)
	check("premiere victoire : trophee", table.find(data.Trophies, R.Trophy) ~= nil and r.Trophy == R.Trophy)
	check(
		"premiere victoire : animal exclusif",
		table.find(data.ExclusiveAnimals, R.Animal) ~= nil and r.Animal == R.Animal
	)
	check("premiere victoire : jungle debloquee", data.JungleUnlocked == true and r.JungleUnlocked)
	check("victoire effectuee : plus de premiere victoire", not LionBoss.firstClear(data))
	local coinsBefore = data.Coins
	local r2 = LionBoss.applyVictory(data, cfg)
	check("victoire suivante : pieces seulement", not r2.First and r2.Coins == 200 and data.Coins == coinsBefore + 200)
	check("victoire suivante : ni doublon de trophee ni d'animal", #data.Trophies == 1 and #data.ExclusiveAnimals == 1)
	check("victoire suivante : jungle reste ouverte", data.JungleUnlocked == true)
	local rich = { Coins = 1e12 - 1, Trophies = { "LionAncestral" } }
	LionBoss.applyVictory(rich, cfg)
	check("pieces plafonnees", rich.Coins == LionBoss.MAX_COINS)
	local bare = {}
	local rb = LionBoss.applyVictory(bare, nil)
	check(
		"profil minimal : recompenses sans erreur",
		rb.First and bare.Coins == LionBoss.REWARD.FirstBonus and bare.JungleUnlocked
	)
end

-- le profil sait stocker les recompenses ---------------------------------------------------------------------------------------------
do
	local d = Profile.default()
	check(
		"profil par defaut : jungle fermee, aucun trophee",
		d.JungleUnlocked == false and #d.Trophies == 0 and #d.ExclusiveAnimals == 0
	)
	LionBoss.applyVictory(d, cfg)
	local clean = Profile.sanitize(d)
	check(
		"sanitize conserve jungle, trophee et animal",
		clean.JungleUnlocked == true
			and clean.Trophies[1] == "LionAncestral"
			and clean.ExclusiveAnimals[1] == "LionAncestral"
	)
	check(
		"sanitize : jungle non booleenne refusee",
		Profile.sanitize({ JungleUnlocked = "oui" }).JungleUnlocked == false
			and Profile.sanitize({ JungleUnlocked = 1 }).JungleUnlocked == false
	)
	check(
		"sanitize : listes invalides vides",
		#Profile.sanitize({ Trophies = 5, ExclusiveAnimals = "x" }).Trophies == 0
	)
	check(
		"serveur seul : champs proteges",
		Profile.SERVER_ONLY.JungleUnlocked and Profile.SERVER_ONLY.Trophies and Profile.SERVER_ONLY.ExclusiveAnimals
	)
	local reverted = Profile.sanitize(d)
	reverted.JungleUnlocked = false
	check("transition : la jungle ne se referme pas", not (Profile.validateTransition(d, reverted)))
	local lost = Profile.sanitize(d)
	lost.Trophies = {}
	check("transition : un trophee ne se perd pas", not (Profile.validateTransition(d, lost)))
	check("transition : victoire acceptee", (Profile.validateTransition(Profile.default(), Profile.sanitize(d))))
end

-- acces a la jungle ----------------------------------------------------------------------------------------------------------------------
do
	local locked = Access.zones(cfg, { JungleUnlocked = false })
	check("jungle fermee : savane seule", #locked == 1 and locked[1] == "Savanna")
	check("donnees absentes : savane seule", #Access.zones(cfg, nil) == 1 and #Access.zones(cfg, {}) == 1)
	check(
		"drapeau non booleen ignore",
		#Access.zones(cfg, { JungleUnlocked = "true" }) == 1 and #Access.zones(cfg, { JungleUnlocked = 1 }) == 1
	)
	local open = Access.zones(cfg, { JungleUnlocked = true })
	check("jungle ouverte : savane puis jungle", #open == 2 and open[1] == "Savanna" and open[2] == "Jungle")
	local Segments = require("../src/ReplicatedStorage/WildRush/Segments")
	local lockedCfg, openCfg =
		Access.config(cfg, { JungleUnlocked = false }), Access.config(cfg, { JungleUnlocked = true })
	check(
		"config : le reste de GameConfig est lu",
		lockedCfg.LaneCount == cfg.LaneCount and lockedCfg.Obstacles == cfg.Obstacles
	)
	local onlySavanna, sawJungle = true, false
	for index = 0, 80 do
		onlySavanna = onlySavanna and Segments.zoneAtIndex(index, lockedCfg) == "Savanna"
		sawJungle = sawJungle or Segments.zoneAtIndex(index, openCfg) == "Jungle"
	end
	check("jungle fermee : aucun segment de jungle sur 80 segments", onlySavanna)
	check("jungle ouverte : des segments de jungle apparaissent", sawJungle)
	local gen = Segments.newGenerator(77, AnimalConfig.Animals, lockedCfg, nil)
	local allSavanna = true
	for _ = 1, 60 do
		allSavanna = allSavanna and gen:Next().Zone == "Savanna"
	end
	check("generateur de piste : jungle fermee = savane seule", allSavanna)
	local genOpen = Segments.newGenerator(77, AnimalConfig.Animals, openCfg, nil)
	local jungleSegs = 0
	for _ = 1, 60 do
		if genOpen:Next().Zone == "Jungle" then
			jungleSegs += 1
		end
	end
	check("generateur de piste : jungle ouverte = segments de jungle", jungleSegs > 0)
end

-- apparition du boss : niveau 5 valide SAUF « boss vaincu » (sinon le boss ne pourrait jamais apparaitre) -------------------------
do
	local Objectives = require("../src/ReplicatedStorage/WildRush/Objectives")
	local Tables = require("../src/ReplicatedStorage/WildRush/ProgressionTables")
	local level5 = Tables.Legacy.Savanna.Levels[5]
	-- cible d'especes de l'ancienne table : 10 (spec), plafonnee au catalogue s'il en modelise moins (le plafond ne fait
	-- que baisser : avec 11 especes de savane au catalogue, la cible reste 10)
	local savTarget = math.min(10, Tables.modeledSavannaSpecies())
	local stats = {
		Explorations = 10,
		SpeciesCaptured = 10,
		SpeciesDiscovered = 10,
		BossDefeated = false,
		RunMax = { DistinctAnimals = 4, Distance = 0, Swaps = 0 },
	}
	check("niveau 5 complet impossible sans boss vaincu", not Objectives.levelStatus(level5, stats).Done)
	check("boss debloque : niveau 5 rempli hors boss", Objectives.doneExcept(level5, stats, "BossDefeated"))
	local short = {
		Explorations = 9,
		SpeciesCaptured = 10,
		SpeciesDiscovered = 10,
		BossDefeated = false,
		RunMax = { DistinctAnimals = 4, Distance = 0, Swaps = 0 },
	}
	check("boss verrouille : 9 explorations sur 10", not Objectives.doneExcept(level5, short, "BossDefeated"))
	local noCapture = {
		Explorations = 10,
		SpeciesCaptured = savTarget - 1,
		BossDefeated = false,
		RunMax = { DistinctAnimals = 4, Distance = 0, Swaps = 0 },
	}
	check(
		"boss verrouille : une espece capturee de moins que la cible",
		not Objectives.doneExcept(level5, noCapture, "BossDefeated")
	)
	-- repli 5 especes : un joueur ayant decouvert et capture les 5 especes modelisees debloque le boss
	local Catalog = require("../src/ReplicatedStorage/WildRush/Catalog")
	local modeled = savTarget
	local five = {
		Explorations = 10,
		SpeciesCaptured = modeled,
		SpeciesDiscovered = modeled,
		BossDefeated = false,
		RunMax = { DistinctAnimals = 4, Distance = 0, Swaps = 0 },
	}
	check(
		"repli : le boss est atteignable avec les especes modelisees",
		modeled <= #Catalog.Species and Objectives.doneExcept(level5, five, "BossDefeated")
	)
	local four = {
		Explorations = 10,
		SpeciesCaptured = modeled - 1,
		SpeciesDiscovered = modeled,
		BossDefeated = false,
		RunMax = { DistinctAnimals = 4, Distance = 0, Swaps = 0 },
	}
	check(
		"repli : une espece capturee de moins garde le boss verrouille",
		not Objectives.doneExcept(level5, four, "BossDefeated")
	)
	stats.BossDefeated = true
	check("apres victoire : niveau 5 complet", Objectives.levelStatus(level5, stats).Done)
end

-- fusion de sauvegarde : jungle et trophees ne reculent jamais ---------------------------------------------------------------------
do
	local SaveMerge = require("../src/ReplicatedStorage/WildRush/SaveMerge")
	local stored = Profile.default()
	LionBoss.applyVictory(stored, cfg)
	local mine = Profile.default() -- session ouverte avant la victoire (autre serveur) : ne connait ni jungle ni trophee
	local merged = SaveMerge.merge(Profile, mine, stored)
	check("fusion : la jungle reste ouverte", merged ~= nil and merged.JungleUnlocked == true)
	check(
		"fusion : trophee et animal exclusif conserves",
		merged ~= nil and merged.Trophies[1] == "LionAncestral" and merged.ExclusiveAnimals[1] == "LionAncestral"
	)
	local back = SaveMerge.merge(Profile, stored, Profile.default())
	check(
		"fusion : ecriture avec victoire sur un ancien profil",
		back ~= nil and back.JungleUnlocked == true and #back.Trophies == 1
	)
end

-- plusieurs boss par ile : Buffle alpha, Eléphant ancestral, Lion ancestral ----------------------------------------------------------
do
	local Roster = require("../src/ReplicatedStorage/WildRush/BossRoster")
	local list = Roster.list("Savanna")
	check("savane : 3 boss (entre 2 et 3 par ile)", #list == 3)
	check(
		"savane : niveaux 3, 4, 5 dans l'ordre, Lion en dernier",
		list[1].Level == 3
			and list[2].Level == 4
			and list[3].Level == 5
			and list[3].Boss == "LionAncestral"
			and Roster.final("Savanna") == "LionAncestral"
	)
	local trophies, species = {}, {}
	for _, entry in ipairs(list) do
		local b = LionBoss.BOSSES[entry.Boss]
		check(
			entry.Boss .. " : configuration complete",
			b ~= nil
				and b.Id == entry.Boss
				and #b.Phases >= 2
				and b.Hearts >= 3
				and b.Reward.Coins > 0
				and b.Reward.Trophy ~= nil
				and b.StageColors ~= nil
		)
		check(
			entry.Boss .. " : trophee et animal exclusifs uniques",
			not trophies[b.Reward.Trophy] and not trophies[b.Reward.Animal]
		)
		trophies[b.Reward.Trophy], trophies[b.Reward.Animal] = true, true
		check(entry.Boss .. " : espece de savane", animals[b.Species] ~= nil and animals[b.Species].Zone == "Savanna")
		species[b.Species] = true
		check(
			entry.Boss .. " : seul le dernier ouvre la jungle",
			(b.Reward.Unlocks == "Jungle") == (entry.Boss == "LionAncestral")
		)
		for _, phase in ipairs(b.Phases) do
			for _, spec in ipairs(phase.Pattern) do
				if spec.Kind == "trial" then
					for _, need in ipairs(spec.Steps) do
						check(
							entry.Boss .. " / " .. spec.Id .. " : " .. need .. " a un renfort",
							LionBoss.REINFORCEMENT[need] ~= nil
						)
					end
				end
			end
		end
		local perfect = fight(31, { dodge = true, swap = true }, 400, entry.Boss)
		check(
			entry.Boss .. " : joueur parfait vainc sans blessure",
			perfect.counts.Defeated == 1 and (perfect.counts.Wound or 0) == 0
		)
		check(entry.Boss .. " : toutes ses phases jouees", #perfect.stages == #b.Phases)
		local idle = fight(31, { dodge = false, swap = false }, 400, entry.Boss)
		check(entry.Boss .. " : joueur passif perd", idle.counts.PlayerDown == 1)
		local noSwap = fight(31, { dodge = true, swap = false }, 400, entry.Boss)
		check(
			entry.Boss .. " : sans changer de monture, le boss ne tombe jamais",
			noSwap.counts.PlayerDown == 1 and (noSwap.counts.Damage or 0) == 0
		)
		for seed = 1, 10 do
			local r = fight(seed, { dodge = true, swap = true }, 400, entry.Boss)
			check(
				entry.Boss .. " graine " .. seed .. " : victoire sans blessure",
				r.counts.Defeated == 1 and (r.counts.Wound or 0) == 0
			)
		end
		local st = LionBoss.newState(1, 0, entry.Boss)
		check(
			entry.Boss .. " : l'etat porte sa configuration",
			st.Config == b and st.Hearts == b.Hearts and st.BossId == entry.Boss
		)
	end
	check("boss differents sur des especes differentes", species.Buffalo and species.Elephant and species.Lion)
	check("boss inconnu : repli sur le Lion", LionBoss.newState(1, 0, "Inconnu").BossId == "LionAncestral")

	-- recompenses par boss : trophee propre ; la jungle seulement avec le Lion
	local data = Profile.default()
	local r1 = LionBoss.applyVictory(data, cfg, "BuffleAlpha")
	check(
		"Buffle alpha : pieces + trophee + animal, pas de jungle",
		r1.First
			and r1.Boss == "BuffleAlpha"
			and r1.Coins == 300
			and not data.JungleUnlocked
			and table.find(data.Trophies, "BuffleAlpha") ~= nil
			and table.find(data.ExclusiveAnimals, "BuffleAlpha") ~= nil
	)
	check(
		"Buffle alpha vaincu : le Lion reste a faire",
		LionBoss.firstClear(data, "LionAncestral") and not LionBoss.firstClear(data, "BuffleAlpha")
	)
	local r2 = LionBoss.applyVictory(data, cfg, "BuffleAlpha")
	check(
		"Buffle alpha rejoue : pieces seulement (defi facultatif, 100)",
		not r2.First and r2.Coins == 100 and #data.Trophies == 1
	)
	LionBoss.applyVictory(data, cfg, "ElephantAncestral")
	check(
		"Eléphant ancestral : trophee, pas de jungle",
		table.find(data.Trophies, "ElephantAncestral") ~= nil and not data.JungleUnlocked
	)
	local r3 = LionBoss.applyVictory(data, cfg, "LionAncestral")
	check(
		"Lion ancestral : jungle ouverte a la premiere victoire",
		r3.First
			and data.JungleUnlocked == true
			and r3.JungleUnlocked
			and #data.Trophies == 3
			and #data.ExclusiveAnimals == 3
	)
	check("profil assaini : 3 trophees conserves", #Profile.sanitize(data).Trophies == 3)

	-- boss propose : premier debloque non vaincu, puis rejeu du dernier debloque
	local function doneUpTo(n)
		return function(level)
			return level <= n
		end
	end
	local function trophyOf(id)
		return LionBoss.BOSSES[id].Reward.Trophy
	end
	local b0 = Roster.next("Savanna", doneUpTo(2), trophyOf, {})
	check("niveau 2 : aucun boss", b0 == nil)
	local b1, s1 = Roster.next("Savanna", doneUpTo(3), trophyOf, {})
	check("niveau 3 : Buffle alpha (nouveau)", b1 == "BuffleAlpha" and s1 == "new")
	local b1r, s1r = Roster.next("Savanna", doneUpTo(3), trophyOf, { "BuffleAlpha" })
	check("niveau 3, Buffle vaincu : rejeu du Buffle", b1r == "BuffleAlpha" and s1r == "replay")
	local b2, s2 = Roster.next("Savanna", doneUpTo(4), trophyOf, { "BuffleAlpha" })
	check("niveau 4 : Eléphant ancestral (nouveau)", b2 == "ElephantAncestral" and s2 == "new")
	local b3, s3 = Roster.next("Savanna", doneUpTo(5), trophyOf, { "BuffleAlpha", "ElephantAncestral" })
	check("niveau 5 : Lion ancestral (nouveau)", b3 == "LionAncestral" and s3 == "new")
	local b3b = Roster.next("Savanna", doneUpTo(5), trophyOf, { "ElephantAncestral" })
	check("niveau 5 sans trophee du Buffle : le boss final ne l'exige plus (defis facultatifs)", b3b == "LionAncestral")
	local b3c, s3c = Roster.next("Savanna", doneUpTo(5), trophyOf, { "LionAncestral" })
	check("boss final vaincu : le defi facultatif reste propose", b3c == "BuffleAlpha" and s3c == "new")
	local b4, s4 =
		Roster.next("Savanna", doneUpTo(5), trophyOf, { "BuffleAlpha", "ElephantAncestral", "LionAncestral" })
	check("tous vaincus : rejeu du Lion", b4 == "LionAncestral" and s4 == "replay")
	check(
		"ile inconnue : rien",
		Roster.next("Atlantis", doneUpTo(5), trophyOf, {}) == nil and Roster.final("Atlantis") == nil
	)
end

-- tous les boss de toutes les iles ---------------------------------------------------------------------------------------------------
do
	local Roster = require("../src/ReplicatedStorage/WildRush/BossRoster")
	local BossDefs = require("../src/ReplicatedStorage/WildRush/BossDefs")
	local Dex = require("../src/ReplicatedStorage/WildRush/Dex")
	local SINGLE_BOSS = { Desert = true, PurpleCanyon = true, Snow = true }
	local ids, trophies, animalsOwned, total = {}, {}, {}, 0
	local inDex = {}
	for _, id in ipairs(Dex.IslandOrder) do
		inDex[id] = true
	end
	-- lot 3 « iles » : la chaine (BossDefs.IslandOrder) = les 5 iles de progression ; l'Antique n'est pas une region du Dex
	-- (Olympe + Grande Muraille) : ses regions doivent y etre. Tous les boss enregistres : chaine + sommeil + iles futures.
	local Islands = require("../src/ReplicatedStorage/WildRush/Islands")
	local bossIslandsExist = true
	for _, id in ipairs(BossDefs.AllIslands) do
		for _, region in ipairs(Islands.isActive(id) and Islands.zonesOf(id) or { id }) do
			if not inDex[region] then
				bossIslandsExist = false
			end
		end
	end
	check(
		"chaine des boss = iles de progression",
		table.concat(BossDefs.IslandOrder, ",") == "Savanna,Jungle,Glacier,Polar,Antique"
	)
	check(
		"iles avec boss : regions presentes dans le Dex (5 iles de la chaine + 3 en sommeil + 4 futures)",
		bossIslandsExist and #BossDefs.AllIslands == 12
	)
	for _, island in ipairs(BossDefs.AllIslands) do
		local list = Roster.list(island)
		-- Desert, Canyon violet et Neige : un seul boss, le boss ancestral final de niveau 5 (decision de design)
		if SINGLE_BOSS[island] then
			check(island .. " : un seul boss, niveau 5", #list == 1 and list[1].Level == 5)
		else
			check(
				island .. " : 3 boss aux niveaux 3, 4, 5",
				#list == 3 and list[1].Level == 3 and list[2].Level == 4 and list[3].Level == 5
			)
		end
		local nextIsland = BossDefs.nextIsland(island) -- nil hors chaine (sommeil, futures) et pour l'Antique
		for position, entry in ipairs(list) do
			total += 1
			local b = LionBoss.BOSSES[entry.Boss]
			check(entry.Boss .. " : configuration presente", b ~= nil and b.Id == entry.Boss and not ids[entry.Boss])
			ids[entry.Boss] = true
			if b then
				check(entry.Boss .. " : ile", b.Island == island)
				check(
					entry.Boss .. " : espece du Dex rattachee a l'ile",
					Dex.speciesById(b.Species) ~= nil and Islands.ofZone(Dex.speciesById(b.Species).Island) == island
				)
				check(
					entry.Boss .. " : trophee et animal exclusifs uniques",
					not trophies[b.Reward.Trophy] and not animalsOwned[b.Reward.Animal]
				)
				trophies[b.Reward.Trophy], animalsOwned[b.Reward.Animal] = true, true
				check(
					entry.Boss .. " : au moins 2 phases, 3 coeurs, pieces",
					#b.Phases >= 2
						and b.Hearts >= 3
						and b.Reward.Coins > 0
						and b.Reward.FirstBonus >= 0
						and (b.Reward.FirstBonus == 0) == (entry.Level == 5 or entry.Boss == "LionAncestral")
				)
				check(entry.Boss .. " : couleurs de phase", type(b.StageColors) == "table" and #b.StageColors >= 2)
				local isFinal = position == #list
				check(
					entry.Boss .. " : seul le dernier boss ouvre l'ile suivante",
					(b.Reward.Unlocks ~= nil) == (isFinal and nextIsland ~= nil)
						and (not isFinal or b.Reward.Unlocks == nextIsland)
				)
				for _, phase in ipairs(b.Phases) do
					for _, spec in ipairs(phase.Pattern) do
						check(entry.Boss .. " : attaque valide", spec.Kind == "charge" or spec.Kind == "trial")
						if spec.Kind == "charge" then
							check(
								entry.Boss .. " : charge 2 ou 3 couloirs, preavis >= 1 s",
								spec.Lanes >= 2 and spec.Lanes <= 3 and spec.Telegraph >= 1.0
							)
						else
							check(
								entry.Boss .. " : epreuve 1 a 3 etapes, delai >= 2,4 s",
								#spec.Steps >= 1 and #spec.Steps <= 3 and spec.StepTime >= 2.4
							)
							for _, need in ipairs(spec.Steps) do
								check(
									entry.Boss .. " : " .. need .. " a un renfort",
									LionBoss.REINFORCEMENT[need] ~= nil
								)
							end
						end
					end
				end
				if island ~= "Savanna" then
					local perfect = fight(41, { dodge = true, swap = true }, 400, entry.Boss)
					check(
						entry.Boss .. " : joueur parfait vainc sans blessure",
						perfect.counts.Defeated == 1
							and (perfect.counts.Wound or 0) == 0
							and #perfect.stages == #b.Phases
					)
					local passive = fight(41, { dodge = false, swap = false }, 400, entry.Boss)
					check(entry.Boss .. " : joueur passif perd", passive.counts.PlayerDown == 1)
					local noSwap = fight(41, { dodge = true, swap = false }, 400, entry.Boss)
					check(
						entry.Boss .. " : sans changer de monture, le boss ne tombe jamais",
						noSwap.counts.PlayerDown == 1 and (noSwap.counts.Damage or 0) == 0
					)
					for seed = 1, 4 do
						local r = fight(seed, { dodge = true, swap = true }, 400, entry.Boss)
						check(
							entry.Boss .. " graine " .. seed .. " : victoire sans blessure",
							r.counts.Defeated == 1 and (r.counts.Wound or 0) == 0
						)
					end
				end
			end
		end
	end
	-- lot 3 : 5 iles de la chaine x 3 (Antique : Minotaure alpha, Kirin ancestral, Hydre ancestrale crees) + 3 en sommeil
	-- (un boss chacune, conserves) + 4 iles futures x 3 = 30 (avant : 27 sur 8 iles + 3)
	check("30 boss au total (5 iles x 3, 3 en sommeil x 1, 4 futures x 3)", total == 30)
	check("les 30 trophees tiennent dans le profil (32)", total <= 32)
	-- difficulte croissante : pieces et preavis
	local junglePhase = LionBoss.BOSSES.GorillaAlpha.Phases[1].Pattern[1].Telegraph
	local oceanPhase = LionBoss.BOSSES.HammerheadAlpha.Phases[1].Pattern[1].Telegraph
	check("l'ile suivante est plus dure (preavis plus court)", oceanPhase < junglePhase)
	check(
		"les pieces montent avec l'ile",
		LionBoss.BOSSES.HammerheadAlpha.Reward.Coins > LionBoss.BOSSES.GorillaAlpha.Reward.Coins
	)
	-- victoire sur le dernier boss d'une ile : ile suivante enregistree
	local d = Profile.default()
	local r = LionBoss.applyVictory(d, cfg, "AnacondaAncestral")
	-- lot 3 : l'ile 3 est Glacier (Montagnes glacees), plus Desert
	check(
		"dernier boss de jungle : Glacier ouvert (ordre de course)",
		r.Unlocks == "Glacier" and table.find(d.UnlockedIslands, "Glacier") ~= nil and not d.JungleUnlocked
	)
	LionBoss.applyVictory(d, cfg, "AnacondaAncestral")
	check("victoire rejouee : pas de doublon d'ile", #d.UnlockedIslands == 1)
	local d2 = Profile.default()
	local rl = LionBoss.applyVictory(d2, cfg, "LionAncestral")
	check(
		"Lion : jungle (drapeau) et liste des iles",
		d2.JungleUnlocked and table.find(d2.UnlockedIslands, "Jungle") ~= nil and rl.Unlocks == "Jungle"
	)
	local rOcean = LionBoss.applyVictory(Profile.default(), cfg, "GiantSquidAncestral")
	check("dernier boss d'une ile future : aucune ile a ouvrir", rOcean.Unlocks == nil)
	check(
		"Hydre ancestrale (boss final du jeu) : aucune ile a ouvrir",
		LionBoss.applyVictory(Profile.default(), cfg, "HydraAncestral").Unlocks == nil
	)
	check(
		"boss d'une ile en sommeil (Oryx) : n'ouvre plus rien",
		LionBoss.applyVictory(Profile.default(), cfg, "OryxAncestral").Unlocks == nil
	)
	check(
		"profil : UnlockedIslands assaini et fusionne",
		#Profile.sanitize(d).UnlockedIslands == 1
			and Profile.SERVER_ONLY.UnlockedIslands
			and not (Profile.validateTransition(d, Profile.default()))
	)
	local SaveMerge = require("../src/ReplicatedStorage/WildRush/SaveMerge")
	local merged = SaveMerge.merge(Profile, Profile.default(), d)
	check(
		"fusion : les iles ouvertes ne reculent jamais",
		merged ~= nil and table.find(merged.UnlockedIslands, "Glacier") ~= nil
	)
end

print(string.format("lionboss : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
