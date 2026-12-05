-- AnimalConfig : LECTEUR du catalogue (Catalog.lua) + champs locaux de rendu et de gameplay absents du catalogue.
-- Aucune statistique n'est dupliquee : vitesse, colere, nom, ile, rarete, capacite, revenu zoo et difficulte de capture
-- viennent du catalogue. Une espece sans entree locale (modele pas encore approuve, ex. Lion) n'entre pas ici.
-- Local : Color, RideHeight, Wander, Reward, Power, Breaks, AngerRateMult, Behavior (Graze | Flee | Charge).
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
	Buffalo = { Color = { 105, 78, 55 }, RideHeight = 5.4, Wander = { Amp = 3, Freq = 0.8 }, Reward = 25, Power = "Resistance", Breaks = false, AngerRateMult = 0.75, Behavior = "Graze" },
	Zebra = { Color = { 235, 235, 225 }, RideHeight = 5.2, Wander = { Amp = 5, Freq = 1.4 }, Reward = 30, Power = "Sprint", Behavior = "Flee" },
	Elephant = { Color = { 115, 115, 115 }, RideHeight = 7.6, Wander = { Amp = 2, Freq = 0.4 }, Reward = 75, Power = "Destruction", Breaks = true, Behavior = "Graze" },
	Giraffe = { Color = { 210, 155, 65 }, RideHeight = 8, Wander = { Amp = 4, Freq = 0.6 }, Reward = 65, Power = "Jump", Behavior = "Graze" },
	Gorilla = { Color = { 60, 60, 65 }, RideHeight = 7, Wander = { Amp = 2.5, Freq = 0.7 }, Reward = 40, Power = "Strength", Breaks = true, Behavior = "Graze" },
	Crocodile = { Color = { 70, 110, 60 }, RideHeight = 3.6, Wander = { Amp = 1.5, Freq = 0.3 }, Reward = 45, Power = "Water", Behavior = "Graze" },
	Tiger = { Color = { 230, 130, 45 }, RideHeight = 5.2, Wander = { Amp = 6, Freq = 1.6 }, Reward = 90, Power = "Sprint", Behavior = "Graze" },
	Rhino = { Color = { 125, 128, 135 }, RideHeight = 6.2, Wander = { Amp = 2, Freq = 0.5 }, Reward = 85, Power = "Charge", Breaks = true, Behavior = "Charge" },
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
			Wander = l.Wander,
			Reward = l.Reward,
			Power = l.Power,
			Breaks = l.Breaks,
			AngerRateMult = l.AngerRateMult,
			Behavior = l.Behavior,
		}
	end
end

return AnimalConfig
