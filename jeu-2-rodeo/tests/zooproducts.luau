-- Tests Lune : produits Robux du zoo (identifiants branches, NON en vente), lot premium, renommage, double pieces, reactions.
local process = require("@lune/process")
local ZooData = require("../src/ReplicatedStorage/WildRush/ZooData")
local ZooState = require("../src/ReplicatedStorage/WildRush/ZooState")
local Habitats = require("../src/ReplicatedStorage/WildRush/Habitats")
local Layout = require("../src/ReplicatedStorage/WildRush/ZooLayout")
local Visitors = require("../src/ReplicatedStorage/WildRush/Visitors")
local Actions = require("../src/ReplicatedStorage/WildRush/ZooActions")
local Shop = require("../src/ReplicatedStorage/WildRush/ZooShop")
local ZooSave = require("../src/ReplicatedStorage/WildRush/ZooSave")
local ShopCatalog = require("../src/ReplicatedStorage/WildRush/ShopCatalog")
local Purchases = require("../src/ReplicatedStorage/WildRush/Purchases")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end
local T0 = 86400 * 600
local function ctx(coins, extra)
	local c = { coins = coins, now = T0, rng = ZooState.rng(2) }
	for k, v in pairs(extra or {}) do
		c[k] = v
	end
	return c
end

-- catalogue : identifiants du fichier PRODUITS-ROBUX, valides
check("catalogue valide", #ShopCatalog.validate() == 0)
local pack, rename, double =
	ShopCatalog.byKey("ZooPack"), ShopCatalog.byKey("ZooRename"), ShopCatalog.byKey("DoubleZoo")
check(
	"Pack zoo premium (3740428277), Changement de nom (3740428310), Double pieces (2108198771)",
	pack.Id == 3740428277 and rename.Id == 3740428310 and double.Id == 2108198771
)
check(
	"types : produits developpeur et Game Pass, aucun prix code",
	pack.Kind == "DeveloperProduct"
		and rename.Kind == "DeveloperProduct"
		and double.Kind == "GamePass"
		and pack.Price == nil
)
check(
	"produits du zoo relies a des produits connus du zoo",
	ZooData.Products[pack.Grant.Zoo] ~= nil and ZooData.Products[rename.Grant.Zoo] ~= nil
)

-- lot premium
local s = ZooState.new(T0)
check(
	"lot premium : objets accordes",
	select(1, Shop.grantPurchase(s, "zoo_pack", "r1")) == true
		and s.inventory.gate_gold == 1
		and s.inventory.floor_gold == 1
		and s.inventory.fountain == 2
		and s.inventory.crystal_tree == 4
)
local _, why = Shop.grantPurchase(s, "zoo_pack", "r1")
check("lot premium : meme recu = aucun doublon", why == "duplicate" and s.inventory.fountain == 2)
check(
	"lot premium : produit inconnu refuse",
	select(2, Shop.grantPurchase(s, "zoo_inconnu", "r9")) == "unknown_product"
)
check(
	"lot premium : survit a la sauvegarde",
	(function()
		local back = ZooSave.deserialize(ZooSave.serialize(s), T0)
		return back.inventory.statue_dragon == 1 and back.robuxGrants.r1 == "zoo_pack"
	end)()
)

-- renommage
local z = ZooState.new(T0)
check(
	"renommage sans jeton refuse",
	Actions.handle(z, { action = "rename", name = "Mon beau zoo" }, ctx(0)).reason == "no_rename_token"
)
Shop.grantPurchase(z, "zoo_rename", "n1")
check("1 jeton apres l'achat", Shop.renameTokens(z) == 1 and Actions.view(z, { now = T0 }).RenameTokens == 1)
for _, bad in ipairs({ "", "ab", string.rep("x", 40), "<script>", "Zoo\n\nX", 5, {}, "Zoo; drop", "   " }) do
	check(
		"nom refuse : " .. tostring(bad):sub(1, 12),
		Actions.handle(z, { action = "rename", name = bad }, ctx(0)).ok == false
	)
end
check("un nom refuse ne consomme pas le jeton", Shop.renameTokens(z) == 1 and z.name == "")
local rejecting = Actions.handle(
	z,
	{ action = "rename", name = "Zoo propre" },
	ctx(0, {
		filterName = function()
			return nil
		end,
	})
)
check(
	"filtre serveur qui refuse : pas de renommage, jeton intact",
	rejecting.ok == false and rejecting.reason == "name_filtered" and Shop.renameTokens(z) == 1
)
local good = Actions.handle(
	z,
	{ action = "rename", name = "  Zoo   des  Étoiles  " },
	ctx(0, {
		filterName = function(n)
			return n
		end,
	})
)
check("renommage : nom nettoye, jeton consomme", good.ok and z.name == "Zoo des Étoiles" and Shop.renameTokens(z) == 0)
check(
	"renommage : plus de jeton",
	Actions.handle(z, { action = "rename", name = "Autre nom" }, ctx(0)).reason == "no_rename_token"
)
check(
	"renommage : sauvegarde",
	(function()
		local back = ZooSave.deserialize(ZooSave.serialize(z), T0)
		return back.name == "Zoo des Étoiles" and Shop.renameTokens(back) == 0
	end)()
)
check(
	"renommage : le jeton ne ressuscite pas apres fusion",
	(function()
		local stale = ZooSave.serialize(ZooState.new(T0)) -- session ancienne sans le nom
		local merged = ZooSave.deserialize(ZooSave.merge(ZooSave.deserialize(stale, T0), ZooSave.serialize(z), T0), T0)
		return merged.name == "Zoo des Étoiles" and Shop.renameTokens(merged) == 0
	end)()
)
check("nom hostile en sauvegarde ramene a vide", ZooSave.deserialize({ version = 1, name = "<b>x</b>" }, T0).name == "")

-- double pieces
local d = ZooState.new(T0)
d.cash = 100
local normal = Actions.handle(d, { action = "collect" }, ctx(0))
d.cash = 100
local doubled = Actions.handle(d, { action = "collect", multiplier = 99 }, ctx(0, { collectMultiplier = 2 }))
check(
	"collecte normale = 100, avec le pass = 200 (la caisse baisse de 100)",
	normal.gained == 100 and doubled.gained == 200 and math.floor(d.cash) == 0
)
d.cash = 100
check(
	"multiplicateur du client ignore",
	Actions.handle(d, { action = "collect", collectMultiplier = 50, multiplier = 50 }, ctx(0)).gained == 100
)
d.cash = 100
check(
	"multiplicateur serveur borne a 2",
	Actions.handle(d, { action = "collect" }, ctx(0, { collectMultiplier = 1000 })).gained == 200
)
d.cash = 1000
local capped = Actions.handle(d, { action = "collect" }, ctx(ZooState.MAX_COINS - 50, { collectMultiplier = 2 }))
check("double pieces : jamais au-dela du plafond de pieces", capped.coins <= ZooState.MAX_COINS and capped.gained <= 50)

-- recus : routage vers le zoo
local granted = {}
local deps = {
	dataOf = function()
		return { Coins = 0, Receipts = {} }
	end,
	save = function()
		return true
	end,
	grantZoo = function(userId, key, purchaseId)
		table.insert(granted, { userId, key, purchaseId })
		return true
	end,
}
check(
	"recu Pack zoo : accorde dans le zoo",
	Purchases.process({ PurchaseId = "p1", ProductId = 3740428277, PlayerId = 7 }, deps) == "PurchaseGranted"
		and granted[1][2] == "zoo_pack"
		and granted[1][3] == "p1"
)
check(
	"recu Renommage : accorde dans le zoo",
	Purchases.process({ PurchaseId = "p2", ProductId = 3740428310, PlayerId = 7 }, deps) == "PurchaseGranted"
		and granted[2][2] == "zoo_rename"
)
deps.grantZoo = function()
	return false
end
check(
	"zoo indisponible : recu non traite (Roblox reessaie)",
	Purchases.process({ PurchaseId = "p3", ProductId = 3740428277, PlayerId = 7 }, deps) == "NotProcessedYet"
)
check(
	"sans gestionnaire du zoo : recu non traite",
	Purchases.process(
		{ PurchaseId = "p4", ProductId = 3740428277, PlayerId = 7 },
		{ dataOf = deps.dataOf, save = deps.save }
	) == "NotProcessedYet"
)
check(
	"un Game Pass n'est jamais un recu",
	Purchases.process({ PurchaseId = "p5", ProductId = 2108198771, PlayerId = 7 }, deps) == "NotProcessedYet"
)

-- reactions et photos
local zoo = ZooState.new(T0)
for _, id in ipairs({ "Buffalo", "Lion", "Elephant" }) do
	Habitats.unlock(zoo, id)
end
Layout.autoPlaceAll(zoo)
local reach = Layout.reachablePens(zoo)
local rec = Visitors.visit(
	zoo,
	{ type = "photographer", budget = 500, duration = 40 },
	{ reachable = reach, load = {}, satisfaction = 50, shops = {} },
	ZooState.rng(5)
)
local wow, photos = 0, 0
for _, stop in ipairs(rec.stops) do
	if stop.reaction == "wow" then
		wow += 1
		check(
			"reaction seulement devant un animal Rare ou plus",
			ZooData.ClassIndex[ZooData.SpeciesById[stop.species].Class] >= 3
		)
	end
	if stop.photo then
		photos += 1
	end
end
check("reactions devant Lion et Elephant (2 rares), photos prises", wow == 2 and photos >= 2 and rec.wow == 2)
local plain = ZooState.new(T0)
Habitats.unlock(plain, "Buffalo")
Habitats.unlock(plain, "Zebra")
Layout.autoPlaceAll(plain)
local calm = Visitors.visit(
	plain,
	{ type = "family", budget = 500, duration = 40 },
	{ reachable = Layout.reachablePens(plain), load = {}, satisfaction = 50, shops = {} },
	ZooState.rng(5)
)
local anyWow = false
for _, stop in ipairs(calm.stops) do
	anyWow = anyWow or stop.reaction ~= nil
end
check("aucune reaction devant des animaux communs", not anyWow and calm.wow == nil)

-- Securite (revue) : jeton reserve avant le filtre, compteur independant de l'elagage, mots reserves, entree bornee
do
	local r = ZooState.new(T0)
	Shop.grantPurchase(r, "zoo_rename", "a1")
	local second
	local first = Actions.handle(
		r,
		{ action = "rename", name = "Premier nom" },
		ctx(0, {
			filterName = function(n)
				second = Actions.handle(
					r,
					{ action = "rename", name = "Second nom" },
					ctx(0, {
						filterName = function(x)
							return x
						end,
					})
				) -- demande pendant le filtre
				return n
			end,
		})
	)
	check(
		"jeton reserve avant le filtre : une seule demande passe",
		first.ok == true
			and second.ok == false
			and second.reason == "no_rename_token"
			and r.name == "Premier nom"
			and r.renamesUsed == 1
	)
	local refused = ZooState.new(T0)
	Shop.grantPurchase(refused, "zoo_rename", "b1")
	Actions.handle(
		refused,
		{ action = "rename", name = "Nom refuse" },
		ctx(0, {
			filterName = function()
				return nil
			end,
		})
	)
	check("filtre qui refuse : jeton rendu", Shop.renameTokens(refused) == 1)
	local many = ZooState.new(T0)
	Shop.grantPurchase(many, "zoo_rename", "zzz-rename")
	for i = 1, Shop.MAX_RECEIPTS + 50 do
		many.robuxGrants["aaa" .. i] = "zoo_pack"
	end
	Shop.pruneReceipts(many.robuxGrants, Shop.MAX_RECEIPTS)
	check(
		"elagage : les recus de produits du zoo sont gardes en dernier, le jeton reste",
		Shop.renameTokens(many) == 1
			and (function()
				local n = 0
				for _ in pairs(many.robuxGrants) do
					n += 1
				end
				return n == Shop.MAX_RECEIPTS
			end)()
	)
	check(
		"compteur de jetons survit a la sauvegarde et a une sauvegarde ancienne",
		(function()
			local back = ZooSave.deserialize(ZooSave.serialize(r), T0)
			local old = ZooSave.deserialize(
				{ version = 1, robuxGrants = { x1 = "zoo_rename", x2 = "zoo_rename" }, renamesUsed = 1 },
				T0
			)
			return back.renamesBought == 1 and Shop.renameTokens(old) == 1
		end)()
	)
	for _, bad in ipairs({ "Roblox Zoo", "ADMIN", "Equipe Moderation", "Mon staff" }) do
		check("nom reserve refuse : " .. bad, Shop.validName(bad) == nil)
	end
	check("entree geante refusee sans traitement", Shop.validName(string.rep("a", 5000)) == nil)
end

print(("zooproducts : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
