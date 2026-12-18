--!nocheck
-- Robustesse du serveur (audit final D) : chaque scenario execute le VRAI script serveur sur le faux runtime
-- (tests/lib/fakeserver.luau) et injecte une panne (erreur de module, echec de creation, requete au mauvais moment).
-- Limite : faux runtime (pas de physique, de replication ni de vrai DataStore) ; voir la note IMPL-ROBUSTESSE-SERVEUR.
local process = require("@lune/process")
local FakeServer = require("./lib/fakeserver")

local passed, failed = 0, 0
local function check(name, cond)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local function startRun(w, p)
	w.advance(1.1) -- GameConfig.RunStartCooldown
	w.fire(w.Remotes.Run, p)
	w.advance(0.3)
	return #w.events(p, "RunStarted")
end

-- 1. endRun protege : une erreur dans le calcul des recompenses n'empeche ni RunEnded, ni la sauvegarde, ni le nettoyage
do
	local w = FakeServer.new()
	local Progress = w.module("Services/Progress")
	local DataService = w.module("Services/DataService")
	local a = w.join(5001, "Ana")
	w.advance(1)
	check("1 : course demarree", startRun(w, a) == 1)
	local realOnRunEnd = Progress.onRunEnd
	Progress.onRunEnd = function()
		error("panne injectee dans le calcul des recompenses")
	end
	-- (a) reapparition du personnage en course : endRun(run, "Respawn")
	w.respawn(a)
	w.advance(0.5)
	local ended = w.events(a, "RunEnded")
	check("1a : RunEnded envoye malgre l'erreur de recompense", #ended == 1)
	check(
		"1a : valeurs de repli lisibles",
		ended[1] ~= nil and type(ended[1][3].Distance) == "number" and type(ended[1][3].Breakdown) == "table"
	)
	check("1a : une nouvelle course demarre ensuite", startRun(w, a) == 2)
	-- (b) erreur de course (Heartbeat) puis erreur de recompense : endRun(run, "Error") termine quand meme
	local Track = w.module("Services/Track")
	local realUpdate = Track.Update
	Track.Update = function()
		error("panne injectee dans la piste")
	end
	w.advance(0.3)
	Track.Update = realUpdate
	check("1b : RunEnded envoye apres une erreur de course", #w.events(a, "RunEnded") == 2)
	check("1b : une nouvelle course demarre ensuite", startRun(w, a) == 3)
	-- (c) depart en pleine course : sauvegarde, verrou, slot et piste liberes malgre l'erreur
	local writesBefore = w.dsWrites()
	local errorsBefore = w.threadErrors()
	w.leave(a)
	w.advance(2)
	check("1c : aucune erreur non rattrapee au depart", w.threadErrors() == errorsBefore)
	check("1c : sauvegarde finale ecrite", w.dsWrites() > writesBefore)
	check("1c : piste detruite", w.trackFolder(a) == nil)
	check("1c : profil oublie", DataService.get(a) == nil)
	Progress.onRunEnd = realOnRunEnd
	local a2 = w.join(5001, "Ana")
	w.advance(1.5)
	local prof = DataService.get(a2)
	check(
		"1c : verrou rendu (reconnexion acceptee)",
		prof ~= nil and prof.Loaded and not prof.LockBusy and not prof.Failed
	)
	check("1c : slot libere (piste recreee)", w.trackFolder(a2) ~= nil)
end

-- 2. echec de creation de la piste (newRun) : seconde tentative apres 1 s, puis expulsion avec un message clair
local function countTracks(w, p)
	local n = 0
	for _, c in ipairs(w.workspace.WildRushWorld.Tracks:GetChildren()) do
		if c.Name == tostring(p.UserId) then
			n += 1
		end
	end
	return n
end
do
	-- (a) echoue une fois puis reussit
	local w = FakeServer.new()
	local Track = w.module("Services/Track")
	local realReset = Track.Reset
	local calls = 0
	-- panne APRES la creation du dossier de piste et du canon (comme un modele importe non conforme dans addAnimal)
	Track.Reset = function(self, ...)
		calls += 1
		if calls == 1 then
			error("panne injectee dans Track.new (Reset)")
		end
		return realReset(self, ...)
	end
	local b = w.join(5101, "Bea")
	w.advance(0.5)
	check("2a : rien de charge pendant l'attente", #w.events(b, "Loaded") == 0)
	w.advance(2)
	check("2a : seconde tentative faite", calls >= 2)
	check("2a : profil charge (Loaded)", #w.events(b, "Loaded") >= 1)
	check("2a : une seule piste", countTracks(w, b) == 1)
	check("2a : pas d'expulsion", #w.kicks == 0)
	check("2a : une course demarre", startRun(w, b) == 1)
	check("2a : aucune erreur non rattrapee", w.threadErrors() == 0)
	Track.Reset = realReset
end
do
	-- (b) echoue toujours : expulsion avec message, aucune piste ni slot laisse
	local w = FakeServer.new()
	local Track = w.module("Services/Track")
	local calls = 0
	Track.new = function()
		calls += 1
		error("panne injectee permanente")
	end
	local c = w.join(5102, "Cid")
	w.advance(3)
	check("2b : deux tentatives seulement", calls == 2)
	check("2b : joueur expulse", #w.kicks == 1 and w.kicks[1].Player == c)
	check(
		"2b : message clair",
		w.kicks[1] ~= nil and type(w.kicks[1].Message) == "string" and w.kicks[1].Message:find("eco", 1, true) ~= nil
	)
	check("2b : aucune piste", countTracks(w, c) == 0)
	check("2b : aucune erreur non rattrapee", w.threadErrors() == 0)
end

-- 3. BoatFactory.build en erreur : bateau de secours, Hub et Loaded envoyes dans tous les cas
do
	local w = FakeServer.new({ zooPaused = false })
	local BoatFactory = w.module("Services/BoatFactory")
	local realBuild = BoatFactory.build
	BoatFactory.build = function()
		error("panne injectee dans BoatFactory.build")
	end
	local d = w.join(5201, "Dan")
	w.advance(2)
	local boat = w.workspace.WildRushWorld.Hubs:FindFirstChild("Boat5201")
	check("3 : Loaded envoye", #w.events(d, "Loaded") >= 1)
	check("3 : joueur au hub (Hub Enabled)", #w.events(d, "Hub") >= 1 and w.events(d, "Hub")[1][3].Enabled == true)
	check("3 : bateau de secours pose", boat ~= nil and boat:GetAttribute("BoatSource") == "fallback")
	local loadedBefore = #w.events(d, "Loaded")
	w.respawn(d)
	w.advance(1)
	check("3 : reapparition : Loaded renvoye", #w.events(d, "Loaded") > loadedBefore)
	check("3 : aucune erreur non rattrapee", w.threadErrors() == 0)
	-- la construction refonctionne : la prochaine entree au hub reconstruit le vrai bateau (plan toujours a refaire)
	BoatFactory.build = realBuild
	w.advance(0.5)
	w.fire(w.Remotes.HubEnter, d)
	w.advance(1)
	local rebuilt = w.workspace.WildRushWorld.Hubs:FindFirstChild("Boat5201")
	check("3 : vrai bateau reconstruit ensuite", rebuilt ~= nil and rebuilt:GetAttribute("BoatSource") ~= "fallback")
	check("3 : la course reste lancable", startRun(w, d) == 1)
end

-- 4. aucun geste de course pendant l'offre de seconde chance (course gelee)
do
	local w = FakeServer.new()
	local DS = "WildRush_PlayerData_V2"
	w.dsData[DS] = w.dsData[DS] or {}
	w.dsData[DS]["Player_5301"] = { Version = 2, Coins = 2500, BestDistance = 0, ZoneUnlocked = { "Savanna" } }
	local e = w.join(5301, "Eve")
	w.advance(1.5)
	-- piste vide pour ce joueur : le saut libre se termine par une retombee sans animal (defaite Missed -> offre)
	local Track = w.module("Services/Track")
	local realLive = Track.LiveSegments
	Track.LiveSegments = function(self)
		if self.Player ~= e then
			return realLive(self)
		end
		local out = {}
		for _ in ipairs(realLive(self)) do
			table.insert(out, { Animals = {}, Obstacles = {}, Crates = {} })
		end
		return out
	end
	check("4 : course demarree", startRun(w, e) == 1)
	w.advance(2)
	local tries = 0
	while tries < 40 and #w.events(e, "ReviveOffer") == 0 and #w.events(e, "RunEnded") == 0 do
		tries += 1
		w.fire(w.Remotes.Jump, e)
		w.advance(2.5)
	end
	check("4 : offre de seconde chance affichee", #w.events(e, "ReviveOffer") == 1)
	w.advance(1) -- delai apres atterrissage ecoule, offre toujours ouverte
	local leaps = #w.events(e, "Leap")
	w.fire(w.Remotes.Jump, e)
	w.fire(w.Remotes.Tame, e, true)
	w.fire(w.Remotes.Tame, e, false)
	w.fire(w.Remotes.Tame, e, true)
	w.fire(w.Remotes.Move, e, 1)
	w.advance(0.2)
	check("4 : ni Espace ni lasso ne font sauter pendant l'offre", #w.events(e, "Leap") == leaps)
	check("4 : offre toujours ouverte, pas de fin", #w.events(e, "RunEnded") == 0)
	-- seconde chance en pieces : la course reprend, le saut redevient possible
	w.fire(w.Remotes.Tame, e, false)
	w.fire(w.Remotes.Run, e, "ReviveCoins")
	w.advance(1.5)
	w.fire(w.Remotes.Jump, e)
	w.advance(0.1)
	check("4 : apres la seconde chance, le saut refonctionne", #w.events(e, "Leap") > leaps)
	Track.LiveSegments = realLive
end

-- 5. caches de modeles bornes (LRU) et purges en fin de course ; 11. mise a l'echelle d'un animal importe protegee
do
	local ModelCache = require("../src/ServerScriptService/Services/ModelCache")
	local function fake(name)
		return {
			Name = name,
			Destroy = function(self)
				self.Dead = true
			end,
		}
	end
	local c = ModelCache.new(3)
	local m = {}
	for i = 1, 5 do
		m[i] = fake("m" .. i)
		c:put("k" .. i, m[i])
		c:trim({ [m[1]] = true })
	end
	check("5 : LRU borne a 3", c:count() == 3)
	check("5 : modele garde jamais evince", not m[1].Dead and c:get("k1") == m[1])
	check(
		"5 : plus anciens non gardes evinces et detruits",
		m[2].Dead and m[3].Dead and not m[4].Dead and not m[5].Dead
	)
	c:get("k4") -- k4 devient recent : k5 est le plus ancien non garde
	c:put("k6", fake("m6"))
	c:trim({ [m[1]] = true })
	check("5 : l'acces rafraichit (LRU)", m[5].Dead and not m[4].Dead)
	c:purge({ [m[4]] = true })
	check("5 : purge = tout sauf le garde", c:count() == 1 and not m[4].Dead and m[1].Dead)
	c:clear()
	check("5 : clear detruit tout", c:count() == 0 and m[4].Dead)
end
do
	local w = FakeServer.new()
	local Track = w.module("Services/Track")
	local tracks = {}
	local realNew = Track.new
	Track.new = function(player, ...)
		local t = realNew(player, ...)
		tracks[player] = t
		return t
	end
	local f = w.join(5401, "Flo")
	w.advance(1)
	local t = tracks[f]
	check("5 : piste capturee", t ~= nil)
	-- longue session simulee : 40 courses (graines differentes = variantes differentes), chacune parcourue sur 1,5 km
	local maxPerSlot, ok = 0, true
	for run = 1, 40 do
		t:Reset(7000 + run * 131)
		for z = 0, -1500, -40 do
			t:Update(z)
		end
		for _, slot in ipairs(t.Slots) do
			maxPerSlot = math.max(maxPerSlot, slot.AnimalCache:count())
			for _, a in ipairs(slot.Seg and slot.Seg.Animals or {}) do
				if a.Model and (a.Model.Parent ~= slot.Folder or rawget(a.Model, "_destroyed")) then
					ok = false -- un animal du segment pose doit rester en scene
				end
			end
		end
	end
	check("5 : cache d'animaux borne par slot (" .. maxPerSlot .. ")", maxPerSlot <= Track.ANIMAL_CACHE_PER_SLOT)
	check("5 : animaux des segments poses intacts apres eviction", ok)
	-- fin de course : seuls les modeles des segments poses restent en cache
	check("5 : course demarree", startRun(w, f) == 1)
	w.respawn(f)
	w.advance(0.5)
	local live = 0
	for _, slot in ipairs(t.Slots) do
		for _, a in ipairs(slot.Seg and slot.Seg.Animals or {}) do
			if a.Model then
				live += 1
			end
		end
	end
	check("5 : fin de course : cache purge (hors scene)", #w.events(f, "RunEnded") == 1 and t:CachedAnimals() <= live)
	check("5 : aucune erreur", w.threadErrors() == 0)
	Track.new = realNew
end
do
	-- 11 : un asset animal publie sans Model racine (BasePart) : forme procedurale, aucune erreur
	local w = FakeServer.new()
	local AssetLoader = w.module("Services/AssetLoader")
	local Assets = w.module("WildRush/Assets")
	local animalIds = {}
	for _, id in pairs(Assets.Animals) do
		animalIds[id] = true
	end
	local realClone = AssetLoader.clone
	AssetLoader.clone = function(id)
		if animalIds[id] then
			return w.Instance.new("Part") -- ni GetExtentsSize ni ScaleTo
		end
		return realClone(id)
	end
	local g = w.join(5402, "Gus")
	w.advance(1.5)
	check("11 : piste creee malgre l'asset non conforme", w.trackFolder(g) ~= nil and #w.kicks == 0)
	check("11 : course jouable", startRun(w, g) == 1)
	w.advance(3)
	local procedural, broken = 0, 0
	for _, d in ipairs(w.trackFolder(g):GetDescendants()) do
		if d:GetAttribute("AnimalName") then
			if d.ClassName == "Model" then
				procedural += 1
			else
				broken += 1
			end
		end
	end
	check("11 : animaux en forme procedurale (aucun asset non conforme pose)", procedural > 0 and broken == 0)
	check("11 : aucune erreur", w.threadErrors() == 0 and #w.events(g, "RunEnded") == 0)
	AssetLoader.clone = realClone
end

-- 6. collection : toutes les variantes du catalogue tiennent dans le profil (sanitize, fusion, capture serveur)
do
	local Profile = require("../src/ReplicatedStorage/WildRush/Profile")
	local SaveMerge = require("../src/ReplicatedStorage/WildRush/SaveMerge")
	local Variants = require("../src/ReplicatedStorage/WildRush/Variants")
	local Dex = require("../src/ReplicatedStorage/WildRush/Dex")
	local ids, species = {}, {}
	for id, v in pairs(Variants.ById) do
		table.insert(ids, id)
		species[v.Species] = true
	end
	table.sort(ids)
	local speciesList = {}
	for sp in pairs(species) do
		table.insert(speciesList, sp)
	end
	check("6 : marge au-dessus du catalogue (" .. #ids .. " variantes)", Profile.MAX_VARIANTS >= #ids * 1.5)
	check("6 : especes du Dex sous MAX_LIST", #Dex.Species <= Profile.MAX_LIST)
	local clean = Profile.sanitize({ Variants = ids, Discovered = speciesList })
	local kept = {}
	for _, id in ipairs(clean.Variants) do
		kept[id] = true
	end
	local all = true
	for _, id in ipairs(ids) do
		all = all and kept[id] == true
	end
	check("6 : sanitize garde toutes les variantes", all)
	-- fusion : moitie sauvegardee ici, moitie deja stockee ailleurs -> union complete
	local mine, stored = {}, {}
	for i, id in ipairs(ids) do
		table.insert(i % 2 == 0 and mine or stored, id)
	end
	local merged =
		SaveMerge.merge(Profile, Profile.sanitize({ Variants = mine }), Profile.sanitize({ Variants = stored }))
	local got = {}
	for _, id in ipairs(merged and merged.Variants or {}) do
		got[id] = true
	end
	local allMerged = true
	for _, id in ipairs(ids) do
		allMerged = allMerged and got[id] == true
	end
	check("6 : fusion de sauvegarde garde toutes les variantes", allMerged)
	local many = {}
	for i = 1, 400 do
		many[i] = "Fake_" .. i
	end
	check("6 : liste toujours bornee", #Profile.sanitize({ Variants = many }).Variants <= Profile.MAX_VARIANTS)
end

-- 7a. HubEnter pendant une course : aucune visite ; pendant la construction du bateau : une seule reconstruction
do
	local w = FakeServer.new({ zooPaused = false })
	local DataService = w.module("Services/DataService")
	local BoatFactory = w.module("Services/BoatFactory")
	local h = w.join(5501, "Hal")
	w.advance(2)
	check("7a : course demarree", startRun(w, h) == 1)
	local visits = DataService.data(h).Visits or 0
	for _ = 1, 4 do
		w.fire(w.Remotes.HubEnter, h)
		w.advance(0.25)
	end
	check("7a : aucune visite comptee pendant la course", (DataService.data(h).Visits or 0) == visits)
	-- fin de course puis spam de HubEnter pendant une construction lente du bateau
	w.respawn(h)
	w.advance(1.5)
	local realBuild = BoatFactory.build
	local builds = 0
	BoatFactory.build = function(...)
		builds += 1
		w.task.wait(0.6)
		return realBuild(...)
	end
	w.advance(0.3)
	builds = 0
	local visits2 = DataService.data(h).Visits or 0
	-- sortie du hub simulee : course puis fin, pour que HubEnter compte une vraie entree
	check("7a : seconde course", startRun(w, h) == 2)
	local ZooService = w.module("Services/ZooService")
	local realHandle = ZooService.handle
	ZooService.handle = function()
		return { ok = true } -- amelioration acceptee : le bateau est a reconstruire
	end
	w.fire(w.Remotes.ZooAction, h, { action = "upgrade" })
	ZooService.handle = realHandle
	builds = 0
	w.respawn(h) -- reapparition : retour au hub (une construction lente)
	w.advance(0.1)
	for _ = 1, 4 do
		w.fire(w.Remotes.HubEnter, h)
		w.advance(0.21)
	end
	w.advance(2)
	check("7a : une seule reconstruction pendant la construction (" .. builds .. ")", builds <= 1)
	check("7a : au plus une visite pour ce retour", (DataService.data(h).Visits or 0) - visits2 <= 1)
	BoatFactory.build = realBuild
	check("7a : aucune erreur", w.threadErrors() == 0)
end

-- 7b. JOUER puis ZOO tout de suite : la course ne part jamais sur une piste retiree de la scene
do
	local w = FakeServer.new({ zooPaused = false })
	local Track = w.module("Services/Track")
	local ZooService = w.module("Services/ZooService")
	local i = w.join(5502, "Ivy")
	w.advance(2)
	local realReset = Track.Reset
	Track.Reset = function(self, ...)
		w.task.wait(0.5) -- premier chargement d'un modele (AssetLoader) pendant le depart
		return realReset(self, ...)
	end
	local realHandle = ZooService.handle
	ZooService.handle = function()
		return { ok = true } -- amelioration acceptee : le bateau est a reconstruire
	end
	w.advance(1.1)
	w.fire(w.Remotes.Run, i)
	w.advance(0.1)
	w.fire(w.Remotes.ZooAction, i, { action = "upgrade" })
	w.fire(w.Remotes.HubEnter, i)
	w.advance(2)
	Track.Reset = realReset
	ZooService.handle = realHandle
	local started = w.events(i, "RunStarted")
	check("7b : course demarree", #started == 1)
	check("7b : piste dans la scene pendant la course", w.trackFolder(i) ~= nil)
	local lastHub = w.events(i, "Hub")
	check("7b : dernier etat = hors hub", lastHub[#lastHub] ~= nil and lastHub[#lastHub][3].Enabled == false)
	-- apres la course, le hub refonctionne
	w.respawn(i)
	w.advance(1.5)
	lastHub = w.events(i, "Hub")
	check("7b : retour au hub ensuite", lastHub[#lastHub][3].Enabled == true)
	check("7b : aucune erreur", w.threadErrors() == 0)
end

-- 7c. accords Robux non confirmes ecrits : oublies au depart du joueur (Purchases.forgetDeferred)
do
	local Purchases = require("../src/ReplicatedStorage/WildRush/Purchases")
	local ShopCatalog = require("../src/ReplicatedStorage/WildRush/ShopCatalog")
	local revive
	for _, p in ipairs(ShopCatalog.Products) do
		if p.Key == "Revive" then
			revive = p
		end
	end
	local data = { Coins = 0, Revives = 0, Receipts = {} }
	local deps = {
		dataOf = function()
			return data
		end,
		save = function()
			return false -- ecriture en echec
		end,
	}
	local r = Purchases.process({ PlayerId = 77, ProductId = revive.Id, PurchaseId = "rb-1" }, deps)
	check("7c : ecriture en echec -> NotProcessedYet", r == "NotProcessedYet")
	check("7c : accord en memoire suivi", Purchases.unsavedCount(77) == 1)
	Purchases.forgetDeferred(77)
	check("7c : oublie au depart", Purchases.unsavedCount(77) == 0)
end

-- 7d. profil en echec (lecture DataStore ratee) : aucun achat Robux accorde en memoire
do
	local w = FakeServer.new()
	w.setDsFailName("WildRush_PlayerData_V2")
	local DataService = w.module("Services/DataService")
	local ShopCatalog = w.module("WildRush/ShopCatalog")
	local j = w.join(5503, "Jo")
	w.advance(60) -- tous les essais de lecture echouent
	w.setDsFailName(nil)
	w.advance(0.5)
	local prof = DataService.get(j)
	check("7d : profil en echec", prof ~= nil and prof.Failed == true)
	local revive
	for _, p in ipairs(ShopCatalog.Products) do
		if p.Key == "Revive" then
			revive = p
		end
	end
	local before = prof and prof.Data.Revives or 0
	local decision = w.Marketplace.ProcessReceipt({ PlayerId = 5503, ProductId = revive.Id, PurchaseId = "rb-fail-1" })
	check("7d : recu non confirme", tostring(decision):find("NotProcessedYet", 1, true) ~= nil)
	check("7d : rien accorde en memoire", (prof and prof.Data.Revives or 0) == before)
end

-- 7e. code mort retire : stepFall (run.Fall n'est jamais renseigne)
do
	local fs = require("@lune/fs")
	local src = fs.readFile("src/ServerScriptService/WildRushServer.server.lua")
	check("7e : stepFall supprime", src:find("stepFall", 1, true) == nil)
end

print(string.format("robustesse : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
