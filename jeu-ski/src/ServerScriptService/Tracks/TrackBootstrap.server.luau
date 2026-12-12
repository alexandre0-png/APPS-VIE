--!strict
-- Charge au démarrage les pistes marquées loadAtStart. Les pistes devOnly ne sont chargées qu'en Studio ou si l'attribut
-- Workspace:SetAttribute("DevTracks", true) est posé (jamais en build joueur).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Tracks = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Tracks")) :: any
local TrackBuilder = require(script.Parent:WaitForChild("TrackBuilder")) :: any

local allowDev = RunService:IsStudio() or Workspace:GetAttribute("DevTracks") == true
for _, def in ipairs(Tracks.list(allowDev)) do
	if def.loadAtStart then
		local ok, err = pcall(TrackBuilder.build, def.id)
		if not ok then
			warn(("[Tracks] échec de construction de %s : %s"):format(def.id, tostring(err)))
		end
	end
end
