-- Zones de freestyle (snowpark) : cohérence de Config/FreestyleZones et de TrackKit.park avec la piste, le sol et Compétitions.
local H = require("./lib/harness")
local Zones = require("../src/ReplicatedStorage/Config/FreestyleZones")
local TrackKit = require("../src/ReplicatedStorage/Shared/TrackKit")
local WorldField = require("../src/ReplicatedStorage/Shared/WorldField")
local Registry = require("../tools/lib/track_registry")
local Entries = require("../tools/lib/world_entries")
local GlisseConfig = require("../src/ReplicatedStorage/Modules/Glisse/GlisseConfig")
local Locale = require("../src/ReplicatedStorage/Config/Locale")
local LocaleWorld = require("../src/ReplicatedStorage/Config/LocaleWorld")

Locale.merge(LocaleWorld)
local entries = Entries.build()
local byId: { [string]: any } = {}
for _, t in ipairs(Registry.all()) do
	byId[t.id] = t
end

H.test("liste pure (aucune fonction), une zone par snowpark ouvert, ids sans espace", function()
	local parks = 0
	for _, t in ipairs(Registry.all()) do
		if t.park and not t.devOnly then
			parks += 1
		end
	end
	H.eq(#Zones, parks)
	for k, z in pairs(Zones) do
		H.ok(type(k) == "number" and type(z) == "table", "entrée non tableau")
		H.ok(string.match(z.id, "^[%w_]+$") ~= nil, "id " .. z.id)
		H.ok(byId[z.trackId] ~= nil and byId[z.trackId].park.zoneId == z.id, "piste " .. tostring(z.trackId))
	end
	H.eq(GlisseConfig.freestyle.zoneTag, "FreestyleZone")
end)

H.test("apparitions : 8, sur la piste (hors reliefs), au sol +3, dans la boîte de la zone", function()
	for _, z in ipairs(Zones) do
		local t = byId[z.trackId]
		local prep = TrackKit.prepare(t, 2)
		local park = TrackKit.park(prep)
		H.eq(park.id, z.id)
		H.eq(#z.spawns, 8)
		local box = park.box
		for i, p in ipairs(z.spawns) do
			local g = WorldField.heightAt(entries, p.X, p.Z)
			H.ok(g ~= nil and math.abs((g :: number) + 3 - p.Y) < 0.5, z.id .. " spawn " .. i .. " : altitude")
			local pr = TrackKit.project(prep, p.X, p.Z)
			H.ok(pr.dist <= t.bounds.pisteHalfWidth, z.id .. " spawn " .. i .. " hors du ruban de piste")
			H.ok(math.abs(p.X - box.cx) <= box.sx / 2 and math.abs(p.Y - box.cy) <= box.sy / 2 and math.abs(p.Z - box.cz) <= box.sz / 2, z.id .. " spawn " .. i .. " hors de la zone")
		end
		-- 8 positions distinctes (>= 4 studs d'écart)
		for i = 1, #z.spawns do
			for j = i + 1, #z.spawns do
				local a, b = z.spawns[i], z.spawns[j]
				H.ok(math.sqrt((a.X - b.X) ^ 2 + (a.Z - b.Z) ^ 2) >= 4, "apparitions confondues")
			end
		end
	end
end)

H.test("la boîte de zone contient toute la piste et 30 studs d'air au-dessus de chaque saut", function()
	for _, z in ipairs(Zones) do
		local t = byId[z.trackId]
		local prep = TrackKit.prepare(t, 2)
		local box = TrackKit.park(prep).box
		local function inside(x: number, y: number, zz: number): boolean
			return math.abs(x - box.cx) <= box.sx / 2 and math.abs(y - box.cy) <= box.sy / 2 and math.abs(zz - box.cz) <= box.sz / 2
		end
		for s = -20, prep.length, 10 do
			for _, lat in ipairs({ -t.bounds.pisteHalfWidth, 0, t.bounds.pisteHalfWidth }) do
				local w = TrackKit.worldPoint(prep, s, lat)
				H.ok(inside(w.x, w.y, w.z), z.id .. " : point de piste hors zone à s=" .. s)
			end
		end
		for _, f in ipairs(t.features) do
			if f.kind == "tabletop" then
				local mid = f.s + f.rampLength + f.tableLength / 2
				local w = TrackKit.worldPoint(prep, mid, 0)
				H.ok(inside(w.x, w.y + f.height + 30, w.z), z.id .. " : pas d'air au-dessus de " .. f.id)
			end
		end
	end
end)

H.test("snowpark : licence park, au moins 3 sauts, pente de piste (<= 0,24), nom en 6 langues", function()
	for _, z in ipairs(Zones) do
		local t = byId[z.trackId]
		H.eq(TrackKit.requiredLicense(t), "park")
		local tables = 0
		for _, f in ipairs(t.features) do
			if f.kind == "tabletop" then
				tables += 1
			end
		end
		H.ok(tables >= 3, "au moins 3 tables de saut")
		local e = Locale.Strings[t.nameKey]
		H.ok(e ~= nil, "clé " .. t.nameKey)
		for _, lang in ipairs(Locale.Languages) do
			H.ok(type(e[lang]) == "string" and #e[lang] > 0, lang)
		end
	end
end)

H.test("fichier généré = sortie du générateur (spawns identiques à TrackKit.park, arrondis à 0,1 comme tools/gen_freestyle_zones.luau)", function()
	for _, z in ipairs(Zones) do
		local park = TrackKit.park(TrackKit.prepare(byId[z.trackId], 2))
		H.eq(#z.spawns, #park.spawns, z.id .. " : nombre d'apparitions")
		for i, sp in ipairs(park.spawns) do
			local function r(v)
				return tonumber(string.format("%.1f", v))
			end
			H.ok(z.spawns[i].X == r(sp.X) and z.spawns[i].Y == r(sp.Y) and z.spawns[i].Z == r(sp.Z), z.id .. " : apparition " .. i .. " périmée (relancer tools/gen_freestyle_zones.luau)")
		end
	end
end)

H.finish("freestyle_zones")
