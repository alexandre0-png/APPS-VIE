--!nocheck
-- Campagne « saison » : le temps long. L'horloge virtuelle saute des heures, des jours et une semaine (World:jump) pendant que
-- les joueurs sont connectés ou absents ; le DataStore et la Marketplace sont ceux de tools/emu/lib/platform.luau.
-- Ce qu'elle prouve : série de connexion (jours consécutifs, jour manqué), défi du jour, course de la semaine, récompense de rang
-- de la semaine écoulée, missions quotidiennes et hebdomadaires, événements planifiés, week-end double XP, passage de minuit UTC
-- et du lundi, récompenses de saison réclamées une seule fois. La fin de saison est dans la campagne « saison_bascule ».
-- Départ : mardi 23 décembre 2025, 14 h 26 UTC. 2 joueurs : Alice (revient, a déjà joué cette semaine), Bruno (nouveau).
local Kit = require("../kit")
local B = require("../lib/boutique")
local E = Kit.E

local Season = require("../../../src/ReplicatedStorage/Config/Season")
local Progression = require("../../../src/ReplicatedStorage/Config/Progression")
local Economy = require("../../../src/ReplicatedStorage/Config/Economy")

local PLATFORM = E.newPlatform()
local DAY = 86400
local STREAK = Progression.Streak.rewards

local function coins(ctx, pl): number
	return B.profile(ctx, pl, "wallet").coins
end

return {
	id = "saison",
	title = "Temps long : série, défis, missions, événements, minuit, lundi, récompenses de saison",
	boot = B.boot({ platform = PLATFORM }),
	run = function(ctx)
		local ds = B.store(ctx)
		local mk = B.market(ctx)
		local b = ctx:join(1002, "Bruno")
		B.ready(ctx)
		ctx:step("démarrage : profil de Bruno chargé", B.waitLoaded(ctx, b, 30))
		local day0 = math.floor(B.unix(ctx) / DAY)
		ctx:step("démarrage : mardi 23 décembre 2025 (UTC)", B.weekday(ctx) == 2, B.date(ctx))
		-- Le défi du jour et la course de la semaine sont lus par le client de Bruno (RequestLive) : ils servent à préparer
		-- le profil d'Alice, qui « a déjà joué » aujourd'hui (défi du jour fait, temps posé sur la course de la semaine).
		local okLive, live = B.invoke(ctx, b, "RequestLive")
		ctx:step("démarrage : RequestLive donne le défi du jour et la course de la semaine", okLive and type(live) == "table" and live.daily ~= nil and live.weekly ~= nil)
		local week0 = live.weekly.week
		local boardName = ("LiveWR1_W%d_%s"):format(week0, live.weekly.trackId)
		for key, ms in { ["1001"] = 85500, ["2001"] = 80100, ["2002"] = 90000, ["2003"] = 99000 } do
			ds:put(boardName, "global", key, ms, true)
		end
		B.seed(ctx, 1001, {
			wallet = { coins = 1000 },
			progression = {
				season = { id = "S1", points = 780, premium = false, claimedFree = {}, claimedPremium = {}, day = day0, dayPoints = 0 },
				streak = { count = 3, lastDay = day0 - 1 },
				live = {
					daily = { day = math.floor(B.unix(ctx) / DAY), trackId = live.daily.trackId, done = true, claimed = false },
					weekly = { week = week0, trackId = live.weekly.trackId, best = 85.5, claimed = false },
				},
			},
		})
		local a, okA = B.join(ctx, 1001, "Alice")
		ctx:step("démarrage : Alice revient (profil existant : 780 points de saison, série de 3 jours)", okA)
		local announces = ctx:listen(b, "EventAnnounce")

		ctx:section("serie", "Série de connexion : 4e jour consécutif, une seule réclamation par jour, premier jour d'un nouveau joueur", function()
			local okV, view = B.invoke(ctx, a, "RequestStreak")
			ctx:step(
				"Alice : série de 3, 4e jour à réclamer, récompense annoncée = barème",
				okV and view.count == 3 and view.claimedToday == false and view.nextCount == 4 and view.nextReward == STREAK[4],
				okV and ("%d → %d, %d pièces"):format(view.count, view.nextCount, view.nextReward)
			)
			ctx:step("prochaine remise à zéro annoncée = minuit UTC", okV and view.resetAt == B.nextMidnight(ctx))
			local c0 = coins(ctx, a)
			local r1, r2 = B.invokeTwice(ctx, a, "ClaimStreak")
			ctx:run(0.5)
			local okCount = (type(r1) == "table" and r1.ok and 1 or 0) + (type(r2) == "table" and r2.ok and 1 or 0)
			ctx:step(
				"double clic : une seule réclamation acceptée, +" .. STREAK[4] .. " pièces une seule fois",
				okCount == 1 and coins(ctx, a) - c0 == STREAK[4],
				("%d acceptée(s), +%d"):format(okCount, coins(ctx, a) - c0)
			)
			ctx:run(1.5)
			local okC, rC = B.invoke(ctx, a, "ClaimStreak")
			ctx:step(
				"nouvelle tentative le même jour : « already_claimed », rien de versé",
				okC and rC.ok == false and rC.reason == "already_claimed" and coins(ctx, a) - c0 == STREAK[4],
				okC and rC.reason
			)
			local okV2, view2 = B.invoke(ctx, a, "RequestStreak")
			ctx:step("vue : série de 4, réclamée aujourd'hui", okV2 and view2.count == 4 and view2.claimedToday == true)
			local okB, rB = B.invoke(ctx, b, "ClaimStreak")
			ctx:step("Bruno (nouveau) : 1er jour, +" .. STREAK[1] .. " pièces", okB and rB.ok == true and coins(ctx, b) == STREAK[1], okB and tostring(rB.reason))
		end)

		ctx:section("direct", "Défi du jour et course de la semaine : récompense une fois, refus sans participation", function()
			local c0, xp0 = coins(ctx, a), B.profile(ctx, a, "wallet").xp
			-- Le serveur garde 60 s en cache le classement lu au démarrage (vide à ce moment-là) : on attend son expiration.
			B.wait(ctx, 61)
			B.invoke(ctx, a, "RequestLive") -- relecture du classement partagé, en arrière-plan
			B.wait(ctx, 4)
			local okV, v = B.invoke(ctx, a, "RequestLive")
			ctx:step(
				"vue d'Alice : défi du jour fait, temps de la semaine 85,5 s, rang 2 au classement partagé",
				okV and v.daily.done == true and v.daily.claimed == false and v.weekly.best == 85.5 and v.weekly.rank == 2 and #v.weekly.board == 4,
				okV and ("rang %s, %d ligne(s)"):format(tostring(v.weekly.rank), #v.weekly.board)
			)
			local r1, r2 = B.invokeTwice(ctx, a, "ClaimLive", "daily")
			ctx:run(0.5)
			local w = B.profile(ctx, a, "wallet")
			ctx:step(
				"défi du jour : double clic, récompense versée une seule fois (+80 pièces, +80 XP)",
				w.coins - c0 == Economy.LiveRewards.dailyChallenge.coins and w.xp - xp0 == Economy.LiveRewards.dailyChallenge.xp,
				("+%d pièces, +%d XP ; réponses %s / %s"):format(w.coins - c0, w.xp - xp0, tostring(type(r1) == "table" and r1.ok), tostring(type(r2) == "table" and r2.ok))
			)
			local okD, rD = B.invoke(ctx, a, "ClaimLive", "daily")
			ctx:step("défi du jour : 2e réclamation refusée « claimed »", okD and rD.ok == false and rD.reason == "claimed", okD and rD.reason)
			local c1 = coins(ctx, a)
			local okW, rW = B.invoke(ctx, a, "ClaimLive", "weekly")
			ctx:step("course de la semaine : +200 pièces", okW and rW.ok == true and coins(ctx, a) - c1 == Economy.LiveRewards.weeklyRace.coins, okW and tostring(rW.reason))
			local okW2, rW2 = B.invoke(ctx, a, "ClaimLive", "weekly")
			ctx:step(
				"course de la semaine : 2e réclamation refusée",
				okW2 and rW2.ok == false and rW2.reason == "claimed" and coins(ctx, a) - c1 == Economy.LiveRewards.weeklyRace.coins,
				okW2 and rW2.reason
			)
			local okR, rR = B.invoke(ctx, a, "ClaimLive", "rank")
			ctx:step("récompense de rang : rien à réclamer tant que la semaine n'est pas finie", okR and rR.ok == false and rR.reason == "no_rank", okR and rR.reason)
			local cb = coins(ctx, b)
			local okB, rB = B.invoke(ctx, b, "ClaimLive", "daily")
			local okB2, rB2 = B.invoke(ctx, b, "ClaimLive", "weekly")
			ctx:step(
				"Bruno n'a rien joué : défi et course refusés « not_done », rien de versé",
				okB and rB.ok == false and rB.reason == "not_done" and okB2 and rB2.ok == false and rB2.reason == "not_done" and coins(ctx, b) == cb
			)
		end)

		ctx:section("recompenses", "Récompenses de saison : palier atteint réclamé une fois, palier non atteint ou premium refusé", function()
			local okP, p = B.invoke(ctx, a, "SeasonPreview")
			ctx:step(
				"aperçu : saison S1, 780 points = palier 5, piste premium fermée",
				okP and p.id == "S1" and p.points == 780 and p.tier == 5 and p.premium == false,
				okP and ("palier %s"):format(tostring(p.tier))
			)
			local c0 = coins(ctx, a)
			local okC, rC = B.invoke(ctx, a, "SeasonClaim", "free", 1)
			ctx:step("palier gratuit 1 : +" .. Season.Free[1].coins .. " pièces", okC and rC.ok == true and coins(ctx, a) - c0 == Season.Free[1].coins, okC and tostring(rC.err))
			local okC2, rC2 = B.invoke(ctx, a, "SeasonClaim", "free", 1)
			ctx:step("palier gratuit 1 : 2e réclamation refusée, rien de versé", okC2 and rC2.ok == false and coins(ctx, a) - c0 == Season.Free[1].coins, okC2 and rC2.err)
			local r1, r2 = B.invokeTwice(ctx, a, "SeasonClaim", "free", 5)
			ctx:run(0.5)
			local okCount = (type(r1) == "table" and r1.ok and 1 or 0) + (type(r2) == "table" and r2.ok and 1 or 0)
			ctx:step("palier gratuit 5 (objet) : double clic, une seule réclamation, objet dans l'inventaire", okCount == 1 and B.profile(ctx, a, "inventory")[Season.Free[5].item] == true, okCount)
			local okL, rL = B.invoke(ctx, a, "SeasonClaim", "free", 7)
			ctx:step("palier 7 non atteint : refusé", okL and rL.ok == false, okL and rL.err)
			local okT, rT = B.invoke(ctx, a, "SeasonClaim", "free", 2)
			ctx:step("palier 2 sans récompense : refusé", okT and rT.ok == false, okT and rT.err)
			local okPr, rPr = B.invoke(ctx, a, "SeasonClaim", "premium", 1)
			ctx:step("piste premium sans le Season Pass : refusée, aucun objet", okPr and rPr.ok == false and B.profile(ctx, a, "inventory")[Season.Premium[1].item] == nil, okPr and rPr.err)
			ctx:step("pièces : seul le palier 1 a été payé", coins(ctx, a) - c0 == Season.Free[1].coins, coins(ctx, a) - c0)
			-- Bruno n'a aucun point : rien à réclamer.
			local okB, rB = B.invoke(ctx, b, "SeasonClaim", "free", 1)
			ctx:step("Bruno (0 point) : palier 1 refusé", okB and rB.ok == false and coins(ctx, b) == STREAK[1], okB and rB.err)
			-- Alice achète le Season Pass premium (achat factice accepté) : la piste premium s'ouvre, les points ne bougent pas.
			local prompt = B.buy(ctx, a, "product", "season_pass_premium", "accept")
			local granted = prompt ~= nil and prompt.receipt ~= nil and B.waitUntil(ctx, function()
				return mk:resolved(prompt.receipt.PurchaseId)
			end, 30)
			local okP2, p2 = B.invoke(ctx, a, "SeasonPreview")
			ctx:step(
				"Season Pass acheté : premium actif, points et palier inchangés (aucun palier ne s'achète)",
				granted and okP2 and p2.premium == true and p2.points == 780 and p2.tier == 5,
				okP2 and ("%s points"):format(tostring(p2.points))
			)
			-- les paliers gratuit 3 et premium 1 restent NON réclamés : ils doivent survivre à la fin de la saison
		end)

		ctx:section("evenements", "Événements planifiés : calendrier, annonces de début et de fin pendant 65 minutes de jeu", function()
			local okE, cal = B.invoke(ctx, b, "RequestEvents")
			local sorted, inRange = true, true
			if okE and type(cal) == "table" then
				for i, e in cal do
					if i > 1 and cal[i - 1].startAt > e.startAt then
						sorted = false
					end
					if e.startAt < B.unix(ctx) - 3600 or e.startAt > B.unix(ctx) + 7 * DAY then
						inRange = false
					end
				end
			end
			ctx:step(
				"calendrier : 1 à 20 événements à venir, triés, dans les 7 jours",
				okE and type(cal) == "table" and #cal >= 1 and #cal <= 20 and sorted and inRange,
				okE and type(cal) == "table" and #cal
			)
			local n0 = #announces
			local e0 = #ctx.w.errors
			B.jump(ctx, 65 * 60, 2)
			local starts, ends = {}, {}
			for i = n0 + 1, #announces do
				local ev = announces[i].args[1]
				if type(ev) == "table" and ev.type == "start" then
					starts[ev.id] = (starts[ev.id] or 0) + 1
				elseif type(ev) == "table" and ev.type == "end" then
					ends[ev.id] = (ends[ev.id] or 0) + 1
				end
			end
			local fs, fe = starts.flash_race or 0, ends.flash_race or 0
			ctx:step(
				"course éclair (toutes les 30 min, 5 min) : 2 ou 3 débuts en 65 min, chaque début suivi de sa fin",
				fs >= 2 and fs <= 3 and fe >= fs - 1 and fe <= fs,
				("%d début(s), %d fin(s)"):format(fs, fe)
			)
			ctx:step(
				"bataille de boules (toutes les 45 min) : au moins 1 début et 1 fin",
				(starts.snowball_frenzy or 0) >= 1 and (ends.snowball_frenzy or 0) >= 1,
				("%s / %s"):format(tostring(starts.snowball_frenzy), tostring(ends.snowball_frenzy))
			)
			ctx:step("aucune erreur de script pendant l'heure", #ctx.w.errors == e0, table.concat(B.errorsOf(ctx, e0), " | "))
		end)

		local missionsBefore
		ctx:section("minuit", "Passage de minuit UTC, joueurs CONNECTÉS : série du lendemain, missions du jour et défi renouvelés", function()
			local okM, m = B.invoke(ctx, a, "RequestMissions")
			missionsBefore = m
			ctx:step("missions : remise à zéro quotidienne annoncée = minuit UTC", okM and m.resets.daily == B.nextMidnight(ctx), okM and m.resets.daily - B.unix(ctx))
			local midnight = B.nextMidnight(ctx)
			local e0 = #ctx.w.errors
			B.jumpTo(ctx, midnight + 90, 60)
			ctx:step(
				"horloge : mercredi 24 décembre, 00 h 01 UTC (os.time, DateTime.now et GetServerTimeNow d'accord)",
				B.weekday(ctx) == 3 and math.abs(B.unix(ctx) - (midnight + 90)) < 2,
				B.date(ctx)
			)
			local okT, times = ctx:onServer(function()
				local g = ctx.server.globals
				return { g.os.time(), g.DateTime.now().UnixTimestamp, ctx.server.services.Workspace:GetServerTimeNow(), g.os.date("!%Y-%m-%d", g.os.time()) }
			end)
			ctx:step(
				"os.time = DateTime.now = GetServerTimeNow (à 1 s près)",
				okT and math.abs(times[1] - times[2]) <= 1 and math.abs(times[1] - times[3]) <= 1 and times[4] == "2025-12-24",
				okT and ("%d / %d / %.0f / %s"):format(times[1], times[2], times[3], times[4]) or tostring(times)
			)
			ctx:step(
				"aucune erreur de script pendant les 9 h 30 sautées, joueurs toujours connectés",
				#ctx.w.errors == e0 and B.loaded(ctx, a) and B.loaded(ctx, b),
				table.concat(B.errorsOf(ctx, e0), " | ")
			)
			local okV, view = B.invoke(ctx, a, "RequestStreak")
			ctx:step(
				"série : nouveau jour à réclamer (5e), sans reconnexion",
				okV and view.claimedToday == false and view.count == 4 and view.nextCount == 5 and view.nextReward == STREAK[5],
				okV and view.nextCount
			)
			local c0 = coins(ctx, a)
			local okC, rC = B.invoke(ctx, a, "ClaimStreak")
			ctx:step("5e jour : +" .. STREAK[5] .. " pièces", okC and rC.ok == true and coins(ctx, a) - c0 == STREAK[5], okC and tostring(rC.reason))
			local okM2, m2 = B.invoke(ctx, a, "RequestMissions")
			ctx:step("missions : prochaine remise à zéro quotidienne = minuit suivant", okM2 and m2.resets.daily == midnight + DAY and m2.resets.weekly == m.resets.weekly)
			local dailies, progress = 0, 0
			for _, e in okM2 and m2.missions or {} do
				if e.kind == "daily" then
					dailies += 1
					progress += e.progress
				end
			end
			ctx:step(
				"missions quotidiennes du nouveau jour : " .. #Economy.DailyMissionSlots .. " au plus, progression à zéro",
				dailies >= 1 and dailies <= #Economy.DailyMissionSlots and progress == 0,
				dailies
			)
			local okL, v = B.invoke(ctx, a, "RequestLive")
			ctx:step(
				"défi du jour renouvelé : non fait, non réclamé ; course de la semaine conservée",
				okL and v.daily.done == false and v.daily.claimed == false and v.weekly.best == 85.5 and v.weekly.claimed == true and v.weekly.week == week0
			)
			local okD, rD = B.invoke(ctx, a, "ClaimLive", "daily")
			ctx:step("défi du nouveau jour non joué : réclamation refusée", okD and rD.ok == false and rD.reason == "not_done", okD and rD.reason)
		end)

		ctx:section("manque", "Jour manqué : Alice absente 2 jours, Bruno connecté sans réclamer ; la série repart de 1 pour les deux", function()
			ctx:leave(a)
			B.wait(ctx, 5)
			local target = (math.floor(B.unix(ctx) / DAY) + 2) * DAY + 600 -- vendredi 26 décembre, 00 h 10 UTC
			local e0 = #ctx.w.errors
			B.jumpTo(ctx, target, 1800)
			ctx:step("horloge : vendredi 26 décembre (UTC)", B.weekday(ctx) == 5, B.date(ctx))
			ctx:step("Bruno resté connecté 2 jours : aucune erreur de script, profil toujours chargé", #ctx.w.errors == e0 and B.loaded(ctx, b), table.concat(B.errorsOf(ctx, e0), " | "))
			local rec = B.stored(ctx, 1002)
			ctx:step(
				"sauvegarde périodique de Bruno à jour après 2 jours (verrou rafraîchi il y a moins d'une heure)",
				rec.lock ~= nil and B.unix(ctx) - rec.lock.at < 3700,
				("%d s"):format(B.unix(ctx) - rec.lock.at)
			)
			local okV, view = B.invoke(ctx, b, "RequestStreak")
			ctx:step("Bruno (dernière réclamation mardi) : série perdue, repart au jour 1", okV and view.count == 0 and view.nextCount == 1 and view.nextReward == STREAK[1], okV and view.nextCount)
			local cb = coins(ctx, b)
			local okC, rC = B.invoke(ctx, b, "ClaimStreak")
			ctx:step("Bruno : +" .. STREAK[1] .. " pièces (pas la récompense du 2e jour)", okC and rC.ok == true and coins(ctx, b) - cb == STREAK[1], coins(ctx, b) - cb)
			local okBack
			a, okBack = B.join(ctx, 1001, "Alice")
			ctx:step("Alice revient vendredi", okBack)
			local okV2, view2 = B.invoke(ctx, a, "RequestStreak")
			ctx:step(
				"Alice (dernière réclamation mercredi, jeudi manqué) : série de 5 perdue, repart au jour 1",
				okV2 and view2.count == 0 and view2.nextCount == 1 and view2.nextReward == STREAK[1],
				okV2 and view2.nextCount
			)
			local ca = coins(ctx, a)
			local okC2, rC2 = B.invoke(ctx, a, "ClaimStreak")
			ctx:step("Alice : +" .. STREAK[1] .. " pièces", okC2 and rC2.ok == true and coins(ctx, a) - ca == STREAK[1], coins(ctx, a) - ca)
			local okP, p = B.invoke(ctx, a, "SeasonPreview")
			ctx:step("saison d'Alice intacte après l'absence (780 points, premium, paliers 1 et 5 réclamés)", okP and p.points == 780 and p.premium == true and p.rows[1].freeClaimed == true)
		end)

		ctx:section("weekend", "Week-end double XP : inactif vendredi, actif samedi, uniquement sur l'XP", function()
			local okV, v = B.invoke(ctx, a, "RequestLive")
			ctx:step(
				"vendredi : week-end double XP annoncé mais inactif",
				okV and v.xpWeekend ~= nil and v.xpWeekend.active == false,
				okV and v.xpWeekend and tostring(v.xpWeekend.startAt - B.unix(ctx))
			)
			local Boutique = ctx:smod("ServerScriptService", "Boutique")
			local Live = ctx:smod("ServerScriptService", "Live")
			local mult = Live.wrapMultiplier(Boutique.GamePasses.multiplier)
			local okM, fri = ctx:onServer(function()
				return { mult(b.sp, "xp", "race"), mult(b.sp, "coins", "race") }
			end)
			ctx:step("vendredi : multiplicateur de course ×1 (XP et pièces)", okM and fri[1] == 1 and fri[2] == 1)
			B.jumpTo(ctx, B.nextMidnight(ctx) + 300, 900)
			ctx:step("horloge : samedi 27 décembre (UTC)", B.weekday(ctx) == 6, B.date(ctx))
			B.wait(ctx, 31) -- limite de fréquence de RequestLive
			local okV2, v2 = B.invoke(ctx, a, "RequestLive")
			ctx:step(
				"samedi : week-end double XP actif jusqu'à lundi 00 h 00 UTC",
				okV2 and v2.xpWeekend.active == true and v2.xpWeekend.multiplier == 2 and v2.xpWeekend.endAt == (math.floor(B.unix(ctx) / DAY) + 2) * DAY,
				okV2 and v2.xpWeekend.multiplier
			)
			local okM2, sat = ctx:onServer(function()
				return { mult(b.sp, "xp", "race"), mult(b.sp, "coins", "race") }
			end)
			ctx:step("samedi : XP ×2, pièces ×1 (l'événement ne touche pas la monnaie)", okM2 and sat[1] == 2 and sat[2] == 1, okM2 and ("%s / %s"):format(tostring(sat[1]), tostring(sat[2])))
		end)

		ctx:section("lundi", "Changement de semaine : Bruno connecté, Alice absente ; récompense de rang de la semaine écoulée une seule fois", function()
			ctx:leave(a)
			B.wait(ctx, 5)
			local monday = (math.floor(B.unix(ctx) / DAY) + 2) * DAY -- lundi 29 décembre, 00 h 00 UTC
			local e0 = #ctx.w.errors
			B.jumpTo(ctx, monday + 300, 1800)
			ctx:step("horloge : lundi 29 décembre, 00 h 05 UTC", B.weekday(ctx) == 1, B.date(ctx))
			ctx:step("Bruno connecté pendant le changement de semaine : aucune erreur de script", #ctx.w.errors == e0 and B.loaded(ctx, b), table.concat(B.errorsOf(ctx, e0), " | "))
			local okV, v = B.invoke(ctx, b, "RequestLive")
			ctx:step(
				"nouvelle course de la semaine (semaine +1), classement vide, week-end terminé",
				okV and v.weekly.week == week0 + 1 and #v.weekly.board == 0 and v.xpWeekend.active == false and v.weekly.startsAt == monday,
				okV and v.weekly.week - week0
			)
			local okR, rR = B.invoke(ctx, b, "ClaimLive", "rank")
			ctx:step("Bruno n'a pas couru la semaine passée : aucune récompense de rang", okR and rR.ok == false and rR.reason == "no_rank", okR and rR.reason)
			local okBack
			a, okBack = B.join(ctx, 1001, "Alice")
			ctx:step("Alice revient lundi", okBack)
			local okV2, v2 = B.invoke(ctx, a, "RequestLive")
			ctx:step(
				"Alice : semaine écoulée en cours de clôture (disponible 1 h après la fin)",
				okV2 and v2.lastWeek ~= nil and v2.lastWeek.status == "settling" and v2.lastWeek.week == week0 and v2.lastWeek.availableAt == monday + 3600 and v2.weekly.best == nil,
				okV2 and v2.lastWeek and v2.lastWeek.status
			)
			local c0 = coins(ctx, a)
			local okS, rS = B.invoke(ctx, a, "ClaimLive", "rank")
			ctx:step("réclamation pendant la clôture : refusée « settling », rien de versé", okS and rS.ok == false and rS.reason == "settling" and coins(ctx, a) == c0, okS and rS.reason)
			B.jumpTo(ctx, monday + 3600 + 60, 60)
			B.invoke(ctx, a, "RequestLive") -- 1re lecture du classement de la semaine écoulée (asynchrone)
			B.wait(ctx, 6)
			local okV3, v3 = B.invoke(ctx, a, "RequestLive")
			ctx:step(
				"1 h après : rang 2 (top 3) lu dans le classement partagé, récompense annoncée",
				okV3
					and v3.lastWeek ~= nil
					and v3.lastWeek.status == "ready"
					and v3.lastWeek.rank == 2
					and v3.lastWeek.tier == "top3"
					and v3.lastWeek.reward.coins == Economy.LiveRewards.weeklyRank.top3.coins,
				okV3 and v3.lastWeek and ("%s rang %s"):format(tostring(v3.lastWeek.status), tostring(v3.lastWeek.rank))
			)
			local r1, r2 = B.invokeTwice(ctx, a, "ClaimLive", "rank")
			ctx:run(1)
			local okCount = (type(r1) == "table" and r1.ok and 1 or 0) + (type(r2) == "table" and r2.ok and 1 or 0)
			ctx:step(
				"double clic : +" .. Economy.LiveRewards.weeklyRank.top3.coins .. " pièces une seule fois, badge du podium accordé",
				coins(ctx, a) - c0 == Economy.LiveRewards.weeklyRank.top3.coins and B.profile(ctx, a, "inventory").badge_weekly_podium == true and okCount <= 1 + 0,
				("+%d, %d acceptée(s)"):format(coins(ctx, a) - c0, okCount)
			)
			local okA, rA = B.invoke(ctx, a, "ClaimLive", "rank")
			ctx:step("nouvelle tentative : refusée, rien de versé", okA and rA.ok == false and coins(ctx, a) - c0 == Economy.LiveRewards.weeklyRank.top3.coins, okA and rA.reason)
			ctx:step("le titre de champion (réservé au rang 1) n'est PAS accordé", B.profile(ctx, a, "inventory").title_weekly_champion == nil)
		end)

		ctx:section("hebdo", "Missions hebdomadaires : renouvelées exactement à l'heure annoncée au joueur", function()
			local okM, m = B.invoke(ctx, a, "RequestMissions")
			local weekly0 = {}
			for _, e in okM and m.missions or {} do
				if e.kind == "weekly" then
					table.insert(weekly0, e.id)
				end
			end
			ctx:step("missions hebdomadaires présentes (" .. Economy.WeeklyMissionCount .. " au plus)", okM and #weekly0 >= 1 and #weekly0 <= Economy.WeeklyMissionCount, table.concat(weekly0, ", "))
			local resetAt = okM and m.resets.weekly or 0
			local wd = (math.floor(resetAt / DAY) + 3) % 7 + 1
			ctx:step(
				"remise à zéro hebdomadaire annoncée : à venir, à minuit UTC",
				okM and resetAt > B.unix(ctx) and resetAt % DAY == 0 and resetAt - B.unix(ctx) <= 7 * DAY,
				("dans %.1f jour(s), jour ISO %d (1 = lundi)"):format((resetAt - B.unix(ctx)) / DAY, wd)
			)
			if wd ~= 1 then
				ctx.w:note(
					"saison : les missions hebdomadaires se renouvellent le jour ISO " .. wd .. " (jeudi = 4), alors que la course de la semaine, le rang et les classements changent le lundi",
					"MissionsCore.resetTimes"
				)
			end
			B.jumpTo(ctx, resetAt - 120, 1800)
			B.wait(ctx, 11)
			local okM1, m1 = B.invoke(ctx, a, "RequestMissions")
			ctx:step("2 minutes avant : mêmes missions hebdomadaires", okM1 and m1.resets.weekly == resetAt)
			B.jumpTo(ctx, resetAt + 60, 30)
			B.wait(ctx, 11)
			local okM2, m2 = B.invoke(ctx, a, "RequestMissions")
			local prog = 0
			for _, e in okM2 and m2.missions or {} do
				if e.kind == "weekly" then
					prog += e.progress
				end
			end
			ctx:step(
				"1 minute après : nouvelle semaine de missions (prochaine remise à zéro 7 jours plus tard), progression à zéro",
				okM2 and m2.resets.weekly == resetAt + 7 * DAY and prog == 0,
				okM2 and (m2.resets.weekly - resetAt) / DAY
			)
			local _ = missionsBefore
		end)

		ctx:section("fermeture", "Fermeture des deux serveurs : profils écrits, verrous libérés", function()
			Kit.M.close(ctx.w)
			B.wait(ctx, 10)
			local ra, rb = B.stored(ctx, 1001), B.stored(ctx, 1002)
			ctx:step("verrous libérés", ra.lock == nil and rb.lock == nil)
			ctx:step("série de Bruno sauvegardée (1 jour, vendredi)", rb.data.progression.streak ~= nil and rb.data.progression.streak.count == 1)
		end)
	end,
}
