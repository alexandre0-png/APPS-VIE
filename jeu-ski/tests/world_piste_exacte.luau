-- Contrat de Shared/WorldField : « une piste reste exacte sur toute sa zone jouable ». Vérifié avec les entrées DANS L'ORDRE DU JEU
-- (Config/Tracks trie les pistes par identifiant ; MountainBuilder.entries suit cet ordre), et dans l'ordre inverse : le talus d'une
-- piste voisine ne doit jamais recouvrir la surface damée d'une autre, quel que soit l'ordre des entrées.
local H = require("./lib/harness")
local WorldField = require("../src/ReplicatedStorage/Shared/WorldField")
local TrackKit = require("../src/ReplicatedStorage/Shared/TrackKit")
local VillageKit = require("../src/ReplicatedStorage/Shared/VillageKit")
local LiftLogic = require("../src/ReplicatedStorage/Shared/LiftLogic")
local Village = require("../src/ReplicatedStorage/Config/Village")
local World = require("../src/ReplicatedStorage/Config/World")
local Lifts = require("../src/ReplicatedStorage/Config/Lifts")
local Registry = require("../tools/lib/track_registry")

local function openTracks(descending: boolean)
	local defs = {}
	for _, t in Registry.all() do
		if not t.devOnly and t.loadAtStart then
			table.insert(defs, t)
		end
	end
	table.sort(defs, function(a, b)
		if descending then
			return a.id > b.id
		end
		return a.id < b.id
	end)
	return defs
end

-- Mêmes entrées que MountainBuilder.entries(false) : pistes, village, plateaux, couloirs des remontées ouvertes, sentiers.
local function entriesFor(defs)
	local entries = {}
	for _, t in defs do
		table.insert(entries, WorldField.trackEntry(TrackKit, TrackKit.prepare(t, 4)))
	end
	table.insert(entries, WorldField.villageEntry(VillageKit, Village))
	for _, p in World.plains do
		table.insert(entries, WorldField.plainEntry(p))
	end
	for _, l in Lifts.list(false) do
		if l.enabled then
			table.insert(entries, WorldField.corridorEntry(l, World.corridor.halfWidth, LiftLogic.groundClearance(l, World.corridor.clearance)))
		end
	end
	for _, path in World.paths do
		table.insert(entries, WorldField.pathEntry(path))
	end
	return entries
end

-- Écarts > 2 studs entre le monde et la piste, sur les trois quarts de la largeur damée (5 points en travers, tous les 2 studs d'axe).
local function gaps(defs)
	local entries = entriesFor(defs)
	local out = {}
	for _, def in defs do
		local prep = TrackKit.prepare(def, 4)
		local n, worst, ws = 0, 0, 0
		for s = 0, prep.length, 2 do
			local p = TrackKit.pointAt(prep, s)
			local len = math.sqrt(p.tx * p.tx + p.tz * p.tz)
			local nx, nz = -p.tz / len, p.tx / len
			for _, f in { -0.75, -0.4, 0, 0.4, 0.75 } do
				local lat = f * def.bounds.pisteHalfWidth
				local x, z = p.x + nx * lat, p.z + nz * lat
				local d = (WorldField.heightAt(entries, x, z) or -999) - TrackKit.heightAt(prep, x, z)
				if math.abs(d) > 2 then
					n += 1
				end
				if math.abs(d) > math.abs(worst) then
					worst, ws = d, s
				end
			end
		end
		if n > 0 then
			table.insert(out, ("%s : %d points, écart max %+.1f studs à s=%d"):format(def.id, n, worst, ws))
		end
	end
	return out
end

H.test("ordre du jeu (pistes triées par identifiant) : aucune piste recouverte par le talus d'une voisine", function()
	local bad = gaps(openTracks(false))
	H.eq(#bad, 0, table.concat(bad, " | "))
end)

H.test("ordre inverse : même résultat (le terrain ne dépend pas de l'ordre des pistes)", function()
	local bad = gaps(openTracks(true))
	H.eq(#bad, 0, table.concat(bad, " | "))
end)

H.test("tapis et téléskis : le passager n'est jamais enterré par le talus d'une piste ou d'un sentier voisin", function()
	local entries = entriesFor(openTracks(false))
	for _, l in Lifts.list(false) do
		if l.enabled and LiftLogic.groundClearance(l, World.corridor.clearance) < 1 then
			local P = LiftLogic.prepare(l)
			for a = 0, P.length, 2 do
				local pt = LiftLogic.upPoint(P, a)
				local h = WorldField.heightAt(entries, pt.x, pt.z) or -math.huge
				H.ok(pt.y - h > -0.5, ("%s à %d studs : pieds %.1f studs sous la neige"):format(l.id, a, h - pt.y))
			end
		end
	end
end)

H.finish("world_piste_exacte")
