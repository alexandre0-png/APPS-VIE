--!strict
-- PetAnim : animation procedurale des pets Blender v2 par NOM DE PIECE (aucune animation a uploader, aucun rig).
-- Usage : local a = PetAnim.new(model); a:Play("Idle"); a:SetSpeed(1); ... a:Destroy()
-- Etats : Idle (respiration, tete, queue, oreilles), Walk (pattes en diagonale, balancement), Happy (saut + queue), Sleep, Hatch (sortie d'oeuf : squash & stretch).
-- Hypothese : modele = MeshParts soudes (WeldConstraint) a model.PrimaryPart ; devant = -Z. Le module remplace les welds des pieces animees par des Motor6D.
-- Pieces reconnues (prefixe du nom) : Corps, Tete, Queue*, Aile*, Ala*, Oreilles, Patte*, Pata*, Pierna*, Brazo*, Tentaculo*, Seg1..Seg9, Cola, Cuello.
local RunService = game:GetService("RunService")
local PetAnim = {}
PetAnim.__index = PetAnim

local function prefix(name: string): string return (string.match(name, "^[^_%.]+") or name) end
local ROLE = { Tete = "head", Cabeza = "head", Cabeza2 = "head", Queue = "tail", Cola = "tail", Aile = "wing", Ala = "wing", AileOs = "wing", Oreilles = "ear", Oreja = "ear",
	Patte = "leg", Pata = "leg", Pierna = "leg", Muslo = "leg", Brazo = "arm", Manga = "arm", Tentaculo = "tentacle", Cuello = "neck", Corps = "body", Cuerpo = "body", Torso = "body" }

function PetAnim.new(model: Model)
	local self = setmetatable({}, PetAnim)
	self.model = model; self.root = model.PrimaryPart :: BasePart; self.state = "Idle"; self.t = 0; self.speed = 1; self.parts = {}
	local side = 0
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") and p ~= self.root then
			local name = prefix(p.Name); local role = ROLE[name] or (string.match(name, "^Seg%d") and "seg") or nil
			if role then
				for _, w in p:GetChildren() do if w:IsA("WeldConstraint") then w:Destroy() end end
				local m = Instance.new("Motor6D"); m.Part0 = self.root; m.Part1 = p; m.C0 = self.root.CFrame:ToObjectSpace(p.CFrame); m.C1 = CFrame.new(); m.Parent = p
				local rel = self.root.CFrame:ToObjectSpace(p.CFrame).Position
				side += 1
				table.insert(self.parts, { m = m, role = role, x = rel.X, z = rel.Z, phase = (rel.X >= 0 and 0 or math.pi) + (rel.Z >= 0 and 0 or math.pi) + side * .13, idx = tonumber(string.match(name, "%d+$")) or 0 })
			end
		end
	end
	self.conn = RunService.Heartbeat:Connect(function(dt) self:_step(dt) end)
	return self
end
function PetAnim:Play(state: string) self.state = state; self.t = 0 end
function PetAnim:SetSpeed(s: number) self.speed = s end
function PetAnim:Destroy() self.conn:Disconnect(); for _, d in self.parts do d.m:Destroy() end end

function PetAnim:_step(dt: number)
	self.t += dt * self.speed; local t, st = self.t, self.state
	local bob, rootRot = 0, CFrame.identity
	for _, d in self.parts do
		local cf = CFrame.identity
		if st == "Idle" then
			if d.role == "body" then cf = CFrame.new(0, math.sin(t * 1.6) * .015, 0)
			elseif d.role == "head" or d.role == "neck" then cf = CFrame.Angles(math.sin(t * .9) * .05, math.sin(t * .6) * .12, 0)
			elseif d.role == "tail" or d.role == "seg" then cf = CFrame.Angles(0, math.sin(t * 2 + d.idx * .5) * .25, 0)
			elseif d.role == "ear" then cf = CFrame.Angles(math.max(0, math.sin(t * 3 + d.phase)) * .12, 0, 0)
			elseif d.role == "wing" then cf = CFrame.Angles(0, 0, math.sin(t * 1.2) * .06 * (d.x >= 0 and 1 or -1))
			elseif d.role == "tentacle" then cf = CFrame.Angles(math.sin(t * 1.5 + d.phase) * .1, 0, math.sin(t * 1.1 + d.phase) * .1) end
		elseif st == "Walk" then
			local w = t * 8
			if d.role == "leg" or d.role == "arm" then cf = CFrame.Angles(math.sin(w + d.phase) * .55, 0, 0)
			elseif d.role == "body" then cf = CFrame.new(0, math.abs(math.sin(w)) * .03, 0) * CFrame.Angles(0, 0, math.sin(w) * .04)
			elseif d.role == "head" or d.role == "neck" then cf = CFrame.Angles(math.sin(w * 2) * .04, 0, 0)
			elseif d.role == "tail" or d.role == "seg" then cf = CFrame.Angles(0, math.sin(w + d.idx * .6) * .35, 0)
			elseif d.role == "wing" then cf = CFrame.Angles(0, 0, math.sin(w * 1.5) * .25 * (d.x >= 0 and 1 or -1))
			elseif d.role == "tentacle" then cf = CFrame.Angles(math.sin(w + d.phase) * .3, 0, 0) end
		elseif st == "Happy" then
			local j = math.abs(math.sin(t * 6))
			if d.role == "body" then cf = CFrame.new(0, j * .12, 0) * CFrame.Angles(0, 0, math.sin(t * 6) * .06)
			elseif d.role == "tail" or d.role == "seg" then cf = CFrame.Angles(0, math.sin(t * 14 + d.idx * .4) * .6, 0)
			elseif d.role == "wing" then cf = CFrame.Angles(0, 0, math.sin(t * 14) * .5 * (d.x >= 0 and 1 or -1))
			elseif d.role == "ear" or d.role == "head" then cf = CFrame.Angles(math.sin(t * 6) * .12, 0, 0)
			elseif d.role == "leg" then cf = CFrame.Angles(math.sin(t * 6 + d.phase) * .2, 0, 0) end
		elseif st == "Sleep" then
			if d.role == "body" then cf = CFrame.new(0, -.02 + math.sin(t * .8) * .01, 0) elseif d.role == "head" or d.role == "neck" then cf = CFrame.Angles(.35, 0, 0)
			elseif d.role == "ear" then cf = CFrame.Angles(.3, 0, 0) end
		elseif st == "Hatch" then
			local k = math.clamp(t / .9, 0, 1); local sq = 1 + math.sin(k * math.pi * 3) * .12 * (1 - k)
			if d.role == "body" then cf = CFrame.new(0, (1 - k) * -.1, 0) * CFrame.Angles(math.sin(k * 20) * .15 * (1 - k), 0, 0) end
			if d.role == "head" or d.role == "neck" then cf = CFrame.Angles(-(1 - k) * .6, 0, 0) end
		end
		d.m.Transform = cf
	end
end
return PetAnim
