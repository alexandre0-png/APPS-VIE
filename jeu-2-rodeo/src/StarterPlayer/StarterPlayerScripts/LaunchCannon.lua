-- LaunchCannon (client) : animation de DEPART au canon depuis le zoo (refonte C1, regle R12). Clic JOUER au zoo :
-- la camera passe derriere le canon de la proue (BoatFactory, modele « LaunchCannon »), le cavalier saute dans le tube,
-- meche et etincelles, tir (recul, fumee de cubes, secousse), vol vers la plaine, fondu discret ; la course commence
-- quand le SERVEUR l'a lancee (evenement RunStarted). Minutage et poses : LaunchSeq (pur, teste sous Lune).
-- Le depart reste demande par le remote Run habituel (opts.request) : aucune regle de course ne depend de cette animation.
-- Tout est local, cosmetique et sous pcall. NON VERIFIE hors Studio : rendu reel jamais vu (tests = mocks).
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local LaunchSeq = require(ReplicatedStorage:WaitForChild("WildRush"):WaitForChild("LaunchSeq"))
local ZooDeck = require(ReplicatedStorage:WaitForChild("WildRush"):WaitForChild("ZooDeck"))
local DeviceProfile = require(ReplicatedStorage:WaitForChild("WildRush"):WaitForChild("DeviceProfile"))

local LaunchCannon = {}
LaunchCannon.BindName = "WildRushLaunchCam"
LaunchCannon.SmokeCubes = 10
LaunchCannon.Fov = 55

local state = {
	Seq = LaunchSeq.new(),
	Player = nil,
	Opts = {},
	C = nil, -- { Pivot, Dir, Muzzle } en tables x, y, z (monde)
	DirV = nil,
	Barrel = {}, -- [BasePart] = CFrame d'origine (pieces qui reculent)
	Puppet = nil,
	From = nil,
	Spark = nil,
	Mode = nil,
	Bound = false,
}

local function tv(v3)
	return { x = v3.X, y = v3.Y, z = v3.Z }
end
local function v3(t)
	return Vector3.new(t.x, t.y, t.z)
end

local function myCannon()
	local world = workspace:FindFirstChild("WildRushWorld")
	local hubs = world and world:FindFirstChild("Hubs")
	local boat = hubs and state.Player and hubs:FindFirstChild("Boat" .. tostring(state.Player.UserId))
	return boat and boat:FindFirstChild("LaunchCannon")
end

-- Cavalier de l'animation : copie locale du personnage (apparence du joueur), sinon petit cowboy voxel.
local function voxelRider()
	local model = Instance.new("Model")
	model.Name = "LaunchRider"
	local function piece(name, size, offset, color)
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
		p.Size = size
		p.Color = color
		p.CFrame = CFrame.new(offset)
		p.Parent = model
		return p
	end
	local body = piece("Body", Vector3.new(1.6, 2, 1), Vector3.new(0, 2, 0), Color3.fromRGB(200, 90, 70))
	piece("Legs", Vector3.new(1.6, 1.6, 1), Vector3.new(0, 0.8, 0), Color3.fromRGB(70, 90, 140))
	piece("Head", Vector3.new(1.2, 1.2, 1.2), Vector3.new(0, 3.6, 0), Color3.fromRGB(240, 200, 160))
	piece("Hat", Vector3.new(2.2, 0.3, 2.2), Vector3.new(0, 4.3, 0), Color3.fromRGB(150, 100, 60))
	piece("HatTop", Vector3.new(1.2, 0.7, 1.2), Vector3.new(0, 4.75, 0), Color3.fromRGB(150, 100, 60))
	model.PrimaryPart = body
	return model
end

local function makePuppet()
	local ok, puppet = pcall(function()
		local character = state.Player and state.Player.Character
		if not character then
			return nil
		end
		local was = character.Archivable
		character.Archivable = true
		local copy = character:Clone()
		character.Archivable = was
		if not copy then
			return nil
		end
		for _, d in ipairs(copy:GetDescendants()) do
			if d:IsA("LuaSourceContainer") or d:IsA("Sound") then
				d:Destroy()
			elseif d:IsA("BasePart") then
				d.Anchored, d.CanCollide, d.CanQuery, d.CanTouch = true, false, false, false
				d.LocalTransparencyModifier = 0
			elseif d:IsA("Humanoid") then
				d.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
				d.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
			end
		end
		copy.Name = "LaunchRider"
		return copy.PrimaryPart and copy or nil
	end)
	return ok and puppet or voxelRider()
end

local function restoreBarrel()
	for part, cf in pairs(state.Barrel) do
		pcall(function()
			part.CFrame = cf
		end)
	end
end

local function cleanup(aborted: boolean)
	if state.Bound then
		pcall(RunService.UnbindFromRenderStep, RunService, LaunchCannon.BindName)
		state.Bound = false
	end
	restoreBarrel()
	state.Barrel = {}
	if state.Puppet then
		pcall(function()
			state.Puppet:Destroy()
		end)
		state.Puppet = nil
	end
	if state.Spark then
		pcall(function()
			state.Spark:Destroy()
		end)
		state.Spark = nil
	end
	pcall(function()
		if state.Opts.setUiHidden then
			state.Opts.setUiHidden(false)
		end
	end)
	if aborted then
		pcall(function()
			if state.Opts.cover then
				state.Opts.cover(1, 0.3) -- voile retire : retour a la vue du zoo
			end
		end)
	end
end

-- Fumee de cubes a la bouche du canon (pieces locales, effacees en ~1 s).
local function smoke(muzzle: Vector3, dir: Vector3)
	local rand = Random.new(os.clock() * 1000)
	for _ = 1, LaunchCannon.SmokeCubes do
		local p = Instance.new("Part")
		p.Name = "LaunchSmoke"
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
		p.CastShadow = false
		local s = rand:NextNumber(1, 2)
		p.Size = Vector3.new(s, s, s)
		local g = rand:NextInteger(215, 245)
		p.Color = Color3.fromRGB(g, g, g)
		p.CFrame = CFrame.new(muzzle)
			* CFrame.Angles(rand:NextNumber(0, 6), rand:NextNumber(0, 6), rand:NextNumber(0, 6))
		p.Parent = workspace
		local spread = Vector3.new(rand:NextNumber(-1, 1), rand:NextNumber(-0.3, 1), rand:NextNumber(-1, 1))
		local target = muzzle + dir * rand:NextNumber(2, 7) + spread * 4
		TweenService:Create(p, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			CFrame = CFrame.new(target) * CFrame.Angles(rand:NextNumber(0, 6), rand:NextNumber(0, 6), 0),
			Size = p.Size * 2.2,
			Transparency = 1,
		}):Play()
		Debris:AddItem(p, 1)
	end
end

local function spark(cannon)
	-- meche du canon procedural (Fuse) ou du modele Blender (MecheBout / Meche, sous-modele « CannonArt »)
	local fuse, best = nil, math.huge
	for _, d in ipairs(cannon:GetDescendants()) do
		local rank = d:IsA("BasePart") and LaunchSeq.fuseRank(d.Name)
		if rank and rank < best then
			fuse, best = d, rank
		end
	end
	if not fuse then
		return nil
	end
	local att = Instance.new("Attachment")
	att.Name = "LaunchSpark"
	att.Position = Vector3.new(0, fuse.Size.Y / 2, 0)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(Color3.fromRGB(255, 220, 90), Color3.fromRGB(255, 120, 40))
	emitter.LightEmission = 1
	emitter.Size = NumberSequence.new(0.35, 0)
	emitter.Lifetime = NumberRange.new(0.2, 0.4)
	emitter.Speed = NumberRange.new(4, 8)
	emitter.SpreadAngle = Vector2.new(60, 60)
	-- debit par appareil (DeviceProfile.QUALITY : x0,4 sur telephone / tablette)
	local okP, particles = pcall(function()
		return DeviceProfile.fromServices(game:GetService("UserInputService"), nil, nil).Settings.Particles
	end)
	emitter.Rate = math.floor(60 * (okP and particles or 1))
	emitter.Enabled = false
	emitter.Parent = att
	att.Parent = fuse
	return att
end

local function stepSeq(dt)
	local seq = state.Seq
	local events = LaunchSeq.step(seq, dt)
	for _, ev in ipairs(events) do
		if ev == "fire" then
			pcall(smoke, v3(state.C.Muzzle), state.DirV)
			pcall(function()
				if state.Opts.onFire then
					state.Opts.onFire(v3(state.C.Muzzle))
				end
			end)
		elseif ev == "request" then
			pcall(function()
				state.Opts.request(state.Mode) -- demande de depart au serveur (remote Run, inchange)
			end)
		elseif ev == "cover" then
			pcall(function()
				if state.Opts.cover then
					state.Opts.cover(0, 0.35) -- fondu discret pendant la fin du vol
				end
			end)
		elseif ev == "abort" then
			cleanup(true)
			return
		end
	end
	if not LaunchSeq.active(seq) then
		return
	end
	local t = seq.T
	local camera = workspace.CurrentCamera
	if camera then
		local pose = LaunchSeq.cameraPose(t, state.C, state.From)
		camera.CFrame = CFrame.lookAt(v3(pose.Position), v3(pose.Look))
		camera.FieldOfView = LaunchCannon.Fov
	end
	local recoil = LaunchSeq.recoil(t)
	for part, cf in pairs(state.Barrel) do
		part.CFrame = cf - state.DirV * recoil
	end
	if state.Spark then
		local emitter = state.Spark:FindFirstChildOfClass("ParticleEmitter")
		if emitter then
			emitter.Enabled = LaunchSeq.sparks(t)
		end
	end
	local puppet = state.Puppet
	if puppet then
		local pos = LaunchSeq.riderPos(t, state.C)
		if pos then
			local id = LaunchSeq.phaseAt(t)
			local flat = Vector3.new(state.DirV.X, 0, state.DirV.Z)
			flat = flat.Magnitude > 1e-3 and flat.Unit or Vector3.new(0, 0, -1)
			local cf = CFrame.lookAt(v3(pos), v3(pos) + flat)
			if id == "flight" then
				cf *= CFrame.Angles(-1.1, 0, 0) -- penche en avant : file vers la plaine
			elseif id == "load" then
				cf *= CFrame.Angles(-0.6, 0, 0)
			end
			puppet.Parent = workspace
			puppet:PivotTo(cf)
		else
			puppet.Parent = nil -- dans le tube
		end
	end
end

-- opts = { request = function(mode), onFire = function(muzzle)?, setUiHidden = function(bool)?, cover = function(a, t)? }
function LaunchCannon.start(player, opts)
	state.Player = player or Players.LocalPlayer
	state.Opts = opts or {}
end

function LaunchCannon.busy(): boolean
	return LaunchSeq.active(state.Seq)
end

-- Lance la sequence ; false si impossible (pas de canon au zoo) : l'appelant demande alors le depart directement.
-- Pendant une sequence, un nouveau clic est absorbe (true) : jamais deux demandes de depart.
function LaunchCannon.play(mode: string?): boolean
	if LaunchCannon.busy() then
		return true
	end
	if type(state.Opts.request) ~= "function" then
		return false
	end
	local cannon = myCannon()
	local muzzle = cannon and cannon:GetAttribute("Muzzle")
	local dir = cannon and cannon:GetAttribute("Dir")
	if typeof(muzzle) ~= "Vector3" or typeof(dir) ~= "Vector3" or dir.Magnitude < 1e-3 then
		return false
	end
	dir = dir.Unit
	-- tourillon = bouche - CannonMuzzle le long de l'axe (canon V6 : bouche a 7 studs du tourillon, retours v98 S14)
	state.C = { Pivot = tv(muzzle - dir * ZooDeck.CannonMuzzle), Dir = tv(dir), Muzzle = tv(muzzle) }
	state.DirV = dir
	state.Mode = mode
	local camera = workspace.CurrentCamera
	state.From = camera
			and {
				Position = tv(camera.CFrame.Position),
				Look = tv(camera.CFrame.Position + camera.CFrame.LookVector * 60),
			}
		or nil
	state.Barrel = {}
	for _, part in ipairs(cannon:GetDescendants()) do
		if part:IsA("BasePart") and LaunchSeq.recoils(part.Name) then
			state.Barrel[part] = part.CFrame
		end
	end
	state.Spark = spark(cannon)
	state.Puppet = makePuppet()
	LaunchSeq.start(state.Seq)
	pcall(function()
		if state.Opts.setUiHidden then
			state.Opts.setUiHidden(true)
		end
	end)
	-- apres la camera principale (RenderPriority.Camera + 1) : la sequence a le dernier mot pendant ~2,5 s
	RunService:BindToRenderStep(LaunchCannon.BindName, Enum.RenderPriority.Camera.Value + 5, function(dt)
		local ok, err = pcall(stepSeq, dt)
		if not ok then
			warn("[WildRush] LaunchCannon : " .. tostring(err))
			LaunchSeq.cancel(state.Seq)
			cleanup(true)
		end
	end)
	state.Bound = true
	return true
end

-- Le serveur a lance la course : fin immediate de l'animation (le fondu RunStarted prend le relais).
function LaunchCannon.onRunStarted()
	if LaunchSeq.serverStarted(state.Seq) then
		cleanup(false)
	end
end

return LaunchCannon
