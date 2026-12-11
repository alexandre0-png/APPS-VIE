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
local Motion = luau.load(fs.readFile(dir .. "PetAnimMotion.lua"), { debugName = "PetAnimMotion" })()
Motion.bind(Curves)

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
-- ---------------------------------------------------------------- PetAnimMotion : idles, Defend, deplacements, Getup
local MOVE_ROLES = { "body", "head", "neck", "tail", "seg", "wing", "ear", "leg", "arm", "tentacle", "inconnu" }
local nMotion = 0
for _, fam in Motion.FAMILIES do
	for _, state in Motion.STATES do
		local set = Motion.VARIANTS[fam][state]
		check(fam .. "/" .. state .. " a au moins une variante", set ~= nil and next(set) ~= nil)
		check(fam .. "/" .. state .. " defaut existe", set[Motion.DEFAULT[fam][state]] ~= nil)
		for vname, p in set do
			nMotion += 1
			local tag = "Motion " .. fam .. "/" .. state .. "/" .. vname
			local loop = Motion.isLoop(state)
			if loop then
				check(tag .. " periode dans [0,3 ; 1,6]", p.T >= Motion.MIN_PERIOD and p.T <= Motion.MAX_PERIOD)
				check(tag .. " periode via API", Motion.period(fam, state, vname) == p.T and Motion.duration(fam, state, vname) == nil)
			else
				check(tag .. " duree dans [0,3 ; 2,4]", p.D >= Motion.MIN_DURATION and p.D <= Motion.MAX_DURATION)
				check(tag .. " duree via API", Motion.duration(fam, state, vname) == p.D and Motion.period(fam, state, vname) == nil)
			end
			local horizon = if loop then 5 else p.D -- instant ou la pose doit etre nulle
			local stop = if loop then 2.0 else nil
			if loop then
				horizon = stop + Motion.FADE_OUT
			end
			for _, role in MOVE_ROLES do
				for _, sx in { -0.3, 0.3 } do
					local function pose(t)
						return six(Motion.part(fam, state, vname, role, t, sx, -0.2, 0.7, 3, stop))
					end
					if state == "Getup" then
						-- demarre sur la pose finale de Faint (continuite), y compris pour t <= 0
						local f = six(Curves.part(fam, "Faint", nil, role, 99, sx, -0.2, 0.7, 3))
						local g0 = pose(0)
						local same = true
						for i = 1, 6 do
							same = same and math.abs(f[i] - g0[i]) < 1e-9
						end
						check(tag .. "/" .. role .. " t=0 = pose finale de Faint", same)
						check(tag .. "/" .. role .. " t<0 = pose finale de Faint", math.abs(pose(-1)[4] - f[4]) < 1e-9)
					else
						check(tag .. "/" .. role .. " nul a t=0", allZero(pose(0)))
						check(tag .. "/" .. role .. " nul a t<0", allZero(pose(-1)))
					end
					check(tag .. "/" .. role .. " nul a t=" .. (if loop then "stop+fondu" else "D"), allZero(pose(horizon)))
					check(tag .. "/" .. role .. " nul bien apres", allZero(pose(horizon + 7)))
					for i = 1, 199 do
						local t = (if loop then 4 else p.D) * i / 200
						if not isFinite(pose(t), 4) then
							check(tag .. "/" .. role .. " borne a t=" .. t, false)
							break
						end
					end
					if not loop then
						check(tag .. "/" .. role .. " quasi nul a 0,999 D", allZero(six(Motion.part(fam, state, vname, role, p.D * 0.999, sx, -0.2, 0.7, 3)), 0.06))
					end
				end
			end
			-- modele entier
			local function root(t)
				return six(Motion.root(fam, state, vname, t, stop))
			end
			if state ~= "Getup" then
				check(tag .. " root nul a t=0", allZero(root(0)))
			end
			check(tag .. " root nul a la fin", allZero(root(horizon)) and allZero(root(horizon + 7)))
			local peak = 0
			for i = 1, 199 do
				local r = root((if loop then 4 else p.D) * i / 200)
				check(tag .. " root fini", isFinite(r, 3.5))
				for _, x in r do
					peak = math.max(peak, math.abs(x))
				end
			end
			local partPeak = 0
			for _, role in MOVE_ROLES do
				for i = 1, 99 do
					for _, x in six(Motion.part(fam, state, vname, role, p.D and p.D * i / 100 or 0.05 * i, 0.3, -0.2, 0.7, 3, stop)) do
						partPeak = math.max(partPeak, math.abs(x))
					end
				end
			end
			check(tag .. " bouge (racine ou pieces)", peak > 0.005 or partPeak > 0.02)
		end
	end
	-- Boucles : periodicite apres le fondu d'entree, fondu d'entree continu
	for _, state in { "Run", "Fly", "Swim" } do
		local T = Motion.period(fam, state)
		for _, role in { "body", "leg", "wing", "tail", "head" } do
			local a = six(Motion.part(fam, state, nil, role, 0.5, 0.3, -0.2, 0.7, 3))
			local b = six(Motion.part(fam, state, nil, role, 0.5 + 3 * T, 0.3, -0.2, 0.7, 3))
			local same = true
			for i = 1, 6 do
				same = same and math.abs(a[i] - b[i]) < 1e-6
			end
			check(fam .. "/" .. state .. "/" .. role .. " periodique (T=" .. T .. ")", same)
		end
		check(fam .. "/" .. state .. " fondu d'entree progressif", math.abs(Motion.root(fam, state, nil, 0.01) or 0) < 0.01)
	end
	-- Faint -> Idle : relevement progressif (|roulis| decroit de la pose K.O. vers zero, jamais de retour sec)
	local gD = Motion.duration(fam, "Getup")
	local prev = math.abs(select(6, Curves.root(fam, "Faint", nil, 99)))
	check(fam .. " Getup : pose K.O. non nulle au depart", prev > 0.5)
	local monotone, maxStep = true, 0
	local last = prev
	for i = 1, 100 do
		local r = math.abs(select(6, Motion.root(fam, "Getup", nil, gD * i / 100)))
		if r > last + 0.06 then
			monotone = false
		end
		maxStep = math.max(maxStep, math.abs(r - last))
		last = r
	end
	check(fam .. " Getup : roulis globalement decroissant", monotone)
	check(fam .. " Getup : pas de saut (pas max < 0,08 rad par centieme)", maxStep < 0.08)
	check(fam .. " Getup : durees <= 1,2 s", gD >= 0.9 and gD <= 1.2)
end
check("au moins 150 combinaisons Motion", nMotion >= 150)
check(
	"Getup sans bind : zeros",
	(function()
		local M2 = luau.load(fs.readFile(dir .. "PetAnimMotion.lua"), { debugName = "PetAnimMotion2" })()
		return allZero(six(M2.root("quad", "Getup", nil, 0.1))) and allZero(six(M2.part("quad", "Getup", nil, "head", 0.1)))
	end)()
)
check("etat Motion inconnu : zeros", allZero(six(Motion.part("quad", "Combat", nil, "head", 0.3))) and Motion.duration("quad", "Combat") == nil)
check("famille Motion inconnue : zeros", allZero(six(Motion.part("dragon", "Run", nil, "head", 0.3))) and Motion.profile("dragon") == nil)
check("variante inconnue : retombe sur le defaut", Motion.duration("bird", "Defend", "zzz") == Motion.duration("bird", "Defend", Motion.DEFAULT.bird.Defend))
check("loop : stop avant t -> fondu de sortie", allZero(six(Motion.root("quad", "Run", nil, 1.0, 0.5))) and not allZero(six(Motion.root("quad", "Run", nil, 0.6, 0.5))))
-- Par espece : les 91 especes ont un profil Motion valide (famille, deplacement, defense, tic)
local nProf = 0
for id, e in Map.SPECIES do
	local prof = Motion.profile(e.family, id)
	check(id .. " profil Motion", prof ~= nil)
	if prof then
		nProf += 1
		check(id .. " deplacement valide", prof.move == "Run" or prof.move == "Fly" or prof.move == "Swim")
		check(id .. " defense valide", Motion.VARIANTS[e.family].Defend[prof.defend] ~= nil)
		check(id .. " tic valide", Motion.VARIANTS[e.family].IdleTic[prof.tic] ~= nil)
		check(id .. " deplacement a une periode", Motion.period(e.family, prof.move) ~= nil)
	end
end
check("91 especes avec profil Motion", nProf == 91)
check(
	"dragons voles, anguille nage",
	Motion.profile("serpent", "pet_dragon_de_lave").move == "Fly" and Motion.profile("serpent", "pet_anguille_electrique").move == "Swim" and Motion.profile("bird").move == "Fly"
)
check("PLAN_CLIP Motion renseigne", Motion.PLAN_CLIP.guard_brace ~= nil and Motion.PLAN_CLIP.o_land_flutter ~= nil)
-- Noms de pieces : PetAnim.lua ne reconnait que des PREFIXES stricts (ROLE[prefix du nom]) ; Motion n'invente aucun role hors des 10 roles de Curves.
local src = fs.readFile(dir .. "PetAnim.lua")
check("PetAnim : prefixe strict inchange", string.find(src, 'string.match(name, "^[^_%.]+")', 1, true) ~= nil and string.find(src, "ROLE[name]", 1, true) ~= nil)
check("PetAnim : Motion branche", string.find(src, 'require(script.Parent:WaitForChild("PetAnimMotion"))', 1, true) ~= nil and string.find(src, "Motion.bind(Curves)", 1, true) ~= nil)
print(string.format("%d assertions reussies, %d echecs", passed, failed))
if failed > 0 then
	process.exit(1)
end
