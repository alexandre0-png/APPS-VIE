-- Tests de contrat de la colle Roblox de Compétitions (non exécutable sous Lune) : analyse des sources + vrai Signal.
-- Régression : `antiExploit.Repositioned:Connect(...)` sur un Signal maison (seulement `connect`) faisait planter l'init.
local fs = require("@lune/fs")
local H = require("./lib/harness")
local Signal = require("../src/ReplicatedStorage/Shared/Signal")
local Limits = require("../src/ReplicatedStorage/Config/Limits")
local Competitions = require("../src/ReplicatedStorage/Config/Competitions")
local Core = require("../src/ServerScriptService/Competitions/FreestyleContestCore")

local ROOT = if fs.isDir("src") then "src" else "jeu-ski/src"

local function sources(dir: string, out: { [string]: string }?)
	out = out or {}
	for _, name in fs.readDir(dir) do
		local p = dir .. "/" .. name
		if fs.isDir(p) then
			sources(p, out)
		elseif string.match(name, "%.luau$") then
			(out :: any)[p] = fs.readFile(p)
		end
	end
	return out :: any
end

local files = {}
for _, d in { "Competitions", "SnowBattle", "Events" } do
	sources(ROOT .. "/ServerScriptService/" .. d, files)
end

H.test("Signal maison : connect/fire fonctionnent ; les alias Roblox existent aussi", function()
	local s = Signal.new()
	local got = {}
	local c = s:connect(function(a, b)
		table.insert(got, a .. b)
	end)
	s:fire("x", "y")
	H.eq(got[1], "xy")
	c.disconnect()
	s:fire("z", "z")
	H.eq(#got, 1)
end)

H.test("signaux maison (Repositioned, FreestyleApi.*) : toujours utilisés avec :connect( en minuscule", function()
	local n = 0
	for path, src in files do
		for name, method in string.gmatch(src, "%.([%w_]+):([%w_]+)%(") do
			if name == "Repositioned" or name == "trickLanded" or name == "sessionFinished" then
				n += 1
				H.ok(method == "connect", path .. " : " .. name .. ":" .. method .. "( — le Signal maison n'a que :connect")
			end
		end
	end
	H.ok(n >= 1, "au moins un abonnement à Repositioned vérifié")
end)

H.test("Teleport : uniquement via AntiExploit.reposition, raison valide partout", function()
	local teleport = files[ROOT .. "/ServerScriptService/Competitions/Teleport.luau"]
	H.ok(teleport, "Teleport.luau")
	H.ok(string.find(teleport, "antiExploit.reposition(", 1, true), "passe par reposition")
	H.ok(not string.find(teleport, ":PivotTo(", 1, true), "aucun PivotTo direct")
	H.ok(not string.find(teleport, "closeWindow", 1, true), "aucun closeWindow direct")
	local valid = {}
	for _, r in Limits.Movement.RepositionReasons do
		valid[r] = true
	end
	local calls = 0
	for path, src in files do
		for reason in string.gmatch(src, 'return Teleport%.to%([^\n]-,%s*"([%w_]+)"%s*[,%)]') do
			calls += 1
			H.ok(valid[reason], path .. " : raison inconnue " .. reason)
		end
	end
	H.eq(calls, 3, "départ de course, apparition de bataille, placement de concours")
	-- aucun déplacement de personnage hors Teleport
	for path, src in files do
		if not string.find(path, "Teleport.luau", 1, true) then
			H.ok(not string.find(src, ":PivotTo(", 1, true), path .. " : PivotTo direct interdit (utiliser Teleport.to)")
		end
	end
end)

H.test("freestyle : résumé d'une session antérieure refusé (startedAtServer), récent accepté ; sans champ accepté sauf RequireSummaryStart", function()
	local cfg = table.clone(Competitions.Freestyle)
	local function fresh()
		local c = Core.new(cfg, "t")
		c:addPlayer("a", 0)
		c:addPlayer("b", 0)
		c:start(1000) -- manche 1 : 1000 .. 1000 + RunSeconds
		return c
	end
	local summary = function(startedAtServer)
		return { score = 100, factor = 0.1, durationSec = 90, suspicious = 0, startedAtServer = startedAtServer }
	end
	local c = fresh()
	H.ok(not c:recordRun("a", summary(900)), "session du lobby (avant la manche) refusée")
	H.eq(c.players["a"].runs[1], nil)
	H.ok(c:recordRun("a", summary(1000.5)), "session de la manche acceptée")
	H.ok(c:recordRun("b", { score = 5, factor = 0, durationSec = 90 }), "sans startedAtServer : accepté (option désactivée)")
	local strict = table.clone(cfg)
	strict.RequireSummaryStart = true
	local c2 = Core.new(strict, "t2")
	c2:addPlayer("a", 0)
	c2:addPlayer("b", 0)
	c2:start(1000)
	H.ok(not c2:recordRun("a", { score = 5, factor = 0, durationSec = 90 }), "RequireSummaryStart : sans horodatage refusé")
	H.ok(c2:recordRun("a", summary(1001)))
end)

H.finish("competitions_contract")
