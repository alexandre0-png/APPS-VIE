--!strict
-- CameraSystem : applique GlisseCameraMath à la caméra Roblox (mode Scriptable pendant la glisse).
-- Le calcul (cap, anticipation, relèvement au-dessus du relief, distance autorisée) est dans GlisseCameraMath (pur,
-- mesuré hors ligne) ; ce module ne fait que les lancers de rayon et l'écriture du CFrame.
--   relief    : 3 rayons verticaux par image (caméra + 2 points du rayon de visée) -> la caméra est relevée ;
--   obstacles : 1 lancer de sphère skieur -> caméra ; un obstacle fin (tronc, piquet) est ignoré, un gros rapproche.

local Workspace = game:GetService("Workspace")

local CameraSystem = {}
CameraSystem.__index = CameraSystem

local MAX_THIN = 48 -- obstacles fins mémorisés (ajoutés au filtre) avant remise à zéro

function CameraSystem.new(cfg: any, CameraMath: any): any
	local self = setmetatable({
		cfg = cfg,
		math = CameraMath,
		cam = CameraMath.new(),
		reduced = false,
		noShake = false, -- accessibilité : aucune vibration (réglage Ski_CameraShake)
		active = false,
		params = RaycastParams.new(),
		ignore = {} :: { Instance },
		thin = {} :: { Instance },
		fromCFrame = nil :: CFrame?,
		fromFov = 70,
		enterT = 0,
	}, CameraSystem)
	self.params.FilterType = Enum.RaycastFilterType.Exclude
	self.params.IgnoreWater = true
	return self
end

function CameraSystem:_applyFilter()
	local list = table.clone(self.ignore)
	for _, inst in self.thin do
		table.insert(list, inst)
	end
	self.params.FilterDescendantsInstances = list
end

function CameraSystem:setIgnore(list: { Instance })
	self.ignore = list
	table.clear(self.thin)
	self:_applyFilter()
end

function CameraSystem:enable()
	local camera = Workspace.CurrentCamera
	if camera then
		-- fondu d'entrée : on part de la vue courante (caméra à pied, scène) au lieu de couper
		self.fromCFrame = camera.CFrame
		self.fromFov = camera.FieldOfView
		self.enterT = 0
		camera.CameraType = Enum.CameraType.Scriptable
	end
	self.cam = self.math.new()
	self.active = true
end

function CameraSystem:disable()
	local camera = Workspace.CurrentCamera
	if camera then
		camera.CameraType = Enum.CameraType.Custom
		camera.FieldOfView = self.cfg.camera.baseFov
	end
	self.active = false
end

function CameraSystem:orbit(dxPixels: number, dyPixels: number)
	if dxPixels ~= 0 or dyPixels ~= 0 then
		self.math.orbit(self.cam, self.cfg, -dxPixels * 0.006, dyPixels * 0.004)
	end
end

function CameraSystem:kick(amount: number)
	self.math.kick(self.cam, amount)
end

-- L'obstacle touché rapproche-t-il la caméra ? Sinon il est mémorisé et ignoré des lancers suivants.
function CameraSystem:_blocks(hit: RaycastResult): boolean
	local inst = hit.Instance
	local isTerrain = inst:IsA("Terrain")
	-- le terrain bloque toujours : sa taille n'est jamais lue
	local size = if isTerrain then Vector3.zero else (inst :: BasePart).Size
	if self.math.blocksView(self.cfg, isTerrain, size.X, size.Z) then
		return true
	end
	if #self.thin >= MAX_THIN then
		table.clear(self.thin)
	end
	table.insert(self.thin, inst)
	self:_applyFilter()
	return false
end

-- focus : position du skieur (Vector3) ; s : état physique.
function CameraSystem:update(focus: Vector3, s: any, dt: number)
	local camera = Workspace.CurrentCamera
	if not self.active or not camera then
		return
	end
	if camera.CameraType ~= Enum.CameraType.Scriptable then
		camera.CameraType = Enum.CameraType.Scriptable -- le module caméra par défaut peut la remettre au respawn
	end
	local M = self.math
	local c = self.cfg.camera
	self.cam.noShake = self.noShake
	local o = M.update(self.cam, self.cfg, s, self.reduced, dt)

	-- relief sous la caméra : rayon vertical (terrain et gros volumes seulement)
	local probeTop = focus.Y + o.height + o.distance + c.groundProbeUp
	local span = probeTop - focus.Y + c.groundProbeDown
	local function groundAt(x: number, z: number): number?
		local hit = Workspace:Raycast(Vector3.new(x, probeTop, z), Vector3.new(0, -span, 0), self.params)
		if hit and hit.Normal.Y > 0.3 and self:_blocks(hit) then
			return hit.Position.Y
		end
		return nil
	end
	local px, py, pz, tx, ty, tz = M.place(self.cam, self.cfg, o, focus.X, focus.Y, focus.Z, nil, groundAt, self.reduced, dt)
	local target = Vector3.new(tx, ty, tz)
	local desired = Vector3.new(px, py, pz)

	-- obstacles entre le skieur et la caméra : rapprochement immédiat, retour lent
	local dir = desired - target
	local free = dir.Magnitude
	if free > 1e-3 then
		local hitDist: number? = nil
		for _ = 1, 3 do
			local hit = Workspace:Spherecast(target, c.occludeRadius, dir, self.params)
			if not hit then
				break
			end
			if self:_blocks(hit) then
				hitDist = hit.Distance
				break
			end
		end
		local allowed = M.occlude(self.cam, self.cfg, free, hitDist, dt)
		if allowed < free then
			desired = target + dir * (allowed / free)
		end
	end

	local cf = CFrame.lookAt(desired, target) * CFrame.Angles(0, 0, o.roll)
	cf *= CFrame.new(o.shakeX, o.shakeY, 0)
	local fov = o.fov
	local from = self.fromCFrame
	if from then
		self.enterT += dt
		local w = M.enterWeight(self.cfg, self.enterT)
		if w >= 1 then
			self.fromCFrame = nil
		else
			cf = from:Lerp(cf, w)
			fov = self.fromFov + (fov - self.fromFov) * w
		end
	end
	camera.CFrame = cf
	camera.FieldOfView = fov
end

return CameraSystem
