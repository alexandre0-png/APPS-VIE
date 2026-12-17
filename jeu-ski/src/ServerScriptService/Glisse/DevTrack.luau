--!strict
-- DevTrack : piste d'ESSAI de la glisse (banc de réglage, pas le décor). Générée seulement si le dossier
-- Workspace.Tracks est absent ou vide et si GlisseConfig.devTrack.enabled. Une zone par type de neige (attribut « SnowType »), un tremplin,
-- des bosses réelles, une remontée, des barrières latérales (collisions), des obstacles, des portes de chrono.
-- La session Montagne remplacera ceci par la vraie piste (mêmes conventions : attribut SnowType, portes
-- ChronoStart / ChronoFinish, point GlisseStart).

local Workspace = game:GetService("Workspace")

local DevTrack = {}

local TINT = {
	damee = Color3.fromRGB(245, 248, 252),
	poudreuse = Color3.fromRGB(235, 242, 255),
	glacee = Color3.fromRGB(190, 220, 240),
	profonde = Color3.fromRGB(225, 235, 250),
	bosselee = Color3.fromRGB(240, 240, 235),
	fraiche = Color3.fromRGB(250, 252, 255),
	artificielle = Color3.fromRGB(230, 236, 240),
}

local function part(props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		(p :: any)[k] = v
	end
	return p
end

local function gate(name: string, cf: CFrame, width: number, height: number, color: Color3, parent: Instance)
	local g = part({
		Name = name,
		Size = Vector3.new(width, height, 0.4),
		CFrame = cf,
		Color = color,
		Transparency = 0.85,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Material = Enum.Material.Neon,
	})
	g.Parent = parent
	for _, side in { -1, 1 } do
		local pole = part({
			Name = name .. "_Poteau",
			Size = Vector3.new(0.6, height, 0.6),
			CFrame = cf * CFrame.new(side * width / 2, 0, 0),
			Color = color,
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			CanQuery = false,
		})
		pole.Parent = parent
	end
end

function DevTrack.build(cfg: any): Model?
	local dt = cfg.devTrack
	local tracks = Workspace:FindFirstChild(cfg.tracks.folder)
	if not dt.enabled or (tracks and #tracks:GetChildren() > 0) then
		return nil
	end
	if not tracks then
		local f = Instance.new("Folder")
		f.Name = cfg.tracks.folder
		f.Parent = Workspace
		tracks = f
	end
	local model = Instance.new("Model")
	model.Name = "DevTrack"
	local width = dt.width
	local thick = 4
	local p = Vector3.new(dt.origin[1], dt.origin[2], dt.origin[3])

	-- Aire de départ plate
	local pad = part({
		Name = "AireDepart",
		Size = Vector3.new(width, thick, 40),
		CFrame = CFrame.new(p + Vector3.new(0, -thick / 2, 20)),
		Material = Enum.Material.Snow,
		Color = TINT.damee,
	})
	pad:SetAttribute("SnowType", "damee")
	pad.Parent = model
	local start = part({
		Name = cfg.tracks.devStartName,
		Size = Vector3.new(4, 1, 4),
		CFrame = CFrame.new(p + Vector3.new(0, 0.5, 25)),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
	})
	start.Parent = model
	local spawn = Instance.new("SpawnLocation")
	spawn.Anchored = true
	spawn.Size = Vector3.new(8, 1, 8)
	spawn.CFrame = CFrame.new(p + Vector3.new(0, 0.5, 30))
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Transparency = 0.5
	spawn.Parent = model

	gate(cfg.tracks.devGateNames.start, CFrame.lookAt(p + Vector3.new(0, 8, -4), p + Vector3.new(0, 8, -5)), width, 16, Color3.fromRGB(40, 200, 80), model)

	local dist = 0
	local kickDone = false
	for i, seg in dt.segments do
		local L, deg, snow = seg[1], seg[2], seg[3]
		local a = math.rad(deg)
		local drop = L * math.tan(a)
		local slopeLen = L / math.cos(a)
		local rot = CFrame.Angles(-a, 0, 0)
		local normal = rot.UpVector
		local center = p + Vector3.new(0, -drop / 2, -L / 2) - normal * (thick / 2)
		local s = part({
			Name = string.format("Segment%02d_%s", i, snow),
			Size = Vector3.new(width, thick, slopeLen + 1), -- léger recouvrement aux raccords
			CFrame = CFrame.new(center) * rot,
			Material = Enum.Material.Snow,
			Color = TINT[snow] or TINT.damee,
		})
		s:SetAttribute("SnowType", snow)
		s.Parent = model
		local surf = CFrame.new(center + normal * (thick / 2)) * rot -- centre de la surface

		-- Barrières latérales (collisions)
		for _, side in { -1, 1 } do
			local b = part({
				Name = "Barriere",
				Size = Vector3.new(2, 6, slopeLen + 1),
				CFrame = surf * CFrame.new(side * (width / 2 + 1), 3, 0),
				Color = Color3.fromRGB(230, 120, 30),
				Material = Enum.Material.SmoothPlastic,
			})
			b.Parent = model
		end

		if snow == "bosselee" then
			-- rouleaux réels en travers de la piste (compressions) : cylindres couchés, 1 stud de relief
			for k = 1, 8 do
				local z = -slopeLen / 2 + k * slopeLen / 9
				local x = ((k * 37) % 40) - 20
				local bump = part({
					Name = "Bosse",
					Shape = Enum.PartType.Cylinder,
					Size = Vector3.new(14, 16, 16),
					CFrame = surf * CFrame.new(x, -7, z),
					Material = Enum.Material.Snow,
					Color = TINT.bosselee,
				})
				bump:SetAttribute("SnowType", "bosselee")
				bump.Parent = model
			end
		elseif snow == "artificielle" and not kickDone then
			kickDone = true
			-- tremplin : WedgePart montant, lèvre au premier tiers du segment
			local kick = Instance.new("WedgePart")
			kick.Name = "Tremplin"
			kick.Anchored = true
			kick.Size = Vector3.new(16, 7, 16)
			kick.CFrame = surf * CFrame.new(0, 3.5, -slopeLen / 2 + 30) * CFrame.Angles(0, math.pi, 0)
			kick.Material = Enum.Material.Snow
			kick.Color = TINT.artificielle
			kick:SetAttribute("SnowType", "artificielle")
			kick.Parent = model
			-- zone freestyle (score mesuré par le serveur) autour du tremplin et de sa réception
			local zone = part({
				Name = "SnowparkEssai",
				Size = Vector3.new(width, 60, 160),
				CFrame = surf * CFrame.new(0, 20, -slopeLen / 2 + 60),
				Transparency = 1,
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
			})
			game:GetService("CollectionService"):AddTag(zone, cfg.freestyle.zoneTag)
			zone.Parent = model
			-- rail et boîte de grind (tag cfg.grind.tag), dans le sens de la pente, après la réception du tremplin
			for k, def in
				{
					{ name = "Rail", x = -14, top = 1.3, size = Vector3.new(0.6, 1.2, 28), kind = "rail", color = Color3.fromRGB(120, 125, 135), mat = Enum.Material.Metal },
					{ name = "Boite", x = 14, top = 0.9, size = Vector3.new(3, 1.6, 24), kind = "box", color = Color3.fromRGB(60, 140, 220), mat = Enum.Material.SmoothPlastic },
				}
			do
				local r = part({
					Name = def.name,
					Size = def.size,
					-- dessus à `top` studs de la neige (atteignable par un ollie), base enfoncée dans la neige
					CFrame = surf * CFrame.new(def.x, def.top - def.size.Y / 2, -slopeLen / 2 + 95 + k * 4),
					Color = def.color,
					Material = def.mat,
				})
				r:SetAttribute("Kind", def.kind)
				game:GetService("CollectionService"):AddTag(r, cfg.grind.tag)
				r.Parent = model
			end
		elseif snow == "fraiche" then
			-- obstacles (chute si on les percute vite)
			for k = 1, 4 do
				local tree = part({
					Name = "Obstacle",
					Shape = Enum.PartType.Cylinder,
					Size = Vector3.new(10, 3, 3),
					CFrame = surf * CFrame.new(((k * 23) % 60) - 30, 5, -slopeLen / 2 + k * slopeLen / 5) * CFrame.Angles(0, 0, math.pi / 2),
					Color = Color3.fromRGB(90, 60, 40),
					Material = Enum.Material.Wood,
				})
				tree.Parent = model
			end
		end
		p += Vector3.new(0, -drop, -L)
		dist += L
	end

	gate(cfg.tracks.devGateNames.finish, CFrame.lookAt(p + Vector3.new(0, 8, 20), p + Vector3.new(0, 8, 19)), width, 16, Color3.fromRGB(220, 50, 50), model)
	local runout = part({
		Name = "AireArrivee",
		Size = Vector3.new(width, thick, 80),
		CFrame = CFrame.new(p + Vector3.new(0, -thick / 2, -40)),
		Material = Enum.Material.Snow,
		Color = TINT.damee,
	})
	runout:SetAttribute("SnowType", "damee")
	runout.Parent = model

	model:SetAttribute("Length", dist)
	model.Parent = tracks
	return model
end

return DevTrack
