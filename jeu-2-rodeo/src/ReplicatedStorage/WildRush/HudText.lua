-- HudText : formats PURS du HUD de pieces (aucune API Roblox, testable sous Lune).
--  * total « 122 252 » : groupes de trois chiffres separes par une espace INSECABLE (U+00A0 : rendue par toutes les polices
--    Roblox, contrairement a la fine insecable U+202F qui risque de s'afficher en carre).
--  * gain recent « (+3) » : s'ajoute pendant GainWindow secondes (comme la reference : (+3) puis (+6)), puis s'efface.
-- NON VERIFIE hors Studio : l'apparence reelle (police, contour) ; seul le texte est teste.
local HudText = {}

HudText.Sep = "\u{00A0}"
HudText.GainWindow = 3.5 -- secondes d'affichage apres le DERNIER gain
HudText.MaxGain = 9999999

local function finite(v: any): number
	if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
		return 0
	end
	return v
end

function HudText.coins(value: any): string
	local n = math.max(0, math.floor(finite(value)))
	local s = tostring(n)
	local out = s:reverse():gsub("(%d%d%d)", "%1" .. HudText.Sep:reverse()):reverse()
	if out:sub(1, #HudText.Sep) == HudText.Sep then
		out = out:sub(#HudText.Sep + 1)
	end
	return out
end

function HudText.gain(amount: any): string
	local n = math.clamp(math.floor(finite(amount)), 0, HudText.MaxGain)
	return string.format("(+%d)", n)
end

function HudText.newGain()
	return { Total = nil, Accum = 0, Last = -1e9 }
end

-- Appeler a chaque changement du total. Le premier appel (ou apres reset) fixe seulement la base : pas de gain.
-- Retourne le texte a afficher « (+N) » si un gain vient d'avoir lieu, sinon nil.
function HudText.track(state: any, total: any, now: number): string?
	local t = math.floor(finite(total))
	local prev = state.Total
	state.Total = t
	if prev == nil then
		return nil
	end
	if t > prev then
		if now - state.Last > HudText.GainWindow then
			state.Accum = 0
		end
		state.Accum += t - prev
		state.Last = now
		return HudText.gain(state.Accum)
	end
	if t < prev then
		state.Accum = 0 -- depense : rien a afficher
		state.Last = -1e9
	end
	return nil
end

function HudText.visible(state: any, now: number): boolean
	return state.Accum > 0 and now - state.Last <= HudText.GainWindow
end

function HudText.reset(state: any, total: any?)
	state.Total = total ~= nil and math.floor(finite(total)) or nil
	state.Accum = 0
	state.Last = -1e9
end

return HudText
