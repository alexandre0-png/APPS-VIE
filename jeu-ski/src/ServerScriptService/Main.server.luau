-- Point d'entrée serveur : initialise les services socle dans l'ordre des dépendances.
-- Chaque require et chaque init sont isolés (pcall) : un service en échec n'empêche pas la création des remotes
-- (cf. obsidian-studio Pieges n°1 : client bloqué sur WaitForChild si le script serveur meurt au démarrage).
local ServerScriptService = game:GetService("ServerScriptService")

local function safeRequire(name: string)
	local ok, result = pcall(require, ServerScriptService:FindFirstChild(name))
	if not ok then
		warn("[Main] ÉCHEC require " .. name .. " : " .. tostring(result))
		return nil
	end
	return result
end

local function start(name: string, module, fn)
	if not module then
		warn("[Main] " .. name .. " non démarré (module absent)")
		return
	end
	local ok, err = pcall(fn)
	if ok then
		print("[Main] " .. name .. " prêt")
	else
		warn("[Main] ÉCHEC init " .. name .. " : " .. tostring(err))
	end
end

local RemoteRouter = safeRequire("RemoteRouter")
local AntiExploit = safeRequire("AntiExploit")
local PlayerData = safeRequire("PlayerData")
local Economy = safeRequire("Economy")
local Progression = safeRequire("Progression")
local Missions = safeRequire("Missions")
local Achievements = safeRequire("Achievements")
local Live = safeRequire("Live")
local Boutique = safeRequire("Boutique")
local Analytics = safeRequire("Analytics")
local Competitions = safeRequire("Competitions")
local SnowBattle = safeRequire("SnowBattle")
local Events = safeRequire("Events")
local PlayerSettings = safeRequire("PlayerSettings")
local Descent = safeRequire("Descent")
local Ambience = safeRequire("Ambience")
local CharacterSpawn = safeRequire("CharacterSpawn")
local Emotes = safeRequire("Emotes")
local WorldAudit = safeRequire("WorldAudit")

start("RemoteRouter", RemoteRouter, function()
	RemoteRouter.init({
		onViolation = function(player, kind, detail)
			if AntiExploit then
				AntiExploit.flag(player, kind, detail)
			end
		end,
	})
end)
start("AntiExploit", AntiExploit, function()
	AntiExploit.init({ languageOf = PlayerData and PlayerData.languageOf, router = RemoteRouter })
end)
start("PlayerData", PlayerData, function()
	PlayerData.init({ router = RemoteRouter })
end)
start("Economy", Economy, function()
	assert(PlayerData, "PlayerData requis")
	Economy.init({ playerData = PlayerData, router = RemoteRouter })
end)
start("Boutique", Boutique, function()
	assert(PlayerData and Economy, "PlayerData et Economy requis")
	Boutique.init({ playerData = PlayerData, economy = Economy, router = RemoteRouter })
end)
start("Live", Live, function()
	assert(PlayerData and Economy and RemoteRouter, "PlayerData, Economy et RemoteRouter requis")
	Live.init({ playerData = PlayerData, economy = Economy, router = RemoteRouter, inventory = Boutique and Boutique.Inventory, progression = Progression })
end)
start("Progression", Progression, function()
	assert(PlayerData and Economy, "PlayerData et Economy requis")
	Progression.init({
		playerData = PlayerData,
		economy = Economy,
		router = RemoteRouter,
		missions = Missions,
		-- multiplicateur des passes (activité obligatoire) ; absent si Boutique n'a pas démarré
		-- + week-end double XP (Live) pour tous les joueurs, borné par Economy.MaxMultiplier
		multiplier = (function()
			local pass = Boutique and Boutique.GamePasses and Boutique.GamePasses.multiplier
			return if Live then Live.wrapMultiplier(pass) else pass
		end)(),
		-- points de saison (Boutique) : gagnés par l'activité en jeu, jamais par un achat
		season = Boutique and Boutique.Season,
	})
end)
start("Achievements", Achievements, function()
	assert(PlayerData and RemoteRouter, "PlayerData et RemoteRouter requis")
	Achievements.init({ playerData = PlayerData, router = RemoteRouter, inventory = Boutique and Boutique.Inventory })
end)
start("Missions", Missions, function()
	assert(PlayerData and Economy and Progression, "PlayerData, Economy et Progression requis")
	Missions.init({ playerData = PlayerData, economy = Economy, router = RemoteRouter, progression = Progression, achievements = Achievements, live = Live })
end)
start("PlayerSettings", PlayerSettings, function()
	assert(PlayerData and RemoteRouter, "PlayerData et RemoteRouter requis")
	PlayerSettings.init({
		playerData = PlayerData,
		router = RemoteRouter,
		-- prime de tutoriel (une seule fois, durée minimale mesurée serveur)
		onTutorialState = Progression and Progression.onTutorialState,
	})
end)
start("Descent", Descent, function()
	assert(PlayerData and Progression, "PlayerData et Progression requis")
	Descent.init({ playerData = PlayerData, progression = Progression, missions = Missions, router = RemoteRouter })
end)
start("Analytics", Analytics, function()
	Analytics.init({ router = RemoteRouter })
	if RemoteRouter then
		Analytics.registerProvider("remotes", RemoteRouter.stats)
	end
	if AntiExploit then
		Analytics.registerProvider("antiExploit", AntiExploit.stats)
	end
	if PlayerData then
		Analytics.registerProvider("playerData", PlayerData.stats)
	end
	if PlayerSettings then
		Analytics.registerProvider("playerSettings", PlayerSettings.stats)
	end
	if Emotes then
		Analytics.registerProvider("emotes", Emotes.stats)
	end
end)
start("Competitions", Competitions, function()
	assert(PlayerData, "PlayerData requis")
	Competitions.init({ playerData = PlayerData, router = RemoteRouter, antiExploit = AntiExploit, progression = Progression })
end)
start("SnowBattle", SnowBattle, function()
	SnowBattle.init({
		router = RemoteRouter,
		antiExploit = AntiExploit,
		progression = Progression,
		boards = Competitions and Competitions.boards(),
		activity = Competitions and Competitions.activity(),
	})
end)
start("Events", Events, function()
	Events.init({ router = RemoteRouter })
end)
start("Ambience", Ambience, function()
	Ambience.init()
end)
start("CharacterSpawn", CharacterSpawn, function()
	-- Filet d'apparition : replace au village un personnage apparu hors du plateau (voir CharacterSpawn/Placement).
	local okPl, Placement = pcall(function()
		return require((ServerScriptService:FindFirstChild("CharacterSpawn") :: Instance):WaitForChild("Placement", 10))
	end)
	if not okPl then
		warn("[Main] CharacterSpawn/Placement indisponible : " .. tostring(Placement))
	end
	CharacterSpawn.init({
		afterLoad = if okPl
			then function(player: Player)
				(Placement :: any).place(player, AntiExploit)
			end
			else nil,
	})
end)
start("Emotes", Emotes, function()
	assert(PlayerData and RemoteRouter, "PlayerData et RemoteRouter requis")
	Emotes.init({ playerData = PlayerData, router = RemoteRouter, activity = Competitions and Competitions.activity() })
end)
start("WorldAudit", WorldAudit, function()
	WorldAudit.init()
end)
