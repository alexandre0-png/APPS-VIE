-- MissionBoard : tableau des missions du joueur (logique PURE, aucun service Roblox, testable sous Lune).
-- Regroupe : les missions de Missions.lua, le compte a rebours de renouvellement, la Mule de mission (avantage payant)
-- et les defis quotidiens. Le temps vient TOUJOURS du serveur (os.time) : le client ne fournit jamais d'horloge.
--
-- Regles :
--  * une mission reclamee se renouvelle apres REFRESH_DELAY secondes (compte a rebours unique pour tout le tableau) ;
--  * Mule active (MuleUntil > maintenant) : aucun delai (renouvellement immediat) et pieces de completion x MULE_MULT ;
--    les gemmes ne sont pas doublees ; tout gain de reclamation est plafonne a MAX_CLAIM_COINS ;
--  * 3 defis quotidiens (un par famille : distance, captures, explorations) tires de facon deterministe par jour UTC
--    (ShopRotation.dayKey / pick), recompenses en pieces plafonnees, reclamation idempotente par jour.
local Missions, ShopRotation
if script and script.Parent then
	Missions = require(script.Parent:WaitForChild("Missions"))
	ShopRotation = require(script.Parent:WaitForChild("ShopRotation"))
else
	Missions = require("./Missions")
	ShopRotation = require("./ShopRotation")
end

local MissionBoard = {}

MissionBoard.REFRESH_DELAY = 3600 -- secondes avant le renouvellement des missions reclamees (1 h par defaut)
MissionBoard.MULE_MULT = 2 -- multiplicateur des pieces de completion sous Mule
MissionBoard.MAX_CLAIM_COINS = 5000 -- plafond de pieces d'une reclamation (apres multiplicateur)
MissionBoard.MAX_CHALLENGE_COINS = 1000 -- plafond de la recompense de base d'un defi
MissionBoard.FOREVER_SECONDS = 20 * 365 * 86400 -- au-dela : Mule consideree permanente (affichage)
MissionBoard.CHALLENGES_PER_DAY = 3

-- Familles de defis : un defi de chaque famille chaque jour (tirage par jour dans la famille).
MissionBoard.ChallengeDefs = {
	{
		id = "c_dist_a",
		family = "distance",
		event = "distance",
		target = 1000,
		coins = 300,
		label = "Parcourir 1 000 m",
	},
	{
		id = "c_dist_b",
		family = "distance",
		event = "distance",
		target = 2500,
		coins = 700,
		label = "Parcourir 2 500 m",
	},
	{
		id = "c_dist_c",
		family = "distance",
		event = "distance",
		target = 4000,
		coins = 900,
		label = "Parcourir 4 000 m",
	},
	{ id = "c_cap_a", family = "capture", event = "capture", target = 3, coins = 300, label = "Capturer 3 animaux" },
	{ id = "c_cap_b", family = "capture", event = "capture", target = 6, coins = 600, label = "Capturer 6 animaux" },
	{ id = "c_cap_c", family = "capture", event = "capture", target = 10, coins = 900, label = "Capturer 10 animaux" },
	{
		id = "c_exp_a",
		family = "explore",
		event = "finish_run",
		target = 2,
		coins = 300,
		label = "Terminer 2 explorations",
	},
	{
		id = "c_exp_b",
		family = "explore",
		event = "finish_run",
		target = 4,
		coins = 600,
		label = "Terminer 4 explorations",
	},
	{
		id = "c_exp_c",
		family = "explore",
		event = "finish_run",
		target = 6,
		coins = 900,
		label = "Terminer 6 explorations",
	},
}
local FAMILIES = { "distance", "capture", "explore" }
-- plafond d'un seul evenement (anti-exploit), comme Missions.CONFIG.MaxAmountPerEvent
local EVENT_CAP = { distance = 1000, capture = 1, finish_run = 1 }

local challengeById = {}
for _, def in MissionBoard.ChallengeDefs do
	challengeById[def.id] = def
end

function MissionBoard.isChallenge(id)
	return type(id) == "string" and challengeById[id] ~= nil
end

function MissionBoard.dayKey(now)
	return ShopRotation.dayKey(now)
end

-- Identifiants des defis du jour (deterministe : meme jour = memes defis pour tous les joueurs).
function MissionBoard.challengeIds(day)
	local ids = {}
	for i, family in FAMILIES do
		local pool = {}
		for _, def in MissionBoard.ChallengeDefs do
			if def.family == family then
				table.insert(pool, def.id)
			end
		end
		-- jour decale par famille : les trois familles ne tournent pas toutes sur le meme indice
		local pick = ShopRotation.pick(pool, day + i * 7, 1)
		table.insert(ids, pick[1])
	end
	return ids
end

-- Mule active a cet instant ?
function MissionBoard.muleActive(muleUntil, now)
	return type(muleUntil) == "number" and type(now) == "number" and muleUntil > now
end

local function emptyChallenges(day)
	return { day = day, progress = {}, claimed = {} }
end

function MissionBoard.newBoard(now)
	return {
		missions = Missions.newState(now),
		refreshAt = 0,
		challenges = emptyChallenges(MissionBoard.dayKey(now)),
	}
end

local function num(v, max)
	if type(v) ~= "number" or v ~= v or v < 0 then
		return 0
	end
	return math.min(math.floor(v), max)
end

-- Reconstruit le tableau depuis le profil : saved = Profile.Missions (blob), refreshAt = Profile.MissionsRefreshAt,
-- challenges = Profile.Challenges ({ Day, Progress, Claimed }).
function MissionBoard.fromSaved(savedMissions, refreshAt, challenges, now)
	local board = MissionBoard.newBoard(now)
	board.missions = Missions.fromSaved(savedMissions, now)
	board.refreshAt = num(refreshAt, 9e9)
	if type(challenges) == "table" and type(challenges.Day) == "number" and challenges.Day > 0 then
		local c = emptyChallenges(math.floor(challenges.Day))
		for id, v in pairs(type(challenges.Progress) == "table" and challenges.Progress or {}) do
			if challengeById[id] then
				c.progress[id] = math.min(num(v, 1000000), challengeById[id].target)
			end
		end
		for id, v in pairs(type(challenges.Claimed) == "table" and challenges.Claimed or {}) do
			if challengeById[id] and v == true then
				c.claimed[id] = true
			end
		end
		board.challenges = c
	end
	return board
end

-- Pour ecriture dans le profil : (blob missions, MissionsRefreshAt, Challenges).
function MissionBoard.toSaved(board)
	local m = board.missions
	local missions = {
		version = m.version,
		dayKey = m.dayKey,
		daily = m.daily,
		progress = m.progress,
		claimed = m.claimed,
	}
	return missions,
		board.refreshAt,
		{
			Day = board.challenges.day,
			Progress = board.challenges.progress,
			Claimed = board.challenges.claimed,
		}
end

local function hasClaimedMission(board)
	return Missions.anyClaimed(board.missions)
end

-- Fait avancer les horloges du tableau : jour (defis, missions quotidiennes) et renouvellement des missions.
-- A appeler avant toute lecture ou ecriture. Renvoie true si quelque chose a change (a sauvegarder).
function MissionBoard.tick(board, now, muleUntil)
	local changed = false
	if Missions.rollover(board.missions, now) then
		changed = true
	end
	local key = MissionBoard.dayKey(now)
	if key > board.challenges.day then -- jamais de retour en arriere
		board.challenges = emptyChallenges(key)
		changed = true
	end
	local claimed = hasClaimedMission(board)
	if MissionBoard.muleActive(muleUntil, now) then
		-- Missions illimitees : rien n'attend.
		if claimed then
			Missions.renewClaimed(board.missions)
			changed = true
		end
		if board.refreshAt ~= 0 then
			board.refreshAt = 0
			changed = true
		end
		return changed
	end
	if board.refreshAt > now + MissionBoard.REFRESH_DELAY then
		board.refreshAt = now + MissionBoard.REFRESH_DELAY -- horodatage incoherent : ramene au delai maximal
		changed = true
	end
	if not claimed then
		if board.refreshAt ~= 0 then
			board.refreshAt = 0
			changed = true
		end
	elseif board.refreshAt == 0 then
		board.refreshAt = now + MissionBoard.REFRESH_DELAY -- p. ex. Mule expiree avec des missions reclamees
		changed = true
	elseif now >= board.refreshAt then
		Missions.renewClaimed(board.missions)
		board.refreshAt = 0
		changed = true
	end
	return changed
end

-- Evenement serveur (distance, capture, finish_run, ...). Renvoie (missions terminees, defis termines).
function MissionBoard.applyEvent(board, event, now, muleUntil)
	MissionBoard.tick(board, now, muleUntil)
	local doneMissions = Missions.applyEvent(board.missions, event, now)
	local doneChallenges = {}
	if type(event) == "table" and type(event.type) == "string" then
		local cap = EVENT_CAP[event.type]
		local amount = event.amount == nil and 1 or event.amount
		if cap and type(amount) == "number" and amount == amount and amount > 0 and amount < math.huge then
			amount = math.min(amount, cap)
			for _, id in MissionBoard.challengeIds(board.challenges.day) do
				local def = challengeById[id]
				if def.event == event.type then
					local before = board.challenges.progress[id] or 0
					if before < def.target then
						local after = math.min(def.target, before + amount)
						board.challenges.progress[id] = after
						if after >= def.target then
							table.insert(doneChallenges, id)
						end
					end
				end
			end
		end
	end
	return doneMissions, doneChallenges
end

local function boostedCoins(base, muleUntil, now)
	local mult = MissionBoard.muleActive(muleUntil, now) and MissionBoard.MULE_MULT or 1
	return math.min(math.floor(base * mult), MissionBoard.MAX_CLAIM_COINS), mult
end

-- Reclamation d'un defi du jour (idempotente : une fois par defi et par jour).
function MissionBoard.claimChallenge(board, id, now, muleUntil)
	MissionBoard.tick(board, now, muleUntil)
	local def = challengeById[id]
	if not def or not table.find(MissionBoard.challengeIds(board.challenges.day), id) then
		return false, "inconnue"
	end
	if board.challenges.claimed[id] then
		return false, "deja_reclamee"
	end
	if (board.challenges.progress[id] or 0) < def.target then
		return false, "incomplete"
	end
	board.challenges.claimed[id] = true
	local base = math.min(def.coins, MissionBoard.MAX_CHALLENGE_COINS)
	local coins, mult = boostedCoins(base, muleUntil, now)
	return true, { coins = coins, gems = 0, mult = mult }
end

-- Reclamation d'une mission ou d'un defi. Renvoie (ok, { coins, gems, mult } | raison).
function MissionBoard.claim(board, id, now, muleUntil)
	if MissionBoard.isChallenge(id) then
		return MissionBoard.claimChallenge(board, id, now, muleUntil)
	end
	MissionBoard.tick(board, now, muleUntil)
	local ok, reward = Missions.claim(board.missions, id, now)
	if not ok then
		return false, reward
	end
	local coins, mult = boostedCoins(reward.coins or 0, muleUntil, now)
	if MissionBoard.muleActive(muleUntil, now) then
		Missions.renewOne(board.missions, id) -- missions illimitees : disponible a nouveau tout de suite
	elseif board.refreshAt == 0 then
		board.refreshAt = now + MissionBoard.REFRESH_DELAY
	end
	return true, { coins = coins, gems = reward.gems or 0, mult = mult }
end

-- Vue pour l'interface (le client recoit des durees restantes, jamais une horloge a croire).
function MissionBoard.view(board, now, muleUntil)
	MissionBoard.tick(board, now, muleUntil)
	local mule = MissionBoard.muleActive(muleUntil, now)
	local challenges = {}
	for _, id in MissionBoard.challengeIds(board.challenges.day) do
		local def = challengeById[id]
		local p = board.challenges.progress[id] or 0
		local status = board.challenges.claimed[id] and "claimed" or (p >= def.target and "claimable" or "active")
		table.insert(challenges, {
			id = id,
			label = def.label,
			target = def.target,
			progress = p,
			reward = { coins = math.min(def.coins, MissionBoard.MAX_CHALLENGE_COINS) },
			status = status,
		})
	end
	local muleLeft = mule and (muleUntil - now) or 0
	local nextDay = (board.challenges.day + 1) * ShopRotation.PERIOD
	return {
		Missions = Missions.view(board.missions, now),
		Challenges = challenges,
		RefreshIn = (not mule and board.refreshAt > now) and (board.refreshAt - now) or 0,
		RefreshDelay = MissionBoard.REFRESH_DELAY,
		MuleActive = mule,
		MuleLeft = muleLeft,
		MuleForever = muleLeft >= MissionBoard.FOREVER_SECONDS,
		Mult = mule and MissionBoard.MULE_MULT or 1,
		DayLeft = math.max(0, nextDay - now),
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
