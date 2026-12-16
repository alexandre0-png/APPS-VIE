--!strict
-- Tests Lune du service Descent (descente libre et exploration) : logique pure DescentCore / ExplorationCore.
local Geometry = require("../src/ServerScriptService/Competitions/Geometry")
local DescentRewards = require("../src/ServerScriptService/Descent/DescentRewards")
local Payout = require("../src/ServerScriptService/Progression/Payout")
local Economy = require("../src/ReplicatedStorage/Config/Economy")
local Missions = require("../src/ReplicatedStorage/Config/Missions")
local ExplorationCore = require("../src/ServerScriptService/Descent/ExplorationCore")
local DescentConfig = require("../src/ReplicatedStorage/Config/Descent")
local Exploration = require("../src/ReplicatedStorage/Config/Exploration")
local Rewards = require("../src/ReplicatedStorage/Config/Rewards")

local passed, failed = 0, 0
local function check(name: string, ok: boolean, detail: string?)
	if ok then
		passed += 1
	else
		failed += 1
		print("ÉCHEC : " .. name .. (if detail then " — " .. detail else ""))
	end
end

local function v(x: number, y: number, z: number)
	return { X = x, Y = y, Z = z }
end

-- Descente mesurée par la Glisse -> requête de récompense -------------------------------------------------------------
do
	local track = { id = "verte_prairie", difficulty = "green", night = false }
	local summary = { trackId = "verte_prairie", distance = 700, durationSec = 40, valid = true, completed = true }
	local req = { activity = "descent", difficulty = 0.1, factor = 0.9, result = "finish", content = "verte_prairie", durationSec = 40, discipline = "ski", txId = "descent:g:1" }
	local job = DescentRewards.prepare(summary, req, track, false)
	check("descente valide : requête et événement", job ~= nil and job.req.activity == "descent" and job.event == "descent_finished")
	check("requête non modifiée sans record", job ~= nil and job.req.result == "finish" and job.req.factor == 0.9)
	check("l'original n'est pas modifié", req.result == "finish")
	check(
		"charge utile de la mission",
		job ~= nil and job.payload.difficulty == "green" and job.payload.distance == 700 and job.payload.trackId == "verte_prairie" and job.payload.night == false and job.payload.discipline == "ski"
	)
	local pb = DescentRewards.prepare(summary, req, track, true)
	check("record battu : résultat pb et facteur plein", pb ~= nil and pb.req.result == "pb" and pb.req.factor == 1)
	check("descente invalide : rien", DescentRewards.prepare({ valid = false }, req, track, false) == nil)
	check("sans requête (non récompensable) : rien", DescentRewards.prepare(summary, nil, track, false) == nil)
	check("piste inconnue : rien", DescentRewards.prepare(summary, req, nil :: any, false) == nil)
	local night = DescentRewards.prepare(summary, req, { id = "veillee", difficulty = "green", night = true }, false)
	check("piste nocturne : night transmis", night ~= nil and night.payload.night == true)
	check("événement connu de Config/Missions", Missions.Events[job.event] ~= nil)
	-- la requête passe Payout sans erreur et reste sous le plafond de la raison
	local paid = Payout.compute({ Rewards = Rewards, Economy = Economy }, Payout.newState(), pb.req, 1000000)
	check("Payout accepte la requête de descente (pb)", paid ~= nil and paid.reputation == Rewards.Activities.descent.reputation.pb)
	-- répétition : jetons et réputation réduits comme les pièces
	local st = Payout.newState()
	local race = { activity = "race", difficulty = 0, factor = 1, result = "win", content = "t:c", durationSec = 60 }
	local first = Payout.compute({ Rewards = Rewards, Economy = Economy }, st, race, 1000000)
	local second = Payout.compute({ Rewards = Rewards, Economy = Economy }, st, race, 1000060)
	local third = Payout.compute({ Rewards = Rewards, Economy = Economy }, st, race, 1000120)
	check(
		"jetons de répétition réduits",
		first.amounts.tokens == 5 and second.amounts.tokens == 4 and third.amounts.tokens == 3,
		string.format("%d %d %d", first.amounts.tokens, second.amounts.tokens, third.amounts.tokens)
	)
	check(
		"réputation de répétition réduite",
		first.reputation == 15 and second.reputation == 12 and third.reputation == 9,
		string.format("%d %d %d", first.reputation, second.reputation, third.reputation)
	)
end

-- Exploration -----------------------------------------------------------------------------------------------------
do
	local pois = {
		{ id = "belvedere", pos = v(100, 50, 100), radius = 30, value = 0.5 },
		{ id = "lac", pos = v(500, 10, 500), value = 0.2 },
	}
	local visited: { [string]: boolean } = {}
	check("hors rayon : rien", ExplorationCore.find(Geometry, pois, 24, v(200, 50, 100), visited) == nil)
	local hit = ExplorationCore.find(Geometry, pois, 24, v(110, 50, 110), visited)
	check("dans le rayon : point trouvé", hit ~= nil and hit.id == "belvedere")
	visited.belvedere = true
	check("point déjà visité : ignoré", ExplorationCore.find(Geometry, pois, 24, v(110, 50, 110), visited) == nil)
	check("rayon par défaut", ExplorationCore.find(Geometry, pois, 24, v(510, 10, 510), visited) ~= nil)
	check("position invalide ignorée", ExplorationCore.find(Geometry, pois, 24, v(0 / 0, 0, 0), visited) == nil)
	-- données de la config réelle : points uniques, valeurs bornées, récompense d'exploration définie
	local seen: { [string]: boolean } = {}
	for _, poi in Exploration.List do
		check("POI " .. poi.id .. " unique", not seen[poi.id])
		seen[poi.id] = true
		check("POI " .. poi.id .. " valeur [0,1]", poi.value >= 0 and poi.value <= 1)
		check("POI " .. poi.id .. " clé de nom", type(poi.nameKey) == "string")
	end
	check("rayon par défaut positif", Exploration.DefaultRadius > 0)
	check("exploration : récompense unique par point", Rewards.Activities.exploration.oneTimePerContent == true)
end

-- Config -----------------------------------------------------------------------------------------------------------
do
	check("échantillonnage <= 1 s", DescentConfig.SampleInterval > 0 and DescentConfig.SampleInterval <= 1)
end

print(string.format("%d tests réussis, %d échecs", passed, failed))
if failed > 0 then
	error("tests descente en échec")
end
