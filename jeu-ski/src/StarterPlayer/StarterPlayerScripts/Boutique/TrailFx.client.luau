-- TrailFx : traînée de glisse cosmétique des objets du slot « trail » (équipement décrit par le serveur : attributs
-- BoutiqueTrailColor / BoutiqueTrailRate du personnage). Un seul ParticleEmitter par personnage porteur, dans son tronc,
-- détruit avec le personnage. Plafond de particules : TrailKit (échelle des réglages du joueur, au plus 6 traînées d'autres
-- joueurs, jamais pendant la réduction d'effets). Aucun effet sur la glisse ni sur le résultat d'une épreuve.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AmbientKit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("AmbientKit"))
local TrailKit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("TrailKit"))

local player = Players.LocalPlayer
local TICK = 0.25
player:SetAttribute("TrailFxReady", true) -- lu par World/WorldAuditClient

local active = {} -- [Player] = { emitter = ParticleEmitter, root = BasePart, last = Vector3?, at = number }

local function rootOf(character: Model): BasePart?
	local p = character:FindFirstChild("HumanoidRootPart") or character:FindFirstChild("Torso") or character:FindFirstChild("UpperTorso")
	return if p and p:IsA("BasePart") then p else nil
end

local function drop(p: Player)
	local a = active[p]
	if a then
		if a.emitter then
			a.emitter:Destroy()
		end
		active[p] = nil
	end
end

local function build(color: Color3): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name = "BoutiqueTrail"
	e.Rate = 0
	e.Lifetime = NumberRange.new(TrailKit.Lifetime * 0.7, TrailKit.Lifetime)
	e.Speed = NumberRange.new(0.5, 2)
	e.SpreadAngle = Vector2.new(25, 25)
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-45, 45)
	e.LightEmission = 0.4
	e.Color = ColorSequence.new(color)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	e.Drag = 2
	e.Acceleration = Vector3.new(0, -2, 0)
	e.Enabled = true
	return e
end

local function step()
	local scale = AmbientKit.effectScale(player:GetAttribute("Ski_Quality"), player:GetAttribute("Ski_ReduceEffects"), player:GetAttribute("Ski_ParticleScale"))
	local reduce = player:GetAttribute("Ski_ReduceEffects") == true
	local showOthers = TrailKit.showOthers(scale, reduce)
	local myRoot = player.Character and rootOf(player.Character)
	local now = os.clock()

	-- porteurs d'une traînée valide ; les autres joueurs sont triés par distance (les plus proches seulement)
	local carriers, others = {}, {}
	for _, p in Players:GetPlayers() do
		local character = p.Character
		local color = character and character:GetAttribute("BoutiqueTrailColor")
		local base = character and character:GetAttribute("BoutiqueTrailRate")
		local root = character and rootOf(character)
		if character and root and typeof(color) == "Color3" and type(base) == "number" and TrailKit.validColor(color.R, color.G, color.B) then
			carriers[p] = { character = character, root = root, color = color, base = base }
			if p ~= player then
				local dist = if myRoot then (root.Position - myRoot.Position).Magnitude else math.huge
				table.insert(others, { id = p, dist = dist })
			end
		end
	end
	local allowed = if showOthers then TrailKit.pickOthers(others, TrailKit.MaxOthers) else {}

	for p in active do
		if not carriers[p] or (p ~= player and not allowed[p]) then
			drop(p)
		end
	end
	for p, c in carriers do
		if p ~= player and not allowed[p] then
			continue
		end
		local a = active[p]
		if a and (a.root ~= c.root or not a.emitter.Parent) then
			drop(p) -- personnage remplacé (respawn) : émetteur reconstruit
			a = nil
		end
		if not a then
			local emitter = build(c.color)
			emitter.Parent = c.root
			a = { emitter = emitter, root = c.root, last = c.root.Position, at = now, color = c.color }
			active[p] = a
		end
		if a.color ~= c.color then
			a.emitter.Color = ColorSequence.new(c.color)
			a.color = c.color
		end
		-- vitesse mesurée par le déplacement (la glisse déplace le personnage sans toujours renseigner sa vélocité)
		local dt = math.max(now - a.at, 1e-3)
		local speed = (c.root.Position - a.last).Magnitude / dt
		a.last, a.at = c.root.Position, now
		a.emitter.Rate = TrailKit.rate(c.base, scale, speed)
	end
end

task.spawn(function()
	while true do
		local ok, err = pcall(step)
		if not ok then
			warn("[TrailFx] " .. tostring(err))
		end
		task.wait(TICK)
	end
end)

Players.PlayerRemoving:Connect(drop)
