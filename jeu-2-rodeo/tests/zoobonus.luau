-- Tests Lune du lot 6 (decors exclusifs) : Pack Premier Rodeo (D6) et jour 30 du calendrier, livres une seule fois.
local process = require("@lune/process")
local ZooData = require("../src/ReplicatedStorage/WildRush/ZooData")
local ZooState = require("../src/ReplicatedStorage/WildRush/ZooState")
local Layout = require("../src/ReplicatedStorage/WildRush/ZooLayout")
local Calendar = require("../src/ReplicatedStorage/WildRush/ZooCalendar")
local Shop = require("../src/ReplicatedStorage/WildRush/ZooShop")
local ZooSave = require("../src/ReplicatedStorage/WildRush/ZooSave")
local Actions = require("../src/ReplicatedStorage/WildRush/ZooActions")
local ShopCatalog = require("../src/ReplicatedStorage/WildRush/ShopCatalog")
local Purchases = require("../src/ReplicatedStorage/WildRush/Purchases")
local Launch = require("../src/ReplicatedStorage/WildRush/Launch")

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
local T0 = DAY * 300
local FIRST, DAY30 = "deco_rodeo_first", "deco_cycle_day30"

-- 1. Donnees : cosmetiques, non vendus, non Robux ------------------------------------------------------------------------
for key, id in pairs(ZooData.BonusDecor) do
	local d = ZooData.DecorationById[id]
	check(
		id .. " : decor exclusif cosmetique (Attract 0, Price 0, pas Robux, cle " .. key .. ")",
		d ~= nil
			and d.Exclusive == key
			and d.Attract == 0
			and d.Price == 0
			and not d.Robux
			and d.ProductKey == nil
			and d.Kind == "zoo"
			and d.Size ~= nil
	)
end
do
	local s = ZooState.new(T0)
	local listed = false
	for _, e in ipairs(Shop.catalog(s)) do
		if e.Id == FIRST or e.Id == DAY30 then
			listed = true
		end
	end
	check("boutique : decors exclusifs absents du catalogue", not listed)
	local r = Shop.buy(s, FIRST, 1, 1e9)
	check(
		"boutique : achat en pieces refuse (non vendu)",
		r.ok == false and r.reason == "not_for_sale" and (s.inventory[FIRST] or 0) == 0
	)
	check("boutique : aucun produit Robux ne livre ces decors", Shop.itemForProductKey("FirstRodeoPack") == nil)
	local inCalendar = false
	for _, e in ipairs(ZooData.Calendar) do
		if e.Item == FIRST or e.Item == DAY30 then
			inCalendar = true
		end
	end
	check(
		"calendrier : l'objet du jour reste la decoration prevue (le decor exclusif s'y ajoute)",
		not inCalendar and ZooData.Calendar[30].Item == "statue_dragon"
	)
end

-- 2. Livraison unique par drapeau --------------------------------------------------------------------------------------
do
	local s = ZooState.new(T0)
	check(
		"livraison : premiere fois",
		ZooState.grantBonus(s, "FirstRodeoPack") == true
			and s.inventory[FIRST] == 1
			and s.bonusGrants.FirstRodeoPack == true
	)
	check(
		"livraison : deuxieme fois = rien",
		ZooState.grantBonus(s, "FirstRodeoPack") == false and s.inventory[FIRST] == 1
	)
	check(
		"livraison : cle inconnue = rien",
		ZooState.grantBonus(s, "Inconnu") == false
			and ZooState.grantBonus(s, 5) == false
			and ZooState.grantBonus(nil, "FirstRodeoPack") == false
	)
	-- le joueur pose le decor puis le retire : pas de nouvelle livraison, l'objet n'est jamais regenere
	local ok = Layout.place(s, FIRST, 14, 8, 0)
	check("le decor se pose dans le zoo", ok == true and (s.inventory[FIRST] or 0) == 0)
	check(
		"decor pose : pas de re-livraison",
		ZooState.grantBonus(s, "FirstRodeoPack") == false and (s.inventory[FIRST] or 0) == 0
	)
	local back = ZooSave.deserialize(ZooSave.serialize(s), T0 + 10)
	check(
		"sauvegarde : drapeau conserve, decor pose conserve, pas de doublon",
		back.bonusGrants.FirstRodeoPack == true and (back.inventory[FIRST] or 0) == 0 and #back.layout.items >= 1
	)
	check("sauvegarde : re-livraison refusee apres rechargement", ZooState.grantBonus(back, "FirstRodeoPack") == false)
	local hostile = ZooSave.deserialize(
		{ version = ZooSave.VERSION, bonusGrants = { FirstRodeoPack = "oui", Inconnu = true, CalendarDay30 = true } },
		T0
	)
	check(
		"chargement hostile : seul un drapeau booleen connu est garde",
		hostile.bonusGrants.FirstRodeoPack == nil
			and hostile.bonusGrants.Inconnu == nil
			and hostile.bonusGrants.CalendarDay30 == true
	)
	-- fusion : un serveur qui n'a pas encore livre ne ressuscite pas le decor ; le drapeau est en union
	local a, b = ZooState.new(T0), ZooState.new(T0)
	ZooState.grantBonus(b, "FirstRodeoPack")
	local merged = ZooSave.deserialize(ZooSave.merge(a, ZooSave.serialize(b), T0 + 1), T0 + 1)
	check(
		"fusion : drapeau en union, decor present une fois",
		merged.bonusGrants.FirstRodeoPack == true and merged.inventory[FIRST] == 1
	)
	local merged2 = ZooSave.deserialize(ZooSave.merge(b, ZooSave.serialize(a), T0 + 1), T0 + 1)
	check(
		"fusion (sens inverse) : meme resultat",
		merged2.bonusGrants.FirstRodeoPack == true and merged2.inventory[FIRST] == 1
	)
end

-- 3. Pack Premier Rodeo ---------------------------------------------------------------------------------------------------
do
	local pack = ShopCatalog.byKey("FirstRodeoPack")
	check(
		"catalogue : le pack livre un decor exclusif connu, en plus des pieces et de la Mule",
		pack ~= nil
			and pack.Grant.BonusDecor == "FirstRodeoPack"
			and ZooData.BonusDecor[pack.Grant.BonusDecor] ~= nil
			and pack.Grant.Coins == 10000
			and pack.Grant.MuleDays == 7
	)
	-- le contenu affiche ne mentionne le decor que s'il est visible (ZOO_TABS_ADVANCED, pose dans CONSTRUIRE)
	check("catalogue : le contenu affiche mentionne le decor si et seulement si ZOO_TABS_ADVANCED", (function()
		for _, line in ipairs(pack.Perks) do
			if string.find(line, "Totem du premier rodéo", 1, true) or string.find(line, "décoration", 1, true) then
				return true
			end
		end
		return false
	end)() == Launch.on("ZOO_TABS_ADVANCED"))
	check("catalogue : valide (aucune erreur)", #ShopCatalog.validate() == 0)
	local decision = Purchases.decide({ PurchaseId = "r1", ProductId = pack.Id, PlayerId = 1 }, {}, nil, nil)
	check(
		"recu : la decision porte le decor",
		decision.Decision == "Granted" and decision.Grant.BonusDecor == "FirstRodeoPack"
	)
	-- livraison au recu puis rattrapage a la connexion : une seule fois
	local s = ZooState.new(T0)
	check("recu : livre", ZooState.grantBonus(s, decision.Grant.BonusDecor) == true)
	check(
		"rattrapage a la connexion : rien de plus",
		Shop.reconcilePacks(s, { "FirstRodeoPack" }) == 0 and s.inventory[FIRST] == 1
	)
	local late = ZooState.new(T0)
	check(
		"rattrapage : zoo indisponible au recu, livre a la connexion d'apres OneTimePacks",
		Shop.reconcilePacks(late, { "FirstRodeoPack", "Autre" }) == 1 and late.inventory[FIRST] == 1
	)
	check(
		"rattrapage : joueur sans le pack = rien",
		Shop.reconcilePacks(ZooState.new(T0), {}) == 0 and Shop.reconcilePacks(ZooState.new(T0), nil) == 0
	)
	check(
		"rattrapage : le decor du jour 30 ne se deduit pas d'un pack",
		Shop.reconcilePacks(ZooState.new(T0), { "CalendarDay30" }) == 0
	)
end

-- 4. Jour 30 du calendrier -----------------------------------------------------------------------------------------------
do
	local s = ZooState.new(T0)
	local ctx = { now = T0 + 29 * DAY, coins = 0, rewardMult = 1, active = true }
	local r29 = Actions.handle(s, { action = "calendarReward", day = 29 }, ctx)
	check("jour 29 : aucune livraison de decor exclusif", r29.ok and (s.inventory[DAY30] or 0) == 0)
	local early = Actions.handle(
		s,
		{ action = "calendarReward", day = 30 },
		{ now = T0 + 5 * DAY, coins = 0, rewardMult = 1 }
	)
	check(
		"jour 30 pas encore ouvert : refuse, aucun decor",
		early.ok == false and (s.inventory[DAY30] or 0) == 0 and s.bonusGrants.CalendarDay30 == nil
	)
	local r30 = Actions.handle(s, { action = "calendarReward", day = 30 }, ctx)
	-- (calendrier de retour : pieces du jour 30 reduites de 1 500 a 200, Jeu-2-Rodeo-IMPL-CALENDRIER.md)
	check(
		"jour 30 : pieces (200) ET decor exclusif",
		r30.ok and r30.gained == 200 and s.inventory[DAY30] == 1 and s.bonusGrants.CalendarDay30 == true
	)
	local again = Actions.handle(s, { action = "calendarReward", day = 30 }, ctx)
	check("jour 30 reclame deux fois : ni pieces ni decor", again.ok == false and s.inventory[DAY30] == 1)
	-- cycle suivant : la recompense en pieces revient, le decor ne se re-livre pas
	local next = Actions.handle(
		s,
		{ action = "calendarReward", day = 30 },
		{ now = T0 + 30 * DAY + 29 * DAY, coins = 0, rewardMult = 1 }
	)
	check(
		"cycle suivant : pieces a nouveau, decor jamais re-livre",
		next.ok and next.gained == 200 and s.inventory[DAY30] == 1
	)
	-- jour 30 par la decoration gratuite du jour : la recompense accompagne la prise
	local t = ZooState.new(T0)
	local entry = ZooData.Calendar[30]
	local claim = Actions.handle(
		t,
		{ action = "calendarClaim", day = 30 },
		{ now = T0 + 29 * DAY, coins = 0, rewardMult = 1 }
	)
	check(
		"jour 30 via calendarClaim : decor livre une fois si la prise reussit",
		(entry.Free and claim.ok and t.inventory[DAY30] == 1)
			or (not entry.Free and claim.ok == false and (t.inventory[DAY30] or 0) == 0)
	)
	local view = Actions.view(s, { now = T0 + 29 * DAY, coins = 0, rewardMult = 1 })
	check("vue : l'inventaire montre le decor", view.Inventory[DAY30] == 1)
end

print(string.format("zoobonus : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
