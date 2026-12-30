-- Cohérence de Descent/ExplorationPois (serveur seul) (points d'intérêt, fichier généré par tools/gen_exploration.luau) avec le monde réel.
local H = require("./lib/harness")
local Exploration = require("../src/ServerScriptService/Descent/ExplorationPois")
local Locale = require("../src/ReplicatedStorage/Config/Locale")
local LocaleWorld = require("../src/ReplicatedStorage/Config/LocaleWorld")
local WorldField = require("../src/ReplicatedStorage/Shared/WorldField")
local Entries = require("../tools/lib/world_entries")
local Sites = require("../tools/lib/exploration_sites")

Locale.merge(LocaleWorld)
local entries = Entries.build()
local list = Exploration.List

H.test("un point par site déclaré, ids uniques, valeurs 0..1", function()
	H.eq(#list, #Sites)
	local seen = {}
	for i, p in ipairs(list) do
		H.ok(not seen[p.id], "id dupliqué " .. p.id)
		seen[p.id] = true
		H.eq(p.id, Sites[i].id)
		H.ok(p.value >= 0 and p.value <= 1, p.id .. " : value")
		H.ok((p.radius or Exploration.DefaultRadius) >= 10, p.id .. " : rayon")
	end
end)

H.test("chaque point est posé sur le sol (+3 studs) et dans une zone accessible à pied ou en glisse", function()
	for _, p in ipairs(list) do
		local h = WorldField.heightAt(entries, p.pos.X, p.pos.Z)
		H.ok(h ~= nil, p.id .. " : hors du monde")
		H.ok(math.abs((h :: number) + 3 - p.pos.Y) < 0.2, p.id .. " : altitude " .. p.pos.Y .. " vs sol " .. tostring(h))
		-- accessibilité : à l'intérieur de la zone jouable d'au moins une entrée (piste, plateau, village, sentier)
		local playable = false
		for _, e in ipairs(entries) do
			if p.pos.X >= e.minX and p.pos.X <= e.maxX and p.pos.Z >= e.minZ and p.pos.Z <= e.maxZ then
				local _, _, over = e.eval(p.pos.X, p.pos.Z)
				if over <= 0.01 then
					playable = true
				end
			end
		end
		H.ok(playable, p.id .. " : hors de toute zone jouable")
	end
end)

H.test("points distincts (rayons disjoints) : une seule découverte par passage", function()
	for i = 1, #list do
		for j = i + 1, #list do
			local a, b = list[i], list[j]
			local d = math.sqrt((a.pos.X - b.pos.X) ^ 2 + (a.pos.Z - b.pos.Z) ^ 2)
			H.ok(d > (a.radius or Exploration.DefaultRadius) + (b.radius or Exploration.DefaultRadius), a.id .. " / " .. b.id .. " : rayons qui se chevauchent")
		end
	end
end)

H.test("points hors de la ligne de descente : le centre de la piste ne découvre aucun point (rayon de découverte hors de l axe : anti-farm)", function()
	local Registry = require("../tools/lib/track_registry")
	local TrackKit = require("../src/ReplicatedStorage/Shared/TrackKit")
	for _, t in ipairs(Registry.all()) do
		if not t.devOnly then
			local prep = TrackKit.prepare(t, 4)
			for _, p in ipairs(list) do
				local pr = TrackKit.project(prep, p.pos.X, p.pos.Z)
				if pr.s > 20 and pr.s < prep.length - 20 then
					H.ok(pr.dist >= (p.radius or Exploration.DefaultRadius), p.id .. " trop près de l'axe de " .. t.id)
				end
			end
		end
	end
end)

H.test("textes en 6 langues", function()
	for _, p in ipairs(list) do
		local e = Locale.Strings[p.nameKey]
		H.ok(e ~= nil, "clé absente " .. p.nameKey)
		for _, lang in ipairs(Locale.Languages) do
			H.ok(type(e[lang]) == "string" and #e[lang] > 0, p.nameKey .. " " .. lang)
		end
	end
end)

H.test("chaque lieu à découvrir a quelque chose à voir : une scène connue, ou un décor déjà en place", function()
	local WorldLife = require("../src/ReplicatedStorage/Config/WorldLife")
	local Pois = require("../src/ServerScriptService/Descent/ExplorationPois")
	local kinds = { deck = true, camp = true, cabin = true, summit = true, rest = true, sign = true }
	local dressed = { arene_neige = true, refuge_sommet = true } -- arène de bataille, refuge d'altitude
	local ids = {}
	for _, p in ipairs(Pois.List) do
		ids[p.id] = true
		local def = WorldLife.PoiScenes[p.id]
		H.ok(dressed[p.id] or (def and kinds[def.scene]), p.id .. " : rien à voir")
	end
	for id in pairs(WorldLife.PoiScenes) do
		H.ok(ids[id], id .. " : scène sans lieu")
	end
end)
H.finish("exploration")
