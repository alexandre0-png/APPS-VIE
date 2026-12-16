-- Teleport (Roblox) : téléportation légitime d'un personnage (ligne de départ, réapparition de bataille).
-- Ouvre la fenêtre AntiExploit AVANT le déplacement, puis la referme sur la nouvelle position (closeWindow) pour que le
-- premier échantillon suivant ne soit pas lu comme une téléportation. NON testé en Studio.
local Teleport = {}

local WINDOW_SECONDS = 2

-- pos : { X, Y, Z } ; lookAt : { X, Y, Z }? (orientation horizontale). Retour : true si le personnage a été déplacé.
function Teleport.to(antiExploit, player: Player, pos, lookAt): boolean
	local character = player.Character
	if not character or not character:FindFirstChild("HumanoidRootPart") then
		return false
	end
	local from = Vector3.new(pos.X, pos.Y + 3, pos.Z)
	local cf = if lookAt then CFrame.lookAt(from, Vector3.new(lookAt.X, from.Y, lookAt.Z)) else CFrame.new(from)
	if antiExploit then
		antiExploit.allowMovement(player, WINDOW_SECONDS)
	end
	character:PivotTo(cf)
	if antiExploit and antiExploit.closeWindow then
		antiExploit.closeWindow(player, cf)
	end
	return true
end

return Teleport
