-- CameraRig : formules PURES de la camera de course (vue du dessus inclinee, facon « Rodeo Stampede » en portrait).
-- Aucun service Roblox : des nombres et des tables { x, y, z }. Le client en fait un CFrame.lookAt(Position, Look).
--  * Elevation fixe (52 degres, retours v95 R10), cap fixe (la course va vers -Z, camera derriere en +Z) : pas de rotation.
--  * Distance calculee pour que la largeur visible au niveau du cavalier soit ~ VisibleWidth studs en portrait
--    (≈ 8 largeurs de monture), et au moins MinVisibleDepth studs de profondeur en paysage.
--  * Le cavalier reste a RiderScreenY (0,55) de la hauteur d'ecran grace a un point vise place en avant (Ahead).
-- Retours v95 (R10) « meme angle que Rodeo Stampede » : sources publiques (tests et fiches : « vue isometrique », « vue
-- d'un angle legerement surplombant », animaux qui « montent l'ecran ») et mesures de deux videos (audit-final/J : vue
-- plongeante ~45 +/- 8 degres, cavalier a ~0,55 de la hauteur, ~45-60 m visibles devant et ~20 m derriere, 1 m ~ 3,1 studs).
-- Pitch 60 -> 52 et RiderScreenY 0,68 -> 0,55 : en portrait 390x844, ~188 studs visibles devant et ~64 derriere
-- (reference ~140-190 / ~62) ; FOV 55 et recul de 12 % inchanges ; aucun code ni asset du jeu d'origine.
--  * Suivi : CameraStabilizer (filtre critiquement amorti exact, independant du dt, sans depassement) ; anticipation tiree de
--    la vitesse interne du filtre, relissee et bornee (plus aucune difference finie de la cible : cause du tremblement v80).
-- Valeurs (accord avec GameConfig/Canyon ; historique, avant R10 : pitch 60) : FOV 55, VisibleWidth 66, distance <= 160. Largeur visible au niveau du
-- cavalier = 2 * d * tan(FOV/2) * aspect * riderDepth. Portrait 390x844 (aspect 0.462, riderDepth 0.90) : d = 66 / (2 * 0.5206
-- * 0.462 * 0.90) = 152 studs => +-33 studs a l'ecran ; pied des falaises 29..32 : visible des deux cotes ; monture ~5,5
-- studs = 1/12 de l'ecran. Paysage 16:9 : d = MinDistance 50 => 2*50*0.5206*1.78*0.90 = 83 studs, falaises visibles aussi.
-- NON VERIFIE hors Studio : le rendu reel (distance de coupe, impression de zoom, confort sur vrai telephone).
local CameraStabilizer: any
if script and script.Parent then
	CameraStabilizer = require((script.Parent :: any):WaitForChild("CameraStabilizer"))
else
	CameraStabilizer = require("./CameraStabilizer")
end
local CameraRig = {}

CameraRig.BaseFov = 55 -- degres verticaux (Roblox : FieldOfView est vertical)
CameraRig.PitchDeg = 52 -- elevation au-dessus du sol (R10 v95 : reference ~45 +/- 8 degres ; avant 60)
CameraRig.RiderScreenY = 0.55 -- position verticale du cavalier (0 = haut, 1 = bas ; R10 v95 : reference 0,55 ; avant 0,68)
-- Refonte A (R11) : camera de course reculee de 12 % (le joueur voit venir les obstacles plus tot). Toutes les grandeurs de
-- cadrage sont multipliees : la distance l'est donc exactement (le cavalier reste a RiderScreenY).
CameraRig.RaceZoomOut = 1.12
CameraRig.VisibleWidth = 66 * CameraRig.RaceZoomOut -- studs visibles en largeur au niveau du cavalier (portrait)
CameraRig.MinVisibleDepth = 52 * CameraRig.RaceZoomOut -- studs visibles en hauteur d'ecran minimum (paysage PC)
CameraRig.MinDistance = 50 * CameraRig.RaceZoomOut
CameraRig.MaxDistance = 160 * CameraRig.RaceZoomOut
CameraRig.LookAheadMax = CameraStabilizer.LookAheadMax -- studs (anticipation bornee)
CameraRig.MaxDt = 0.1

local function finite(v: any, fallback: number): number
	if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
		return fallback
	end
	return v
end

-- Distance (point vise -> camera) qui montre `VisibleWidth` studs en largeur AU NIVEAU DU CAVALIER (un peu plus pres de la
-- camera que le point vise) et `MinVisibleDepth` studs en hauteur d'ecran, bornee.
function CameraRig.distanceFor(aspect: number, fovDeg: number): number
	aspect = math.max(finite(aspect, 0.5), 0.2)
	local t = math.tan(math.rad(fovDeg) / 2)
	-- profondeur du cavalier = d * (1 - k cos(pitch)), avec ahead = k * d (voir aheadFor)
	local p = math.rad(CameraRig.PitchDeg)
	local tanTheta = (2 * CameraRig.RiderScreenY - 1) * t
	local k = tanTheta / (math.sin(p) + tanTheta * math.cos(p))
	local riderDepth = 1 - k * math.cos(p)
	local byWidth = CameraRig.VisibleWidth / (2 * t * aspect * riderDepth)
	local byDepth = CameraRig.MinVisibleDepth / (2 * t)
	return math.clamp(math.max(byWidth, byDepth), CameraRig.MinDistance, CameraRig.MaxDistance)
end

-- Decalage vers l'avant (studs) du point vise par rapport au cavalier pour que celui-ci soit a `screenY` de l'ecran.
-- Derive : angle sous l'axe optique theta = atan(s sin(p) / (d - s cos(p))) ; tan(theta) = (2*screenY - 1) * tan(fov/2).
function CameraRig.aheadFor(distance: number, pitchDeg: number, fovDeg: number, screenY: number): number
	local p = math.rad(pitchDeg)
	local tanTheta = (2 * screenY - 1) * math.tan(math.rad(fovDeg) / 2)
	if tanTheta <= 0 then
		return 0
	end
	return tanTheta * distance / (math.sin(p) + tanTheta * math.cos(p))
end

-- Reglages de la camera pour une taille d'ecran (pixels). Fonctionne en portrait mobile comme en paysage PC.
function CameraRig.rig(viewW: number, viewH: number)
	local w, h = finite(viewW, 800), finite(viewH, 600)
	if w < 50 or h < 50 then
		w, h = 800, 600
	end
	local aspect = w / h
	local fov = CameraRig.BaseFov
	local distance = CameraRig.distanceFor(aspect, fov)
	local pitch = CameraRig.PitchDeg
	return {
		Aspect = aspect,
		Fov = fov,
		Distance = distance,
		PitchDeg = pitch,
		Ahead = CameraRig.aheadFor(distance, pitch, fov, CameraRig.RiderScreenY),
		Portrait = aspect < 1,
	}
end

function CameraRig.newState()
	return { Stab = CameraStabilizer.new() }
end

-- Force le recalage immediat au prochain pas (transitions bateau <-> course).
function CameraRig.snap(state)
	CameraStabilizer.snap(state.Stab)
end

-- Un pas de camera. target = { x, y, z } : pose LISSEE du cavalier (RideFX.Focus, sans balancement cosmetique) ;
-- retourne { Position = {x,y,z}, Look = {x,y,z}, Fov }.
function CameraRig.step(state, target, dt: number, rig)
	local look = CameraStabilizer.step(state.Stab, finite(target.x, 0), finite(target.y, 0), finite(target.z, 0), dt)
	look = { x = look.x, y = look.y, z = look.z - rig.Ahead }
	local p = math.rad(rig.PitchDeg)
	local position = {
		x = look.x,
		y = look.y + rig.Distance * math.sin(p),
		z = look.z + rig.Distance * math.cos(p),
	}
	return { Position = position, Look = look, Fov = rig.Fov }
end

-- Projection ecran (0..1, 0 = haut) d'un point du monde ; sert aux tests et a verifier le cadrage. nil derriere la camera.
function CameraRig.project(pose, aspect: number, point)
	local p, l = pose.Position, pose.Look
	local fx, fy, fz = l.x - p.x, l.y - p.y, l.z - p.z
	local fl = math.sqrt(fx * fx + fy * fy + fz * fz)
	fx, fy, fz = fx / fl, fy / fl, fz / fl
	-- droite = forward x up(0,1,0) ; haut = droite x forward
	local rx, rz = -fz, fx -- (fy*0 - fz*1, fz*0 - fx*0 .. ) simplifie pour up = (0,1,0) : right = (-fz, 0, fx)
	local rl = math.sqrt(rx * rx + rz * rz)
	rx, rz = rx / rl, rz / rl
	local ux, uy, uz = -rz * fy, rz * fx - rx * fz, rx * fy
	local vx, vy, vz = point.x - p.x, point.y - p.y, point.z - p.z
	local depth = vx * fx + vy * fy + vz * fz
	if depth <= 0.01 then
		return nil
	end
	local th = math.tan(math.rad(pose.Fov) / 2)
	local sx = (vx * rx + vz * rz) / depth / (th * aspect)
	local sy = (vx * ux + vy * uy + vz * uz) / depth / th
	return 0.5 + sx * 0.5, 0.5 - sy * 0.5
end

return CameraRig
