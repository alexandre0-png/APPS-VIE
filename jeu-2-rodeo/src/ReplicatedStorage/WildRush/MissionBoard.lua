-- MissionBoard : tableau des missions du joueur (logique PURE, aucun service Roblox, testable sous Lune).
-- Lot 7 : regroupe les SUCCES (Missions.lua, reclames une seule fois) et le cycle quotidien / hebdomadaire (MissionCycle.lua,
-- cle de jour et de semaine UTC, anti-doublon). Plus de renouvellement horaire ni de defis a part (fusionnes dans les 3
-- quotidiennes). Le temps vient TOUJOURS du serveur (os.time) ; le palier aussi (v98 S4 : argument `rank` des fonctions
-- ci-dessous = palier 1..25 = (rang d'ile - 1) x 5 + niveau d'exploration, nombre ou fonction, voir MissionCycle).
-- Mule de mission (avantage payant, lot 8 pour son recentrage) : pieces des quotidiennes / hebdomadaires x MULE_MULT, plafonnees.
-- Elle ne renouvelle plus rien : une mission ne se reclame jamais deux fois par jour ou par semaine.
local Missions, MissionCycle
if script and script.Parent then
	Missions = require(script.Parent:WaitForChild("Missions"))
	MissionCycle = require(script.Parent:WaitForChild("MissionCycle"))
else
	Missions = require("./Missions")
	MissionCycle = require("./MissionCycle")
end

local MissionBoard = {}

MissionBoard.MULE_MULT = 2 -- multiplicateur des pieces des quotidiennes / hebdomadaires sous Mule
MissionBoard.MAX_CLAIM_COINS = 5000 -- plafond de pieces d'une reclamation (apres multiplicateur)
MissionBoard.FOREVER_SECONDS = 20 * 365 * 86400 -- au-dela : Mule consideree permanente (affichage)

function MissionBoard.muleActive(muleUntil, now)
	return type(muleUntil) == "number" and type(now) == "number" and muleUntil > now
end

function MissionBoard.isCycle(id)
	return type(id) == "string" and (id:sub(1, 2) == "d_" or id:sub(1, 2) == "w_" or id:sub(1, 6) == "bonus_")
end

function MissionBoard.newBoard(now, rank)
	return { missions = Missions.newState(now), cycle = MissionCycle.newState(now, rank) }
end

-- Reconstruit le tableau depuis Profile.Missions (blob : succes + sous-table `cycle`).
function MissionBoard.fromSaved(savedMissions, now, rank)
	local saved = type(savedMissions) == "table" and savedMissions or {}
	return {
		missions = Missions.fromSaved(saved, now),
		cycle = MissionCycle.fromSaved(saved.cycle, now, rank),
	}
end

-- Rattrapage des succes par paliers d'un joueur existant (v98 S4) : stats du profil, voir Missions.seed.
function MissionBoard.seedRecords(board, stats)
	return Missions.seed(board.missions, stats)
end

-- Pour ecriture dans Profile.Missions.
function MissionBoard.toSaved(board)
	local m = board.missions
	return { version = m.version, progress = m.progress, claimed = m.claimed, cycle = MissionCycle.toSaved(board.cycle) }
end

-- Fait avancer les horloges (jour, semaine). A appeler avant toute lecture ou ecriture. Renvoie true si a sauvegarder.
function MissionBoard.tick(board, now, rank)
	return MissionCycle.rollover(board.cycle, now, rank)
end

-- Evenement serveur (distance, capture, finish_run, crate, coins, ...). Renvoie la liste des ids nouvellement termines.
function MissionBoard.applyEvent(board, event, now, rank)
	local done = Missions.applyEvent(board.missions, event, now)
	for _, id in MissionCycle.applyEvent(board.cycle, event, now, rank) do
		table.insert(done, id)
	end
	return done
end

local function boosted(base, id, muleUntil, now)
	local mult = 1
	if MissionBoard.muleActive(muleUntil, now) and (id:sub(1, 2) == "d_" or id:sub(1, 2) == "w_") then
		mult = MissionBoard.MULE_MULT
	end
	return math.min(math.floor(base * mult), MissionBoard.MAX_CLAIM_COINS), mult
end

-- Reclamation d'un succes, d'une quotidienne, d'une hebdomadaire ou d'un bonus. Renvoie (ok, { coins, gems, mult } | raison).
function MissionBoard.claim(board, id, now, muleUntil, rank)
	if MissionBoard.isCycle(id) then
		local ok, reward = MissionCycle.claim(board.cycle, id, now, rank)
		if not ok then
			return false, reward
		end
		local coins, mult = boosted(reward.coins, id, muleUntil, now)
		return true, { coins = coins, gems = 0, mult = mult }
	end
	local ok, reward = Missions.claim(board.missions, id, now)
	if not ok then
		return false, reward
	end
	return true,
		{ coins = math.min(reward.coins or 0, MissionBoard.MAX_CLAIM_COINS), gems = reward.gems or 0, mult = 1 }
end

-- Vue pour l'interface (le client recoit des durees restantes, jamais une horloge a croire).
function MissionBoard.view(board, now, muleUntil, rank)
	local cycle = MissionCycle.view(board.cycle, now, rank)
	local mule = MissionBoard.muleActive(muleUntil, now)
	local muleLeft = mule and (muleUntil - now) or 0
	return {
		Missions = Missions.view(board.missions, now), -- succes
		Daily = cycle.Daily,
		Weekly = cycle.Weekly,
		Bonuses = cycle.Bonuses,
		DayLeft = cycle.DayLeft,
		WeekLeft = cycle.WeekLeft,
		MuleActive = mule,
		MuleLeft = muleLeft,
		MuleForever = muleLeft >= MissionBoard.FOREVER_SECONDS,
		Mult = mule and MissionBoard.MULE_MULT or 1,
	}
end

-- Duree lisible : « 1h 0m », « 59m 10s », « 6j 23h », « 12s ».
function MissionBoard.formatDuration(seconds)
	local s = math.max(0, math.floor(tonumber(seconds) or 0))
	local d, h, m = s // 86400, (s % 86400) // 3600, (s % 3600) // 60
	if d > 0 then
		return string.format("%dj %dh", d, h)
	elseif h > 0 then
		return string.format("%dh %dm", h, m)
	elseif m > 0 then
		return string.format("%dm %ds", m, s % 60)
	end
	return string.format("%ds", s)
end

return MissionBoard
