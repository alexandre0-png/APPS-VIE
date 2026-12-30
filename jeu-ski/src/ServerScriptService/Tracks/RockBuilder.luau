--!strict
-- RockBuilder : pose les rochers d'une piste (Shared/RockPlan). Le repère est solide et reste en place sous le modèle Blender (DecorSwap) ; il
-- suit la pente et s'enfonce dans la neige.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local RockPlan = require(Shared:WaitForChild("RockPlan")) :: any
local TrackKit = require(Shared:WaitForChild("TrackKit")) :: any

local RockBuilder = {}

-- Pose un rocher en (x, z) : solide, dans le sens de la pente, base sous la neige. `heightAt` : hauteur du terrain.
function RockBuilder.place(parent: Instance, name: string, modelName: string, x: number, z: number, yaw: number, heightAt: (number, number) -> number): Part
	local E = 5 -- demi-base de mesure de la pente : plus large que les irrégularités de la neige
	local gx = (heightAt(x + E, z) - heightAt(x - E, z)) / (2 * E)
	local gz = (heightAt(x, z + E) - heightAt(x, z - E)) / (2 * E)
	local up = Vector3.new(-gx, 1, -gz).Unit
	local right = up:Cross(Vector3.zAxis).Unit
	local size = RockPlan.MODELS[modelName]
	local height = size[2] * 0.85
	local foot = Vector3.new(x, heightAt(x, z), z) - up * (size[2] * RockPlan.SINK)
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanTouch = false
	part.Size = Vector3.new(size[1] * RockPlan.SOLID, height, size[3] * RockPlan.SOLID)
	part.CFrame = CFrame.fromMatrix(foot + up * (height / 2), right, up) * CFrame.Angles(0, math.rad(yaw), 0)
	part.Color = Color3.fromRGB(112, 110, 108)
	part.Material = Enum.Material.Rock
	part:SetAttribute("ModelName", modelName)
	CollectionService:AddTag(part, "DecorPlaceholder")
	part.Parent = parent
	return part
end

function RockBuilder.build(prep: any, root: Instance): number
	local rocks = RockPlan.plan(prep.track)
	if #rocks == 0 then
		return 0
	end
	local group = Instance.new("Folder")
	group.Name = "Rocks"
	local function heightAt(x: number, z: number): number
		return (TrackKit.heightAt(prep, x, z))
	end
	for i, r in ipairs(rocks) do
		local w = TrackKit.worldPoint(prep, r.s, r.lateral)
		RockBuilder.place(group, "Rock_" .. i, r.model, w.x, w.z, r.yaw, heightAt)
	end
	group.Parent = root
	return #rocks
end

return RockBuilder
