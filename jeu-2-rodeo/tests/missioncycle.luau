-- Tests Lune de MissionCycle (lot 7, refonte v98 S4) : changement de jour et de semaine UTC, anti-doublon, reconnexion
-- immediate, horloge qui recule, aucune aleatoire, recompenses fixes, coherence avec les caisses d'argent (D11), sauvegarde /
-- fusion. v98 S4 : cibles par PALIER (ile x niveau), une quotidienne par difficulte, objectifs « en une course », plus
-- aucun « 1/1 », generation 1 (jour ouvert avant la refonte) conservee jusqu'a minuit. Les anciens tests qui figeaient les
-- anciens chiffres (100 pieces, 6 familles en rotation, d_coins par rang) sont remplaces par leurs equivalents explicites.
local process = require("@lune/process")
local MissionCycle = require("../src/ReplicatedStorage/WildRush/MissionCycle")
local Economy = require("../src/ReplicatedStorage/WildRush/Economy")
local Islands = require("../src/ReplicatedStorage/WildRush/Islands")
local Profile = require("../src/ReplicatedStorage/WildRush/Profile")
local SaveMerge = require("../src/ReplicatedStorage/WildRush/SaveMerge")
local SpawnProgression = require("../src/ReplicatedStorage/WildRush/SpawnProgression")
local IslandProgress = require("../src/ReplicatedStorage/WildRush/IslandProgress")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local DAY = 86400
-- Lundi 00:00 UTC (jour 4 depuis le jeudi 1er janvier 1970 = lundi ; 20 454 = 4 + 7 x 2921 -> lundi) + 1 h
local MONDAY = (4 + 7 * 2921) * DAY
local T0 = MONDAY + 3600

local function def(id)
	for _, d in MissionCycle.DailyDefs do
		if d.id == id then
			return d
		end
	end
	for _, d in MissionCycle.WeeklyDefs do
		if d.id == id then
			return d
		end
	end
	return nil
end
-- termine une mission en envoyant les evenements serveur qu'elle attend (v98 S4 : evenement « run » a champs, filtres)
local function complete(state, id, now, rank)
	local d = def(id)
	if d.distinct then
		for i = 1, 12 do
			MissionCycle.applyEvent(state, { type = "capture", animal = "Esp" .. i }, now, rank)
		end
	elseif d.dailies then
		return
	else
		local ev = { type = d.event, amount = d.event == "distance" and 1000 or d.event == "coins" and 7000 or 1 }
		if d.field then
			ev[d.field] = 100000
		end
		if d.filter then
			for k, v in d.filter do
				ev[k] = v
			end
		end
		if d.islandSpecies then
			ev.island = Islands.Order[rank]
		end
		for _ = 1, 400 do
			MissionCycle.applyEvent(state, ev, now, rank)
		end
	end
end
-- palier (v98 S4) : (rang d'ile - 1) x 5 + niveau d'exploration. Les appels prennent un palier, plus un rang.
local function tier(rank, level)
	return MissionCycle.tierOf(rank, level or 1)
end

-- cles : jour et semaine UTC (lundi)
check(
	"dayKey : minuit UTC",
	MissionCycle.dayKey(MONDAY) == 4 + 7 * 2921
		and MissionCycle.dayKey(MONDAY + DAY - 1) == MissionCycle.dayKey(MONDAY)
		and MissionCycle.dayKey(MONDAY + DAY) == MissionCycle.dayKey(MONDAY) + 1
)
check(
	"weekKey : la semaine change le lundi 00:00 UTC",
	MissionCycle.weekKey(MONDAY) == MissionCycle.weekKey(MONDAY + 6 * DAY + 86399)
		and MissionCycle.weekKey(MONDAY + 7 * DAY) == MissionCycle.weekKey(MONDAY) + 1
		and MissionCycle.weekKey(MONDAY - 1) == MissionCycle.weekKey(MONDAY) - 1
)
check(
	"cle : valeurs invalides = 0",
	MissionCycle.dayKey(0 / 0) == 0
		and MissionCycle.dayKey(-5) == 0
		and MissionCycle.dayKey("x" :: any) == 0
		and MissionCycle.dayKey(math.huge) == 0
)

-- tirage : deterministe, une quotidienne par difficulte, 5 hebdomadaires, aucun hasard
local d1 = MissionCycle.dailyIds(MissionCycle.dayKey(T0), 1)
check("3 quotidiennes distinctes", #d1 == 3 and d1[1] ~= d1[2] and d1[2] ~= d1[3] and d1[1] ~= d1[3])
check(
	"tirage deterministe",
	table.concat(MissionCycle.dailyIds(MissionCycle.dayKey(T0), 1), ",") == table.concat(d1, ",")
)
check(
	"une facile, une moyenne, une difficile (etoiles 1, 2, 3) a tous les paliers",
	(function()
		for t = 1, MissionCycle.TIERS do
			for k = 0, 13 do
				local ids = MissionCycle.dailyIds(MissionCycle.dayKey(T0) + k, t)
				if #ids ~= 3 then
					return false
				end
				for i, id in ids do
					if def(id).stars ~= i or (def(id).minTier or 1) > t then
						return false
					end
				end
			end
		end
		return true
	end)()
)
check(
	"deux jours de suite : jamais la meme mission dans un groupe de difficulte",
	(function()
		for t = 1, MissionCycle.TIERS do
			for k = 0, 30 do
				local a = MissionCycle.dailyIds(MissionCycle.dayKey(T0) + k, t)
				local b = MissionCycle.dailyIds(MissionCycle.dayKey(T0) + k + 1, t)
				for i = 1, 3 do
					if a[i] == b[i] then
						return false
					end
				end
			end
		end
		return true
	end)()
)
check(
	"toutes les quotidiennes du palier tournent en 12 jours (Jungle : d_variant comprise)",
	(function()
		local seen = {}
		for k = 0, 11 do
			for _, id in MissionCycle.dailyIds(MissionCycle.dayKey(T0) + k, tier(2, 1)) do
				seen[id] = true
			end
		end
		for _, d in MissionCycle.DailyDefs do
			if not seen[d.id] then
				return false
			end
		end
		return true
	end)()
)
check(
	"intro : pas de mission d'espece ni de pelage rare au palier 1",
	(function()
		for k = 0, 20 do
			for _, id in MissionCycle.dailyIds(MissionCycle.dayKey(T0) + k, 1) do
				if id == "d_run_species" or id == "d_variant" then
					return false
				end
			end
			for _, id in MissionCycle.weeklyIds(MissionCycle.weekKey(T0) + k, 5) do
				if id == "w_rare" then
					return false
				end
			end
		end
		return true
	end)()
)
check(
	"5 hebdomadaires distinctes ; celles qui manquent tournent (toutes vues en 9 semaines)",
	(function()
		local seen = {}
		for i = 0, 8 do
			local ids = MissionCycle.weeklyIds(MissionCycle.weekKey(T0) + i, tier(3, 2))
			if #ids ~= 5 then
				return false
			end
			local uniq = {}
			for _, id in ids do
				if uniq[id] then
					return false
				end
				uniq[id] = true
				seen[id] = true
			end
		end
		for _, d in MissionCycle.WeeklyDefs do
			if not seen[d.id] then
				return false
			end
		end
		return true
	end)()
)

-- v98 S4 : cibles par palier. Plus aucun « 1/1 », cibles croissantes avec le niveau puis l'ile, especes disponibles.
check(
	"palier : (rang - 1) x 5 + niveau, borne 1..25 (ile terminee = niveau 5)",
	MissionCycle.tierOf(1, 1) == 1
		and MissionCycle.tierOf(2, 3) == 8
		and MissionCycle.tierOf(5, 99) == 25
		and MissionCycle.tierOf(0 / 0, nil) == 1
		and MissionCycle.rankOfTier(8) == 2
		and MissionCycle.levelOfTier(8) == 3
		and MissionCycle.clampTier(function()
			return 12
		end) == 12
		and MissionCycle.clampTier(function()
			error("x")
		end) == 1
)
check(
	"aucune quotidienne ni hebdomadaire a 1 (« 1/1 ») sauf la variante rare hebdomadaire (rare par nature)",
	(function()
		for t = 1, MissionCycle.TIERS do
			for _, d in MissionCycle.DailyDefs do
				if (d.minTier or 1) <= t and MissionCycle.scaled(d, t) < 2 then
					return false
				end
			end
			for _, d in MissionCycle.WeeklyDefs do
				if d.id ~= "w_rare" and (d.minTier or 1) <= t and MissionCycle.scaled(d, t) < 2 then
					return false
				end
			end
		end
		return true
	end)()
)
check(
	"cibles : jamais en baisse d'un niveau au suivant dans une ile",
	(function()
		for _, list in { MissionCycle.DailyDefs, MissionCycle.WeeklyDefs } do
			for _, d in list do
				for t = 1, MissionCycle.TIERS - 1 do
					if
						MissionCycle.levelOfTier(t) < 5
						and MissionCycle.scaled(d, t + 1) < MissionCycle.scaled(d, t)
					then
						return false
					end
				end
			end
		end
		return true
	end)()
)
check(
	"plus dur qu'avant (v97) : captures et explorations de la semaine, distance en UNE course",
	MissionCycle.scaled(def("d_capture"), tier(1, 5)) >= 6
		and MissionCycle.scaled(def("d_run_distance"), tier(1, 5)) >= 1500
		and MissionCycle.scaled(def("w_distance"), tier(2, 1)) >= 30000
		and MissionCycle.scaled(def("d_crate"), tier(1, 1)) > 6
)
check(
	"intro genereuse : palier 1 atteignable par un debutant (Savane : 781 m par course en moyenne)",
	MissionCycle.scaled(def("d_run_distance"), 1) <= 600
		and MissionCycle.scaled(def("d_capture"), 1) <= 3
		and MissionCycle.scaled(def("d_explore"), 1) <= 3
		and MissionCycle.scaled(def("w_species"), 1) <= 2
)
check(
	"especes en une course / de la semaine : jamais plus que les especes de l'ile ouvertes au niveau",
	(function()
		for rank, island in Islands.Order do
			for level = 1, 5 do
				local n = 0
				for name in SpawnProgression.Table do
					if
						IslandProgress.islandOfSpecies(name) == island
						and SpawnProgression.discoverable(name, level)
					then
						n += 1
					end
				end
				local t = tier(rank, level)
				local dRun, dWeek = def("d_run_species"), def("w_species")
				if (dRun.minTier or 1) <= t and MissionCycle.scaled(dRun, t) > n then
					return false
				end
				if MissionCycle.scaled(dWeek, t) > n then
					return false
				end
			end
		end
		return true
	end)()
)
check(
	"chiffres affiches avec separateur de milliers",
	MissionCycle.formatNumber(1500) == "1\u{00A0}500"
		and MissionCycle.formatNumber(30000) == "30\u{00A0}000"
		and MissionCycle.formatNumber(999) == "999"
		and MissionCycle.formatNumber(1000000) == "1\u{00A0}000\u{00A0}000"
)

-- changement de jour : progression et reclamations remises a zero, bonus du jour re-reclamable
local s = MissionCycle.newState(T0, 1)
for _, id in s.d.ids do
	complete(s, id, T0, 1)
end
local totalDay = 0
for _, id in s.d.ids do
	local ok, r = MissionCycle.claim(s, id, T0, 1)
	check("quotidienne reclamee : " .. id, ok and r.coins == MissionCycle.DAILY_REWARD[def(id).stars])
	totalDay += ok and r.coins or 0
end
-- v98 S4 : 80 + 120 + 200 (facile, moyenne, difficile) = 400 en Savane (300 avant : objectifs bien plus longs)
check("3 quotidiennes = 400 pieces en Savane", totalDay == 400)
local okB, rB = MissionCycle.claim(s, "bonus_day", T0, 1)
check("bonus des 3 quotidiennes : montant fixe 150", okB and rB.coins == 150)
check("bonus du jour : une seule fois", select(2, MissionCycle.claim(s, "bonus_day", T0 + 60, 1)) == "deja_reclamee")
check(
	"reclamer apres reclamation : toutes les quotidiennes refusees",
	(function()
		for _, id in s.d.ids do
			if select(2, MissionCycle.claim(s, id, T0 + 5, 1)) ~= "deja_reclamee" then
				return false
			end
		end
		return true
	end)()
)

-- anti-doublon : reconnexion immediate (sauvegarde puis rechargement au meme instant)
local sanitized = Profile.sanitize({ Version = 2, Missions = { cycle = MissionCycle.toSaved(s) } })
check(
	"sanitize : le blob garde les reclamations (profondeur du profil)",
	sanitized.Missions.cycle.dClaimed ~= nil and next(sanitized.Missions.cycle.dClaimed) ~= nil
)
local re = MissionCycle.fromSaved(sanitized.Missions.cycle, T0 + 2, 1)
check(
	"reconnexion immediate : meme etat, rien de re-reclamable",
	(function()
		for _, id in re.d.ids do
			if select(2, MissionCycle.claim(re, id, T0 + 2, 1)) ~= "deja_reclamee" then
				return false
			end
		end
		return select(2, MissionCycle.claim(re, "bonus_day", T0 + 2, 1)) == "deja_reclamee"
	end)()
)
check(
	"reconnexion immediate : la progression n'est pas remise a zero",
	(function()
		local v = MissionCycle.view(re, T0 + 2, 1)
		return v.Daily[1].status == "claimed" and v.Daily[1].progress == v.Daily[1].target
	end)()
)

-- jour suivant : nouveau tirage, tout remis a zero, reclamable de nouveau
local nextDay = T0 + DAY
check(
	"jour suivant : reset",
	MissionCycle.rollover(s, nextDay, 1)
		and s.d.day == MissionCycle.dayKey(nextDay)
		and next(s.d.claimed) == nil
		and next(s.d.progress) == nil
)
check(
	"jour suivant : ids du jour suivant",
	table.concat(s.d.ids, ",") == table.concat(MissionCycle.dailyIds(MissionCycle.dayKey(nextDay), 1), ",")
)
check(
	"jour suivant : bonus du jour de nouveau en attente (pas eligible a zero)",
	select(2, MissionCycle.claim(s, "bonus_day", nextDay, 1)) == "incomplete"
)
check("meme jour : pas de reset", not MissionCycle.rollover(s, nextDay + 3600, 1))
check(
	"une seconde avant minuit : meme jour ; a minuit : jour suivant",
	(function()
		local x = MissionCycle.newState(MONDAY, 1)
		return not MissionCycle.rollover(x, MONDAY + DAY - 1, 1) and MissionCycle.rollover(x, MONDAY + DAY, 1)
	end)()
)
check(
	"la semaine n'est pas remise a zero par le changement de jour",
	(function()
		local x = MissionCycle.newState(MONDAY, 1)
		MissionCycle.applyEvent(x, { type = "finish_run" }, MONDAY, 1)
		MissionCycle.rollover(x, MONDAY + 3 * DAY, 1)
		for _, id in x.w.ids do
			if id == "w_explore" then
				return x.w.progress.w_explore == 1
			end
		end
		return true
	end)()
)

-- horloge qui recule : aucun reset, aucun doublon
do
	local x = MissionCycle.newState(T0, 1)
	complete(x, x.d.ids[1], T0, 1)
	local id = x.d.ids[1]
	check("horloge arriere : reclamation normale", select(1, MissionCycle.claim(x, id, T0, 1)))
	check(
		"horloge arriere de 5 jours : aucun reset",
		not MissionCycle.rollover(x, T0 - 5 * DAY, 1) and x.d.day == MissionCycle.dayKey(T0) and x.d.claimed[id] == true
	)
	check(
		"horloge arriere : pas de re-reclamation",
		select(2, MissionCycle.claim(x, id, T0 - 5 * DAY, 1)) == "deja_reclamee"
	)
	local y = MissionCycle.newState(T0 + 3 * DAY, 1)
	MissionCycle.rollover(y, T0, 1)
	check(
		"horloge arriere : la cle ne recule jamais",
		y.d.day == MissionCycle.dayKey(T0 + 3 * DAY) and y.w.week == MissionCycle.weekKey(T0 + 3 * DAY)
	)
	check(
		"retour a l'heure apres un recul : toujours une seule recompense",
		select(2, MissionCycle.claim(x, id, T0 + 60, 1)) == "deja_reclamee"
	)
	-- sauvegarde ecrite avec un jour dans le futur (recul d'horloge) : rechargee sans perdre les reclamations
	local fut = MissionCycle.newState(T0 + DAY, 1)
	fut.d.claimed[fut.d.ids[1]] = true
	local z = MissionCycle.fromSaved(MissionCycle.toSaved(fut), T0, 1)
	check(
		"sauvegarde dans le futur proche : reclamation conservee",
		z.d.day == MissionCycle.dayKey(T0 + DAY) and z.d.claimed[fut.d.ids[1]] == true
	)
	local far = MissionCycle.toSaved(MissionCycle.newState(T0, 1))
	far.dDay = MissionCycle.dayKey(T0) + 400 -- valeur corrompue : ne bloque pas les missions pendant un an
	local w2 = MissionCycle.fromSaved(far, T0, 1)
	check("cle corrompue (trop loin) : ignoree", w2.d.day == MissionCycle.dayKey(T0))
end

-- hebdomadaires : progression, bonus 4/5 et 5/5, une fois par semaine, reset du lundi (palier 6 = Jungle niveau 1)
do
	local x = MissionCycle.newState(T0, 6)
	for _, id in x.w.ids do
		complete(x, id, T0, 6)
	end
	-- « Terminer 12 quotidiennes » : seulement par reclamations reelles de quotidiennes
	local dailiesNeeded = x.w.ids and table.find(x.w.ids, "w_dailies") ~= nil
	local claimed = 0
	for _, id in x.w.ids do
		if id ~= "w_dailies" then
			local ok, r = MissionCycle.claim(x, id, T0, 6)
			if ok then
				claimed += 1
				check("hebdomadaire Jungle : 400 x 1,4 = 560", r.coins == 560)
			end
		end
	end
	check("hebdomadaires reclamees", claimed == (dailiesNeeded and 4 or 5))
	if dailiesNeeded then
		check(
			"w_dailies : ne se termine pas sans quotidiennes reclamees",
			select(2, MissionCycle.claim(x, "w_dailies", T0, 6)) == "incomplete"
		)
		check("bonus 5/5 non eligible a 4", select(2, MissionCycle.claim(x, "bonus_week5", T0, 6)) == "incomplete")
		local ok4, r4 = MissionCycle.claim(x, "bonus_week4", T0, 6)
		check("bonus 4 sur 5 : 400 x 1,4 = 560", ok4 and r4.coins == 560)
		check(
			"bonus 4 sur 5 : une seule fois",
			select(2, MissionCycle.claim(x, "bonus_week4", T0 + 9, 6)) == "deja_reclamee"
		)
		-- 12 quotidiennes reclamees sur plusieurs jours de la semaine
		local day = T0
		for i = 1, 4 do
			local now = T0 + (i - 1) * DAY
			MissionCycle.rollover(x, now, 6)
			for _, id in x.d.ids do
				complete(x, id, now, 6)
				MissionCycle.claim(x, id, now, 6)
			end
			day = now
		end
		check("12 quotidiennes reclamees en 4 jours", x.w.dailies == 12)
		local okw, rw = MissionCycle.claim(x, "w_dailies", day, 6)
		check("w_dailies reclamable apres 12 quotidiennes", okw and rw.coins == 560)
		local ok5, r5 = MissionCycle.claim(x, "bonus_week5", day, 6)
		check("bonus 5 sur 5 : 1000 x 1,4 = 1400", ok5 and r5.coins == 1400)
		check(
			"bonus 5 sur 5 : une seule fois",
			select(2, MissionCycle.claim(x, "bonus_week5", day + 9, 6)) == "deja_reclamee"
		)
	end
	local nextWeek = MONDAY + 7 * DAY
	check(
		"lundi suivant : nouvelle semaine, tout a zero",
		MissionCycle.rollover(x, nextWeek, 6)
			and next(x.w.claimed) == nil
			and x.w.dailies == 0
			and next(x.w.species) == nil
	)
	check(
		"lundi suivant : bonus de nouveau en attente",
		select(2, MissionCycle.claim(x, "bonus_week4", nextWeek, 6)) == "incomplete"
	)
	check(
		"dimanche 23:59:59 : meme semaine",
		(function()
			local y = MissionCycle.newState(MONDAY, 1)
			local wk = y.w.week
			MissionCycle.rollover(y, MONDAY + 7 * DAY - 1, 1)
			return y.w.week == wk and y.w.ids ~= nil
		end)()
	)
end

-- recompenses : fixes, suivent l'ile et la difficulte ; Savane / Antique = 400 / 1 280 par jour
check(
	"recompense quotidienne facile : 80 x mult. d'ile",
	(function()
		for rank, mult in { 1, 1.4, 1.9, 2.5, 3.2 } do
			local x = MissionCycle.newState(T0, tier(rank))
			complete(x, x.d.ids[1], T0, tier(rank))
			local ok, r = MissionCycle.claim(x, x.d.ids[1], T0, tier(rank))
			if not (ok and r.coins == math.floor(80 * mult)) then
				return false
			end
		end
		return true
	end)()
)
check(
	"Antique : 3 quotidiennes = 1 280",
	math.floor(80 * MissionCycle.mult(5))
				+ math.floor(120 * MissionCycle.mult(5))
				+ math.floor(200 * MissionCycle.mult(5))
			== 1280
		and MissionCycle.mult(1) == 1
)
check(
	"rang hors bornes ramene a 1..5",
	MissionCycle.mult(0) == 1 and MissionCycle.mult(99) == MissionCycle.mult(5) and MissionCycle.mult(0 / 0) == 1
)
check(
	"cibles et recompenses figees a l'ouverture du jour (palier change en cours de jour)",
	(function()
		local x = MissionCycle.newState(T0, 1)
		local before = MissionCycle.view(x, T0, 1).Daily[1]
		local after = MissionCycle.view(x, T0 + 60, 25).Daily[1]
		return before.target == after.target and before.reward.coins == after.reward.coins
	end)()
)
check(
	"palier evalue paresseusement : seulement a l'ouverture d'un jour",
	(function()
		local calls = 0
		local f = function()
			calls += 1
			return 7
		end
		local x = MissionCycle.newState(T0, f)
		for _ = 1, 20 do
			MissionCycle.applyEvent(x, { type = "distance", amount = 100 }, T0 + 5, f)
		end
		local n1 = calls
		MissionCycle.rollover(x, T0 + DAY, f)
		return n1 == 1 and calls == 2 and x.d.tier == 7
	end)()
)
check(
	"recompenses sans hasard : deux joueurs, memes montants",
	(function()
		local a, b = MissionCycle.newState(T0, 13), MissionCycle.newState(T0, 13)
		local va, vb = MissionCycle.view(a, T0, 13), MissionCycle.view(b, T0, 13)
		for i = 1, 3 do
			if va.Daily[i].reward.coins ~= vb.Daily[i].reward.coins or va.Daily[i].id ~= vb.Daily[i].id then
				return false
			end
		end
		return true
	end)()
)

-- D11 : « recolter des pieces » = ~3,5 courses de l'ile (economy_sim : debutant au niveau 1 de la Savane, intermediaire
-- au niveau 5 ; puis intermediaire -> avance sur les iles suivantes). Tolerance 3 a 4 courses.
check(
	"D11 : cible de pieces = 3 a 4 courses de l'ile au profil attendu",
	(function()
		local ref = {
			{ 146, 398 },
			{ 508, 1002 },
			{ 630, 1253 },
			{ 774, 1547 },
			{ 921, 1849 },
		}
		local coins = def("d_coins")
		for rank, r in ref do
			for _, lv in { 1, 5 } do
				local ratio = MissionCycle.scaled(coins, tier(rank, lv)) / r[lv == 1 and 1 or 2]
				if ratio < 3 or ratio > 4 then
					return false
				end
			end
		end
		return true
	end)()
)
check(
	"D11 : le garde-fou de course couvre la cible (plafond d'evenement >= garde-fou x 3,2)",
	MissionCycle.EVENT_CAP.coins >= Economy.maxCoinsPerRun("Olympus")
)
check(
	"D11 : cible de caisses d'une journee realiste (<= densite x 5 km, ~5 courses)",
	(function()
		for t = 1, MissionCycle.TIERS do
			local crates = MissionCycle.scaled(def("d_crate"), t)
			if crates > Economy.CONFIG.CratesPerKm * 5 or crates < 2 then
				return false
			end
		end
		return true
	end)()
)
check(
	"D11 : recompense du jour (400 x mult) <= 3 courses de l'ile (pas d'argent facile)",
	400 * MissionCycle.mult(1) <= 3 * 146 and 400 * MissionCycle.mult(5) <= 3 * 1849
)
check(
	"distance en une course : sous le record moyen d'un joueur avance (economy_sim : 3 155 m en Savane)",
	(function()
		for t = 1, MissionCycle.TIERS do
			if MissionCycle.scaled(def("d_run_distance"), t) > 2500 then
				return false
			end
		end
		return MissionCycle.scaled(def("w_best_distance"), tier(1, 5)) <= 3155
	end)()
)

-- evenements : anti-exploit
do
	local x = MissionCycle.newState(T0, 1)
	local ids = x.d.ids
	local before = MissionCycle.view(x, T0, 1)
	MissionCycle.applyEvent(x, { type = "distance", amount = 1 / 0 }, T0, 1)
	MissionCycle.applyEvent(x, { type = "distance", amount = 0 / 0 }, T0, 1)
	MissionCycle.applyEvent(x, { type = "distance", amount = -1 }, T0, 1)
	MissionCycle.applyEvent(x, { type = "distance", amount = 0.2 }, T0, 1)
	MissionCycle.applyEvent(x, { type = "inconnu", amount = 5 }, T0, 1)
	MissionCycle.applyEvent(x, "x" :: any, T0, 1)
	MissionCycle.applyEvent(x, { type = 4 } :: any, T0, 1)
	local after = MissionCycle.view(x, T0, 1)
	check(
		"evenements invalides ignores",
		(function()
			for i = 1, 3 do
				if before.Daily[i].progress ~= after.Daily[i].progress then
					return false
				end
			end
			return true
		end)()
	)
	-- un evenement geant est plafonne
	MissionCycle.applyEvent(x, { type = "distance", amount = 1e9 }, T0, 1)
	MissionCycle.applyEvent(x, { type = "coins", amount = 1e9 }, T0, 1)
	local vx = MissionCycle.view(x, T0, 1)
	local ok = true
	for _, row in vx.Daily do
		if row.id == "d_coins" and row.progress ~= 7000 and row.progress ~= row.target then
			ok = false
		end
	end
	for _, row in vx.Weekly do
		if row.id == "w_distance" and row.progress ~= 1000 then
			ok = false
		end
	end
	check("un evenement est plafonne", ok)
	check(
		"record d'UNE course : deux courses de 400 m ne valent pas 800 m ; champ geant plafonne a la cible",
		(function()
			local y = MissionCycle.newState(T0, 1)
			y.d.ids = { "d_run_distance", "d_jumps", "d_run_survive" } -- jour force (test)
			MissionCycle.applyEvent(y, { type = "run", distance = 400, swaps = 4 }, T0, 1)
			MissionCycle.applyEvent(y, { type = "run", distance = 400, swaps = 4 }, T0, 1)
			local p1, j1 = y.d.progress.d_run_distance, y.d.progress.d_jumps
			MissionCycle.applyEvent(y, { type = "run", distance = 1e12, duration = 0 / 0 }, T0, 1)
			return p1 == 400
				and j1 == 8 -- les sauts, eux, se cumulent sur la journee
				and y.d.progress.d_run_distance == MissionCycle.scaled(def("d_run_distance"), 1)
				and y.d.progress.d_run_survive == nil
		end)()
	)
	check(
		"pelage rare : seule une capture « fancy » compte",
		(function()
			local y = MissionCycle.newState(T0, 6)
			y.d.ids = { "d_explore", "d_capture", "d_variant" }
			MissionCycle.applyEvent(y, { type = "capture", animal = "Tiger" }, T0, 6)
			MissionCycle.applyEvent(y, { type = "capture", animal = "Tiger", fancy = true }, T0, 6)
			return y.d.progress.d_variant == 1 and y.d.progress.d_capture == 2
		end)()
	)
	check(
		"w_species : compte des especes DIFFERENTES (pas de doublon)",
		(function()
			local w = MissionCycle.newState(T0, 1)
			local wid = nil
			-- on cherche une semaine qui porte w_species
			for k = 0, 5 do
				local test = MissionCycle.newState(T0 + k * 7 * DAY, 1)
				if table.find(test.w.ids, "w_species") then
					w = test
					wid = T0 + k * 7 * DAY
					break
				end
			end
			for _ = 1, 20 do
				MissionCycle.applyEvent(w, { type = "capture", animal = "Zebre" }, wid, 1)
			end
			local row
			for _, r in MissionCycle.view(w, wid, 1).Weekly do
				if r.id == "w_species" then
					row = r
				end
			end
			return row ~= nil and row.progress == 1
		end)()
	)
	check(
		"generation 1 (jour ouvert avant la refonte) : quotidienne d'espece de l'ile, seule une espece de l'ile compte",
		(function()
			local w
			for k = 0, 5 do
				local day = MissionCycle.dayKey(T0) + k
				if table.find(MissionCycle.legacyDailyIds(day), "d_species") then
					w = MissionCycle.fromSaved({ dDay = day, dRank = 1 }, day * DAY + 50, 1)
					break
				end
			end
			if not w or w.d.gen ~= 1 then
				return false
			end
			local now = w.d.day * DAY + 100
			MissionCycle.applyEvent(w, { type = "capture", animal = "Tigre", island = "Jungle" }, now, 1)
			local p1 = w.d.progress.d_species or 0
			MissionCycle.applyEvent(w, { type = "capture", animal = "Zebre", island = "Savanna" }, now, 1)
			return p1 == 0 and w.d.progress.d_species == 1
		end)()
	)
	check(
		"ids absents du jour : refuses",
		(function()
			local other
			for _, d in MissionCycle.DailyDefs do
				if not table.find(ids, d.id) then
					other = d.id
				end
			end
			return select(2, MissionCycle.claim(x, other, T0, 1)) == "inconnue"
				and select(2, MissionCycle.claim(x, 5 :: any, T0, 1)) == "inconnue"
				and select(2, MissionCycle.claim(x, "p_rare", T0, 1)) == "inconnue"
		end)()
	)
end

-- v98 S4 : migration d'une sauvegarde d'avant la refonte (sans dGen / wGen). Le jour et la semaine en cours gardent leurs
-- missions d'origine : une mission remplie hier soir reste reclamable, une reclamation reste faite, rien n'est perdu.
do
	local day, week = MissionCycle.dayKey(T0), MissionCycle.weekKey(T0)
	local legacyIds = MissionCycle.legacyDailyIds(day)
	local legacyW = MissionCycle.legacyWeeklyIds(week)
	local saved = {
		version = 1,
		dDay = day,
		dRank = 2,
		dProgress = { [legacyIds[1]] = 999999, [legacyIds[2]] = 1 },
		dClaimed = { [legacyIds[3]] = true },
		wWeek = week,
		wRank = 2,
		wProgress = { w_explore = 7 },
		wClaimed = {},
		wSpecies = { Zebra = true },
		wDailies = 1,
		bonus = {},
	}
	local x =
		MissionCycle.fromSaved(Profile.sanitize({ Version = 2, Missions = { cycle = saved } }).Missions.cycle, T0, 3)
	check(
		"migration : jour en cours = generation 1, memes ids",
		x.d.gen == 1 and table.concat(x.d.ids, ",") == table.concat(legacyIds, ",")
	)
	local ok, r = MissionCycle.claim(x, legacyIds[1], T0, 3)
	check("migration : mission deja remplie reclamable au tarif d'origine (100 x 1,4)", ok and r.coins == 140)
	check(
		"migration : reclamation deja faite conservee",
		select(2, MissionCycle.claim(x, legacyIds[3], T0, 3)) == "deja_reclamee"
	)
	check(
		"migration : semaine en cours = generation 1 (progression conservee)",
		x.w.gen == 1
			and table.concat(x.w.ids, ",") == table.concat(legacyW, ",")
			and (not table.find(legacyW, "w_explore") or x.w.progress.w_explore == 7)
			and x.w.species.Zebra == true
			and x.w.dailies == 2
	)
	local re = MissionCycle.fromSaved(MissionCycle.toSaved(x), T0 + 10, 3)
	check("migration : la generation 1 survit a une sauvegarde", re.d.gen == 1 and re.d.claimed[legacyIds[1]] == true)
	MissionCycle.rollover(x, T0 + DAY, 3)
	check(
		"migration : le lendemain, nouvelles missions (generation 2, palier courant)",
		x.d.gen == 2
			and x.d.tier == 3
			and table.concat(x.d.ids, ",") == table.concat(MissionCycle.dailyIds(day + 1, 3), ",")
	)
	MissionCycle.rollover(x, MONDAY + 7 * DAY, 3)
	check("migration : la semaine suivante aussi", x.w.gen == 2 and #x.w.ids == 5)
	check(
		"fusion : generation et palier a jour egal = les plus recents",
		(function()
			local m = MissionCycle.merge(
				{ dDay = day, dRank = 1, dProgress = {}, dClaimed = { d_crate = true } },
				MissionCycle.toSaved(MissionCycle.newState(T0, 4))
			)
			return m.dGen == 2 and m.dTier == 4 and m.dClaimed.d_crate == true
		end)()
	)
end

-- fusion de sessions (SaveMerge) : jamais deux versements
do
	local a = MissionCycle.newState(T0, 1)
	local b = MissionCycle.newState(T0, 1)
	complete(a, a.d.ids[1], T0, 1)
	MissionCycle.claim(a, a.d.ids[1], T0, 1)
	check(
		"fusion : meme jour, reclamations en union",
		(function()
			local mergedSaved = MissionCycle.merge(MissionCycle.toSaved(b), MissionCycle.toSaved(a))
			local back = MissionCycle.fromSaved(mergedSaved, T0, 1)
			return back.d.claimed[a.d.ids[1]] == true
				and select(2, MissionCycle.claim(back, a.d.ids[1], T0, 1)) == "deja_reclamee"
		end)()
	)
	local newer = MissionCycle.newState(T0 + 2 * DAY, 1)
	check(
		"fusion : le jour le plus recent l'emporte (jamais de retour en arriere)",
		(function()
			local m =
				MissionCycle.merge(MissionCycle.toSaved(MissionCycle.newState(T0, 1)), MissionCycle.toSaved(newer))
			local m2 =
				MissionCycle.merge(MissionCycle.toSaved(newer), MissionCycle.toSaved(MissionCycle.newState(T0, 1)))
			return m.dDay == MissionCycle.dayKey(T0 + 2 * DAY) and m2.dDay == MissionCycle.dayKey(T0 + 2 * DAY)
		end)()
	)
	-- via SaveMerge.merge : profil de session + profil stocke
	local mine =
		Profile.sanitize({ Version = 2, Missions = { cycle = MissionCycle.toSaved(MissionCycle.newState(T0, 1)) } })
	local stored = Profile.sanitize({ Version = 2, Missions = { cycle = MissionCycle.toSaved(a) } })
	local merged = SaveMerge.merge(Profile, mine, stored)
	check(
		"SaveMerge : une reclamation deja stockee n'est pas perdue",
		merged ~= nil and merged.Missions.cycle.dClaimed[a.d.ids[1]] == true
	)
end

print(string.format("missioncycle : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
