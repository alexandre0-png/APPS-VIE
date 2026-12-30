-- Piétons du village : rues, bornes, jour seulement, plafonds, contrats du client.
local fs = require("@lune/fs")
local H = require("./lib/harness")
local PedestrianKit = require("../src/ReplicatedStorage/Shared/PedestrianKit")
local WorldLife = require("../src/ReplicatedStorage/Config/WorldLife")
local Village = require("../src/ReplicatedStorage/Config/Village")
local cfg = WorldLife.Pedestrians
local ROOT = if fs.isDir("src") then "src" else "jeu-ski/src"
local defs = PedestrianKit.plan(Village.streets, cfg)

H.test("plan : count définitions déterministes sur les rues du village", function()
	H.eq(#defs, cfg.count)
	local again = PedestrianKit.plan(Village.streets, cfg)
	for i, d in ipairs(defs) do
		H.eq(again[i].street.id, d.street.id)
		H.eq(again[i].speed, d.speed)
	end
end)

H.test("état : reste dans la rue (axe et trottoir), continu, marche et pauses", function()
	for _, d in ipairs(defs) do
		local cycle = 2 * ((d.street.b - d.street.a) / d.speed + d.pause)
		local prev, walking, paused = nil, false, false
		for k = 0, 600 do
			local st = PedestrianKit.state(d, k * cycle / 600)
			H.ok(st.u >= d.street.a - 1e-6 and st.u <= d.street.b + 1e-6, d.id .. " hors rue")
			H.ok(math.abs(st.v) < d.street.width / 2, d.id .. " hors chaussée")
			if prev then
				H.ok(math.abs(st.u - prev) <= d.speed * cycle / 600 * 1.01 + 1e-6, d.id .. " saut")
			end
			prev = st.u
			walking = walking or st.walking
			paused = paused or not st.walking
		end
		H.ok(walking and paused, d.id .. " cycle")
	end
end)

H.test("jour seulement : invisibles la nuit, pleins à midi, fondus aux bords", function()
	H.eq(PedestrianKit.daylight(cfg, 0), 0)
	H.eq(PedestrianKit.daylight(cfg, 23), 0)
	H.eq(PedestrianKit.daylight(cfg, 12), 1)
	H.ok(PedestrianKit.daylight(cfg, cfg.dayStart + cfg.fadeHours / 2) > 0.4 and PedestrianKit.daylight(cfg, cfg.dayStart + cfg.fadeHours / 2) < 0.6, "fondu")
	H.ok(cfg.maxActive <= 8, "plafond")
end)

H.test("client : local, léger (4 pièces), sans collision ni serveur", function()
	local c = fs.readFile(ROOT .. "/StarterPlayer/StarterPlayerScripts/Ambient/Pedestrians.client.luau")
	H.ok(c:find("CanCollide = false", 1, true) and not c:find("FireServer", 1, true) and not c:find("RemoteEvent", 1, true), "local")
	H.ok(c:find("cfg.maxActive", 1, true) and c:find("Lighting.ClockTime", 1, true), "plafond et heure")
end)

H.test("patineurs : sur la glace, à l'écart de la bande et les uns des autres, trajectoire continue, face à leur route", function()
	local sk = PedestrianKit.planSkaters(Village.flats, WorldLife.Skaters, #cfg.palette)
	H.eq(#sk, WorldLife.Skaters.count)
	local closest = math.huge
	for k = 0, 6000 do
		local t = k * 0.05
		local at = {}
		for i, d in ipairs(sk) do
			local a, b = PedestrianKit.skate(d, t), PedestrianKit.skate(d, t + 0.05)
			local f = d.rink
			H.ok(math.abs(a.x - f.dx) <= f.size[1] / 2 - 2.5 and math.abs(a.z - f.dz) <= f.size[3] / 2 - 2.5, d.id .. " dans la bande")
			local vx, vz = b.x - a.x, b.z - a.z
			local v = math.sqrt(vx * vx + vz * vz)
			H.ok(math.abs(v / 0.05 - d.speed) < 0.6, ("%s : %.2f studs/s"):format(d.id, v / 0.05))
			H.ok((-math.sin(a.yaw) * vx - math.cos(a.yaw) * vz) / v > 0.95, d.id .. " regarde sa route")
			-- penché vers le centre : la gauche du patineur (-X local) pointe vers l'intérieur
			H.ok(a.lean >= 0 and a.lean < 0.6 and (a.lean < 0.02 or (-math.cos(a.yaw)) * (f.dx - a.x) + math.sin(a.yaw) * (f.dz - a.z) > 0), d.id .. " penché vers l'intérieur")
			for j = 1, i - 1 do
				closest = math.min(closest, math.sqrt((at[j].x - a.x) ^ 2 + (at[j].z - a.z) ^ 2))
			end
			at[i] = a
		end
	end
	H.ok(closest > 1.4, ("écart minimal %.2f studs"):format(closest))
end)
H.finish("pedestrians")
