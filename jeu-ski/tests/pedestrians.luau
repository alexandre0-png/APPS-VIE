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
H.finish("pedestrians")
