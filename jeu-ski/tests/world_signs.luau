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

H.test("budget : piquets Pole_Marker ≤ 3 500 pièces sur les pistes ouvertes, filets et panneaux bornés", function()
	local poles, signs = 0, 0
	for _, t in ipairs(Registry.all()) do
		if not t.devOnly then
			local p = TrackKit.prepare(t, 4)
			local total, first = p.samples[#p.samples].s, p.samples[1].s
			local s = first + 6
			while s < total - 6 do
				poles += 2
				s += SignPlan.LIMIT_POLE_SPACING
			end
			signs += #SignPlan.forTrack(p, TrackKit)
		end
	end
	print(("  piquets modèle : %d (× 5 pièces = %d) ; panneaux : %d"):format(poles, poles * 5, signs))
	H.ok(poles * 5 <= 3500, "pièces de piquets : " .. poles * 5)
	H.ok(signs <= 400, "panneaux : " .. signs)
end)

H.test("câblage : swap sans doublon, texte double face, localisation client", function()
	local swap = fs.readFile(ROOT .. "/ServerScriptService/Tracks/DecorSwap.luau")
	local sb = fs.readFile(ROOT .. "/ServerScriptService/Tracks/SignBuilder.luau")
	local tb = fs.readFile(ROOT .. "/ServerScriptService/Tracks/TrackBuilder.luau")
	H.ok(swap:find('"SwapDestroy"', 1, true) and swap:find("placeholder:Destroy()", 1, true), "repère supprimé après swap")
	H.ok(sb:find("makeTrail", 1, true) and sb:find("Enum.NormalId.Back", 1, true), "plaque de texte double face")
	H.ok(sb:find('AddTag(model, "LocalizedSign")', 1, true), "panneaux taggés LocalizedSign")
	H.ok(tb:find("SignPlan.POLE_MODEL", 1, true) and tb:find('"SwapDestroy"', 1, true), "piquets de limite en modèle")
	H.ok(fs.isFile(ROOT .. "/StarterPlayer/StarterPlayerScripts/World/SignLocalizer.client.luau"), "SignLocalizer")
end)

H.finish("world_signs")
