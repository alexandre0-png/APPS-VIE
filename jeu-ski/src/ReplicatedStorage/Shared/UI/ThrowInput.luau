--!strict
-- Shared/UI/ThrowInput : état local du lancer (maintenir = charger, relâcher = lancer). PUR et testé sous Lune.
-- Suit aussi le doigt posé sur le bouton tactile : seul un doigt POSÉ dessus compte (un doigt qui glisse sur le bouton depuis le
-- joystick ou la caméra est ignoré), et c'est la levée de CE doigt, où qu'elle ait lieu, qui lance.

local ThrowInput = {}
ThrowInput.__index = ThrowInput

function ThrowInput.new()
	return setmetatable({
		pressedAt = nil :: number?, -- début de la charge
		wantThrow = false, -- commande tenue alors que le tir n'était pas prêt : la charge démarre dès qu'il l'est
		finger = nil :: any, -- InputObject du doigt qui tient le bouton
	}, ThrowInput)
end

-- Commande enfoncée. ready, why = BattleHudModel:canThrow. Retour : "charge" | "empty" (réserve vide) | nil.
function ThrowInput:press(now: number, ready: boolean, why: string?): string?
	if self.pressedAt then
		return nil
	end
	if not ready then
		self.wantThrow = why == "cooldown" or why == "no_ammo"
		return if why == "no_ammo" then "empty" else nil
	end
	self.wantThrow = false
	self.pressedAt = now
	return "charge"
end

-- Commande relâchée : instant du début de la charge, ou nil si rien n'était chargé.
function ThrowInput:release(): number?
	local started = self.pressedAt
	self.pressedAt, self.wantThrow = nil, false
	return started
end

-- Fin de match, abandon : tout est oublié, le doigt encore posé ne lancera rien.
function ThrowInput:cancel()
	self.pressedAt, self.wantThrow, self.finger = nil, false, nil
end

-- InputBegan du bouton : vrai si ce doigt vient de se poser dessus.
function ThrowInput:touchBegan(input: any): boolean
	if self.finger ~= nil or input.UserInputType.Name ~= "Touch" or input.UserInputState.Name ~= "Begin" then
		return false
	end
	self.finger = input
	return true
end

-- UserInputService.InputEnded : vrai si c'est le doigt qui tenait le bouton.
function ThrowInput:touchEnded(input: any): boolean
	if self.finger == nil or input ~= self.finger then
		return false
	end
	self.finger = nil
	return true
end

return ThrowInput
