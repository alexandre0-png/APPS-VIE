-- Rochers des zones `rocks` : présents là où un panneau les annonce, dans la zone, espacés, axe de la descente libre.
local H = require("./lib/harness")
local RockPlan = require("../src/ReplicatedStorage/Shared/RockPlan")
local Sizes = require("../src/ReplicatedStorage/Config/DecorSizes")
local Registry = require("../tools/lib/track_registry")

H.test("chaque zone de rochers signalée en contient ; les autres pistes n'en ont pas", function()
	local seen = 0
	for _, t in ipairs(Registry.all()) do
		local rocks = RockPlan.plan(t)
		local zones = 0
		for _, z in ipairs(t.zones) do
			if z.kind == "rocks" then
				zones += 1
				local n = 0
				for _, r in ipairs(rocks) do
					local rad = RockPlan.MODELS[r.model][1] / 2
					if r.s >= z.s0 and r.s <= z.s1 then
						n += 1
						H.ok(r.lateral - rad >= z.lat0 and r.lateral + rad <= z.lat1 + 0.1, t.id .. " : rocher hors zone")
						H.ok(math.abs(r.lateral) - rad >= 6, t.id .. " : axe de descente libre")
					end
				end
				H.ok(n >= 5, t.id .. " : " .. n .. " rochers")
			end
		end
		H.eq(#rocks > 0, zones > 0, t.id)
		seen += zones
	end
	H.eq(seen, 2)
end)

H.test("on peut slalomer : au moins 8 studs libres entre deux parties solides ; même tirage à chaque construction", function()
	for _, t in ipairs(Registry.all()) do
		local a, b = RockPlan.plan(t), RockPlan.plan(t)
		for i, r in ipairs(a) do
			H.eq(r.lateral, b[i].lateral)
			for j = 1, i - 1 do
				local q = a[j]
				local d = math.sqrt((q.s - r.s) ^ 2 + (q.lateral - r.lateral) ^ 2)
				local rad = (RockPlan.MODELS[r.model][1] + RockPlan.MODELS[q.model][1]) / 2 * RockPlan.SOLID
				H.ok(d - rad >= 8, ("%s : %.1f studs entre %d et %d"):format(t.id, d - rad, j, i))
			end
		end
	end
end)

H.test("tailles conformes au catalogue", function()
	for name, s in pairs(RockPlan.MODELS) do
		for i = 1, 3 do
			H.ok(math.abs(s[i] - (Sizes :: any)[name][i]) < 0.1, name)
		end
	end
end)
H.finish("rocks")
