--!nocheck
-- Tests Lune de la CARTE VISUELLE (retour « Pas assez visuel », 2026-12-16) : MapAtlas (pur) + lecture des sources.
--   1. mise en page sur 5 ecrans (360x640, 390x844, 844x390, 768x1024, 1920x1080) et 3 jeux d'insets : panneau sous la
--      barre Roblox, barre de titre (titre / coffre / croix), bandeau des compteurs, carte, fiche, sans debordement ;
--   2. les 5 iles visibles ensemble : verticale en portrait, horizontale en paysage, sans chevauchement, defilement
--      nul ou tres court ; contenu de chaque ile (nom, anneau, especes, couronne, cadenas, condition) dans l'ile ;
--   3. etats ouverte / verrouillee / terminee, regles (silhouettes, ni boss ni recompense d'une ile verrouillee, aucune
--      variante) ; compteurs ; fiche ; manette (cycle des iles, contexte de la fiche).
-- Le rendu reel n'est pas vu ici (Studio) ; runtime.luau rejoue la carte dans le client complet sur faux Instances.
local fs = require("@lune/fs")
local process = require("@lune/process")
local MapAtlas = require("../src/ReplicatedStorage/WildRush/MapAtlas")
local Islands = require("../src/ReplicatedStorage/WildRush/Islands")
local UIImages = require("../src/ReplicatedStorage/WildRush/UIImages")
local AlbumModel = require("../src/ReplicatedStorage/WildRush/AlbumModel")
local MapModel = require("../src/StarterPlayer/StarterPlayerScripts/MapModel")
local QuestModel = require("../src/StarterPlayer/StarterPlayerScripts/QuestModel")

local passed, failed = 0, 0
local function check(name, cond)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end
local function src(name)
	return fs.readFile("src/StarterPlayer/StarterPlayerScripts/" .. name .. ".lua")
end
local function inside(r, outer)
	return r.x >= 0 and r.y >= 0 and r.x + r.w <= outer.w + 0.5 and r.y + r.h <= outer.h + 0.5
end
local overlaps = MapAtlas.overlaps

local SCREENS = {
	{ 360, 640, "Android 360x640" },
	{ 390, 844, "iPhone 390x844" },
	{ 844, 390, "iPhone couche 844x390" },
	{ 768, 1024, "iPad 768x1024" },
	{ 1920, 1080, "PC 1920x1080" },
}
-- insets : barre Roblox (58 ou 36 px), puis encoches / barre d'accueil (telephone), puis marge TV de 5 % (1920x1080)
local function insetsFor(w, h)
	local list = {
		{ top = 58, left = 0, right = 0, bottom = 0 },
		{ top = 36, left = 0, right = 0, bottom = 0 },
		w > h and { top = 58, left = 44, right = 44, bottom = 20 } or { top = 58, left = 0, right = 0, bottom = 34 },
	}
	if w >= 1280 then
		table.insert(list, { top = 58, left = 96, right = 96, bottom = 54 })
	end
	return list
end

-- 1 + 2. MISE EN PAGE ---------------------------------------------------------------------------------------------------
for _, sz in ipairs(SCREENS) do
	local w, h, tag = sz[1], sz[2], sz[3]
	for k, ins in ipairs(insetsFor(w, h)) do
		local L = MapAtlas.layout(w, h, ins, { minText = k == 4 and 18 or 16 })
		local P = L.Panel
		local t = tag .. " (insets " .. k .. ")"
		check(
			t .. " : panneau sous la barre Roblox et dans la zone sure",
			P.y >= ins.top and P.x >= ins.left and P.x + P.w <= w - ins.right and P.y + P.h <= h - ins.bottom
		)
		local pr = { w = P.w, h = P.h }
		check(
			t .. " : titre, coffre et croix dans le panneau, sans se chevaucher, cibles >= 48 px",
			inside(L.Title, pr)
				and inside(L.Rewards, pr)
				and inside(L.Close, pr)
				and not overlaps(L.Title, L.Rewards)
				and not overlaps(L.Rewards, L.Close)
				and L.Close.w >= 48
				and L.Rewards.w >= 48
				and L.Rewards.h >= 48
		)
		check(
			t .. " : bandeau fin des compteurs (3 cases) sous la barre de titre, au-dessus de la carte",
			inside(L.Band, pr)
				and L.Band.y >= L.Close.y + L.Close.h
				and L.Band.h <= 48
				and #L.Counters == 3
				and not overlaps(L.Counters[1], L.Counters[2])
				and not overlaps(L.Counters[2], L.Counters[3])
				and L.Counters[3].x + L.Counters[3].w <= L.Band.x + L.Band.w
				and L.Map.y >= L.Band.y + L.Band.h
		)
		check(
			t .. " : carte et fiche dans le panneau ; la fiche couvre la carte",
			inside(L.Map, pr)
				and inside(L.Sheet, pr)
				and L.Sheet.y <= L.Map.y
				and L.Sheet.y + L.Sheet.h >= L.Map.y + L.Map.h
		)
		check(
			t .. " : textes >= texte minimal de l’appareil",
			L.SmallSize >= (k == 4 and 18 or 16) and L.BodySize >= L.SmallSize and L.TitleSize >= 24
		)
		local A = L.Atlas
		-- menus pictos (2026-12-17) : le bandeau « Prochaine etape » passe au-dessus de la carte en portrait (la carte
		-- devient plus large que haute sur 360x640 / 768x1024) ou en colonne a gauche en paysage. Le critere est donc
		-- l'ECRAN (portrait = zigzag vertical), et non plus la forme de la zone de carte ; meme intention, aucun seuil change.
		local portrait = h > w
		check(t .. " : carte verticale en portrait, horizontale en paysage", A.Vertical == portrait)
		local canvas = { w = A.CanvasW, h = A.CanvasH }
		local ok = #A.Islands == 5
		for i, r in ipairs(A.Islands) do
			ok = ok and inside(r, canvas) and r.h >= math.min(MapAtlas.MIN_ISLAND, L.Map.h - 12) and r.w >= 90
			for j = i + 1, #A.Islands do
				ok = ok and not overlaps(r, A.Islands[j])
			end
		end
		check(t .. " : 5 iles dans la toile, sans chevauchement, taille lisible", ok)
		check(t .. " : defilement nul ou tres court (<= 1/3 de la carte)", A.Scroll <= math.max(L.Map.w, L.Map.h) / 3)
		if k == 1 then
			print(
				string.format(
					"  %s : carte %dx%d, ile %dx%d, %s, defilement %d px",
					tag,
					L.Map.w,
					L.Map.h,
					A.Islands[1].w,
					A.Islands[1].h,
					A.Vertical and "verticale" or "horizontale",
					A.Scroll
				)
			)
		end
		-- ordre de progression : verticale de haut en bas, horizontale de gauche a droite
		local ordered = true
		for i = 2, 5 do
			if A.Vertical then
				ordered = ordered and A.Islands[i].cy > A.Islands[i - 1].cy
			else
				ordered = ordered and A.Islands[i].cx > A.Islands[i - 1].cx
			end
		end
		check(t .. " : iles dans l’ordre de progression", ordered)
		-- chemin visible entre chaque paire d'iles voisines
		local dashes = true
		for i = 2, 5 do
			local list = MapAtlas.pathDashes(A.Islands[i - 1], A.Islands[i], 12, 9)
			dashes = dashes and #list >= 2
			for _, d in ipairs(list) do
				dashes = dashes and d.x >= 0 and d.y >= 0 and d.x <= A.CanvasW and d.y <= A.CanvasH
			end
		end
		check(t .. " : chemin en pointilles visible entre les iles", dashes)
		-- contenu de chaque ile
		local partsOk = true
		for i, r in ipairs(A.Islands) do
			local P2 = MapAtlas.islandParts(r.w, r.h, L.SmallSize, "Finis Montagnes")
			local box = { w = r.w, h = r.h }
			partsOk = partsOk
				and inside(P2.Name, box)
				and inside(P2.Crown, box)
				and inside(P2.Ring, box)
				and inside(P2.Species, box)
				and inside(P2.Lock, box)
				and inside(P2.Condition, box)
				and inside(P2.Flag, box)
				and not overlaps(P2.Name, P2.Crown)
				and not overlaps(P2.Ring, P2.Species)
				and not overlaps(P2.Name, P2.Ring)
				and P2.Ring.w >= 38
			local grid = MapAtlas.speciesGrid(13, P2.Species.w, P2.Species.h)
			for _, c in ipairs(grid.Cells) do
				partsOk = partsOk and inside(c, P2.Species)
			end
			partsOk = partsOk and #grid.Cells == 13 and grid.Size >= 8
			local b = MapAtlas.boat(A, i)
			partsOk = partsOk and inside(b, canvas)
		end
		check(
			t .. " : contenu des iles (nom, couronne, anneau, especes, cadenas, condition, bateau) en place",
			partsOk
		)
	end
end
do
	local L = MapAtlas.layout(0 / 0, nil, nil, nil)
	check("entrees invalides : mise en page finie", L.Panel.w > 0 and L.Panel.h > 0 and #L.Atlas.Islands == 5)
	local A = MapAtlas.atlas(320, 4000, 18)
	check("carte tres haute : iles espacees mais jamais geantes", A.Islands[1].h <= 300 and A.Scroll == 0)
end

-- 3. DESSIN DES BIOMES -------------------------------------------------------------------------------------------------
do
	local colors = {}
	for _, id in ipairs(Islands.Order) do
		local art = MapAtlas.Art[id]
		local ok = art ~= nil and #art.Land >= 2 and #art.Scene >= 4 and art.Shore ~= nil
		for _, list in ipairs({ art and art.Land or {}, art and art.Scene or {} }) do
			for _, sh in ipairs(list) do
				ok = ok and sh.X >= 0 and sh.X <= 1 and sh.Y >= 0 and sh.Y <= 1 and sh.W > 0 and sh.H > 0
			end
		end
		check("biome " .. id .. " : terre (>= 2 formes) et mini-scene (>= 4 formes) dans l’ile", ok)
		colors[table.concat(art.Land[1].Color, ",")] = true
	end
	local n = 0
	for _ in pairs(colors) do
		n += 1
	end
	check("5 iles aux formes et couleurs distinctes", n == 5)
	local kinds = {}
	for _, id in ipairs(Islands.Order) do
		for _, sh in ipairs(MapAtlas.Art[id].Scene) do
			kinds[sh.Kind] = true
		end
	end
	check(
		"mini-scenes : arbres (acacia), dunes, montagnes, glace, temple et muraille",
		kinds.Crown and kinds.Dune and kinds.Mountain and kinds.Berg and kinds.Column and kinds.Wall
	)
	local g = MapAtlas.grey({ 236, 206, 120 })
	check(
		"ile verrouillee grisee (couleurs proches et plus sombres)",
		math.abs(g[1] - g[3]) < 40 and g[1] < 236 and g[2] < 206
	)
	local w1, w2 = MapAtlas.waves(14), MapAtlas.waves(14)
	local wok = #w1 == 14
	for i, wv in ipairs(w1) do
		wok = wok and wv.X == w2[i].X and wv.Y == w2[i].Y and wv.X >= 0 and wv.X + wv.W <= 1.05 and wv.Y <= 1
	end
	check("vagues legeres : positions fixes (aucun hasard), dans la mer", wok)
	local dots = MapAtlas.ringDots(3, 5)
	local filled = 0
	for _, d in ipairs(dots) do
		filled += d.Filled and 1 or 0
	end
	check("anneau « n/5 » : 5 segments, 3 remplis, dans le medaillon", #dots == 5 and filled == 3 and dots[1].Y < 0.2)
	check("anneau borne (valeurs invalides)", #MapAtlas.ringDots(99, 5) == 5 and not MapAtlas.ringDots(-3, 5)[1].Filled)
end

-- 4. ETATS DES ILES ET REGLES -------------------------------------------------------------------------------------------
local names = Islands.Names
local function rowsOf(progress)
	return MapModel.islandRows(progress, { order = Islands.Order, names = names, levels = 5 })
end
local BOSSES = {
	Savanna = "Lion ancestral",
	Jungle = "Anaconda ancestrale",
	Glacier = "Yéti",
	Polar = "Ours",
	Antique = "Minotaure",
}
local MAP = {
	{ Id = 1, Name = "Découverte", State = "done", Objectives = {}, Reward = { Level = 1, Coins = 150 } },
	{ Id = 2, Name = "Exploration", State = "done", Objectives = {}, Reward = { Level = 2, Coins = 250 } },
	{
		Id = 3,
		Name = "Aventurier",
		State = "current",
		Objectives = {
			{ Kind = "Explorations", Have = 2, Target = 5, Done = false, Stars = 1 },
			{ Kind = "SpeciesDiscovered", Have = 4, Target = 4, Done = true, Stars = 3 },
		},
		Reward = { Level = 3, Coins = 400, Crate = "Rare" },
	},
	{ Id = 4, Name = "Expert", State = "locked", Objectives = {}, Reward = { Level = 4, Coins = 600 } },
	{ Id = 5, Name = "Boss", State = "locked", Objectives = {}, Reward = { Level = 5, Coins = 1500 } },
}
local history = {}
for l = 1, 5 do
	table.insert(history, { Island = "Savanna", Level = l })
end
local progress = {
	UnlockedIslands = { "Savanna", "Jungle" },
	Island = "Jungle",
	Map = MAP,
	LevelHistory = history,
	Discovered = { "Lion", "Gorilla" },
	Seen = { "Lion", "Zebra", "Gorilla", "Toucan", "PolarBear" },
	-- variantes possedees (dont une rare) : jamais montrees sur la carte
	Variants = {},
	Crates = {
		{ Key = "Rare@Jungle", Island = "Jungle", Count = 2 },
		{ Key = "Rare@Glacier", Island = "Glacier", Count = 1 }, -- forge : ile verrouillee
	},
	IslandStats = { Explorations = 7, Seen = 4, Captured = 3, SpeciesTotal = 11 },
}
for _, v in ipairs(require("../src/ReplicatedStorage/WildRush/Variants").List.Lion or {}) do
	table.insert(progress.Variants, v.Id)
end
local isl = MapAtlas.islands(rowsOf(progress), progress, { bosses = BOSSES })
check("5 iles", #isl == 5)
check(
	"etats : Savane terminee, Jungle ouverte (actuelle, 3/5 : 2 niveaux faits), Montagnes / Polaire / Antique verrouillees",
	isl[1].State == "done"
		and isl[1].BossBeaten
		and isl[1].RingText == "5/5"
		and isl[2].State == "open"
		and isl[2].Active
		and isl[2].RingText == "2/5"
		and isl[2].LevelText == "Niveau 3/5"
		and isl[3].Locked
		and isl[4].Locked
		and isl[5].Locked
)
check("noms courts", isl[1].ShortName == "Savane" and isl[3].ShortName == "Montagnes" and isl[4].ShortName == "Polaire")
check(
	"ile verrouillee : condition en une ligne (ile precedente) et phrase complete pour la fiche",
	isl[3].Condition == "Finis Jungle"
		and isl[4].Condition == "Finis Montagnes"
		and isl[3].ConditionLong:find("Jungle", 1, true) ~= nil
		and isl[1].Condition == nil
		and isl[2].Condition == nil
)
check(
	"ile verrouillee : ni nom de boss ni caisse (meme forgee), boss des iles ouvertes nomme",
	isl[3].BossName == "?" and isl[3].Crates == 0 and isl[2].BossName == "Anaconda ancestrale" and isl[2].Crates == 2
)
do
	local okLocked = #isl[4].Species >= 5
	for _, sp in ipairs(isl[4].Species) do
		-- PolarBear est dans Seen, mais l'ile Polaire est verrouillee : silhouette quand meme
		okLocked = okLocked
			and sp.State == "unknown"
			and sp.Name == "?"
			and sp.Image == nil
			and sp.Color == MapAtlas.SILHOUETTE
	end
	check("ile verrouillee : toutes les especes en silhouette « ? » (meme une espece deja vue)", okLocked)
	local lion, zebra, unknown
	for _, sp in ipairs(isl[1].Species) do
		if sp.Id == "Lion" then
			lion = sp
		elseif sp.Id == "Zebra" then
			zebra = sp
		elseif sp.State == "unknown" then
			unknown = unknown or sp
		end
	end
	check(
		"ile ouverte : capturee (image, coche), rencontree (image, sans coche), inconnue (silhouette « ? »)",
		lion ~= nil
			and lion.State == "captured"
			and lion.Image == UIImages.Species.Lion
			and zebra ~= nil
			and zebra.State == "seen"
			and zebra.Name ~= "?"
			and unknown ~= nil
			and unknown.Name == "?"
			and unknown.Image == nil
	)
	local noVariant = true
	for _, i in ipairs(isl) do
		for _, sp in ipairs(i.Species) do
			noVariant = noVariant
				and sp.Golden == nil
				and sp.Badge == nil
				and sp.Variants == nil
				and sp.TopRarity == nil
		end
	end
	local base = AlbumModel.entries({ Discovered = { "Lion" } })
	local baseColor
	for _, e in ipairs(base) do
		if e.Id == "Lion" then
			baseColor = e.Color
		end
	end
	check("aucune variante sur la carte : couleur de base, ni badge ni rarete", noVariant and lion.Color == baseColor)
	local total = 0
	for _, i in ipairs(isl) do
		total += #i.Species
	end
	check("especes : celles des 5 iles (album complet)", total == #AlbumModel.species())
	check("compteurs par ile (rencontrees / capturees)", isl[1].CapturedCount >= 1 and isl[4].SeenCount == 0)
end
do
	local fresh = MapAtlas.islands(rowsOf({}), {}, {})
	check(
		"nouveau joueur : Savane ouverte et actuelle (0/5), le reste verrouille",
		fresh[1].State == "open"
			and fresh[1].Active
			and fresh[1].RingText == "0/5"
			and fresh[2].Locked
			and fresh[5].Locked
	)
end

-- 5. COMPTEURS ------------------------------------------------------------------------------------------------------------
do
	local c = MapAtlas.counters(progress.IslandStats, true)
	check(
		"compteurs justes : 7 explorations, 4/11 rencontrees, 3/11 capturees",
		c[1].Value == "7"
			and c[2].Value == "4/11"
			and c[3].Value == "3/11"
			and c[1].Text == "7 courses"
			and c[2].Text == "4/11 rencontrées"
			and c[3].Text == "3/11 capturées"
	)
	check(
		"compteurs : memes nombres que l'ancienne ligne",
		QuestModel.islandSummary(progress.IslandStats) == "7 courses · 4/11 rencontrées · 3/11 capturées"
	)
	local n = MapAtlas.counters({ Explorations = 1, Seen = 0, Captured = 0, SpeciesTotal = 10 }, false)
	check(
		"compteurs : nombre seul sur ecran etroit, singulier",
		n[1].Text == "1" and n[1].Word == "course" and n[3].Text == "0/10"
	)
	local bad = MapAtlas.counters({ Explorations = -4, Seen = "x" }, true)
	check("compteurs : valeurs invalides -> 0", bad[1].Value == "0" and bad[2].Value == "0/0")
	check(
		"compteurs : libelle seulement si la case est assez large",
		MapAtlas.countersWide(300, 16) and not MapAtlas.countersWide(110, 16)
	)
	check(
		"icones des compteurs : images existantes (repli dessine sinon)",
		UIImages.Icons[c[1].Icon] ~= nil and UIImages.Icons[c[2].Icon] ~= nil and UIImages.Icons[c[3].Icon] ~= nil
	)
end

-- 6. FICHE ---------------------------------------------------------------------------------------------------------------
do
	local deps = {
		format = QuestModel.formatObjective,
		rewardLine = function(r)
			return MapModel.rewardLine(r)
		end,
		nextStop = MapModel.nextStopTitle,
	}
	local S = MapAtlas.sheet(isl[2], MAP, deps)
	check(
		"fiche de l'ile actuelle : prochain arret, 2 objectifs avec barres, recompense, Y aller",
		S.NextStop == "Prochain arrêt : Aventurier 3"
			and #S.Objectives == 2
			and math.abs(S.Objectives[1].Frac - 0.4) < 1e-9
			and S.Objectives[2].Frac == 1
			and S.Objectives[2].Text:find("(Terminé)", 1, true) ~= nil
			and S.Objectives[1].Text:find("(Terminé)", 1, true) == nil
			and S.RewardLine == "Récompense du niveau : +400 pièces + caisse Rare (à ouvrir)"
			and S.CanGo
			and #S.Nodes == 5
			and S.CrateCount == 2
			and S.BossText == "Boss : Anaconda ancestrale"
	)
	local D = MapAtlas.sheet(isl[1], MAP, deps)
	check(
		"fiche d'une ile terminee : 5 niveaux faits, couronne, pas de Y aller (les courses partent de l'ile en cours)",
		not D.CanGo
			and D.BossBeaten
			and #D.Nodes == 5
			and D.Nodes[5].State == "done"
			and D.Info ~= nil
			and #D.Objectives == 0
	)
	local Lk = MapAtlas.sheet(isl[3], MAP, deps)
	local silh = #Lk.Species > 0
	for _, sp in ipairs(Lk.Species) do
		silh = silh and sp.State == "unknown"
	end
	check(
		"fiche d'une ile verrouillee : condition, aucun objectif, ni boss ni recompense, especes en silhouette, pas de Y aller",
		not Lk.CanGo
			and Lk.NextStop == nil
			and #Lk.Objectives == 0
			and Lk.BossText == "Boss : ?" -- « ? » = boss inconnu (signe, pas ponctuation)
			and Lk.RewardLine == "Récompenses : à découvrir en ouvrant l’île."
			and Lk.Info:find("Jungle", 1, true) ~= nil
			and Lk.Nodes[1].State == "locked"
			and silh
	)
	check(
		"barre d'objectif bornee",
		MapAtlas.objectiveFrac({ Have = 9, Target = 3 }) == 1
			and MapAtlas.objectiveFrac({ Have = 1, Target = 0 }) == 0
			and MapAtlas.objectiveFrac(nil) == 0
	)
end

-- 7. MANETTE ------------------------------------------------------------------------------------------------------------
do
	local ok = true
	local seen = {}
	local i = 1
	for _ = 1, 5 do
		seen[i] = true
		local nextI = MapAtlas.padNeighbors(i, 5)
		local _, back = MapAtlas.padNeighbors(nextI, 5)
		ok = ok and back == i
		i = nextI
	end
	check("manette : cycle des 5 iles (suivante puis precedente, boucle)", ok and i == 1 and #seen == 5)
	local ui = src("MapUI")
	check(
		"manette : iles reliees (NextSelection*), cible = ile actuelle, fiche modale",
		ui:find("b.NextSelectionDown = self.buttons[nextI]", 1, true) ~= nil
			and ui:find("b.NextSelectionLeft = self.buttons[prevI]", 1, true) ~= nil
			and ui:find("function MapUI:PadTarget()", 1, true) ~= nil
			and ui:find("b.Selectable = false", 1, true) ~= nil
	)
	local client = src("WildRushClient.client")
	check(
		"client : PadNav lit le contexte de la carte (fiche) ; B et Echap ferment d'abord la fiche",
		client:find("return mapUI:PadContext(), mapUI:PadTarget()", 1, true) ~= nil
			and client:find('context == "mapsheet"', 1, true) ~= nil
			and client:find("Enum.KeyCode.Escape and mapUI:SheetOpen()", 1, true) ~= nil
	)
end

-- 8. SOURCES (rendu) --------------------------------------------------------------------------------------------------
do
	local ui = src("MapUI")
	check(
		"MapUI : mise en page par MapAtlas.layout avec les insets reels",
		ui:find("MapAtlas.layout(size.X, size.Y, UiKit.insets()", 1, true) ~= nil
	)
	check(
		"MapUI : plus de grand bandeau RÉCOMPENSES : bouton coffre dans la barre de titre",
		ui:find("place(rb, L.Rewards)", 1, true) ~= nil and ui:find('"coffre_ferme"', 1, true) ~= nil
	)
	check("MapUI : 3 compteurs (Counter_)", ui:find('"Counter_" .. key', 1, true) ~= nil)
	check(
		"MapUI : mer en degrade (UIGradient) et vagues",
		ui:find('"UIGradient"', 1, true) ~= nil and ui:find('"Wave" .. i', 1, true) ~= nil
	)
	check(
		"MapUI : ile actuelle : halo, drapeau, bateau, pulsation breve",
		ui:find('"Halo"', 1, true) ~= nil
			and ui:find('"Flag"', 1, true) ~= nil
			and ui:find('"Boat"', 1, true) ~= nil
			and ui:find('"PulseScale"', 1, true) ~= nil
	)
	check(
		"MapUI : especes en image UIImages.Species (via MapAtlas) ou pastille ; silhouette « ? »",
		ui:find("sp.Image", 1, true) ~= nil and ui:find('text = "?"', 1, true) ~= nil
	)
	check(
		"MapUI : fiche avec croix, objectifs en barres, Y aller",
		ui:find('"DetailClose"', 1, true) ~= nil
			and ui:find('"Fill"', 1, true) ~= nil
			and ui:find('"Play", "Y aller"', 1, true) ~= nil
	)
	check("MapUI : aucun texte mis a l'echelle", ui:find("TextScaled = true", 1, true) == nil)
	check(
		"MapUI : aucune ressource 3D (ni ViewportFrame ni modele)",
		ui:find("ViewportFrame", 1, true) == nil and ui:find("rbxassetid", 1, true) == nil
	)
	local atlas = fs.readFile("src/ReplicatedStorage/WildRush/MapAtlas.lua")
	check(
		"MapAtlas : module pur (aucun service Roblox)",
		atlas:find("GetService", 1, true) == nil and atlas:find("Instance.new", 1, true) == nil
	)
end

print(string.format("cartevisuelle : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
