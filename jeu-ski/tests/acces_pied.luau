-- Trajets à pied : inclinaison du sol sur l'axe et à ±4 studs, le long de chaque chemin (15° au plus ; la marche skis aux pieds s'arrête à 16° à
-- ski, GlisseConfig.walkMaxSlope). Champ de hauteur du serveur (WorldField), pas les voxels. « Avant » : mêmes chemins au 2026-12-29.
local H = require("./lib/harness")
local Bench = require("../tools/lib/walk_bench")
local WorldField = require("../src/ReplicatedStorage/Shared/WorldField")
local TrackKit = require("../src/ReplicatedStorage/Shared/TrackKit")
local VillageKit = require("../src/ReplicatedStorage/Shared/VillageKit")
local ForestWorld = require("../src/ReplicatedStorage/Shared/ForestWorld")
local ForestPlan = require("../src/ReplicatedStorage/Shared/ForestPlan")
local Forest = require("../src/ReplicatedStorage/Config/Forest")
local LiftLogic = require("../src/ReplicatedStorage/Shared/LiftLogic")
local GlisseConfig = require("../src/ReplicatedStorage/Modules/Glisse/GlisseConfig")
local World = require("../src/ReplicatedStorage/Config/World")
local Village = require("../src/ReplicatedStorage/Config/Village")
local Lifts = require("../src/ReplicatedStorage/Config/Lifts")
local Registry = require("../tools/lib/track_registry")

local MAX = 15
local entries = require("../tools/lib/world_entries").build()
local function heightAt(x: number, z: number): number?
	return (WorldField.heightAt(entries, x, z))
end
local preps = {}
for _, t in Registry.all() do
	if not t.devOnly then
		preps[t.id] = TrackKit.prepare(t, 4)
	end
end
local function pathById(id: string): any
	for _, p in World.paths do
		if p.id == id then
			return p
		end
	end
	error("sentier absent : " .. id)
end
local function start(id: string): { number }
	local s = TrackKit.pointAt(preps[id], 0)
	return { s.x, s.z }
end
local function join(...): { { number } }
	local out = {}
	for _, list in { ... } do
		for _, p in list do
			table.insert(out, p)
		end
	end
	return out
end

local beginner = table.clone(Village.beginnerRoute.points)
-- sortie du télésiège (14 studs après la gare haute) puis bande des départs, avant la ligne
local MELEZES = { { 3827, 776 }, { 3808, 748 } }
local ROUTES = {
	{ name = "apparition → tapis « Le Petit Pas »", points = beginner },
	{ name = "haut du tapis → départ du Petit Pas", points = { { 2635, 3540 }, { 2618, 3538 }, { 2600, 3526 }, { 2586, 3514 }, { 2566, 3494 }, { 2550, 3490 }, { 2540, 3512 } } },
	{ name = "haut du Flocon → départ de la Veillée", points = { { 2850, 3606 }, { 2832, 3606 }, { 2820, 3596 }, { 2806, 3584 }, { 2784, 3562 }, { 2770, 3560 }, { 2760, 3582 } } },
	{
		name = "apparition → téléski des Écureuils",
		points = { { 3200, 3650 }, { 3200, 3536 }, { 3134, 3540 }, { 3056, 3535 }, { 2995, 3527 }, { 2930, 3512 }, { 2866, 3490 }, { 2867, 3462 }, { 2869, 3384 }, { 2892, 3360 }, { 2898, 3352 } },
	},
	{ name = "haut des Mélèzes → bleue_cime", points = join(MELEZES, { { 3550, 748 }, start("bleue_cime") }) },
	{ name = "haut des Mélèzes → bleue_meleze", points = join(MELEZES, { { 3420, 748 }, start("bleue_meleze") }) },
	{ name = "haut des Mélèzes → rouge_panorama", points = join(MELEZES, { { 3285, 748 }, start("rouge_panorama") }) },
}

H.test("limite retenue : sous la limite de marche à ski", function()
	H.ok(MAX < GlisseConfig.disciplines.ski.walkMaxSlope)
end)

for _, r in ROUTES do
	H.test(r.name .. " : 15° au plus", function()
		local worst, x, z, len = Bench.along(heightAt, r.points, 4)
		print(("  %-42s %4.0f studs, pire inclinaison %4.1f° en (%.0f, %.0f)"):format(r.name, len, worst, x, z))
		H.ok(worst <= MAX, ("%.1f° en (%.0f, %.0f)"):format(worst, x, z))
	end)
end

H.test("tous les sentiers ouverts : 13° au plus sur 12 studs de large", function()
	for _, p in World.paths do
		if p.open then
			local pts = {}
			for _, q in p.points do
				table.insert(pts, { q.x, q.z })
			end
			local worst, x, z = Bench.along(heightAt, pts, 6)
			H.ok(worst <= 13, ("%s : %.1f° en (%.0f, %.0f)"):format(p.id, worst, x, z))
		end
	end
end)

H.test("sans suivre de chemin : un trajet à 15° au plus existe, détour de 12 % au plus sur le plus direct", function()
	local top = Lifts.get("telesiege_melezes").top
	local high = Bench.grid(heightAt, 3180, 670, 4680, 900)
	for id, p in preps do
		local s = TrackKit.pointAt(p, 0)
		if s.y == top.y or math.abs(s.y - top.y) < 2 then
			local direct = Bench.shortest(high, top.x, top.z, s.x, s.z, 89)
			local gentle = Bench.shortest(high, top.x, top.z, s.x, s.z, MAX)
			H.ok(direct ~= nil and gentle ~= nil and gentle <= direct * 1.12, ("%s : %s contre %s"):format(id, tostring(gentle), tostring(direct)))
		end
	end
	local spawn = beginner[1]
	local low = Bench.grid(heightAt, 2480, 3300, 3460, 3990)
	for _, id in { "tapis_petitpas", "tapis_flocon", "teleski_ecureuils", "telecabine_village" } do
		local b = Lifts.get(id).bottom
		H.ok(Bench.shortest(low, spawn[1], spawn[2], b.x, b.z, MAX) ~= nil, id)
	end
end)

H.test("les sentiers ne touchent jamais le damé et ne coupent aucune descente chronométrée (sauf `joins`, un seul bord)", function()
	local without = {}
	for _, e in entries do
		if e.kind ~= "corridor" then
			table.insert(without, e)
		end
	end
	for _, path in World.paths do
		if path.open then
			for i = 2, #path.points do
				local a, b = path.points[i - 1], path.points[i]
				local len = math.sqrt((b.x - a.x) ^ 2 + (b.z - a.z) ^ 2)
				for s = 0, len, 3 do
					local x, z = a.x + (b.x - a.x) * s / len, a.z + (b.z - a.z) * s / len
					for id, prep in preps do
						local pr = TrackKit.project(prep, x, z)
						local bd = prep.track.bounds
						if pr.dist < bd.playableHalfWidth then
							if path.joins ~= id then
								H.ok(pr.s <= 1 or pr.s >= prep.length - 1, ("%s coupe %s à s=%.0f"):format(path.id, id, pr.s))
							end
							if pr.dist <= bd.pisteHalfWidth then
								H.ok(math.abs((heightAt(x, z) :: number) - TrackKit.heightAt(prep, x, z)) < 0.05, path.id .. " modifie le damé de " .. id)
							end
						end
					end
				end
			end
		end
	end
	local joined = pathById("sentier_ecureuils")
	local prep = preps[joined.joins]
	local side = 0
	for _, p in joined.points do
		local pr = TrackKit.project(prep, p.x, p.z)
		if pr.dist > 1 and pr.dist < prep.track.bounds.playableHalfWidth + 1 then
			H.ok(side == 0 or side * pr.lateral > 0, "un seul bord")
			side = pr.lateral
		end
	end
end)

local closed = {} -- le même monde sans les sentiers ouverts
do
	local open = {}
	for _, p in World.paths do
		open[p.id] = p.open
	end
	for _, e in entries do
		if not open[e.id] then
			table.insert(closed, e)
		end
	end
end

H.test("aucun panneau de piste planté dans un sentier", function()
	local SignPlan = require("../src/ServerScriptService/Tracks/SignPlan")
	for id, prep in preps do
		for _, s in SignPlan.forTrack(prep, TrackKit) do
			local w = TrackKit.worldPoint(prep, s.s, s.lateral)
			for _, path in World.paths do
				for i = 2, #path.points do
					local a, b = path.points[i - 1], path.points[i]
					local dx, dz = b.x - a.x, b.z - a.z
					local u = math.clamp(((w.x - a.x) * dx + (w.z - a.z) * dz) / (dx * dx + dz * dz), 0, 1)
					local d = math.sqrt((w.x - a.x - dx * u) ^ 2 + (w.z - a.z - dz * u) ^ 2)
					H.ok(d > path.halfWidth + 2, ("%s : %s de %s à %.0f studs de l'axe"):format(path.id, s.id, id, d))
				end
			end
		end
	end
end)

H.test("piquets de limite : aucun dans l'ouverture d'un sentier, la quasi-totalité reste en place", function()
	local PoleKit = require("../src/ReplicatedStorage/Shared/PoleKit")
	local WorldLife = require("../src/ReplicatedStorage/Config/WorldLife")
	local info = {}
	for id, prep in preps do
		table.insert(info, { id = id, first = prep.samples[1].s, total = prep.samples[#prep.samples].s, playableHalfWidth = prep.track.bounds.playableHalfWidth })
	end
	local kept, removed = 0, 0
	for _, it in PoleKit.plan(info, { spacing = WorldLife.Poles.spacing }) do
		local w = TrackKit.worldPoint(preps[it.trackId], it.s, it.lateral)
		if PoleKit.clearOfPaths(World.paths, w.x, w.z) then
			kept += 1
			local d = math.abs((heightAt(w.x, w.z) :: number) - (WorldField.heightAt(closed, w.x, w.z) :: number))
			H.ok(d < 0.3, ("%s flotterait de %.1f studs"):format(it.id, d))
		else
			removed += 1
		end
	end
	print(("  piquets de limite : %d gardés, %d retirés"):format(kept, removed))
	H.ok(removed > 0 and removed < kept * 0.1, "piquets retirés : " .. removed)
end)

H.test("damé exact partout : aucune piste n'est modifiée sur sa largeur damée, de bout en bout", function()
	local worst, at, n = 0, "", 0
	for id, prep in preps do
		local hw = prep.track.bounds.pisteHalfWidth
		for s = prep.samples[1].s, prep.samples[#prep.samples].s, 4 do
			for _, f in { -0.98, -0.5, 0, 0.5, 0.98 } do
				local w = TrackKit.worldPoint(prep, s, f * hw)
				local d = math.abs((heightAt(w.x, w.z) :: number) - (WorldField.heightAt(closed, w.x, w.z) :: number))
				n += 1
				if d > worst then
					worst, at = d, ("%s s=%.0f"):format(id, s)
				end
			end
		end
	end
	H.ok(n > 15000, "points : " .. n)
	H.ok(worst < 0.01, ("%.2f studs en %s"):format(worst, at))
end)

H.test("rien d'enterré : gares au niveau du sol, bâtiments du village dégagés, aucun arbre sur un sentier", function()
	for _, l in Lifts.list(false) do
		if l.enabled then
			for _, p in { l.bottom, l.top } do
				H.ok(math.abs((heightAt(p.x, p.z) :: number) - p.y) < 1, l.id .. " : gare")
			end
			local P = LiftLogic.prepare(l)
			for a = 0, P.length, 4 do
				local pt = LiftLogic.upPoint(P, a)
				H.ok(pt.y - (heightAt(pt.x, pt.z) :: number) > -1.5, ("%s à %d studs : ligne sous la neige"):format(l.id, a))
			end
		end
	end
	-- emprise des bâtiments du village : le talus des pistes n'y entre pas (11 studs avant)
	for _, b in VillageKit.layout(Village) do
		local x0, x1, z0, z1 = VillageKit.footprint(b)
		for x = x0, x1, 4 do
			for z = z0, z1, 4 do
				local wx, wz = Village.center.x + x, Village.center.z + z
				local snow = (heightAt(wx, wz) :: number) - Village.center.y
				H.ok(snow <= 6.5, ("%s : %.1f studs de neige dans l'emprise en (%.0f, %.0f)"):format(b.id, snow, wx, wz)) -- coin mordu par une zone jouable
			end
		end
	end
	local libs = {
		TrackKit = TrackKit,
		VillageKit = VillageKit,
		WorldField = WorldField,
		LiftLogic = LiftLogic,
		Lifts = Lifts,
		Village = Village,
		World = World,
		Tracks = {
			list = function()
				local out = {}
				for _, p in preps do
					table.insert(out, p.track)
				end
				return out
			end,
		},
	}
	local env = ForestWorld.env(libs, false)
	for _, path in World.paths do
		for _, p in path.points do
			env.rect = { x0 = p.x - 40, z0 = p.z - 40, x1 = p.x + 40, z1 = p.z + 40 }
			for _, it in ForestPlan.generate(Forest, env) do
				for i = 2, #path.points do
					local a, b = path.points[i - 1], path.points[i]
					local dx, dz = b.x - a.x, b.z - a.z
					local u = math.clamp(((it.x - a.x) * dx + (it.z - a.z) * dz) / (dx * dx + dz * dz), 0, 1)
					local d = math.sqrt((it.x - a.x - dx * u) ^ 2 + (it.z - a.z - dz * u) ^ 2)
					H.ok(d > path.halfWidth, ("%s : %s à %.0f studs de l'axe"):format(path.id, it.model, d))
				end
			end
		end
	end
end)

H.finish("acces_pied")
