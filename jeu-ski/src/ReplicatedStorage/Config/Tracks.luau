-- Config/Tracks : pistes (SQUELETTE). Premier jalon : une piste test. Tracé et longueurs fournis par la session Montagne.

local Tracks = {}

Tracks.Difficulties = { "green", "blue", "red", "black", "freeride", "night", "snowpark" }

Tracks.List = {
	{
		id = "test_slope",
		nameKey = "track.test_slope",
		difficulty = "blue",
		rewardKey = "descent_small",
		raceRewardKey = "race",
		workspaceFolder = "Tracks",
	},
}

return Tracks
