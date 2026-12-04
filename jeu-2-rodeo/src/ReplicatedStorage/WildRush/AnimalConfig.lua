-- Valeurs par espece (seul endroit ou elles vivent). Color = { r, g, b } (0-255, pas de Color3 : testable sous Lune).
-- Champs optionnels : JumpMult (defaut 1), AngerRateMult (defaut 1), Breaks (detruit les obstacles Breakable).
local AnimalConfig = {}

AnimalConfig.StartingAnimal = "Buffalo"

AnimalConfig.Animals = {
	Buffalo = {
		DisplayName = "Buffle africain",
		Zone = "Savanna",
		Rarity = "Common",
		Speed = 38,
		AngerTime = 12,
		TameTime = 3,
		Color = { 105, 78, 55 },
		Reward = 25,
		Power = "Resistance",
		AngerRateMult = 0.75,
		Breaks = false,
	},

	Zebra = {
		DisplayName = "Zèbre",
		Zone = "Savanna",
		Rarity = "Common",
		Speed = 48,
		AngerTime = 9,
		TameTime = 3,
		Color = { 235, 235, 225 },
		Reward = 30,
		Power = "Sprint",
	},

	Elephant = {
		DisplayName = "Éléphant",
		Zone = "Savanna",
		Rarity = "Rare",
		Speed = 30,
		AngerTime = 16,
		TameTime = 5,
		Color = { 115, 115, 115 },
		Reward = 75,
		Power = "Destruction",
		Breaks = true,
	},

	Giraffe = {
		DisplayName = "Girafe",
		Zone = "Savanna",
		Rarity = "Rare",
		Speed = 40,
		AngerTime = 13,
		TameTime = 4,
		Color = { 210, 155, 65 },
		Reward = 65,
		Power = "Jump",
		JumpMult = 1.5,
	},

	Gorilla = {
		DisplayName = "Gorille",
		Zone = "Jungle",
		Rarity = "Common",
		Speed = 38,
		AngerTime = 14,
		TameTime = 4,
		Color = { 55, 55, 55 },
		Reward = 40,
		Power = "Strength",
		Breaks = true,
	},

	Crocodile = {
		DisplayName = "Crocodile",
		Zone = "Jungle",
		Rarity = "Common",
		Speed = 36,
		AngerTime = 13,
		TameTime = 4,
		Color = { 65, 110, 65 },
		Reward = 45,
		Power = "Water",
	},

	Tiger = {
		DisplayName = "Tigre",
		Zone = "Jungle",
		Rarity = "Rare",
		Speed = 55,
		AngerTime = 10,
		TameTime = 5,
		Color = { 220, 125, 35 },
		Reward = 90,
		Power = "Sprint",
		JumpMult = 1.25,
	},

	Rhino = {
		DisplayName = "Rhinocéros",
		Zone = "Jungle",
		Rarity = "Rare",
		Speed = 42,
		AngerTime = 15,
		TameTime = 5,
		Color = { 105, 105, 100 },
		Reward = 85,
		Power = "Charge",
		Breaks = true,
	},
}

return AnimalConfig
