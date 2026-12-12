-- LionBoss : combat du Lion ancestral en 3 phases (logique PURE : aucun service Roblox, aucun temps client).
--
-- Principe
--   * Le joueur a Hearts coeurs. Il perd un coeur quand une charge le touche ou qu'une epreuve de monture echoue.
--   * Le boss perd un point de vie (Hp) a chaque EPREUVE reussie. Les charges ne blessent jamais le boss : elles
--     obligent a esquiver (deplacement lateral) pendant qu'on prepare la monture de l'epreuve suivante.
--   * Epreuve = attaque speciale annoncee avec un delai : le joueur doit etre sur une monture de la categorie
--     demandee (Heavy, High, Swift) au moment ou le delai se termine. Il faut donc changer de monture (saut-lasso)
--     PENDANT le combat ; le serveur fait apparaitre une monture de renfort de la bonne categorie.
--   * Chaque phase change le comportement des charges (Aim) et l'attaque speciale :
--       Phase 1 « La chasse »   : charges sur des couloirs au hasard ; special Eboulement (Heavy).
--       Phase 2 « La traque »   : charges visees sur le couloir du joueur ; special Onde de choc (High).
--       Phase 3 « La furie »    : charges a feinte (les couloirs changent a mi-annonce) ; special Hurlement :
--                                 trois epreuves enchainees Heavy -> High -> Swift.
--   * Defaite : PlayerDown (plus de coeur). Victoire : Defeated, une seule fois par combat.
--
-- Cycle : idle -> intro -> gap -> (telegraph -> active | trial) -> gap ... -> phasebreak -> gap ... -> won | lost.
-- Le serveur appelle LionBoss.step(etat, distance, dt, ctx) ; ctx = { X = x lateral, Category = categorie de la monture,
-- Mount = nom de la monture }. Les durees sont des donnees (LionBoss.CONFIG), modifiables par les tests.
local BossDefs
if script and script.Parent then
	BossDefs = require(script.Parent:WaitForChild("BossDefs"))
else
	BossDefs = require("./BossDefs")
end

local LionBoss = {}

-- Refonte B (R22) : le boss n'est plus « vaincu en 2 secondes ». Quand ses points de vie tombent a 0, il faut le CAPTURER :
-- rester en selle (au sol, sans sauter) CAPTURE_TIME secondes, avec le meme cercle de chargement que les animaux (client
-- TameRing, grand anneau). Sauter ou tomber remet le cercle a zero (CaptureReset). Complete => Defeated (« BOSS CAPTURE ! »),
-- recompenses inchangees (applyVictory). ctx.Mounted = false pendant un saut ; nil = en selle (tests historiques).
LionBoss.CAPTURE_TIME = 10

LionBoss.CONFIG = {
	Id = "LionAncestral",
	Name = "Lion ancestral",
	Species = "Lion",
	Height = 9,
	StageColors = { { 190, 40, 30 }, { 130, 50, 190 }, { 245, 245, 235 } },
	Reward = {
		Coins = 200, -- rejeu : 200 x mult. d'ile (Savane = 1)
		FirstBonus = 0, -- premiere victoire : recompense du niveau 5 (LevelRewards), pas de bonus de boss en plus
		Trophy = "LionAncestral", -- identifiant du trophee (Profile.Trophies)
		Animal = "LionAncestral", -- identifiant de l'animal exclusif (Profile.ExclusiveAnimals)
		AnimalName = "Lion ancestral",
		Unlocks = "Jungle", -- seul le dernier boss de la savane ouvre l'ile suivante
	},
	Hearts = 3,
	Invuln = 1.5, -- secondes d'invulnerabilite aux charges apres une blessure
	IntroTime = 2.5,
	PhaseBreak = 3, -- pause entre deux phases : le boss rugit, aucune attaque (temps pour changer de monture)
	Gap = 0.9, -- pause entre deux attaques
	Phases = {
		{
			Id = 1,
			Name = "La chasse",
			Behaviour = "Hasard",
			Hp = 3,
			Pattern = {
				{ Kind = "charge", Lanes = 2, Aim = "random", Telegraph = 1.4, Active = 0.45 },
				{ Kind = "charge", Lanes = 3, Aim = "random", Telegraph = 1.3, Active = 0.45 },
				{ Kind = "trial", Id = "Eboulement", Steps = { "Heavy" }, StepTime = 4 },
			},
		},
		{
			Id = 2,
			Name = "La traque",
			Behaviour = "Visee",
			Hp = 3,
			Pattern = {
				{ Kind = "charge", Lanes = 3, Aim = "aimed", Telegraph = 1.1, Active = 0.45 },
				{ Kind = "charge", Lanes = 3, Aim = "aimed", Telegraph = 1.0, Active = 0.45 },
				{ Kind = "trial", Id = "OndeDeChoc", Steps = { "High" }, StepTime = 3.5 },
			},
		},
		{
			Id = 3,
			Name = "La furie ancestrale",
			Behaviour = "Feinte",
			Hp = 4,
			Pattern = {
				{ Kind = "charge", Lanes = 3, Aim = "feint", Telegraph = 1.3, Active = 0.45 },
				{ Kind = "trial", Id = "Hurlement", Steps = { "Heavy", "High", "Swift" }, StepTime = 2.6 },
				{ Kind = "charge", Lanes = 3, Aim = "feint", Telegraph = 1.2, Active = 0.45 },
				{ Kind = "trial", Id = "CoupFinal", Steps = { "Swift" }, StepTime = 3 },
			},
		},
	},
}

-- Boss de l'ile : chacun est une table de configuration (mêmes champs que le Lion). Le Lion est le dernier de la savane.
-- Durees et points de vie = DEFAUT a regler au playtest.
LionBoss.BOSSES = { LionAncestral = LionBoss.CONFIG }
LionBoss.BOSSES.BuffleAlpha = {
	Id = "BuffleAlpha",
	Name = "Buffle alpha",
	Species = "Buffalo",
	Height = 8,
	StageColors = { { 150, 90, 40 }, { 220, 120, 30 } },
	Hearts = 4,
	Invuln = 1.5,
	IntroTime = 2.5,
	PhaseBreak = 3,
	Gap = 1.0,
	Reward = {
		Coins = 100, -- rejeu de defi facultatif : 100 x mult. d'ile
		FirstBonus = 300, -- niveau 3 : 300 x mult. d'ile
		Trophy = "BuffleAlpha",
		Animal = "BuffleAlpha",
		AnimalName = "Buffle alpha",
	},
	Phases = {
		{
			Id = 1,
			Name = "La poussée",
			Behaviour = "Hasard",
			Hp = 2,
			Pattern = {
				{ Kind = "charge", Lanes = 2, Aim = "random", Telegraph = 1.6, Active = 0.45 },
				{ Kind = "trial", Id = "Elan", Steps = { "Swift" }, StepTime = 4.5 },
			},
		},
		{
			Id = 2,
			Name = "Le piétinement",
			Behaviour = "Visee",
			Hp = 3,
			Pattern = {
				{ Kind = "charge", Lanes = 2, Aim = "aimed", Telegraph = 1.3, Active = 0.45 },
				{ Kind = "charge", Lanes = 2, Aim = "random", Telegraph = 1.3, Active = 0.45 },
				{ Kind = "trial", Id = "Pietinement", Steps = { "Heavy" }, StepTime = 4 },
			},
		},
	},
}
LionBoss.BOSSES.ElephantAncestral = {
	Id = "ElephantAncestral",
	Name = "Éléphant ancestral",
	Species = "Elephant",
	Height = 11,
	StageColors = { { 120, 130, 150 }, { 70, 110, 200 }, { 220, 230, 255 } },
	Hearts = 3,
	Invuln = 1.5,
	IntroTime = 2.5,
	PhaseBreak = 3,
	Gap = 0.9,
	Reward = {
		Coins = 100,
		FirstBonus = 500, -- niveau 4 : 500 x mult. d'ile
		Trophy = "ElephantAncestral",
		Animal = "ElephantAncestral",
		AnimalName = "Éléphant ancestral",
	},
	Phases = {
		{
			Id = 1,
			Name = "Le barrissement",
			Behaviour = "Hasard",
			Hp = 2,
			Pattern = {
				{ Kind = "charge", Lanes = 3, Aim = "random", Telegraph = 1.4, Active = 0.45 },
				{ Kind = "trial", Id = "Barrissement", Steps = { "High" }, StepTime = 4 },
			},
		},
		{
			Id = 2,
			Name = "Le piétinement",
			Behaviour = "Visee",
			Hp = 3,
			Pattern = {
				{ Kind = "charge", Lanes = 3, Aim = "aimed", Telegraph = 1.1, Active = 0.45 },
				{ Kind = "trial", Id = "Ecrasement", Steps = { "Heavy", "Swift" }, StepTime = 3 },
			},
		},
		{
			Id = 3,
			Name = "La charge titanesque",
			Behaviour = "Feinte",
			Hp = 3,
			Pattern = {
				{ Kind = "charge", Lanes = 3, Aim = "feint", Telegraph = 1.3, Active = 0.45 },
				{ Kind = "trial", Id = "Titan", Steps = { "High", "Heavy", "Swift" }, StepTime = 2.8 },
			},
		},
	},
}
-- Boss des autres iles (BossDefs) : meme machine, donnees generees.
for _, island in ipairs(BossDefs.AllIslands) do
	for _, def in ipairs(BossDefs.Islands[island] or {}) do
		LionBoss.BOSSES[def.Id] = BossDefs.build(island, def)
	end
end
LionBoss.BOSSES.BuffleAlpha.Island = "Savanna"
LionBoss.BOSSES.ElephantAncestral.Island = "Savanna"
LionBoss.BOSSES.LionAncestral.Island = "Savanna"

-- Recompenses du Lion (compatibilite) : pieces a chaque victoire ; trophee, animal exclusif et ile suivante a la premiere.
LionBoss.REWARD = LionBoss.CONFIG.Reward
LionBoss.MAX_COINS = 1e12

-- Categorie de monture d'apres sa capacite (Capacity.Kind). Steady = aucune des trois categories de combat.
LionBoss.CATEGORY_OF = {
	BreakWood = "Heavy", -- Elephant
	BreakObstacle = "Heavy", -- Gorille
	ChargeBreak = "Heavy", -- Rhinoceros
	HighJump = "High", -- Girafe
	LateralSpeed = "Swift", -- Zebre
	LeapSprint = "Swift", -- Tigre
	StartBoost = "Swift", -- Lion
}
LionBoss.CATEGORY_LABELS = {
	Heavy = "LOURD (Éléphant, Rhinocéros, Gorille)",
	High = "SAUTEUR (Girafe)",
	Swift = "RAPIDE (Zèbre, Tigre, Lion)",
	Steady = "ROBUSTE (Buffle, Crocodile)",
}
-- Monture de renfort proposee par le serveur pour chaque categorie (especes de la savane : toujours accessibles).
LionBoss.REINFORCEMENT = { Heavy = "Elephant", High = "Giraffe", Swift = "Zebra" }

function LionBoss.category(animal: any): string
	local c = type(animal) == "table" and animal.Capacity or nil
	return c and LionBoss.CATEGORY_OF[c.Kind] or "Steady"
end

-- Generateur congruentiel lineaire : deterministe pour une graine donnee.
local function nextRandom(state): number
	state.Rng = (state.Rng * 1103515245 + 12345) % 2147483648
	return state.Rng / 2147483648
end

function LionBoss.laneCenter(i: number, cfg): number
	return (i - (cfg.LaneCount + 1) / 2) * cfg.LaneWidth
end

-- Couloir le plus proche d'une position laterale.
function LionBoss.laneAt(x: number, cfg): number
	if type(x) ~= "number" or x ~= x then
		return math.floor(cfg.LaneCount / 2)
	end
	return math.clamp(math.floor(x / cfg.LaneWidth + (cfg.LaneCount + 1) / 2 + 0.5), 1, cfg.LaneCount)
end

-- Ensemble de couloirs « equitable » : chaque couloir vise a un voisin libre, donc un seul deplacement suffit.
function LionBoss.fair(lanes: { number }, cfg): boolean
	local hit = {}
	for _, l in ipairs(lanes) do
		hit[l] = true
	end
	for _, l in ipairs(lanes) do
		local freeLeft = l > 1 and not hit[l - 1]
		local freeRight = l < cfg.LaneCount and not hit[l + 1]
		if not freeLeft and not freeRight then
			return false
		end
	end
	return true
end

-- count couloirs distincts, equitables, contenant mustInclude (couloir du joueur) s'il est donne.
function LionBoss.pickLanes(state, count: number, cfg, mustInclude: number?): { number }
	count = math.clamp(count, 1, math.max(1, cfg.LaneCount - 2))
	for _ = 1, 80 do
		local pool = {}
		for i = 1, cfg.LaneCount do
			if i ~= mustInclude then
				table.insert(pool, i)
			end
		end
		local lanes = {}
		if mustInclude then
			table.insert(lanes, mustInclude)
		end
		while #lanes < count do
			table.insert(lanes, table.remove(pool, math.floor(nextRandom(state) * #pool) + 1))
		end
		table.sort(lanes)
		if LionBoss.fair(lanes, cfg) then
			return lanes
		end
	end
	-- repli deterministe : couloirs de meme parite (alternes), toujours equitables
	local parity = (mustInclude or 1) % 2
	local lanes = {}
	for i = 1, cfg.LaneCount do
		if i % 2 == parity and #lanes < count then
			table.insert(lanes, i)
		end
	end
	return lanes
end

-- Distance de depart du boss (R22) : jamais avant BossGate (distance >= cfg.Boss.MissionDistance, 1 500 m livre) ET
-- (mission boss active OU niveau d'exploration de l'ile >= 5 avec un boss disponible) ; sinon jamais (math.huge).
function LionBoss.startDistance(cfg: any, missionActive: boolean, exploreLevel: number?, bossAvailable: boolean): number
	local d = cfg and cfg.Boss and cfg.Boss.MissionDistance or 1500
	if missionActive or ((exploreLevel or 0) >= 5 and bossAvailable) then
		return d
	end
	return math.huge
end

function LionBoss.newState(seed: number?, startAt: number?, bossId: string?)
	local cfg = LionBoss.BOSSES[bossId or "LionAncestral"] or LionBoss.CONFIG
	return {
		Config = cfg,
		BossId = cfg.Id,
		State = "idle",
		Stage = 0,
		StartAt = startAt or 0,
		Hp = 0,
		Hearts = cfg.Hearts,
		Invuln = 0,
		Timer = 0,
		Index = 0,
		Attack = nil,
		Rng = math.floor(math.abs(seed or 1)) % 2147483648,
		Swaps = 0,
		Wounds = 0,
		LastMount = nil,
		Damage = 0,
	}
end

function LionBoss.active(state): boolean
	return state.State ~= "idle" and state.State ~= "won" and state.State ~= "lost"
end

function LionBoss.finished(state): boolean
	return state.State == "won" or state.State == "lost"
end

-- Joueur dans l'un des couloirs vises ?
local function inLanes(lanes, x: number, cfg): boolean
	if type(x) ~= "number" or x ~= x then
		return false
	end
	for _, lane in ipairs(lanes) do
		if math.abs(x - LionBoss.laneCenter(lane, cfg)) <= cfg.LaneWidth / 2 then
			return true
		end
	end
	return false
end

local function wound(state, cause: string, events, ignoreInvuln: boolean)
	if state.Invuln > 0 and not ignoreInvuln then
		return
	end
	state.Hearts -= 1
	state.Wounds += 1
	state.Invuln = state.Config.Invuln
	table.insert(events, { type = "Wound", Hearts = state.Hearts, Cause = cause })
	if state.Hearts <= 0 then
		state.State, state.Attack = "lost", nil
		table.insert(events, { type = "PlayerDown", Cause = cause })
	end
end

local function beginStage(state, stage: number, events)
	local phase = state.Config.Phases[stage]
	state.Stage, state.Hp, state.Index = stage, phase.Hp, 0
	state.State, state.Timer, state.Attack = "gap", state.Config.Gap, nil
	table.insert(events, {
		type = "StageStart",
		Stage = stage,
		Stages = #state.Config.Phases,
		Name = phase.Name,
		Behaviour = phase.Behaviour,
		Hp = phase.Hp,
	})
end

local function beginTrialStep(state, events)
	local a = state.Attack
	local need = a.Steps[a.Step]
	state.Timer = a.StepTime
	table.insert(events, {
		type = a.Step == 1 and "Trial" or "TrialStep",
		Id = a.Id,
		Need = need,
		Step = a.Step,
		Steps = #a.Steps,
		Time = a.StepTime,
	})
end

local function nextAttack(state, ctx, cfg, events)
	local phase = state.Config.Phases[state.Stage]
	local spec = phase.Pattern[state.Index % #phase.Pattern + 1]
	state.Index += 1
	if spec.Kind == "charge" then
		local lanes
		if spec.Aim == "aimed" then
			lanes = LionBoss.pickLanes(state, spec.Lanes, cfg, LionBoss.laneAt(ctx.X, cfg))
		else
			lanes = LionBoss.pickLanes(state, spec.Lanes, cfg)
		end
		state.State, state.Timer = "telegraph", spec.Telegraph
		state.Attack = {
			Kind = "charge",
			Aim = spec.Aim,
			Lanes = lanes,
			Count = spec.Lanes,
			Time = spec.Telegraph,
			Active = spec.Active,
			Feinted = false,
			Hit = false,
		}
		table.insert(
			events,
			{ type = "Telegraph", Lanes = lanes, Aim = spec.Aim, Time = spec.Telegraph, Stage = state.Stage }
		)
	else
		state.State = "trial"
		state.Attack = { Kind = "trial", Id = spec.Id, Steps = spec.Steps, Step = 1, StepTime = spec.StepTime }
		beginTrialStep(state, events)
	end
end

local function damageBoss(state, events)
	state.Hp -= 1
	state.Damage += 1
	table.insert(events, { type = "Damage", Hp = state.Hp, Stage = state.Stage })
	if state.Hp > 0 then
		return
	end
	state.Attack = nil
	if state.Stage >= #state.Config.Phases then
		state.State, state.Timer, state.CaptureT = "capture", LionBoss.CAPTURE_TIME, 0
		table.insert(events, { type = "CaptureStart", Time = LionBoss.CAPTURE_TIME })
	else
		state.State, state.Timer = "phasebreak", state.Config.PhaseBreak
		table.insert(events, { type = "PhaseBreak", Stage = state.Stage, Next = state.Stage + 1 })
	end
end

local function resolveTrialStep(state, ctx, events)
	local a = state.Attack
	local need = a.Steps[a.Step]
	local ok = ctx.Category == need
	table.insert(events, { type = "TrialResult", Ok = ok, Need = need, Got = ctx.Category, Step = a.Step, Id = a.Id })
	if ok then
		damageBoss(state, events)
	else
		wound(state, "trial", events, true)
	end
	if state.State ~= "trial" then
		return
	end
	if a.Step >= #a.Steps then
		state.State, state.Timer, state.Attack = "gap", state.Config.Gap, nil
	else
		a.Step += 1
		beginTrialStep(state, events)
	end
end

-- Avance la machine. ctx = { X, Category, Mount }. Retourne la liste des evenements :
-- Start, StageStart, Telegraph, Feint, Charge, Trial, TrialStep, TrialResult, Damage, Wound, PhaseBreak, CaptureStart,
-- CaptureReset, Defeated, PlayerDown.
function LionBoss.step(state, distance: number, dt: number, ctx, cfg)
	local events = {}
	ctx = ctx or {}
	if state.State == "idle" then
		if distance >= state.StartAt then
			state.State, state.Timer = "intro", state.Config.IntroTime
			table.insert(events, {
				type = "Start",
				Id = state.Config.Id,
				Name = state.Config.Name,
				Hearts = state.Hearts,
				Stages = #state.Config.Phases,
			})
		end
		return events
	end
	if state.State == "won" or state.State == "lost" then
		return events
	end
	if ctx.Mount ~= nil then
		if state.LastMount ~= nil and ctx.Mount ~= state.LastMount then
			state.Swaps += 1
		end
		state.LastMount = ctx.Mount
	end
	if state.State == "capture" then
		if ctx.Mounted == false then
			if state.CaptureT > 0 then
				state.CaptureT = 0
				table.insert(events, { type = "CaptureReset", Time = LionBoss.CAPTURE_TIME })
			end
			return events
		end
		state.CaptureT += dt
		if state.CaptureT >= LionBoss.CAPTURE_TIME then
			state.State = "won"
			table.insert(events, {
				type = "Defeated",
				Swaps = state.Swaps,
				Wounds = state.Wounds,
				Hearts = state.Hearts,
				Captured = true,
			})
		end
		return events
	end
	state.Invuln = math.max(0, state.Invuln - dt)
	state.Timer -= dt
	local s = state.State
	if s == "active" then
		local a = state.Attack
		if not a.Hit and inLanes(a.Lanes, ctx.X, cfg) then
			a.Hit = true
			wound(state, "charge", events, false)
		end
	elseif s == "telegraph" then
		local a = state.Attack
		if a.Aim == "feint" and not a.Feinted and state.Timer <= a.Time / 2 and state.Timer > 0 then
			a.Feinted = true
			a.Lanes = LionBoss.pickLanes(state, a.Count, cfg)
			table.insert(events, { type = "Feint", Lanes = a.Lanes })
		end
	end
	if state.State == "lost" or state.Timer > 0 then
		return events
	end
	s = state.State
	if s == "intro" or s == "phasebreak" then
		beginStage(state, s == "intro" and 1 or state.Stage + 1, events)
	elseif s == "gap" then
		nextAttack(state, ctx, cfg, events)
	elseif s == "telegraph" then
		state.State, state.Timer = "active", state.Attack.Active
		table.insert(events, { type = "Charge", Lanes = state.Attack.Lanes })
		-- la charge frappe des son premier instant
		if inLanes(state.Attack.Lanes, ctx.X, cfg) then
			state.Attack.Hit = true
			wound(state, "charge", events, false)
		end
	elseif s == "active" then
		state.State, state.Timer, state.Attack = "gap", state.Config.Gap, nil
	elseif s == "trial" then
		resolveTrialStep(state, ctx, events)
	end
	return events
end

-- Premiere victoire contre ce boss ?
function LionBoss.firstClear(data: any, bossId: string?): boolean
	local R = (LionBoss.BOSSES[bossId or "LionAncestral"] or LionBoss.CONFIG).Reward
	return type(data) ~= "table" or not table.find(data.Trophies or {}, R.Trophy)
end

-- Applique la victoire au profil (table modifiee en place). Pieces a chaque victoire ; a la premiere seulement :
-- trophee, animal exclusif et, pour le dernier boss d'une ile, l'ile suivante (jungle) debloquee definitivement.
-- Les compteurs de boss (Bosses) restent a Progress.addBoss.
-- D4 : au-dela de MAX_REPLAYS_PER_DAY victoires rejouees remunerees dans la journee (jour UTC, `day`), la victoire
-- ne rapporte plus de pieces. Le compteur est dans data.BossReplay. Le trophee et l'animal ne changent pas.
LionBoss.MAX_REPLAYS_PER_DAY = 3 -- lot 4 : 3 rejeux payes par jour
-- frozen (verrou de session non confirme) : le boss reste BATTU (trophee, animal exclusif, ile debloquee, compteur de rejeux),
-- mais les pieces (FirstBonus ou rejeu paye) ne sont PAS versees : elles sont renvoyees dans `Deferred` et l'appelant les
-- met en attente (LionBoss.hold) jusqu'a la reprise du verrou (LionBoss.release) : ni doublon, ni perte tant que le joueur reste.
function LionBoss.applyVictory(data: any, cfg: any, bossId: string?, day: number?, frozen: boolean?)
	local boss = LionBoss.BOSSES[bossId or "LionAncestral"] or LionBoss.CONFIG
	local R = boss.Reward
	local first = LionBoss.firstClear(data, boss.Id)
	local today = day or math.floor(os.time() / 86400)
	local replay = data.BossReplay or { Day = 0, Count = 0 }
	if replay.Day ~= today then
		replay = { Day = today, Count = 0 }
	end
	local paid = true
	if not first then
		if replay.Count >= LionBoss.MAX_REPLAYS_PER_DAY then
			paid = false
		else
			replay.Count += 1
		end
	end
	data.BossReplay = replay
	-- Lot 4 : premiere victoire = FirstBonus seul (defis facultatifs 300 / 500 x mult. d'ile ; boss final 0 : c'est la
	-- recompense du niveau 5, versee par LevelRewards). Rejeu paye (3 par jour) = Coins (200 x mult. final, 100 x mult. defi).
	local gained = first and (R.FirstBonus or 0) or (paid and R.Coins or 0)
	local deferred = 0
	if frozen then
		deferred, gained = gained, 0 -- pieces gelees : versees a la reprise du verrou
	else
		data.Coins = math.min((data.Coins or 0) + gained, LionBoss.MAX_COINS)
	end
	data.Trophies = data.Trophies or {}
	data.ExclusiveAnimals = data.ExclusiveAnimals or {}
	if not table.find(data.Trophies, R.Trophy) then
		table.insert(data.Trophies, R.Trophy)
	end
	if not table.find(data.ExclusiveAnimals, R.Animal) then
		table.insert(data.ExclusiveAnimals, R.Animal)
	end
	if R.Unlocks == "Jungle" then
		data.JungleUnlocked = true
	end
	if R.Unlocks then
		data.UnlockedIslands = data.UnlockedIslands or {}
		if not table.find(data.UnlockedIslands, R.Unlocks) then
			table.insert(data.UnlockedIslands, R.Unlocks)
		end
	end
	return {
		Boss = boss.Id,
		Coins = gained,
		Deferred = deferred,
		First = first,
		Trophy = R.Trophy,
		Animal = R.Animal,
		AnimalName = R.AnimalName,
		JungleUnlocked = data.JungleUnlocked == true,
		Unlocks = R.Unlocks,
	}
end

-- Recompense en attente pendant un gel : { [cle] = pieces } (cle = joueur cote serveur). hold ajoute, release verse UNE fois
-- (la file est videe avant le versement : un second appel ne verse rien) et renvoie les pieces versees.
function LionBoss.hold(pending: any, key: any, coins: number)
	if coins > 0 then
		pending[key] = math.min((pending[key] or 0) + coins, LionBoss.MAX_COINS)
	end
end

function LionBoss.release(pending: any, key: any, data: any): number
	local owed = pending[key] or 0
	pending[key] = nil
	if owed <= 0 or type(data) ~= "table" then
		return 0
	end
	local before = data.Coins or 0
	data.Coins = math.min(before + owed, LionBoss.MAX_COINS)
	return data.Coins - before
end

-- Version PERSISTANTE (profil, champ borne data.BossPending, fusionne par delta dans SaveMerge) : la recompense gelee survit
-- a un depart du joueur et est versee a la reprise du verrou ou a sa prochaine connexion. holdSaved ajoute ; releaseSaved
-- verse tout en UN pas synchrone (pieces + remise a zero ensemble, donc une seule ecriture) et renvoie le montant verse.
function LionBoss.holdSaved(data: any, coins: number): number
	if type(data) ~= "table" or type(coins) ~= "number" or coins ~= coins or coins <= 0 then
		return 0
	end
	local before = data.BossPending or 0
	data.BossPending = math.min(before + math.floor(coins), LionBoss.MAX_COINS)
	return data.BossPending - before
end

function LionBoss.releaseSaved(data: any): number
	if type(data) ~= "table" then
		return 0
	end
	local owed = data.BossPending or 0
	data.BossPending = 0
	if owed <= 0 then
		return 0
	end
	local before = data.Coins or 0
	data.Coins = math.min(before + owed, LionBoss.MAX_COINS)
	return data.Coins - before
end

return LionBoss
