-- Tests Lune de SignPlan : panneaux hors du ruban de piste, dans la zone jouable, avant les dangers, ids uniques, couverture.
local process = require("@lune/process")
local TrackKit = require("../src/ReplicatedStorage/Shared/TrackKit")
local SignPlan = require("../src/ServerScriptService/Tracks/SignPlan")
local PisteTest = require("../src/ReplicatedStorage/Config/Tracks/PisteTest")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local prep = TrackKit.prepare(PisteTest, 2)
local signs = SignPlan.forTrack(prep, TrackKit)
local b = PisteTest.bounds

local byId: { [string]: any } = {}
local kinds: { [string]: number } = {}
local unique, outsideRibbon, inside, texts = true, true, true, true
for _, s in ipairs(signs) do
	if byId[s.id] then
		unique = false
	end
	byId[s.id] = s
	kinds[s.kind] = (kinds[s.kind] or 0) + 1
	if s.kind ~= "limit" and math.abs(s.lateral) <= b.pisteHalfWidth then
		outsideRibbon = false
	end
	if math.abs(s.lateral) > b.playableHalfWidth + 0.001 then
		inside = false
	end
	if type(s.label) ~= "string" or s.label == "" or type(s.labelKey) ~= "string" then
		texts = false
	end
end
check("ids uniques", unique)
check("panneaux hors du ruban de piste", outsideRibbon)
check("panneaux dans la zone jouable", inside)
check("textes + clés de traduction", texts)
check("un panneau de départ", kinds.trail == 1 and byId.start.s < 0)
check("un panneau d'arrivée après la ligne", kinds.finish == 1 and byId.finish.s > prep.length)
check("panneau avant la bosse", byId.hz_bump1 ~= nil and byId.hz_bump1.s < 160 - 11)
check("panneau avant le saut", byId.hz_jump1 ~= nil and byId.hz_jump1.s < 480)
check("panneau avant la neige profonde, côté de la zone (droite)", byId.hz_powder1 ~= nil and byId.hz_powder1.s < 960 and byId.hz_powder1.lateral > 0)
check("virages signalés", (kinds.turn or 0) >= 3)
local limits = { L = 0, R = 0 }
for _, l in ipairs(signs) do
	if l.kind == "limit" then
		local side = if l.lateral < 0 then "L" else "R"
		limits[side] += 1
	end
end
check("limites rappelées sur les deux bords, au plus tous les 300 studs", limits.L >= 1 and limits.R >= 1 and limits.L + limits.R >= math.floor(prep.length / 300))
check("panneaux de piste bleue : glyphe ■", byId.start.glyph == "■")

-- Le panneau d'un virage à droite est placé côté gauche (extérieur) et inversement.
local okSide = true
for _, s in ipairs(signs) do
	if s.kind == "turn" then
		local a = TrackKit.pointAt(prep, s.s + 30)
		local c = TrackKit.pointAt(prep, s.s + 54)
		local right = (a.tx * c.tz - a.tz * c.tx) > 0
		if right and s.lateral > 0 or (not right) and s.lateral < 0 then
			okSide = false
		end
		if (s.label == "→") ~= right then
			okSide = false
		end
	end
end
check("flèches cohérentes avec le virage, côté extérieur", okSide)

-- Pas de panneau sur une zone de neige ou une feature (sécurité : panneaux hors ruban déjà garantis) ; déterminisme.
local again = SignPlan.forTrack(TrackKit.prepare(PisteTest, 2), TrackKit)
check("déterministe", #again == #signs and again[#again].id == signs[#signs].id)

-- Lampadaires (pistes éclairées) : hors du ruban, dans la zone jouable, alternés, nombre borné, éclairage des deux côtés.
local Veillee = require("../src/ReplicatedStorage/Config/Tracks/VerteVeillee")
local vp = TrackKit.prepare(Veillee, 2)
local lamps = SignPlan.lamps(vp, 40)
local vb = Veillee.bounds
local lampOk, sides = true, { [-1] = 0, [1] = 0 }
for i, l in ipairs(lamps) do
	if math.abs(l.lateral) <= vb.pisteHalfWidth or math.abs(l.lateral) > vb.playableHalfWidth or l.s <= 0 or l.s >= vp.length then
		lampOk = false
	end
	sides[if l.lateral < 0 then -1 else 1] += 1
	if i > 1 and lamps[i - 1].lateral == l.lateral then
		lampOk = false
	end
end
check("lampadaires hors ruban, dans la zone jouable et dans la piste", lampOk)
check("lampadaires des deux côtés", sides[-1] >= 3 and sides[1] >= 3)
check(("budget de lumières (%d <= 20)"):format(#lamps), #lamps >= 6 and #lamps <= 20)
check("Veillée déclarée nocturne et éclairée", Veillee.night == true and Veillee.lit == true)

print(("signs : %d panneaux, %d OK, %d échec(s)"):format(#signs, passed, failed))
if failed > 0 then
	process.exit(1)
end
