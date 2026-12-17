--!strict
-- Config/WorldLife : règles de placement du décor « monde vivant » (village d'abord ; forêt et vie ambiante ensuite).
-- Les modèles se branchent PAR NOM (Config/DecorAssets) ; chaque accessoire garde un repère procédural (taille, couleur, matière).
-- Tailles {largeur X, hauteur Y, profondeur Z} en studs, origine au sol : à respecter côté Blender (catalogue Config/DecorModels).
local WorldLife = {}

-- Repères procéduraux par type d'accessoire.
WorldLife.Props = {
	lamp = { model = "Lamp_Night", size = { 2, 18, 2 }, color = { 55, 55, 60 }, material = "Metal" },
	bench = { model = "Banc", size = { 6, 3, 2 }, color = { 120, 85, 55 }, material = "Wood" },
	logs = { model = "Buches", size = { 4, 3, 3 }, color = { 110, 78, 50 }, material = "Wood" },
	snowman = { model = "BonhommeNeige", size = { 3, 5, 3 }, color = { 245, 247, 250 }, material = "Snow" },
	skirack = { model = "RatelierSkis", size = { 6, 5, 2 }, color = { 90, 70, 50 }, material = "Wood" },
	banner = { model = "Banniere", size = { 2, 12, 1 }, color = { 190, 40, 40 }, material = "Fabric" },
	fountain = { model = "Fontaine", size = { 14, 8, 14 }, color = { 170, 175, 185 }, material = "Slate" },
	groomer = { model = "Dameuse", size = { 10, 6, 16 }, color = { 200, 50, 40 }, material = "Metal" },
	car = { model = nil, size = { 6, 4, 12 }, color = { 70, 90, 120 }, material = "Metal" },
}

-- Couleur du corps de bâtiment par type (repli procédural) et nombre de fenêtres par mètre de façade.
WorldLife.Kinds = {
	chalet = { body = { 120, 88, 60 }, roof = { 235, 240, 245 }, windows = true, smoke = true },
	mazot = { body = { 104, 74, 50 }, roof = { 235, 240, 245 }, windows = true, smoke = false },
	hotel = { body = { 196, 160, 120 }, roof = { 150, 70, 60 }, windows = true, smoke = true, sign = { 200, 60, 50 } },
	restaurant = { body = { 190, 150, 100 }, roof = { 235, 240, 245 }, windows = true, smoke = true, sign = { 230, 170, 40 } },
	shop = { body = { 170, 135, 100 }, roof = { 235, 240, 245 }, windows = true, smoke = false, sign = { 60, 130, 190 } },
	school = { body = { 90, 130, 175 }, roof = { 235, 240, 245 }, windows = true, smoke = false, sign = { 245, 245, 250 } },
	nursery = { body = { 235, 170, 70 }, roof = { 235, 240, 245 }, windows = true, smoke = false, sign = { 120, 190, 90 } },
	garage = { body = { 100, 104, 110 }, roof = { 80, 84, 90 }, windows = false, smoke = false },
	church = { body = { 205, 198, 185 }, roof = { 90, 70, 60 }, windows = true, smoke = false },
	hub = { body = { 120, 88, 60 }, roof = { 235, 240, 245 }, windows = true, smoke = true, sign = { 40, 90, 180 } },
}

-- Plafonds (budget serveur/streaming) pour le village.
WorldLife.Village = {
	maxLamps = 40,
	maxSmoke = 20, -- ParticleEmitters de cheminée au total
	maxWindowsPerBuilding = 8,
	lampSpacing = 30,
	pathWidth = 4,
	maxProps = 200,
}

return WorldLife
