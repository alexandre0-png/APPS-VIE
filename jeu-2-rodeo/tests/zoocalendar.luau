-- Tests Lune : ZooCalendar (30 jours renouvelables, objets conserves) et ZooShop (pieces, Robux sans identifiant).
local process = require("@lune/process")
local ZooData = require("../src/ReplicatedStorage/WildRush/ZooData")
local ZooState = require("../src/ReplicatedStorage/WildRush/ZooState")
local Calendar = require("../src/ReplicatedStorage/WildRush/ZooCalendar")
local Shop = require("../src/ReplicatedStorage/WildRush/ZooShop")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local DAY = 86400
local T0 = DAY * 200
local function fresh()
	return ZooState.new(T0)
end

-- jour courant / vue
local s = fresh()
check("jour 1 au depart", Calendar.today(s, T0) == 1)
check("jour 3 apres 2 jours", Calendar.today(s, T0 + 2 * DAY + 5) == 3)
check("jour plafonne a 30", Calendar.today(s, T0 + 29 * DAY + 100) == 30)
local v = Calendar.view(s, T0)
check(
	"vue : 30 entrees, cycle 1, un seul jour ouvert",
	#v.Entries == 30
		and v.Cycle == 1
		and v.Today == 1
		and v.Entries[1].Unlocked
		and not v.Entries[2].Unlocked
		and v.DaysLeft == 30
)
check("vue : offres Robux clairement indiquees", v.Entries[6].Robux == true and v.Entries[1].Robux == false)

-- reclamer
check("jour a venir refuse", select(2, Calendar.claim(s, 4, T0)) == "not_yet")
check(
	"jour inconnu / NaN refuse",
	select(2, Calendar.claim(s, 31, T0)) == "bad_day"
		and select(2, Calendar.claim(s, 0 / 0, T0)) == "bad_day"
		and select(2, Calendar.claim(s, 1.5, T0)) == "bad_day"
)
check("jour payant non reclamable gratuitement", select(2, Calendar.claim(s, 2, T0 + DAY)) == "not_free")
check("jour 1 gratuit : reclame", Calendar.claim(s, 1, T0) == true and s.inventory.fence_wood == 1)
check(
	"double reclamation refusee",
	select(2, Calendar.claim(s, 1, T0)) == "already_claimed" and s.inventory.fence_wood == 1
)
check(
	"jour passe encore reclamable dans le cycle",
	Calendar.claim(s, 4, T0 + 10 * DAY) == true and s.inventory.tree_acacia == 1
)

-- acheter en pieces
local r = Calendar.buy(s, 2, 1000, T0 + DAY)
check("achat en pieces d'un jour ouvert", r.ok and r.coins == 1000 - 88 and s.inventory.tree_palm == 1)
check("double achat refuse", Calendar.buy(s, 2, 1000, T0 + DAY).reason == "already_bought")
check(
	"pieces insuffisantes",
	Calendar.buy(s, 3, 10, T0 + 2 * DAY).reason == "not_enough_coins" and s.inventory.rock_big == nil
)
check("pieces NaN refusees", Calendar.buy(s, 3, 0 / 0, T0 + 2 * DAY).ok == false)
check("jour a venir non achetable", Calendar.buy(s, 9, 1e9, T0).reason == "not_yet")
check("objet gratuit non achetable", Calendar.buy(s, 1, 1e9, T0).reason == "free_item")
check(
	"offre Robux jamais payee en pieces",
	Calendar.buy(s, 6, 1e9, T0 + 6 * DAY).reason == "robux_only" and s.inventory.floor_gold == nil
)

-- renouvellement : objets conserves
local before = {}
for k, n in pairs(s.inventory) do
	before[k] = n
end
local cycles = Calendar.renew(s, T0 + 30 * DAY)
check("renouvellement apres 30 jours", cycles == 1 and s.calendar.cycle == 2 and s.calendar.start == T0 + 30 * DAY)
check("reclamations remises a zero", next(s.calendar.claimed) == nil and next(s.calendar.bought) == nil)
check(
	"OBJETS OBTENUS CONSERVES au renouvellement",
	(function()
		for k, n in pairs(before) do
			if s.inventory[k] ~= n then
				return false
			end
		end
		return true
	end)()
)
check(
	"nouveau cycle : le jour 1 est de nouveau reclamable",
	Calendar.claim(s, 1, T0 + 30 * DAY) == true and s.inventory.fence_wood == 2
)
check("jour 1 du cycle 2", Calendar.today(s, T0 + 30 * DAY) == 1 and Calendar.view(s, T0 + 30 * DAY).Cycle == 2)
-- longue absence : un seul passage, plusieurs cycles
local long = fresh()
long.inventory.lamp = 3
check(
	"absence de 100 jours : 3 cycles d'un coup",
	Calendar.renew(long, T0 + 100 * DAY) == 3 and long.calendar.cycle == 4 and long.calendar.start == T0 + 90 * DAY
)
check("absence : inventaire intact", long.inventory.lamp == 3)
-- horloge
local back = fresh()
Calendar.renew(back, T0 - 5 * DAY)
check("horloge qui recule : recalage", back.calendar.start == T0 - 5 * DAY and back.calendar.cycle == 1)
check("horloge NaN ignoree", Calendar.renew(fresh(), 0 / 0) == 0)
-- 30 jours : themes
check(
	"calendrier : au moins 8 themes differents",
	(function()
		local set, n = {}, 0
		for _, e in ipairs(ZooData.Calendar) do
			if not set[e.Theme] then
				set[e.Theme] = true
				n += 1
			end
		end
		return n >= 8
	end)()
)

-- BOUTIQUE -----------------------------------------------------------------------------------------------------
local z = fresh()
local b = Shop.buy(z, "lamp", 2, 500)
check("achat en pieces", b.ok and b.coins == 500 - 140 and z.inventory.lamp == 2)
check(
	"achat : pieces insuffisantes",
	Shop.buy(z, "fountain", 1, 599).reason == "not_enough_coins" and z.inventory.fountain == nil
)
check("achat : NaN refuse", Shop.buy(z, "lamp", 1, 0 / 0).ok == false)
check(
	"achat : quantite invalide refusee",
	Shop.buy(z, "lamp", 0, 1e9).reason == "bad_qty"
		and Shop.buy(z, "lamp", -3, 1e9).reason == "bad_qty"
		and Shop.buy(z, "lamp", 1.5, 1e9).reason == "bad_qty"
		and Shop.buy(z, "lamp", 999, 1e9).reason == "bad_qty"
		and Shop.buy(z, "lamp", 0 / 0, 1e9).reason == "bad_qty"
)
check(
	"achat : objet inconnu / illimite refuse",
	Shop.buy(z, "ghost", 1, 1e9).reason == "bad_item"
		and Shop.buy(z, "path_basic", 1, 1e9).reason == "bad_item"
		and Shop.buy(z, 12, 1, 1e9).reason == "bad_item"
)
check(
	"achat : objet Robux jamais en pieces",
	Shop.buy(z, "floor_gold", 1, 1e9).reason == "robux_only" and z.inventory.floor_gold == nil
)
z.inventory.lamp = ZooState.MAX_COUNT - 1
check("achat : inventaire plafonne", Shop.buy(z, "lamp", 2, 1e9).reason == "inventory_full")
local cat = Shop.catalog(z)
check(
	"catalogue : prix et mention Robux",
	(function()
		local sawRobux = false
		for _, e in ipairs(cat) do
			if e.Robux then
				sawRobux = true
				if e.Price ~= 0 then
					return false
				end
			end
		end
		return sawRobux
	end)()
)

-- Robux : attribution seulement apres achat confirme, idempotente, sans identifiant
local g = fresh()
check(
	"recu invalide refuse",
	select(2, Shop.grantPurchase(g, "deco_floor_gold", "")) == "bad_receipt"
		and select(2, Shop.grantPurchase(g, "deco_floor_gold", 5)) == "bad_receipt"
)
check(
	"produit inconnu refuse",
	select(2, Shop.grantPurchase(g, "nope", "r1")) == "unknown_product" and g.inventory.floor_gold == nil
)
check("attribution confirmee", Shop.grantPurchase(g, "deco_floor_gold", "r1") == true and g.inventory.floor_gold == 1)
local ok2, why = Shop.grantPurchase(g, "deco_floor_gold", "r1")
check("meme recu rejoue : aucun doublon", ok2 == true and why == "duplicate" and g.inventory.floor_gold == 1)
check("autre recu : nouvel objet", Shop.grantPurchase(g, "deco_floor_gold", "r2") and g.inventory.floor_gold == 2)
check(
	"table de recus bornee",
	(function()
		local x = fresh()
		for i = 1, Shop.MAX_RECEIPTS do
			Shop.grantPurchase(x, "deco_gate_gold", "id" .. i)
		end
		local ok = Shop.grantPurchase(x, "deco_gate_gold", "extra")
		local n = 0
		for _ in pairs(x.robuxGrants) do
			n += 1
		end
		return ok == true and n == Shop.MAX_RECEIPTS and x.robuxGrants.extra ~= nil
	end)()
)
check(
	"aucun identifiant numerique de produit dans les donnees",
	(function()
		for _, d in ipairs(ZooData.Decorations) do
			if d.ProductKey ~= nil and type(d.ProductKey) ~= "string" then
				return false
			end
			if d.Robux and type(d.Robux) ~= "boolean" then
				return false
			end
		end
		return true
	end)()
)

print(("zoocalendar : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
