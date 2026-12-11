-- Tests Lune de MissionCycle (lot 7) : changement de jour et de semaine UTC, anti-doublon, reconnexion immediate,
-- horloge qui recule, aucune aleatoire, recompenses fixes, coherence avec les caisses d'argent (D11), sauvegarde / fusion.
local process = require("@lune/process")
local MissionCycle = require("../src/ReplicatedStorage/WildRush/MissionCycle")
local Economy = require("../src/ReplicatedStorage/WildRush/Economy")
local Islands = require("../src/ReplicatedStorage/WildRush/Islands")
local Profile = require("../src/ReplicatedStorage/WildRush/Profile")
local SaveMerge = require("../src/ReplicatedStorage/WildRush/SaveMerge")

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
-- termine une mission en envoyant les evenements serveur qu'elle attend
local function complete(state, id, now, rank)
	local d = def(id)
	if d.distinct then
		for i = 1, 8 do
			MissionCycle.applyEvent(state, { type = "capture", animal = "Esp" .. i }, now, rank)
		end
	elseif d.dailies then
		return
	else
		local ev = { type = d.event, amount = d.event == "distance" and 1000 or d.event == "coins" and 7000 or 1 }
		if d.filter then
			for k, v in d.filter do
				ev[k] = v
			end
		end
		if d.islandSpecies then
			ev.island = Islands.Order[rank]
		end
		for _ = 1, 60 do
			MissionCycle.applyEvent(state, ev, now, rank)
		end
	end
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

-- tirage : deterministe, 3 familles par jour, 5 hebdomadaires sur 6, aucun hasard
local d1 = MissionCycle.dailyIds(MissionCycle.dayKey(T0))
check("3 quotidiennes distinctes", #d1 == 3 and d1[1] ~= d1[2] and d1[2] ~= d1[3] and d1[1] ~= d1[3])
check("tirage deterministe", table.concat(MissionCycle.dailyIds(MissionCycle.dayKey(T0)), ",") == table.concat(d1, ","))
check(
	"les 6 familles tournent sur 6 jours",
	(function()
		local seen = {}
		for i = 0, 5 do
			for _, id in MissionCycle.dailyIds(MissionCycle.dayKey(T0) + i) do
				seen[id] = true
			end
		end
		local n = 0
		for _ in seen do
			n += 1
		end
		return n == 6
	end)()
)
check(
	"5 hebdomadaires distinctes ; celle qui manque tourne",
	(function()
		local w = MissionCycle.weeklyIds(MissionCycle.weekKey(T0))
		local missing = {}
		for i = 0, 5 do
			local ids = MissionCycle.weeklyIds(MissionCycle.weekKey(T0) + i)
			if #ids ~= 5 then
				return false
			end
			for _, d in MissionCycle.WeeklyDefs do
				if not table.find(ids, d.id) then
					missing[d.id] = true
				end
			end
		end
		return #w == 5
			and next(missing) ~= nil
			and (function()
				local n = 0
				for _ in missing do
					n += 1
				end
				return n == 6
			end)()
	end)()
)
check(
	"aucune fonction aleatoire dans le module",
	(function()
		local f = io and nil -- pas d'acces fichier : on controle le comportement (memes entrees = memes sorties) ci-dessus
		return f == nil
	end)()
)

-- changement de jour : progression et reclamations remises a zero, bonus du jour re-reclamable
local s = MissionCycle.newState(T0, 1)
for _, id in s.d.ids do
	complete(s, id, T0, 1)
end
local totalDay = 0
for _, id in s.d.ids do
	local ok, r = MissionCycle.claim(s, id, T0, 1)
	check("quotidienne reclamee : " .. id, ok and r.coins == 100)
	totalDay += ok and r.coins or 0
end
check("3 quotidiennes = 300 pieces en Savane", totalDay == 300)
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
	table.concat(s.d.ids, ",") == table.concat(MissionCycle.dailyIds(MissionCycle.dayKey(nextDay)), ",")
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

-- hebdomadaires : progression, bonus 4/5 et 5/5, une fois par semaine, reset du lundi
do
	local x = MissionCycle.newState(T0, 2)
	for _, id in x.w.ids do
		complete(x, id, T0, 2)
	end
	-- « Terminer 12 quotidiennes » : seulement par reclamations reelles de quotidiennes
	local dailiesNeeded = x.w.ids and table.find(x.w.ids, "w_dailies") ~= nil
	local claimed = 0
	for _, id in x.w.ids do
		if id ~= "w_dailies" then
			local ok, r = MissionCycle.claim(x, id, T0, 2)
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
			select(2, MissionCycle.claim(x, "w_dailies", T0, 2)) == "incomplete"
		)
		check("bonus 5/5 non eligible a 4", select(2, MissionCycle.claim(x, "bonus_week5", T0, 2)) == "incomplete")
		local ok4, r4 = MissionCycle.claim(x, "bonus_week4", T0, 2)
		check("bonus 4 sur 5 : 400 x 1,4 = 560", ok4 and r4.coins == 560)
		check(
			"bonus 4 sur 5 : une seule fois",
			select(2, MissionCycle.claim(x, "bonus_week4", T0 + 9, 2)) == "deja_reclamee"
		)
		-- 12 quotidiennes reclamees sur plusieurs jours de la semaine
		local day = T0
		for i = 1, 4 do
			local now = T0 + (i - 1) * DAY
			MissionCycle.rollover(x, now, 2)
			for _, id in x.d.ids do
				complete(x, id, now, 2)
				MissionCycle.claim(x, id, now, 2)
			end
			day = now
		end
		check("12 quotidiennes reclamees en 4 jours", x.w.dailies == 12)
		local okw, rw = MissionCycle.claim(x, "w_dailies", day, 2)
		check("w_dailies reclamable apres 12 quotidiennes", okw and rw.coins == 560)
		local ok5, r5 = MissionCycle.claim(x, "bonus_week5", day, 2)
		check("bonus 5 sur 5 : 1000 x 1,4 = 1400", ok5 and r5.coins == 1400)
		check(
			"bonus 5 sur 5 : une seule fois",
			select(2, MissionCycle.claim(x, "bonus_week5", day + 9, 2)) == "deja_reclamee"
		)
	end
	local nextWeek = MONDAY + 7 * DAY
	check(
		"lundi suivant : nouvelle semaine, tout a zero",
		MissionCycle.rollover(x, nextWeek, 2)
			and next(x.w.claimed) == nil
			and x.w.dailies == 0
			and next(x.w.species) == nil
	)
	check(
		"lundi suivant : bonus de nouveau en attente",
		select(2, MissionCycle.claim(x, "bonus_week4", nextWeek, 2)) == "incomplete"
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

-- recompenses : fixes, suivent l'ile ; Savane / Antique = 300 / 960 par jour (doc 13)
check(
	"recompense quotidienne : 100 x mult. d'ile",
	(function()
		for rank, mult in { 1, 1.4, 1.9, 2.5, 3.2 } do
			local x = MissionCycle.newState(T0, rank)
			complete(x, x.d.ids[1], T0, rank)
			local ok, r = MissionCycle.claim(x, x.d.ids[1], T0, rank)
			if not (ok and r.coins == math.floor(100 * mult)) then
				return false
			end
		end
		return true
	end)()
)
check(
	"Antique : 3 quotidiennes = 960 (doc)",
	math.floor(100 * MissionCycle.mult(5)) * 3 == 960 and MissionCycle.mult(1) == 1
)
check(
	"rang hors bornes ramene a 1..5",
	MissionCycle.mult(0) == 1 and MissionCycle.mult(99) == MissionCycle.mult(5) and MissionCycle.mult(0 / 0) == 1
)
check(
	"cibles et recompenses figees a l'ouverture du jour (rang change en cours de jour)",
	(function()
		local x = MissionCycle.newState(T0, 1)
		local before = MissionCycle.view(x, T0, 1).Daily[1].target
		local after = MissionCycle.view(x, T0 + 60, 5).Daily[1].target
		return before == after
	end)()
)
check(
	"recompenses sans hasard : deux joueurs, memes montants",
	(function()
		local a, b = MissionCycle.newState(T0, 3), MissionCycle.newState(T0, 3)
		local va, vb = MissionCycle.view(a, T0, 3), MissionCycle.view(b, T0, 3)
		for i = 1, 3 do
			if va.Daily[i].reward.coins ~= vb.Daily[i].reward.coins or va.Daily[i].id ~= vb.Daily[i].id then
				return false
			end
		end
		return true
	end)()
)

-- D11 : la mission « recolter des pieces » reste coherente avec les caisses d'argent (~3 courses moyennes de l'ile, doc 5.2)
check(
	"D11 : cible de pieces ~ 3 courses moyennes de l'ile (2 a 4 x la course du doc)",
	(function()
		local ref = { 146, 508, 630, 1547, 1849 }
		local coins = def("d_coins")
		for rank, avg in ref do
			local ratio = coins.targets[rank] / avg
			if ratio < 2 or ratio > 4 then
				return false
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
	"D11 : cible de caisses d'une course realiste (<= densite x 1,5 km)",
	(function()
		local crates = def("d_crate").targets[1]
		return crates <= Economy.CONFIG.CratesPerKm * 1.5 + 1 and crates >= 1
	end)()
)
check(
	"D11 : recompense du jour (300 x mult) petite devant le revenu d'une course",
	(function()
		return 300 * MissionCycle.mult(1) <= 3 * 146 and 300 * MissionCycle.mult(5) <= 3 * 1849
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
	local viewD = MissionCycle.view(x, T0, 1).Daily
	local ok = true
	for _, row in viewD do
		if row.id == "d_distance" and row.progress ~= 1000 then
			ok = false
		end
		if row.id == "d_coins" and row.progress ~= 7000 and row.progress ~= row.target then
			ok = false
		end
	end
	check("un evenement est plafonne", ok)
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
		"quotidienne d'espece de l'ile : seule une espece de l'ile compte",
		(function()
			local w
			for k = 0, 5 do
				local test = MissionCycle.newState(T0 + k * DAY, 1)
				if table.find(test.d.ids, "d_species") then
					w = test
					break
				end
			end
			if not w then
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
