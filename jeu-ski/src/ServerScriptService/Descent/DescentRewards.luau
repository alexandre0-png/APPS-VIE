-- DescentRewards : transforme une descente mesurée par la Glisse (DescentApi.descentFinished) en requête de récompense
-- et en événement de mission (logique pure). Le client n'intervient jamais : summary et req viennent du serveur.
--
-- summary = { trackId, distance, durationSec, valid, completed, ... } ; req = requête prête pour Progression.reportActivity
-- (ou nil : non récompensable) ; track = définition de Config/Tracks ; improved = record personnel battu.
-- Retour : nil si rien à verser, sinon { req, event, payload } (req est une copie ; result « pb » si record battu).

local DescentRewards = {}

-- Événement de mission d'une descente VALIDE, payée ou non (valeurs serveur).
function DescentRewards.mission(summary, track, discipline)
	return {
		difficulty = track.difficulty,
		discipline = discipline,
		trackId = summary.trackId,
		night = track.night == true,
		distance = summary.distance,
	}
end

function DescentRewards.prepare(summary, req, track, improved: boolean)
	if type(summary) ~= "table" or summary.valid ~= true or type(req) ~= "table" or type(track) ~= "table" then
		return nil
	end
	local out = table.clone(req)
	-- temps d'or de la piste (serveur) : seuil de durée minimale par piste (Economy.minRunSecondsFor)
	-- temps d'or : celui de la mesure de la Glisse (proportionnel à la part de piste parcourue) sinon celui de la piste ;
	-- Payout revalide avec la MÊME valeur que celle qui a servi à proposer la requête.
	out.goldSeconds = if type(summary.goldSeconds) == "number" and summary.goldSeconds > 0 then summary.goldSeconds else track.race and track.race.parTime and track.race.parTime.fast or nil
	if improved then
		out.result = "pb"
		out.factor = 1
	end
	return {
		req = out,
		event = "descent_finished",
		payload = DescentRewards.mission(summary, track, req.discipline),
	}
end

-- Codes de raison d'un refus ou d'une absence de gain (le client les traduit via Locale ; aucun nombre en dur côté client).
DescentRewards.Reasons = { cooldown = true, too_short = true, invalid = true, daily_cap = true, error = true }

local function count(n: any, max: number): number
	if type(n) ~= "number" or n ~= n or n < 0 then
		return 0
	end
	return math.min(math.floor(n), max)
end

local function idList(list: any, maxN: number): { any }
	local out = {}
	if type(list) == "table" then
		for _, v in list do
			if #out >= maxN then
				break
			end
			if type(v) == "string" then
				table.insert(out, string.sub(v, 1, 48))
			elseif type(v) == "number" and v == v and v >= 0 and v < 1e6 then
				table.insert(out, math.floor(v))
			end
		end
	end
	return out
end

-- Progression à afficher (niveau, XP, nouveautés) : copie assainie de `res.progress` (Progression.progressView).
local function progressOf(p: any)
	if type(p) ~= "table" then
		return nil
	end
	return {
		level = count(p.level, 1000),
		levelBefore = count(p.levelBefore or p.level, 1000),
		xp = count(p.xp, 1e9),
		xpIntoLevel = count(p.xpIntoLevel, 1e9),
		xpIntoLevelBefore = count(p.xpIntoLevelBefore, 1e9),
		xpToNext = count(p.xpToNext, 1e9),
		maxLevel = p.maxLevel == true,
		rank = if type(p.rank) == "string" then string.sub(p.rank, 1, 32) else nil,
		levelsGained = idList(p.levelsGained, 10),
		ranksReached = idList(p.ranksReached, 6),
		newLicenses = idList(p.newLicenses, 8),
	}
end

-- Récapitulatif de la descente (mesure serveur de la Glisse) : distance, durée, vitesse, figures, primes.
local function recapOf(summary: any, job: any, res: any)
	local detail = type(res) == "table" and type(res.detail) == "table" and res.detail or {}
	return {
		distance = count(summary.distance, 1e5),
		durationSec = math.floor((if type(summary.durationSec) == "number" and summary.durationSec == summary.durationSec then math.max(summary.durationSec, 0) else 0) * 10) / 10,
		avgSpeed = count(summary.avgSpeed, 1000),
		maxSpeed = count(summary.maxSpeed, 1000),
		tricks = count(summary.tricksLanded or summary.tricks, 1000),
		trickScore = count(summary.trickScore, 1e7),
		bonusFirstTime = count(detail.firstTime, 1e5),
		bonusRecord = if job and job.req and job.req.result == "pb" then true else false,
		repeatMultiplier = if type(detail.repeatMultiplier) == "number" then math.clamp(detail.repeatMultiplier, 0, 1) else 1,
	}
end

-- Charge utile de l'événement serveur -> client `DescentResult` (jamais construite à partir de données client).
-- `counted` = descente valide non payée (délai en cours) mais comptée pour les missions : état NEUTRE, pas une erreur.
-- Descente : { kind = "descent", rewarded, counted, coins, xp, tokens, reputation, record, cooldownSec, reason?, discoveries = {}, trackId? }
-- summary = mesure de la Glisse ; job = résultat de `prepare` (nil si non récompensable) ; res = résultat de
-- Progression.reportActivity (nil si aucun appel). Retour nil : rien à notifier (descente invalide sans délai en cours).
-- floor = Config/Descent.TooShortNotice : sous ces seuils, « trop courte » n'est pas signalée (rien n'a été tenté).
function DescentRewards.result(summary, job, res, floor)
	if type(summary) ~= "table" then
		return nil
	end
	local cooldown = count(summary.cooldownSec, 3600)
	if summary.valid ~= true and cooldown == 0 then
		return nil -- simple fin de glisse (hors piste, trop courte) : pas de notification
	end
	local out = {
		kind = "descent",
		rewarded = false,
		counted = summary.countable == true,
		coins = 0,
		xp = 0,
		tokens = 0,
		reputation = 0,
		record = false,
		cooldownSec = cooldown,
		discoveries = {},
		trackId = if type(summary.trackId) == "string" then string.sub(summary.trackId, 1, 64) else nil,
	}
	if not job and cooldown == 0 and summary.reason == "jump" then
		-- Glisse interrompue par un déplacement imposé (« Aller au départ », retour au départ, remontée) : le joueur n'a pas
		-- terminé une descente trop courte, il a été déplacé. Aucun avis d'erreur (il s'affichait à chaque « Aller au départ »
		-- demandé en glissant sur le plateau de départ).
		return nil
	end
	if not job and cooldown == 0 and floor and (count(summary.distance, 1e5) < floor.minStuds or (tonumber(summary.fraction) or 0) < floor.minFraction) then
		return nil
	end
	if not job then
		out.reason = if cooldown > 0 then "cooldown" elseif summary.valid == true then "too_short" else "invalid"
		out.recap = recapOf(summary, nil, nil)
		return out
	end
	if type(res) ~= "table" or res.ok ~= true then
		out.reason = if type(res) == "table" and res.err == "too_short" then "too_short" else "error"
		return out
	end
	if res.duplicate then
		return nil
	end
	local g = res.granted or {}
	out.coins, out.xp = count(g.coins, 1e7), count(g.xp, 1e7)
	out.tokens, out.reputation = count(g.tokens, 1e5), count(g.reputation, 1e5)
	out.rewarded = out.coins > 0 or out.xp > 0 or out.tokens > 0
	out.record = job.req.result == "pb"
	out.recap = recapOf(summary, job, res)
	out.progress = progressOf(res.progress)
	if not out.rewarded then
		out.reason = "daily_cap"
	end
	return out
end

-- Découverte d'un point d'intérêt : { kind = "poi", rewarded = true, coins, xp, discoveries = { { id, nameKey } } }.
function DescentRewards.discovery(poi, res)
	if type(poi) ~= "table" or type(res) ~= "table" or res.ok ~= true or res.duplicate then
		return nil
	end
	local g = res.granted or {}
	return {
		kind = "poi",
		rewarded = true,
		coins = count(g.coins, 1e7),
		xp = count(g.xp, 1e7),
		tokens = count(g.tokens, 1e5),
		reputation = count(g.reputation, 1e5),
		record = false,
		cooldownSec = 0,
		discoveries = { { id = string.sub(tostring(poi.id), 1, 64), nameKey = string.sub(tostring(poi.nameKey or ""), 1, 96) } },
	}
end

return DescentRewards
