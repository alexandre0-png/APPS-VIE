-- Revive : regles pures de la resurrection. Un credit = un reçu confirme (jamais accorde par le client).
-- Limite par exploration (cahier de monetisation : le revive ne contourne pas la difficulte). Un credit = un recu Robux ; un credit consomme n'est jamais rendu.
local Revive = {}

Revive.LIMIT_PER_RUN = 3

-- Peut-on ressusciter dans cette exploration ? data.Revives = credits confirmes disponibles, usedThisRun = deja utilises.
function Revive.canUse(data, usedThisRun: number): boolean
	return (data.Revives or 0) > 0 and (usedThisRun or 0) < Revive.LIMIT_PER_RUN
end

-- Consomme un credit. Renvoie true si consomme.
function Revive.consume(data, usedThisRun: number): boolean
	if not Revive.canUse(data, usedThisRun) then
		return false
	end
	data.Revives = (data.Revives or 0) - 1
	return true
end

return Revive
