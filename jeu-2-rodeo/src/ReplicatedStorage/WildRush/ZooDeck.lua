-- ZooDeck : plan PUR de la scene 3D du zoo (refonte C1, retour v91 « le bateau est moche ; il n'y a meme pas d'enclos »).
-- Reference : zoo_ref_titre.jpg (bande de parcelles cloturees sur un pont volant, petits batiments a toit sombre, mares,
-- arbres voxel, dirigeables creme sur les flancs, nuages voxel). Aucun service Roblox : chaque fonction rend des TABLES
-- (« specs » de pieces) que BoatFactory transforme en Parts. Testable sous Lune (tests/zoodeck.luau).
--
-- Repere : x, z relatifs a l'origine de la coque ; y = 0 au DESSUS du pont (BoatFactory ajoute origin + DeckTop).
-- Le pont s'etire vers +Z (cote camera) quand les rangees d'enclos augmentent ; la proue (et le canon de depart) est a -Z,
-- du cote de la piste (la piste avance vers -Z) : le tir part vers la course.
--
-- Spec d'une piece : { N = nom, S = {x,y,z}, P = {x,y,z}, C = {r,g,b}, M = materiau (nom d'Enum.Material),
--   Sh = "Ball" | "Cylinder" (forme), Dir = {x,y,z} (axe d'un cylindre), Ry = rotation Y en degres, T = transparence,
--   Collide = true (pont seulement), NoShadow = true, Spin = true (pale d'helice, tournee par le client) }.
local ZooDeck = {}

-- ENCLOS GRANDS (T8, retours v112, Jeu-2-Rodeo-IMPL-ENCLOS-GRANDS.md) : « quand toutes les variantes seront dans les
-- enclos, ce sera trop sature : les faire tous un peu plus grands, en fonction de la taille des especes ». Tout le plan du
-- pont (parcelles, allees, coque, proue, maison, decor du pont, places des decors gagnes, arriere-plan, ciel) est a
-- l'echelle uniforme DeckScale du plan d'origine (parcelle 15 -> 21 studs) ; la coque Blender V6 est mise a la meme
-- echelle (AssetGauge, cible x DeckScale). Ni les animaux, ni les visiteurs, ni le canon de depart (objet de jeu :
-- LaunchCannon, CannonMuzzle), ni les decors gagnes ne grandissent. Dans sa parcelle, chaque enclos a la taille de la
-- CLASSE de son espece (ZooDeck.SizeClasses : petit 17, moyen 19, grand / geant 21 = parcelle), cloture avant (cote
-- camera, panneaux) alignee sur l'allee. Le nombre de pieces ne change pas (budgets identiques).
ZooDeck.DeckScale = 1.4
local K = ZooDeck.DeckScale
ZooDeck.BasePenSize = 15 -- parcelle d'origine (avant T8) : les positions du plan sont celles d'origine x DeckScale
ZooDeck.Columns = { -17 * K, 0, 17 * K } -- centres X des 3 colonnes d'enclos (+-23,8)
ZooDeck.RowPitch = 17 * K -- pas entre deux rangees (parcelle 21 + allee 2,8)
ZooDeck.PenSize = 15 * K -- cote d'une PARCELLE = plus grand enclos (21 studs, clotures a +-10,5)
ZooDeck.PenHalf = ZooDeck.PenSize / 2
ZooDeck.MaxRows = 8
ZooDeck.MinRows = 2 -- un nouveau joueur voit deja 6 parcelles (1 buffle + 5 parcelles libres)
ZooDeck.MaxPens = #ZooDeck.Columns * ZooDeck.MaxRows -- 24 (= Hub.MaxPens)
ZooDeck.HalfX = 28 * K -- demi-largeur du pont (colonnes, demi-parcelle, allee de bord)
ZooDeck.FrontPad = 4 * K -- allee devant la premiere rangee (cote proue)
ZooDeck.SternPad = 14 * K -- allee + maison de poupe derriere la derniere rangee
ZooDeck.FenceMargin = 0.5 -- un animal ne s'approche jamais a moins de 0,5 stud d'une cloture
-- Longueur max d'un animal du zoo (garde-fou Animal de BoatFactory.zooAnimal) : celle d'avant T8 (parcelle 15 - 6) ; les
-- enclos grandissent, pas les animaux.
ZooDeck.AnimalMaxLen = 9

-- CLASSES DE TAILLE (T8) : rayon au sol de l'animal du zoo (distance du pivot au coin le plus loin de sa boite, a la
-- taille du zoo : hauteur Assets.AnimalHeight, longueur <= AnimalMaxLen), calcule depuis les manifestes des modeles
-- approuves (art/out/*/manifest_*.json ; tests/enclosgrands.luau verifie la table contre eux), arrondi au 0,05 superieur.
-- Classe = plus petit enclos ou 6 variantes tiennent a >= 70 % (ZooHerd.MinScale) ; geant : 4 au moins a >= 70 % dans la
-- parcelle entiere, les autres variantes possedees en « +k » (vitrine : ecran d'habitat).
ZooDeck.SizeClasses = {
	{ Id = "S", Name = "petit", MaxRadius = 3.1, Pen = 17 },
	{ Id = "M", Name = "moyen", MaxRadius = 3.55, Pen = 19 },
	{ Id = "L", Name = "grand", MaxRadius = 4.0, Pen = 15 * K },
	{ Id = "G", Name = "geant", MaxRadius = math.huge, Pen = 15 * K },
}
ZooDeck.FallbackClass = "L" -- espece absente de la table : grand enclos (jamais trop petit)
-- stylua: ignore start
ZooDeck.ZooRadius = {
	Anaconda = 3.15, ArcticFox = 3.85, Bat = 3.3, Bear = 4.9, Bison = 3.45, Boar = 2.9, Buffalo = 5.1, Camel = 3.4,
	Cheetah = 3.95, ChineseDragon = 4.75, Crane = 2.9, Crocodile = 5.05, Deer = 2.05, Eagle = 2.6, Elephant = 5.15,
	EmperorPenguin = 1.7, Falcon = 2.4, Fennec = 3.3, Flamingo = 1.5, Fox = 2.35, Giraffe = 2.95, Goat = 2.05,
	Gorilla = 4.05, Hare = 2, Hippo = 5.05, Horse = 4.65, Hydra = 4.8, Hyena = 3.25, Jackal = 3.35, Jaguar = 3.75,
	KingPenguin = 1.55, Kirin = 4.65, Leopard = 4.2, Lion = 5, Llama = 2.1, Lynx = 2.7, Marmot = 3.2, Minotaur = 3.2,
	Monitor = 4.7, Monkey = 1.6, Moose = 4.45, Mouflon = 2.25, MuskOx = 5.05, Oryx = 2.3, Ostrich = 2.15, Panda = 4.05,
	Pangolin = 4.4, Parrot = 1.65, PolarBear = 4.8, Ptarmigan = 2.05, Puma = 4.6, Reindeer = 2.55, Rhino = 5,
	Rooster = 1.9, Seal = 4.7, SnowOwl = 2.25, SnowPanther = 4.6, Tiger = 4.7, Tortoise = 4.05, Toucan = 2.05,
	Vulture = 5.65, Walrus = 5.35, Wolf = 3.65, Yak = 5, Zebra = 3.4,
}
-- stylua: ignore end

-- Budgets de pieces (bornes testees) : enclos le plus riche, bateau le plus long, ciel, canon.
-- 38 (decors du pont, Jeu-2-Rodeo-IMPL-DECORS-PONT.md ; avant 40) : enclos procedural le plus riche 37 pieces (niveau 9),
-- diorama le plus lourd 30 + panneau 2 ; les 2 x 24 pieces liberees vont au budget DeckDecorBudget.
ZooDeck.PenBudget = 38
ZooDeck.BoatBudget = 133 -- coque V6 (retours v98 S14) : 129 pieces (boat_s3), plan procedural 8 rangees 133 ; avant 150
ZooDeck.SkyBudget = 45
ZooDeck.CannonBudget = 8

-- Palette pastel (DA V2 : low poly stylise, couleurs franches et harmonieuses).
local C = {
	Deck = { 228, 204, 160 },
	HullBand = { 92, 100, 156 },
	Hull2 = { 116, 126, 178 },
	Hull3 = { 138, 148, 196 },
	Keel = { 104, 112, 166 },
	White = { 247, 246, 240 },
	Wood = { 156, 112, 74 },
	Gold = { 242, 198, 72 },
	Wall = { 240, 232, 214 },
	Roof = { 58, 60, 76 },
	Door = { 104, 76, 60 },
	Window = { 160, 208, 236 },
	Blimp = { 242, 230, 172 },
	Band = { 132, 94, 66 },
	Cap = { 150, 152, 166 },
	Blade = { 236, 228, 204 },
	Water = { 112, 190, 230 },
	Rim = { 216, 200, 160 },
	Trunk = { 124, 90, 62 },
	Rock = { 150, 150, 158 },
	Hay = { 236, 206, 108 },
	Flower = { 240, 150, 180 },
	Cloud = { 252, 252, 255 },
	Steel = { 92, 98, 120 },
	Dark = { 52, 54, 64 },
	Fuse = { 200, 70, 60 },
	Sign = { 244, 236, 212 },
	-- parcelles sans animal (retours v98 S14 : l'ancien materiau Ground les rendait presque noires) : herbe claire (libre),
	-- sable clair sous une bache rayee creme et rouge (???)
	Free = { 140, 196, 86 },
	Locked = { 216, 199, 156 },
	Tarp = { 243, 230, 198 },
	TarpStripe = { 201, 71, 59 },
}
ZooDeck.Colors = C

-- Sol et feuillage par zone du zoo (Hub.Zones) : chaque habitat garde la couleur de son ile.
ZooDeck.ZoneStyle = {
	Savanna = { Ground = { 202, 190, 122 }, Leaf = { 156, 182, 86 }, M = "Grass" },
	Jungle = { Ground = { 122, 174, 100 }, Leaf = { 84, 150, 82 }, M = "Grass" },
	Glacier = { Ground = { 196, 210, 220 }, Leaf = { 112, 156, 128 }, M = "Snow" },
	Polar = { Ground = { 230, 238, 246 }, Leaf = { 196, 220, 214 }, M = "Snow" },
	Antique = { Ground = { 180, 164, 200 }, Leaf = { 164, 192, 112 }, M = "Grass" },
	Arctic = { Ground = { 214, 228, 238 }, Leaf = { 190, 214, 210 }, M = "Snow" },
	Aquatic = { Ground = { 146, 200, 208 }, Leaf = { 110, 170, 140 }, M = "Grass" },
}
local DEFAULT_STYLE = ZooDeck.ZoneStyle.Savanna

local function finite(v: any, fallback: number): number
	if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
		return fallback
	end
	return v
end

local function spec(list, n, s, p, c, extra)
	local out = { N = n, S = s, P = p, C = c }
	if extra then
		for k, v in pairs(extra) do
			out[k] = v
		end
	end
	table.insert(list, out)
	return out
end

-- Classe de taille d'une espece (table ZooDeck.SizeClasses).
function ZooDeck.sizeClass(species: any)
	local r = type(species) == "string" and ZooDeck.ZooRadius[species] or nil
	if type(r) ~= "number" then
		for _, c in ipairs(ZooDeck.SizeClasses) do
			if c.Id == ZooDeck.FallbackClass then
				return c
			end
		end
	end
	for _, c in ipairs(ZooDeck.SizeClasses) do
		if r <= c.MaxRadius then
			return c
		end
	end
	return ZooDeck.SizeClasses[#ZooDeck.SizeClasses]
end

-- Cote de l'enclos (studs) d'une parcelle : classe de l'espece capturee ; parcelle ??? ou libre : parcelle entiere (une
-- parcelle verrouillee ne revele jamais la taille de l'espece). Toujours <= PenSize.
function ZooDeck.penSizeOf(entry: any): number
	if ZooDeck.kindOf(entry) ~= "animal" then
		return ZooDeck.PenSize
	end
	return math.min(ZooDeck.sizeClass(entry.Species).Pen, ZooDeck.PenSize)
end

-- Decalage (x, z) du centre de l'enclos dans sa parcelle : centre en x, cloture avant (cote camera, +Z, panneau) alignee
-- sur celle de la parcelle.
function ZooDeck.penOffset(size: number): (number, number)
	local s = math.clamp(finite(size, ZooDeck.PenSize), 1, ZooDeck.PenSize)
	return 0, (ZooDeck.PenSize - s) / 2
end

-- Met une liste de specs a l'echelle k autour de l'origine du plan (tailles et positions) : meme nombre de pieces.
function ZooDeck.scaleSpecs(list: any, k: number)
	for _, sp in ipairs(type(list) == "table" and list or {}) do
		sp.S = { sp.S[1] * k, sp.S[2] * k, sp.S[3] * k }
		sp.P = { sp.P[1] * k, sp.P[2] * k, sp.P[3] * k }
	end
	return list
end

-- GRILLE -----------------------------------------------------------------------------------------------------------------

-- Rangees affichees pour n enclos (au moins MinRows, au plus MaxRows) ; les places restantes sont des parcelles libres.
function ZooDeck.rows(n: number): number
	local count = math.max(math.floor(finite(n, 0)), 0)
	return math.clamp(math.ceil(count / #ZooDeck.Columns), ZooDeck.MinRows, ZooDeck.MaxRows)
end

-- Parcelles affichees (rangees completes) pour n enclos.
function ZooDeck.slots(n: number): number
	return ZooDeck.rows(n) * #ZooDeck.Columns
end

-- Centre (x, z) de la parcelle i (1 a MaxPens), repere de la coque.
function ZooDeck.penCenter(i: number): (number, number)
	local idx = math.clamp(math.floor(finite(i, 1)), 1, ZooDeck.MaxPens) - 1
	local cols = #ZooDeck.Columns
	return ZooDeck.Columns[idx % cols + 1], math.floor(idx / cols) * ZooDeck.RowPitch
end

-- Emprise du pont pour `rows` rangees : bornes z (proue exclue), longueur, centre.
function ZooDeck.deck(rows: number)
	local r = math.clamp(math.floor(finite(rows, ZooDeck.MinRows)), ZooDeck.MinRows, ZooDeck.MaxRows)
	local zFront = -ZooDeck.PenHalf - ZooDeck.FrontPad
	local zBack = (r - 1) * ZooDeck.RowPitch + ZooDeck.PenHalf + ZooDeck.SternPad
	return {
		Rows = r,
		HalfX = ZooDeck.HalfX,
		ZFront = zFront,
		ZBack = zBack,
		Length = zBack - zFront,
		CZ = (zFront + zBack) / 2,
		ProwTip = zFront - 20 * K, -- bout de la proue (bec)
		CannonZ = zFront - 11 * K, -- canon de depart pose sur la pointe de la proue
	}
end

ZooDeck.FrameUp = 4
ZooDeck.DepthFill = 1.3 -- la profondeur se raccourcit a ~45 degres : un peu plus de recul pour voir toutes les rangees
ZooDeck.SignX = -4.5 -- panneau decale a gauche de l'entree (enclos de 15 ; x cote / 15 au-dela) : l'allee reste degagee

-- Cadrage camera du zoo (HubCamera.frameZoo) : centre (repere de la coque, y = pont) et plus grande dimension des parcelles.
function ZooDeck.frame(n: number)
	local rows = ZooDeck.rows(n)
	local zMin = -ZooDeck.PenHalf
	local zMax = (rows - 1) * ZooDeck.RowPitch + ZooDeck.PenHalf
	local xSpan = 2 * (ZooDeck.Columns[#ZooDeck.Columns] + ZooDeck.PenHalf)
	-- cy : point vise 4 studs au-dessus du pont (au-dessus des clotures et des panneaux de l'allee : rien ne le masque)
	return {
		cx = 0,
		cy = ZooDeck.FrameUp,
		cz = (zMin + zMax) / 2,
		span = math.max(xSpan, (zMax - zMin) * ZooDeck.DepthFill),
		rows = rows,
	}
end

-- ENCLOS ------------------------------------------------------------------------------------------------------------------

-- Nature d'une parcelle : "animal" (espece capturee), "locked" (espece pas encore capturee, ???), "free" (parcelle libre).
function ZooDeck.kindOf(entry: any): string
	if type(entry) ~= "table" or entry.Empty or type(entry.Species) ~= "string" then
		return "free"
	end
	return entry.Captured and "animal" or "locked"
end

-- Niveau d'habitat affiche (1 a 9) ; 0 pour une parcelle sans animal.
function ZooDeck.levelOf(entry: any): number
	if ZooDeck.kindOf(entry) ~= "animal" then
		return 0
	end
	return math.clamp(math.floor(finite(entry.Level, 1)), 1, 9)
end

-- Ce qu'un niveau ajoute (Lv1 simple ; Lv2 mare ; Lv3 deuxieme arbre ; Lv4 abri + cloture blanche a deux lisses ;
-- Lv7 decors + chapeaux dores ; Lv9 fanion). Les parcelles sans animal : sol nu, cloture bois, panneau.
function ZooDeck.features(level: number)
	local lv = math.clamp(math.floor(finite(level, 0)), 0, 9)
	return {
		Trees = lv >= 3 and 2 or (lv >= 1 and 1 or 0),
		Pond = lv >= 2,
		Shelter = lv >= 4,
		WhiteFence = lv >= 4,
		LowerRail = lv >= 4,
		Caps = lv >= 7,
		Decor = lv >= 7,
		Flag = lv >= 9,
	}
end

local function tree(list, x, z, leaf)
	spec(list, "Trunk", { 0.8, 2.4, 0.8 }, { x, 1.8, z }, C.Trunk, { M = "Wood" })
	spec(list, "Leaves", { 3, 2.2, 3 }, { x, 4.1, z }, leaf, { M = "Grass" })
	spec(list, "LeavesTop", { 1.8, 1.2, 1.8 }, { x + 0.3, 5.8, z - 0.2 }, leaf, { M = "Grass" })
end

-- Plan d'un enclos (repere : CENTRE DE L'ENCLOS, y = 0 dessus du pont). Retour : specs, meta
-- meta = { Kind, Level, Label, Size, Wander = rectangle de promenade (sans l'animal : voir wanderRect) }.
-- staged = true (BoatFactory, P3) : le foin / rocher / buisson (niveau 7) et le fanion (niveau 9) procéduraux sont omis,
-- remplacés par les stades visuels d'enclos (ZooDeck.penStagePlan, props Blender) : même budget de pièces par enclos.
-- size (T8) : cote de l'enclos (defaut ZooDeck.penSizeOf(entry)) ; les elements interieurs (abri, mare, arbres, decor,
-- panneau) gardent leur taille et s'ecartent du centre en proportion (positions de l'enclos de 15 x cote / 15).
function ZooDeck.penPlan(entry: any, staged: boolean?, size: number?)
	local kind = ZooDeck.kindOf(entry)
	local level = ZooDeck.levelOf(entry)
	local f = ZooDeck.features(level)
	local style = (type(entry) == "table" and ZooDeck.ZoneStyle[entry.Zone]) or DEFAULT_STYLE
	local side = math.clamp(finite(size, ZooDeck.penSizeOf(entry)), 1, ZooDeck.PenSize)
	local H = side / 2
	local k = side / ZooDeck.BasePenSize -- ecart des elements interieurs (1 pour l'enclos de 15 d'origine)
	local list = {}
	local ground = kind == "animal" and style.Ground or (kind == "locked" and C.Locked or C.Free)
	spec(list, "Ground", { side, 0.6, side }, { 0, 0.3, 0 }, ground, {
		M = kind == "animal" and style.M or (kind == "free" and "Grass" or "SmoothPlastic"),
	})
	if kind == "locked" then
		-- enclos ferme : bache tendue (2 pans en toit) et cadenas dore sur la cloture avant (repli du modele pen_locked)
		spec(list, "Tarp", { side - 1, 0.4, side * 0.56 }, { 0, 3.3, -H * 0.5 }, C.Tarp, {
			M = "Fabric",
		})
		spec(list, "TarpStripe", { side - 1, 0.42, side * 0.56 }, { 0, 3.3, H * 0.5 }, C.TarpStripe, {
			M = "Fabric",
		})
		spec(list, "Padlock", { 1.0, 0.9, 0.4 }, { 1.2 * k, 1.4, H + 0.35 }, C.Gold, { M = "Metal" })
	end
	-- cloture : 4 lisses + 4 poteaux d'angle (bois), blanche a deux lisses des le niveau 4
	local fence = f.WhiteFence and C.White or C.Wood
	local fm = f.WhiteFence and "SmoothPlastic" or "Wood"
	local rails = { 2.0 }
	if f.LowerRail then
		table.insert(rails, 1.2)
	end
	for _, y in ipairs(rails) do
		spec(list, "Rail", { side + 0.4, 0.4, 0.4 }, { 0, y, -H }, fence, { M = fm })
		spec(list, "Rail", { side + 0.4, 0.4, 0.4 }, { 0, y, H }, fence, { M = fm })
		spec(list, "Rail", { 0.4, 0.4, side + 0.4 }, { -H, y, 0 }, fence, { M = fm })
		spec(list, "Rail", { 0.4, 0.4, side + 0.4 }, { H, y, 0 }, fence, { M = fm })
	end
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			spec(list, "Post", { 0.8, 1.9, 0.8 }, { sx * H, 1.55, sz * H }, fence, { M = fm })
			if f.Caps then
				spec(list, "Cap", { 0.9, 0.5, 0.9 }, { sx * H, 2.75, sz * H }, C.Gold, { Ry = 45 })
			end
		end
	end
	if f.Shelter then
		-- abri : murs creme, toit sombre en gradins (voxel), porte face au centre de l'enclos
		local x, z = -3.6 * k, -5.2 * k
		spec(list, "ShelterWall", { 6, 3.4, 3.6 }, { x, 2.3, z }, C.Wall)
		spec(list, "ShelterRoof", { 7, 0.8, 4.6 }, { x, 4.4, z }, C.Roof)
		spec(list, "ShelterRoof", { 5, 0.8, 3.2 }, { x, 5.2, z }, C.Roof)
		spec(list, "ShelterRoof", { 2.8, 0.6, 1.8 }, { x, 5.9, z }, C.Roof)
		spec(list, "ShelterDoor", { 1.6, 2.2, 0.2 }, { x, 1.7, z + 1.85 }, C.Door)
	end
	if f.Pond then
		spec(list, "PondRim", { 5, 0.3, 3.6 }, { 3.8 * k, 0.75, 4.2 * k }, C.Rim, { M = "Sand" })
		spec(list, "Water", { 4.2, 0.32, 2.8 }, { 3.8 * k, 0.78, 4.2 * k }, C.Water, { T = 0.1 })
	end
	local spots = { { 5.2, -5.2 }, { -5.4, 4.8 } }
	for t = 1, f.Trees do
		tree(list, spots[t][1] * k, spots[t][2] * k, style.Leaf)
	end
	if f.Decor and not staged then
		spec(list, "Hay", { 1.8, 1.2, 1.2 }, { -5.6 * k, 1.2, 0.4 * k }, C.Hay, { M = "Fabric" })
		spec(list, "Rock", { 1.6, 1.0, 1.4 }, { 5.8 * k, 1.1, -0.8 * k }, C.Rock, { M = "Slate" })
		spec(list, "Bush", { 1.6, 1.2, 1.6 }, { 1.8 * k, 1.2, -6.2 * k }, C.Flower, { M = "Grass" })
	end
	if f.Flag and not staged then
		spec(list, "FlagPole", { 0.3, 4, 0.3 }, { 6.6 * k, 2.6, -6.6 * k }, C.White)
		spec(list, "Flag", { 0.12, 1.2, 1.8 }, { 6.6 * k, 4.0, -5.7 * k }, C.Gold, { M = "Fabric" })
	end
	-- panneau devant la cloture avant (cote camera) : nom + niveau, ??? ou LIBRE
	spec(list, "SignPost", { 0.4, 1.6, 0.4 }, { ZooDeck.SignX * k, 1.4, H + 0.6 }, C.Wood, { M = "Wood" })
	spec(list, "Sign", { 3.2, 1.2, 0.25 }, { ZooDeck.SignX * k, 2.6, H + 0.6 }, C.Sign)
	local label
	if kind == "animal" then
		label = "Niv. " .. tostring(level)
	elseif kind == "locked" then
		label = "???"
	else
		label = "LIBRE"
	end
	return list, { Kind = kind, Level = level, Label = label, Shelter = f.Shelter, Size = side }
end

-- Rectangle de promenade du CENTRE d'un animal de demi-longueur halfLength (le modele tourne : plus grande demi-dimension),
-- repere de l'enclos : { cx, cz, hx, hz }. Jamais a travers une cloture (marge FenceMargin) ni dans l'abri (niveau 4+).
-- size (T8) : cote de l'enclos procedural (defaut PenSize) ; l'abri recule avec lui (positions x cote / 15).
function ZooDeck.wanderRect(level: number, halfLength: number, size: number?)
	local side = math.clamp(finite(size, ZooDeck.PenSize), 1, ZooDeck.PenSize)
	local H = side / 2
	local k = side / ZooDeck.BasePenSize
	local h = math.max(finite(halfLength, 0), 0)
	local m = ZooDeck.FenceMargin + h
	local xMin, xMax = -H + m, H - m
	local zMin, zMax = -H + m, H - m
	if ZooDeck.features(level).Shelter then
		zMin = math.max(zMin, -5.2 * k + 2.0 + h) -- devant l'abri (mur avant a z = -5,2 k + 1,8)
	end
	local out = { cx = (xMin + xMax) / 2, cz = (zMin + zMax) / 2 }
	out.hx = math.max((xMax - xMin) / 2, 0)
	out.hz = math.max((zMax - zMin) / 2, 0)
	return out
end

-- BATEAU ------------------------------------------------------------------------------------------------------------------

-- Dirigeables d'appoint sur les flancs (comme la reference) : nombre par cote selon la longueur du pont.
function ZooDeck.blimpsPerSide(length: number): number
	return math.clamp(math.ceil(finite(length, 0) / 55), 1, 3)
end

local function blimp(list, x, y, z, scale, withStrut, halfX)
	local s = scale or 1
	spec(list, "BlimpBody", { 14 * s, 8 * s, 8 * s }, { x, y, z }, C.Blimp, { Sh = "Cylinder", Dir = { 0, 0, 1 } })
	spec(list, "BlimpBand", { 1.2 * s, 8.6 * s, 8.6 * s }, { x, y, z - 3.6 * s }, C.Band, {
		Sh = "Cylinder",
		Dir = { 0, 0, 1 },
	})
	spec(list, "BlimpBand", { 1.2 * s, 8.6 * s, 8.6 * s }, { x, y, z + 3.6 * s }, C.Band, {
		Sh = "Cylinder",
		Dir = { 0, 0, 1 },
	})
	spec(list, "BlimpNose", { 7 * s, 7 * s, 7 * s }, { x, y, z - 6.6 * s }, C.Cap, { Sh = "Ball" })
	if withStrut then
		spec(list, "BlimpTail", { 6 * s, 6 * s, 6 * s }, { x, y, z + 6.8 * s }, C.Cap, { Sh = "Ball" })
		spec(list, "PropHub", { 1.4, 1.4, 1.4 }, { x, y, z + 10 }, C.Band, { Sh = "Ball" })
		spec(list, "Blade", { 0.5, 7, 0.4 }, { x, y, z + 10.4 }, C.Blade, { Spin = true })
		spec(list, "Blade", { 7, 0.5, 0.4 }, { x, y, z + 10.4 }, C.Blade, { Spin = true })
		local side = x > 0 and 1 or -1
		local inner = side * (halfX or ZooDeck.HalfX)
		local outer = x - side * 3.5
		spec(list, "Strut", { math.abs(outer - inner), 0.8, 0.8 }, { (inner + outer) / 2, y - 1, z }, C.Band, {
			M = "Wood",
		})
	end
end

-- Coque voxel en gradins, pont clair, proue en pointe, rambardes blanches, maison de poupe a toit sombre, fanions (un par
-- zone ouverte, rang `tier`), dirigeables creme sur les flancs. Repere : y = 0 dessus du pont.
-- T8 : dessine aux cotes d'origine puis mis a l'echelle DeckScale (comme la coque Blender) : memes pieces.
function ZooDeck.boatPlan(rows: number, tier: number?)
	local d = ZooDeck.deck(rows)
	local list = {}
	local W, L, cz, zF, zB = d.HalfX / K, d.Length / K, d.CZ / K, d.ZFront / K, d.ZBack / K
	spec(list, "Deck", { 2 * W, 1, L }, { 0, -0.5, cz }, C.Deck, { M = "WoodPlanks", Collide = true })
	spec(list, "HullBand", { 2 * W + 1, 1.6, L + 1 }, { 0, -1.6, cz }, C.HullBand)
	spec(list, "Hull", { 2 * W - 4, 2.2, L - 4 }, { 0, -3.5, cz }, C.Hull2)
	spec(list, "Hull", { 2 * W - 14, 2.2, L - 12 }, { 0, -5.6, cz }, C.Hull3)
	spec(list, "Keel", { 2 * W - 28, 1.8, L - 24 }, { 0, -7.5, cz }, C.Keel)
	-- proue en gradins (vue de dessus : pointe vers -Z)
	spec(list, "ProwDeck", { 44, 1, 8 }, { 0, -0.5, zF - 4 }, C.Deck, { M = "WoodPlanks", Collide = true })
	spec(list, "ProwHull", { 45, 1.6, 8.5 }, { 0, -1.6, zF - 4 }, C.HullBand)
	spec(list, "ProwDeck", { 26, 1, 7 }, { 0, -0.5, zF - 11.5 }, C.Deck, { M = "WoodPlanks", Collide = true })
	spec(list, "ProwHull", { 27, 1.6, 7.5 }, { 0, -1.6, zF - 11.5 }, C.HullBand)
	spec(list, "ProwBeak", { 12, 1.6, 5 }, { 0, -1.6, zF - 17.5 }, C.HullBand)
	spec(list, "ProwBeak", { 30, 2, 12 }, { 0, -3.4, zF - 7 }, C.Hull2)
	spec(list, "ProwRail", { 0.6, 1.2, 8 }, { -21.7, 0.6, zF - 4 }, C.White)
	spec(list, "ProwRail", { 0.6, 1.2, 8 }, { 21.7, 0.6, zF - 4 }, C.White)
	spec(list, "ProwRail", { 0.6, 1.2, 7 }, { -12.7, 0.6, zF - 11.5 }, C.White)
	spec(list, "ProwRail", { 0.6, 1.2, 7 }, { 12.7, 0.6, zF - 11.5 }, C.White)
	-- rambardes blanches des flancs (muret + main courante + poteaux tous les 8 studs) et de la poupe
	for _, sx in ipairs({ -1, 1 }) do
		local x = sx * (W - 0.3)
		spec(list, "RailWall", { 0.6, 1.2, L }, { x, 0.6, cz }, C.White)
		spec(list, "RailTop", { 1, 0.4, L }, { x, 1.4, cz }, C.White)
		local posts = math.floor(L / 8) + 1
		for k = 0, posts - 1 do
			local z = zF + math.min(k * 8, L)
			spec(list, "RailPost", { 1, 1.9, 1 }, { x, 0.95, z }, C.White)
		end
	end
	spec(list, "SternRail", { 2 * W, 1.2, 0.6 }, { 0, 0.6, zB - 0.3 }, C.White)
	-- maison de poupe : murs creme, toit sombre en gradins, porte et fenetres face a la camera (+Z)
	local hz = zB - 7
	spec(list, "HouseWall", { 16, 6, 8 }, { 0, 3, hz }, C.Wall)
	spec(list, "HouseRoof", { 18, 1, 10 }, { 0, 6.5, hz }, C.Roof)
	spec(list, "HouseRoof", { 13.5, 1, 7.4 }, { 0, 7.5, hz }, C.Roof)
	spec(list, "HouseRoof", { 8.5, 1, 4.8 }, { 0, 8.5, hz }, C.Roof)
	spec(list, "HouseRoof", { 3.6, 0.8, 2.4 }, { 0, 9.3, hz }, C.Roof)
	spec(list, "HouseDoor", { 2.4, 3.6, 0.2 }, { 0, 1.8, hz + 4.05 }, C.Door)
	spec(list, "HouseWindow", { 2.2, 1.6, 0.2 }, { -4.8, 3.6, hz + 4.05 }, C.Window)
	spec(list, "HouseWindow", { 2.2, 1.6, 0.2 }, { 4.8, 3.6, hz + 4.05 }, C.Window)
	spec(list, "Chimney", { 1.4, 2.6, 1.4 }, { 5.2, 8.6, hz - 1.5 }, C.Wall)
	local flags = math.clamp(math.floor(finite(tier, 1)), 1, 5)
	local palette = { { 230, 90, 80 }, { 245, 196, 70 }, { 90, 150, 232 }, { 100, 196, 120 }, { 176, 104, 222 } }
	for i = 1, flags do
		local x = -7 + (i - 1) * 3.5
		spec(list, "FlagPole", { 0.25, 4, 0.25 }, { x, 8.2, hz + 3.6 }, C.White)
		spec(list, "Flag", { 0.12, 1.2, 1.8 }, { x, 9.5, hz + 4.5 }, palette[i], { M = "Fabric" })
	end
	-- dirigeables creme sur les deux flancs
	local per = ZooDeck.blimpsPerSide(L)
	for _, sx in ipairs({ -1, 1 }) do
		for k = 1, per do
			local z = zF + L * (k - 0.5) / per
			blimp(list, sx * (W + 11), 3, z, 1, true, W)
		end
	end
	ZooDeck.scaleSpecs(list, K)
	return list, d
end

-- Canon de depart pose sur la pointe de la proue, tube incline de `ZooDeck.CannonPitch` degres vers -Z (vers la piste).
-- Retour : specs, info { Pivot, Dir, Muzzle } (repere de la coque, y = pont).
ZooDeck.CannonPitch = 28
ZooDeck.CannonMuzzle = 7 -- bouche a 7 studs du tourillon le long de l'axe (canon V6, retours v98 S14 ; avant 5,6)
function ZooDeck.cannonPlan(rows: number)
	local d = ZooDeck.deck(rows)
	local z = d.CannonZ
	local a = math.rad(ZooDeck.CannonPitch)
	local dir = { 0, math.sin(a), -math.cos(a) }
	local pivot = { 0, 3.0, z }
	local function along(k, up)
		return { pivot[1] + dir[1] * k, pivot[2] + dir[2] * k + (up or 0), pivot[3] + dir[3] * k }
	end
	local list = {}
	spec(list, "CannonBase", { 5, 1.4, 6 }, { 0, 0.7, z }, C.Wood, { M = "Wood" })
	spec(list, "Wheel", { 0.8, 3.6, 3.6 }, { -2.9, 1.8, z }, C.Wood, { Sh = "Cylinder", M = "Wood" })
	spec(list, "Wheel", { 0.8, 3.6, 3.6 }, { 2.9, 1.8, z }, C.Wood, { Sh = "Cylinder", M = "Wood" })
	local m = ZooDeck.CannonMuzzle
	spec(list, "Barrel", { m + 1.6, 2.9, 2.9 }, along(m / 2 - 0.9), C.Gold, { Sh = "Cylinder", Dir = dir, M = "Metal" })
	spec(list, "Muzzle", { 0.8, 3.5, 3.5 }, along(m - 0.4), C.Gold, { Sh = "Cylinder", Dir = dir, M = "Metal" })
	spec(list, "Breech", { 2.9, 2.9, 2.9 }, along(-2), C.Gold, { Sh = "Ball", M = "Metal" })
	spec(list, "Fuse", { 0.4, 0.9, 0.4 }, along(-2.6, 1.6), C.Fuse)
	return list, { Pivot = pivot, Dir = dir, Muzzle = along(ZooDeck.CannonMuzzle) }
end

-- CIEL ---------------------------------------------------------------------------------------------------------------------

-- Generateur deterministe (LCG) : meme graine => meme ciel.
local function rng(seed: number)
	local s = math.floor(math.abs(finite(seed, 1))) % 2147483646 + 1
	return function()
		s = (s * 16807) % 2147483647
		return s / 2147483647
	end
end

ZooDeck.CloudCount = 10
ZooDeck.FarShips = 3

-- Ancres du ciel (meme tirage que skyPlan) : nuages { x, y, z, w } et dirigeables lointains { x, y, z }, repere de la
-- coque (y = pont). Servent aussi a poser les nuages et dirigeables Blender approuves (Assets.Ambient, BoatFactory).
-- Contrainte camera : la camera du zoo est au-dessus du cote +Z ; un nuage au-dessus du pont reste loin sur les cotes
-- (|x| >= 75) ; les autres flottent sous le pont. T8 : tirage aux cotes d'origine, x et z a l'echelle DeckScale (le pont
-- grandit), hauteurs et tailles inchangees.
function ZooDeck.skyAnchors(rows: number, seed: number?)
	local d = ZooDeck.deck(rows)
	local zF, len = d.ZFront / K, d.Length / K
	local r = rng(seed or 7)
	local clouds, ships = {}, {}
	for i = 1, ZooDeck.CloudCount do
		local high = i % 3 == 0
		local side = (i % 2 == 0) and 1 or -1
		local x, y, z
		if high then
			x = side * (80 + r() * 70)
			y = 10 + r() * 25
			z = zF - 40 + r() * (len + 60)
		else
			x = (r() * 2 - 1) * 160
			y = -30 - r() * 45
			z = zF - 80 + r() * (len + 120)
		end
		local w = 14 + r() * 16
		table.insert(clouds, { x = x * K, y = y, z = z * K, w = w })
	end
	for i = 1, ZooDeck.FarShips do
		local side = (i % 2 == 0) and 1 or -1
		local x = side * (110 + r() * 60)
		local z = zF - 60 + r() * (len + 40)
		local y = 15 + r() * 25
		table.insert(ships, { x = x * K, y = y, z = z * K })
	end
	return clouds, ships
end

-- Nuages voxel (3 blocs) et dirigeables lointains autour du zoo (version procedurale, repli des modeles Blender).
function ZooDeck.skyPlan(rows: number, seed: number?)
	local clouds, ships = ZooDeck.skyAnchors(rows, seed)
	local list = {}
	for _, c in ipairs(clouds) do
		local x, y, z, w = c.x, c.y, c.z, c.w
		spec(list, "Cloud", { w, 4, w * 0.6 }, { x, y, z }, C.Cloud, { NoShadow = true, T = 0.05 })
		spec(list, "Cloud", { w * 0.6, 3, w * 0.45 }, { x + w * 0.25, y + 3, z + 1 }, C.Cloud, {
			NoShadow = true,
			T = 0.05,
		})
		spec(list, "Cloud", { w * 0.5, 3, w * 0.5 }, { x - w * 0.35, y - 0.5, z + w * 0.3 }, C.Cloud, {
			NoShadow = true,
			T = 0.05,
		})
	end
	for _, sh in ipairs(ships) do
		blimp(list, sh.x, sh.y, sh.z, 0.7, false)
	end
	return list
end

-- MODELES BLENDER APPROUVES (lot bateau V5) ------------------------------------------------------------------------------
-- Les modeles sont en metres (1 m = spm studs du plan) ; AssetGauge (famille Structure, mesure XZ) les ramene a la taille
-- du plan, puis ces fonctions disent ou poser leur pivot (centre-bas de la boite englobante, avant = -Z).

ZooDeck.ModelTolerance = 0.03 -- gabarit : +-3 % autour de la taille attendue, sinon repli procedural
ZooDeck.ShipLength = 16 -- studs : longueur d'un dirigeable lointain (plan procedural : ~14 x 0,7 + nez)

-- Taille attendue (studs, plus grande dimension horizontale) d'un modele de boite size = { X, Y, Z } metres.
function ZooDeck.modelTarget(size: any, spm: number): number
	if type(size) ~= "table" then
		return 0
	end
	return math.max(finite(size[1], 0), finite(size[3], 0)) * finite(spm, 0)
end

function ZooDeck.modelGauge(size: any, spm: number)
	local t = ZooDeck.modelTarget(size, spm)
	return { t * (1 - ZooDeck.ModelTolerance), t * (1 + ZooDeck.ModelTolerance) }
end

-- Echelle reelle (studs par metre) d'apres la longueur mesuree apres AssetGauge ; nil si hors tolerance.
function ZooDeck.modelScale(size: any, spm: number, measuredLongest: number): number?
	local t = ZooDeck.modelTarget(size, spm)
	local m = finite(measuredLongest, 0)
	if t <= 0 or m <= 0 or math.abs(m / t - 1) > ZooDeck.ModelTolerance then
		return nil
	end
	return finite(spm, 0) * m / t
end

-- Rangees affichees avec la coque d'etape (Rows) : jamais moins que ZooDeck.rows(n) ; les places en plus sont libres.
function ZooDeck.stageRows(n: number, stageRows: any): number
	local need = ZooDeck.rows(n)
	local r = math.floor(finite(stageRows, need))
	return math.clamp(math.max(need, r), ZooDeck.MinRows, ZooDeck.MaxRows)
end

-- Position du pivot (centre-bas) d'une coque d'etape, repere de la coque (y = pont) : l'origine du plan (centre de la
-- rangee 1, dessus du pont) est a (0, DeckUp, DeckZ) metres du pivot.
function ZooDeck.boatPivot(stage: any, scale: number)
	local s = finite(scale, 0)
	return { 0, -finite(stage and stage.DeckUp, 0) * s, -finite(stage and stage.DeckZ, 0) * s }
end

-- Position du pivot (centre-bas) du canon de depart : bas de la boite sur le pont, origine du plan (centre du socle)
-- a OffZ metres du centre de la boite.
function ZooDeck.cannonPivot(rows: number, info: any, scale: number)
	local d = ZooDeck.deck(rows)
	return { 0, 0, d.CannonZ - finite(info and info.OffZ, 0) * finite(scale, 0) }
end

-- Choix deterministe d'une variante (1..count) pour l'element i (nuages, dirigeables).
function ZooDeck.variant(i: number, count: number): number
	local c = math.max(math.floor(finite(count, 1)), 1)
	return (math.floor(finite(i, 1)) - 1) % c + 1
end

-- ENCLOS-DIORAMAS BLENDER (lot art3 decor, blender/v5_pens.py ; Assets.PenBiome / Assets.penFor) ---------------------------
-- Mesures du modele en metres : sol 11 x 11 (gabarit 11,14 avec les coulures), dessus du sol a 1,5 m, poteaux a +-5,15,
-- centre libre (aucun decor) |x|, |y| < 3 ; avant = -Y Blender (facade de l'abri). Pose : plus grande dimension XZ ramenee
-- a PenSize (garde-fou Structure +-3 %), lacet PenArtYaw pour que la facade et le decor bas regardent la camera (+Z) et
-- que les grands elements (fond +Y Blender) passent du cote proue, derriere l'animal.
ZooDeck.PenArt = { Span = 11.14, Top = 1.5, Fence = 5.15, Free = 2.6 }
ZooDeck.PenArtYaw = math.pi
ZooDeck.PenArtMinWander = 0.6 -- l'animal bouge toujours un peu (studs), sans jamais sortir de la cloture

-- Biome d'enclos (cle de Assets.PenBiome) par zone du zoo (Hub.Zones), puis exceptions par espece (habitat naturel).
ZooDeck.PenBiomeOfZone = {
	Savanna = "Savanna",
	Jungle = "Jungle",
	Glacier = "Mountain",
	Polar = "Arctic",
	Antique = "Ruins",
	Arctic = "Taiga",
	Aquatic = "Lake",
}
ZooDeck.PenBiomeOfSpecies = {
	Crocodile = "Lake",
	Hippo = "Lake",
	Bear = "Taiga",
	Horse = "Farm",
	Panda = "Cherry",
	Deer = "Meadow",
	Seal = "Arctic",
	Flamingo = "Lake",
	Bison = "Plains",
	Camel = "Desert",
}

function ZooDeck.penBiome(entry: any): string
	if type(entry) ~= "table" then
		return "Savanna"
	end
	return ZooDeck.PenBiomeOfSpecies[entry.Species] or ZooDeck.PenBiomeOfZone[entry.Zone] or "Savanna"
end

-- Echelle reelle (studs par metre) d'un enclos-diorama dont la plus grande dimension XZ mesuree vaut `longest` studs ;
-- nil si la mesure sort de +-ModelTolerance autour du cote voulu `size` (defaut PenSize ; T8 : cote de la classe).
function ZooDeck.penArtScale(longest: number, size: number?): number?
	local m = finite(longest, 0)
	local want = finite(size, ZooDeck.PenSize)
	if m <= 0 or want <= 0 or math.abs(m / want - 1) > ZooDeck.ModelTolerance then
		return nil
	end
	return m / ZooDeck.PenArt.Span
end

-- Promenade de l'animal dans un enclos-diorama (repere de la parcelle) : le centre reste dans le carre libre du modele
-- (moins la demi-longueur quand elle tient), le CORPS ne depasse jamais la cloture (marge FenceMargin). y = dessus du sol.
function ZooDeck.penArtWander(halfLength: number, scale: number)
	local s = math.max(finite(scale, 0), 0)
	local h = math.max(finite(halfLength, 0), 0)
	local fenceIn = ZooDeck.PenArt.Fence * s - ZooDeck.FenceMargin - h -- centre : corps entier dans la cloture
	local free = ZooDeck.PenArt.Free * s - h -- centre : corps entier dans le carre libre (si possible)
	local half = math.max(math.min(math.max(free, ZooDeck.PenArtMinWander), fenceIn), 0)
	return { cx = 0, cz = 0, hx = half, hz = half, y = ZooDeck.PenArt.Top * s }
end

-- Parcelle a enclos-diorama : seulement le panneau (le modele porte sol, cloture et decor). Meme meta que penPlan.
function ZooDeck.penArtPlan(entry: any, size: number?)
	local specs, meta = ZooDeck.penPlan(entry, nil, size)
	local out = {}
	for _, sp in ipairs(specs) do
		if sp.N == "SignPost" or sp.N == "Sign" then
			table.insert(out, sp)
		end
	end
	return out, meta
end

-- STADES VISUELS D'ENCLOS (P3, Jeu-2-Rodeo-IMPL-HABITATS-P3.md) ----------------------------------------------------------
-- Comme le jeu d'origine, l'enclos change a chaque palier d'habitat : 4 stades (niveaux 1, 4, 7, 9). Le stade 1 n'ajoute
-- rien ; 2 = petite pancarte + touffes d'herbe ; 3 = jeune arbre + rocher ; 4 = lanterne + fleurs. Props Blender approuves
-- (Assets.Props / Decor : sign, grass_tuft, pine, rock_b, lantern ; fleurs procedurales), repli procedural sinon.
-- Place : bande ARRIERE de l'enclos (cote proue, derriere l'animal vu de la camera), dans la cloture, hors du centre libre
-- (rayon PenArt.Free) et hors de la zone de promenade : pour un diorama, la zone des animaux (penArtRegion) perd cette
-- bande des le stade 2 ; pour l'enclos procedural, wanderRect l'exclut deja des le niveau 4 (abri). Un stade n'est pas
-- cumulatif (budget) : il remplace le precedent, l'apparence du diorama change en meme temps (niveaux 4 et 7).
-- Budget : diorama le plus lourd de l'apparence (20 / 26 / 30) + panneau 2 + stade <= PenBudget ; procedural (sans
-- foin / fanion) + stade <= PenBudget (tests/habitatsp3.luau).
ZooDeck.StageLevels = { 1, 4, 7, 9 }
ZooDeck.StageBand = 0.7 -- profondeur (studs) de la bande arriere retiree a la zone des animaux d'un diorama (stade >= 2)
ZooDeck.StageFenceGap = 0.05 -- un element de stade d'un diorama s'adosse a la cloture arriere a 0,05 stud pres
ZooDeck.StageBudget = { 0, 10, 6, 6 } -- pieces au plus par stade (marge du budget d'enclos a ce stade)

-- Stade visuel (1 a 4) d'un niveau d'habitat ; 0 pour une parcelle sans animal (niveau 0).
function ZooDeck.penStage(level: number): number
	local lv = math.floor(finite(level, 0))
	if lv < 1 then
		return 0
	end
	local st = 1
	for i, l in ipairs(ZooDeck.StageLevels) do
		if lv >= l then
			st = i
		end
	end
	return st
end

-- Elements des stades : G / K = groupe et cle d'Assets (nil : procedural seul), F = famille du garde-fou (Decor : T =
-- hauteur), Half = demi-emprise XZ (>= emprise reelle du manifeste), Parts = pieces du modele (manifest_decor.json),
-- Sh = forme de repli. Positions par type d'enclos (repere de la parcelle, facade vers la camera) : Art = diorama (bande
-- arriere, adosse a la cloture, sur le sol du diorama), Proc = enclos procedural (entre l'abri et l'arbre, z < -3,6).
local STAGE_ITEMS = {
	[2] = {
		{
			N = "StageSign",
			G = "Props",
			K = "sign",
			T = 1.4,
			Half = { 0.78, 0.1 },
			Parts = 3,
			Sh = "post",
			Art = { 0 },
			Proc = { 1.5, -4.2 },
		},
		{
			N = "StageTuft",
			G = "Decor",
			K = "grass_tuft",
			T = 0.9,
			Half = { 0.33, 0.38 },
			Parts = 2,
			Sh = "tuft",
			Art = { -2.2 },
			Proc = { 0.45, -6.3 },
		},
		{
			N = "StageTuft",
			G = "Decor",
			K = "grass_tuft",
			T = 0.9,
			Half = { 0.33, 0.38 },
			Parts = 2,
			Sh = "tuft",
			Art = { 2.2 },
			Proc = { 2.8, -6.3 },
		},
	},
	[3] = {
		{
			N = "StageTree",
			G = "Decor",
			K = "pine",
			T = 1.3,
			Half = { 0.55, 0.55 },
			Parts = 3,
			Sh = "tree",
			Art = { -3.0 },
			Proc = { 0.5, -5.6 },
		},
		{
			N = "StageRock",
			G = "Decor",
			K = "rock_b",
			T = 0.5,
			Half = { 0.5, 0.41 },
			Parts = 2,
			Sh = "rock",
			Art = { 2.6 },
			Proc = { 2.5, -4.6 },
		},
	},
	[4] = {
		{
			N = "StageLantern",
			G = "Props",
			K = "lantern",
			T = 2.6,
			Half = { 0.6, 0.31 },
			Parts = 4,
			Sh = "lantern",
			Art = { -2.4 },
			Proc = { 1.0, -5.4 },
		},
		{
			N = "StageFlowers",
			T = 0.8,
			Half = { 0.5, 0.4 },
			Parts = 2,
			Sh = "flowers",
			Art = { 2.4 },
			Proc = { 2.6, -4.6 },
		},
	},
}
ZooDeck.StageItems = STAGE_ITEMS

-- Elements du stade d'un niveau, poses pour un diorama (art = true, scale = studs/m du diorama : sol a PenArt.Top * scale)
-- ou un enclos procedural (sol a 0,6). Retour : liste { N, G, K, F, T, Half, Parts, Sh, x, z, y, Yaw } (copies).
-- size (T8) : cote de l'enclos procedural (defaut PenSize) : positions de l'enclos de 15 x cote / 15, comme l'abri.
function ZooDeck.penStagePlan(level: number, art: boolean?, scale: number?, size: number?)
	local out = {}
	local items = STAGE_ITEMS[ZooDeck.penStage(level)]
	if not items then
		return out
	end
	local y = art and ZooDeck.PenArt.Top * math.max(finite(scale, 0), 0) or 0.6
	local k = math.clamp(finite(size, ZooDeck.PenSize), 1, ZooDeck.PenSize) / ZooDeck.BasePenSize
	for _, it in ipairs(items) do
		local pos = { it.Proc[1] * k, it.Proc[2] * k }
		if art then
			-- diorama : adosse a la cloture arriere (cote proue), dans la cloture, quelle que soit l'echelle (+-3 %)
			local fence = ZooDeck.PenArt.Fence * math.max(finite(scale, 0), 0)
			pos = { it.Art[1], -(fence - ZooDeck.StageFenceGap - it.Half[2]) }
		end
		table.insert(out, {
			N = it.N,
			G = it.G,
			K = it.K,
			F = "Decor",
			T = it.T,
			Half = { it.Half[1], it.Half[2] },
			Parts = it.Parts,
			Sh = it.Sh,
			x = pos[1],
			z = pos[2],
			y = y,
			Yaw = math.pi, -- facade vers la camera (+Z)
		})
	end
	return out
end

-- Pieces declarees d'un stade (somme des modeles ; le repli n'en a jamais plus).
function ZooDeck.stageParts(level: number): number
	local n = 0
	for _, it in ipairs(STAGE_ITEMS[ZooDeck.penStage(level)] or {}) do
		n += it.Parts
	end
	return n
end

-- Zone du CORPS des animaux d'un diorama (repere de la parcelle) : interieur de la cloture (marge FenceMargin), moins la
-- bande arriere des stades des le stade 2 (aucun animal du troupeau ne s'y pose : ZooHerd).
function ZooDeck.penArtRegion(scale: number, level: number?)
	local half = math.max(ZooDeck.PenArt.Fence * math.max(finite(scale, 0), 0) - ZooDeck.FenceMargin, 0)
	if ZooDeck.penStage(level or 0) < 2 then
		return { cx = 0, cz = 0, hx = half, hz = half }
	end
	local band = math.min(ZooDeck.StageBand, half)
	return { cx = 0, cz = band / 2, hx = half, hz = half - band / 2 }
end

-- Repli procedural d'un element de stade (specs, repere de la parcelle) : dans sa demi-emprise, jamais plus de pieces
-- que le modele, pose sur le sol it.y.
function ZooDeck.stageFallback(it: any)
	local list = {}
	if type(it) ~= "table" or type(it.Half) ~= "table" then
		return list
	end
	local hx, hz = it.Half[1], it.Half[2]
	local x, z, y = finite(it.x, 0), finite(it.z, 0), finite(it.y, 0)
	local h = math.max(finite(it.T, 1), 0.2)
	local sh = it.Sh
	if sh == "post" then
		spec(list, "StagePole", { 0.2, h, 0.2 }, { x, y + h / 2, z }, C.Wood, { M = "Wood" })
		spec(
			list,
			"StageBoard",
			{ 2 * hx * 0.9, h * 0.4, math.max(2 * hz * 0.8, 0.12) },
			{ x, y + h * 0.75, z },
			C.Sign
		)
	elseif sh == "tuft" then
		spec(list, "StageTuft", { 2 * hx * 0.9, h, 2 * hz * 0.9 }, { x, y + h / 2, z }, { 126, 184, 92 }, {
			M = "Grass",
			Sh = "Ball",
		})
	elseif sh == "tree" then
		local w = 2 * math.min(hx, hz) * 0.9
		spec(list, "StageTrunk", { 0.25, h * 0.4, 0.25 }, { x, y + h * 0.2, z }, C.Trunk, { M = "Wood" })
		spec(list, "StageLeaf", { w, h * 0.6, w }, { x, y + h * 0.7, z }, { 72, 140, 84 }, { M = "Grass" })
	elseif sh == "rock" then
		spec(list, "StageRock", { 2 * hx * 0.9, h, 2 * hz * 0.9 }, { x, y + h / 2, z }, C.Rock, { M = "Slate" })
	elseif sh == "lantern" then
		spec(list, "StagePole", { 0.25, h * 0.8, 0.25 }, { x, y + h * 0.4, z }, C.Dark, { M = "Metal" })
		spec(list, "StageLamp", { 2 * hz * 0.9, h * 0.2, 2 * hz * 0.9 }, { x, y + h * 0.9, z }, C.Gold, {
			M = "Neon",
		})
	elseif sh == "flowers" then
		local r = 2 * math.min(hx, hz) * 0.8
		local off = math.max(hx - r / 2 - 0.01, 0)
		spec(list, "StageFlower", { r, h * 0.6, r }, { x - off, y + h * 0.3, z }, C.Flower, { Sh = "Ball" })
		spec(list, "StageFlower", { r, h * 0.6, r }, { x + off, y + h * 0.3, z }, C.Gold, { Sh = "Ball" })
	end
	return list
end

-- DECOR DU PONT (Assets.Buildings / Props / Tiles, lot art3) --------------------------------------------------------------
-- Quelques modeles sobres dans les coins de la poupe, de part et d'autre de la maison (x +-8,4) et de ses caisses
-- (x +-12,6), derriere les visiteurs (z = derniere rangee + 9,3) : etal de marche a gauche, tour de guet sur un socle
-- (tuile du biome de l'ile la plus avancee) a droite, tonneaux pres de l'etal. Target = plus grande dimension XZ (studs,
-- famille Structure) ou hauteur (famille Decor). Repere de la coque (y = pont). Tout ou rien n'est requis : chaque modele
-- absent est simplement omis (le pont reste celui du bateau).
ZooDeck.PropsBudget = 22 -- etal 7 + tonneaux 2 + tuile <= 5 + tour de guet V6 8 (manifest_decor.json ; avant 18)
ZooDeck.TileTop = 2.1 -- dessus des tuiles (m) : socle de la tour de guet
ZooDeck.TileSpan = { grass = 4.46, sand = 4.02, ice = 4.22, water = 4.0 } -- plus grande dimension XZ (m, manifest)
ZooDeck.TileOfZone = {
	Savanna = "sand",
	Jungle = "grass",
	Glacier = "ice",
	Polar = "ice",
	Antique = "grass",
	Arctic = "ice",
	Aquatic = "water",
}

-- Zone de l'ile la plus avancee parmi les parcelles (derniere entree avec une zone), Savanna par defaut.
function ZooDeck.mainZone(entries: any): string
	local zone = "Savanna"
	if type(entries) == "table" then
		for _, e in ipairs(entries) do
			if type(e) == "table" and type(e.Zone) == "string" and ZooDeck.TileOfZone[e.Zone] then
				zone = e.Zone
			end
		end
	end
	return zone
end

-- T8 : places et tailles a l'echelle DeckScale (comme la maison de poupe de la coque, qu'ils encadrent).
function ZooDeck.deckProps(rows: number, zone: string?)
	local d = ZooDeck.deck(rows)
	local hz = d.ZBack / K - 7
	local tile = ZooDeck.TileOfZone[zone or ""] or "sand"
	local list = {
		{
			Group = "Buildings",
			Key = "market_stall",
			Family = "Structure",
			Target = 8.5,
			x = -19,
			z = hz,
			Yaw = math.pi,
		},
		{ Group = "Props", Key = "barrels", Family = "Decor", Target = 2.6, x = -24.5, z = hz + 2.2, Yaw = 0.4 },
		{ Group = "Tiles", Key = tile, Family = "Structure", Target = 6, x = 19.5, z = hz, Yaw = 0, Plinth = true },
		{
			Group = "Buildings",
			Key = "watchtower",
			Family = "Structure",
			Target = 4.6,
			x = 19.5,
			z = hz,
			Yaw = math.pi,
			OnPlinth = true,
		},
	}
	for _, it in ipairs(list) do
		it.x, it.z, it.Target = it.x * K, it.z * K, it.Target * K
	end
	return list
end

-- Hauteur (studs) du dessus d'une tuile-socle posee avec la plus grande dimension XZ `longest` (studs).
function ZooDeck.plinthTop(tile: string, longest: number): number
	local span = ZooDeck.TileSpan[tile] or 4
	return ZooDeck.TileTop * math.max(finite(longest, 0), 0) / span
end

-- ARRIERE-PLAN DU ZOO (Assets.Buildings / Tiles / Decor, lot art3) ------------------------------------------------------------
-- Deux ilots flottants AU-DELA DE LA PROUE (la camera du zoo est du cote +Z et regarde vers -Z : c'est le fond de l'image),
-- un de chaque cote de l'axe du canon (|x| - demi-ilot >= BackdropClearX : le tir et la proue restent degages), un peu
-- sous le pont (dessus de l'ilot a BackdropTop). Chaque ilot = une tuile du biome (Structure, plus grande dimension XZ =
-- IsletSpan) portant un ou deux batiments de l'ile la plus avancee (ZooDeck.mainZone) : saloon et moulin en savane (ferme),
-- grange et arche en jungle, abri et sapin enneige en glacier / polaire, temple, arche et pyramide en antique, phare en
-- aquatique. Repli : tuile absente => bloc d'ilot procedural (2 pieces) ; batiment absent => maisonnette procedurale
-- (2 pieces) ; jamais plus de pieces que le modele (BackdropParts = manifest_decor.json). Budget : BackdropBudget.
ZooDeck.BackdropBudget = 32 -- ilots et saloon V6 (retours v98 S14) : 32 pieces au plus (Savane) ; avant 19
ZooDeck.IsletSpan = 18
ZooDeck.BackdropTop = -4
ZooDeck.BackdropClearX = 26
ZooDeck.FallbackParts = 2 -- repli procedural d'une tuile ou d'un batiment
-- Pieces de chaque modele (manifest_decor.json, verifie par tests/art_pose.luau).
ZooDeck.BackdropParts = {
	sand = 3,
	grass = 5,
	ice = 3,
	water = 3,
	saloon = 12, -- saloon V6
	windmill = 6,
	barn = 6,
	ruin_arch = 3,
	shelter = 5,
	temple = 4,
	pyramid = 5,
	lighthouse = 7,
	pine_snow = 4,
}
-- Ilots par zone : Tile (cle Assets.Tiles), Items = { Group, Key, Family (Structure : Target = plus grande dimension XZ ;
-- Decor : Target = hauteur), dx / dz sur l'ilot (studs), Half = demi-emprise XZ maximale apres mise a l'echelle }.
local function bld(key, target, dx, dz, half)
	return { Group = "Buildings", Key = key, Family = "Structure", Target = target, dx = dx, dz = dz, Half = half }
end
local SNOWY = {
	{ Tile = "ice", Items = { bld("shelter", 8, 0, 0, 4) } },
	{
		Tile = "ice",
		Items = { { Group = "Decor", Key = "pine_snow", Family = "Decor", Target = 10, dx = 0, dz = 0, Half = 4.2 } },
	},
}
ZooDeck.BackdropOfZone = {
	Savanna = {
		{ Tile = "sand", Items = { bld("saloon", 10, 0, 0, 5) } },
		{ Tile = "sand", Items = { bld("windmill", 7, 0, 0, 3.6) } },
	},
	Jungle = {
		{ Tile = "grass", Items = { bld("barn", 10, 0, 0, 5) } },
		{ Tile = "grass", Items = { bld("ruin_arch", 8, 0, 0, 4) } },
	},
	Glacier = SNOWY,
	Polar = SNOWY,
	Arctic = SNOWY,
	Antique = {
		{ Tile = "sand", Items = { bld("temple", 9, -3.5, 0, 4.5), bld("ruin_arch", 6, 5, 0, 3) } },
		{ Tile = "sand", Items = { bld("pyramid", 11, 0, 0, 5.6) } },
	},
	Aquatic = {
		{ Tile = "water", Items = { bld("lighthouse", 7, 0, 0, 3.6) } },
		{ Tile = "sand", Items = { bld("shelter", 8, 0, 0, 4) } },
	},
}

-- Ilots flottants V6 (blender/v5_bateau.py, Assets.Islets[tuile] = { Id, Span, Top }, retours v98 S14) : rocher en
-- gradins effile, dessus du biome, decor du pourtour ; ils remplacent la tuile posee comme ilot (la tuile reste le repli,
-- puis le bloc procedural). Pieces de chaque modele (manifest_bateau.json, verifie par tests/art_bateau.luau).
ZooDeck.IsletArtParts = { sand = 7, grass = 7, ice = 8, water = 8 }

-- Hauteur (studs) du dessus d'un ilot V6 au-dessus de son pivot (bas), pose avec la plus grande dimension XZ `longest`.
function ZooDeck.isletArtTop(info: any, longest: number): number
	if type(info) ~= "table" then
		return 0
	end
	local span = finite(info.Span, 0)
	if span <= 0 then
		return 0
	end
	return finite(info.Top, 0) * math.max(finite(longest, 0), 0) / span
end

-- Cout en pieces d'un ilot (modeles approuves ; le repli procedural en coute toujours moins ou autant).
function ZooDeck.isletParts(islet: any): number
	if type(islet) ~= "table" then
		return 0
	end
	local n =
		math.max(ZooDeck.BackdropParts[islet.Tile] or ZooDeck.FallbackParts, ZooDeck.IsletArtParts[islet.Tile] or 0)
	for _, it in ipairs(islet.Items or {}) do
		n += ZooDeck.BackdropParts[it.Key] or ZooDeck.FallbackParts
	end
	return n
end

-- Plan de l'arriere-plan pour `rows` rangees et la zone de l'ile la plus avancee : ilots { Tile, Items, x, z, Top }
-- (repere de la coque, y = pont), retenus dans l'ordre tant que le total tient dans BackdropBudget.
function ZooDeck.backdropPlan(rows: number, zone: string?)
	local d = ZooDeck.deck(rows)
	local list = ZooDeck.BackdropOfZone[zone or ""] or ZooDeck.BackdropOfZone.Savanna
	-- T8 : ecart a l'axe du canon et recul au-dela de la proue a l'echelle DeckScale (la proue grandit) ; ilots inchanges
	local clear = ZooDeck.BackdropClearX * K
	local anchors = {
		{ x = -(clear + ZooDeck.IsletSpan / 2 + 1), z = d.ProwTip - 24 * K },
		{ x = clear + ZooDeck.IsletSpan / 2 + 3, z = d.ProwTip - 34 * K },
	}
	local out, used = {}, 0
	for i, islet in ipairs(list) do
		local a = anchors[i]
		local cost = ZooDeck.isletParts(islet)
		if a and used + cost <= ZooDeck.BackdropBudget then
			used += cost
			table.insert(out, { Tile = islet.Tile, Items = islet.Items, x = a.x, z = a.z, Top = ZooDeck.BackdropTop })
		end
	end
	return out, used
end

-- Repli procedural d'une tuile d'ilot (dessus a islet.Top, epaisseur de la tuile a l'echelle) : 2 pieces.
local TILE_COLORS = {
	sand = { { 222, 200, 140 }, { 170, 130, 86 } },
	grass = { { 126, 184, 92 }, { 132, 100, 70 } },
	ice = { { 226, 238, 248 }, { 150, 180, 206 } },
	water = { { 112, 190, 230 }, { 150, 130, 100 } },
}
function ZooDeck.isletFallback(islet: any)
	local list = {}
	local cols = TILE_COLORS[islet.Tile] or TILE_COLORS.sand
	local span = ZooDeck.IsletSpan
	local h = ZooDeck.plinthTop(islet.Tile, span)
	spec(list, "IsletTop", { span, 1.2, span }, { islet.x, islet.Top - 0.6, islet.z }, cols[1], { M = "Grass" })
	spec(
		list,
		"IsletRock",
		{ span - 3, h - 1.2, span - 3 },
		{ islet.x, islet.Top - 1.2 - (h - 1.2) / 2, islet.z },
		cols[2],
		{
			M = "Rock",
		}
	)
	return list
end

-- Repli procedural d'un batiment (ou d'un arbre) pose sur l'ilot : 2 pieces (murs + toit, ou tronc + feuillage).
function ZooDeck.itemFallback(islet: any, item: any)
	local list = {}
	local x, z, y = islet.x + item.dx, islet.z + item.dz, islet.Top
	local w = item.Half * 1.6
	if item.Family == "Decor" then
		spec(list, "TreeTrunk", { 1.2, item.Target * 0.35, 1.2 }, { x, y + item.Target * 0.175, z }, C.Trunk)
		spec(list, "TreeLeaf", { w, item.Target * 0.65, w }, { x, y + item.Target * 0.675, z }, { 90, 130, 104 })
	else
		local h = math.max(item.Target * 0.5, 3)
		spec(list, "HouseWall", { w, h, w * 0.8 }, { x, y + h / 2, z }, C.Wall)
		spec(list, "HouseRoof", { w + 1, 1.2, w * 0.8 + 1 }, { x, y + h + 0.6, z }, C.Roof)
	end
	return list
end

-- DECORS GAGNES SUR LE PONT (Jeu-2-Rodeo-IMPL-DECORS-PONT.md ; plan pur DeckDecor) ------------------------------------------
-- Emplacements RESERVES aux decorations possedees (inventaire du zoo, calendrier de retour...), repere de la coque (y = pont),
-- rectangle { x, z, hx, hz } (demi-emprises en studs), Class "L" (grand) ou "S" (petit), Yaw (pi : facade vers la camera).
--  * L : epaules de la proue (allee avant + avant de la proue), de part et d'autre de l'axe du canon (|x| >= 8 : le tir, le
--    plateau du canon, les boulets, le rouleau de corde et les lanternes de proue restent degages), devant la cloture
--    arriere de la rangee 1 (z <= -8,1) ;
--  * S : allees de bord (x = +-26, entre les poteaux d'enclos a 24,9 et la rambarde a 27,2), une place le long de chaque
--    rangee (z = centre de la rangee : jamais au croisement d'une allee transversale) + une a l'avant (allee avant) ;
--    jamais a la poupe (maison, caisses, visiteurs, mat et ses haubans, etal et tour de guet).
ZooDeck.DeckDecorBudget = 40 -- pieces au plus pour tous les decors gagnes poses (modeles approuves ou repli procedural)
ZooDeck.DeckDecorMax = 10 -- decors visibles au plus (priorite : rarete puis acquisition la plus recente)
ZooDeck.DeckDecorBig = { hx = 3, hz = 3 }
ZooDeck.DeckDecorSmall = { hx = 1, hz = 2.5 }
ZooDeck.DeckDecorEdgeX = 26 * K -- entre les poteaux des parcelles exterieures (24,5 x DeckScale) et la rambarde
function ZooDeck.deckDecorSlots(rows: number)
	local d = ZooDeck.deck(rows)
	local B, S = ZooDeck.DeckDecorBig, ZooDeck.DeckDecorSmall
	local out = {}
	local function add(class, x, z, r)
		table.insert(out, { Class = class, x = x, z = z, hx = r.hx, hz = r.hz, Yaw = math.pi })
	end
	-- grandes places : 2 par epaule de la proue (dans l'ordre : interieur gauche, interieur droit, exterieur...)
	-- T8 : places a l'echelle DeckScale (epaules de la proue, allees), tailles inchangees (les decors ne grandissent pas)
	for _, x in ipairs({ 11, 17.6 }) do
		add("L", -x * K, -12.6 * K, B)
		add("L", x * K, -12.6 * K, B)
	end
	-- petites places : allee avant puis le long des rangees, alternees gauche / droite
	local ex = ZooDeck.DeckDecorEdgeX
	add("S", -ex, d.ZFront + 2 * K, { hx = S.hx, hz = 1.5 })
	add("S", ex, d.ZFront + 2 * K, { hx = S.hx, hz = 1.5 })
	for r = 0, d.Rows - 1 do
		add("S", -ex, r * ZooDeck.RowPitch, S)
		add("S", ex, r * ZooDeck.RowPitch, S)
	end
	return out
end

-- Budget total de la scene du zoo pour n enclos (bateau + ciel + canon + decor du pont + arriere-plan + decors gagnes +
-- parcelles au niveau max).
function ZooDeck.partBudget(n: number): number
	return ZooDeck.BoatBudget
		+ ZooDeck.SkyBudget
		+ ZooDeck.CannonBudget
		+ ZooDeck.PropsBudget
		+ ZooDeck.BackdropBudget
		+ ZooDeck.DeckDecorBudget
		+ ZooDeck.slots(n) * ZooDeck.PenBudget
end

return ZooDeck
