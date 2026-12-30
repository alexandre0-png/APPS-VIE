-- Premier cran de la baisse automatique : peu d'arbres en moins, triangles nettement en baisse ; qualités 1 et 2 pas plus lourdes qu'avant ce palier.
-- Forêt réelle autour de six positions (tools/lib/forest_bench.luau) : tout est calculé, aucune image par seconde n'est mesurée.
local H = require("./lib/harness")
local Bench = require("../tools/lib/forest_bench")
local PerfKit = require("../src/ReplicatedStorage/Shared/PerfKit")
local PerfBudget = require("../src/ReplicatedStorage/Config/PerfBudget")
local Forest = require("../src/ReplicatedStorage/Config/Forest")
local F = require("../src/ReplicatedStorage/Config/WorldLife").Forest

local lists = {}
for i, s in Bench.spots do
	lists[i] = Bench.itemsAround(s[2], s[3], F.radius.pc)
end
local function total(q: number, soft: boolean?, mobile: boolean?): (number, number, { number })
	local caps = PerfKit.forestCaps(PerfBudget, q, mobile == true, F, soft)
	local trees, tris, per = 0, 0, {}
	for i, list in lists do
		local _, t, _, n = Bench.fill(list, caps, PerfKit.forestLodCfg(caps, Forest), caps.density)
		trees += n
		tris += t
		per[i] = n
	end
	return trees, tris, per
end

H.test("premier cran : 35 % d'arbres en moins au plus, au moins 25 % de triangles en moins, jamais plus lourd que la qualité d'origine", function()
	for _, mobile in { false, true } do
		for q = 2, 4 do
			local n0, t0 = total(q, false, mobile)
			local n1, t1 = total(q, true, mobile)
			local lost, saved = 1 - n1 / n0, 1 - t1 / t0
			print(
				("  %s q%d allégé : arbres %d -> %d (-%.0f %%), triangles %dk -> %dk (-%.0f %%)"):format(
					if mobile then "mobile" else "PC",
					q,
					n0,
					n1,
					lost * 100,
					t0 // 1000,
					t1 // 1000,
					saved * 100
				)
			)
			H.ok(lost <= 0.35, "arbres q" .. q)
			-- mobile en qualité 3 : déjà borné par les plafonds mobiles (la qualité mobile par défaut est 2)
			H.ok(saved >= (if mobile and q > 2 then 0.15 else 0.25), "triangles q" .. q)
		end
	end
end)

H.test("sans le palier, la qualité 3 perdait plus de 60 % de ses arbres d'un coup ; les plafonds des qualités 1 et 2 n'ont pas grossi", function()
	local n3 = total(3)
	local n2, t2 = total(2)
	local _, t1 = total(1)
	H.ok(1 - n2 / n3 > 0.6, "le saut 3 -> 2 justifie le palier")
	local _, soft3 = total(3, true)
	H.ok(t2 < soft3 and t1 < t2, "chaque cran suivant allège encore")
	-- valeurs d'avant le palier (2026-12-29)
	local old = { { 320, 250, 120000, 12, 45, 90, 0.4 }, { 450, 450, 220000, 24, 60, 110, 0.5 } }
	for q, o in old do
		local c = PerfBudget.Forest[q]
		local now = { c.radius, c.maxItems, c.maxTris, c.maxLod0, c.lod1, c.lod2, c.density }
		for i, v in o do
			H.ok(now[i] <= v, "q" .. q .. " champ " .. i)
		end
		H.eq(c.shadowDist, 0)
	end
end)

H.test("palier : bornes des LOD et des ombres, plus léger que la qualité dont il part, absent de la qualité 1", function()
	H.eq(PerfBudget.ForestSoft[1], nil)
	H.eq(PerfKit.forestCaps(PerfBudget, 1, false, F, true).radius, PerfBudget.Forest[1].radius)
	for q, s in PerfBudget.ForestSoft do
		local c = PerfBudget.Forest[q]
		H.ok(s.lod1 < c.lod1 and s.lod2 < c.lod2 and s.lod1 < s.lod2 and s.maxLod0 < c.maxLod0 and s.maxTris < c.maxTris and s.maxItems <= c.maxItems, "q" .. q)
		H.eq(s.density, c.density, "les arbres ne sont pas éclaircis")
		H.eq(s.shadowDist, 0)
	end
end)

H.test("sous-bois éclairci à part ; sans `under`, même tri qu'avant", function()
	H.ok(PerfKit.keepItem({ density = 1, under = 0.4 }, "Tree_Fir_A", 0.9))
	H.ok(not PerfKit.keepItem({ density = 1, under = 0.4 }, "Rocher_C", 0.9))
	H.ok(PerfKit.keepItem({ density = 1, under = 0.4 }, "Rocher_C", 0.3))
	H.ok(PerfKit.keepItem({ density = 1 }, "Rocher_C", 1))
	H.ok(not PerfKit.keepItem({ density = 0.5 }, "Tree_Fir_A", 0.5) and PerfKit.keepItem({ density = 0.5 }, "Souche", 0.49))
end)

H.test("échelle : le réglage 1 n'a pas de palier, la remontée repasse par lui", function()
	local function drive(state, seconds: number, fps: number): string
		local log = {}
		for _ = 1, seconds * fps do
			local ev, _, decor = PerfKit.autoFrame(state, 1 / fps, false)
			if ev then
				table.insert(log, decor .. (if state.soft then "a" else ""))
			end
		end
		return table.concat(log, " ")
	end
	local one = PerfKit.newAuto(PerfBudget.Auto, 1)
	H.eq(drive(one, 120, 12), "")
	H.ok(not one.soft)
	local three = PerfKit.newAuto(PerfBudget.Auto, 3)
	H.eq(drive(three, 26, 15), "3a 2")
	H.eq(drive(three, 260, 60), "3a 3")
	-- 60 fps une fois allégé : la forêt complète est retentée après le blocage, jamais d'autre cran
	local again = PerfKit.newAuto(PerfBudget.Auto, 3)
	H.eq(drive(again, 15.6, 15), "3a")
	H.eq(drive(again, 80, 60), "3")
end)

H.test("appareil très lent réglé sur 1 ou 2 : décor 1 et qualité 1 d'un seul coup ; réglages 3 et 4 : mêmes crans qu'avant", function()
	local A = PerfBudget.Auto
	H.ok(A.direct.maxBase == 2 and A.direct.medianFps == 16)
	local function drive(state, seconds: number, fps: number): string
		local log = {}
		for _ = 1, seconds * fps do
			local ev, cap, decor = PerfKit.autoFrame(state, 1 / fps, false)
			if ev then
				table.insert(log, ev .. cap .. decor .. (if state.soft then "a" else ""))
			end
		end
		return table.concat(log, " ")
	end
	local two = PerfKit.newAuto(A, 2)
	H.eq(drive(two, 16, 12), "down11", "un seul cran, 1 s après la mise en route")
	H.eq(drive(two, 60, 12), "", "plus rien à baisser")
	H.eq(two.changes, 1)
	-- la fenêtre de 10 s est exigée en entier : pas de décision avant la fin des 15 s de mise en route
	H.eq(drive(PerfKit.newAuto(A, 2), 14, 12), "")
	-- lent mais pas très lent (18 i/s) : les crans un par un
	H.eq(drive(PerfKit.newAuto(A, 2), 16, 18), "down22a")
	-- médiane correcte avec des à-coups (p10 bas) : pas de saut direct
	local jerky = PerfKit.newAuto(A, 2)
	local first = nil
	for i = 1, 4000 do
		local ev, cap, decor = PerfKit.autoFrame(jerky, if (i // 30) % 4 == 0 then 1 / 10 else 1 / 40, false)
		if ev and not first then
			first = ev .. cap .. decor
		end
	end
	H.eq(first, "down22")
	for base = 3, 4 do
		H.eq(drive(PerfKit.newAuto(A, base), 16, 8), "down" .. base .. base .. "a", "réglage " .. base .. " : premier cran inchangé")
	end
	-- remontée cran par cran depuis le plancher, et blocage doublé si elle échoue (pas d'oscillation)
	H.eq(drive(two, 200, 60), "up21 up22a up22")
	-- chute en pleine partie : la fenêtre contient encore de bonnes images, un cran d'abord, le reste d'un coup 10 s plus tard
	H.eq(drive(two, 24, 12), "down22a down11")
	H.eq(two.hold, A.holdStartSec * 2)
	-- le joueur vient de choisir : 60 s sans baisse
	local chosen = PerfKit.newAuto(A, 3)
	PerfKit.autoSetBase(chosen, 2)
	H.eq(drive(chosen, 58, 10), "")
	H.eq(drive(chosen, 4, 10), "down11")
end)

H.finish("perf_palier")
