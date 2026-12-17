--!strict
-- Registre des pistes (Config/Tracks). Une définition par fichier ; valider avec TrackKit.validate (tests/tracks.luau).
-- Chaque piste reçoit une section `race` DÉRIVÉE de sa géométrie (TrackKit.race) pour Compétitions : { start, checkpoints, finish, gates?, laps, parTime }.
local TrackKit = require(script.Parent.Parent:WaitForChild("Shared"):WaitForChild("TrackKit")) :: any

local defs: { any } = {
	require(script.PisteTest),
	require(script.VerteEcureuils),
	require(script.VertePrairie),
	require(script.VerteSousBois),
	require(script.VerteRetour),
	require(script.VertePetitPas),
	require(script.VerteVeillee),
	require(script.BleueMeleze),
	require(script.BleueCime),
	require(script.BleueCombe),
	require(script.BleueVallee),
	require(script.RougePanorama),
	require(script.NoireCouloir),
	require(script.RougeChamois),
	require(script.NoireBosses),
	require(script.RougeLac),
	require(script.FreerideCombe),
	require(script.FreerideMarmottes),
	require(script.SnowparkLePark),
}

local Tracks: any = {}
local byId: { [string]: any } = {}
local List: { any } = {}
for _, def in ipairs(defs) do
	byId[def.id] = def
	if def.race == nil then
		def.race = TrackKit.race(TrackKit.prepare(def, 4))
	end
	table.insert(List, def)
end
table.sort(List, function(a, b)
	return a.id < b.id
end)

Tracks.List = List -- toutes les pistes (dev comprises) ; filtrer sur `devOnly` côté appelant ou utiliser Tracks.list

-- Pistes exposables : les pistes `devOnly` sont exclues quand `includeDev` est faux (build joueur).
function Tracks.list(includeDev: boolean): { any }
	local out = {}
	for _, def in ipairs(List) do
		if includeDev or not def.devOnly then
			table.insert(out, def)
		end
	end
	return out
end

function Tracks.get(id: string): any?
	return byId[id]
end

return Tracks
