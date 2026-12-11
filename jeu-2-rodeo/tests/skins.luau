-- Tests Lune : achats de skins (droits permanents), reçu unique, possession après reconnexion, équipement.
local process = require("@lune/process")
local Skins = require("../src/ReplicatedStorage/WildRush/Skins")
local ShopCatalog = require("../src/ReplicatedStorage/WildRush/ShopCatalog")
local Purchases = require("../src/ReplicatedStorage/WildRush/Purchases")
local Profile = require("../src/ReplicatedStorage/WildRush/Profile")
local SaveMerge = require("../src/ReplicatedStorage/WildRush/SaveMerge")
local BossSkins = require("../src/ReplicatedStorage/WildRush/BossSkins")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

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
local function buy(data, key, purchaseId, saveOk)
	local p = ShopCatalog.byKey(key)
	return Purchases.process({ PurchaseId = purchaseId, ProductId = p.Id, PlayerId = 7 }, deps(data, saveOk ~= false))
end

-- Catalogue
check("catalogue valide avec les skins", #ShopCatalog.validate() == 0)
for _, key in ipairs({
	"SkinGold",
	"SkinNeon",
	"SkinCrystal",
	"MythicAnimal",
	"SkinPack3",
	"BossClassique",
	"BossRare",
	"BossEpique",
	"BossLegendaire",
}) do
	local p = ShopCatalog.byKey(key)
	check(
		key .. " : produit developpeur branche, categorie Animaux et skins",
		p ~= nil and p.Kind == "DeveloperProduct" and p.Id ~= nil and ShopCatalog.categoryOf(p) == "Animaux et skins"
	)
end
check(
	"skins de boss : prix du catalogue = prix BossSkins",
	(function()
		local map =
			{ BossClassique = "classique", BossRare = "rare", BossEpique = "epique", BossLegendaire = "legendaire" }
		for key, id in pairs(map) do
			if ShopCatalog.byKey(key).PriceHint ~= BossSkins.find(id).Price then
				return false
			end
		end
		return true
	end)()
)
check(
	"chaque skin de boss pointe un BossSkins existant",
	(function()
		for _, s in ipairs(Skins.List) do
			if s.Kind == "boss" and BossSkins.find(s.BossSkin) == nil then
				return false
			end
		end
		return true
	end)()
)
check("le 5e skin de boss (mythique) n'a pas de produit", ShopCatalog.byKey("BossMythique") == nil)
check("la boutique est ouverte (mise en vente validee)", ShopCatalog.ForSale == true)

-- Achat : un droit, ecrit par le recu
local d = Profile.default()
check(
	"achat skin dore : droit accorde, recu enregistre",
	buy(d, "SkinGold", "r-1") == "PurchaseGranted"
		and Skins.owns(d.Skins, "gold")
		and d.Receipts[1] == "r-1"
		and #d.Skins == 1
)
check(
	"meme recu rejoue : aucun doublon",
	buy(d, "SkinGold", "r-1") == "PurchaseGranted" and #d.Skins == 1 and #d.Receipts == 1
)
check(
	"autre recu sur un skin deja possede : recu consomme, pas de doublon",
	buy(d, "SkinGold", "r-2") == "PurchaseGranted" and #d.Skins == 1 and #d.Receipts == 2
)
check("achat sans changer les pieces", d.Coins == 0)

local d2 = Profile.default()
check(
	"pack de 3 : dore, neon, cristallin d'un seul recu",
	buy(d2, "SkinPack3", "p-1") == "PurchaseGranted"
		and #d2.Skins == 3
		and Skins.owns(d2.Skins, "gold")
		and Skins.owns(d2.Skins, "neon")
		and Skins.owns(d2.Skins, "crystal")
)
check(
	"pack apres dore : complete sans doublon",
	(function()
		local d3 = Profile.default()
		buy(d3, "SkinGold", "a")
		buy(d3, "SkinPack3", "b")
		return #d3.Skins == 3
	end)()
)
check(
	"animal mythique : droit enregistre, non equipable",
	(function()
		local d4 = Profile.default()
		buy(d4, "MythicAnimal", "m-1")
		local ok = Skins.canEquip(d4.Skins, "Buffalo", "mythic_animal")
		return Skins.owns(d4.Skins, "mythic_animal") and ok
	end)()
)
check(
	"skin de boss : droit enregistre",
	(function()
		local d5 = Profile.default()
		return buy(d5, "BossRare", "b-1") == "PurchaseGranted" and Skins.owns(d5.Skins, "boss_rare")
	end)()
)

-- Echec de sauvegarde : annulation complete
local d6 = Profile.default()
check(
	"sauvegarde en echec : droit et recu annules, achat en attente",
	buy(d6, "SkinNeon", "x-1", false) == "NotProcessedYet" and #d6.Skins == 0 and #d6.Receipts == 0
)
check(
	"reessai apres echec : droit accorde une fois",
	buy(d6, "SkinNeon", "x-1", true) == "PurchaseGranted" and #d6.Skins == 1
)

-- Joueur absent / recu invalide : jamais de droit
check(
	"joueur absent : pas de droit",
	Purchases.process(
		{ PurchaseId = "z", ProductId = ShopCatalog.byKey("SkinGold").Id, PlayerId = 9 },
		deps(Profile.default(), true)
	) == "NotProcessedYet"
)
check(
	"identifiant de produit inconnu : pas de droit",
	(function()
		local dd = Profile.default()
		return Purchases.process({ PurchaseId = "q", ProductId = 1, PlayerId = 7 }, deps(dd, true)) == "NotProcessedYet"
			and #dd.Skins == 0
	end)()
)

-- Persistance : reconnexion
check(
	"possession restituee apres reconnexion (sanitize)",
	(function()
		local dd = Profile.default()
		buy(dd, "SkinPack3", "k-1")
		Skins.equip(dd.EquippedSkins, dd.Skins, "Zebra", "neon")
		local back = Profile.sanitize(dd)
		return #back.Skins == 3 and back.EquippedSkins.Zebra == "neon"
	end)()
)
check(
	"profil ancien sans Skins : listes vides",
	(function()
		local back = Profile.sanitize({ Coins = 5 })
		return #back.Skins == 0 and next(back.EquippedSkins) == nil
	end)()
)
check(
	"le client ne peut pas ecrire Skins ni EquippedSkins",
	(function()
		local bad = Profile.clientForbiddenFields({ Skins = { "gold" }, EquippedSkins = {} })
		return #bad == 2
	end)()
)
check(
	"fusion : un droit stocke n'est jamais perdu",
	(function()
		local mine = Profile.default()
		local stored = Profile.default()
		stored.Skins = { "gold", "neon" }
		stored.EquippedSkins = { Lion = "boss_rare" }
		mine.Skins = { "crystal" }
		local merged = SaveMerge.merge(Profile, mine, stored)
		return #merged.Skins == 3 and Skins.owns(merged.Skins, "gold") and Skins.owns(merged.Skins, "crystal")
	end)()
)
check(
	"transition : perdre un droit est refuse",
	(function()
		local old = Profile.default()
		old.Skins = { "gold" }
		local new = Profile.default()
		local ok = Profile.validateTransition(old, new)
		return ok == false
	end)()
)
check(
	"donnees corrompues : identifiants inconnus retires par Skins.clean",
	(function()
		local c = Skins.clean({ "gold", "gold", "inconnu", 5, "neon" })
		return #c == 2
	end)()
)

-- Equipement
check(
	"equiper un skin possede sur son espece",
	(function()
		local owned, eq = { "gold" }, {}
		return Skins.equip(eq, owned, "Zebra", "gold") and eq.Zebra == "gold"
	end)()
)
check(
	"refus : skin non possede",
	(function()
		local eq = {}
		local ok, why = Skins.equip(eq, { "gold" }, "Zebra", "neon")
		return ok == false and why == "skin non possede" and eq.Zebra == nil
	end)()
)
check(
	"refus : skin de boss sur une autre espece que le Lion",
	(function()
		local ok = Skins.equip({}, { "boss_rare" }, "Zebra", "boss_rare")
		local ok2 = Skins.equip({}, { "boss_rare" }, "Lion", "boss_rare")
		return ok == false and ok2 == true
	end)()
)
check(
	"refus : skin inconnu, espece invalide",
	Skins.equip({}, { "gold" }, "Zebra", "zzz") == false and Skins.equip({}, { "gold" }, "", "gold") == false
)
check(
	"retirer un skin",
	(function()
		local eq = { Zebra = "gold" }
		return Skins.equip(eq, { "gold" }, "Zebra", nil) and eq.Zebra == nil
	end)()
)
check(
	"equipement invalide purge apres reconnexion (droit absent)",
	(function()
		local eq = Skins.cleanEquipped({ Zebra = "gold", Lion = "boss_rare" }, { "boss_rare" })
		return eq.Zebra == nil and eq.Lion == "boss_rare"
	end)()
)
check(
	"equippedFor : nil si le droit manque",
	Skins.equippedFor({ Zebra = "gold" }, {}, "Zebra") == nil
		and Skins.equippedFor({ Zebra = "gold" }, { "gold" }, "Zebra").Id == "gold"
)

check(
	"equipement borne a 16 especes",
	(function()
		local eq = {}
		for i = 1, 16 do
			eq["s" .. i] = "gold"
		end
		local ok = Skins.equip(eq, { "gold" }, "s17", "gold")
		local ok2 = Skins.equip(eq, { "gold" }, "s1", "gold")
		return ok == false and ok2 == true
	end)()
)

-- Boutique honnete : rien ne se vend sans effet livre
for _, key in ipairs({ "MountSlot", "DailyBonus", "CustomPack", "SeasonPremium" }) do
	local p = ShopCatalog.byKey(key)
	check(
		key .. " : retire de la vente (aucun effet livre)",
		p ~= nil and p.Sale == false and ShopCatalog.onSale(p) == false
	)
end
check(
	"produits avec effet : toujours en vente",
	ShopCatalog.onSale(ShopCatalog.byKey("SkinGold"))
		and ShopCatalog.onSale(ShopCatalog.byKey("VIP"))
		and ShopCatalog.onSale(ShopCatalog.byKey("Coins500"))
)
check(
	"VIP : seul l'avantage livre est annonce",
	(function()
		local p = ShopCatalog.byKey("VIP")
		return #p.Perks == 1 and string.find(p.Perks[1], "5 %%") ~= nil
	end)()
)
check(
	"skins : contenu exact affiche, pack de 3 detaille",
	(function()
		local p = ShopCatalog.byKey("SkinPack3")
		local text = table.concat(p.Perks, " ")
		return string.find(text, "doré") ~= nil
			and string.find(text, "néon") ~= nil
			and string.find(text, "cristallin") ~= nil
	end)()
)
check(
	"skins de boss : couleur de contour definie et equipables sur le Lion",
	(function()
		for _, id in ipairs({ "boss_classique", "boss_rare", "boss_epique", "boss_legendaire" }) do
			local s = Skins.find(id)
			if s.Color == nil or #s.Color ~= 3 then
				return false
			end
			if not Skins.canEquip({ id }, "Lion", id) then
				return false
			end
		end
		return true
	end)()
)
check(
	"skin de boss : lu par equippedFor pour le Lion seulement",
	(function()
		local got = Skins.equippedFor({ Lion = "boss_rare" }, { "boss_rare" }, "Lion")
		return got ~= nil
			and got.Kind == "boss"
			and Skins.equippedFor({ Zebra = "boss_rare" }, { "boss_rare" }, "Zebra") == nil
	end)()
)

-- Teintes offertes par les 4 Game Passes (effet reel et modeste, cosmetique)
for key, id in pairs({
	MountSlot = "pass_mountslot",
	DailyBonus = "pass_dailybonus",
	CustomPack = "pass_custompack",
	SeasonPremium = "pass_season",
}) do
	check(
		key .. " : possession du passe = teinte equipable",
		(function()
			local eff = Skins.withPasses({}, { key })
			local eq = {}
			return Skins.owns(eff, id) and Skins.equip(eq, eff, "Zebra", id) and eq.Zebra == id
		end)()
	)
	check(key .. " : sans le passe, pas de teinte", not Skins.owns(Skins.withPasses({}, {}), id))
end
check(
	"passes : droits achetes conserves, sans doublon, teintes non stockees",
	(function()
		local owned = { "gold" }
		local eff = Skins.withPasses(owned, { "MountSlot", "MountSlot" })
		return #owned == 1 and #eff == 2 and Skins.owns(eff, "gold") and Skins.owns(eff, "pass_mountslot")
	end)()
)
check(
	"teinte de passe perdue : equipement purge a la lecture",
	(function()
		local eq = Skins.cleanEquipped({ Zebra = "pass_season" }, Skins.withPasses({}, {}))
		return eq.Zebra == nil
	end)()
)
check(
	"un achat ne peut pas accorder une teinte de passe (catalogue)",
	(function()
		for _, p in ipairs(ShopCatalog.Products) do
			for _, id in ipairs(p.Grant and p.Grant.Skins or {}) do
				if Skins.find(id).PassKey then
					return false
				end
			end
		end
		return true
	end)()
)
check(
	"4 passes : perks annoncent seulement le cosmetique",
	(function()
		for _, key in ipairs({ "MountSlot", "DailyBonus", "CustomPack", "SeasonPremium" }) do
			if string.find(table.concat(ShopCatalog.byKey(key).Perks, " "), "teinte") == nil then
				return false
			end
		end
		return true
	end)()
)

print(string.format("skins : %d verifications, %d echec(s)", passed + failed, failed))
if failed > 0 then
	process.exit(1)
end
