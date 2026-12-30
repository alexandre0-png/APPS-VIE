--!strict
-- DecorFit : règles PURES de remplacement des repères procéduraux par les modèles Blender (testées sous Lune).
-- Un modèle n'est utilisé que s'il existe ET si sa boîte englobante correspond à la taille du catalogue (Config/DecorModels) à `tol` près ;
-- sinon le repère procédural reste (repli). Pivot du modèle : centre de la base, au sol (convention Blender du jeu).
local DecorFit = {}

DecorFit.TOLERANCE = 0.15 -- écart relatif maximal par axe entre la taille du modèle et celle du catalogue

-- Retourne (ok, pire écart relatif). `actual`, `expected` = { x, y, z } en studs.
function DecorFit.fit(actual: { number }, expected: { number }, tol: number?): (boolean, number)
	local limit = tol or DecorFit.TOLERANCE
	local worst = 0
	for i = 1, 3 do
		local a, e = actual[i], expected[i]
		if type(a) ~= "number" or type(e) ~= "number" or a ~= a or e ~= e or e <= 0 or a <= 0 or a == math.huge then
			return false, math.huge
		end
		worst = math.max(worst, math.abs(a - e) / e)
	end
	return worst <= limit, worst
end

DecorFit.UNIFORM_TOLERANCE = 0.03 -- écart relatif admis entre les échelles des trois axes

-- Facteur qui ramène un modèle importé (`actual`, unités brutes de l'import) à sa taille Blender (`real`), ou nil si les trois axes ne
-- s'accordent pas (modèle déformé, mauvais identifiant) : le modèle est alors refusé, jamais étiré.
function DecorFit.scaleFor(actual: { number }, real: { number }): number?
	local lo, hi = math.huge, 0
	for i = 1, 3 do
		local a, r = actual[i], real[i]
		if type(a) ~= "number" or type(r) ~= "number" or a ~= a or r ~= r or a <= 0 or r <= 0 or a == math.huge or r == math.huge then
			return nil
		end
		lo, hi = math.min(lo, r / a), math.max(hi, r / a)
	end
	if hi / lo - 1 > DecorFit.UNIFORM_TOLERANCE then
		return nil
	end
	return real[2] / actual[2]
end

-- Modèle de pylône selon la hauteur cable-sol à habiller : Pylon_Lift_B (55 studs) dès 45 studs, sinon Pylon_Lift_A (40 studs).
function DecorFit.pylonModel(height: number): string
	return if height >= 45 then "Pylon_Lift_B" else "Pylon_Lift_A"
end

-- Modèle de porteur selon le type de remontée et le nombre de places.
function DecorFit.carrierModel(liftType: string, seats: number): string?
	if liftType == "gondola" then
		return "Gondola_Cabin"
	elseif liftType == "chair" then
		return if seats >= 6 then "Chair_6" elseif seats >= 4 then "Chair_4" else "Chair_3"
	elseif liftType == "drag" then
		return "Dragline_Plate"
	elseif liftType == "carpet" then
		return "Carpet_Belt"
	end
	return nil
end

-- Modèle de gare basse/haute (`liftType` = Config/Lifts.type, `side` = "bottom" ou "top"), nil : abri procédural.
function DecorFit.stationModel(liftType: string, side: string): string?
	if liftType == "gondola" then
		return if side == "bottom" then "Gondola_StationBottom" else "Gare_Telecabine_Haute" -- en haut : halle sur soutènements, le sol descend côté aval
	end
	return "Gare_Remontee" -- tapis, téléskis, télésièges : abri traversant (18 × 22 studs), le même en bas et en haut
end

-- Calage d'un modèle sur son repère : rotation en lacet (degrés) et décalage latéral (studs, vers la voie de retour = droite de la ligne).
-- Sens des axes relevé sur un vrai serveur (assets/src/gen_decor_real.py) : (x, y, z) Blender → (−x, z, y) Roblox.
-- Gares de télécabine : +X Blender = amont, donc −X Roblox = amont, amené sur −Z du repère (amont) par un lacet de −90° : roue et rampe du bas
-- côté aval, enseigne à droite de la montée (vers la place du village). Voies à ±4 dans le modèle (écart 8 = LiftLogic.RETURN_OFFSET) → modèle
-- décalé de 4 studs : une voie sur la ligne, l'autre sur la voie de retour.
-- Modèles Blender avec un « devant » : Blender oriente la façade vers −Y (convention des modèles du jeu), le jeu pose la façade vers +Z
-- du repère : lacet de 180° pour ces modèles. Arbres, rochers, lampadaires, fontaine : symétriques, aucun lacet.
local FRONT_FLIP = {
	"Hotel_",
	"Restaurant_",
	"Ecole_",
	"Mazot_",
	"Chalet_",
	"Shop_",
	"Office_",
	"Lodge_",
	"Refuge_",
	"Boutique_",
	"Garderie",
	"Remisage_",
	"Salon_",
	"Banc",
	"RatelierSkis",
	"BonhommeNeige",
	"Banniere",
	"Dameuse",
	"CanonNeige",
	"Sign_Trail_",
	"Net_Fence",
}

-- `drop` : profondeur (studs) enterrée du modèle, sa base est posée d'autant sous celle du repère.
DecorFit.STATION_DEPTH = 3 -- socles de Gare_Remontee : le relief descend jusqu'à 3 studs sous l'emprise (tools/reel/gares_remontees.luau)
DecorFit.TOP_STATION_DEPTH = 10 -- pieds de Gare_Telecabine_Haute : le talus aval descend à -10 studs sous le bord de l'emprise (tools/reel/gare_murs.luau)
function DecorFit.placement(modelName: string): { yaw: number, shift: number, drop: number? }
	if modelName == "Gare_Telecabine_Haute" then -- voies à ±4 dans le modèle, comme la gare basse
		return { yaw = 180, shift = 4, drop = DecorFit.TOP_STATION_DEPTH }
	end
	if modelName == "Gare_Remontee" then
		return { yaw = 180, shift = 0, drop = DecorFit.STATION_DEPTH }
	end
	if string.sub(modelName, 1, 15) == "Gondola_Station" then
		return { yaw = -90, shift = 4 }
	end
	for _, prefix in ipairs(FRONT_FLIP) do
		if string.sub(modelName, 1, #prefix) == prefix then
			return { yaw = 180, shift = 0 }
		end
	end
	return { yaw = 0, shift = 0 }
end

-- ===== Murs répétés =====
-- Un pavé étiqueté `Mur_Neige` (abris de l'arène) est habillé par des segments posés bout à bout, variantes alternées. Le pavé reste la seule
-- collision et la seule cible des tirs. Segment nominal (assets/src/make_mur_neige.py) : 13 × 5 × 4 studs habillés, base enterrée de WALL_DROP.
DecorFit.WALLS = { Mur_Neige = { "Mur_Neige_A", "Mur_Neige_B" } } :: { [string]: { string } }
DecorFit.WALL_UNIT = { length = 13, height = 5, thickness = 4 }
DecorFit.WALL_DROP = 0.4

export type WallTile = { variant: number, along: number, yaw: number, scale: { number } }
-- Segments d'un pavé sx × sy × sz : `along` = décalage du centre sur l'axe long, `yaw` = lacet (degrés) qui aligne X du segment sur cet axe,
-- `scale` = facteurs { longueur, hauteur, épaisseur } dans le repère du segment.
function DecorFit.wallTiles(sx: number, sy: number, sz: number): { WallTile }
	local long, thick = math.max(sx, sz), math.min(sx, sz)
	local unit = DecorFit.WALL_UNIT
	local n = math.max(1, math.floor(long / unit.length + 0.5))
	local step = long / n
	local out: { WallTile } = {}
	for i = 1, n do
		table.insert(out, {
			variant = (i - 1) % 2 + 1,
			along = (i - (n + 1) / 2) * step,
			yaw = if sz > sx then 90 else 0,
			scale = { step / unit.length, sy / unit.height, thick / unit.thickness },
		})
	end
	return out
end

-- ===== Ombres portées =====
-- Une pièce de modèle porte une ombre seulement si elle se voit au sol. Les maillages Blender sont fusionnés par matière : la boîte d'une
-- pièce peut être grande alors que sa géométrie est fine (menuiseries, bouts de rondins, brides), d'où la liste par nom. Aucune ombre pour :
-- pièces de moins de 3 studs, pièces fines (deuxième dimension < 1 stud), vitrages, détails plaqués sur une façade ou un mât déjà ombrés.
DecorFit.SHADOW_MIN_SIZE = 3 -- studs, plus grande dimension
DecorFit.SHADOW_MIN_SECOND = 1 -- studs, deuxième dimension
local SHADOW_KEEP = { Mat = true } -- mâts fins (lampadaires, bannières) : leur ombre au sol se voit
local SHADOW_NEVER: { [string]: boolean } = {}
for _, key in ipairs({
	-- vitrages et lumières
	"Fenetres",
	"Vitre",
	"Vitres",
	"Lueur",
	"Glace",
	"Lanterneau",
	-- détails plaqués sur les façades
	"Appui",
	"BoutsRondins",
	"Cadre",
	"Croisillon",
	"Croix",
	"Enseigne",
	"Poignee",
	"Porte",
	"Symbole",
	"Volets",
	-- visserie et petites pièces des mâts et des cabines
	"Alu",
	"Balise",
	"Boulon",
	"Bride",
	"Echelle",
	"Echelon",
	"Galet",
	"Garde-cable",
	"Joint",
	"Moyeu",
	"Peint",
	"Platine",
}) do
	SHADOW_NEVER[key] = true
end

function DecorFit.castsShadow(partName: string, x: number, y: number, z: number): boolean
	local key = string.match(partName, "^(.-)__") or partName
	local largest = math.max(x, y, z)
	if largest < DecorFit.SHADOW_MIN_SIZE or SHADOW_NEVER[key] then
		return false
	end
	local second = x + y + z - largest - math.min(x, y, z)
	return second >= DecorFit.SHADOW_MIN_SECOND or SHADOW_KEEP[key] == true
end

-- ===== Détails masquables au loin =====
-- Étiquetés DETAIL_TAG par DecorSwap, masqués par StarterPlayerScripts/World/DetailClient en qualité basse. Façades et gares : les pièces déjà
-- refusées par `castsShadow` (menuiseries, volets, bouts de rondins…), sauf vitrages, lueurs et neige qui font la silhouette et la nuit.
-- Mobilier : le modèle entier. Jamais : lampadaires, fontaine, dameuse, filets, panneaux (repères de circulation ou objets solides).
DecorFit.DETAIL_TAG = "DecorDetail"
DecorFit.FURNITURE = { Banc = true, Buches = true, BonhommeNeige = true, RatelierSkis = true, Banniere = true } :: { [string]: boolean }
local DETAIL_BUILDINGS = { "Hotel_", "Restaurant_", "Ecole_", "Mazot_", "Chalet_", "Shop_", "Office_", "Lodge_", "Refuge_", "Boutique_", "Garderie", "Remisage_", "Salon_", "Gare_", "Gondola_Station" }
local DETAIL_KEEP = { "Fenetres", "Vitre", "Lanterneau", "Lueur", "Neige" } -- préfixes de clé

function DecorFit.isDetail(modelName: string, partName: string, x: number, y: number, z: number): boolean
	if DecorFit.FURNITURE[modelName] then
		return true
	end
	local building = false
	for _, prefix in ipairs(DETAIL_BUILDINGS) do
		building = building or string.sub(modelName, 1, #prefix) == prefix
	end
	if not building or DecorFit.castsShadow(partName, x, y, z) then
		return false
	end
	for _, prefix in ipairs(DETAIL_KEEP) do
		if string.sub(partName, 1, #prefix) == prefix then
			return false
		end
	end
	return true
end

-- ===== Modèles à niveau de détail choisi par le client =====
-- Le serveur garde le seul repère ; le modèle est posé LOCALEMENT. Pylônes : Lifts/PylonVisuals (LOD0 de près, _LOD1 au loin). Sapins plantés du
-- village : World/PlantingVisuals (seuls arbres posés sur un repère ; la forêt n'en a pas).
function DecorFit.isPlanting(modelName: string): boolean
	return string.sub(modelName, 1, 5) == "Tree_"
end

function DecorFit.clientSwapped(modelName: string): boolean
	return string.sub(modelName, 1, 11) == "Pylon_Lift_" or DecorFit.isPlanting(modelName)
end

return DecorFit
