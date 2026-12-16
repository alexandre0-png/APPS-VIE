--!strict
-- VillageKit : hauteur du terrain du village et validation de l'implantation. Module PUR (testé sous Lune).
local VillageKit = {}

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- Distance extérieure signée au rectangle du plateau (0 dedans).
local function outside(v: any, x: number, z: number): number
	local dx = math.max(math.abs(x - v.center.x) - v.halfSize.x, 0)
	local dz = math.max(math.abs(z - v.center.z) - v.halfSize.z, 0)
	return math.sqrt(dx * dx + dz * dz)
end
VillageKit.outside = outside

function VillageKit.heightAt(v: any, x: number, z: number): (number, string)
	local over = outside(v, x, z)
	local h = v.center.y
	if over > 0 then
		local b = v.basin
		h += b.ridgeHeight * smooth(over / b.ramp) + math.min(over, 200) * b.slope
	end
	return h, "Snow" -- la roche apparaît sur les pentes raides (TerrainPlan.shade), pas par zone
end

-- Boîte « sans glisse » (tag NoGlide) couvrant tout le plateau du village + 10 studs, de 10 sous le sol à 70 au-dessus.
function VillageKit.noGlideBox(v: any): { cx: number, cy: number, cz: number, sx: number, sy: number, sz: number }
	return { cx = v.center.x, cy = v.center.y + 30, cz = v.center.z, sx = v.halfSize.x * 2 + 20, sy = 80, sz = v.halfSize.z * 2 + 20 }
end

function VillageKit.worldPos(v: any, dx: number, dz: number): { x: number, z: number }
	return { x = v.center.x + dx, z = v.center.z + dz }
end

-- Demi-emprise axe-aligné d'un rectangle (sizeX, sizeZ) tourné de yaw degrés.
local function halfExtent(sx: number, sz: number, yawDeg: number): (number, number)
	local r = math.rad(yawDeg)
	local c, s = math.abs(math.cos(r)), math.abs(math.sin(r))
	return (sx * c + sz * s) / 2, (sx * s + sz * c) / 2
end

function VillageKit.footprint(b: any): (number, number, number, number)
	local hx, hz = halfExtent(b.size[1], b.size[3], b.yaw or 0)
	return b.dx - hx, b.dx + hx, b.dz - hz, b.dz + hz
end

local function overlap(a: { number }, b: { number }, gap: number): boolean
	return a[1] < b[2] + gap and a[2] > b[1] - gap and a[3] < b[4] + gap and a[4] > b[3] - gap
end

function VillageKit.validate(v: any, lifts: any?): { string }
	local errs: { string } = {}
	local function err(m: string)
		table.insert(errs, "village : " .. m)
	end
	local margin = 20 -- bâtiments à >= 20 studs du bord du plateau
	local hx, hz = v.halfSize.x, v.halfSize.z
	local rects: { { id: string, r: { number } } } = {}
	local seen: { [string]: boolean } = {}
	local plaza = v.plaza
	local plazaR = {
		plaza.dx - plaza.sizeX / 2,
		plaza.dx + plaza.sizeX / 2,
		plaza.dz - plaza.sizeZ / 2,
		plaza.dz + plaza.sizeZ / 2,
	}
	if plazaR[1] < -hx + margin or plazaR[2] > hx - margin or plazaR[3] < -hz + margin or plazaR[4] > hz - margin then
		err("place hors plateau")
	end
	local sp = v.spawn
	if not (sp.dx >= plazaR[1] and sp.dx <= plazaR[2] and sp.dz >= plazaR[3] and sp.dz <= plazaR[4]) then
		err("apparition hors de la place")
	end
	local gs = v.gondolaStation
	local gsR = { gs.dx - gs.sizeX / 2, gs.dx + gs.sizeX / 2, gs.dz - gs.sizeZ / 2, gs.dz + gs.sizeZ / 2 }
	if gsR[1] < -hx + margin or gsR[2] > hx - margin or gsR[3] < -hz + margin or gsR[4] > hz - margin then
		err("gare de la télécabine hors plateau")
	end
	if overlap(gsR, plazaR, 0) then
		err("gare de la télécabine chevauche la place")
	end
	table.insert(rects, { id = "gare", r = gsR })
	for _, b in ipairs(v.buildings) do
		if seen[b.id] then
			err("id dupliqué " .. b.id)
		end
		seen[b.id] = true
		if b.hub and not v.hubs[b.hub] then
			err(b.id .. " : hub inconnu " .. tostring(b.hub))
		end
		local x0, x1, z0, z1 = VillageKit.footprint(b)
		if x0 < -hx + margin or x1 > hx - margin or z0 < -hz + margin or z1 > hz - margin then
			err(b.id .. " trop près du bord du plateau")
		end
		local r = { x0, x1, z0, z1 }
		if overlap(r, plazaR, 0) then
			err(b.id .. " chevauche la place")
		end
		for _, o in ipairs(rects) do
			if overlap(r, o.r, 6) then
				err(b.id .. " chevauche " .. o.id)
			end
		end
		table.insert(rects, { id = b.id, r = r })
	end
	if lifts then
		local l = lifts.get(gs.liftId)
		if not l then
			err("télécabine inconnue : " .. gs.liftId)
		else
			local w = VillageKit.worldPos(v, gs.dx, gs.dz)
			if math.abs(l.bottom.x - w.x) > 1 or math.abs(l.bottom.z - w.z) > 1 then
				err("la gare ne coïncide pas avec Lifts." .. gs.liftId .. ".bottom")
			end
			if math.abs(l.bottom.y - v.center.y) > 1 then
				err("gare basse à l'altitude du plateau requise")
			end
		end
	end
	for _, k in ipairs({ "ramp", "ridgeHeight", "slope" }) do
		if type(v.basin[k]) ~= "number" or v.basin[k] <= 0 then
			err("basin." .. k .. " > 0 requis")
		end
	end
	if v.basin.ridgeHeight < 25 then
		err("crête trop basse (< 25 studs) : le joueur pourrait sortir")
	end
	return errs
end

return VillageKit
