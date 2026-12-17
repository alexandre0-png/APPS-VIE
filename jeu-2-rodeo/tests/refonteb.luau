-- Tests Lune de la REFONTE B (animaux et generation de piste) : apparition progressive (SpawnProgression), spawn naturel
-- (groupes, espacement, chaque animal atterrissable), obstacles en blocs (TrackChunks), aucun decor dans une falaise.
-- Simulations PURES par graine (aucun service Roblox) : le rendu reel n'est PAS verifie ici.
local process = require("@lune/process")
local GameConfig = require("../src/ReplicatedStorage/WildRush/GameConfig")
local AnimalConfig = require("../src/ReplicatedStorage/WildRush/AnimalConfig")
local Catalog = require("../src/ReplicatedStorage/WildRush/Catalog")
local Islands = require("../src/ReplicatedStorage/WildRush/Islands")
local Spawner = require("../src/ReplicatedStorage/WildRush/Spawner")
local SpawnProgression = require("../src/ReplicatedStorage/WildRush/SpawnProgression")
local Segments = require("../src/ReplicatedStorage/WildRush/Segments")
local TrackChunks = require("../src/ReplicatedStorage/WildRush/TrackChunks")
local Flight = require("../src/ReplicatedStorage/WildRush/Flight")
local Canyon = require("../src/ReplicatedStorage/WildRush/Canyon")
local Scenery = require("../src/ReplicatedStorage/WildRush/Scenery")
local Tables = require("../src/ReplicatedStorage/WildRush/ProgressionTables")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local Animals = AnimalConfig.Animals
local L = GameConfig.SegmentLength

-- 1. TABLE UNIQUE : toutes les especes du catalogue, aucune perdue ---------------------------------------------------------
do
	local missing, dormantOk, n = {}, true, 0
	for _, sp in ipairs(Catalog.Species) do
		n += 1
		local t = SpawnProgression.Table[sp.Id]
		if not t then
			table.insert(missing, sp.Id)
		end
		local dormant = table.find(Islands.Dormant, sp.Island) ~= nil
		if t and (t.Dormant == true) ~= dormant then
			dormantOk = false
		end
	end
	local extra = 0
	for id in pairs(SpawnProgression.Table) do
		if not Animals[id] then
			extra += 1
		end
	end
	check(
		("SpawnProgression couvre les %d especes du catalogue (manque : %s)"):format(n, table.concat(missing, ",")),
		#missing == 0
	)
	check("SpawnProgression : aucune espece inconnue", extra == 0)
	check("SpawnProgression : regions en sommeil marquees Dormant (jamais en course)", dormantOk)
end

-- 2. APPARITION PROGRESSIVE (R1) : nouveau joueur (Savane niveau 1) ---------------------------------------------------------
local NEW = { Savanna = 1 }
do
	local early, elephantSeen, lateBad, zebraLater = {}, false, false, false
	for seed = 1, 200 do
		for seg = 0, 1 do -- 0 a 300 m
			for _, a in ipairs(Spawner.planSegment("Savanna", seed * 7, seg, Animals, {}, { Levels = NEW })) do
				early[a.Species] = true
			end
		end
		for seg = 2, 12 do
			for _, a in ipairs(Spawner.planSegment("Savanna", seed * 7, seg, Animals, {}, { Levels = NEW })) do
				if a.Species ~= "Buffalo" and a.Species ~= "Zebra" then
					lateBad = true -- retour v95 R6 : niveau 1 = Buffles et Zebres seulement, meme loin (Elephant au niveau 2)
				end
				if a.Species == "Zebra" then
					zebraLater = true
				end
			end
			for _, a in ipairs(Spawner.planSegment("Savanna", seed * 7, seg, Animals, {}, { Levels = { Savanna = 2 } })) do
				if a.Species == "Elephant" then
					elephantSeen = true
				end
			end
		end
	end
	local onlyBZ = true
	for name in pairs(early) do
		if name ~= "Buffalo" and name ~= "Zebra" then
			onlyBZ = false
		end
	end
	-- retours v98 S7 : le zebre n'arrive plus des le depart (niveau 1 apres 250 m : mi-segment 375 m, 3e segment) ;
	-- l'ancien controle « Buffles ET Zebres entre 0 et 300 m » devient « Buffles SEULEMENT » + zebre vu ensuite
	check(
		"debut de partie : seulement des Buffles (0-300 m, 200 graines, S7)",
		onlyBZ and early.Buffalo and not early.Zebra
	)
	check("niveau 1 : le zebre apparait ensuite (apres 300 m)", zebraLater)
	check("Elephant apres ~300 m au niveau 2 (regle v95 : plus au niveau 1)", elephantSeen)
	check("niveau 1 : ni Elephant ni Girafe ni Lion ni autre espece, meme loin", not lateBad)
	-- niveau 4 (v95 : Lion au niveau 4, Girafe au niveau 3) : Girafe et Lion seulement apres 1 000 m
	local before, after = {}, {}
	for seed = 1, 200 do
		for seg = 0, 14 do
			for _, a in
				ipairs(Spawner.planSegment("Savanna", seed * 13, seg, Animals, {}, { Levels = { Savanna = 4 } }))
			do
				local mid = seg * L + L / 2
				local bucket = mid < 1000 and before or after
				bucket[a.Species] = true
			end
		end
	end
	check("Girafe et Lion jamais avant 1 000 m", not before.Giraffe and not before.Lion)
	check("Girafe et Lion apres 1 000 m (niveau 4)", after.Giraffe == true and after.Lion == true)
	check(
		"Lion pas avant le niveau 4, Girafe pas avant le niveau 3",
		not SpawnProgression.available("Lion", 1e6, 3) and not SpawnProgression.available("Giraffe", 1e6, 2)
	)
	-- densite reduite au debut de la progression (v95 R6), jamais sans table de niveaux
	local function count(levels)
		local n = 0
		for seed = 1, 200 do
			for seg = 1, 8 do
				n += #Spawner.planSegment("Savanna", seed * 3, seg, Animals, {}, levels and { Levels = levels } or nil)
			end
		end
		return n
	end
	local n1, n5, nNone = count({ Savanna = 1 }), count({ Savanna = 5 }), count(nil)
	-- fluidite (B) : la regle « au plus 2 animaux par tranche de 60 m » plafonne la densite (~3,9 / segment sans obstacle) ;
	-- le facteur 0,8 du niveau 1 ne joue plus qu'en dessous de ce plafond. Avant : n1 < 0,9 x n5.
	check(
		("densite : niveau 1 (%d) < niveau 5 (%d), niveau 5 = sans table (%d)"):format(n1, n5, nNone),
		n1 < n5 and n1 > n5 * 0.7 and n5 == nNone
	)
	-- retours v98 S7 (introduction decalee) : l'Autruche passe de 500 a 700 m (niveau 2), puis a 900 m (equilibrage v112,
	-- T2) ; meme forme de controle
	check(
		"Ostrich apres 900 m au niveau 2+ (S7, T2)",
		SpawnProgression.available("Ostrich", 950, 2) and not SpawnProgression.available("Ostrich", 850, 2)
	)
	-- S7 : au depart d'un nouveau joueur, SEULEMENT des buffles ; le zebre arrive au niveau 1 apres 250 m ; les autres
	-- especes jamais au niveau 1 ; Elephant, Autruche au plus tot au niveau 2 ; Hyene, Girafe, Flamant au niveau 3 ;
	-- Vautour et Lion au niveau 4 ; Leopard et Guepard au niveau 5.
	local savanna = {
		"Buffalo",
		"Zebra",
		"Elephant",
		"Ostrich",
		"Hyena",
		"Giraffe",
		"Vulture",
		"Flamingo",
		"Lion",
		"Leopard",
		"Cheetah",
	}
	local at0 = SpawnProgression.filter(savanna, 0, 1)
	check("S7 : depart niveau 1 = buffles seulement", #at0 == 1 and at0[1] == "Buffalo")
	-- equilibrage v112 (T2) : 250 -> 300 m
	check(
		"S7 : zebre au niveau 1 apres 300 m seulement",
		not SpawnProgression.available("Zebra", 290, 1) and SpawnProgression.available("Zebra", 300, 1)
	)
	check("S7 : niveau 1 = buffle + zebre, a toute distance", #SpawnProgression.filter(savanna, 1e6, 1) == 2)
	local firstLevel = {
		Elephant = 2,
		Ostrich = 2,
		Hyena = 3,
		Giraffe = 3,
		Flamingo = 4, -- equilibrage v112 (T2) : niveau 3 -> 4
		Vulture = 4,
		Lion = 4,
		Leopard = 5,
		Cheetah = 5,
	}
	for sp, lvl in pairs(firstLevel) do
		check(
			("S7 : %s pas avant le niveau %d"):format(sp, lvl),
			not SpawnProgression.available(sp, 1e6, lvl - 1) and SpawnProgression.available(sp, 1e6, lvl)
		)
		check(("S7 : %s jamais avant 500 m"):format(sp), not SpawnProgression.available(sp, 499, 99))
	end
	-- spawn reel (200 graines, 4 premiers segments = 600 m) au niveau 1 : aucun animal autre que buffle/zebre, et aucun
	-- zebre dans les 250 premiers metres
	local intruder, earlyZebra = 0, 0
	for seed = 1, 200 do
		for seg = 1, 4 do
			for _, a in ipairs(Spawner.planSegment("Savanna", seed * 7, seg, Animals, {}, { Levels = { Savanna = 1 } })) do
				if a.Species ~= "Buffalo" and a.Species ~= "Zebra" then
					intruder += 1
				elseif a.Species == "Zebra" and seg * 150 + 75 < 300 then
					earlyZebra += 1
				end
			end
		end
	end
	check(("S7 : niveau 1, aucune autre espece que buffle/zebre (%d)"):format(intruder), intruder == 0)
	check(("S7 : niveau 1, aucun zebre avant 300 m (%d)"):format(earlyZebra), earlyZebra == 0)
end

-- 3. Aucun blocage de progression : a chaque niveau, assez d'especes disponibles pour ses objectifs d'especes
do
	local allOk = true
	for _, island in ipairs(Tables.Order) do
		local tbl = Tables.Islands[island]
		local species = {}
		for _, sp in ipairs(Catalog.Species) do
			if Islands.ofZone(sp.Island) == island then
				table.insert(species, sp.Id)
			end
		end
		for _, level in ipairs(tbl.Levels) do
			local need = 0
			for _, o in ipairs(level.Objectives) do
				if o.Kind == "SpeciesDiscovered" or o.Kind == "SpeciesCaptured" then
					need = math.max(need, o.Target or 0)
				end
			end
			local have = #SpawnProgression.filter(species, math.huge, level.Id)
			if have < need then
				allOk = false
				print(("  %s niveau %d : %d especes disponibles < %d requises"):format(island, level.Id, have, need))
			end
		end
	end
	check("chaque niveau d'ile a assez d'especes disponibles (aucun blocage)", allOk)
end

-- 4. Rarete croissante avec la distance (R24)
do
	local function rareShare(seg0, seg1)
		local rare, total = 0, 0
		for seed = 1, 150 do
			for seg = seg0, seg1 do
				for _, a in ipairs(Spawner.planSegment("Savanna", seed * 31, seg, Animals, {})) do
					total += 1
					if a.Rarity ~= "Common" then
						rare += 1
					end
				end
			end
		end
		return rare / math.max(1, total)
	end
	local near, far = rareShare(14, 16), rareShare(40, 42)
	check(("rarete croissante avec la distance (%.3f a ~2 km < %.3f a ~6 km)"):format(near, far), far > near)
	check(
		"rareFactor borne et croissant",
		SpawnProgression.rareFactor("Epic", 0) == 1 and SpawnProgression.rareFactor("Epic", 1e9) == 1.5
	)
end

-- 5. SPAWN NATUREL (R4) : repartition des groupes, solitaires majoritaires, jamais tous en groupe ----------------------------
do
	local sizes, groupsTotal, eleBad, alignedBad, spacingBad = { 0, 0, 0, 0 }, 0, false, false, false
	local lateralBad = false
	for seed = 1, 200 do
		for seg = 3, 30 do
			local plan = Spawner.planSegment("Savanna", seed * 101, seg, Animals, {})
			local byGroup = {}
			for _, a in ipairs(plan) do
				byGroup[a.Group] = byGroup[a.Group] or {}
				table.insert(byGroup[a.Group], a)
				if a.Species == "Elephant" and a.GroupSize ~= 1 then
					eleBad = true
				end
			end
			for i = 1, #plan do
				for j = i + 1, #plan do
					local d = math.sqrt((plan[i].X - plan[j].X) ^ 2 + (plan[i].Dist - plan[j].Dist) ^ 2)
					if d < 7 - 1e-6 then
						spacingBad = true
					end
				end
			end
			for _, members in pairs(byGroup) do
				groupsTotal += 1
				sizes[#members] += 1
				for k = 2, #members do
					local lat = math.abs(members[k].X - members[k - 1].X)
					if lat < 4 - 0.06 or lat > 7 + 0.06 then
						lateralBad = true
					end
				end
				if #members >= 3 then
					for k = 3, #members do
						local p0, p1, p2 = members[k - 2], members[k - 1], members[k]
						local cross = (p1.X - p0.X) * (p2.Dist - p0.Dist) - (p1.Dist - p0.Dist) * (p2.X - p0.X)
						if math.abs(cross) < 3 then
							alignedBad = true
						end
					end
				end
			end
		end
	end
	local f = function(i)
		return sizes[i] / groupsTotal
	end
	print(
		("  groupes : seul %.2f, paire %.2f, trio %.2f, 4 %.2f (%d groupes)"):format(
			f(1),
			f(2),
			f(3),
			f(4),
			groupsTotal
		)
	)
	-- fluidite (B, retour v114 « trop d'especes a cote ») : au plus 2 animaux par tranche de 60 m => plus de trio ni de
	-- groupe de 4 ; paires plus rares et plus lachees (decalage lateral 4-7). Avant : seuls 35-60 %, paires 20-45 %, trios
	-- 5-25 %, groupes de 4 <= 10 %, decalage 3-6.
	check("solitaires majoritaires (75-95 %)", f(1) >= 0.75 and f(1) <= 0.95)
	check("paires rares (5-25 %)", f(2) >= 0.05 and f(2) <= 0.25)
	check("aucun trio (regle 2 par 60 m)", f(3) == 0)
	check("aucun groupe de 4", f(4) == 0)
	check("jamais tous en groupe (au moins 30 % de solitaires)", f(1) > 0.3)
	check("elephants toujours solitaires", not eleBad)
	check("membres d'un groupe : decalage lateral 4-7 studs", not lateralBad)
	check("trios jamais alignes", not alignedBad)
	check("espacement mini >= 7 studs entre deux corps", not spacingBad)
end

-- 6. CHAQUE animal atterrissable (R4, R5) : 200 graines, piste reelle ; depuis son propre point et 8 points a 3 studs,
-- la zone d'accroche (pickTarget) et le plongeon (diveTarget) choisissent CET animal.
do
	local bad, total, minGap = 0, 0, math.huge
	local radius = Flight.radius(0, GameConfig)
	for seed = 1, 200 do
		local gen = Segments.newGenerator(seed * 7717 + 3, Animals, GameConfig)
		local live = {}
		for _ = 1, 6 do
			for _, a in ipairs(gen:Next().Animals) do
				table.insert(live, a)
			end
		end
		for _, a in ipairs(live) do
			total += 1
			for _, b in ipairs(live) do
				if b ~= a then
					minGap = math.min(minGap, math.sqrt((a.X - b.X) ^ 2 + (a.Z - b.Z) ^ 2))
				end
			end
			local ok = Flight.pickTarget(a.X, a.Z, live, radius) == a
				and Flight.diveTarget(a.X, a.Z, live, 16, nil, GameConfig) == a
			for k = 0, 7 do
				local ang = k * math.pi / 4
				local px, pz = a.X + math.cos(ang) * 3, a.Z + math.sin(ang) * 3
				if Flight.pickTarget(px, pz, live, radius) ~= a then
					ok = false
				end
			end
			if not ok then
				bad += 1
			end
		end
	end
	check(
		("chaque animal ciblable depuis un point de saut valide (%d/%d, ecart mini %.1f)"):format(
			total - bad,
			total,
			minGap
		),
		bad == 0 and total > 3000 -- fluidite (B) : densite plus faible (avant > 5000 animaux sur 200 graines)
	)
end

-- 7. OBSTACLES EN BLOCS (R8, R13) : pool, decalages, amas, toute la largeur, jamais dans la zone de depart ----------------------
do
	local chunks, offRow, clusters, lanesUsed, kinds, startBad = {}, 0, 0, {}, {}, false
	local lastRowZ, rows = {}, 0
	for seed = 1, 60 do
		local gen = Segments.newGenerator(seed * 977, Animals, GameConfig)
		for _ = 1, 30 do
			local seg = gen:Next()
			chunks[seg.Chunk] = true
			for _, o in ipairs(seg.Obstacles) do
				local row = seg.Rows[o.Row]
				if math.abs(o.Z - row.Z) > 0.5 then
					offRow += 1
				end
				if o.Companion then
					clusters += 1
				end
				lanesUsed[o.Lane] = true
				if seg.Zone == "Savanna" then
					kinds[o.Kind] = true
				end
				if -o.Z < GameConfig.FirstRowStart - TrackChunks.RowBand - 1e-6 then
					startBad = true
				end
				if math.abs(o.X) + o.W / 2 > GameConfig.FieldHalf + 1e-6 then
					startBad = true
				end
			end
			rows += #seg.Rows
		end
	end
	local nChunks = 0
	for _ in pairs(chunks) do
		nChunks += 1
	end
	check(
		("blocs tires dans le pool (%d types vus sur %d)"):format(nChunks, #TrackChunks.Pool),
		nChunks == #TrackChunks.Pool
	)
	check("meme graine => memes blocs", TrackChunks.pick(5, 3) == TrackChunks.pick(5, 3))
	check("obstacles decales autour de leur rangee (pas une ligne droite)", offRow > rows)
	check("petits amas presents", clusters > 50)
	check("obstacles sur toute la largeur (6 couloirs)", #lanesUsed == GameConfig.LaneCount)
	check(
		"savane : rochers, termitieres et arbres (plus de cloture)",
		kinds.Boulder and kinds.Rock and kinds.Tree and not kinds.Fence
	)
	check("jamais d'obstacle dans la zone de depart ni hors de la plaine", not startBad)
	local okAll = true
	for seed = 1, 100 do
		local gen = Segments.newGenerator(seed * 31, Animals, GameConfig)
		local chain = {}
		for _ = 1, 40 do
			table.insert(chain, gen:Next())
		end
		local ok, msg = Segments.validateChain(chain, GameConfig)
		if not ok then
			okAll = false
			print("  " .. tostring(msg))
			break
		end
	end
	check("pistes en blocs valides (chemin libre garanti aux raccords, 100 graines)", okAll)
end

-- 8. RIEN DANS UN MUR DE FALAISE (R13, R51) : test geometrique pur sur Canyon / Scenery ---------------------------------------
do
	local intr, items, gameBad = 0, 0, 0
	for seed = 1, 20 do
		for index = 0, 30 do
			local blocks = Canyon.segmentBlocks(seed * 31337, index, GameConfig, "High")
			for _, it in ipairs(Scenery.segmentPlan(seed * 31337, index, GameConfig, { Quality = "High" })) do
				if it.Plane ~= 5 and it.Plane ~= 3 and it.Plane ~= 4 and it.Side and it.Side ~= 0 and it.Rx then
					items += 1
					local d0, d1 = -it.Z - (it.Rz or it.Rx), -it.Z + (it.Rz or it.Rx)
					local inner = Canyon.innerOver(blocks, it.Side, d0, d1)
					if math.abs(it.X) + it.Rx > inner + 1e-6 then
						intr += 1
					end
				end
			end
		end
	end
	check(
		("aucun decor de plaine dans un mur de falaise (%d objets, %d intrusions)"):format(items, intr),
		intr == 0 and items > 100
	)
	for seed = 1, 30 do
		local gen = Segments.newGenerator(seed * 4441, Animals, GameConfig)
		for _ = 1, 20 do
			local seg = gen:Next()
			for _, a in ipairs(seg.Animals) do
				if math.abs(a.X) + 4 >= Canyon.CONFIG.WallMin then
					gameBad += 1
				end
			end
			for _, o in ipairs(seg.Obstacles) do
				if math.abs(o.X) + o.W / 2 >= Canyon.CONFIG.WallMin then
					gameBad += 1
				end
			end
		end
	end
	check("aucun animal ni obstacle dans un mur de falaise", gameBad == 0)
end

print(("refonteb : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
