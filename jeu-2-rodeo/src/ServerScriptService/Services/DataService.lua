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
local TestUnlock = require(WildRush:WaitForChild("TestUnlock"))
local Dex = require(WildRush:WaitForChild("Dex"))
local Variants = require(WildRush:WaitForChild("Variants"))
local Hub = require(WildRush:WaitForChild("Hub"))
local Skins = require(WildRush:WaitForChild("Skins"))
local LionBoss = require(WildRush:WaitForChild("LionBoss"))

local SaveCfg = GameConfig.Save

local DataService = {}

local beforeSave = nil -- hook : ecrit les etats de session (Zoo, Missions) dans le profil avant l'instantane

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
-- Si MemoryStore est indisponible on ne bloque jamais le joueur : la fusion par delta protege deja les soldes.
local lock = nil
do
	local ok, err = pcall(function()
		local map = game:GetService("MemoryStoreService"):GetHashMap("WildRush_SessionLock_V1")
		local adapter = {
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
		lock = SessionLock.new(adapter, game.JobId, { now = os.time, wait = task.wait })
	end)
	if not ok then
		warn("[WildRush] MemoryStore indisponible, verrou de session desactive :", tostring(err))
	end
end

-- Libere le verrou de ce joueur (une seule fois) ; sans effet si le verrou n'etait pas pris par ce serveur.
local function releaseLock(userId, profile)
	if lock and profile and profile.LockHeld then
		profile.LockHeld = false
		local ok = lock:release(tostring(userId))
		if not ok then
			warn("[WildRush] liberation du verrou de session impossible (il expirera seul)")
		end
	end
end

local function keyFor(userId)
	return "Player_" .. userId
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
		profile.Failed, profile.Reason = true, storeError or "DataStore indisponible"
		profile.Loaded = true
		return profile
	end

	local key = keyFor(player.UserId)
	local userId = player.UserId
	if lock then
		local status, info = lock:acquire(tostring(userId))
		if status == "ok" then
			profile.LockHeld = true
			if profiles[player] ~= profile then
				releaseLock(userId, profile) -- parti pendant l'attente
				return profile
			end
		elseif status == "busy" then
			-- un autre serveur garde ce joueur actif : jamais de profil jouable ici (pas de double depense)
			profile.Failed, profile.Reason = true, "session active sur un autre serveur"
			profile.Loaded = true
			warn(("[WildRush] %s deja actif sur le serveur %s : deconnexion"):format(player.Name, tostring(info)))
			task.spawn(function()
				pcall(function()
					player:Kick("Ton compte est deja connecte sur un autre serveur. Reessaie dans quelques secondes.")
				end)
			end)
			return profile
		else
			warn("[WildRush] verrou de session indisponible (" .. tostring(info) .. ") : on continue sans verrou")
		end
	end
	local result = SaveRetry.load(readerFor(store), key, retryOptions())
	if not profiles[player] then
		releaseLock(userId, profile)
		return profile -- le joueur est parti pendant le chargement
	end

	if result.status == "failed" then
		profile.Failed, profile.Reason = true, "lecture impossible"
	elseif result.status == "ok" then
		profile.Data, profile.Status = Profile.migrate(result.data)
		-- Mode test : Studio seulement, jamais sur un serveur reel (aucune donnee de test dans les vrais profils).
		if GameConfig.TestUnlockAll and game:GetService("RunService"):IsStudio() then
			profile.NoSave = true
			TestUnlock.apply(profile.Data, {
				Dex = Dex, Variants = Variants, Hub = Hub, Skins = Skins, LionBoss = LionBoss,
			})
		end
		if not Profile.canSave(profile.Status) then
			profile.Failed, profile.Reason = true, "profil de version superieure"
		end
	else
		-- Nouveau joueur en V2 : reprise eventuelle du profil V1 (lecture seule, jamais modifie).
		local legacy = SaveRetry.load(readerFor(legacyStore), key, retryOptions())
		if not profiles[player] then
			releaseLock(userId, profile)
			return profile
		end
		if legacy.status == "failed" then
			profile.Failed, profile.Reason = true, "lecture V1 impossible"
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

-- Rafraichissement des verrous de session tant que le joueur est present.
task.spawn(function()
	while true do
		task.wait(SessionLock.REFRESH_INTERVAL)
		if lock then
			for player, p in pairs(profiles) do
				if p.LockHeld and player.Parent == Players then
					task.spawn(function()
						local status, info = lock:refresh(tostring(player.UserId))
						if status == "lost" then
							warn(("[WildRush] verrou de %s pris par le serveur %s"):format(player.Name, tostring(info)))
						elseif status == "error" then
							warn("[WildRush] rafraichissement du verrou impossible :", tostring(info))
						end
					end)
				end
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
