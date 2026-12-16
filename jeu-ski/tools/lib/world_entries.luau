-- Entrées du champ composite (pistes ouvertes, village, plateaux, sentiers, couloirs de remontée ouverts) pour les outils et tests Lune.
local TrackKit = require("../../src/ReplicatedStorage/Shared/TrackKit")
local VillageKit = require("../../src/ReplicatedStorage/Shared/VillageKit")
local WorldField = require("../../src/ReplicatedStorage/Shared/WorldField")
local LiftLogic = require("../../src/ReplicatedStorage/Shared/LiftLogic")
local Village = require("../../src/ReplicatedStorage/Config/Village")
local World = require("../../src/ReplicatedStorage/Config/World")
local Lifts = require("../../src/ReplicatedStorage/Config/Lifts")
local Registry = require("./track_registry")

local M = {}
function M.build(): { any }
	local entries = {}
	for _, t in ipairs(Registry.all()) do
		if not t.devOnly then
			table.insert(entries, WorldField.trackEntry(TrackKit, TrackKit.prepare(t, 4)))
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
	return entries
end
return M
