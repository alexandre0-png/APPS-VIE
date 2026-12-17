-- Tests Lune : nombre de variables locales RACINE du script client (Roblox refuse un script au-dela de 200 registres locaux
-- au meme niveau ; luau.compile de Lune n'applique pas cette limite, d'ou ce comptage textuel). Objectif <= 150, echec > 170.
-- Compte : « local function x » = 1, « local a, b = ... » = 2 (seulement les lignes qui commencent par « local » en colonne 0).
local fs = require("@lune/fs")
local process = require("@lune/process")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local function countRootLocals(source: string): number
	local n = 0
	for line in (source .. "\n"):gmatch("([^\n]*)\n") do
		if line:match("^local%s+function%s+[%w_]+") then
			n += 1
		else
			local decl = line:match("^local%s+(.-)%s*=") or line:match("^local%s+(.+)$")
			if decl then
				for _ in decl:gmatch("[^,]+") do
					n += 1
				end
			end
		end
	end
	return n
end

-- le compteur lui-meme
check("compteur : local simple", countRootLocals("local a = 1") == 1)
check("compteur : plusieurs noms", countRootLocals("local a, b, c = 1, 2, 3") == 3)
check("compteur : fonction", countRootLocals("local function f()\nend") == 1)
check("compteur : declaration sans valeur", countRootLocals("local x") == 1)
check("compteur : locales imbriquees ignorees", countRootLocals("do\n\tlocal y = 2\nend") == 0)

local dir = "src/StarterPlayer/StarterPlayerScripts/"
local client = countRootLocals(fs.readFile(dir .. "WildRushClient.client.lua"))
print("  WildRushClient : " .. client .. " locales racine")
check("client : <= 170 locales racine (limite Roblox 200, marge de securite)", client <= 170)
check("client : objectif de sortie <= 150 locales racine", client <= 150)
for _, name in ipairs(fs.readDir(dir)) do
	if name:match("%.lua$") and name ~= "WildRushClient.client.lua" then
		local n = countRootLocals(fs.readFile(dir .. name))
		check(name .. " : <= 170 locales racine (" .. n .. ")", n <= 170)
	end
end

-- Ecran de chargement (ReplicatedFirst, ajoute 2026-12-17) : meme limite, et il doit rester MINCE (logique dans
-- LoadingPlan) : objectif <= 40 locales racine.
local loading = countRootLocals(fs.readFile("src/ReplicatedFirst/Loading.client.lua"))
print("  Loading (ReplicatedFirst) : " .. loading .. " locales racine")
check("Loading : script mince (<= 40 locales racine)", loading <= 40)

-- Serveur (audit G : 158 locales racine) : meme limite Roblox de 200 registres ; echec au-dela de 180.
local server = countRootLocals(fs.readFile("src/ServerScriptService/WildRushServer.server.lua"))
print("  WildRushServer : " .. server .. " locales racine")
check("serveur : <= 180 locales racine (limite Roblox 200, marge de securite)", server <= 180)

print(string.format("clientlocals : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
