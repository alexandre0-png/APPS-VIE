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
	Buffalo = { Color = { 105, 78, 55 }, RideHeight = 5.4, Reward = 25, Power = "Resistance", Breaks = false, AngerRateMult = 0.75, Behaviour = "wander" },
	Zebra = { Color = { 235, 235, 225 }, RideHeight = 5.2, Reward = 30, Power = "Sprint", Behaviour = "flee" },
	Elephant = { Color = { 115, 115, 115 }, RideHeight = 7.6, Reward = 75, Power = "Destruction", Breaks = true, Behaviour = "stay" },
	Giraffe = { Color = { 210, 155, 65 }, RideHeight = 8, Reward = 65, Power = "Jump", Behaviour = "wander" },
	Gorilla = { Color = { 60, 60, 65 }, RideHeight = 7, Reward = 40, Power = "Strength", Breaks = true, Behaviour = "stay" },
	Crocodile = { Color = { 70, 110, 60 }, RideHeight = 3.6, Reward = 45, Power = "Water", Behaviour = "wander" },
	Tiger = { Color = { 230, 130, 45 }, RideHeight = 5.2, Reward = 90, Power = "Sprint", Behaviour = "charge" },
	Rhino = { Color = { 125, 128, 135 }, RideHeight = 6.2, Reward = 85, Power = "Charge", Breaks = true, Behaviour = "charge" },
	Lion = { Color = { 215, 165, 65 }, RideHeight = 5.6, Reward = 110, Power = "Boost", Behaviour = "charge" },
	Ostrich = { Color = { 150, 120, 85 }, RideHeight = 5.2, Reward = 35, Power = "Sprint", Behaviour = "flee" },
	Vulture = { Color = { 95, 75, 60 }, RideHeight = 4.4, Reward = 55, Power = "Jump", Behaviour = "wander" },
	Leopard = { Color = { 200, 160, 80 }, RideHeight = 5.0, Reward = 60, Power = "Sprint", Breaks = true, Behaviour = "wander" },
	Hyena = { Color = { 150, 125, 95 }, RideHeight = 4.8, Reward = 40, Power = "Strength", Breaks = true, Behaviour = "wander" },
	Cheetah = { Color = { 215, 175, 95 }, RideHeight = 5.0, Reward = 100, Power = "Boost", Behaviour = "charge" },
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
