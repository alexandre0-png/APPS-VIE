--!strict
-- ParkBuilder : zone de freestyle d'un snowpark (part taguée `GlisseConfig.freestyle.zoneTag`, nommée comme `track.park.zoneId`)
-- et décor de remplacement des modules (fanions aux sauts). Les modules de saut/bosse viennent des `features` de la piste (terrain).
-- Zone = volume AABB invisible, aucune collision ; le score est mesuré par le serveur (Glisse/FreestyleService). NON TESTÉ DANS STUDIO.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TrackKit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("TrackKit")) :: any
local GlisseConfig = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("Glisse"):WaitForChild("GlisseConfig")) :: any

local ParkBuilder = {}

function ParkBuilder.build(prep: any, root: Folder)
	local park = TrackKit.park(prep)
	local b = park.box
	local zone = Instance.new("Part")
	zone.Name = park.id -- Glisse reporte ce nom dans le contenu de la récompense (« snowpark:<nom> ») ; Compétitions : Freestyle.Zones[i].id
	zone.Anchored = true
	zone.CanCollide = false
	zone.CanQuery = false
	zone.CanTouch = false
	zone.CastShadow = false
	zone.Transparency = 1
	zone.Size = Vector3.new(b.sx, b.sy, b.sz)
	zone.CFrame = CFrame.new(b.cx, b.cy, b.cz)
	zone:SetAttribute("TrackId", prep.track.id)
	CollectionService:AddTag(zone, GlisseConfig.freestyle.zoneTag)
	zone.Parent = root

	-- Fanions de remplacement à l'entrée de chaque saut (repère visuel de la ligne).
	local flags = Instance.new("Model")
	flags.Name = "ParkFlags"
	flags.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	for _, f in ipairs(prep.track.features) do
		if f.kind == "tabletop" then
			for _, side in ipairs({ -1, 1 }) do
				local w = TrackKit.worldPoint(prep, f.s - 4, side * (prep.track.bounds.pisteHalfWidth - 1))
				local gy = TrackKit.heightAt(prep, w.x, w.z)
				local pole = Instance.new("Part")
				pole.Name = "Flag_" .. f.id
				pole.Anchored = true
				pole.CanCollide = false
				pole.CanQuery = false
				pole.CanTouch = false
				pole.Size = Vector3.new(0.4, 8, 0.4)
				pole.CFrame = CFrame.new(w.x, gy + 4, w.z)
				pole.Color = Color3.fromRGB(40, 200, 190)
				pole.Material = Enum.Material.SmoothPlastic
				pole.Parent = flags
			end
		end
	end
	flags.Parent = root
end

return ParkBuilder
