-- ZooCalendar : calendrier de personnalisation sur 30 jours, renouvelable (logique PURE, horloge serveur).
-- Un cycle dure 30 jours a partir de `calendar.start`. Chaque jour propose une decoration (gratuite si annoncee,
-- sinon en pieces, ou en Robux). Les jours deja ouverts du cycle restent reclamables jusqu'a la fin du cycle.
-- Au renouvellement, les reclamations et achats du cycle repartent a zero ; l'inventaire n'est JAMAIS touche :
-- tous les objets obtenus sont conserves.
local ZooData, ZooState
if script and script.Parent then
	ZooData = require(script.Parent:WaitForChild("ZooData"))
	ZooState = require(script.Parent:WaitForChild("ZooState"))
else
	ZooData = require("./ZooData")
	ZooState = require("./ZooState")
end

local Calendar = {}

-- Renouvelle le cycle si 30 jours sont ecoules (plusieurs cycles d'absence = un seul passage). Retourne le nombre de cycles passes.
function Calendar.renew(state, now)
	if not ZooState.isNumber(now) then
		return 0
	end
	local cal = state.calendar
	if now < cal.start then
		cal.start = now -- horloge qui recule : on recale
		return 0
	end
	local cycles = math.floor((now - cal.start) / ZooData.CalendarSeconds)
	if cycles >= 1 then
		cal.start += cycles * ZooData.CalendarSeconds
		cal.cycle = math.min(cal.cycle + cycles, 1e6)
		cal.claimed = {}
		cal.bought = {}
		cal.rewarded = {}
	end
	return cycles
end

-- Jour courant du cycle (1..30).
function Calendar.today(state, now)
	local elapsed = math.max(0, now - state.calendar.start)
	return math.min(math.floor(elapsed / 86400) + 1, ZooData.CalendarDays)
end

-- Vue pour l'interface : 30 entrees, statut de chacune, jours restants avant le renouvellement.
function Calendar.view(state, now)
	Calendar.renew(state, now)
	local cal = state.calendar
	local today = Calendar.today(state, now)
	local entries = {}
	for _, e in ipairs(ZooData.Calendar) do
		local d = ZooData.DecorationById[e.Item]
		table.insert(entries, {
			Day = e.Day,
			Theme = e.Theme,
			Item = e.Item,
			Name = d.Name,
			Free = e.Free,
			Price = e.Price,
			-- offre Robux : exposee seulement si mise en vente (ZooData.CalendarRobuxSale) ; sinon masquee (Locked)
			Robux = e.Robux == true and e.Sale == true,
			Locked = e.Robux == true and e.Sale ~= true,
			Unlocked = e.Day <= today,
			Done = cal.claimed[tostring(e.Day)] == true or cal.bought[tostring(e.Day)] == true,
			Reward = e.Reward, -- pieces de base ; la vue du serveur les multiplie (RewardCoins)
			RewardDone = cal.rewarded[tostring(e.Day)] == true,
			Owned = state.inventory[e.Item] or 0,
		})
	end
	return {
		Cycle = cal.cycle,
		Today = today,
		DaysLeft = ZooData.CalendarDays - today + 1,
		RenewsAt = cal.start + ZooData.CalendarSeconds,
		Entries = entries,
	}
end

local function entryFor(day)
	if not ZooState.isNumber(day) or day ~= math.floor(day) or day < 1 or day > ZooData.CalendarDays then
		return nil
	end
	return ZooData.Calendar[day]
end

-- Recompense gratuite garantie d'un jour ouvert (pieces, aucun hasard). Retourne (ok, base | raison). Une seule fois par
-- jour et par cycle (drapeau `rewarded`, ecrit AVANT que le serveur ne credite les pieces).
function Calendar.reward(state, day, now)
	Calendar.renew(state, now)
	local e = entryFor(day)
	if not e then
		return false, "bad_day"
	end
	if day > Calendar.today(state, now) then
		return false, "not_yet"
	end
	local key = tostring(day)
	if state.calendar.rewarded[key] then
		return false, "already_rewarded"
	end
	state.calendar.rewarded[key] = true
	if day == ZooData.CalendarDays then
		-- jour 30 : decor exclusif du calendrier, livre une seule fois (drapeau serveur), avec les pieces du jour
		ZooState.grantBonus(state, "CalendarDay30")
	end
	return true, e.Reward
end

local function giveItem(state, id)
	state.inventory[id] = math.min((state.inventory[id] or 0) + 1, ZooState.MAX_COUNT)
end

-- Recupere la decoration GRATUITE d'un jour ouvert. Retourne ok, raison.
function Calendar.claim(state, day, now)
	Calendar.renew(state, now)
	local e = entryFor(day)
	if not e then
		return false, "bad_day"
	end
	if day > Calendar.today(state, now) then
		return false, "not_yet"
	end
	if not e.Free then
		return false, "not_free"
	end
	local key = tostring(day)
	if state.calendar.claimed[key] then
		return false, "already_claimed"
	end
	state.calendar.claimed[key] = true
	giveItem(state, e.Item)
	return true, nil
end

-- Achete en PIECES la decoration d'un jour ouvert. Retourne { ok, reason, coins, price }. Les offres Robux ne passent jamais ici.
function Calendar.buy(state, day, coins, now)
	Calendar.renew(state, now)
	local e = entryFor(day)
	if not e then
		return { ok = false, reason = "bad_day", coins = coins }
	end
	if day > Calendar.today(state, now) then
		return { ok = false, reason = "not_yet", coins = coins }
	end
	if e.Free then
		return { ok = false, reason = "free_item", coins = coins }
	end
	if e.Robux then
		return { ok = false, reason = "robux_only", coins = coins } -- vendue ou non, jamais payee en pieces
	end
	local key = tostring(day)
	if state.calendar.bought[key] then
		return { ok = false, reason = "already_bought", coins = coins }
	end
	if not ZooState.isNumber(coins) or coins < e.Price then
		return { ok = false, reason = "not_enough_coins", coins = coins, price = e.Price }
	end
	state.calendar.bought[key] = true
	giveItem(state, e.Item)
	return { ok = true, coins = coins - e.Price, price = e.Price }
end

return Calendar
