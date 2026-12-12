-- MapModel : logique PURE de l'ecran Carte (trajet entre les etapes, panneau du bas, checklist). Testable sous Lune.
-- Le client met en forme la vue du serveur (Progress.view.Map : { Id, Name, State, Objectives, Reward }).
local MapModel = {}

-- Majuscules francaises (string.upper de Luau ne touche pas aux lettres accentuees).
local ACCENTS = {
	["é"] = "É",
	["è"] = "È",
	["ê"] = "Ê",
	["à"] = "À",
	["â"] = "Â",
	["ô"] = "Ô",
	["î"] = "Î",
	["û"] = "Û",
	["ç"] = "Ç",
	["œ"] = "Œ",
}
function MapModel.upper(text)
	return (string.upper(text):gsub("[\195-\197][\128-\191]", function(ch)
		return ACCENTS[ch] or ch
	end))
end

-- Positions normalisees (0 a 1, x vers la droite, y vers le bas) de n etapes le long d'un trajet sinueux, de bas en
-- haut : l'etape 1 est en bas, la derniere en haut. n >= 1.
function MapModel.stepPositions(n)
	local out = {}
	local count = math.max(1, math.floor(n or 1))
	for i = 1, count do
		local t = count == 1 and 0.5 or (i - 1) / (count - 1)
		local y = 0.86 - 0.72 * t
		local x = 0.5 + 0.26 * math.sin(t * math.pi * 2.2 + 0.6)
		table.insert(out, { x = math.clamp(x, 0.14, 0.86), y = y })
	end
	return out
end

-- Segment du trajet entre deux points d'ecran (pixels) : milieu, longueur, angle en degres.
function MapModel.segment(ax, ay, bx, by)
	local dx, dy = bx - ax, by - ay
	return {
		cx = (ax + bx) / 2,
		cy = (ay + by) / 2,
		length = math.sqrt(dx * dx + dy * dy),
		angle = math.deg(math.atan2(dy, dx)),
	}
end

-- Etape courante (premier niveau « current »), nil si l'ile est terminee.
function MapModel.currentStep(map)
	for _, node in ipairs(map or {}) do
		if node.State == "current" then
			return node
		end
	end
	return nil
end

-- « Prochain arrêt : EXPLORATION 2 » ; ile terminee : « Île terminée ».
function MapModel.nextStopTitle(map)
	local node = MapModel.currentStep(map)
	if not node then
		return "Île terminée"
	end
	return string.format("Prochain arrêt : %s %d", node.Name, node.Id)
end

-- « Récompense d'exploration : +50 pièces · +20 points de saison par mission en partie » ou, pour un niveau de boss,
-- « Récompense du boss : +400 pièces · Lion ancestral ».
function MapModel.rewardLine(reward)
	if type(reward) ~= "table" then
		return nil
	end
	local parts = {}
	if reward.Level then -- recompense de niveau (lot 4) : pieces + caisse (lot 6, a ouvrir) (+ boss final)
		local line = string.format("Récompense du niveau : +%d pièces", reward.Coins or 0)
		if reward.Crate then
			line ..= string.format(" + caisse %s (à ouvrir)", tostring(reward.Crate))
		end
		if reward.Trophy then
			line ..= " · " .. tostring(reward.Trophy)
		end
		return line
	end
	if (reward.Coins or 0) > 0 then
		table.insert(parts, string.format("+%d pièces", reward.Coins))
	end
	if (reward.XP or 0) > 0 then
		table.insert(parts, string.format("+%d points de saison", reward.XP))
	end
	local text = table.concat(parts, " · ")
	if reward.Trophy then
		text ..= (text ~= "" and " · " or "") .. tostring(reward.Trophy)
		return "Récompense du boss : " .. text
	end
	if reward.PerMission then
		text ..= " par mission en partie"
	end
	return "Récompense d'exploration : " .. text
end

-- Checklist : { { text, done } } ; objectif termine : « … (Terminé) ». format(o) donne le texte d'un objectif.
function MapModel.checklist(objectives, format)
	local out = {}
	for _, o in ipairs(objectives or {}) do
		local text = format(o)
		table.insert(out, { text = o.Done and (text .. " (Terminé)") or text, done = o.Done == true })
	end
	return out
end

-- Texte d'une etape : coche pour une etape faite, numero sinon (le cadenas des etapes verrouillees est dessine par
-- MapUI, sans caractere special que la police pourrait ne pas avoir).
function MapModel.stepGlyph(state, id)
	if state == "done" then
		return "✔"
	elseif state == "locked" then
		return ""
	end
	return tostring(id)
end

-- CAISSES DE NIVEAU (lot 6) : textes et animation, purs. Les donnees viennent de Progress.view (Crates, LevelHistory) ; le
-- serveur reste seul juge du contenu (pieces fixes, aucun hasard).

-- Total de caisses a ouvrir.
function MapModel.crateTotal(crates)
	local n = 0
	for _, c in ipairs(crates or {}) do
		n += math.max(0, tonumber(c.Count) or 0)
	end
	return n
end

-- Libelle du bouton d'acces : « RÉCOMPENSES » ou « RÉCOMPENSES (3) » quand des caisses attendent.
function MapModel.rewardsButtonText(crates)
	local n = MapModel.crateTotal(crates)
	return n > 0 and string.format("RÉCOMPENSES (%d)", n) or "RÉCOMPENSES"
end

-- Ligne d'une caisse : « Caisse Rare · Jungle · x2 : 300 pièces ». Le contenu est annonce avant l'ouverture.
function MapModel.crateRow(crate)
	return string.format(
		"Caisse %s · %s · x%d : %d pièces",
		tostring(crate.Name or crate.Tier),
		tostring(crate.IslandName or crate.Island),
		crate.Count or 0,
		crate.Coins or 0
	)
end

-- Ligne de la liste persistante : « Jungle · Niveau 2 : +250 pièces + caisse Améliorée ».
function MapModel.historyLine(entry, crateNames)
	if entry.Migrated then
		-- niveau marque par la migration d'une ancienne sauvegarde : validé, mais aucune pièce ni caisse n'est promise
		return string.format(
			"%s · Niveau %d : validé (ancienne sauvegarde)",
			tostring(entry.IslandName or entry.Island),
			entry.Level or 0
		)
	end
	local line = string.format(
		"%s · Niveau %d : +%d pièces",
		tostring(entry.IslandName or entry.Island),
		entry.Level or 0,
		entry.Coins or 0
	)
	if entry.Crate then
		line ..= " + caisse " .. tostring((crateNames or {})[entry.Crate] or entry.Crate)
	end
	return line
end

local REFUSALS = {
	aucune_caisse = "Plus aucune caisse de ce type.",
	caisse_inconnue = "Caisse inconnue.",
	profil_absent = "Profil non chargé, réessaie dans un instant.",
	credits_paused = "Reconnexion en cours, réessaie dans quelques secondes.", -- verrou de session non confirme : caisse conservee
}

-- Resultat du serveur (CrateResult) -> texte affiche et conserve : « Caisse Rare ouverte : +300 pièces ».
function MapModel.openResultText(result, crateNames)
	if type(result) ~= "table" then
		return nil
	end
	if result.Ok then
		return string.format(
			"Caisse %s ouverte : +%d pièces",
			tostring((crateNames or {})[result.Tier] or result.Tier),
			result.Coins or 0
		)
	end
	return REFUSALS[result.Reason] or "Ouverture impossible."
end

-- Animation d'ouverture : suite d'images fixes { t (secondes depuis le debut), angle (degres), scale, lid (0 a 1 : ouverture
-- du couvercle), glow (0 a 1) }. Determinee par le palier seulement (aucune valeur aleatoire) ; une caisse plus haute secoue
-- plus longtemps. Le dernier cadre montre la caisse ouverte.
function MapModel.openingFrames(tier)
	local shakes = tier == "Legendaire" and 8 or (tier == "Rare" and 6 or 4)
	local frames = {}
	for i = 1, shakes do
		table.insert(
			frames,
			{ t = (i - 1) * 0.1, angle = (i % 2 == 0) and 8 or -8, scale = 1 + i * 0.02, lid = 0, glow = 0 }
		)
	end
	local t = shakes * 0.1
	table.insert(frames, { t = t, angle = 0, scale = 1.2, lid = 0.4, glow = 0.5 })
	table.insert(frames, { t = t + 0.15, angle = 0, scale = 1.3, lid = 1, glow = 1 })
	table.insert(frames, { t = t + 0.4, angle = 0, scale = 1.15, lid = 1, glow = 0.6 })
	return frames
end

return MapModel
