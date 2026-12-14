--!strict
-- Registre des pistes (Config/Tracks). Une définition par fichier ; valider avec TrackKit.validate (tests/tracks.luau).
local Tracks = {
	piste_test = require(script.PisteTest),
}

-- Pistes exposables : les pistes `devOnly` sont exclues quand `includeDev` est faux (build joueur).
function Tracks.list(includeDev: boolean): { any }
	local out = {}
	for key, def in pairs(Tracks) do
		if type(def) == "table" and def.id == key then
			if includeDev or not def.devOnly then
				table.insert(out, def)
			end
		end
	end
	table.sort(out, function(a, b)
		return a.id < b.id
	end)
	return out
end

function Tracks.get(id: string): any?
	local def = (Tracks :: any)[id]
	if type(def) == "table" and def.id == id then
		return def
	end
	return nil
end

return Tracks
