-- ZooActions : point d'entree UNIQUE des demandes du client (logique PURE, testable sans Roblox).
-- Le client envoie une table { action = "...", ... } : seuls des identifiants, des cases et des choix y sont lus.
-- Montants, temps, niveaux et prix envoyes par le client sont ignores. Le serveur fournit ctx = { coins, now, rng }
-- et applique ensuite le resultat (nouveau solde, pieces gagnees). Retour : { ok, reason, coins, gained?, data? }.
local ZooState, Habitats, Layout, Visitors, Calendar, Shop, ZooStats, ZooName, ReturnCalendar
if script and script.Parent then
	ZooState = require(script.Parent:WaitForChild("ZooState"))
	Habitats = require(script.Parent:WaitForChild("Habitats"))
	Layout = require(script.Parent:WaitForChild("ZooLayout"))
	Visitors = require(script.Parent:WaitForChild("Visitors"))
	Calendar = require(script.Parent:WaitForChild("ZooCalendar"))
	Shop = require(script.Parent:WaitForChild("ZooShop"))
	ZooStats = require(script.Parent:WaitForChild("ZooStats"))
	ZooName = require(script.Parent:WaitForChild("ZooName"))
	ReturnCalendar = require(script.Parent:WaitForChild("ReturnCalendar"))
else
	ZooState = require("./ZooState")
	Habitats = require("./Habitats")
	Layout = require("./ZooLayout")
	Visitors = require("./Visitors")
	Calendar = require("./ZooCalendar")
	Shop = require("./ZooShop")
	ZooStats = require("./ZooStats")
	ZooName = require("./ZooName")
	ReturnCalendar = require("./ReturnCalendar")
end

local Actions = {}

Actions.CLEAN_BASE_COST = 40
Actions.CLEAN_PER_HABITAT = 8
Actions.CLEAN_MIN_DIRT = 0.05 -- sous ce niveau de salete, nettoyer est refuse (evite le spam)

local function fail(reason, coins)
	return { ok = false, reason = reason, coins = coins }
end

local function ok(coins, extra)
	local r = { ok = true, coins = coins }
	if extra then
		for k, v in pairs(extra) do
			r[k] = v
		end
	end
	return r
end

function Actions.cleanCost(state)
	local n = 0
	for _ in pairs(state.habitats) do
		n += 1
	end
	return Actions.CLEAN_BASE_COST + Actions.CLEAN_PER_HABITAT * n
end

-- Actions connues (liste fermee) : tout autre nom est refuse.
Actions.Known = {
	"tick",
	"upgrade",
	"collect",
	"buy",
	"decorate",
	"undecorate",
	"place",
	"move",
	"rotate",
	"remove",
	"swapGate",
	"autoPlace",
	"setTicket",
	"clean",
	"calendarClaim",
	"calendarReward",
	"calendarBuy",
	"returnClaim", -- « Calendrier de retour » : pieces du jour + decor offert + serie (ReturnCalendar)
	"setStyle",
	"setTheme",
	"rename",
	"chestUpgrade",
	"useToken", -- P3 : jeton d'amelioration gratuit (niveaux 2 et 4 d'une ile), habitat de l'ile, jusqu'au niveau 4
}

local known = {}
for _, name in ipairs(Actions.Known) do
	known[name] = true
end

-- Pieces d'une recompense de calendrier : base x multiplicateur d'ile fourni par le SERVEUR (ctx.rewardMult, 1 a 10).
function Actions.calendarCoins(base, ctx)
	local mult = ZooState.isNumber(ctx.rewardMult) and ZooState.clamp(ctx.rewardMult, 1, 10) or 1
	return math.floor(base * mult + 1e-6)
end

function Actions.handle(state, req, ctx)
	local coins = ctx.coins
	if type(req) ~= "table" or type(req.action) ~= "string" or not known[req.action] then
		return fail("unknown_action", coins)
	end
	if not ZooState.isNumber(ctx.now) then
		return fail("bad_time", coins)
	end
	local a = req.action

	if a == "tick" then
		local summary = Visitors.advance(state, ctx.now, ctx.rng)
		Calendar.renew(state, ctx.now)
		return ok(coins, { summary = summary })
	elseif a == "collect" then
		-- Game Pass « Double pièces du zoo » : le serveur fournit ctx.collectMultiplier (1 ou 2), jamais le client
		local mult = ZooState.clamp(ZooState.isNumber(ctx.collectMultiplier) and ctx.collectMultiplier or 1, 1, 2)
		local base = Visitors.collect(state, (ZooState.MAX_COINS - coins) / mult)
		local gained = math.floor(base * mult)
		return ok(coins + gained, { gained = gained })
	elseif a == "upgrade" then
		local r = Habitats.upgrade(state, req.species, coins)
		return r.ok and ok(r.coins, { level = r.level, cost = r.cost }) or fail(r.reason, coins)
	elseif a == "useToken" then
		-- seul l'identifiant d'espece est lu : ni niveau, ni cle de jeton, ni cout venant du client
		local r = ZooState.useToken(state, req.species)
		if not r.ok then
			return fail(r.reason, coins)
		end
		return ok(coins, { level = r.level, receipt = r.receipt, cost = 0 })
	elseif a == "chestUpgrade" then
		local level = state.chest or 0
		local cost = Visitors.CHEST_COSTS[level + 1]
		if cost == nil then
			return fail("max_level", coins)
		end
		if not Visitors.chestUnlocked(state, level + 1) then
			return fail("locked_island", coins)
		end
		if coins < cost then
			return fail("not_enough_coins", coins)
		end
		state.chest = level + 1
		return ok(coins - cost, { cost = cost, chest = state.chest })
	elseif a == "buy" then
		local r = Shop.buy(state, req.item, req.qty or 1, coins)
		return r.ok and ok(r.coins, { cost = r.cost }) or fail(r.reason, coins)
	elseif a == "decorate" then
		local good, reason = Habitats.addDecor(state, req.species, req.item)
		return good and ok(coins) or fail(reason, coins)
	elseif a == "undecorate" then
		local good, reason = Habitats.removeDecor(state, req.species, req.index)
		return good and ok(coins) or fail(reason, coins)
	elseif a == "place" then
		local good, reason, uid = Layout.place(state, req.item, req.x, req.z, req.r or 0, req.species)
		return good and ok(coins, { uid = uid }) or fail(reason, coins)
	elseif a == "move" then
		local good, reason = Layout.move(state, req.uid, req.x, req.z, req.r)
		return good and ok(coins) or fail(reason, coins)
	elseif a == "rotate" then
		local good, reason = Layout.rotate(state, req.uid)
		return good and ok(coins) or fail(reason, coins)
	elseif a == "remove" then
		local good, reason = Layout.remove(state, req.uid)
		return good and ok(coins) or fail(reason, coins)
	elseif a == "swapGate" then
		local good, reason = Layout.swapGate(state, req.item)
		return good and ok(coins) or fail(reason, coins)
	elseif a == "autoPlace" then
		if req.species ~= nil then
			local good, reason = Layout.autoPlacePen(state, req.species)
			return good and ok(coins) or fail(reason, coins)
		end
		return ok(coins, { placed = Layout.autoPlaceAll(state) })
	elseif a == "setTicket" then
		local p = req.price
		if not ZooState.isNumber(p) or p ~= math.floor(p) or p < ZooState.TICKET_MIN or p > ZooState.TICKET_MAX then
			return fail("bad_price", coins)
		end
		state.ticket = p
		return ok(coins)
	elseif a == "clean" then
		if 1 - state.clean < Actions.CLEAN_MIN_DIRT then
			return fail("already_clean", coins)
		end
		local cost = Actions.cleanCost(state)
		if not ZooState.isNumber(coins) or coins < cost then
			return fail("not_enough_coins", coins)
		end
		state.clean = 1
		return ok(coins - cost, { cost = cost })
	elseif a == "setStyle" then
		local good, reason = Habitats.setStyle(state, req.species, req.style)
		return good and ok(coins) or fail(reason, coins)
	elseif a == "setTheme" then
		local good, reason = Layout.setTheme(state, req.style)
		return good and ok(coins) or fail(reason, coins)
	elseif a == "rename" then
		-- Le nom ne change qu'en consommant un credit de renommage (ctx.nameCredits), accorde par un achat confirme.
		-- Le serveur retire le credit du profil seulement si ok ; aucun prix ni credit ne vient du client.
		local valid, name = ZooName.validate(req.name)
		if not valid then
			return fail(name, coins)
		end
		if not ZooState.isNumber(ctx.nameCredits) or ctx.nameCredits < 1 then
			return fail("name_not_paid", coins)
		end
		if name == state.name then
			return fail("name_same", coins) -- aucun credit gaspille pour le meme nom
		end
		state.name = name
		return ok(coins, { name = name, nameCreditUsed = true })
	elseif a == "returnClaim" then
		local r = ReturnCalendar.claim(state, req.day, ctx.now, { mult = ctx.rewardMult })
		if not r.ok then
			return fail(r.reason, coins)
		end
		return ok(math.min(coins + r.gained, ZooState.MAX_COINS), {
			gained = r.gained,
			item = r.item,
			streak = r.streak,
			streakBonus = r.streakBonus,
			receipt = r.receipt,
		})
	elseif (a == "calendarClaim" or a == "calendarReward") and ctx.now < ReturnCalendar.ensure(state).lastAt then
		return fail("clock_back", coins) -- horloge serveur en arriere de la derniere reclamation : rien n'est accorde
	elseif a == "calendarClaim" then
		-- Decoration gratuite du jour ; la recompense en pieces du jour part avec elle si elle n'a pas ete prise.
		local good, reason = Calendar.claim(state, req.day, ctx.now)
		if not good then
			return fail(reason, coins)
		end
		local paid, base = Calendar.reward(state, req.day, ctx.now)
		local gained = paid and Actions.calendarCoins(base, ctx) or 0
		state.calendar.lastAt = math.max(state.calendar.lastAt, ctx.now)
		return ok(math.min(coins + gained, ZooState.MAX_COINS), { gained = gained })
	elseif a == "calendarReward" then
		local good, base = Calendar.reward(state, req.day, ctx.now)
		if not good then
			return fail(base, coins)
		end
		local gained = Actions.calendarCoins(base, ctx)
		state.calendar.lastAt = math.max(state.calendar.lastAt, ctx.now)
		return ok(math.min(coins + gained, ZooState.MAX_COINS), { gained = gained })
	elseif a == "calendarBuy" then
		local r = Calendar.buy(state, req.day, coins, ctx.now)
		return r.ok and ok(r.coins, { cost = r.price }) or fail(r.reason, coins)
	end
	return fail("unknown_action", coins)
end

-- Vue complete pour l'interface (menu du zoo, habitats, plan, inventaire, calendrier, boutique).
function Actions.view(state, ctx)
	local reachable = Layout.reachablePens(state)
	local habitats = {}
	for id, h in pairs(state.habitats) do
		local d = Habitats.describe(id, h)
		d.Reachable = reachable[id] == true
		d.Placed = Layout.penOf(state, id) ~= nil
		d.Preview = Habitats.preview(id, h.level)
		d.Styles = Habitats.styles(state, id)
		d.TokenOk = ZooState.canUseToken(state, id) == true -- un jeton de son ile peut monter cet habitat (<= niveau 4)
		habitats[id] = d
	end
	local items = {}
	for _, item in ipairs(state.layout.items) do
		table.insert(
			items,
			{ uid = item.uid, id = item.id, x = item.x, z = item.z, r = item.r, species = item.species }
		)
	end
	return {
		Menu = ZooStats.menu(state, ctx.now, ctx.active),
		Habitats = habitats,
		Layout = { Size = Layout.gridSize(state), Items = items },
		Inventory = ZooState.deepCopy(state.inventory),
		Calendar = (function()
			local cal = Calendar.view(state, ctx.now)
			for _, e in ipairs(cal.Entries) do
				e.RewardCoins = Actions.calendarCoins(e.Reward, ctx)
			end
			return cal
		end)(),
		-- « Calendrier de retour » : vue simplifiee (pieces au mult. serveur, serie, horloge serveur), sans offre Robux
		Return = ReturnCalendar.view(state, ctx.now, ctx.rewardMult),
		-- jetons d'amelioration (P3) : total disponible, par ile, plafond de niveau (affichage ; le serveur revalide tout)
		Tokens = (function()
			local by = {}
			for _, key in ipairs(ZooState.tokenKeys(state)) do
				local island = ZooState.parseTokenKey(key)
				by[island] = (by[island] or 0) + 1
			end
			return { Total = ZooState.refreshTokens(state), ByIsland = by, MaxLevel = ZooState.TOKEN_MAX_LEVEL }
		end)(),
		Name = state.name,
		Theme = state.theme,
		Themes = Layout.themes(state),
		NameCredits = ZooState.isNumber(ctx.nameCredits) and ctx.nameCredits or 0,
		Ticket = state.ticket,
		Chest = state.chest or 0,
		ChestNextCost = Visitors.CHEST_COSTS[(state.chest or 0) + 1],
		ChestLocked = Visitors.CHEST_COSTS[(state.chest or 0) + 1] ~= nil
			and not Visitors.chestUnlocked(state, (state.chest or 0) + 1),
		ChestIsland = Visitors.CHEST_ISLAND_NAMES[Visitors.CHEST_ISLANDS[(state.chest or 0) + 1] or ""],
		OfflineCapMinutes = Visitors.offlineCapMinutes(state),
		Offline = ctx.offline,
		Clean = state.clean,
		CleanCost = Actions.cleanCost(state),
		Accessibility = Layout.accessibility(state),
	}
end

return Actions
