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

-- Modèle de gare basse/haute.
function DecorFit.stationModel(liftType: string, side: string): string?
	if liftType == "gondola" then
		return if side == "top" then "Gondola_StationTop" else "Gondola_StationBottom"
	end
	return nil -- les autres gares restent procédurales tant qu'aucun modèle dédié n'existe
end

-- Calage d'un modèle sur son repère : rotation en lacet (degrés) et décalage latéral (studs, vers la voie de retour = droite de la ligne).
-- Gares de télécabine (Blender, DIRECTION-ARTISTIQUE lot 1) : axe X du modèle le long de la ligne (lacet 90°), voie montante à -4 et voie
-- de retour à +4 dans le modèle (écart 8 = LiftLogic.RETURN_OFFSET) → modèle décalé de 4 studs pour que la voie montante soit sur la ligne.
-- Valeurs à confirmer dans Studio (sens des axes d'import FBX).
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
	"Banc",
	"RatelierSkis",
	"Banniere",
	"Dameuse",
	"CanonNeige",
	"Sign_Trail_",
	"Net_Fence",
}

function DecorFit.placement(modelName: string): { yaw: number, shift: number }
	if string.sub(modelName, 1, 15) == "Gondola_Station" then
		return { yaw = 90, shift = 4 }
	end
	for _, prefix in ipairs(FRONT_FLIP) do
		if string.sub(modelName, 1, #prefix) == prefix then
			return { yaw = 180, shift = 0 }
		end
	end
	return { yaw = 0, shift = 0 }
end

return DecorFit
