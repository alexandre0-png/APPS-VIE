-- Rails et boîtes de grind du snowpark (contrat Glisse) : placement, longueur, hauteur, pente, zone FreestyleZone, espacement, tags.
local fs = require("@lune/fs")
local H = require("./lib/harness")
local TrackKit = require("../src/ReplicatedStorage/Shared/TrackKit")
local ParkPlan = require("../src/ServerScriptService/Tracks/ParkPlan")
local Park = require("../tools/lib/track_registry")

local track
for _, t in ipairs(Park.all()) do
	if t.id == "snowpark_lepark" then
		track = t
	end
end
local prep = TrackKit.prepare(track, 4)
local pieces = ParkPlan.pieces(track)

H.test("plan : 3 à 4+ rails et 2 boîtes, valides (longueur, hauteur, espacement, hors reliefs)", function()
	local rails, boxes = 0, 0
	for _, p in ipairs(pieces) do
		if p.kind == "rail" then
			rails += 1
		else
			boxes += 1
		end
	end
	H.ok(rails >= 3 and rails <= 5, "rails : " .. rails)
	H.ok(boxes >= 2, "boîtes : " .. boxes)
	local errs = ParkPlan.validate(track)
	for _, e in ipairs(errs) do
		print("  erreur : " .. e)
	end
	H.eq(#errs, 0)
end)

H.test("géométrie : à plat (UpVector.Y ≥ 0,7), dessus à 0,9-1,3 de la neige, dans la zone FreestyleZone", function()
	local box = TrackKit.park(prep).box
	for _, g in ipairs(pieces) do
		local a = TrackKit.worldPoint(prep, g.s - g.length / 2, g.lateral)
		local z = TrackKit.worldPoint(prep, g.s + g.length / 2, g.lateral)
		local ya, yz = TrackKit.heightAt(prep, a.x, a.z), TrackKit.heightAt(prep, z.x, z.z)
		local run = math.sqrt((z.x - a.x) ^ 2 + (z.z - a.z) ^ 2)
		local slope = (yz - ya) / run
		local upY = 1 / math.sqrt(1 + slope * slope)
		H.ok(upY >= 0.7, g.id .. " : pente trop forte (UpVector.Y " .. upY .. ")")
		-- hauteur du dessus au-dessus de la neige, en 5 points le long de la pièce (ligne droite entre les extrémités)
		for k = 0, 4 do
			local u = k / 4
			local w = TrackKit.worldPoint(prep, g.s - g.length / 2 + g.length * u, g.lateral)
			local ground = TrackKit.heightAt(prep, w.x, w.z)
			local top = ya + g.topHeight + (yz - ya) * u
			H.ok(top - ground >= 0.8 and top - ground <= 1.4, ("%s : dessus à %.2f de la neige"):format(g.id, top - ground))
		end
		local c = TrackKit.worldPoint(prep, g.s, g.lateral)
		H.ok(math.abs(c.x - box.cx) <= box.sx / 2 and math.abs(c.z - box.cz) <= box.sz / 2, g.id .. " : hors de la zone")
		local gy = TrackKit.heightAt(prep, c.x, c.z)
		H.ok(gy + g.topHeight <= box.cy + box.sy / 2 and gy >= box.cy - box.sy / 2, g.id .. " : hors de la zone en hauteur")
	end
end)

H.test("validation : rejette courte, haute, trop proche, sur un saut, hors piste", function()
	local function mutate(f)
		local t = table.clone(track)
		t.park = table.clone(track.park)
		t.park.grind = {}
		for i, g in ipairs(track.park.grind) do
			t.park.grind[i] = table.clone(g)
		end
		f(t.park.grind)
		return #ParkPlan.validate(t)
	end
	H.ok(mutate(function(g)
		g[1].length = 4
	end) > 0, "longueur")
	H.ok(mutate(function(g)
		g[1].topHeight = 2
	end) > 0, "hauteur")
	H.ok(mutate(function(g)
		g[2].s = g[1].s + 5
		g[2].lateral = g[1].lateral
	end) > 0, "espacement")
	H.ok(mutate(function(g)
		g[1].s = 100
	end) > 0, "saut")
	H.ok(mutate(function(g)
		g[1].lateral = 30
	end) > 0, "hors piste")
end)

H.test("constructeur : tag GrindRail, attribut Kind, pièces ancrées, plan appliqué", function()
	local root = if fs.isDir("src") then "src" else "jeu-ski/src"
	local pb = fs.readFile(root .. "/ServerScriptService/Tracks/ParkBuilder.luau")
	for _, needle in ipairs({ 'AddTag(part, "GrindRail")', 'SetAttribute("Kind", g.kind)', "part.Anchored = true", "ParkPlan.pieces" }) do
		H.ok(pb:find(needle, 1, true) ~= nil, needle)
	end
end)

H.finish("park_rails")
