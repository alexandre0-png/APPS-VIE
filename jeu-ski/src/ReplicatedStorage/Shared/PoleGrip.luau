--!strict
-- PoleGrip : direction des bâtons tenus (de la main vers la pointe), calcul PUR, testé sous Lune. Purement visuel.
-- Une attache fixe dans la main ne suffit pas : l'avant-bras est horizontal en glisse, vertical à pied, replié en recherche de vitesse.
-- Le bâton suit donc le CORPS et non l'avant-bras : pendu et incliné vers l'arrière, il se couche vers l'arrière sous les bras quand le
-- buste se plie. Repère : HumanoidRootPart (+X droite, +Y haut, -Z avant), studs.
local PoleGrip = {}

PoleGrip.WeldName = "PriseBaton" -- Weld main -> bâton ; C1 fixe, C0 réglé par le client à chaque image
PoleGrip.RestAttribute = "PriseFixe" -- C0 posé par le serveur : tenue correcte sans script client (aperçu de boutique, repli)
PoleGrip.Length = 2.1 -- main -> pointe
PoleGrip.MaxDistance = 200 -- studs de la caméra : au-delà, la dernière tenue est gardée

-- Prise dans la main. R15 : axe du bâton pour lequel les clips ont été dessinés (assets/animations/blender_rig.py). R6 : le bras est une
-- seule pièce, la main est à son extrémité.
PoleGrip.R15 = { at = { 0, 0, 0 }, axis = { 0, 0.45, 1 } }
PoleGrip.R6 = { at = { 0, -0.8, 0 }, axis = { 0, -1, 0.25 } }

local HANG = { 0.10, -0.86, 0.50 } -- pendu, pointe vers l'arrière, légèrement vers l'extérieur (passe à côté de la cuisse)
local TUCK = { 0.26, 0.05, 0.95 } -- replié sous le bras, parallèle au dos
local FOLD = { R15 = { 0.68, 0.96 }, R6 = { 0.42, 0.60 } } -- pli du buste (rad) : début et fin du passage à la position repliée
local SNOW = 0.12 -- marge de la pointe au-dessus de la neige

-- side : -1 main gauche, 1 main droite. handX : écart de la main à l'axe du corps (signé). handY : hauteur de la main dans le repère de la racine. snowY : hauteur de la neige (négative).
-- fold : pli du buste vers l'avant (rad). Retourne x, y, z unitaires ; z >= 0 toujours (jamais vers l'avant).
function PoleGrip.direction(side: number, handX: number, handY: number, snowY: number, fold: number, rig: string?): (number, number, number)
	local range = if rig == "R6" then FOLD.R6 else FOLD.R15
	local t = math.clamp((fold - range[1]) / (range[2] - range[1]), 0, 1)
	t = t * t * (3 - 2 * t)
	-- main ramenée devant le buste : pointe écartée vers l'extérieur, sinon le bâton traverserait le corps
	local crossed = math.clamp((1 - handX * side) / 0.6, 0, 1)
	local x = (HANG[1] + (TUCK[1] - HANG[1]) * t + 0.9 * crossed) * side
	local y = HANG[2] + (TUCK[2] - HANG[2]) * t
	local z = HANG[3] + (TUCK[3] - HANG[3]) * t
	local m = math.sqrt(x * x + y * y + z * z)
	x, y, z = x / m, y / m, z / m
	-- main basse : le bâton se couche vers l'arrière au lieu de traverser la neige
	local low = math.clamp((snowY + SNOW - handY) / PoleGrip.Length, -1, 0.5)
	if y < low then
		local flat = math.sqrt(x * x + z * z)
		local k = math.sqrt(1 - low * low) / math.max(flat, 1e-6)
		x, y, z = x * k, low, z * k
	end
	return x, y, z
end

-- Pli du buste vers l'avant (rad) : angle entre le haut du buste et le haut de la racine, compté seulement vers l'avant.
-- upY, upZ : composantes Y et Z du haut du buste dans le repère de la racine.
function PoleGrip.fold(upY: number, upZ: number): number
	return math.max(0, math.atan2(-upZ, upY))
end

return PoleGrip
