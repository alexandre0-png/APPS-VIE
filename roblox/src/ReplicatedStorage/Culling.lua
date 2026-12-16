-- ModuleScript : ReplicatedStorage/Shared/Culling
-- Masquage des zones éloignées, côté client, SANS toucher à StreamingEnabled : logique PURE testée hors de Roblox. Une zone (domaine : plateau et contenu) plus
-- loin que `cullAt` du joueur est masquée (transparence locale, lumières, particules et étiquettes coupées) ; elle réapparaît en dessous de `showAt`
-- (hystérésis : pas de clignotement à la limite). Le travail est découpé en lots (`chunks`) pour ne jamais bloquer une image.
local Culling = {}

-- Retourne true si la zone doit être MASQUÉE. wasCulled : état actuel. Distance invalide (nil, NaN) : on ne masque rien (sûr).
function Culling.decide(distance, wasCulled, cullAt, showAt)
	if type(distance) ~= "number" or distance ~= distance then
		return false
	end
	if wasCulled then
		return distance > showAt
	end
	return distance > cullAt
end

-- Distance horizontale d'un point à une zone circulaire, bord compris (0 dans la zone).
function Culling.distanceTo(px, pz, zone)
	local d = math.sqrt((px - zone.x) ^ 2 + (pz - zone.z) ^ 2) - zone.radius
	return d > 0 and d or 0
end

-- PASSE 3 MONDE : distance horizontale d'un point à un rectangle { x0, x1, z0, z1 } (0 dedans) ; zone rectangulaire ou circulaire (distanceTo). Pur.
function Culling.distanceToRect(px, pz, r)
	local dx = math.max(r.x0 - px, 0, px - r.x1)
	local dz = math.max(r.z0 - pz, 0, pz - r.z1)
	return math.sqrt(dx * dx + dz * dz)
end
function Culling.distanceToZone(px, pz, zone)
	if zone.x0 then
		return Culling.distanceToRect(px, pz, zone)
	end
	return Culling.distanceTo(px, pz, zone)
end

-- PASSE 3 MONDE (« truc blanc au milieu de nulle part ») : emprises HORS CARTE à masquer de loin. Les salles à pièges du Château (Castle : x = ORIGIN.x ± largeur,
-- de l'entrée jusqu'au bâtiment de fond, 45 studs après la dernière salle) flottaient dans le vide à l'est de la carte, visibles depuis le plateau et le
-- coin nord-est (pâles dans la brume) ; le salon du Château (CastleHall, 300 studs en l'air) aussi. Masquées localement au-delà de cullAt, visibles dès qu'on y est
-- (ou que la caméra d'une cinématique y est). Pur : { name, root = "World" | "Workspace", x0, x1, z0, z1 }.
function Culling.offMapZones(Castle, CastleHall)
	local out = {}
	if Castle and Castle.ORIGIN then
		local O, W, L, N = Castle.ORIGIN, Castle.ROOM_WIDTH or 40, Castle.ROOM_LENGTH or 56, Castle.ROOMS or 5
		out[#out + 1] = { name = "CastleRun", root = "World", x0 = O.x - W / 2 - 30, x1 = O.x + W / 2 + 30, z0 = O.z - N * L - 80, z1 = O.z + 20 }
	end
	if CastleHall and CastleHall.ORIGIN then
		local O = CastleHall.ORIGIN
		local half = 80
		out[#out + 1] = { name = "CastleHall", root = "Workspace", x0 = O.x - half, x1 = O.x + half, z0 = O.z - half, z1 = O.z + half }
	end
	return out
end

-- Découpe une liste en lots de `size` éléments (au moins 1).
function Culling.chunks(list, size)
	size = math.max(1, math.floor(size or 1))
	local out = {}
	for i = 1, #list, size do
		local lot = {}
		for j = i, math.min(i + size - 1, #list) do
			lot[#lot + 1] = list[j]
		end
		out[#out + 1] = lot
	end
	return out
end

-- Registre partagé (une seule machine virtuelle client) : instances dont Culling.client a lui-même coupé `Enabled` (masquage d'une zone). Culling.client ne
-- rallume QUE celles-ci (un effet éteint par le jeu ou par LightLod reste éteint) ; LightLod ne rallume jamais une instance présente ici. Clés faibles : pas de fuite.
Culling.held = setmetatable({}, { __mode = "k" })

-- Niveau de détail des animations locales (pets « Bob », œufs, marqueurs, barrières). Pur. Distance invalide : on anime (sûr, comportement d'avant).
-- cfg = { near, far, every } : sous `near` studs de la caméra, chaque image ; jusqu'à `far`, une image sur `every` (décalée par `slot` pour étaler la charge) ;
-- au-delà de `far`, jamais. Renvoie "full", "mid" ou "off".
function Culling.lodTier(distance, cfg)
	if type(distance) ~= "number" or distance ~= distance or type(cfg) ~= "table" then
		return "full"
	end
	if distance <= (cfg.near or math.huge) then
		return "full"
	end
	if distance <= (cfg.far or math.huge) then
		return "mid"
	end
	return "off"
end

-- true si l'élément doit être animé à l'image `frame` (entier croissant). `slot` : index stable de l'élément (étale le travail des éléments « mid »).
function Culling.lodDue(distance, frame, slot, cfg)
	local tier = Culling.lodTier(distance, cfg)
	if tier == "full" then
		return true
	end
	if tier == "off" then
		return false
	end
	local every = math.max(1, math.floor((cfg and cfg.every) or 1))
	return ((math.floor(frame or 0) + math.floor(slot or 0)) % every) == 0
end

return Culling
