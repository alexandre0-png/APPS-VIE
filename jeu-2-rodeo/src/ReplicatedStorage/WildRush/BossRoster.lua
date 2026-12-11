-- BossRoster : boss de chaque ile, dans l'ordre (logique PURE). Les configurations de combat sont dans LionBoss.BOSSES.
-- Level = niveau de l'ile dont les objectifs (hors « boss vaincu ») debloquent le boss. Un boss exige la victoire sur le
-- precedent (premiere victoire), sauf le premier. Les boss deja debloques restent rejouables (pieces seulement).
-- 3 boss par ile (niveaux 3, 4, 5) ; la savane est definie dans LionBoss, les autres iles dans BossDefs.
local BossDefs
if script and script.Parent then
	BossDefs = require(script.Parent:WaitForChild("BossDefs"))
else
	BossDefs = require("./BossDefs")
end

local BossRoster = {}

BossRoster.Islands = {
	Savanna = {
		{ Boss = "BuffleAlpha", Level = 3 },
		{ Boss = "ElephantAncestral", Level = 4 },
		{ Boss = "LionAncestral", Level = 5 }, -- dernier : ouvre la jungle
	},
}

for island, defs in pairs(BossDefs.Islands) do
	local list = {}
	for _, def in ipairs(defs) do
		table.insert(list, { Boss = def.Id, Level = def.Level })
	end
	BossRoster.Islands[island] = list
end

function BossRoster.list(island: string): { { Boss: string, Level: number } }
	return BossRoster.Islands[island] or {}
end

-- Dernier boss de l'ile (celui dont la victoire ouvre l'ile suivante), ou nil.
function BossRoster.final(island: string): string?
	local list = BossRoster.list(island)
	return list[#list] and list[#list].Boss or nil
end

-- Boss propose au joueur : (identifiant, "new") pour le premier boss debloque et jamais vaincu ; (identifiant, "replay")
-- pour le dernier debloque quand tous le sont deja ; (nil, nil) si aucun n'est debloque.
-- levelDone(niveau) : objectifs du niveau remplis hors « boss vaincu ». trophyOf(identifiant) : trophee du boss.
function BossRoster.next(
	island: string,
	levelDone: (number) -> boolean,
	trophyOf: (string) -> string,
	trophies: { string }?
)
	local owned = {}
	for _, t in ipairs(trophies or {}) do
		owned[t] = true
	end
	-- Les boss des niveaux 3 et 4 sont des DEFIS FACULTATIFS (lot 4) : le boss final ne les exige plus. Quand le niveau du
	-- boss final est rempli et que ce boss n'est pas encore vaincu, il est propose en priorite ; les defis facultatifs
	-- restent proposes ensuite (premiere victoire, puis rejeu), dans l'ordre.
	local list = BossRoster.list(island)
	local final = list[#list]
	if final and levelDone(final.Level) and not owned[trophyOf(final.Boss)] then
		return final.Boss, "new"
	end
	local lastUnlocked = nil
	for _, entry in ipairs(BossRoster.list(island)) do
		if not levelDone(entry.Level) then
			break
		end
		if not owned[trophyOf(entry.Boss)] then
			return entry.Boss, "new"
		end
		lastUnlocked = entry.Boss
	end
	if lastUnlocked then
		return lastUnlocked, "replay"
	end
	return nil, nil
end

return BossRoster
