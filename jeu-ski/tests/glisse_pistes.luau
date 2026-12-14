-- Conventions de piste Montagne <-> Glisse : noms (tags, attributs, valeurs de Kind) identiques à ceux de
-- TrackBuilder, et portes réelles de piste_test franchies dans l'ordre par un skieur qui suit l'axe.
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local V, CFrame = roblox.Vector3, roblox.CFrame
local Config = require("../src/ReplicatedStorage/Modules/Glisse/GlisseConfig")
local Chrono = require("../src/ReplicatedStorage/Modules/Glisse/GlisseChrono")
local TrackKit = require("../src/ReplicatedStorage/Shared/TrackKit")
local PisteTest = require("../src/ReplicatedStorage/Config/Tracks/PisteTest")

local passed, failed = 0, 0
local function check(name: string, cond: boolean, detail: any?)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name .. (if detail ~= nil then " -> " .. tostring(detail) else ""))
	end
end

local tc = Config.tracks
local builder = fs.readFile("src/ServerScriptService/Tracks/TrackBuilder.luau")

-- 1. Noms identiques à TrackBuilder (source de vérité Montagne)
check("tag des portes = TrackBuilder", builder:find('AddTag%(part, "' .. tc.gateTag .. '"%)') ~= nil, tc.gateTag)
check("tag de départ = TrackBuilder", builder:find('AddTag%(sp, "' .. tc.spawnTag .. '"%)') ~= nil, tc.spawnTag)
check("attribut TrackId = TrackBuilder", builder:find('SetAttribute%("' .. tc.trackIdAttr .. '"') ~= nil)
for internal, value in tc.gateKinds do
	check("Kind « " .. value .. " » (" .. internal .. ") posé par TrackBuilder", builder:find(tc.kindAttr .. ' = "' .. value .. '"') ~= nil)
end
check("dossier Workspace.Tracks déclaré dans le projet", fs.readFile("default.project.json"):find('"' .. tc.folder .. '"') ~= nil)

-- 2. Traduction des types
check("Kind start -> start", Chrono.kindFromTrackGate(Config, "start") == "start")
check("Kind checkpoint -> split", Chrono.kindFromTrackGate(Config, "checkpoint") == "split")
check("Kind finish -> finish", Chrono.kindFromTrackGate(Config, "finish") == "finish")
check("Kind inconnu / nil -> nil", Chrono.kindFromTrackGate(Config, "bump") == nil and Chrono.kindFromTrackGate(Config, nil) == nil)
check("piste d'essai : noms -> types", Chrono.kindFromDevName(Config, tc.devGateNames.start) == "start" and Chrono.kindFromDevName(Config, "Barriere") == nil)

-- 3. Portes réelles de piste_test construites comme TrackBuilder, franchies le long de l'axe
local prep = TrackKit.prepare(PisteTest)
local gates = {}
local function gate(kind, s, halfWidth)
	local p = TrackKit.pointAt(prep, s)
	local cf = CFrame.lookAt(V.new(p.x, p.y + 4, p.z), V.new(p.x + p.tx, p.y + 4, p.z + p.tz))
	table.insert(gates, Chrono.gateFromPart(kind, cf.Position, cf.LookVector, cf.RightVector, V.new(halfWidth * 2, 8, 1)))
end
gate("start", 0, PisteTest.start.halfWidth)
for _, cp in PisteTest.checkpoints do
	gate("split", cp.s, cp.halfWidth)
end
gate("finish", prep.length, PisteTest.finish.halfWidth)

local c = Chrono.new(Config)
local order = {}
local prevFeet = nil
local t = 0
for s = -30, prep.length + 30, 1 do
	local p = TrackKit.pointAt(prep, s)
	local feet = V.new(p.x, p.y, p.z)
	if prevFeet then
		for _, g in gates do
			-- même test que GlisseClient : pieds + 2 studs
			if Chrono.crossed(g, prevFeet + V.new(0, 2, 0), feet + V.new(0, 2, 0)) then
				table.insert(order, g.kind)
				if g.kind == "start" then
					Chrono.start(c, t)
				elseif g.kind == "split" then
					Chrono.split(c, t)
				else
					Chrono.finish(c, t)
				end
			end
		end
	end
	prevFeet = feet
	t += 1 / 30 -- ~30 studs/s
end
local expected = 2 + #PisteTest.checkpoints
check("toutes les portes franchies une fois", #order == expected, #order .. " / " .. expected)
check("ordre : départ d'abord", order[1] == "start")
check("ordre : arrivée en dernier", order[#order] == "finish")
check("chrono terminé avec un temps", c.state == "finished" and c.last ~= nil and c.last > 0, c.last)
check("temps intermédiaires = points de contrôle", #c.splits == #PisteTest.checkpoints, #c.splits)

-- 4. Remontée de la piste à contresens : aucune porte comptée
local back = 0
prevFeet = nil
for s = prep.length + 30, -30, -1 do
	local p = TrackKit.pointAt(prep, s)
	local feet = V.new(p.x, p.y, p.z)
	if prevFeet then
		for _, g in gates do
			if Chrono.crossed(g, prevFeet + V.new(0, 2, 0), feet + V.new(0, 2, 0)) then
				back += 1
			end
		end
	end
	prevFeet = feet
end
check("à contresens : aucune porte", back == 0, back)

-- 5. Plus aucun nom de convention en dur dans le code de glisse
for _, path in
	{
		"src/ServerScriptService/Glisse/GlisseServer.server.luau",
		"src/StarterPlayer/StarterPlayerScripts/Glisse/GlisseClient.client.luau",
		"src/ServerScriptService/Glisse/DevTrack.luau",
	}
do
	local src = fs.readFile(path)
	local hard = src:find('"TrackGate"') or src:find('"TrackSpawn"') or src:find('"ChronoStart"') or src:find('"GlisseStart"')
	check("aucun nom de convention en dur : " .. path, hard == nil)
end

print(string.format("glisse_pistes : %d réussis, %d échecs", passed, failed))
if failed > 0 then
	error("tests en échec")
end
