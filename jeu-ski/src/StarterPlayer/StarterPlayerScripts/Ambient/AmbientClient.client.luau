--!strict
-- AmbientClient : dameuses animées et canons à neige, 100 % locaux. Positions et cycles calculés depuis l'heure serveur
-- (AmbientKit) : identiques pour tous, aucune réplication, aucun Remote. Seuls les éléments proches de la caméra existent.
-- Modèles Blender (Dameuse, CanonNeige) utilisés s'ils sont dans ReplicatedStorage.DecorModels et conformes au catalogue ; sinon repères procéduraux.
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = ReplicatedStorage:WaitForChild("Config")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local AmbientKit = require(Shared:WaitForChild("AmbientKit")) :: any
local TrackKit = require(Shared:WaitForChild("TrackKit")) :: any
local TrackPrep = require(Shared:WaitForChild("TrackPrep")) :: any
local DecorFit = require(Shared:WaitForChild("DecorFit")) :: any
local Tracks = require(Config:WaitForChild("Tracks")) :: any
local WorldLife = require(Config:WaitForChild("WorldLife")) :: any
local DecorModels = require(Config:WaitForChild("DecorModels")) :: any
local PerfBudget = require(Config:WaitForChild("PerfBudget")) :: any
local PerfKit = require(Shared:WaitForChild("PerfKit")) :: any
local Probe = require(Shared:WaitForChild("PerfProbe")) :: any

local A = WorldLife.Ambient
local player = Players.LocalPlayer
local HYSTERESIS = 1.15 -- une dameuse / un canon créé à la distance d reste jusqu'à 1,15 d (pas de clignotement à la limite)

-- Échelle des effets : qualité, réduction d'effets et échelle de particules du joueur (jamais cumulées).
local function effectScale(): number
	return AmbientKit.effectScale(player:GetAttribute("Ski_Quality"), player:GetAttribute("Ski_ReduceEffects"), player:GetAttribute("Ski_ParticleScale"))
end
local sizes: { [string]: { number } } = {}
for _, m in ipairs(DecorModels.Models) do
	sizes[m.name] = m.size
end

local function template(name: string): Model?
	local lib = ReplicatedStorage:FindFirstChild("DecorModels")
	local t = lib and lib:FindFirstChild(name)
	if not t or not t:IsA("Model") or not sizes[name] then
		return nil
	end
	local sz = t:GetExtentsSize()
	return if DecorFit.fit({ sz.X, sz.Y, sz.Z }, sizes[name]) then t else nil
end

local folder = Instance.new("Folder")
folder.Name = "AmbientLocal"
folder.Parent = Workspace

local function prep(id: string): any?
	local def = Tracks.get(id)
	return if def then TrackPrep.get(TrackKit, def) else nil -- cache partagé entre les systèmes d'ambiance
end

local function part(parent: Instance, size: Vector3, color: Color3, material: Enum.Material, cf: CFrame?): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = size
	p.Color = color
	p.Material = material
	if cf then
		p.CFrame = cf
	end
	p.Parent = parent
	return p
end

local function isNight(): boolean
	local h = Lighting.ClockTime
	return h < 6 or h >= 18
end

local SNOW_DUST = "rbxasset://textures/particles/smoke_main.dds" -- poussière de neige douce, au lieu des étoiles par défaut

-- ===== Dameuses =====
type Groomer = { def: any, track: any, prep: any, model: Instance, light: Light?, spray: ParticleEmitter, root: BasePart }
local groomers: { [number]: Groomer } = {}

local function buildGroomer(i: number, def: any, trackDef: any, tp: any): Groomer
	local tpl = template("Dameuse")
	local model: Instance
	local root: BasePart
	if tpl then
		local m = tpl:Clone()
		for _, d in ipairs(m:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
				d.CanQuery = false
			end
		end
		m.Parent = folder
		model = m
		root = (m.PrimaryPart or m:FindFirstChildWhichIsA("BasePart", true)) :: BasePart
	else
		local m = Instance.new("Model")
		m.Name = "Dameuse_" .. i
		root = part(m, Vector3.new(10, 4, 15), Color3.fromRGB(205, 70, 40), Enum.Material.Metal, nil)
		root.Name = "Body"
		part(m, Vector3.new(7, 4, 6), Color3.fromRGB(60, 70, 85), Enum.Material.Glass, nil).Name = "Cab"
		part(m, Vector3.new(13, 3, 1.4), Color3.fromRGB(70, 70, 76), Enum.Material.Metal, nil).Name = "Blade"
		part(m, Vector3.new(2.4, 2.4, 16), Color3.fromRGB(30, 30, 34), Enum.Material.Rubber, nil).Name = "TrackL"
		part(m, Vector3.new(2.4, 2.4, 16), Color3.fromRGB(30, 30, 34), Enum.Material.Rubber, nil).Name = "TrackR"
		m.PrimaryPart = root
		m:SetAttribute("Procedural", true)
		m.Parent = folder
		model = m
	end
	local att = Instance.new("Attachment")
	att.Position = Vector3.new(0, 1, 9)
	att.Parent = root
	local spray = Instance.new("ParticleEmitter")
	spray.Rate = 0
	spray.Texture = SNOW_DUST
	spray.LightInfluence = 1
	spray.Lifetime = NumberRange.new(0.8, 1.4)
	spray.Speed = NumberRange.new(4, 8)
	spray.SpreadAngle = Vector2.new(35, 20)
	spray.Acceleration = Vector3.new(0, -6, 0)
	spray.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 3) })
	spray.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 1) })
	spray.Color = ColorSequence.new(Color3.new(1, 1, 1))
	spray.Parent = att
	local light = Instance.new("SpotLight")
	light.Range = 70
	light.Angle = 70
	light.Brightness = 2
	light.Enabled = false
	light.Parent = root
	return { def = def, track = trackDef, prep = tp, model = model, light = light, spray = spray, root = root }
end

-- Repère procédural posé avant l'arrivée du modèle Blender : à refaire avec lui.
local function outdated(model: Instance, name: string): boolean
	return model:GetAttribute("Procedural") == true and template(name) ~= nil
end

local function placeGroomer(g: Groomer, t: number, fx: number)
	local st = AmbientKit.groomer(g.def, g.track.length, t)
	local pt = TrackKit.pointAt(g.prep, st.s)
	local ahead = TrackKit.pointAt(g.prep, math.min(st.s + 4, g.track.length))
	local behind = TrackKit.pointAt(g.prep, math.max(st.s - 4, 0))
	local dxz = math.max(math.sqrt((ahead.x - behind.x) ^ 2 + (ahead.z - behind.z) ^ 2), 0.01)
	local pitch = math.atan2(ahead.y - behind.y, dxz) -- pente descendante positive
	local heading = math.atan2(pt.tx, pt.tz) + st.turn -- lacet : sens de la piste + demi-tour
	-- origine du modèle = centre de la base : pose au sol, légèrement inclinée selon la pente
	local cf = CFrame.new(pt.x, pt.y + 0.3, pt.z) * CFrame.Angles(0, heading, 0) * CFrame.Angles(if st.dir > 0 then pitch else -pitch, 0, 0)
	if g.model:IsA("Model") then
		local m = g.model :: Model
		if not m:GetAttribute("Procedural") then
			m:PivotTo(cf * CFrame.Angles(0, math.rad(DecorFit.placement("Dameuse").yaw), 0))
		else
			-- repère procédural : pièces disposées autour du corps
			m:PivotTo(cf * CFrame.new(0, 2.2, 0))
			local body = m.PrimaryPart :: BasePart
			local function put(name: string, offset: CFrame)
				local p = m:FindFirstChild(name)
				if p and p:IsA("BasePart") then
					p.CFrame = body.CFrame * offset
				end
			end
			put("Cab", CFrame.new(0, 3.6, -2))
			put("Blade", CFrame.new(0, -0.6, 9) * CFrame.Angles(math.rad(-8), 0, 0))
			put("TrackL", CFrame.new(-5.6, -0.8, 0))
			put("TrackR", CFrame.new(5.6, -0.8, 0))
		end
	end
	g.spray.Rate = if st.working and fx >= 0.1 then math.floor(22 * fx) else 0
	if g.light then
		g.light.Enabled = isNight()
	end
end

-- ===== Canons à neige =====
type Cannon = { c: any, pos: Vector3, yaw: number, model: Instance, jet: ParticleEmitter }
local cannons: { [string]: Cannon } = {}
local cannonDefs: { { c: any, pos: Vector3, yaw: number, id: string } } = {}

local function planAll()
	for _, id in ipairs(A.cannons.tracks) do
		local def = Tracks.get(id)
		local tp = def and prep(id)
		if def and tp then
			for _, c in ipairs(AmbientKit.planCannons(def, A.cannons)) do
				local w = TrackKit.worldPoint(tp, c.s, c.lateral)
				local gy = TrackKit.heightAt(tp, w.x, w.z)
				local center = TrackKit.worldPoint(tp, c.s, 0)
				table.insert(cannonDefs, {
					c = c,
					pos = Vector3.new(w.x, gy, w.z),
					yaw = math.atan2(center.x - w.x, center.z - w.z), -- la bouche regarde l'axe de la piste
					id = c.id,
				})
			end
		end
	end
end

local function buildCannon(d: { c: any, pos: Vector3, yaw: number, id: string }): Cannon
	local tpl = template("CanonNeige")
	local model: Instance
	local root: BasePart
	local base = CFrame.new(d.pos) * CFrame.Angles(0, d.yaw, 0)
	if tpl then
		local m = tpl:Clone()
		for _, p in ipairs(m:GetDescendants()) do
			if p:IsA("BasePart") then
				p.Anchored = true
				p.CanCollide = false
				p.CanQuery = false
				p.CanTouch = false
				p.CastShadow = false
			end
		end
		m:PivotTo(base * CFrame.Angles(0, math.rad(DecorFit.placement("CanonNeige").yaw), 0))
		m.Parent = folder
		model = m
		root = (m.PrimaryPart or m:FindFirstChildWhichIsA("BasePart", true)) :: BasePart
	else
		local m = Instance.new("Model")
		m.Name = "Canon_" .. d.id
		root = part(m, Vector3.new(4, 5, 4), Color3.fromRGB(110, 118, 128), Enum.Material.Metal, base * CFrame.new(0, 2.5, 0))
		part(m, Vector3.new(2, 2, 7), Color3.fromRGB(80, 86, 96), Enum.Material.Metal, base * CFrame.new(0, 7, 2) * CFrame.Angles(math.rad(-30), 0, 0))
		m.PrimaryPart = root
		m:SetAttribute("Procedural", true)
		m.Parent = folder
		model = m
	end
	local att = Instance.new("Attachment")
	att.Position = Vector3.new(0, 10, 4) -- bouche, côté piste
	att.CFrame = CFrame.new(0, 10, 4) * CFrame.Angles(math.rad(35), 0, 0)
	att.Parent = root
	local jet = Instance.new("ParticleEmitter")
	jet.Rate = 0
	jet.Texture = SNOW_DUST
	jet.LightInfluence = 1
	jet.Lifetime = NumberRange.new(1.6, 2.6)
	jet.Speed = NumberRange.new(26, 36)
	jet.SpreadAngle = Vector2.new(7, 7)
	jet.Acceleration = Vector3.new(0, -16, 0)
	jet.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 4) })
	jet.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
	jet.Color = ColorSequence.new(Color3.new(1, 1, 1))
	jet.LightEmission = 0.1
	jet.EmissionDirection = Enum.NormalId.Front
	jet.Parent = att
	return { c = d.c, pos = d.pos, yaw = d.yaw, model = model, jet = jet }
end

planAll()
folder:SetAttribute("Planned", #A.groomers + #cannonDefs) -- lu par World/WorldAuditClient

local lastCannonTick = 0
local CANNON_LIFE = 2.1 -- durée de vie moyenne d'une particule de jet (s) : Lifetime 1,6-2,6
local function step()
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	local camPos = cam.CFrame.Position
	local t = Workspace:GetServerTimeNow()
	local fx = effectScale()

	for i, def in ipairs(A.groomers) do
		local trackDef = Tracks.get(def.track)
		if trackDef then
			local tp = prep(def.track)
			if tp then
				local st = AmbientKit.groomer(def, trackDef.length, t)
				local pt = TrackKit.pointAt(tp, st.s)
				local dist = (Vector3.new(pt.x, pt.y, pt.z) - camPos).Magnitude
				local g = groomers[i]
				local near = dist < A.activeDistance.groomer * (if g then HYSTERESIS else 1)
				if near and not g then
					g = buildGroomer(i, def, trackDef, tp)
					groomers[i] = g
				elseif g and (not near or outdated(g.model, "Dameuse")) then
					g.model:Destroy()
					groomers[i] = nil
					g = nil
				end
				if g then
					placeGroomer(g, t, fx)
				end
			end
		end
	end

	-- canons : état recalculé à 4 Hz suffit (jets lissés par les particules)
	if t - lastCannonTick >= 0.25 then
		lastCannonTick = t
		local active = 0
		local budget = PerfBudget.Particles[PerfKit.decorQuality(player:GetAttribute("Ski_Quality"), player:GetAttribute("Ski_DecorCap"), 3)]
		local maxActive = math.min(math.floor(A.maxActiveCannons * fx + 0.5), budget.cannons) -- moins de canons quand les effets sont réduits
		local jets: { { jet: ParticleEmitter, rate: number } } = {}
		local sumLive = 0
		for _, d in ipairs(cannonDefs) do
			local existing = cannons[d.id]
			local near = (d.pos - camPos).Magnitude < A.activeDistance.cannon * (if existing then HYSTERESIS else 1)
			if near and not existing and active < maxActive then
				existing = buildCannon(d)
				cannons[d.id] = existing
			elseif existing and (not near or outdated(existing.model, "CanonNeige")) then
				existing.model:Destroy()
				cannons[d.id] = nil
				existing = nil
			end
			if existing and active >= maxActive then
				existing.model:Destroy() -- réglages abaissés : on retire l'excédent
				cannons[d.id] = nil
				existing = nil
			end
			if existing then
				active += 1
				local _on, power = AmbientKit.cannon(d.c, A.cannons, t)
				local rate = math.floor(90 * power * fx)
				table.insert(jets, { jet = existing.jet, rate = rate })
				sumLive += rate * CANNON_LIFE
			end
		end
		-- plafond global de particules vivantes : tous les jets sont réduits dans la même proportion
		local k = if sumLive > budget.maxLive then budget.maxLive / sumLive else 1
		for _, j in ipairs(jets) do
			j.jet.Rate = math.floor(j.rate * k)
		end
		Probe.gauge("ambient", "particles", math.min(sumLive, budget.maxLive))
	end
end
RunService.Heartbeat:Connect(function()
	local t0 = Probe.start()
	step()
	Probe.stop("ambient", t0)
end)
