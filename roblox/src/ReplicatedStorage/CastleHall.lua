-- ModuleScript : ReplicatedStorage/Shared/CastleHall
-- Salon du Château (mission vol/gardiens, point 3) : le modèle Blender `castle_interior_r2` (Config.Assets.models.castle.interior : 9 pièces SlotPet,
-- une pièce PorteArene) est posé HORS de la carte jouable (ORIGIN), sur une dalle de sécurité ; l'invite du Château (porte du donjon) y téléporte,
-- la Porte de l'Arène lance les salles à pièges, la Sortie ramène devant la porte du donjon. Sans modèle : salon procédural de même plan.
-- Anti-coincé : un joueur sous la dalle ou sorti de la boîte du salon est replacé au point d'arrivée (serveur, 2 fois par seconde au plus).
-- PUR (positions = nombres) : testé hors de Roblox (tests/volgardes.luau) ; Main pose les objets et téléporte.
local CastleHall = {}

-- Hors carte : la zone jouable est 700 x 500 autour de (0, 0) (Config.Map2.bounds) et les salles à pièges du Château partent de (470, -280) vers -z.
-- Le salon est à 1 200 studs au sud et 300 studs en l'air : rien de la carte n'y est visible ni atteignable à pied.
CastleHall.ORIGIN = { x = 0, y = 300, z = 1200 }
CastleHall.FALLBACK = { w = 64, d = 52, h = 18 } -- salon procédural : largeur (x), profondeur (z), hauteur
CastleHall.MARGIN = 10 -- marge de la dalle de sécurité autour du salon (studs)
CastleHall.FALL = 12 -- plus de 12 studs sous le plancher : replacé
CastleHall.OUT = 24 -- plus de 24 studs hors de la boîte : replacé
CastleHall.SLOTS = 9

local function num(v, d)
	if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
		return d
	end
	return v
end

-- Plan du salon procédural (repère monde) : 9 socles en arc au fond (z -), Porte de l'Arène au fond au centre, sortie devant (z +), arrivée au milieu.
function CastleHall.fallback()
	local O, F = CastleHall.ORIGIN, CastleHall.FALLBACK
	local slots = {}
	for i = 1, CastleHall.SLOTS do
		local a = (i - 1) / (CastleHall.SLOTS - 1) * math.pi - math.pi -- de -pi (gauche) à 0 (droite), arc au fond
		slots[i] = { x = O.x + math.cos(a) * (F.w * 0.36), y = O.y + 1, z = O.z + math.sin(a) * (F.d * 0.36) }
	end
	return {
		box = { cx = O.x, cy = O.y + F.h / 2, cz = O.z, sx = F.w, sy = F.h, sz = F.d },
		floorY = O.y,
		slots = slots,
		porte = { x = O.x, y = O.y + 4, z = O.z - F.d / 2 + 2 },
		exit = { x = O.x, y = O.y + 1, z = O.z + F.d / 2 - 5 },
		spawn = { x = O.x, y = O.y + 4, z = O.z + F.d / 2 - 12 },
	}
end

-- Plan à partir d'un modèle posé : box = { cx, cy, cz, sx, sy, sz } (boîte englobante, bas = plancher), slots = liste de { x, y, z } (SlotPet),
-- porte = { x, y, z } (PorteArene) ou nil, arrive = { x, z } (pièce `Teleport` du modèle, optionnelle, dans la boîte : sinon calculée). Arrivée : du côté opposé à la Porte de l'Arène, à 30 % de la demi-boîte du centre ; sortie : 4 studs
-- derrière l'arrivée. Sans PorteArene : porte procédurale au fond (z -). Les SlotPet manquants sont complétés par ceux du plan procédural.
function CastleHall.layout(box, slots, porte, arrive)
	if type(box) ~= "table" then
		return CastleHall.fallback()
	end
	local fb = CastleHall.fallback()
	local floorY = num(box.cy, 0) - num(box.sy, 0) / 2
	local cx, cz = num(box.cx, 0), num(box.cz, 0)
	local p = porte
	if type(p) ~= "table" then
		p = { x = cx, y = floorY + 4, z = cz - num(box.sz, 0) / 2 + 2 }
	end
	local dx, dz = cx - p.x, cz - p.z
	local d = math.sqrt(dx * dx + dz * dz)
	if d < 1e-6 then
		dx, dz, d = 0, 1, 1
	end
	local ux, uz = dx / d, dz / d
	local reach = 0.3 * math.max(4, math.min(num(box.sx, 8), num(box.sz, 8)) / 2)
	local spawn = { x = cx + ux * reach, y = floorY + 4, z = cz + uz * reach }
	if type(arrive) == "table" and type(arrive.x) == "number" and type(arrive.z) == "number" and arrive.x == arrive.x and arrive.z == arrive.z
		and math.abs(arrive.x - cx) <= num(box.sx, 0) / 2 and math.abs(arrive.z - cz) <= num(box.sz, 0) / 2 then -- repère `Teleport` du modèle (dans la boîte) : arrivée voulue par le modeleur
		spawn = { x = arrive.x, y = floorY + 4, z = arrive.z }
	end
	local out = {}
	for i = 1, CastleHall.SLOTS do
		local sl = type(slots) == "table" and slots[i] or nil
		if type(sl) == "table" then
			out[i] = { x = num(sl.x, 0), y = num(sl.y, floorY), z = num(sl.z, 0) }
		else
			local f = fb.slots[i]
			out[i] = { x = cx + (f.x - CastleHall.ORIGIN.x), y = floorY + 1, z = cz + (f.z - CastleHall.ORIGIN.z) }
		end
	end
	return {
		box = { cx = cx, cy = num(box.cy, 0), cz = cz, sx = num(box.sx, 0), sy = num(box.sy, 0), sz = num(box.sz, 0) },
		floorY = floorY,
		slots = out,
		porte = { x = p.x, y = num(p.y, floorY + 4), z = p.z },
		exit = { x = spawn.x + ux * 4, y = floorY + 1, z = spawn.z + uz * 4 },
		spawn = spawn,
	}
end

-- Le point (x, y, z) est-il dans le salon (boîte élargie de `margin`) ?
function CastleHall.inside(L, x, y, z, margin)
	local b = L.box
	local m = num(margin, 0)
	return math.abs(num(x, 1e9) - b.cx) <= b.sx / 2 + m and math.abs(num(z, 1e9) - b.cz) <= b.sz / 2 + m and num(y, -1e9) >= L.floorY - CastleHall.FALL and num(y, 1e9) <= L.floorY + b.sy + 40
end

-- Faut-il replacer ce joueur (déclaré « dans le salon ») ? Sous la dalle de plus de FALL studs, ou à plus de OUT studs hors de la boîte.
function CastleHall.needsRescue(L, x, y, z)
	if num(y, -1e9) < L.floorY - CastleHall.FALL then
		return true
	end
	local b = L.box
	return math.abs(num(x, 1e9) - b.cx) > b.sx / 2 + CastleHall.OUT or math.abs(num(z, 1e9) - b.cz) > b.sz / 2 + CastleHall.OUT
end

-- Point de retour devant la porte du donjon : `dist` studs devant l'invite, du côté de la place (0, 0). Jamais SUR l'invite (pas de ré-entrée immédiate).
function CastleHall.outside(ex, ez, dist)
	local d = math.sqrt(ex * ex + ez * ez)
	local k = num(dist, 12)
	if d < 1e-6 then
		return ex, ez + k
	end
	return ex - ex / d * k, ez - ez / d * k
end

-- Galerie des 9 socles : les espèces les plus rares du bestiaire (rareté décroissante, puis ordre de Config.PETS), hors espèces d'événement.
function CastleHall.gallery(Config, n)
	local list = {}
	for i, p in ipairs(Config.PETS) do
		if p.event == nil and type(p.tier) == "number" then
			list[#list + 1] = { i = i, t = p.tier }
		end
	end
	table.sort(list, function(a, b)
		if a.t == b.t then
			return a.i < b.i
		end
		return a.t > b.t
	end)
	local out = {}
	for k = 1, math.min(num(n, CastleHall.SLOTS), #list) do
		out[k] = list[k].i
	end
	return out
end

return CastleHall
