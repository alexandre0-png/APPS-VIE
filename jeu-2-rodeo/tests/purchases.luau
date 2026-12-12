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
		dataOf = function(userId)
			return userId == 7 and data or nil
		end,
		save = function(userId)
			return saveOk
		end,
	}
end

check(
	"produit non branche (identifiant absent) : pas traite",
	(function()
		local d = { Coins = 0, Receipts = {} }
		return Purchases.process({ PurchaseId = "a", ProductId = 1, PlayerId = 7 }, deps(d, true)) == "NotProcessedYet"
			and d.Coins == 0
	end)()
)

check(
	"joueur absent : pas traite, reessai",
	(function()
		local d = { Coins = 0, Receipts = {} }
		return Purchases.process({ PurchaseId = "b", ProductId = 990001, PlayerId = 8 }, deps(d, true))
			== "NotProcessedYet"
	end)()
)

check(
	"achat valide : pieces ajoutees une fois, recu enregistre",
	(function()
		local d = { Coins = 10, Receipts = {} }
		local r = Purchases.process({ PurchaseId = "c-1", ProductId = 990001, PlayerId = 7 }, deps(d, true))
		return r == "PurchaseGranted" and d.Coins == 510 and d.Receipts[1] == "c-1"
	end)()
)

check(
	"meme recu rejoue : accorde, sans nouvelle recompense",
	(function()
		local d = { Coins = 10, Receipts = {} }
		local dp = deps(d, true)
		Purchases.process({ PurchaseId = "c-2", ProductId = 990001, PlayerId = 7 }, dp)
		local r = Purchases.process({ PurchaseId = "c-2", ProductId = 990001, PlayerId = 7 }, dp)
		return r == "PurchaseGranted" and d.Coins == 510 and #d.Receipts == 1
	end)()
)

check(
	"sauvegarde en echec : octroi et recu gardes en memoire, achat en attente",
	(function()
		local d = { Coins = 10, Receipts = { "old" } }
		local r = Purchases.process({ PurchaseId = "c-3", ProductId = 990001, PlayerId = 7 }, deps(d, false))
		return r == "NotProcessedYet" and d.Coins == 510 and #d.Receipts == 2 and d.Receipts[2] == "c-3"
	end)()
)

check(
	"apres echec de sauvegarde, le recu est traite au reessai (une seule fois)",
	(function()
		local d = { Coins = 10, Receipts = {} }
		Purchases.process({ PurchaseId = "c-4", ProductId = 990001, PlayerId = 7 }, deps(d, false))
		local r = Purchases.process({ PurchaseId = "c-4", ProductId = 990001, PlayerId = 7 }, deps(d, true))
		return r == "PurchaseGranted" and d.Coins == 510 and #d.Receipts == 1
	end)()
)

check(
	"recu sans identifiant d'achat : refuse",
	Purchases.process({ ProductId = 990001, PlayerId = 7 }, deps({ Coins = 0, Receipts = {} }, true))
		== "NotProcessedYet"
)

-- profil : recus assainis, fusion
local clean = Profile.sanitize({ Version = 2, Receipts = { "x", "x", 3, "" } })
check("recus : doublons et valeurs invalides retires", #clean.Receipts == 1 and clean.Receipts[1] == "x")
local merged = SaveMerge.merge(
	Profile,
	{ Version = 2, Coins = 1, Receipts = { "a" } },
	{ Version = 2, Coins = 1, Receipts = { "b" } }
)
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
	local reviveProduct =
		{ Key = "TestRevive", Kind = "DeveloperProduct", Name = "r", Id = 990002, Grant = { Revive = true } }
	table.insert(ShopCatalog.Products, reviveProduct)
	local d = { Coins = 0, Receipts = {}, Revives = 0 }
	local r = Purchases.process({ PurchaseId = "rv-1", ProductId = 990002, PlayerId = 7 }, deps(d, true))
	check("revive : recu confirme = 1 credit", r == "PurchaseGranted" and d.Revives == 1)
	local again = Purchases.process({ PurchaseId = "rv-1", ProductId = 990002, PlayerId = 7 }, deps(d, true))
	check("revive : recu rejoue = pas de second credit", again == "PurchaseGranted" and d.Revives == 1)
	local d2 = { Coins = 0, Receipts = {}, Revives = 0 }
	Purchases.process({ PurchaseId = "rv-2", ProductId = 990002, PlayerId = 7 }, deps(d2, false))
	check("revive : sauvegarde en echec = credit garde en memoire, achat en attente", d2.Revives == 1)
	check(
		"revive : limite par exploration (3), un credit par reapparition",
		Revive.canUse(d, 0) and Revive.canUse(d, 2) and not Revive.canUse(d, 3)
	)
	check("revive : consomme", Revive.consume(d, 0) and d.Revives == 0 and not Revive.consume(d, 0))
	for i, p in ipairs(ShopCatalog.Products) do
		if p == reviveProduct then
			table.remove(ShopCatalog.Products, i)
			break
		end
	end
end

-- MULE DE MISSION et PACK PREMIER RODEO : decision, reçu rejoue, cumul de MuleUntil, rollback par delta, bornes -------
do
	local DAY = 86400
	local T0 = 1800000000
	local mule = { Key = "TestMule", Kind = "DeveloperProduct", Name = "m", Id = 990101, Grant = { MuleDays = 36500 } }
	local pack = {
		Key = "TestFirstRodeo",
		Kind = "DeveloperProduct",
		Name = "p",
		Id = 990102,
		Grant = { MuleDays = 7, Coins = 100000 },
		OncePerPlayer = true,
		NewPlayerDays = 7,
	}
	table.insert(ShopCatalog.Products, mule)
	table.insert(ShopCatalog.Products, pack)
	local function mk(extra)
		local d = { Coins = 0, Receipts = {}, OneTimePacks = {}, FirstSeen = T0 }
		for k, v in pairs(extra or {}) do
			d[k] = v
		end
		return d
	end
	local function dp(d, saveOk, now)
		return {
			dataOf = function(userId)
				return userId == 7 and d or nil
			end,
			save = function()
				return saveOk
			end,
			now = function()
				return now
			end,
		}
	end
	-- Mule permanente : MuleUntil = maintenant + 36500 jours, recu consomme, rejeu sans second effet
	local d1 = mk()
	local r1 = Purchases.process({ PurchaseId = "m-1", ProductId = 990101, PlayerId = 7 }, dp(d1, true, T0 + DAY))
	check(
		"mule : achat accorde, MuleUntil = maintenant + 36500 jours",
		r1 == "PurchaseGranted" and d1.MuleUntil == T0 + DAY + 36500 * DAY
	)
	local until1 = d1.MuleUntil
	Purchases.process({ PurchaseId = "m-1", ProductId = 990101, PlayerId = 7 }, dp(d1, true, T0 + 2 * DAY))
	check("mule : recu rejoue = aucune seconde extension", d1.MuleUntil == until1 and #d1.Receipts == 1)
	check("mule : MuleUntil borne (annee 2255)", d1.MuleUntil <= Profile.MAX_TIME)
	-- plusieurs achats permanents : plafonne a Profile.MAX_TIME, jamais au-dela
	for i = 2, 6 do
		Purchases.process({ PurchaseId = "m-" .. i, ProductId = 990101, PlayerId = 7 }, dp(d1, true, T0 + DAY))
	end
	check("mule : achats repetes plafonnes a MAX_TIME", d1.MuleUntil == Profile.MAX_TIME)
	-- cumul : 7 jours puis permanent (prolonge a partir de la fin en cours, pas de maintenant)
	local d2 = mk()
	Purchases.process({ PurchaseId = "p-1", ProductId = 990102, PlayerId = 7 }, dp(d2, true, T0 + DAY))
	check(
		"pack : 7 jours de Mule + 100 000 pieces + drapeau d'achat unique",
		d2.MuleUntil == T0 + DAY + 7 * DAY and d2.Coins == 100000 and d2.OneTimePacks[1] == "TestFirstRodeo"
	)
	Purchases.process({ PurchaseId = "m-9", ProductId = 990101, PlayerId = 7 }, dp(d2, true, T0 + 2 * DAY))
	check(
		"cumul 7 jours puis permanent : la fin en cours est prolongee",
		d2.MuleUntil == T0 + DAY + 7 * DAY + 36500 * DAY
	)
	-- Mule expiree : on repart de maintenant
	local d3 = mk({ MuleUntil = T0 })
	Purchases.process({ PurchaseId = "m-10", ProductId = 990101, PlayerId = 7 }, dp(d3, true, T0 + 10 * DAY))
	check("mule expiree : repart de maintenant", d3.MuleUntil == T0 + 10 * DAY + 36500 * DAY)
	-- achat unique : un deuxieme recu (course entre deux invites, double clic) est LIVRE quand meme : jamais d'achat sans livraison
	local d4 = mk()
	Purchases.process({ PurchaseId = "p-2", ProductId = 990102, PlayerId = 7 }, dp(d4, true, T0 + DAY))
	local coins4, until4 = d4.Coins, d4.MuleUntil
	local r4 = Purchases.process({ PurchaseId = "p-3", ProductId = 990102, PlayerId = 7 }, dp(d4, true, T0 + DAY))
	check(
		"pack : second achat paye = livre quand meme (jamais d'argent garde sans livraison)",
		r4 == "PurchaseGranted"
			and d4.Coins > coins4
			and d4.MuleUntil ~= nil
			and d4.MuleUntil > until4
			and #d4.Receipts == 2
	)
	check("pack : eligibilite refusee apres achat", select(2, Purchases.eligible(pack, d4, T0 + DAY)) == "deja_achete")
	-- fenetre « nouveau joueur » : 7 jours + 1 h de tolerance
	check("pack : eligible le jour 6", Purchases.eligible(pack, mk(), T0 + 6 * DAY) == true)
	check(
		"pack : eligible a la limite (7 j + tolerance)",
		Purchases.eligible(pack, mk(), T0 + 7 * DAY + Purchases.GRACE_SECONDS) == true
	)
	check("pack : refuse apres 7 jours", select(2, Purchases.eligible(pack, mk(), T0 + 8 * DAY)) == "fenetre_expiree")
	check("pack : refuse si premiere connexion inconnue", Purchases.eligible(pack, mk({ FirstSeen = 0 }), T0) == false)
	local d5 = mk()
	local r5 = Purchases.process({ PurchaseId = "p-4", ProductId = 990102, PlayerId = 7 }, dp(d5, true, T0 + 9 * DAY))
	check(
		"pack : recu apres la fenetre = livre quand meme (l'invite etait seule filtree)",
		r5 == "PurchaseGranted" and d5.Coins > 0 and d5.MuleUntil ~= nil and #d5.Receipts == 1
	)
	-- rollback : sauvegarde en echec = MuleUntil, pieces, drapeau et recu restaures EXACTEMENT
	local d6 = mk({ MuleUntil = T0 + 3 * DAY, Coins = 50 })
	local r6 = Purchases.process({ PurchaseId = "p-5", ProductId = 990102, PlayerId = 7 }, dp(d6, false, T0 + DAY))
	check("rollback : sauvegarde en echec = NotProcessedYet", r6 == "NotProcessedYet")
	check(
		"sauvegarde en echec : octroi (mule, pieces, drapeau unique) et recu gardes en memoire",
		d6.MuleUntil == T0 + 3 * DAY + 7 * DAY
			and d6.Coins == 50 + 100000
			and #d6.OneTimePacks == 1
			and #d6.Receipts == 1
	)
	local d7 = mk()
	Purchases.process({ PurchaseId = "p-6", ProductId = 990102, PlayerId = 7 }, dp(d7, false, T0 + DAY))
	check("sauvegarde en echec : MuleUntil octroye en memoire", d7.MuleUntil == T0 + DAY + 7 * DAY)
	-- apres un echec de sauvegarde, le rejeu du meme recu est accorde une seule fois
	local r7 = Purchases.process({ PurchaseId = "p-6", ProductId = 990102, PlayerId = 7 }, dp(d7, true, T0 + DAY))
	check(
		"rejeu apres echec de sauvegarde : accorde une seule fois",
		r7 == "PurchaseGranted" and d7.Coins == 100000 and d7.MuleUntil == T0 + 8 * DAY and #d7.OneTimePacks == 1
	)
	-- apply/undo direct : annulation par delta (MuleUntil modifie entre-temps)
	local d8 = mk({ MuleUntil = T0 + DAY })
	local dec = Purchases.decide({ PurchaseId = "x", ProductId = 990101 }, {}, d8, T0)
	local undo = Purchases.apply(d8, { PurchaseId = "x" }, dec, T0)
	local added = d8.MuleUntil - (T0 + DAY)
	d8.MuleUntil += 5
	undo()
	check(
		"rollback par delta : MuleUntil retombe sur l'ecart non annule",
		d8.MuleUntil == T0 + DAY + 5 and added == 36500 * DAY
	)
	-- sanitize / SaveMerge : champs additifs bornes
	local clean = Profile.sanitize({
		Version = 2,
		MuleUntil = 1e15,
		FirstSeen = -5,
		MissionsRefreshAt = 123, -- ancien champ : ignore par sanitize
		OneTimePacks = { "A", "A", 3 },
	})
	check(
		"profil : MuleUntil borne, FirstSeen invalide = 0, ancien MissionsRefreshAt supprime, packs dedoublonnes",
		clean.MuleUntil == Profile.MAX_TIME
			and clean.FirstSeen == 0
			and clean.MissionsRefreshAt == nil
			and #clean.OneTimePacks == 1
	)
	local m = SaveMerge.merge(
		Profile,
		{ Version = 2, MuleUntil = 100, FirstSeen = 0, OneTimePacks = { "A" } },
		{ Version = 2, MuleUntil = 500, FirstSeen = 300, OneTimePacks = { "B" } }
	)
	check(
		"fusion : MuleUntil = plus tardif, FirstSeen connu repris, packs en union",
		m.MuleUntil == 500 and m.FirstSeen == 300 and #m.OneTimePacks == 2
	)
	local m2 = SaveMerge.merge(Profile, { Version = 2, FirstSeen = 400 }, { Version = 2, FirstSeen = 300 })
	check("fusion : FirstSeen = le plus ancien", m2.FirstSeen == 300)
	-- produit du catalogue reel : un recu d'un identifiant inconnu est refuse
	local real = ShopCatalog.byKey("MissionMule")
	check(
		"MissionMule reelle : Id 3741273028, recu d'un identifiant quelconque refuse",
		real.Id == 3741273028
			and Purchases.process({ PurchaseId = "z", ProductId = 123, PlayerId = 7 }, dp(mk(), true, T0))
				== "NotProcessedYet"
	)
	for _, p in ipairs({ mule, pack }) do
		for i, q in ipairs(ShopCatalog.Products) do
			if q == p then
				table.remove(ShopCatalog.Products, i)
				break
			end
		end
	end
end

print(("purchases : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
