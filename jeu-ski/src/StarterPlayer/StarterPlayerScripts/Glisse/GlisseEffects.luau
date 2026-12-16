--!strict
-- GlisseEffects : effets visuels LOCAUX de la glisse (aucun réseau) : projections de neige sous les skis, nuage de
-- poudreuse en neige molle, traces au sol (Trail), gerbe à la réception. Texture moteur intégrée (aucun asset tiers).
-- Réglages : GlisseConfig.effects. Qualité graphique : champ `quality` (0..1), à brancher sur le réglage en 4 niveaux.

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
		snow = cfg.defaultSnow,
	}, GlisseEffects)
end

-- amount 0..1 (contrôleur de discipline), airborne, snow (type de neige), speed (studs/s).
function GlisseEffects:update(amount: number, airborne: boolean, snow: string?, speed: number?)
	local ec = self.cfg.effects
	local sp = speed or 0
	self.snow = snow or self.snow
	self.pe.Rate = if airborne then 0 else amount * ec.sprayRate * self.quality
	local powderK = ec.powder[self.snow] or 0
	self.powder.Rate = if airborne then 0 else powderK * ec.powderRate * math.clamp(sp / ec.powderRefSpeed, 0, 1.5) * self.quality
	local on = not airborne and sp >= ec.trailMinSpeed and self.quality > 0.25
	self.trail.Enabled = on
	if on then
		local tr = ec.trailTransparency[self.snow] or ec.trailTransparency.default
		self.trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, tr), NumberSequenceKeypoint.new(1, 1) })
		self.trail.WidthScale = NumberSequence.new(ec.trailWidth / 0.9)
	end
end

-- Gerbe à la réception ou à la chute ; plus forte en poudreuse.
function GlisseEffects:burst(count: number)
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

return GlisseEffects
