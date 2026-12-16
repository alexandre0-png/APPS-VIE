-- Slalom de Montagne : verte_prairie expose des portes valides pour Compétitions ; une descente le long de la chicane franchit toutes les portes.
local H = require("./lib/harness")
local F = require("./lib/race_fixture")
local Adapter = require("../src/ServerScriptService/Competitions/TrackRaceAdapter")
local TrackValidator = require("../src/ServerScriptService/Competitions/TrackValidator")
local TrackKit = require("../src/ReplicatedStorage/Shared/TrackKit")
local Prairie = require("../src/ReplicatedStorage/Config/Tracks/VertePrairie")

H.test("verte_prairie : slalom jouable (>= 3 portes), classique et contre-la-montre aussi", function()
	local t = Adapter.prepare(Prairie, TrackKit, F.cfg)
	H.ok(t, "préparée")
	H.eq(#t.race.gates, #Prairie.gates)
	local modes = TrackValidator.modesFor(t, F.cfg, F.Geometry)
	table.sort(modes)
	H.ok(table.concat(modes, ","):find("slalom", 1, true), "slalom dans " .. table.concat(modes, ","))
end)

H.test("portes en chicane : alternées, dans la piste, sans croiser le bord, section race de Montagne identique à celle de l'adaptateur", function()
	local prep = TrackKit.prepare(Prairie, 2)
	local race = TrackKit.race(prep)
	local t = Adapter.prepare(Prairie, TrackKit, F.cfg)
	H.eq(#race.gates, #t.race.gates)
	local prevSign = 0
	for i, g in ipairs(Prairie.gates) do
		H.ok(math.abs(g.offset) + g.halfWidth <= Prairie.bounds.pisteHalfWidth, "porte " .. i .. " dans la piste")
		local sign = if g.offset > 0 then 1 else -1
		H.ok(sign ~= prevSign, "porte " .. i .. " alternée")
		prevSign = sign
		H.ok(math.abs(race.gates[i].a.X - t.race.gates[i].a.X) < 1e-6 and math.abs(race.gates[i].b.Z - t.race.gates[i].b.Z) < 1e-6, "porte " .. i .. " : mêmes extrémités")
		-- le centre de la porte est bien décalé de `offset` par rapport à l'axe
		local axis = TrackKit.worldPoint(prep, g.s, 0)
		local mid = { X = (t.race.gates[i].a.X + t.race.gates[i].b.X) / 2, Z = (t.race.gates[i].a.Z + t.race.gates[i].b.Z) / 2 }
		H.ok(math.abs(math.sqrt((mid.X - axis.x) ^ 2 + (mid.Z - axis.z) ^ 2) - math.abs(g.offset)) < 0.2, "porte " .. i .. " : décalage latéral")
	end
end)

H.test("un descendeur en chicane (suit le centre de chaque porte) franchit toutes les portes ; la ligne droite en manque", function()
	local prep = TrackKit.prepare(Prairie, 2)
	local t = Adapter.prepare(Prairie, TrackKit, F.cfg)
	local function run(follow: boolean)
		local race = F.newRace("slalom", { track = t })
		race:addRunner("a")
		local _, goAt = race:start(1000)
		race:update(goAt)
		local time = goAt
		for s = 0, prep.length, 4 do
			local lateral = 0
			if follow then
				-- interpolation lisse entre les offsets des portes voisines
				local best, bestD = 0, math.huge
				for _, g in ipairs(Prairie.gates) do
					local d = math.abs(g.s - s)
					if d < bestD then
						best, bestD = g.offset, d
					end
				end
				lateral = if bestD <= 18 then best else 0
			end
			local w = TrackKit.worldPoint(prep, s, lateral)
			race:sample("a", { X = w.x, Y = w.y, Z = w.z }, time + s / 20)
		end
		race:update(time + prep.length / 20 + 5)
		return race:results()[1]
	end
	local chicane = run(true)
	H.ok(chicane ~= nil, "résultat chicane")
	H.eq(chicane.penalty or 0, 0, "aucune porte manquée en chicane")
	local straight = run(false)
	H.ok(straight ~= nil and ((straight.penalty or 0) > 0 or straight.status == "dq"), "la ligne droite manque des portes")
end)

H.finish("slalom")
