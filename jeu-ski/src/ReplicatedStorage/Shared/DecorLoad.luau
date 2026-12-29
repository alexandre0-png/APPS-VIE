--!strict
-- DecorLoad : règles pures du chargement des modèles Blender téléversés (Config/DecorAssets) : validation des ids, ordre de
-- chargement (ce qui se voit en premier d'abord), plan de réessais borné, lecture du suffixe de couleur `Nom__RRGGBB`.
-- Aucune API Roblox : testé sous Lune. Le chargement réel (InsertService) est dans ServerScriptService/Tracks/DecorLoader.
local DecorLoad = {}

DecorLoad.MAX_ATTEMPTS = 3
DecorLoad.BASE_DELAY = 2 -- s ; 2, 4 puis abandon (le repli procédural reste)
DecorLoad.MAX_DELAY = 8
DecorLoad.PARALLEL = 4 -- chargements simultanés maximum
DecorLoad.TIMEOUT = 20 -- s par tentative
DecorLoad.MAX_PARTS = 200 -- pièces (BasePart) maximum par modèle chargé ; au-delà : repli procédural

function DecorLoad.acceptableParts(count: number): boolean
	return type(count) == "number" and count == count and count >= 1 and count <= DecorLoad.MAX_PARTS
end

-- Groupes chargés en premier : ce que le joueur voit dès l'arrivée au village et sur les remontées.
local PRIORITY = {
	"Gondola_",
	"Chair_",
	"Carpet_",
	"Equip_", -- équipement du joueur : toujours au premier plan
	"Dragline_",
	"Pylon_Lift_A",
	"Pylon_Lift_B",
	"Chalet_",
	"Sign_Trail_",
	"Hotel_",
	"Restaurant_",
	"Ecole_",
	"Mazot_",
	"Boutique_",
	"Garderie",
	"Salon_",
	"Remisage_",
	"Gare_",
	"Mur_Neige",
	"Lampadaire",
	"Tree_Spruce_D",
	"Tree_Spruce_F",
	"Tree_Pine_A",
	"Tree_Fir_A",
}

function DecorLoad.validId(id: any): boolean
	return type(id) == "number" and id == id and id >= 1 and id < 2 ^ 53 and id % 1 == 0
end

local function rank(name: string): number
	for i, prefix in ipairs(PRIORITY) do
		if string.sub(name, 1, #prefix) == prefix and not string.find(name, "_LOD1", 1, true) then
			return i
		end
	end
	return #PRIORITY + 1
end

-- Liste ordonnée { {name, id} } : ids valides seulement, noms texte non vides, priorité puis ordre alphabétique (déterministe).
function DecorLoad.plan(assets: { [any]: any }): { { name: string, id: number } }
	local list = {}
	for name, id in pairs(assets) do
		if type(name) == "string" and name ~= "" and DecorLoad.validId(id) then
			table.insert(list, { name = name, id = id :: number })
		end
	end
	table.sort(list, function(a, b)
		local ra, rb = rank(a.name), rank(b.name)
		if ra ~= rb then
			return ra < rb
		end
		return a.name < b.name
	end)
	return list
end

-- Délai avant la tentative `attempt` (1 = immédiate) ; nil au-delà du maximum.
function DecorLoad.delayBefore(attempt: number): number?
	if attempt < 1 or attempt > DecorLoad.MAX_ATTEMPTS then
		return nil
	end
	if attempt == 1 then
		return 0
	end
	return math.min(DecorLoad.BASE_DELAY * 2 ^ (attempt - 2), DecorLoad.MAX_DELAY)
end

-- `Nom__RRGGBB` → r, g, b (0..255) ou nil.
function DecorLoad.parseColor(partName: string): (number?, number?, number?)
	-- suffixe de matière facultatif (`Murs__D2B48C__rondins`) et tirets admis (`Garde-corps__8D949C`)
	local hex, rest = string.match(partName, "^[%w_%-]+__(%x%x%x%x%x%x)(.*)$")
	if not hex or (rest ~= "" and not string.match(rest, "^__[%w_%-]+$")) then
		return nil, nil, nil
	end
	return tonumber(string.sub(hex, 1, 2), 16), tonumber(string.sub(hex, 3, 4), 16), tonumber(string.sub(hex, 5, 6), 16)
end

-- Les modèles de porteurs/gares sont aussi nécessaires côté client (LiftVisuals) : groupe « lift » du catalogue.
-- Modèles instanciés localement (AmbientClient : dameuse, canon ; ForestClient : arbres, sous-bois, rochers, bosquets).
-- Variantes _LOD1 des remontées : hors catalogue (donc sans groupe), choisies par LiftVisuals et PylonVisuals selon la distance.
local CLIENT_MODELS: { [string]: boolean } = {
	Dameuse = true,
	CanonNeige = true,
	Pin_Nain = true,
	Arbre_Mort = true,
	Souche = true,
	Pole_Marker = true,
	Equip_Ski = true, -- figurants proches (Shared/GearDress)
	Equip_Casque = true,
	Equip_Masque = true,
	Gondola_Cabin_LOD1 = true,
	Pylon_Lift_A_LOD1 = true,
	Pylon_Lift_B_LOD1 = true,
}
local CLIENT_PREFIXES = { "Tree_", "Sapling_", "Shrub_", "Log_", "Bosquet_", "Rocher_" }

function DecorLoad.needsClient(group: string?, name: string?): boolean
	if group == "lift" then
		return true
	end
	if name == nil then
		return false
	end
	if CLIENT_MODELS[name] then
		return true
	end
	for _, prefix in ipairs(CLIENT_PREFIXES) do
		if string.sub(name, 1, #prefix) == prefix then
			return true
		end
	end
	return false
end

-- Modèles téléversés mais posés NULLE PART (ni plan de forêt, ni village, ni repère, ni script) : ils ne sont pas chargés.
-- tests/perf_rendu.luau échoue si l'un d'eux redevient utilisé : le retirer alors de cette liste.
DecorLoad.UNUSED = {
	Bosquet_A = true,
	Bosquet_B = true,
	Bosquet_C = true,
	Carpet_Canopy = true,
	Gondola_StationTop = true, -- relief trop incliné sous la gare haute (tools/reel/gares.luau)
	Lodge_VIP = true, -- le salon VIP est construit par pièces (creux) ; modèle plein gardé au catalogue
	Rocher_A = true,
	Rocher_B = true,
	Tree_Spruce_C = true,
	Tree_Spruce_C_LOD1 = true,
} :: { [string]: boolean }

-- Table des ids réellement à charger (Config/DecorAssets sans les modèles inutilisés).
function DecorLoad.loadable(assets: { [any]: any }): { [any]: any }
	local out = {}
	for name, id in pairs(assets) do
		if not DecorLoad.UNUSED[name] then
			out[name] = id
		end
	end
	return out
end

return DecorLoad
