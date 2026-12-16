-- Temps des pistes recalés sur la simulation de glisse : avgTimeSec doit rester à ±25 % de la moyenne ski/snowboard simulée
-- (physique GlissePhysics réelle + pilote qui suit l'axe, tools/lib/ski_bench). Échoue si la géométrie d'une piste change sans recalage.
local H = require("./lib/harness")
local Registry = require("../tools/lib/track_registry")
local Times = require("../tools/lib/track_times")

local TOL = 0.25

for _, t in ipairs(Registry.all()) do
	H.test(t.id .. " : avgTimeSec à ±25 % de la simulation, médailles cohérentes", function()
		local r = Times.recommend(t)
		H.ok(r.finished, t.id .. " : simulation non terminée (progression insuffisante)")
		local dev = t.avgTimeSec / r.mean - 1
		H.ok(math.abs(dev) <= TOL, ("avgTimeSec %d vs simulation %.1f s (écart %+.0f %%, tolérance 25 %%) — lancer tools/recalibrate_times.luau"):format(t.avgTimeSec, r.mean, dev * 100))
		-- l'or reste atteignable : au plus 25 % sous le ski simulé et au plus 25 % au-dessus
		H.ok(t.medals.gold >= r.ski * 0.95 and t.medals.gold <= r.ski * 1.25, ("or %d vs ski %.1f"):format(t.medals.gold, r.ski))
		H.ok(t.medals.bronze >= r.mean * 1.3 and t.medals.bronze <= r.mean * 2, ("bronze %d vs moyenne %.1f"):format(t.medals.bronze, r.mean))
	end)
end

H.test("la simulation détecte une dérive : un temps annoncé deux fois trop long échoue", function()
	local t = Registry.all()[2]
	local r = Times.recommend(t)
	H.ok(math.abs(t.avgTimeSec * 2 / r.mean - 1) > TOL, "tolérance trop large")
	H.ok(math.abs(t.avgTimeSec * 0.5 / r.mean - 1) > TOL, "tolérance trop large (trop court)")
end)

H.finish("track_times")
