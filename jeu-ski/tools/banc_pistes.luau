-- Banc des pistes : temps de descente simulés (ski, snowboard, sans assistance) pour chaque piste ouverte, comparés à avgTimeSec.
-- Usage : lune run tools/banc_pistes.luau [id]
local process = require("@lune/process")
local Registry = require("./lib/track_registry")
local Bench = require("./lib/ski_bench")

local only = process.args[1]
print("piste              long.  ski(s)  board(s)  moy(s)  avgTimeSec  écart  chutes ski/board")
for _, t in ipairs(Registry.all()) do
	if not only or only == t.id then
		local a = Bench.run(t, "ski")
		local b = Bench.run(t, "snowboard")
		local mean = (a.time + b.time) / 2
		print(
			("%-18s %5.0f  %6.1f  %8.1f  %6.1f  %10d  %+4.0f%%  %d/%d%s"):format(
				t.id,
				a.length,
				a.time,
				b.time,
				mean,
				t.avgTimeSec,
				(t.avgTimeSec / mean - 1) * 100,
				a.crashes,
				b.crashes,
				if a.finished and b.finished then "" else "  (NON TERMINÉE)"
			)
		)
	end
end
