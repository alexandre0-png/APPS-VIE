-- DataService : chargement et sauvegarde des profils WILD RUSH (DataStore "WildRush_PlayerData_V2").
-- Logique de schema/migration : Profile (pure). Reessais : SaveRetry (pure). Ici : adaptateur DataStore, verrou et boucle.
-- Regles : un profil dont le chargement a echoue n'est JAMAIS ecrit ; une version future n'est jamais ecrasee ;
-- une seule ecriture a la fois par joueur ; sauvegarde a la fin de course, au depart, a l'arret serveur et toutes les 60 s.

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WildRush = ReplicatedStorage:WaitForChild("WildRush")
local GameConfig = require(WildRush:WaitForChild("GameConfig"))
local Profile = require(WildRush:WaitForChild("Profile"))
local SaveRetry = require(WildRush:WaitForChild("SaveRetry"))
local SaveMerge = require(WildRush:WaitForChild("SaveMerge"))
local SaveWait = require(WildRush:WaitForChild("SaveWait"))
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
local function writerFor(loaded, stamp, pending)
	return {
		save = function(_, key, data)
			local rejected = false
			store:UpdateAsync(key, function(old)
				local merged = SaveMerge.merge(Profile, data, old, SaveMerge.resolveLoaded(old, pending, loaded), stamp)
				if merged == nil then
					rejected = true
				end
				return merged -- nil annule l'ecriture (version future)
			end)
			if rejected then
				error("ecriture refusee : profil de version superieure")
			end
		end,
	}
end

-- Charge le profil (bloquant : a appeler dans un thread). Retourne le profil de session.
function DataService.load(player)
	local profile =
		{ Data = Profile.default(), Status = "new", Loaded = false, Failed = false, Dirty = false, Saving = false }
	profiles[player] = profile

	if not store then
		profile.Failed, profile.Reason = true, storeError or "DataStore indisponible"
		profile.Loaded = true
		return profile
	end

	local key = keyFor(player.UserId)
	local result = SaveRetry.load(readerFor(store), key, retryOptions())
	if not profiles[player] then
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
		local legacy = SaveRetry.load(readerFor(legacyStore), key, retryOptions())
		if not profiles[player] then
			return profile
		end
		if legacy.status == "failed" then
			profile.Failed, profile.Reason = true, "lecture V1 impossible"
		elseif legacy.status == "ok" then
			profile.Data, profile.Status = Profile.migrate(legacy.data)
			profile.Dirty = true -- premiere ecriture en V2
		end
	end
	profile.Loaded = true
	profile.LoadedBase = SaveMerge.baseline(Profile.sanitize(profile.Data)) -- reference du delta (pieces, Revives, credits de nom)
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
	p.Saving = true
	p.Dirty = false
	local snapshot = Profile.sanitize(p.Data)
	-- Marqueur unique pour tous les essais de CETTE sauvegarde : si un UpdateAsync a commit mais a ete rapporte en
	-- echec (timeout), le reessai le retrouve dans le stocke et ne rejoue pas le delta (SaveMerge).
	local stamp = HttpService:GenerateGUID(false)
	p.PendingSaves = p.PendingSaves or {}
	local result =
		SaveRetry.save(writerFor(p.LoadedBase, stamp, p.PendingSaves), keyFor(player.UserId), snapshot, retryOptions())
	p.Saving = false
	if result.ok then
		p.LoadedBase = SaveMerge.baseline(snapshot) -- le delta est ecrit : nouvelle reference
		p.PendingSaves = {}
	else
		-- Peut-etre commitee malgre l'echec (timeout) : la prochaine sauvegarde retrouvera ce marqueur.
		SaveMerge.addPending(p.PendingSaves, stamp, SaveMerge.baseline(snapshot))
		p.Dirty = true
		warn(("[WildRush] sauvegarde echouee pour %s apres %d essais"):format(player.Name, result.attempts))
	end
	return result.ok
end

-- Sauvegarde qui attend (5 s max) la fin d'une ecriture en cours avant d'ecrire. false = vrai echec ou delai depasse.
function DataService.saveWhenFree(player, timeout)
	return SaveWait.saveWhenFree({
		isSaving = function()
			local p = profiles[player]
			return p ~= nil and p.Saving == true
		end,
		save = function()
			return DataService.save(player)
		end,
		wait = task.wait,
		clock = os.clock,
		timeout = timeout,
	})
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

function DataService.release(player)
	profiles[player] = nil
end

-- Sauvegarde de tous les joueurs en parallele (BindToClose), bornee dans le temps.
function DataService.flushAll()
	local pending = 0
	for player in pairs(profiles) do
		pending += 1
		task.spawn(function()
			DataService.flush(player)
			pending -= 1
		end)
	end
	local deadline = os.clock() + SaveCfg.CloseTimeout
	while pending > 0 and os.clock() < deadline do
		task.wait(0.1)
	end
end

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
