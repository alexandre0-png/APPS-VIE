-- Tests Lune : ShopModel / ShopPreview (boutique 3D) : onglets, tri, etats, grille, pagination, absence de hasard.
-- Le rendu des ViewportFrame (ShopUI) n'est pas testable sous Lune : il est couvert seulement par la verification de syntaxe.
local process = require("@lune/process")
local fs = require("@lune/fs")
local ShopCatalog = require("../src/ReplicatedStorage/WildRush/ShopCatalog")
local ShopModel = require("../src/ReplicatedStorage/WildRush/ShopModel")
local ShopPreview = require("../src/ReplicatedStorage/WildRush/ShopPreview")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local function find(cards, key)
	for _, c in ipairs(cards) do
		if c.Key == key then
			return c
		end
	end
	return nil
end

local none = ShopModel.cards({})
check("une carte par produit du catalogue", #none == #ShopCatalog.Products)
check(
	"chaque carte a un onglet connu",
	(function()
		for _, c in ipairs(none) do
			if ShopModel.tabIndex(c.Tab) > #ShopModel.Tabs then
				return false
			end
		end
		return true
	end)()
)
check("onglets non vides : skins, passes, packs, pieces, objets", #ShopModel.tabs(none) == 5)
check(
	"tri deterministe (deux appels identiques)",
	(function()
		local a, b = ShopModel.cards({}), ShopModel.cards({})
		for i = 1, #a do
			if a[i].Key ~= b[i].Key then
				return false
			end
		end
		return true
	end)()
)
check(
	"tri : dans un onglet, prix croissant parmi les achetables",
	(function()
		local pieces = ShopModel.filter(none, "coins")
		for i = 2, #pieces do
			if pieces[i].State == pieces[i - 1].State and pieces[i].Price.Amount < pieces[i - 1].Price.Amount then
				return false
			end
		end
		return #pieces == 4
	end)()
)
check(
	"tri : les articles hors vente passent apres les achetables",
	(function()
		local passes = ShopModel.filter(none, "passes")
		local seenOff = false
		for _, c in ipairs(passes) do
			if c.State == "off_sale" then
				seenOff = true
			elseif seenOff and c.State == "available" then
				return false
			end
		end
		return seenOff
	end)()
)

-- etats
check(
	"hors vente : Sale=false (MountSlot), non achetable",
	find(none, "MountSlot").State == "off_sale" and not find(none, "MountSlot").CanBuy
)
check("achetable : VIP", find(none, "VIP").State == "available" and find(none, "VIP").CanBuy)
local owned = ShopModel.cards({ OwnedPasses = { "VIP" }, Skins = { "gold", "neon", "crystal" } })
check("possede : Game Pass possede", find(owned, "VIP").State == "owned" and not find(owned, "VIP").CanBuy)
check(
	"possede : skin possede, pack de 3 possede",
	find(owned, "SkinGold").State == "owned" and find(owned, "SkinPack3").State == "owned"
)
check(
	"pack de 3 non possede si un skin manque",
	ShopModel.cards({ Skins = { "gold", "neon" } })[1] ~= nil
		and find(ShopModel.cards({ Skins = { "gold", "neon" } }), "SkinPack3").State == "available"
)
check(
	"Mule permanente possedee",
	find(ShopModel.cards({ Board = { MuleForever = true } }), "MissionMule").State == "owned"
)
check(
	"pack achat unique indisponible quand la vue serveur dit non eligible",
	find(ShopModel.cards({ Board = { Packs = { FirstRodeoPack = { Eligible = false } } } }), "FirstRodeoPack").State
		== "unavailable"
)
check(
	"pack achat unique eligible : achetable",
	find(ShopModel.cards({ Board = { Packs = { FirstRodeoPack = { Eligible = true } } } }), "FirstRodeoPack").State
		== "available"
)
check(
	"boutique fermee (ForSale=false) : tout 'bientot', rien d'achetable",
	(function()
		local was = ShopCatalog.ForSale
		ShopCatalog.ForSale = false
		local cards = ShopModel.cards({})
		ShopCatalog.ForSale = was
		for _, c in ipairs(cards) do
			if c.CanBuy then
				return false
			end
		end
		return find(cards, "VIP").State == "soon"
	end)()
)
check(
	"produit sans Id : bientot",
	(function()
		local p = { Key = "X", Kind = "DeveloperProduct", Name = "x" }
		return ShopModel.state(p, {}) == "soon"
	end)()
)
check(
	"verrou par ile : ile fermee = verrouille, ile ouverte = achetable",
	(function()
		local reqs = { VIP = "Jungle" }
		local vip = ShopCatalog.byKey("VIP")
		local locked = ShopModel.state(vip, {}, { IslandRequirement = reqs })
		local open = ShopModel.state(vip, { UnlockedIslands = { "Jungle" } }, { IslandRequirement = reqs })
		return locked == "locked" and open == "available"
	end)()
)
check("aucun produit reel n'est lie a une ile (rien d'invente)", next(ShopModel.IslandRequirement) == nil)
check(
	"produits Sale=false restent hors vente (aucune mise en vente ajoutee)",
	(function()
		for _, key in ipairs({ "MountSlot", "CustomPack", "DailyBonus", "SeasonPremium" }) do
			if ShopModel.state(ShopCatalog.byKey(key), {}) ~= "off_sale" then
				return false
			end
		end
		return true
	end)()
)

-- prix
check(
	"prix Robux : R$ avec separateur de milliers",
	ShopModel.price({ PriceHint = 1299 }).Text == "1\u{00A0}299\u{00A0}R$"
		and ShopModel.price({ PriceHint = 99 }).Text == "99\u{00A0}R$"
)
check(
	"prix pieces distinct du Robux",
	(function()
		local c, r = ShopModel.price({ CoinPrice = 2500 }), ShopModel.price({ PriceHint = 99 })
		return c.Kind == "coins"
			and r.Kind == "robux"
			and c.Text == "2\u{00A0}500\u{00A0}pièces"
			and r.Text:sub(-2) == "R$"
	end)()
)
check(
	"sans prix : texte neutre, pas de prix invente",
	ShopModel.price({}).Kind == "none" and ShopModel.price({}).Text == "Prix sur Roblox"
)
check(
	"le prix affiche vient du catalogue (PriceHint)",
	find(none, "Revive").Price.Amount == ShopCatalog.byKey("Revive").PriceHint
)
check(
	"contenu fixe : pack debutant liste ses pieces",
	find(none, "CoinsStarter").Contents[1]:gsub("\u{00A0}", " ") == "2 500 pièces"
)
check(
	"articles BIENTOT / hors vente masques sans le drapeau SOON_ITEMS",
	(function()
		local fake = {
			{ State = "available" },
			{ State = "owned" },
			{ State = "locked" },
			{ State = "soon" },
			{ State = "off_sale" },
			{ State = "unavailable" },
		}
		return #ShopModel.visibleCards(fake, false) == 3 and #ShopModel.visibleCards(fake, true) == 6
	end)()
)
check(
	"contenu fixe : pack de 3 skins liste ses skins",
	(function()
		local joined = table.concat(find(none, "SkinPack3").Contents, " ")
		return joined:find("Skin doré") ~= nil
			and joined:find("Skin néon") ~= nil
			and joined:find("cristallin") ~= nil
	end)()
)

-- absence de hasard
check(
	"aucune carte ni texte ne parle de hasard payant",
	(function()
		for _, c in ipairs(none) do
			local text = (c.Name .. " " .. table.concat(c.Contents, " ")):lower()
			if
				text:find("aléatoire")
				or text:find("mystère")
				or text:find("tirage")
				or text:find("chance de")
				or text:find("probabilit")
			then
				return false
			end
		end
		return true
	end)()
)
check(
	"le modele n'utilise ni math.random ni os.time ni compte a rebours",
	(function()
		for _, f in ipairs({ "ShopModel", "ShopPreview" }) do
			local src = fs.readFile("src/ReplicatedStorage/WildRush/" .. f .. ".lua")
			if src:find("math%.random") or src:find("os%.time") or src:find("Random%.new") then
				return false
			end
		end
		return true
	end)()
)
check(
	"l'interface ne decompte aucun temps",
	(function()
		local src = fs.readFile("src/StarterPlayer/StarterPlayerScripts/ShopUI.lua")
		return src:find("hoursLeft") == nil and src:find("renouvellement") == nil and src:find("os%.time") == nil
	end)()
)

-- achat : jamais accorde cote client, seulement une demande
check(
	"demande d'achat : refusee pour possede / hors vente / verrouille",
	(function()
		return not ShopModel.canRequestPurchase(find(owned, "VIP"))
			and not ShopModel.canRequestPurchase(find(none, "MountSlot"))
			and ShopModel.canRequestPurchase(find(none, "VIP"))
			and not ShopModel.canRequestPurchase(nil)
	end)()
)
check(
	"toute carte demande une confirmation",
	(function()
		for _, c in ipairs(none) do
			if not c.NeedsConfirm then
				return false
			end
		end
		return true
	end)()
)
check(
	"texte de confirmation : nom, prix, contenu",
	(function()
		local t = ShopModel.confirmText(find(none, "CoinsStarter"))
		return t:find("Pack débutant") ~= nil
			and t:find("99\u{00A0}R%$") ~= nil
			and t:gsub("\u{00A0}", " "):find("2 500 pièces") ~= nil
			and t:find("facultatif") ~= nil
	end)()
)
check(
	"l'interface ne donne rien : aucun FireServer d'octroi, seulement l'invite Roblox",
	(function()
		local src = fs.readFile("src/StarterPlayer/StarterPlayerScripts/ShopUI.lua")
		return src:find("FireServer") == nil and src:find("PromptProductPurchase") ~= nil
	end)()
)

-- grille et pagination
check("grille : 1 colonne en telephone etroit (320 px)", ShopModel.columns(320) == 1)
check(
	"grille : 2 colonnes a 400 px, 3 a 600, 4 plafonne sur grand ecran",
	ShopModel.columns(400) == 2 and ShopModel.columns(600) == 3 and ShopModel.columns(1600) == 4
)
check(
	"grille : largeur de carte respecte la marge de 16 px",
	(function()
		local cols = ShopModel.columns(800)
		local w = ShopModel.cardWidth(800, cols)
		return w * cols + ShopModel.GAP * (cols - 1) <= 800 - 32 and w >= ShopModel.MIN_CARD
	end)()
)
check("colonnes : entree invalide tolerée", ShopModel.columns(nil) == 1 and ShopModel.columns(-50) == 1)
check(
	"pagination : au plus colonnes x 2 cartes par page (donc <= 8 apercus)",
	(function()
		local list = ShopModel.filter(none, "skins")
		for cols = 1, ShopModel.MAX_COLUMNS do
			local pg = ShopModel.page(list, 1, ShopModel.perPage(cols))
			if #pg.Items > cols * 2 or #pg.Items > 8 then
				return false
			end
		end
		return true
	end)()
)
check(
	"pagination : pages bornees et couvrant tout",
	(function()
		local list = ShopModel.filter(none, "skins")
		local per = ShopModel.perPage(1)
		local total = 0
		local pages = ShopModel.pageCount(#list, per)
		for p = 1, pages do
			total += #ShopModel.page(list, p, per).Items
		end
		return total == #list
			and ShopModel.page(list, 99, per).Page == pages
			and ShopModel.page(list, -3, per).Page == 1
	end)()
)
check(
	"pagination : liste vide = 1 page, aucun element",
	ShopModel.page({}, 1, 4).Pages == 1 and #ShopModel.page({}, 1, 4).Items == 0
)
check("filtre : onglet inconnu = vide", #ShopModel.filter(none, "nope") == 0)

-- apercus
check(
	"apercu : chaque produit a un apercu avec pieces de repli et couleurs",
	(function()
		for _, c in ipairs(none) do
			local pv = c.Preview
			if not pv or not pv.Parts or #pv.Parts == 0 or not pv.Colors.Main or pv.Template ~= c.Key then
				return false
			end
		end
		return true
	end)()
)
check(
	"apercu : skin dore = monture coloree de la couleur du skin",
	(function()
		local pv = find(none, "SkinGold").Preview
		return pv.Kind == "mount" and pv.Colors.Main[1] == 255 and pv.Colors.Main[2] == 205
	end)()
)
check(
	"apercu : skin de boss = espece Lion ; pack de 3 liste ses 3 skins",
	find(none, "BossRare").Preview.Species == "Lion" and #find(none, "SkinPack3").Preview.Skins == 3
)
check(
	"apercu : pieces/revive/pass ont leur forme",
	find(none, "Coins500").Preview.Kind == "coins"
		and find(none, "Revive").Preview.Kind == "revive"
		and find(none, "VIP").Preview.Kind == "pass"
)
check(
	"apercu : names() = especes des skins, tri alphabetique, borne, sans doublon",
	(function()
		local n = ShopPreview.names()
		local seen = {}
		for i, v in ipairs(n) do
			if seen[v] or (i > 1 and n[i - 1] > v) then
				return false
			end
			seen[v] = true
		end
		return seen.Lion == true and #n <= ShopPreview.MAX_MODELS and find(none, "SkinGold").Preview.Species == "Lion"
	end)()
)
check("apercu : produit nul tolere", ShopPreview.describe(nil) == nil and ShopPreview.skinColors("inconnu") == nil)

print(("shopmodel : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
