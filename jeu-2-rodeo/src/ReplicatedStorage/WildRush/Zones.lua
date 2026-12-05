-- Zones jouables de l'ile 1 (Savane) : une zone commence a une distance donnee dans l'exploration.
-- Logique pure. Noms et distances = DEFAUT (non donnes par la spec) : a valider.
-- Une zone est annoncee une seule fois par partie (ZoneMark). Une zone atteinte est enregistree dans le profil.
local Zones = {}

Zones.Savanna = {
	{ Id = "Plaine", Name = "Plaine des buffles", From = 0 },
	{ Id = "PointDeau", Name = "Point d'eau", From = 1000 },
	{ Id = "Falaises", Name = "Falaises rouges", From = 2000 },
	{ Id = "SavaneSeche", Name = "Savane sèche", From = 3000 },
}

-- Zone dans laquelle se trouve une distance (la derniere dont From <= distance). nil si aucune.
function Zones.at(zones, distance: number)
	local found = nil
	for _, z in ipairs(zones) do
		if distance >= z.From then
			found = z
		end
	end
	return found
end

-- Zones entrees en avancant de `from` (exclu) a `to` (inclus). La zone de depart (From = 0) n'est jamais annoncee.
function Zones.reached(zones, from: number, to: number)
	local out = {}
	if type(from) ~= "number" or type(to) ~= "number" or to <= from then
		return out
	end
	for _, z in ipairs(zones) do
		if z.From > 0 and z.From > from and z.From <= to then
			table.insert(out, z)
		end
	end
	return out
end

return Zones
