-- Economy (service serveur) : SEUL point de modification des pièces, jetons et XP. Interface : docs/INTERFACES.md.
-- Logique dans EconomyCore (testée sous Lune) ; ce fichier relie PlayerData (capacité wallet) et la remote WalletChanged.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = ReplicatedStorage.Config
local EconomyConfig = require(Config.Economy)
local Rewards = require(Config.Rewards)
local Products = require(Config.Products)
local Names = require(ReplicatedStorage.Remotes.Definitions).Names

local EconomyCore = require(script.EconomyCore)
local ReasonTable = require(script.ReasonTable)

local Economy = {}
Economy.Errors = EconomyCore.Errors

local core

-- Versement serveur. reason : activité de Config.Rewards ou raison système de Config.Economy.SystemReasons.
-- amounts : { coins?, tokens?, xp? } entiers >= 0. opts.txId : identifiant unique (idempotence, ex. "race:<id>:<userId>").
-- Retour : { ok, granted, requested, truncated, duplicate, err? }
function Economy.grant(player: Player, reason: string, amounts, opts)
	return core:grant(player, reason, amounts, opts)
end

-- Dépense atomique. reason : clé de Config.Economy.SpendReasons. Retour : ok, err?
function Economy.spend(player: Player, reason: string, amounts, opts)
	return core:spend(player, reason, amounts, opts)
end

function Economy.getBalance(player: Player)
	return core:balance(player)
end

function Economy.getJournal(player: Player)
	return core:journal(player)
end

-- Montants d'une activité selon la qualité (0..1) et un multiplicateur borné (passes, événements).
function Economy.rewardFor(rewardKey: string, quality: number, multiplier: number?)
	return core:rewardFor(rewardKey, quality, multiplier)
end

function Economy.init(deps)
	local PlayerData = deps.playerData
	local router = deps.router
	local cap = PlayerData.claimWalletCapability()
	core = EconomyCore.new({
		config = EconomyConfig,
		rewards = Rewards,
		reasons = ReasonTable.build(EconomyConfig, Rewards, Products),
		allowStudioOnly = RunService:IsStudio(),
		access = {
			get = function(player, section)
				return PlayerData.get(player, section)
			end,
			mutate = function(player, section, fn)
				return PlayerData.updateProtected(cap, player, section, fn)
			end,
		},
		onChange = function(player, wallet, delta, reason)
			if router and player.Parent then
				router.fire(Names.WalletChanged, player, wallet, delta, reason)
			end
		end,
		log = function(level, msg)
			if level ~= "info" then
				warn("[Economy] " .. msg)
			end
		end,
	})
	PlayerData.Releasing:connect(function(player)
		core:forget(player)
	end)
	game:GetService("Players").PlayerRemoving:Connect(function(player)
		core:forget(player)
	end)
end

return Economy
