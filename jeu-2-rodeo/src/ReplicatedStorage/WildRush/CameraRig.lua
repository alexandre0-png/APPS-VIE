-- CameraRig : formules PURES de la camera de course (vue du dessus inclinee, facon « Rodeo Stampede » en portrait).
-- Aucun service Roblox : des nombres et des tables { x, y, z }. Le client en fait un CFrame.lookAt(Position, Look).
--  * TOUTES les valeurs de cadrage sont dans CameraRig.Profile (un seul tableau a retoucher) ; les champs historiques
--    (CameraRig.PitchDeg, BaseFov, RiderScreenY, VisibleWidth...) en sont des alias pour les tests et le client.
--  * Elevation fixe, cap fixe (la course va vers -Z, camera derriere en +Z), roulis nul (lookAt avec le haut = +Y).
--  * Distance calculee pour que la largeur visible au niveau du cavalier soit VisibleWidth studs en portrait (les deux
--    pieds de falaise a l'ecran), et au moins MinVisibleDepth studs de hauteur d'ecran en paysage.
--  * Le cavalier (racine, ~7 studs au-dessus du sol) reste a RiderScreenY de la hauteur d'ecran (point vise en avant, Ahead).
-- Retours v98 (S5, « angle toujours pas bon ») : mesures sur les images de reference (reference-rodeo/ref*_t*.jpg, voir
-- obsidian-studio/Jeux/Jeu-2-Rodeo-IMPL-RETOURS2-CAMERA.md) : taches de sol aplaties a 0,33-0,45 en haut d'ecran et
-- 0,6-0,7 au niveau du cavalier, anneau d'atterrissage aplati a ~0,67 => rayon vers le cavalier a ~42 degres du sol, axe
-- a ~37-40 degres, champ vertical etroit ~25-35 degres (perspective faible, aspect « isometrique » des fiches publiques) ;
-- sol sous la monture a ~0,66 de la hauteur, hanches du cavalier a ~0,60. Avant (v95) : axe 52 degres, FOV 55 => rayon
-- vers le cavalier a ~57 degres (vue trop plongeante autour du cavalier, trop de deformation en bas d'ecran).
-- Apres : axe 40 degres, FOV 38, cavalier a 0,60 ; portrait 390x844 : rayon vers le cavalier ~45 degres, ~250 studs
-- visibles devant, ~65 derriere, camera a ~235 studs du cavalier. Recul de 12 % inchange. Aucun code ni asset d'origine.
--  * Suivi : CameraStabilizer (filtre critiquement amorti exact, independant du dt, sans depassement) ; anticipation tiree de
--    la vitesse interne du filtre, relissee et bornee (plus aucune difference finie de la cible : cause du tremblement v80).
-- NON VERIFIE hors Studio : le rendu reel (brume a ~250 studs, impression de zoom, confort sur vrai telephone).
local CameraStabilizer: any
if script and script.Parent then
	CameraStabilizer = require((script.Parent :: any):WaitForChild("CameraStabilizer"))
else
	CameraStabilizer = require("./CameraStabilizer")
end
local CameraRig = {}

-- PROFIL DE CAMERA DE COURSE : le seul tableau a retoucher (valeurs avant v98 entre parentheses).
-- Si l'angle ne convient pas encore : envoyer une capture avec la ligne [RenderDiag] (champ rig=...), qui imprime ces valeurs.
CameraRig.Profile = {
	Name = "v98-s5", -- imprime par RenderDiag : dit quel reglage tourne
	PitchDeg = 40, -- elevation de l'axe optique au-dessus du sol, portrait (52 ; v95 et avant : 60)
	Fov = 38, -- champ de vision VERTICAL en degres (Roblox : FieldOfView est vertical), portrait (55)
	LandscapePitchDeg = 40, -- idem en paysage (PC, tablette couchee)
	LandscapeFov = 38, -- idem en paysage
	RiderScreenY = 0.60, -- racine du cavalier a l'ecran (0 = haut, 1 = bas) ; le sol sous la monture tombe a ~0,64 (0,55)
	RaceZoomOut = 1.12, -- refonte A (R11) : camera reculee de 12 % (inchange)
	VisibleWidth = 66, -- studs visibles en largeur au niveau du cavalier en portrait (x RaceZoomOut) (inchange)
	MinVisibleDepth = 52, -- studs de hauteur d'ecran au point vise, minimum, en paysage (x RaceZoomOut) (inchange)
	-- sol visible devant le cavalier, minimum (studs) : saut courant (~1,2 s a 60-80 studs/s, ~85) + plongeon (16) + marge ;
	-- le saut extreme (vitesse max, ~150) reste visible en portrait (~250) ; en paysage la camera recule jusqu'ici (v95 : ~66).
	MinSeeAhead = 120,
	MinDistance = 50, -- bornes de la distance point vise -> camera (x RaceZoomOut) (50)
	MaxDistance = 230, -- (160 : trop court pour un champ de 38 degres en portrait)
	LeapFovMin = 1, -- degres ajoutes au champ pendant un saut (vitesse basse) (55 + 3,2)
	LeapFovMax = 3, -- degres ajoutes au champ pendant un saut (vitesse haute) (55 + 8,8)
}
local P = CameraRig.Profile
-- Alias historiques (lecture seule en pratique ; le calcul relit P a chaque appel)
CameraRig.BaseFov = P.Fov
CameraRig.PitchDeg = P.PitchDeg
CameraRig.RiderScreenY = P.RiderScreenY
CameraRig.RaceZoomOut = P.RaceZoomOut
CameraRig.VisibleWidth = P.VisibleWidth * P.RaceZoomOut
CameraRig.MinVisibleDepth = P.MinVisibleDepth * P.RaceZoomOut
CameraRig.MinDistance = P.MinDistance * P.RaceZoomOut
CameraRig.MaxDistance = P.MaxDistance * P.RaceZoomOut
CameraRig.LookAheadMax = CameraStabilizer.LookAheadMax -- studs (anticipation bornee)
CameraRig.MaxDt = 0.1

local function finite(v: any, fallback: number): number
	if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
		return fallback
	end
	return v
end

-- Distance (point vise -> camera) qui montre `VisibleWidth` studs en largeur AU NIVEAU DU CAVALIER (un peu plus pres de la
-- camera que le point vise) et `MinVisibleDepth` studs en hauteur d'ecran, bornee. pitchDeg facultatif (defaut : portrait).
function CameraRig.distanceFor(aspect: number, fovDeg: number, pitchDeg: number?): number
	aspect = math.max(finite(aspect, 0.5), 0.2)
	local t = math.tan(math.rad(fovDeg) / 2)
	-- profondeur du cavalier = d * (1 - k cos(pitch)), avec ahead = k * d (voir aheadFor)
	local p = math.rad(finite(pitchDeg, P.PitchDeg))
	local tanTheta = (2 * P.RiderScreenY - 1) * t
	local k = tanTheta / (math.sin(p) + tanTheta * math.cos(p))
	local riderDepth = 1 - k * math.cos(p)
	local zoom = P.RaceZoomOut
	local byWidth = P.VisibleWidth * zoom / (2 * t * aspect * riderDepth)
	local byDepth = P.MinVisibleDepth * zoom / (2 * t)
	return math.clamp(math.max(byWidth, byDepth), P.MinDistance * zoom, P.MaxDistance * zoom)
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

-- Sol visible (studs, dans le plan horizontal du cavalier) devant (haut d'ecran) et derriere (bas d'ecran) le cavalier,
-- pour une camera a `distance` du point vise, lui-meme `ahead` studs devant le cavalier. Devant = math.huge si le haut de
-- l'ecran montre l'horizon. Sert au diagnostic ([RenderDiag]) et aux tests.
function CameraRig.groundSpan(distance: number, pitchDeg: number, fovDeg: number, ahead: number): (number, number)
	local p, half = math.rad(pitchDeg), math.rad(fovDeg) / 2
	local h = distance * math.sin(p)
	local back = distance * math.cos(p) - ahead -- recul horizontal camera -> cavalier
	local top, bottom = p - half, p + half
	local far = top > 0.001 and h / math.tan(top) or math.huge
	local near = bottom < math.pi / 2 and h / math.tan(bottom) or 0
	return far - back, back - near
end

-- Champ de vision pendant un saut : leger elargissement selon la vitesse (sensation d'elan) ; borne par le profil.
function CameraRig.leapFov(speed: number, baseFov: number?): number
	local f = (math.clamp(finite(speed, 38) * 0.3, 8, 22) - 8) / 14
	return finite(baseFov, P.Fov) + P.LeapFovMin + (P.LeapFovMax - P.LeapFovMin) * f
end

-- Reglages de la camera pour une taille d'ecran (pixels). Fonctionne en portrait mobile comme en paysage PC.
function CameraRig.rig(viewW: number, viewH: number)
	local w, h = finite(viewW, 800), finite(viewH, 600)
	if w < 50 or h < 50 then
		w, h = 800, 600
	end
	local aspect = w / h
	local portrait = aspect < 1
	local fov = portrait and P.Fov or P.LandscapeFov
	local pitch = portrait and P.PitchDeg or P.LandscapePitchDeg
	local distance = CameraRig.distanceFor(aspect, fov, pitch)
	-- sol visible devant proportionnel a la distance (meme angles) : on recule si besoin jusqu'a MinSeeAhead (borne haute)
	local unit = CameraRig.groundSpan(1, pitch, fov, CameraRig.aheadFor(1, pitch, fov, P.RiderScreenY))
	if unit > 0 and unit < math.huge and distance * unit < P.MinSeeAhead then
		distance = math.min(P.MinSeeAhead / unit, P.MaxDistance * P.RaceZoomOut)
	end
	local ahead = CameraRig.aheadFor(distance, pitch, fov, P.RiderScreenY)
	local seeAhead, seeBehind = CameraRig.groundSpan(distance, pitch, fov, ahead)
	return {
		Aspect = aspect,
		Fov = fov,
		Distance = distance,
		PitchDeg = pitch,
		Ahead = ahead,
		Portrait = portrait,
		RiderScreenY = P.RiderScreenY,
		SeeAhead = seeAhead,
		SeeBehind = seeBehind,
		Profile = P.Name,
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
