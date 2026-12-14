--!strict
-- GlisseEffects : projections de neige locales (ParticleEmitter sous les pieds), intensité fournie par le
-- contrôleur de discipline. Texture moteur intégrée (aucun asset tiers).

local GlisseEffects = {}
GlisseEffects.__index = GlisseEffects

function GlisseEffects.new(root: BasePart, rootOffset: number): any
	local att = Instance.new("Attachment")
	att.Name = "GlisseSpray"
	att.Position = Vector3.new(0, -rootOffset + 0.2, 0.8)
	att.Parent = root
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/smoke_main.dds"
	pe.Color = ColorSequence.new(Color3.fromRGB(250, 252, 255))
	pe.LightEmission = 0.2
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 2.4) })
	pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 1) })
	pe.Lifetime = NumberRange.new(0.35, 0.7)
	pe.Speed = NumberRange.new(6, 14)
	pe.SpreadAngle = Vector2.new(35, 20)
	pe.Acceleration = Vector3.new(0, -30, 0)
	pe.EmissionDirection = Enum.NormalId.Back
	pe.Rate = 0
	pe.Parent = att
	return setmetatable({ att = att, pe = pe, quality = 1 }, GlisseEffects)
end

-- amount 0..1 ; quality 0..1 (niveau graphique, branché plus tard sur le réglage de qualité en 4 niveaux).
function GlisseEffects:update(amount: number, airborne: boolean)
	local rate = if airborne then 0 else amount * 120 * self.quality
	self.pe.Rate = rate
end

function GlisseEffects:burst(count: number)
	self.pe:Emit(math.floor(count * self.quality))
end

function GlisseEffects:destroy()
	self.att:Destroy()
end

return GlisseEffects
