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

return DescentRewards
