-- Panneaux et piquets en modèles Blender : repli procédural, localisation, budget de pièces. Rien n'est testé dans Studio.
local fs = require("@lune/fs")
local H = require("./lib/harness")
local TrackKit = require("../src/ReplicatedStorage/Shared/TrackKit")
local SignPlan = require("../src/ServerScriptService/Tracks/SignPlan")
local SignText = require("../src/ReplicatedStorage/Shared/SignText")
local Locale = require("../src/ReplicatedStorage/Config/Locale")
local LocaleWorld = require("../src/ReplicatedStorage/Config/LocaleWorld")
local DecorAssets = require("../src/ReplicatedStorage/Config/DecorAssets")
local DecorModels = require("../src/ReplicatedStorage/Config/DecorModels")
local Registry = require("../tools/lib/track_registry")
Locale.merge(LocaleWorld)

local ROOT = if fs.isDir("src") then "src" else "jeu-ski/src"

H.test("chaque difficulté balisée a son modèle de panneau, présent dans les assets et le catalogue", function()
	local names = {}
	for _, m in ipairs(DecorModels.Models) do
		names[m.name] = true
	end
	for diff, model in pairs(SignPlan.TRAIL_MODEL) do
		H.ok(DecorAssets[model] ~= nil, diff .. " : id absent de DecorAssets")
		H.ok(names[model], diff .. " : absent de DecorModels")
	end
	H.ok(DecorAssets[SignPlan.POLE_MODEL] ~= nil and names[SignPlan.POLE_MODEL], "Pole_Marker")
	H.eq(SignPlan.trailModel("snowpark"), nil, "snowpark : repli procédural")
end)

H.test("toutes les clés de panneaux existent dans les 6 langues", function()
	for _, t in ipairs(Registry.all()) do
		if not t.devOnly then
			local prep = TrackKit.prepare(t, 4)
			for _, s in ipairs(SignPlan.forTrack(prep, TrackKit)) do
				local entry = Locale.Strings[s.labelKey]
				H.ok(entry ~= nil, t.id .. " : clé " .. tostring(s.labelKey))
				if entry then
					for _, l in ipairs(Locale.Languages) do
						H.ok(type(entry[l]) == "string" and entry[l] ~= "", s.labelKey .. " " .. l)
					end
				end
			end
		end
	end
end)

H.test("SignText : traduction, préfixe, repli sur le texte serveur", function()
	H.eq(SignText.resolve(Locale, "sign.finish", "en", "Arrivée", nil), "Finish")
	H.eq(SignText.resolve(Locale, "difficulty.green", "de", "x", nil), "Grün")
	H.eq(SignText.resolve(Locale, "track.verte_prairie.name", "en", "x", "● "), "● The Prairie")
	H.eq(SignText.resolve(Locale, "cle.inconnue", "en", "Texte", nil), "Texte")
	H.eq(SignText.resolve(Locale, nil, "en", "Texte", nil), "Texte")
	H.eq(SignText.resolve(Locale, "sign.finish", nil, "Arrivée", nil), "Arrivée")
end)

H.test("budget : piquets de limite locaux, ≤ 250 pièces vivantes (PC) / 120 (mobile), plan complet", function()
	local PoleKit = require("../src/ReplicatedStorage/Shared/PoleKit")
	local WorldLife = require("../src/ReplicatedStorage/Config/WorldLife")
	local info, signs = {}, 0
	for _, t in ipairs(Registry.all()) do
		if not t.devOnly then
			local p = TrackKit.prepare(t, 4)
			table.insert(info, {
				id = t.id,
				first = p.samples[1].s,
				total = p.samples[#p.samples].s,
				playableHalfWidth = t.bounds.playableHalfWidth,
				pisteHalfWidth = t.bounds.pisteHalfWidth,
				difficulty = t.difficulty,
				unmarked = t.unmarked == true,
			})
			signs += #SignPlan.forTrack(p, TrackKit)
		end
	end
	local all = PoleKit.plan(info, { spacing = WorldLife.Poles.spacing, edgeSpacing = WorldLife.Poles.edgeSpacing })
	local items, edges = {}, {}
	for _, it in ipairs(all) do
		table.insert(if it.kind == "limit" then items else edges, it)
	end
	print(("  piquets de limite planifiés : %d ; de bord : %d ; panneaux : %d"):format(#items, #edges, signs))
	H.ok(#edges > 1000, "bords : " .. #edges)
	H.ok(#items > 500 and #items < 800, "plan : " .. #items)
	H.ok(signs <= 400, "panneaux : " .. signs)
	-- sélection : jamais plus de maxParts pièces, même avec tous les piquets à portée
	local cands = {}
	for i, it in ipairs(items) do
		table.insert(cands, { id = it.id, dist = i })
	end
	for _, case in ipairs({ { WorldLife.Poles.maxParts.pc, 5 }, { WorldLife.Poles.maxParts.mobile, 5 }, { WorldLife.Poles.maxParts.pc, 1 } }) do
		local max = PoleKit.maxPoles(case[1], case[2])
		local sel = PoleKit.select(cands, max, 1e9, {})
		local n = 0
		for _ in pairs(sel) do
			n += 1
		end
		H.ok(n * case[2] <= case[1], ("pièces %d > plafond %d"):format(n * case[2], case[1]))
		H.eq(n, max)
	end
	local ec = {}
	for i, it in ipairs(edges) do
		table.insert(ec, { id = it.id, dist = i })
	end
	for _, cap in ipairs({ WorldLife.Poles.edgeMaxParts.pc, WorldLife.Poles.edgeMaxParts.mobile }) do
		local n = 0
		for _ in pairs(PoleKit.select(ec, PoleKit.maxPoles(cap, 1), 1e9, {})) do
			n += 1
		end
		H.ok(n <= cap, "bords vivants " .. n)
	end
	H.ok(WorldLife.Poles.edgeMaxParts.pc + WorldLife.Poles.maxParts.pc <= 470 and WorldLife.Poles.edgeMaxParts.mobile + WorldLife.Poles.maxParts.mobile <= 230, "total pièces de piquets")
	H.ok(WorldLife.Poles.maxParts.pc <= 250 and WorldLife.Poles.maxParts.mobile <= 120, "plafonds")
	local far = PoleKit.select({ { id = "x", dist = 5000 } }, 50, 420, {})
	H.ok(far.x == nil, "détruit au loin")
end)

H.test("câblage : swap sans doublon, texte double face, localisation client", function()
	local swap = fs.readFile(ROOT .. "/ServerScriptService/Tracks/DecorSwap.luau")
	local sb = fs.readFile(ROOT .. "/ServerScriptService/Tracks/SignBuilder.luau")
	local tb = fs.readFile(ROOT .. "/ServerScriptService/Tracks/TrackBuilder.luau")
	H.ok(swap:find('"SwapDestroy"', 1, true) and swap:find("placeholder:Destroy()", 1, true), "repère supprimé après swap")
	H.ok(sb:find("makeTrail", 1, true) and sb:find("Enum.NormalId.Back", 1, true), "plaque de texte double face")
	H.ok(sb:find('AddTag(model, "LocalizedSign")', 1, true), "panneaux taggés LocalizedSign")
	H.ok(not tb:find("Pole_Marker", 1, true) and not tb:find("LimitL", 1, true) and not tb:find("PisteEdgeL", 1, true), "plus de piquets de limite ni de bord côté serveur")
	H.ok(fs.isFile(ROOT .. "/StarterPlayer/StarterPlayerScripts/World/PoleClient.client.luau"), "PoleClient")
	local pc = fs.readFile(ROOT .. "/StarterPlayer/StarterPlayerScripts/World/PoleClient.client.luau")
	H.ok(pc:find(":Destroy()", 1, true) and pc:find("PoleKit.select", 1, true) and not pc:find("FireServer", 1, true), "détruits au loin, local")
	H.ok(fs.isFile(ROOT .. "/StarterPlayer/StarterPlayerScripts/World/SignLocalizer.client.luau"), "SignLocalizer")
end)

H.finish("world_signs")
