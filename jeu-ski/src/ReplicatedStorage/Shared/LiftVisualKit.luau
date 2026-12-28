--!strict
-- LiftVisualKit : règles PURES de l'affichage local des remontées (testées sous Lune, tests/perf_rendu.luau). Aucune API Roblox.
-- LiftVisuals et PylonVisuals les appliquent : bande fixe des tapis, lattes mobiles, cadence de mise à jour et coupure des porteurs lointains.
local LiftVisualKit = {}

LiftVisualKit.BELT_LENGTH = 30 -- studs : longueur du modèle Carpet_Belt
LiftVisualKit.BELT_SURFACE = 0.7 -- studs : hauteur du dessus de la bande dans le modèle (mesurée dans le FBX : pièce Tapis)
LiftVisualKit.PAD_HALF = 7 -- studs : demi-longueur du quai d'une gare (LiftService : 14 x 14)

export type Vec = { x: number, y: number, z: number }
export type Segment = { x: number, y: number, z: number, dx: number, dy: number, dz: number } -- centre de la surface et direction unitaire

-- Bande d'un tapis : segments FIXES bout à bout, centrés sur la voie montante, suivant sa pente ; ils couvrent toute la longueur entre les deux
-- quais et leurs extrémités se perdent sous eux. `point(a)` = LiftLogic.upPoint à l'abscisse a.
function LiftVisualKit.beltSegments(length: number, point: (number) -> Vec): { Segment }
	local step = LiftVisualKit.BELT_LENGTH
	local n = math.max(1, math.ceil((length - LiftVisualKit.PAD_HALF * 2) / step))
	local first = (length - n * step) / 2
	local out: { Segment } = {}
	for i = 0, n - 1 do
		-- pente prise dans la voie (le premier et le dernier segment la prolongent en ligne droite sous le quai)
		local a = math.clamp(first + i * step, 0, length)
		local b = math.clamp(first + (i + 1) * step, 0, length)
		local p, q = point(a), point(b)
		local dx, dy, dz = q.x - p.x, q.y - p.y, q.z - p.z
		local len = math.sqrt(dx * dx + dy * dy + dz * dz)
		dx, dy, dz = dx / len, dy / len, dz / len
		local offset = first + (i + 0.5) * step - a -- du point p au centre du segment
		out[i + 1] = { x = p.x + dx * offset, y = p.y + dy * offset, z = p.z + dz * offset, dx = dx, dy = dy, dz = dz }
	end
	return out
end

-- Lattes mobiles d'un tapis : une par porteur de LiftLogic présent sur la voie montante. Leurs abscisses sont exactement celles des porteurs
-- (`carrierArc`), un passager embarqué à `boardT` est donc debout sur une latte pendant tout le trajet.
function LiftVisualKit.slatCount(length: number, spacing: number): number
	return math.floor(length / spacing) + 1
end

function LiftVisualKit.slatArc(j: number, speed: number, elapsed: number, spacing: number, length: number): number
	return math.min((speed * elapsed) % spacing + j * spacing, length) -- la dernière attend sous le quai haut
end

-- Cadence d'un porteur selon sa distance (studs) : 1 = chaque image, 2 = une sur deux, 3 = une sur trois. `caps` = PerfBudget.Lifts[q].
function LiftVisualKit.stride(caps: any, dist: number): number
	if dist <= caps.full then
		return 1
	elseif dist <= caps.half then
		return 2
	end
	return 3
end

-- Ce porteur est-il à replacer à cette image ? Décalé par son indice : le travail est étalé, jamais tous les porteurs à la même image.
function LiftVisualKit.due(frame: number, index: number, stride: number): boolean
	return stride <= 1 or (frame + index) % stride == 0
end

return LiftVisualKit
