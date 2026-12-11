-- MissionCycle : missions QUOTIDIENNES et HEBDOMADAIRES (lot 7, logique PURE, aucun service Roblox, testable sous Lune).
-- Doc : Jeu-2-Rodeo-ECONOMIE-PROGRESSION-V2.md section 13. Regles fermes :
--  * le temps est TOUJOURS l'horloge serveur (UTC). Cle de jour = jours UTC depuis 1970 ; cle de semaine = semaine
--    commencant le lundi 00:00 UTC. Une cle ne recule jamais : horloge en arriere = aucun reset, aucun doublon ;
--  * un identifiant de mission ne se reclame qu'UNE fois par cle (drapeaux `claimed` effaces seulement quand la cle AVANCE) ;
--    une reconnexion immediate recharge le meme etat (meme cle) : rien n'est reverse ;
--  * AUCUN hasard : le choix du jour est une rotation deterministe, les recompenses sont des pieces FIXES
--    (les « caisses » Rare / Epique / Legendaire du doc n'existent pas encore : elles sont remplacees par un montant fixe
--    de pieces, voir BONUS) ; il n'y a aucun tirage, payant ou gratuit ;
--  * cibles et recompenses suivent l'ILE (rang 1 a 5) figee a l'ouverture du jour / de la semaine : recompense = base x
--    multiplicateur de course de l'ile (les memes valeurs que les caisses d'argent du lot 5b) ;
--  * D11 : la mission « recolter des pieces » compte les pieces de caisses d'argent, cible ~3 courses moyennes de l'ile.
local Economy, Islands
if script and script.Parent then
	Economy = require(script.Parent:WaitForChild("Economy"))
	Islands = require(script.Parent:WaitForChild("Islands"))
else
	Economy = require("./Economy")
	Islands = require("./Islands")
end

local MissionCycle = {}

MissionCycle.VERSION = 1
MissionCycle.DAY = 86400
MissionCycle.DAILY_COUNT = 3
MissionCycle.WEEKLY_COUNT = 5
MissionCycle.MAX_KEY = 1e7
-- Recompenses fixes (pieces, avant multiplicateur d'ile).
MissionCycle.DAILY_BASE = 100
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
MissionCycle.EVENT_CAP = { distance = 1000, coins = 7000, capture = 1, crate = 1, finish_run = 1, habitat_upgrade = 1 }

-- Cibles par rang d'ile : Savane, Jungle, Montagne, Neige, Antique.
MissionCycle.DailyDefs = {
	{ id = "d_capture", event = "capture", targets = { 6, 8, 10, 12, 14 }, label = "Capturer %d animaux" },
	{ id = "d_explore", event = "finish_run", targets = { 4, 4, 4, 4, 4 }, label = "Terminer %d explorations" },
	{
		id = "d_distance",
		event = "distance",
		targets = { 3000, 4000, 5000, 6000, 7000 },
		label = "Parcourir %d m au total",
	},
	{ id = "d_crate", event = "crate", targets = { 6, 6, 6, 6, 6 }, label = "Ramasser %d caisses d'argent" },
	-- ~3 courses moyennes de l'ile (doc 5.2 : 146 / 508 / 630 / 1 547 / 1 849 pieces la course)
	{
		id = "d_coins",
		event = "coins",
		targets = { 400, 1500, 1800, 4500, 5400 },
		label = "Récolter %d pièces en course",
	},
	{
		id = "d_species",
		event = "capture",
		islandSpecies = true,
		targets = { 1, 1, 1, 1, 1 },
		label = "Capturer %d animal de l'île",
	},
}
-- Rotation : trois familles par jour, decalage de {0, 1, 3} : 6 combinaisons, une famille de chaque jour differente.
local DAILY_OFFSETS = { 0, 1, 3 }

MissionCycle.WeeklyDefs = {
	{
		id = "w_species",
		event = "capture",
		distinct = true,
		targets = { 8, 8, 8, 8, 8 },
		label = "Capturer %d espèces différentes",
	},
	{ id = "w_explore", event = "finish_run", targets = { 25, 25, 25, 25, 25 }, label = "Terminer %d explorations" },
	{
		id = "w_distance",
		event = "distance",
		targets = { 30000, 30000, 30000, 30000, 30000 },
		label = "Parcourir %d m",
	},
	{ id = "w_upgrade", event = "habitat_upgrade", targets = { 2, 2, 2, 2, 2 }, label = "Améliorer %d habitats" },
	{
		id = "w_rare",
		event = "capture",
		filter = { rare = true },
		targets = { 1, 1, 1, 1, 1 },
		label = "Obtenir %d variante rare ou mieux",
	},
	{ id = "w_dailies", dailies = true, targets = { 12, 12, 12, 12, 12 }, label = "Terminer %d quotidiennes" },
}

local defsById = {}
for _, d in MissionCycle.DailyDefs do
	defsById[d.id] = d
	d.kind = "daily"
end
for _, d in MissionCycle.WeeklyDefs do
	defsById[d.id] = d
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
MissionCycle.clampRank = clampRank

-- Multiplicateur de course de l'ile de rang `rank` (les memes valeurs que les caisses d'argent).
function MissionCycle.mult(rank)
	local id = Islands.Order[clampRank(rank)]
	return Economy.zoneMult(Islands.Zones[id][1])
end

function MissionCycle.target(def, rank)
	return def.targets[clampRank(rank)]
end

-- TIRAGE (deterministe) ----------------------------------------------------------------------------------------------
function MissionCycle.dailyIds(day)
	local out, n = {}, #MissionCycle.DailyDefs
	for i, off in DAILY_OFFSETS do
		out[i] = MissionCycle.DailyDefs[(day + off) % n + 1].id
	end
	return out
end

-- 5 hebdomadaires sur 6 : celle qui manque tourne chaque semaine.
function MissionCycle.weeklyIds(week)
	local out, n = {}, #MissionCycle.WeeklyDefs
	local skip = week % n
	for i, d in MissionCycle.WeeklyDefs do
		if (i - 1) ~= skip then
			table.insert(out, d.id)
		end
	end
	return out
end

-- ETAT ---------------------------------------------------------------------------------------------------------------
local function freshDaily(day, rank)
	return {
		day = day,
		rank = clampRank(rank),
		ids = MissionCycle.dailyIds(day),
		progress = {},
		claimed = {},
	}
end

local function freshWeekly(week, rank)
	return {
		week = week,
		rank = clampRank(rank),
		ids = MissionCycle.weeklyIds(week),
		progress = {},
		claimed = {},
		species = {}, -- especes capturees cette semaine (w_species)
		dailies = 0, -- quotidiennes reclamees cette semaine (w_dailies)
	}
end

function MissionCycle.newState(now, rank)
	return {
		version = MissionCycle.VERSION,
		d = freshDaily(MissionCycle.dayKey(now), rank),
		w = freshWeekly(MissionCycle.weekKey(now), rank),
		bonus = {}, -- [bonus_day] = cle de jour ; [bonus_week4/5] = cle de semaine de la derniere reclamation
	}
end

-- Avance les horloges. La cle ne recule JAMAIS. Renvoie true si l'etat a change (a sauvegarder).
function MissionCycle.rollover(state, now, rank)
	local changed = false
	local day, week = MissionCycle.dayKey(now), MissionCycle.weekKey(now)
	if day > state.d.day then
		state.d = freshDaily(day, rank)
		changed = true
	end
	if week > state.w.week then
		state.w = freshWeekly(week, rank)
		changed = true
	end
	return changed
end

local function targetOf(state, def)
	local scope = def.kind == "daily" and state.d or state.w
	return MissionCycle.target(def, scope.rank)
end

local function progressOf(state, def)
	if def.kind == "weekly" then
		if def.distinct then
			local n = 0
			for _ in state.w.species do
				n += 1
			end
			return math.min(n, targetOf(state, def))
		elseif def.dailies then
			return math.min(state.w.dailies, targetOf(state, def))
		end
		return math.min(state.w.progress[def.id] or 0, targetOf(state, def))
	end
	return math.min(state.d.progress[def.id] or 0, targetOf(state, def))
end

local function claimedOf(state, def)
	local scope = def.kind == "daily" and state.d or state.w
	return scope.claimed[def.id] == true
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

local function matches(state, def, event)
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
		return event.island ~= nil and event.island == Islands.Order[state.d.rank]
	end
	return true
end

-- Evenement serveur { type, amount?, animal?, rare?, island? }. Renvoie les ids nouvellement TERMINES (a reclamer).
function MissionCycle.applyEvent(state, event, now, rank)
	MissionCycle.rollover(state, now, rank)
	local done = {}
	if type(event) ~= "table" or type(event.type) ~= "string" then
		return done
	end
	local cap = MissionCycle.EVENT_CAP[event.type]
	if not cap then
		return done
	end
	local amount = event.amount == nil and 1 or event.amount
	if not validAmount(amount) then
		return done
	end
	amount = math.min(math.floor(amount), cap)
	if amount < 1 then
		return done
	end
	local function touch(def, scope)
		if not table.find(scope.ids, def.id) or not matches(state, def, event) then
			return
		end
		local target = targetOf(state, def)
		local before = progressOf(state, def)
		if def.distinct then
			if type(event.animal) == "string" and #event.animal <= 32 and #event.animal > 0 then
				local n = 0
				for _ in state.w.species do
					n += 1
				end
				if n < 64 then
					state.w.species[event.animal] = true
				end
			end
		else
			scope.progress[def.id] = math.min(target, before + amount)
		end
		if before < target and progressOf(state, def) >= target then
			table.insert(done, def.id)
		end
	end
	for _, def in MissionCycle.DailyDefs do
		touch(def, state.d)
	end
	for _, def in MissionCycle.WeeklyDefs do
		touch(def, state.w)
	end
	return done
end

-- RECOMPENSES --------------------------------------------------------------------------------------------------------
local function coinsOf(def, rank)
	local base = def.kind == "daily" and MissionCycle.DAILY_BASE or MissionCycle.WEEKLY_BASE
	return math.floor(base * MissionCycle.mult(rank))
end

local function bonusState(state, id)
	-- Renvoie (clef de portee courante, deja reclame cette portee ?, eligible ?)
	if id == "bonus_day" then
		local n = countClaimed(state.d)
		return state.d.day, state.bonus.bonus_day == state.d.day, n >= #state.d.ids
	end
	local n = countClaimed(state.w)
	local need = id == "bonus_week5" and MissionCycle.WEEKLY_COUNT or 4
	return state.w.week, state.bonus[id] == state.w.week, n >= need
end

-- Reclame une mission (« d_… », « w_… ») ou un bonus (« bonus_day », « bonus_week4 », « bonus_week5 »).
-- Renvoie (true, { coins }) ou (false, raison). Reclamer deux fois la meme cle = une seule recompense.
function MissionCycle.claim(state, id, now, rank)
	MissionCycle.rollover(state, now, rank)
	if type(id) ~= "string" then
		return false, "inconnue"
	end
	if MissionCycle.BONUS[id] then
		local key, already, eligible = bonusState(state, id)
		if already then
			return false, "deja_reclamee"
		end
		if not eligible then
			return false, "incomplete"
		end
		state.bonus[id] = key
		local scopeRank = id == "bonus_day" and state.d.rank or state.w.rank
		return true, { coins = math.floor(MissionCycle.BONUS[id] * MissionCycle.mult(scopeRank)), bonus = true }
	end
	local def = defsById[id]
	local scope = def and (def.kind == "daily" and state.d or state.w)
	if not def or not table.find(scope.ids, id) then
		return false, "inconnue"
	end
	if claimedOf(state, def) then
		return false, "deja_reclamee"
	end
	if progressOf(state, def) < targetOf(state, def) then
		return false, "incomplete"
	end
	scope.claimed[id] = true
	if def.kind == "daily" then
		state.w.dailies = math.min(state.w.dailies + 1, 1000)
	end
	return true, { coins = coinsOf(def, scope.rank) }
end

-- VUE (pour l'interface : jamais d'horloge, des durees restantes) -------------------------------------------------------
local function rowOf(state, def)
	local scope = def.kind == "daily" and state.d or state.w
	local target, p = targetOf(state, def), progressOf(state, def)
	local status = scope.claimed[def.id] and "claimed" or (p >= target and "claimable" or "active")
	return {
		id = def.id,
		kind = def.kind,
		label = string.format(def.label, target),
		target = target,
		progress = p,
		reward = { coins = coinsOf(def, scope.rank) },
		status = status,
	}
end

function MissionCycle.view(state, now, rank)
	MissionCycle.rollover(state, now, rank)
	local daily, weekly, bonuses = {}, {}, {}
	for _, id in state.d.ids do
		table.insert(daily, rowOf(state, defsById[id]))
	end
	for _, id in state.w.ids do
		table.insert(weekly, rowOf(state, defsById[id]))
	end
	local labels = {
		bonus_day = "Les 3 quotidiennes du jour",
		bonus_week4 = "4 hebdomadaires sur 5",
		bonus_week5 = "5 hebdomadaires sur 5",
	}
	for _, id in bonusIds do
		local _, already, eligible = bonusState(state, id)
		local scopeRank = id == "bonus_day" and state.d.rank or state.w.rank
		table.insert(bonuses, {
			id = id,
			kind = "bonus",
			label = labels[id],
			target = 1,
			progress = (already or eligible) and 1 or 0,
			reward = { coins = math.floor(MissionCycle.BONUS[id] * MissionCycle.mult(scopeRank)) },
			status = already and "claimed" or (eligible and "claimable" or "active"),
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
-- donc pas de sous-tables d / w ; les ids du jour et de la semaine ne sont pas stockes (derives de la cle, deterministes).
local function int(v, lo, hi, default)
	if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
		return default
	end
	return math.clamp(math.floor(v), lo, hi)
end

local function cleanProgress(src, ids, targets)
	local out = {}
	for id, v in pairs(type(src) == "table" and src or {}) do
		if type(id) == "string" and table.find(ids, id) then
			out[id] = int(v, 0, targets(id), 0)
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
function MissionCycle.fromSaved(saved, now, rank)
	local state = MissionCycle.newState(now, rank)
	if type(saved) ~= "table" then
		return state
	end
	local today, thisWeek = MissionCycle.dayKey(now), MissionCycle.weekKey(now)
	local day = int(saved.dDay, 0, MissionCycle.MAX_KEY, nil)
	if day and day <= today + 1 then
		local fresh = freshDaily(day, int(saved.dRank, 1, #Islands.Order, 1))
		fresh.progress = cleanProgress(saved.dProgress, fresh.ids, function(id)
			return defsById[id].targets[fresh.rank]
		end)
		fresh.claimed = cleanClaimed(saved.dClaimed, fresh.ids)
		state.d = fresh
	end
	local week = int(saved.wWeek, 0, MissionCycle.MAX_KEY, nil)
	if week and week <= thisWeek + 1 then
		local fresh = freshWeekly(week, int(saved.wRank, 1, #Islands.Order, 1))
		fresh.progress = cleanProgress(saved.wProgress, fresh.ids, function(id)
			return defsById[id].targets[fresh.rank]
		end)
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
	MissionCycle.rollover(state, now, rank)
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
		dRank = state.d.rank,
		dProgress = state.d.progress,
		dClaimed = state.d.claimed,
		wWeek = state.w.week,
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
-- jamais deux fois).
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
	scope("dDay", { "dRank", "dProgress", "dClaimed" })
	scope("wWeek", { "wRank", "wProgress", "wClaimed", "wSpecies", "wDailies" })
	a.bonus = type(a.bonus) == "table" and a.bonus or {}
	for _, id in bonusIds do
		local x, y = tonumber(a.bonus[id]) or 0, type(b.bonus) == "table" and tonumber(b.bonus[id]) or 0
		a.bonus[id] = math.max(x, y) > 0 and math.max(x, y) or nil
	end
	return a
end

return MissionCycle
