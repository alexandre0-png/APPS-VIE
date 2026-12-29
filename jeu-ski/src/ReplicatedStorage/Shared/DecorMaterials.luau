--!strict
-- DecorMaterials : règles PURES qui donnent à chaque pièce d'un modèle Blender son matériau PBR (testées sous Lune).
-- Entrées : nom du modèle et nom de la pièce (`Clé__RRGGBB`, Roblox ignore les matériaux du FBX). Sortie : matériau Roblox,
-- MaterialVariant (Config/Materials), et éventuellement couleur / réflectance / transparence. La teinte `RRGGBB` reste la couleur
-- de la pièce : elle multiplie la ColorMap claire de la variante. Variante absente du jeu : l'aspect d'origine du matériau de base
-- (bois, pierre, béton, métal de Roblox) reste, ce qui est déjà mieux qu'un plastique uni. Clé inconnue : nil (pièce inchangée).
local DecorMaterials = {}

-- `surface` : SurfaceAppearance à cloner dans la pièce (Config/Materials.Surfaces) ; si elle manque, matériau, variante et teinte servent de repli.
export type Look = { material: string, variant: string?, color: { number }?, reflectance: number?, transparency: number?, surface: string? }

local SNOW: Look = { material = "Snow" } -- prend la variante du terrain (Ski_Poudreuse) par l'override du matériau de base
local BARK: Look = { material = "Wood", variant = "Ski_Ecorce" }
local NEEDLES: Look = { material = "LeafyGrass", variant = "Ski_Aiguilles" }
-- cartes de branches en alpha mapping (assets/fbx_v5) : couleur, transparence et neige viennent de la SurfaceAppearance
local BRANCHES: Look = { material = "LeafyGrass", variant = "Ski_Aiguilles", surface = "Ski_Rameaux" }
local BARE: Look = { material = "Wood", variant = "Ski_Ecorce", surface = "Ski_Rameaux_Nus" } -- branches de mélèze sans aiguilles
local OLDWOOD: Look = { material = "Wood", variant = "Ski_BoisVieux" }
local SIDING: Look = { material = "WoodPlanks", variant = "Ski_Bardage" }
local LOGS: Look = { material = "WoodPlanks", variant = "Ski_Rondins" }
local SHINGLE: Look = { material = "WoodPlanks", variant = "Ski_Bardeaux" }
local LAUZE: Look = { material = "Slate", variant = "Ski_Lauze" }
local TOLE: Look = { material = "Metal", variant = "Ski_Tole" }
local STONE: Look = { material = "Cobblestone", variant = "Ski_Pierre" }
local CREPI: Look = { material = "Concrete", variant = "Ski_Crepi" }
local CONCRETE: Look = { material = "Concrete", variant = "Ski_Beton" }
local STEEL: Look = { material = "Metal", variant = "Ski_Acier" }
local PAINT: Look = { material = "SmoothPlastic", variant = "Ski_Peinture" }
local RUBBER: Look = { material = "Rubber", variant = "Ski_Caoutchouc" }
local FABRIC: Look = { material = "Fabric" }
local ROCK: Look = { material = "Rock", variant = "Ski_RocheBloc" } -- rochers : même texture que le terrain, tuile plus petite
local ICE: Look = { material = "Ice", variant = "Ski_Glace" }

-- Clé (minuscules) → aspect fixe.
local FIXED: { [string]: Look } = {}
local function set(look: Look, keys: { string })
	for _, k in ipairs(keys) do
		FIXED[k] = look
	end
end
set(SNOW, { "neige", "boule" })
set(ICE, { "glace" })
set(ROCK, { "roche" })
set(BARK, { "tronc", "branche", "branches", "rameau", "moignon", "souche", "sommet", "buche", "pilebois", "tige", "marque" })
set(NEEDLES, { "feuillage", "feuillage2", "coeur", "cime", "aiguilles" })
set(BRANCHES, { "rameaux" })
set(BARE, { "ramilles" })
set(OLDWOOD, {
	"appui",
	"balcon",
	"balustre",
	"chevrons",
	"croisillon",
	"volets",
	"porte",
	"faitage",
	"linteau",
	"auvent",
	"contrefiche",
	"piquet",
	"rack",
	"table",
	"piedtable",
	"terrasse",
	"plancher",
	"jacuzzi",
	"boutsrondins",
	"coupe",
	"p",
})
set(CONCRETE, { "beton", "dalle", "quai", "escalier" })
set(STEEL, {
	"bride",
	"boulon",
	"echelle",
	"echelon",
	"plateforme",
	"platine",
	"fourche",
	"rail",
	"antenne",
	"axe",
	"moyeu",
	"roue",
	"rayons",
	"cable",
	"corps",
	"alu",
	"suspente",
	"pivot",
	"repose",
	"pince",
	"balancier",
	"arceau",
	"rebord",
	"rouleau",
	"tole",
	"perche",
	"ressort",
	"tuyau",
	"helice",
	"lame",
	"fraise",
	"lanterne",
	"boitier",
	"accoudoir",
	"poignee",
	"diagonale",
	"entretoise",
	"garde",
	"montant",
	"flasque",
	"poulie",
	"lanterneau",
	"garde-corps",
	"garde-cable",
})
set(RUBBER, { "pare-chocs", "repose-pieds", "chocs", "pieds", "joint", "chenille", "tapis" })
set(PAINT, {
	"caisse",
	"peint",
	"capot",
	"cabine",
	"balise",
	"enseigne",
	"portillon",
	"assiette",
	"gyro",
	"bande",
	"planche",
	"symbole",
	"croix",
	"nez",
	"oeil",
	"bord",
	"ski",
	"skis",
	"ceinture",
	"jupe",
	"montants",
})
set(FABRIC, { "banderole", "banniere", "drapeau", "fanion", "parasol", "toile", "echarpe", "filet", "corde", "auventa", "auventb", "siege", "banquette" })

local WALLS = {
	murs = true,
	murshaut = true,
	mursbas = true,
	mursavant = true,
	murscote = true,
	mursarriere = true,
	pignon = true,
	pignonavance = true,
	ailemurs = true,
	ailesoub = true,
	avancee = true,
	avanceehaut = true,
	tour = true,
	appentis = true,
}
local ROOFS = { toit = true, toitappentis = true, toitavance = true, toittour = true }
local MASONRY = { soubassement = true, cheminee = true, marche = true, colonne = true, bassin = true, socle = true }
-- Clés ambiguës : bois si la teinte est celle d'un bois, sinon métal.
local WOOD_OR_STEEL = {
	mat = true,
	traverse = true,
	barre = true,
	cadre = true,
	lisse = true,
	poteau = true,
	bras = true,
	pied = true,
	rampe = true,
	chassis = true,
	tete = true,
	chapeau = true,
	assise = true,
	dossier = true,
	galet = true,
}
local GLASS = { fenetres = true, vitre = true, vitres = true, phare = true, eau = true }
local LOG_MODELS = { "Chalet_", "Mazot_", "Ecole_" } -- constructions en rondins (pièces BoutsRondins)
local METAL_ROOF_MODELS = { "Gondola_Station", "Ecole_", "Carpet_", "Remisage_", "Gare_" }

-- Équipement du joueur (`Equip_*`). Roblox n'a pas de vernis (clearcoat) : une laque lisse et une légère réflectance en tiennent lieu.
-- La couleur de la coque est remplacée par celle de l'objet équipé (Glisse/EquipmentModels).
local EQUIP: { [string]: Look } = {
	coque = { material = "SmoothPlastic", variant = "Ski_Peinture", reflectance = 0.12 }, -- topsheet, casque, cadre
	motif = { material = "SmoothPlastic", variant = "Ski_Peinture", reflectance = 0.08 },
	noir = { material = "SmoothPlastic", variant = "Ski_Peinture", reflectance = 0.03 }, -- semelle, chant, corps des fixations
	carre = { material = "Metal", variant = "Ski_Acier", reflectance = 0.2 },
	gomme = RUBBER,
	sangle = FABRIC,
	ecran = { material = "Glass", reflectance = 0.45 },
}
local EQUIP_FABRIC: { [string]: boolean } = { Equip_Cou = true, Equip_Sac = true } -- textile : ni laque ni reflet

local function startsWith(s: string, list: { string }): boolean
	for _, p in ipairs(list) do
		if string.sub(s, 1, #p) == p then
			return true
		end
	end
	return false
end

-- Clé et couleur d'un nom de pièce `Clé__RRGGBB` (clé en minuscules) ; nil si le nom ne suit pas la convention.
function DecorMaterials.parse(partName: string): (string?, number?, number?, number?)
	-- suffixe de matière facultatif (`Murs__D2B48C__rondins`, nom d'objet des FBX) et tirets admis dans la clé (`Garde-corps`)
	local key, hex, rest = string.match(partName, "^([%w_%-]+)__(%x%x%x%x%x%x)(.*)$")
	if not key or not hex or (rest ~= "" and not string.match(rest, "^__[%w_%-]+$")) then
		return nil, nil, nil, nil
	end
	return string.lower(key), tonumber(string.sub(hex, 1, 2), 16), tonumber(string.sub(hex, 3, 4), 16), tonumber(string.sub(hex, 5, 6), 16)
end

-- Teinte de bois : dominante rouge nette sur le bleu (bruns, ocres), jamais un gris ni une couleur vive de peinture.
function DecorMaterials.isWood(r: number, g: number, b: number): boolean
	return r > g and g >= b and r - b >= 28 and r - b <= 110 and r <= 215
end

-- Gris neutre ou gris chaud très peu saturé (pierre, enduit, béton, acier).
function DecorMaterials.isGrey(r: number, g: number, b: number): boolean
	return math.max(r, g, b) - math.min(r, g, b) <= 26
end

-- Patine des laques vives du matériel d'exploitation (pylônes, cabines, sièges, dameuse) : un rouge pur lit comme du plastique.
-- La teinte est ramenée vers son gris (desat) et assombrie (darken) quand sa saturation dépasse minSpread. Les piquets, balises et
-- panneaux de piste gardent leur couleur de sécurité intacte (lisibilité des pistes).
DecorMaterials.Patina = {
	desat = 0.3,
	darken = 0.9,
	minSpread = 110, -- max(r,g,b) - min(r,g,b)
	models = { "Pylon_", "Gondola_", "Chair_", "Tbar_", "Carpet_", "Dameuse", "CanonNeige" },
}

function DecorMaterials.patina(r: number, g: number, b: number, cfg: any): (number, number, number)
	if math.max(r, g, b) - math.min(r, g, b) < cfg.minSpread then
		return r, g, b
	end
	local luma = 0.299 * r + 0.587 * g + 0.114 * b
	local function f(c: number): number
		return math.clamp(math.floor((c + (luma - c) * cfg.desat) * cfg.darken + 0.5), 0, 255)
	end
	return f(r), f(g), f(b)
end

local resolveLook: (modelName: string, partName: string) -> Look?

-- Aspect de la pièce `partName` du modèle `modelName`, ou nil (pièce laissée telle quelle : nom hors convention, clé inconnue, lueurs).
function DecorMaterials.resolve(modelName: string, partName: string): Look?
	local look = resolveLook(modelName, partName)
	if look == PAINT and startsWith(modelName, DecorMaterials.Patina.models) then
		local _, r, g, b = DecorMaterials.parse(partName)
		local pr, pg, pb = DecorMaterials.patina(r :: number, g :: number, b :: number, DecorMaterials.Patina)
		if pr ~= r or pg ~= g or pb ~= b then
			return { material = PAINT.material, variant = PAINT.variant, color = { pr, pg, pb } }
		end
	end
	return look
end

-- Aspect de la pièce `partName` du modèle `modelName`, ou nil (pièce laissée telle quelle : nom hors convention, clé inconnue, lueurs).
function resolveLook(modelName: string, partName: string): Look?
	local key, r, g, b = DecorMaterials.parse(partName)
	if not key or not r or not g or not b then
		return nil
	end
	if string.sub(modelName, 1, 6) == "Equip_" then
		return if key == "coque" and EQUIP_FABRIC[modelName] then FABRIC else EQUIP[key]
	end
	if key == "lueur" then
		return nil -- lampes : gérées par NightLights
	end
	if key == "pointe" then
		return if string.sub(modelName, 1, 4) == "Pole" then PAINT else NEEDLES
	end
	if GLASS[key] then
		if key == "fenetres" or (key == "vitres" and string.sub(modelName, 1, 15) == "Gondola_Station") then
			return { material = "Glass", color = { 46, 58, 76 }, reflectance = 0.4 }
		end
		if key == "phare" or key == "eau" then
			return { material = "Glass", reflectance = 0.3, transparency = if key == "phare" then 0 else 0.35 }
		end
		return { material = "Glass", color = { 70, 90, 105 }, reflectance = 0.3, transparency = 0.6 } -- vitres de cabine : verre fumé
	end
	local fixed = FIXED[key]
	if fixed then
		return fixed
	end
	if ROOFS[key] then
		if startsWith(modelName, METAL_ROOF_MODELS) then
			return TOLE
		elseif string.sub(modelName, 1, 8) == "Gondola_" then
			return PAINT -- toit de cabine
		end
		return if r - b >= 12 then SHINGLE else LAUZE -- toits bruns : tavaillons de bois ; gris : lauzes
	end
	if WALLS[key] then
		if DecorMaterials.isWood(r, g, b) then
			return if startsWith(modelName, LOG_MODELS) then LOGS else SIDING
		end
		return CREPI
	end
	if MASONRY[key] then
		return if string.sub(modelName, 1, 7) == "Carpet_" then STEEL else STONE
	end
	if WOOD_OR_STEEL[key] then
		if DecorMaterials.isWood(r, g, b) then
			return OLDWOOD
		elseif key == "pied" and string.sub(modelName, 1, 6) == "Mazot_" then
			return STONE -- les mazots reposent sur des pieds de pierre
		elseif key == "assise" or key == "dossier" then
			return FABRIC -- garniture des sièges
		elseif key == "galet" and math.max(r, g, b) < 60 then
			return RUBBER -- galets à bandage caoutchouc des pylônes
		elseif key == "rampe" and DecorMaterials.isGrey(r, g, b) and r > 120 then
			return CONCRETE -- rampe d'accès de gare
		elseif DecorMaterials.isGrey(r, g, b) or math.max(r, g, b) < 70 then
			return STEEL
		end
		return PAINT -- couleur vive : pièce laquée (mât de balisage rouge, lisse jaune, châssis de dameuse)
	end
	return nil
end

-- Indice de teinte 0..count-1 d'un arbre, tirage uniforme par hachage de sa position (un bruit lissé concentrerait 90 % des arbres
-- sur les teintes médianes).
function DecorMaterials.tintIndex(x: number, z: number, count: number): number
	local h = math.sin(x * 12.9898 + z * 78.233) * 43758.5453
	return math.floor((h - math.floor(h)) * count) % count
end

-- Teinte d'une SurfaceAppearance de branches : multiplie toute la carte, neige comprise. Même tirage que forestTint autour d'un blanc
-- assombri (cfg.surfaceBase), amplitude réduite (cfg.surfaceSpread) pour que la neige reste blanche.
function DecorMaterials.surfaceTint(u: number, v: number, cfg: any): (number, number, number)
	local b = cfg.surfaceBase
	return DecorMaterials.forestTint(b, b, b, u, v, { spread = cfg.surfaceSpread, warm = cfg.surfaceWarm })
end

-- Couleur d'une pièce de feuillage pour un élément de forêt : facteur de luminosité et glissement chaud/froid déterministes.
-- `u`, `v` dans [0,1) (tirages propres à l'élément) ; `cfg` = Config/Materials.ForestTint. Retourne r, g, b bornés à 0..255.
function DecorMaterials.forestTint(r: number, g: number, b: number, u: number, v: number, cfg: any): (number, number, number)
	local k = 1 + (u * 2 - 1) * cfg.spread
	local w = (v * 2 - 1) * cfg.warm
	local function c(x: number): number
		return math.clamp(math.floor(x + 0.5), 0, 255)
	end
	return c(r * k * (1 + w)), c(g * k), c(b * k * (1 - w))
end

return DecorMaterials
