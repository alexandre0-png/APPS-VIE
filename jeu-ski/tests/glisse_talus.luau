-- Glisse en travers vers les talus de bord de piste, sur toutes les pistes : le skieur ne passe jamais sous la neige.
-- Rayon de sol comme dans le jeu : départ 3 studs au-dessus des pieds, 8 dessous ; parti de l'intérieur du terrain, il ne touche rien.
local H = require("./lib/harness")
local TrackKit = require("../src/ReplicatedStorage/Shared/TrackKit")
local WorldField = require("../src/ReplicatedStorage/Shared/WorldField")
local Physics = require("../src/ReplicatedStorage/Modules/Glisse/GlissePhysics")
local Config = require("../src/ReplicatedStorage/Modules/Glisse/GlisseConfig")
local Terrain = require("./lib/Terrain")
local Entries = require("../tools/lib/world_entries")
local Registry = require("../tools/lib/track_registry")
local V = Terrain.V
local entries = Entries.build()
local function f(x, z)
	return WorldField.heightAt(entries, x, z) or -1e4
end
local base = Terrain.fromHeight(Config, f, function()
	return "damee"
end)
local function sample(pos)
	local h = f(pos.X, pos.Z)
	if h > pos.Y + 3 or h < pos.Y - 8 then
		return nil
	end
	local g = base(V.new(pos.X, h + 0.5, pos.Z))
	if g then
		g.terrain = true
	end
	return g
end
for _, t in Registry.all() do
	if not t.devOnly then
		local prep = TrackKit.prepare(t, 4)
		local worst, at, lost = 0, "", 0
		for _, frac in { 0.12, 0.5 } do
			for _, side in { -1, 1 } do
				for _, v0 in { 60, 115 } do
					for _, dt in { 1 / 20 } do
						local s0 = prep.length * frac
						local p = TrackKit.pointAt(prep, s0)
						local len = math.sqrt(p.tx ^ 2 + p.tz ^ 2)
						local fx, fz = p.tx / len, p.tz / len
						local rx, rz = -fz * side, fx * side
						local dx, dz = fx * 0.5 + rx * 0.87, fz * 0.5 + rz * 0.87
						local ctx = Physics.newContext(Config, V, "ski", false)
						local s = Physics.newState(ctx, V.new(p.x, f(p.x, p.z), p.z), Physics.yawOf(V.new(dx, 0, dz)))
						s.grounded = true
						s.vel = V.new(dx * v0, 0, dz * v0)
						local w = 0
						for i = 1, math.floor(2.5 / dt) do
							Physics.step(ctx, s, { steer = 0, tuck = 1, brake = 0, jump = false }, sample, dt)
							w = math.max(w, f(s.pos.X, s.pos.Z) - s.pos.Y)
						end
						if w > 3 then
							lost += 1
						end
						if w > worst then
							worst, at = w, ("s=%.0f côté %d v=%d dt=%.3f"):format(s0, side, v0, dt)
						end
					end
				end
			end
		end
		H.test(t.id .. " : talus pris en travers à 60 et 115 studs/s, 20 images/s", function()
			H.eq(lost, 0, ("passage sous la neige, pire %.1f studs (%s)"):format(worst, at))
		end)
	end
end
H.finish("glisse_talus")
