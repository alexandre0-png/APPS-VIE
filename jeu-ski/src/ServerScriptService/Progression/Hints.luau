--!strict
-- Progression/Hints : indices contextuels déjà vus (PlayerData.progression.hints = { [id] = true }).
-- Pur : les identifiants valides viennent de la config (UI.Hints.Defs) injectée, jamais d'une liste dupliquée.
-- Un id inconnu est refusé ; la table est bornée par le nombre d'ids connus ; un profil ancien (sans champ) est migré à vide.

local Hints = {}

local MAX_ID_LEN = 24

-- Copie nettoyée d'un profil : ne garde que les ids connus à true.
function Hints.normalize(raw: any, defs: { [string]: any }): { [string]: boolean }
	local out: { [string]: boolean } = {}
	if type(raw) == "table" then
		for id, v in raw do
			if type(id) == "string" and #id <= MAX_ID_LEN and v == true and defs[id] ~= nil then
				out[id] = true
			end
		end
	end
	return out
end

-- Marque un indice comme vu dans la section `sec` (mutée). Retourne true si l'id est accepté (connu), false sinon.
function Hints.mark(sec: any, id: any, defs: { [string]: any }): boolean
	if type(id) ~= "string" or #id > MAX_ID_LEN or defs[id] == nil then
		return false
	end
	local hints = Hints.normalize(sec.hints, defs)
	hints[id] = true
	sec.hints = hints
	return true
end

return Hints
