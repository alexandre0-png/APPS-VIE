-- ModuleScript : ReplicatedStorage/Shared/PetAnim   (éclosion 3D + animations, d'après roblox/blender/animations/PetAnim.lua)
-- Animation PROCÉDURALE des pets Blender par NOM DE PIÈCE : aucune animation à téléverser, aucun rig. États : Idle (respiration, tête, queue, oreilles),
-- Walk (pattes en diagonale, balancement), Happy (saut + queue), Sleep (tête baissée), Hatch (sortie d'œuf : squash & stretch, 0,9 s).
-- Pièces reconnues (préfixe du nom avant « _ » ou « . ») : Corps, Tete, Queue*, Aile*, Ala*, Oreilles, Patte*, Pata*, Pierna*, Brazo*, Tentaculo*, Seg1..Seg9,
-- Cola, Cuello (+ alias anglais Body, Head, Tail, Wing, Ear, Leg, Foot, Arm, Neck). La pièce RACINE (PrimaryPart, ou opts.root) n'est jamais animée.
--
-- Deux parties :
--   1. PURE (testée hors Roblox, tests/hatch3d.luau) : PetAnim.prefix, PetAnim.role, PetAnim.pose, PetAnim.phase, PetAnim.worldState. Pas de service Roblox.
--   2. PILOTE (Roblox) : PetAnim.new(model, opts) -> objet { Play, SetSpeed, Step, Recapture, Destroy, state }.
--      opts.mode = "motor" (défaut, comportement d'origine : les WeldConstraint des pièces animées deviennent des Motor6D ; modèle non ancré soudé à la racine)
--               | "cframe" (pièces ANCRÉES déplacées directement : racine.CFrame * repos * pose ; marche dans un ViewportFrame et sur les pets du monde,
--                 ancrés par le serveur, sans toucher à la réplication : seul le client voit l'animation).
--      opts.manual = true : pas de connexion Heartbeat, l'appelant appelle :Step(dt) (un seul pilote pour tous les pets du monde).
--      opts.root = BasePart racine (défaut : model.PrimaryPart, sinon la plus grosse pièce).
-- Lua 5.x compatible (pas de +=, pas de continue, pas d'annotation de type) : la partie pure tourne aussi sous lupa (tools/run_tests.py).
local PetAnim = {}

PetAnim.HATCH_SECONDS = 0.9
PetAnim.STATES = { Idle = true, Walk = true, Happy = true, Sleep = true, Hatch = true }
PetAnim.WALK_SPEED = 1.5 -- studs/s horizontaux au-delà desquels un pet du monde « marche »
PetAnim.HAPPY_AFTER_BORN = 2.4 -- s : un pet qui vient d'éclore dans le monde joue Hatch puis Happy pendant ce temps

PetAnim.ROLE = {
	Tete = "head",
	Cabeza = "head",
	Cabeza2 = "head",
	Head = "head",
	Queue = "tail",
	Cola = "tail",
	Tail = "tail",
	Aile = "wing",
	Ala = "wing",
	AileOs = "wing",
	Wing = "wing",
	Oreilles = "ear",
	Oreille = "ear",
	Oreja = "ear",
	Ear = "ear",
	Patte = "leg",
	Pata = "leg",
	Pierna = "leg",
	Muslo = "leg",
	Leg = "leg",
	Foot = "leg",
	Brazo = "arm",
	Manga = "arm",
	Arm = "arm",
	Tentaculo = "tentacle",
	Tentacule = "tentacle",
	Tentacle = "tentacle",
	Cuello = "neck",
	Cou = "neck",
	Neck = "neck",
	Corps = "body",
	Cuerpo = "body",
	Torso = "body",
	Body = "body",
}

-- Préfixe du nom avant le premier « _ » ou « . » (« Patte_AV__FF0000 » -> « Patte », « Queue.001 » -> « Queue »).
function PetAnim.prefix(name)
	if type(name) ~= "string" then
		return ""
	end
	return string.match(name, "^[^_%.]+") or name
end

-- Rôle d'une pièce d'après son nom, ou nil (pièce non animée). Les suffixes de côté / numéro (PatteL, PatteR, Aile1, QueueBout) restent reconnus.
function PetAnim.role(name)
	local p = PetAnim.prefix(name)
	local r = PetAnim.ROLE[p]
	if r then
		return r
	end
	if string.match(p, "^Seg%d") then
		return "seg"
	end
	local stem = string.match(p, "^(%a-)[LRGD]?%d*$") -- « PatteL » -> « Patte », « Aile2 » -> « Aile »
	if stem and stem ~= "" and PetAnim.ROLE[stem] then
		return PetAnim.ROLE[stem]
	end
	local base = string.match(p, "^(%u%l+)") -- « QueueBout » -> « Queue », « FootL » -> « Foot »
	if base and PetAnim.ROLE[base] then
		return PetAnim.ROLE[base]
	end
	return nil
end

-- Phase de désynchronisation d'une pièce (gauche / droite, avant / arrière en diagonale) : x, z = position relative à la racine, n = rang de la pièce.
function PetAnim.phase(x, z, n)
	return ((x or 0) >= 0 and 0 or math.pi) + ((z or 0) >= 0 and 0 or math.pi) + (n or 0) * 0.13
end

local function sideOf(d)
	return (d.x or 0) >= 0 and 1 or -1
end

-- POSE PURE : décalage local d'une pièce (px, py, pz en studs ; rx, ry, rz en radians, ordre CFrame.Angles) pour un état, un rôle, un temps t (s)
-- et une description d = { x, idx, phase }. Jamais d'erreur : état ou rôle inconnu -> pose neutre. Amplitudes reprises du module Blender.
function PetAnim.pose(state, role, t, d)
	d = type(d) == "table" and d or {}
	t = (type(t) == "number" and t == t) and t or 0
	local idx, ph = d.idx or 0, d.phase or 0
	local px, py, pz, rx, ry, rz = 0, 0, 0, 0, 0, 0
	if state == "Idle" then
		if role == "body" then
			py = math.sin(t * 1.6) * 0.015
		elseif role == "head" or role == "neck" then
			rx, ry = math.sin(t * 0.9) * 0.05, math.sin(t * 0.6) * 0.12
		elseif role == "tail" or role == "seg" then
			ry = math.sin(t * 2 + idx * 0.5) * 0.25
		elseif role == "ear" then
			rx = math.max(0, math.sin(t * 3 + ph)) * 0.12
		elseif role == "wing" then
			rz = math.sin(t * 1.2) * 0.06 * sideOf(d)
		elseif role == "tentacle" then
			rx, rz = math.sin(t * 1.5 + ph) * 0.1, math.sin(t * 1.1 + ph) * 0.1
		end
	elseif state == "Walk" then
		local w = t * 8
		if role == "leg" or role == "arm" then
			rx = math.sin(w + ph) * 0.55
		elseif role == "body" then
			py, rz = math.abs(math.sin(w)) * 0.03, math.sin(w) * 0.04
		elseif role == "head" or role == "neck" then
			rx = math.sin(w * 2) * 0.04
		elseif role == "tail" or role == "seg" then
			ry = math.sin(w + idx * 0.6) * 0.35
		elseif role == "wing" then
			rz = math.sin(w * 1.5) * 0.25 * sideOf(d)
		elseif role == "tentacle" then
			rx = math.sin(w + ph) * 0.3
		end
	elseif state == "Happy" then
		if role == "body" then
			py, rz = math.abs(math.sin(t * 6)) * 0.12, math.sin(t * 6) * 0.06
		elseif role == "tail" or role == "seg" then
			ry = math.sin(t * 14 + idx * 0.4) * 0.6
		elseif role == "wing" then
			rz = math.sin(t * 14) * 0.5 * sideOf(d)
		elseif role == "ear" or role == "head" then
			rx = math.sin(t * 6) * 0.12
		elseif role == "leg" then
			rx = math.sin(t * 6 + ph) * 0.2
		end
	elseif state == "Sleep" then
		if role == "body" then
			py = -0.02 + math.sin(t * 0.8) * 0.01
		elseif role == "head" or role == "neck" then
			rx = 0.35
		elseif role == "ear" then
			rx = 0.3
		end
	elseif state == "Hatch" then
		local k = math.min(1, math.max(0, t / PetAnim.HATCH_SECONDS))
		if role == "body" then
			py, rx = (1 - k) * -0.1, math.sin(k * 20) * 0.15 * (1 - k)
		elseif role == "head" or role == "neck" then
			rx = -(1 - k) * 0.6
		end
	end
	return px, py, pz, rx, ry, rz
end

-- Rebond global (racine) propre à l'état Happy : hauteur en studs (multipliée par la taille du pet par l'appelant). Pur.
function PetAnim.rootHop(state, t)
	if state == "Happy" then
		return math.abs(math.sin((t or 0) * 6)) * 0.12
	end
	return 0
end

-- ÉTAT D'UN PET DU MONDE (pur) : info = { speed (studs/s horizontaux), bornAgo (s depuis l'éclosion ou nil), night (booléen) }.
-- Hatch pendant HATCH_SECONDS après l'éclosion, puis Happy jusqu'à HAPPY_AFTER_BORN ; Walk au-delà de WALK_SPEED ; Sleep la nuit ; sinon Idle.
function PetAnim.worldState(info)
	info = type(info) == "table" and info or {}
	local born = info.bornAgo
	if type(born) == "number" and born >= 0 then
		if born < PetAnim.HATCH_SECONDS then
			return "Hatch"
		elseif born < PetAnim.HAPPY_AFTER_BORN then
			return "Happy"
		end
	end
	if type(info.speed) == "number" and info.speed > PetAnim.WALK_SPEED then
		return "Walk"
	end
	if info.night == true then
		return "Sleep"
	end
	return "Idle"
end

-- Nuit d'après l'heure de Lighting (ClockTime) : avant 6 h ou après 19 h 30.
function PetAnim.isNight(clock)
	return type(clock) == "number" and (clock < 6 or clock >= 19.5)
end

---------------------------------------------------------------- Pilote (Roblox uniquement)
PetAnim.__index = PetAnim

local function biggest(model)
	local best, vol = nil, -1
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") then
			local v = p.Size.X * p.Size.Y * p.Size.Z
			if v > vol then
				best, vol = p, v
			end
		end
	end
	return best
end

function PetAnim.new(model, opts)
	opts = type(opts) == "table" and opts or {}
	local self = setmetatable({}, PetAnim)
	self.model = model
	self.mode = opts.mode == "cframe" and "cframe" or "motor"
	self.root = opts.root or model.PrimaryPart or biggest(model)
	self.state = "Idle"
	self.t = 0
	self.speed = 1
	self.parts = {}
	if self.root == nil then
		return self -- modèle vide : objet inerte (Step ne fait rien)
	end
	self:Recapture()
	if not opts.manual then
		local RunService = game:GetService("RunService")
		self.conn = RunService.Heartbeat:Connect(function(dt)
			self:Step(dt)
		end)
	end
	return self
end

-- (Re)mesure la pose de repos de chaque pièce animée par rapport à la racine (à appeler si le modèle a été remis à l'échelle).
function PetAnim:Recapture()
	for _, d in ipairs(self.parts) do
		if d.m then
			pcall(function()
				d.m:Destroy()
			end)
		end
	end
	self.parts = {}
	local root = self.root
	local n = 0
	for _, p in ipairs(self.model:GetDescendants()) do
		if p:IsA("BasePart") and p ~= root then
			local role = PetAnim.role(p.Name)
			if role then
				local rest = root.CFrame:ToObjectSpace(p.CFrame)
				local rel = rest.Position
				n = n + 1
				local d = { p = p, role = role, rest = rest, x = rel.X, z = rel.Z, phase = PetAnim.phase(rel.X, rel.Z, n), idx = tonumber(string.match(PetAnim.prefix(p.Name), "%d+$")) or 0 }
				if self.mode == "motor" then
					for _, w in ipairs(p:GetChildren()) do
						if w:IsA("WeldConstraint") then
							w:Destroy()
						end
					end
					local m = Instance.new("Motor6D")
					m.Part0 = root
					m.Part1 = p
					m.C0 = rest
					m.C1 = CFrame.new()
					m.Parent = p
					d.m = m
				end
				self.parts[#self.parts + 1] = d
			end
		end
	end
	self.rootSize = root.Size
end

function PetAnim:Play(state)
	if PetAnim.STATES[state] and state ~= self.state then
		self.state = state
		self.t = 0
	end
end

function PetAnim:SetSpeed(s)
	if type(s) == "number" and s == s then
		self.speed = s
	end
end

function PetAnim:Step(dt)
	if self.dead or self.root == nil then
		return
	end
	self.t = self.t + (dt or 0) * self.speed
	local t, st = self.t, self.state
	local rootCf = self.root.CFrame
	for _, d in ipairs(self.parts) do
		local px, py, pz, rx, ry, rz = PetAnim.pose(st, d.role, t, d)
		local cf = CFrame.new(px, py, pz) * CFrame.Angles(rx, ry, rz)
		if d.m then
			d.m.Transform = cf
		elseif d.p.Parent then
			d.p.CFrame = rootCf * d.rest * cf
		end
	end
end

-- Remet la pose de repos (mode cframe) puis libère tout ; en mode motor, les Motor6D créés sont détruits.
function PetAnim:Destroy()
	if self.dead then
		return
	end
	self.dead = true
	if self.conn then
		self.conn:Disconnect()
		self.conn = nil
	end
	for _, d in ipairs(self.parts) do
		if d.m then
			pcall(function()
				d.m:Destroy()
			end)
		elseif self.root and d.p.Parent then
			pcall(function()
				d.p.CFrame = self.root.CFrame * d.rest
			end)
		end
	end
	self.parts = {}
end

return PetAnim
