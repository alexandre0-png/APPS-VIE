-- Tests Lune : personnalisation du zoo (styles d'enclos, theme du zoo, mode construction, sauvegarde, contenu, interface).
local process = require("@lune/process")
local ZooData = require("../src/ReplicatedStorage/WildRush/ZooData")
local ZooState = require("../src/ReplicatedStorage/WildRush/ZooState")
local ZooSave = require("../src/ReplicatedStorage/WildRush/ZooSave")
local Habitats = require("../src/ReplicatedStorage/WildRush/Habitats")
local Layout = require("../src/ReplicatedStorage/WildRush/ZooLayout")
local Actions = require("../src/ReplicatedStorage/WildRush/ZooActions")
local Model = require("../src/ReplicatedStorage/WildRush/ZooUIModel")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local T0 = 86400 * 400
local function zoo()
	local s = ZooState.new(T0)
	Habitats.unlock(s, "Buffalo")
	Habitats.unlock(s, "Zebra")
	Layout.ensureDefault(s)
	Layout.autoPlaceAll(s)
	return s
end
local function ctx(coins)
	return { coins = coins or 100000, now = T0, rng = ZooState.rng(2) }
end
local function stock(s, id, n)
	s.inventory[id] = (s.inventory[id] or 0) + (n or 1)
end

-- CONTENU : sept styles, chacun avec barriere, sol/vegetation/decor d'enclos et objet de zoo ---------------------
do
	check("7 styles", #ZooData.Styles == 7)
	local known = {}
	for _, st in ipairs(ZooData.Styles) do
		known[st] = { fence = false, habitat = 0, zoo = 0 }
	end
	local ids = {}
	local allValid = true
	for _, d in ipairs(ZooData.Decorations) do
		if ids[d.Id] then
			allValid = false
		end
		ids[d.Id] = true
		local k = known[d.Style]
		if not k then
			allValid = false
		else
			if d.Kind == "habitat" then
				k.habitat += 1
				if string.sub(d.Id, 1, 6) == "fence_" then
					k.fence = true
				end
			elseif
				d.Kind == "zoo"
				or d.Kind == "shop"
				or d.Kind == "gate"
				or d.Kind == "path"
				or d.Kind == "service"
			then
				k.zoo += 1
			end
		end
		if d.Robux then
			allValid = allValid and type(d.ProductKey) == "string" and d.Price == 0
		else
			allValid = allValid
				and (d.Unlimited == true or d.Price > 0 or (d.Exclusive ~= nil and d.Price == 0 and d.Attract == 0))
		end
	end
	check("identifiants uniques, styles connus, prix coherents", allValid)
	for _, st in ipairs(ZooData.Styles) do
		check("style " .. st .. " : une barriere", known[st].fence)
		check("style " .. st .. " : au moins 2 decors d’enclos", known[st].habitat >= 2)
		check("style " .. st .. " : au moins 1 objet de zoo", known[st].zoo >= 1)
	end
	check(
		"sols presents",
		ZooData.DecorationById.floor_sand ~= nil
			and ZooData.DecorationById.floor_tiles ~= nil
			and ZooData.DecorationById.floor_grass ~= nil
	)
	check("panneaux presents", ZooData.DecorationById.sign_wood ~= nil and ZooData.DecorationById.sign_zoo ~= nil)
end

-- STYLE D'ENCLOS ------------------------------------------------------------------------------------------------
do
	local s = zoo()
	check(
		"styles de base : safari seulement",
		#Habitats.styles(s, "Buffalo") == 1 and Habitats.styles(s, "Buffalo")[1] == "safari"
	)
	check("style verrouille sans decoration", select(2, Habitats.setStyle(s, "Buffalo", "luxury")) == "style_locked")
	stock(s, "fence_bamboo")
	stock(s, "fence_ice")
	check("decorer tropical", Habitats.addDecor(s, "Buffalo", "fence_bamboo"))
	check("decorer applique le style de la decoration", s.habitats.Buffalo.style == "tropical")
	check("decorer hivernal", Habitats.addDecor(s, "Buffalo", "fence_ice") and s.habitats.Buffalo.style == "winter")
	local list = Habitats.styles(s, "Buffalo")
	check(
		"styles disponibles, dans l'ordre du catalogue",
		#list == 3 and list[1] == "safari" and list[2] == "tropical" and list[3] == "winter"
	)
	check("choisir tropical", Habitats.setStyle(s, "Buffalo", "tropical") and s.habitats.Buffalo.style == "tropical")
	check("choisir safari (base)", Habitats.setStyle(s, "Buffalo", "safari") and s.habitats.Buffalo.style == "safari")
	check("style inconnu refuse", select(2, Habitats.setStyle(s, "Buffalo", "gothic")) == "bad_style")
	check(
		"style non texte refuse",
		select(2, Habitats.setStyle(s, "Buffalo", 5)) == "bad_style"
			and select(2, Habitats.setStyle(s, "Buffalo", nil)) == "bad_style"
	)
	check("espece inconnue refusee", select(2, Habitats.setStyle(s, "Dodo", "safari")) == "unknown_species")
	check("habitat verrouille refuse", select(2, Habitats.setStyle(s, "Lion", "safari")) == "locked")
	check("le style d'un enclos n'affecte pas l'autre", s.habitats.Zebra.style == "safari")
	-- retirer la decoration : le style actif suit
	Habitats.setStyle(s, "Buffalo", "winter")
	check(
		"retirer la decoration du style actif : retour au style restant",
		Habitats.removeDecor(s, "Buffalo", 2) and s.habitats.Buffalo.style == "tropical"
	)
	check(
		"retirer la derniere : retour safari",
		Habitats.removeDecor(s, "Buffalo", 1) and s.habitats.Buffalo.style == "safari"
	)
	check("decorations rendues a l'inventaire", s.inventory.fence_bamboo == 1 and s.inventory.fence_ice == 1)
	check(
		"style premium non debloque apres retrait",
		select(2, Habitats.setStyle(s, "Buffalo", "winter")) == "style_locked"
	)
end

-- THEME DU ZOO ----------------------------------------------------------------------------------------------------
do
	local s = zoo()
	check("theme initial safari", s.theme == "safari" and #Layout.themes(s) == 1)
	check("theme verrouille sans objet pose", select(2, Layout.setTheme(s, "fantasy")) == "style_locked")
	check("l'entree et l'allee gratuites ne debloquent aucun style", #Layout.themes(s) == 1)
	stock(s, "lamp_crystal")
	stock(s, "lamp_gold")
	check("avoir un objet en inventaire ne suffit pas", select(2, Layout.setTheme(s, "fantasy")) == "style_locked")
	local ok1, _, uid1 = Layout.place(s, "lamp_crystal", 10, 10, 0)
	local ok2, _, uid2 = Layout.place(s, "lamp_gold", 12, 10, 0)
	check("poser les objets", ok1 and ok2)
	check("themes disponibles apres pose", #Layout.themes(s) == 3)
	check("choisir fantastique", Layout.setTheme(s, "fantasy") and s.theme == "fantasy")
	check(
		"theme inconnu / non texte refuses",
		select(2, Layout.setTheme(s, "x")) == "bad_style"
			and select(2, Layout.setTheme(s, 7)) == "bad_style"
			and s.theme == "fantasy"
	)
	check("deplacer ne change pas le theme", Layout.move(s, uid1, 10, 12) and s.theme == "fantasy")
	check("tourner ne change pas le theme", Layout.rotate(s, uid1) and s.theme == "fantasy")
	check("retirer l'objet du theme actif : retour safari", Layout.remove(s, uid1) and s.theme == "safari")
	check("objet retire rendu a l'inventaire", s.inventory.lamp_crystal == 1)
	check("l'autre theme reste choisissable", Layout.setTheme(s, "luxury") and s.theme == "luxury")
	stock(s, "gate_gold")
	check("echanger l'entree dorée debloque luxe", Layout.swapGate(s, "gate_gold"))
	Layout.remove(s, uid2)
	check("luxe reste grace a l'entree doree", s.theme == "luxury")
	check("retour a l'entree de base : luxe retire", Layout.swapGate(s, "gate_basic") and s.theme == "safari")
end

-- MODE CONSTRUCTION : placer, deplacer, tourner, supprimer (via l'action unique) ---------------------------------
do
	local s = zoo()
	stock(s, "fountain")
	local r = Actions.handle(s, { action = "place", item = "fountain", x = 8, z = 8, r = 0 }, ctx())
	check("placer", r.ok and r.uid ~= nil)
	local uid = r.uid
	r = Actions.handle(s, { action = "move", uid = uid, x = 14, z = 14 }, ctx())
	check("deplacer", r.ok)
	local item = Layout.findByUid(s, uid)
	check("position apres deplacement", item.x == 14 and item.z == 14)
	r = Actions.handle(s, { action = "rotate", uid = uid }, ctx())
	check("tourner", r.ok and Layout.findByUid(s, uid).r == 1)
	r = Actions.handle(s, { action = "move", uid = uid, x = 999, z = 0 }, ctx())
	check(
		"deplacement hors grille refuse, objet inchange",
		r.ok == false and r.reason == "out_of_bounds" and Layout.findByUid(s, uid).x == 14
	)
	r = Actions.handle(s, { action = "remove", uid = uid }, ctx())
	check("supprimer", r.ok and Layout.findByUid(s, uid) == nil and s.inventory.fountain == 1)
	r = Actions.handle(s, { action = "remove", uid = uid }, ctx())
	check("supprimer deux fois refuse", r.ok == false and r.reason == "not_found")
	r = Actions.handle(s, { action = "place", item = "fountain", x = 1, z = 1, r = 0, price = 0 }, ctx())
	check("prix envoye par le client ignore", r.ok and r.coins == 100000)
	stock(s, "lamp_crystal")
	r = Actions.handle(s, { action = "place", item = "lamp_crystal", x = 2.5, z = 3 }, ctx())
	check("case non entiere refusee", r.ok == false and r.reason == "bad_args")
	r = Actions.handle(s, { action = "place", item = "lamp_crystal", x = 0 / 0, z = 3 }, ctx())
	check("NaN refuse", r.ok == false)
end

-- ACTIONS setStyle / setTheme : champs client ignores ---------------------------------------------------------------
do
	local s = zoo()
	stock(s, "fence_gold")
	Habitats.addDecor(s, "Buffalo", "fence_gold")
	Habitats.setStyle(s, "Buffalo", "safari")
	local r = Actions.handle(s, { action = "setStyle", species = "Buffalo", style = "luxury" }, ctx(0))
	check("setStyle : gratuit, deja possede", r.ok and r.coins == 0 and s.habitats.Buffalo.style == "luxury")
	r = Actions.handle(s, { action = "setStyle", species = "Zebra", style = "luxury" }, ctx())
	check("setStyle : style non possede refuse", r.ok == false and r.reason == "style_locked")
	r = Actions.handle(s, { action = "setStyle", species = "Buffalo", style = { "luxury" } }, ctx())
	check("setStyle : mauvais type refuse", r.ok == false and r.reason == "bad_style")
	r = Actions.handle(s, { action = "setTheme", style = "winter" }, ctx())
	check("setTheme : verrouille", r.ok == false and r.reason == "style_locked" and s.theme == "safari")
	r = Actions.handle(s, { action = "setTheme", style = "safari" }, ctx())
	check("setTheme : safari", r.ok and s.theme == "safari")
	local view = Actions.view(s, { now = T0 })
	check(
		"vue : styles de l'habitat et themes",
		#view.Habitats.Buffalo.Styles == 2 and view.Theme == "safari" and #view.Themes == 1
	)
end

-- SAUVEGARDE AUTOMATIQUE : tout ce qui est personnalise survit au rechargement -------------------------------------
do
	local s = zoo()
	stock(s, "fence_crystal")
	stock(s, "lamp_crystal")
	stock(s, "sign_zoo")
	Habitats.addDecor(s, "Zebra", "fence_crystal")
	local _, _, uid = Layout.place(s, "lamp_crystal", 9, 9, 0)
	Layout.setTheme(s, "fantasy")
	Layout.rotate(s, uid)
	local data = ZooSave.serialize(s)
	local back = ZooSave.deserialize(data, T0)
	check("sauvegarde : style d'enclos", back.habitats.Zebra.style == "fantasy" and #back.habitats.Zebra.decor == 1)
	check("sauvegarde : theme", back.theme == "fantasy")
	check(
		"sauvegarde : objet pose et sa rotation",
		Layout.findByUid(back, uid) ~= nil and Layout.findByUid(back, uid).r == 1
	)
	check("sauvegarde : inventaire", back.inventory.sign_zoo == 1)
	data.theme = "gothic"
	check("theme corrompu : safari", ZooSave.deserialize(data, T0).theme == "safari")
	data.theme = nil
	check("theme absent (ancienne sauvegarde) : safari", ZooSave.deserialize(data, T0).theme == "safari")
	local merged = ZooSave.merge(s, ZooSave.serialize(ZooState.new(T0)), T0)
	check("fusion : la session garde son theme", merged and merged.theme == "fantasy")
end

-- INTERFACE (modele pur) -------------------------------------------------------------------------------------------------
do
	check(
		"noms de style en francais",
		Model.styleName("modern") == "Moderne"
			and Model.styleName("winter") == "Hivernal"
			and Model.styleName("fantasy") == "Fantastique"
	)
	for _, st in ipairs(ZooData.Styles) do
		check("nom francais pour " .. st, Model.STYLE_NAMES[st] ~= nil)
	end
	check(
		"style suivant : cycle",
		Model.nextStyle({ "safari", "winter" }, "safari") == "winter"
			and Model.nextStyle({ "safari", "winter" }, "winter") == "safari"
	)
	check(
		"style suivant : un seul style = rien",
		Model.nextStyle({ "safari" }, "safari") == nil and Model.nextStyle(nil, "safari") == nil
	)
	check("style courant hors liste : premier", Model.nextStyle({ "tropical", "winter" }, "safari") == "tropical")
	local s = zoo()
	stock(s, "fence_ice")
	Habitats.addDecor(s, "Buffalo", "fence_ice")
	local id = Model.identity(Actions.view(s, { now = T0, nameCredits = 1 }))
	check(
		"identite : nom, credits, theme",
		id.Name == "Mon zoo" and id.Credits == 1 and id.Theme == "safari" and id.NextTheme == nil
	)
	local rows = Model.habitats(Actions.view(s, { now = T0 }), 0)
	local buffalo
	for _, row in ipairs(rows) do
		if row.Id == "Buffalo" then
			buffalo = row
		end
	end
	check(
		"ligne d'habitat : style et style suivant",
		buffalo ~= nil and buffalo.StyleName == "Hivernal" and buffalo.NextStyle == "safari"
	)
	check(
		"message de renommage",
		Model.resultText({ Ok = true, Action = "rename", Name = "Savane" }) == "Zoo renommé : Savane"
	)
	check("message de style", Model.resultText({ Ok = true, Action = "setStyle" }) == "Style appliqué")
	for _, reason in ipairs({
		"bad_style",
		"style_locked",
		"name_invalid",
		"name_length",
		"name_chars",
		"name_banned",
		"name_filtered",
		"name_filter_unavailable",
		"name_same",
		"name_not_paid",
		"purchase_started",
		"not_for_sale",
	}) do
		check("libelle pour " .. reason, Model.REASONS[reason] ~= nil)
	end
end

-- CAS LIMITES (QA) : setStyle / removeDecor / setTheme / interface ----------------------------------------------------
do
	local s = zoo()
	check("style cle heritee refusee", select(2, Habitats.setStyle(s, "Buffalo", "__index")) == "bad_style")
	check(
		"style vide ou casse refuse",
		select(2, Habitats.setStyle(s, "Buffalo", "")) == "bad_style"
			and select(2, Habitats.setStyle(s, "Buffalo", "Safari")) == "bad_style"
	)
	check(
		"espece non texte refusee",
		select(2, Habitats.setStyle(s, nil, "safari")) == "unknown_species"
			and select(2, Habitats.setStyle(s, {}, "safari")) == "unknown_species"
	)
	check(
		"theme non texte / casse / vide refuse",
		select(2, Layout.setTheme(s, nil)) == "bad_style"
			and select(2, Layout.setTheme(s, "Safari")) == "bad_style"
			and select(2, Layout.setTheme(s, "")) == "bad_style"
	)
	check("theme safari toujours disponible", Layout.setTheme(s, "safari") and s.theme == "safari")
	check(
		"index de retrait invalides",
		select(2, Habitats.removeDecor(s, "Buffalo", 0)) == "bad_index"
			and select(2, Habitats.removeDecor(s, "Buffalo", 1.5)) == "bad_index"
			and select(2, Habitats.removeDecor(s, "Buffalo", 0 / 0)) == "bad_index"
			and select(2, Habitats.removeDecor(s, "Buffalo", "1")) == "bad_index"
	)
	stock(s, "fence_bamboo")
	stock(s, "floor_grass")
	Habitats.addDecor(s, "Buffalo", "fence_bamboo")
	Habitats.addDecor(s, "Buffalo", "floor_grass")
	Habitats.setStyle(s, "Buffalo", "tropical")
	check(
		"retrait d'un style inactif : style actif conserve",
		Habitats.removeDecor(s, "Buffalo", 2) and s.habitats.Buffalo.style == "tropical"
	)
	stock(s, "fence_bamboo")
	Habitats.addDecor(s, "Buffalo", "fence_bamboo")
	check(
		"deux decorations du meme style : retrait d'une garde le style",
		Habitats.removeDecor(s, "Buffalo", 1) and s.habitats.Buffalo.style == "tropical"
	)
	stock(s, "lamp_gold", 2)
	local _, _, u1 = Layout.place(s, "lamp_gold", 9, 9, 0)
	local _, _, u2 = Layout.place(s, "lamp_gold", 11, 9, 0)
	check("theme luxe disponible avec deux lampes", Layout.setTheme(s, "luxury") and s.theme == "luxury")
	Layout.remove(s, u1)
	check("une lampe restante : theme conserve", s.theme == "luxury")
	Layout.remove(s, u2)
	check("plus aucune lampe : retour safari", s.theme == "safari")
	check(
		"nextStyle : listes degenerees",
		Model.nextStyle({ "a" }, "a") == nil
			and Model.nextStyle(nil, "a") == nil
			and Model.nextStyle("x", "a") == nil
			and Model.nextStyle({}, nil) == nil
	)
	check(
		"nextStyle : cyclique et style inconnu",
		Model.nextStyle({ "a", "b" }, "b") == "a" and Model.nextStyle({ "a", "b" }, "zzz") == "a"
	)
	check(
		"identity d'une vue vide",
		Model.identity({}).Name == "Mon zoo"
			and Model.identity({}).Credits == 0
			and Model.identity({}).Theme == "safari"
	)
	check("identity : credits texte numerique", Model.identity({ NameCredits = "7" }).Credits == 7)
	check(
		"styleName : valeurs hostiles",
		Model.styleName(nil) == "—" and Model.styleName(5) == "5" and Model.styleName("gothic") == "gothic"
	)
	check(
		"resultText rename sans nom ne plante pas",
		type(Model.resultText({ Ok = true, Action = "rename" })) == "string"
	)
end

print(("zoostyle : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
