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
	if reward.Level then -- recompense de niveau (lot 4) : pieces (+ boss final)
		local line = string.format("Récompense du niveau : +%d pièces", reward.Coins or 0)
		-- pas de mention de caisse tant que les caisses de niveau (lot 6) n'ont aucun consommateur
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

return MapModel
