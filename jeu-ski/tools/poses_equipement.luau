-- Exporte en JSON des poses réelles (clips, additifs, PoleGrip) pour assets/src/apercu_equipement.py poses. Usage : lune run tools/poses_equipement.luau -- <sortie.json>
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local Kit = require("../src/ReplicatedStorage/Shared/AnimKit") :: any
local Rig = require("../src/ReplicatedStorage/Shared/AnimRig") :: any
local Pole = require("../src/ReplicatedStorage/Shared/PoleGrip") :: any

local function clip(name: string): any
	return Kit.compile(require("../src/ReplicatedStorage/Config/AnimClips/" .. name) :: any)
end
local POSES = {
	{ "ski_idle", nil, 0 },
	{ "ski_glide", nil, 0.3 },
	{ "ski_glide", "ski_carve", 0.3 },
	{ "ski_tuck", nil, 0.3 },
	{ "jump_air", nil, 0.3 },
	{ "board_idle", nil, 0 },
	{ "board_glide", nil, 0.3 },
	{ "board_glide", "board_carve_toe", 0.3 },
	{ "board_glide", "board_carve_heel", 0.3 },
	{ "board_air", nil, 0.3 },
	{ "grab_indy", nil, 0.5 },
	{ "grab_melon", nil, 0.5 },
}
local out = {}
for _, p in POSES do
	local pose, frames = Kit.newPose(), Rig.newFrames()
	local name = p[1] :: string
	if string.sub(name, 1, 5) == "grab_" then
		Kit.sample(clip("board_air"), 0.3, pose)
	end
	Kit.sample(clip(name), p[3], pose)
	if p[2] then
		local add = Kit.newPose()
		Kit.resetPose(add)
		Kit.sample(clip(p[2] :: string), p[3], add)
		Kit.add(pose, add, 1)
	end
	Rig.fk(pose, frames)
	local parts = {}
	for j, part in Rig.PART do
		parts[part] = { r = frames[j].r, p = frames[j].p }
	end
	local r = frames[2].r
	local poles = {}
	for side, j in { [-1] = 6, [1] = 9 } do
		local h = frames[j].p
		table.insert(poles, { at = h, dir = { Pole.direction(side, h[1], h[2], -3.12, Pole.fold(r[5], r[8]), "R15") } })
	end
	table.insert(out, { name = p[2] or name, board = string.sub(name, 1, 4) ~= "ski_" and string.sub(name, 1, 4) ~= "jump", parts = parts, poles = poles })
end
fs.writeFile(process.args[#process.args], serde.encode("json", out))
