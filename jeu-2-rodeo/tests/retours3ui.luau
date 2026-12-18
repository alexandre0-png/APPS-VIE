--!nocheck
-- Tests Lune : retours v103 (Jeu-2-Rodeo-IMPL-RETOURS3-UI.md).
-- U1 : anneau du tutoriel retire a la fermeture, pulsation du bouton utile BREVE, jamais deux anneaux a la fois ;
-- U2 : calendrier de retour de bout en bout (vrai CalendarUI -> vrai serveur sur faux runtime), profil normal ET profil
--      temporaire du mode test Studio ; bouton RECLAMER cliquable (Active) ; refus toujours expliques ; pastille exacte ;
-- U3 : libelles des tuiles du bateau jamais superposes (7 tailles d'ecran) ;
-- U4 : animal de la semaine et album : rien d'une ile fermee (5 iles x niveaux), aucune variante en vitrine non possedee.
local process = require("@lune/process")
local FakeServer = require("./lib/fakeserver")
local HubGuide = require("../src/ReplicatedStorage/WildRush/HubGuide")
local HudLayout = require("../src/ReplicatedStorage/WildRush/HudLayout")
local RC = require("../src/ReplicatedStorage/WildRush/ReturnCalendar")
local Retention = require("../src/ReplicatedStorage/WildRush/Retention")
local SpawnProgression = require("../src/ReplicatedStorage/WildRush/SpawnProgression")
local Access = require("../src/ReplicatedStorage/WildRush/Access")
local Islands = require("../src/ReplicatedStorage/WildRush/Islands")
local Dex = require("../src/ReplicatedStorage/WildRush/Dex")
local AlbumModel = require("../src/ReplicatedStorage/WildRush/AlbumModel")
local Variants = require("../src/ReplicatedStorage/WildRush/Variants")
local fs = require("@lune/fs")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

-- Clic comme dans Roblox : un GuiButton Active=false ne declenche JAMAIS Activated (cause de U2).
local function click(btn)
	if btn == nil or btn.Active == false then
		return false
	end
	btn.Activated:Fire()
	return true
end

-- U1 : PULSATION (logique pure) -----------------------------------------------------------------------------------------
do
	local st = {}
	local t, left = HubGuide.pulseStep(st, "Calendar", "cadeau|Calendar", 100, false)
	check("U1 pur : nouvelle consigne -> pulsation", t == "Calendar" and left > 0)
	t = HubGuide.pulseStep(st, "Calendar", "cadeau|Calendar", 100 + HubGuide.PULSE_SECONDS - 0.1, false)
	check("U1 pur : encore pendant la duree", t == "Calendar")
	t = HubGuide.pulseStep(st, "Calendar", "cadeau|Calendar", 100 + HubGuide.PULSE_SECONDS + 0.1, false)
	check("U1 pur : arretee apres PULSE_SECONDS (jamais permanente)", t == nil)
	t = HubGuide.pulseStep(st, "Calendar", "cadeau|Calendar", 100 + 3600, false)
	check("U1 pur : toujours arretee une heure plus tard (meme consigne)", t == nil)
	t = HubGuide.pulseStep(st, "Chest", "coffre|Chest", 5000, false)
	check("U1 pur : changement d'etat -> nouvelle pulsation breve", t == "Chest")
	t = HubGuide.pulseStep(st, "Chest", "coffre|Chest", 5001, true)
	check("U1 pur : bloquee (carte ou panneau ouvert)", t == nil)
	HubGuide.mutePulse(st)
	t = HubGuide.pulseStep(st, "Chest", "coffre|Chest", 5002, false)
	check("U1 pur : muette apres la fermeture d'une carte", t == nil)
	check("U1 pur : duree courte (2 a 6 s)", HubGuide.PULSE_SECONDS >= 2 and HubGuide.PULSE_SECONDS <= 6)
	check("U1 pur : etat invalide -> rien", HubGuide.pulseStep(nil, "Play", "x", 1, false) == nil)
end

-- U1 : VRAI HubGuideUI sur faux Instances ------------------------------------------------------------------------------
do
	local w = FakeServer.new({})
	local HubGuideUI = w.clientModule("HubGuideUI")
	local gui = w.Inst.new("ScreenGui")
	local tiles = {}
	for _, id in ipairs({ "Calendar", "Collection", "Chest", "Play", "Zoo", "Map", "Missions", "Shop", "Coins" }) do
		local b = w.Inst.new("TextButton")
		b.Name = id
		b.Parent = gui
		tiles[id] = b
	end
	local g = HubGuideUI.new(gui, {
		getTarget = function(id)
			return tiles[id]
		end,
		onSeen = function() end,
	})
	local function pulses()
		local n = 0
		for _, b in pairs(tiles) do
			if b:FindFirstChild("GuidePulse") then
				n += 1
			end
		end
		return n
	end
	local function ringShown()
		return g.veil.Visible == true and g.ring.Visible ~= false
	end
	local badges = { Calendar = true }
	g:Update({}, badges, true, true, true)
	check("U1 : jour a reclamer -> pulsation sur Calendrier", tiles.Calendar:FindFirstChild("GuidePulse") ~= nil)
	w.advance(HubGuide.PULSE_SECONDS + 1)
	g:Update({}, badges, true, true, true)
	check("U1 : pulsation finie apres quelques secondes (plus d'anneau permanent)", pulses() == 0)
	w.advance(30)
	g:Update({}, badges, true, true, true)
	check("U1 : toujours aucun anneau 30 s plus tard (meme etat)", pulses() == 0)
	-- changement d'etat : coffre pret
	g:Update({}, { Chest = true }, true, true, true)
	check("U1 : nouvel etat -> pulsation sur le coffre", tiles.Chest:FindFirstChild("GuidePulse") ~= nil)
	g:Update({}, { Chest = true }, false, true, true) -- panneau ouvert : tracker cache
	check("U1 : panneau ouvert -> pulsation arretee", pulses() == 0)
	-- accueil des menus : un seul anneau (celui de la carte)
	g:Update({}, { Zoo = true }, true, true, true)
	g:ShowIntro(false)
	check("U1 : carte ouverte -> aucune pulsation en plus de l'anneau", pulses() == 0)
	g:Update({}, { Missions = true }, true, true, true)
	w.advance(0.1)
	check("U1 : carte ouverte, nouvel etat -> toujours un seul anneau", pulses() == 0 and g.veil.Visible == true)
	g:_advance("skip")
	w.advance(0.1)
	check("U1 : apres « Passer », anneau du tutoriel retire", not ringShown() and g.ring.Visible == false)
	g:Update({}, { Missions = true }, true, true, true)
	check("U1 : apres « Passer », aucun anneau ne subsiste (consigne muette)", pulses() == 0)
	-- toutes les cartes jusqu'a la derniere
	g:ShowIntro(true)
	for _ = 1, #HubGuide.CARDS do
		if g.veil.Visible then
			g:_advance("next")
		end
	end
	w.advance(0.1)
	g:Update({}, { Missions = true }, true, true, true)
	check(
		"U1 : apres la derniere carte, aucun anneau (tutoriel ni pulsation)",
		g.veil.Visible == false and g.ring.Visible == false and pulses() == 0
	)
	-- la pulsation s'eteint aussi sans nouvel appel a Update (Heartbeat)
	g:Update({}, { Map = true }, true, true, true)
	check("U1 : etat suivant -> pulsation sur la carte", tiles.Map:FindFirstChild("GuidePulse") ~= nil)
	w.advance(HubGuide.PULSE_SECONDS + 0.5)
	check("U1 : extinction par la boucle d'image, sans Update", pulses() == 0)
	check("U1 : aucune erreur de thread", w.threadErrors() == 0)
end

-- U2 : CAUSE (source) ---------------------------------------------------------------------------------------------------
do
	local src = fs.readFile("src/StarterPlayer/StarterPlayerScripts/CalendarUI.lua")
	check(
		"U2 cause : RECLAMER n'est plus cree desactive (Active=false = Activated muet dans Roblox)",
		src:find('bigButton(root, "ClaimButton", "CHARGEMENT…", "Play", false', 1, true) == nil
	)
	-- fusion v103 : UiKit.setButtonKind suit l'etat (Active = enabled, IMPL-BOUTONS) ; RECLAMER reste cliquable parce que
	-- CalendarUI remet Active = true apres chaque setButtonKind (un jour non reclamable donne une explication au clic).
	check(
		"U2 : CalendarUI remet Active = true apres setButtonKind (toujours cliquable)",
		src:find("self.claim.Active = true", 1, true) ~= nil
	)
	-- tout message de refus : non vide
	for _, r in ipairs({
		"already_claimed",
		"not_yet",
		"clock_back",
		"credits_paused",
		"save_unavailable",
		"save_failed",
		"loading",
		"busy",
		"timeout",
		"bad_day",
		"inconnue",
	}) do
		local m = RC.resultText({ Action = "returnClaim", Ok = false, Reason = r })
		check("U2 : refus « " .. r .. " » explique", type(m) == "string" and #m > 4)
	end
	check("U2 : « Déjà réclamé »", RC.reasonText("already_claimed"):find("Déjà réclamé", 1, true) ~= nil)
	check("U2 : « Reviens demain »", RC.reasonText("not_yet"):find("Reviens demain", 1, true) ~= nil)
	check(
		"U2 : « Sauvegarde indisponible, réessaie »",
		RC.reasonText("save_unavailable"):find("Sauvegarde indisponible", 1, true) ~= nil
	)
	check("U2 : succes = gain", RC.resultText({ Action = "returnClaim", Ok = true, Gained = 40 }) == "+40 pièces")
	check("U2 : autre action ignoree", RC.resultText({ Action = "collect", Ok = false }) == nil)
end

-- U2 : BOUT EN BOUT, deux modes de profil -------------------------------------------------------------------------------
local function e2e(mode)
	local studio = mode ~= "normal"
	local w = FakeServer.new({ zooPaused = false, studio = studio and true or nil, apiDenied = studio })
	local DataService = w.module("Services/DataService")
	local ZooService = w.module("Services/ZooService")
	local p = w.join(9800 + (studio and 1 or 0), "Cal" .. mode)
	-- client simule : demande AVANT le chargement (zoo pas encore attache) -> jamais de silence
	w.fire(w.Remotes.ZooAction, p, { action = "returnClaim", day = 99 }) -- (profil normal : deja charge -> bad_day)
	w.advance(0.05)
	local early = w.events(p, "ZooResult")
	check(
		mode .. " : reclamation avant chargement -> refus explique (pas de silence)",
		#early >= 1 and early[#early][3].Ok == false
	)
	w.advance(3)
	local data = DataService.data(p)
	check(mode .. " : profil charge", data ~= nil)
	check(mode .. " : mode du profil (temporaire = " .. tostring(studio) .. ")", DataService.isEphemeral(p) == studio)
	local CalendarUI = w.clientModule("CalendarUI")
	local gui = w.Inst.new("ScreenGui")
	local toasts = {}
	local ui
	local seen = #w.events(p)
	local sent = 0
	local function pump(t)
		w.advance(t or 0.3)
		local all = w.events(p)
		for i = seen + 1, #all do
			local e = all[i]
			if e[2] == "ZooView" then
				ui:OnView(e[3])
			elseif e[2] == "ZooResult" then
				local m = ui:OnResult(e[3])
				if m then
					table.insert(toasts, m)
				end
			end
		end
		seen = #all
	end
	ui = CalendarUI.new(gui, {
		send = function(req)
			sent += 1
			w.fire(w.Remotes.ZooAction, p, req)
		end,
		toast = function(m)
			table.insert(toasts, m)
		end,
	})
	ui:Open()
	pump(0.5)
	local Progress = w.module("Services/Progress")
	local badge = Progress.view(p).Calendar
	check(mode .. " : pastille = 1 jour a reclamer", badge ~= nil and badge.Ready == 1)
	check(mode .. " : bouton RECLAMER actif (cliquable dans Roblox)", ui.claim.Active ~= false)
	check(mode .. " : bouton = reclamer le jour 1", ui.claim.Text:find("RÉCLAMER LE JOUR 1", 1, true) ~= nil)
	local c0 = data.Coins
	local attempts0 = w.dsWriteAttempts()
	check(mode .. " : clic sur RECLAMER accepte", click(ui.claim))
	pump(1)
	check(mode .. " : pieces creditees (+40) dans le profil", data.Coins == c0 + 40)
	check(mode .. " : message de gain", toasts[#toasts] == "+40 pièces")
	check(mode .. " : jour marque reclame", ui.claim.Text:find("DÉJÀ RÉCLAMÉ", 1, true) ~= nil)
	check(mode .. " : pastille eteinte apres la reclamation", Progress.view(p).Calendar.Ready == 0)
	if studio then
		check("studio : aucune ecriture DataStore tentee (profil temporaire)", w.dsWriteAttempts() == attempts0)
	end
	-- jour deja pris : clic = explication locale, aucune demande envoyee
	local sent0, n0 = sent, #toasts
	check(mode .. " : clic sur un jour deja pris", click(ui.claim))
	pump(0.2)
	check(
		mode .. " : jour deja pris -> « déjà réclamé », rien envoye",
		sent == sent0 and #toasts == n0 + 1 and toasts[#toasts]:find("déjà réclamé", 1, true) ~= nil
	)
	-- jour futur (case de demain) : « Reviens demain »
	ui.selected = 2
	n0 = #toasts
	click(ui.claim)
	pump(0.2)
	check(
		mode .. " : jour suivant -> « Reviens demain »",
		#toasts == n0 + 1 and toasts[#toasts]:find("Reviens demain", 1, true) ~= nil
	)
	-- client force : le serveur refuse ET le dit
	w.advance(1)
	w.fire(w.Remotes.ZooAction, p, { action = "returnClaim", day = 1 })
	pump(0.3)
	check(
		mode .. " : serveur, deuxieme reclamation -> « Déjà réclamé ! »",
		toasts[#toasts] == "Déjà réclamé !"
	)
	w.advance(1)
	w.fire(w.Remotes.ZooAction, p, { action = "returnClaim", day = 5 })
	pump(0.3)
	check(
		mode .. " : serveur, jour futur -> « Reviens demain »",
		toasts[#toasts]:find("Reviens demain", 1, true) ~= nil
	)
	-- spam : deux demandes dans la meme image -> la seconde est refusee « busy » (plus jamais ignoree en silence)
	w.advance(1)
	local before = #w.events(p, "ZooResult")
	w.fire(w.Remotes.ZooAction, p, { action = "returnClaim", day = 1 })
	w.fire(w.Remotes.ZooAction, p, { action = "returnClaim", day = 1 })
	pump(0.3)
	check(mode .. " : spam -> une reponse par demande", #w.events(p, "ZooResult") == before + 2)
	-- lendemain : nouveau jour, pastille rallumee, reclamation OK
	local rec = ZooService.get(p)
	rec.calendar.start -= 86400
	pump(0.1)
	check(mode .. " : lendemain -> pastille = 1", Progress.view(p).Calendar.Ready == 1)
	-- verrou de session gele : pastille eteinte ET refus explique (la pastille dit exactement ce que le serveur accepte)
	local real = DataService.canCredit
	DataService.canCredit = function()
		return false
	end
	check(mode .. " : credits geles -> pastille eteinte", Progress.view(p).Calendar.Ready == 0)
	ui:Open()
	pump(0.5)
	n0 = #toasts
	click(ui.claim)
	pump(0.5)
	check(
		mode .. " : credits geles -> « Sauvegarde indisponible »",
		#toasts == n0 + 1 and toasts[#toasts]:find("Sauvegarde indisponible", 1, true) ~= nil
	)
	DataService.canCredit = real
	check(mode .. " : verrou repris -> pastille = 1", Progress.view(p).Calendar.Ready == 1)
	local c1 = data.Coins
	w.advance(1)
	click(ui.claim)
	pump(1)
	check(mode .. " : jour 2 reclame apres reprise", data.Coins > c1)
	-- serveur muet (reponse perdue) : le client n'attend jamais en silence
	local mute = CalendarUI.new(gui, {
		send = function() end,
		toast = function(m)
			table.insert(toasts, m)
		end,
	})
	mute:Open()
	mute:OnView({ Return = ui.view })
	mute.view.Days[3] = { Day = 3, Status = "ready", Coins = 40 }
	mute.selected = 3
	click(mute.claim)
	n0 = #toasts
	w.advance(CalendarUI.REPLY_TIMEOUT + 1.5)
	check(
		mode .. " : pas de reponse -> message « Pas de réponse » apres le delai",
		toasts[#toasts] == RC.reasonText("timeout")
	)
	check(mode .. " : pas de reponse -> nouvelle reclamation possible", mute.pending == nil)
	check(mode .. " : aucune erreur de thread", w.threadErrors() == 0)
end
e2e("normal")
e2e("studio")

-- U2 : pastille == acceptation du serveur, sur 40 jours ------------------------------------------------------------------
do
	local w = FakeServer.new({ zooPaused = false })
	local ZooService = w.module("Services/ZooService")
	local Progress = w.module("Services/Progress")
	local p = w.join(9810, "Pastille")
	w.advance(3)
	local agree = 0
	for day = 1, 40 do
		local rec = ZooService.get(p)
		rec.calendar.start -= 86400 -- un jour passe
		if day % 3 == 0 then
			rec.calendar.start -= 86400 -- jour manque de temps en temps
		end
		local ready = Progress.view(p).Calendar.Ready
		local v = ZooService.view(p).Return
		w.advance(1)
		local before = #w.events(p, "ZooResult")
		w.fire(w.Remotes.ZooAction, p, { action = "returnClaim", day = RC.defaultDay(v) })
		w.advance(0.5)
		local res = w.events(p, "ZooResult")[before + 1]
		local ok = res and res[3].Ok == true
		if (ready > 0) == ok then
			agree += 1
		end
	end
	check("U2 : pastille rouge == reclamation acceptee (40 jours, jours manques)", agree == 40)
end

-- U3 : LIBELLES DES TUILES ----------------------------------------------------------------------------------------------
do
	local SCREENS = {
		{ "360x640", 360, 640, { top = 58, left = 0, right = 0, bottom = 0 }, true },
		{ "390x844", 390, 844, { top = 58, left = 0, right = 0, bottom = 20 }, true },
		{ "844x390", 844, 390, { top = 58, left = 44, right = 44, bottom = 20 }, true },
		{ "640x360", 640, 360, { top = 36, left = 0, right = 0, bottom = 0 }, true },
		{ "tablette 768x1024", 768, 1024, { top = 58, left = 0, right = 0, bottom = 0 }, true },
		{ "tablette 1180x820", 1180, 820, { top = 58, left = 0, right = 0, bottom = 0 }, true },
		{ "PC 1366x768", 1366, 768, { top = 58, left = 0, right = 0, bottom = 0 }, false },
		{ "PC 1920x1080", 1920, 1080, { top = 58, left = 0, right = 0, bottom = 0 }, false },
	}
	for _, sc in ipairs(SCREENS) do
		local name, W, Hh, ins, touch = sc[1], sc[2], sc[3], sc[4], sc[5]
		local H = HudLayout.hub(W, Hh, ins, { touch = touch })
		local fits, inScreen, noOverlap, big = true, true, true, true
		local ids = {}
		for _, def in ipairs(HudLayout.HubButtons) do
			table.insert(ids, def.Id)
			local r = H.Buttons[def.Id]
			local text = H.Labels and H.Labels[def.Id] or def.Label
			local lines = 0
			for line in text:gmatch("[^\n]+") do
				lines += 1
				if HudLayout.labelWidth(line, H.LabelSize) > r.w - 2 then
					fits = false
					print(
						"  trop large : "
							.. name
							.. " "
							.. line
							.. " "
							.. HudLayout.labelWidth(line, H.LabelSize)
							.. " > "
							.. r.w
					)
				end
			end
			if lines * H.LabelSize > H.LabelH + 2 then
				fits = false
			end
			if r.x < (ins.left or 0) or r.right > W - (ins.right or 0) or r.y < ins.top or r.bottom > Hh then
				inScreen = false
			end
			big = big and r.w >= 44 and r.h - H.LabelH >= 44
		end
		for i = 1, #ids do
			for j = i + 1, #ids do
				if HudLayout.overlaps(H.Buttons[ids[i]], H.Buttons[ids[j]]) then
					noOverlap = false
				end
			end
		end
		check(name .. " : chaque libelle tient dans sa tuile (jamais sur la voisine)", fits)
		check(name .. " : tuiles (libelles compris) sans chevauchement", noOverlap)
		check(name .. " : tuiles dans l’ecran", inScreen)
		check(name .. " : libelle 16 px, icone >= 44 px", H.LabelSize >= 16 and big)
		check(
			name .. " : colonne a gauche de JOUER ou au-dessus",
			H.Column.right <= H.Play.x or H.Column.bottom <= H.Play.y
		)
		check(
			name .. " : libelles entiers (« Calendrier » present)",
			(H.Labels.Calendar:gsub("%-\n", "")) == "Calendrier"
		)
	end
	check(
		"U3 : estimation de largeur croissante",
		HudLayout.labelWidth("Calendrier", 16) > HudLayout.labelWidth("Zoo", 16)
	)
end

-- U4 : ANIMAL DE LA SEMAINE, 5 iles x niveaux ---------------------------------------------------------------------------
local LEVELS = { 1, 2, 3, 4, 5, 99 }
local MONDAY = 1797206400
do
	local bad, total = 0, 0
	for open = 1, 5 do
		local data = { UnlockedIslands = {}, JungleUnlocked = open >= 2 }
		for i = 2, open do
			table.insert(data.UnlockedIslands, Islands.Order[i])
		end
		local isOpen = function(island)
			return Access.isOpen(island, data)
		end
		for _, lv in ipairs(LEVELS) do
			-- toutes les iles (meme fermees) recoivent un niveau : seule l'ouverture doit filtrer
			local levels = {}
			for _, island in ipairs(Islands.Order) do
				levels[island] = lv
			end
			for wk = 0, 51 do
				local t = MONDAY + wk * 7 * 86400
				local sp = Retention.weeklySpecies(Retention.openLevels(levels, isOpen), t)
				total += 1
				local ok = sp ~= nil
				if sp then
					local island = Islands.ofZone(Dex.speciesById(sp).Island)
					local e = SpawnProgression.entry(sp)
					ok = isOpen(island)
						and SpawnProgression.discoverable(sp, lv)
						and SpawnProgression.available(sp, e.MinDist, lv) -- atteignable en course (distance permise)
						and Variants.List[sp] ~= nil -- capturable (variantes de base presentes)
				end
				if not ok then
					bad += 1
				end
			end
			local pool = Retention.weeklyPool(levels, isOpen)
			local leak = false
			for _, sp in ipairs(pool) do
				if not isOpen(Islands.ofZone(Dex.speciesById(sp).Island)) then
					leak = true
				end
			end
			check(
				string.format("U4 : %d ile(s) ouverte(s), niveau %d : aucune espece d’une ile fermee", open, lv),
				not leak
			)
		end
	end
	check(string.format("U4 : animal de la semaine atteignable et capturable (%d cas)", total), bad == 0)
	-- sans filtre, une ile fermee avec niveau fuirait : le filtre est necessaire
	local leaky = Retention.weeklyPool({ Savanna = 1, Glacier = 99 })
	local hasGlacier = false
	for _, sp in ipairs(leaky) do
		hasGlacier = hasGlacier or Islands.ofZone(Dex.speciesById(sp).Island) == "Glacier"
	end
	local filtered = Retention.weeklyPool({ Savanna = 1, Glacier = 99 }, function(i)
		return i == "Savanna"
	end)
	check(
		"U4 : sans filtre l'ile fermee fuit (temoin), avec filtre jamais",
		hasGlacier and #filtered >= 1 and filtered[1] == "Zebra"
	)
end

-- U4 : serveur reel, ancienne sauvegarde avec trophee d'une ile fermee ------------------------------------------------
do
	local w = FakeServer.new({})
	local DataService = w.module("Services/DataService")
	local Progress = w.module("Services/Progress")
	local p = w.join(9820, "Ancien")
	w.advance(2)
	local data = DataService.data(p)
	data.Trophies = { Islands.LegacyFinal.Glacier }
	local levels = Progress.exploreLevels(data)
	check("U4 serveur : exploreLevels marque l'ile fermee « terminee » (cas reel)", levels.Glacier == 99)
	local wl = Progress.weekLevels(data)
	check("U4 serveur : weekLevels l'exclut", wl.Glacier == nil and wl.Savanna ~= nil)
	local v = Progress.view(p)
	local sp = v.WeekAnimal and v.WeekAnimal.Species
	check(
		"U4 serveur : bandeau = espece d'une ile ouverte",
		sp ~= nil and Access.isOpen(Islands.ofZone(Dex.speciesById(sp).Island), data)
	)
	check(
		"U4 serveur : vue OpenIslands = Savane seule",
		v.OpenIslands ~= nil and #v.OpenIslands == 1 and v.OpenIslands[1] == "Savanna"
	)
	local weights = Progress.weekWeights(data, nil)
	local boosted = next(weights or {})
	check(
		"U4 serveur : poids de course sur une espece atteignable",
		boosted ~= nil and Access.isOpen(Islands.ofZone(Dex.speciesById(boosted).Island), data)
	)
	check("U4 serveur : aucune erreur de thread", w.threadErrors() == 0)
end

-- U4 : ALBUM (silhouette « ? », ile a debloquer, aucune variante non possedee en vitrine) --------------------------------
do
	for open = 1, 5 do
		local openList = {}
		for i = 1, open do
			table.insert(openList, Islands.Order[i])
		end
		-- le joueur a vu (Seen) toutes les especes et possede le Buffle + une variante rare du Buffle
		local seenAll = {}
		for _, sp in ipairs(AlbumModel.species()) do
			table.insert(seenAll, sp.Id)
		end
		local rare
		for _, v in ipairs(Variants.List.Buffalo) do
			if v.Rarity == "Legendary" or v.Rarity == "Epic" then
				rare = v.Id
			end
		end
		local entries = AlbumModel.entries({
			Discovered = { "Buffalo" },
			Seen = seenAll,
			Variants = { "Buffalo_Base", rare },
			OpenIslands = openList,
		})
		local lockedOk, unlockedOk, vitrine = true, true, true
		for _, e in ipairs(entries) do
			local isOpen = table.find(openList, e.Island) ~= nil
			if not isOpen and not e.Captured then
				local d = AlbumModel.detail(e)
				lockedOk = lockedOk
					and e.Locked == true
					and e.Name == "?"
					and e.Badge == nil
					and e.TopRarity == nil
					and #AlbumModel.variantRows(e) == 0
					and d.Title == "?"
					and d.Lines[1]:find("Débloque l’île " .. e.IslandName, 1, true) ~= nil
			elseif isOpen then
				unlockedOk = unlockedOk and e.Locked ~= true
			end
			if not e.Captured and #AlbumModel.variantRows(e) > 0 then
				vitrine = false
			end
		end
		check(
			open .. " ile(s) : especes des iles fermees verrouillees (« ? », « Débloque l’île X »)",
			lockedOk
		)
		check(open .. " ile(s) : especes des iles ouvertes jamais verrouillees", unlockedOk)
		check(open .. " ile(s) : aucune variante en vitrine pour une espece non possedee", vitrine)
	end
	-- espece capturee d'une ile fermee (ancienne sauvegarde) : reste possedee, jamais retiree
	local e = AlbumModel.entries({ Discovered = { "Buffalo", "Goat" }, OpenIslands = { "Savanna" } })
	local goat
	for _, x in ipairs(e) do
		if x.Id == "Goat" then
			goat = x
		end
	end
	check("U4 : espece deja capturee d'une ile fermee reste visible", goat and goat.Captured and not goat.Locked)
	-- vue ancienne (sans OpenIslands) : comportement d'avant
	local old = AlbumModel.entries({ Discovered = { "Buffalo" } })
	local anyLocked = false
	for _, x in ipairs(old) do
		anyLocked = anyLocked or x.Locked == true
	end
	check("U4 : vue sans OpenIslands -> aucun verrou ajoute", not anyLocked)
end

print(string.format("retours3ui : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
