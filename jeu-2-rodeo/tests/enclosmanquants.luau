-- Tests Lune : enclos manquants (retour v116 « le jeu bloque a 3 enclos : j'en ai 4 et l'autruche n'apparait pas »).
-- Regle (Jeu-2-Rodeo-IMPL-ENCLOS-MANQUANTS.md) : CHAQUE espece capturee a son enclos, a tous les niveaux d'ile ; les
-- enclos « ??? » viennent en plus dans la limite des places (Levels.penSlots en Savane, 24 ensuite) ; les parcelles
-- libres ne sont que le reliquat de la derniere rangee ; au-dela de 24 enclos, ponts successifs de 23 enclos + 1 parcelle
-- « PONT p/n » (Hub.deckPage), jamais plus de 24 parcelles (budget de pieces partBudget(24)).
local process = require("@lune/process")
local fs = require("@lune/fs")
local Hub = require("../src/ReplicatedStorage/WildRush/Hub")
local Levels = require("../src/ReplicatedStorage/WildRush/Levels")
local SpawnProgression = require("../src/ReplicatedStorage/WildRush/SpawnProgression")
local ZooDeck = require("../src/ReplicatedStorage/WildRush/ZooDeck")
local Assets = require("../src/ReplicatedStorage/WildRush/Assets")
local PenPickRules = require("../src/ReplicatedStorage/WildRush/PenPickRules")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local ALL_ZONES = { "Savanna", "Jungle", "Glacier", "Polar", "Antique" }

local function habitatsOf(list)
	local h = {}
	for _, sp in ipairs(list) do
		h[sp] = { level = 1 }
	end
	return h
end

local function count(entries, captured: boolean)
	local n = 0
	for _, e in ipairs(entries) do
		if e.Species and e.Captured == captured then
			n += 1
		end
	end
	return n
end

local function has(entries, species)
	for _, e in ipairs(entries) do
		if e.Species == species and e.Captured then
			return true
		end
	end
	return false
end

-- discoverable comme Progress.hubLayout : niveau d'exploration `level` sur chaque ile ouverte
local function discoverableAt(level)
	return function(species)
		return SpawnProgression.discoverable(species, level)
	end
end

-- Parcelles et coque comme BoatFactory.build (coque d'etape : rangees de l'etape, places en plus = parcelles libres)
local function boatOf(shown)
	local penCount = math.min(#shown, Hub.MaxPens)
	local rows = ZooDeck.rows(penCount)
	local stage = Assets.Boat[Assets.boatStageForRows(rows)]
	local shownRows = ZooDeck.stageRows(penCount, stage.Rows)
	local slots = shownRows * #ZooDeck.Columns
	return { Pens = penCount, Slots = slots, Free = slots - penCount, Stage = stage, Rows = shownRows }
end

-- 1) Le cas du retour : 4 especes capturees dont l'Autruche, Savane niveaux 1 a 5
local four = { "Buffalo", "Zebra", "Elephant", "Ostrich" }
for level = 1, 5 do
	local slots = Levels.penSlots(level)
	local e = Hub.penEntries({ "Savanna" }, habitatsOf(four), discoverableAt(level), slots)
	local shown = Hub.deckPage(e, 1)
	local boat = boatOf(shown)
	check(
		string.format("Savane niv. %d : les 4 especes capturees ont leur enclos (Autruche comprise)", level),
		count(e, true) == 4 and has(e, "Ostrich") and has(e, "Buffalo") and has(e, "Zebra") and has(e, "Elephant")
	)
	check(
		string.format("Savane niv. %d : « ??? » seulement dans les places restantes (%d places)", level, slots),
		count(e, false) <= math.max(0, slots - 4)
	)
	check(
		string.format("Savane niv. %d : coque suffisante, parcelles libres = reliquat", level),
		boat.Pens == #e and boat.Slots >= boat.Pens and boat.Stage.Rows * 3 >= boat.Pens and boat.Free >= 0
	)
end
do
	-- niveau 1 (3 places) : 4 enclos captures, aucun « ??? », 2 rangees (6 parcelles, 2 libres)
	local e = Hub.penEntries({ "Savanna" }, habitatsOf(four), discoverableAt(1), Levels.penSlots(1))
	local boat = boatOf(Hub.deckPage(e, 1))
	check(
		"niveau 1 : 4 enclos (et non 3), 0 « ??? », 6 parcelles dont 2 libres",
		#e == 4 and boat.Slots == 6 and boat.Free == 2
	)
	-- niveau 3 (7 places) : 4 captures + 3 « ??? » au plus (Hyene, Girafe debloquables)
	local e3 = Hub.penEntries({ "Savanna" }, habitatsOf(four), discoverableAt(3), Levels.penSlots(3))
	check("niveau 3 : 4 captures + « ??? » Hyene et Girafe", #e3 == 6 and count(e3, false) == 2)
end

-- 2) L'Autruche n'est jamais ecartee au profit d'un « ??? » (une seule espece capturee, 3 places)
do
	local e = Hub.penEntries({ "Savanna" }, habitatsOf({ "Ostrich" }), nil, 3)
	check(
		"Autruche seule : son enclos d'abord, puis 2 « ??? »",
		has(e, "Ostrich") and #e == 3 and count(e, false) == 2
	)
	local e0 = Hub.penEntries({ "Savanna" }, habitatsOf({ "Ostrich", "Buffalo", "Zebra", "Giraffe", "Lion" }), nil, 3)
	check("5 capturees pour 3 places : 5 enclos, aucun « ??? »", #e0 == 5 and count(e0, false) == 0)
end

-- 3) Espece capturee d'une zone pas encore achetee (sauvegarde ancienne, ile ouverte en course) : enclos quand meme
do
	local e = Hub.penEntries({ "Savanna" }, habitatsOf({ "Buffalo", "Gorilla", "Boar", "Deer" }), nil, 3)
	check("especes hors zones ouvertes : enclos aussi", has(e, "Gorilla") and has(e, "Boar") and has(e, "Deer"))
	check(
		"zone de l'enclos = ile de l'espece (style, biome)",
		(function()
			for _, x in ipairs(e) do
				if x.Species == "Deer" and x.Zone ~= "Antique" then
					return false
				end
				if x.Species == "Gorilla" and x.Zone ~= "Jungle" then
					return false
				end
			end
			return true
		end)()
	)
	local junk = Hub.penEntries({ "Savanna" }, { Foo = { level = 1 }, Buffalo = true }, nil, 3)
	check(
		"espece inconnue ignoree ; habitat mal forme garde l'enclos (niveau 0)",
		#junk >= 1 and not has(junk, "Foo") and has(junk, "Buffalo")
	)
end

-- 4) Ordre stable : ile puis ordre d'apparition en course ; un « ??? » capture garde sa place
do
	local e = Hub.penEntries(ALL_ZONES, habitatsOf({ "Gorilla", "Ostrich", "Buffalo" }), nil, 3)
	check(
		"ordre : Buffle, Autruche (Savane) puis Gorille (Jungle)",
		e[1].Species == "Buffalo" and e[2].Species == "Ostrich" and e[3].Species == "Gorilla"
	)
	local savanna = Hub.islandSpecies("Savanna")
	check(
		"Savane : 11 especes, Buffle puis Zebre en tete, Autruche presente",
		#savanna == 11 and savanna[1] == "Buffalo" and savanna[2] == "Zebra" and table.find(savanna, "Ostrich") ~= nil
	)
	check(
		"Antique = Olympe + Grande Muraille (13), aucune espece en sommeil",
		#Hub.islandSpecies("Antique") == 13 and table.find(Hub.islandSpecies("Savanna"), "Fennec") == nil
	)
end

-- toutes les especes capturables en course, dans l'ordre des iles
local catchable = {}
for _, z in ipairs(ALL_ZONES) do
	for _, sp in ipairs(Hub.islandSpecies(z)) do
		table.insert(catchable, sp)
	end
end
check("54 especes capturables en course (11 + 10 + 10 + 10 + 13)", #catchable == 54)

-- 5) 6, 11, 15, 24 especes capturees (hors Savane : 24 places)
for _, n in ipairs({ 6, 11, 15, 24 }) do
	local list = table.move(catchable, 1, n, 1, {})
	local e = Hub.penEntries(ALL_ZONES, habitatsOf(list), nil, Levels.allPenSlots())
	local shown, page, pages = Hub.deckPage(e, 1)
	local boat = boatOf(shown)
	local all = true
	for _, sp in ipairs(list) do
		all = all and has(e, sp)
	end
	check(string.format("%d capturees : %d enclos captures, toutes presentes", n, n), all and count(e, true) == n)
	check(
		string.format("%d capturees : « ??? » = places restantes (%d)", n, 24 - n),
		count(e, false) == 24 - n and #e == 24
	)
	check(
		string.format("%d capturees : un seul pont, coque d'etape suffisante", n),
		pages == 1 and page == 1 and boat.Stage.Rows * 3 >= boat.Pens and boat.Slots <= 24
	)
	-- en Savane niveau 5 (11 places) : jamais moins d'enclos que d'especes capturees
	local s5 = Hub.penEntries(ALL_ZONES, habitatsOf(list), nil, Levels.penSlots(5))
	check(
		string.format("%d capturees, Savane niv. 5 : >= %d enclos", n, n),
		count(s5, true) == n and #s5 == math.max(n, 11)
	)
end

-- 6) Plus de 24 especes capturees : ponts de 23 enclos + parcelle « PONT p/n », chaque espece sur un pont
for _, n in ipairs({ 25, 30, 47, 54 }) do
	local list = table.move(catchable, 1, n, 1, {})
	local e = Hub.penEntries(ALL_ZONES, habitatsOf(list), nil, Levels.allPenSlots())
	local _, _, pages = Hub.deckPage(e, 1)
	check(string.format("%d capturees : aucun « ??? », %d enclos", n, n), #e == n and count(e, false) == 0)
	check(string.format("%d capturees : %d ponts", n, math.ceil(n / 23)), pages == math.ceil(n / 23))
	local seen, ok = {}, true
	for p = 1, pages do
		local shown, got, total = Hub.deckPage(e, p)
		local nav = shown[#shown].Nav
		ok = ok and got == p and total == pages and #shown <= Hub.MaxPens and nav ~= nil
		ok = ok and nav.Page == p and nav.Pages == pages and nav.Next == p % pages + 1
		ok = ok and ZooDeck.kindOf(shown[#shown]) == "free"
		for i = 1, #shown - 1 do
			seen[shown[i].Species] = (seen[shown[i].Species] or 0) + 1
		end
		local boat = boatOf(shown)
		ok = ok and boat.Slots <= 24 and ZooDeck.partBudget(boat.Pens) <= ZooDeck.partBudget(24)
	end
	for _, sp in ipairs(list) do
		ok = ok and seen[sp] == 1
	end
	check(string.format("%d capturees : chaque espece sur exactement un pont, <= 24 parcelles par pont", n), ok)
	local clamp = Hub.deckPage(e, 99)
	check(string.format("%d capturees : pont hors bornes ramene au dernier", n), clamp[#clamp].Nav.Page == pages)
end
check(
	"<= 24 enclos : aucune parcelle de navigation",
	(function()
		local e = Hub.penEntries(ALL_ZONES, habitatsOf(table.move(catchable, 1, 24, 1, {})), nil, 24)
		local shown = Hub.deckPage(e, 3)
		for _, x in ipairs(shown) do
			if x.Nav then
				return false
			end
		end
		return #shown == 24
	end)()
)

-- 7) Coque : chaque nombre d'enclos 1..24 tient dans la coque d'etape choisie (Rows 2 / 5 / 8 -> 6 / 15 / 24)
do
	local ok = true
	for n = 1, 24 do
		local b = boatOf(table.create(n, { Species = "Buffalo", Captured = true }))
		ok = ok and b.Stage.Rows * 3 >= n and b.Slots >= n and b.Free >= 0 and b.Slots <= 24
	end
	check("coque d'etape suffisante pour 1 a 24 enclos", ok)
end

-- 8) Parcelle « PONT p/n » : le toucher montre le pont suivant (aucun ecran d'habitat)
do
	local info = PenPickRules.info({ Kind = "page", Slot = 24, Page = 1, Pages = 3, PageNext = 2 })
	check(
		"PenPickRules : parcelle de pont -> Kind page, Next 2",
		info.Kind == "page" and info.Next == 2 and info.Pages == 3
	)
	check("PenPickRules : parcelle libre inchangee", PenPickRules.info({ Kind = "free" }).Kind == "free")
end

-- 9) Branchements (source) : plus de coupe a penSlots, pont demande, diagnostic
local progress = fs.readFile("src/ServerScriptService/Services/Progress.lua")
local server = fs.readFile("src/ServerScriptService/WildRushServer.server.lua")
local boatSrc = fs.readFile("src/ServerScriptService/Services/BoatFactory.lua")
local pen = fs.readFile("src/StarterPlayer/StarterPlayerScripts/PenSelect.lua")
local client = fs.readFile("src/StarterPlayer/StarterPlayerScripts/WildRushClient.client.lua")
local diag = fs.readFile("src/StarterPlayer/StarterPlayerScripts/RenderDiag.lua")
check(
	"Progress.hubLayout : slots passes a penEntries, plus de coupe math.min(#entries, slots)",
	progress:find("end, slots)", 1, true) ~= nil and progress:find("math.min(#entries, slots)", 1, true) == nil
)
check("Progress.hubLayout : ponts (Hub.deckPage)", progress:find("Hub.deckPage(entries, page)", 1, true) ~= nil)
check(
	"serveur : HubEnter(page) et layout du pont courant",
	server:find("OnServerEvent:Connect(function(player, page)", 1, true) ~= nil
		and server:find("Progress.hubLayout(player, hub.Page)", 1, true) ~= nil
)
check(
	"BoatFactory : parcelle « page » et attributs de diagnostic",
	boatSrc:find('meta.Kind = "page"', 1, true) ~= nil
		and boatSrc:find('"CapturedPens"', 1, true) ~= nil
		and boatSrc:find('"DeckPages"', 1, true) ~= nil
)
check(
	"PenSelect / client : parcelle de pont -> HubEnter(page)",
	pen:find('info.Kind == "page"', 1, true) ~= nil
		and client:find("HubEnterRemote:FireServer(info.Next)", 1, true) ~= nil
)
check(
	"HubDiag : species= et deck=",
	diag:find('add("species"', 1, true) ~= nil and diag:find('add("deck"', 1, true) ~= nil
)

print(string.format("enclosmanquants : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
