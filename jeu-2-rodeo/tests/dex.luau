-- Tests Lune de la structure V5 (espece, variante, speciale, collection, Pokedex par ile). Donnees seulement.
local process = require("@lune/process")
local Dex = require("../src/ReplicatedStorage/WildRush/Dex")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

check("structure valide (aucune erreur)", #Dex.validate() == 0)
for _, e in ipairs(Dex.validate()) do
	print("  " .. e)
end
-- 104 d'origine + 11 especes de course (Desert 4, Canyon violet 3, Neige 4) = 115 ; 11 iles + 3 iles de course = 14
-- atelier felins : + Flamant (Savane) et Bison (Glacier) ; le Chameau passe de l'Outback a la Grande Muraille = 117
check("117 especes au total (75 V5 + 29 ajoutees + 11 de course + Flamant, Bison)", #Dex.Species == 117)
check("14 iles", #Dex.IslandOrder == 14)
-- lot 3 « iles » (D1) : en tete les zones des 5 iles de progression (Savane, Jungle, Montagnes glacees, Terrains polaires,
-- Antique = Olympe + Grande Muraille), puis les regions en sommeil (Desert, Canyon violet, Montagnes enneigees)
check(
	"ordre des regions : zones des iles de progression puis regions en sommeil",
	table.concat({ table.unpack(Dex.IslandOrder, 1, 9) }, ",")
		== "Savanna,Jungle,Glacier,Polar,Olympus,GreatWall,Desert,PurpleCanyon,Snow"
)

local expected = {
	Savanna = 11, -- + Flamant
	Jungle = 10,
	Desert = 4,
	PurpleCanyon = 3,
	Snow = 4,
	Glacier = 10, -- + Bison
	Outback = 8, -- Chameau passe a la Grande Muraille
	Polar = 10,
	Jurassic = 12,
	Fantasy = 10,
	Ocean = 14,
	Olympus = 4,
	Garden = 8,
	GreatWall = 9, -- + Chameau
}
local perIsland = true
for island, n in pairs(expected) do
	if #Dex.speciesOf(island) ~= n then
		perIsland = false
	end
end
check("effectif par ile : V5 + especes ajoutees d'apres l'image", perIsland)
check(
	"3 a 14 especes par ile",
	(function()
		for _, id in ipairs(Dex.IslandOrder) do
			local n = #Dex.speciesOf(id)
			if n < 3 or n > 14 then
				return false
			end
		end
		return true
	end)()
)

-- Anciennes especes du jeu : identifiants conserves
for _, id in ipairs({ "Buffalo", "Zebra", "Giraffe", "Elephant", "Lion", "Gorilla", "Crocodile", "Tiger", "Rhino" }) do
	check("identifiant conserve : " .. id, Dex.speciesById(id) ~= nil)
end

-- Doublons interdits : aucune espece en double, Yeti n'est pas une espece
local names, dup = {}, false
for _, s in ipairs(Dex.Species) do
	if names[s.Name] then
		dup = true
	end
	names[s.Name] = true
end
check("aucun nom d'espece en double", not dup)
check(
	"Yeti : creature speciale, pas une espece",
	Dex.speciesById("Yeti") == nil and #Dex.Specials == 1 and Dex.Specials[1].Island == "Glacier"
)
check("Alligator supprime", Dex.speciesById("Alligator") == nil)

-- Raretes et statuts
check("7 raretes finales", #Dex.Rarities == 7)
check(
	"Boss/Secret/Event/Exclusive sont des statuts, pas des raretes",
	(function()
		for _, s in ipairs({ "Boss", "Secret", "Event", "Exclusive" }) do
			if table.find(Dex.Rarities, s) ~= nil then
				return false
			end
		end
		return Dex.Statuses.Boss and Dex.Statuses.Secret and Dex.Statuses.Event and Dex.Statuses.Exclusive
	end)()
)

-- Variante : rattachee a son espece, jamais une espece
local okVariant = { Id = "Cheetah_Fantome", SpeciesId = "Cheetah", Rarity = "Epic", Status = "Secret" }
check("variante valide", Dex.variantOk(okVariant))
check("variante sans espece connue refusee", not Dex.variantOk({ Id = "X", SpeciesId = "Yeti", Rarity = "Common" }))
check("variante avec rarete inconnue refusee", not Dex.variantOk({ Id = "X", SpeciesId = "Lion", Rarity = "Boss" }))
check(
	"variante avec statut inconnu refuse",
	not Dex.variantOk({ Id = "X", SpeciesId = "Lion", Rarity = "Common", Status = "Inconnu" })
)

-- Collection : variante ne compte pas comme espece decouverte
local col = Dex.newCollection()
check("decouverte d'une espece", Dex.discover(col, "Lion") and Dex.discoveredCount(col) == 1)
check("decouverte d'un id inconnu refusee", not Dex.discover(col, "Yeti") and Dex.discoveredCount(col) == 1)
check(
	"obtenir une variante de lion : espece comptee une seule fois",
	Dex.addVariant(col, { Id = "Lion_Dore", SpeciesId = "Lion", Rarity = "Epic" }) and Dex.discoveredCount(col) == 1
)
check("variante invalide non ajoutee", not Dex.addVariant(col, { Id = "Bad", SpeciesId = "Yeti", Rarity = "Common" }))

-- Pokedex par ile : seulement les especes de l'ile
local pk = Dex.pokedex("Savanna", col)
check("Pokedex Savane : 11 entrees (Flamant compris)", #pk == 11)
check(
	"Pokedex Savane : Lion decouvert, Gorille absent",
	(function()
		local lion, gorilla = nil, false
		for _, e in ipairs(pk) do
			if e.Id == "Lion" then
				lion = e
			end
			if e.Id == "Gorilla" then
				gorilla = true
			end
		end
		return lion ~= nil and lion.Discovered and not gorilla
	end)()
)

print(("dex : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
