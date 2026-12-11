-- Tests Lune des modules d'animation purs : couleur du suffixe, regroupement des pieces, pivots, poses, couverture des especes.
local process = require("@lune/process")
local PartColor = require("../src/ReplicatedStorage/WildRush/PartColor")
local AnimGroups = require("../src/ReplicatedStorage/WildRush/AnimGroups")
local AnimPivots = require("../src/ReplicatedStorage/WildRush/AnimPivots")
local AnimProfiles = require("../src/ReplicatedStorage/WildRush/AnimProfiles")
local Assets = require("../src/ReplicatedStorage/WildRush/Assets")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

-- PartColor
local r, g, b = PartColor.parse("Corps__694E37")
check("couleur : Corps__694E37", r == 0x69 and g == 0x4E and b == 0x37)
r, g, b = PartColor.parse("Oeil__111111.001")
check("couleur : doublon .001", r == 0x11 and g == 0x11 and b == 0x11)
r, g, b = PartColor.parse("Root")
check("couleur : sans suffixe -> nil", r == nil and g == nil and b == nil)
check(
	"nom de base : doublon et couleur retires",
	PartColor.baseName("Oeil__111111.001") == "Oeil" and PartColor.baseName("Root") == "Root"
)

-- AnimGroups : noms reels des scripts Blender (R1 et v4), X gauche = +, avant = -Z
local C = AnimGroups.classify
check("buffle : Corps -> Body", C("Corps__694E37", 0, 0, "Buffalo") == "Body")
check(
	"buffle : Bosse/Poitrail -> Body",
	C("Bosse__694E37", 0, -0.2, "Buffalo") == "Body" and C("Poitrail__4A3626", 0, -0.4, "Buffalo") == "Body"
)
check("buffle : PatteAvG -> LegFL", C("PatteAvG__694E37", 0.2, -0.4, "Buffalo") == "LegFL")
check("buffle : PatteArD sabot -> LegBR", C("PatteArDSabot__2A1E16", -0.2, 0.4, "Buffalo") == "LegBR")
check("buffle : sabot sans cote -> par position", C("PatteAvSabot__2A1E16.001", -0.2, -0.4, "Buffalo") == "LegFR")
check("buffle : Corne -> Head", C("Corne2G__DCD2B4", 0.4, -0.8, "Buffalo") == "Head")
check(
	"buffle : Oeil/Pupille/Sourcil -> Head",
	C("OeilBlanc__F4F0E6", 0.1, -0.9) == "Head"
		and C("Pupille__111111", 0.1, -0.9) == "Head"
		and C("Sourcil__1E1610", 0.1, -0.9) == "Head"
)
check(
	"buffle : Queue / QueueTouffe -> Tail",
	C("Queue__4A3626", 0, 0.7) == "Tail" and C("QueueTouffe__2A1E16", 0, 0.8) == "Tail"
)
check(
	"oreille : cote par X",
	C("Oreille__694E37", 0.25, -0.7) == "EarL" and C("Oreille__694E37.001", -0.25, -0.7) == "EarR"
)
check(
	"elephant : Trompe -> Trunk, Defense -> Head",
	C("Trompe3__737373", 0, -1.2) == "Trunk" and C("DefenseG__EFE8D2", 0.2, -1) == "Head"
)
check("elephant : Ongle -> jambe par position", C("OngleG__EFE8D2", 0.26, -0.55, "Elephant") == "LegFL")
check(
	"girafe : Cou et TacheCou -> Neck",
	C("Cou__D29B41", 0, -0.3, "Giraffe") == "Neck" and C("TacheCou__8A5A24", 0, -0.4, "Giraffe") == "Neck"
)
check(
	"girafe : Criniere -> Neck ; lion : Criniere -> Head",
	C("Criniere__5A3A18", 0, -0.3, "Giraffe") == "Neck" and C("Criniere__5B3519", 0, -0.4, "Lion") == "Head"
)
check("girafe : Tache du corps -> Body", C("Tache__8A5A24", 0.2, 0, "Giraffe") == "Body")
check(
	"zebre : Rayure -> Body, RayurePatteAvG -> LegFL, RayureCou -> Neck",
	C("Rayure__1C1C1C", 0, 0, "Zebra") == "Body"
		and C("RayurePatteAvG__1C1C1C", 0.12, -0.3, "Zebra") == "LegFL"
		and C("RayureCou__1C1C1C", 0, -0.5, "Zebra") == "Neck"
)
check("hyene : TacheCuisse -> Body (pas une jambe)", C("TacheCuisseG__3A2C1E", 0.2, 0.38, "Hyena") == "Body")
check(
	"autruche : jambes bipedes L/R, aile, bec",
	C("JambeG__D9A292", 0.1, 0.06, "Ostrich") == "LegL"
		and C("PiedD__D9A292", -0.1, 0, "Ostrich") == "LegR"
		and C("AileG__F2EEE4", 0.2, 0.06, "Ostrich") == "WingL"
		and C("Bec__C9A48C", 0, -0.4, "Ostrich") == "Head"
)
check(
	"vautour : Penne -> aile ; Serre -> jambe",
	C("Penne2D__3C2E22", -0.9, 0.1, "Vulture") == "WingR" and C("SerreG__C9B79C", 0.08, -0.04, "Vulture") == "LegL"
)
check(
	"guepard : Larme -> Head, QueueAnneau -> Tail",
	C("LarmeG__2A1C10", 0.06, -0.77, "Cheetah") == "Head" and C("QueueAnneau2__2A1C10", 0, 0.9, "Cheetah") == "Tail"
)
check(
	"gorille : Bras et Poing -> ArmL/ArmR",
	C("BrasG__373737", 0.4, -0.03, "Gorilla") == "ArmL" and C("PoingD__2A2A2A", -0.47, -0.12, "Gorilla") == "ArmR"
)
check(
	"lion : Meche/Barbe -> Head",
	C("Meche__5B3519", 0.3, -0.4, "Lion") == "Head" and C("Barbe__5B3519", 0, -0.46, "Lion") == "Head"
)
check("inconnu -> Body", C("Truc__000000", 0, 0, "Lion") == "Body")
local present = { Head = true }
check(
	"parent effectif : Jaw -> Head ; Ear sans tete -> Body",
	AnimGroups.parentOf("Jaw", present) == "Head" and AnimGroups.parentOf("EarL", {}) == "Body"
)
check(
	"parent effectif : Head sans cou -> Body",
	AnimGroups.parentOf("Head", {}) == "Body" and AnimGroups.parentOf("Head", { Neck = true }) == "Neck"
)

-- AnimPivots
local box = { -0.1, 0, -0.1, 0.1, 0.5, 0.1 }
local px, py, pz = AnimPivots.pivot("LegFL", box)
check("pivot jambe : en haut, centre", px == 0 and py == 0.5 and pz == 0)
px, py, pz = AnimPivots.pivot("Head", { -0.2, 0.5, -1, 0.2, 0.9, -0.5 })
check("pivot tete : arriere (cote cou)", pz == -0.5 and math.abs(py - 0.7) < 1e-9)
px, py, pz = AnimPivots.pivot("WingL", { 0.2, 0.5, 0, 1.2, 0.6, 0.3 })
check("pivot aile gauche : racine cote corps", px == 0.2)
px, py, pz = AnimPivots.pivot("WingR", { -1.2, 0.5, 0, -0.2, 0.6, 0.3 })
check("pivot aile droite : racine cote corps", px == -0.2)

-- AnimProfiles
local function finitePose(pose): boolean
	for _, e in pairs(pose) do
		for _, k in ipairs({ "rx", "ry", "rz" }) do
			local v = e[k]
			if type(v) ~= "number" or v ~= v or math.abs(v) > 3.2 then
				return false
			end
		end
	end
	return true
end
local allFinite = true
for species in pairs(AnimProfiles.Species) do
	for _, state in ipairs(AnimProfiles.States) do
		for _, sp in ipairs({ 0, 0.5, 1 }) do
			if not finitePose(AnimProfiles.pose(species, state, 12.34, sp, 7)) then
				allFinite = false
				print("pose invalide : " .. species .. " / " .. state .. " / " .. sp)
			end
		end
	end
end
check("poses finies et bornees (toutes especes x etats x vitesses)", allFinite)
local p0 = AnimProfiles.pose("Buffalo", "run", 0.1, 1, 0)
local p1 = AnimProfiles.pose("Buffalo", "run", 0.1, 1, 500)
check("course : les jambes bougent, graines differentes -> phases differentes", p0.LegFL.rx ~= p1.LegFL.rx)
local idle = AnimProfiles.pose("Buffalo", "idle", 3, 0, 0)
check("repos : jambes immobiles", idle.LegFL == nil)
local runA = AnimProfiles.pose("Zebra", "run", 0.2, 1, 0)
local walkA = AnimProfiles.pose("Zebra", "walk", 0.2, 1, 0)
local amp = 0
for i = 0, 50 do
	amp = math.max(amp, math.abs(AnimProfiles.pose("Zebra", "run", i * 0.02, 1, 0).LegFL.rx))
end
local ampW = 0
for i = 0, 50 do
	ampW = math.max(ampW, math.abs(AnimProfiles.pose("Zebra", "walk", i * 0.02, 1, 0).LegFL.rx))
end
check("course plus ample que la marche", amp > ampW and amp > 0.3 and amp <= 1.2)
check(
	"aile : gauche et droite en opposition",
	(function()
		local pw = AnimProfiles.pose("Vulture", "run", 0.13, 1, 0)
		return pw.WingL.rz ~= 0 and math.abs(pw.WingL.rz + pw.WingR.rz) < 1e-9
	end)()
)
check(
	"saut : jambes avant levees, arriere en arriere",
	(function()
		local pj = AnimProfiles.pose("Lion", "jump", 1, 1, 0)
		return pj.LegFL.rx > 0.5 and pj.LegBL.rx < -0.4
	end)()
)
check("etat ejection (buck) : avant leve", AnimProfiles.pose("Buffalo", "buck", 1, 0, 0).LegFL.rx >= 1.0)
check(
	"etat depuis le comportement",
	AnimProfiles.stateFromBehaviour("windup", 0) == "windup"
		and AnimProfiles.stateFromBehaviour("idle", 0) == "idle"
		and AnimProfiles.stateFromBehaviour(nil, 3) == "walk"
		and AnimProfiles.stateFromBehaviour("idle", 9) == "run"
		and AnimProfiles.stateFromBehaviour("dash", 26) == "dash"
)
check("espece inconnue : repli sans erreur", finitePose(AnimProfiles.pose("Inconnu", "run", 1, 1, 1)))

-- Assets : chaque modele approuve a une hauteur de jeu ; couverture de profils d'animation pour la savane
local missingHeight, missingProfile = {}, {}
for species in pairs(Assets.Animals) do
	if species ~= "LionAncestral" and Assets.AnimalHeight[species] == nil then
		table.insert(missingHeight, species)
	end
end
for _, species in ipairs({
	"Buffalo",
	"Zebra",
	"Elephant",
	"Giraffe",
	"Lion",
	"Ostrich",
	"Vulture",
	"Leopard",
	"Hyena",
	"Cheetah",
	"Gorilla",
	"Crocodile",
	"Tiger",
	"Rhino",
}) do
	if not AnimProfiles.hasProfile(species) then
		table.insert(missingProfile, species)
	end
	if type(Assets.Animals[species]) ~= "number" then
		table.insert(missingHeight, "id:" .. species)
	end
end
check("hauteur de jeu pour chaque animal approuve (" .. table.concat(missingHeight, ",") .. ")", #missingHeight == 0)
check(
	"profil d'animation pour la savane et la jungle R1 (" .. table.concat(missingProfile, ",") .. ")",
	#missingProfile == 0
)
check("buffle : hauteur de jeu <= 5 (audit V2 : ne plus masquer le chemin)", Assets.AnimalHeight.Buffalo <= 5)
check("vautour : dimensionne sur l'envergure (hauteur <= 3.5)", Assets.AnimalHeight.Vulture <= 3.5)
check(
	"v4 : identifiants des modeles de savane",
	Assets.Animals.Buffalo == 101316280094946
		and Assets.Animals.Lion == 119021357725206
		and Assets.Animals.LionAncestral == 81309476923403
)

print(string.format("animrig : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
