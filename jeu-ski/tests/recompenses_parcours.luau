--!nocheck
-- Récompenses vues par le joueur, dans l'émulateur sans monde (vrai serveur, vraie interface, DataStore factice) :
-- missions de la veille versées une seule fois (reconnexion, sauvegarde perdue, versement refusé, deux serveurs, minuit en jeu), pastille Missions,
-- « descente trop courte », licences ouvertes, distance des missions, messages 2 par 2.
-- EMU_ROOT=<dossier jeu-ski d'une autre révision> : mêmes contrôles sur cette révision (preuve qu'ils y échouent).
local H = require("./lib/harness")
local B = require("./lib/ui_emu")
local Shop = require("../tools/emu/lib/boutique")
local I, P, E = B.I, B.P, B.E
local DAY = 86400

local ctx = B.boot(Shop.boot({}))
B.floor(ctx)

-- Demain 10 h UTC, un mardi (la semaine ne change pas entre la veille et le lendemain).
ctx:run(3)
do
	local at = (math.floor(Shop.unix(ctx) / DAY) + 1) * DAY + 36000
	while (math.floor(at / DAY) + 3) % 7 ~= 1 do
		at += DAY
	end
	Shop.jumpTo(ctx, at, 600)
end
local function today(): number
	return math.floor(Shop.unix(ctx) / DAY)
end
local function week(): number
	return math.floor((today() + 3) / 7)
end

local READY = { ["daily.descents_3"] = true, ["daily.race_2"] = true, ["daily.race_podium"] = true } -- 200 + 300 + 400 pièces, 3 jetons, 530 XP
local function profile(opts)
	opts = opts or {}
	return {
		wallet = { coins = opts.coins or 1000, tokens = 0, xp = opts.xp or 500, reputation = 0 },
		progression = {
			tutorial = { status = opts.tutorial or "done", index = 12 },
			tutorialDone = opts.tutorial == nil or nil,
			tutorialRewarded = opts.tutorial == nil or nil,
			observedAction = true,
			firstDescents = 5,
			streak = if opts.streakTaken then { count = 1, lastDay = today() } else nil,
			missions = {
				dailyDay = opts.day or today(),
				weeklyWeek = opts.week or week(),
				active = opts.active or {},
				ready = opts.ready or {},
				claimed = {},
				done = {},
			},
		},
	}
end
local function wallet(pl)
	return Shop.profile(ctx, pl, "wallet")
end
local function missions(pl)
	return Shop.profile(ctx, pl, "progression").missions
end

-- Messages à l'écran : { inst, text, red }.
local function toasts(pl)
	local out = {}
	local gui = I.FindFirstChild(ctx:gui(pl), "SkiToasts")
	if gui then
		E.forDescendants(gui, function(d)
			if P(d).Name == "Toast" and not rawget(d, "_destroyed") then
				local label = ctx:findGui(pl, "Text", d)
				if label then
					table.insert(out, { inst = d, text = P(label).Text })
				end
			end
		end)
	end
	return out
end
-- Avance de `seconds` et relève les messages : seen = { { text, from, to } } dans l'ordre, peak = nombre maximal en même temps.
local function watch(pl, seconds: number)
	local seen, byInst, peak = {}, {}, 0
	local stop = ctx.w.now + seconds
	while ctx.w.now < stop do
		local now = toasts(pl)
		peak = math.max(peak, #now)
		for _, t in now do
			local e = byInst[t.inst]
			if not e then
				e = { from = ctx.w.now, inst = t.inst }
				byInst[t.inst] = e
				table.insert(seen, e)
			end
			e.text, e.to = t.text, ctx.w.now
		end
		ctx:run(0.1)
	end
	return seen, peak
end
local function matching(seen, pattern: string)
	local out = {}
	for _, e in seen do
		if string.find(e.text, pattern) then
			table.insert(out, e)
		end
	end
	return out
end
local function list(seen): string
	local t = {}
	for _, e in seen do
		table.insert(t, e.text)
	end
	return table.concat(t, " | ")
end
local function badge(pl): boolean
	local b = ctx:findGui(pl, "Badge", ctx:findGui(pl, "Nav_missions", I.FindFirstChild(ctx:gui(pl), "SkiMenu")))
	return b ~= nil and P(b).Visible == true
end
-- Arrivée : interface construite, tous les messages relevés depuis le début. locale fr par défaut (Locale.Default).
local function arrive(id: number, seed: any, seconds: number?)
	if seed then
		Shop.seed(ctx, id, seed)
	end
	local pl = ctx:join(id, "J" .. id, { locale = "fr-fr" })
	ctx:waitFor(function()
		return I.GetAttribute(pl.peer.localPlayer, "Ski_ProfileLoaded") == true and ctx:gui(pl) ~= nil and I.FindFirstChild(ctx:gui(pl), "SkiToasts") ~= nil
	end, 60)
	local seen, peak = watch(pl, seconds or 16)
	return pl, seen, peak
end
local function leave(pl)
	ctx:leave(pl)
	Shop.wait(ctx, 8)
end
local function report(pl, event: string, payload: any)
	ctx:onServer(function()
		return ctx:smod("ServerScriptService", "Missions").report(pl.sp, event, payload)
	end)
end

H.test("lendemain : 3 missions oubliées versées à l'arrivée, un seul message ; jamais une seconde fois", function()
	local seed = profile({ ready = table.clone(READY), day = today() - 1, streakTaken = true })
	local pl, seen, peak = arrive(5101, seed)
	local w = wallet(pl)
	H.eq(w.coins, 1900, "1000 + 900 pièces")
	H.eq(w.tokens, 3)
	H.eq(w.xp, 500 + 530)
	local said = matching(seen, "hier")
	H.eq(#said, 1, "un message : " .. list(seen))
	H.ok(string.find(said[1].text, "Récompenses d'hier : +900 ", 1, true) == 1, said[1].text)
	H.eq(#matching(seen, "^%+"), 0, "pas de second message de gain : " .. list(seen))
	H.ok(peak <= 2, "2 messages à la fois, relevé " .. peak)
	H.eq(#matching(seen, "^Niveau %d+ !"), 1, "le niveau gagné avec ces missions est annoncé : " .. list(seen))
	H.eq(next(missions(pl).owed or {}), nil)
	H.eq(seen[1], said[1], "ce message passe avant le niveau : " .. list(seen))
	-- requêtes répétées, événement de jeu, reconnexion
	Shop.invoke(ctx, pl, "RequestMissions")
	report(pl, "lift_ridden", {})
	H.eq(wallet(pl).coins, 1900)
	leave(pl)
	local again, seen2 = arrive(5101, nil, 10)
	H.eq(wallet(again).coins, 1900, "reconnexion : rien de plus")
	H.eq(#matching(seen2, "hier"), 0, list(seen2))
	leave(again)
end)

H.test("lendemain : message dans la langue enregistrée du joueur, pas dans celle par défaut", function()
	local seed: any = profile({ ready = table.clone(READY), day = today() - 1, streakTaken = true })
	seed.settings = { language = "en" }
	local pl, seen = arrive(5120, seed, 9)
	H.eq(#matching(seen, "^Yesterday's rewards: %+900 "), 1, list(seen))
	H.eq(#matching(seen, "^Level %d+!"), 1, list(seen))
	leave(pl)
end)

H.test("sauvegarde perdue après le versement (serveur planté) : l'ancien profil est rejoué, le total reste exact", function()
	local seed = profile({ ready = table.clone(READY), day = today() - 1, streakTaken = true })
	local pl = arrive(5102, seed, 4)
	H.eq(wallet(pl).coins, 1900)
	leave(pl)
	Shop.seed(ctx, 5102, seed) -- le stockage n'a jamais reçu l'état d'après versement
	local back = arrive(5102, nil, 6)
	H.eq(wallet(back).coins, 1900)
	leave(back)
	H.eq(Shop.stored(ctx, 5102).data.wallet.coins, 1900)
end)

H.test("DataStore en panne au départ du joueur : ni perte ni second versement une fois la panne finie", function()
	local pl = arrive(5121, profile({ ready = table.clone(READY), day = today() - 1, streakTaken = true }), 4)
	H.eq(wallet(pl).coins, 1900)
	Shop.store(ctx):outage(nil, { methods = { "UpdateAsync", "SetAsync" } })
	ctx:leave(pl)
	Shop.wait(ctx, 30)
	Shop.store(ctx):restore()
	Shop.wait(ctx, 90)
	local back = arrive(5121, nil, 6)
	H.eq(wallet(back).coins, 1900)
	leave(back)
	H.eq(Shop.stored(ctx, 5121).data.wallet.coins, 1900)
end)

H.test("versement refusé (solde plein) : la récompense reste due, puis elle est versée une fois", function()
	local max = ctx:smod("ReplicatedStorage", "Config", "Economy").MaxBalance.coins
	local pl = arrive(5103, profile({ coins = max, ready = { ["daily.race_2"] = true }, day = today() - 1, streakTaken = true }), 3)
	H.eq(wallet(pl).coins, max)
	leave(pl)
	local rec = Shop.stored(ctx, 5103)
	rec.data.wallet.coins = 1000
	Shop.seed(ctx, 5103, rec.data)
	local back = arrive(5103, nil, 3)
	H.eq(wallet(back).coins, 1300)
	Shop.invoke(ctx, back, "RequestMissions")
	H.eq(wallet(back).coins, 1300)
	leave(back)
end)

H.test("deux serveurs : le second reprend le profil après le premier, sans second versement", function()
	local ctx2 = Shop.secondServer(ctx, { clockSansCpu = true })
	local pl = arrive(5104, profile({ ready = table.clone(READY), day = today() - 1, streakTaken = true }), 3)
	H.eq(wallet(pl).coins, 1900)
	ctx:leave(pl)
	Shop.both(ctx, ctx2, 10)
	local other = ctx2:join(5104, "J5104")
	local PD2 = ctx2:smod("ServerScriptService", "PlayerData")
	H.ok(
		Shop.both(ctx, ctx2, 90, function()
			return PD2.isLoaded(other.sp)
		end),
		"profil chargé par le second serveur"
	)
	Shop.both(ctx, ctx2, 3)
	H.eq(PD2.get(other.sp, "wallet").coins, 1900)
	ctx2:leave(other)
	Shop.both(ctx, ctx2, 8)
end)

H.test("minuit en jeu : les missions prêtes sont versées au premier événement ; une réclamation tardive ne paie pas deux fois", function()
	local pl = arrive(5105, profile({ ready = table.clone(READY), streakTaken = true }), 6)
	H.eq(wallet(pl).coins, 1000)
	H.ok(badge(pl), "pastille : missions prêtes")
	Shop.jumpTo(ctx, (today() + 1) * DAY + 5, 60)
	-- réclamation juste après minuit, avant tout renouvellement : payée, puis plus due
	local _, ok = Shop.invoke(ctx, pl, "ClaimMission", "daily.race_2")
	H.eq(ok, true)
	report(pl, "lift_ridden", {})
	H.eq(wallet(pl).coins, 1900, "300 réclamées + les deux autres versées")
	local _, late = Shop.invoke(ctx, pl, "ClaimMission", "daily.descents_3")
	H.eq(late, false)
	local seen = watch(pl, 6)
	H.eq(#matching(seen, "Récompenses d'hier : %+600 "), 1, list(seen))
	H.eq(wallet(pl).coins, 1900)
	leave(pl)
end)

H.test("pastille : visible tant qu'il reste la série OU une mission prête ; texte de la récompense du jour cliquable", function()
	local pl, seen = arrive(5106, profile({ ready = { ["career.first_win"] = true } }), 7)
	H.ok(badge(pl), "à la connexion")
	local daily = matching(seen, "Récompense du jour")
	H.eq(#daily, 1, list(seen))
	H.eq(daily[1].text, "Récompense du jour à récupérer : 50 pièces (menu, Missions)")
	Shop.invoke(ctx, pl, "ClaimStreak")
	B.open(ctx, pl, "missions")
	H.ok(badge(pl), "une mission reste prête")
	B.close(ctx, pl)
	leave(pl)

	-- parcours au doigt : récupérer la série avec une mission prête, puis la mission
	local pl2 = arrive(5107, profile({ ready = { ["career.first_win"] = true } }), 1)
	local toast = nil
	ctx:waitFor(function()
		for _, t in toasts(pl2) do
			if string.find(t.text, "Récompense du jour") then
				toast = t.inst
			end
		end
		return toast ~= nil
	end, 15)
	ctx:run(0.5)
	local tap = toast and ctx:findGui(pl2, "Open", toast)
	H.ok(tap, "message touchable")
	ctx:click(tap) -- l'émulateur ne mesure pas les textes : ce message a une hauteur nulle, l'appui à l'écran n'est pas simulable
	ctx:run(1.5)
	local menu = I.FindFirstChild(ctx:gui(pl2), "SkiMenu")
	local claim = ctx:findGui(pl2, "StreakClaim", menu)
	H.ok(claim, "le toucher ouvre Missions")
	B.J.press(ctx, pl2, claim)
	ctx:run(1.5)
	H.eq(wallet(pl2).coins, 1050)
	H.ok(badge(pl2), "série prise, mission encore prête")
	local card = ctx:findGui(pl2, "Mission_career.first_win", menu)
	local btn = ctx:findGui(pl2, "Claim", card)
	P(ctx:findGui(pl2, "MissionsScroll", menu)).CanvasPosition = B.Kit.Vector2 and B.Kit.Vector2.new(0, 0) or P(ctx:findGui(pl2, "MissionsScroll", menu)).CanvasPosition
	ctx:click(btn)
	ctx:run(1.5)
	H.eq(wallet(pl2).coins, 1350)
	H.ok(not badge(pl2), "plus rien à prendre")
	-- une mission devient prête : la pastille revient
	ctx:onServer(function()
		ctx:smod("ServerScriptService", "PlayerData").update(pl2.sp, "progression", function(sec)
			sec.missions.active = { ["daily.lifts_5"] = { step = 1, progress = 4 } }
		end)
	end)
	report(pl2, "lift_ridden", {})
	ctx:run(1)
	H.ok(badge(pl2), "mission devenue prête")
	leave(pl2)
end)

H.test("descente à peine entamée : aucun message ; descente vraiment entamée : message sans couleur ni son d'erreur, rien de versé", function()
	local pl = arrive(5108, profile({ streakTaken = true }), 8)
	local before = wallet(pl).coins
	local results = ctx:listen(pl, "DescentResult")
	local function finish(distance: number, fraction: number)
		ctx:onServer(function()
			local Api = ctx:smod("ServerScriptService", "Glisse", "DescentApi")
			Api.descentFinished:fire(pl.sp, { trackId = "verte_petitpas", valid = true, distance = distance, fraction = fraction, durationSec = 3, avgSpeed = 10, reason = "off_track" }, nil)
		end)
	end
	finish(0, 0)
	finish(35, 0.3)
	finish(200, 0.1)
	local seen = watch(pl, 2)
	H.eq(#results, 0, "aucun envoi")
	H.eq(#seen, 0, list(seen))
	finish(250, 0.2)
	ctx:run(0.5)
	local now = toasts(pl)
	H.eq(#now, 1)
	H.eq(now[1].text, "Descente trop courte : pas de récompense")
	local tint = nil
	E.forDescendants(now[1].inst, function(d)
		if rawget(d, "_c") == "ImageLabel" and tint == nil then
			tint = P(d).ImageColor3
		end
	end)
	H.ok(tint == nil or tint.G > 0.9, "carte non rouge")
	H.eq(wallet(pl).coins, before)
	leave(pl)
end)

H.test("prime de tutoriel : le niveau et les pistes ouvertes sont annoncés, sans « Encore N XP » juste après", function()
	local Prog = ctx:smod("ReplicatedStorage", "Config", "Progression")
	local pl, seen0 = arrive(5109, profile({ xp = Prog.totalXpForLevel(5) - 10, tutorial = "active", streakTaken = true }), 3)
	H.eq(#matching(seen0, "Niveau"), 0)
	ctx:fire(pl, "SetTutorialState", "done", 12)
	local UIS = ctx:findGui(pl, "SkipAll", I.FindFirstChild(ctx:gui(pl), "SkiTutorial"))
	if UIS then
		B.J.press(ctx, pl, UIS)
	end
	local seen = watch(pl, 14)
	H.eq(Prog.levelFromXp(wallet(pl).xp), 5)
	local level = matching(seen, "Niveau 5 !")
	H.eq(#level, 1, list(seen))
	H.ok(string.find(level[1].text, "Pistes bleues ouvertes !", 1, true) ~= nil, level[1].text)
	H.eq(#matching(seen, "Encore"), 0, list(seen))
	leave(pl)
end)

H.test("niveau 3 en jeu : « Snowpark ouvert ! » ; sans ouverture, l'objectif suivant est bien montré à l'arrivée", function()
	local Prog = ctx:smod("ReplicatedStorage", "Config", "Progression")
	local pl, seen0 = arrive(5110, profile({ xp = Prog.totalXpForLevel(3) - 5, streakTaken = true, ready = { ["daily.race_2"] = true } }), 8)
	H.eq(#matching(seen0, "Encore %d+ XP"), 1, list(seen0))
	Shop.invoke(ctx, pl, "ClaimMission", "daily.race_2")
	local seen = watch(pl, 9)
	H.eq(#matching(seen, "Snowpark ouvert !"), 1, list(seen))
	leave(pl)
end)

H.test("mission de distance : l'écran dit la distance du compteur ; cible courte pour un débutant ; mission en cours intacte", function()
	local KEY = "daily.distance_8km"
	local pl = arrive(5111, profile({ streakTaken = true, active = { [KEY] = { step = 1, progress = 7000 } } }), 3)
	B.open(ctx, pl, "missions")
	local function title(who)
		local card = ctx:findGui(who, "Mission_" .. KEY, I.FindFirstChild(ctx:gui(who), "SkiMenu"))
		return card and P(ctx:findGui(who, "Title", card)).Text
	end
	H.eq(title(pl), "Parcourir 2,2 km")
	B.close(ctx, pl)
	report(pl, "descent_finished", { distance = 1000 })
	H.eq(missions(pl).ready[KEY], true, "7 000 déjà faits + 1 000")
	local seen = watch(pl, 6)
	H.eq(#matching(seen, "Mission terminée : Parcourir 2,2 km"), 1, list(seen))
	leave(pl)
	-- nouveau tirage pour un débutant et pour un joueur de niveau 9
	local Cfg = ctx:smod("ReplicatedStorage", "Config", "Missions")
	local Prog = ctx:smod("ReplicatedStorage", "Config", "Progression")
	local function drawn(): boolean
		for _, m in Cfg.pickDaily(today()) do
			if m.id == KEY then
				return true
			end
		end
		return false
	end
	while not drawn() do
		Shop.jumpTo(ctx, (today() + 1) * DAY + 36000, 600)
	end
	for level, expected in { [4] = { 4000, "Parcourir 1,1 km" }, [9] = { 8000, "Parcourir 2,2 km" } } do
		local who = arrive(5111 + level, profile({ xp = Prog.totalXpForLevel(level), streakTaken = true, day = today() - 1 }), 2)
		local _, view = Shop.invoke(ctx, who, "RequestMissions")
		for _, m in view.missions do
			if m.id == KEY then
				H.eq(m.target, expected[1], "niveau " .. level)
			end
		end
		B.open(ctx, who, "missions")
		H.eq(title(who), expected[2])
		B.close(ctx, who)
		leave(who)
	end
end)

H.test("après une course : missions regroupées, 2 messages à la fois, aucun périmé ; un refus passe tout de suite", function()
	local pl = arrive(5130, profile({ streakTaken = true }), 9)
	local t0 = ctx.w.now
	ctx:onServer(function()
		local R = ctx:smod("ServerScriptService", "RemoteRouter")
		local Names = ctx:smod("ReplicatedStorage", "Remotes", "Definitions").Names
		R.fire(Names.ProgressionChanged, pl.sp, { level = 3, levelsGained = { 2, 3 }, ranksReached = {}, newLicenses = { "park" } })
		R.fire(Names.AchievementUnlocked, pl.sp, { id = "first_race", titleKey = "ach.first_race.title", descKey = "ach.first_race.desc", item = "x", delivered = true })
		R.fire(Names.MissionReady, pl.sp, { id = "career.first_win", kind = "career", titleKey = "mission.career.first_win.title", reward = {} })
		R.fire(Names.MissionReady, pl.sp, { id = "daily.race_podium", kind = "daily", titleKey = "mission.daily.race_podium.title", reward = {} })
		R.fire(Names.LiveReady, pl.sp, { daily = true })
		R.fire(Names.WalletChanged, pl.sp, { coins = 1321, tokens = 1, xp = 577 }, { coins = 321, tokens = 1, xp = 77 }, "race")
		R.fire(Names.Notify, pl.sp, "race.error.not_loaded")
	end)
	local seen, peak = watch(pl, 25)
	H.eq(peak, 2, "à la fois : " .. list(seen))
	H.eq(#matching(seen, "2 missions terminées : à récupérer"), 1, list(seen))
	H.eq(#matching(seen, "Mission terminée"), 0, list(seen))
	H.eq(#matching(seen, "^%+321 Pièces"), 1, "compteur animé jusqu'au total : " .. list(seen))
	H.eq(#matching(seen, "Snowpark ouvert !"), 1, list(seen))
	for _, e in seen do
		H.ok(e.from - t0 < 14, ("« %s » affiché après %.0f s"):format(e.text, e.from - t0))
	end
	-- écran plein, puis un refus
	ctx:onServer(function()
		local R = ctx:smod("ServerScriptService", "RemoteRouter")
		local Names = ctx:smod("ReplicatedStorage", "Remotes", "Definitions").Names
		for i = 1, 4 do
			R.fire(Names.ProgressionChanged, pl.sp, { level = 10 + i, levelsGained = { 10 + i }, ranksReached = {} })
		end
		R.fire(Names.Notify, pl.sp, "cle.inconnue")
	end)
	local quick = watch(pl, 0.6)
	H.eq(#matching(quick, "Action impossible"), 1, "le refus s'affiche sans attendre : " .. list(quick))
	local rest = watch(pl, 14)
	for i = 1, 4 do
		H.ok(#matching(quick, "Niveau " .. 10 + i) + #matching(rest, "Niveau " .. 10 + i) >= 1, "le message chassé revient : " .. list(rest))
	end
	leave(pl)
end)

H.test("aucune erreur de script", function()
	local out = {}
	for _, e in ctx.w.errors do
		table.insert(out, tostring(e.msg))
	end
	H.eq(#out, 0, table.concat(out, " | "))
end)

H.finish("recompenses_parcours")
