-- SeatPose : hauteur du DOS d'un animal approuve (selle et cavalier), logique PURE (tests Lune : tests/assetgauge.luau).
-- Audit final E2 : la selle etait posee au SOMMET de la boite englobante (AnimalHeight = hauteur totale du modele), donc
-- au-dessus de la tete de la girafe, des bois de l'elan, des oreilles de l'elephant. Le dos = une fraction de la hauteur
-- du modele, par archetype (AnimProfiles) avec quelques especes a long cou, a bois ou bipedes. UN seul tableau.
-- NON VERIFIE en Studio : les fractions sont estimees d'apres les modeles Blender (blender/*.py), pas mesurees sur les FBX.
local AnimProfiles
if script and script.Parent then
	AnimProfiles = require(script.Parent:WaitForChild("AnimProfiles"))
else
	AnimProfiles = require("./AnimProfiles")
end

local SeatPose = {}

SeatPose.Default = 0.75

-- Fraction de la hauteur du modele ou se trouve le dos (0 = pieds, 1 = sommet de la boite englobante).
SeatPose.SeatFraction = {
	-- par archetype (AnimProfiles.Archetypes)
	Quad = 0.72, -- quadrupedes : tete et oreilles au-dessus du garrot
	Heavy = 0.78, -- elephant, rhinoceros, ours : dos large, tete a peine plus haute
	Feline = 0.80, -- felins : tete au niveau du dos, oreilles juste au-dessus
	Reptile = 0.85, -- crocodile, varan, tortue : le dos est presque le sommet
	Primate = 0.70, -- gorille debout : epaules
	Bird = 0.55, -- autruche, pingouins : long cou
	Flyer = 0.70, -- rapaces : ailes repliees au-dessus du dos
	-- par espece (prioritaire)
	-- V5/v6 « animaux de base » : dos MESURE sur les modeles Blender (haut de la piece Corps / hauteur totale, champ back
	-- du manifest depuis les retours 2,
	-- art/out/animaux_base/manifest_animaux_base.json ; verifie par tests/art_animaux_base.luau)
	Giraffe = 0.57,
	Zebra = 0.62,
	Lion = 0.66, -- v7 : criniere en meches moins haute, mesure 0,66
	Rhino = 0.9, -- v7 : mesure 0,90
	Hippo = 0.9, -- v6 : mesure 0,93 (dos presque au sommet), plafonne a 0,9
	Crocodile = 0.9, -- v6 : mesure 0,92 (plaques du dos), plafonne a 0,9
	Moose = 0.62,
	Llama = 0.62,
	Kirin = 0.62,
	Minotaur = 0.62,
	Reindeer = 0.65,
	Deer = 0.65,
	Oryx = 0.65,
	Horse = 0.68,
	Buffalo = 0.9, -- v6 : dos derriere la bosse mesure 0,93, plafonne a 0,9 (tete basse)
	Gorilla = 0.8, -- v6 : epaules mesurees 0,81
	Tiger = 0.75, -- v6 : mesure 0,75
	Elephant = 0.84, -- v7 : oreilles plus hautes, mesure 0,84
	Ostrich = 0.62,
	Crane = 0.50,
	-- V5 « animaux felins » : dos mesure (champ back de art/out/animaux_felins/manifest_animaux_felins.json)
	Leopard = 0.76, -- v7 : mesure 0,76
	Hyena = 0.8, -- v7 : mesure 0,80
	Cheetah = 0.83,
	-- Lot « animaux autres » entres au catalogue : haut de la piece Corps / hauteur (bison : derriere la bosse 0,95 ;
	-- chameau : sur la bosse ; flamant : dos sous le long cou)
	Bison = 0.85,
	Camel = 0.82,
	Flamingo = 0.65,
}

function SeatPose.archetypeOf(species: string): string?
	local prof = AnimProfiles.Species[species]
	return prof and prof.Arch or nil
end

function SeatPose.fraction(species: string): number
	local t = SeatPose.SeatFraction
	return t[species] or t[SeatPose.archetypeOf(species) or ""] or SeatPose.Default
end

-- Hauteur du dos (studs au-dessus des pieds) pour un modele de hauteur totale `height`.
function SeatPose.backY(species: string, height: number): number
	if type(height) ~= "number" or height ~= height or height <= 0 then
		return 0
	end
	return height * SeatPose.fraction(species)
end

-- Attribut SeatY de la monture : dos + SeatHeight (racine du cavalier R15 au-dessus de ses pieds).
function SeatPose.seatY(species: string, height: number, seatHeight: number): number
	return SeatPose.backY(species, height) + (seatHeight or 0)
end

return SeatPose
