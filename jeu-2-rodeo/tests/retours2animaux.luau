-- Tests Lune des retours v98 « animaux » : S9 (« NOUVEAU » au-dessus des especes pas encore capturees), S10 (allure par
-- espece : le zebre n'est plus trop rapide), S11 (pas d'annonce ni de recompense pour un animal deja possede).
-- S6 (zone d'acceptabilite) : hitbox.luau / reglesmort.luau ; S7 (introduction decalee) : refonteb.luau ;
-- S13 (colere) : refontebrun.luau / reglesmort.luau / catalogue_autres.luau.
local fs = require("@lune/fs")
local process = require("@lune/process")
local W = "../src/ReplicatedStorage/WildRush/"
local WildMotion = require(W .. "WildMotion")
local NewBadgeRules = require(W .. "NewBadgeRules")
local SpawnProgression = require(W .. "SpawnProgression")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

-- S10 : allure par espece, toujours dans l'enveloppe 20-45 % de la vitesse du joueur
do
	local C = WildMotion.CONFIG
	local envOk = true
	for id, b in pairs(WildMotion.SpeciesBand) do
		if not (b[1] >= C.FracMin and b[2] <= C.FracMax and b[1] < b[2]) then
			envOk = false
			print("  bande hors enveloppe : " .. id)
		end
	end
	check("S10 : chaque bande d'allure dans 20-45 %", envOk)
	local function mean(sp)
		local sum, n, lo, hi = 0, 0, math.huge, -math.huge
		for seed = 1, 400 do
			local st = WildMotion.newState(seed * 131, 0, -50, { Species = sp, SpeedRatio = 1.2 })
			sum += st.frac
			n += 1
			lo, hi = math.min(lo, st.frac), math.max(hi, st.frac)
		end
		return sum / n, lo, hi
	end
	local buf, bufLo = mean("Buffalo")
	local zeb, _, zebHi = mean("Zebra")
	local ost = mean("Ostrich")
	local ele = mean("Elephant")
	local gir = mean("Giraffe")
	print(
		("  allures moyennes : buffle %.3f, zebre %.3f, autruche %.3f, elephant %.3f, girafe %.3f"):format(
			buf,
			zeb,
			ost,
			ele,
			gir
		)
	)
	check("S10 : zebre plus lent que le buffle de reference", zeb < buf - 0.05)
	check("S10 : le zebre le plus rapide reste sous le buffle le plus lent + marge", zebHi <= bufLo + 0.02)
	check("S10 : autruche plus rapide que le buffle", ost > buf + 0.05)
	check("S10 : elephant et girafe (lourds) plus lents que le buffle", ele < buf and gir < buf)
	-- toutes especes de course (bande ou ancienne regle) : 20-45 %
	local allOk = true
	for id, e in pairs(SpawnProgression.Table) do
		if not e.Dormant then
			for seed = 1, 40 do
				local st = WildMotion.newState(seed * 7 + #id, 0, -50, { Species = id, SpeedRatio = 1.45 })
				if st.frac < C.FracMin - 1e-9 or st.frac > C.FracMax + 1e-9 then
					allOk = false
				end
			end
		end
	end
	check("S10 : toutes les especes de course entre 20 et 45 %", allOk)
	-- sans espece : ancienne regle inchangee (outils, tests historiques)
	local a = WildMotion.newState(42, 0, -50, { SpeedRatio = 1 })
	local b = WildMotion.newState(42, 0, -50)
	check("S10 : sans espece, ancienne regle (deterministe)", a.frac == b.frac)
	local track = fs.readFile("src/ServerScriptService/Services/Track.lua")
	check("S10 : la piste transmet l'espece a WildMotion", track:find("Species = a.Name", 1, true) ~= nil)
end

-- S9 : « NOUVEAU » au-dessus des especes pas encore capturees
do
	local owned = NewBadgeRules.ownedSet({ "Buffalo", 3, "Zebra" })
	check("S9 : ensemble des especes capturees", owned.Buffalo and owned.Zebra and not owned["3"])
	check("S9 : espece nouvelle = etiquette", NewBadgeRules.wanted("Elephant", owned, true))
	check("S9 : espece deja capturee = rien", not NewBadgeRules.wanted("Buffalo", owned, true))
	check(
		"S9 : collection pas encore recue = rien (jamais de faux NOUVEAU)",
		not NewBadgeRules.wanted("Elephant", {}, false)
	)
	check("S9 : jamais sur la monture du joueur", not NewBadgeRules.wanted("Elephant", owned, true, { Mount = true }))
	check(
		"S9 : jamais sur le fantome de la monture",
		not NewBadgeRules.wanted("Elephant", owned, true, { Runaway = true })
	)
	check("S9 : jamais sur le boss", not NewBadgeRules.wanted("Elephant", owned, true, { Boss = true }))
	check(
		"S9 : texte NOUVEAU en rouge",
		NewBadgeRules.TEXT == "NOUVEAU" and NewBadgeRules.COLOR[1] > 200 and NewBadgeRules.COLOR[2] < 80
	)
	check(
		"S9 : LOD : visible pres, coupe loin",
		NewBadgeRules.visibleAt(30) and not NewBadgeRules.visibleAt(500) and not NewBadgeRules.visibleAt(0 / 0)
	)
	local nb = fs.readFile("src/StarterPlayer/StarterPlayerScripts/NewBadge.lua")
	check(
		"S9 : une BillboardGui par animal, detruite avec lui",
		nb:find("bb:Destroy()", 1, true) ~= nil and nb:find("inside(model, folder)", 1, true) ~= nil
	)
	check(
		"S9 : distance maximale (LOD) posee sur l'etiquette",
		nb:find("bb.MaxDistance = Rules.MaxDistance", 1, true) ~= nil
	)
	check("S9 : aucun marqueur « ! » ni « ? »", not nb:find('"!"', 1, true) and not nb:find('"?"', 1, true))
	check("S9 : aucun RemoteEvent (pas de cout reseau)", not nb:find("Remote", 1, true))
	local client = fs.readFile("src/StarterPlayer/StarterPlayerScripts/WildRushClient.client.lua")
	check(
		"S9 : collection transmise a l'etiquette (Progress)",
		client:find(".setOwned(data.Discovered, data.Variants)", 1, true) ~= nil -- + variantes (enclos-clic D2a)
	)
	check(
		"S9 : capture = plus d'etiquette sur l'espece",
		client:find(".markOwned(data.Animal, data.VariantId)", 1, true) ~= nil
	)
end

-- S11 : animal deja possede : ni annonce, ni toast, ni recompense
do
	local client = fs.readFile("src/StarterPlayer/StarterPlayerScripts/WildRushClient.client.lua")
	local raceFx = fs.readFile("src/StarterPlayer/StarterPlayerScripts/RaceFX.lua")
	check(
		"S11 : regle d'annonce = nouveaute seulement",
		raceFx:find("data.NewSpecies == true or data.New == true", 1, true) ~= nil
	)
	local i = client:find('elseif action == "Captured" then', 1, true)
	local j = client:find('elseif action == "CrateHit" then', 1, true)
	local block = i and j and client:sub(i, j) or ""
	check(
		"S11 : annonce, son et toast sous la condition de nouveaute",
		block:find("if RaceFX.shouldAnnounce(data) then", 1, true) ~= nil
	)
	local cond = block:find("if RaceFX.shouldAnnounce(data) then", 1, true) or 0
	local before = block:sub(1, cond)
	check(
		"S11 : rien d'annonce avant la condition",
		not before:find("Announce", 1, true)
			and not before:find("toast.Show", 1, true)
			and not before:find('playSound("Capture")', 1, true)
	)
	check("S11 : le cercle se termine toujours", before:find("tameRing:Complete()", 1, true) ~= nil)
	local server = fs.readFile("src/ServerScriptService/WildRushServer.server.lua")
	check(
		"S11 : aucune piece pour un animal deja possede",
		server:find("reward = isNew and Economy.CAPTURE_COINS or 0", 1, true) ~= nil
	)
	check(
		"S11 : aucune XP pour un animal deja possede",
		server:find("Progress.addCapture(player, rides, name, reward, run.ProgIsland, not isNew)", 1, true) ~= nil
	)
	local progress = fs.readFile("src/ServerScriptService/Services/Progress.lua")
	check("S11 : XP de capture seulement pour une nouveaute", progress:find("if not known then", 1, true) ~= nil)
end

print(string.format("retours2animaux : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
