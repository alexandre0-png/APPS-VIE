--!nocheck
-- Retour v123 : « le tuto bug » : le joueur restait sur le sol de secours du lobby quand son personnage arrivait apres le
-- depart automatique de l'entrainement (une seule tentative a 0,6 s). Le depart est maintenant reessaye jusqu'au succes.
local process = require("@lune/process")
local FakeServer = require("./lib/fakeserver")

local passed, failed = 0, 0
local function check(name, ok)
	if ok then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local function started(w, p)
	local n = 0
	for _, e in ipairs(w.events(p, "RunStarted")) do
		n += 1
	end
	return n
end

-- A. personnage present des la connexion : depart automatique, une seule course
do
	local w = FakeServer.new({ tutorial = true })
	local p = w.join(9101, "J9101")
	w.advance(3)
	check("personnage present : l'entrainement part tout seul", started(w, p) == 1)
	w.advance(3)
	check("personnage present : un seul depart", started(w, p) == 1)
end

-- B. personnage en retard (retire avant la 1re tentative, rendu 4 s plus tard)
do
	local w = FakeServer.new({ tutorial = true })
	local p = w.join(9102, "J9102")
	p.Character = nil
	w.advance(4)
	check("personnage absent : pas de depart (rien a lancer)", started(w, p) == 0)
	w.respawn(p)
	w.advance(3)
	check("personnage rendu en retard : l'entrainement part", started(w, p) >= 1)
	w.advance(3)
	check("personnage en retard : un seul depart actif", started(w, p) <= 2)
end

-- C. une erreur au premier depart (piste) : le depart est reessaye et reussit
do
	local fails = 1
	local w = FakeServer.new({
		tutorial = true,
		beforeBoot = function(world)
			local Track = world.module("Services/Track")
			local reset = Track.Reset
			Track.Reset = function(self, ...)
				if fails > 0 then
					fails -= 1
					error("panne simulee de la piste")
				end
				return reset(self, ...)
			end
		end,
	})
	local p = w.join(9103, "J9103")
	w.advance(5)
	check("erreur au depart : l'entrainement part au 2e essai", started(w, p) >= 1)
end

-- D. erreur qui se repete : le joueur est libere (hub), jamais bloque sur le sol de secours
do
	local w = FakeServer.new({
		tutorial = true,
		beforeBoot = function(world)
			local Track = world.module("Services/Track")
			local reset = Track.Reset
			Track.Reset = function(self, seed, weights, cfg, generator)
				if generator ~= nil then -- piste du tutoriel seulement (la piste normale reste creee au demarrage)
					error("panne simulee de la piste")
				end
				return reset(self, seed, weights, cfg, generator)
			end
		end,
	})
	local p = w.join(9104, "J9104")
	w.advance(10)
	check("erreur repetee : pas de course", started(w, p) == 0)
	local tut = w.events(p, "Tutorial")
	local last = tut[#tut] and tut[#tut][3]
	check("erreur repetee : tutoriel passe (joueur libere)", last ~= nil and (last.Finished == true or last.Step == 14))
	local hub = w.events(p, "Hub")
	local lastHub = hub[#hub] and hub[#hub][3]
	check("erreur repetee : retour au hub demande", lastHub ~= nil and lastHub.Enabled == true)
end

-- E. garde-fou client : le depart est redemande si l'entrainement ne part pas (lecture des sources)
do
	local fs = require("@lune/fs")
	local client = fs.readFile("src/StarterPlayer/StarterPlayerScripts/WildRushClient.client.lua")
	check(
		"client : garde-fou du depart de l'entrainement",
		client:find("function hubState.tutorialWatchdog", 1, true) ~= nil
	)
	check(
		"client : garde-fou appele avec la synchro du hub",
		client:find("hubState.tutorialWatchdog()", 1, true) ~= nil
	)
	check("client : au plus 6 demandes", client:find("(hubState.tutorialAsks or 0) < 6", 1, true) ~= nil)
end

print(string.format("tutorialretard : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
