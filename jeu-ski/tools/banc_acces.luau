-- Tous les trajets à pied de la station : village → gares basses, gares hautes → départs de piste desservis, arrivées de piste → gares basses.
-- « direct » : plus court trajet qu'un marcheur peut faire (45°, limite du personnage) et sa pire inclinaison. « doux » : plus court à 15° au plus
-- (limite de la marche skis aux pieds : 16° à ski, 12° en snowboard, GlisseConfig.walkMaxSlope). Usage : lune run tools/banc_acces.luau
local Bench = require("./lib/walk_bench")
local WorldField = require("../src/ReplicatedStorage/Shared/WorldField")
local TrackKit = require("../src/ReplicatedStorage/Shared/TrackKit")
local Lifts = require("../src/ReplicatedStorage/Config/Lifts")
local Village = require("../src/ReplicatedStorage/Config/Village")
local Registry = require("./lib/track_registry")

local entries = require("./lib/world_entries").build()
local function heightAt(x: number, z: number): number?
	return (WorldField.heightAt(entries, x, z))
end
local grids: { [string]: any } = {}
local function gridFor(key: string, x0: number, z0: number, x1: number, z1: number)
	grids[key] = grids[key] or Bench.grid(heightAt, x0, z0, x1, z1)
	return grids[key]
end
local function show(label: string, g: any, a: any, b: any)
	local d, w, x, z = Bench.shortest(g, a.x, a.z, b.x, b.z, 45)
	local d15 = Bench.shortest(g, a.x, a.z, b.x, b.z, 15)
	local d12 = Bench.shortest(g, a.x, a.z, b.x, b.z, 12)
	local function n(v)
		return if v then ("%4d"):format(v) else "  --"
	end
	print(("%-46s direct %s studs, pire %s | 15° : %s | 12° : %s"):format(label, n(d), if w then ("%2.0f° (%.0f, %.0f)"):format(w, x, z) else "aucun", n(d15), n(d12)))
end
local spawn = { x = Village.center.x + Village.spawn.dx, z = Village.center.z + Village.spawn.dz }
local preps = {}
for _, t in Registry.all() do
	if not t.devOnly then
		preps[t.id] = TrackKit.prepare(t, 4)
	end
end
local low = gridFor("vallee", 2400, 3240, 3460, 4000)
for _, id in { "tapis_petitpas", "tapis_flocon", "teleski_ecureuils", "telecabine_village" } do
	show("village → " .. id, low, spawn, Lifts.get(id).bottom)
end
for _, l in Lifts.list(false) do
	if l.enabled then
		for _, t in Registry.all() do
			local p = preps[t.id]
			if p then
				local s, f = TrackKit.pointAt(p, 0), TrackKit.pointAt(p, p.length)
				if math.abs(s.y - l.top.y) < 40 and math.sqrt((s.x - l.top.x) ^ 2 + (s.z - l.top.z) ^ 2) < 900 then
					local g = gridFor("haut" .. l.id, l.top.x - 900, l.top.z - 120, l.top.x + 900, l.top.z + 160)
					show(l.id .. " haut → " .. t.id, g, l.top, s)
				end
				if math.abs(f.y - l.bottom.y) < 40 and math.sqrt((f.x - l.bottom.x) ^ 2 + (f.z - l.bottom.z) ^ 2) < 480 then
					local g = if l.bottom.y < 200 then low else gridFor("bas" .. l.id, l.bottom.x - 700, l.bottom.z - 180, l.bottom.x + 500, l.bottom.z + 160)
					show(t.id .. " arrivée → " .. l.id, g, f, l.bottom)
				end
			end
		end
	end
end
