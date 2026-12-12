-- RiderGearMath : maths PURES de l'anneau de lasso jaune au-dessus du cavalier (RiderGear) : points du cercle incline,
-- balancement, lissage de l'eclat (grossit / s'allume quand une cible est lassable) et bras leve.
local RiderGearMath = {}

RiderGearMath.Segments = 12
RiderGearMath.BaseRadius = 1.5
RiderGearMath.LitRadius = 2.1
RiderGearMath.Tilt = 0.55 -- inclinaison (rad) par rapport a l'horizontale
RiderGearMath.SwayAmp = 0.12 -- amplitude du balancement (rad)
RiderGearMath.SwayHz = 0.9
RiderGearMath.ArmRaise = 2.9 -- rad : bras tendu vers le haut (epaule Motor6D, meme convention que RideAnim)

-- Lissage exponentiel de l'eclat vers 1 (cible lassable) ou 0.
function RiderGearMath.glow(current: number, lit: boolean, dt: number): number
	local target = lit and 1 or 0
	local k = 1 - math.exp(-math.clamp(dt, 0, 0.2) * 10)
	return current + (target - current) * k
end

function RiderGearMath.radius(glow: number): number
	return RiderGearMath.BaseRadius + (RiderGearMath.LitRadius - RiderGearMath.BaseRadius) * math.clamp(glow, 0, 1)
end

-- Segment i (1..Segments) du cercle : centre local (x, y, z) et angle de rotation autour de l'axe normal.
-- Le cercle est dans le plan XZ, incline de (Tilt + sway) autour de X ; la normale locale du plan est Y.
function RiderGearMath.segment(i: number, radius: number, t: number)
	local n = RiderGearMath.Segments
	local a = (i - 1) / n * math.pi * 2
	local sway = math.sin(t * RiderGearMath.SwayHz * math.pi * 2) * RiderGearMath.SwayAmp
	local tilt = RiderGearMath.Tilt + sway
	local x, z = math.cos(a) * radius, math.sin(a) * radius
	-- inclinaison autour de X : y = -z sin, z = z cos
	local y = -z * math.sin(tilt)
	z = z * math.cos(tilt)
	local length = 2 * radius * math.sin(math.pi / n) * 1.12
	return { x = x, y = y, z = z, yaw = -a, tilt = tilt, length = length }
end

-- Angle du bras droit : leve quand le joueur lasse, sinon nil (on ne touche pas a la pose).
function RiderGearMath.armAngle(lassoing: boolean): number?
	if lassoing then
		return RiderGearMath.ArmRaise
	end
	return nil
end

return RiderGearMath
