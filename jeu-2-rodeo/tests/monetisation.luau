-- Tests Lune du lot 8 (monetisation, monnaie unique) : seconde chance en pieces, revive Robux, gemmes, Pack Premier Rodeo,
-- passes sans effet. Logique pure ; le parcours serveur complet (offre, message du client, reapparition) est dans runtime.luau.
local process = require("@lune/process")
local Revive = require("../src/ReplicatedStorage/WildRush/Revive")
local Purchases = require("../src/ReplicatedStorage/WildRush/Purchases")
local ShopCatalog = require("../src/ReplicatedStorage/WildRush/ShopCatalog")
local Profile = require("../src/ReplicatedStorage/WildRush/Profile")
local SaveMerge = require("../src/ReplicatedStorage/WildRush/SaveMerge")
local SeasonPass = require("../src/ReplicatedStorage/WildRush/SeasonPass")
local Economy = require("../src/ReplicatedStorage/WildRush/Economy")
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

-- COUTS PAR ILE ------------------------------------------------------------------------------------------------------
check(
	"limite : 3 revives par course, 1 seconde chance en pieces",
	Revive.LIMIT_PER_RUN == 3 and Revive.COIN_LIMIT_PER_RUN == 1
)
local order = { "Savanna", "Jungle", "Glacier", "Polar", "Olympus" }
local last = 0
local rising = true
for _, z in ipairs(order) do
	if Revive.coinCost(z) <= last then
		rising = false
	end
	last = Revive.coinCost(z)
end
check("cout croissant avec l'ile (Savane < Jungle < Montagne < Neige < Antique)", rising)
check("Savane 1 000, Jungle 3 000", Revive.coinCost("Savanna") == 1000 and Revive.coinCost("Jungle") == 3000)
check(
	"ids courants et ids cibles : meme cout par rang",
	Revive.coinCost("Desert") == Revive.coinCost("Glacier")
		and Revive.coinCost("PurpleCanyon") == Revive.coinCost("Polar")
		and Revive.coinCost("Snow") == Revive.coinCost("Olympus")
		and Revive.coinCost("GreatWall") == Revive.coinCost("Olympus")
)
check("zone inconnue ou nil : cout de la Savane", Revive.coinCost("Inconnue") == 1000 and Revive.coinCost(nil) == 1000)
for z, c in pairs(Revive.COIN_COSTS) do
	check("cout entier positif : " .. z, c == math.floor(c) and c >= 1000)
end

-- SOLDE INSUFFISANT ------------------------------------------------------------------------------------------------
do
	local d = { Coins = 999 }
	local ok, why = Revive.buyWithCoins(d, 0, 0, "Savanna")
	check(
		"solde insuffisant : refuse, motif annonce, rien de debite",
		ok == false and why == "solde_insuffisant" and d.Coins == 999
	)
	local ok2, why2 = Revive.canBuyWithCoins({ Coins = 0 }, 0, 0, "Savanna")
	check("solde nul : refuse", ok2 == false and why2 == "solde_insuffisant")
	local ok3 = Revive.canBuyWithCoins({ Coins = "beaucoup" :: any }, 0, 0, "Savanna")
	check("solde non numerique : refuse", ok3 == false)
	local d4 = { Coins = 2999 }
	check(
		"Jungle : 2 999 ne suffit pas, 3 000 oui",
		not Revive.canBuyWithCoins(d4, 0, 0, "Jungle") and Revive.canBuyWithCoins({ Coins = 3000 }, 0, 0, "Jungle")
	)
end

-- DEBIT EXACT, UNE FOIS ----------------------------------------------------------------------------------------------
do
	local d = { Coins = 1000 }
	local ok, cost = Revive.buyWithCoins(d, 0, 0, "Savanna")
	check("solde exact : achat accepte, debit du prix exact, solde a 0", ok == true and cost == 1000 and d.Coins == 0)
	local ok2, why = Revive.buyWithCoins(d, 1, 1, "Savanna")
	check(
		"apres achat : deuxieme refuse (une par course), pas de solde negatif",
		ok2 == false and why == "deja_utilisee" and d.Coins == 0
	)
	local d2 = { Coins = 50000 }
	local ok3, why3 = Revive.buyWithCoins(d2, 1, 1, "Savanna")
	check(
		"une seule par course meme avec un gros solde",
		ok3 == false and why3 == "deja_utilisee" and d2.Coins == 50000
	)
end

-- LIMITE DE 3 REVIVES (credits Robux + pieces) -----------------------------------------------------------------------
do
	local d = { Coins = 50000, Revives = 3 }
	check(
		"2 revives utilises : la seconde chance en pieces est encore possible",
		Revive.canBuyWithCoins(d, 2, 0, "Savanna")
	)
	local ok, why = Revive.buyWithCoins(d, 3, 0, "Savanna")
	check(
		"3 revives deja utilises : seconde chance refusee, rien de debite",
		ok == false and why == "limite_course" and d.Coins == 50000
	)
	check(
		"3 revives utilises : credit Robux refuse aussi",
		Revive.canUse(d, 3) == false and Revive.consume(d, 3) == false and d.Revives == 3
	)
	check("2 utilises : credit Robux encore consommable", Revive.consume(d, 2) == true and d.Revives == 2)
	-- parcours complet d'une course : 2 credits Robux, 1 seconde chance en pieces, puis plus rien
	local run = { used = 0, coinUsed = 0 }
	local data = { Coins = 5000, Revives = 2 }
	local granted = 0
	for _ = 1, 6 do
		if Revive.canUse(data, run.used) then
			Revive.consume(data, run.used)
			run.used += 1
			granted += 1
		elseif Revive.canBuyWithCoins(data, run.used, run.coinUsed, "Savanna") then
			Revive.buyWithCoins(data, run.used, run.coinUsed, "Savanna")
			run.used += 1
			run.coinUsed += 1
			granted += 1
		end
	end
	check(
		"course complete : 3 revives au total, 1 seule payee en pieces",
		granted == 3 and run.coinUsed == 1 and data.Revives == 0 and data.Coins == 4000
	)
end

-- ACHAT SANS LIVRAISON IMPOSSIBLE -----------------------------------------------------------------------------------
-- Le debit n'a lieu que dans buyWithCoins, apres tous les controles : un refus ne touche jamais au solde.
do
	local refusals = {
		{ { Coins = 10 }, 0, 0 }, -- solde
		{ { Coins = 99999 }, 3, 0 }, -- limite
		{ { Coins = 99999 }, 0, 1 }, -- deja utilisee
	}
	local untouched = true
	for _, r in ipairs(refusals) do
		local before = r[1].Coins
		local ok = Revive.buyWithCoins(r[1], r[2], r[3], "Savanna")
		if ok or r[1].Coins ~= before then
			untouched = false
		end
	end
	check("aucun refus ne debite (achat sans livraison impossible)", untouched)
	-- Le revive Robux : sauvegarde en echec = on ne confirme pas (NotProcessedYet) ; le credit reste en memoire avec son recu.
	local product = ShopCatalog.byKey("Revive")
	local d = { Coins = 0, Revives = 0, Receipts = {} }
	local deps = {
		dataOf = function(id)
			return id == 5 and d or nil
		end,
		save = function()
			return false
		end,
	}
	local r = Purchases.process({ PurchaseId = "rv-1", ProductId = product.Id, PlayerId = 5 }, deps)
	check(
		"revive Robux : sauvegarde en echec = achat en attente, credit et recu gardes en memoire (jamais defaits)",
		r == "NotProcessedYet" and d.Revives == 1 and #d.Receipts == 1
	)
	deps.save = function()
		return true
	end
	local again = Purchases.process({ PurchaseId = "rv-1", ProductId = product.Id, PlayerId = 5 }, deps)
	check(
		"revive Robux : rejeu apres echec = accorde apres ecriture, sans second credit",
		again == "PurchaseGranted" and d.Revives == 1 and #d.Receipts == 1
	)
end

-- DOUBLE RECU --------------------------------------------------------------------------------------------------------
do
	local product = ShopCatalog.byKey("Revive")
	local d = { Coins = 0, Revives = 0, Receipts = {} }
	local deps = {
		dataOf = function(id)
			return id == 5 and d or nil
		end,
		save = function()
			return true
		end,
	}
	local receipt = { PurchaseId = "rv-2", ProductId = product.Id, PlayerId = 5 }
	local r1 = Purchases.process(receipt, deps)
	local r2 = Purchases.process(receipt, deps)
	check(
		"double recu revive : accorde deux fois a Roblox, UN seul credit",
		r1 == "PurchaseGranted" and r2 == "PurchaseGranted" and d.Revives == 1
	)
	check(
		"revive Robux : prix indicatif 45 R$, produit developpeur, en vente",
		product.PriceHint == 45 and product.Kind == "DeveloperProduct" and ShopCatalog.onSale(product)
	)
end

-- DELTA SAVEMERGE ---------------------------------------------------------------------------------------------------
do
	-- chargement a 5 000, seconde chance (-1 000) ici, +300 gagnes ailleurs : 5 000 + 300 - 1 000 = 4 300
	local base = SaveMerge.baseOf({ Coins = 5000, Revives = 0, ZooNameCredits = 0 })
	local data = { Coins = 5000, Revives = 0, ZooNameCredits = 0, _Base = base }
	Revive.buyWithCoins(data, 0, 0, "Savanna")
	local merged = SaveMerge.merge(Profile, data, { Coins = 5300 })
	check(
		"delta SaveMerge : debit de la seconde chance applique au stocke (4 300)",
		merged ~= nil and merged.Coins == 4300
	)
	-- sauvegardes repetees : le meme debit n'est jamais retire deux fois
	local again = SaveMerge.merge(
		Profile,
		{ Coins = 4000, Revives = 0, ZooNameCredits = 0, _Base = { Coins = 4300, Revives = 0, ZooNameCredits = 0 } },
		{ Coins = 4300 }
	)
	check("delta SaveMerge : base rebasee, pas de double debit", again ~= nil and again.Coins == 4300 + (4000 - 4300))
end

-- GEMMES -> PIECES, XP -> POINTS DE SAISON (D5) ------------------------------------------------------------------------
do
	local migrated = Profile.sanitize({ Coins = 250, Gems = 12 })
	check(
		"ancien solde 12 gemmes : 250 + 1 200 pieces, gemmes a 0",
		migrated.Coins == 1450 and migrated.Gems == 0 and migrated.GemsConverted == true
	)
	check("conversion idempotente", Profile.sanitize(migrated).Coins == 1450)
	check(
		"recompense de mission en gemmes : convertie",
		(function()
			local w = Economy.newWallet()
			Economy.applyMissionReward(w, { coins = 250, gems = 1 })
			return w.coins == 350
		end)()
	)
	check(
		"points de saison = ancien champ XP, non depensable",
		SeasonPass.points({ XP = 450 }) == 450
			and SeasonPass.points({}) == 0
			and SeasonPass.points(nil) == 0
			and SeasonPass.points({ XP = -5 }) == 0
	)
	check("aucune API de depense des points de saison", SeasonPass.spend == nil and Economy.spend == nil)
end

-- PACK PREMIER RODEO (D6) ET PASSES SANS EFFET ------------------------------------------------------------------------
do
	local pack = ShopCatalog.byKey("FirstRodeoPack")
	check(
		"Pack Premier Rodeo : 10 000 pieces + 7 jours de Mule, achat unique",
		pack.Grant.Coins == 10000 and pack.Grant.MuleDays == 7 and pack.OncePerPlayer == true
	)
	check(
		"Pack Premier Rodeo : contenu liste (decor annonce seulement si visible : ZOO_TABS_ADVANCED), rien d'aleatoire",
		pack.Perks ~= nil
			and #pack.Perks == (Launch.on("ZOO_TABS_ADVANCED") and 4 or 3)
			and pack.Grant.BonusDecor == "FirstRodeoPack"
	)
	for _, key in ipairs({ "MountSlot", "DailyBonus", "CustomPack", "SeasonPremium" }) do
		local p = ShopCatalog.byKey(key)
		check(
			"passe sans effet hors vente (rien n'est vendu) : " .. key,
			p ~= nil and p.Sale == false and not ShopCatalog.onSale(p)
		)
	end
	-- aucun contenu paye aleatoire : un produit ne declare que des octrois a contenu fixe
	local KNOWN = {
		Coins = true,
		Revive = true,
		Skins = true,
		Zoo = true,
		ZooNameCredit = true,
		MuleDays = true,
		BonusDecor = true,
	}
	local fixed = true
	for _, p in ipairs(ShopCatalog.Products) do
		for k in pairs(p.Grant or {}) do
			if not KNOWN[k] then
				fixed = false
			end
		end
		if p.Random ~= nil or p.Odds ~= nil or p.Chance ~= nil or p.Pool ~= nil then
			fixed = false
		end
	end
	check("aucun produit a contenu aleatoire (octrois fixes uniquement)", fixed)
	check("catalogue toujours valide", #ShopCatalog.validate() == 0)
end

print(("monetisation : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
