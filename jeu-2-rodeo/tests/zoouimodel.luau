-- Tests Lune : ZooUIModel (modele d'affichage du zoo) : libelles, etats des boutons, carte, calendrier, boutique.
local process = require("@lune/process")
local ZooData = require("../src/ReplicatedStorage/WildRush/ZooData")
local ZooState = require("../src/ReplicatedStorage/WildRush/ZooState")
local Habitats = require("../src/ReplicatedStorage/WildRush/Habitats")
local Layout = require("../src/ReplicatedStorage/WildRush/ZooLayout")
local Visitors = require("../src/ReplicatedStorage/WildRush/Visitors")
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

local T0 = 86400 * 500
local state = ZooState.new(T0)
for _, id in ipairs({ "Buffalo", "Zebra", "Giraffe", "Elephant", "Lion" }) do
	Habitats.unlock(state, id)
end
Layout.autoPlaceAll(state)
state.inventory.lamp, state.inventory.tree_acacia, state.inventory.shop_snacks, state.inventory.gate_gold = 2, 1, 1, 1
Visitors.advance(state, T0 + 7200, ZooState.rng(4))
local view = Actions.view(state, { now = T0 + 7200, active = 5 })

-- formats
check(
	"nombre : separateur de milliers",
	Model.number(12500) == "12\u{00A0}500"
		and Model.number(999) == "999"
		and Model.number(1234567) == "1\u{00A0}234\u{00A0}567"
		and Model.number(0) == "0"
)
check(
	"nombre : valeurs invalides",
	Model.number(0 / 0) == "0" and Model.number("x") == "0" and Model.number(math.huge) == "0"
)
check("pourcentage", Model.percent(0.05) == "5 %" and Model.percent(1) == "100 %" and Model.percent(0 / 0) == "0 %")
check(
	"noms : espece et objet",
	Model.speciesName("Lion") == "Lion"
		and Model.speciesName("Ostrich") == "Autruche"
		and Model.itemName("lamp") == "Lampadaire"
		and Model.itemName("pen") == "Habitat" -- glossaire : « habitat »
)

-- messages : tous les motifs du serveur ont un texte francais
local reasons = {
	"locked",
	"unknown_species",
	"max_level",
	"not_enough_coins",
	"not_owned",
	"bad_item",
	"bad_args",
	"bad_qty",
	"inventory_full",
	"robux_only",
	"habitat_full",
	"out_of_bounds",
	"occupied",
	"gate_fixed",
	"gate_required",
	"no_space",
	"bad_price",
	"already_clean",
	"not_yet",
	"already_claimed",
	"already_bought",
	"save_unavailable",
	"save_failed",
	"credits_paused",
}
local allText = true
for _, r in ipairs(reasons) do
	if Model.REASONS[r] == nil then
		allText = false
		print("motif sans texte : " .. r)
	end
end
check("tous les motifs ont un texte", allText)
check(
	"credits_paused : texte francais clair, pas le motif brut",
	(function()
		local t = Model.resultText({ Ok = false, Action = "collect", Reason = "credits_paused" })
		return t:find("réessaie") ~= nil and t:find("credits_paused") == nil
	end)()
)
check(
	"resultat : refus connu",
	Model.resultText({ Ok = false, Reason = "not_enough_coins" }) == "Pièces insuffisantes."
)
check(
	"resultat : refus inconnu = phrase generique, jamais le motif brut",
	Model.resultText({ Ok = false, Reason = "zzz_raw" }) == "Action refusée, réessaie."
)
check(
	"resultat : encaissement",
	Model.resultText({ Ok = true, Action = "collect", Gained = 1234 }) == "Recette encaissée : +1\u{00A0}234 pièces"
)
check("resultat : nil sans erreur", Model.resultText(nil) == "")

-- menu
local menu = Model.menu(view)
check(
	"menu : 9 lignes (visiteurs, revenus, satisfaction, populaire ; plus de depenses ni de benefices, formule V2)",
	#menu.Lines == 9 and menu.Lines[1][1] == "Visiteurs actuels" and menu.Lines[1][2] == "5"
)
local labels = {}
for _, l in ipairs(menu.Lines) do
	labels[l[1]] = l[2]
end
check(
	"menu : libelles demandes",
	labels["Revenus du jour"] ~= nil
		and labels["Dépenses du jour"] == nil
		and labels["Bénéfice du jour"] == nil
		and labels["Satisfaction"] ~= nil
		and labels["Habitat le plus populaire"] ~= nil
)
check(
	"menu : habitat populaire en francais",
	labels["Habitat le plus populaire"] ~= "—" and labels["Habitat le plus populaire"] ~= nil
)
check("menu : 7 barres normalisees 0..1", #menu.Bars == 7 and (function()
	for _, b in ipairs(menu.Bars) do
		if b < 0 or b > 1 then
			return false
		end
	end
	return true
end)())
check("menu : caisse et encaissement", menu.Cash > 0 and menu.CanCollect == true)
local emptyView = Actions.view(ZooState.new(T0), { now = T0 })
check("menu : zoo vide sans erreur", #Model.menu(emptyView).Lines == 9 and Model.menu(emptyView).CanCollect == false)

-- habitats
local rows = Model.habitats(view, 100000)
check("habitats : 5 lignes dans l'ordre du catalogue", #rows == 5 and rows[1].Id == "Buffalo" and rows[5].Id == "Lion")
check(
	"habitats : amelioration possible avec assez de pieces, pas sans",
	rows[1].CanUpgrade == true and Model.habitats(view, 0)[1].CanUpgrade == false
)
check("habitats : apercu avant/apres", rows[1].Upgrade ~= nil and rows[1].Upgrade:find("revenu de ", 1, true) ~= nil) -- volet ecritures : « de X à Y » (« → » absent de FredokaOne)
check(
	"habitats : resume niveau, revenu, bonus, capacite",
	rows[1].Summary:find("niv. 1") ~= nil
		and rows[1].Summary:find("bonus rareté") ~= nil
		and rows[1].Summary:find("capacité") ~= nil
)
state.habitats.Buffalo.level = 9 -- plafond passe de 5 a 9 niveaux
local maxed = Model.habitats(Actions.view(state, { now = T0 + 7200 }), 1e9)[1]
check(
	"habitats : niveau max sans cout ni apercu",
	maxed.NextCost == nil and maxed.CanUpgrade == false and maxed.Upgrade == nil
)
check(
	"habitats : 9 niveaux Lv 9 -> Lv 1, niveau atteint marque, aucun prochain perk au max",
	#maxed.Perks == 9
		and maxed.Perks[1].Level == 9
		and maxed.Perks[9].Level == 1
		and maxed.Perks[1].Current
		and maxed.Perks[1].Reached
		and maxed.Perks[1].Text ~= ""
		and maxed.NextPerk == nil
)
state.habitats.Buffalo.level = 4
local mid = Model.habitats(Actions.view(state, { now = T0 + 7200 }), 1e9)[1]
check(
	"habitats : niveau 4 -> Lv 4 atteint, Lv 5 prochain, Lv 6 non atteint",
	mid.Perks[6].Level == 4
		and mid.Perks[6].Current
		and mid.Perks[5].Next
		and mid.Perks[4].Reached == false
		and mid.NextPerk == mid.Perks[5].Text
)
state.habitats.Buffalo.level = 1
-- enclos inaccessible
local cut = ZooState.new(T0)
Habitats.unlock(cut, "Buffalo")
local viewCut = Actions.view(cut, { now = T0 })
check(
	"habitats : enclos non pose signale",
	Model.habitats(viewCut, 0)[1].Warning ~= nil
		and Model.habitats(viewCut, 0)[1].Warning:find("pas encore posé") ~= nil
)
Layout.autoPlaceAll(cut)
for _, it in ipairs(cut.layout.items) do
	if it.id == "path_basic" and it.x == 2 and it.z == 4 then
		Layout.remove(cut, it.uid)
		break
	end
end
check(
	"habitats : enclos inaccessible signale",
	Model.habitats(Actions.view(cut, { now = T0 }), 0)[1].Warning:find("isolé") ~= nil
)
-- audit G3 : sans CONSTRUIRE (ZOO_TABS_ADVANCED faux), les avertissements ne renvoient ni aux allees ni a la pose
do
	local LaunchT = require("../src/ReplicatedStorage/WildRush/Launch")
	local saved = LaunchT.Flags.ZOO_TABS_ADVANCED
	LaunchT.Flags.ZOO_TABS_ADVANCED = false
	local wCut = Model.habitats(Actions.view(cut, { now = T0 }), 0)[1].Warning or ""
	local wNot = Model.habitats(viewCut, 0)[1].Warning or ""
	check(
		"habitats (sortie basique) : avertissements sans allee, sans CONSTRUIRE, sans onglet masque",
		wCut:find("isolé") ~= nil
			and wNot:find("pas encore posé") ~= nil
			and not (wCut .. wNot):lower():find("allée")
			and not (wCut .. wNot):lower():find("construire")
			and not (wCut .. wNot):lower():find("relie")
	)
	LaunchT.Flags.ZOO_TABS_ADVANCED = true
	check(
		"habitats (avance) : le conseil d'allee revient avec le drapeau",
		(Model.habitats(Actions.view(cut, { now = T0 }), 0)[1].Warning or ""):find("allée") ~= nil
	)
	LaunchT.Flags.ZOO_TABS_ADVANCED = saved
end

-- decoration d'enclos
local dec = Model.habitatDecor(view, "Lion")
check(
	"decor : aucune decoration d'enclos possedee a part l'acacia",
	dec ~= nil
		and #dec.Current == 0
		and #dec.Available == 1
		and dec.Available[1].Id == "tree_acacia"
		and dec.Full == false
)
check("decor : habitat inconnu = nil", Model.habitatDecor(view, "Dragonne") == nil)

-- construction
local rects = Model.mapRects(view)
local pens, gates = 0, 0
for _, r in ipairs(rects) do
	if r.kind == "pen" then
		pens += 1
		check("carte : enclos 3x3 " .. r.species, r.w == 3 and r.h == 3)
	elseif r.kind == "gate" then
		gates += 1
		check("carte : l'entree est fixe", r.fixed == true and r.w == 2 and r.h == 1)
	end
end
check("carte : 5 enclos et une entree", pens == 5 and gates == 1 and #rects == #view.Layout.Items)
check(
	"carte : rotation echange largeur et hauteur",
	(function()
		local v = {
			Layout = {
				Items = {
					{ uid = 1, id = "fountain", x = 2, z = 2, r = 1 },
					{ uid = 2, id = "gate_basic", x = 0, z = 4, r = 0 },
				},
			},
		}
		local r = Model.mapRects(v)
		return r[1].w == 2 and r[1].h == 2 and r[2].w == 2 and r[2].h == 1
	end)()
)
check(
	"curseur : borne a la grille",
	(function()
		local c = Model.moveCursor({ x = 0, z = 0 }, -1, -1, 20)
		local d = Model.moveCursor({ x = 19, z = 19 }, 5, 5, 20)
		local e = Model.moveCursor({ x = 5, z = 5 }, 1, 0, 20)
		return c.x == 0 and c.z == 0 and d.x == 19 and d.z == 19 and e.x == 6 and e.z == 5
	end)()
)
local placeable = Model.placeable(view)
local ids = {}
for _, p in ipairs(placeable) do
	ids[p.Id] = p
end
check(
	"posable : lampes possedees, allee illimitee, rien de non possede, pas d'entree ni de decor d'enclos",
	ids.lamp ~= nil
		and ids.lamp.Owned == 2
		and ids.path_basic ~= nil
		and ids.path_basic.Unlimited
		and ids.fountain == nil
		and ids.gate_gold == nil
		and ids.tree_acacia == nil
		and ids.shop_snacks ~= nil
)
local gatesList = Model.gates(view, "gate_basic")
check("entrees : la dodoree possedee est proposee", #gatesList == 1 and gatesList[1].Id == "gate_gold")
check(
	"entrees : l'entree posee n'est pas reproposee",
	#Model.gates(view, "gate_gold") == 1 and Model.gates(view, "gate_gold")[1].Id == "gate_basic"
)
check(
	"enclos non poses listes",
	#Model.unplaced(viewCut) == 1
		and #Model.unplaced(view) == 0
		and #Model.unplaced(Actions.view(
				(function()
					local z = ZooState.new(T0)
					Habitats.unlock(z, "Zebra")
					return z
				end)(),
				{ now = T0 }
			))
			== 1
)

-- boutique
local shop = Model.shop(view, 100)
local byId = {}
for _, r in ipairs(shop) do
	byId[r.Id] = r
end
check("boutique : pas d'objet illimite", byId.path_basic == nil and byId.gate_basic == nil)
check(
	"boutique : achat possible avec assez de pieces seulement",
	byId.lamp.CanBuy == true and byId.fountain.CanBuy == false
)
check(
	"boutique : objets Robux signales et jamais achetables",
	byId.floor_gold.Robux == true
		and byId.floor_gold.CanBuy == false
		and byId.floor_gold.Label:find("R%$") ~= nil
		and byId.gate_gold.CanBuy == false
)
check("boutique : possession affichee", byId.lamp.Owned == 2)
check(
	"boutique : pieces invalides = rien d'achetable",
	(function()
		for _, r in ipairs(Model.shop(view, 0 / 0)) do
			if r.CanBuy then
				return false
			end
		end
		return true
	end)()
)

-- calendrier
local cal = Model.calendar(view, 1000)
check("calendrier : 30 jours", #cal.Rows == 30 and cal.Cycle == 1 and cal.Today == 1)
check(
	"calendrier : jour 1 gratuit et reclamable",
	cal.Rows[1].Action == "calendarClaim" and cal.Rows[1].Enabled == true and cal.Rows[1].Today == true
)
check(
	"calendrier : jours futurs verrouilles",
	cal.Rows[2].Action == "none" and cal.Rows[2].Enabled == false and cal.Rows[2].Button == "JOUR 2"
)
local later = Actions.view(state, { now = T0 + 7 * 86400 })
local calLater = Model.calendar(later, 1000)
check(
	"calendrier : jour 2 payant en pieces",
	calLater.Rows[2].Action == "calendarBuy"
		and calLater.Rows[2].Enabled == true
		and calLater.Rows[2].Button == "88 pièces"
)
check("calendrier : sans pieces, achat grise", Model.calendar(later, 5).Rows[2].Enabled == false)
-- Calendrier de retour : l'offre Robux du jour 6 est MASQUEE (ZooData.CalendarRobuxSale = false) : plus de bouton
-- « PAYANT R$ » ni de note, seulement « BIENTÔT », jamais actif (exigence plus stricte qu'avant).
check(
	"calendrier : offre Robux masquee, jamais active",
	calLater.Rows[6].Action == "none"
		and calLater.Rows[6].Enabled == false
		and calLater.Rows[6].Button == "BIENTÔT"
		and calLater.Rows[6].Note == nil
)
Actions.handle(state, { action = "calendarClaim", day = 1 }, { coins = 0, now = T0 + 7200, rng = ZooState.rng(1) })
check(
	"calendrier : jour reclame = OBTENU",
	Model.calendar(Actions.view(state, { now = T0 + 7200 }), 0).Rows[1].Button == "OBTENU"
)

-- coherence : toute action produite par le modele existe cote serveur
local known = {}
for _, a in ipairs(Actions.Known) do
	known[a] = true
end
check(
	"actions du modele connues du serveur",
	known.calendarClaim and known.calendarBuy and known.collect and known.upgrade and known.buy
)
check("onglets : 5", #Model.TABS == 5)

-- ECRAN « HABITAT DES X » : lignes, etats, bouton d'amelioration -------------------------------------------
do
	local B = view.Habitats.Buffalo
	local lvl = B.Niveau
	local d = Model.habitatDetail(view, "Buffalo", 0)
	check(
		"detail : titre « Habitat des … »",
		d ~= nil and d.Title:find("^Habitat des ") ~= nil and d.Title:find("Buffle") ~= nil
	)
	check(
		"detail : 9 lignes de Lv 9 a Lv 1",
		d ~= nil and #d.Rows == 9 and d.Rows[1].Level == 9 and d.Rows[9].Level == 1
	)
	check("detail : texte « Niv. n/9 »", d ~= nil and d.LevelText == string.format("Niv. %d/9", lvl))
	local counts = { current = 0, reached = 0, next = 0, locked = 0 }
	local okStates = d ~= nil
	for _, r in ipairs(d.Rows) do
		counts[r.State] += 1
		if r.Level > lvl + 1 then
			okStates = okStates and r.State == "locked" and r.Locked
		elseif r.Level == lvl + 1 then
			okStates = okStates and r.State == "next"
		elseif r.Level == lvl then
			okStates = okStates and r.State == "current"
		else
			okStates = okStates and r.State == "reached"
		end
	end
	check("detail : un seul niveau actuel et au plus un suivant", counts.current == 1 and counts.next <= 1)
	check(
		"detail : etat de chaque ligne",
		okStates and counts.current + counts.reached + counts.next + counts.locked == 9
	)
	check(
		"detail : cout = prix serveur, texte du bouton",
		d.NextCost == B.PrixAmelioration and d.UpgradeText == "AMÉLIORER : " .. Model.number(B.PrixAmelioration)
	)
	check("detail : grise sans assez de pieces", d.CanUpgrade == false and d.Missing == B.PrixAmelioration)
	local nextRow
	for _, r in ipairs(d.Rows) do
		if r.State == "next" then
			nextRow = r
		end
	end
	check(
		"detail : le bouton est dans la ligne du niveau suivant, desactive",
		nextRow ~= nil
			and nextRow.ButtonText == d.UpgradeText
			and nextRow.ButtonEnabled == false
			and nextRow.Cost == B.PrixAmelioration
	)
	local rich = Model.habitatDetail(view, "Buffalo", B.PrixAmelioration)
	check(
		"detail : actif avec exactement le cout",
		rich.CanUpgrade == true and rich.Missing == 0 and rich.Rows[9 - lvl].ButtonEnabled == true
	)
	check(
		"detail : seule la ligne suivante porte un bouton",
		(function()
			for _, r in ipairs(rich.Rows) do
				if r.State ~= "next" and r.ButtonText ~= nil then
					return false
				end
			end
			return true
		end)()
	)
	check(
		"detail : revenu avec bonus billets",
		d.IncomeWithPerks == B.RevenusAvecPerks and d.IncomeText:find("pièces/min", 1, true) ~= nil
	)
	-- niveau 4 et plus : bonus billets +50 % visible
	local v4 = { Habitats = { Zebra = { Niveau = 5, Revenus = 20, RevenusAvecPerks = 30, PrixAmelioration = 900 } } }
	local d5 = Model.habitatDetail(v4, "Zebra", 5000)
	check("detail : bonus billets affiche", d5.BonusIncome == 10 and d5.IncomeText:find("billets +10", 1, true) ~= nil)
	check(
		"detail : niveau 5 = Lv 5 actuel, Lv 6 suivant",
		d5.Rows[5].Level == 5
			and d5.Rows[5].State == "current"
			and d5.Rows[4].State == "next"
			and d5.Rows[6].State == "reached"
	)
	-- niveau maximum : plus de bouton
	local vmax = { Habitats = { Zebra = { Niveau = 9, Revenus = 20, RevenusAvecPerks = 20 } } }
	local dm = Model.habitatDetail(vmax, "Zebra", 1e9)
	check(
		"detail : niveau max, aucun bouton",
		dm.Maxed
			and dm.UpgradeText == nil
			and dm.NextCost == nil
			and dm.CanUpgrade == false
			and dm.Rows[1].State == "current"
	)
	-- entrees invalides
	check(
		"detail : habitat absent = nil",
		Model.habitatDetail(view, "Inconnu", 0) == nil and Model.habitatDetail({}, "Buffalo", 0) == nil
	)
	local dbad =
		Model.habitatDetail({ Habitats = { Zebra = { Niveau = 0 / 0, PrixAmelioration = 100 } } }, "Zebra", "x")
	check("detail : valeurs invalides tolerees", dbad ~= nil and dbad.Level == 1 and dbad.CanUpgrade == false)
	check("titre : elision et pluriel", Model.habitatTitle("Elephant"):find("^Habitat des ") ~= nil)
end

-- ETAT DU PANNEAU : jamais de rectangle vide -------------------------------------------------------------------
do
	local Theme = require("../src/ReplicatedStorage/WildRush/Theme")
	local loading = Model.panelState(nil, 0)
	check("panneau : sans vue, avant 4 s = chargement lisible", loading.Kind == "loading" and loading.Text ~= "")
	check("panneau : sans vue a 3,9 s = encore chargement", Model.panelState(nil, 3.9).Kind == "loading")
	local timeout = Model.panelState(nil, 4)
	check(
		"panneau : sans vue apres 4 s = indisponible avec texte exact et Reessayer",
		timeout.Kind == "unavailable"
			and timeout.CanRetry == true
			and timeout.Title == "ZOO"
			and timeout.Text == "Zoo indisponible : la sauvegarde n’a pas pu être chargée"
	)
	check("panneau : delai de 4 s", Model.VIEW_TIMEOUT == 4)
	check(
		"panneau : vue en echec (profil / zoo failed) = indisponible",
		Model.panelState({ Failed = true }, 0).Kind == "unavailable"
	)
	check("panneau : vue vide = indisponible", Model.panelState({}, 0).Kind == "unavailable")
	check(
		"panneau : vue sans habitats = indisponible",
		Model.panelState({ Menu = {}, Layout = {} }, 0).Kind == "unavailable"
	)
	check("panneau : vue de mauvais type = indisponible", Model.panelState("x", 0).Kind == "unavailable")
	local ready = Model.panelState(view, 0)
	check("panneau : vue valide = prete, sans banniere", ready.Kind == "ready" and ready.Banner == nil)
	check("panneau : la vue reelle du serveur est exploitable", Model.isUsableView(view))
	local eph = {}
	for k, v in pairs(view) do
		eph[k] = v
	end
	eph.Ephemeral = true
	check(
		"panneau : mode test Studio = pret + banniere",
		Model.panelState(eph, 0).Kind == "ready"
			and Model.panelState(eph, 0).Banner == "Mode test Studio : rien n’est sauvegardé"
	)
	-- lisibilite : texte blanc / jaune sur le fond sombre et sur les lignes (fond = contour eclairci de 8 %)
	local bg, white, gold = Theme.Palette.Outline, Theme.Palette.White, Theme.Palette.GuideYellow
	local row = {}
	for i = 1, 3 do
		row[i] = bg[i] + (white[i] - bg[i]) * 0.08
	end
	check("contraste : texte blanc sur le fond du panneau >= 7", Model.contrast(white, bg) >= 7)
	check("contraste : texte blanc sur une ligne >= 7", Model.contrast(white, row) >= 7)
	check("contraste : pieces (jaune) sur le fond >= 7", Model.contrast(gold, bg) >= 7)
	check(
		"contraste : texte blanc sur les boutons (bleu / vert / rouge) >= 3",
		Model.contrast(white, Theme.Button.Blue) >= 3
			and Model.contrast(white, Theme.Button.Green) >= 3
			and Model.contrast(white, Theme.Button.Red) >= 3
	)
	check("contraste : noir sur noir detecte", Model.contrast(bg, bg) < 1.01)
end

print(("zoouimodel : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
