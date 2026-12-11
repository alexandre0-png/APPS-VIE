-- Tests Lune du catalogue Robux et de la decision de recu. Aucun appel Roblox, aucun prix code en dur.
local process = require("@lune/process")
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

check("catalogue valide (aucun prix, pas de Game Pass avec effet de progression)", #ShopCatalog.validate() == 0)
check(
	"27 produits decrits (7 Game Pass + 9 produits developpeur dont le renommage et le pack du zoo + 9 skins + Mule de mission et Pack Premier Rodeo)",
	#ShopCatalog.Products == 27
)
check(
	"identifiants Roblox branches sur les produits a recompense (crees, non en vente)",
	(function()
		local n = 0
		for _, p in ipairs(ShopCatalog.Products) do
			if p.Id ~= nil then
				n += 1
			end
		end
		return n == 27
	end)()
)
check(
	"Mule de mission et Pack Premier Rodeo : produits crees (Id), prix indicatifs 799 et 349",
	(function()
		local mule, pack = ShopCatalog.byKey("MissionMule"), ShopCatalog.byKey("FirstRodeoPack")
		return mule ~= nil
			and pack ~= nil
			and mule.Id == 3741273028
			and pack.Id == 3741273029
			and mule.PriceHint == 799
			and pack.PriceHint == 349
			and mule.Grant.MuleDays == 36500
			and pack.Grant.MuleDays == 7
			and pack.Grant.Coins == 10000
			and pack.OncePerPlayer == true
			and pack.NewPlayerDays == 7
	end)()
)
check(
	"validation : MuleDays hors bornes, NewPlayerDays sans achat unique, pieces hors bornes refuses",
	(function()
		local bad = { Key = "TestBad", Kind = "DeveloperProduct", Name = "t", Grant = { MuleDays = 0 } }
		table.insert(ShopCatalog.Products, bad)
		local e1 = #ShopCatalog.validate()
		bad.Grant = { MuleDays = 36501 }
		local e2 = #ShopCatalog.validate()
		bad.Grant = { MuleDays = 5, Coins = 1e9 }
		local e3 = #ShopCatalog.validate()
		bad.Grant = { MuleDays = 5 }
		bad.NewPlayerDays = 7
		local e4 = #ShopCatalog.validate()
		bad.NewPlayerDays = nil
		bad.Kind = "GamePass"
		local e5 = #ShopCatalog.validate()
		table.remove(ShopCatalog.Products)
		return e1 > 0 and e2 > 0 and e3 > 0 and e4 > 0 and e5 > 0 and #ShopCatalog.validate() == 0
	end)()
)
check(
	"aucun produit ne donne un niveau, un animal ou une ile",
	(function()
		for _, p in ipairs(ShopCatalog.Products) do
			if p.Grant and (p.Grant.Level or p.Grant.Animal or p.Grant.Island) then
				return false
			end
		end
		return true
	end)()
)
check(
	"revive : produit developpeur uniquement",
	ShopCatalog.byKey("Revive") ~= nil and ShopCatalog.byKey("Revive").Kind == "DeveloperProduct"
)

-- Decision de recu (identifiants fictifs injectes par le test, pas des identifiants Roblox)
local fake = { Key = "TestCoins", Kind = "DeveloperProduct", Name = "t", Id = 999001, Grant = { Coins = 500 } }
table.insert(ShopCatalog.Products, fake)
local processed = {}
local r1 = Purchases.decide({ PurchaseId = "p-1", ProductId = 999001 }, processed)
check(
	"recu connu : accorde avec sa recompense",
	r1.Decision == "Granted" and r1.Grant.Coins == 500 and r1.Duplicate == false
)
processed["p-1"] = true
local r2 = Purchases.decide({ PurchaseId = "p-1", ProductId = 999001 }, processed)
check(
	"meme recu deux fois : accorde sans nouvelle recompense",
	r2.Decision == "Granted" and r2.Grant == nil and r2.Duplicate == true
)
check(
	"produit inconnu : pas encore traite (reessai)",
	Purchases.decide({ PurchaseId = "p-2", ProductId = 1 }, processed).Decision == "NotProcessedYet"
)
check(
	"recu incomplet : pas encore traite",
	Purchases.decide({ ProductId = 999001 }, processed).Decision == "NotProcessedYet"
)
check(
	"Game Pass non traite par ProcessReceipt",
	(function()
		local vip = ShopCatalog.byKey("VIP")
		vip.Id = 999002
		local d = Purchases.decide({ PurchaseId = "p-3", ProductId = 999002 }, {})
		vip.Id = nil
		return d.Decision == "NotProcessedYet"
	end)()
)

-- Garde-fou : un prix code en dur est refuse
local dirty = ShopCatalog.byKey("Coins500")
dirty.Price = 29
check("prix code en dur refuse par la validation", #ShopCatalog.validate() > 0)
dirty.Price = nil
check("validation revient a zero apres nettoyage", #ShopCatalog.validate() == 0)

for i, p in ipairs(ShopCatalog.Products) do
	if p == fake then
		table.remove(ShopCatalog.Products, i)
		break
	end
end

check(
	"chaque produit a une categorie de la boutique, en vente",
	(function()
		local known = {}
		for _, c in ipairs(ShopCatalog.Categories) do
			known[c] = true
		end
		for _, p in ipairs(ShopCatalog.Products) do
			if not known[ShopCatalog.categoryOf(p)] then
				return false
			end
		end
		return ShopCatalog.ForSale == true
	end)()
)
print(("shop : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
