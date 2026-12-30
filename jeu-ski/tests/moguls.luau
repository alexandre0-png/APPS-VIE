-- Champ de bosses (TrackKit.mogulOffset) : vraies bosses, bords sans marche, ligne de contournement lisse, passage sans chute à toute allure.
local process = require("@lune/process")
local TrackKit = require("../src/ReplicatedStorage/Shared/TrackKit")
local Registry = require("../tools/lib/track_registry")
local Bench = require("../tools/lib/ski_bench")
local GlisseConfig = require("../src/ReplicatedStorage/Modules/Glisse/GlisseConfig")
local GlisseZones = require("../src/ReplicatedStorage/Modules/Glisse/GlisseZones")
local TerrainPlan = require("../src/ServerScriptService/Tracks/TerrainPlan")
local K = TrackKit.MOGUL.engine -- hauteurs telles que le moteur les restitue
local ok, ko = 0, 0
local function check(name: string, cond: boolean, info: any?)
	if cond then
		ok += 1
	else
		ko += 1
		print("ECHEC " .. name .. (if info then " : " .. tostring(info) else ""))
	end
end
local seen = 0
for _, t in ipairs(Registry.all()) do
	local fields = {}
	for _, z in ipairs(t.zones) do
		if z.kind == "moguls" then
			table.insert(fields, z)
		end
	end
	if #fields > 0 then
		seen += 1
		for _, z in ipairs(fields) do
			local lo, hi, step, edge = 9, -9, 0, 0
			for s = z.s0, z.s1 do
				for l = z.lat0, z.lat1 do
					local h = TrackKit.mogulOffset(z, s, l) * K
					lo, hi = math.min(lo, h), math.max(hi, h)
					step = math.max(step, math.abs(h - TrackKit.mogulOffset(z, s + 1, l) * K), math.abs(h - TrackKit.mogulOffset(z, s, l + 1) * K))
					if s == z.s0 or s == z.s1 or l == z.lat0 or l == z.lat1 then
						edge = math.max(edge, math.abs(h))
					end
				end
			end
			check(t.id .. " " .. z.id .. " : creux au sommet ≥ 1,4 stud", hi - lo >= 1.4, hi - lo)
			check(t.id .. " " .. z.id .. " : bords sans marche", edge < 1e-6, edge)
			check(t.id .. " " .. z.id .. " : pente ajoutée ≤ 0,36", step <= 0.36, step)
			check(t.id .. " " .. z.id .. " : couloir lisse de 14 studs à côté", math.max(z.lat0 + t.bounds.pisteHalfWidth, t.bounds.pisteHalfWidth - z.lat1) >= 14)
			check(t.id .. " " .. z.id .. " : neige bosselée", GlisseZones.snowForZone(GlisseConfig, z) == "bosselee")
		end
		for _, d in { "ski", "snowboard" } do
			for _, v in { 45, 65, 85 } do
				local r = Bench.run(t, d, true, v, -4)
				local m = r.mogul
				local name = ("%s %s à %d studs/s"):format(t.id, d, v)
				check(name .. " : terminée sans chute", r.finished and r.crashes == 0, r.crashes)
				check(name .. " : sauts courts (≤ 3 studs), contact la moitié du temps", m.height <= 3 and m.air <= m.time * 0.6, ("%.1f studs, %.0f %%"):format(m.height, m.air / m.time * 100))
			end
		end
	end
end
check("le flanc raide d'une bosse reste de la neige", TerrainPlan.shade("Mogul", 55, 3, 4) == "Snow")
check("au moins une piste à bosses", seen >= 1)
print(("[moguls] %d réussis, %d échoués"):format(ok, ko))
process.exit(if ko > 0 then 1 else 0)
