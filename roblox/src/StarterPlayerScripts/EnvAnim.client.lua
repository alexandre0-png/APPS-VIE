-- LocalScript : StarterPlayer/StarterPlayerScripts/EnvAnim (lot 25 : environnement vivant ; P3-6 eau vivante, P3-8 animations d'environnement).
-- Hôte Roblox de ReplicatedStorage/EnvAnim (pur, testé) : lit et écrit les objets réels, rien d'autre. CLIENT seulement, rien n'est répliqué.
--   * Décor : CFrame d'objets EXISTANTS (herbe GfxTuft, fleurs, feuillage Leaves, drapeaux, auvents, paille), rotation autour d'un pivot ;
--     CFrame d'origine remise EXACTEMENT hors rayon, en pause (attribut EnvAnimOff sur workspace) et à l'arrêt. Aucune Part de carte ajoutée.
--   * Eau : Texture des surfaces d'eau qui défile (OffsetStudsU / V), reflet qui varie (+-0,04) ; éclaboussure + anneau à l'entrée / sortie de
--     l'eau des joueurs et des pets suiveurs, sillage en nageant vite (détection par MapGeo : ponts et pontons ignorés).
--   * Particules : au plus 5 émetteurs (3 sur mobile) portés par des Attachments du Terrain (aucune Part) : éclaboussure, pollen / lucioles,
--     poussière sous les pas, fumée de cheminée, brume de fontaine / cascade. Anneaux : au plus 6 Parts locales (4 sur mobile), sans collision.
-- UNE seule boucle (Heartbeat limité à 20 Hz, 10 Hz sur mobile ou qualité basse), seulement près de la caméra (90 / 55 studs). Aucune PointLight.
-- Config.ENV_ANIM.enabled = false : le script s'arrête AVANT toute connexion. Une erreur arrête proprement (tout est remis en place).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")
local CollectionService = game:GetService("CollectionService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local EnvAnim = require(Shared:WaitForChild("EnvAnim"))

local cfg = EnvAnim.cfg(Config)
if not cfg.enabled then
	return
end

local function lowQuality()
	if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
		return true
	end
	local ok, level = pcall(function()
		return UserSettings():GetService("UserGameSettings").SavedQualityLevel.Value
	end)
	return ok and type(level) == "number" and level >= 1 and level <= 3
end
local low = lowQuality()

local G = nil
do
	local ok, MapGeo = pcall(function()
		return require(Shared:WaitForChild("MapGeo"))
	end)
	if ok and MapGeo then
		local okG, geo = pcall(MapGeo.new, Config)
		if okG then
			G = geo
		end
	end
end

local player = Players.LocalPlayer
local folder = Instance.new("Folder")
folder.Name = "EnvAnimFx"
folder.Parent = workspace

local function num(v, d)
	return (type(v) == "number" and v == v) and v or d
end

---------------------------------------------------------------- réglages des émetteurs (textures intégrées de Roblox)
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local SPARK = "rbxasset://textures/particles/sparkles_main.dds"
local function seq(a, b)
	return NumberSequence.new({ NumberSequenceKeypoint.new(0, a), NumberSequenceKeypoint.new(1, b) })
end
local EMIT = {
	smoke = { tex = SMOKE, rate = 3, life = { 3, 5 }, speed = { 1.5, 2.5 }, spread = 12, size = { 1.2, 4 }, alpha = { 0.55, 1 }, color = { 205, 200, 196 }, accel = { 0.6, 0.4, 0.3 }, light = 0 },
	mist = { tex = SMOKE, rate = 4, life = { 1.5, 2.5 }, speed = { 0.6, 1.2 }, spread = 70, size = { 1.5, 3.5 }, alpha = { 0.75, 1 }, color = { 225, 240, 255 }, accel = { 0, 0.3, 0 }, light = 0.1 },
	pollen = { tex = SPARK, rate = 2.5, life = { 4, 6 }, speed = { 0.3, 0.8 }, spread = 180, size = { 0.15, 0.1 }, alpha = { 0.3, 1 }, color = { 255, 236, 150 }, accel = { 0.2, 0.05, 0.15 }, light = 0.3 },
	fireflies = { tex = SPARK, rate = 2, life = { 3, 5 }, speed = { 0.4, 1 }, spread = 180, size = { 0.3, 0.2 }, alpha = { 0.1, 1 }, color = { 200, 255, 120 }, accel = { 0, 0.1, 0 }, light = 1 },
	dust = { tex = SMOKE, rate = 10, life = { 0.5, 0.9 }, speed = { 1, 2 }, spread = 60, size = { 0.5, 1.4 }, alpha = { 0.6, 1 }, color = { 190, 170, 130 }, accel = { 0, 0.5, 0 }, light = 0 },
	splash = { tex = SMOKE, rate = 0, life = { 0.5, 0.8 }, speed = { 6, 10 }, spread = 35, size = { 0.6, 0.2 }, alpha = { 0.2, 1 }, color = { 220, 240, 255 }, accel = { 0, -30, 0 }, light = 0.2 },
}

---------------------------------------------------------------- hôte du directeur
local host = {}
local flowLocal = setmetatable({}, { __mode = "k" }) -- eau -> { lu, lv, speed }

function host.camera()
	local cam = workspace.CurrentCamera
	if not cam then
		return nil
	end
	local p = cam.CFrame.Position
	if type(p.X) ~= "number" then
		return nil
	end
	return { x = p.X, y = p.Y, z = p.Z }
end
function host.clock()
	return num(Lighting.ClockTime, 14)
end
function host.alive(obj)
	return obj.Parent ~= nil
end
function host.read(obj)
	return obj.CFrame
end
function host.write(obj, rest, m)
	local pv = Vector3.new(m.pivot.x, m.pivot.y, m.pivot.z)
	local cf = CFrame.new(pv) * CFrame.fromAxisAngle(Vector3.new(m.axis.x, m.axis.y, m.axis.z), m.angle) * CFrame.new(-pv) * rest
	obj.CFrame = cf
	return cf.Position
end
function host.restore(obj, rest)
	obj.CFrame = rest
end
function host.moved(obj, written)
	return (obj.Position - written).Magnitude > 0.05
end

function host.waterRead(w)
	local rest = { refl = w.Reflectance, tex = {} }
	for _, c in ipairs(w:GetChildren()) do
		if c:IsA("Texture") then
			rest.tex[#rest.tex + 1] = { t = c, u = c.OffsetStudsU, v = c.OffsetStudsV }
		end
	end
	return rest
end
function host.waterWrite(w, rest, info, t, refl)
	w.Reflectance = math.clamp(num(rest.refl, 0) + refl, 0, 1)
	local f = flowLocal[w]
	if f and f.speed > 0 then
		for _, r in ipairs(rest.tex) do
			local tx = r.t
			if tx.Parent then
				local su, sv = math.max(0.1, num(tx.StudsPerTileU, 10)), math.max(0.1, num(tx.StudsPerTileV, 10))
				tx.OffsetStudsU = (r.u + f.lu * f.speed * t) % su
				tx.OffsetStudsV = (r.v + f.lv * f.speed * t) % sv
			end
		end
	end
end
function host.waterRestore(w, rest)
	w.Reflectance = rest.refl
	for _, r in ipairs(rest.tex) do
		if r.t.Parent then
			r.t.OffsetStudsU = r.u
			r.t.OffsetStudsV = r.v
		end
	end
end

function host.emitterMake()
	local att = Instance.new("Attachment")
	att.Name = "EnvAnimEmitter"
	att.Parent = workspace.Terrain
	local pe = Instance.new("ParticleEmitter")
	pe.Enabled = false
	pe.Parent = att
	return { att = att, pe = pe }
end
function host.emitterSet(e, kind)
	local s = EMIT[kind] or EMIT.mist
	local pe = e.pe
	pe.Texture = s.tex
	pe.Rate = s.rate
	pe.Lifetime = NumberRange.new(s.life[1], s.life[2])
	pe.Speed = NumberRange.new(s.speed[1], s.speed[2])
	pe.SpreadAngle = Vector2.new(s.spread, s.spread)
	pe.Size = seq(s.size[1], s.size[2])
	pe.Transparency = seq(s.alpha[1], s.alpha[2])
	pe.Color = ColorSequence.new(Color3.fromRGB(s.color[1], s.color[2], s.color[3]))
	pe.Acceleration = Vector3.new(s.accel[1], s.accel[2], s.accel[3])
	pe.LightEmission = s.light
	pe.EmissionDirection = Enum.NormalId.Top
end
function host.emitterPlace(e, x, y, z, on)
	e.att.Position = Vector3.new(x, y, z) -- Terrain au repère monde : Position = position monde
	e.pe.Enabled = on
end
function host.emitterBurst(e, x, y, z, n)
	e.att.Position = Vector3.new(x, y, z)
	e.pe:Emit(n)
end
function host.emitterDestroy(e)
	e.att:Destroy()
end

function host.ringMake()
	local p = Instance.new("Part")
	p.Name = "EnvAnimRing"
	p.Shape = Enum.PartType.Cylinder
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Locked = true
	p.Material = Enum.Material.SmoothPlastic
	p.Color = Color3.fromRGB(235, 248, 255)
	p.Transparency = 1
	p.Size = Vector3.new(0.1, 1, 1)
	p.CFrame = CFrame.new(0, -500, 0)
	p.Parent = folder
	return p
end
local FLAT = CFrame.Angles(0, 0, math.pi / 2)
function host.ringSet(r, x, y, z, size, alpha)
	r.Size = Vector3.new(0.08, size, size)
	r.CFrame = CFrame.new(x, y + 0.06, z) * FLAT
	r.Transparency = alpha
end
function host.ringHide(r)
	r.Transparency = 1
	r.CFrame = CFrame.new(0, -500, 0)
end
function host.ringDestroy(r)
	r:Destroy()
end

-- Joueurs et pets suiveurs (vitesse horizontale estimée d'une image à l'autre pour les pets).
local lastPos = setmetatable({}, { __mode = "k" })
local followers = workspace:FindFirstChild("Followers")
local function rootOf(p)
	local ch = p.Character
	return ch and ch:FindFirstChild("HumanoidRootPart"), ch and ch:FindFirstChildOfClass("Humanoid")
end
local function footOf(root, hum)
	return root.Position.Y - (hum and num(hum.HipHeight, 2) or 2) - root.Size.Y / 2
end
function host.entities()
	local out = {}
	for _, p in ipairs(Players:GetPlayers()) do
		local root, hum = rootOf(p)
		if root then
			local pos, v = root.Position, root.AssemblyLinearVelocity
			local sp = math.sqrt(v.X * v.X + v.Z * v.Z)
			out[#out + 1] = { key = p, x = pos.X, z = pos.Z, footY = footOf(root, hum), speed = sp, dx = sp > 0.1 and v.X / sp or 0, dz = sp > 0.1 and v.Z / sp or 0 }
		end
	end
	followers = followers or workspace:FindFirstChild("Followers")
	if followers then
		local now = os.clock()
		for _, m in ipairs(followers:GetChildren()) do
			if m:IsA("Model") then
				local box, ext = m:GetBoundingBox() -- bas réel du modèle (pivot au bas + FOLLOW_LIFT pour les modèles Blender, au centre sinon)
				local pos = box.Position
				local lp = lastPos[m]
				local sp, dx, dz = 0, 0, 0
				if lp and now > lp.t then
					local vx, vz = (pos.X - lp.x) / (now - lp.t), (pos.Z - lp.z) / (now - lp.t)
					sp = math.sqrt(vx * vx + vz * vz)
					if sp > 0.1 then
						dx, dz = vx / sp, vz / sp
					end
				end
				lastPos[m] = { x = pos.X, z = pos.Z, t = now }
				out[#out + 1] = { key = m, x = pos.X, z = pos.Z, footY = pos.Y - ext.Y / 2, speed = sp, dx = dx, dz = dz }
			end
		end
	end
	return out
end
function host.localState()
	local root, hum = rootOf(player)
	if not root then
		return nil
	end
	local pos, v = root.Position, root.AssemblyLinearVelocity
	return { x = pos.X, y = pos.Y, z = pos.Z, footY = footOf(root, hum), speed = math.sqrt(v.X * v.X + v.Z * v.Z), floor = hum and tostring(hum.FloorMaterial) or nil }
end

local director = EnvAnim.newDirector(Config, host, low, G)
local caps = director.caps

---------------------------------------------------------------- repérage des objets (par tranches, dans la boucle)
local W = cfg.water
local srcNames = cfg.sources.names or {}
local queue, qi = {}, 1
local function interesting(inst)
	local n = inst.Name
	return cfg.names[n] ~= nil or (W.names and W.names[n]) or srcNames[n] ~= nil
end
local function enqueue(inst)
	if inst:IsA("BasePart") and interesting(inst) then
		queue[#queue + 1] = inst
	end
end

-- Pivot d'un drapeau : bord vertical le plus proche d'un mât voisin (Part dont le nom contient Pole ou Post), sinon bord « -long ».
local function flagPivot(part)
	local s, cf = part.Size, part.CFrame
	local axis = s.X >= s.Z and cf.RightVector or cf.LookVector
	local half = math.max(s.X, s.Z) / 2
	local a, b = part.Position - axis * half, part.Position + axis * half
	local best, pick = math.huge, a
	local parent = part.Parent
	if parent then
		for _, c in ipairs(parent:GetChildren()) do
			if c ~= part and c:IsA("BasePart") and (c.Name:find("Pole") or c.Name:find("Post")) then
				for _, e in ipairs({ a, b }) do
					local d = (Vector3.new(c.Position.X, e.Y, c.Position.Z) - e).Magnitude
					if d < best and d < 6 then
						best, pick = d, e
					end
				end
			end
		end
	end
	return { x = pick.X, y = pick.Y, z = pick.Z }
end

local function under(inst, root) -- inst est-il dans root ? (remontée bornée des parents)
	local p = inst.Parent
	for _ = 1, 40 do
		if p == nil then
			return false
		end
		if p == root then
			return true
		end
		p = p.Parent
	end
	return false
end

-- Lot 26 : une pièce d'un PET (base « Bob », suiveur, visage procédural) n'est jamais animée ici, même si son nom ressemble à du décor
-- (« Leaves » d'un pet plante...) : le modèle entier est déjà déplacé par la respiration / le suivi / le regard, et ses pièces par PetAnimWorld.
local PET_TAGS = { "Bob", "Follower", "PetFace" }
local function inPet(inst)
	local p = inst.Parent
	for _ = 1, 12 do
		if p == nil or p == workspace then
			return false
		end
		if p:IsA("Model") then
			for _, tag in ipairs(PET_TAGS) do
				if CollectionService:HasTag(p, tag) then
					return true
				end
			end
		end
		p = p.Parent
	end
	return false
end

local function consider(inst)
	if not inst.Parent or under(inst, folder) or (followers and under(inst, followers)) or inPet(inst) then
		return
	end
	local n, pos, size = inst.Name, inst.Position, inst.Size
	if W.names and W.names[n] then
		local fx, fz, speed = EnvAnim.flowAt(cfg, Config, n, pos.X, pos.Z)
		local cf = inst.CFrame
		local rv, lv = cf.RightVector, cf.LookVector
		flowLocal[inst] = { lu = fx * rv.X + fz * rv.Z, lv = fx * lv.X + fz * lv.Z, speed = speed } -- U ~ axe X local, V ~ axe Z local (à valider en Studio)
		director.addWater(inst, { name = n, x = pos.X, y = pos.Y, z = pos.Z, r = math.max(size.X, size.Z) / 2 })
		return
	end
	if srcNames[n] then
		director.addSource(inst, { kind = srcNames[n], x = pos.X, y = pos.Y + size.Y / 2 + 0.4, z = pos.Z })
		return
	end
	if not inst.Anchored then
		return
	end
	local kind = EnvAnim.classify(cfg, n, size)
	if kind then
		local info = { kind = kind, x = pos.X, y = pos.Y, z = pos.Z, h = size.Y, drop = num(cfg.drop[n], 0) }
		if kind == "flag" then
			info.pivot = flagPivot(inst)
		elseif kind == "cloth" then
			info.pivot = { x = pos.X, y = pos.Y, z = pos.Z }
		end
		director.addCandidate(inst, info)
	end
end

-- Sources fixes de la carte (MapGeo / Config.Map2) : brume de la fontaine et du pied de la cascade.
do
	local M = Config.Map2
	if type(M) == "table" then
		if cfg.sources.fountain and type(M.fountain) == "table" then
			director.addSource("fountain", { kind = "mist", x = M.fountain.x, y = EnvAnim.surfaceY(cfg, "Fountain") + 0.6, z = M.fountain.z })
		end
		if cfg.sources.waterfall and type(M.waterfall) == "table" and type(M.castle) == "table" then
			director.addSource("waterfall", { kind = "mist", x = M.waterfall.x, y = EnvAnim.surfaceY(cfg, nil) + 0.4, z = M.castle.z1 + 2 })
		end
	end
end

for _, d in ipairs(workspace:GetDescendants()) do
	enqueue(d)
end
local addConn = workspace.DescendantAdded:Connect(function(d)
	enqueue(d)
end)

local sweepKeys, sweepAt = nil, 0
local function sweep()
	-- objets détruits ou sortis du streaming : retirés par petites tranches (pas de fuite dans les tables du directeur)
	if not sweepKeys then
		sweepKeys = {}
		for obj in pairs(director.items) do
			sweepKeys[#sweepKeys + 1] = obj
		end
		for obj in pairs(director.waters) do
			sweepKeys[#sweepKeys + 1] = obj
		end
		sweepAt = 1
	end
	for _ = 1, 100 do
		local obj = sweepKeys[sweepAt]
		if obj == nil then
			sweepKeys = nil
			return
		end
		sweepAt = sweepAt + 1
		if obj.Parent == nil then
			director.removeCandidate(obj)
			director.waters[obj] = nil
		end
	end
end

local function tick()
	if workspace:GetAttribute("EnvAnimOff") == true then
		director.pause()
		return
	end
	director.resume()
	local stop = math.min(#queue, qi + caps.scanPerTick - 1)
	for i = qi, stop do
		consider(queue[i])
	end
	qi = stop + 1
	if qi > #queue then
		queue, qi = {}, 1
	end
	sweep()
	director.step(os.clock())
end

local conn
local acc = 0
local function shutdown(reason)
	if conn then
		conn:Disconnect()
	end
	addConn:Disconnect()
	pcall(director.stop)
	folder:Destroy()
	if reason then
		warn("[EnvAnim] désactivé : " .. tostring(reason))
	end
end
conn = RunService.Heartbeat:Connect(function(dt)
	acc = acc + num(dt, 0)
	if acc < caps.dt then
		return
	end
	acc = 0
	local ok, err = pcall(tick)
	if not ok then
		shutdown(err)
	end
end)
