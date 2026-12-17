--!strict
-- CameraSystem : applique GlisseCameraMath à la caméra Roblox (mode Scriptable pendant la glisse).
-- Collision caméra : un rayon du skieur vers la caméra rapproche celle-ci si un obstacle s'interpose.

local Workspace = game:GetService("Workspace")

local CameraSystem = {}
CameraSystem.__index = CameraSystem

function CameraSystem.new(cfg: any, CameraMath: any): any
	local self = setmetatable({
		cfg = cfg,
		math = CameraMath,
		cam = CameraMath.new(),
		reduced = false,
		noShake = false, -- accessibilité : aucune vibration (réglage Ski_CameraShake)
		active = false,
		params = RaycastParams.new(),
	}, CameraSystem)
	self.params.FilterType = Enum.RaycastFilterType.Exclude
	self.params.IgnoreWater = true
	return self
end

function CameraSystem:setIgnore(list: { Instance })
	self.params.FilterDescendantsInstances = list
end

function CameraSystem:enable()
	local camera = Workspace.CurrentCamera
	if camera then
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

-- focus : position du skieur (Vector3) ; s : état physique.
function CameraSystem:update(focus: Vector3, s: any, dt: number)
	local camera = Workspace.CurrentCamera
	if not self.active or not camera then
		return
	end
	if camera.CameraType ~= Enum.CameraType.Scriptable then
		camera.CameraType = Enum.CameraType.Scriptable -- le module caméra par défaut peut la remettre au respawn
	end
	self.cam.noShake = self.noShake
	local o = self.math.update(self.cam, self.cfg, s, self.reduced, dt)
	local target = focus + Vector3.new(0, o.height * 0.45, 0)
	local rot = CFrame.Angles(0, o.yaw, 0) * CFrame.Angles(-o.pitch, 0, 0)
	local desired = target + rot:VectorToWorldSpace(Vector3.new(0, o.height * 0.55, o.distance))
	-- évite de traverser le décor
	local dir = desired - target
	local hit = Workspace:Raycast(target, dir, self.params)
	if hit then
		desired = target + dir.Unit * math.max(2, (hit.Position - target).Magnitude - 0.8)
	end
	local cf = CFrame.lookAt(desired, target) * CFrame.Angles(0, 0, o.roll)
	cf *= CFrame.new(o.shakeX, o.shakeY, 0)
	camera.CFrame = cf
	camera.FieldOfView = o.fov
end

return CameraSystem
