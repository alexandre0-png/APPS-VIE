-- ZooActions : point d'entree UNIQUE des demandes du client (logique PURE, testable sans Roblox).
-- Le client envoie une table { action = "...", ... } : seuls des identifiants, des cases et des choix y sont lus.
-- Montants, temps, niveaux et prix envoyes par le client sont ignores. Le serveur fournit ctx = { coins, now, rng }
-- et applique ensuite le resultat (nouveau solde, pieces gagnees). Retour : { ok, reason, coins, gained?, data? }.
local ZooData, ZooState, Habitats, Layout, Visitors, Calendar, Shop, ZooStats
if script and script.Parent then
	ZooData = require(script.Parent:WaitForChild("ZooData"))
	ZooState = require(script.Parent:WaitForChild("ZooState"))
	Habitats = require(script.Parent:WaitForChild("Habitats"))
	Layout = require(script.Parent:WaitForChild("ZooLayout"))
	Visitors = require(script.Parent:WaitForChild("Visitors"))
	Calendar = require(script.Parent:WaitForChild("ZooCalendar"))
	Shop = require(script.Parent:WaitForChild("ZooShop"))
	ZooStats = require(script.Parent:WaitForChild("ZooStats"))
else
	ZooData = require("./ZooData")
	ZooState = require("./ZooState")
	Habitats = require("./Habitats")
	Layout = require("./ZooLayout")
	Visitors = require("./Visitors")
	Calendar = require("./ZooCalendar")
	Shop = require("./ZooShop")
	ZooStats = require("./ZooStats")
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
	"calendarBuy",
	"rename",
}

local known = {}
for _, name in ipairs(Actions.Known) do
	known[name] = true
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
	elseif a == "rename" then
		local good, reason = Shop.rename(state, req.name, ctx.filterName)
		return good and ok(coins, { name = state.name }) or fail(reason, coins)
	elseif a == "upgrade" then
		local r = Habitats.upgrade(state, req.species, coins)
		return r.ok and ok(r.coins, { level = r.level, cost = r.cost }) or fail(r.reason, coins)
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
	elseif a == "calendarClaim" then
		local good, reason = Calendar.claim(state, req.day, ctx.now)
		return good and ok(coins) or fail(reason, coins)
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
		Calendar = Calendar.view(state, ctx.now),
		Ticket = state.ticket,
		Name = state.name,
		RenameTokens = Shop.renameTokens(state),
		Clean = state.clean,
		CleanCost = Actions.cleanCost(state),
		Accessibility = Layout.accessibility(state),
	}
end

return Actions
