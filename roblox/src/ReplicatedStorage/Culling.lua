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
