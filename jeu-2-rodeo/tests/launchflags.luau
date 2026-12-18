-- Tests Lune : coherence des drapeaux Launch. Un nom passe a Launch.on(...) qui n'existe pas dans Launch.Flags reste
-- silencieusement eteint (faute de frappe) ; un drapeau jamais lu est du code mort. Les deux font echouer ce test.
local fs = require("@lune/fs")
local process = require("@lune/process")
local Launch = require("../src/ReplicatedStorage/WildRush/Launch")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local used: { [string]: number } = {}
local sources: { string } = {}
local function scan(dir: string)
	for _, name in ipairs(fs.readDir(dir)) do
		local path = dir .. "/" .. name
		if fs.isDir(path) then
			scan(path)
		elseif name:match("%.lua$") and name ~= "Launch.lua" then
			local text = fs.readFile(path)
			table.insert(sources, text)
			for flag in text:gmatch('Launch%.on%("([%w_]+)"%)') do
				used[flag] = (used[flag] or 0) + 1
			end
		end
	end
end
scan("src")

local total = 0
for flag, n in pairs(used) do
	total += n
	check('Launch.on("' .. flag .. '") : le drapeau existe dans Launch.Flags', Launch.Flags[flag] ~= nil)
end
check("au moins un appel Launch.on trouve dans src/ (" .. total .. ")", total > 0)
-- lecture directe Launch.on("X"), ou indirecte par table de noms (ex. hubState.raceFlags = { Anger = "ANGER_BAR" })
local function mentioned(flag: string): boolean
	for _, text in ipairs(sources) do
		if text:find('"' .. flag .. '"', 1, true) then
			return true
		end
	end
	return false
end
for flag in pairs(Launch.Flags) do
	check("Launch.Flags." .. flag .. " : lu au moins une fois par le code", (used[flag] or 0) > 0 or mentioned(flag))
end
-- table raceFlags du client : chaque valeur doit etre un drapeau existant
for _, text in ipairs(sources) do
	local block = text:match("raceFlags%s*=%s*(%b{})")
	for flag in (block or ""):gmatch('"([%w_]+)"') do
		check('raceFlags : "' .. flag .. '" existe dans Launch.Flags', Launch.Flags[flag] ~= nil)
	end
end
check("Launch.on d'un nom inconnu vaut false", Launch.on("N_EXISTE_PAS") == false)

-- Audit G11 : nom non inverse (TARGET_BANNER = true affiche le bandeau) ; l'ancien nom ne doit plus exister nulle part
check("drapeau TARGET_BANNER present", Launch.Flags.TARGET_BANNER ~= nil)
check("ancien nom NO_TARGET_BANNER retire de Launch.Flags", Launch.Flags.NO_TARGET_BANNER == nil)
do
	local found = false
	for _, text in ipairs(sources) do
		if text:find("NO_TARGET_BANNER", 1, true) then
			found = true
		end
	end
	check("ancien nom NO_TARGET_BANNER absent de src/", not found)
end

-- Audit G4 : le bouton pause n'ouvre que le menu Roblox (aucun gel serveur) : masque en sortie, jamais rendu visible en dur
do
	local client = fs.readFile("src/StarterPlayer/StarterPlayerScripts/WildRushClient.client.lua")
	local server = fs.readFile("src/ServerScriptService/WildRushServer.server.lua")
	local serverPause = server:find('createRemote%("Pause"') ~= nil
	check(
		"PAUSE_BUTTON = false tant que le serveur n'a pas de remote Pause",
		serverPause or Launch.Flags.PAUSE_BUTTON == false
	)
	check(
		"client : le bouton pause n'est jamais rendu visible en dur",
		client:find("pauseButton%.Visible%s*=%s*true") == nil
	)
	check("client : le bouton pause suit le drapeau PAUSE_BUTTON", client:find('Pause%s*=%s*"PAUSE_BUTTON"') ~= nil)
end

print(string.format("launchflags : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
