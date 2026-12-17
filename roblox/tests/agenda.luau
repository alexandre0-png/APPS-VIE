--!nocheck
-- Tests de l'AGENDA (Agenda.lua : événements et récompenses en cours ou à venir, calculés avec la logique existante Rewards / SeasonData / Calendar, heure serveur UTC).
-- Dates de référence calculées hors du jeu (datetime Python, UTC). Forme : `return function(env) ... end`, env = { check, suite, luau, fs, newRuntime }.
-- Style : pas de `+=`, pas de `continue`, état dans une table.
return function(env)
	local check, suite, fs, luau = env.check, env.suite, env.fs, env.luau
	local T = {}
	local function load(name, environment)
		return luau.load(fs.readFile("roblox/src/ReplicatedStorage/" .. name .. ".lua"), { debugName = name, environment = environment })()
	end
	local Config = load("Config", { Color3 = { fromRGB = function(r, g, b)
		return { R = r / 255, G = g / 255, B = b / 255 }
	end } })
	local Bestiary = load("Bestiary", { Color3 = { fromRGB = function() return {} end } })
	if #Bestiary.PETS >= #Config.PETS then
		Config.PETS = Bestiary.PETS -- comme Config.lua dans le jeu (require Bestiary) : les espèces d'événement existent
	end
	local Rewards, Calendar, SD, Agenda = load("Rewards"), load("Calendar"), load("SeasonData"), load("Agenda")
	local function find(list, id)
		for _, e in ipairs(list) do
			if e.id == id then
				return e
			end
		end
		return nil
	end
	local function has(s, w)
		return type(s) == "string" and string.find(s, w, 1, true) ~= nil
	end
	local DAY = 86400

	suite("Agenda : formats (compte à rebours, dates)")
	check("countdown : jours + heures", Agenda.countdown(2 * DAY + 4 * 3600 + 59) == "2 j 4 h")
	check("countdown : jours seuls, heures + minutes, minutes, moins d'une minute", Agenda.countdown(DAY) == "1 j" and Agenda.countdown(3 * 3600 + 12 * 60) == "3 h 12 min" and Agenda.countdown(3600) == "1 h" and Agenda.countdown(300) == "5 min" and Agenda.countdown(30) == "moins d'une minute")
	check("countdown : valeurs invalides ou négatives = maintenant", Agenda.countdown(-5) == "maintenant" and Agenda.countdown(0) == "maintenant" and Agenda.countdown(0 / 0) == "maintenant" and Agenda.countdown(nil) == "maintenant" and Agenda.countdown("x") == "maintenant" and Agenda.countdown(math.huge) == "maintenant")
	check("dateLabel : jour/mois UTC (21/03, 31/12) ; invalide = vide", Agenda.dateLabel(Rewards, 1805587200) == "21/03" and Agenda.dateLabel(Rewards, 1798675199) == "30/12" and Agenda.dateLabel(Rewards, nil) == "" and Agenda.dateLabel(Rewards, 0 / 0) == "")

	suite("Agenda : vendredi 11/12/2026 17:30 UTC (hors événement limité)")
	local L1 = Agenda.build(Config, Rewards, SD, 1797010200)
	check("Liste non vide, au plus MAX_ITEMS, uniquement des entrées complètes", #L1 > 0 and #L1 <= Agenda.MAX_ITEMS)
	T.bad = {}
	for i, e in ipairs(L1) do
		if type(e.id) ~= "string" or type(e.title) ~= "string" or type(e.desc) ~= "string" or type(e.startsAt) ~= "number" or type(e.active) ~= "boolean" or (not e.active and type(e.secondsTo) ~= "number") then
			T.bad[#T.bad + 1] = i
		end
	end
	check("Chaque entrée a id, titre, description, début, état (" .. table.concat(T.bad, ",") .. ")", #T.bad == 0)
	T.g = find(L1, "golden")
	check("Heure dorée : pas encore (18 h > 17 h 30) : début 18:00 aujourd'hui dans 30 min, fin 19:00", T.g and T.g.active == false and T.g.startsAt == 1797012000 and T.g.endsAt == 1797015600 and T.g.secondsTo == 1800 and Agenda.status(T.g) == "dans 30 min")
	T.w = find(L1, "weekend")
	check("Week-end chanceux : samedi 12/12 00:00 -> lundi 14/12 00:00, dans 6 h 30", T.w and T.w.active == false and T.w.startsAt == 1797033600 and T.w.endsAt == 1797206400 and T.w.secondsTo == 23400 and Agenda.status(T.w) == "dans 6 h 30 min")
	T.x = find(L1, "limited_xmas")
	check("Noël au Couvoir : 16/12 -> 25/12 (fin = 26/12 00:00 exclu), pas actif, dans 4 j 6 h", T.x and T.x.active == false and T.x.startsAt == 1797379200 and T.x.endsAt == 1798243200 and Agenda.status(T.x) == "dans 4 j 6 h" and has(T.x.desc, "16/12") and has(T.x.desc, "25/12"))
	check("Noël : la récompense (espèce exclusive de l'événement) est annoncée", has(T.x.desc, "Espèce exclusive") and has(T.x.desc, Config.PETS[73].name))
	check("Les 4 événements limités de Config.EVENTS_CAL sont listés (prochaines occurrences), ou coupés par MAX_ITEMS",
		find(L1, "limited_xmas") ~= nil and find(L1, "limited_spring") ~= nil and find(L1, "limited_summer") ~= nil and find(L1, "limited_halloween") ~= nil)
	T.s = find(L1, "season")
	check("Saison 1 en cours : 01/12/2026 -> 30/01/2027 (60 jours), fin affichée la veille", T.s and T.s.active == true and T.s.startsAt == 1796083200 and T.s.endsAt == 1801267200 and has(T.s.title, "saison 1") and has(T.s.desc, "29/01"))
	T.s2 = find(L1, "season_next")
	check("Saison 2 annoncée : commence à la fin de la saison 1", T.s2 and T.s2.active == false and T.s2.startsAt == 1801267200 and has(T.s2.title, "saison 2"))
	T.r = find(L1, "rotation")
	check("Rotation hebdomadaire : semaine du lundi 07/12 au lundi 14/12, type et espèce vedette de Rewards.rotation", T.r and T.r.active == true and T.r.endsAt == 1797206400 and T.r.startsAt == 1797206400 - 7 * DAY)
	T.rot = Rewards.rotation(Config, Rewards.weekOf(math.floor(1797010200 / DAY)))
	check("La semaine affichée est celle de Rewards.rotation (même type, même vedette), la suivante aussi", has(T.r.title, T.rot.type) and has(T.r.desc, T.rot.featured) and find(L1, "rotation_next") ~= nil and has(find(L1, "rotation_next").title, Rewards.rotation(Config, Rewards.weekOf(math.floor(1797010200 / DAY)) + 1).type))
	T.d = find(L1, "daily")
	check("Nouvelle journée : minuit UTC dans 6 h 30", T.d and T.d.startsAt == 1797033600 and T.d.secondsTo == 23400)
	check("Tri : en cours d'abord (par fin la plus proche), puis à venir par début croissant",
		(function()
			local seenUpcoming, lastEnd, lastStart = false, -1, -1
			for _, e in ipairs(L1) do
				if e.active then
					if seenUpcoming or (e.endsAt or math.huge) < lastEnd then
						return false
					end
					lastEnd = e.endsAt or math.huge
				else
					if not seenUpcoming then
						seenUpcoming = true
					end
					if e.startsAt < lastStart then
						return false
					end
					lastStart = e.startsAt
				end
			end
			return true
		end)())

	suite("Agenda : dimanche 20/12/2026 10:00 UTC (événement limité et week-end en cours)")
	local L2 = Agenda.build(Config, Rewards, SD, 1797760800)
	T.x2, T.w2 = find(L2, "limited_xmas"), find(L2, "weekend")
	check("Noël en cours : actif, reste jusqu'au 26/12 00:00 (5 j 14 h)", T.x2 and T.x2.active == true and T.x2.secondsLeft == 1798243200 - 1797760800 and Agenda.status(T.x2) == "encore 5 j 14 h")
	check("Week-end en cours (dimanche) : actif jusqu'à lundi 21/12 00:00", T.w2 and T.w2.active == true and T.w2.endsAt == 1797811200 - 0 or (T.w2 and T.w2.active == true and T.w2.endsAt == 1797811200))
	check("Les entrées en cours passent avant celles à venir", L2[1].active == true)
	T.groups = Agenda.groups(L2)
	check("Groupes : « En cours » en premier, groupes vides omis, chaque entrée dans un seul groupe", T.groups[1].id == "now" and (function()
		local n = 0
		for _, g in ipairs(T.groups) do
			if #g.items == 0 then
				return false
			end
			n = n + #g.items
		end
		return n == #L2
	end)())

	suite("Agenda : bascule d'année et cas limites")
	local L3 = Agenda.build(Config, Rewards, SD, 1798632000, { max = 20 }) -- 30/12/2026 12:00 : Noël passé, prochain = 2027
	T.x3, T.sp3 = find(L3, "limited_xmas"), find(L3, "limited_spring")
	check("Après Noël : la prochaine occurrence est celle de 2027 (16/12/2027)", T.x3 and T.x3.active == false and T.x3.startsAt == 1828915200)
	check("Le printemps 2027 (21/03 -> 30/03) est annoncé avant l'été et Noël", T.sp3 and T.sp3.startsAt == 1805587200 and T.sp3.endsAt == 1806451200 and T.sp3.startsAt < find(L3, "limited_summer").startsAt and find(L3, "limited_summer").startsAt == 1815523200)
	check("Groupe « Plus tard » : un événement dans plus de 7 jours y est rangé", (function()
		for _, g in ipairs(Agenda.groups(L3)) do
			if g.id == "later" and find(g.items, "limited_xmas") then
				return true
			end
		end
		return false
	end)())
	local Lw = Agenda.build(Config, Rewards, SD, 1797033600) -- samedi 12/12 00:00:00 pile
	check("Samedi 00:00:00 pile : le week-end est déjà en cours", find(Lw, "weekend").active == true and find(Lw, "weekend").endsAt == 1797206400)
	local Lm = Agenda.build(Config, Rewards, SD, 1797206400) -- lundi 14/12 00:00:00 pile
	check("Lundi 00:00:00 pile : le week-end est fini, le suivant est annoncé pour le 19/12", find(Lm, "weekend").active == false and find(Lm, "weekend").startsAt == 1797638400)
	local Lg = Agenda.build(Config, Rewards, SD, 1797015600) -- 19:00:00 pile : fin de l'heure dorée
	check("19:00:00 pile : l'heure dorée est finie, la prochaine est demain 18:00", find(Lg, "golden").active == false and find(Lg, "golden").startsAt == 1797098400)
	local Lga = Agenda.build(Config, Rewards, SD, 1797012000) -- 18:00:00 pile
	check("18:00:00 pile : l'heure dorée est en cours, reste 1 h", find(Lga, "golden").active == true and find(Lga, "golden").secondsLeft == 3600 and Agenda.status(find(Lga, "golden")) == "encore 1 h")
	local Lp = Agenda.build(Config, Rewards, SD, 1793491200) -- 01/11/2026 : avant la saison 1
	check("Avant la saison 1 : « saison 1 » annoncée pour le 01/12, aucune saison en cours", find(Lp, "season") == nil and find(Lp, "season_next") and find(Lp, "season_next").startsAt == 1796083200 and has(find(Lp, "season_next").desc, "01/12"))
	check("Heure invalide (nil, NaN, négatif, texte, infini) : liste vide, aucune erreur", #Agenda.build(Config, Rewards, SD, nil) == 0 and #Agenda.build(Config, Rewards, SD, 0 / 0) == 0 and #Agenda.build(Config, Rewards, SD, -1) == 0 and #Agenda.build(Config, Rewards, SD, "x") == 0 and #Agenda.build(Config, Rewards, SD, math.huge) == 0)
	check("Sans données de saison (nil) : pas de ligne de saison, le reste est là", find(Agenda.build(Config, Rewards, nil, 1797010200), "season") == nil and find(Agenda.build(Config, Rewards, nil, 1797010200), "golden") ~= nil)
	check("Option max respectée (3 entrées), minimum 1", #Agenda.build(Config, Rewards, SD, 1797010200, { max = 3 }) == 3 and #Agenda.build(Config, Rewards, SD, 1797010200, { max = 0 }) == 1)
	check("Déterministe : deux appels identiques donnent la même liste", (function()
		local a, b = Agenda.build(Config, Rewards, SD, 1797010200), Agenda.build(Config, Rewards, SD, 1797010200)
		if #a ~= #b then
			return false
		end
		for i = 1, #a do
			if a[i].id ~= b[i].id or a[i].startsAt ~= b[i].startsAt or a[i].desc ~= b[i].desc then
				return false
			end
		end
		return true
	end)())
	check("Événement limité à dates invalides : ignoré sans erreur", (function()
		local C2 = setmetatable({ EVENTS_CAL = { { id = "bad", name = "Cassé", from = "xx", to = "03-30" }, { id = "rev", name = "À l'envers", from = "05-10", to = "05-01" } } }, { __index = Config })
		local L = Agenda.build(C2, Rewards, SD, 1797010200)
		return find(L, "limited_bad") == nil and find(L, "limited_rev") == nil and find(L, "golden") ~= nil
	end)())

	suite("Agenda : récompenses du calendrier de 30 jours")
	local CD = Config.CALENDAR.days
	local states = "t" .. string.rep("f", CD - 1)
	local L4 = Agenda.build(Config, Rewards, SD, 1797010200, { cal = { states = states, idx = 1, started = true, canToday = true }, Calendar = Calendar, max = 30 })
	T.c1, T.c2, T.c3, T.c4 = find(L4, "cal_1"), find(L4, "cal_2"), find(L4, "cal_3"), find(L4, "cal_4")
	check("Jour 1 à réclamer : en cours (aujourd'hui), texte = Calendar.rewardText", T.c1 and T.c1.active == true and T.c1.kind == "reward" and T.c1.desc == Calendar.rewardText(Config, 1) and has(T.c1.title, "aujourd'hui"))
	check("Jours 2 et 3 annoncés demain et après-demain (début minuit UTC), pas le jour 4 (3 jours par défaut)", T.c2 and T.c2.active == false and T.c2.startsAt == 1797033600 and T.c3 and T.c3.startsAt == 1797033600 + DAY and T.c4 == nil)
	check("Le jour 3 annonce l'œuf Légendaire (récompense existante du calendrier)", T.c3.desc == Calendar.rewardText(Config, 3) and #T.c3.desc > 0)
	local L5 = Agenda.build(Config, Rewards, SD, 1797010200, { cal = { states = "cct" .. string.rep("f", CD - 3), idx = 3, started = true }, Calendar = Calendar, max = 30, rewardDays = 2 })
	check("Jours déjà réclamés ignorés : l'agenda part du jour du cycle, 2 jours demandés = 2 entrées", find(L5, "cal_1") == nil and find(L5, "cal_3") ~= nil and find(L5, "cal_4") ~= nil and find(L5, "cal_5") == nil)
	local L6 = Agenda.build(Config, Rewards, SD, 1797010200, { cal = { states = string.rep("c", CD - 1) .. "t", idx = CD, started = true }, Calendar = Calendar, max = 30, rewardDays = 5 })
	check("Dernier jour du cycle : pas de jour 31", find(L6, "cal_" .. CD) ~= nil and find(L6, "cal_" .. (CD + 1)) == nil)
	check("Calendrier non démarré ou vue invalide : aucune ligne de récompense, aucune erreur", find(Agenda.build(Config, Rewards, SD, 1797010200, { cal = { states = states, idx = 1, started = false }, Calendar = Calendar }), "cal_1") == nil
		and find(Agenda.build(Config, Rewards, SD, 1797010200, { cal = "x", Calendar = Calendar }), "cal_1") == nil and find(Agenda.build(Config, Rewards, SD, 1797010200, { cal = { states = 5, idx = "a" }, Calendar = Calendar }), "cal_1") == nil)

	suite("Agenda : pureté et branchement")
	T.src = fs.readFile("roblox/src/ReplicatedStorage/Agenda.lua")
	check("Agenda.lua : aucune horloge ni service Roblox (heure fournie par l'appelant)", not T.src:find("os.time", 1, true) and not T.src:find("os.clock", 1, true) and not T.src:find("tick()", 1, true) and not T.src:find("game:", 1, true) and not T.src:find("GetService", 1, true))
	T.client = fs.readFile("roblox/src/StarterPlayerScripts/Client.client.lua")
	-- retours Studio 4 : libellé d'onglet en texte seul (« 📆 » était retiré à l'affichage)
	check("Client : onglet Agenda dans le panneau Bonus, calcul sur l'heure du SERVEUR (GetServerTimeNow), rafraîchi toutes les 20 s", T.client:find('{ "agenda", "Agenda" }', 1, true) ~= nil and T.client:find("L15.Agenda.build(Config, L15.Rewards, L15.SeasonData, workspace:GetServerTimeNow()", 1, true) ~= nil and T.client:find("L15.agendaT >= 20", 1, true) ~= nil)
	check("Client : la réclamation depuis l'agenda passe par l'action serveur existante calClaim", T.client:find('RAction:FireServer("calClaim", { day = todayIdx, how = "today" }) -- même action validée', 1, true) ~= nil)
end
