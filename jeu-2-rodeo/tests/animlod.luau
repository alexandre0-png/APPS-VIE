-- Tests Lune des niveaux de detail des animaux (audit final E1, E6) et du budget de surbrillances (E8).
-- Logique pure : le rendu reel (Motor6D, ombres, Highlight) n'est PAS verifie ici.
local fs = require("@lune/fs")
local process = require("@lune/process")
local AnimLod = require("../src/ReplicatedStorage/WildRush/AnimLod")
local HighlightBudget = require("../src/ReplicatedStorage/WildRush/HighlightBudget")
local CameraRig = require("../src/ReplicatedStorage/WildRush/CameraRig")
local Segments = require("../src/ReplicatedStorage/WildRush/Segments")
local GameConfig = require("../src/ReplicatedStorage/WildRush/GameConfig")
local Spawner = require("../src/ReplicatedStorage/WildRush/Spawner")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

-- 1. Seuils
-- fluidite (C, retour v114) : budgets resserres. Avant : seuils 90 / 120 / 160, 30 rigs animes, 16 a 60 Hz (8 mobile).
check(
	"seuils 70 / 100 / 120 (aucun rig anime au-dela de 120 studs)",
	AnimLod.NEAR == 70 and AnimLod.MID == 100 and AnimLod.FAR == 120
)
check(
	"au plus 20 rigs animes (10 sur mobile)",
	AnimLod.MaxActive == 20 and AnimLod.maxActive(true) == 10 and AnimLod.maxActive(false) == 20
)
check("mobile : 6 rigs a 60 Hz, PC : 14", AnimLod.maxFull(true) == 6 and AnimLod.maxFull(false) == 14)

-- 2. Scenario de l'audit : telephone en portrait, camera a ~150 studs du cavalier
do
	local d = CameraRig.MaxDistance or 152
	check("CAUSE : la camera est plus loin que l'ancien seuil FAR (140)", d > 140)
	-- animaux de 5 a 80 studs devant le cavalier : distance mesuree depuis le CAVALIER
	local dists = {}
	for i = 1, 16 do
		dists[i] = i * 5
	end
	local plan = AnimLod.plan(dists, AnimLod.maxFull(true), 16)
	local frozen = 0
	for _, p in ipairs(plan) do
		if p.Interval == nil then
			frozen += 1
		end
	end
	check("telephone : aucun animal fige a moins de 80 studs du cavalier", frozen == 0)
	check(
		"telephone : les 6 plus proches a 60 Hz",
		plan[1].Interval == AnimLod.Rates.Full and plan[6].Interval == AnimLod.Rates.Full
	)
	check("telephone : au-dela du budget 60 Hz, 20 Hz (pas fige)", plan[7].Interval == AnimLod.Rates.Mid)
end

-- 3. Cadence par distance, ombres, gel
do
	local plan = AnimLod.plan({ 10, 85, 110, 130, 0 / 0 })
	check("10 studs : 60 Hz, ombre", plan[1].Interval == AnimLod.Rates.Full and plan[1].Shadow)
	check("85 studs : 20 Hz, ombre", plan[2].Interval == AnimLod.Rates.Mid and plan[2].Shadow)
	check("110 studs : 8 Hz, SANS ombre (au-dela de 100)", plan[3].Interval == AnimLod.Rates.Low and not plan[3].Shadow)
	check("130 studs : fige, sans ombre (au-dela de 120)", plan[4].Interval == nil and not plan[4].Shadow)
	check("distance invalide : fige", plan[5].Interval == nil)
	local hidden = AnimLod.plan({ 10, 20 }, 14, 20, { false, true })
	check(
		"hors champ : fige meme tout pres ; le suivant prend la place",
		hidden[1].Interval == nil and hidden[2].Interval == AnimLod.Rates.Full
	)
	check(
		"cadence decroissante avec la distance",
		AnimLod.Rates.Full < AnimLod.Rates.Mid and AnimLod.Rates.Mid < AnimLod.Rates.Low
	)
end

-- 4. Budget : 48 animaux proches => 20 animes au plus (fluidite C ; avant 30), les plus proches d'abord
do
	local dists = {}
	for i = 1, 48 do
		dists[i] = (49 - i) * 2 -- ordre inverse : le plus proche est le dernier
	end
	local plan = AnimLod.plan(dists, 16)
	local active, maxActiveDist, minFrozenDist = 0, 0, math.huge
	for i, p in ipairs(plan) do
		if p.Interval then
			active += 1
			maxActiveDist = math.max(maxActiveDist, dists[i])
		else
			minFrozenDist = math.min(minFrozenDist, dists[i])
		end
	end
	check("budget : 20 rigs animes sur 48", active == 20)
	check("budget : les animes sont les plus proches", maxActiveDist < minFrozenDist)
	check(
		"focus : cavalier d'abord, puis point vise, puis camera",
		AnimLod.focus("r", "f", "c") == "r"
			and AnimLod.focus(nil, "f", "c") == "f"
			and AnimLod.focus(nil, nil, "c") == "c"
	)
end

-- 5. Code client : distance depuis le cavalier, plus depuis la camera
do
	local src = fs.readFile("src/StarterPlayer/StarterPlayerScripts/AnimalAnimator.lua")
	check("AnimalAnimator : plus de NEAR, FAR = 70, 140", src:find("70, 140", 1, true) == nil)
	check(
		"AnimalAnimator : distance depuis le cavalier (HumanoidRootPart)",
		src:find("HumanoidRootPart", 1, true) ~= nil and src:find("AnimLod.focus", 1, true) ~= nil
	)
	check("AnimalAnimator : rig incomplet (streaming) recense a nouveau", src:find("rig.Count == 0", 1, true) ~= nil)
	check("AnimalAnimator : ombres coupees au loin", src:find("CastShadow", 1, true) ~= nil)
	check("AnimalAnimator : demarre HighlightBudget", src:find("HighlightBudget", 1, true) ~= nil)
end

-- 6. Budget serveur : anneau de 5 emplacements (plus 6), 8 x 5 = 40 modeles, comme le commentaire
do
	-- simulation exacte de Track:Update (allocation des emplacements) sur une longue course, avec sauts de vitesse
	local ring = Segments.ringSize(GameConfig)
	local slots, nextIndex, maxSlots, skipped = {}, 0, 0, 0
	local z = 0
	for step = 1, 4000 do
		z -= (step % 97 == 0) and 140 or 3 -- de temps en temps, un bond d'un segment presque entier
		local cur = Segments.indexAt(z, GameConfig)
		for _ = 1, Segments.needed(cur, nextIndex, GameConfig) do
			local target
			for _, s in ipairs(slots) do
				if s.Seg == nil or Segments.isStale(s.Seg, cur, GameConfig) then
					target = s
					break
				end
			end
			if not target then
				if #slots >= ring then
					skipped += 1
					break
				end
				target = {}
				table.insert(slots, target)
			end
			target.Seg = nextIndex
			nextIndex += 1
		end
		maxSlots = math.max(maxSlots, #slots)
	end
	check("anneau : jamais plus de ringSize (5) emplacements", maxSlots == ring and ring == 5)
	check("anneau : aucun segment manque", skipped == 0)
	-- fluidite (B) : MaxPerSegment 8 -> 6 (au plus 2 animaux par tranche de 60 m) : budget serveur 40 -> 30 modeles
	check("budget : MaxPerSegment x anneau = 30 (commentaire aligne)", Spawner.CONFIG.MaxPerSegment * ring == 30)
	local track = fs.readFile("src/ServerScriptService/Services/Track.lua")
	check(
		"Track : anneau = Segments.ringSize (plus + 1)",
		track:find("Segments.ringSize(GameConfig) + 1", 1, true) == nil
			and track:find("local ring = Segments.ringSize(GameConfig)", 1, true) ~= nil
	)
end

-- 7. Surbrillances : <= 31, lasso toujours, les siennes d'abord
do
	local entries = { { Lasso = true, Own = true, Dist = 5 } }
	for i = 1, 3 do
		table.insert(entries, { Own = true, Dist = 1 })
	end
	for i = 1, 40 do
		table.insert(entries, { Own = false, Dist = i * 10 })
	end
	local plan = HighlightBudget.plan(entries)
	local on, ownOn = 0, 0
	for i, e in ipairs(entries) do
		if plan[i] then
			on += 1
			if e.Own then
				ownOn += 1
			end
		end
	end
	check("surbrillances : au plus 31", on <= 31 and on == 31)
	check("surbrillances : cible du lasso toujours active", plan[1] == true)
	check("surbrillances : les siennes avant celles des autres", ownOn == 4)
	check(
		"surbrillances : les autres par distance (la plus proche gardee, la plus lointaine coupee)",
		plan[5] == true and plan[#entries] == false
	)
	-- sans lasso, une place reste libre pour lui
	local noLasso = {}
	for i = 1, 40 do
		table.insert(noLasso, { Own = false, Dist = i })
	end
	local p2 = HighlightBudget.plan(noLasso)
	local n2 = 0
	for i = 1, 40 do
		n2 += p2[i] and 1 or 0
	end
	check("surbrillances : une place reservee au lasso (30 autres au plus)", n2 == 30)
end

print(string.format("animlod : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
