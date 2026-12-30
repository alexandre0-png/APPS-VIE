-- Tests Remotes : cohérence des définitions, validation des arguments, limitation de fréquence.
local H = require("./lib/harness")
local Defs = require("../src/ReplicatedStorage/Remotes/Definitions")
local Validator = require("../src/ServerScriptService/RemoteRouter/Validator")
local RateLimiter = require("../src/ServerScriptService/RemoteRouter/RateLimiter")

H.test("définitions valides et noms constants cohérents", function()
	local ok, errors = Validator.checkDefinitions(Defs.Definitions)
	H.ok(ok, table.concat(errors, "; "))
	for key, value in Defs.Names do
		H.eq(key, value, "constante " .. key)
		H.ok(Defs.Definitions[value], "définition pour " .. key)
	end
	for name in Defs.Definitions do
		H.ok(Defs.Names[name], "nom déclaré pour " .. name)
	end
end)

H.test("checkDefinitions détecte les définitions incomplètes", function()
	local ok, errors = Validator.checkDefinitions({
		A = { kind = "Event", direction = "c2s", args = {} }, -- sans rate
		B = { kind = "Event", direction = "c2s", rate = { max = 1, per = 1 }, args = { { type = "number" } } }, -- sans bornes
		C = { kind = "Bad", direction = "c2s", rate = { max = 1, per = 1 }, args = {} },
		D = {
			kind = "Event",
			direction = "c2s",
			rate = { max = 1, per = 1 },
			args = { { type = "boolean", optional = true }, { type = "boolean" } },
		},
	})
	H.ok(not ok, "refus")
	H.ok(#errors >= 4, "4 erreurs au moins, obtenu " .. #errors)
end)

local num = { type = "number", min = 0, max = 10 }
local int = { type = "number", min = 1, max = 4, integer = true }
local str = { type = "string", maxLen = 5 }
local enum = { type = "string", maxLen = 2, enum = { "fr", "en" } }

H.test("nombres : NaN, infini, bornes, entier", function()
	H.ok(Validator.checkArg(num, 5), "valide")
	H.ok(not Validator.checkArg(num, 0 / 0), "NaN")
	H.ok(not Validator.checkArg(num, math.huge), "inf")
	H.ok(not Validator.checkArg(num, -math.huge), "-inf")
	H.ok(not Validator.checkArg(num, -1), "min")
	H.ok(not Validator.checkArg(num, 11), "max")
	H.ok(not Validator.checkArg(num, "5"), "texte")
	H.ok(not Validator.checkArg(int, 2.5), "décimal")
	H.ok(Validator.checkArg(int, 2), "entier")
end)

H.test("chaînes : longueur, UTF-8, liste autorisée", function()
	H.ok(Validator.checkArg(str, "abc"), "valide")
	H.ok(not Validator.checkArg(str, "abcdef"), "trop longue")
	H.ok(not Validator.checkArg(str, "\255\254"), "UTF-8 invalide")
	H.ok(not Validator.checkArg(str, 3), "nombre")
	H.ok(Validator.checkArg(enum, "fr"), "enum ok")
	H.ok(not Validator.checkArg(enum, "xx"), "enum ko")
end)

H.test("liste d'arguments : manquant, en trop, facultatif", function()
	local specs = { num, { type = "boolean", optional = true } }
	H.ok(Validator.checkArgs(specs, { 1 }, 1), "facultatif absent")
	H.ok(Validator.checkArgs(specs, { 1, true }, 2), "complet")
	H.ok(not Validator.checkArgs(specs, {}, 0), "manquant")
	H.ok(not Validator.checkArgs(specs, { 1, true, 3 }, 3), "en trop")
	H.ok(not Validator.checkArgs({}, { nil, nil }, 2), "nil en trop compté via select('#')")
	H.ok(not Validator.checkArgs(specs, { 1, "oui" }, 2), "mauvais type")
end)

H.test("Vector3 (typeof injecté) : type, finitude, magnitude", function()
	local spec = { type = "Vector3", maxMagnitude = 100 }
	local function v(x, y, z)
		return { X = x, Y = y, Z = z, Magnitude = math.sqrt(x * x + y * y + z * z), __v = true }
	end
	local typeOf = function(x)
		return if type(x) == "table" and x.__v then "Vector3" else type(x)
	end
	H.ok(Validator.checkArg(spec, v(1, 2, 3), typeOf), "valide")
	H.ok(not Validator.checkArg(spec, v(0 / 0, 0, 0), typeOf), "NaN")
	H.ok(not Validator.checkArg(spec, v(1000, 0, 0), typeOf), "trop grand")
	H.ok(not Validator.checkArg(spec, { X = 1, Y = 2, Z = 3 }, typeOf), "table imitant un Vector3")
end)

H.test("remotes réelles : ClientPerfReport et SetLanguage rejettent les valeurs aberrantes", function()
	local perf = Defs.Definitions[Defs.Names.ClientPerfReport]
	H.ok(Validator.checkArgs(perf.args, { 60, 41, 80, 900, 3, 2, true }, 7), "rapport normal")
	H.ok(not Validator.checkArgs(perf.args, { 60, 41, 80, 900, 7, 2, true }, 7), "qualité hors 1..4")
	H.ok(not Validator.checkArgs(perf.args, { 60, 41, 80, 900, 3, 2.5, true }, 7), "limite de décor non entière")
	H.ok(not Validator.checkArgs(perf.args, { 1e9, 41, 80, 900, 3, 2, true }, 7), "fps absurde")
	H.ok(not Validator.checkArgs(perf.args, { 60, 0 / 0, 80, 900, 3, 2, true }, 7), "p10 NaN")
	H.ok(not Validator.checkArgs(perf.args, { 60, 41, 80, 900, 3, 2, "oui" }, 7), "tactile : booléen seulement")
	local lang = Defs.Definitions[Defs.Names.SetLanguage]
	H.ok(Validator.checkArgs(lang.args, { "de" }, 1), "langue ok")
	H.ok(not Validator.checkArgs(lang.args, { "zz" }, 1), "langue inconnue")
end)

H.test("RateLimiter : rafale max, recharge continue, clés indépendantes, oubli", function()
	local clock = H.clock(0)
	local rl = RateLimiter.new(clock.now)
	local rate = { max = 3, per = 3 }
	H.ok(rl:allow("1:A", rate) and rl:allow("1:A", rate) and rl:allow("1:A", rate), "rafale de 3")
	H.ok(not rl:allow("1:A", rate), "4e refusé")
	H.ok(rl:allow("2:A", rate), "autre joueur indépendant")
	clock.advance(1)
	H.ok(rl:allow("1:A", rate), "1 jeton rechargé après 1 s")
	H.ok(not rl:allow("1:A", rate), "puis refus")
	clock.advance(100)
	for _ = 1, 3 do
		H.ok(rl:allow("1:A", rate), "recharge plafonnée à max")
	end
	H.ok(not rl:allow("1:A", rate), "pas plus que max")
	rl:forgetPrefix("1:")
	H.eq(rl:size(), 1, "clés du joueur 1 oubliées")
end)

H.finish("remotes")
