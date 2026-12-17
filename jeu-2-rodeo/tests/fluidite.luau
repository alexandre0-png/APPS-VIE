--!nocheck
-- Tests Lune du lot FLUIDITE (retours v114 : « rends le jeu plus fluide », « trop d'especes a cote », « enleve les
-- troupeaux noirs pas domptables »). Logique PURE et lecture des sources ; rien n'est verifie dans Studio.
--   A. aucun animal non domptable en course (faune d'ambiance, vautour perche) ; repli procedural jamais noir.
--   B. densite : au plus 2 animaux par tranche de ~60 m (Spawner.CONFIG.Window), groupes differents a >= 13 studs et >= 16 m en profondeur, une
--      seule espece nouvelle visible a la fois, budget 30 modeles (piste reelle, 200 graines).
local fs = require("@lune/fs")
local process = require("@lune/process")
local Variants = require("../src/ReplicatedStorage/WildRush/Variants")
local Scenery = require("../src/ReplicatedStorage/WildRush/Scenery")
local GameConfig = require("../src/ReplicatedStorage/WildRush/GameConfig")
local AnimalConfig = require("../src/ReplicatedStorage/WildRush/AnimalConfig")
local Segments = require("../src/ReplicatedStorage/WildRush/Segments")
local Spawner = require("../src/ReplicatedStorage/WildRush/Spawner")
local CameraRig = require("../src/ReplicatedStorage/WildRush/CameraRig")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end
local function src(path: string): string
	return fs.readFile("src/" .. path)
end

-- A. TROUPEAUX NOIRS ------------------------------------------------------------------------------------------------------
do
	check("A : FaunaPlan supprime", not fs.isFile("src/ReplicatedStorage/WildRush/FaunaPlan.lua"))
	check("A : AmbientFauna supprime", not fs.isFile("src/StarterPlayer/StarterPlayerScripts/AmbientFauna.lua"))
	local client = src("StarterPlayer/StarterPlayerScripts/WildRushClient.client.lua")
	check("A : client sans faune d'ambiance", client:find("AmbientFauna", 1, true) == nil)
	check("A : serveur ne copie plus l'oiseau perche", src("ServerScriptService/WildRushServer.server.lua"):find("decorIds.AmbientBird", 1, true) == nil)
	-- aucun decor de course ne represente un animal (nom de piece ou de recette)
	local animalWords = { "Vulture", "Buffalo", "Bird", "Herd", "Deer", "Zebra" }
	local bad = {}
	for kind, k in pairs(Scenery.Kinds or {}) do
		for _, w in ipairs(animalWords) do
			if kind:find(w, 1, true) then
				table.insert(bad, kind)
			end
		end
		for _, part in ipairs(k.Parts or {}) do
			for _, w in ipairs(animalWords) do
				if type(part.C) == "string" and part.C:find(w, 1, true) then
					table.insert(bad, kind .. "." .. part.C)
				end
			end
		end
	end
	check("A : aucune recette de decor animal (" .. table.concat(bad, ", ") .. ")", #bad == 0)
	local scenery = src("ReplicatedStorage/WildRush/Scenery.lua")
	check("A : plus de VultureMound dans les plans d'ile", scenery:find('"VultureMound"', 1, true) == nil)
	-- les seuls modeles d'animaux poses en course viennent de Track (Spawner, scriptes, renforts) et de la monture
	check("A : Track ne pose plus d'attribut Perch", src("ServerScriptService/Services/Track.lua"):find('"Perch"', 1, true) == nil)
	-- repli procedural : jamais une silhouette noire
	local dark, fixed, worst = 0, 0, 255
	for _, v in pairs(Variants.ById) do
		local m = v.Colors.Main
		local l = 0.2126 * m[1] + 0.7152 * m[2] + 0.0722 * m[3]
		local r = Variants.readable(v)
		local rm = r.Colors.Main
		local rl = 0.2126 * rm[1] + 0.7152 * rm[2] + 0.0722 * rm[3]
		worst = math.min(worst, rl)
		if l < Variants.ReadableMin then
			dark += 1
			if r ~= v and rl >= Variants.ReadableMin - 2 and v.Colors.Main[1] == m[1] then
				fixed += 1 -- copie eclaircie, variante d'origine intacte
			end
		elseif r ~= v then
			fixed = -1000 -- une variante lisible ne doit pas etre modifiee
		end
	end
	print(string.format("  A : %d variantes sombres eclaircies pour le repli procedural (pire luminance %.0f)", dark, worst))
	check("A : repli procedural lisible (luminance >= ReadableMin - 2) pour toutes les variantes", dark > 0 and fixed == dark)
	check("A : Track colore le repli avec Variants.readable", src("ServerScriptService/Services/Track.lua"):find("Variants.readable(variant)", 1, true) ~= nil)
	check("A : readable tolere une entree invalide", Variants.readable(nil) == nil and Variants.readable({}) ~= nil)
end

-- B. DENSITE ----------------------------------------------------------------------------------------------------------------
do
	local C = Spawner.CONFIG
	check("B : budget MaxPerSegment x anneau = 30 (avant 40)", C.MaxPerSegment * Segments.ringSize(GameConfig) == 30)
	check("B : densite -25 % (4,5 -> 5,5 au lieu de 6 -> 7,5)", C.DensityStart == 4.5 and C.DensityEnd == 5.5)
	check("B : plus de trio ni de groupe de 4", C.HerdMax == 2 and #C.GroupMix == 2)
	local maxAhead = 0
	for _, sc in ipairs({ { 360, 640 }, { 390, 844 }, { 844, 390 }, { 1920, 1080 } }) do
		maxAhead = math.max(maxAhead, CameraRig.rig(sc[1], sc[2]).SeeAhead)
	end
	check("B : NewSpacing > sol visible devant (" .. math.floor(maxAhead) .. ")", C.NewSpacing > maxAhead)
	local known = { Buffalo = true, Zebra = true }
	local animals, segs, windowBad, interBad, frontBad, newBad, newSeen, maxWin = 0, 0, 0, 0, 0, 0, 0, 0
	for seed = 1, 200 do
		local cfg = setmetatable({ ExploreLevels = { Savanna = 5 } }, { __index = GameConfig })
		local gen = Segments.newGenerator(seed * 7919 + 13, AnimalConfig.Animals, cfg, nil, { Known = known })
		local all = {}
		for _ = 1, 20 do
			local seg = gen:Next()
			segs += 1
			for _, a in ipairs(seg.Animals) do
				table.insert(all, { Z = -a.Z, X = a.X, G = seg.Index * 100 + (a.Group or 0), Name = a.Name, Zone = seg.Zone })
			end
		end
		animals += #all
		table.sort(all, function(p, q)
			return p.Z < q.Z
		end)
		for i = 1, #all do
			local n = 0
			for j = i, #all do
				if all[j].Z - all[i].Z < C.Window - 0.25 then
					n += 1
				end
			end
			maxWin = math.max(maxWin, n)
			if n > 2 then
				windowBad += 1
			end
			for j = i + 1, #all do
				local a, b = all[i], all[j]
				if a.G ~= b.G then
					local d = math.sqrt((a.X - b.X) ^ 2 + (a.Z - b.Z) ^ 2)
					if d < C.InterSpacing - 0.2 then
						interBad += 1
					end
					if math.abs(a.Z - b.Z) < C.LongMin - 0.2 then
						frontBad += 1
					end
				end
			end
			if not known[all[i].Name] then
				newSeen += 1
				for j = i + 1, #all do
					-- (raccord de deux iles : la premiere espece de la nouvelle ile peut cotoyer la derniere de l'ancienne)
					if
						not known[all[j].Name]
						and all[j].Name ~= all[i].Name
						and all[j].Zone == all[i].Zone
						and all[j].Z - all[i].Z < maxAhead
					then
						newBad += 1 -- deux especes nouvelles DIFFERENTES dans le meme champ de vue
					end
				end
			end
		end
	end
	print(string.format("  B : %.2f animaux / 150 m (avant 6,19 au niveau 5), au plus %d par %d m (avant 8 par 60 m)", animals / segs, maxWin, C.Window))
	check("B : au plus 2 animaux par tranche de Window (~60) m (200 graines, 3 000 m)", windowBad == 0 and maxWin <= 2)
	check("B : groupes differents a >= InterSpacing (13 studs)", interBad == 0)
	check("B : jamais deux groupes de front (ecart en profondeur >= LongMin)", frontBad == 0)
	check("B : especes nouvelles presentes (" .. newSeen .. ")", newSeen > 50)
	check("B : une seule espece nouvelle visible a la fois (" .. newBad .. " paires d'especes nouvelles dans le champ)", newBad == 0)
	check("B : densite reduite d'au moins 20 %", animals / segs <= 0.8 * 6.19)
	-- sans table d'especes connues : aucun filtrage (outils, tests, tutoriel)
	local g1 = Segments.newGenerator(77, AnimalConfig.Animals, GameConfig)
	local g2 = Segments.newGenerator(77, AnimalConfig.Animals, GameConfig, nil, nil)
	local same = true
	for _ = 1, 5 do
		local a, b = g1:Next(), g2:Next()
		same = same and #a.Animals == #b.Animals
	end
	check("B : generateur sans Known identique (deterministe)", same)
	check("B : Track passe les especes capturees au generateur", src("ServerScriptService/Services/Track.lua"):find("{ Known = self.Known }", 1, true) ~= nil)
end

print(string.format("fluidite : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
