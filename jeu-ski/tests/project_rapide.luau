--!nocheck
-- La projection accélérée (paquets de segments) rend EXACTEMENT le résultat du parcours complet, sur toutes les pistes, près et loin de l'axe.
local H = require("./lib/harness")
local TrackKit = require("../src/ReplicatedStorage/Shared/TrackKit")
local Tracks = require("../tools/lib/track_registry")

H.test("projection accélérée = parcours complet", function()
	local n = 0
	for _, def in ipairs(Tracks.all()) do
		for _, step in { 2, 4 } do
			local prep = TrackKit.prepare(def, step)
			local full = table.clone(prep)
			full.blocks = nil
			for i = 1, 400 do
				local sm = prep.samples[1 + (i * 37) % #prep.samples]
				local r = (i % 20) * (i % 20)
				local x, z = sm.x + math.sin(i * 1.7) * r, sm.z + math.cos(i * 2.3) * r
				local a, b = TrackKit.project(prep, x, z), TrackKit.project(full, x, z)
				for k, v in b do
					H.ok(a[k] == v, ("%s : %s %s ~= %s"):format(def.id, k, tostring(a[k]), tostring(v)))
				end
				n += 1
			end
		end
	end
	H.ok(n > 5000, tostring(n))
end)

H.finish("project_rapide")
