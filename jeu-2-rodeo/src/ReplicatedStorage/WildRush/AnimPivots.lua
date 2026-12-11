-- AnimPivots : point d'articulation d'un groupe d'animation, deduit de sa boite englobante locale.
-- Repere local : X gauche, Y haut, Z arriere (avant = -Z). Boites : { minX, minY, minZ, maxX, maxY, maxZ }.
-- Module pur. Les pivots sont des heuristiques (aucun marqueur dans les FBX actuels) : a verifier en Studio, cf. AUDIT-V2.
local AnimPivots = {}

function AnimPivots.pivot(group: string, b: { number }): (number, number, number)
	local minX, minY, minZ, maxX, maxY, maxZ = b[1], b[2], b[3], b[4], b[5], b[6]
	local cx, cy, cz = (minX + maxX) / 2, (minY + maxY) / 2, (minZ + maxZ) / 2
	if string.sub(group, 1, 3) == "Leg" or string.sub(group, 1, 3) == "Arm" then
		return cx, maxY, cz -- jambes et bras : articulation en haut
	elseif group == "Tail" then
		return cx, maxY, minZ -- queue : attache a l'avant du groupe (cote corps), en haut
	elseif group == "Neck" then
		return cx, minY, maxZ - (maxZ - minZ) * 0.2 -- cou : base basse
	elseif group == "Head" then
		return cx, cy, maxZ -- tete : charniere a l'arriere (cote cou)
	elseif group == "Jaw" then
		return cx, maxY, maxZ -- machoire : charniere en haut, a l'arriere
	elseif group == "Trunk" then
		return cx, maxY, maxZ -- trompe : racine en haut, a l'arriere
	elseif group == "EarL" or group == "EarR" then
		return cx, minY, cz -- oreille : base
	elseif group == "WingL" then
		return minX, cy, cz -- aile gauche (+X) : racine cote corps
	elseif group == "WingR" then
		return maxX, cy, cz
	end
	return cx, cy, cz
end

return AnimPivots
