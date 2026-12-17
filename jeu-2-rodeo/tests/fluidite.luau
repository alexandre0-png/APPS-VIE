--!nocheck
-- Tests Lune du lot FLUIDITE (retours v114 : « rends le jeu plus fluide », « trop d'especes a cote », « enleve les
-- troupeaux noirs pas domptables »). Logique PURE et lecture des sources ; rien n'est verifie dans Studio.
--   A. aucun animal non domptable en course (faune d'ambiance, vautour perche) ; repli procedural jamais noir.
local fs = require("@lune/fs")
local process = require("@lune/process")
local Variants = require("../src/ReplicatedStorage/WildRush/Variants")
local Scenery = require("../src/ReplicatedStorage/WildRush/Scenery")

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

print(string.format("fluidite : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
