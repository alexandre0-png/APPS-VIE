-- Tests Lune du monde composite : plateaux/pistes/remontées cohérents, séparation des pistes, continuité du terrain, couloirs carvés.
local process = require("@lune/process")
local TrackKit = require("../src/ReplicatedStorage/Shared/TrackKit")
local VillageKit = require("../src/ReplicatedStorage/Shared/VillageKit")
local WorldField = require("../src/ReplicatedStorage/Shared/WorldField")
local LiftLogic = require("../src/ReplicatedStorage/Shared/LiftLogic")
local Village = require("../src/ReplicatedStorage/Config/Village")
local World = require("../src/ReplicatedStorage/Config/World")
local Lifts = require("../src/ReplicatedStorage/Config/Lifts")
local Registry = require("../tools/lib/track_registry")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local tracks = Registry.all()
local preps: { [string]: any } = {}
for _, t in ipairs(tracks) do
	preps[t.id] = TrackKit.prepare(t, 4)
end

-- 1. Séparation : deux pistes distinctes (hors aprons/run-outs et hors départ commun) restent à >= 100 studs d'axe à axe.
local MIN_SEP, START_FREE = 100, 150
local worst, worstPair = math.huge, ""
for i = 1, #tracks do
	for j = i + 1, #tracks do
		local a, b = preps[tracks[i].id], preps[tracks[j].id]
		for s = 0, a.length, 12 do
			if s > START_FREE and s < a.length then
				local p = TrackKit.pointAt(a, s)
				-- seulement la partie chronométrée de b (s de 0 à length)
				local bestD = math.huge
				for sb = 0, b.length, 12 do
					local q = TrackKit.pointAt(b, sb)
					local d = math.sqrt((p.x - q.x) ^ 2 + (p.z - q.z) ^ 2)
					if d < bestD then
						bestD = d
					end
				end
				-- les finales qui se rejoignent (plaine de base) sont exclues : on ignore les 60 derniers studs de a
				if s < a.length - 60 and bestD < worst then
					worst, worstPair = bestD, tracks[i].id .. "/" .. tracks[j].id
				end
			end
		end
	end
end
check(("pistes séparées d'au moins %d studs (min mesuré %.0f, %s)"):format(MIN_SEP, worst, worstPair), worst >= MIN_SEP)

local function areaAtEarly(x: number, z: number, y: number): string?
	for _, p in ipairs(World.plains) do
		if math.abs(x - p.cx) <= p.halfX + 1 and math.abs(z - p.cz) <= p.halfZ + 1 and math.abs(y - p.y) <= 1.5 then
			return p.id
		end
	end
	if VillageKit.outside(Village, x, z) == 0 and math.abs(y - Village.center.y) <= 1.5 then
		return "village"
	end
	return nil
end

-- 2. Plateaux : chaque départ/arrivée de piste verte proche d'un plateau est à l'altitude du plateau.
local function plainAt(x: number, z: number): any?
	for _, p in ipairs(World.plains) do
		if math.abs(x - p.cx) <= p.halfX and math.abs(z - p.cz) <= p.halfZ then
			return p
		end
	end
	return nil
end
local PLAINS_OF: { [string]: { string } } = {
	verte_ecureuils = { "prairie_sommet", "prairie_base" },
	verte_prairie = { "prairie_sommet", "prairie_base" },
	verte_sousbois = { "prairie_sommet", "prairie_base" },
	verte_petitpas = { "nursery_top", "nursery_base" },
	verte_veillee = { "veillee_top", "veillee_base" },
	bleue_meleze = { "melezes_sommet", "melezes_gare" },
	bleue_cime = { "melezes_sommet", "melezes_gare" },
	bleue_combe = { "melezes_sommet", "melezes_gare" },
	bleue_vallee = { "melezes_gare", "village" },
	snowpark_lepark = { "park_sommet", "park_base" },
}
for _, t in ipairs(tracks) do
	local want = PLAINS_OF[t.id]
	if want then
		local s0 = t.trace[t.start.pointIndex]
		check(t.id .. " : départ sur " .. want[1], areaAtEarly(s0.x, s0.z, s0.y) == want[1])
		local f = t.trace[t.finish.pointIndex]
		check(t.id .. " : arrivée sur " .. want[2], areaAtEarly(f.x, f.z, f.y) == want[2])
	end
end
-- La piste de retour : part de la plaine (à moins de 60 studs) et finit sur le plateau du village.
local retour = preps.verte_retour.track
local rs = retour.trace[retour.start.pointIndex]
local base = World.plains[2]
check("retour : départ à l'altitude de la plaine", math.abs(rs.y - base.y) < 0.5)
check("retour : départ proche de la plaine", math.abs(rs.z - (base.cz + base.halfZ)) < 60)
local rf = retour.trace[#retour.trace]
check("retour : arrive sur le plateau du village (y)", math.abs(rf.y - Village.center.y) <= 1.5)
check("retour : finit dans le village", VillageKit.outside(Village, rf.x, rf.z) == 0)
local rfin = retour.trace[retour.finish.pointIndex]
check("retour : ligne d'arrivée au bord du village", VillageKit.outside(Village, rfin.x, rfin.z) < 80)

-- 3. Remontées ouvertes : bornes sur les plateaux, couloir loin des pistes, fermées sinon.
local LIFT_AREAS: { [string]: { string } } = {
	teleski_ecureuils = { "prairie_base", "prairie_sommet" },
	tapis_petitpas = { "nursery_base", "nursery_top" },
	tapis_flocon = { "veillee_base", "veillee_top" },
	telecabine_village = { "village", "melezes_gare" },
	telesiege_melezes = { "melezes_gare", "melezes_sommet" },
	telesiege_park = { "park_base", "park_sommet" },
}
for _, l in ipairs(Lifts.list(false)) do
	local want = LIFT_AREAS[l.id]
	check(l.id .. (if want then " ouverte (secteur construit)" else " fermée (secteur non construit)"), (l.enabled == true) == (want ~= nil))
	if want then
		check(l.id .. " : bas sur " .. want[1], areaAtEarly(l.bottom.x, l.bottom.z, l.bottom.y) == want[1])
		check(l.id .. " : haut sur " .. want[2], areaAtEarly(l.top.x, l.top.z, l.top.y) == want[2])
		local P = LiftLogic.prepare(l)
		local minToTrack = math.huge
		for _, t in ipairs(tracks) do
			if t.id ~= "piste_test" then
				for u = 0.12, 0.88, 0.04 do
					local lp = LiftLogic.upPoint(P, P.length * u)
					local pr = TrackKit.project(preps[t.id], lp.x, lp.z)
					if pr.s > 10 and pr.s < preps[t.id].length - 10 then
						minToTrack = math.min(minToTrack, pr.dist)
					end
				end
			end
		end
		check(("%s : couloir hors des pistes (min %.0f > 34+8)"):format(l.id, minToTrack), minToTrack > 42)
	end
end
local ec = Lifts.get("teleski_ecureuils") :: any

-- 4. Champ composite : lanes des pistes intactes, continuité, plateaux plats, village plat.
local entries = {}
for _, t in ipairs(tracks) do
	if t.id ~= "piste_test" then
		table.insert(entries, WorldField.trackEntry(TrackKit, preps[t.id]))
	end
end
table.insert(entries, WorldField.villageEntry(VillageKit, Village))
for _, p in ipairs(World.plains) do
	table.insert(entries, WorldField.plainEntry(p))
end
for _, l in ipairs(Lifts.list(false)) do
	if l.enabled then
		table.insert(entries, WorldField.corridorEntry(l, World.corridor.halfWidth, LiftLogic.groundClearance(l, World.corridor.clearance)))
	end
end

for _, path in ipairs(World.paths) do
	table.insert(entries, WorldField.pathEntry(path))
end

local worstLane = 0
for _, t in ipairs(tracks) do
	if t.id ~= "piste_test" then
		local pp = preps[t.id]
		for s = 10, pp.length - 10, 25 do
			local w = TrackKit.worldPoint(pp, s, 0)
			local own = TrackKit.heightAt(pp, w.x, w.z)
			local h = WorldField.heightAt(entries, w.x, w.z) :: number
			if math.abs(h - own) > 0.05 then
				print(("  voie %s s=%d écart %.2f"):format(t.id, s, h - own))
			end
			worstLane = math.max(worstLane, math.abs(h - own))
		end
	end
end
check(("axe des pistes préservé par le champ composite (écart max %.2f)"):format(worstLane), worstLane < 0.05)

local h1 = WorldField.heightAt(entries, Village.center.x, Village.center.z) :: number
check("centre du village plat à 120", math.abs(h1 - 120) < 0.01)
local hp = WorldField.heightAt(entries, World.plains[2].cx - 100, World.plains[2].cz) :: number
check(("plaine de base plate à 135 (%.2f)"):format(hp), math.abs(hp - 135) < 1.5)
local hb = WorldField.heightAt(entries, ec.bottom.x, ec.bottom.z) :: number
check(("gare basse du téléski posée sur le sol (écart %.2f)"):format(math.abs(hb - ec.bottom.y)), math.abs(hb - ec.bottom.y) < 1.5)

-- Continuité : pas de marche > 6 studs entre deux points voisins (1 stud, les crêtes sont des murs ~60°) sur un maillage couvrant tout le massif.
local x0, x1, z0, z1 = WorldField.bounds(entries)
local maxStep, samples, stepAt = 0, 0, ""
for x = x0 + 2, x1 - 2, 12 do
	for z = z0 + 2, z1 - 2, 12 do
		local a = WorldField.heightAt(entries, x, z)
		local b = WorldField.heightAt(entries, x + 1, z)
		local c = WorldField.heightAt(entries, x, z + 1)
		-- Au-delà de 60 studs de la zone jouable d'une piste (derrière la crête, inatteignable), la médiane des virages serrés peut
		-- produire une marche (risque connu, docs/PLAN-STATION.md §9) : hors du périmètre de ce contrôle.
		local reachable = false
		for _, e in ipairs(entries) do
			if x >= e.minX and x <= e.maxX and z >= e.minZ and z <= e.maxZ then
				local _, _, over = e.eval(x, z)
				if over < 60 then
					reachable = true
					break
				end
			end
		end
		if a and b and c and reachable then
			samples += 1
			local st = math.max(math.abs(a - b), math.abs(a - c))
			if st > maxStep then
				maxStep = st
				stepAt = ("%.0f,%.0f"):format(x, z)
			end
		end
	end
end
check(("terrain continu (marche max %.2f studs par stud en %s, %d points)"):format(maxStep, stepAt, samples), samples > 1000 and maxStep < 6)

-- Accès : aucun point du plateau du village ne laisse le joueur tomber (hauteurs finies).
local finite = true
for _, e in ipairs(entries) do
	local h = if e.kind == "track" or e.kind == "corridor" then 0 else WorldField.heightAt(entries, (e.minX + e.maxX) / 2, (e.minZ + e.maxZ) / 2)
	if h == nil or h ~= h then
		finite = false
		print("  centre sans terrain : " .. e.id)
	end
end
check("hauteurs finies au centre de chaque emprise", finite)

-- 5. Connectivité à pied : du village (apparition) jusqu'au bas de chaque remontée ouverte, sans mur ni dénivelé impraticable.
local nodes: { [string]: string } = {}
local function find(a: string): string
	while nodes[a] ~= a do
		nodes[a] = nodes[nodes[a]]
		a = nodes[a]
	end
	return a
end
local function node(id: string)
	if nodes[id] == nil then
		nodes[id] = id
	end
end
local function union(a: string, b: string)
	node(a)
	node(b)
	nodes[find(a)] = find(b)
end
local function areaAt(x: number, z: number, y: number): string?
	for _, p in ipairs(World.plains) do
		if math.abs(x - p.cx) <= p.halfX + 1 and math.abs(z - p.cz) <= p.halfZ + 1 and math.abs(y - p.y) <= 1.5 then
			return p.id
		end
	end
	if VillageKit.outside(Village, x, z) == 0 and math.abs(y - Village.center.y) <= 1.5 then
		return "village"
	end
	return nil
end
local function maxSlope(points: { { x: number, y: number, z: number } }): number
	local worstSlope = 0
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		local run = math.sqrt((b.x - a.x) ^ 2 + (b.z - a.z) ^ 2)
		worstSlope = math.max(worstSlope, math.abs(b.y - a.y) / run)
	end
	return worstSlope
end
for _, path in ipairs(World.paths) do
	local a, b = path.points[1], path.points[#path.points]
	local na, nb = areaAt(a.x, a.z, a.y), areaAt(b.x, b.z, b.y)
	-- un sentier `open` peut aussi partir du damé d'une piste, à sa hauteur
	local function onPiste(p: any): boolean
		for id, prep in pairs(preps) do
			if id ~= "piste_test" and TrackKit.project(prep, p.x, p.z).dist <= prep.track.bounds.pisteHalfWidth and math.abs(TrackKit.heightAt(prep, p.x, p.z) - p.y) <= 1.5 then
				return true
			end
		end
		return false
	end
	check(path.id .. " : extrémités posées sur des plateaux (même altitude)", (na ~= nil or (path.open and onPiste(a))) and (nb ~= nil or (path.open and onPiste(b))))
	check(path.id .. " : pente praticable (<= 0,2)", maxSlope(path.points) <= 0.2)
	if na and nb then
		union(na, nb)
	end
	-- sol réel le long du sentier : à la hauteur de la ligne (±1,5), jamais bloqué par un mur
	local groundOk = true
	for i = 1, #path.points - 1 do
		local p, q = path.points[i], path.points[i + 1]
		for u = 0, 1, 0.1 do
			local x, y, z = p.x + (q.x - p.x) * u, p.y + (q.y - p.y) * u, p.z + (q.z - p.z) * u
			local h = WorldField.heightAt(entries, x, z) :: number
			if math.abs(h - y) > 1.5 then
				groundOk = false
				print(("  sol %s : x=%.0f z=%.0f ligne=%.1f terrain=%.1f"):format(path.id, x, z, y, h))
			end
		end
	end
	check(path.id .. " : sol du sentier à hauteur de la ligne", groundOk)
	-- le sentier ne traverse aucune piste (zone jouable +10 de marge), sauf s'il est `open` : damé intact et hors descente chronométrée,
	-- vérifié point par point dans tests/acces_pied.luau
	local crosses = false
	for _, t in ipairs(tracks) do
		if t.id ~= "piste_test" then
			for _, pt in ipairs(path.points) do
				if TrackKit.project(preps[t.id], pt.x, pt.z).dist < t.bounds.playableHalfWidth + path.halfWidth then
					crosses = true
				end
			end
		end
	end
	check(path.id .. " : ne traverse aucune piste", path.open or not crosses)
end
-- Graphe d'accès : marche (sentiers, retour praticable), ski (départ → arrivée des pistes), remontées (bas → haut).
-- Du village on atteint toutes les zones jouables ET chaque zone ramène au village (aucun cul-de-sac).
union("prairie_base", "village")
check("retour : pente praticable à pied (<= 0,2)", maxSlope(retour.trace) <= 0.2)
local edges: { [string]: { [string]: boolean } } = {}
local function edge(a: string, b: string)
	edges[a] = edges[a] or {}
	edges[a][b] = true
end
for _, path in ipairs(World.paths) do
	local a, b = path.points[1], path.points[#path.points]
	local na, nb = areaAt(a.x, a.z, a.y), areaAt(b.x, b.z, b.y)
	if na and nb then
		edge(na, nb)
		edge(nb, na)
	end
end
edge("prairie_base", "village") -- retour à pied (piste verte_retour, montée douce)
edge("village", "prairie_base")
for _, t in ipairs(tracks) do
	local want = PLAINS_OF[t.id]
	if want then
		edge(want[1], want[2]) -- ski
	end
end
edge("prairie_base", "village") -- verte_retour (ski)
for _, l in ipairs(Lifts.list(false)) do
	if l.enabled then
		local a, b = areaAt(l.bottom.x, l.bottom.z, l.bottom.y), areaAt(l.top.x, l.top.z, l.top.y)
		check(l.id .. " : gares sur des zones connues", a ~= nil and b ~= nil)
		if a and b then
			edge(a, b)
		end
	end
end
local function reach(from: string): { [string]: boolean }
	local seen: { [string]: boolean } = { [from] = true }
	local queue = { from }
	while #queue > 0 do
		local cur = table.remove(queue, 1) :: string
		for nxt in pairs(edges[cur] or {}) do
			if not seen[nxt] then
				seen[nxt] = true
				table.insert(queue, nxt)
			end
		end
	end
	return seen
end
local fromVillage = reach("village")
local areas: { string } = { "village" }
for _, p in ipairs(World.plains) do
	table.insert(areas, p.id)
end
for _, id in ipairs(areas) do
	-- zones utilisées : celles qui portent au moins une piste, un sentier ou une remontée
	if edges[id] ~= nil then
		check(id .. " : atteignable depuis le village", fromVillage[id] == true)
		check(id .. " : ramène au village (pas de cul-de-sac)", reach(id)["village"] == true)
	end
end
for _, l in ipairs(Lifts.list(false)) do
	if l.enabled then
		local a = areaAt(l.bottom.x, l.bottom.z, l.bottom.y)
		check(l.id .. " : gare basse atteignable depuis le village", a ~= nil and fromVillage[a] == true)
	end
end
-- Apparition (village) : sur le sol réel du plateau.
local spawnH = WorldField.heightAt(entries, Village.center.x + Village.spawn.dx, Village.center.z + Village.spawn.dz) :: number
check("apparition posée sur le sol du village", math.abs(spawnH - Village.center.y) < 0.5)

print(("world : %d OK, %d échec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
