--!strict
-- RockBuilder : pose les rochers d'une piste (Shared/RockPlan). Le repère est solide et reste en place sous le modèle Blender (DecorSwap) ; il
-- suit la pente et s'enfonce dans la neige.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local RockPlan = require(Shared:WaitForChild("RockPlan")) :: any
local TrackKit = require(Shared:WaitForChild("TrackKit")) :: any

local RockBuilder = {}

function RockBuilder.build(prep: any, root: Instance): number
	local rocks = RockPlan.plan(prep.track)
	if #rocks == 0 then
		return 0
	end
	local group = Instance.new("Folder")
	group.Name = "Rocks"
	for i, r in ipairs(rocks) do
		local w = TrackKit.worldPoint(prep, r.s, r.lateral)
		local E = 5 -- demi-base de mesure de la pente : plus large que les irrégularités de la neige
		local gx = (TrackKit.heightAt(prep, w.x + E, w.z) - TrackKit.heightAt(prep, w.x - E, w.z)) / (2 * E)
		local gz = (TrackKit.heightAt(prep, w.x, w.z + E) - TrackKit.heightAt(prep, w.x, w.z - E)) / (2 * E)
		local up = Vector3.new(-gx, 1, -gz).Unit
		local right = up:Cross(Vector3.zAxis).Unit
		local size = RockPlan.MODELS[r.model]
		local height = size[2] * 0.85
		local foot = Vector3.new(w.x, (TrackKit.heightAt(prep, w.x, w.z)), w.z) - up * (size[2] * RockPlan.SINK)
		local part = Instance.new("Part")
		part.Name = "Rock_" .. i
		part.Anchored = true
		part.CanTouch = false
		part.Size = Vector3.new(size[1] * RockPlan.SOLID, height, size[3] * RockPlan.SOLID)
		part.CFrame = CFrame.fromMatrix(foot + up * (height / 2), right, up) * CFrame.Angles(0, math.rad(r.yaw), 0)
		part.Color = Color3.fromRGB(112, 110, 108)
		part.Material = Enum.Material.Rock
		part:SetAttribute("ModelName", r.model)
		CollectionService:AddTag(part, "DecorPlaceholder")
		part.Parent = group
	end
	group.Parent = root
	return #rocks
end

return RockBuilder
