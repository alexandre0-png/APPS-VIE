-- Tests Lune du registre des recus : credit unique, annulation si la sauvegarde echoue, produit non branche.
local process = require("@lune/process")
local Purchases = require("../src/ReplicatedStorage/WildRush/Purchases")
local ShopCatalog = require("../src/ReplicatedStorage/WildRush/ShopCatalog")
local Profile = require("../src/ReplicatedStorage/WildRush/Profile")
local SaveMerge = require("../src/ReplicatedStorage/WildRush/SaveMerge")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

-- Produit de test (identifiant fictif, pas un identifiant Roblox reel)
local fake = { Key = "TestPack", Kind = "DeveloperProduct", Name = "t", Id = 990001, Grant = { Coins = 500 } }
table.insert(ShopCatalog.Products, fake)

local function deps(data, saveOk)
	return {
		dataOf = function(userId) return userId == 7 and data or nil end,
		save = function(userId) return saveOk end,
	}
end

check("produit non branche (identifiant absent) : pas traite", (function()
	local d = { Coins = 0, Receipts = {} }
	return Purchases.process({ PurchaseId = "a", ProductId = 1, PlayerId = 7 }, deps(d, true)) == "NotProcessedYet" and d.Coins == 0
end)())

check("joueur absent : pas traite, reessai", (function()
	local d = { Coins = 0, Receipts = {} }
	return Purchases.process({ PurchaseId = "b", ProductId = 990001, PlayerId = 8 }, deps(d, true)) == "NotProcessedYet"
end)())

check("achat valide : pieces ajoutees une fois, recu enregistre", (function()
	local d = { Coins = 10, Receipts = {} }
	local r = Purchases.process({ PurchaseId = "c-1", ProductId = 990001, PlayerId = 7 }, deps(d, true))
	return r == "PurchaseGranted" and d.Coins == 510 and d.Receipts[1] == "c-1"
end)())

check("meme recu rejoue : accorde, sans nouvelle recompense", (function()
	local d = { Coins = 10, Receipts = {} }
	local dp = deps(d, true)
	Purchases.process({ PurchaseId = "c-2", ProductId = 990001, PlayerId = 7 }, dp)
	local r = Purchases.process({ PurchaseId = "c-2", ProductId = 990001, PlayerId = 7 }, dp)
	return r == "PurchaseGranted" and d.Coins == 510 and #d.Receipts == 1
end)())

check("sauvegarde en echec : pieces et recu annules, achat en attente", (function()
	local d = { Coins = 10, Receipts = { "old" } }
	local r = Purchases.process({ PurchaseId = "c-3", ProductId = 990001, PlayerId = 7 }, deps(d, false))
	return r == "NotProcessedYet" and d.Coins == 10 and #d.Receipts == 1 and d.Receipts[1] == "old"
end)())

check("apres echec de sauvegarde, le recu est traite au reessai (une seule fois)", (function()
	local d = { Coins = 10, Receipts = {} }
	Purchases.process({ PurchaseId = "c-4", ProductId = 990001, PlayerId = 7 }, deps(d, false))
	local r = Purchases.process({ PurchaseId = "c-4", ProductId = 990001, PlayerId = 7 }, deps(d, true))
	return r == "PurchaseGranted" and d.Coins == 510 and #d.Receipts == 1
end)())

check("recu sans identifiant d'achat : refuse", Purchases.process({ ProductId = 990001, PlayerId = 7 }, deps({ Coins = 0, Receipts = {} }, true)) == "NotProcessedYet")

-- profil : recus assainis, fusion
local clean = Profile.sanitize({ Version = 2, Receipts = { "x", "x", 3, "" } })
check("recus : doublons et valeurs invalides retires", #clean.Receipts == 1 and clean.Receipts[1] == "x")
local merged = SaveMerge.merge(Profile, { Version = 2, Coins = 1, Receipts = { "a" } }, { Version = 2, Coins = 1, Receipts = { "b" } })
check("fusion des recus : union", #merged.Receipts == 2)

-- nettoyage du produit de test
for i, p in ipairs(ShopCatalog.Products) do
	if p == fake then
		table.remove(ShopCatalog.Products, i)
		break
	end
end

-- Revive : credit accorde seulement sur recu confirme, consomme une fois, limite par exploration
local Revive = require("../src/ReplicatedStorage/WildRush/Revive")
do
	local reviveProduct = { Key = "TestRevive", Kind = "DeveloperProduct", Name = "r", Id = 990002, Grant = { Revive = true } }
	table.insert(ShopCatalog.Products, reviveProduct)
	local d = { Coins = 0, Receipts = {}, Revives = 0 }
	local r = Purchases.process({ PurchaseId = "rv-1", ProductId = 990002, PlayerId = 7 }, deps(d, true))
	check("revive : recu confirme = 1 credit", r == "PurchaseGranted" and d.Revives == 1)
	local again = Purchases.process({ PurchaseId = "rv-1", ProductId = 990002, PlayerId = 7 }, deps(d, true))
	check("revive : recu rejoue = pas de second credit", again == "PurchaseGranted" and d.Revives == 1)
	local d2 = { Coins = 0, Receipts = {}, Revives = 0 }
	Purchases.process({ PurchaseId = "rv-2", ProductId = 990002, PlayerId = 7 }, deps(d2, false))
	check("revive : sauvegarde en echec = aucun credit", d2.Revives == 0)
	check("revive : sans limite par exploration (un credit par reapparition)", Revive.canUse(d, 0) and Revive.canUse(d, 7))
	check("revive : consomme", Revive.consume(d, 0) and d.Revives == 0 and not Revive.consume(d, 0))
	for i, p in ipairs(ShopCatalog.Products) do
		if p == reviveProduct then
			table.remove(ShopCatalog.Products, i)
			break
		end
	end
end

print(("purchases : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
