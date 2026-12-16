-- Harnais de tests minimal pour Lune : test(nom, fn), assertions, horloge factice, bilan et code de sortie.
local process = require("@lune/process")

local H = {}
local passed, failed = 0, 0
local failures = {}

function H.test(name: string, fn)
	local ok, err = pcall(fn)
	if ok then
		passed += 1
	else
		failed += 1
		table.insert(failures, name .. " : " .. tostring(err))
		print("  ECHEC " .. name .. " : " .. tostring(err))
	end
end

-- Défaut connu, attribué à une session propriétaire et suivi dans docs/REGISTRE.md : le test s'exécute à chaque
-- passage et s'affiche, sans faire échouer la suite (l'intégration reste utilisable par les autres sessions).
-- Quand le défaut est corrigé, le test passe : il est signalé pour être remis en H.test.
local known = 0
function H.known(owner: string, name: string, fn)
	local ok, err = pcall(fn)
	if ok then
		print("  DÉFAUT CORRIGÉ (" .. owner .. ") : " .. name .. " -> repasser en H.test")
		passed += 1
	else
		known += 1
		print("  DÉFAUT CONNU (" .. owner .. ") : " .. name .. " : " .. tostring(err))
	end
end

function H.ok(cond: any, msg: string?)
	if not cond then
		error(msg or "condition fausse", 2)
	end
end

function H.eq(actual: any, expected: any, msg: string?)
	if actual ~= expected then
		error(string.format("%s : attendu %s, obtenu %s", msg or "égalité", tostring(expected), tostring(actual)), 2)
	end
end

-- Horloge factice : now() et wait(s) qui avance le temps (et mémorise les attentes).
function H.clock(start: number?)
	local c = { t = start or 1000000, waits = {} }
	function c.now()
		return c.t
	end
	function c.wait(s)
		table.insert(c.waits, s)
		c.t += s
	end
	function c.advance(s)
		c.t += s
	end
	return c
end

function H.finish(suite: string)
	print(string.format("[%s] %d réussis, %d échoués%s", suite, passed, failed, if known > 0 then string.format(", %d défauts connus", known) else ""))
	if failed > 0 then
		process.exit(1)
	end
end

return H
