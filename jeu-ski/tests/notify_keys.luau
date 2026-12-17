-- Tests Notify : chaque message système émis par le serveur a sa clé de texte (6 langues), et le client affiche un
-- message générique de repli pour une clé inconnue (aucune erreur silencieuse).
local fs = require("@lune/fs")
local H = require("./lib/harness")
local Locale = require("../src/ReplicatedStorage/Config/Locale")
Locale.merge(require("../src/ReplicatedStorage/Config/LocaleUI"))
Locale.merge(require("../src/ReplicatedStorage/Config/LocaleWorld"))

local SRC = "src/"

local function walk(dir, out)
	for _, name in fs.readDir(dir) do
		local p = dir .. "/" .. name
		if fs.isDir(p) then
			walk(p, out)
		elseif string.match(name, "%.luau$") then
			table.insert(out, { path = p, src = fs.readFile(p) })
		end
	end
	return out
end
local files = walk(SRC .. "ServerScriptService", {})

-- Codes d'un tableau `Errors = { ... }` (lecture statique : les contrôleurs ont des dépendances Roblox).
local function errorCodes(rel: string): { string }
	local src = fs.readFile(SRC .. rel)
	local block = string.match(src, "Errors = (%b{})")
	assert(block, "Errors introuvable dans " .. rel)
	local codes = {}
	for code in string.gmatch(block, '"([%w_]+)"') do
		table.insert(codes, code)
	end
	return codes
end

-- Préfixe émis -> sources des codes possibles et session propriétaire du texte manquant.
local PREFIXES = {
	["race.error."] = { owner = "Compétitions", errors = { "ServerScriptService/Competitions/RaceController.luau" } },
	["freestyle.error."] = { owner = "Compétitions", errors = { "ServerScriptService/Competitions/FreestyleController.luau" } },
	["battle.error."] = { owner = "Compétitions", errors = { "ServerScriptService/SnowBattle/BattleController.luau" } },
	["shop.err."] = { owner = "Boutique", errors = { "ServerScriptService/Boutique/ShopCore.luau" }, extra = { "already_have", "not_on_sale", "unknown_item" } },
}

H.test("tous les émetteurs de Notify sont recensés (préfixe connu ou clé littérale existante)", function()
	local unknown = {}
	for _, f in files do
		for arg in string.gmatch(f.src, "Names%.Notify,%s*[%w_]+,%s*([^\n]+)") do
			local prefix = string.match(arg, '^"([%w_%.]+%.)"%s*%.%.')
			local literal = string.match(arg, '^"([%w_%.]+)"%s*%)')
			if prefix then
				if not PREFIXES[prefix] then
					table.insert(unknown, f.path .. " : préfixe " .. prefix)
				end
			elseif literal then
				if not Locale.Strings[literal] then
					table.insert(unknown, f.path .. " : clé " .. literal)
				end
			elseif string.find(f.path, "Lifts/LiftService.server.luau", 1, true) and string.match(arg, "^key%)") then
				-- relais sendNotify : les clés viennent de END_TOAST, toutes contrôlées dans 6 langues par tests/lift_ux.luau
			else
				table.insert(unknown, f.path .. " : argument non analysable " .. arg)
			end
		end
	end
	H.eq(#unknown, 0, table.concat(unknown, " ; "))
end)

for prefix, spec in PREFIXES do
	H.test("Notify " .. prefix .. "* : chaque code d'erreur émis a sa clé dans les 6 langues (texte : " .. spec.owner .. ")", function()
		local missing = {}
		local codes = {}
		for _, rel in spec.errors do
			for _, c in errorCodes(rel) do
				table.insert(codes, c)
			end
		end
		for _, c in spec.extra or {} do
			table.insert(codes, c)
		end
		for _, code in codes do
			local entry = Locale.Strings[prefix .. code]
			if not entry then
				table.insert(missing, prefix .. code)
			else
				for _, lang in Locale.Languages do
					if type(entry[lang]) ~= "string" or entry[lang] == "" then
						table.insert(missing, prefix .. code .. " [" .. lang .. "]")
					end
				end
			end
		end
		assert(#missing == 0, "clés manquantes : " .. table.concat(missing, ", "))
	end)
end

H.test("repli : clé notify.generic présente dans les 6 langues, utilisée par le client pour une clé inconnue", function()
	local entry = Locale.Strings["notify.generic"]
	H.ok(entry, "notify.generic")
	for _, lang in Locale.Languages do
		H.ok(type(entry[lang]) == "string" and entry[lang] ~= "", lang)
	end
	local ui = fs.readFile(SRC .. "StarterPlayer/StarterPlayerScripts/UIController/init.luau")
	H.ok(string.find(ui, '"notify.generic"', 1, true), "UIController utilise notify.generic")
end)

H.finish("notify_keys")
