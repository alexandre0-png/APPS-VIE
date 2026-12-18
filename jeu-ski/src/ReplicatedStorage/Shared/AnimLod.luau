--!strict
-- AnimLod : niveau de détail d'animation et plafonds de personnages animés (PUR, testé par tests/animkit.luau).
-- Niveaux : 2 = pleine qualité (30 Hz, toutes les couches), 1 = demi-qualité (cadence réduite, sans couches additives),
-- 0 = désactivé (le personnage garde sa dernière pose / le défaut Roblox). Réglages par qualité : Config/AnimConfig.

local AnimLod = {}

-- cfg = Config/AnimConfig.Quality[q] : { fullRadius, halfRadius, maxFull, halfHz, hysteresis, budgetMs, maxHalf }
function AnimLod.level(cfg: any, dist: number, prev: number?): number
	local h = cfg.hysteresis or 0
	local full, half = cfg.fullRadius, cfg.halfRadius
	if prev == 2 then
		full += h
		half += h
	elseif prev == 1 then
		half += h
	end
	if dist <= full then
		return 2
	elseif dist <= half then
		return 1
	end
	return 0
end

-- Attribue un niveau à chaque candidat { id, dist, isLocal? }. Le joueur local est toujours en pleine qualité.
-- Plafonds : maxFull (pleine qualité, hors joueur local), maxHalf (demi-qualité). Les plus proches gardent la qualité haute ;
-- les surnuméraires sont rétrogradés d'un niveau. prev : { [id] = niveau } (hystérésis).
-- Retour : { [id] = niveau }.
function AnimLod.plan(cfg: any, cands: { any }, prev: { [any]: number }?): { [any]: number }
	table.sort(cands, function(a, b)
		if a.isLocal ~= b.isLocal then
			return a.isLocal == true
		end
		return a.dist < b.dist
	end)
	local res: { [any]: number } = {}
	local full, half = 0, 0
	for _, c in cands do
		local lvl = if c.isLocal then 2 else AnimLod.level(cfg, c.dist, if prev then prev[c.id] else nil)
		if not c.isLocal then
			if lvl == 2 then
				if full >= cfg.maxFull then
					lvl = 1
				else
					full += 1
				end
			end
			if lvl == 1 then
				if half >= cfg.maxHalf then
					lvl = 0
				else
					half += 1
				end
			end
		end
		res[c.id] = lvl
	end
	return res
end

-- Intervalle entre deux mises à jour (s) pour un niveau.
function AnimLod.interval(cfg: any, level: number): number
	if level >= 2 then
		return 0
	elseif level == 1 then
		return 1 / cfg.halfHz
	end
	return math.huge
end

-- Budget temps : renvoie le nombre de personnages en pleine qualité à autoriser selon le coût moyen mesuré (ms / personnage
-- plein) et le budget global (ms par image). Toujours >= 1 (le joueur local).
function AnimLod.allowedFull(cfg: any, avgCostMs: number, totalBudgetMs: number): number
	if avgCostMs <= 0 then
		return cfg.maxFull
	end
	return math.max(1, math.min(cfg.maxFull, math.floor(totalBudgetMs / avgCostMs)))
end

-- Réglages effectifs : Config/AnimConfig + qualité (1..4, défaut 3) + plafond mobile.
function AnimLod.resolve(animCfg: any, quality: any, mobile: boolean): any
	local q = if type(quality) == "number" and quality == quality then math.clamp(math.floor(quality + 0.5), 1, 4) else animCfg.DefaultQuality
	local src = animCfg.Quality[q]
	local cfg = table.clone(src)
	if mobile then
		cfg.maxFull = math.min(cfg.maxFull, animCfg.MobileMaxFull)
	end
	return cfg
end

return AnimLod
