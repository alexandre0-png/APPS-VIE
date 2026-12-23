--!strict
-- GlisseGround : adaptateur Roblox de lecture du sol et des obstacles pour GlissePhysics.
-- Sol : raycast vertical depuis pos + probeUp, portée probeUp + probeDown. Type de neige : attribut « SnowType »
-- sur la pièce touchée (ou un ancêtre jusqu'au Workspace), sinon correspondance matériau -> neige de la config.

local Workspace = game:GetService("Workspace")

local GlisseGround = {}

local function snowFromInstance(cfg: any, inst: Instance?, material: Enum.Material, zones: any?, Zones: any?, at: Vector3?): string
	local node = inst
	while node and node ~= Workspace do
		local attr = node:GetAttribute("SnowType")
		if type(attr) == "string" and cfg.snowTypes[attr] then
			return attr
		end
		node = node.Parent
	end
	if zones and Zones and at then
		local zs = Zones.snowAt(zones, at.X, at.Z)
		if zs then
			return zs
		end
	end
	return cfg.materialSnow[material.Name] or cfg.defaultSnow
end
GlisseGround.snowFromInstance = snowFromInstance

-- Crée un échantillonneur sample(pos) qui ignore les personnages et l'équipement.
-- zones (facultatif) : GlisseZones construit sur Config/Tracks ; priorité attribut SnowType > zone > matériau.
function GlisseGround.newSampler(cfg: any, ignore: { Instance }, zones: any?, Zones: any?): ((Vector3) -> any, RaycastParams)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.IgnoreWater = true
	-- groupe des skieurs : les rayons ignorent les autres skieurs (non collidables entre eux) mais voient le décor
	pcall(function()
		params.CollisionGroup = cfg.riderCollisionGroup
	end)
	local up, down = cfg.world.probeUp, cfg.world.probeDown
	local dir = Vector3.new(0, -(up + down), 0)
	local function sample(pos: Vector3): any
		local hit = Workspace:Raycast(pos + Vector3.new(0, up, 0), dir, params)
		if not hit then
			return nil
		end
		local snow = snowFromInstance(cfg, hit.Instance, hit.Material, zones, Zones, hit.Position)
		return {
			position = hit.Position,
			normal = hit.Normal,
			snow = snow,
			instance = hit.Instance,
		}
	end
	return sample, params
end

-- Lecteur léger pour l'animation (pieds, lèvre) : hauteur et normale seulement, sans type de neige ni table allouée.
-- probe(x, refY, z) -> y, nx, ny, nz ou nil ; même fenêtre que le lecteur de la physique (probeUp au-dessus de refY,
-- probeDown en dessous) et mêmes paramètres de rayon.
function GlisseGround.newProbe(cfg: any, params: RaycastParams): (number, number, number) -> (number?, number?, number?, number?)
	local up, down = cfg.world.probeUp, cfg.world.probeDown
	local dir = Vector3.new(0, -(up + down), 0)
	return function(x: number, refY: number, z: number): (number?, number?, number?, number?)
		local hit = Workspace:Raycast(Vector3.new(x, refY + up, z), dir, params)
		if not hit then
			return nil
		end
		local n = hit.Normal
		return hit.Position.Y, n.X, n.Y, n.Z
	end
end

-- Lancer de sphère le long du déplacement : retourne (normale, position) d'un obstacle non praticable, ou nil.
function GlisseGround.obstacle(cfg: any, params: RaycastParams, from: Vector3, move: Vector3, radius: number): (Vector3?, Vector3?)
	if move.Magnitude < 0.05 then
		return nil, nil
	end
	local hit = Workspace:Spherecast(from, radius, move, params)
	if hit and hit.Normal.Y < cfg.world.minGroundNormalY then
		return hit.Normal, hit.Position
	end
	return nil, nil
end

return GlisseGround
