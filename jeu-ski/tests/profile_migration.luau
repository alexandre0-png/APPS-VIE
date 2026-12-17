-- Migration de profil : un profil créé avant les lots progression / saison / succès / événements doit se charger sans erreur,
-- se compléter avec des valeurs par défaut sûres, et un profil altéré ne doit jamais produire de valeur hors bornes.
local H = require("./lib/harness")
local Season = require("../src/ReplicatedStorage/Config/Season")
local Achievements = require("../src/ReplicatedStorage/Config/Achievements")
local UI = require("../src/ReplicatedStorage/Config/UI")
local MissionsCore = require("../src/ServerScriptService/Missions/MissionsCore")
local SeasonCore = require("../src/ServerScriptService/Boutique/SeasonCore")
local AchCore = require("../src/ServerScriptService/Achievements/AchievementsCore")
local LiveCore = require("../src/ServerScriptService/Live/LiveCore")
local Hints = require("../src/ServerScriptService/Progression/Hints")
local Payout = require("../src/ServerScriptService/Progression/Payout")

-- Profil « version 1 » : seulement l'historique anti-répétition et une saison ancienne, rien d'autre.
local function legacyProfile()
	return {
		af = { recent = {}, seenA = {}, seenC = {} },
		season = { id = "S0", points = 120, premium = false },
		tutorial = { status = "done", index = 5 },
	}
end

H.test("profil ancien : chaque normaliseur complète sans erreur et reste stable", function()
	local p = legacyProfile()
	local season = SeasonCore.new(Season)
	season:normalize(p.season)
	H.eq(p.season.id, Season.Current.id, "saison courante")
	H.ok(type(p.season.pending) == "table" and type(p.season.history) == "table", "champs de fin de saison créés")
	local ach = AchCore.new({ List = Achievements.List, conditionsMatch = MissionsCore.conditionsMatch, trackCounts = { green = 6, blue = 4 } })
	p.ach = ach:normalize(p.ach or ach:newState())
	p.live = LiveCore.normalize(p.live or {})
	p.hints = Hints.normalize(p.hints, UI.Hints.Defs)
	-- deuxième passage : aucune modification (idempotent)
	local snapshot = {}
	for k, v in { season = p.season.points, ach = next(p.ach.done), hints = next(p.hints), liveDay = p.live.daily.day } do
		snapshot[k] = v
	end
	season:normalize(p.season)
	ach:normalize(p.ach)
	LiveCore.normalize(p.live)
	H.eq(p.season.points, snapshot.season)
	H.eq(next(p.ach.done), snapshot.ach)
	H.eq(p.live.daily.day, snapshot.liveDay)
end)

H.test("profil altéré : aucune valeur hors bornes après normalisation", function()
	local hostile = {
		live = { daily = { day = math.huge, done = "oui" }, weekly = { best = 1e9, week = -1 / 0 } },
		hints = { lift = 1, ["x"] = true, [3] = true },
		season = { id = 42, points = "beaucoup", pending = { ["S1:free:1"] = "x" }, history = "non" },
	}
	LiveCore.normalize(hostile.live)
	H.ok(hostile.live.daily.day == nil and hostile.live.daily.done == false and hostile.live.weekly.best == nil, "direct borné")
	local h = Hints.normalize(hostile.hints, UI.Hints.Defs)
	H.eq(next(h), nil, "indices hostiles écartés")
	local ok = pcall(function()
		SeasonCore.new(Season):normalize(hostile.season)
	end)
	H.ok(ok, "saison altérée normalisée sans erreur")
	H.ok(type(hostile.season.pending) == "table" and type(hostile.season.history) == "table")
end)

H.test("anti-répétition : état ancien accepté par Payout.normalize", function()
	local st = Payout.normalize(legacyProfile().af)
	H.ok(type(st.recent) == "table" and type(st.seenC) == "table")
end)

H.finish("profile_migration")
