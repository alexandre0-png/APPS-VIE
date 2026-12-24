--!nocheck
-- Aides des campagnes de pistes (pistes_1 / pistes_2 / pistes_3) : une section par piste, puis secours et départ en descente.
-- Chemin du joueur, par les voies du jeu :
--   1. le serveur le pose sur le plateau de départ (AntiExploit.reposition, raison « spawn » : même contrat qu'une sortie de remontée) ;
--   2. le CLIENT demande « Aller au départ » par la vraie remote RequestGoToStart : le serveur décide (zone, licence, délai) et place ;
--   3. le pilote type (lib/pilote.luau) descend au clavier : c'est la physique de GlisseClient qui déplace le personnage ;
--   4. le serveur mesure (DescentService), verse (Descent → Progression → Economy) et notifie (DescentResult, missions, succès).
-- Le scénario n'appelle les modules serveur que pour OBSERVER (profil, descente en cours, succès).
-- Profil : un joueur de retour dont la sauvegarde DataStore contient déjà l'XP du niveau 30 (toutes les licences sont des paliers de
-- niveau) : l'enregistrement est écrit dans le DataStore émulé AVANT son arrivée et chargé par le vrai PlayerData.
local process = require("@lune/process")
local Kit = require("../kit")
local Pilote = require("./pilote")
local E, I, P, M = Kit.E, Kit.I, Kit.P, Kit.M

local Pistes = {}

-- Noms du DataStore des joueurs : constantes locales de ServerScriptService/PlayerData/init.luau (STORE_NAME, STORE_SCOPE, keyOf).
local STORE_NAME, STORE_SCOPE = "SkiPlayerData", "v1"

-- Sauvegarde existante d'un joueur de retour : { version, data = { wallet } } (le reste est complété par Schema.reconcile au chargement).
function Pistes.seedProfile(ctx, userId: number, xp: number, coins: number?)
	local server = ctx.server
	local ok, err = ctx:onServer(function()
		local store = server.game:GetService("DataStoreService"):GetDataStore(STORE_NAME, STORE_SCOPE)
		store:SetAsync("u_" .. userId, { version = 1, data = { wallet = { coins = coins or 0, tokens = 0, xp = xp, reputation = 0 } } })
	end)
	if not ok then
		error("sauvegarde initiale impossible : " .. tostring(err), 2)
	end
end

-- Attente « au repos » : le temps virtuel avance à 10 images par seconde (un client lent), 6 fois moins de calcul qu'à 60.
-- Réservée aux attentes de délai (anti-farm de 157,5 s entre deux descentes payées) : personne ne glisse pendant ce temps.
function Pistes.idle(ctx, seconds: number)
	if seconds <= 0 then
		return
	end
	local w = ctx.w
	local dt = w.dt
	w.dt = 0.1
	ctx:run(seconds)
	w.dt = dt
end

local function fmtPos(p): string
	return if p then ("(%.0f, %.1f, %.0f)"):format(p.X, p.Y, p.Z) else "aucun personnage"
end
Pistes.fmtPos = fmtPos

-- Modules du jeu (serveur) et écoutes (client) d'un joueur. À appeler après ctx:ready().
function Pistes.setup(ctx, pl)
	local S = { ctx = ctx, pl = pl, summaries = {}, results = {} }
	S.Tracks = ctx:smod("ReplicatedStorage", "Config", "Tracks")
	S.TrackKit = ctx:smod("ReplicatedStorage", "Shared", "TrackKit")
	S.World = ctx:smod("ReplicatedStorage", "Config", "World")
	S.GoToStart = ctx:smod("ReplicatedStorage", "Shared", "GoToStart")
	S.GoToStartCfg = ctx:smod("ReplicatedStorage", "Config", "GoToStart")
	S.Rewards = ctx:smod("ReplicatedStorage", "Config", "Rewards")
	S.Economy = ctx:smod("ReplicatedStorage", "Config", "Economy")
	S.ProgCfg = ctx:smod("ReplicatedStorage", "Config", "Progression")
	S.Glisse = ctx:smod("ReplicatedStorage", "Modules", "Glisse", "GlisseConfig")
	S.PlayerData = ctx:smod("ServerScriptService", "PlayerData")
	S.Achievements = ctx:smod("ServerScriptService", "Achievements")
	S.AntiExploit = ctx:smod("ServerScriptService", "AntiExploit")
	S.DescentApi = ctx:smod("ServerScriptService", "Glisse", "DescentApi")
	-- mesure serveur de chaque fin de descente (observation : le signal public de DescentApi)
	S.DescentApi.descentFinished:connect(function(player, summary, req)
		table.insert(S.summaries, { t = ctx.w.now, player = player, summary = summary, payable = req ~= nil })
	end)
	S.cycle = S.Rewards.Activities.descent.cycleMinutes * 60 * S.Glisse.rewardCycleFraction
	Pistes.listen(S, pl)
	return S
end

function Pistes.listen(S, pl)
	local ctx = S.ctx
	S.pl = pl
	S.descentResults = ctx:listen(pl, "DescentResult")
	S.goResults = ctx:listen(pl, "GoToStartResult")
	S.missionUpdates = ctx:listen(pl, "MissionsUpdated")
	S.missionReady = ctx:listen(pl, "MissionReady")
	S.achievements = ctx:listen(pl, "AchievementUnlocked")
	S.restartOk = ctx:listen(pl, "GlisseRestartOk")
	S.restartDenied = ctx:listen(pl, "GlisseRestartDenied")
end

function Pistes.wallet(S)
	local w = S.PlayerData.get(S.pl.sp, "wallet")
	return { coins = w and w.coins or 0, xp = w and w.xp or 0 }
end

local function achMap(S)
	local out = {}
	for _, a in S.Achievements.view(S.pl.sp).list do
		out[a.id] = a
	end
	return out
end

-- Somme des progressions des missions (vue envoyée au client) : croît quand une mission avance.
local function missionSum(view): (number, number)
	local sum, n = 0, 0
	local function walk(t, depth)
		if type(t) ~= "table" or depth > 6 then
			return
		end
		if type(t.progress) == "number" then
			sum += t.progress
			n += 1
		end
		for _, v in t do
			walk(v, depth + 1)
		end
	end
	walk(view, 0)
	return sum, n
end

-- Première fin de descente mesurée par le serveur pour ce joueur après la `sinceIndex`-ième.
local function firstSummaryFor(S, sp, sinceIndex: number)
	for i = sinceIndex + 1, #S.summaries do
		if S.summaries[i].player == sp then
			return S.summaries[i]
		end
	end
	return nil
end

-- Point du plateau de départ où poser le joueur : 24 studs en amont du départ et 14 studs sur le côté, ramené dans le plateau.
local function plateauSpot(S, prep)
	local p0 = S.TrackKit.pointAt(prep, 0)
	local plateau = S.GoToStart.startPlateau(S.World.plains, { x = p0.x, y = p0.y, z = p0.z }, S.GoToStartCfg)
	if not plateau then
		return nil
	end
	local len = math.max(math.sqrt(p0.tx * p0.tx + p0.tz * p0.tz), 1e-6)
	local tx, tz = p0.tx / len, p0.tz / len
	local x = math.clamp(p0.x - tx * 24 - tz * 14, plateau.cx - plateau.halfX + 4, plateau.cx + plateau.halfX - 4)
	local z = math.clamp(p0.z - tz * 24 + tx * 14, plateau.cz - plateau.halfZ + 4, plateau.cz + plateau.halfZ - 4)
	return x, z, plateau, p0
end

-- Délais du jeu avant une nouvelle descente payée : anti-farm (cycle entre deux versements) et délai de « Aller au départ ».
function Pistes.waitCooldowns(S, def)
	local ctx = S.ctx
	local now = ctx.w.now
	local wait = 0
	if S.lastPaidAt then
		-- le serveur compare à la FIN de la descente suivante : on part un peu avant l'échéance (moitié du temps d'or de la piste)
		wait = math.max(wait, S.lastPaidAt + S.cycle + 2 - 0.5 * (def.medals and def.medals.gold or 0) - now)
	end
	if S.lastGoAt then
		wait = math.max(wait, S.lastGoAt + S.GoToStartCfg.cooldownSeconds + 1 - now)
	end
	Pistes.idle(ctx, wait)
	return wait
end

-- « Aller au départ » de la piste `def` par la vraie remote. Retourne ok, prep.
function Pistes.goToStart(S, def, label: string)
	local ctx, pl = S.ctx, S.pl
	local prep = S.TrackKit.prepare(def, 4)
	local x, z, plateau, p0 = plateauSpot(S, prep)
	if not ctx:step(label .. " : plateau de départ connu (Config/World.plains)", x ~= nil) then
		return false, prep
	end
	local placed, why = ctx:placeOnGround(pl, x, z, "spawn")
	ctx:step(("%s : posé sur le plateau « %s » (AntiExploit.reposition)"):format(label, plateau.id), placed, tostring(why))
	ctx:run(1)
	local n0 = #S.goResults
	local okF, errF = ctx:fire(pl, "RequestGoToStart", def.id)
	local got = ctx:waitFor(function()
		return #S.goResults > n0
	end, 6)
	local res = S.goResults[#S.goResults]
	local accepted = got and res.args[1] == true and res.args[2] == def.id
	ctx:step(
		label .. " : « Aller au départ » accepté par le serveur (GoToStartResult)",
		okF and accepted,
		if not okF then tostring(errF) elseif not got then "aucune réponse en 6 s" else ("réponse : %s, %s"):format(tostring(res.args[1]), tostring(res.args[2]))
	)
	if not (okF and accepted) then
		return false, prep
	end
	S.lastGoAt = ctx.w.now
	ctx:run(0.6)
	local pos = ctx:pos(pl)
	local d = pos and Kit.dist2(pos, Kit.Vector3.new(p0.x, 0, p0.z)) or math.huge
	local gap = pos and Pilote.groundGap(ctx, pl, pos) or 9999
	ctx:step(label .. " : joueur placé sur la porte de départ, au sol", d < 12 and math.abs(gap) < 2.5, ("à %.1f studs du départ, %.1f studs au-dessus du sol, position %s"):format(d, gap, fmtPos(pos)))
	-- la glisse s'installe côté client (hors zone piétonne) et le serveur reçoit la discipline
	local riding = ctx:waitFor(function()
		local char = ctx:character(pl)
		local disc = char and I.GetAttribute(char, "GlisseDiscipline")
		return Pilote.rideState(ctx, pl) ~= nil and (disc == "ski" or disc == "snowboard")
	end, 6)
	local char = ctx:character(pl)
	ctx:step(label .. " : glisse installée (client) et discipline connue du serveur", riding, ("GlisseDiscipline = %s"):format(tostring(char and I.GetAttribute(char, "GlisseDiscipline"))))
	return riding and d < 12, prep
end

-- Une piste entière : délais, « Aller au départ », descente pilotée, contrôles de résultat. Retourne la ligne du tableau des temps.
function Pistes.descent(S, trackId: string)
	local ctx, pl = S.ctx, S.pl
	local def = S.Tracks.get(trackId)
	if not ctx:step(trackId .. " : piste définie dans Config/Tracks", def ~= nil) then
		return nil
	end
	local row = { id = trackId, ref = def.avgTimeSec, gold = def.medals.gold, bronze = def.medals.bronze, verdict = "non descendue" }
	S.rows = S.rows or {}
	table.insert(S.rows, row)
	local folder = Kit.child(ctx.server.services.Workspace, "Tracks", trackId)
	ctx:step(trackId .. " : piste construite côté serveur (attribut Built)", folder ~= nil and I.GetAttribute(folder, "Built") == true)
	local waited = Pistes.waitCooldowns(S, def)

	local mark = ctx:mark()
	local corrections0 = S.AntiExploit.stats().corrections
	local wallet0 = Pistes.wallet(S)
	local ach0 = achMap(S)
	local nSum, nRes, nMis, nAch = #S.summaries, #S.descentResults, #S.missionUpdates, #S.achievements
	local mis0 = S.missionUpdates[nMis] and select(1, missionSum(S.missionUpdates[nMis].args[1])) or nil
	local firstEver = not S.paidOnce

	local ready, prep = Pistes.goToStart(S, def, trackId)
	if not ready then
		return row
	end

	-- Descente : touches seulement. Le serveur doit voir la descente commencer sur CETTE piste.
	local liveSeen, liveOther = false, nil
	local tStart = ctx.w.now
	local tel = Pilote.descend(ctx, pl, S.TrackKit, prep, function()
		return firstSummaryFor(S, pl.sp, nSum) ~= nil
	end, math.max(90, def.avgTimeSec * 5), {
		onTick = function()
			local live = S.DescentApi.getLive(pl.sp)
			if live then
				if live.trackId == trackId then
					liveSeen = true
				else
					liveOther = live.trackId
				end
			end
		end,
	})
	local rec = firstSummaryFor(S, pl.sp, nSum)
	local sum = rec and rec.summary
	local pilotTime = (rec and rec.t or ctx.w.now) - tStart
	row.time = pilotTime
	row.server = sum and sum.durationSec
	local trace = table.concat(tel.trace, " ")
	ctx:step(trackId .. " : départ détecté par le serveur (DescentApi.getLive sur cette piste)", liveSeen, if liveOther then "descente vue sur " .. tostring(liveOther) else "")
	ctx:step(
		trackId .. " : arrivée détectée par le serveur (descente complète)",
		sum ~= nil and sum.reason == "finished" and sum.completed == true,
		if sum then ("raison %s, complète %s, %.0f / %.0f studs ; trace t:s/latéral/vitesse : %s"):format(tostring(sum.reason), tostring(sum.completed), sum.distance, prep.length, trace)
		else ("aucune fin de descente en %.0f s (perdu=%s) ; dernier s=%.0f latéral=%.1f ; trace : %s"):format(ctx.w.now - tStart, tostring(tel.lost), tel.lastS, tel.lastLateral, trace)
	)
	if tel.worstPos and process.env.PISTES_PROBE then
		local q = tel.worstPos
		for _, peer in { ctx.server, pl.peer } do
			print("  -- colonnes de terrain autour de", fmtPos(q), peer.kind)
			for dz = -12, 12, 4 do
				local row = {}
				for dx = -16, 16, 4 do
					table.insert(row, ("%6.1f"):format(E.terrainHeight(peer, q.X + dx, q.Z + dz) or -1))
				end
				print("    " .. table.concat(row, " "))
			end
		end
	end
	local airMax = if def.park then 4 else 2.5
	ctx:step(
		trackId .. " : reste au contact du terrain (ni sous le sol, ni en l'air longtemps)",
		tel.minGap > -2.5 and tel.maxAir <= airMax and tel.maxGap < 60,
		("écart au sol de %.1f à %.1f studs, plus long vol %.1f s, %d chute(s)%s"):format(tel.minGap, tel.maxGap, tel.maxAir, tel.crashes, tel.worst)
	)
	local flagged = ctx:warningsSince(mark, "[AntiExploit]")
	local corrections = S.AntiExploit.stats().corrections - corrections0
	ctx:step(trackId .. " : aucune alerte ni recalage AntiExploit sur ce joueur honnête", #flagged == 0 and corrections == 0, ("%d recalage(s) ; %s"):format(corrections, flagged[1] or ""))
	if not sum or sum.reason ~= "finished" then
		row.verdict = "KO : pas arrivé (" .. tostring(sum and sum.reason or "aucune mesure") .. ")"
		Pilote.stop(ctx, pl)
		return row
	end

	-- Récapitulatif reçu par le client
	local gotRes = ctx:waitFor(function()
		for i = nRes + 1, #S.descentResults do
			local p = S.descentResults[i].args[1]
			if type(p) == "table" and p.kind == "descent" and p.trackId == trackId then
				return true
			end
		end
		return false
	end, 5)
	local payload = nil
	for i = nRes + 1, #S.descentResults do
		local p = S.descentResults[i].args[1]
		if type(p) == "table" and p.kind == "descent" and p.trackId == trackId then
			payload = payload or p
		end
	end
	local recap = payload and payload.recap
	ctx:step(
		trackId .. " : récapitulatif de descente reçu par le client (DescentResult)",
		gotRes and recap ~= nil and math.abs(recap.durationSec - sum.durationSec) <= 0.11 and recap.distance == math.floor(sum.distance),
		if payload then ("rewarded=%s raison=%s durée %.1f s (serveur %.1f), distance %s"):format(tostring(payload.rewarded), tostring(payload.reason), recap and recap.durationSec or -1, sum.durationSec, tostring(recap and recap.distance)) else "aucun DescentResult pour cette piste"
	)

	-- Récompenses versées au profil, cohérentes avec Config (Rewards.payout × anti-répétition + primes de première fois)
	ctx:run(0.5)
	local wallet1 = Pistes.wallet(S)
	local dCoins, dXp = wallet1.coins - wallet0.coins, wallet1.xp - wallet0.xp
	local paid = payload ~= nil and payload.rewarded == true
	if paid then
		S.lastPaidAt = rec.t
		S.paidOnce = true
	end
	local model = S.Rewards.Activities.descent
	local diff = S.ProgCfg.TrackDifficulty[def.difficulty] or 0
	local factor = if payload and payload.record then 1 else (sum.factor or 0)
	local repeatMult = recap and recap.repeatMultiplier or 1
	local base = math.floor(S.Rewards.payout("descent", diff, factor) * repeatMult + 0.5)
	local firstExpected = (if firstEver then model.firstTime else 0) + math.floor(model.min * model.firstOnContent)
	local expCoins, expXp = base + firstExpected, math.floor(base * S.Economy.XPRatio + 0.5)
	ctx:step(
		trackId .. " : récompense versée au profil (pièces et XP du portefeuille = montants annoncés au client)",
		paid and dCoins == payload.coins and dXp == payload.xp and dCoins > 0 and dXp > 0,
		("portefeuille +%d pièces +%d XP ; annoncé %s pièces %s XP (raison %s, délai %s s, attente avant départ %.0f s)"):format(dCoins, dXp, tostring(payload and payload.coins), tostring(payload and payload.xp), tostring(payload and payload.reason), tostring(payload and payload.cooldownSec), waited)
	)
	ctx:step(
		trackId .. " : montants cohérents avec Config/Rewards (base, difficulté, régularité, premières fois)",
		paid and dCoins == expCoins and dXp == expXp,
		("attendu %d pièces (%d de base + %d de primes) et %d XP ; versé %d et %d ; difficulté %.2f, facteur %.2f, répétition ×%.2f"):format(expCoins, base, firstExpected, expXp, dCoins, dXp, diff, factor, repeatMult)
	)

	-- Missions (vue poussée au client) et succès (vue serveur en lecture seule)
	local gotMis = ctx:waitFor(function()
		return #S.missionUpdates > nMis
	end, 3)
	local mis1 = S.missionUpdates[#S.missionUpdates] and select(1, missionSum(S.missionUpdates[#S.missionUpdates].args[1])) or nil
	ctx:step(
		trackId .. " : vue des missions poussée au client après la descente (MissionsUpdated)",
		paid and gotMis and mis1 ~= nil and mis1 > (mis0 or 0),
		("progression cumulée des missions affichées : %s → %s"):format(tostring(mis0), tostring(mis1))
	)
	local ach1 = achMap(S)
	local expected = { "first_descent" }
	if def.difficulty == "green" then
		table.insert(expected, "all_greens")
	elseif def.difficulty == "blue" then
		table.insert(expected, "all_blues")
	elseif def.difficulty == "freeride" then
		table.insert(expected, "freeride_run")
	end
	if def.night then
		table.insert(expected, "night_run")
	end
	local achKo, achTxt = {}, {}
	for _, id in expected do
		local a0, a1 = ach0[id], ach1[id]
		local okA = a1 ~= nil and (a1.done or (a0 ~= nil and a1.progress > a0.progress))
		if a0 and a0.done then
			okA = a1 ~= nil and a1.done
		end
		table.insert(achTxt, ("%s %s/%s%s"):format(id, tostring(a1 and a1.progress), tostring(a1 and a1.target), if a1 and a1.done then " (obtenu)" else ""))
		if not okA then
			table.insert(achKo, id)
		end
	end
	ctx:step(trackId .. " : succès concernés avancés ou obtenus", paid and #achKo == 0, table.concat(achTxt, ", ") .. (if #achKo > 0 then " ; sans effet : " .. table.concat(achKo, ", ") else ""))
	local toasts = {}
	for i = nAch + 1, #S.achievements do
		table.insert(toasts, tostring(S.achievements[i].args[1] and S.achievements[i].args[1].id))
	end
	row.achievements = table.concat(toasts, ",")

	-- Temps du pilote (temps virtuel, du premier appui au franchissement de la fin de l'axe) contre les temps de référence de la piste
	-- Plage plausible : pas plus de 30 % sous le temps d'or (le pilote ne cherche pas la trajectoire idéale), pas au-delà du bronze.
	local inRange = pilotTime >= def.medals.gold * 0.7 and pilotTime <= def.medals.bronze
	local medal = if pilotTime <= def.medals.gold then "or" elseif pilotTime <= def.medals.silver then "argent" elseif pilotTime <= def.medals.bronze then "bronze" else "hors médaille"
	row.verdict = if inRange then "OK (" .. medal .. ")" else if pilotTime < def.medals.gold * 0.7 then "trop rapide" else "trop lent"
	ctx:step(
		trackId .. " : temps du pilote dans la plage de référence (or − 30 % … bronze)",
		inRange,
		("pilote %.1f s (mesure serveur %.1f s) ; référence %d s, or %d s, bronze %d s ; vitesse max %.0f studs/s, %d chute(s)"):format(pilotTime, sum.durationSec, def.avgTimeSec, def.medals.gold, def.medals.bronze, tel.maxSpeed, tel.crashes)
	)
	-- Arrêt sur l'aire d'arrivée (frein tenu), puis 5 s sur place : le client ne doit recevoir QUE le récapitulatif de sa descente.
	Pilote.stop(ctx, pl)
	local settle = rec.t + 5 - ctx.w.now
	if settle > 0 then
		ctx:run(settle)
	end
	local extra, extraRuns = {}, 0
	for i = nRes + 1, #S.descentResults do
		local p = S.descentResults[i].args[1]
		if type(p) == "table" and p.kind == "descent" and p ~= payload then
			table.insert(extra, ("t+%.1f s : rewarded=%s raison=%s distance=%s"):format(S.descentResults[i].t - rec.t, tostring(p.rewarded), tostring(p.reason), tostring(p.recap and p.recap.distance)))
		end
	end
	for i = nSum + 1, #S.summaries do
		if S.summaries[i].player == pl.sp and S.summaries[i] ~= rec then
			extraRuns += 1
		end
	end
	ctx:step(
		trackId .. " : sur l'aire d'arrivée, aucune autre « descente » mesurée ni notifiée après le récapitulatif",
		#extra == 0 and extraRuns == 0,
		("%d descente(s) parasite(s) mesurée(s) par le serveur, %d DescentResult en trop : %s"):format(extraRuns, #extra, table.concat(extra, " | "))
	)
	return row
end

-- Tableau des temps (affiché par la campagne en fin de course).
function Pistes.printTimes(S)
	print("     piste                 pilote   serveur  réf.  or   bronze  verdict")
	for _, r in S.rows or {} do
		print(("     %-20s %6s s %6s s %4d %4d %5d    %s"):format(r.id, if r.time then ("%.1f"):format(r.time) else "—", if r.server then ("%.1f"):format(r.server) else "—", r.ref, r.gold, r.bronze, r.verdict))
	end
end

-- Liste de pistes éventuellement réduite pour la mise au point : PISTES_ONLY=verte_sousbois,bleue_cime lune run …
function Pistes.selection(ids: { string }): { string }
	local only = process.env.PISTES_ONLY
	if not only or only == "" then
		return ids
	end
	local out = {}
	for id in string.gmatch(only, "[^,]+") do
		table.insert(out, id)
	end
	return out
end

-- Campagne complète : spec = { id, title, tracks, rescueTrack, quitTrack, userId, name }.
function Pistes.campaign(spec)
	return {
		id = spec.id,
		title = spec.title,
		run = function(ctx)
			local ProgCfg = ctx:smod("ReplicatedStorage", "Config", "Progression")
			Pistes.seedProfile(ctx, spec.userId, ProgCfg.totalXpForLevel(30), 500)
			local a = ctx:join(spec.userId, spec.name)
			ctx:ready()
			local S = Pistes.setup(ctx, a)
			local level = ProgCfg.levelFromXp(Pistes.wallet(S).xp)
			ctx:step("démarrage : sauvegarde existante chargée (joueur de retour, niveau 30)", level == 30, "niveau " .. tostring(level))
			for _, trackId in Pistes.selection(spec.tracks) do
				local def = S.Tracks.get(trackId)
				ctx:section(trackId, ("« %s » (%s) : aller au départ, descente pilotée, arrivée, récompense"):format(def and def.name or trackId, def and def.difficulty or "?"), function()
					Pistes.descent(S, trackId)
				end)
			end
			Pistes.printTimes(S)
		end,
	}
end

return Pistes
