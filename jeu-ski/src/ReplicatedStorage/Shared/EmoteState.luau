--!strict
-- EmoteState : registre LOCAL (par client, jamais répliqué) des personnages dont les articulations sont pilotées par un
-- emote. GlisseAnimator le consulte pour ne pas réécrire les Motor6D pendant l'animation. Table à clés faibles : aucune
-- fuite si un personnage est détruit sans passer par `set(…, false)`.
local EmoteState = {}

local active: { [Model]: boolean } = setmetatable({}, { __mode = "k" }) :: any

function EmoteState.set(character: Model, on: boolean)
	active[character] = if on then true else nil
end

function EmoteState.isActive(character: Model): boolean
	return active[character] == true
end

return EmoteState
