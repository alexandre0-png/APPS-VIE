-- RunMissions : 8 missions en partie (renouvelables, pieces + XP). Logique pure, sans Roblox.
-- Une mission ne debloque JAMAIS un niveau : ce module n'ecrit dans aucune progression.
-- Resume d'une exploration : { Distance, DistinctAnimals, NewSpecies, Swaps, Captures, Duration, Died }.
-- Recompenses : DEFAUT (montants non donnes par la spec) : 50 pieces + 20 XP par mission, a valider.
local RunMissions = {}

RunMissions.DEFAULT_REWARD = { Coins = 50, XP = 20 }

RunMissions.List = {
	{ Id = "Survivant", Label = "Survivre 60 s", Field = "Duration", Min = 60 },
	{ Id = "Cavalier", Label = "Monter sur 5 animaux différents", Field = "DistinctAnimals", Min = 5 },
	{ Id = "Explorateur", Label = "Parcourir 1 000 m", Field = "Distance", Min = 1000 },
	{ Id = "Collectionneur", Label = "Découvrir 3 espèces pendant une partie", Field = "NewSpecies", Min = 3 },
	{ Id = "Acrobate", Label = "5 changements d'animaux sans mourir", Field = "Swaps", Min = 5, NeedsAlive = true },
	{ Id = "ChasseurDeDistance", Label = "Parcourir 2 500 m", Field = "Distance", Min = 2500 },
	{ Id = "ExpertLasso", Label = "Capturer 5 animaux pendant une partie", Field = "Captures", Min = 5 },
	{ Id = "SansPeur", Label = "Survivre 180 s", Field = "Duration", Min = 180 },
}

-- Missions completees pendant cette exploration (chacune au plus une fois par partie).
-- Renvoie une liste d'identifiants, dans l'ordre de RunMissions.List.
function RunMissions.evaluate(summary): { string }
	local out = {}
	local s = type(summary) == "table" and summary or {}
	for _, mission in ipairs(RunMissions.List) do
		local value = tonumber(s[mission.Field]) or 0
		local alive = not (mission.NeedsAlive and s.Died == true)
		if value >= mission.Min and alive then
			table.insert(out, mission.Id)
		end
	end
	return out
end

function RunMissions.find(id: string)
	for _, mission in ipairs(RunMissions.List) do
		if mission.Id == id then
			return mission
		end
	end
	return nil
end

return RunMissions
