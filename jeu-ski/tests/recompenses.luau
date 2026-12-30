-- Récompenses jamais perdues, jamais versées deux fois, annoncées sans bruit : logique pure (missions de la veille, cible de distance,
-- file des messages, licences ouvertes, « descente trop courte »). Parcours complet du joueur : tests/recompenses_parcours.luau.
local H = require("./lib/harness")
local Missions = require("../src/ReplicatedStorage/Config/Missions")
local Economy = require("../src/ReplicatedStorage/Config/Economy")
local Progression = require("../src/ReplicatedStorage/Config/Progression")
local DescentConfig = require("../src/ReplicatedStorage/Config/Descent")
local UI = require("../src/ReplicatedStorage/Config/UI")
local Locale = require("../src/ReplicatedStorage/Config/Locale")
local MissionsCore = require("../src/ServerScriptService/Missions/MissionsCore")
local DescentRewards = require("../src/ServerScriptService/Descent/DescentRewards")
local DescentModel = require("../src/ReplicatedStorage/Shared/UI/DescentModel")
local MissionsModel = require("../src/ReplicatedStorage/Shared/UI/MissionsModel")
local RewardModel = require("../src/ReplicatedStorage/Shared/UI/RewardModel")
local Text = require("../src/ReplicatedStorage/Shared/UI/Text")
local ToastQueue = require("../src/ReplicatedStorage/Shared/UI/ToastQueue")
local Registry = require("../tools/lib/track_registry")
Locale.merge(require("../src/ReplicatedStorage/Config/LocaleUI"))

local DAY = 86400
local MONDAY = 1796601600 -- lundi 2026-12-07 00:00 UTC
local core = MissionsCore.new({ Missions = Missions, Economy = Economy, Progression = Progression })
local function ctxAt(level: number)
	local licenses = {}
	for id in Progression.Licenses do
		if Progression.licenseUnlocked(id, level) then
			table.insert(licenses, id)
		end
	end
	return core:context(level, licenses, 0)
end
local function firstActive(state: any, kind: string): string
	local ids = {}
	for id in state.active do
		if core.byId[id].kind == kind then
			table.insert(ids, id)
		end
	end
	table.sort(ids)
	return ids[1]
end
local function finishMission(state: any, id: string)
	state.active[id], state.ready[id], state.done[id] = nil, true, true
end

H.test("jour suivant : les quotidiennes prêtes deviennent dues, datées du jour où elles ont été gagnées ; les autres s'effacent", function()
	local s = core:newState()
	core:refresh(s, MONDAY + DAY + 100, ctxAt(5)) -- mardi
	local day = s.dailyDay
	local id = firstActive(s, "daily")
	finishMission(s, id)
	core:refresh(s, MONDAY + 2 * DAY + 100, ctxAt(5))
	local owed = core:owedList(s)
	H.eq(#owed, 1)
	H.eq(owed[1].id, id)
	H.eq(owed[1].period, day)
	H.eq(owed[1].amounts.coins, core.byId[id].reward.coins, "montant de la config, sans multiplicateur")
	H.eq(core:owedWhen(owed, MONDAY + 2 * DAY + 100), "yesterday")
	H.eq(core:owedWhen(owed, MONDAY + 4 * DAY + 100), "past", "« hier » seulement si c'était hier")
	core:refresh(s, MONDAY + 2 * DAY + 200, ctxAt(5))
	H.eq(#core:owedList(s), 1, "une relecture n'ajoute rien")
end)

H.test("semaine suivante : hebdomadaire prête due, avec l'index de sa semaine ; en cours ou réclamée : rien", function()
	local s = core:newState()
	core:refresh(s, MONDAY + 100, ctxAt(5))
	local week = s.weeklyWeek
	local id = firstActive(s, "weekly")
	finishMission(s, id)
	local other = firstActive(s, "weekly")
	finishMission(s, other)
	H.ok(core:claim(s, other, function() end))
	core:refresh(s, MONDAY + 7 * DAY + 100, ctxAt(5))
	local owed = core:owedList(s)
	H.eq(#owed, 1, "la réclamée n'est pas reversée")
	H.eq(owed[1].id .. owed[1].period, id .. week)
	H.eq(core:owedWhen(owed, MONDAY + 7 * DAY + 100), "week")
end)

H.test("ancienne sauvegarde (sans owed ni targets), entrées illisibles, solde longtemps plein : ni erreur ni croissance", function()
	local s: any = { dailyDay = 1, weeklyWeek = 1, active = {}, ready = { ["daily.race_2"] = true, ["career.first_win"] = true }, claimed = {}, done = {} }
	core:refresh(s, MONDAY, ctxAt(5))
	H.eq(#core:owedList(s), 1)
	H.eq(s.ready["career.first_win"], true, "la carrière reste à réclamer")
	s.owed.x, s.owed.y, s.owed.z = 5, { id = "daily.disparue", period = 3 }, { id = "daily.race_2", period = 0 / 0 }
	H.eq(#core:owedList(s), 1)
	s.owed = nil
	for d = 1, 60 do
		core:refresh(s, MONDAY + d * DAY, ctxAt(5))
		finishMission(s, firstActive(s, "daily"))
		if d == 52 then
			finishMission(s, firstActive(s, "weekly"))
		end
	end
	local n, weekly = 0, 0
	for _, e in s.owed do
		n += 1
		weekly += if core.byId[e.id].kind == "weekly" then 1 else 0
	end
	H.eq(n, MissionsCore.MaxOwed)
	H.eq(weekly, 1, "une hebdomadaire récente passe avant des quotidiennes plus vieilles")
end)

-- Jour où « Parcourir N km » est tirée.
local function distanceDay(level: number): (any, number)
	for d = 0, 60 do
		local s = core:newState()
		core:refresh(s, MONDAY + d * DAY, ctxAt(level))
		if s.active["daily.distance_8km"] then
			return s, MONDAY + d * DAY
		end
	end
	error("mission de distance jamais tirée")
end
local function viewOf(s: any, id: string): any
	for _, e in core:view(s) do
		if e.id == id then
			return e
		end
	end
	return nil
end

H.test("distance : cible courte sous le niveau 9, fixée pour la journée ; au niveau 9 et pour une mission déjà en cours, celle de la config", function()
	local ID = "daily.distance_8km"
	local s, at = distanceDay(3)
	H.eq(viewOf(s, ID).target, 4000)
	core:refresh(s, at + 100, ctxAt(12))
	H.eq(viewOf(s, ID).target, 4000, "monter de niveau ne rallonge pas la mission du jour")
	core:onEvent(s, "descent_finished", { distance = 3999 })
	H.eq(s.ready[ID], nil)
	core:onEvent(s, "descent_finished", { distance = 1 })
	H.eq(s.ready[ID], true)
	H.eq(viewOf(s, ID).target, 4000, "prête : le titre garde la distance parcourue")
	core:refresh(s, at + DAY, ctxAt(12))
	H.eq(s.targets[ID], nil, "effacée avec la mission")
	local expert = distanceDay(9)
	H.eq(viewOf(expert, ID).target, 8000)
	-- sauvegarde d'avant : mission en cours, 5 000 studs déjà faits, pas de champ targets
	local old: any = { dailyDay = math.floor(at / DAY), weeklyWeek = s.weeklyWeek, active = { [ID] = { step = 1, progress = 5000 } }, ready = {}, claimed = {}, done = {} }
	core:refresh(old, at, ctxAt(3))
	H.eq(viewOf(old, ID).target, 8000)
	H.eq(viewOf(old, ID).progress, 5000)
	core:onEvent(old, "descent_finished", { distance = 3000 })
	H.eq(old.ready[ID], true)
	for _, bad in { -1, 0, 0 / 0, 1e9, "4000", true } do
		H.eq(viewOf({ active = { [ID] = { step = 1, progress = 0 } }, ready = {}, targets = { [ID] = bad } }, ID).target, 8000, "cible sauvegardée invalide")
	end
end)

H.test("distance : le titre dit ce que le compteur affiche, dans les 6 langues", function()
	local text = Text.new(Locale)
	local function title(id: string, target: number, lang: string): string
		return text:t(core.byId[id].titleKey, lang, MissionsModel.titleParams(target, UI.Hud.StudToMeter, lang))
	end
	H.eq(title("daily.distance_8km", 8000, "fr"), "Parcourir 2,2 km")
	H.eq(title("daily.distance_8km", 4000, "en"), "Ride 1.1 km")
	H.eq(title("weekly.distance_20km", 20000, "de"), "5,6 km zurücklegen")
	H.eq(MissionsModel.titleParams(1000, 0.28, "fr").distance, "280 m")
	H.eq(MissionsModel.titleParams(10000, 0.3, "fr").distance, "3 km")
	H.eq(MissionsModel.titleParams("x", 0.28, "fr").distance, "0 m")
	for _, m in core.byId do
		for _, lang in Locale.Languages do
			local s = title(m.id, m.steps[#m.steps].target, lang)
			H.ok(not string.find(s, "{", 1, true), m.id .. " " .. lang .. " : " .. s)
			local sum = m.steps[1].mode == "sum" and m.steps[1].event == "descent_finished"
			H.ok(sum or not string.find(s, "%d km"), "distance écrite en dur : " .. s)
			H.ok(utf8.len(s) <= UI.LengthLimits.title, "longueur : " .. s)
		end
	end
end)

H.test("descente trop courte : silence sous 40 studs ou 15 % de la piste, information sans son d'erreur au-delà", function()
	local floor = DescentConfig.TooShortNotice
	local function result(distance: any, fraction: any, more: any?): any
		local s = { valid = true, trackId = "verte_petitpas", distance = distance, fraction = fraction }
		for k, v in more or {} do
			(s :: any)[k] = v
		end
		return DescentRewards.result(s, nil, nil, floor)
	end
	H.eq(result(0, 0), nil)
	H.eq(result(39, 0.3), nil)
	H.eq(result(300, 0.14), nil)
	H.eq(result(0 / 0, nil), nil)
	H.eq(result(0, 0, { cooldownSec = 20 }).reason, "cooldown", "un délai en cours reste annoncé")
	local real = result(200, 0.2)
	H.eq(real.reason, "too_short")
	H.eq(real.rewarded, false)
	H.eq(real.coins + real.xp + real.tokens, 0)
	local msgs = DescentModel.messages(DescentModel.normalize(real))
	H.eq(#msgs, 1)
	H.eq(msgs[1].key, "descent.result.too_short")
	H.eq(msgs[1].sound, nil)
end)

H.test("licences : annoncées si un contenu existe derrière ; textes dans les 6 langues", function()
	local p = RewardModel.progression({ level = 5, levelsGained = { 3, 4, 5 }, newLicenses = { "park", "blue", 4, "<b>", "x.y" } })
	H.eq(table.concat(p.licenses, ","), "park,blue")
	H.eq(RewardModel.progression({ newLicenses = {} }).licenses, nil)
	local content = {}
	for _, def in Registry.all() do
		if not def.devOnly then
			content[Progression.TrackLicense[def.difficulty]] = true
			content.night = content.night or def.night == true
		end
	end
	for id, lic in Progression.Licenses do
		if lic.minLevel > 1 then
			H.eq(Locale.Strings["ui.progress.open_" .. id .. ".label"] ~= nil, content[id] == true, "annonce de " .. id)
		end
	end
end)

H.test("missions de la veille : leur versement ne fait pas de second message de gain", function()
	H.eq(next(RewardModel.gains({ coins = 900 }, "mission:late.daily.race_2")), nil)
	H.eq(RewardModel.gains({ coins = 900 }, "mission:daily.race_2").coins, 900)
	H.eq(MissionsModel.normalizeSettled({ when = "x", granted = {} }).when, "past")
	H.eq(MissionsModel.normalizeSettled({ when = "week" }), nil)
end)

-- File des messages -------------------------------------------------------------------------------------------------
local function drain(q: any, from: number, step: number, life: number)
	local shownAt, peak, now, ends = {}, 0, from, {}
	for _ = 1, 200 do
		for item, t in ends do
			if now >= t then
				q:done(item)
				ends[item] = nil
			end
		end
		local item = q:take(now)
		while item do
			table.insert(shownAt, { text = item.text, at = now })
			ends[item] = now + life
			item = q:take(now)
		end
		peak = math.max(peak, #q.visible)
		now += step
	end
	return shownAt, peak
end

H.test("file : 6 messages en une seconde, 2 à la fois, tous lus, dans l'ordre", function()
	local q = ToastQueue.new(UI.Toast)
	for i = 1, 6 do
		q:push({ text = "m" .. i }, 0.1 * i)
		q:take(0.1 * i)
	end
	H.eq(#q.visible, 2)
	q.visible = {}
	local shown, peak = drain(q, 1, 0.1, 3.7)
	H.eq(peak, 2)
	H.eq(#shown, 4)
	H.eq(shown[1].text .. shown[4].text, "m3m6")
end)

H.test("file bornée ; message trop vieux abandonné (et signalé) ; l'écran de chargement ne périme rien", function()
	local q = ToastQueue.new(UI.Toast)
	local dropped = 0
	for i = 1, 40 do
		q:push({
			text = "m" .. i,
			onDrop = function()
				dropped += 1
			end,
		}, 0)
	end
	H.eq(#q.queue, UI.Toast.MaxQueue)
	H.eq(dropped, 40 - UI.Toast.MaxQueue)
	q:hold(100)
	H.eq(q:take(101).text, "m36")
	H.eq(q:take(100 + UI.Toast.StaleSeconds + 0.1), nil)
	H.eq(#q.queue, 0)
	H.eq(dropped, 39)
	H.ok(UI.Toast.StaleSeconds + UI.Anim.ToastSeconds < 30, "jamais de message périmé 30 s plus tard")
end)

H.test("erreur : passe devant et prend la place du plus ancien ; à peine affiché, il revient ensuite", function()
	local q = ToastQueue.new(UI.Toast)
	q:push({ text = "a" }, 0)
	q:push({ text = "b" }, 0)
	q:take(0)
	q:take(0)
	q:push({ text = "c" }, 0.5)
	q:push({ text = "refus", isError = true }, 0.5)
	H.eq(q:evict(0.5).text, "a")
	H.eq(q:take(0.5).text, "refus")
	H.eq(q:evict(0.5), nil)
	H.eq(q.queue[1].text, "a", "chassé avant d'être lu : retour en tête")
	H.eq(q.queue[2].text, "c")
	local lu = ToastQueue.new(UI.Toast)
	lu:push({ text = "a" }, 0)
	lu:push({ text = "b" }, 0)
	lu:take(0)
	lu:take(0)
	lu:push({ text = "refus", isError = true }, 2)
	H.eq(lu:evict(2).text, "a")
	H.eq(#lu.queue, 1, "déjà lu : ne revient pas")
end)

H.test("même clé ou même texte en attente : une seule place, le contenu le plus récent", function()
	local q = ToastQueue.new(UI.Toast)
	q:push({ text = "+10", key = "gains" }, 0)
	q:push({ text = "x" }, 0)
	q:push({ text = "+30", key = "gains" }, 5)
	q:push({ text = "x" }, 5)
	H.eq(#q.queue, 2)
	H.eq(q.queue[1].text, "+30")
	H.eq(q.queue[1].at, 0, "l'attente compte depuis la première demande")
end)

H.finish("recompenses")
