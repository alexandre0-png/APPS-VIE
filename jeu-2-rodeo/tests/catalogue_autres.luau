-- Atelier felins, partie 2 : Bison (Montagnes glacees), Chameau (Antique : Grande Muraille) et Flamant rose (Savane)
-- entrent au catalogue du jeu avec leurs modeles v5 deja Approved (lot « animaux autres »). Verifie : catalogue, Dex,
-- ZooData, variantes, apparition progressive (distance + niveau d'exploration), animation, colere propre jamais mortelle,
-- dos (SeatPose), enclos du zoo, album (54 especes, vignette absente = repli 3D), capacites, economie inchangee.
-- Lancer : lune run tests/catalogue_autres.luau (depuis jeu-2-rodeo/)
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local process = require("@lune/process")
local W = "../src/ReplicatedStorage/WildRush/"
local Catalog = require(W .. "Catalog")
local AnimalConfig = require(W .. "AnimalConfig")
local Dex = require(W .. "Dex")
local ZooData = require(W .. "ZooData")
local Variants = require(W .. "Variants")
local Islands = require(W .. "Islands")
local SpawnProgression = require(W .. "SpawnProgression")
local Spawner = require(W .. "Spawner")
local AnimProfiles = require(W .. "AnimProfiles")
local AngerProfiles = require(W .. "AngerProfiles")
local AnimGroups = require(W .. "AnimGroups")
local SeatPose = require(W .. "SeatPose")
local Assets = require(W .. "Assets")
local AlbumModel = require(W .. "AlbumModel")
local UIImages = require(W .. "UIImages")
local Capacity = require(W .. "Capacity")
local Habitats = require(W .. "Habitats")
local ZooDeck = require(W .. "ZooDeck")
local BossDefs = require(W .. "BossDefs")
local Rules = require(W .. "Rules")

local passed, failed = 0, 0
local function check(name: string, ok: boolean)
	if ok then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local ids = serde.decode("json", fs.readFile("art/out/animaux_autres/ids_animaux_autres.json"))

-- espece -> { zone du Dex, ile de progression, rarete, modele, biome d'enclos, effet de colere }
local NEW = {
	Flamingo = {
		Zone = "Savanna",
		Island = "Savanna",
		Rarity = "Rare",
		Model = "animal_flamingo",
		Pen = "Lake",
		Anger = "wobble",
	},
	Bison = {
		Zone = "Glacier",
		Island = "Glacier",
		Rarity = "Uncommon",
		Model = "animal_bison",
		Pen = "Plains",
		Anger = "throw",
	},
	Camel = {
		Zone = "GreatWall",
		Island = "Antique",
		Rarity = "Common",
		Model = "animal_camel",
		Pen = "Desert",
		-- v98 S13 : le chameau est un animal « lanceur » dans le jeu de reference (Rodeo Stampedia, Throwing Animals) :
		-- son tangage (wobble) devient une projection vers l'avant, toujours non mortelle (vol Thrown)
		Anger = "throw",
	},
}

check("catalogue valide (Catalog.validate)", #Catalog.validate() == 0)
local angerSeen = {}
for id, want in pairs(NEW) do
	local c = Catalog.get(id)
	local a = AnimalConfig.Animals[id]
	check(id .. " : au catalogue, region " .. want.Zone, c ~= nil and c.Island == want.Zone and c.Rarity == want.Rarity)
	check(id .. " : ile de progression active " .. want.Island, Islands.ofZone(want.Zone) == want.Island)
	check(
		id .. " : AnimalConfig (zone, couleur, selle, pouvoir, comportement)",
		a ~= nil and a.Zone == want.Zone and #a.Color == 3 and a.RideHeight > 2 and type(a.Power) == "string"
	)
	check(id .. " : capacite valide (type connu, valeur bornee)", a ~= nil and Capacity.valid(a))
	-- une espece = une ile : Dex, ZooData, catalogue d'accord ; classe du zoo = rarete du catalogue
	local d, z = Dex.speciesById(id), ZooData.SpeciesById[id]
	check(id .. " : Dex = meme region", d ~= nil and d.Island == want.Zone)
	check(
		id .. " : ZooData = meme region, classe = rarete",
		z ~= nil and z.Island == want.Zone and z.Class == want.Rarity
	)
	check(id .. " : habitat du zoo connu et rentable", Habitats.isKnown(id) and Habitats.income(id, 1) > 0)
	check(id .. " : enclos-diorama " .. want.Pen, ZooDeck.penBiome({ Species = id, Zone = want.Zone }) == want.Pen)
	-- variantes : base seule (aucune nouvelle variante, aucun prix)
	local list = Variants.List[id]
	check(
		id .. " : variante de base seule",
		list ~= nil and #list == 1 and list[1].Key == "Base" and list[1].Rarity == "Common"
	)
	-- apparition progressive : pas avant MinDist ni avant le niveau d'exploration, jamais en sommeil
	local e = SpawnProgression.entry(id)
	check(id .. " : entree d'apparition propre", SpawnProgression.Table[id] ~= nil and not e.Dormant)
	check(id .. " : absente au depart d'un nouveau joueur", not SpawnProgression.available(id, 0, 1))
	check(id .. " : disponible a sa distance et a son niveau", SpawnProgression.available(id, e.MinDist, e.MinLevel))
	check(id .. " : pas avant son niveau d'exploration", not SpawnProgression.available(id, 1e6, e.MinLevel - 1))
	-- equilibrage v112 (T2) : le Flamant passe du niveau 3 au niveau 4 (une nouveaute a la fois) : borne 2-3 -> 2-4
	check(id .. " : niveau 2 a 4, distance <= 2 000 m", e.MinLevel >= 2 and e.MinLevel <= 4 and e.MinDist <= 2000)
	check(id .. " : pas un oiseau volant (marche au sol)", not SpawnProgression.isFlyer(id))
	-- tiree en course sur son ile (plan reel du Spawner, catalogue complet)
	local plan = Spawner.plan(want.Zone, 20261213, 3000, AnimalConfig.Animals)
	local seen = false
	for _, s in ipairs(plan or {}) do
		if s.Species == id then
			seen = true
			break
		end
	end
	check(id .. " : apparait dans le plan de course de " .. want.Zone, seen)
	-- animation, rig et dos
	check(id .. " : profil d'animation", AnimProfiles.Species[id] ~= nil)
	check(id .. " : bipede si oiseau", (id == "Flamingo") == (AnimGroups.Biped[id] == true))
	local h = Assets.AnimalHeight[id]
	local gap = a and h and (a.RideHeight - SeatPose.backY(id, h)) or 99
	check(string.format("%s : selle sur le dos (RideHeight - dos = %.2f)", id, gap), gap >= -0.5 and gap <= 2.5)
	check(
		id .. " : fraction de dos propre dans [0,45 ; 0,9]",
		SeatPose.SeatFraction[id] ~= nil and SeatPose.fraction(id) >= 0.45 and SeatPose.fraction(id) <= 0.9
	)
	-- modele v5 Approved branche
	local rec = ids[want.Model]
	check(
		id .. " : Assets.Animals = id Approved du lot animaux autres",
		rec ~= nil and rec.moderation == "Approved" and tonumber(rec.assetId) == Assets.Animals[id]
	)
	-- colere propre a l'espece, jamais mortelle
	local p = AngerProfiles.Table[id]
	check(id .. " : colere propre (" .. want.Anger .. ")", p ~= nil and p.Effect == want.Anger)
	if p then
		local key = p.Effect .. ":" .. tostring(p.Amplitude) .. ":" .. tostring(p.Hz) .. ":" .. tostring(p.DistanceMult)
		check(id .. " : parametres de colere distincts des autres especes du lot", not angerSeen[key])
		angerSeen[key] = true
		local fx = AngerProfiles.start(id, a)
		check(
			id .. " : effet borne dans le temps",
			fx.Duration > 0 and fx.Duration <= 3 and AngerProfiles.step(fx, 99) == nil
		)
		if p.Effect == "wobble" then
			-- v98 S13 : l'oscillation n'est plus une protection (exploitable) : c'est un ecart impose qui ne cree jamais
			-- de contact (AngerProfiles.safeShift, verifie dans reglesmort.luau)
			check(id .. " : oscillation = ecart lateral impose", AngerProfiles.drifting(AngerProfiles.start(id, a)))
		end
		check(
			id .. " : jamais de vitesse imposee (pas d'emballement)",
			AngerProfiles.speedMult(AngerProfiles.start(id, a)) == 1
		)
	end
end
check("la colere ne tue jamais (Rules)", not Rules.isDeath("Anger") and not Rules.isDeath("Tantrum"))

-- album : 51 -> 54 especes, ordre du catalogue, vignettes absentes = repli (apercu 3D cote client)
local sp = AlbumModel.species()
check("album : 54 especes (5 iles)", #sp == 54)
local inAlbum = {}
for _, s in ipairs(sp) do
	inAlbum[s.Id] = s
end
for id, want in pairs(NEW) do
	check(id .. " : dans l'album, ile " .. want.Island, inAlbum[id] ~= nil and inAlbum[id].Island == want.Island)
	check(id .. " : sans vignette UIImages (repli 3D)", UIImages.Species[id] == nil)
end
local e =
	AlbumModel.entries({ Discovered = { "Buffalo", "Flamingo" }, Variants = { "Camel_Base" }, Seen = { "Bison" } })
local byId = {}
for _, x in ipairs(e) do
	byId[x.Id] = x
end
check("album : flamant capture", byId.Flamingo and byId.Flamingo.Captured == true)
check("album : chameau capture via sa variante", byId.Camel and byId.Camel.Captured == true)
check("album : bison rencontre = silhouette nommee", byId.Bison and byId.Bison.State == "seen")
check("album : filtre Savane = 11", #AlbumModel.filter(e, "Savanna") == 11)
check("album : filtre Antique = 13", #AlbumModel.filter(e, "Antique") == 13)

-- Boss : chaque boss prend une espece de son ile (le Chameau ancestral de l'Outback est devenu l'Emeu ancestral)
local okBoss = true
for island, list in pairs(BossDefs.Islands or {}) do
	for _, b in ipairs(list) do
		local d = Dex.speciesById(b.Species)
		if d == nil or Islands.ofZone(d.Island) ~= island then
			okBoss = false
		end
	end
end
check("boss : espece de leur ile (Camel hors Outback)", okBoss)

-- Economie : aucun produit ni prix dans les fichiers de cet atelier (garde-fou textuel)
for _, f in ipairs({ "Catalog", "AnimalConfig", "SpawnProgression", "Variants", "AngerProfiles" }) do
	local src = fs.readFile("src/ReplicatedStorage/WildRush/" .. f .. ".lua")
	check(
		f .. " : aucun DeveloperProduct / Robux",
		not src:find("DeveloperProduct", 1, true) and not src:find("Robux", 1, true)
	)
end

print(string.format("catalogue_autres : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
