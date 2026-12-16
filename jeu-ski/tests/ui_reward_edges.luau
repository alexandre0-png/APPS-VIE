-- QA : cas limites de RewardModel (gains annoncés) : fractions, sommes, entrées hostiles.
local H = require("./lib/harness")
local RewardModel = require("../src/ReplicatedStorage/Shared/UI/RewardModel")

H.test("reward : entrées hostiles ignorées, plafond d'affichage respecté", function()
	H.eq(next(RewardModel.gains(nil, nil)), nil)
	H.eq(next(RewardModel.gains({}, "race")), nil)
	H.eq(next(RewardModel.gains({ coins = "50" }, "race")), nil)
	H.eq(next(RewardModel.gains({ coins = -1, xp = -1e300, tokens = -0 }, "race")), nil)
	H.eq(RewardModel.gains({ xp = 2 ^ 70 }, "race").xp, RewardModel.MaxShown)
	H.ok(pcall(string.format, "%d", RewardModel.gains({ coins = 1e300 }, "x").coins))
	H.eq(RewardModel.progression({ level = -5, levelsGained = { 1 } }).level, 0)
	H.eq(RewardModel.progression({ levelsGained = { 1 } }).level, nil)
	H.eq(RewardModel.progression({ ranksReached = { 42 } }).rankId, nil)
	H.eq(RewardModel.progression({ ranksReached = { { id = 3 } } }).rankId, nil)
end)

H.known("roblox-game-dev", "gain fractionnaire (0 < n < 1) ne doit pas produire un toast « +0 »", function()
	H.eq(RewardModel.gains({ coins = 0.4 }, "race").coins, nil)
end)

H.finish("ui_reward_edges")
