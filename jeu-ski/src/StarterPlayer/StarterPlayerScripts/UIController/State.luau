-- UIController/State : données de l'interface côté client (profil, langue, paramètres, portefeuille, zones découvertes).
-- Le client n'est jamais l'autorité : les paramètres sont envoyés au serveur pour sauvegarde (remote SetSetting, si déclarée)
-- et le serveur les revalide ; le portefeuille est en lecture seule (WalletChanged).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage:WaitForChild("Config")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Signal = require(Shared.Signal)
local Settings = require(Shared.UI.Settings)
local UI = require(Config.UI)
local Remotes = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Client"))

local Names = Remotes.Names

local State = {
	changed = Signal.new(), -- (kind : "settings" | "language" | "wallet" | "profile" | "discipline" | "discovered", key?)
	language = "fr",
	platform = "kb",
	settings = Settings.defaults(UI.Settings),
	wallet = { coins = 0, tokens = 0, xp = 0 },
	discovered = {}, -- { [zoneId] = true } ; autorité = serveur (snapshot.progression.discovered)
	discipline = "ski", -- copie de settings.discipline (sauvegardée) ; la glisse la lit par l'attribut Ski_Discipline
	inventory = {}, -- { [itemId] = true } ; serveur = autorité (InventoryChanged)
	equipped = {}, -- { [clé d'emplacement] = itemId }
	tutorialSaved = nil,
	profileLoaded = false,
}

local pendingSettings = {}
local settingsFlushScheduled = false
local tutorialPending = nil

-- Envoi différé (1 envoi par réglage modifié, regroupé) ; ignoré si la remote n'est pas déclarée (persistance à venir).
local function flushSettings()
	settingsFlushScheduled = false
	local batch = pendingSettings
	pendingSettings = {}
	if not Names.SetSetting then
		return
	end
	local ok, remote = pcall(Remotes.get, Names.SetSetting)
	if not ok then
		return
	end
	for key, value in batch do
		local encoded = Settings.encode(UI.Settings, key, value)
		if encoded then
			(remote :: RemoteEvent):FireServer(key, encoded)
		end
	end
end

function State.persistSetting(key: string, value: any)
	pendingSettings[key] = value
	if not settingsFlushScheduled then
		settingsFlushScheduled = true
		task.delay(0.6, flushSettings)
	end
end

function State.persistTutorial(saved: { status: string, index: number })
	if not Names.SetTutorialState then
		return
	end
	local first = tutorialPending == nil
	tutorialPending = saved
	if first then
		task.delay(0.6, function()
			local data = tutorialPending
			tutorialPending = nil
			local ok, remote = pcall(Remotes.get, Names.SetTutorialState)
			if ok and data then
				if data.status == "skipped" and data.index > 1 then
					-- le serveur n'accepte « passé » qu'à l'étape qu'il connaît : celle-ci a pu être regroupée avec l'envoi
					(remote :: RemoteEvent):FireServer("active", data.index)
				end
				(remote :: RemoteEvent):FireServer(data.status, data.index)
			end
		end)
	end
end

local languagePending = nil

function State.persistLanguage(lang: string)
	local first = languagePending == nil
	languagePending = lang
	if first then
		task.delay(0.6, function()
			local code = languagePending
			languagePending = nil
			local ok, remote = pcall(Remotes.get, Names.SetLanguage)
			if ok and code then
				(remote :: RemoteEvent):FireServer(code)
			end
		end)
	end
end

-- Applique le profil reçu du serveur (DataReady / RequestProfile). Tolère toute forme corrompue.
function State.applySnapshot(snapshot: any, pickLanguage: (string?, string?) -> string)
	local settings = if type(snapshot) == "table" and type(snapshot.settings) == "table" then snapshot.settings else {}
	State.settings = Settings.sanitize(UI.Settings, settings, State.platform)
	for key, value in pendingSettings do
		State.settings[key] = value -- choisi pendant le chargement, pas encore parti au serveur : le profil ne l'efface pas
	end
	State.discipline = State.settings.discipline
	State.language = pickLanguage(if type(settings.language) == "string" then settings.language else nil, Players.LocalPlayer.LocaleId)
	if type(snapshot) == "table" then
		if type(snapshot.wallet) == "table" then
			State.wallet = {
				coins = tonumber(snapshot.wallet.coins) or 0,
				tokens = tonumber(snapshot.wallet.tokens) or 0,
				xp = tonumber(snapshot.wallet.xp) or 0,
			}
		end
		State.setInventory(snapshot.inventory, snapshot.equipped, true)
		local progression = snapshot.progression
		if type(progression) == "table" then
			if type(progression.discovered) == "table" then
				State.discovered = {}
				for id, v in progression.discovered do
					if v == true and type(id) == "string" then
						State.discovered[id] = true
					end
				end
			end
			if type(progression.tutorial) == "table" then
				State.tutorialSaved = progression.tutorial
			end
		end
	end
	State.profileLoaded = true
	-- Signal pour l'écran de chargement (ReplicatedFirst/LoadingScreen) : le profil serveur est reçu.
	Players.LocalPlayer:SetAttribute(UI.Loading.ProfileAttribute, true)
	State.changed:fire("profile")
end

-- Copie défensive de l'inventaire et de l'équipement reçus du serveur (formes inattendues ignorées).
function State.setInventory(inventory: any, equipped: any, silent: boolean?)
	local inv, eq = {}, {}
	if type(inventory) == "table" then
		for id, v in inventory do
			if type(id) == "string" and v == true then
				inv[id] = true
			end
		end
	end
	if type(equipped) == "table" then
		for key, id in equipped do
			if type(key) == "string" and type(id) == "string" then
				eq[key] = id
			end
		end
	end
	State.inventory, State.equipped = inv, eq
	if not silent then
		State.changed:fire("inventory")
	end
end

function State.setWallet(wallet: any)
	if type(wallet) == "table" then
		State.wallet = {
			coins = tonumber(wallet.coins) or State.wallet.coins,
			tokens = tonumber(wallet.tokens) or State.wallet.tokens,
			xp = tonumber(wallet.xp) or State.wallet.xp,
		}
		State.changed:fire("wallet")
	end
end

return State
