-- ModuleScript : ReplicatedStorage/LabelFocus (thème ICÔNES + ÉTIQUETTES : « un seul panneau à la fois »)
-- MODULE PUR : aucun service Roblox. Décide, pour chaque étiquette (BillboardGui) selon sa distance au joueur :
--   « full »    : l'étiquette la plus proche, si elle est à moins de NEAR studs : nom, rareté, icône, détail ;
--   « reduced » : les autres étiquettes à moins de FAR studs : nom seul, sans icône ;
--   « hidden »  : au-delà de FAR studs, ou distance invalide.
-- Une seule étiquette est en grand à la fois. Le client appelle `modes` toutes les PERIOD secondes (pas par frame).
local LabelFocus = {}

LabelFocus.NEAR = 25
LabelFocus.FAR = 60
LabelFocus.PERIOD = 0.25

-- items : liste de { id = clé quelconque, dist = distance au joueur en studs }. Retourne table id -> mode.
function LabelFocus.modes(items)
	local out = {}
	local bestId, bestDist = nil, math.huge
	for _, it in ipairs(items or {}) do
		local d = it.dist
		if type(d) == "number" and d == d and d >= 0 and d <= LabelFocus.FAR then
			if d < bestDist then
				bestId, bestDist = it.id, d
			end
		end
	end
	for _, it in ipairs(items or {}) do
		local d = it.dist
		if type(d) ~= "number" or d ~= d or d < 0 or d > LabelFocus.FAR then
			out[it.id] = "hidden"
		elseif it.id == bestId and bestDist <= LabelFocus.NEAR then
			out[it.id] = "full"
		else
			out[it.id] = "reduced"
		end
	end
	return out
end

-- Premier segment d'un texte (nom seul), pour le mode « reduced ».
function LabelFocus.firstLine(text)
	if type(text) ~= "string" then
		return ""
	end
	return (string.match(text, "^([^\n]*)") or "")
end

return LabelFocus
