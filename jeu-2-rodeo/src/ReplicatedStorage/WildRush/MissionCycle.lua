-- MissionCycle : missions QUOTIDIENNES et HEBDOMADAIRES (lot 7, refonte « objectifs » v98 S4 ; logique PURE, aucun service
-- Roblox, testable sous Lune). Doc : Jeu-2-Rodeo-IMPL-RETOURS2-OBJECTIFS.md. Regles fermes :
--  * le temps est TOUJOURS l'horloge serveur (UTC). Cle de jour = jours UTC depuis 1970 ; cle de semaine = semaine
--    commencant le lundi 00:00 UTC. Une cle ne recule jamais : horloge en arriere = aucun reset, aucun doublon ;
--  * un identifiant de mission ne se reclame qu'UNE fois par cle (drapeaux `claimed` effaces seulement quand la cle AVANCE) ;
--    une reconnexion immediate recharge le meme etat (meme cle) : rien n'est reverse ;
--  * AUCUN hasard : le choix du jour et de la semaine est une rotation deterministe, les recompenses sont des pieces FIXES ;
--  * PALIER (v98 S4) : les cibles suivent le palier du joueur = (rang d'ile - 1) x 5 + niveau d'exploration (1 a 25),
--    fige a l'ouverture du jour / de la semaine. Recompense = base x multiplicateur de course de l'ILE (memes valeurs que les
--    caisses d'argent du lot 5b). Quotidiennes : une FACILE, une MOYENNE, une DIFFICILE (etoiles 1 a 3, recompense selon
--    l'etoile) ; objectifs « en UNE course » (record de la course) plutot que des cumuls triviaux ;
--  * GENERATIONS : un jour ou une semaine ouvert avant la refonte (sauvegarde sans dGen / wGen) garde ses missions
--    d'origine (generation 1, tables LegacyDailyDefs / LegacyWeeklyDefs) jusqu'a la cle suivante : une mission deja remplie
--    reste reclamable, rien n'est perdu ; la generation 2 commence au jour (ou a la semaine) suivant.
local Economy, Islands
if script and script.Parent then
	Economy = require(script.Parent:WaitForChild("Economy"))
	Islands = require(script.Parent:WaitForChild("Islands"))
else
	Economy = require("./Economy")
	Islands = require("./Islands")
end

local MissionCycle = {}

MissionCycle.VERSION = 2
MissionCycle.GEN = 2 -- generation des missions ouvertes maintenant (1 = avant la refonte S4)
MissionCycle.DAY = 86400
MissionCycle.WEEKLY_COUNT = 5
MissionCycle.MAX_KEY = 1e7
MissionCycle.LEVELS = 5 -- niveaux d'exploration par ile
MissionCycle.TIERS = 5 * MissionCycle.LEVELS -- paliers 1 a 25
-- Recompenses fixes (pieces, avant multiplicateur d'ile).
MissionCycle.DAILY_REWARD = { 80, 120, 200 } -- quotidienne facile / moyenne / difficile (generation 2)
MissionCycle.DAILY_BASE = 100 -- generation 1 (jour ouvert avant la refonte)
MissionCycle.WEEKLY_BASE = 400
MissionCycle.BONUS = {
	bonus_day = 150, -- les 3 quotidiennes du jour (doc : caisse Rare)
	bonus_week4 = 400, -- 4 hebdomadaires sur 5 (doc : caisse Epique)
	bonus_week5 = 1000, -- 5 hebdomadaires sur 5 (doc : caisse Legendaire)
}
-- Distance minimale (m) d'une exploration pour compter dans « Terminer N explorations » (d_explore, w_explore et les
-- bonus qui en dependent) : une course lancee puis quittee aussitot ne valide rien.
MissionCycle.MIN_EXPLORE_DISTANCE = 300
-- L'exploration terminee compte-t-elle pour les missions ? (distance parcourue, mesuree par le serveur)
function MissionCycle.countsAsExploration(distance: number?): boolean
	return type(distance) == "number" and distance >= MissionCycle.MIN_EXPLORE_DISTANCE
end
-- Plafond d'un seul evenement (anti-exploit). « coins » = total de caisses d'une course (garde-fou Economy x 3,2).
MissionCycle.EVENT_CAP =
	{ distance = 1000, coins = 7000, capture = 1, crate = 1, finish_run = 1, habitat_upgrade = 1, discover = 1 }
-- Evenement de fin de course { type = "run", distance, swaps, distinct, duration } (serveur, Progress.onRunEnd) :
-- plafond de chaque champ (valeurs mesurees par le serveur, bornees quand meme).
MissionCycle.RUN_CAP = { distance = 1e6, swaps = 1000, distinct = 100, duration = 36000 }

-- Cibles : `scale[ile] = { niveau 1, niveau 5 }`, interpolees lineairement sur les 5 niveaux de l'ile puis arrondies au pas
-- `step`. `field` : champ de l'evenement « run » ; `best` : record d'UNE course (pas de cumul) ; `minTier` : palier minimal.
-- Chiffres et sources : Jeu-2-Rodeo-IMPL-RETOURS2-OBJECTIFS.md.
MissionCycle.DailyDefs = {
	-- FACILES (1 etoile)
	{
		id = "d_explore",
		stars = 1,
		event = "finish_run",
		scale = { { 3, 4 }, { 4, 5 }, { 4, 5 }, { 5, 5 }, { 5, 6 } },
		label = "Terminer %s explorations",
	},
	{
		id = "d_crate",
		stars = 1,
		event = "crate",
		scale = { { 8, 15 }, { 14, 20 }, { 15, 20 }, { 16, 22 }, { 18, 24 } },
		label = "Ramasser %s caisses d'argent",
	},
	{
		id = "d_jumps",
		stars = 1,
		event = "run",
		field = "swaps",
		scale = { { 12, 25 }, { 25, 35 }, { 28, 38 }, { 30, 40 }, { 32, 45 } },
		label = "Sauter sur %s animaux",
	},
	-- MOYENNES (2 etoiles)
	{
		id = "d_capture",
		stars = 2,
		event = "capture",
		scale = { { 3, 6 }, { 6, 8 }, { 7, 9 }, { 8, 10 }, { 9, 12 } },
		label = "Capturer %s animaux",
	},
	-- ~3,5 courses de l'ile : debutant au niveau 1, intermediaire au niveau 5 (Savane) ; intermediaire -> avance ensuite
	{
		id = "d_coins",
		stars = 2,
		event = "coins",
		step = 50,
		scale = { { 500, 1400 }, { 1800, 3500 }, { 2200, 4400 }, { 2700, 5400 }, { 3200, 6500 } },
		label = "Récolter %s pièces en course",
	},
	{
		id = "d_run_distance",
		stars = 2,
		event = "run",
		field = "distance",
		best = true,
		step = 100,
		scale = { { 500, 1500 }, { 1400, 2200 }, { 1400, 2200 }, { 1500, 2300 }, { 1500, 2400 } },
		label = "Parcourir %s m en une seule course",
	},
	-- DIFFICILES (3 etoiles)
	{
		id = "d_run_swaps",
		stars = 3,
		event = "run",
		field = "swaps",
		best = true,
		scale = { { 5, 12 }, { 12, 18 }, { 14, 20 }, { 15, 22 }, { 16, 25 } },
		label = "Enchaîner %s sauts en une seule course",
	},
	{
		id = "d_run_survive",
		stars = 3,
		event = "run",
		field = "duration",
		best = true,
		step = 5,
		scale = { { 45, 100 }, { 80, 120 }, { 80, 120 }, { 90, 130 }, { 90, 140 } },
		label = "Tenir %s s en une seule course",
	},
	-- especes disponibles (SpawnProgression) : Savane 2 / 5 / 8 / 10 / 11 selon le niveau, iles suivantes 4 au niveau 1 ;
	-- cible toujours en dessous (test missioncycle)
	{
		id = "d_run_species",
		stars = 3,
		event = "run",
		field = "distinct",
		best = true,
		minTier = 2,
		scale = { { 2, 6 }, { 4, 6 }, { 4, 6 }, { 4, 6 }, { 4, 7 } },
		label = "Monter %s espèces différentes en une seule course",
	},
	-- pelage Insolite ou mieux : impossible a voir avant la fin de l'intro des variantes (Variants.gateFor) -> Jungle
	{
		id = "d_variant",
		stars = 3,
		event = "capture",
		filter = { fancy = true },
		minTier = 6,
		scale = { { 1, 1 }, { 2, 3 }, { 2, 3 }, { 2, 3 }, { 3, 4 } },
		label = "Capturer %s animaux au pelage rare (Insolite ou mieux)",
	},
}

MissionCycle.WeeklyDefs = {
	{
		id = "w_explore",
		event = "finish_run",
		scale = { { 15, 25 }, { 25, 30 }, { 25, 30 }, { 30, 35 }, { 30, 40 } },
		label = "Terminer %s explorations",
	},
	{
		id = "w_distance",
		event = "distance",
		step = 1000,
		scale = { { 15000, 30000 }, { 30000, 40000 }, { 30000, 40000 }, { 35000, 45000 }, { 40000, 50000 } },
		label = "Parcourir %s m",
	},
	{
		id = "w_species",
		event = "capture",
		distinct = true,
		scale = { { 2, 8 }, { 4, 8 }, { 4, 8 }, { 4, 8 }, { 4, 9 } },
		label = "Capturer %s espèces différentes",
	},
	{
		id = "w_upgrade",
		event = "habitat_upgrade",
		scale = { { 2, 3 }, { 3, 4 }, { 3, 5 }, { 3, 5 }, { 4, 6 } },
		label = "Améliorer %s habitats",
	},
	{
		id = "w_best_distance",
		event = "run",
		field = "distance",
		best = true,
		step = 100,
		scale = { { 1000, 2500 }, { 2200, 3200 }, { 2200, 3200 }, { 2300, 3300 }, { 2400, 3500 } },
		label = "Atteindre %s m en une seule course",
	},
	{
		id = "w_discover",
		event = "discover",
		scale = { { 2, 4 }, { 3, 5 }, { 3, 5 }, { 3, 5 }, { 4, 6 } },
		label = "Ajouter %s nouveaux pelages à la collection",
	},
	{
		id = "w_jumps",
		event = "run",
		field = "swaps",
		step = 10,
		scale = { { 60, 120 }, { 150, 200 }, { 160, 220 }, { 180, 240 }, { 200, 260 } },
		label = "Sauter sur %s animaux",
	},
	{
		id = "w_rare",
		event = "capture",
		filter = { rare = true },
		minTier = 6,
		scale = { { 1, 1 }, { 1, 2 }, { 1, 2 }, { 2, 2 }, { 2, 3 } },
		label = "Obtenir %s variantes rares ou mieux",
	},
	{
		id = "w_dailies",
		dailies = true,
		scale = { { 10, 12 }, { 12, 15 }, { 12, 15 }, { 12, 15 }, { 12, 15 } },
		label = "Terminer %s quotidiennes",
	},
}

-- Generation 1 (avant la refonte S4) : seulement pour finir un jour / une semaine ouvert avec l'ancienne version.
-- Cibles par rang d'ile (Savane, Jungle, Montagne, Neige, Antique), recompense DAILY_BASE / WEEKLY_BASE x mult.
MissionCycle.LegacyDailyDefs = {
	{ id = "d_capture", event = "capture", targets = { 6, 8, 10, 12, 14 }, label = "Capturer %s animaux" },
	{ id = "d_explore", event = "finish_run", targets = { 4, 4, 4, 4, 4 }, label = "Terminer %s explorations" },
	{
		id = "d_distance",
		event = "distance",
		targets = { 3000, 4000, 5000, 6000, 7000 },
		label = "Parcourir %s m au total",
	},
	{ id = "d_crate", event = "crate", targets = { 6, 6, 6, 6, 6 }, label = "Ramasser %s caisses d'argent" },
	{
		id = "d_coins",
		event = "coins",
		targets = { 400, 1500, 1800, 4500, 5400 },
		label = "Récolter %s pièces en course",
	},
	{
		id = "d_species",
		event = "capture",
		islandSpecies = true,
		targets = { 1, 1, 1, 1, 1 },
		label = "Capturer %s animal de l'île",
	},
}
local LEGACY_DAILY_OFFSETS = { 0, 1, 3 }
MissionCycle.LegacyWeeklyDefs = {
	{
		id = "w_species",
		event = "capture",
		distinct = true,
		targets = { 8, 8, 8, 8, 8 },
		label = "Capturer %s espèces différentes",
	},
	{ id = "w_explore", event = "finish_run", targets = { 25, 25, 25, 25, 25 }, label = "Terminer %s explorations" },
	{
		id = "w_distance",
		event = "distance",
		targets = { 30000, 30000, 30000, 30000, 30000 },
		label = "Parcourir %s m",
	},
	{ id = "w_upgrade", event = "habitat_upgrade", targets = { 2, 2, 2, 2, 2 }, label = "Améliorer %s habitats" },
	{
		id = "w_rare",
		event = "capture",
		filter = { rare = true },
		targets = { 1, 1, 1, 1, 1 },
		label = "Obtenir %s variante rare ou mieux",
	},
	{ id = "w_dailies", dailies = true, targets = { 12, 12, 12, 12, 12 }, label = "Terminer %s quotidiennes" },
}

local DEFS = { [1] = {}, [2] = {} } -- [generation][id] = def
for _, d in MissionCycle.DailyDefs do
	DEFS[2][d.id] = d
	d.kind = "daily"
end
for _, d in MissionCycle.WeeklyDefs do
	DEFS[2][d.id] = d
	d.kind = "weekly"
end
for _, d in MissionCycle.LegacyDailyDefs do
	DEFS[1][d.id] = d
	d.kind = "daily"
end
for _, d in MissionCycle.LegacyWeeklyDefs do
	DEFS[1][d.id] = d
	d.kind = "weekly"
end
local bonusIds = { "bonus_day", "bonus_week4", "bonus_week5" }

-- CLES ---------------------------------------------------------------------------------------------------------------
function MissionCycle.dayKey(now)
	if type(now) ~= "number" or now ~= now or now < 0 or now == math.huge then
		return 0
	end
	return math.floor(now / MissionCycle.DAY)
end

-- Semaine UTC commencant le lundi (le jour 0 = jeudi 1er janvier 1970 : le lundi est le jour 4).
function MissionCycle.weekKey(now)
	return math.floor((MissionCycle.dayKey(now) + 3) / 7)
end

local function clampRank(rank)
	if type(rank) ~= "number" or rank ~= rank then
		return 1
	end
	return math.clamp(math.floor(rank), 1, #Islands.Order)
end

-- PALIER ---------------------------------------------------------------------------------------------------------------
local function clampTier(tier)
	if type(tier) == "function" then
		local ok, v = pcall(tier) -- palier calcule seulement a l'ouverture d'un jour / d'une semaine (serveur : paresseux)
		tier = ok and v or 1
	end
	if type(tier) ~= "number" or tier ~= tier then
		return 1
	end
	return math.clamp(math.floor(tier), 1, MissionCycle.TIERS)
end
MissionCycle.clampTier = clampTier

-- Palier 1..25 depuis le rang d'ile (1..5) et le niveau d'exploration (1..5 ; 99 = ile terminee -> 5).
function MissionCycle.tierOf(rank, level)
	local l = (type(level) == "number" and level == level) and math.clamp(math.floor(level), 1, MissionCycle.LEVELS)
		or 1
	return (clampRank(rank) - 1) * MissionCycle.LEVELS + l
end

function MissionCycle.rankOfTier(tier)
	return math.floor((clampTier(tier) - 1) / MissionCycle.LEVELS) + 1
end

function MissionCycle.levelOfTier(tier)
	return (clampTier(tier) - 1) % MissionCycle.LEVELS + 1
end

-- Multiplicateur de course de l'ile de rang `rank` (les memes valeurs que les caisses d'argent).
function MissionCycle.mult(rank)
	local id = Islands.Order[clampRank(rank)]
	return Economy.zoneMult(Islands.Zones[id][1])
end

-- Cible d'une mission de generation 2 au palier `tier`.
function MissionCycle.scaled(def, tier)
	local t = clampTier(tier)
	local a = def.scale[MissionCycle.rankOfTier(t)]
	local f = (MissionCycle.levelOfTier(t) - 1) / (MissionCycle.LEVELS - 1)
	local v = a[1] + (a[2] - a[1]) * f
	local step = def.step or 1
	return math.max(step, math.floor(v / step + 0.5) * step)
end

-- Compatibilite (outils, tests) : cible d'une definition, de generation 1 (`targets` par rang) ou 2 (`scale`, palier).
function MissionCycle.target(def, tierOrRank)
	if def.targets then
		return def.targets[clampRank(tierOrRank)]
	end
	return MissionCycle.scaled(def, tierOrRank)
end

local function eligible(defs, tier)
	local out = {}
	for _, d in defs do
		if (d.minTier or 1) <= tier then
			table.insert(out, d)
		end
	end
	return out
end

-- TIRAGE (deterministe) ----------------------------------------------------------------------------------------------
-- Une quotidienne par difficulte (facile, moyenne, difficile) : rotation par jour dans chaque groupe d'etoiles ; deux jours
-- consecutifs n'ont jamais la meme mission dans un groupe (groupes de 2 missions ou plus), et jamais deux fois la meme le
-- meme jour (groupes disjoints).
function MissionCycle.dailyIds(day, tier)
	local t = clampTier(tier)
	local out = {}
	for stars = 1, 3 do
		local pool = {}
		for _, d in eligible(MissionCycle.DailyDefs, t) do
			if d.stars == stars then
				table.insert(pool, d)
			end
		end
		if #pool > 0 then
			table.insert(out, pool[(day + stars - 1) % #pool + 1].id)
		end
	end
	return out
end

-- 5 hebdomadaires : fenetre glissante de 5 dans la liste des hebdomadaires du palier (celles qui manquent tournent).
function MissionCycle.weeklyIds(week, tier)
	local pool = eligible(MissionCycle.WeeklyDefs, clampTier(tier))
	local out, n = {}, #pool
	for i = 0, math.min(MissionCycle.WEEKLY_COUNT, n) - 1 do
		table.insert(out, pool[(week + i) % n + 1].id)
	end
	return out
end

-- Tirages de la generation 1 (identiques a l'ancienne version : un jour ouvert avant la refonte garde ses missions).
function MissionCycle.legacyDailyIds(day)
	local out, n = {}, #MissionCycle.LegacyDailyDefs
	for i, off in LEGACY_DAILY_OFFSETS do
		out[i] = MissionCycle.LegacyDailyDefs[(day + off) % n + 1].id
	end
	return out
end

function MissionCycle.legacyWeeklyIds(week)
	local out, n = {}, #MissionCycle.LegacyWeeklyDefs
	local skip = week % n
	for i, d in MissionCycle.LegacyWeeklyDefs do
		if (i - 1) ~= skip then
			table.insert(out, d.id)
		end
	end
	return out
end

-- ETAT ---------------------------------------------------------------------------------------------------------------
local function freshDaily(day, tier, gen, rank)
	local t = clampTier(tier)
	if gen == 1 then
		return {
			gen = 1,
			day = day,
			tier = t,
			rank = clampRank(rank),
			ids = MissionCycle.legacyDailyIds(day),
			progress = {},
			claimed = {},
		}
	end
	return {
		gen = 2,
		day = day,
		tier = t,
		rank = MissionCycle.rankOfTier(t),
		ids = MissionCycle.dailyIds(day, t),
		progress = {},
		claimed = {},
	}
end

local function freshWeekly(week, tier, gen, rank)
	local t = clampTier(tier)
	return {
		gen = gen == 1 and 1 or 2,
		week = week,
		tier = t,
		rank = gen == 1 and clampRank(rank) or MissionCycle.rankOfTier(t),
		ids = gen == 1 and MissionCycle.legacyWeeklyIds(week) or MissionCycle.weeklyIds(week, t),
		progress = {},
		claimed = {},
		species = {}, -- especes capturees cette semaine (w_species)
		dailies = 0, -- quotidiennes reclamees cette semaine (w_dailies)
	}
end

-- `tier` : palier 1..25 (nombre, ou fonction appelee seulement a l'ouverture d'un jour / d'une semaine).
function MissionCycle.newState(now, tier)
	local t = clampTier(tier)
	return {
		version = MissionCycle.VERSION,
		d = freshDaily(MissionCycle.dayKey(now), t),
		w = freshWeekly(MissionCycle.weekKey(now), t),
		bonus = {}, -- [bonus_day] = cle de jour ; [bonus_week4/5] = cle de semaine de la derniere reclamation
	}
end

-- Avance les horloges. La cle ne recule JAMAIS. Renvoie true si l'etat a change (a sauvegarder).
function MissionCycle.rollover(state, now, tier)
	local changed = false
	local day, week = MissionCycle.dayKey(now), MissionCycle.weekKey(now)
	local t = nil
	if day > state.d.day then
		t = clampTier(tier)
		state.d = freshDaily(day, t)
		changed = true
	end
	if week > state.w.week then
		state.w = freshWeekly(week, t or clampTier(tier))
		changed = true
	end
	return changed
end

local function defOf(scope, id)
	return DEFS[scope.gen == 1 and 1 or 2][id]
end

local function targetOf(scope, def)
	if scope.gen == 1 then
		return def.targets[clampRank(scope.rank)]
	end
	return MissionCycle.scaled(def, scope.tier)
end

local function countKeys(t)
	local n = 0
	for _ in t do
		n += 1
	end
	return n
end

local function progressOf(state, scope, def)
	local target = targetOf(scope, def)
	if def.distinct then
		return math.min(countKeys(state.w.species), target)
	elseif def.dailies then
		return math.min(state.w.dailies, target)
	end
	return math.min(scope.progress[def.id] or 0, target)
end

local function countClaimed(scope)
	local n = 0
	for _, id in scope.ids do
		if scope.claimed[id] then
			n += 1
		end
	end
	return n
end

local function validAmount(amount)
	return type(amount) == "number" and amount == amount and amount > 0 and amount < math.huge
end

local function matches(scope, def, event)
	if def.event ~= event.type then
		return false
	end
	if def.filter then
		for k, v in def.filter do
			if event[k] ~= v then
				return false
			end
		end
	end
	if def.islandSpecies then
		return event.island ~= nil and event.island == Islands.Order[clampRank(scope.rank)]
	end
	return true
end

-- Valeur d'un evenement pour une mission (nil = ignore). Champ d'un evenement « run » ou montant (plafonne).
local function valueOf(def, event)
	local v, cap
	if def.field then
		v, cap = event[def.field], MissionCycle.RUN_CAP[def.field]
	else
		v, cap = event.amount == nil and 1 or event.amount, MissionCycle.EVENT_CAP[event.type]
	end
	if not cap or not validAmount(v) then
		return nil
	end
	v = math.min(math.floor(v), cap)
	return v >= 1 and v or nil
end

-- Evenement serveur { type, amount?, animal?, rare?, fancy?, island?, distance?, swaps?, distinct?, duration? }.
-- Renvoie les ids nouvellement TERMINES (a reclamer).
function MissionCycle.applyEvent(state, event, now, tier)
	MissionCycle.rollover(state, now, tier)
	local done = {}
	if type(event) ~= "table" or type(event.type) ~= "string" then
		return done
	end
	local function touch(scope)
		for _, id in scope.ids do
			local def = defOf(scope, id)
			if def and not def.dailies and matches(scope, def, event) then
				local v = valueOf(def, event)
				if v then
					local target = targetOf(scope, def)
					local before = progressOf(state, scope, def)
					if def.distinct then
						local name = event.animal
						if type(name) == "string" and #name <= 32 and #name > 0 and countKeys(state.w.species) < 64 then
							state.w.species[name] = true
						end
					elseif def.best then
						scope.progress[id] = math.max(before, math.min(target, v)) -- record d'UNE course
					else
						scope.progress[id] = math.min(target, before + v)
					end
					if before < target and progressOf(state, scope, def) >= target then
						table.insert(done, id)
					end
				end
			end
		end
	end
	touch(state.d)
	touch(state.w)
	return done
end

-- RECOMPENSES --------------------------------------------------------------------------------------------------------
local function coinsOf(scope, def)
	local base
	if scope.gen == 1 then
		base = def.kind == "daily" and MissionCycle.DAILY_BASE or MissionCycle.WEEKLY_BASE
	elseif def.kind == "daily" then
		base = MissionCycle.DAILY_REWARD[def.stars] or MissionCycle.DAILY_REWARD[1]
	else
		base = MissionCycle.WEEKLY_BASE
	end
	return math.floor(base * MissionCycle.mult(scope.rank))
end

local function bonusState(state, id)
	-- Renvoie (clef de portee courante, deja reclame cette portee ?, eligible ?)
	if id == "bonus_day" then
		local n = countClaimed(state.d)
		return state.d.day, state.bonus.bonus_day == state.d.day, n >= #state.d.ids
	end
	local n = countClaimed(state.w)
	local need = id == "bonus_week5" and math.min(MissionCycle.WEEKLY_COUNT, #state.w.ids) or math.min(4, #state.w.ids)
	return state.w.week, state.bonus[id] == state.w.week, n >= need
end

-- Reclame une mission (« d_… », « w_… ») ou un bonus (« bonus_day », « bonus_week4 », « bonus_week5 »).
-- Renvoie (true, { coins }) ou (false, raison). Reclamer deux fois la meme cle = une seule recompense.
function MissionCycle.claim(state, id, now, tier)
	MissionCycle.rollover(state, now, tier)
	if type(id) ~= "string" then
		return false, "inconnue"
	end
	if MissionCycle.BONUS[id] then
		local key, already, eligibleNow = bonusState(state, id)
		if already then
			return false, "deja_reclamee"
		end
		if not eligibleNow then
			return false, "incomplete"
		end
		state.bonus[id] = key
		local scopeRank = id == "bonus_day" and state.d.rank or state.w.rank
		return true, { coins = math.floor(MissionCycle.BONUS[id] * MissionCycle.mult(scopeRank)), bonus = true }
	end
	local scope = (id:sub(1, 2) == "d_" and state.d) or (id:sub(1, 2) == "w_" and state.w) or nil
	local def = scope and defOf(scope, id)
	if not def or not table.find(scope.ids, id) then
		return false, "inconnue"
	end
	if scope.claimed[id] then
		return false, "deja_reclamee"
	end
	if progressOf(state, scope, def) < targetOf(scope, def) then
		return false, "incomplete"
	end
	scope.claimed[id] = true
	if def.kind == "daily" then
		state.w.dailies = math.min(state.w.dailies + 1, 1000)
	end
	return true, { coins = coinsOf(scope, def) }
end

-- VUE (pour l'interface : jamais d'horloge, des durees restantes) -------------------------------------------------------
-- 1500 -> « 1 500 » (espace insecable, deja utilisee par MissionsModel ; lisible sur telephone).
function MissionCycle.formatNumber(n)
	local s = tostring(math.floor(tonumber(n) or 0))
	local head = #s % 3
	local parts = head > 0 and { s:sub(1, head) } or {}
	for i = head + 1, #s, 3 do
		table.insert(parts, s:sub(i, i + 2))
	end
	return table.concat(parts, "\u{00A0}")
end

local function rowOf(state, scope, def)
	local target, p = targetOf(scope, def), progressOf(state, scope, def)
	local status = scope.claimed[def.id] and "claimed" or (p >= target and "claimable" or "active")
	return {
		id = def.id,
		kind = def.kind,
		label = string.format(def.label, MissionCycle.formatNumber(target)),
		target = target,
		progress = p,
		reward = { coins = coinsOf(scope, def) },
		status = status,
		stars = def.kind == "daily" and (def.stars or 1) or nil, -- difficulte (quotidiennes de generation 2)
	}
end

function MissionCycle.view(state, now, tier)
	MissionCycle.rollover(state, now, tier)
	local daily, weekly, bonuses = {}, {}, {}
	for _, id in state.d.ids do
		table.insert(daily, rowOf(state, state.d, defOf(state.d, id)))
	end
	for _, id in state.w.ids do
		table.insert(weekly, rowOf(state, state.w, defOf(state.w, id)))
	end
	local labels = {
		bonus_day = "Les 3 quotidiennes du jour",
		bonus_week4 = "4 hebdomadaires sur 5",
		bonus_week5 = "5 hebdomadaires sur 5",
	}
	for _, id in bonusIds do
		local _, already, eligibleNow = bonusState(state, id)
		local scopeRank = id == "bonus_day" and state.d.rank or state.w.rank
		table.insert(bonuses, {
			id = id,
			kind = "bonus",
			label = labels[id],
			target = 1,
			progress = (already or eligibleNow) and 1 or 0,
			reward = { coins = math.floor(MissionCycle.BONUS[id] * MissionCycle.mult(scopeRank)) },
			status = already and "claimed" or (eligibleNow and "claimable" or "active"),
		})
	end
	local nextDay = (state.d.day + 1) * MissionCycle.DAY
	local nextWeek = ((state.w.week + 1) * 7 - 3) * MissionCycle.DAY -- lundi suivant 00:00 UTC
	return {
		Daily = daily,
		Weekly = weekly,
		Bonuses = bonuses,
		DayLeft = math.max(0, nextDay - now),
		WeekLeft = math.max(0, nextWeek - now),
	}
end

-- SAUVEGARDE ---------------------------------------------------------------------------------------------------------
-- Forme sauvegardee A PLAT (Profile.Missions.cycle) : le blob du profil est borne en profondeur (Profile.BLOB_MAX_DEPTH),
-- donc pas de sous-tables d / w ; les ids du jour et de la semaine ne sont pas stockes (derives de la cle, du palier et de
-- la generation, deterministes). Sans dGen / wGen : sauvegarde d'avant la refonte (generation 1, cibles par dRank).
local function int(v, lo, hi, default)
	if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
		return default
	end
	return math.clamp(math.floor(v), lo, hi)
end

local function cleanProgress(src, scope)
	local out = {}
	for id, v in pairs(type(src) == "table" and src or {}) do
		if type(id) == "string" and table.find(scope.ids, id) then
			out[id] = int(v, 0, targetOf(scope, defOf(scope, id)), 0)
		end
	end
	return out
end

local function cleanClaimed(src, ids)
	local out = {}
	for id, v in pairs(type(src) == "table" and src or {}) do
		if v == true and type(id) == "string" and table.find(ids, id) then
			out[id] = true
		end
	end
	return out
end

-- Donnees validees : ids connus, cles bornees, jamais plus avancees que l'instant courant + 1 jour (une valeur
-- corrompue ne doit pas bloquer les missions pour toujours). Recharger au meme instant restitue le MEME etat.
function MissionCycle.fromSaved(saved, now, tier)
	local state = MissionCycle.newState(now, tier)
	if type(saved) ~= "table" then
		return state
	end
	local today, thisWeek = MissionCycle.dayKey(now), MissionCycle.weekKey(now)
	local day = int(saved.dDay, 0, MissionCycle.MAX_KEY, nil)
	if day and day <= today + 1 then
		local gen = saved.dGen == 2 and 2 or 1
		local fresh =
			freshDaily(day, int(saved.dTier, 1, MissionCycle.TIERS, 1), gen, int(saved.dRank, 1, #Islands.Order, 1))
		fresh.progress = cleanProgress(saved.dProgress, fresh)
		fresh.claimed = cleanClaimed(saved.dClaimed, fresh.ids)
		state.d = fresh
	end
	local week = int(saved.wWeek, 0, MissionCycle.MAX_KEY, nil)
	if week and week <= thisWeek + 1 then
		local gen = saved.wGen == 2 and 2 or 1
		local fresh =
			freshWeekly(week, int(saved.wTier, 1, MissionCycle.TIERS, 1), gen, int(saved.wRank, 1, #Islands.Order, 1))
		fresh.progress = cleanProgress(saved.wProgress, fresh)
		fresh.claimed = cleanClaimed(saved.wClaimed, fresh.ids)
		local n = 0
		for name, v in pairs(type(saved.wSpecies) == "table" and saved.wSpecies or {}) do
			if v == true and type(name) == "string" and #name <= 32 and n < 64 then
				fresh.species[name] = true
				n += 1
			end
		end
		fresh.dailies = int(saved.wDailies, 0, 1000, 0)
		state.w = fresh
	end
	for _, id in bonusIds do
		local v = type(saved.bonus) == "table" and saved.bonus[id] or nil
		state.bonus[id] = int(v, 0, MissionCycle.MAX_KEY, nil)
	end
	MissionCycle.rollover(state, now, tier)
	return state
end

function MissionCycle.toSaved(state)
	local bonus = {}
	for id, v in pairs(state.bonus) do
		bonus[id] = v
	end
	return {
		version = state.version,
		dDay = state.d.day,
		dGen = state.d.gen,
		dTier = state.d.tier,
		dRank = state.d.rank,
		dProgress = state.d.progress,
		dClaimed = state.d.claimed,
		wWeek = state.w.week,
		wGen = state.w.gen,
		wTier = state.w.tier,
		wRank = state.w.rank,
		wProgress = state.w.progress,
		wClaimed = state.w.claimed,
		wSpecies = state.w.species,
		wDailies = state.w.dailies,
		bonus = bonus,
	}
end

-- Fusion de deux formes SAUVEGARDEES d'un meme joueur (SaveMerge) : `a` est modifie et renvoye. Par portee, la cle la plus
-- recente l'emporte ; a cle egale, progression = maximum, reclamations en union (une recompense deja versee ne se verse
-- jamais deux fois). A cle egale, generation et palier : la plus recente / le plus haut (les deux sessions ont ouvert le
-- meme jour, le palier ne fait que monter).
function MissionCycle.merge(a, b)
	if type(a) ~= "table" then
		return b
	elseif type(b) ~= "table" then
		return a
	end
	local function scope(keyName, fields)
		local ka, kb = tonumber(a[keyName]) or -1, tonumber(b[keyName]) or -1
		if kb > ka then
			a[keyName] = b[keyName]
			for _, f in fields do
				a[f] = b[f]
			end
		elseif kb == ka then
			for _, f in fields do
				local x, y = a[f], b[f]
				if type(x) == "table" and type(y) == "table" then
					for k, v in pairs(y) do
						if type(v) == "number" then
							x[k] = math.max(type(x[k]) == "number" and x[k] or 0, v)
						elseif v == true then
							x[k] = true
						end
					end
				elseif type(x) == "number" and type(y) == "number" then
					a[f] = math.max(x, y)
				elseif x == nil then
					a[f] = y
				end
			end
		end
	end
	scope("dDay", { "dGen", "dTier", "dRank", "dProgress", "dClaimed" })
	scope("wWeek", { "wGen", "wTier", "wRank", "wProgress", "wClaimed", "wSpecies", "wDailies" })
	a.bonus = type(a.bonus) == "table" and a.bonus or {}
	for _, id in bonusIds do
		local x, y = tonumber(a.bonus[id]) or 0, type(b.bonus) == "table" and tonumber(b.bonus[id]) or 0
		a.bonus[id] = math.max(x, y) > 0 and math.max(x, y) or nil
	end
	return a
end

return MissionCycle
