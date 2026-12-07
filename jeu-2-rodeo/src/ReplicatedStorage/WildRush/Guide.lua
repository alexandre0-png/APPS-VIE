-- Guide : premiere session guidee (principe de la video de reference : une action a la fois, texte court).
-- Logique PURE : etapes ordonnees, evenement -> etape terminee. L'affichage est fait par le client.
local Guide = {}

Guide.STEPS = {
	{ Id = "Lasso", Event = "Lasso", Text = "Maintiens le doigt (ou E) pour lancer le lasso sur un animal." },
	{ Id = "Ride", Event = "Ride", Text = "Garde ton pouce en bas de l'écran pendant que tu chevauches." },
	{ Id = "Tame", Event = "Tamed", Text = "Dompte l'animal : maintiens le lasso jusqu'à remplir la barre." },
	{ Id = "Photo", Event = "Photo", Text = "Fais glisser la photo pour obtenir l'angle parfait." },
}

-- done : ensemble { [Id] = true } des etapes deja faites.
function Guide.nextStep(done)
	for _, step in ipairs(Guide.STEPS) do
		if not (done and done[step.Id]) then
			return step
		end
	end
	return nil
end

-- Renvoie (done_mis_a_jour, etape_terminee) ; ne change rien si l'evenement ne concerne pas l'etape courante.
function Guide.complete(done, eventId)
	local current = Guide.nextStep(done)
	if current == nil or current.Event ~= eventId then
		return done, nil
	end
	local updated = {}
	for id in pairs(done or {}) do
		updated[id] = true
	end
	updated[current.Id] = true
	return updated, current.Id
end

function Guide.finished(done)
	return Guide.nextStep(done) == nil
end

return Guide
