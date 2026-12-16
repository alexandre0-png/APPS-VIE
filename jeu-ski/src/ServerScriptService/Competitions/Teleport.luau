-- Teleport (Roblox) : déplacement serveur légitime d'un personnage (ligne de départ, apparition de bataille, placement de concours).
-- Passe UNIQUEMENT par AntiExploit.reposition (contrat de contrôle du personnage) : quitte un siège, déplace, impose la référence,
-- notifie le client (PositionCorrected) et attend son accusé sans compter d'infraction. NON testé en Studio.
local Teleport = {}

-- reason : "race_start" | "battle_spawn" | "contest_place" (Limits.Movement.RepositionReasons).
-- pos : { X, Y, Z } ; lookAt : { X, Y, Z }? (orientation horizontale). Retour : true si le personnage a été déplacé.
function Teleport.to(antiExploit, player: Player, pos, lookAt, reason: string): boolean
	if not antiExploit or type(antiExploit.reposition) ~= "function" then
		warn("[Competitions] AntiExploit.reposition indisponible : déplacement refusé (" .. tostring(reason) .. ")")
		return false
	end
	local from = Vector3.new(pos.X, pos.Y + 3, pos.Z)
	local cf = if lookAt then CFrame.lookAt(from, Vector3.new(lookAt.X, from.Y, lookAt.Z)) else CFrame.new(from)
	return antiExploit.reposition(player, cf, reason) == true
end

return Teleport
