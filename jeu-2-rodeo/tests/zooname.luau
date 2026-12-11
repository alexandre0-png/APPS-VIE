-- Tests Lune : ZooName (validation du nom du zoo) et renommage par credit (ZooActions "rename", Purchases, Profile, SaveMerge).
local process = require("@lune/process")
local ZooName = require("../src/ReplicatedStorage/WildRush/ZooName")
local ZooState = require("../src/ReplicatedStorage/WildRush/ZooState")
local ZooSave = require("../src/ReplicatedStorage/WildRush/ZooSave")
local Actions = require("../src/ReplicatedStorage/WildRush/ZooActions")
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

local function valid(name): boolean
	return (ZooName.validate(name))
end
local function reason(name): string?
	local ok, r = ZooName.validate(name)
	return (not ok) and r or nil
end

-- longueur 1 a 20 (caracteres, pas octets)
check("1 caractere accepte", valid("A"))
check("20 caracteres acceptes", valid("12345678901234567890"))
check("21 caracteres refuses", reason("123456789012345678901") == "name_length")
check("vide refuse", reason("") == "name_length")
check("espaces seuls refuses", reason("     ") == "name_length")
check("20 caracteres accentues acceptes (octets > 20)", valid("éééééééééééééééééééé"))
check("21 caracteres accentues refuses", reason("ééééééééééééééééééééé") == "name_length")
check(
	"non texte refuse",
	reason(nil) == "name_invalid" and reason(42) == "name_invalid" and reason({}) == "name_invalid"
)
check("UTF-8 invalide refuse", reason("abc\255def") == "name_invalid")

-- forme canonique
do
	local ok, name = ZooName.validate("   Zoo   des   Lions  ")
	check("espaces reduits et rognes", ok and name == "Zoo des Lions")
	local _, tab = ZooName.validate("Zoo\tdu\nParc")
	check("tabulation et saut de ligne deviennent un espace", tab == "Zoo du Parc")
end

-- alphabet
check("lettres, chiffres, tiret, apostrophe, point, !", valid("Zoo d'Alex-2.0 !"))
check("accents francais", valid("Ménagerie Été Œuvre"))
check("emoji refuse", reason("Zoo 🦁") == "name_chars")
check("balises refusees", reason("<b>zoo</b>") == "name_chars")
check("symbole refuse", reason("zoo#1") == "name_chars")
check("caractere de controle refuse", reason("zoo\0x") == "name_chars")
check("lettres non latines refusees", reason("Зоопарк") == "name_chars")

-- mots interdits
check("mot interdit", reason("Zoo merde") == "name_banned")
check("casse ignoree", reason("MERDE") == "name_banned")
check("accents ignores", reason("Mérde") == "name_banned")
check("l33t ignore", reason("n4zi") == "name_banned" and reason("hitl3r") == "name_banned")
check("separateurs ignores", reason("n.a.z.i") == "name_banned" and reason("f u c k") == "name_banned")
check("lettres repetees ignorees", reason("fuuuuck") == "name_banned")
check("mot court seulement entier", reason("Zoo con") == "name_banned" and reason("cul") == "name_banned")
check(
	"faux positifs evites",
	valid("Concert")
		and valid("Contes de la savane")
		and valid("Computer zoo")
		and valid("Violette")
		and valid("Drapeau")
)
check("anglais", reason("shit zoo") == "name_banned" and reason("bitch") == "name_banned")

check(
	"lettres triplees dans un mot a lettre double",
	reason("connnard") == "name_banned" and reason("niggger") == "name_banned"
)
check("entree demesuree refusee sans traitement", reason(string.rep("a", 5000)) == "name_length")

-- nom par defaut valide
check("nom par defaut valide", valid(ZooName.DEFAULT) and ZooName.DEFAULT == ZooState.DEFAULT_NAME)

-- ZooActions "rename" : credit requis, valide cote serveur, ignore ce que dit le client
local T0 = 86400 * 400
local function ctx(coins, credits)
	return { coins = coins, now = T0, rng = ZooState.rng(1), nameCredits = credits }
end
local s = ZooState.new(T0)
check("nom initial par defaut", s.name == "Mon zoo" and s.theme == "safari")
local r = Actions.handle(s, { action = "rename", name = "Savane Royale" }, ctx(100, 0))
check("sans credit : refuse", r.ok == false and r.reason == "name_not_paid" and s.name == "Mon zoo")
r = Actions.handle(s, { action = "rename", name = "Savane Royale" }, ctx(100, nil))
check("credit absent (nil) : refuse", r.ok == false and r.reason == "name_not_paid" and s.name == "Mon zoo")
r = Actions.handle(s, { action = "rename", name = "Savane Royale", nameCredits = 99 }, ctx(100, 0))
check("credit envoye par le client ignore", r.ok == false and s.name == "Mon zoo")
r = Actions.handle(s, { action = "rename", name = "merde" }, ctx(100, 1))
check(
	"nom interdit refuse meme avec credit",
	r.ok == false and r.reason == "name_banned" and s.name == "Mon zoo" and r.nameCreditUsed == nil
)
r = Actions.handle(s, { action = "rename", name = string.rep("a", 21) }, ctx(100, 1))
check("nom trop long refuse", r.ok == false and r.reason == "name_length")
r = Actions.handle(s, { action = "rename", name = "  Savane   Royale " }, ctx(100, 1))
check(
	"avec credit : applique tout de suite, nom canonique",
	r.ok and s.name == "Savane Royale" and r.name == "Savane Royale" and r.nameCreditUsed == true
)
check("le renommage ne touche pas aux pieces", r.coins == 100)
r = Actions.handle(s, { action = "rename", name = "Savane Royale" }, ctx(100, 1))
check("meme nom : refuse, credit non consomme", r.ok == false and r.reason == "name_same" and r.nameCreditUsed == nil)
r = Actions.handle(s, { action = "rename", name = { "x" } }, ctx(100, 1))
check("nom non texte refuse", r.ok == false and s.name == "Savane Royale")
local view = Actions.view(s, { now = T0, nameCredits = 2 })
check("vue : nom, theme, credits", view.Name == "Savane Royale" and view.Theme == "safari" and view.NameCredits == 2)

-- sauvegarde : le nom survit, un nom corrompu redevient le nom par defaut
do
	local data = ZooSave.serialize(s)
	check("serialise le nom", data.name == "Savane Royale" and data.theme == "safari")
	local loaded = ZooSave.deserialize(data, T0)
	check("recharge le nom", loaded.name == "Savane Royale")
	local bad = ZooSave.serialize(s)
	bad.name = "merde"
	check("nom corrompu : retour au defaut", ZooSave.deserialize(bad, T0).name == ZooState.DEFAULT_NAME)
	bad.name = nil
	check("nom absent (ancienne sauvegarde) : defaut", ZooSave.deserialize(bad, T0).name == ZooState.DEFAULT_NAME)
	bad.name = string.rep("z", 500)
	check("nom demesure : defaut", ZooSave.deserialize(bad, T0).name == ZooState.DEFAULT_NAME)
	local merged = ZooSave.merge(s, ZooSave.serialize(ZooState.new(T0)), T0)
	check("fusion : la session garde son nom", merged and merged.name == "Savane Royale")
end

-- Produit : branche sur l'identifiant cree, credit seulement (rien d'autre), aucun prix code
do
	local p = ShopCatalog.byKey("ZooRename")
	check("produit ZooRename : developpeur, id cree", p ~= nil and p.Kind == "DeveloperProduct" and p.Id == 3740428310)
	check(
		"produit ZooRename : credit seulement",
		p.Grant.ZooNameCredit == true and p.Grant.Coins == nil and p.Grant.Revive == nil
	)
	check("boutique ouverte (mise en vente validee)", ShopCatalog.ForSale == true)
	check("catalogue valide", #ShopCatalog.validate() == 0)
end

-- Purchases : le recu confirme donne un credit, une seule fois, atomiquement avec le registre des recus
do
	local function deps(data, saveOk, granted)
		return {
			dataOf = function()
				return data
			end,
			save = function()
				return saveOk
			end,
			onGranted = function(_, decision)
				table.insert(granted, decision)
			end,
		}
	end
	local data = Profile.default()
	local granted = {}
	local receipt = { PurchaseId = "zn-1", ProductId = 3740428310, PlayerId = 5 }
	check("recu : accorde", Purchases.process(receipt, deps(data, true, granted)) == "PurchaseGranted")
	check("recu : 1 credit + recu enregistre", data.ZooNameCredits == 1 and data.Receipts[#data.Receipts] == "zn-1")
	check("recu : rappel apres sauvegarde", #granted == 1 and granted[1].Grant.ZooNameCredit == true)
	check(
		"recu rejoue : pas de second credit ni de rappel",
		Purchases.process(receipt, deps(data, true, granted)) == "PurchaseGranted"
			and data.ZooNameCredits == 1
			and #granted == 1
	)
	local d2, g2 = Profile.default(), {}
	check(
		"sauvegarde en echec : achat en attente",
		Purchases.process({ PurchaseId = "zn-2", ProductId = 3740428310, PlayerId = 5 }, deps(d2, false, g2))
			== "NotProcessedYet"
	)
	check(
		"sauvegarde en echec : credit et recu gardes en memoire, aucun rappel",
		d2.ZooNameCredits == 1 and #d2.Receipts == 1 and #g2 == 0
	)
	check(
		"rejeu apres echec : accorde, un seul credit, rappel une seule fois",
		Purchases.process({ PurchaseId = "zn-2", ProductId = 3740428310, PlayerId = 5 }, deps(d2, true, g2))
				== "PurchaseGranted"
			and d2.ZooNameCredits == 1
			and #g2 == 1
	)
	local d3, g3 = Profile.default(), {}
	local boom = deps(d3, true, g3)
	boom.onGranted = function()
		error("boom")
	end
	check(
		"erreur dans le rappel : achat tout de meme accorde",
		Purchases.process({ PurchaseId = "zn-3", ProductId = 3740428310, PlayerId = 5 }, boom) == "PurchaseGranted"
			and d3.ZooNameCredits == 1
	)
	-- recu en cours de traitement : un second appel simultane n'est pas accorde et n'annule rien
	do
		local dd, gg = Profile.default(), {}
		local second
		local dp = deps(dd, true, gg)
		dp.save = function()
			second =
				Purchases.process({ PurchaseId = "zn-5", ProductId = 3740428310, PlayerId = 5 }, deps(dd, true, {}))
			return true
		end
		Purchases.process({ PurchaseId = "zn-5", ProductId = 3740428310, PlayerId = 5 }, dp)
		check(
			"recu concurrent : second appel en attente, un seul credit",
			second == "NotProcessedYet" and dd.ZooNameCredits == 1
		)
	end
	-- annulation par delta : un credit consomme pendant l'ecriture n'est pas ressuscite
	do
		local dd = Profile.default()
		local dp = deps(dd, false, {})
		dp.save = function()
			dd.ZooNameCredits = dd.ZooNameCredits - 1 -- le joueur renomme pendant la sauvegarde
			return false
		end
		Purchases.process({ PurchaseId = "zn-6", ProductId = 3740428310, PlayerId = 5 }, dp)
		check(
			"credit consomme pendant l'ecriture : pas de credit fantome, recu garde",
			dd.ZooNameCredits == 0 and #dd.Receipts == 1
		)
	end
	-- plafond
	local d4 = Profile.default()
	d4.ZooNameCredits = 1000
	Purchases.process({ PurchaseId = "zn-4", ProductId = 3740428310, PlayerId = 5 }, deps(d4, true, {}))
	check("credits plafonnes", d4.ZooNameCredits == 1000)
end

-- Profil : champ borne, assaini, fusion (le serveur courant fait foi)
do
	local d = Profile.default()
	check("profil par defaut : 0 credit", d.ZooNameCredits == 0)
	check("assainissement : borne", Profile.sanitize({ ZooNameCredits = 5000 }).ZooNameCredits == 1000)
	check(
		"assainissement : negatif et NaN",
		Profile.sanitize({ ZooNameCredits = -4 }).ZooNameCredits == 0
			and Profile.sanitize({ ZooNameCredits = 0 / 0 }).ZooNameCredits == 0
	)
	check("assainissement : texte", Profile.sanitize({ ZooNameCredits = "999" }).ZooNameCredits == 0)
	local mine = Profile.default()
	mine.ZooNameCredits = 0 -- credit consomme dans la session
	local stored = Profile.default()
	stored.ZooNameCredits = 1 -- ancienne valeur stockee
	check("fusion : un credit consomme ne revient pas", SaveMerge.merge(Profile, mine, stored).ZooNameCredits == 0)
	mine.ZooNameCredits = 1 -- credit achete dans la session
	stored.ZooNameCredits = 0
	check(
		"fusion : un credit achete n'est pas ecrase par l'ancienne valeur",
		SaveMerge.merge(Profile, mine, stored).ZooNameCredits == 1
	)
	mine.Revives = 2
	stored.Revives = 0
	check("fusion : un credit de revive achete n'est pas ecrase", SaveMerge.merge(Profile, mine, stored).Revives == 2)
	mine.Revives = 0
	stored.Revives = 3
	check("fusion : un revive consomme ne revient pas", SaveMerge.merge(Profile, mine, stored).Revives == 0)
end

-- CAS LIMITES (QA) : UTF-8 hostile, types, evasions, faux positifs ---------------------------------------------------
do
	check("espace insecable refuse", reason("Zoo\u{00A0}Bleu") == "name_chars")
	check("octet nul refuse", reason("Zoo\0") == "name_chars")
	check("pleine chasse refuse", reason("Ｚｏｏ") == "name_chars")
	check("emoji refuse", reason("Zoo 🐘") == "name_chars")
	check("espace de largeur nulle refuse", reason("Zoo\u{200B}x") == "name_chars")
	check("combinant refuse", reason("a\u{0301}") == "name_chars")
	check("UTF-8 surrogate refuse", reason("\xED\xA0\x80") == "name_invalid")
	check("UTF-8 surdimensionne refuse", reason("\xC0\xAF") == "name_invalid")
	check("UTF-8 hors plage refuse", reason("\xF4\x90\x80\x80") == "name_invalid")
	check(
		"types non texte",
		reason(true) == "name_invalid" and reason(1 / 0) == "name_invalid" and reason(0 / 0) == "name_invalid"
	)
	check("tabulation et saut de ligne : un seul espace", select(2, ZooName.validate("Zoo\n\t2")) == "Zoo 2")
	check("majuscules accentuees acceptees", valid("ÉCOLE Çà Œuf Ñu"))
	check(
		"l33t interdit",
		reason("N4z1") == "name_banned" and reason("5h1t") == "name_banned" and reason("5ex") == "name_banned"
	)
	check("chiffres ordinaires acceptes", valid("Zoo 2024") and valid("Z00 d3 M4X"))
	check("tirets entre lettres", reason("f-u-c-k") == "name_banned")
	check("accent sur mot interdit", reason("mérde") == "name_banned" and reason("PUTÂIN") == "name_banned")
	check(
		"faux positifs mots entiers evites",
		valid("Bass")
			and valid("Lassie")
			and valid("Assassin")
			and valid("Essex")
			and valid("Cockpit")
			and valid("Dickens")
	)
	check("faux positif : Raccoon", valid("Raccoon"))
	-- le renommage ne consomme rien quand le nom est invalide
	local st = ZooState.new(T0)
	local res = Actions.handle(st, { action = "rename", name = 42 }, ctx(100, 5))
	check(
		"rename non texte : name_invalid, nom intact",
		res.ok == false and res.reason == "name_invalid" and st.name == "Mon zoo" and res.nameCreditUsed == nil
	)
	res = Actions.handle(st, { action = "rename" }, ctx(100, 5))
	check("rename sans nom : name_invalid", res.ok == false and res.reason == "name_invalid")
	res = Actions.handle(st, { action = "rename", name = "Zoo Bleu" }, ctx(100, 0 / 0))
	check("credits NaN : refuse", res.ok == false and res.reason == "name_not_paid" and st.name == "Mon zoo")
	res = Actions.handle(st, { action = "rename", name = "Zoo Bleu" }, ctx(100, -1))
	check("credits negatifs : refuse", res.ok == false and res.reason == "name_not_paid")
	res = Actions.handle(st, { action = "rename", name = "Zoo Bleu" }, ctx(100, "3"))
	check("credits texte : refuse", res.ok == false and res.reason == "name_not_paid")
	res = Actions.handle(st, { action = "rename", name = "Zoo Bleu" }, ctx(100, 1 / 0))
	check("credits infinis : refuse", res.ok == false and res.reason == "name_not_paid")
	-- sauvegarde : champs de mauvais type
	local data = ZooSave.serialize(ZooState.new(T0))
	for _, bad in { 42, true, {}, "a\255", "" } do
		data.name = bad
		check(
			"sauvegarde : nom de type/valeur invalide -> defaut",
			ZooSave.deserialize(data, T0).name == ZooState.DEFAULT_NAME
		)
	end
	data.name = "  Zoo   Bleu "
	check("sauvegarde : nom reduit a la forme canonique", ZooSave.deserialize(data, T0).name == "Zoo Bleu")
	for _, bad in { 42, true, {}, "Safari", "__index", "" } do
		data.theme = bad
		check("sauvegarde : theme de type/valeur invalide -> safari", ZooSave.deserialize(data, T0).theme == "safari")
	end
end

-- Faux positifs acceptes (liste blanche / expression "mer de") ET contournements toujours refuses
do
	check("Mer de glace accepte", valid("Mer de glace"))
	check("Mer des dunes accepte", valid("Mer des dunes") and valid("MER DES DUNES") and valid("Mer-de-glace"))
	check("Scunthorpe accepte", valid("Scunthorpe") and valid("SCUNTHORPE zoo"))
	check("Bananazi accepte", valid("Bananazi"))
	check("merde toujours refuse", reason("merde") == "name_banned" and reason("m e r d e") == "name_banned")
	check(
		"fuuuck et n a z i toujours refuses",
		reason("fuuuck") == "name_banned" and reason("n a z i") == "name_banned"
	)
	check("mer de seul refuse", reason("mer de") == "name_banned" and reason("mer des") == "name_banned")
	check("mer de + mot court refuse", reason("mer de x") == "name_banned")
	check(
		"mer de + insulte refuse",
		reason("mer de merde") == "name_banned"
			and reason("mer de nazi") == "name_banned"
			and reason("mer de con") == "name_banned"
	)
	check("mot interdit cache dans une expression refuse", reason("mer de glace merde") == "name_banned")
	check(
		"mot legitime ne masque pas un mot colle",
		reason("Scunthorpes") == "name_banned" and reason("xscunthorpe") == "name_banned"
	)
	check("insulte coupee par un mot legitime refusee", reason("na Scunthorpe zi") == "name_banned")
	check("nazi toujours refuse", reason("nazi") == "name_banned" and reason("Bananazi nazi") == "name_banned")
	check("cunt refuse hors liste blanche", reason("cunt") == "name_banned")
end

print(("zooname : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
