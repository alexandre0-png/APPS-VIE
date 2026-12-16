-- ZooSave : sauvegarde VERSIONNEE de tout le zoo (logique PURE) : habitats et niveaux, decorations, plan, inventaire,
-- caisse, proprete, reputation, revenus et historique des visiteurs, calendrier de 30 jours, achats Robux confirmes.
-- Rien n'est cru : chaque champ est revalide au chargement (especes, objets, collisions, bornes, nombres finis).
-- Version superieure a la notre : copie intacte, a ne jamais reecrire (canSave).
local ZooData, ZooState, Habitats, Layout, ZooStats, Shop, ZooName
if script and script.Parent then
	ZooData = require(script.Parent:WaitForChild("ZooData"))
	ZooState = require(script.Parent:WaitForChild("ZooState"))
	Habitats = require(script.Parent:WaitForChild("Habitats"))
	Layout = require(script.Parent:WaitForChild("ZooLayout"))
	ZooStats = require(script.Parent:WaitForChild("ZooStats"))
	Shop = require(script.Parent:WaitForChild("ZooShop"))
	ZooName = require(script.Parent:WaitForChild("ZooName"))
else
	ZooData = require("./ZooData")
	ZooState = require("./ZooState")
	Habitats = require("./Habitats")
	Layout = require("./ZooLayout")
	ZooStats = require("./ZooStats")
	Shop = require("./ZooShop")
	ZooName = require("./ZooName")
end

local ZooSave = {}

ZooSave.VERSION = ZooState.VERSION

local function num(v, lo, hi, fallback)
	if not ZooState.isNumber(v) then
		return fallback
	end
	return ZooState.clamp(v, lo, hi)
end

local function int(v, lo, hi, fallback)
	local n = num(v, lo, hi, nil)
	if n == nil then
		return fallback
	end
	return math.floor(n)
end

-- SERIALISATION ----------------------------------------------------------------------------------------

function ZooSave.serialize(state)
	local out = {
		version = ZooSave.VERSION,
		name = state.name,
		theme = state.theme,
		habitats = {},
		layout = { nextUid = state.layout.nextUid, items = {} },
		inventory = {},
		cash = state.cash,
		clean = state.clean,
		reputation = state.reputation,
		ticket = state.ticket,
		lastTick = state.lastTick,
		chest = state.chest,
		stats = ZooState.deepCopy(state.stats),
		calendar = ZooState.deepCopy(state.calendar),
		robuxGrants = ZooState.deepCopy(state.robuxGrants),
		bonusGrants = ZooState.deepCopy(state.bonusGrants),
		tokenGrants = ZooState.deepCopy(state.tokenGrants or {}),
		tokenUsed = ZooState.deepCopy(state.tokenUsed or {}),
		UpgradeTokens = ZooState.refreshTokens(state), -- informatif : toujours recalcule au chargement
	}
	for id, h in pairs(state.habitats) do
		out.habitats[id] = { level = h.level, decor = ZooState.deepCopy(h.decor), style = h.style }
	end
	for _, item in ipairs(state.layout.items) do
		table.insert(
			out.layout.items,
			{ uid = item.uid, id = item.id, x = item.x, z = item.z, r = item.r, species = item.species }
		)
	end
	for id, n in pairs(state.inventory) do
		if n > 0 then
			out.inventory[id] = n
		end
	end
	return out
end

-- CHARGEMENT ---------------------------------------------------------------------------------------------

local function loadStats(raw, state)
	if type(raw) ~= "table" then
		return
	end
	if type(raw.days) == "table" then
		local keys, byNum = {}, {}
		for k, d in pairs(raw.days) do
			local n = tonumber(k)
			-- cle canonique uniquement ("5", pas "5.0" ni "1e3") : evite les doublons et les lectures vides
			if
				n
				and n == math.floor(n)
				and n >= 0
				and n < 1e7
				and type(d) == "table"
				and tostring(n) == tostring(k)
			then
				table.insert(keys, n)
				byNum[n] = d
			end
		end
		table.sort(keys)
		while #keys > ZooStats.HISTORY_DAYS do
			table.remove(keys, 1)
		end
		for _, n in ipairs(keys) do
			local d = byNum[n]
			local delta = { visits = {} }
			for _, field in ipairs({ "visitors", "revenue", "expenses", "tickets", "stops", "shops", "satSum", "satN" }) do
				delta[field] = num(d[field], 0, 1e12, 0)
			end
			if type(d.visits) == "table" then
				local count = 0
				for species, v in pairs(d.visits) do
					if ZooData.SpeciesById[species] and count < 80 then
						delta.visits[species] = num(v, 0, 1e12, 0)
						count += 1
					end
				end
			end
			-- on repose le compartiment tel quel sans toucher aux totaux (ils sont relus plus bas)
			state.stats.days[tostring(n)] = nil
			ZooStats.record(state, n, delta)
		end
	end
	local t = type(raw.totals) == "table" and raw.totals or {}
	state.stats.totals = {
		visitors = num(t.visitors, 0, 1e12, 0),
		revenue = num(t.revenue, 0, 1e12, 0),
		expenses = num(t.expenses, 0, 1e12, 0),
	}
end

-- Retourne (etat, statut) : "new" | "current" | "migrated" | "future" (copie neutre, ne pas sauvegarder).
function ZooSave.deserialize(data, now)
	local state = ZooState.new(now)
	if type(data) ~= "table" then
		return state, "new"
	end
	local version = data.version
	if ZooState.isNumber(version) and version > ZooSave.VERSION then
		return state, "future"
	end
	local status = (ZooState.isNumber(version) and version == ZooSave.VERSION) and "current" or "migrated"

	-- habitats
	if type(data.habitats) == "table" then
		for id, h in pairs(data.habitats) do
			if Habitats.isKnown(id) and type(h) == "table" then
				local decor = {}
				if type(h.decor) == "table" then
					for i = 1, math.min(#h.decor, ZooData.MaxDecorPerHabitat) do
						local d = ZooData.DecorationById[h.decor[i]]
						if d and d.Kind == "habitat" then
							table.insert(decor, d.Id)
						end
					end
				end
				local style = "safari"
				for _, name in ipairs(ZooData.Styles) do
					if h.style == name then
						style = name
					end
				end
				state.habitats[id] = { level = int(h.level, 1, Habitats.MAX_LEVEL, 1), decor = decor, style = style }
			end
		end
	end
	-- inventaire
	if type(data.inventory) == "table" then
		for id, n in pairs(data.inventory) do
			local d = type(id) == "string" and ZooData.DecorationById[id] or nil
			if d and not d.Unlimited then
				local count = int(n, 0, ZooState.MAX_COUNT, 0)
				if count > 0 then
					state.inventory[id] = count
				end
			end
		end
	end
	-- plan : les objets sont revalides (collisions, grille) dans l'ordre des uid ; ce qui est invalide est rendu a l'inventaire
	if type(data.layout) == "table" and type(data.layout.items) == "table" then
		local raws = {}
		for _, raw in ipairs(data.layout.items) do
			if type(raw) == "table" then
				table.insert(raws, raw)
			end
		end
		table.sort(raws, function(a, b)
			return (ZooState.isNumber(a.uid) and a.uid or math.huge) < (ZooState.isNumber(b.uid) and b.uid or math.huge)
		end)
		for index, raw in ipairs(raws) do
			if index <= ZooData.MaxItems * 2 then
				local ok = Layout.restore(state, raw)
				if not ok then
					local d = type(raw.id) == "string" and ZooData.DecorationById[raw.id] or nil
					if d and not d.Unlimited and d.Kind ~= "habitat" then
						state.inventory[d.Id] = math.min((state.inventory[d.Id] or 0) + 1, ZooState.MAX_COUNT)
					end
				end
			end
		end
	end
	state.layout.nextUid =
		math.max(state.layout.nextUid, int(type(data.layout) == "table" and data.layout.nextUid or 1, 1, 1e9, 1))
	Layout.ensureDefault(state)

	-- nom : revalide au chargement (un nom invalide ou absent redevient le nom par defaut) ; theme : style connu seulement
	local nameOk, canonical = ZooName.validate(data.name)
	state.name = nameOk and canonical or ZooState.DEFAULT_NAME
	state.theme = "safari"
	for _, style in ipairs(ZooData.Styles) do
		if data.theme == style then
			state.theme = style
		end
	end
	-- coherence : un style actif doit etre disponible (objet rejete au chargement, sauvegarde modifiee)
	Layout.fixTheme(state)
	for id, h in pairs(state.habitats) do
		if not Habitats.styleAvailable(state, id, h.style) then
			h.style = "safari"
		end
	end
	state.cash = num(data.cash, 0, ZooState.MAX_CASH, 0)
	state.clean = num(data.clean, 0, 1, 1)
	state.reputation = num(data.reputation, 0, 100, 50)
	state.ticket = int(data.ticket, ZooState.TICKET_MIN, ZooState.TICKET_MAX, ZooState.TICKET_DEFAULT)
	state.lastTick = math.min(num(data.lastTick, 0, 1e12, now), now) -- jamais dans le futur
	state.chest = int(data.chest, 0, 2, 0)
	loadStats(data.stats, state)

	local cal = type(data.calendar) == "table" and data.calendar or {}
	state.calendar.start = math.min(num(cal.start, 0, 1e12, now), now)
	state.calendar.cycle = int(cal.cycle, 1, 1e6, 1)
	-- serie de connexion (absente des anciennes sauvegardes : 0). lastAt peut etre un peu en avance (horloge d'un autre
	-- serveur) : borne a now + 1 jour, les reclamations attendent que l'horloge le rattrape (ReturnCalendar, anti-recul).
	state.calendar.streak = int(cal.streak, 0, 1e6, 0)
	state.calendar.best = math.max(int(cal.best, 0, 1e6, 0), state.calendar.streak)
	state.calendar.lastDay = int(cal.lastDay, 0, 1e8, 0)
	state.calendar.lastAt = math.min(num(cal.lastAt, 0, 1e12, 0), now + 86400)
	for _, field in ipairs({ "claimed", "bought", "rewarded" }) do
		if type(cal[field]) == "table" then
			for k, v in pairs(cal[field]) do
				local day = tonumber(k)
				if v == true and day and day == math.floor(day) and day >= 1 and day <= ZooData.CalendarDays then
					state.calendar[field][tostring(day)] = true
				end
			end
		end
	end
	if type(data.bonusGrants) == "table" then
		for key, v in pairs(data.bonusGrants) do
			if v == true and type(key) == "string" and ZooData.BonusDecor[key] ~= nil then
				state.bonusGrants[key] = true
			end
		end
	end
	-- jetons d'amelioration (P3) : cles validees ; absents des anciennes sauvegardes (aucun jeton) ; UpgradeTokens recalcule
	for _, field in ipairs({ "tokenGrants", "tokenUsed" }) do
		if type(data[field]) == "table" then
			for key, v in pairs(data[field]) do
				if v == true and ZooState.parseTokenKey(key) ~= nil then
					state[field][key] = true
				end
			end
		end
	end
	ZooState.refreshTokens(state)
	if type(data.robuxGrants) == "table" then
		for receipt, key in pairs(data.robuxGrants) do
			if
				type(receipt) == "string"
				and #receipt > 0
				and #receipt <= Shop.MAX_RECEIPT_ID
				and Shop.itemForProductKey(key) ~= nil
			then
				state.robuxGrants[receipt] = key
			end
		end
		Shop.pruneReceipts(state.robuxGrants, Shop.MAX_RECEIPTS) -- plafond deterministe (pas l'ordre aleatoire de pairs)
	end
	return state, status
end

function ZooSave.canSave(status)
	return status == "new" or status == "current" or status == "migrated"
end

-- Migration de l'ancien zoo (Zoo.lua : habitats { level, stored, lastTick }, 3 niveaux, revenu passif).
-- Les habitats et niveaux sont conserves ; le revenu passif accumule est verse a la caisse (rien n'est perdu).
function ZooSave.migrateLegacy(state, legacy)
	if type(legacy) ~= "table" or type(legacy.habitats) ~= "table" then
		return 0
	end
	local moved = 0
	for id, h in pairs(legacy.habitats) do
		if Habitats.isKnown(id) and type(h) == "table" then
			Habitats.unlock(state, id)
			local level = int(h.level, 1, 3, 1)
			if level > state.habitats[id].level then
				state.habitats[id].level = level
			end
			local stored = num(h.stored, 0, 1e6, 0)
			state.cash = math.min(state.cash + math.floor(stored), ZooState.MAX_CASH)
			moved += 1
		end
	end
	return moved
end

-- FUSION MONOTONE (UpdateAsync) --------------------------------------------------------------------------

-- Total possede d'un objet = inventaire + decorations d'habitat + objets poses. Ne diminue jamais (aucune vente).
local function totalOwned(state, id)
	local n = state.inventory[id] or 0
	for _, h in pairs(state.habitats) do
		for _, d in ipairs(h.decor) do
			if d == id then
				n += 1
			end
		end
	end
	for _, item in ipairs(state.layout.items) do
		if item.id == id then
			n += 1
		end
	end
	return n
end

-- Fusionne la session (`mine`, etat) avec la valeur stockee (`storedData`, brute). Une ecriture en retard ou concurrente
-- ne fait jamais perdre : habitat, niveau, objet possede, achat Robux confirme, historique. La session courante
-- reste maitre du plan, de la caisse et des reglages. Retourne (donnees a ecrire) ou (nil, raison).
-- frozen (verrou de session non confirme, DataService.canCredit faux) : on ecrit quand meme le zoo (les achats faits pendant
-- le gel ne sont pas perdus), mais sans pouvoir RECREER d'argent : caisse = minimum(session, stocke) et lastTick = maximum
-- (un autre serveur a pu encaisser entre-temps ; une caisse perimee ou un lastTick ancien rejoueraient le revenu).
function ZooSave.merge(mine, storedData, now, frozen)
	if storedData == nil then
		return ZooSave.serialize(mine), nil
	end
	local stored, status = ZooSave.deserialize(storedData, now)
	if not ZooSave.canSave(status) then
		return nil, "version_superieure"
	end
	local merged = ZooSave.deserialize(ZooSave.serialize(mine), now)
	if frozen == true then
		merged.cash = math.min(merged.cash, stored.cash)
		merged.lastTick = math.max(merged.lastTick, stored.lastTick)
	end
	for id, h in pairs(stored.habitats) do
		local cur = merged.habitats[id]
		if cur == nil then
			merged.habitats[id] = { level = h.level, decor = ZooState.deepCopy(h.decor), style = h.style }
		elseif h.level > cur.level then
			cur.level = h.level
		end
	end
	-- objets : on complete l'inventaire pour que le total possede ne baisse jamais
	for _, d in ipairs(ZooData.Decorations) do
		if not d.Unlimited then
			local diff = totalOwned(stored, d.Id) - totalOwned(merged, d.Id)
			if diff > 0 then
				merged.inventory[d.Id] = math.min((merged.inventory[d.Id] or 0) + diff, ZooState.MAX_COUNT)
			end
		end
	end
	for receipt, key in pairs(stored.robuxGrants) do
		if merged.robuxGrants[receipt] == nil then
			merged.robuxGrants[receipt] = key
		end
	end
	Shop.pruneReceipts(merged.robuxGrants, Shop.MAX_RECEIPTS)
	-- decors exclusifs : un drapeau pose n'est jamais retire (union) ; l'inventaire est deja complete ci-dessus
	for key in pairs(stored.bonusGrants) do
		merged.bonusGrants[key] = true
	end
	-- jetons : livraisons et utilisations ne font que grandir (union) ; disponibles = livres - utilises (jamais un jeton
	-- depense rendu par une ecriture en retard, jamais un jeton livre perdu)
	for _, field in ipairs({ "tokenGrants", "tokenUsed" }) do
		for key in pairs(stored[field]) do
			merged[field][key] = true
		end
	end
	ZooState.refreshTokens(merged)
	-- historique : maximum par jour et par champ
	for day, d in pairs(stored.stats.days) do
		local cur = merged.stats.days[day]
		if cur == nil then
			merged.stats.days[day] = ZooState.deepCopy(d)
		else
			for _, field in ipairs({ "visitors", "revenue", "expenses", "tickets", "stops", "shops", "satSum", "satN" }) do
				cur[field] = math.max(cur[field], d[field])
			end
			for species, n in pairs(d.visits) do
				cur.visits[species] = math.max(cur.visits[species] or 0, n)
			end
		end
	end
	for _, k in ipairs({ "visitors", "revenue", "expenses" }) do
		merged.stats.totals[k] = math.max(merged.stats.totals[k], stored.stats.totals[k])
	end
	-- calendrier : le cycle le plus avance l'emporte ; a cycle egal, union des reclamations
	if stored.calendar.cycle > merged.calendar.cycle then
		merged.calendar = ZooState.deepCopy(stored.calendar)
	elseif stored.calendar.cycle == merged.calendar.cycle then
		for _, field in ipairs({ "claimed", "bought", "rewarded" }) do
			for day in pairs(stored.calendar[field]) do
				merged.calendar[field][day] = true
			end
		end
		-- serie : celle de la reclamation la plus recente l'emporte (jamais de recul de lastAt)
		if (stored.calendar.lastAt or 0) > (merged.calendar.lastAt or 0) then
			merged.calendar.streak = stored.calendar.streak
			merged.calendar.lastDay = stored.calendar.lastDay
			merged.calendar.lastAt = stored.calendar.lastAt
		end
	end
	merged.calendar.best = math.max(merged.calendar.best or 0, stored.calendar.best or 0)
	return ZooSave.serialize(merged), nil
end

return ZooSave
