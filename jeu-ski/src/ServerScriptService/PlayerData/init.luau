-- PlayerData (service serveur) : SEUL module qui lit/écrit le DataStore des joueurs. Interface : docs/INTERFACES.md.
-- Logique dans PlayerDataCore (testée sous Lune) ; ce fichier relie Players, DataStore, Remotes et la fermeture.
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = ReplicatedStorage.Config
local EconomyConfig = require(Config.Economy)
local Locale = require(Config.Locale)
local Names = require(ReplicatedStorage.Remotes.Definitions).Names
local Signal = require(ReplicatedStorage.Shared.Signal)

local Core = require(script.PlayerDataCore)
local Schema = require(script.Schema)
local DataStoreAdapter = require(script.DataStoreAdapter)
local MockDataStore = require(script.MockDataStore)

local STORE_NAME = "SkiPlayerData"
local STORE_SCOPE = "v1"

local PlayerData = {}
PlayerData.Status = Core.Status
PlayerData.Loaded = Signal.new() -- (player)
PlayerData.Releasing = Signal.new() -- (player) juste avant la dernière sauvegarde : dernier moment pour écrire
PlayerData.Changed = Signal.new() -- (player, section)

local core
local router
local loading = {} -- [userId] = true pendant le chargement
local usingMock = false

local function keyOf(player: Player): string
	return "u_" .. player.UserId
end

local function languageOf(player: Player): string
	local data = core and core:get(keyOf(player), "settings")
	if data and data.language ~= "" then
		return data.language
	end
	return string.sub(player.LocaleId or "", 1, 2)
end

local function kick(player: Player, localeKey: string)
	if player.Parent then
		player:Kick(Locale.get(localeKey, languageOf(player)))
	end
end

-- Vue publique envoyée au client (jamais le journal ni les reçus).
-- Pistes déjà courues (carnet de records de Compétitions, clés « piste:mode ») : identifiants seulement, sans les temps.
local function racedTracks(stats: any): { string }
	local out, seen = {}, {}
	local records = if type(stats) == "table" then stats.records else nil
	if type(records) == "table" then
		for key in records do
			local id = if type(key) == "string" then string.match(key, "^([^:]+):") else nil
			if id and not seen[id] then
				seen[id] = true
				table.insert(out, id)
			end
		end
	end
	return out
end

local function publicSnapshot(player: Player)
	local data = core:get(keyOf(player))
	if not data then
		return nil
	end
	return {
		wallet = data.wallet,
		inventory = data.inventory,
		equipped = data.equipped,
		progression = data.progression,
		settings = data.settings,
		racedTracks = racedTracks(data.stats),
	}
end

local function onPlayerAdded(player: Player)
	local userId = player.UserId
	loading[userId] = (loading[userId] or 0) + 1
	local status, info = core:load(keyOf(player), userId)
	loading[userId] -= 1
	if loading[userId] <= 0 then
		loading[userId] = nil
	end
	if status ~= Core.Status.OK then
		warn(string.format("[PlayerData] chargement %d : %s (%s)", userId, status, tostring(info)))
		if status == Core.Status.LOCKED then
			kick(player, "kick.data_locked")
		elseif status == Core.Status.FUTURE then
			kick(player, "kick.data_future")
		else
			kick(player, "kick.data_error")
		end
		return
	end
	if player.Parent == nil then -- parti pendant le chargement
		-- Ne libérer que si aucun nouvel objet Player du même compte n'est revenu entre-temps (il partage le profil).
		if Players:GetPlayerByUserId(userId) == nil then
			core:save(keyOf(player), { release = true })
		end
		return
	end
	PlayerData.Loaded:fire(player)
	if router then
		router.fire(Names.DataReady, player, publicSnapshot(player))
	end
end

local function releasePlayer(player: Player)
	local key = keyOf(player)
	if not core:isLoaded(key) then
		return
	end
	PlayerData.Releasing:fire(player)
	for attempt = 1, 3 do
		local status = core:save(key, { release = true })
		if status ~= Core.Status.ERROR then
			return
		end
		warn(string.format("[PlayerData] libération %s : erreur (essai %d/3)", key, attempt))
		task.wait(2 * attempt)
	end
end

local function onPlayerRemoving(player: Player)
	-- Chargement en cours : onPlayerAdded détectera player.Parent == nil et libérera.
	if loading[player.UserId] then
		return
	end
	releasePlayer(player)
end

-- ===== API publique =====

function PlayerData.isLoaded(player: Player): boolean
	return core ~= nil and core:isLoaded(keyOf(player))
end

-- Attend le chargement du profil (timeout secondes, défaut 30). Retour : true si chargé.
function PlayerData.waitForProfile(player: Player, timeout: number?): boolean
	local deadline = os.clock() + (timeout or 30)
	while player.Parent and os.clock() < deadline do
		if PlayerData.isLoaded(player) then
			return true
		end
		task.wait(0.2)
	end
	return PlayerData.isLoaded(player)
end

-- Copie (lecture seule) d'une section ou du profil entier. nil si non chargé.
function PlayerData.get(player: Player, section: string?)
	return core:get(keyOf(player), section)
end

-- Modifie une section non protégée. mutator(section) -> résultat. Retour : ok, résultat | erreur.
function PlayerData.update(player: Player, section: string, mutator)
	return core:update(keyOf(player), section, mutator)
end

-- Réservé à Economy : capacité unique d'écriture de wallet/economy.
function PlayerData.claimWalletCapability()
	return core:claimWalletCapability()
end

function PlayerData.updateProtected(cap, player: Player, section: string, mutator)
	return core:updateProtected(cap, keyOf(player), section, mutator)
end

-- Sauvegarde immédiate (ex. après un achat). Retour : status.
function PlayerData.saveNow(player: Player)
	return core:save(keyOf(player))
end

function PlayerData.publicSnapshot(player: Player)
	return publicSnapshot(player)
end

function PlayerData.languageOf(player: Player): string
	return languageOf(player)
end

function PlayerData.isUsingMock(): boolean
	return usingMock
end

function PlayerData.init(deps)
	router = deps.router
	local adapter = DataStoreAdapter.new(STORE_NAME, STORE_SCOPE)
	local store = adapter
	if RunService:IsStudio() and not adapter:probe() then
		warn("[PlayerData] API DataStore inaccessibles dans Studio : stockage en mémoire, RIEN N'EST SAUVEGARDÉ.")
		store = MockDataStore.new()
		usingMock = true
	end
	core = Core.new({
		store = store,
		-- Studio : JobId vide ; un identifiant unique par session évite que deux sessions Studio se volent le verrou.
		jobId = if game.JobId ~= "" then game.JobId else "studio-" .. HttpService:GenerateGUID(false),
		schema = Schema,
		starting = EconomyConfig.StartingBalances,
		wait = task.wait,
		log = function(level, msg)
			if level == "info" then
				print("[PlayerData] " .. msg)
			else
				warn("[PlayerData] " .. msg)
			end
		end,
		sizeOf = function(data)
			return #HttpService:JSONEncode(data)
		end,
	})
	core:on("changed", function(key, section)
		local player = Players:GetPlayerByUserId(tonumber(string.sub(key, 3)) or 0)
		if player then
			PlayerData.Changed:fire(player, section)
		end
	end)
	core:on("lost", function(key)
		local player = Players:GetPlayerByUserId(tonumber(string.sub(key, 3)) or 0)
		if player then
			kick(player, "kick.session_lost")
		end
	end)

	if router then
		router.onInvoke(Names.RequestProfile, function(player)
			return publicSnapshot(player)
		end)
		router.on(Names.SetLanguage, function(player, lang)
			PlayerData.update(player, "settings", function(settings)
				settings.language = lang
			end)
		end)
	end

	Players.PlayerAdded:Connect(function(player)
		task.spawn(onPlayerAdded, player)
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		task.spawn(onPlayerRemoving, player)
	end)

	-- Sauvegarde auto et battement de cœur du verrou (5 s de granularité ; chaque opération dans son thread, jamais de boucle bloquante).
	-- Le battement rafraîchit lock.at sans réécrire les données : un serveur planté libère ses joueurs au bout de lockTtl (60 s).
	task.spawn(function()
		while true do
			task.wait(5)
			for _, key in core:dueForAutosave() do
				task.spawn(function()
					core:saveDue(key)
				end)
			end
			for _, key in core:dueForHeartbeat() do
				task.spawn(function()
					local ok, err = pcall(core.heartbeat, core, key)
					if not ok then
						warn("[PlayerData] heartbeat " .. key .. " : " .. tostring(err))
					end
				end)
			end
		end
	end)

	game:BindToClose(function()
		core.shuttingDown = true -- plus de nouveau chargement ; ceux en vol se terminent puis sont libérés
		for _, player in Players:GetPlayers() do
			task.spawn(releasePlayer, player)
		end
		-- Profils encore chargés sans joueur (départ pendant la fermeture) :
		task.spawn(function()
			core:releaseAll()
		end)
		-- Attendre que toutes les écritures (y compris celles déjà en cours) soient terminées, 25 s max.
		local deadline = os.clock() + 25
		while core:busy() and os.clock() < deadline do
			task.wait(0.2)
			if next(core.loading) == nil and next(core.profiles) ~= nil then
				core:releaseAll() -- profils chargés pendant la fermeture
			end
		end
	end)
end

-- Accès au cœur pour les outils de diagnostic (Analytics). Ne pas écrire via cet objet.
function PlayerData.stats()
	local n = 0
	for _ in core.profiles do
		n += 1
	end
	return { profiles = n, usingMock = usingMock }
end

return PlayerData
