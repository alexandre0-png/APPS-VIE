--!strict
-- GlisseEffects : effets visuels LOCAUX de la glisse (aucun réseau) : projections de neige sous les skis, nuage de
-- poudreuse en neige molle, traces au sol (Trail), gerbe à la réception. Texture moteur intégrée (aucun asset tiers).
-- Réglages : GlisseConfig.effects. Qualité : setQuality(échelle de particules 0..1, réduction d'effets) branché sur les
-- attributs Ski_ParticleScale / Ski_ReduceEffects (menu Interface). GlisseEffects.Others : projections légères des
-- AUTRES skieurs, calculées localement depuis leur vitesse répliquée (aucun réseau supplémentaire).

local GlisseEffects = {}
GlisseEffects.__index = GlisseEffects

local TEXTURE = "rbxasset://textures/particles/smoke_main.dds"

local function emitter(parent: Instance, size0: number, size1: number, life0: number, life1: number, speed0: number, speed1: number): ParticleEmitter
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = TEXTURE
	pe.Color = ColorSequence.new(Color3.fromRGB(250, 252, 255))
	pe.LightEmission = 0.2
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size0), NumberSequenceKeypoint.new(1, size1) })
	pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 1) })
	pe.Lifetime = NumberRange.new(life0, life1)
	pe.Speed = NumberRange.new(speed0, speed1)
	pe.SpreadAngle = Vector2.new(35, 20)
	pe.Acceleration = Vector3.new(0, -30, 0)
	pe.EmissionDirection = Enum.NormalId.Back
	pe.Rate = 0
	pe.Parent = parent
	return pe
end

function GlisseEffects.new(root: BasePart, rootOffset: number, cfg: any): any
	local ec = cfg.effects
	local att = Instance.new("Attachment")
	att.Name = "GlisseSpray"
	att.Position = Vector3.new(0, -rootOffset + 0.2, 0.8)
	att.Parent = root
	local spray = emitter(att, 0.6, 2.4, 0.35, 0.7, 6, 14)
	local powder = emitter(att, 2.0, 6.0, 0.8, 1.6, 4, 9)
	powder.Acceleration = Vector3.new(0, -6, 0)
	powder.SpreadAngle = Vector2.new(60, 40)
	-- traces : deux attaches au ras de la neige, une de chaque côté
	local a0 = Instance.new("Attachment")
	a0.Name = "GlisseTraceG"
	a0.Position = Vector3.new(-0.45, -rootOffset + 0.05, 0)
	a0.Parent = root
	local a1 = Instance.new("Attachment")
	a1.Name = "GlisseTraceD"
	a1.Position = Vector3.new(0.45, -rootOffset + 0.05, 0)
	a1.Parent = root
	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Lifetime = ec.trailLifetime
	trail.MinLength = 0.2
	trail.FaceCamera = false
	trail.Color = ColorSequence.new(Color3.fromRGB(205, 215, 230))
	trail.LightEmission = 0
	trail.Enabled = false
	trail.Parent = root
	return setmetatable({
		cfg = cfg,
		att = att,
		pe = spray,
		powder = powder,
		trail = trail,
		a0 = a0,
		a1 = a1,
		quality = 1,
		reduced = false,
		snow = cfg.defaultSnow,
	}, GlisseEffects)
end

-- scale : Ski_ParticleScale (0..1, réduction comprise) ; reduced : Ski_ReduceEffects (coupe aussi les traces).
function GlisseEffects:setQuality(scale: number, reduced: boolean)
	self.quality = math.clamp(if scale == scale then scale else 1, 0, 1)
	self.reduced = reduced
	if reduced then
		self.trail.Enabled = false
	end
end

-- Plafonds du budget (Config/PerfBudget.Glisse) : débit total des deux émetteurs (particules/s) et gerbe ponctuelle.
function GlisseEffects:setBudget(maxRate: number, maxBurst: number)
	self.maxRate = maxRate
	self.maxBurst = maxBurst
end

-- amount 0..1 (contrôleur de discipline), airborne, snow (type de neige), speed (studs/s).
-- carving : nuage de poudre ajouté en carre (toutes neiges), plus fort avec la vitesse.
function GlisseEffects:update(amount: number, airborne: boolean, snow: string?, speed: number?, carving: boolean?)
	local ec = self.cfg.effects
	local sp = speed or 0
	self.snow = snow or self.snow
	local sprayRate = if airborne then 0 else amount * ec.sprayRate * self.quality
	local powderK = (ec.powder[self.snow] or 0) + (if carving then ec.carvePowder else 0)
	local powderRate = if airborne then 0 else powderK * ec.powderRate * math.clamp(sp / ec.powderRefSpeed, 0, 1.5) * self.quality
	-- budget : les deux débits sont réduits ensemble pour tenir sous le plafond (même règle que GlisseFeedback.rates)
	local total = sprayRate + powderRate
	if self.maxRate and total > self.maxRate then
		sprayRate, powderRate = sprayRate * self.maxRate / total, powderRate * self.maxRate / total
	end
	self.pe.Rate = sprayRate
	self.powder.Rate = powderRate
	local on = not airborne and sp >= ec.trailMinSpeed and self.quality > 0.25 and not self.reduced
	self.trail.Enabled = on
	if on then
		local tr = ec.trailTransparency[self.snow] or ec.trailTransparency.default
		self.trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, tr), NumberSequenceKeypoint.new(1, 1) })
		self.trail.WidthScale = NumberSequence.new(ec.trailWidth / 0.9)
	end
end

-- Gerbe à la réception ou à la chute ; plus forte en poudreuse. Bornée (mobile).
function GlisseEffects:burst(count: number)
	count = math.clamp(if count == count then count else 0, 0, self.maxBurst or 80)
	local ec = self.cfg.effects
	local k = if (ec.powder[self.snow] or 0) > 0 then ec.landBurstPowderMult else 1
	self.pe:Emit(math.floor(count * self.quality))
	if k > 1 then
		self.powder:Emit(math.floor(count * 0.5 * k * self.quality))
	end
end

function GlisseEffects:destroy()
	self.att:Destroy()
	self.trail:Destroy()
	self.a0:Destroy()
	self.a1:Destroy()
end

-- Autres skieurs ----------------------------------------------------------------------------------------------------
local Others = {}
Others.__index = Others
GlisseEffects.Others = Others

function Others.new(cfg: any): any
	return setmetatable({ cfg = cfg, byChar = {} :: { [Model]: any }, acc = 0, quality = 1, reduced = false }, Others)
end

-- Nombre maximal de skieurs voisins avec gerbe (budget : émetteurs restants une fois ceux du joueur local comptés).
function Others:setBudget(maxOthers: number)
	self.maxOthers = math.max(0, maxOthers)
end

function Others:setQuality(scale: number, reduced: boolean)
	self.quality = math.clamp(if scale == scale then scale else 1, 0, 1)
	self.reduced = reduced
end

local function dropEntry(e: any)
	if e.att.Parent then
		e.att:Destroy()
	end
end

-- players : liste des joueurs ; me : joueur local ; focus : position de la caméra (distance).
function Others:update(players: { Player }, me: Player, focus: Vector3?, dt: number)
	local oc = self.cfg.othersEffects
	self.acc += dt
	if self.acc < oc.updateInterval then
		return
	end
	self.acc = 0
	local seen = {}
	local off = self.reduced or self.quality <= 0
	-- budget : seuls les skieurs les plus proches gardent une gerbe
	local allowed: { [Model]: boolean }? = nil
	if self.maxOthers and not off then
		local cands = {}
		for _, p in players do
			local char = p.Character
			local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			if p ~= me and char and root then
				table.insert(cands, { id = char, dist = if focus then (root.Position - focus).Magnitude else 0 })
			end
		end
		table.sort(cands, function(a, b)
			return a.dist < b.dist
		end)
		allowed = {}
		for i = 1, math.min(self.maxOthers, #cands) do
			allowed[cands[i].id] = true
		end
	end
	for _, p in players do
		local char = p.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if p ~= me and char and root and (allowed == nil or allowed[char]) then
			local disc = char:GetAttribute("GlisseDiscipline")
			local riding = type(disc) == "string" and disc ~= "none"
			local near = focus == nil or (root.Position - focus).Magnitude <= oc.maxDistance
			if riding and near and not off then
				seen[char] = true
				local e = self.byChar[char]
				if e == nil or not e.att.Parent then
					local att = Instance.new("Attachment")
					att.Name = "GlisseSprayOther"
					att.Position = Vector3.new(0, -2.6, 0.8)
					att.Parent = root
					e = { att = att, pe = emitter(att, 0.5, 2, 0.3, 0.6, 5, 12) }
					self.byChar[char] = e
				end
				local v = root.AssemblyLinearVelocity
				local speed = Vector3.new(v.X, 0, v.Z).Magnitude
				local code = char:GetAttribute("GlisseState")
				local airborne = code == 1 or code == 2 -- en l'air ou à terre : pas de projections
				local amount = if speed < oc.minSpeed or airborne then 0 else math.clamp(speed / 80, 0, 1)
				e.pe.Rate = amount * self.cfg.effects.sprayRate * oc.rateFactor * self.quality
			end
		end
	end
	for char, e in self.byChar do
		if not seen[char] then
			dropEntry(e)
			self.byChar[char] = nil
		end
	end
end

function Others:destroy()
	for char, e in self.byChar do
		dropEntry(e)
		self.byChar[char] = nil
	end
end

return GlisseEffects
