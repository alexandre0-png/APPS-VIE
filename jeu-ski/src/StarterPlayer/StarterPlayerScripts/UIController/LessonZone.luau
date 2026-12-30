-- UIController/LessonZone : le joueur est-il sur une piste, entre le départ et l'arrivée ? Les leçons « Tourner » et « Freiner » ne se
-- valident que là : sur le plat du départ, un simple ajustement de cap les faisait disparaître avant d'être lues.
-- Une piste n'est préparée (TrackKit.prepare) que si le joueur entre dans sa boîte : un débutant n'en prépare qu'une ou deux.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TrackKit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("TrackKit")) :: any
local TracksConfig = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Tracks"))

local LessonZone = {}

local entries: { any }? = nil

local function boxes(): { any }
	local out = {}
	for _, def in TracksConfig.list(workspace:GetAttribute("DevTracks") == true) do
		local box = { math.huge, -math.huge, math.huge, -math.huge }
		for _, p in def.trace do
			box[1], box[2] = math.min(box[1], p.x), math.max(box[2], p.x)
			box[3], box[4] = math.min(box[3], p.z), math.max(box[4], p.z)
		end
		local m = def.bounds.playableHalfWidth
		table.insert(out, { def = def, box = { box[1] - m, box[2] + m, box[3] - m, box[4] + m } })
	end
	return out
end

function LessonZone.onPiste(): boolean
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return false
	end
	entries = entries or boxes()
	local x, z = root.Position.X, root.Position.Z
	for _, e in entries :: { any } do
		if x >= e.box[1] and x <= e.box[2] and z >= e.box[3] and z <= e.box[4] then
			if e.prep == nil then
				local ok, prep = pcall(TrackKit.prepare, e.def)
				e.prep = if ok then prep else false
			end
			if e.prep then
				local pr = TrackKit.project(e.prep, x, z)
				if pr.s >= 0 and pr.s <= e.prep.length and math.abs(pr.lateral) <= e.def.bounds.playableHalfWidth then
					return true
				end
			end
		end
	end
	return false
end

return LessonZone
