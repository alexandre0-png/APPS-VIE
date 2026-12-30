-- Descente à vitesse constante : la forêt suit-elle avec le temps par image alloué ? Simule l'ordonnanceur de ForestClient (un bloc à la fois, du
-- plus proche au plus lointain, plan des blocs suivants préparé d'avance quand il n'y a rien à construire) avec le coût RÉEL de chaque sous-bloc du
-- plan, chronométré sous Lune et multiplié par `slow` (appareil plus lent que cette machine). Simulé, pas mesuré en jeu.
local Bench = require("./forest_bench")
local ForestPlan = require("../../src/ReplicatedStorage/Shared/ForestPlan")
local PerfKit = require("../../src/ReplicatedStorage/Shared/PerfKit")
local TrackKit = require("../../src/ReplicatedStorage/Shared/TrackKit")
local Forest = require("../../src/ReplicatedStorage/Config/Forest")
local PerfBudget = require("../../src/ReplicatedStorage/Config/PerfBudget")
local F = require("../../src/ReplicatedStorage/Config/WorldLife").Forest
local Registry = require("./track_registry")

local M = {}
local env = Bench.env
local AHEAD = 1.35 -- comme ForestClient
local ITEM_MS = 0.1 -- clonage et pose d'un élément (hypothèse), multiplié par `slow`

-- Coût (ms) et nombre d'éléments d'un bloc : { [1..4] = ms par sous-bloc, items }
local costs = {}
local function cost(cx: number, cz: number)
	local key = cx .. ":" .. cz
	if not costs[key] then
		local c, sub = { items = 0 }, F.subChunk
		for i = 0, F.chunk // sub - 1 do
			for j = 0, F.chunk // sub - 1 do
				local x0, z0 = cx * F.chunk + i * sub, cz * F.chunk + j * sub
				local rect = { x0 = x0, z0 = z0, x1 = x0 + sub, z1 = z0 + sub }
				local best, list = math.huge, nil
				for _ = 1, 2 do -- meilleur de deux : une interruption de la machine ne compte pas comme du calcul
					local t0 = os.clock()
					list = ForestPlan.generate(Forest, { heightAt = env.heightAt, clearance = env.clearance, rect = rect, qualityScale = 1 })
					best = math.min(best, (os.clock() - t0) * 1000)
				end
				table.insert(c, best)
				c.items += #list
			end
		end
		costs[key] = c
	end
	return costs[key]
end

-- Oublie les coûts mesurés (nouvelle mesure).
function M.reset()
	costs = {}
end

-- opts : { quality, fps, speed, slow, times = fonction(key) -> réglage }. Retourne { near, meanMs, blocks } : distance (studs) du bord du plus proche
-- bloc voulu mais absent, au pire de la descente (hors premier remplissage) ; ms de travail par image.
function M.run(trackId: string, opts: any): any
	local def
	for _, t in Registry.all() do
		if t.id == trackId then
			def = t
		end
	end
	local prep = TrackKit.prepare(def)
	local caps = PerfKit.forestCaps(PerfBudget, opts.quality, true, F)
	local size = F.chunk
	local dt = 1 / opts.fps
	local built, planned = {}, {}
	local job = nil -- { key, kind, left (ms) }
	local near, frames, work, blocks = math.huge, 0, 0, 0
	local s, filled = 0, false
	while s < prep.length do
		local p = TrackKit.pointAt(prep, s)
		if filled then
			s += opts.speed * dt
		end
		frames += 1
		-- blocs voulus et leur distance
		local wanted, aheadBest, aheadD = nil, nil, caps.radius * AHEAD
		local wantedD = math.huge
		local ccx, ccz = math.floor(p.x / size), math.floor(p.z / size)
		local reach = math.ceil(caps.radius * AHEAD / size)
		for cx = ccx - reach, ccx + reach do
			for cz = ccz - reach, ccz + reach do
				if cx * size < env.bounds.maxX and (cx + 1) * size > env.bounds.minX and cz * size < env.bounds.maxZ and (cz + 1) * size > env.bounds.minZ then
					local key = cx .. ":" .. cz
					local d = math.sqrt(((cx + 0.5) * size - p.x) ^ 2 + ((cz + 0.5) * size - p.z) ^ 2)
					if d <= caps.radius and not built[key] then
						local ex = math.max(cx * size - p.x, 0, p.x - (cx + 1) * size)
						local ez = math.max(cz * size - p.z, 0, p.z - (cz + 1) * size)
						if filled then
							near = math.min(near, math.sqrt(ex * ex + ez * ez))
						end
						if d < wantedD then
							wanted, wantedD = { cx = cx, cz = cz, key = key, hurry = math.sqrt(ex * ex + ez * ez) <= caps.lod1 }, d
						end
					elseif d > caps.radius and d < aheadD and not planned[key] then
						aheadBest, aheadD = { cx = cx, cz = cz, key = key }, d
					end
				end
			end
		end
		if not job then
			if wanted then
				local c = cost(wanted.cx, wanted.cz)
				local left = c.items * caps.density * ITEM_MS
				for i = (planned[wanted.key .. "#"] or 0) + 1, #c do
					left += c[i]
				end
				job = { key = wanted.key, kind = if wanted.hurry then "fill" else "build", left = left * opts.slow } -- `hurry` de ForestClient
			elseif not filled then
				filled = true
			elseif aheadBest then
				local c = cost(aheadBest.cx, aheadBest.cz)
				local step = (planned[aheadBest.key .. "#"] or 0) + 1
				job = { key = aheadBest.key, kind = "idle", step = step, last = step >= #c, left = c[step] * opts.slow }
			end
		end
		if job then
			local key = if filled then job.kind else "fill"
			local ms = PerfKit.frameShare(opts.times(key), dt) * 1000
			local spent = math.min(ms, job.left)
			job.left -= spent
			if filled then
				work += spent
			end
			if job.left <= 0 then
				if job.kind ~= "idle" then
					built[job.key] = true
					planned[job.key] = true
					blocks += 1
				else
					planned[job.key .. "#"] = job.step
					planned[job.key] = job.last or nil
				end
				job = nil
			end
		end
	end
	return { near = near, meanMs = work / frames, blocks = blocks }
end

return M
