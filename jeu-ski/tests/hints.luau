-- Tests Progression/Hints : persistance des indices vus (validation, bornes, migration).
local H = require("./lib/harness")
local Hints = require("../src/ServerScriptService/Progression/Hints")
local UI = require("../src/ReplicatedStorage/Config/UI")
local Definitions = require("../src/ReplicatedStorage/Remotes/Definitions")

local defs = UI.Hints.Defs

H.test("profil ancien sans champ : migré à vide", function()
	local sec = {}
	H.eq(next(Hints.normalize(sec.hints, defs)), nil, "vide")
	H.eq(next(Hints.normalize("n'importe quoi", defs)), nil, "type invalide")
end)

H.test("mark : id connu accepté, inconnu refusé", function()
	local sec = {}
	H.ok(Hints.mark(sec, "lift", defs), "lift")
	H.eq(sec.hints.lift, true, "persisté")
	H.ok(not Hints.mark(sec, "inconnu", defs), "inconnu")
	H.ok(not Hints.mark(sec, 42, defs), "nombre")
	H.ok(not Hints.mark(sec, string.rep("x", 200), defs), "trop long")
	H.eq(sec.hints.inconnu, nil, "non écrit")
end)

H.test("table bornée au nombre d'ids connus ; nettoyage des valeurs forgées", function()
	local sec = { hints = { lift = true, junk = true, map = "oui", race = false } }
	H.ok(Hints.mark(sec, "freestyle", defs), "freestyle")
	local n = 0
	for _ in sec.hints do
		n += 1
	end
	local known = 0
	for _ in defs do
		known += 1
	end
	H.ok(n <= known, "borne")
	H.eq(sec.hints.lift, true, "conservé")
	H.eq(sec.hints.junk, nil, "inconnu purgé")
	H.eq(sec.hints.map, nil, "non booléen purgé")
	H.eq(sec.hints.race, nil, "false purgé")
end)

H.test("idempotent", function()
	local sec = {}
	Hints.mark(sec, "map", defs)
	Hints.mark(sec, "map", defs)
	H.eq(sec.hints.map, true, "map")
end)

H.test("remotes déclarées", function()
	local N = Definitions.Names
	H.ok(Definitions.Definitions[N.MarkHint] ~= nil and Definitions.Definitions[N.RequestHints] ~= nil, "définitions")
	H.eq(N.MarkHint, "MarkHint", "MarkHint")
	H.eq(N.RequestHints, "RequestHints", "RequestHints")
end)

H.finish("hints")
