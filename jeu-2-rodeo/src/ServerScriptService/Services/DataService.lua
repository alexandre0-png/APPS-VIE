-- DataService : chargement et sauvegarde des profils WILD RUSH (DataStore "WildRush_PlayerData_V2").
-- Logique de schema/migration : Profile (pure). Reessais : SaveRetry (pure). Ici : adaptateur DataStore, verrou et boucle.
-- Regles : un profil dont le chargement a echoue n'est JAMAIS ecrit ; une version future n'est jamais ecrasee ;
-- une seule ecriture a la fois par joueur ; sauvegarde a la fin de course, au depart, a l'arret serveur et toutes les 60 s.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WildRush = ReplicatedStorage:WaitForChild("WildRush")
local GameConfig = require(WildRush:WaitForChild("GameConfig"))
local Profile = require(WildRush:WaitForChild("Profile"))
local SaveRetry = require(WildRush:WaitForChild("SaveRetry"))
local SaveMerge = require(WildRush:WaitForChild("SaveMerge"))
local SessionLock = require(WildRush:WaitForChild("SessionLock"))
local LockGuard = require(WildRush:WaitForChild("LockGuard"))
local TestUnlock = require(WildRush:WaitForChild("TestUnlock"))
local Dex = require(WildRush:WaitForChild("Dex"))
local Variants = require(WildRush:WaitForChild("Variants"))
local Hub = require(WildRush:WaitForChild("Hub"))
local Skins = require(WildRush:WaitForChild("Skins"))
local LionBoss = require(WildRush:WaitForChild("LionBoss"))
local StudioFallback = require(WildRush:WaitForChild("StudioFallback"))

local SaveCfg = GameConfig.Save

local DataService = {}

local beforeSave = nil -- hook : ecrit les etats de session (Zoo, Missions) dans le profil avant l'instantane
local onLockRecovered = nil -- hook : verrou repris apres un gel (recus en attente, niveaux a verser)

local profiles = {} -- [player] = { Data, Status, Loaded, Failed, Dirty, Saving, Reason }

local store = nil
local legacyStore = nil
local storeError = nil
do
	local ok, err = pcall(function()
		store = DataStoreService:GetDataStore(SaveCfg.StoreName)
		legacyStore = DataStoreService:GetDataStore(SaveCfg.LegacyStoreName)
	end)
	if not ok then
		storeError = tostring(err)
		warn("[WildRush] DataStore indisponible :", storeError)
	end
end

-- Verrou de session (MemoryStore) : un joueur n'est actif que sur un serveur a la fois (anti double depense).
-- Le verrou est APPLIQUE par LockGuard : sans verrou detenu et confirme, credits et recompenses sont geles
-- (DataService.canCredit). MemoryStore en panne : mode degrade (gel + reessais, jamais d'expulsion de masse).
-- Verrou pris par un autre serveur : gel, reprise avec backoff, puis derniere sauvegarde (delta) et expulsion.
-- Un verrou par profil (jeton JobId:sessionId) : la liberation asynchrone d'une ancienne session ne peut pas supprimer
-- le verrou d'une nouvelle session du meme joueur sur le meme serveur (reconnexion en moins d'une seconde).
local lockAdapter = nil
local sessionCounter = 0
local writeCounter = 0
-- Cree l'adaptateur MemoryStore (une seule fois reussie). Appele au demarrage puis, tant qu'il manque, par le LockGuard
-- de chaque profil (reessais bornes toutes les ADAPTER_RETRY s) : un MemoryStore indisponible au demarrage ne laisse
-- plus les joueurs « degraded » a vie.
local function ensureLockAdapter()
	if lockAdapter then
		return true
	end
	local ok, err = pcall(function()
		local map = game:GetService("MemoryStoreService"):GetHashMap("WildRush_SessionLock_V1")
		lockAdapter = {
			update = function(_, key, transform, ttl)
				return map:UpdateAsync(key, transform, ttl)
			end,
			get = function(_, key)
				return map:GetAsync(key)
			end,
			remove = function(_, key)
				map:RemoveAsync(key)
			end,
		}
	end)
	if not ok then
		lockAdapter = nil
		warn(
			"[WildRush] MemoryStore indisponible, verrou de session desactive (nouvel essai plus tard) :",
			tostring(err)
		)
	end
	return lockAdapter ~= nil
end
ensureLockAdapter()

-- Verrou propre a un profil : jeton unique (JobId:horodatage-compteur).
local function newLock()
	sessionCounter += 1
	local token = ("%s:%d-%d"):format(tostring(game.JobId), os.time(), sessionCounter)
	return SessionLock.new(lockAdapter, token, { now = os.time, wait = task.wait })
end

-- Libere le verrou de ce joueur (une seule fois) ; sans effet si le verrou n'etait pas pris par ce profil.
local function releaseLock(userId, profile)
	if profile and profile.Guard then
		profile.LockReleased = true -- la surveillance ne reprend plus jamais ce verrou
		profile.Guard:stop()
	end
	if lockAdapter and profile and profile.LockHeld and profile.Lock then
		profile.LockHeld = false
		local ok = profile.Lock:release(tostring(userId))
		if not ok then
			warn("[WildRush] liberation du verrou de session impossible (il expirera seul)")
		end
	end
end

local function keyFor(userId)
	return "Player_" .. userId
end

-- Mode test Studio : la lecture du profil a echoue ET nous sommes dans Studio (RunService:IsStudio() == true) :
-- profil temporaire en memoire, jamais ecrit, non « Failed ». Hors Studio : retourne false et ne change rien.
local function tryStudioFallback(profile, player, userId, why)
	if not StudioFallback.shouldUse(game:GetService("RunService")) then
		return false
	end
	releaseLock(userId, profile) -- pas de verrou de session ni de surveillance pour un profil temporaire
	profile.Data = Profile.default()
	StudioFallback.apply(profile)
	warn(
		("[WildRush] %s : %s. %s (profil temporaire en memoire, jamais ecrit)"):format(
			player.Name,
			tostring(why),
			StudioFallback.BANNER
		)
	)
	return true
end

-- Lecture : dans Studio, inutile d'attendre 15 s de reessais avant le profil temporaire (acces API refuse).
local function loadOptions()
	if StudioFallback.isStudio(game:GetService("RunService")) then
		return {
			attempts = 2,
			delay = function()
				return 0.5
			end,
			wait = task.wait,
		}
	end
	return {
		attempts = SaveCfg.Attempts,
		delay = SaveRetry.backoff(SaveCfg.BaseDelay, SaveCfg.MaxDelay),
		wait = task.wait,
	}
end

local function retryOptions()
	return {
		attempts = SaveCfg.Attempts,
		delay = SaveRetry.backoff(SaveCfg.BaseDelay, SaveCfg.MaxDelay),
		wait = task.wait,
	}
end

-- Adaptateur lecture : GetAsync.
local function readerFor(ds)
	return {
		load = function(_, key)
			return ds:GetAsync(key)
		end,
	}
end

-- Adaptateur ecriture : UpdateAsync + fusion monotone (SaveMerge : jamais de perte de decouvertes ni de record).
-- Resultat fusionne du dernier UpdateAsync, par cle : SaveRetry passe une COPIE a writer.save, donc le resultat
-- ne peut pas remonter par `data` (bug corrige : le delta n'etait jamais rebase).
local mergedByKey = {}
local writer = {
	save = function(_, key, data)
		local rejected = false
		local committed = nil
		store:UpdateAsync(key, function(old)
			local merged = SaveMerge.merge(Profile, data, old)
			if merged == nil then
				rejected = true
			end
			committed = merged
			return merged -- nil annule l'ecriture (version future)
		end)
		if rejected then
			error("ecriture refusee : profil de version superieure")
		end
		mergedByKey[key] = committed
	end,
}

-- Charge le profil (bloquant : a appeler dans un thread). Retourne le profil de session.
function DataService.load(player)
	if player.Parent ~= Players then
		return nil -- deja parti : on ne cree pas de profil orphelin
	end
	local profile =
		{ Data = Profile.default(), Status = "new", Loaded = false, Failed = false, Dirty = false, Saving = false }
	profiles[player] = profile

	if not store then
		if not tryStudioFallback(profile, player, player.UserId, storeError or "DataStore indisponible") then
			profile.Failed, profile.Reason = true, storeError or "DataStore indisponible"
		else
			profile.Data._Base = SaveMerge.baseOf(profile.Data)
		end
		profile.Loaded = true
		return profile
	end

	local key = keyFor(player.UserId)
	local userId = player.UserId
	if not lockAdapter then
		-- sans MemoryStore : credits geles, jamais d'expulsion ; le garde recree l'adaptateur (fabrique) puis prend le verrou
		profile.Guard = LockGuard.new(nil, tostring(userId), {
			now = os.time,
			lockFactory = function()
				if profiles[player] ~= profile or not ensureLockAdapter() then
					return nil
				end
				profile.Lock = newLock()
				return profile.Lock
			end,
		})
		profile.Guard:start("error")
	end
	if lockAdapter then
		profile.Lock = newLock()
		profile.Guard = LockGuard.new(profile.Lock, tostring(userId), { now = os.time })
		local status, info = profile.Lock:acquire(tostring(userId))
		profile.Guard:start(status)
		if status == "ok" then
			profile.LockHeld = true
			if profiles[player] ~= profile then
				releaseLock(userId, profile) -- parti pendant l'attente
				return profile
			end
		elseif status == "busy" then
			-- un autre serveur garde ce joueur actif : jamais de profil jouable ici (pas de double depense)
			profile.Failed, profile.Reason = true, "session active sur un autre serveur"
			profile.LockBusy = true -- l'appelant n'attache ni zoo ni collecte avant la deconnexion
			profile.Loaded = true
			warn(("[WildRush] %s deja actif (verrou %s) : deconnexion"):format(player.Name, tostring(info)))
			task.spawn(function()
				pcall(function()
					player:Kick(
						"Ta session precedente est peut-etre encore ouverte (autre serveur ou fermeture en cours). "
							.. "Attends environ une minute puis reconnecte-toi ; ta progression est protegee."
					)
				end)
			end)
			return profile
		else
			profile.LockHeld = true -- verrou peut-etre ecrit malgre l'erreur : libere a la sortie s'il est a nous
			warn(
				"[WildRush] verrou de session indisponible ("
					.. tostring(info)
					.. ") : mode degrade, credits geles jusqu'a la reprise du verrou"
			)
		end
	end
	local result = SaveRetry.load(readerFor(store), key, loadOptions())
	if not profiles[player] then
		releaseLock(userId, profile)
		return profile -- le joueur est parti pendant le chargement
	end

	if result.status == "failed" then
		local lastErr = result.errors and result.errors[#result.errors]
		if not tryStudioFallback(profile, player, userId, lastErr and lastErr.message or "lecture impossible") then
			profile.Failed, profile.Reason = true, "lecture impossible"
		end
	elseif result.status == "ok" then
		profile.Data, profile.Status = Profile.migrate(result.data)
		-- Mode test : Studio seulement, jamais sur un serveur reel (aucune donnee de test dans les vrais profils).
		if GameConfig.TestUnlockAll and game:GetService("RunService"):IsStudio() then
			profile.NoSave = true
			TestUnlock.apply(profile.Data, {
				Dex = Dex,
				Variants = Variants,
				Hub = Hub,
				Skins = Skins,
				LionBoss = LionBoss,
			})
		end
		if not Profile.canSave(profile.Status) then
			profile.Failed, profile.Reason = true, "profil de version superieure"
		end
	else
		-- Nouveau joueur en V2 : reprise eventuelle du profil V1 (lecture seule, jamais modifie).
		local legacy = SaveRetry.load(readerFor(legacyStore), key, loadOptions())
		if not profiles[player] then
			releaseLock(userId, profile)
			return profile
		end
		if legacy.status == "failed" then
			local lastErr = legacy.errors and legacy.errors[#legacy.errors]
			if
				not tryStudioFallback(profile, player, userId, lastErr and lastErr.message or "lecture V1 impossible")
			then
				profile.Failed, profile.Reason = true, "lecture V1 impossible"
			end
		elseif legacy.status == "ok" then
			profile.Data, profile.Status = Profile.migrate(legacy.data)
			profile.Dirty = true -- premiere ecriture en V2
		end
	end
	profile.Data._Base = SaveMerge.baseOf(profile.Data) -- valeurs de depart pour la fusion par delta (D2)
	profile.Loaded = true
	if profile.Failed then
		warn(
			("[WildRush] chargement echoue pour %s (%s) : progression non sauvegardee"):format(
				player.Name,
				profile.Reason
			)
		)
	end
	return profile
end

function DataService.setBeforeSave(fn)
	beforeSave = fn
end

function DataService.get(player)
	return profiles[player]
end

-- Hook appele (dans un thread) quand le verrou est repris apres un gel : fn(player).
function DataService.setOnLockRecovered(fn)
	onLockRecovered = fn
end

-- Credits et recompenses permis ? A verifier AVANT tout credit (missions, niveaux, calendrier, encaissement, recus).
-- Profil en echec ou de test : jamais ecrit, donc aucun risque de double paiement entre serveurs (comportement inchange).
-- Profil sauvegardable : seulement avec un verrou de session detenu et confirme recemment (LockGuard).
function DataService.canCredit(player)
	local p = profiles[player]
	if not p or not p.Loaded then
		return false
	end
	if p.Failed or p.NoSave or p.Ephemeral then
		return true -- profil temporaire (mode test Studio) : jamais ecrit, aucun verrou a geler
	end
	return p.Guard ~= nil and p.Guard:canCredit()
end

-- Profil temporaire du mode test Studio (jamais ecrit) ?
function DataService.isEphemeral(player)
	local p = profiles[player]
	return p ~= nil and p.Ephemeral == true
end

-- Donnees utilisables : profil charge, sans echec.
function DataService.data(player)
	local p = profiles[player]
	if p and p.Loaded then
		return p.Data
	end
	return nil
end

function DataService.markDirty(player)
	local p = profiles[player]
	if p then
		p.Dirty = true
	end
end

-- Sauvegarde avec verrou ; retourne true si ecrit. Jamais pour un profil en echec.
function DataService.save(player)
	local p = profiles[player]
	if not p or not p.Loaded or p.Failed or not store then
		return false
	end
	if not StudioFallback.canWrite(p) then
		return false -- profil temporaire ou de test (mode test Studio) : jamais ecrit dans le DataStore
	end
	if p.NoSave then
		return false -- profil de test (mode test Studio) : jamais ecrit dans le DataStore
	end
	if p.Saving then
		p.Dirty = true
		return false
	end
	if beforeSave then
		local ok, err = pcall(beforeSave, player)
		if not ok then
			warn("[WildRush] preparation de sauvegarde echouee :", err)
		end
	end
	local okSnap, snapshot = pcall(Profile.sanitize, p.Data)
	if not okSnap then
		warn("[WildRush] instantane de sauvegarde impossible :", snapshot)
		return false -- Saving n'est pas pose : les sauvegardes suivantes restent possibles
	end
	p.Saving = true
	p.Dirty = false
	snapshot._Base = p.Data._Base -- non persiste : sert uniquement a la fusion par delta
	-- Jeton d'ecriture : identique sur tous les reessais de cet instantane, pour ne jamais rejouer un delta deja valide.
	writeCounter += 1
	snapshot._WriteId = string.sub(
		("%s:%d:%d:%d"):format(tostring(game.JobId), os.time(), writeCounter, math.random(0, 999999)),
		1,
		Profile.MAX_WRITE_ID
	)
	local key = keyFor(player.UserId)
	mergedByKey[key] = nil
	local result = SaveRetry.save(writer, key, snapshot, retryOptions())
	local merged = mergedByKey[key]
	mergedByKey[key] = nil
	p.Saving = false
	if result.ok and merged then
		SaveMerge.rebase(p.Data, snapshot, merged)
	end
	if not result.ok then
		p.Dirty = true
		warn(("[WildRush] sauvegarde echouee pour %s apres %d essais"):format(player.Name, result.attempts))
	end
	return result.ok
end

-- Sauvegarde finale : attend une ecriture en cours, puis ecrit l'etat le plus recent.
function DataService.flush(player)
	local p = profiles[player]
	if not p then
		return
	end
	local deadline = os.clock() + SaveCfg.CloseTimeout
	while p.Saving and os.clock() < deadline do
		task.wait(0.1)
	end
	DataService.save(player)
end

-- Libere le verrou de session tout de suite (appele par PlayerRemoving juste apres le flush : un autre serveur
-- peut reprendre le joueur sans attendre la fin de la liberation du zoo).
function DataService.releaseLock(player)
	local p = profiles[player]
	if p then
		releaseLock(player.UserId, p)
	end
end

-- Appele apres le flush final : libere le verrou de session puis oublie le profil.
function DataService.release(player)
	local p = profiles[player]
	profiles[player] = nil
	if p and p.LockHeld then
		local userId = player.UserId
		task.spawn(releaseLock, userId, p)
	end
end

-- Sauvegarde de tous les joueurs en parallele (BindToClose), bornee dans le temps.
function DataService.flushAll()
	local pending = 0
	for player, p in pairs(profiles) do
		pending += 1
		task.spawn(function()
			DataService.flush(player)
			releaseLock(player.UserId, p)
			pending -= 1
		end)
	end
	local deadline = os.clock() + SaveCfg.CloseTimeout
	while pending > 0 and os.clock() < deadline do
		task.wait(0.1)
	end
end

-- Surveillance des verrous de session tant que le joueur est present (LockGuard : rafraichissement, reprise, expulsion).
local KICK_MESSAGE = "Ta partie est ouverte sur un autre serveur. Ta progression a ete sauvegardee : "
	.. "reconnecte-toi dans une minute pour continuer."
local LOG_INTERVAL = 60

local function logThrottled(p, text)
	local t = os.clock()
	if not p.LastLockLog or t - p.LastLockLog >= LOG_INTERVAL then
		p.LastLockLog = t
		warn(text)
	end
end

local function onGuardEvent(player, p, event)
	local g = p.Guard
	if event == "lost" then
		warn(
			("[WildRush] verrou de %s pris par %s : credits geles, reprise en cours"):format(
				player.Name,
				tostring(g.holder)
			)
		)
	elseif event == "degraded" then
		warn(("[WildRush] verrou de %s non confirme (MemoryStore) : credits geles, mode degrade"):format(player.Name))
	elseif event == "error" then
		logThrottled(
			p,
			("[WildRush] verrou de %s : essai en echec (%s, %d), nouvel essai avec delai"):format(
				player.Name,
				g.state,
				g.failures
			)
		)
	elseif event == "recovered" then
		if p.LockReleased or profiles[player] ~= p then
			pcall(function()
				p.Lock:release(tostring(player.UserId)) -- repris apres le depart : on le rend aussitot
			end)
			return
		end
		p.LockHeld = true
		print(("[WildRush] verrou de %s repris : credits de nouveau permis"):format(player.Name))
		if onLockRecovered then
			local ok, err = pcall(onLockRecovered, player)
			if not ok then
				warn("[WildRush] reprise apres gel en erreur :", err)
			end
		end
	elseif event == "kick" then
		warn(("[WildRush] verrou de %s non repris : derniere sauvegarde puis expulsion"):format(player.Name))
		p.LockKicked = true
		DataService.flush(player) -- delta : les depenses de ce serveur s'ajoutent, les credits etaient geles
		pcall(function()
			player:Kick(KICK_MESSAGE)
		end)
	end
end

task.spawn(function()
	while true do
		task.wait(LockGuard.CHECK_INTERVAL)
		for player, p in pairs(profiles) do
			if
				p.Guard
				and p.Loaded
				and not p.LockReleased
				and not p.Failed
				and not p.Ephemeral
				and player.Parent == Players
			then
				task.spawn(function()
					local ok, event = pcall(p.Guard.step, p.Guard)
					if not ok then
						warn("[WildRush] surveillance du verrou en erreur :", tostring(event))
					elseif event then
						onGuardEvent(player, p, event)
					end
				end)
			end
		end
	end
end)

-- Sauvegarde periodique des profils modifies.
task.spawn(function()
	while true do
		task.wait(SaveCfg.AutosaveInterval)
		for player, p in pairs(profiles) do
			if p.Dirty and player.Parent == Players then
				task.spawn(DataService.save, player)
			end
		end
	end
end)

return DataService
