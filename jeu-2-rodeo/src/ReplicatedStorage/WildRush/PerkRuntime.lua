-- PerkRuntime : applique en COURSE les avantages des habitats (HabitatPerks) -- logique PURE, sans service Roblox.
-- Le serveur appelle ce module au depart de chaque course : rien ne vient du client, tout est relu de l'etat du zoo serveur
-- (state.habitats[id].level) puis borne (HabitatPerks.LIMITS / POWER_CAPS) une seconde fois ici.
--
-- API :
--   PerkRuntime.sanitize(speciesId, effects)  -> copie bornee (nombres finis, bornes LIMITS, booleens stricts)
--   PerkRuntime.fromState(state)              -> { [espece] = effets } pour chaque habitat de niveau >= 1
--   PerkRuntime.spawnWeights(state, perks)    -> { [espece] = multiplicateur de poids <= MAX_WEIGHT } (zoo x avantages) ; nil si aucun
--   PerkRuntime.effectiveAnimal(animal, perk) -> copie de config PAR COURSE (colere, capacite, casse) ; `animal` lui-meme si pas d'avantage
--   PerkRuntime.variantPerk(perk)             -> { RareMult, ExtraRareVariantId } pour Variants.pick, ou nil si neutre
--   PerkRuntime.leapOpts(perk) / targetRangeMults(perks) / chargeDuration(perk) / magnetX(...) : vol, lasso, charge, aimant
--   PerkRuntime.grazeWidth(perk, speed, top) / hitCfg(cfg, graze) : frolement pardonne (Autruche, borne, jamais immunite)
--   PerkRuntime.newLedger() / grant(ledger, n) : pieces bonus d'une course, plafonnees par Economy.MaxCoinsPerRun
--   PerkRuntime.actionCoins / rideBonus / crateExtra / actionReady / newActionState : pieces d'actions et de chevauchee
--   PerkRuntime.eatRule / newEatState / eatContact / tryEat / angerAfterEat : mecanique « MANGER » (Lion, habitat >= 3)
-- Ne modifie jamais AnimalConfig.Animals : effectiveAnimal renvoie une copie.
local HabitatPerks, Habitats, Economy, Variants, ZooData
if script and script.Parent then
	HabitatPerks = require(script.Parent:WaitForChild("HabitatPerks"))
	Habitats = require(script.Parent:WaitForChild("Habitats"))
	Economy = require(script.Parent:WaitForChild("Economy"))
	Variants = require(script.Parent:WaitForChild("Variants"))
	ZooData = require(script.Parent:WaitForChild("ZooData"))
else
	HabitatPerks = require("./HabitatPerks")
	Habitats = require("./Habitats")
	Economy = require("./Economy")
	Variants = require("./Variants")
	ZooData = require("./ZooData")
end

local PerkRuntime = {}

PerkRuntime.MAX_WEIGHT = 3 -- poids d'apparition total (zoo x avantages) par espece
PerkRuntime.MAX_COINS_PER_RUN = Economy.CONFIG.MaxCoinsPerRun -- plafond des pieces bonus (avantages) par course
PerkRuntime.CHARGE_BASE_SECONDS = 2 -- charge a l'atterrissage (Buffle niveau 3) ; x ChargeDurationMult (<= 2)
PerkRuntime.CHARGE_MAX_SECONDS = 4
-- Aimant du Buffle (version simple et bornee) : les buffles sauvages dans la portee derivent lateralement vers le cavalier.
PerkRuntime.MAGNET = { Speed = 8, Range = 45, MaxDrift = 14 }
PerkRuntime.ACTION_INTERVAL = { TopSpeed = 1 } -- secondes mini entre deux gains de la meme action (defaut ACTION_DEFAULT)
PerkRuntime.ACTION_DEFAULT = 0.5
-- MANGER : au plus 1 animal par EAT.Interval s, au plus EAT.MaxPerRun par course ; contact = meme couloir, |dz| <= RangeZ,
-- distance <= Radius (studs). Tout est decide cote serveur, aucun input client.
PerkRuntime.EAT = { Interval = 0.5, MaxPerRun = 40, RangeZ = 6, Radius = 9 }
PerkRuntime.TOP_SPEED_RATIO = 0.98 -- vitesse max : au moins 98 % de la vitesse plafond de l'espece
-- VOL PLANE (Vautour niveau 5, DiveSteady) : un vol qui part de l'espece dure x Glide (allonge la distance du saut), borne
-- par LIMITS.JumpDistanceMult ; la physique du vol (Flight) n'est pas modifiee, seule la duree du bond l'est (leapOpts).
PerkRuntime.GLIDE = 1.15
-- FROLEMENT PARDONNE (Autruche niveau 5, SafeCollision) : a pleine vitesse (>= SpeedRatio de la vitesse plafond de la
-- monture), la demi-largeur du corps du cavalier dans les tests de choc MORTEL est reduite de Width studs (cote LATERAL
-- seulement : la longueur, donc la fenetre de choc frontal, ne change pas). Jamais une immunite : MinHalfWidth garde un
-- coeur de corps, un obstacle ou un animal pris de face tue toujours (tests/habitatsniveaux.luau).
PerkRuntime.GRAZE = { Width = 0.35, SpeedRatio = 0.85, MinHalfWidth = 0.8 }

local LIM = HabitatPerks.LIMITS
local CAPS = HabitatPerks.POWER_CAPS
local BREAK_KINDS = { BreakWood = true, BreakObstacle = true, ChargeBreak = true }
local DURATION_KINDS = { LeapSprint = true, StartBoost = true }

local function finiteOr(v, default)
	if type(v) == "number" and v == v and v > -math.huge and v < math.huge then
		return v
	end
	return default
end

local function bounded(v, lo, hi, default)
	return math.clamp(finiteOr(v, default), lo, hi)
end

local BOOLS = {
	"LassoAirOnly",
	"AirMagnet",
	"ChargeOnLand",
	"DiveSteady",
	"SmashRocks",
	"SmashElephants",
	"SmashObstacles",
	"BigPunch",
	"SafeCollision",
	"LowerPerches",
	"EatSameSpecies",
	"EatAnything",
}

-- Copie bornee d'un jeu d'effets (HabitatPerks.effectsAt) : aucune valeur hors LIMITS, aucun NaN, booleens stricts.
function PerkRuntime.sanitize(speciesId, e)
	if type(e) ~= "table" then
		return nil
	end
	local out = {
		Level = math.floor(bounded(e.Level, 0, HabitatPerks.MAX_LEVEL, 0)),
		SpawnMult = bounded(e.SpawnMult, 1, LIM.SpawnMult, 1),
		AngerBonusSeconds = bounded(e.AngerBonusSeconds, 0, LIM.AngerBonusSeconds, 0),
		AngerOnEatSeconds = bounded(e.AngerOnEatSeconds, 0, LIM.AngerOnEatSeconds, 0),
		TicketMult = bounded(e.TicketMult, 1, LIM.TicketMult, 1),
		RareMult = bounded(e.RareMult, 1, LIM.RareMult, 1),
		CrateMult = bounded(e.CrateMult, 1, LIM.CrateMult, 1),
		CoinBonusValue = math.floor(bounded(e.CoinBonusValue, 0, LIM.CoinBonusValue, 0)),
		CoinBonusPerRide = math.floor(bounded(e.CoinBonusPerRide, 0, LIM.CoinBonusPerRide, 0)),
		CoinBonusAction = type(e.CoinBonusAction) == "string" and e.CoinBonusAction or nil,
		LassoRangeMult = bounded(e.LassoRangeMult, 1, LIM.LassoRangeMult, 1),
		JumpDistanceMult = bounded(e.JumpDistanceMult, 1, LIM.JumpDistanceMult, 1),
		ChargeDurationMult = bounded(e.ChargeDurationMult, 1, LIM.ChargeDurationMult, 1),
		WaterSpeedBonus = bounded(e.WaterSpeedBonus, 0, LIM.WaterSpeedBonus, 0),
		PowerKind = type(e.PowerKind) == "string" and e.PowerKind or nil,
		PowerTier = math.floor(bounded(e.PowerTier, 0, 2, 0)),
		PowerValue = 0,
		PowerDuration = nil,
		ExtraRareVariants = 0,
		ExtraRareVariantId = nil,
	}
	-- valeur du pouvoir : bornee par la capacite (POWER_CAPS) ; un type sans plafond n'a pas de valeur numerique
	local cap = out.PowerKind and CAPS[out.PowerKind]
	if cap then
		out.PowerValue = bounded(e.PowerValue, 0, cap, 0)
	end
	if e.PowerDuration ~= nil then
		out.PowerDuration = bounded(e.PowerDuration, 0, LIM.PowerDuration, 0)
	end
	-- variante rare supplementaire : doit exister et appartenir a CETTE espece
	local vid = e.ExtraRareVariantId
	local variant = type(vid) == "string" and Variants.ById[vid] or nil
	if variant and variant.Species == speciesId and finiteOr(e.ExtraRareVariants, 0) >= 1 then
		out.ExtraRareVariants = math.min(1, LIM.ExtraRareVariants)
		out.ExtraRareVariantId = vid
	end
	for _, key in ipairs(BOOLS) do
		out[key] = e[key] == true
	end
	return out
end

-- Avantages de TOUS les habitats de l'etat du zoo (serveur) : { [espece] = effets } pour les niveaux >= 1.
function PerkRuntime.fromState(state)
	local out = {}
	if type(state) ~= "table" or type(state.habitats) ~= "table" then
		return out
	end
	for id, h in pairs(state.habitats) do
		if type(id) == "string" and type(h) == "table" and finiteOr(h.level, 0) >= 1 then
			local level = math.min(math.floor(h.level), HabitatPerks.MAX_LEVEL)
			local effects = HabitatPerks.effectsAt(id, level)
			if effects then
				out[id] = PerkRuntime.sanitize(id, effects)
			end
		end
	end
	return out
end

-- Poids d'apparition par espece : bonus de rarete du zoo (Habitats.spawnWeightMultiplier) x SpawnMult de l'habitat, borne a 3.
-- Retourne nil quand aucune espece n'est boostee (le plan de piste reste alors strictement identique a l'ancien).
function PerkRuntime.weightFor(state, perks, speciesId)
	local m = 1
	if type(state) == "table" and type(state.habitats) == "table" then
		m = finiteOr(Habitats.spawnWeightMultiplier(state, speciesId), 1)
	end
	local perk = perks and perks[speciesId]
	if perk then
		m *= bounded(perk.SpawnMult, 1, LIM.SpawnMult, 1)
	end
	return math.clamp(m, 1, PerkRuntime.MAX_WEIGHT)
end

function PerkRuntime.spawnWeights(state, perks)
	local out, any = {}, false
	for _, sp in ipairs(ZooData.Species) do
		local m = PerkRuntime.weightFor(state, perks, sp.Id)
		if m > 1 then
			out[sp.Id] = m
			any = true
		end
	end
	return any and out or nil
end

local function shallowCopy(t)
	local c = {}
	for k, v in pairs(t) do
		c[k] = v
	end
	return c
end

-- Config d'animal PAR COURSE : AngerTime + bonus, capacite renforcee (dans POWER_CAPS), casse d'obstacles.
-- Sans avantage : renvoie `animal` tel quel (comportement identique a l'ancien, aucune copie).
function PerkRuntime.effectiveAnimal(animal, perk)
	if type(animal) ~= "table" or type(perk) ~= "table" or (perk.Level or 0) < 1 then
		return animal
	end
	local a = shallowCopy(animal)
	a.AngerTime = animal.AngerTime + bounded(perk.AngerBonusSeconds, 0, LIM.AngerBonusSeconds, 0)
	local cap = animal.Capacity
	if type(cap) == "table" then
		cap = shallowCopy(cap)
		a.Capacity = cap
		-- pouvoir : ne remplace la capacite que du MEME type (PowerKind = CapacityId du catalogue) et ne la diminue jamais
		if perk.PowerKind == cap.Kind and CAPS[cap.Kind] and type(cap.Value) == "number" then
			cap.Value = math.min(math.max(cap.Value, perk.PowerValue or 0), CAPS[cap.Kind])
			if DURATION_KINDS[cap.Kind] and perk.PowerDuration then
				cap.Duration = math.min(math.max(cap.Duration or 0, perk.PowerDuration), LIM.PowerDuration)
			end
		end
	end
	-- coups / rochers : l'animal casse les obstacles « cassables » ; une chance de casse existante monte au plafond du pouvoir
	if perk.SmashObstacles or perk.BigPunch or perk.SmashRocks then
		a.Breaks = true
		if type(cap) == "table" and BREAK_KINDS[cap.Kind] and type(cap.Value) == "number" then
			cap.Value = math.max(cap.Value, CAPS[cap.Kind])
		end
	end
	return a
end

-- Parametres de tirage de variante (Variants.pick / weight / odds) ; nil quand l'avantage est neutre.
function PerkRuntime.variantPerk(perk)
	if type(perk) ~= "table" then
		return nil
	end
	local rare = bounded(perk.RareMult, 1, LIM.RareMult, 1)
	local extra = (perk.ExtraRareVariants or 0) >= 1 and perk.ExtraRareVariantId or nil
	if rare <= 1 and not extra then
		return nil
	end
	return { RareMult = rare, ExtraRareVariantId = extra }
end

-- Saut-lasso : DistanceMult allonge la duree du vol (donc la distance), RangeMult agrandit le cercle (Gorille, lasso en l'air).
function PerkRuntime.leapOpts(perk)
	if type(perk) ~= "table" then
		return nil
	end
	local d = bounded(perk.JumpDistanceMult, 1, LIM.JumpDistanceMult, 1)
	if perk.DiveSteady == true then
		d = math.min(math.max(d, PerkRuntime.GLIDE), LIM.JumpDistanceMult) -- vol plane du Vautour (niveau 5)
	end
	local r = perk.LassoAirOnly and bounded(perk.LassoRangeMult, 1, LIM.LassoRangeMult, 1) or 1
	if d <= 1 and r <= 1 then
		return nil
	end
	return { DistanceMult = d, RangeMult = r }
end

-- Lasso « pour attraper les X » : multiplicateur de portee propre a l'espece CIBLE (avantages sans LassoAirOnly).
function PerkRuntime.targetRangeMults(perks)
	local out, any = {}, false
	for id, perk in pairs(perks or {}) do
		if not perk.LassoAirOnly then
			local m = bounded(perk.LassoRangeMult, 1, LIM.LassoRangeMult, 1)
			if m > 1 then
				out[id] = m
				any = true
			end
		end
	end
	return any and out or nil
end

-- Duree (s) de la charge declenchee a l'atterrissage sur l'espece ; nil sans ChargeOnLand.
function PerkRuntime.chargeDuration(perk)
	if type(perk) ~= "table" or perk.ChargeOnLand ~= true then
		return nil
	end
	local mult = bounded(perk.ChargeDurationMult, 1, LIM.ChargeDurationMult, 1)
	return math.min(PerkRuntime.CHARGE_BASE_SECONDS * mult, PerkRuntime.CHARGE_MAX_SECONDS)
end

-- Aimant : nouvelle position X d'un animal sauvage (x0 = position d'origine) qui derive vers targetX ; borne a MaxDrift de x0
-- et au terrain (+-fieldHalf). dz = ecart en profondeur avec le cavalier (hors portee : aucun mouvement).
function PerkRuntime.magnetX(x, x0, targetX, dz, dt, fieldHalf)
	local m = PerkRuntime.MAGNET
	if finiteOr(x, nil) == nil or finiteOr(targetX, nil) == nil or math.abs(finiteOr(dz, math.huge)) > m.Range then
		return x
	end
	x0 = finiteOr(x0, x)
	local step = m.Speed * math.max(finiteOr(dt, 0), 0)
	local nx = x + math.clamp(targetX - x, -step, step)
	nx = math.clamp(nx, x0 - m.MaxDrift, x0 + m.MaxDrift)
	return math.clamp(nx, -fieldHalf, fieldHalf)
end

-- FROLEMENT PARDONNE (SafeCollision) ----------------------------------------------------------------------------------

-- Reduction laterale (studs) de la demi-largeur du cavalier pour les chocs mortels : Width si l'avantage est actif ET la
-- monture a au moins SpeedRatio de sa vitesse plafond, sinon 0. Toutes les entrees sont relues/bornees (serveur seul).
function PerkRuntime.grazeWidth(perk, speed, topSpeed)
	if type(perk) ~= "table" or perk.SafeCollision ~= true then
		return 0
	end
	local top = finiteOr(topSpeed, 0)
	if top <= 0 or finiteOr(speed, 0) < top * PerkRuntime.GRAZE.SpeedRatio then
		return 0
	end
	return PerkRuntime.GRAZE.Width
end

local hitCfgCache = setmetatable({}, { __mode = "k" })

-- Config de choc avec la marge d'effleurement : copie de cfg dont Hitbox.BodyHalfWidth est reduit de `graze` (borne a
-- [0, GRAZE.Width] et a GRAZE.MinHalfWidth). graze <= 0 : cfg lui-meme (comportement strictement ancien). Mise en cache.
function PerkRuntime.hitCfg(cfg, graze)
	graze = math.clamp(finiteOr(graze, 0), 0, PerkRuntime.GRAZE.Width)
	if graze <= 0 or type(cfg) ~= "table" or type(cfg.Hitbox) ~= "table" then
		return cfg
	end
	local byCfg = hitCfgCache[cfg]
	if not byCfg then
		byCfg = {}
		hitCfgCache[cfg] = byCfg
	end
	local cached = byCfg[graze]
	if cached then
		return cached
	end
	local hitbox = shallowCopy(cfg.Hitbox)
	hitbox.BodyHalfWidth = math.max(PerkRuntime.GRAZE.MinHalfWidth, cfg.Hitbox.BodyHalfWidth - graze)
	cached = setmetatable({ Hitbox = hitbox }, { __index = cfg })
	byCfg[graze] = cached
	return cached
end

-- PIECES BONUS ----------------------------------------------------------------------------------------------------------

function PerkRuntime.newLedger()
	return { Granted = 0 }
end

-- Accorde au plus `amount` pieces entieres, jamais au-dela de MAX_COINS_PER_RUN par course ; retourne le montant accorde.
function PerkRuntime.grant(ledger, amount)
	amount = math.floor(finiteOr(amount, 0))
	if amount <= 0 then
		return 0
	end
	local room = math.max(0, PerkRuntime.MAX_COINS_PER_RUN - ledger.Granted)
	local granted = math.min(amount, room)
	ledger.Granted += granted
	return granted
end

-- Pieces d'une action precise (0 si ce n'est pas l'action de l'avantage).
function PerkRuntime.actionCoins(perk, action)
	if type(perk) == "table" and perk.CoinBonusAction == action then
		return math.floor(bounded(perk.CoinBonusValue, 0, LIM.CoinBonusValue, 0))
	end
	return 0
end

-- Pieces bonus de fin de course si l'espece a ete montee.
function PerkRuntime.rideBonus(perk)
	if type(perk) ~= "table" then
		return 0
	end
	return math.floor(bounded(perk.CoinBonusPerRide, 0, LIM.CoinBonusPerRide, 0))
end

-- Pieces supplementaires par piece ramassee grace a CrateMult : (CrateMult - 1) x multiplicateur de base (fraction cumulee).
function PerkRuntime.crateExtra(perk, baseMult)
	if type(perk) ~= "table" then
		return 0
	end
	return (bounded(perk.CrateMult, 1, LIM.CrateMult, 1) - 1) * bounded(baseMult, 0, 10, 1)
end

function PerkRuntime.newActionState()
	return { Last = {} }
end

-- Anti-rafale : une meme action ne paie qu'une fois par intervalle (temps de course en secondes).
function PerkRuntime.actionReady(state, action, clock)
	local interval = PerkRuntime.ACTION_INTERVAL[action] or PerkRuntime.ACTION_DEFAULT
	local last = state.Last[action]
	if last ~= nil and clock - last < interval then
		return false
	end
	state.Last[action] = clock
	return true
end

function PerkRuntime.atTopSpeed(speed, topSpeed)
	return finiteOr(topSpeed, 0) > 0 and finiteOr(speed, 0) >= topSpeed * PerkRuntime.TOP_SPEED_RATIO
end

-- Couloir (1..laneCount) d'une position laterale : pour l'action « changer de couloir ».
function PerkRuntime.laneOf(x, cfg)
	local half = cfg.LaneCount * cfg.LaneWidth / 2
	return math.clamp(math.floor((finiteOr(x, 0) + half) / cfg.LaneWidth) + 1, 1, cfg.LaneCount)
end

-- MANGER (Lion) ------------------------------------------------------------------------------------------------------------

-- Regle de la monture : { Same, Any } ou nil quand l'avantage n'autorise rien (comportement strictement ancien).
function PerkRuntime.eatRule(perk)
	if type(perk) ~= "table" then
		return nil
	end
	local any = perk.EatAnything == true
	local same = perk.EatSameSpecies == true
	if not any and not same then
		return nil
	end
	return { Same = same, Any = any }
end

function PerkRuntime.newEatState()
	return { Count = 0, Last = nil }
end

-- Contact avec un animal sauvage eligible : espece permise, non pris, meme couloir, proche en Z et dans le rayon borne.
-- spec : { Name, X, Z, Taken } ; (runX, runZ) : position du cavalier ; cfg : GameConfig (LaneCount, LaneWidth).
function PerkRuntime.eatContact(perk, mount, spec, runX, runZ, cfg)
	local rule = PerkRuntime.eatRule(perk)
	if not rule or type(spec) ~= "table" or spec.Taken or type(spec.Name) ~= "string" then
		return false
	end
	if not rule.Any and not (rule.Same and spec.Name == mount) then
		return false
	end
	local sx, sz = finiteOr(spec.X, nil), finiteOr(spec.Z, nil)
	if sx == nil or sz == nil or finiteOr(runX, nil) == nil or finiteOr(runZ, nil) == nil then
		return false
	end
	local E = PerkRuntime.EAT
	local dz, dx = math.abs(sz - runZ), math.abs(sx - runX)
	if dz > E.RangeZ or math.sqrt(dx * dx + dz * dz) > E.Radius then
		return false
	end
	return PerkRuntime.laneOf(sx, cfg) == PerkRuntime.laneOf(runX, cfg)
end

-- Anti-abus : autorise un repas (et l'enregistre) si le plafond par course et l'intervalle mini sont respectes.
function PerkRuntime.tryEat(state, clock)
	local E = PerkRuntime.EAT
	clock = finiteOr(clock, nil)
	if type(state) ~= "table" or clock == nil or state.Count >= E.MaxPerRun then
		return false
	end
	if state.Last ~= nil and clock - state.Last < E.Interval then
		return false
	end
	state.Count += 1
	state.Last = clock
	return true
end

-- Colere de la monture apres un repas : reculee de AngerOnEatSeconds, jamais sous 0 (repousse la prochaine secousse ;
-- la colere pleine ne termine jamais la course).
function PerkRuntime.angerAfterEat(anger, perk)
	local cut = type(perk) == "table" and bounded(perk.AngerOnEatSeconds, 0, LIM.AngerOnEatSeconds, 0) or 0
	return math.max(0, finiteOr(anger, 0) - cut)
end

return PerkRuntime
