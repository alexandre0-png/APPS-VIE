-- DescentRewards : transforme une descente mesurée par la Glisse (DescentApi.descentFinished) en requête de récompense
-- et en événement de mission (logique pure). Le client n'intervient jamais : summary et req viennent du serveur.
--
-- summary = { trackId, distance, durationSec, valid, completed, ... } ; req = requête prête pour Progression.reportActivity
-- (ou nil : non récompensable) ; track = définition de Config/Tracks ; improved = record personnel battu.
-- Retour : nil si rien à verser, sinon { req, event, payload } (req est une copie ; result « pb » si record battu).

local DescentRewards = {}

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
		payload = {
			difficulty = track.difficulty,
			discipline = req.discipline,
			trackId = summary.trackId,
			night = track.night == true,
			distance = summary.distance,
		},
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

-- Charge utile de l'événement serveur -> client `DescentResult` (jamais construite à partir de données client).
-- Descente : { kind = "descent", rewarded, coins, xp, tokens, reputation, record, cooldownSec, reason?, discoveries = {}, trackId? }
-- summary = mesure de la Glisse ; job = résultat de `prepare` (nil si non récompensable) ; res = résultat de
-- Progression.reportActivity (nil si aucun appel). Retour nil : rien à notifier (descente invalide sans délai en cours).
function DescentRewards.result(summary, job, res)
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
		coins = 0,
		xp = 0,
		tokens = 0,
		reputation = 0,
		record = false,
		cooldownSec = cooldown,
		discoveries = {},
		trackId = if type(summary.trackId) == "string" then string.sub(summary.trackId, 1, 64) else nil,
	}
	if not job then
		out.reason = if cooldown > 0 then "cooldown" elseif summary.valid == true then "too_short" else "invalid"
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
