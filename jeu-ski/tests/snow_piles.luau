-- Congères du village : au bord des pavés, jamais sur une rue, une porte, un bâtiment ou un objet ; basses et franchissables.
local H = require("./lib/harness")
local R = "../src/ReplicatedStorage/"
local _ = R
local Piles = require("../src/ReplicatedStorage/Shared/SnowPiles")
local Kit = require("../src/ReplicatedStorage/Shared/VillageKit")
local Village = require("../src/ReplicatedStorage/Config/Village")
local Life = require("../src/ReplicatedStorage/Config/WorldLife")
local plan = Piles.plan(Village, Kit, Life)

H.test("assez de congères pour se voir, tirage identique à chaque génération", function()
	H.ok(#plan >= 40 and #plan <= 200, #plan .. " congères")
	local again = Piles.plan(Village, Kit, Life)
	H.eq(#again, #plan)
	H.eq(again[7].x, plan[7].x)
end)

H.test("hors des rues, de la place, des bâtiments, des objets et du point d'apparition ; hauteur franchissable", function()
	for _, p in plan do
		H.ok(not Kit.plazaContains(Village, p.x, p.z), "sur la place")
		for _, st in Village.streets do
			local r = Kit.streetRect(st)
			H.ok(not (p.x > r[1] and p.x < r[2] and p.z > r[3] and p.z < r[4]), "sur " .. st.id)
		end
		for _, b in Kit.layout(Village) do
			local x0, x1, z0, z1 = Kit.footprint(b)
			H.ok(not (p.x > x0 - 4 and p.x < x1 + 4 and p.z > z0 - 4 and p.z < z1 + 4), "contre " .. b.id)
		end
		for _, pr in Kit.props(Village, Life) do
			H.ok(math.max(math.abs(pr.x - p.x), math.abs(pr.z - p.z)) >= 4, "contre " .. pr.kind)
		end
		H.ok(p.height > 0.5 and p.height < 3 and p.radius > p.height, "hauteur " .. p.height)
	end
end)

H.finish("snow_piles")
