--!nocheck
-- Pente des bords de piste (de la limite jouable à 60 studs au-delà) sur le relief composite réel : médiane, 90e centile, part au-dessus de 45°.
local E = require("./lib/world_entries")
local W = require("../src/ReplicatedStorage/Shared/WorldField")
local TK = require("../src/ReplicatedStorage/Shared/TrackKit")
local R = require("./lib/track_registry")
local entries = E.build()
local all, over, high = {}, 0, {}
for _, def in ipairs(R.all()) do
	if def.loadAtStart and not def.devOnly then
		local prep = TK.prepare(def, 4)
		for s = 20, def.length - 20, 24 do
			for _, side in { -1, 1 } do
				local prev = nil
				local h0 = nil
				local top = 0
				for d = 0, 60, 4 do
					local p = TK.worldPoint(prep, s, side * (def.bounds.playableHalfWidth + d))
					local h = W.heightAt(entries, p.x, p.z)
					if h and prev then
						local a = math.deg(math.atan(math.abs(h - prev) / 4))
						table.insert(all, a)
						if a > 45 then
							over += 1
						end
					end
					h0 = h0 or h
					top = math.max(top, (h or 0) - (h0 or 0))
					prev = h
				end
				table.insert(high, top)
			end
		end
	end
end
table.sort(all)
table.sort(high)
print(
	("pente talus : médiane %.0f°, p90 %.0f°, > 45° : %.0f %% ; hauteur du bord : médiane %.0f, p90 %.0f studs"):format(
		all[#all // 2],
		all[#all * 9 // 10],
		over / #all * 100,
		high[#high // 2],
		high[#high * 9 // 10]
	)
)
