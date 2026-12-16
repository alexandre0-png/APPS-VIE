-- ZooUIModel : modele d'affichage du zoo (logique PURE, aucun Instance). Transforme la vue envoyee par le serveur
-- (ZooView) en lignes, libelles francais et etats de boutons ; l'interface (StarterPlayerScripts/ZooUI) ne fait que dessiner.
-- Le client ne decide de rien : un bouton "actif" est un confort, le serveur revalide toujours (montants, prix, collisions).
local ZooData, HabitatPerks, ErrorText, Launch, Variants
if script and script.Parent then
	Variants = require(script.Parent:WaitForChild("Variants"))
	ZooData = require(script.Parent:WaitForChild("ZooData"))
	HabitatPerks = require(script.Parent:WaitForChild("HabitatPerks"))
	ErrorText = require(script.Parent:WaitForChild("ErrorText"))
	Launch = require(script.Parent:WaitForChild("Launch"))
else
	ZooData = require("./ZooData")
	Variants = require("./Variants")
	HabitatPerks = require("./HabitatPerks")
	ErrorText = require("./ErrorText")
	Launch = require("./Launch")
end

local Model = {}

Model.TABS = {
	{ Id = "menu", Name = "ZOO" },
	{ Id = "habitats", Name = "HABITATS" },
	{ Id = "build", Name = "CONSTRUIRE" },
	{ Id = "shop", Name = "BOUTIQUE" },
	{ Id = "calendar", Name = "CALENDRIER" },
}

-- Textes de refus : table UNIQUE du jeu (ErrorText) ; jamais de motif brut a l'ecran.
Model.REASONS = ErrorText.REASONS

Model.STYLE_NAMES = {
	safari = "Safari",
	tropical = "Tropical",
	modern = "Moderne",
	natural = "Naturel",
	luxury = "Luxe",
	fantasy = "Fantastique",
	winter = "Hivernal",
}

-- ETAT DU PANNEAU ------------------------------------------------------------------------------------------
-- Le panneau doit TOUJOURS dire quelque chose : chargement, indisponible (profil en echec, zoo en echec, vue absente
-- ou vide apres VIEW_TIMEOUT secondes) ou pret. Jamais un rectangle vide.
Model.VIEW_TIMEOUT = 4
Model.TITLE = "ZOO"
Model.LOADING_TEXT = "Chargement du zoo…"
Model.UNAVAILABLE_TEXT = "Zoo indisponible : la sauvegarde n’a pas pu être chargée"
Model.STUDIO_BANNER = "Mode test Studio : rien n’est sauvegardé"

-- Une vue exploitable porte au moins le menu, les habitats et le plan.
function Model.isUsableView(view)
	return type(view) == "table"
		and view.Failed ~= true
		and type(view.Menu) == "table"
		and type(view.Habitats) == "table"
		and type(view.Layout) == "table"
end

-- view : derniere vue recue (ou nil) ; waited : secondes depuis l'ouverture sans vue.
-- Retour : { Kind = "loading" | "unavailable" | "ready", Title, Text, CanRetry, Banner? }.
function Model.panelState(view, waited)
	if view == nil then
		if (tonumber(waited) or 0) >= Model.VIEW_TIMEOUT then
			return { Kind = "unavailable", Title = Model.TITLE, Text = Model.UNAVAILABLE_TEXT, CanRetry = true }
		end
		return { Kind = "loading", Title = Model.TITLE, Text = Model.LOADING_TEXT, CanRetry = false }
	end
	if not Model.isUsableView(view) then
		return { Kind = "unavailable", Title = Model.TITLE, Text = Model.UNAVAILABLE_TEXT, CanRetry = true }
	end
	return {
		Kind = "ready",
		Title = Model.TITLE,
		CanRetry = false,
		Banner = view.Ephemeral == true and Model.STUDIO_BANNER or nil,
	}
end

-- Luminance relative (WCAG) et rapport de contraste de deux couleurs { r, g, b } 0-255 : controle de lisibilite.
local function channel(v)
	local c = v / 255
	return c <= 0.03928 and c / 12.92 or ((c + 0.055) / 1.055) ^ 2.4
end
function Model.contrast(a, b)
	local function lum(c)
		return 0.2126 * channel(c[1]) + 0.7152 * channel(c[2]) + 0.0722 * channel(c[3])
	end
	local la, lb = lum(a), lum(b)
	if la < lb then
		la, lb = lb, la
	end
	return (la + 0.05) / (lb + 0.05)
end

function Model.styleName(id)
	return Model.STYLE_NAMES[id] or tostring(id or "—")
end

-- Style suivant dans une liste (cyclique) ; nil s'il n'y a rien d'autre a choisir.
function Model.nextStyle(list, current)
	if type(list) ~= "table" or #list < 2 then
		return nil
	end
	for i, s in ipairs(list) do
		if s == current then
			return list[i % #list + 1]
		end
	end
	return list[1]
end

-- Identite du zoo : nom, credits de renommage, theme et theme suivant.
function Model.identity(view)
	local raw = tonumber(view.NameCredits)
	local credits = (raw and raw == raw and raw > -math.huge and raw < math.huge)
			and math.floor(math.min(math.max(raw, 0), 1000))
		or 0
	return {
		Name = view.Name or "Mon zoo",
		Credits = credits,
		Theme = view.Theme or "safari",
		ThemeName = Model.styleName(view.Theme or "safari"),
		NextTheme = Model.nextStyle(view.Themes, view.Theme or "safari"),
		Themes = view.Themes or { "safari" },
	}
end

-- Nombre entier lisible : 12500 -> "12 500".
function Model.number(n)
	if type(n) ~= "number" or n ~= n or n == math.huge or n == -math.huge then
		return "0"
	end
	local negative = n < 0
	local s = tostring(math.floor(math.abs(n)))
	-- espace INSECABLE (U+00A0) : format unique des milliers du jeu, jamais coupe en fin de ligne
	local out = s:reverse():gsub("(%d%d%d)", "%1" .. ("\u{00A0}"):reverse()):reverse()
	out = out:gsub("^\u{00A0}", "")
	return (negative and "-" or "") .. out
end

function Model.percent(x)
	if type(x) ~= "number" or x ~= x then
		return "0 %"
	end
	return string.format("%d %%", math.floor(x * 100 + 0.5))
end

function Model.speciesName(id)
	local sp = ZooData.SpeciesById[id]
	return sp and sp.Name or tostring(id)
end

function Model.itemName(id)
	if id == "pen" then
		return "Habitat"
	end
	local d = ZooData.DecorationById[id]
	return d and d.Name or tostring(id)
end

-- Message francais pour une reponse ZooResult { Action, Ok, Reason, Gained, Cost }.
function Model.resultText(res)
	if type(res) ~= "table" then
		return ""
	end
	if res.Ok then
		if res.Action == "collect" then
			return string.format("Recette encaissée : +%s pièces", Model.number(res.Gained or 0))
		elseif res.Action == "upgrade" then
			return string.format("Habitat amélioré (-%s pièces)", Model.number(res.Cost or 0))
		elseif res.Action == "useToken" then
			return string.format("Jeton utilisé : habitat au niveau %d !", tonumber(res.Level) or 0)
		elseif res.Action == "buy" or res.Action == "calendarBuy" then
			return string.format("Achat effectué (-%s pièces)", Model.number(res.Cost or 0))
		elseif res.Action == "clean" then
			return "Zoo nettoyé !"
		elseif res.Action == "calendarClaim" then
			if (res.Gained or 0) > 0 then
				return string.format("Décoration du jour obtenue ! +%s pièces", Model.number(res.Gained))
			end
			return "Décoration du jour obtenue !"
		elseif res.Action == "calendarReward" then
			return string.format("Récompense du jour : +%s pièces", Model.number(res.Gained or 0))
		elseif res.Action == "place" then
			return "Objet posé"
		elseif res.Action == "rename" then
			return string.format("Zoo renommé : %s", tostring(res.Name or ""))
		elseif res.Action == "setStyle" or res.Action == "setTheme" then
			return "Style appliqué"
		end
		return "OK"
	end
	return ErrorText.text(res.Reason, "Action refusée, réessaie.")
end

-- ONGLET ZOO (menu) --------------------------------------------------------------------------------------

-- Duree « 6 h 12 » / « 45 min ».
function Model.duration(minutes)
	minutes = math.max(0, math.floor(minutes or 0))
	if minutes < 60 then
		return string.format("%d min", minutes)
	end
	return string.format("%d h %02d", minutes // 60, minutes % 60)
end

-- Message de retour apres une absence (D12) ; nil sans gain. Disparait a l'encaissement.
function Model.returnMessage(view)
	local o = view.Offline
	if type(o) ~= "table" or (o.earned or 0) < 1 then
		return nil
	end
	local text = string.format(
		"Absent %s. Ton zoo a généré %s pièces (50 %% du rythme en ligne).",
		Model.duration(o.absentMinutes),
		Model.number(o.earned)
	)
	if o.capped then
		text ..= string.format(
			" Plafond de %s atteint : au-delà, rien n’est récupéré.",
			Model.duration(o.capMinutes)
		)
	end
	return text
end

-- Lignes { label, value } + 7 derniers jours normalises pour un mini-graphique (0..1).
function Model.menu(view)
	local m = view.Menu or {}
	local lines = {
		{ "Visiteurs actuels", Model.number(m.VisitorsNow or 0) },
		{ "Visiteurs aujourd’hui", Model.number(m.VisitorsToday or 0) },
		{ "Revenus du jour", Model.number(m.RevenueToday or 0) .. " pièces" },
		{ "Satisfaction", string.format("%d / 100", math.floor((m.Satisfaction or 0) + 0.5)) },
		{ "Habitat le plus populaire", m.MostPopular and Model.speciesName(m.MostPopular) or "—" },
		{ "7 jours : revenus", Model.number(m.Week and m.Week.Revenue or 0) .. " pièces" },
		{ "30 jours : revenus", Model.number(m.Month and m.Month.Revenue or 0) .. " pièces" },
		{ "Accessibilité des allées", Model.percent(view.Accessibility or 0) },
		{ "Propreté", Model.percent(view.Clean or 0) },
	}
	local bars, top = {}, 0
	for _, d in ipairs(m.Series7 or {}) do
		top = math.max(top, d.Revenue or 0)
	end
	for _, d in ipairs(m.Series7 or {}) do
		table.insert(bars, top > 0 and (d.Revenue or 0) / top or 0)
	end
	return {
		Lines = lines,
		Bars = bars,
		Cash = math.floor(m.Cash or 0),
		CanCollect = (m.Cash or 0) >= 1,
		ReturnMessage = Model.returnMessage(view),
		Chest = view.Chest or 0,
		ChestNextCost = view.ChestNextCost,
		ChestLocked = view.ChestLocked == true,
		ChestIsland = view.ChestIsland,
		OfflineCap = view.OfflineCapMinutes or 240,
		Ticket = view.Ticket or 0,
		Name = (view.Name and view.Name ~= "") and view.Name or "Mon zoo",
		CleanCost = view.CleanCost or 0,
		CanClean = (view.Clean or 1) < 0.95,
	}
end

-- ONGLET HABITATS ----------------------------------------------------------------------------------------

local speciesOrder = {}
for i, sp in ipairs(ZooData.Species) do
	speciesOrder[sp.Id] = i
end

-- Les 9 niveaux d'un habitat, du niveau 9 au niveau 1 (affichage « Lv 9 -> Lv 1 »), niveau atteint marque.
-- Chaque entree : { Level, Slot, Text, Reached (niveau <= actuel), Current (niveau actuel), Next (prochain niveau) }.
function Model.perkLevels(speciesId, level)
	local list = HabitatPerks.levels(speciesId)
	if not list then
		return {}
	end
	level = type(level) == "number" and level == level and math.floor(level) or 1
	local out = {}
	for l = #list, 1, -1 do
		table.insert(out, {
			Level = l,
			Label = "Niv. " .. l,
			Slot = list[l].Slot,
			Text = list[l].Text,
			Reached = l <= level,
			Current = l == level,
			Next = l == level + 1,
		})
	end
	return out
end

-- Une ligne par habitat debloque, dans l'ordre du catalogue.
function Model.habitats(view, coins)
	local rows = {}
	for id, h in pairs(view.Habitats or {}) do
		local sp = ZooData.SpeciesById[id]
		if sp then
			local preview = h.Preview
			local nextCost = h.PrixAmelioration
			local row = {
				Id = id,
				Name = sp.Name,
				Group = ZooData.Groups[sp.Group] or sp.Group,
				Level = h.Niveau,
				LevelName = h.NiveauNom,
				Income = h.Revenus,
				RarityBonus = h.BonusRarete,
				Capacity = h.Capacite,
				Attract = h.Attractivite,
				Reachable = h.Reachable == true,
				Placed = h.Placed == true,
				NextCost = nextCost,
				CanUpgrade = nextCost ~= nil and type(coins) == "number" and coins >= nextCost,
				Decor = #(h.Decorations or {}),
				Order = speciesOrder[id],
				Style = h.Style or "safari",
				StyleName = Model.styleName(h.Style or "safari"),
				NextStyle = Model.nextStyle(h.Styles, h.Style or "safari"),
				Perks = Model.perkLevels(id, h.Niveau),
				NextPerk = h.Perk and h.Perk.Text or nil,
				IncomeWithPerks = h.RevenusAvecPerks,
			}
			row.Summary = string.format(
				"niv. %d (%s) +%s/min bonus rareté %s capacité %d",
				row.Level,
				row.LevelName or "?",
				Model.number(row.Income),
				Model.percent(row.RarityBonus),
				row.Capacity
			)
			if preview and nextCost then
				row.Upgrade = string.format(
					"Niv. %d : revenu de %s à %s, bonus de %s à %s, capacité de %d à %d", -- pas de « → » : absent de la police
					row.Level + 1,
					Model.number(preview.Before.Revenus),
					Model.number(preview.After.Revenus),
					Model.percent(preview.Before.BonusRarete),
					Model.percent(preview.After.BonusRarete),
					preview.Before.Capacite,
					preview.After.Capacite
				)
			end
			-- Sans CONSTRUIRE (ZOO_TABS_ADVANCED faux), aucun conseil de pose ou d'allee : le joueur ne peut pas agir.
			local build = Launch.on("ZOO_TABS_ADVANCED")
			if not row.Placed then
				row.Warning = build and "Habitat pas encore posé : les visiteurs ne le voient pas."
					or "Zoo plein : cet habitat n’est pas encore posé."
			elseif not row.Reachable then
				row.Warning = build and "Habitat isolé : relie-le à l’entrée par une allée."
					or "Habitat isolé : les visiteurs ne le voient pas encore."
			end
			table.insert(rows, row)
		end
	end
	table.sort(rows, function(a, b)
		return (a.Order or 0) < (b.Order or 0)
	end)
	return rows
end

-- Etats d'une ligne de niveau (ecran « Habitat des X ») : actuel > atteint > suivant > futur.
Model.PERK_STATES = { "current", "reached", "next", "locked" }

local function perkState(row)
	if row.Current then
		return "current"
	elseif row.Reached then
		return "reached"
	elseif row.Next then
		return "next"
	end
	return "locked"
end

-- « Habitat des buffles » : pluriel de l'espece (HabitatPerks.nameForms), premiere lettre ASCII en majuscule.
function Model.habitatTitle(speciesId)
	local forms = HabitatPerks.nameForms(speciesId)
	local plural = forms and forms.Plural or Model.speciesName(speciesId)
	return "Habitat des " .. (string.upper(string.sub(plural, 1, 1)) .. string.sub(plural, 2))
end

-- Revenu en pieces/min : un chiffre apres la virgule seulement s'il n'est pas entier.
local function money(v)
	if type(v) ~= "number" or v ~= v then
		return "0"
	end
	if v == math.floor(v) then
		return Model.number(v)
	end
	return (string.format("%.1f", v):gsub("%.", ","))
end

-- Ecran « Habitat des <espece> » : titre, niveau « Lv n / 9 », revenu avec le bonus billets, bouton d'amelioration
-- (texte, cout, activation : confort seulement, le serveur revalide) et les 9 lignes Lv 9 -> Lv 1 avec leur etat.
function Model.habitatDetail(view, speciesId, coins)
	local h = view and view.Habitats and view.Habitats[speciesId]
	if not h then
		return nil
	end
	local levels = HabitatPerks.levels(speciesId)
	local maxLevel = levels and #levels or 9
	local level = type(h.Niveau) == "number" and h.Niveau == h.Niveau and math.floor(h.Niveau) or 1
	level = math.max(1, math.min(maxLevel, level))
	local cost = level < maxLevel and h.PrixAmelioration or nil
	local balance = type(coins) == "number" and coins or 0
	local canUpgrade = cost ~= nil and balance >= cost
	local base = type(h.Revenus) == "number" and h.Revenus or 0
	local withPerks = type(h.RevenusAvecPerks) == "number" and h.RevenusAvecPerks or base
	local detail = {
		Id = speciesId,
		Name = Model.speciesName(speciesId),
		Title = Model.habitatTitle(speciesId),
		Level = level,
		MaxLevel = maxLevel,
		LevelText = string.format("Niv. %d/%d", level, maxLevel),
		Maxed = level >= maxLevel,
		Income = base,
		IncomeWithPerks = withPerks,
		BonusIncome = math.max(0, withPerks - base),
		NextCost = cost,
		CanUpgrade = canUpgrade,
		Missing = (cost ~= nil and not canUpgrade) and (cost - balance) or 0,
		Rows = {},
	}
	detail.IncomeText = string.format("Revenu : %s pièces/min", money(withPerks))
	if detail.BonusIncome > 0 then
		detail.IncomeText ..= string.format(" (dont billets +%s)", money(detail.BonusIncome))
	end
	if cost then
		detail.UpgradeText = "AMÉLIORER : " .. Model.number(cost)
	end
	-- jeton d'amelioration (P3) : propose seulement si le serveur dit qu'un jeton de l'ile peut monter cet habitat
	local tokenMax = view.Tokens and view.Tokens.MaxLevel or 4
	detail.TokenOk = h.TokenOk == true and level < tokenMax
	if detail.TokenOk then
		detail.TokenText = string.format("Utiliser un jeton (niveau %d)", level + 1)
	end
	for _, row in ipairs(Model.perkLevels(speciesId, level)) do
		row.State = perkState(row)
		row.Locked = row.State == "locked"
		if row.State == "next" and cost then
			row.Cost = cost
			row.ButtonText = detail.UpgradeText
			row.ButtonEnabled = canUpgrade
		end
		table.insert(detail.Rows, row)
	end
	return detail
end

-- Bandeau des jetons d'amelioration (P3) en tete du zoo : nil sans jeton ; sinon { Total, Text }.
function Model.tokenBand(view)
	local t = view and view.Tokens
	local n = t and type(t.Total) == "number" and t.Total == t.Total and math.floor(t.Total) or 0
	if n <= 0 then
		return nil
	end
	return {
		Total = n,
		Text = string.format(
			"%d jeton%s d’amélioration (jusqu’au niveau %d)",
			n,
			n > 1 and "s" or "",
			t.MaxLevel or 4
		),
	}
end

-- Objectif de niveau d'ile lie a un habitat (IMPL-HABITATS-NIVEAUX) : texte court pour la fiche de l'habitat, ou nil.
-- objectives = objectifs du niveau courant envoyes par le serveur (progress.Level.Objectives) ; seuls les objectifs non
-- valides comptent. Priorite : « habitat de CETTE espece au niveau N », puis « N ameliorations d'habitats de l'ile »
-- (seulement si l'espece est de l'ile : islandOf(speciesId) == island, island optionnel). Pur : l'interface l'affiche.
function Model.habitatGoal(objectives, speciesId, island, islandOf)
	local g = Model.habitatGoalInfo(objectives, speciesId, island, islandOf)
	return g and g.Long or nil
end

-- Meme choix que habitatGoal, en donnees : { Kind, Text (court, bandeau « Objectif : … »), Long (texte d'origine),
-- Have, Target } ou nil. Sert au bandeau d'objectif de l'ecran d'habitat (barre n/N).
function Model.habitatGoalInfo(objectives, speciesId, island, islandOf)
	if type(objectives) ~= "table" or type(speciesId) ~= "string" then
		return nil
	end
	local upgrades
	for _, o in ipairs(objectives) do
		if type(o) == "table" and not o.Done then
			if o.Kind == "HabitatLevel" and o.Species == speciesId then
				local target = tonumber(o.Target) or 0
				local have = math.min(tonumber(o.Have) or 0, target)
				return {
					Kind = "HabitatLevel",
					Text = string.format("Objectif : niveau %d", target),
					Long = string.format("Objectif de l’île : niveau %d (%d/%d)", target, have, target),
					Have = have,
					Target = target,
				}
			elseif o.Kind == "HabitatUpgrades" and upgrades == nil then
				upgrades = o
			end
		end
	end
	local sameIsland = island == nil or type(islandOf) ~= "function" or islandOf(speciesId) == island
	if upgrades and sameIsland then
		local target = tonumber(upgrades.Target) or 0
		local have = math.min(tonumber(upgrades.Have) or 0, target)
		return {
			Kind = "HabitatUpgrades",
			Text = "Objectif : améliorations d’habitats",
			Long = string.format("Objectif de l’île : %d/%d améliorations d’habitats", have, target),
			Have = have,
			Target = target,
		}
	end
	return nil
end

-- Decorations d'un habitat : liste actuelle (avec index pour retirer) et decorations possedees posables.
function Model.habitatDecor(view, speciesId)
	local h = view.Habitats and view.Habitats[speciesId]
	if not h then
		return nil
	end
	local current, available = {}, {}
	for i, id in ipairs(h.Decorations or {}) do
		table.insert(current, { Index = i, Id = id, Name = Model.itemName(id) })
	end
	for _, d in ipairs(ZooData.Decorations) do
		if d.Kind == "habitat" and (view.Inventory and view.Inventory[d.Id] or 0) > 0 then
			table.insert(available, { Id = d.Id, Name = d.Name, Owned = view.Inventory[d.Id], Style = d.Style })
		end
	end
	return {
		Name = Model.speciesName(speciesId),
		Current = current,
		Available = available,
		Full = #current >= ZooData.MaxDecorPerHabitat,
	}
end

-- ONGLET CONSTRUIRE --------------------------------------------------------------------------------------

local function footprintOf(item)
	if item.id == "pen" then
		return 3, 3
	end
	local d = ZooData.DecorationById[item.id]
	local w, h = 1, 1
	if d and d.Size then
		w, h = d.Size[1], d.Size[2]
	end
	if (item.r or 0) % 2 == 1 then
		return h, w
	end
	return w, h
end

local KIND_COLOR = {
	pen = { 90, 150, 80 },
	path = { 200, 185, 150 },
	gate = { 220, 180, 60 },
	shop = { 200, 110, 70 },
	service = { 90, 140, 200 },
	zoo = { 170, 120, 190 },
}

-- Rectangles de la carte : { uid, id, x, z, w, h, color, label, fixed }.
function Model.mapRects(view)
	local rects = {}
	for _, item in ipairs(view.Layout and view.Layout.Items or {}) do
		local w, h = footprintOf(item)
		local d = ZooData.DecorationById[item.id]
		local kind = item.id == "pen" and "pen" or (d and d.Kind or "zoo")
		table.insert(rects, {
			uid = item.uid,
			id = item.id,
			x = item.x,
			z = item.z,
			w = w,
			h = h,
			r = item.r or 0,
			species = item.species,
			color = KIND_COLOR[kind] or KIND_COLOR.zoo,
			label = item.id == "pen" and Model.speciesName(item.species) or (d and d.Name) or item.id,
			fixed = kind == "gate",
			kind = kind,
		})
	end
	return rects
end

-- Curseur de pose : deplacement d'une case, borne a la grille.
function Model.moveCursor(cursor, dx, dz, size)
	local x = math.max(0, math.min((size or 20) - 1, (cursor.x or 0) + dx))
	local z = math.max(0, math.min((size or 20) - 1, (cursor.z or 0) + dz))
	return { x = x, z = z }
end

-- Objets de zoo possedes et posables (hors decorations d'habitat).
function Model.placeable(view)
	local out = {}
	for _, d in ipairs(ZooData.Decorations) do
		local owned = view.Inventory and view.Inventory[d.Id] or 0
		if d.Kind ~= "habitat" and (owned > 0 or d.Unlimited) and d.Kind ~= "gate" then
			table.insert(out, {
				Id = d.Id,
				Name = d.Name,
				Owned = d.Unlimited and math.huge or owned,
				Unlimited = d.Unlimited == true,
				W = d.Size and d.Size[1] or 1,
				H = d.Size and d.Size[2] or 1,
			})
		end
	end
	return out
end

-- Entrees possedees pouvant remplacer l'entree actuelle (hors entree deja posee).
function Model.gates(view, currentGateId)
	local out = {}
	for _, d in ipairs(ZooData.Decorations) do
		if
			d.Kind == "gate"
			and d.Id ~= currentGateId
			and (d.Unlimited or (view.Inventory and view.Inventory[d.Id] or 0) > 0)
		then
			table.insert(out, { Id = d.Id, Name = d.Name })
		end
	end
	return out
end

-- Enclos debloques non poses (a poser automatiquement).
function Model.unplaced(view)
	local out = {}
	for id, h in pairs(view.Habitats or {}) do
		if not h.Placed then
			table.insert(out, id)
		end
	end
	table.sort(out, function(a, b)
		return (speciesOrder[a] or 0) < (speciesOrder[b] or 0)
	end)
	return out
end

-- ONGLET BOUTIQUE ----------------------------------------------------------------------------------------

-- Lignes de la boutique : objets en pieces ; les objets Robux sont signales et non achetables (aucun produit n'existe encore).
function Model.shop(view, coins)
	local rows = {}
	for _, d in ipairs(ZooData.Decorations) do
		if not d.Unlimited then
			local owned = view.Inventory and view.Inventory[d.Id] or 0
			local row = {
				Id = d.Id,
				Name = d.Name,
				Kind = d.Kind,
				Style = d.Style,
				Owned = owned,
				Robux = d.Robux == true,
				Price = d.Price,
			}
			if d.Robux then
				row.Label = "R$ : bientôt"
				row.CanBuy = false
			elseif d.Price > 0 then
				row.Label = Model.number(d.Price) .. " pièces"
				row.CanBuy = type(coins) == "number" and coins >= d.Price
			else
				row.Label = "non vendu"
				row.CanBuy = false
			end
			table.insert(rows, row)
		end
	end
	return rows
end

-- ONGLET CALENDRIER ------------------------------------------------------------------------------------

-- Une ligne par jour : action possible (claim / buy / none), libelle de bouton, activation.
function Model.calendar(view, coins)
	local cal = view.Calendar or { Entries = {} }
	local rows = {}
	for _, e in ipairs(cal.Entries) do
		local row =
			{ Day = e.Day, Theme = e.Theme, Name = e.Name, Item = e.Item, Owned = e.Owned, Today = e.Day == cal.Today }
		if e.Done then
			row.Action, row.Button, row.Enabled = "none", "OBTENU", false
		elseif not e.Unlocked then
			row.Action, row.Button, row.Enabled = "none", "JOUR " .. e.Day, false
		elseif e.Free then
			row.Action, row.Button, row.Enabled = "calendarClaim", "GRATUIT", true
		elseif e.Locked then
			-- offre Robux masquee (ZooData.CalendarRobuxSale = false) : aucun prix, aucune invite d'achat
			row.Action, row.Button, row.Enabled = "none", "BIENTÔT", false
		elseif e.Robux then
			row.Action, row.Button, row.Enabled = "none", "R$", false
			row.Note = "Offre en Robux : pas encore disponible"
		else
			row.Action, row.Button = "calendarBuy", Model.number(e.Price) .. " pièces"
			row.Enabled = type(coins) == "number" and coins >= e.Price
		end
		-- Recompense gratuite en pieces : garantie chaque jour ouvert. Jour a decoration gratuite : elle part avec le bouton
		-- principal ; sinon bouton separe (l'achat en pieces / Robux reste une offre facultative a cote, jamais a sa place).
		row.RewardCoins = e.RewardCoins or e.Reward or 0
		row.RewardDone = e.RewardDone == true
		if e.Unlocked and not e.RewardDone and not (e.Free and not e.Done) then
			row.RewardAction = "calendarReward"
			row.RewardButton = "+" .. Model.number(row.RewardCoins) .. " pièces"
		end
		if e.Unlocked and e.Free and not e.Done and not e.RewardDone then
			row.Button = "GRATUIT +" .. Model.number(row.RewardCoins)
		end
		table.insert(rows, row)
	end
	return { Cycle = cal.Cycle, Today = cal.Today, DaysLeft = cal.DaysLeft, Rows = rows }
end

-- ENCLOS CLIQUABLES (D1) : ce que fait la prochaine amelioration (ligne « next » de habitatDetail), en une phrase.
function Model.nextPerkText(detail)
	if type(detail) ~= "table" then
		return ""
	end
	for _, row in ipairs(detail.Rows or {}) do
		if row.State == "next" then
			return string.format("Prochaine amélioration (niv. %d) : %s", row.Level, tostring(row.Text or ""))
		end
	end
	return "Tous les avantages de cet habitat sont débloqués."
end

-- D2c : pastilles des variantes POSSEDEES de l'espece (ordre de l'enclos), « NOUVEAU » sur celles pas encore vues
-- (fresh = liste ou ensemble d'ids). Jamais une variante non possedee. Espece possedee sans variante listee : la base.
function Model.variantChips(owned, species, fresh)
	local isFresh = {}
	for k, v in pairs(type(fresh) == "table" and fresh or {}) do
		if type(k) == "number" and type(v) == "string" then
			isFresh[v] = true
		elseif type(k) == "string" and v == true then
			isFresh[k] = true
		end
	end
	local ids = Variants.herdOrder(owned, species)
	if #ids == 0 and Variants.List[species] then
		ids = { Variants.baseId(species) }
	end
	local out = {}
	for _, id in ipairs(ids) do
		local v = Variants.get(id)
		if v then
			table.insert(out, { Id = id, Name = v.Name, Rarity = v.Rarity, New = isFresh[id] == true })
		end
	end
	return out
end

return Model
