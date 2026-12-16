-- Tests Lune des arènes de bataille : format Compétitions, équité (symétrie), géométrie, plateau/sentier, validateur.
local H = require("./lib/harness")
local Arenas = require("../src/ReplicatedStorage/Config/Arenas")
local ArenaKit = require("../src/ReplicatedStorage/Shared/ArenaKit")
local Competitions = require("../src/ReplicatedStorage/Config/Competitions")
local World = require("../src/ReplicatedStorage/Config/World")
local Village = require("../src/ReplicatedStorage/Config/Village")
local VillageKit = require("../src/ReplicatedStorage/Shared/VillageKit")
local Zones = require("../src/ServerScriptService/SnowBattle/ZoneControl")

local function copy(t: any): any
	if type(t) ~= "table" then
		return t
	end
	local c = {}
	for k, v in pairs(t) do
		c[k] = copy(v)
	end
	return c
end

H.test("liste pure (aucune fonction) consommable par `for _, a in cfg.Arenas`", function()
	H.ok(#Arenas >= 1, "au moins une arène")
	for k, a in pairs(Arenas) do
		H.ok(type(k) == "number" and type(a) == "table", "entrée non tableau : " .. tostring(k))
	end
end)

H.test("chaque arène est valide (modes, apparitions, zones, abris, équité)", function()
	for _, a in ipairs(Arenas) do
		local errs = ArenaKit.validate(a, World, Competitions)
		H.eq(#errs, 0, table.concat(errs, " | "))
	end
end)

H.test("modes couverts : mêlée, équipes, capture de forts, roi de la colline", function()
	local a = Arenas[1]
	table.sort(a.modes)
	H.eq(table.concat(a.modes, ","), "ffa,fort_capture,koth,teams")
end)

H.test("zones compatibles avec ZoneControl (forts à capture, colline instantanée)", function()
	local a = Arenas[1]
	local zc = Zones.new(a.zones, Competitions.Battle.Zones)
	H.ok(zc ~= nil, "ZoneControl.new")
	local fort, hill = 0, 0
	for _, z in ipairs(a.zones) do
		if (z.captureSeconds or 12) > 0 then
			fort += 1
		else
			hill += 1
		end
	end
	H.eq(fort, 2)
	H.eq(hill, 1)
end)

H.test("plateau de l'arène relié au village par un sentier praticable (pente <= 0,2, extrémités sur les plateaux)", function()
	local plain
	for _, p in ipairs(World.plains) do
		if p.id == Arenas[1].plain then
			plain = p
		end
	end
	H.ok(plain ~= nil, "plateau")
	local path
	for _, p in ipairs(World.paths) do
		if p.id == "sentier_arene" then
			path = p
		end
	end
	H.ok(path ~= nil, "sentier")
	local a, b = path.points[1], path.points[#path.points]
	H.ok(VillageKit.outside(Village, a.x, a.z) == 0, "début dans le village")
	H.ok(math.abs(b.x - plain.cx) <= plain.halfX and math.abs(b.z - plain.cz) <= plain.halfZ and math.abs(b.y - plain.y) < 1.5, "fin sur le plateau")
	for i = 1, #path.points - 1 do
		local p, q = path.points[i], path.points[i + 1]
		local run = math.sqrt((q.x - p.x) ^ 2 + (q.z - p.z) ^ 2)
		H.ok(math.abs(q.y - p.y) / run <= 0.2, "pente")
	end
	H.ok(math.abs(plain.y - Village.center.y) < 1, "arène à l'altitude du village")
end)

H.test("le validateur rejette les défauts", function()
	local function bad(f: (any) -> ()): number
		local a = copy(Arenas[1])
		f(a)
		return #ArenaKit.validate(a, World, Competitions)
	end
	H.ok(bad(function(a)
		a.modes = { "ffa", "rodeo" }
	end) > 0, "mode inconnu")
	H.ok(bad(function(a)
		a.plain = "nulle part"
	end) > 0, "plateau inconnu")
	H.ok(bad(function(a)
		a.spawns = { a.spawns[1] }
	end) > 0, "trop peu d'apparitions")
	H.ok(bad(function(a)
		a.teamSpawns[2][1].X += 5
	end) > 0, "camps asymétriques")
	H.ok(bad(function(a)
		a.spawns[1].X = 0
	end) > 0, "apparition hors plateau")
	H.ok(bad(function(a)
		a.zones[1].initialOwner = 3
	end) > 0, "propriétaire invalide")
	H.ok(bad(function(a)
		a.zones[3].pos.X = a.zones[1].pos.X + 10
	end) > 0, "zones superposées / hors miroir")
	H.ok(bad(function(a)
		a.walls[1].dx = -40
	end) > 0, "abri sans miroir ou couvrant")
	H.ok(bad(function(a)
		a.walls[7].dx = 0
		a.walls[7].dz = 0
	end) > 0, "abri sur le centre de la colline")
	H.ok(bad(function(a)
		a.walls[8].sy = 20
	end) > 0, "abri trop haut")
end)

H.finish("arenas")
