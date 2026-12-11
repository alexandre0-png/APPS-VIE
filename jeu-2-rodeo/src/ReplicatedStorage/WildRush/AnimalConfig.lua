-- AnimalConfig : LECTEUR du catalogue (Catalog.lua) + champs locaux de rendu et de gameplay absents du catalogue.
-- Aucune statistique n'est dupliquee : vitesse, colere, nom, ile, rarete, capacite, revenu zoo et difficulte de capture
-- viennent du catalogue. Une espece sans entree locale n'entre pas ici.
-- Local : Color, RideHeight, Reward, Power, Breaks, AngerRateMult, Behaviour (schema : wander | flee | charge | stay).
-- Roblox : module frere ; Lune (tests) : chemin relatif.
local Catalog
if script and script.Parent then
	Catalog = require(script.Parent:WaitForChild("Catalog"))
else
	Catalog = require("./Catalog")
end

local AnimalConfig = {}

AnimalConfig.StartingAnimal = "Buffalo"

local LOCAL = {
	Buffalo = {
		Color = { 105, 78, 55 },
		RideHeight = 5.4,
		Reward = 25,
		Power = "Resistance",
		Breaks = false,
		AngerRateMult = 0.75,
		Behaviour = "wander",
	},
	Zebra = { Color = { 235, 235, 225 }, RideHeight = 5.2, Reward = 30, Power = "Sprint", Behaviour = "flee" },
	Elephant = {
		Color = { 115, 115, 115 },
		RideHeight = 7.6,
		Reward = 75,
		Power = "Destruction",
		Breaks = true,
		Behaviour = "stay",
	},
	Giraffe = { Color = { 210, 155, 65 }, RideHeight = 8, Reward = 65, Power = "Jump", Behaviour = "wander" },
	Gorilla = {
		Color = { 60, 60, 65 },
		RideHeight = 7,
		Reward = 40,
		Power = "Strength",
		Breaks = true,
		Behaviour = "stay",
	},
	Crocodile = { Color = { 70, 110, 60 }, RideHeight = 3.6, Reward = 45, Power = "Water", Behaviour = "wander" },
	Tiger = { Color = { 230, 130, 45 }, RideHeight = 5.2, Reward = 90, Power = "Sprint", Behaviour = "charge" },
	Rhino = {
		Color = { 125, 128, 135 },
		RideHeight = 6.2,
		Reward = 85,
		Power = "Charge",
		Breaks = true,
		Behaviour = "charge",
	},
	Lion = { Color = { 215, 165, 65 }, RideHeight = 5.6, Reward = 110, Power = "Boost", Behaviour = "charge" },
	Ostrich = { Color = { 150, 120, 85 }, RideHeight = 5.2, Reward = 35, Power = "Sprint", Behaviour = "flee" },
	Vulture = { Color = { 95, 75, 60 }, RideHeight = 4.4, Reward = 55, Power = "Jump", Behaviour = "wander" },
	Leopard = {
		Color = { 200, 160, 80 },
		RideHeight = 5.0,
		Reward = 60,
		Power = "Sprint",
		Breaks = true,
		Behaviour = "wander",
	},
	Hyena = {
		Color = { 150, 125, 95 },
		RideHeight = 4.8,
		Reward = 40,
		Power = "Strength",
		Breaks = true,
		Behaviour = "wander",
	},
	Cheetah = { Color = { 215, 175, 95 }, RideHeight = 5.0, Reward = 100, Power = "Boost", Behaviour = "charge" },
	-- Jungle (proposition Jungle, valeurs validees)
	Hippo = { Color = { 120, 120, 135 }, RideHeight = 5.0, Reward = 40, Power = "Water", Behaviour = "wander" },
	Jaguar = { Color = { 190, 150, 70 }, RideHeight = 5.0, Reward = 60, Power = "Sprint", Behaviour = "charge" },
	Parrot = { Color = { 60, 170, 80 }, RideHeight = 3.8, Reward = 25, Power = "Jump", Behaviour = "wander" },
	Boar = {
		Color = { 90, 70, 55 },
		RideHeight = 3.2,
		Reward = 25,
		Power = "Strength",
		Breaks = true,
		Behaviour = "charge",
	},
	Toucan = { Color = { 30, 30, 30 }, RideHeight = 3.6, Reward = 30, Power = "Jump", Behaviour = "wander" },
	Anaconda = { Color = { 70, 110, 50 }, RideHeight = 2.0, Reward = 60, Power = "Water", Behaviour = "wander" },
	-- EN SOMMEIL (donnees conservees) : Desert (canyon rouge)
	Fennec = { Color = { 225, 190, 130 }, RideHeight = 3.0, Reward = 25, Power = "Sprint", Behaviour = "flee" },
	Jackal = { Color = { 170, 130, 90 }, RideHeight = 3.2, Reward = 25, Power = "Strength", Behaviour = "wander" },
	Falcon = { Color = { 120, 95, 70 }, RideHeight = 3.6, Reward = 40, Power = "Jump", Behaviour = "wander" },
	Oryx = {
		Color = { 235, 225, 205 },
		RideHeight = 4.8,
		Reward = 60,
		Power = "Strength",
		Breaks = true,
		Behaviour = "charge",
	},
	-- Canyon violet
	Puma = { Color = { 170, 120, 90 }, RideHeight = 4.6, Reward = 60, Power = "Sprint", Behaviour = "flee" },
	Bat = { Color = { 110, 70, 150 }, RideHeight = 3.4, Reward = 40, Power = "Jump", Behaviour = "wander" },
	Monitor = {
		Color = { 120, 140, 90 },
		RideHeight = 2.2,
		Reward = 55,
		Power = "Strength",
		Breaks = true,
		Behaviour = "wander",
	},
	-- Neige
	SnowPanther = { Color = { 200, 205, 215 }, RideHeight = 4.8, Reward = 90, Power = "Sprint", Behaviour = "flee" },
	Mouflon = { Color = { 150, 110, 80 }, RideHeight = 3.6, Reward = 40, Power = "Jump", Behaviour = "wander" },
	Marmot = { Color = { 150, 115, 80 }, RideHeight = 2.4, Reward = 25, Power = "Jump", Behaviour = "flee" },
	Ptarmigan = { Color = { 235, 235, 240 }, RideHeight = 3.0, Reward = 25, Power = "Jump", Behaviour = "flee" },
	-- Iles 3 a 5 (Glacier, Polar, Antique = Olympus + GreatWall) : especes originelles du Dex, sans modele approuve
	-- (repli procedural de ModelFactory)
	Goat = {
		Color = { 200, 190, 170 },
		RideHeight = 3.8,
		Reward = 25,
		Power = "Jump",
		Behaviour = "wander",
	},
	Llama = {
		Color = { 225, 210, 180 },
		RideHeight = 5.0,
		Reward = 25,
		Power = "Resistance",
		Behaviour = "wander",
	},
	Fox = {
		Color = { 200, 100, 45 },
		RideHeight = 3.0,
		Reward = 25,
		Power = "Sprint",
		Behaviour = "flee",
	},
	Wolf = {
		Color = { 130, 130, 135 },
		RideHeight = 4.4,
		Reward = 40,
		Power = "Sprint",
		Behaviour = "charge",
	},
	Yak = {
		Color = { 70, 55, 45 },
		RideHeight = 5.6,
		Reward = 40,
		Power = "Strength",
		Breaks = true,
		Behaviour = "wander",
	},
	Moose = {
		Color = { 95, 70, 50 },
		RideHeight = 6.4,
		Reward = 45,
		Power = "Charge",
		Breaks = true,
		Behaviour = "charge",
	},
	Bear = {
		Color = { 100, 70, 45 },
		RideHeight = 5.6,
		Reward = 60,
		Power = "Destruction",
		Breaks = true,
		Behaviour = "stay",
	},
	Lynx = {
		Color = { 190, 160, 120 },
		RideHeight = 4.2,
		Reward = 60,
		Power = "Sprint",
		Behaviour = "flee",
	},
	Eagle = {
		Color = { 90, 65, 40 },
		RideHeight = 4.4,
		Reward = 90,
		Power = "Jump",
		Behaviour = "wander",
	},
	Seal = {
		Color = { 140, 140, 150 },
		RideHeight = 2.4,
		Reward = 25,
		Power = "Water",
		Behaviour = "wander",
	},
	ArcticFox = {
		Color = { 240, 240, 245 },
		RideHeight = 3.0,
		Reward = 25,
		Power = "Sprint",
		Behaviour = "flee",
	},
	Reindeer = {
		Color = { 130, 100, 75 },
		RideHeight = 5.4,
		Reward = 30,
		Power = "Resistance",
		Behaviour = "wander",
	},
	Hare = {
		Color = { 235, 235, 240 },
		RideHeight = 2.6,
		Reward = 25,
		Power = "Jump",
		Behaviour = "flee",
	},
	KingPenguin = {
		Color = { 40, 40, 50 },
		RideHeight = 3.2,
		Reward = 40,
		Power = "Water",
		Behaviour = "wander",
	},
	Walrus = {
		Color = { 140, 100, 80 },
		RideHeight = 4.0,
		Reward = 40,
		Power = "Strength",
		Breaks = true,
		Behaviour = "stay",
	},
	MuskOx = {
		Color = { 80, 60, 45 },
		RideHeight = 5.2,
		Reward = 45,
		Power = "Charge",
		Breaks = true,
		Behaviour = "charge",
	},
	EmperorPenguin = {
		Color = { 35, 35, 45 },
		RideHeight = 3.6,
		Reward = 55,
		Power = "Water",
		Behaviour = "wander",
	},
	SnowOwl = {
		Color = { 245, 245, 240 },
		RideHeight = 3.6,
		Reward = 55,
		Power = "Jump",
		Behaviour = "wander",
	},
	PolarBear = {
		Color = { 240, 238, 228 },
		RideHeight = 6.0,
		Reward = 95,
		Power = "Destruction",
		Breaks = true,
		Behaviour = "charge",
	},
	Deer = {
		Color = { 170, 120, 80 },
		RideHeight = 4.6,
		Reward = 25,
		Power = "Sprint",
		Behaviour = "flee",
	},
	Tortoise = {
		Color = { 110, 120, 70 },
		RideHeight = 3.0,
		Reward = 40,
		Power = "Water",
		Behaviour = "stay",
	},
	Minotaur = {
		Color = { 110, 70, 45 },
		RideHeight = 6.6,
		Reward = 95,
		Power = "Charge",
		Breaks = true,
		Behaviour = "charge",
	},
	Hydra = {
		Color = { 60, 120, 90 },
		RideHeight = 6.0,
		Reward = 110,
		Power = "Boost",
		Behaviour = "charge",
	},
	Horse = {
		Color = { 120, 80, 50 },
		RideHeight = 5.4,
		Reward = 30,
		Power = "Sprint",
		Behaviour = "wander",
	},
	Monkey = {
		Color = { 200, 140, 60 },
		RideHeight = 3.4,
		Reward = 25,
		Power = "Jump",
		Behaviour = "wander",
	},
	Rooster = {
		Color = { 200, 70, 40 },
		RideHeight = 2.6,
		Reward = 25,
		Power = "Resistance",
		Behaviour = "flee",
	},
	Crane = {
		Color = { 240, 240, 235 },
		RideHeight = 4.6,
		Reward = 40,
		Power = "Jump",
		Behaviour = "wander",
	},
	Pangolin = {
		Color = { 150, 110, 70 },
		RideHeight = 2.4,
		Reward = 40,
		Power = "Strength",
		Breaks = true,
		Behaviour = "wander",
	},
	Panda = {
		Color = { 240, 240, 235 },
		RideHeight = 5.0,
		Reward = 60,
		Power = "Destruction",
		Breaks = true,
		Behaviour = "stay",
	},
	Kirin = {
		Color = { 230, 190, 90 },
		RideHeight = 5.6,
		Reward = 100,
		Power = "Boost",
		Behaviour = "flee",
	},
	ChineseDragon = {
		Color = { 200, 40, 40 },
		RideHeight = 5.2,
		Reward = 110,
		Power = "Boost",
		Behaviour = "charge",
	},
}

AnimalConfig.Animals = {}
for _, species in ipairs(Catalog.Species) do
	local l = LOCAL[species.Id]
	if l then
		AnimalConfig.Animals[species.Id] = {
			DisplayName = species.DisplayName,
			Zone = species.Island,
			Rarity = species.Rarity,
			Speed = species.Speed,
			AngerTime = species.AngerTime,
			TameTime = species.Capture, -- difficulte de capture 1 a 5 (catalogue)
			ZooPerMin = species.ZooPerMin,
			Capacity = {
				Kind = species.CapacityId,
				Value = species.CapacityValue,
				Duration = species.CapacityDuration,
				Label = species.CapacityLabel,
			},
			Color = l.Color,
			RideHeight = l.RideHeight,
			Reward = l.Reward,
			Power = l.Power,
			Breaks = l.Breaks,
			AngerRateMult = l.AngerRateMult,
			Behaviour = l.Behaviour,
		}
	end
end

return AnimalConfig
