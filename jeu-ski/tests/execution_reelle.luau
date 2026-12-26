-- Exécution émulée complète (tools/emu, docs/EXECUTION-REELLE.md) : arbre Rojo réel, scripts serveur puis client dans l'ordre
-- de Roblox, réplication différée, streaming, temps virtuel. Scénario : serveur vide, 1 joueur rejoint, 90 s simulées, marche
-- au village, remontée, descente, chaque écran, départ. Échec sur toute erreur de script, sur tout élément du rapport [Monde]
-- non construit, et sur toute étape du scénario en défaut. Durée : 2 à 3 minutes (le monde entier est réellement construit).
-- Ce test simule Roblox : il ne remplace pas un test dans Studio.
local H = require("./lib/harness")
local S = require("../tools/emu/scenario")

local report = S.run({})

H.test("émulation : aucune erreur de script (serveur et client)", function()
	for _, e in report.errors do
		print(("  [%.1f][%s] %s ×%d : %s"):format(e.t, e.peer, e.script, e.count, e.text))
	end
	H.eq(#report.errors, 0)
end)

H.test("émulation : monde construit et visible du client (rapport [Monde], village, remontées, forêt, piquets)", function()
	local bad = {}
	for _, s in report.steps do
		if
			not s.ok and (string.find(s.name, "[Monde]", 1, true) or string.find(s.name, "serveur :", 1, true) or string.find(s.name, "client :", 1, true) or string.find(s.name, "joueur :", 1, true))
		then
			table.insert(bad, s.name .. " — " .. s.detail)
		end
	end
	for _, b in bad do
		print("  ✗ " .. b)
	end
	H.eq(#bad, 0)
end)

H.test("émulation : scénario joueur complet (village, remontée, descente, écrans, départ)", function()
	if #report.problems > 0 then
		S.print(report)
	end
	H.eq(#report.problems, 0)
	H.ok(#report.steps >= 30, "scénario tronqué : " .. #report.steps .. " étapes")
end)

H.test("émulation : aucun WaitForChild bloqué, aucun rendu de main > 1 s hors construction du monde", function()
	H.eq(#report.blockedWaits, 0)
end)

H.finish("execution_reelle")
