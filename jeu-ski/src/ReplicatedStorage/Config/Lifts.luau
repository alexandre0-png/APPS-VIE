--!strict
-- Config/Lifts : une définition par remontée. Unités : studs ; vitesse en studs/s ; interval = secondes entre deux porteurs.
-- `enabled = false` tant que le secteur desservi n'est pas validé (aucune zone inachevée accessible). `devOnly` : jamais en build joueur.
-- `gateTrack` (optionnel) : piste desservie, accès décidé par Progression.canEnterTrack (niveau + licence + nocturne). `license` (optionnel) : licence de Config/Progression.Licenses exigée pour embarquer (déblocage par niveau, jamais payant).
-- `anyLicense` (optionnel, à la place de `license`) : liste de licences dont UNE SEULE suffit (remontée qui dessert plusieurs secteurs).
-- `seatHeight` : racine du passager au-dessus de la ligne (= chemin des pieds, 3,2 studs) : aux gares les pieds sont au niveau du quai.
-- Le câble passe au-dessus (LiftLogic.cableRise) ; téléskis/tapis suivent le sol (arche 0), cabines/sièges survolent le sol.
-- Les coordonnées viennent de docs/PLAN-STATION.md §4. `arch` = bombement de la ligne (studs) pour dégager le terrain, à régler dans Studio.
local function lift(def: any): any
	def.enabled = def.enabled or false
	return def
end

local Lifts = {
	-- Remontée de test (arrivée → départ de la piste d'essai, survole la piste), pour valider LiftService en Studio.
	teleski_test = lift({
		id = "teleski_test",
		name = "Téléski d'essai",
		nameKey = "lift.teleski_test.name",
		type = "drag",
		sector = "dev",
		devOnly = true,
		enabled = true,
		bottom = { x = -30, y = 94, z = 1185 }, -- aire d'arrivée de la piste d'essai
		top = { x = 0, y = 300, z = -45 }, -- aire de départ
		speed = 14,
		interval = 6,
		seats = 1,
		arch = 60, -- la ligne survole la crête : à régler dans Studio
		seatHeight = 3.2,
	}),
	tapis_petitpas = lift({
		id = "tapis_petitpas",
		name = "Le Petit Pas",
		nameKey = "lift.tapis_petitpas.name",
		type = "carpet",
		sector = "debutant",
		enabled = true, -- dessert la nursery (verte_petitpas, construite et validée)
		bottom = { x = 2635, y = 132, z = 3795 },
		top = { x = 2635, y = 152, z = 3540 },
		speed = 7,
		interval = 1.5,
		seats = 1,
		seatHeight = 3.2,
	}),
	tapis_flocon = lift({
		id = "tapis_flocon",
		name = "Le Flocon",
		nameKey = "lift.tapis_flocon.name",
		type = "carpet",
		sector = "debutant",
		license = "night",
		gateTrack = "verte_veillee", -- piste desservie : Progression.canEnterTrack(player, gateTrack) (licence + niveau du secteur)
		enabled = true, -- dessert la piste nocturne verte_veillee (construite et validée)
		bottom = { x = 2850, y = 130, z = 3925 },
		top = { x = 2850, y = 152, z = 3610 },
		speed = 7,
		interval = 1.5,
		seats = 1,
		seatHeight = 3.2,
	}),
	teleski_ecureuils = lift({
		id = "teleski_ecureuils",
		name = "Les Écureuils",
		nameKey = "lift.teleski_ecureuils.name",
		type = "drag",
		sector = "debutant",
		enabled = true, -- dessert les pistes vertes de la Prairie (toutes construites et validées)
		bottom = { x = 2900, y = 135, z = 3345 },
		top = { x = 2860, y = 235, z = 2580 },
		speed = 11,
		interval = 6,
		seats = 1,
		arch = 0,
		seatHeight = 3.2,
	}),
	telecabine_village = lift({
		id = "telecabine_village",
		name = "Express du Village",
		nameKey = "lift.telecabine_village.name",
		type = "gondola",
		sector = "village",
		-- La gare intermédiaire mène aux bleues ET au télésiège du snowpark (licence « park », niveau 3) : l'une ou l'autre suffit.
		-- Pas de gateTrack : chaque piste bleue garde son propre contrôle (départ, « Aller au départ », descentes comptées).
		anyLicense = { "blue", "park" },
		enabled = true, -- gare intermédiaire, 4 pistes bleues et retour vallée construits et validés
		bottom = { x = 3150, y = 120, z = 3500 }, -- y = plateau du village (120)
		top = { x = 3150, y = 480, z = 1900 }, -- plateau de la gare intermédiaire (480)
		speed = 21,
		interval = 10,
		seats = 8,
		arch = 25,
		seatHeight = 3.2,
	}),
	telesiege_melezes = lift({
		id = "telesiege_melezes",
		name = "Les Mélèzes",
		nameKey = "lift.telesiege_melezes.name",
		type = "chair",
		sector = "melezes",
		license = "blue",
		gateTrack = "bleue_meleze",
		enabled = true, -- dessert les 3 bleues Mélèze Doré, Cime des Mélèzes, Combe Blanche
		bottom = { x = 3570, y = 480, z = 1925 },
		top = { x = 3830, y = 700, z = 790 },
		speed = 18,
		interval = 6,
		seats = 4,
		arch = 15,
		seatHeight = 3.2,
	}),
	telesiege_park = lift({
		id = "telesiege_park",
		name = "Le Park",
		nameKey = "lift.telesiege_park.name",
		type = "chair",
		sector = "park",
		license = "park",
		gateTrack = "snowpark_lepark",
		enabled = true, -- dessert le snowpark Le Park (construit et validé)
		bottom = { x = 2900, y = 480, z = 1995 },
		top = { x = 2860, y = 580, z = 1415 },
		speed = 14,
		interval = 6,
		seats = 3,
		arch = 10,
		seatHeight = 3.2,
	}),
	telesiege_crete = lift({
		id = "telesiege_crete",
		name = "Crête Blanche",
		nameKey = "lift.telesiege_crete.name",
		type = "chair",
		sector = "aiguille",
		license = "red",
		bottom = { x = 3500, y = 820, z = 1200 },
		top = { x = 3650, y = 1250, z = 500 },
		speed = 18,
		interval = 6,
		seats = 6,
		arch = 15,
		seatHeight = 3.2,
	}),
	teleski_couloir = lift({
		id = "teleski_couloir",
		name = "Le Couloir",
		nameKey = "lift.teleski_couloir.name",
		type = "drag",
		sector = "aiguille",
		license = "black",
		bottom = { x = 3650, y = 1250, z = 500 },
		top = { x = 3700, y = 1500, z = -150 },
		speed = 12,
		interval = 6,
		seats = 1,
		arch = 0,
		seatHeight = 3.2,
	}),
}

-- Remontées de la config : `devOnly` exclues si includeDev est faux. Les remontées fermées (`enabled = false`) restent listées ;
-- les appelants (LiftService, carte) filtrent sur `enabled`.
function Lifts.list(includeDev: boolean): { any }
	local out = {}
	for key, def in pairs(Lifts) do
		if type(def) == "table" and def.id == key and (includeDev or not def.devOnly) then
			table.insert(out, def)
		end
	end
	table.sort(out, function(a, b)
		return a.id < b.id
	end)
	return out
end

function Lifts.get(id: string): any?
	local def = (Lifts :: any)[id]
	if type(def) == "table" and def.id == id then
		return def
	end
	return nil
end

return Lifts
