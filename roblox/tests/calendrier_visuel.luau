--!nocheck
-- Test PERMANENT de l'écran Calendrier visuel (retour Studio : « le calendrier n'est pas du tout visuel, il faudrait les œufs qu'on peut avoir »).
-- 1. Modèle pur (ReplicatedStorage/CalendarView) : cases et états, grand prix 3 / 7 jours, contenu des œufs (chances = règles existantes), tirage du jour 30,
--    compte à rebours, espèces d'événement et de saison (fenêtres, comment, chances), entrées invalides.
-- 2. Rendu (StarterPlayerScripts/CalendarUi) dans une interface FACTICE (pas Roblox) à deux largeurs (fenêtre bureau 532 px, petit téléphone 487 px),
--    avec et sans icônes publiées : 7 cases, état de chaque case, glyphes sûrs, texte 12 à 22 px, boutons >= 44 px, aucun chevauchement ni débordement,
--    réclamation seulement par l'action serveur calClaim (toucher la case du jour ou le gros bouton).
-- Ce test ne remplace pas un contrôle visuel dans Studio (polices, rendu réel des images). Forme : `return function(env) ... end`.
-- Style : pas de `+=`, pas de `continue`, état dans une table.
return function(env)
	local check, suite, fs, luau = env.check, env.suite, env.fs, env.luau
	local T = {}
	local function load(path, name, environment)
		return luau.load(fs.readFile("roblox/src/" .. path), { debugName = name, environment = environment })()
	end
	local function has(s, w)
		return type(s) == "string" and string.find(s, w, 1, true) ~= nil
	end
	local C3 = { Color3 = {
		fromRGB = function(r, g, b)
			return { R = r / 255, G = g / 255, B = b / 255 }
		end,
	} }
	local Config = load("ReplicatedStorage/Config.lua", "Config", C3)
	local Bestiary = load("ReplicatedStorage/Bestiary.lua", "Bestiary", C3)
	if #Bestiary.PETS >= #Config.PETS then
		Config.PETS = Bestiary.PETS -- comme dans le jeu : les 91 espèces, dont celles d'événement
	end
	Config.BESTIARY = Config.BESTIARY or Bestiary
	local U = load("ReplicatedStorage/UiStyle.lua", "UiStyle")
	local Rewards = load("ReplicatedStorage/Rewards.lua", "Rewards")
	local Calendar = load("ReplicatedStorage/Calendar.lua", "Calendar")
	local SD = load("ReplicatedStorage/SeasonData.lua", "SeasonData")
	local Agenda = load("ReplicatedStorage/Agenda.lua", "Agenda")
	local CV = load("ReplicatedStorage/CalendarView.lua", "CalendarView")
	local IK = load("ReplicatedStorage/IconKeys.lua", "IconKeys")
	local DDX = load("ReplicatedStorage/DailyDex.lua", "DailyDex") -- 2026-12-16 : carte du défi des espèces du jour
	local DAY = 86400
	T.now = 20801 * DAY + 10 * 3600 + 15 * 60 -- 14/12/2026 10:15 UTC (jour 20801)
	local modelKey = function(i)
		return IK.species(Config.BESTIARY, i)
	end
	local function states(s)
		return s .. string.rep("f", 30 - #s)
	end
	local function view(st, idx, extra)
		local v = { states = states(st), idx = idx, started = true, eligible = true, streak = 2, claimed = 2, canToday = string.find(st, "t", 1, true) ~= nil }
		for k, x in pairs(extra or {}) do
			v[k] = x
		end
		return v
	end
	local dex = { ["1"] = { n = 1, b = 1 }, ["2"] = { n = 3, b = 1 }, ["10"] = { n = 1, b = 1 } } -- Poussin, Hamster, Lion découverts
	local function model(cal, o)
		local base = { Agenda = Agenda, Rewards = Rewards, Calendar = Calendar, now = T.now, dex = dex, income = 20, fmt = Config.fmt, modelKey = modelKey }
		for k, x in pairs(o or {}) do
			base[k] = x
		end
		return CV.model(Config, cal, base)
	end

	---------------------------------------------------------------- 1. Modèle pur
	suite("Calendrier visuel (1) : cases, états, compte à rebours")
	T.cal = view("ccmt", 4)
	T.m = model(T.cal)
	check(
		"modèle construit : 7 cases J1..J7, semaine 1/5, jour 4/30",
		T.m ~= nil and #T.m.cells == 7 and T.m.cells[1].dayText == "J1" and T.m.cells[7].dayText == "J7" and T.m.week == 1 and T.m.weeks == 5 and T.m.idx == 4 and T.m.total == 30
	)
	T.want = { "claimed", "claimed", "missed", "today", "future", "future", "future" }
	check(
		"état de chaque case : réclamé, réclamé, manqué, aujourd'hui, à venir x3",
		(function()
			for i, w in ipairs(T.want) do
				if T.m.cells[i].state ~= w then
					return false
				end
			end
			return true
		end)()
	)
	check(
		"pastilles d'état : « ✓ Pris », « Manqué », « Prendre », « Demain », « Dans 2 j », « Dans 3 j »",
		T.m.cells[1].chip == "✓ Pris"
			and T.m.cells[3].chip == "Manqué"
			and T.m.cells[4].chip == "Prendre"
			and T.m.cells[5].chip == "Demain"
			and T.m.cells[6].chip == "Dans 2 j"
			and T.m.cells[7].chip == "Dans 3 j"
	)
	check(
		"cases à œuf : œuf de la rareté de Config.CALENDAR (J1 Commun, J3 Légendaire, J7 Épique) et icône oeuf_rN",
		T.m.cells[1].eggTier == 1 and T.m.cells[3].eggTier == 5 and T.m.cells[7].eggTier == 3 and T.m.cells[3].iconKey == "oeuf_r5" and T.m.cells[3].label == "Légend."
	)
	check("jour 3 (Légendaire) et jour 7 marqués « grand prix », jour 4 non", T.m.cells[3].prize and T.m.cells[7].prize and not T.m.cells[4].prize and T.m.cells[3].legendary)
	check(
		"case de pièces : montant estimé avec le revenu (max(plancher, revenu x 60 x minutes)) ; le serveur recalcule",
		(function()
			local c = T.m.cells[2]
			local want = math.floor(math.max(Config.CALENDAR.coinFloor, 20 * 60 * Config.CALENDAR.rewards[2].c))
			return c.kind == "coins" and c.label == Config.fmt(want)
		end)()
	)
	check(
		"libellés courts <= 8 caractères, pastilles <= 9 (cases de 66 px sur petit téléphone)",
		(function()
			for wk = 1, 5 do
				local mm = model(T.cal, { week = wk })
				for _, c in ipairs(mm.cells) do
					if U.len(c.label) > 8 or U.len(c.chip) > 9 then
						return false
					end
				end
			end
			return true
		end)()
	)
	check(
		"compte à rebours : 10:15 UTC -> nouveau jour dans 13 h 45 min (minuit UTC, comme le serveur)",
		CV.secondsToNextDay(T.now) == 13 * 3600 + 45 * 60 and T.m.countdown == "Nouveau jour dans 13 h 45 min" and CV.secondsToNextDay(nil) == 0
	)
	check(
		"bouton de réclamation : seulement si le serveur dit canToday et qu'un jour « t » existe",
		T.m.canClaim and T.m.todayIdx == 4 and not model(view("cccc", 4)).canClaim and not model(view("ccmt", 4, { canToday = false })).canClaim
	)
	check(
		"semaine 2 : jours 8 à 14 ; semaine 5 : jours 29 et 30",
		model(view(string.rep("c", 9) .. "t", 10)).week == 2 and model(view(string.rep("c", 9) .. "t", 10)).cells[1].d == 8 and #model(T.cal, { week = 5 }).cells == 2
	)

	suite("Calendrier visuel (2) : œufs, pets possibles, chances (règles existantes)")
	T.det = model(T.cal, { sel = 3 }).detail
	check(
		"détail du jour 3 : titre « Jour 3 · manqué », pastilles œuf Légendaire + pièces (retours 6 : la plume est devenue 5 min de revenu)",
		T.det.title == "Jour 3 · manqué" and T.det.chips[1].kind == "egg" and T.det.chips[1].tier == 5 and T.det.chips[1].text == "Œuf Légendaire" and T.det.chips[2].kind == "coins" and #T.det.chips == 2
	)
	T.egg = T.det.egg
	check(
		"contenu de l'œuf Légendaire : toutes les espèces Légendaire tirables (" .. tostring(T.egg and T.egg.total) .. "), 6 vignettes au plus + « +N »",
		T.egg ~= nil and T.egg.total == #Config.speciesPool(5) and #T.egg.pets == math.min(6, T.egg.total) and T.egg.more == T.egg.total - #T.egg.pets
	)
	T.up = Config.eggUpShare(5, Config.effectiveUp(5, Config.UPGRADE.base, Config.dexTopTier(dex)))
	check(
		"chances : chaque espèce = (100 % - part améliorée) / n, part améliorée = celle de la boutique (eggUpShare + effectiveUp)",
		(function()
			local e = CV.eggContent(Config, 5, { dex = dex })
			local each = (100 - e.upPct) / e.total
			for _, p in ipairs(e.pets) do
				if math.abs(p.pct - each) > 1e-9 then
					return false
				end
			end
			return e.upPct == (e.upTier and T.up or 0) and e.total == #Config.speciesPool(5)
		end)()
	)
	check(
		"espèce découverte = vrai nom ; non découverte = « ??? » (silhouette), même icône d'espèce",
		(function()
			local e = CV.eggContent(Config, 5, { dex = dex, modelKey = modelKey })
			local seenKnown, seenUnknown = false, false
			for _, p in ipairs(e.pets) do
				if p.idx == 10 then
					seenKnown = p.known and p.name == "Lion" and p.iconKey == modelKey(10)
				elseif not p.known then
					seenUnknown = p.name == "???" and p.iconKey == modelKey(p.idx)
				end
			end
			return seenKnown and seenUnknown and e.pets[1].known -- découvertes d'abord
		end)()
	)
	check(
		"espèce vedette de la semaine : poids x" .. tostring(Config.WEEKLY_ROTATION_MULT) .. " (Rewards.featuredPick), marquée « (vedette) »",
		(function()
			local rot = { featured = "Lion" }
			local e = CV.eggContent(Config, 5, { dex = dex, rot = rot })
			local n = #Config.speciesPool(5)
			local M = Config.WEEKLY_ROTATION_MULT
			local lion = nil
			for _, p in ipairs(e.pets) do
				if p.idx == 10 then
					lion = p
				end
			end
			return lion ~= nil and lion.featured and math.abs(lion.pct - (100 - e.upPct) * M / (n + M - 1)) < 1e-9 and has(lion.pctText, "(vedette)") and e.pets[1].idx == 10
		end)()
	)
	check(
		"part améliorée affichée seulement quand elle existe (« Et 5 % de chance d'un pet ... »)",
		(function()
			local e1 = CV.eggContent(Config, 1, { dex = { ["1"] = {}, ["4"] = {}, ["7"] = {}, ["10"] = {}, ["13"] = {} } })
			local e0 = CV.eggContent(Config, 1, { dex = {} })
			return (e1.upPct == 0 or has(e1.upText, "de chance d'un pet")) and (e0.upPct == 0) == (e0.upText == nil)
		end)()
	)
	T.d30 = model(view(string.rep("c", 29) .. "t", 30)).detail
	check(
		"jour 30 : tirage affiché avec la table EFFECTIVE de Calendar.drawTable (somme 100 %)",
		(function()
			local s, tbl = 0, Calendar.drawTable(Config)
			for i, e in ipairs(T.d30.draw or {}) do
				s = s + e.pct
				if e.tier ~= tbl[i].tier or e.pct ~= tbl[i].pct or e.iconKey ~= "oeuf_r" .. e.tier then
					return false
				end
			end
			return #T.d30.draw == #tbl and s == 100
		end)()
	)
	check(
		"pourcentages en français : 33 %, 8,5 %, 0,2 %, 0,00025 %",
		CV.pct(33.3) == "33 %" and CV.pct(8.5) == "8,5 %" and CV.pct(0.2) == "0,2 %" and CV.pct(0.00025) == "0,00025 %" and CV.pct(nil) == "0 %"
	)

	suite("Calendrier visuel (3) : grand prix à 3 / 7 jours, objectif du jour 30")
	T.p1 = model(view("t", 1)).prize
	check(
		"jour 1 : grand prix = œuf Légendaire du jour 3, « dans 2 j »",
		T.p1 ~= nil and T.p1.d == 3 and T.p1.eggTier == 5 and T.p1.when == "dans 2 j" and T.p1.headline == "Œuf Légendaire" and T.p1.egg ~= nil
	)
	T.p3 = model(view("cct", 3)).prize
	check("jour 3 non réclamé : grand prix « aujourd'hui »", T.p3.d == 3 and T.p3.inDays == 0 and T.p3.when == "aujourd'hui")
	T.p4 = model(view("cccc", 4)).prize
	check("jour 3 réclamé : grand prix suivant = jour 7 (œuf Épique + cosmétique), « dans 3 j »", T.p4.d == 7 and T.p4.eggTier == 3 and T.p4.when == "dans 3 j" and (function()
		for _, c in ipairs(T.p4.chips) do
			if c.kind == "cosm" and c.text == Config.CALENDAR.cosmetics.ribbon.name then
				return true
			end
		end
		return false
	end)())
	check("jour 3 MANQUÉ : il reste le grand prix, « à rattraper », tant qu'il n'est pas réclamé", model(view("ccm", 4)).prize.d == 3 and model(view("ccm", 4)).prize.when == "à rattraper")
	check(
		"objectif du jour 30 affiché tant que le grand prix n'est pas le jour 30 (probabilités du tirage)",
		T.p1 and model(view("t", 1)).finale ~= nil and has(model(view("t", 1)).finale.text, CV.drawLine(Config, Calendar))
	)
	check("tout réclamé : aucun grand prix", CV.nextPrize(Config, view(string.rep("c", 30), 30)) == nil)
	check(
		"aucune récompense nouvelle : chaque grand prix est un palier existant (milestones / jour du Légendaire)",
		(function()
			for d = 1, 30 do
				if CV.isPrize(Config, d) then
					local ok = d == Config.CALENDAR.legendaryDay
					for _, x in ipairs(Config.CALENDAR.milestones) do
						if x == d then
							ok = true
						end
					end
					if not ok then
						return false
					end
				end
			end
			return true
		end)()
	)

	suite("Calendrier visuel (4) : espèces d'événement et de saison")
	T.ev = CV.events(Config, { Rewards = Rewards, SeasonData = SD, Agenda = Agenda, now = T.now, dex = dex, modelKey = modelKey })
	local function find(id)
		for _, e in ipairs(T.ev) do
			if e.id == id then
				return e
			end
		end
		return nil
	end
	check("une fenêtre par événement limité (" .. #Config.EVENTS_CAL .. ") + la saison en cours", #T.ev >= #Config.EVENTS_CAL and find("xmas") ~= nil and find("saison1") ~= nil)
	T.x = find("xmas")
	check("Noël au Couvoir : du 16/12 au 25/12, « Dans 1 j ... » le 14/12 à 10:15", T.x.dates == "Du 16/12 au 25/12" and not T.x.active and has(T.x.status, "Dans 1 j"))
	check(
		"Noël : l'espèce de l'événement (Config.EVENTS_CAL.species) avec sa rareté et « comment » (plumes, plafond, chance 1 sur n)",
		(function()
			local s = T.x.species[1]
			local P = Config.PLUMES
			return s.idx == 73
				and s.exclusive
				and s.name == "???"
				and s.tierName == Config.TIERS[9].name
				and has(s.how, P.exclusiveCost .. " plumes d'événement")
				and has(s.how, "(" .. P.maxExclusivePerEvent .. " max)")
		end)()
	)
	check(
		"saison 1 en cours (début " .. tostring(SD.SEASON.start) .. ") : Corbeau couronné, actif, en tête de liste",
		T.ev[1].active and find("saison1").active and find("saison1").species[1].idx == 74
	)
	check(
		"Divin d'événement (printemps : n° 75, exclusif depuis le 2026-12-16) : « seulement pendant l'événement », part STANDARD de sa rareté, 1 espèce sur n (fenêtre ouverte)",
		(function()
			local s = find("spring").species[1]
			return s.idx == 75 and s.exclusive and has(s.how, "Seulement pendant l'événement") and has(s.how, CV.pct(Config.ODDS.STANDARD[10])) and has(s.how, "1 espèce sur " .. #Config.speciesPool(10, { spring = true }))
				and #Config.speciesPool(10, { spring = true }) == #Config.speciesPool(10) + 1 and not has(s.how, "toute l'année")
		end)()
	)
	check(
		"espèce découverte : vrai nom",
		(function()
			local e = CV.events(Config, { Rewards = Rewards, SeasonData = SD, Agenda = Agenda, now = T.now, dex = { ["73"] = {} }, modelKey = modelKey })
			for _, w in ipairs(e) do
				if w.id == "xmas" then
					return w.species[1].known and w.species[1].name == Config.PETS[73].name
				end
			end
			return false
		end)()
	)
	check(
		"pendant Noël (20/12) : fenêtre active, « En cours · encore ... »",
		(function()
			local e = CV.events(Config, { Rewards = Rewards, SeasonData = SD, Agenda = Agenda, now = 20807 * DAY + 3600, dex = {}, modelKey = modelKey })
			for _, w in ipairs(e) do
				if w.id == "xmas" then
					return w.active and has(w.status, "En cours · encore")
				end
			end
			return false
		end)()
	)
	check(
		"entrées invalides : modèle nil, liste vide, sans erreur",
		CV.model(nil, T.cal, {}) == nil
			and CV.model(Config, nil, { Agenda = Agenda }) == nil
			and CV.model(Config, T.cal, {}) == nil
			and #CV.events(Config, {}) == 0
			and CV.eggContent(Config, nil) == nil
			and #CV.chips(Config, 99) == 0
	)

	---------------------------------------------------------------- 2. Rendu dans une interface factice
	-- Objets d'interface factices : propriétés, enfants, attributs, signal Activated. UDim2 = { xs, xo, ys, yo }.
	local function udim2(xs, xo, ys, yo)
		return { xs = xs or 0, xo = xo or 0, ys = ys or 0, yo = yo or 0 }
	end
	local enumMeta = {
		__index = function(t, k)
			local sub = setmetatable({}, {
				__index = function(_, k2)
					return k .. "." .. k2
				end,
			})
			rawset(t, k, sub)
			return sub
		end,
	}
	local E = {
		UDim2 = {
			new = udim2,
			fromOffset = function(x, y)
				return udim2(0, x, 0, y)
			end,
			fromScale = function(x, y)
				return udim2(x, 0, y, 0)
			end,
		},
		UDim = {
			new = function(s, o)
				return { s = s, o = o }
			end,
		},
		Vector2 = {
			new = function(x, y)
				return { X = x, Y = y }
			end,
		},
		Color3 = {
			new = function(r, g, b)
				return { R = r, G = g, B = b }
			end,
			fromRGB = function(r, g, b)
				return { R = r / 255, G = g / 255, B = b / 255 }
			end,
		},
		ColorSequence = {
			new = function(a, b)
				return { a, b }
			end,
		},
		Enum = setmetatable({}, enumMeta),
	}
	local CUI = load("StarterPlayerScripts/CalendarUi.lua", "CalendarUi", E)
	local function newObj(class, props, parent)
		local o = { ClassName = class, Name = class, children = {}, attrs = {} }
		function o:SetAttribute(k, v)
			self.attrs[k] = v
		end
		function o:GetAttribute(k)
			return self.attrs[k]
		end
		if class == "TextButton" then
			o.Activated = {
				Connect = function(_, fn)
					o.handlers = o.handlers or {}
					o.handlers[#o.handlers + 1] = fn
				end,
			}
		end
		for k, v in pairs(props) do
			o[k] = v
		end
		o.Parent = parent
		parent.children[#parent.children + 1] = o
		return o
	end
	local COL = U.palette(E.Color3)
	local function renderAt(width, cal, published, mo, daily)
		local root = { ClassName = "ScrollingFrame", Name = "Scroll", children = {} }
		local fired = { claim = {}, sel = {}, week = {} }
		local ctx = {
			parent = root,
			COL = COL,
			FONT = "Enum.Font.GothamBold",
			make = newObj,
			corner = function(o, r)
				newObj("UICorner", { CornerRadius = E.UDim.new(0, r or 12) }, o)
			end,
			text = function(parent, props)
				if props.BackgroundTransparency == nil then
					props.BackgroundTransparency = 1
				end
				return newObj("TextLabel", props, parent)
			end,
			pressFx = function() end,
			iconUrl = function(key)
				return (published and type(key) == "string") and ("rbxassetid://" .. #key) or nil
			end,
			tierColor = function(t)
				return (Config.TIERS[t] or Config.TIERS[1]).color
			end,
			pulse = function(s)
				s.Pulsing = true
			end,
			onClaim = function(d)
				fired.claim[#fired.claim + 1] = d
			end,
			onSelect = function(d)
				fired.sel[#fired.sel + 1] = d
			end,
			onWeek = function(w)
				fired.week[#fired.week + 1] = w
			end,
		}
		local m = mo or model(cal)
		local ev = CV.events(Config, { Rewards = Rewards, SeasonData = SD, Agenda = Agenda, now = T.now, dex = dex, modelKey = modelKey })
		local ok, res = pcall(CUI.render, ctx, m, ev, daily)
		return { ok = ok, err = not ok and tostring(res) or nil, out = ok and res or nil, root = root, fired = fired, width = width, model = m }
	end
	-- Rectangles absolus : enfants directs empilés verticalement (UIListLayout du panneau, écart 6 px) ; dessous, Position/Size/AnchorPoint résolus.
	local GUI = { Frame = true, TextLabel = true, TextButton = true, ImageLabel = true }
	local function layout(r)
		local rects = {}
		local function walk(o, px, py, pw, ph)
			for _, c in ipairs(o.children) do
				if GUI[c.ClassName] then
					local s = c.Size or udim2(0, 0, 0, 0)
					local p = c.Position or udim2(0, 0, 0, 0)
					local w, h = s.xs * pw + s.xo, s.ys * ph + s.yo
					local ax, ay = c.AnchorPoint and c.AnchorPoint.X or 0, c.AnchorPoint and c.AnchorPoint.Y or 0
					local x, y = px + p.xs * pw + p.xo - ax * w, py + p.ys * ph + p.yo - ay * h
					rects[c] = { x = x, y = y, w = w, h = h, parent = o }
					walk(c, x, y, w, h)
				end
			end
		end
		local y = 0
		for _, c in ipairs(r.root.children) do
			if GUI[c.ClassName] then
				local s = c.Size or udim2(0, 0, 0, 0)
				local w, h = s.xs * r.width + s.xo, s.yo
				rects[c] = { x = 0, y = y, w = w, h = h, parent = r.root, top = true }
				walk(c, 0, y, w, h)
				y = y + h + 6
			end
		end
		return rects, y
	end
	local function all(o, out)
		out = out or {}
		for _, c in ipairs(o.children) do
			out[#out + 1] = c
			all(c, out)
		end
		return out
	end
	local function deco(o)
		return string.sub(tostring(o.Name), 1, 4) == "Deco"
	end
	local function audit(r)
		local rects, total = layout(r)
		local res = { bad = {} }
		local function bad(msg)
			if #res.bad < 6 then
				res.bad[#res.bad + 1] = msg
			end
		end
		local list = all(r.root)
		res.days, res.maxText, res.minText, res.nText = {}, 0, 99, 0
		for _, o in ipairs(list) do
			if o.ClassName == "TextLabel" or o.ClassName == "TextButton" then
				res.nText = res.nText + 1
				local ts = o.TextSize or 0
				res.maxText = math.max(res.maxText, ts)
				if (o.Text or "") ~= "" then
					res.minText = math.min(res.minText, ts)
				end
				if U.badGlyph(o.Text or "") then
					bad("glyphe interdit : " .. tostring(o.Name) .. " « " .. tostring(o.Text) .. " »")
				end
				if U.safeText(o.Text or "") ~= (o.Text or "") then
					bad("texte modifié par le filtre : " .. tostring(o.Text))
				end
				-- largeur estimée du texte (GothamBold ~ 0,58 em) : jamais coupé pour les étiquettes d'une ligne non tronquables à l'œil (cases, pastilles)
				local rc = rects[o]
				if rc and (o.Name == "Chip" or o.Name == "Label" or o.Name == "DayNum") then
					local est = U.len(o.Text or "") * ts * 0.58
					if est > rc.w - 2 then
						bad("texte trop large : « " .. tostring(o.Text) .. " » (" .. math.floor(est) .. " > " .. math.floor(rc.w) .. ")")
					end
				end
			end
			if o.ClassName == "TextButton" then
				local rc = rects[o]
				if not rc or rc.w < 44 or rc.h < 44 then
					bad("bouton < 44 px : " .. tostring(o.Name) .. (rc and (" " .. math.floor(rc.w) .. "x" .. math.floor(rc.h)) or ""))
				end
				if o.Name == "CalDay" then
					res.days[#res.days + 1] = o
				end
			end
			-- dans son parent (hors décor et hors racine)
			local rc = rects[o]
			if rc and not rc.top and not deco(o) and rects[rc.parent] then
				local pr = rects[rc.parent]
				if rc.x < pr.x - 0.5 or rc.y < pr.y - 0.5 or rc.x + rc.w > pr.x + pr.w + 0.5 or rc.y + rc.h > pr.y + pr.h + 0.5 then
					bad("déborde de son parent : " .. tostring(o.Name) .. " dans " .. tostring(rc.parent.Name))
				end
			end
			-- aucun chevauchement entre frères (hors décor)
			if GUI[o.ClassName] then
				local sib = {}
				for _, c in ipairs(o.children) do
					if GUI[c.ClassName] and not deco(c) and rects[c] then
						sib[#sib + 1] = c
					end
				end
				for i = 1, #sib do
					for j = i + 1, #sib do
						local a, b = rects[sib[i]], rects[sib[j]]
						if a.x < b.x + b.w - 0.5 and b.x < a.x + a.w - 0.5 and a.y < b.y + b.h - 0.5 and b.y < a.y + a.h - 0.5 then
							bad("chevauchement : " .. tostring(sib[i].Name) .. " / " .. tostring(sib[j].Name) .. " dans " .. tostring(o.Name))
						end
					end
				end
			end
		end
		res.total = total
		return res
	end

	suite("Calendrier visuel (5) : écran rendu (interface factice) à 532 px et 487 px, avec et sans icônes publiées")
	T.cases = {}
	for _, w in ipairs({ 532, 487 }) do
		for _, pub in ipairs({ true, false }) do
			for _, sc in ipairs({ { "ccmt", 4 }, { "t", 1 }, { string.rep("c", 29) .. "t", 30 }, { "cccccccccccccct", 15 } }) do
				T.cases[#T.cases + 1] = { w = w, pub = pub, st = sc[1], idx = sc[2] }
			end
		end
	end
	-- 2026-12-16 : la moitié des cas avec la carte du défi des espèces du jour (en cours, garantie 2/5 ; ou réussi)
	local today = math.floor(T.now / DAY)
	T.ddIn = DDX.view(Config, { d = today, t = 3, s = DDX.pick(Config, today, 3, dex), g = 2, st = 0 }, today, dex, modelKey)
	T.ddDone = DDX.view(Config, { d = today, t = 2, s = DDX.pick(Config, today, 2, dex), g = 0, st = 2 }, today, dex, modelKey)
	for k, cs in ipairs(T.cases) do
		cs.daily = (k % 3 == 1) and T.ddIn or ((k % 3 == 2) and T.ddDone or nil)
	end
	T.fails = {}
	for _, cs in ipairs(T.cases) do
		local r = renderAt(cs.w, view(cs.st, cs.idx), cs.pub, nil, cs.daily)
		if cs.daily and not (r.ok and r.out and r.out.daily) then
			T.fails[#T.fails + 1] = "carte du défi absente"
		end
		local tag = cs.w .. " px, icônes " .. (cs.pub and "publiées" or "absentes") .. ", jour " .. cs.idx
		if not r.ok then
			T.fails[#T.fails + 1] = tag .. " : erreur " .. tostring(r.err)
		else
			local a = audit(r)
			if #a.bad > 0 then
				T.fails[#T.fails + 1] = tag .. " : " .. table.concat(a.bad, " | ")
			end
			if a.maxText > 22 or a.minText < 12 then
				T.fails[#T.fails + 1] = tag .. " : texte hors 12-22 px (" .. a.minText .. "-" .. a.maxText .. ")"
			end
			if #a.days ~= #r.model.cells then
				T.fails[#T.fails + 1] = tag .. " : " .. #a.days .. " cases"
			end
		end
	end
	check(
		"rendu sans erreur, glyphes sûrs, texte 12-22 px, boutons >= 44 px, rien ne se chevauche ni ne déborde ("
			.. #T.cases
			.. " cas)"
			.. (#T.fails == 0 and "" or " : " .. table.concat(T.fails, " || ")),
		#T.fails == 0
	)

	T.rd = renderAt(487, T.cal, true, nil, T.ddIn)
	T.rd0 = renderAt(487, T.cal, true, nil, nil)
	check("Défi des espèces du jour : carte « CalDaily » de 3 vignettes (silhouettes « ??? » si non découvertes), garantie 2/5, AUCUN bouton (récompense versée par le serveur) ; absente sans défi",
		T.rd.ok and T.rd.out.daily ~= nil and T.rd.out.daily.Name == "CalDaily" and (function()
			local n, btn = 0, 0
			for _, o in ipairs(all(T.rd.out.daily)) do
				if o.Name == "DailyCell" then
					n = n + 1
				end
				if o.ClassName == "TextButton" then
					btn = btn + 1
				end
			end
			return n == 3 and btn == 0
		end)() and T.ddIn.guaranteeText:find("2/5", 1, true) ~= nil and T.rd0.ok and T.rd0.out.daily == nil)
	T.r = renderAt(532, T.cal, false)
	T.a = audit(T.r)
	check("7 cases « CalDay » avec attributs Day / State conformes au serveur", #T.a.days == 7 and (function()
		for i, b in ipairs(T.a.days) do
			if b:GetAttribute("Day") ~= i or b:GetAttribute("State") ~= T.want[i] then
				return false
			end
		end
		return true
	end)())
	local function child(o, name)
		for _, c in ipairs(o.children) do
			if c.Name == name then
				return c
			end
		end
		return nil
	end
	local function deep(o, name)
		for _, c in ipairs(all(o)) do
			if c.Name == name then
				return c
			end
		end
		return nil
	end
	check(
		"œufs DESSINÉS sans icône publiée (coque aux couleurs de la rareté), image oeuf_rN sinon",
		deep(T.a.days[3], "EggShell") ~= nil and deep(T.a.days[3], "EggShell").BackgroundColor3 == Config.TIERS[5].color and deep(renderAt(532, T.cal, true).out.cells[3], "EggImage") ~= nil
	)
	check(
		"case réclamée : coche dessinée (décor) + pastille « ✓ Pris » ; case du jour : contour qui pulse",
		deep(T.a.days[1], "DecoCheck") ~= nil
			and child(T.a.days[1], "Chip").Text == "✓ Pris"
			and (function()
				for _, c in ipairs(T.a.days[4].children) do
					if c.ClassName == "UIStroke" and c.Pulsing then
						return true
					end
				end
				return false
			end)()
	)
	check(
		"grand prix : carte « CalPrize » avec l'œuf et les pets possibles ; pets non découverts en silhouette noire",
		(function()
			local r = renderAt(532, view("t", 1), true)
			local prize = child(r.root, "CalPrize")
			if not prize or not deep(prize, "PrizeEgg") or not deep(prize, "PrizePets") then
				return false
			end
			local sil = deep(prize, "PetSilhouette")
			return sil ~= nil and sil.ImageColor3.R == 0 and sil.ImageColor3.G == 0 and deep(prize, "PetImage") ~= nil
		end)()
	)
	check(
		"détail : contenu de l'œuf (vignettes, noms, chances) et pastilles de récompense",
		(function()
			local d = child(renderAt(532, T.cal, false, model(T.cal, { sel = 3 })).root, "CalDetail")
			return d ~= nil and deep(d, "PetRow") ~= nil and deep(d, "PetPct") ~= nil and deep(d, "RewardChip") ~= nil
		end)()
	)
	check(
		"espèces d'événement : une carte par fenêtre, vignette + nom + « comment »",
		(function()
			local n = 0
			for _, c in ipairs(T.r.root.children) do
				if c.Name == "CalEvent" then
					n = n + 1
					if not (deep(c, "Pet") and deep(c, "SpeciesHow") and deep(c, "EventDates")) then
						return false
					end
				end
			end
			return n >= #Config.EVENTS_CAL
		end)()
	)
	check(
		"toucher la case du jour = réclamer (calClaim jour 4) puis la choisir ; une case à venir = seulement la choisir",
		(function()
			T.a.days[4].handlers[1]()
			T.a.days[6].handlers[1]()
			return #T.r.fired.claim == 1 and T.r.fired.claim[1] == 4 and T.r.fired.sel[1] == 4 and T.r.fired.sel[2] == 6
		end)()
	)
	check(
		"gros bouton « Récupérer le jour 4 » : un seul, et absent si le serveur refuse (canToday faux)",
		(function()
			local b = child(T.r.root, "CalClaim")
			if not b or b.Text ~= "Récupérer le jour 4" then
				return false
			end
			b.handlers[1]()
			return T.r.fired.claim[2] == 4 and child(renderAt(532, view("ccmt", 4, { canToday = false }), false).root, "CalClaim") == nil
		end)()
	)
	check(
		"semaine : ‹ désactivé en semaine 1, › demande la semaine 2",
		(function()
			local nav = child(T.r.root, "CalNav")
			local prev, nxt = child(nav, "WeekPrev"), child(nav, "WeekNext")
			nxt.handlers[1]()
			return prev.handlers == nil and T.r.fired.week[1] == 2
		end)()
	)
	check(
		"compte à rebours : étiquette « CalCountdown » rendue (mise à jour par Client toutes les 0,5 s)",
		T.r.out.countdown ~= nil and T.r.out.countdown.Name == "CalCountdown" and T.r.out.countdown.Text == "Nouveau jour dans 13 h 45 min"
	)
	check(
		"modèle absent : rien n'est rendu, sans erreur",
		(function()
			local r = renderAt(532, nil, false, false)
			return r.ok and #r.root.children == 0
		end)()
	)

	---------------------------------------------------------------- 3. Sources : intégration, style, serveur autoritaire
	suite("Calendrier visuel (6) : intégration, serveur autoritaire, style")
	T.cli = fs.readFile("roblox/src/StarterPlayerScripts/Client.client.lua")
	T.uiSrc = fs.readFile("roblox/src/StarterPlayerScripts/CalendarUi.lua")
	T.cvSrc = fs.readFile("roblox/src/ReplicatedStorage/CalendarView.lua")
	check("modules sans += ni continue", not has(T.uiSrc, " += ") and not has(T.cvSrc, " += ") and not has(T.uiSrc, "\tcontinue\n") and not has(T.cvSrc, "\tcontinue\n"))
	check(
		"CalendarView ne modifie ni Config.CALENDAR ni les probabilités (aucune affectation de champ de Config)",
		not string.find(T.cvSrc, "Config%.[%w_%.]+%s*=[^=]") and not string.find(T.cvSrc, "C%.[%w_]+%s*=[^=]")
	)
	check(
		"CalendarUi n'appelle aucun remote : la réclamation passe par ctx.onClaim -> RAction calClaim (serveur)",
		not has(T.uiSrc, "FireServer") and not has(T.uiSrc, "InvokeServer") and has(T.cli, 'RAction:FireServer("calClaim", { day = day, how = "today" }) -- le serveur valide')
	)
	check(
		"Client : modèle + rendu + compte à rebours vivant + rangés dans L15",
		has(T.cli, "L15.CalendarView = require(") and has(T.cli, "L15.CalendarUi = require(") and has(T.cli, "L15.CalendarUi.render({") and has(T.cli, "L15.calCountdown.Text = ")
	)
	check("Plus : tuile « Calendrier » (Bonus > Calendrier) avec sa pastille « récompense à prendre »", (function()
		for _, h in ipairs(U.MORE_HUB) do
			if h.key == "cal" then
				return h.panel == "bonus" and h.tab == "cal" and Config.ICONS[h.iconKey] ~= nil and U.len(h.word) <= U.RAIL_WORD
			end
		end
		return false
	end)() and has(T.cli, '(h.key == "cal" and type(state.cal) == "table" and state.cal.canToday == true)'))
	check(
		"place : CalendarView (Shared) et CalendarUi (StarterPlayerScripts) dans build_place.py",
		has(fs.readFile("roblox/tools/build_place.py"), '("CalendarView", "CalendarView.lua")')
			and has(fs.readFile("roblox/tools/build_place.py"), '"CalendarUi", read("StarterPlayerScripts/CalendarUi.lua")')
	)
end
