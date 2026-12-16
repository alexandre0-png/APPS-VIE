-- Temps de référence d'une piste d'après la simulation : avgTimeSec = moyenne ski/snowboard ; or = ski + 5 % ; argent = moyenne + 15 % ; bronze = moyenne + 60 %.
local Bench = require("./ski_bench")
local M = {}
function M.recommend(track: any): any
	local a = Bench.run(track, "ski")
	local b = Bench.run(track, "snowboard")
	local mean = (a.time + b.time) / 2
	return {
		ski = a.time,
		board = b.time,
		mean = mean,
		finished = a.finished and b.finished,
		avg = math.floor(mean + 0.5),
		gold = math.floor(a.time * 1.05 + 0.5),
		silver = math.floor(mean * 1.15 + 0.5),
		bronze = math.floor(mean * 1.6 + 0.5),
	}
end
return M
