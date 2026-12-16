-- Imprime « id avg or argent bronze » pour chaque piste (à appliquer dans Config/Tracks). Usage : lune run tools/recalibrate_times.luau
local Registry = require("./lib/track_registry")
local Times = require("./lib/track_times")
for _, t in ipairs(Registry.all()) do
	local r = Times.recommend(t)
	print(("%s %d %d %d %d"):format(t.id, r.avg, r.gold, r.silver, r.bronze))
end
