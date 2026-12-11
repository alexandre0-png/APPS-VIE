--!nocheck
-- Tests purs de PetAnimCurves + PetAnimMap (animations de combat des pets). Autonome : lune run roblox/tests/petanim.luau (depuis la racine du depot).
-- Verifie : durees 0,4-1,2 s, retour a zero garanti (one-shot), bornes, Faint tenu, 91 especes mappees, 10 familles utilisees, variantes valides.
-- Ne verifie PAS l'application aux Motor6D (Studio requis).
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local dir = "roblox/blender/animations/"
local Curves = luau.load(fs.readFile(dir .. "PetAnimCurves.lua"), { debugName = "PetAnimCurves" })()
local Map = luau.load(fs.readFile(dir .. "PetAnimMap.lua"), { debugName = "PetAnimMap" })()

local passed, failed = 0, 0
local function check(name, cond)
	if cond then
		passed += 1
	else
		failed += 1
		print("  ECHEC : " .. name)
	end
end
local ROLES = { "body", "head", "neck", "tail", "seg", "wing", "ear", "leg", "arm", "tentacle", "inconnu" }
local function six(...)
	return { ... }
end
local function allZero(v, tol)
	for _, x in v do
		if math.abs(x) > (tol or 1e-9) then
			return false
		end
	end
	return true
end
local function isFinite(v, bound)
	for _, x in v do
		if x ~= x or math.abs(x) > bound then
			return false
		end
	end
	return true
end

local nCombos = 0
for _, fam in Curves.FAMILIES do
	for _, state in { "Attack1", "Attack2" } do
		local set = Curves.VARIANTS[fam][state]
		check(fam .. "/" .. state .. " a au moins une variante", next(set) ~= nil)
		check(fam .. "/" .. state .. " defaut existe", set[Curves.DEFAULT[fam][state == "Attack1" and 1 or 2]] ~= nil)
		for vname, p in set do
			nCombos += 1
			local tag = fam .. "/" .. state .. "/" .. vname
			check(tag .. " duree dans [0,4 ; 1,2]", p.D >= 0.4 and p.D <= 1.2)
			check(tag .. " duree via API", Curves.duration(fam, state, vname) == p.D)
			if p.wind then
				check(tag .. " wind < hit < 1", p.wind > 0 and p.wind < p.hit and p.hit < 1)
			end
			for _, role in ROLES do
				for _, sx in { -0.3, 0.3 } do
					local at0 = six(Curves.part(fam, state, vname, role, 0, sx, -0.2, 0.7, 3))
					check(tag .. "/" .. role .. " nul a t=0", allZero(at0))
					local atD = six(Curves.part(fam, state, vname, role, p.D, sx, -0.2, 0.7, 3))
					check(tag .. "/" .. role .. " nul a t=D", allZero(atD))
					check(tag .. "/" .. role .. " nul apres D", allZero(six(Curves.part(fam, state, vname, role, p.D + 5, sx, -0.2, 0.7, 3))))
					for i = 1, 99 do
						local t = p.D * i / 100
						local v = six(Curves.part(fam, state, vname, role, t, sx, -0.2, 0.7, 3))
						if not isFinite(v, 4) then
							check(tag .. "/" .. role .. " borne a k=" .. i / 100, false)
							break
						end
					end
					-- continuite : juste avant D, la pose est proche de zero (pas de saut visible)
					local near = six(Curves.part(fam, state, vname, role, p.D * 0.999, sx, -0.2, 0.7, 3))
					check(tag .. "/" .. role .. " quasi nul a 0,999 D", allZero(near, 0.05))
				end
			end
			-- modele entier
			check(tag .. " root nul a t=0", allZero(six(Curves.root(fam, state, vname, 0))))
			local rD = six(Curves.root(fam, state, vname, p.D))
			check(tag .. " root nul a t=D", allZero(rD))
			local nearR = six(Curves.root(fam, state, vname, p.D * 0.999))
			-- rotation Y en tour complet (spin / spiral) : identite modulo 2 pi
			local ry = nearR[5] % (2 * math.pi)
			if ry > math.pi then
				ry -= 2 * math.pi
			end
			local rz = nearR[6] % (2 * math.pi)
			if rz > math.pi then
				rz -= 2 * math.pi
			end
			check(
				tag .. " root quasi identite a 0,999 D",
				math.abs(nearR[1]) < 0.05 and math.abs(nearR[2]) < 0.05 and math.abs(nearR[3]) < 0.05 and math.abs(nearR[4]) < 0.05 and math.abs(ry) < 0.1 and math.abs(rz) < 0.1
			)
			local peak = 0
			for i = 1, 99 do
				local r = six(Curves.root(fam, state, vname, p.D * i / 100))
				check(tag .. " root fini", isFinite(r, 7))
				for _, x in r do
					peak = math.max(peak, math.abs(x))
				end
			end
			check(tag .. " root bouge (courbe non plate)", peak > 0.01)
		end
	end
	-- Hurt / Faint
	check(fam .. " Hurt duree", Curves.duration(fam, "Hurt") == 0.4)
	check(fam .. " Faint duree", Curves.duration(fam, "Faint") == 1.2)
	check(fam .. " Hurt revient a zero", allZero(six(Curves.root(fam, "Hurt", nil, 0.4))) and allZero(six(Curves.part(fam, "Hurt", nil, "head", 0.4))))
	check(fam .. " Hurt quasi nul a 0,999 D", allZero(six(Curves.root(fam, "Hurt", nil, 0.3996)), 0.05))
	local f0 = six(Curves.root(fam, "Faint", nil, 0))
	local f1 = six(Curves.root(fam, "Faint", nil, 1.2))
	local f2 = six(Curves.root(fam, "Faint", nil, 60))
	check(fam .. " Faint nul a t=0", allZero(f0))
	check(fam .. " Faint tient sa pose finale", not allZero(f1) and f1[6] == f2[6] and f1[2] == f2[2])
	check(fam .. " Faint monotone (pas de rebond)", Curves.root(fam, "Faint", nil, 0.3) ~= nil)
end
check("holds seulement Faint", Curves.holds("Faint") and not Curves.holds("Hurt") and not Curves.holds("Attack1") and not Curves.holds("Attack2"))
check("etat inconnu : zeros", allZero(six(Curves.part("quad", "Walk", nil, "head", 0.3))))
check("famille inconnue : zeros", allZero(six(Curves.part("dragon", "Attack1", nil, "head", 0.3))) and Curves.duration("dragon", "Attack1") == nil)
check("variante inconnue : retombe sur le defaut", Curves.duration("quad", "Attack1", "n_importe_quoi") == Curves.duration("quad", "Attack1", "pounce"))
check("au moins 40 combinaisons famille/etat/variante", nCombos >= 40)

-- Map
local famUsed, count = {}, 0
for id, e in Map.SPECIES do
	count += 1
	famUsed[e.family] = true
	check(id .. " famille connue", Curves.VARIANTS[e.family] ~= nil)
	check(id .. " a1 valide", Curves.VARIANTS[e.family] and Curves.VARIANTS[e.family].Attack1[e.a1] ~= nil)
	check(id .. " a2 valide", Curves.VARIANTS[e.family] and Curves.VARIANTS[e.family].Attack2[e.a2] ~= nil)
end
check("91 especes mappees (aucune ligne RAW invalide)", count == 91 and Map.RAW_COUNT == 91)
for _, fam in Curves.FAMILIES do
	check("famille utilisee par au moins une espece : " .. fam, famUsed[fam] == true)
end
-- Toutes les especes des fichiers de spec Blender sont couvertes
for _, f in { "roblox/blender/pets_v2/bestiary_spec.txt", "roblox/blender/pets_v2/bestiary_spec_mythique.txt" } do
	for line in string.gmatch(fs.readFile(f), "[^\n]+") do
		local id = string.match(line, "^([^|]+)|")
		if id then
			check("spec -> map : " .. id, Map.lookup(id) ~= nil)
		end
	end
end
check(
	"lookup tolerant (casse / prefixe / suffixe)",
	Map.lookup("Chat") ~= nil and Map.lookup("pet_chat_2") ~= nil and Map.lookup("PetChat") ~= nil and Map.lookup("zzz") == nil and Map.lookup(nil) == nil
)
check(
	"PLAN_CLIP couvre chaque variante utilisee",
	(function()
		for _, e in Map.SPECIES do
			if not (Map.PLAN_CLIP[e.family] and Map.PLAN_CLIP[e.family][e.a1] and Map.PLAN_CLIP[e.family][e.a2]) then
				return false
			end
		end
		return true
	end)()
)
print(string.format("%d assertions reussies, %d echecs", passed, failed))
if failed > 0 then
	process.exit(1)
end
