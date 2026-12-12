-- Shared/UI/Platform : choix de la plateforme d'interface d'après les capacités détectées. Pur.

local Platform = {}

-- flags : { touch = bool, keyboard = bool, gamepad = bool, console = bool, lastInput = "touch"|"pad"|"kb"? }
-- Console => manette ; sinon l'entrée la plus récemment utilisée si connue ; sinon tactile sans clavier, manette seule, PC.
function Platform.pick(flags): string
	if flags.console then
		return "pad"
	end
	if flags.lastInput == "touch" or flags.lastInput == "pad" or flags.lastInput == "kb" then
		return flags.lastInput
	end
	if flags.touch and not flags.keyboard then
		return "touch"
	end
	if flags.gamepad and not flags.keyboard then
		return "pad"
	end
	return "kb"
end

return Platform
