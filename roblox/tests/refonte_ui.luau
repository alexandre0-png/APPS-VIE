--!nocheck
-- Refonte v3 de l'interface (audit/REFONTE_V3_REFERENCES.md) : règles PURES et leur application dans les sources.
-- Mesuré hors de Roblox : plafonds de texte (32 / 28 px), file de notifications (1 visible, file de 3, fusion, priorités, expiration), bandeau de zone
-- (<= 6 % de la hauteur, 2,0 s, une fois par zone et par session, jamais pendant cinématique / tutoriel / autre bandeau / fenêtre), étiquettes 3D (taille en
-- studs <= 2,5, distance <= 60, une seule détaillée, aucun chevauchement à l'écran), fenêtres <= 70 % x 80 %, rail de 6 boutons, calendrier en 7 cases,
-- 3 missions à titre court. Le rendu réel (tailles à l'écran, lisibilité) reste à vérifier dans Studio.
-- Forme : `return function(env) ... end`, env = { check, suite, luau, fs }. Style : pas de `+=`, pas de `continue`.
return function(env)
	local check, suite, luau, fs = env.check, env.suite, env.luau, env.fs
	local C3 = { Color3 = { fromRGB = function(r, g, b)
		return { R = r / 255, G = g / 255, B = b / 255 }
	end } }
	local Config = luau.load(fs.readFile("roblox/src/ReplicatedStorage/Config.lua"), { debugName = "Config", environment = C3 })()
	local U = luau.load(fs.readFile("roblox/src/ReplicatedStorage/UiStyle.lua"), { debugName = "UiStyle" })()
	local LF = luau.load(fs.readFile("roblox/src/ReplicatedStorage/LabelFocus.lua"), { debugName = "LabelFocus" })()
	local A = luau.load(fs.readFile("roblox/src/ReplicatedStorage/Agenda.lua"), { debugName = "Agenda" })()
	local V = luau.load(fs.readFile("roblox/src/ReplicatedStorage/ShopView.lua"), { debugName = "ShopView" })()
	local function has(s, w)
		return string.find(s, w, 1, true) ~= nil
	end
	local T = {}

	suite("Refonte v3 : plafonds de texte")
	check("plafonds : texte 32 px, titre 28 px, plancher 12 px ; titres et textes de UiStyle sous le plafond", U.TEXT_MAX == 32 and U.TITLE_MAX == 28 and U.TEXT_MIN == 12 and U.TEXT.title <= U.TITLE_MAX)
	check("capSize : 80 -> 32, 18 -> 18, 5 -> 12, plafond propre 28 -> 28, invalide -> 12", U.capSize(80) == 32 and U.capSize(18) == 18 and U.capSize(5) == 12 and U.capSize(40, 28) == 28 and U.capSize(0 / 0) == 12 and U.capSize(nil) == 12)
	check("clip : titre de 40 caractères coupé à 24 (« … » compris), court inchangé, accents comptés comme 1", U.len(U.clip("Courir 45s sur le terrain d'entraînement", 24)) == 24 and U.clip("Éclore 5 œufs", 24) == "Éclore 5 œufs" and U.len("Éé") == 2)
	T.cli = fs.readFile("roblox/src/StarterPlayerScripts/Client.client.lua")
	check("Client : filet de sécurité (tout TextScaled reçoit un UITextSizeConstraint <= 32, TextSize > 32 ramené à 32)", has(T.cli, "boundText(o, US.TEXT_MAX)") and has(T.cli, "elseif o.TextSize > US.TEXT_MAX then"))
	-- aucun TextSize littéral > 32 dans les interfaces de ce lot
	T.big = {}
	for _, f in ipairs({ "StarterPlayerScripts/Client.client.lua", "StarterPlayerScripts/Ambience.client.lua", "StarterPlayerScripts/ProtectionsUi.client.lua", "ServerScriptService/Sellers.lua" }) do
		local src = fs.readFile("roblox/src/" .. f)
		for n in string.gmatch(src, "TextSize = (%d+)") do
			if tonumber(n) > 32 then
				T.big[#T.big + 1] = f .. ":" .. n
			end
		end
	end
	check("aucune TextSize littérale > 32 px (Client, Ambience, Protections, vendeurs)" .. (#T.big == 0 and "" or " : " .. table.concat(T.big, ", ")), #T.big == 0)

	suite("Refonte v3 : file de notifications")
	T.q = U.toastQueue()
	check("une seule notification visible à la fois, file de 3 au plus, 2,5 s", U.TOAST.visible == 1 and U.TOAST.queue == 3 and U.TOAST.seconds == 2.5)
	U.toastPush(T.q, "Bravo", 0, 1)
	check("message identique fusionné « (x2) »", U.toastPush(T.q, "Bravo", 0.1, 1) == "merged" and U.toastText(T.q.list[1]) == "Bravo (x2)")
	U.toastPush(T.q, "+3 pièces", 0.2, 1)
	U.toastPush(T.q, "+5 pièces", 0.3, 1)
	check("« +3 pièces » puis « +5 pièces » -> « +8 pièces »", #T.q.list == 2 and U.toastText(T.q.list[2]) == "+8 pièces")
	U.toastPush(T.q, "Info 3", 0.4, 1)
	check("file pleine : une alerte remplace la plus ancienne info", U.toastPush(T.q, "😡 Vol !", 0.5, 3) == "queued" and #T.q.list == 3)
	T.full = U.toastQueue()
	U.toastPush(T.full, "A", 0, 3)
	U.toastPush(T.full, "B", 0, 3)
	U.toastPush(T.full, "C", 0, 3)
	check("file pleine d'alertes : une info est refusée", U.toastPush(T.full, "info", 0, 1) == "dropped" and #T.full.list == 3)
	check("toastNext : la priorité la plus haute sort d'abord", U.toastNext(T.q, 1).msg == "😡 Vol !")
	check("une info qui attend plus de 5 s expire", U.toastNext(T.q, 10) == nil and #T.q.list == 0)
	check("entrées invalides sans erreur", U.toastPush(nil, "x") == "dropped" and U.toastPush(U.toastQueue(), "") == "dropped" and U.toastNext(nil) == nil)
	check("Client : la file passe par UiStyle (une à la fois)", has(T.cli, "L10.UiStyle.toastNext(toastQ.q, os.clock())") and has(T.cli, "L10.UiStyle.toastPush(toastQ.q, msg"))

	suite("Refonte v3 : bandeau de zone")
	T.r = U.bannerRect(1920, 1080)
	T.p = U.bannerRect(800, 360)
	check("bureau 1080p : hauteur <= 6 % (" .. T.r.h .. " px), largeur <= 40 %, titre <= 28 px", T.r.h <= 0.06 * 1080 and T.r.w <= 0.4 * 1920 and T.r.text <= 28)
	check("téléphone 800x360 : hauteur <= 6 % (" .. T.p.h .. " px), texte <= 60 % du bandeau", T.p.h <= 0.06 * 360 + 1e-9 and T.p.text <= math.floor(T.p.h * 0.6) + 1e-9 and T.p.w <= 320)
	check("durée totale 2,0 s (0,25 + 1,5 + 0,25)", math.abs(U.bannerDuration() - 2) < 1e-9)
	T.seen = {}
	check("première entrée dans Mara : affiché", U.bannerShould(T.seen, "mara", {}) == true)
	check("deuxième entrée dans Mara pendant la session : jamais", U.bannerShould(T.seen, "mara", {}) == false)
	check("pendant le tutoriel / un autre bandeau / une fenêtre : non (la zone reste à présenter)", U.bannerShould(T.seen, "gus", { tutorial = true }) == false and U.bannerShould(T.seen, "gus", { banner = true }) == false and U.bannerShould(T.seen, "gus", { modal = true }) == false and T.seen.gus == nil)
	check("pendant une cinématique : non, et la zone compte comme présentée", U.bannerShould(T.seen, "zed", { cine = true }) == false and U.bannerShould(T.seen, "zed", {}) == false)
	check("au calme ensuite : Gus s'affiche une fois", U.bannerShould(T.seen, "gus", {}) == true and U.bannerShould(T.seen, "gus", {}) == false)
	T.amb = fs.readFile("roblox/src/StarterPlayerScripts/Ambience.client.lua")
	check("Ambience : bandeau sans sous-titre, borné par UiStyle.bannerRect, règles UiStyle.bannerShould", has(T.amb, "UiStyle.bannerShould(bannerSeen, zone, bannerCtx())") and has(T.amb, "UiStyle.bannerRect(vs.X, vs.Y)") and not has(T.amb, "bSub") and not has(T.amb, "Config.zoneLine"))

	suite("Refonte v3 : étiquettes 3D (taille en studs, distance courte, sans chevauchement)")
	T.w, T.h = LF.studs(280, 132)
	check("280 x 132 px -> hauteur 2,5 studs, rapport conservé", math.abs(T.h - 2.5) < 1e-9 and math.abs(T.w / T.h - 280 / 132) < 1e-9)
	T.w, T.h = LF.studs(200, 56)
	check("200 x 56 px -> 5 x 1,4 studs (sous le plafond)", math.abs(T.w - 5) < 1e-9 and math.abs(T.h - 1.4) < 1e-9 and LF.studs(0, 10) == nil)
	check("distance : 110 -> 60, 0 (infini) -> 60, 40 -> 40", LF.maxDistance(110) == 60 and LF.maxDistance(0) == 60 and LF.maxDistance(40) == 40)
	check("texte converti : jamais plus que sa taille d'origine ni 32", LF.textMax(18) == 18 and LF.textMax(48) == 32)
	check("conversion d'une dimension : offset 52 sur 260 px -> 0,2", (function()
		local sc, of = LF.toScale(0, 52, 260)
		return math.abs(sc - 0.2) < 1e-9 and of == 0
	end)())
	T.items = {
		{ id = "a", dist = 8, rect = { x = 100, y = 100, w = 120, h = 40 } },
		{ id = "b", dist = 12, rect = { x = 150, y = 110, w = 120, h = 40 } }, -- chevauche a
		{ id = "c", dist = 20, rect = { x = 400, y = 100, w = 120, h = 40 } },
		{ id = "d", dist = 70, rect = { x = 600, y = 100, w = 50, h = 20 } },
		{ id = "e", dist = 30 }, -- hors écran
	}
	T.m = LF.layout(T.items)
	check("la plus proche en détail, celle qui la chevauche masquée, une libre en nom seul, trop loin masquée", T.m.a == "full" and T.m.b == "hidden" and T.m.c == "reduced" and T.m.d == "hidden" and T.m.e == "reduced")
	T.n = 0
	for _, v in pairs(T.m) do
		if v == "full" then
			T.n = T.n + 1
		end
	end
	check("une seule étiquette détaillée", T.n == 1)
	T.many = {}
	for i = 1, 12 do
		T.many[i] = { id = i, dist = i, rect = { x = i * 200, y = 0, w = 100, h = 30 } }
	end
	T.cnt = 0
	for _, v in pairs(LF.layout(T.many)) do
		if v ~= "hidden" then
			T.cnt = T.cnt + 1
		end
	end
	check("au plus " .. LF.MAX_SHOWN .. " étiquettes visibles (" .. T.cnt .. ")", T.cnt == LF.MAX_SHOWN)
	T.hm = LF.layout({ { id = "x", dist = 5, rect = { x = 0, y = 0, w = 10, h = 10 } }, { id = "beam", dist = 5, keep = true } }, true)
	check("fenêtre ouverte : toutes masquées sauf les balises gardées", T.hm.x == "hidden" and T.hm.beam == "reduced")
	check("aucun chevauchement entre deux étiquettes visibles (vérifié sur la disposition)", (function()
		local shown = {}
		for _, it in ipairs(T.items) do
			if T.m[it.id] ~= "hidden" and it.rect then
				shown[#shown + 1] = it.rect
			end
		end
		for i = 1, #shown do
			for j = i + 1, #shown do
				if LF.overlap(shown[i], shown[j]) then
					return false
				end
			end
		end
		return true
	end)())
	T.sel = fs.readFile("roblox/src/ServerScriptService/Sellers.lua")
	T.sd = luau.load(fs.readFile("roblox/src/ReplicatedStorage/SellersData.lua"), { debugName = "SellersData" })()
	check("vendeurs : carte en studs (<= 2,5), 40 studs, jamais AlwaysOnTop, titre plein en carte réduite", T.sd.BILLBOARD.height <= LF.MAX_H and T.sd.BILLBOARD.maxDistance <= LF.FAR and has(T.sel, "AlwaysOnTop = false") and has(T.sel, 'SetAttribute("CompactFill", true)'))
	check("Client : normalisation de TOUTES les étiquettes du monde et disposition LabelFocus.layout", has(T.cli, "workspace.DescendantAdded:Connect(onWorld)") and has(T.cli, "g.AlwaysOnTop = false") and has(T.cli, "LF.layout(items,"))

	suite("Refonte v3 : fenêtres, rail, boutique Robux")
	check("fenêtre : 560 x 470 tient sur bureau 1920x1080 ; 1500 x 900 non ; téléphone 92 % x 88 %", U.modalFits(560, 470, 1920, 1080, false) and not U.modalFits(1500, 900, 1920, 1080, false) and U.modalFits(736, 316, 800, 360, true) and not U.modalFits(780, 340, 800, 360, true))
	check("menu principal : MaxSize 560 x 470 (<= 70 % x 80 % à partir de 800 x 588 px)", has(T.cli, "MaxSize = Vector2.new(560, 470)") and U.modalFits(560, 470, 800, 588, false))
	check("rail : 6 boutons au plus, 1 mot <= 10 caractères, « Plus » présent, R$ et Combat sur le rail", U.railOk(U.RAIL) and #U.RAIL <= 6 and U.RAIL[2].key == "robux" and U.RAIL[5].key == "combat")
	check("rail refusé s'il dépasse 6 boutons ou s'il manque « Plus »", not U.railOk({ { key = "a", word = "A" }, { key = "b", word = "B" }, { key = "c", word = "C" }, { key = "d", word = "D" }, { key = "e", word = "E" }, { key = "f", word = "F" }, { key = "more", word = "Plus" } }) and not U.railOk({ { key = "a", word = "A" } }))
	check("Bonus et Top rangés dans « Plus » (jamais sur le rail)", (function()
		for _, h in ipairs(U.MORE_HUB) do
			for _, r in ipairs(U.RAIL) do
				if r.key == h.key then
					return false
				end
			end
		end
		return #U.MORE_HUB == 3 -- retour Studio (calendrier visuel) : Bonus, Calendrier, Top
	end)())
	check("Client : rail construit depuis UiStyle.RAIL, R$ ouvre la boutique sur l'onglet Robux en 1 clic, ⚔️ rangé dans la case Combat", has(T.cli, "for _, r in ipairs(L10.UiStyle.RAIL) do") and has(T.cli, "function L15.openRobux()") and has(T.cli, 'panel.tab, panel.card = "robux", nil') and has(T.cli, "function L15.dockArena()"))
	-- retour Studio : bandeau doré supprimé (sans fonction), onglet « Robux » en texte seul, protections = carte du filtre Base (tests/retour_studio.luau)
	check("Boutique : onglet « Robux », état « Bientôt disponible » si une catégorie est vide, protections accessibles", V.TABS[3][1] == "robux" and V.TABS[3][2] == "Robux" and has(T.cli, "shop = L15.ShopView.TABS,") and V.SOON_TITLE == "Bientôt disponible" and has(T.cli, "L15.ShopView.SOON_TITLE") and has(T.cli, "L15.ShopView.PROTECT_CARD"))
	check("offres spontanées : 10 min de jeu avant la première, une par session (filtre client)", has(T.cli, "L15.OFFER_MIN_PLAY, L15.OFFER_MAX = 600, 1") and has(T.cli, "if os.clock() - joinedAt < L15.OFFER_MIN_PLAY or offerShown >= L15.OFFER_MAX then"))
	T.prot = fs.readFile("roblox/src/StarterPlayerScripts/ProtectionsUi.client.lua")
	check("menus cohérents : croix 44 px (menu, protections), titres <= 28 px, fenêtres libérées à la fermeture", has(T.cli, "Size = UDim2.fromOffset(44, 44), BackgroundColor3 = COL.panel, Text = \"\"") and has(T.cli, 'Name = "Cross"') and has(T.prot, "Size = UDim2.fromOffset(UiStyle.CLOSE, UiStyle.CLOSE)") and U.CLOSE == 44 and has(T.cli, 'L10.UiStyle.releaseModal(player, "panel")') and has(T.prot, 'UiStyle.releaseModal(player, "protections")'))
	check("releaseModal : ne libère que la fenêtre encore annoncée", (function()
		local attrs = {}
		local pl = { SetAttribute = function(_, k, v)
			attrs[k] = v
		end, GetAttribute = function(_, k)
			return attrs[k]
		end }
		U.claimModal(pl, "panel")
		U.releaseModal(pl, "protections")
		local still = attrs[U.MODAL_ATTR] == "panel"
		U.releaseModal(pl, "panel")
		return still and attrs[U.MODAL_ATTR] == ""
	end)())

	suite("Refonte v3 : calendrier en 7 cases et missions")
	T.cal = { states = "ccmtffffffffffffffffffffffffff", idx = 4, streak = 2, claimed = 2 }
	T.wk = A.week(Config, T.cal)
	check("semaine du jour courant : 7 cases J1..J7, jour 4 en surbrillance", T.wk.week == 1 and #T.wk.days == 7 and T.wk.days[1].d == 1 and T.wk.days[4].today == true and T.wk.days[1].today == false)
	check("chaque case : genre de récompense + nombre court (<= 6 caractères), Légendaire du jour 3 marqué", (function()
		for _, d in ipairs(T.wk.days) do
			if type(d.kind) ~= "string" or type(d.short) ~= "string" or d.short == "" or U.len(d.short) > 6 then
				return false
			end
		end
		return T.wk.days[3].legendary == true
	end)())
	check("jauge de série : 2/7", math.abs(T.wk.streakFrac - 2 / 7) < 1e-9 and T.wk.streak == 2)
	check("semaine 5 : jours 29 et 30 seulement ; semaine hors bornes ramenée à 5", #A.week(Config, T.cal, 5).days == 2 and A.week(Config, T.cal, 99).week == 5)
	check("vue invalide : nil sans erreur", A.week(Config, nil) == nil and A.week(nil, T.cal) == nil)
	T.ms = A.missions({ { t = "train", goal = 45, prog = 10 }, { t = "hatch", goal = 5, prog = 5, claimed = true }, { t = "earn", goal = 25000, prog = 0 }, { t = "steal", goal = 2, prog = 1 } }, function(q)
		return Config.questText(q.t, q.goal)
	end, Config.fmt)
	check("missions : 3 au plus, titres <= 24 caractères, jauge 0..1", #T.ms == 3 and U.len(T.ms[1].title) <= 24 and U.len(T.ms[3].title) <= 24 and math.abs(T.ms[1].frac - 10 / 45) < 1e-9 and T.ms[2].done and T.ms[2].claimed)
	check("missions : titres courts lisibles (« Courir 45 s », « Éclore 5 œufs »)", T.ms[1].title == "Courir 45 s" and T.ms[2].title == "Éclore 5 œufs")
	check("tous les types de missions ont un titre court <= 24 caractères", (function()
		for t, _ in pairs(A.SHORT) do
			if U.len(A.shortQuest({ t = t, goal = 1000 }, Config.fmt)) > 24 then
				return false
			end
		end
		return true
	end)())
	-- retour Studio (calendrier visuel) : les 7 cases (Agenda.week) sont construites par CalendarView.model + CalendarUi (tests/calendrier_visuel.luau)
	T.calUi = fs.readFile("roblox/src/StarterPlayerScripts/CalendarUi.lua")
	T.calView = fs.readFile("roblox/src/ReplicatedStorage/CalendarView.lua")
	check("Client : calendrier = 7 cases (Agenda.week via CalendarView) + un seul bouton « Récupérer », plus de grille de 30 cartes", has(T.cli, "L15.CalendarView.model(Config, cal, { Agenda = L15.Agenda") and has(T.calView, "A.week(Config, cal, o.week)") and has(T.calUi, '"Récupérer le jour "') and not has(T.cli, "grille des 30 cartes"))
	check("Client : missions = Agenda.missions (3 cartes à jauge)", has(T.cli, "L15.Agenda.missions(state.quests"))
	check("modules purs : pas de += / continue", not has(fs.readFile("roblox/src/ReplicatedStorage/Agenda.lua"), " += ") and not has(fs.readFile("roblox/src/ReplicatedStorage/LabelFocus.lua"), " += ") and not has(fs.readFile("roblox/src/ReplicatedStorage/UiStyle.lua"), "continue"))
end
