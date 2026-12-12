-- CameraStabilizer : suivi PUR (nombres, sans service Roblox) du point vise par la camera de course.
-- Cause du tremblement corrige (v80, « la camera ne fait que trembler ») :
--  1. la camera suivait la racine du cavalier telle que RideFX l'ecrit, c'est-a-dire APRES les rotations cosmetiques
--     (balancement de galop, tremblement de colere sin(Phase * 23) a ~40-50 Hz replie a 60 images/s) appliquees a un bras de
--     levier de ~5 studs (hauteur de selle) : la cible bougeait de +-0,25 stud a haute frequence ;
--  2. l'anticipation (LookAhead / Side) etait calculee par DIFFERENCE FINIE de cette cible a chaque image : la derivee
--     amplifie le bruit haute frequence (x omega), puis gain 0,22 s : jusqu'a +-1 stud de va-et-vient du point vise ;
--  3. la vitesse de RideSmooth etait estimee sur deux echantillons dates a leur ARRIVEE (gigue de replication) : chaque
--     paquet deplacait la cible extrapolee.
-- Correctif : une seule pose lissee (RideSmooth, sol de la monture, sans cosmetique) sert de cible ; ce module la suit avec un
-- filtre CRITIQUEMENT AMORTI (solution exacte, constante de temps fixe, independant du dt : jamais de depassement ni
-- d'oscillation pour une cible fixe) ; l'anticipation vient de la vitesse INTERNE du filtre, elle-meme relissee (lente) et
-- bornee : aucune derivee de signal bruite.
-- Secousse volontaire (colere pleine, canon) : sinusoide amortie courte (shake), additive, jamais confondue avec le suivi.
local CameraStabilizer = {}

CameraStabilizer.OmegaXZ = 13 -- 1/s : raideur du suivi horizontal (temps de reponse ~ 2/omega = 0,15 s)
CameraStabilizer.OmegaY = 5 -- 1/s : suivi vertical plus mou (un saut se voit a l'ecran)
CameraStabilizer.OmegaLead = 3.5 -- 1/s : relissage de la vitesse utilisee pour l'anticipation
CameraStabilizer.LookAheadGain = 0.22 -- s de vitesse reportees en avant (-Z)
CameraStabilizer.LookAheadMax = 14 -- studs
CameraStabilizer.SideGain = 0 -- pas d'anticipation laterale : la vitesse relissee est en retard, elle ferait depasser la cible
CameraStabilizer.SideMax = 3
CameraStabilizer.SnapDist = 40 -- studs : au-dela (teleportation, reapparition), recalage immediat
CameraStabilizer.MaxDt = 0.1

local function finite(v: any, fallback: number): number
	if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
		return fallback
	end
	return v
end

function CameraStabilizer.new()
	return { Has = false, ShakeT = nil }
end

-- Recalage au prochain pas (transitions bateau <-> course, reapparition).
function CameraStabilizer.snap(s)
	s.Has = false
end

-- Pas exact d'un ressort critiquement amorti vers une cible fixe pendant dt : (position, vitesse).
-- x(t) = cible + (c + (v + w c) t) e^(-w t) ; aucun depassement si la vitesse initiale ne pousse pas au-dela.
function CameraStabilizer.critical(x: number, v: number, target: number, omega: number, dt: number): (number, number)
	local c = x - target
	local e = math.exp(-omega * dt)
	local k = (v + omega * c) * dt
	return target + (c + k) * e, (v - omega * k) * e
end

local critical = CameraStabilizer.critical

-- Un pas : (tx, ty, tz) = pose lissee du cavalier (sol de la monture). Retourne le point vise { x, y, z } (anticipation
-- comprise) et le foyer brut (sans anticipation) ; dt invalide ou nul : rien ne bouge.
function CameraStabilizer.step(s, tx: number, ty: number, tz: number, dt: number)
	dt = math.clamp(finite(dt, 1 / 60), 0, CameraStabilizer.MaxDt)
	tx, ty, tz = finite(tx, s.X or 0), finite(ty, s.Y or 0), finite(tz, s.Z or 0)
	if
		not s.Has
		or math.abs(tx - s.X) + math.abs(tz - s.Z) > CameraStabilizer.SnapDist
		or math.abs(ty - s.Y) > CameraStabilizer.SnapDist
	then
		s.Has = true
		s.X, s.Y, s.Z = tx, ty, tz
		s.Vx, s.Vy, s.Vz = 0, 0, 0
		s.Lx, s.Lz, s.Lvx, s.Lvz = 0, 0, 0, 0
	elseif dt > 0 then
		local wxz, wy = CameraStabilizer.OmegaXZ, CameraStabilizer.OmegaY
		s.X, s.Vx = critical(s.X, s.Vx, tx, wxz, dt)
		s.Z, s.Vz = critical(s.Z, s.Vz, tz, wxz, dt)
		s.Y, s.Vy = critical(s.Y, s.Vy, ty, wy, dt)
		-- vitesse d'anticipation : relissee par un second filtre critique, lent (aucune difference finie)
		local wl = CameraStabilizer.OmegaLead
		s.Lx, s.Lvx = critical(s.Lx, s.Lvx, s.Vx, wl, dt)
		s.Lz, s.Lvz = critical(s.Lz, s.Lvz, s.Vz, wl, dt)
	end
	local lead = math.clamp(-s.Lz * CameraStabilizer.LookAheadGain, 0, CameraStabilizer.LookAheadMax)
	local side = math.clamp(s.Lx * CameraStabilizer.SideGain, -CameraStabilizer.SideMax, CameraStabilizer.SideMax)
	return { x = s.X + side, y = s.Y, z = s.Z - lead }, { x = s.X, y = s.Y, z = s.Z }
end

-- Secousse volontaire : sinusoide amortie (frequence basse, enveloppe exponentielle), duree bornee.
CameraStabilizer.ShakeHz = 9
CameraStabilizer.ShakeDecay = 7 -- 1/s

function CameraStabilizer.shake(s, amplitude: number, duration: number)
	s.ShakeT = 0
	s.ShakeA = math.clamp(finite(amplitude, 0), 0, 2)
	s.ShakeD = math.clamp(finite(duration, 0), 0, 1.5)
end

-- Decalage de secousse (studs, dans le plan de l'ecran : droite, haut) apres avance de dt ; 0, 0 hors secousse.
function CameraStabilizer.shakeOffset(s, dt: number): (number, number)
	if s.ShakeT == nil then
		return 0, 0
	end
	s.ShakeT += math.clamp(finite(dt, 0), 0, CameraStabilizer.MaxDt)
	local t = s.ShakeT
	if t >= s.ShakeD then
		s.ShakeT = nil
		return 0, 0
	end
	local env = s.ShakeA * math.exp(-CameraStabilizer.ShakeDecay * t) * (1 - t / s.ShakeD)
	local w = 2 * math.pi * CameraStabilizer.ShakeHz
	return env * math.sin(w * t), env * 0.6 * math.sin(w * 0.73 * t + 1.1)
end

return CameraStabilizer
