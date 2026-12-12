-- Matchmaker : regroupement optionnel par niveau et répartition équilibrée des équipes. Logique pure.
-- Entrée file : { { key, level, queuedAt } }. Désactivé (cfg.Enabled = false) : file simple par ancienneté.

local Matchmaker = {}

function Matchmaker.window(waited: number, cfg): number
	if waited >= cfg.MaxWaitSeconds then
		return math.huge
	end
	return cfg.LevelWindow + math.floor(waited / cfg.WindowGrowthPerSeconds) * cfg.WindowGrowthAmount
end

-- Retour : liste de groupes (listes de clés). Chaque groupe compte entre minPlayers et maxPlayers joueurs.
-- Les joueurs non retenus restent en file (l'appelant retire seulement les clés groupées).
function Matchmaker.form(queue, now: number, cfg, minPlayers: number, maxPlayers: number)
	local pending = table.clone(queue)
	table.sort(pending, function(a, b)
		if a.queuedAt ~= b.queuedAt then
			return a.queuedAt < b.queuedAt
		end
		return a.key < b.key
	end)
	local groups = {}
	local progress = true
	while progress and #pending >= minPlayers do
		progress = false
		for _, seed in pending do
			local pool = {}
			if cfg.Enabled then
				local wSeed = Matchmaker.window(now - seed.queuedAt, cfg)
				for _, c in pending do
					local diff = math.abs(c.level - seed.level)
					if diff <= math.max(wSeed, Matchmaker.window(now - c.queuedAt, cfg)) then
						table.insert(pool, { entry = c, diff = diff })
					end
				end
				table.sort(pool, function(a, b)
					if a.diff ~= b.diff then
						return a.diff < b.diff
					end
					if a.entry.queuedAt ~= b.entry.queuedAt then
						return a.entry.queuedAt < b.entry.queuedAt
					end
					return a.entry.key < b.entry.key
				end)
			else
				for _, c in pending do
					table.insert(pool, { entry = c, diff = 0 })
				end
			end
			if #pool >= minPlayers then
				local group, taken = {}, {}
				for i = 1, math.min(maxPlayers, #pool) do
					table.insert(group, pool[i].entry.key)
					taken[pool[i].entry.key] = true
				end
				-- la graine doit être dans le groupe (elle a diff = 0 donc triée en tête)
				table.insert(groups, group)
				local rest = {}
				for _, c in pending do
					if not taken[c.key] then
						table.insert(rest, c)
					end
				end
				pending = rest
				progress = true
				break
			end
		end
	end
	return groups
end

-- Répartition en `teamCount` équipes par « serpent » sur le niveau décroissant (écart de taille ≤ 1, niveaux équilibrés).
-- players : { { key, level } }. Retour : { [key] = numéro d'équipe (1..teamCount) }.
function Matchmaker.balanceTeams(players, teamCount: number)
	local sorted = table.clone(players)
	table.sort(sorted, function(a, b)
		if a.level ~= b.level then
			return a.level > b.level
		end
		return a.key < b.key
	end)
	local out = {}
	local dir, team = 1, 1
	for _, p in sorted do
		out[p.key] = team
		local nextTeam = team + dir
		if nextTeam < 1 or nextTeam > teamCount then
			dir = -dir -- on répète l'équipe d'extrémité (serpent)
		else
			team = nextTeam
		end
	end
	return out
end

return Matchmaker
