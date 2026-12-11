--!strict
-- PetAnim : animation procedurale des pets Blender v2 par NOM DE PIECE (aucune animation a uploader, aucun rig).
-- Usage : local a = PetAnim.new(model); a:Play("Idle"); a:SetSpeed(1); ... a:Destroy()
-- Etats : Idle (respiration, tete, queue, oreilles), Walk (pattes en diagonale, balancement), Happy (saut + queue), Sleep, Hatch (sortie d'oeuf : squash & stretch),
--   + combat : Attack1 (melee), Attack2 (special), Hurt (degat subi), Faint (K.O., pose tenue jusqu'au prochain Play). Attack1/Attack2/Hurt durent 0,4 a 1,2 s puis
--   repassent seuls a Idle (pose de repos garantie) ; callback optionnel a:OnFinished = function(etat). Courbes pures : PetAnimCurves ; espece -> famille : PetAnimMap.
-- Usage combat : local a = PetAnim.new(model, "pet_chat"); a:Play("Attack1") ; a:Play("Attack2", "howl") (variante optionnelle) ; a:Play("Hurt") ; a:Play("Faint") ; a:Play("Idle") (reveil).
-- Hors combat : IdleBreath/IdleLook/IdleTic (gigues d'Idle one-shot, a:AutoIdle = true pour les declencher seules), Defend (garde/esquive/bouclier), Run/Fly/Swim (boucles ; a:Stop() = arret doux,
--   a:PlayMove() = deplacement naturel de l'espece), Jump, Land, Getup (relevement progressif ; a:Play("Idle") depuis Faint passe par Getup). Courbes pures : PetAnimMotion.
-- Hypothese : modele = MeshParts soudes (WeldConstraint) a model.PrimaryPart ; devant = -Z. Le module remplace les welds des pieces animees par des Motor6D.
-- Pieces reconnues (prefixe du nom) : Corps, Tete, Queue*, Aile*, Ala*, Oreilles, Patte*, Pata*, Pierna*, Brazo*, Tentaculo*, Seg1..Seg9, Cola, Cuello.
local RunService = game:GetService("RunService")
local Curves = require(script.Parent:WaitForChild("PetAnimCurves"))
local Map = require(script.Parent:WaitForChild("PetAnimMap"))
local Motion = require(script.Parent:WaitForChild("PetAnimMotion"))
Motion.bind(Curves)
local PetAnim = {}
PetAnim.__index = PetAnim
local COMBAT = { Attack1 = true, Attack2 = true, Hurt = true, Faint = true }
-- Refuses pendant Faint / Getup (le pet doit d'abord se relever) : combat + Defend.
local REFUSED_DOWN = { Attack1 = true, Attack2 = true, Hurt = true, Defend = true }
local FIDGETS = { "IdleBreath", "IdleLook", "IdleTic" }

local function prefix(name: string): string return (string.match(name, "^[^_%.]+") or name) end
local ROLE = { Tete = "head", Cabeza = "head", Cabeza2 = "head", Queue = "tail", Cola = "tail", Aile = "wing", Ala = "wing", AileOs = "wing", Oreilles = "ear", Oreja = "ear",
	Patte = "leg", Pata = "leg", Pierna = "leg", Muslo = "leg", Brazo = "arm", Manga = "arm", Tentaculo = "tentacle", Cuello = "neck", Corps = "body", Cuerpo = "body", Torso = "body" }

function PetAnim.new(model: Model, species: string?)
	local self = setmetatable({}, PetAnim)
	self.model = model; self.root = model.PrimaryPart :: BasePart; self.state = "Idle"; self.t = 0; self.speed = 1; self.parts = {}
	local entry = Map.lookup(species or (model:GetAttribute("Species") :: string?) or model.Name) or Map.FALLBACK
	self.family = entry.family; self.variants = { Attack1 = entry.a1, Attack2 = entry.a2 }; self.variant = nil; self.OnFinished = nil
	self.stopAt = nil; self.after = nil; self.AutoIdle = false; self.idleTimer = 6
	self.profile = Motion.profile(entry.family, species or (model:GetAttribute("Species") :: string?) or model.Name) :: any
	local side = 0
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") and p ~= self.root then
			local name = prefix(p.Name); local role = ROLE[name] or (string.match(name, "^Seg%d") and "seg") or nil
			if role then
				for _, w in p:GetChildren() do if w:IsA("WeldConstraint") then w:Destroy() end end
				local m = Instance.new("Motor6D"); m.Part0 = self.root; m.Part1 = p; m.C0 = self.root.CFrame:ToObjectSpace(p.CFrame); m.C1 = CFrame.new(); m.Parent = p
				local rel = self.root.CFrame:ToObjectSpace(p.CFrame).Position
				side += 1
				table.insert(self.parts, { m = m, c0 = m.C0, inv = m.C0:Inverse(), role = role, x = rel.X, z = rel.Z, phase = (rel.X >= 0 and 0 or math.pi) + (rel.Z >= 0 and 0 or math.pi) + side * .13, idx = tonumber(string.match(name, "%d+$")) or 0 })
			end
		end
	end
	self.conn = RunService.Heartbeat:Connect(function(dt) self:_step(dt) end)
	return self
end
-- Joue un etat. variant (Attack1/Attack2 seulement) : nom de variante de PetAnimCurves.VARIANTS ; nil = celle de l'espece. Renvoie false si refuse (K.O. : seul Idle/Sleep/Hatch/... reveille).
function PetAnim:Play(state: string, variant: string?): boolean
	if self.state == "Faint" or self.state == "Getup" then
		if REFUSED_DOWN[state] then return false end
		if state == "Faint" then return false end -- deja a terre (ou en train de se relever)
		if self.state == "Faint" then
			-- reveil progressif : Faint -> Getup (releve) -> etat demande (Idle par defaut)
			self.after = if state == "Getup" then "Idle" else state
			state = "Getup"
		else
			if state ~= "Getup" then self.after = state end
			return true
		end
	end
	if self.state == state and Motion.isLoop(state) and not self.stopAt and variant == self.variant then return true end
	self.state = state; self.t = 0; self.stopAt = nil
	self.variant = nil
	if state == "Attack1" or state == "Attack2" then self.variant = variant or self.variants[state]
	elseif Motion.has(state) then self.variant = variant end
	return true
end
-- Joue le deplacement naturel de la famille/espece (Run, Fly ou Swim).
function PetAnim:PlayMove(): boolean
	local p: any = self.profile
	return self:Play(if p then p.move else "Run")
end
-- Arret doux d'une boucle Run/Fly/Swim : fondu de sortie (Motion.FADE_OUT) puis retour a Idle. Sans effet sur les autres etats.
function PetAnim:Stop()
	if Motion.isLoop(self.state) and not self.stopAt then self.stopAt = self.t end
end
-- Duree (s, a vitesse 1) de l'etat de combat courant ou donne ; nil pour les etats en boucle.
function PetAnim:GetDuration(state: string?, variant: string?): number?
	local st = state or self.state
	if Motion.has(st) then return Motion.duration(self.family, st, variant or self.variant) end
	return Curves.duration(self.family, st, variant or self.variants[st])
end
function PetAnim:IsBusy(): boolean return self.state == "Attack1" or self.state == "Attack2" or self.state == "Hurt" or self.state == "Defend" or self.state == "Getup" end
-- Remet toutes les pieces a la pose de repos (Transform = identite) et l'etat a Idle.
function PetAnim:Reset() self.state = "Idle"; self.t = 0; self.variant = nil; self.stopAt = nil; self.after = nil; for _, d in self.parts do d.m.Transform = CFrame.identity end end
function PetAnim:SetSpeed(s: number) self.speed = s end
function PetAnim:Destroy() self.conn:Disconnect(); self.OnFinished = nil; for _, d in self.parts do d.m.Transform = CFrame.identity; d.m:Destroy() end end

function PetAnim:_step(dt: number)
	self.t += dt * self.speed; local t, st = self.t, self.state
	local fam, variant = self.family, self.variant
	-- Combat : mouvement du modele entier autour du PrimaryPart (G) + pose locale par piece (L) ; Transform = C0^-1 * G * C0 * L. Zeros garantis apres la duree (one-shot).
	local combat, G = COMBAT[st], CFrame.identity
	local motion = Motion.has(st)
	local stopAt = self.stopAt
	if combat or motion then
		local gx, gy, gz, grx, gry, grz
		if motion then gx, gy, gz, grx, gry, grz = Motion.root(fam, st, variant, t, stopAt) else gx, gy, gz, grx, gry, grz = Curves.root(fam, st, variant, t) end
		G = CFrame.new(gx, gy, gz) * CFrame.Angles(grx, gry, grz)
	end
	for _, d in self.parts do
		local cf = CFrame.identity
		if combat or motion then
			local px, py, pz, rx, ry, rz
			if motion then px, py, pz, rx, ry, rz = Motion.part(fam, st, variant, d.role, t, d.x, d.z, d.phase, d.idx, stopAt) else px, py, pz, rx, ry, rz = Curves.part(fam, st, variant, d.role, t, d.x, d.z, d.phase, d.idx) end
			cf = d.inv * G * d.c0 * CFrame.new(px, py, pz) * CFrame.Angles(rx, ry, rz)
		elseif st == "Idle" then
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
	-- fin d'un one-shot : retour a Idle (le dernier Transform ecrit ci-dessus est deja l'identite) ; Faint reste tenu
	if combat and not Curves.holds(st) then
		local D = Curves.duration(fam, st, variant)
		if not D or t >= D then
			self.state = "Idle"; self.t = 0; self.variant = nil
			local cb = self.OnFinished
			if cb then task.spawn(cb, st) end
		end
	elseif motion then
		local done = false
		if Motion.isLoop(st) then
			done = stopAt ~= nil and t >= stopAt + Motion.FADE_OUT
		else
			local D = Motion.duration(fam, st, variant)
			done = not D or t >= D
		end
		if done then
			local nxt = if st == "Getup" then self.after else nil
			self.after = nil; self.stopAt = nil; self.state = "Idle"; self.t = 0; self.variant = nil
			if nxt and nxt ~= "Idle" then self:Play(nxt) end
			local cb = self.OnFinished
			if cb then task.spawn(cb, st) end
		end
	elseif st == "Idle" and self.AutoIdle then
		-- gigue d'Idle occasionnelle (respiration / regard / tic de la famille), toutes les 6 a 12 s
		self.idleTimer -= dt
		if self.idleTimer <= 0 then
			self.idleTimer = 6 + math.random() * 6
			self:Play(FIDGETS[math.random(1, #FIDGETS)], nil)
		end
	end
end
return PetAnim
