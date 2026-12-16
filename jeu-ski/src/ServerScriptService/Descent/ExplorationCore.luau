-- ExplorationCore : découverte de points d'intérêt (logique pure). Le service donne la position SERVEUR.
-- Une découverte = être à moins de `radius` d'un point jamais visité. La récompense est unique par point
-- (Progression.reportActivity, activité `exploration`, oneTimePerContent), la liste des visités est persistée.
local Core = {}

-- Premier point non visité contenant `pos`, ou nil. visited = { [id] = true }.
function Core.find(geo, pois, defaultRadius: number, pos, visited)
	if not geo.validVec(pos) then
		return nil
	end
	for _, poi in pois do
		if not visited[poi.id] and geo.dist(pos, poi.pos) <= (poi.radius or defaultRadius) then
			return poi
		end
	end
	return nil
end

return Core
