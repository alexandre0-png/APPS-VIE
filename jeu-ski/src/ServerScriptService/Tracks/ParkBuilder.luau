--!strict
-- ParkBuilder : zone de freestyle d'un snowpark (part taguée `GlisseConfig.freestyle.zoneTag`, nommée comme `track.park.zoneId`)
-- et décor de remplacement des modules (fanions aux sauts). Les modules de saut/bosse viennent des `features` de la piste (terrain).
-- Zone = volume AABB invisible, aucune collision ; le score est mesuré par le serveur (Glisse/FreestyleService). NON TESTÉ DANS STUDIO.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TrackKit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("TrackKit")) :: any
local ParkPlan = require(script.Parent:WaitForChild("ParkPlan")) :: any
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

	-- Rails et boîtes de grind : pièces ancrées taguées GrindRail (attribut Kind), à plat sur la pente, dessus à `topHeight` de la neige.
	-- Le serveur Glisse mesure les pieds sur la ligne ; ici seulement la géométrie. Neige poussée aux extrémités (monticules).
	local grind = Instance.new("Model")
	grind.Name = "GrindFeatures"
	grind.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	for _, g in ipairs(ParkPlan.pieces(prep.track)) do
		local a = TrackKit.worldPoint(prep, g.s - g.length / 2, g.lateral)
		local c = TrackKit.worldPoint(prep, g.s, g.lateral)
		local z = TrackKit.worldPoint(prep, g.s + g.length / 2, g.lateral)
		local ya, yc, yz = TrackKit.heightAt(prep, a.x, a.z), TrackKit.heightAt(prep, c.x, c.z), TrackKit.heightAt(prep, z.x, z.z)
		-- ligne droite entre les deux extrémités ; le centre est relevé pour que le dessus reste à topHeight au point le plus haut du sol
		local base = math.max(ya, yc, yz)
		local thick = if g.kind == "box" then g.topHeight else 0.5
		local from = Vector3.new(a.x, ya + g.topHeight, a.z)
		local to = Vector3.new(z.x, yz + g.topHeight, z.z)
		local mid = (from + to) / 2
		local part = Instance.new("Part")
		part.Name = g.id
		part.Anchored = true
		part.CanCollide = true
		part.CanTouch = true
		part.CastShadow = true
		part.Size = Vector3.new(g.width, thick, (to - from).Magnitude)
		part.CFrame = CFrame.lookAt(mid - Vector3.new(0, thick / 2, 0), to - Vector3.new(0, thick / 2, 0))
		part.Color = if g.kind == "rail" then Color3.fromRGB(150, 156, 166) else Color3.fromRGB(230, 120, 40)
		part.Material = if g.kind == "rail" then Enum.Material.Metal else Enum.Material.SmoothPlastic
		part:SetAttribute("Kind", g.kind)
		part:SetAttribute("TrackId", prep.track.id)
		part:SetAttribute("BaseHeight", base)
		CollectionService:AddTag(part, "GrindRail")
		part.Parent = grind
		-- supports de rail et monticules de neige aux deux extrémités
		for _, e in ipairs({ { a, ya }, { z, yz } }) do
			local p = e[1]
			local gy = e[2]
			if g.kind == "rail" then
				local post = Instance.new("Part")
				post.Name = g.id .. "_post"
				post.Anchored = true
				post.CanCollide = false
				post.CanQuery = false
				post.CanTouch = false
				post.Size = Vector3.new(0.4, g.topHeight, 0.4)
				post.CFrame = CFrame.new(p.x, gy + g.topHeight / 2 - 0.25, p.z)
				post.Color = Color3.fromRGB(90, 94, 102)
				post.Material = Enum.Material.Metal
				post.Parent = grind
			end
			local mound = Instance.new("Part")
			mound.Name = g.id .. "_snow"
			mound.Anchored = true
			mound.CanCollide = false
			mound.CanQuery = false
			mound.CanTouch = false
			mound.Shape = Enum.PartType.Ball
			mound.Size = Vector3.new(3.4, 1.4, 3.4)
			mound.CFrame = CFrame.new(p.x, gy + 0.2, p.z)
			mound.Color = Color3.fromRGB(240, 245, 250)
			mound.Material = Enum.Material.Snow
			mound.Parent = grind
		end
	end
	grind.Parent = root
end

return ParkBuilder
