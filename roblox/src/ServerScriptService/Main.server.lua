-- Script : ServerScriptService/Main
-- Logique serveur complète de Chipe-Œufs (le serveur décide de tout, le client ne fait qu'afficher).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local CollectionService = game:GetService("CollectionService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local MarketplaceService = game:GetService("MarketplaceService")
local MessagingService = game:GetService("MessagingService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
if Config.Game.roleFor(game.PlaceId) == "hub" then
	return -- le hub a son propre script (Hub.server) ; ce code est celui de la partie
end
local TeleportService = game:GetService("TeleportService")
local Party = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Party"))
local Reveal = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Reveal"))
local Guard = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Guard"))
local Castle = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Castle"))
local Traps = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Traps")) -- pièges des territoires (lot 4)
local Riddle = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Riddle")) -- énigme de la Mère Poule : règles pures (lot 6)
local Raven = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Raven")) -- vol à distance « Corbeau chipeur » : règles pures (lot 7)
local Data = require(script.Parent:WaitForChild("Data"))
local Builder = require(script.Parent:WaitForChild("Builder"))
local HenQuest = require(script.Parent:WaitForChild("HenQuest")) -- énigme de la Mère Poule : état, prompts, récompense (lot 6)
local Rules = require(script.Parent:WaitForChild("Rules")).new(Config) -- règles pures (tirages, revenus), testées avec Lune
local tele = (function() -- lot 9 : 12 métriques AnalyticsService (pcall, 1 événement / s / joueur) ; une seule variable locale (limite de 200)
	local svc = nil
	if not game:GetService("RunService"):IsStudio() then -- 2026-12-16 : aucune mesure envoyée depuis Studio (tests de l'auteur hors statistiques)
		pcall(function()
			svc = game:GetService("AnalyticsService")
		end)
	end
	return require(script.Parent:WaitForChild("Telemetry")).new(svc)
end)()

Players.CharacterAutoLoads = false

---------------------------------------------------------------- Remotes
local Remotes = Instance.new("Folder")
Remotes.Name = "Remotes"
Remotes.Parent = ReplicatedStorage
local function newRemote(name)
	local r = Instance.new("RemoteEvent")
	r.Name = name
	r.Parent = Remotes
	return r
end
local RState, RNotify, RHatch, RAction = newRemote("State"), newRemote("Notify"), newRemote("Hatch"), newRemote("Action")
local RTop = newRemote("Top")
local RBattle = newRemote("Battle") -- serveur -> client : début, tours (événements à rejouer) et fin des combats de l'Arène des pets
local RRaven = newRemote("Raven") -- Corbeau chipeur (lot 7) : serveur -> client seulement (alerte de la victime, liste des cibles) ; les demandes passent par Action
local RHen = newRemote("Hen") -- serveur -> client : répliques de la Mère Poule (identifiant + paramètres), berceuse à jouer, retour des touches, plume ramassée

-- Lot 8B : kiosque central, décor de carte, meubles des maisons. UNE seule variable locale (limite de 200) : modules, remote, état et fonctions dans K8.
local K8 = {
	BITE = { delay = 0.6, push = 14, lift = 10 }, -- retour Studio : prise par le chien de Gus (coup visible, puis retour à la base ; aucun pv perdu)
	Kiosk = require(script.Parent:WaitForChild("Kiosk")), KioskData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("KioskData")),
	HubShop = require(script.Parent:WaitForChild("HubShop")), hubShop = nil, -- lot modèles texturés : boutique d'œufs de la halle et étals de la place (modèles Blender)
	HouseDecor = require(script.Parent:WaitForChild("HouseDecor")), HouseDecorData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("HouseDecorData")),
	remote = newRemote("Kiosk"), -- serveur -> client seulement : { panel = "shop" | "calendar" | "odds" | "ranking", ... } (Kiosk.handle) ; aucune demande client par ce remote
	world = nil, info = nil, -- dossier World (Builder.build) ; info du kiosque construit (centre, prompts, pastille)
	top = { at = -1e9, season = nil, list = {} }, -- cache du classement du kiosque (30 s : au plus 1 lecture DataStore par fenêtre)
	DebugLog = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("DebugLog")), -- journal de démarrage : Studio ou Config.DEBUG_LOG seulement (warn toujours)
	Sellers = require(script.Parent:WaitForChild("Sellers")), DecorData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("DecorData")), sellers = nil, -- lot 16 : 8 vendeurs PNJ autour du kiosque
	AntiTp = require(script.Parent:WaitForChild("AntiTeleport")), -- audit sécurité (ÉLEVÉ 1) : règles pures du contrôle de déplacement (fastTick)
}
K8.log = K8.DebugLog.print
-- Avertissement court « [Module] message », TOUJOURS affiché (vrai problème, pas du journal) : module partagé Shared/LogLine (anti-spam : une ligne
-- identique au plus une fois par minute, avec le nombre de répétitions tues ; 200 lignes distinctes au plus). Même fenêtre que Hub et les modules serveur.
K8.warn = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("LogLine")).warn
-- Audit perf serveur #12 : compte à rebours des œufs posés calculé par le CLIENT (attributs Ends / ShieldUntil, Animations.client) ; le serveur n'écrit
-- le Text qu'au changement de EggTimer.serverKey (nouvelle étiquette, fin du bouclier, minute entière). timerKey : étiquette -> dernière clé (clés faibles).
K8.EggTimer = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("EggTimer"))
K8.timerKey = setmetatable({}, { __mode = "k" })
-- Lot 15 : PNJ, série de 7 jours, quêtes bonus et hebdomadaires, sac d'œufs, rotation, événements. UNE seule variable locale (limite de 200) : modules,
-- remote serveur -> client « Npc » (les demandes du client passent par Action : npcAnswer, npcOff, daily, bagPlace, bonusClaim, weeklyClaim, plumeBuy),
-- carnets d'offres par joueur (mémoire, vidés au départ) et fonctions (bloc « Lot 15 » plus bas).
-- LOT 12 B : L15.BR (cartes de récompense D.5), L15.PetXp (source UNIQUE de l'XP et des niveaux de pets, D.6) et les fonctions de choix de carte sont rangés dans cette table : Luau limite une fonction à 200 variables locales.
local L15 = {
	SC = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Showcase")).new(Config), -- idée 3 : vitrine pet du jour
	BR = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("BattleRewards")),
	PetXp = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("PetXp")),
	Npc = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Npc")), Rewards = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Rewards")),
	Duel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Duel")), -- lot 13 : duel local, ligues, remise de saison (module pur) ; état des duels dans L15.duel (bloc « Duel local »)
	remote = newRemote("Npc"), books = {}, assets = nil, decorKey = nil,
	Onb = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Onboarding")).new(Config.ONBOARDING), -- lot 17 : onboarding des 5 premières minutes (règles pures ; fonctions L15.onb* plus bas)
}
-- Construit (ou reconstruit : idempotent) le kiosque dans World. assets = nil : repli procédural immédiat, sans avertissement.
function K8.build(assets)
	if not K8.world then
		return
	end
	local ok, _, _, info = pcall(K8.Kiosk.build, K8.world, Config.Map2.kiosk, assets and { Config = Config, assets = assets, noAmbience = true }
		or { Config = Config, quiet = true, noAmbience = true, loadAsset = function()
			return nil
		end })
	if ok and type(info) == "table" then
		local wasReady = K8.info and K8.info.ready
		K8.info = info
		if wasReady then
			K8.Kiosk.setBadge(info, true) -- la pastille allumée reste allumée après la reconstruction
		end
	end
	-- lot 16 : 8 vendeurs PNJ (un par catégorie de la boutique), reconstruits avec les modèles Blender arrivés ; repli procédural sinon
	task.wait() -- le placement (SellersData.layout, mémorisé) est un calcul assez long : on rend la main avant
	local okS, serr, _, sinfo = pcall(K8.Sellers.build, K8.world, assets and { Config = Config, assets = assets, decor = K8.DecorData }
		or { Config = Config, decor = K8.DecorData, loadAsset = function()
			return nil
		end })
	if okS and type(sinfo) == "table" then
		K8.sellers = sinfo
	elseif not okS then
		K8.warn("Sellers", "construction impossible : " .. tostring(serr))
	end
end

---------------------------------------------------------------- Monde
local onAssetsLoaded = nil -- défini après applyBase et refreshAllPads (voir plus bas), appelé par la tâche de chargement des modèles
-- Apparence des œufs : modèles Roblox chargés en arrière-plan (jamais bloquant ; échec = apparence par défaut, voir Config.Assets).
task.spawn(function()
	local InsertService = game:GetService("InsertService")
	-- lot « modèles texturés » : résolution PARALLÈLE des décals de texture (Config.TEXTURES) dans sa propre tâche ; jamais bloquante (repli couleur seule)
	K8.Tex = require(script.Parent:WaitForChild("Textures")).new(Config, {
		loadAsset = function(id)
			return InsertService:LoadAsset(id)
		end,
		spawn = task.spawn,
		wait = task.wait,
		clock = os.clock,
		warn = warn,
		glass = Enum.Material.Glass,
	})
	task.spawn(function()
		local okT, nT = pcall(K8.Tex.resolveAll)
		pcall(K8.Tex.sweep, { workspace, game:GetService("ServerStorage") })
		K8.log("[Textures] " .. tostring(okT and nT or 0) .. "/" .. #K8.Tex.keys() .. " texture(s) résolue(s)")
	end)
	local assets = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Assets")).new(Config, {
		loadAsset = function(id)
			return InsertService:LoadAsset(id)
		end,
		spawn = task.spawn,
		wait = task.wait,
		clock = os.clock,
		warn = warn,
		store = function(key, model)
			model.Name = "EggAsset_" .. key
			model.Parent = game:GetService("ServerStorage")
		end,
		decorate = function(_, model)
			K8.Tex.applyModel(model)
		end,
	})
	Builder.setAssets(assets)
	-- Ordre de chargement : d'abord ce qui se voit dans les premières secondes (œufs, base du joueur, chemins, arbres, accessoires, village), par lots parallèles
	assets.loadAll()
	assets.loadGroup("base")
	assets.loadGroup("house") -- maisons évolutives (niveaux 2 à 7) : avant tous les groupes non essentiels, onAssetsLoaded les applique
	assets.loadGroup("paths")
	assets.loadGroup("trees")
	assets.loadProps()
	assets.loadGroup("scenery")
	assets.loadGroup("eggguard") -- protections d'œuf (dôme, cage, cristaux, nid) posées à chaque rafraîchissement de pad
	assets.loadPets()
	if onAssetsLoaded then
		pcall(onAssetsLoaded) -- base et pads déjà affichés : reconstruits avec les modèles arrivés
	end
	pcall(function() -- mobs étape 1 : modèles des pets publiés pour le combat (ReplicatedStorage.PetModels) ; une erreur ici ne bloque jamais le chargement
		local petPub, petRefused = Builder.exportPets(assets)
		K8.log(("[Assets] pets publiés pour le combat : %d (refusés, plus de %d Parts : %d)"):format(petPub or 0, Config.Assets.combatMaxParts or 40, petRefused or 0))
	end)
	assets.loadGroup("hatch") -- éclosion 3D : œufs coupés publiés pour les clients (ReplicatedStorage.HatchModels)
	K8.log("[Assets] éclosion 3D : " .. Builder.exportHatch(assets) .. " œuf(s) coupé(s) publiés")
	if Config.LOT19 and Config.LOT19.enabled then -- lot 19 : éclats, poussière et auras d'éclosion publiés pour les clients (ReplicatedStorage.FxModels ; sans modèle : effets 2D actuels)
		assets.loadGroup("fx")
		K8.log("[Assets] effets d'éclosion 3D : " .. Builder.exportGroup(assets, "fx", "FxModels", Config.LOT19.fxMaxParts) .. " publiés")
	end
	local propParts, propCount = Builder.dressWorld(assets)
	K8.log("[Assets] accessoires Blender : " .. propCount .. " posés (" .. propParts .. " Parts)")
	assets.loadGroup("guards")
	K8.log("[Assets] gardiens Blender : " .. Builder.dressGuards(assets) .. " remplacé(s)")
	assets.loadGroup("traps")
	assets.loadGroup("guards", { knight = true })
	K8.log("[Assets] pièges Blender : " .. Builder.dressTraps(assets) .. " habillé(s)")
	K8.log("[Assets] chevaliers Blender : " .. Builder.dressKnights(assets) .. " habillé(s)")
	assets.loadGroup("castle")
	pcall(function() -- mission vol/gardiens : salon du Château (castle_interior_r2, repli procédural) ; une erreur ici ne bloque jamais le chargement
		local waited = 0
		while not Lot7.Hall.build and waited < 30 do -- défini plus bas dans le script (le chargement tourne en tâche de fond)
			task.wait(0.25)
			waited += 0.25
		end
		K8.log("[Assets] salon du Château : " .. (Lot7.Hall.build(assets) and "modèle Blender" or "repli procédural"))
	end)
	assets.loadGroup("props") -- coffre, torche, drapeau, château en fond, moulin, enclos, lampadaire, banc, panneau
	assets.loadGroup("ground")
	K8.log("[Assets] arène Blender : " .. Builder.dressArena(assets) .. " modèle(s) posé(s)")
	assets.loadTextures()
	K8.log("[Assets] textures : " .. Builder.dressTextures(assets) .. " posée(s)")
	assets.loadGroup("deco")
	assets.loadGroup("terrain")
	local pt, pu = Builder.dressPaths(assets)
	K8.log("[Assets] chemins sinueux : " .. pt .. " tuile(s), " .. pu .. " Parts (budget " .. Config.Assets.pathBudgetParts .. ")")
	local sn, su = Builder.dressScenery(assets)
	K8.log("[Assets] décor de village : " .. sn .. " objet(s), " .. su .. " Parts (budget " .. Config.Assets.sceneryBudgetParts .. ")")
	local dp, du, df = Builder.dressDeco(assets)
	K8.log("[Assets] décor fin : " .. dp .. " objet(s), " .. du .. " Parts Blender (budget " .. Config.Assets.decoBudgetParts .. "), " .. df .. " Parts de repli")
	local rn, ru = Builder.dressRelief(assets)
	K8.log("[Assets] relief : " .. rn .. " pièce(s), " .. ru .. " Parts (budget " .. Config.Assets.reliefBudgetParts .. ")")
	K8.log("[Assets] panneaux d'étoiles : " .. Builder.dressSigns(assets))
	local zp, zk = Builder.dressZones(assets) -- PASSE 4 DÉCOR : identité des zones (avant dressDecor : l'ancre de l'arène masque ArenaPattern)
	K8.log("[Assets] identité des zones : " .. zk .. " kit(s), " .. zp .. " Parts (budget " .. Config.ZONE_DECOR.budgetParts .. ")")
	assets.loadGroup("vfx")
	K8.log("[Assets] effets 3D : " .. Builder.exportVfx(assets) .. " modèle(s) publiés pour les clients")
	local gt, gp = Builder.dressGround(assets)
	K8.log("[Assets] sol Blender : " .. gt .. " tuile(s), " .. gp .. " Parts (budget " .. Config.Assets.groundBudgetParts .. ")")
	K8.log("[Assets] château Blender : " .. Builder.dressCastle(assets) .. " modèle(s) posé(s)")
	assets.loadGroup("hub") -- lot 8B : kiosque central (hub.kiosk) ; le modèle remplace le repli procédural posé au démarrage
	K8.build(assets)
	pcall(function() -- lot modèles texturés : boutique d'œufs (remplace EggCounter), présentoirs par rareté, étals texturés ; sans modèle, le procédural reste
		K8.hubShop = K8.HubShop.build(K8.world, Config, { clone = function(key)
			return assets.cloneModel("hub", key)
		end })
		K8.log(("[HubShop] boutique d'œufs : %s, étals remplacés : %d, Parts : %d (budget %d)"):format(K8.hubShop.shop and "modèle Blender" or "planche procédurale", K8.hubShop.replaced.stalls, K8.hubShop.parts, Config.Assets.hubShopBudgetParts))
	end)
	assets.loadGroup("npc") -- lot 15 : PNJ (publiés aux clients, repli procédural côté client) ; décors d'événement ; calendrier mural près du kiosque
	assets.loadGroup("event")
	if Config.LOT19 and Config.LOT19.enabled then -- lot 19 : mobs de combat publiés pour la scène de combat (ReplicatedStorage.MobModels ; sans modèle : aucune figure)
		assets.loadGroup("mobs")
		K8.log("[Assets] mobs de combat : " .. Builder.exportGroup(assets, "mobs", "MobModels", Config.LOT19.mobMaxParts) .. " publiés")
	end
	L15.assets = assets
	if L15.publishNpc then -- (fonctions du bloc « Lot 15 », définies au chargement du script)
		K8.log("[Assets] PNJ publiés aux clients : " .. L15.publishNpc(assets) .. "/5 ; calendrier mural : " .. (L15.placeCalendar(assets) and "modèle Blender" or "absent (le kiosque garde son prompt)"))
		pcall(L15.placeEventDecor, true)
	end
	K8.log("[Assets] kiosque central : " .. ((K8.info and K8.info.usedAsset) and "modèle Blender" or ("repli procédural (" .. tostring(K8.info and K8.info.reason) .. ")")))
	local dn, du, dfb = Builder.dressDecor(assets)
	K8.log("[Assets] décor de carte (lots 15 à 17) : " .. dn .. " exemplaire(s), " .. du .. " Parts Blender (budget " .. Config.Assets.decorBudgetParts .. "), " .. dfb .. " Parts de repli")
	if onAssetsLoaded then
		pcall(onAssetsLoaded)
	end
	pcall(function() -- lot « modèles texturés » : second balayage (copies posées pendant la résolution) puis mesure
		K8.Tex.sweep(workspace)
		local st = K8.Tex.stats()
		K8.log(("[Textures] %d pièce(s) texturée(s), %d texture(s) distincte(s) (plafond %d), %d vitre(s), %d en couleur seule, %d clé(s) inconnue(s)"):format(st.textured, st.distinct, Config.TEXTURE_OPT.maxDistinct, st.glass, st.colorOnly, st.unknown))
	end)
	-- Rapport de chargement : par catégorie (chargés / demandés / en repli) et, pour chaque échec, nom, ID et message ; publié aux clients (imprimé dans l'Output en Studio, aucune étiquette)
	local lines, loaded, requested = assets.reportLines()
	-- Hors Studio (sans Config.DEBUG_LOG) : un échec est déjà signalé UNE fois par un warn au chargement (Assets : nom, ID, raison) ; le rapport ne le répète pas.
	for _, l in ipairs(lines) do
		if not l:find("ÉCHEC", 1, true) then
			K8.log(l)
		elseif K8.DebugLog.enabled() then
			warn(l)
		end
	end
	K8.log(("[Assets] TOTAL Blender %d/%d (repli procédural : %d)"):format(loaded, requested, requested - loaded))
	local rv = Instance.new("StringValue")
	rv.Name = "AssetReport"
	rv:SetAttribute("Loaded", loaded)
	rv:SetAttribute("Requested", requested)
	rv.Value = table.concat(lines, "\n"):sub(1, 15000)
	rv.Parent = ReplicatedStorage
end)

local world = Builder.build()
K8.world = world.folder -- dossier World (Builder.build retourne une table de résultats)
K8.build(nil) -- lot 8B : kiosque procédural immédiat (le modèle Blender le remplace dans la tâche des Assets)
local rng = Random.new()
local sessions = {} -- [Player] = session
local leavingSave = {} -- userId -> true tant que la sauvegarde de départ de ce joueur est en cours (une reconnexion attend)
local pendingSaves, saveLater = {}, nil -- profils à sauvegarder en arrière-plan (voir saveLater)
-- lot 9b : Calendar (règles pures du calendrier de 30 jours) et Cal (fonctions du bloc « Lot 9b » plus bas) logent dans Lot7 : AUCUNE variable locale de plus (limite de 200 atteinte)
local Lot7 = { Calendar = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Calendar")), Odds = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Odds")), Cal = {}, luckUntil = 0, luckBy = nil, compPaid = 0, L16 = {}, L18 = {} } -- lot 7 : Corbeau, bonus serveur, PolicyService (fonctions ajoutées dans le bloc « Lot 7 » plus bas)
-- Thème icônes : clé PNG d'une espèce (IconKeys, pur) et URL publiée par le chargement d'icônes au démarrage ; nil tant qu'elle n'est pas prête (emoji de repli).
Lot7.IconKeys = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("IconKeys"))
function Lot7.iconUrl(key)
	local folder = ReplicatedStorage:FindFirstChild("Icons")
	local url = key and folder and folder:GetAttribute(key)
	return type(url) == "string" and url ~= "" and url or nil
end
Lot7.HatchFloor, Lot7.Hatch3DPlan = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("HatchFloor")), require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Hatch3DPlan")) -- éclosion 3D : plancher d'animation validé ici
Lot7.Evolution, Lot7.REvo = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Evolution")), newRemote("Evo") -- idée 2 : évolution des pets (règles pures) ; Evo = serveur -> client (aperçu, résultat)
Lot7.Heist, Lot7.GuardAI, Lot7.ZoneIntro, Lot7.Hall = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Heist")), require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GuardAI")), require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ZoneIntro")), { L = nil, M = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CastleHall")) } -- mission vol/gardiens : règles du vol (zone sûre, délai, verrou de rareté, plafonds) et IA par états
Lot7.Security = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Security")) -- mission Monde : modules de sécurité de la base (achetés en pièces, règles pures)
-- Lot 10 : 42 icônes d'interface (Config.ICONS = IDs de DÉCAL). Chargées une fois en arrière-plan (InsertService:LoadAsset sous pcall, une seule tentative par
-- icône), URL d'image (Decal.Texture) publiée en attribut du dossier ReplicatedStorage.Icons ; échec = attribut absent, le client garde l'emoji de repli.
task.spawn(function()
	local folder = Instance.new("Folder")
	folder.Name = "Icons"
	folder.Parent = ReplicatedStorage
	if not (Config.Assets and Config.Assets.Enabled == true) then
		return
	end
	local keys = {}
	for key in pairs(Config.ICONS) do
		keys[#keys + 1] = key
	end
	table.sort(keys)
	local loaded, missing = 0, {}
	for _, key in ipairs(keys) do
		local ok, model = pcall(function()
			return game:GetService("InsertService"):LoadAsset(Config.ICONS[key])
		end)
		if ok and model then
			pcall(function()
				for _, d in ipairs(model:GetDescendants()) do
					if d:IsA("Decal") and type(d.Texture) == "string" and d.Texture ~= "" then
						folder:SetAttribute(key, d.Texture)
						loaded += 1
						break
					end
				end
				model:Destroy()
			end)
		end
		if folder:GetAttribute(key) == nil then
			missing[#missing + 1] = key
		end
	end
	K8.log("[Assets] icônes d'interface : " .. loaded .. "/" .. #keys)
	if #missing > 0 then -- UNE ligne toujours affichée (même hors Studio) : les clés d'icônes non chargeables (le client garde l'emoji)
		K8.warn("Assets", "icônes d'interface indisponibles (" .. #missing .. "/" .. #keys .. ") : " .. table.concat(missing, ", ", 1, math.min(#missing, 12)) .. (#missing > 12 and ", ..." or ""))
	end
end)
local Hen = nil -- énigme de la Mère Poule (HenQuest) : construite après les événements serveur, utilisée par les prompts et la synchronisation
local castleEnter, castleFinish -- définies avec le mode Château (plus bas) ; déclarées ici car le gestionnaire de prompts les utilise
local serverPartyId = nil -- identifiant de la partie de ce serveur (celui du premier joueur envoyé par le hub)

local function rnd()
	return rng:NextNumber()
end
local function wpick(ws)
	return Rules.wpick(ws, rnd)
end

local function getRoot(player)
	local c = player.Character
	return c and c:FindFirstChild("HumanoidRootPart")
end
local function getHum(player)
	local c = player.Character
	return c and c:FindFirstChildOfClass("Humanoid")
end
local function alive(player)
	local h = getHum(player)
	return h ~= nil and h.Health > 0
end
local function validSlot(i)
	return type(i) == "number" and i % 1 == 0 and i >= 1 and i <= Config.SLOTS_MAX
end
-- sfx (optionnel) : clé de Config.SOUNDS jouée par le client avec le message
-- iconKey (facultatif) : clé d'icône PNG d'une créature citée ; le client l'affiche à la place de l'emoji (thème icônes).
local function notify(player, msg, sfx, iconKey)
	if player and player.Parent then
		RNotify:FireClient(player, msg, sfx, iconKey)
	end
end

---------------------------------------------------------------- Règles
local currentEvent = nil -- { cfg, ends }
local function evKey()
	return currentEvent and currentEvent.cfg.key or nil
end

-- Capacité de la base : 4 + améliorations + bonus de niveau de maison + pass ExtraSlots (jamais plus de Config.SLOTS_MAX = 20).
local function cap(s)
	return Rules.capacity(s.data.up, s.baseLevel or 1, s.passes.ExtraSlots == true)
end
local function carryCap(d)
	return Rules.carryCapacity(d.up)
end
local function hatchTime(s, tier)
	return Rules.hatchTime(tier, s.data.up.inc, s.passes.Fast == true) * (s.passes.Lucky2 == true and Config.TRANSPARENT.lucky2Hatch or 1) -- lot 18 : pass Confort+ (-10 % fixe)
end
local function shieldTime(s)
	return Rules.shieldTime(s.data.up.lock) * (s.passes.VipBase == true and Config.VIP_SHIELD_MUL or 1) -- mission Monde : plus aucun bonus de bouclier lié à la maison (sécurité = modules achetés)
end
-- Multiplicateur de vitesse de marche (pass « Vitesse+ »), appliqué aussi à la tolérance anti-triche.
local function speedMul(s)
	return (s.passes.Speed == true and Config.SPEED_PASS_MUL or 1) * (L15.BR.boostActive(s.data.boosts, "speed15", os.time()) and 1.15 or 1) -- lot 12 B : carte Effet « vitesse +15 % »
end
local function freeSlot(s)
	for i = 1, cap(s) do
		if not s.data.slots[i] then
			return i
		end
	end
	return nil
end

-- Une passe est-elle ACTIVE ? Les passes à hasard (aucune depuis le lot 18) exigent que PolicyService ait confirmé « non restreint » (restricted == false) : restreint ou inconnu = inactive,
-- même si le joueur la possède (lot 7b : sinon une reconnexion la réactivait). Toute lecture d'une passe à hasard passe par ici.
local function passOn(s, name)
	if s.passes[name] ~= true then
		return false
	end
	local def = Config.PASSES[name]
	return not (def and def.random == true and s.restricted ~= false)
end

-- Multiplicateur de revenu : renaissances, Festin, événement, passe, collection, puis bonus de la maison évolutive (1 + 5 % à 50 %, REFONTE lot 5).
local function gmult(s)
	return Rules.multiplier(s.data.rb, s.data.up.food, L15.Rewards.isGoldenHour(Config, os.time()), s.passes.Coins2x == true, Config.collectionBonus(s.species or 0)) * Rules.levelMul(s.baseLevel or 1) * (Lot7.L18.incomeMul and Lot7.L18.incomeMul(s) or 1) * (L15.BR.boostActive(s.data.boosts, "income2", os.time()) and 2 or 1) * (Config.SHOWCASE.enabled and L15.SC.multiplier(s.data.showcase, os.time()) or 1) -- lot 12 B : carte Effet « revenus x2 » ; idée 3 : vitrine du jour (+5 %, un seul bonus actif)
end

local function income(s)
	return Rules.income(s.data.slots, cap(s), gmult(s))
end

local function luckPoints(s)
	-- lot 18 : plus AUCUNE chance payante (décision de l'utilisateur) : passes Lucky / Lucky2, pluie du serveur et Double chance ne touchent plus les probabilités.
	-- Restent les sources GRATUITES : Trèfle, événement « Pluie de chance », potion gagnée (calendrier, série, quêtes : d.luckUntil), carte « Chance +10 », week-end chanceux.
	local pts = Rules.upPoints(s.data.up.luck, evKey() == "luck", false, os.time() < s.data.luckUntil or L15.BR.boostActive(s.data.boosts, "luck10", os.time()), false, false) + L15.Rewards.activeEvents(Config, os.time()).upgradeBonus -- lot 15 : week-end chanceux (+5, gratuit, pour tous)
	return Lot7.L16.luckTotal(pts, false)
end

local function rollPet(s, eggTier, guaranteed, fixed)
	local up = fixed and 0 or Config.effectiveUp(eggTier, luckPoints(s), Config.dexTopTier(s.data.dex)) -- lot 9 : pas d'amélioration vers une rareté jamais découverte ; vague 1 : 0 pour un œuf acheté à rareté fixe
	local alien = false -- retour Studio : événement « Biome Alien » supprimé (le paramètre du tirage reste, toujours faux)
	local open = Config.debugForceTier(RunService:IsStudio()) and Config.allEventTags() or Lot7.L16.openEv(os.time()) -- A5 : espèces d'événement / de saison seulement dans leur fenêtre (A9 : toutes, Studio seulement)
	local pet = Rules.rollPet(eggTier, up, alien, rnd, guaranteed, open)
	pet.p = L15.Rewards.featuredPick(Config, L15.Rewards.rotation(Config, L15.Rewards.weekOf(os.time() // 86400)), pet.p, rnd) -- lot 15 : espèce vedette de la semaine (poids x2)
	pet.m = Rules.fitMut(pet.p, pet.m) -- lot B : la vedette change l'espèce : la variante est ramenée à une variante compatible avec la nouvelle espèce
	return pet, up, alien, open
end

---------------------------------------------------------------- Missions quotidiennes
local QUEST_TYPES = { "steal", "hatch", "earn", "train", "pvp", "discover", "sell", "castle", "rare", "secret", "duel", "typeWin", "odds", "pve", "npcTrade" } -- A11 : 5 types des lots 12 à 14

local function newQuests(s)
	local inc = math.max(income(s), 1)
	local pool = table.clone(QUEST_TYPES)
	local out = {}
	for _ = 1, 3 do
		local t = table.remove(pool, rng:NextInteger(1, #pool))
		local goal
		if t == "steal" then
			goal = rng:NextInteger(3, 7)
		elseif t == "hatch" then
			goal = rng:NextInteger(4, 9)
		elseif t == "earn" then
			goal = math.floor(math.max(1000, inc * 240))
		elseif t == "train" then
			goal = rng:NextInteger(3, 6) * 20
		elseif t == "sell" then
			goal = rng:NextInteger(2, 4)
		elseif t == "castle" or t == "rare" or t == "secret" then
			goal = 1
		elseif L15.Rewards.newQuestGoal(Config, t, 0) then -- A11 : duel, typeWin, odds, pve, npcTrade (objectifs de Config.QUESTS.newTypes)
			goal = L15.Rewards.newQuestGoal(Config, t, rng:NextNumber())
		else -- pvp, discover
			goal = rng:NextInteger(1, 2)
		end
		local bonus = Config.questBonus(t, #out + 1, s.data.story.ch)
		out[#out + 1] = { t = t, goal = goal, prog = 0, rew = math.floor(math.max(Config.QUEST_FLOOR, inc * 150)), re = bonus.egg or 0, rb = bonus.boost or 0, claimed = false }
	end
	return out
end

local function qp(s, t, n)
	for _, q in ipairs(s.data.quests) do
		if q.t == t and q.prog < q.goal then
			q.prog = math.min(q.goal, q.prog + n)
		end
	end
	if L15.QP_WEEKLY[t] and L15.weekly then
		L15.weekly(s, L15.QP_WEEKLY[t], n) -- lot 15 : quêtes de la semaine (éclosion, vol, collection)
	end
end

-- A11 : applique la progression décidée par Rewards.questKinds (événements serveur seulement). Dans L15 : limite de 200 variables locales.
function L15.qk(s, kind, info)
	for _, e in ipairs(L15.Rewards.questKinds(Config, kind, info)) do
		qp(s, e[1], e[2])
	end
end

local function ensureQuests(s)
	local today = os.time() // 86400
	if s.data.qday ~= today or #s.data.quests == 0 then
		s.data.quests = newQuests(s)
		s.data.qday = today
	end
end

---------------------------------------------------------------- Histoire (chapitres), collection et rang
local function speciesCount(d)
	local n = 0
	for _ in pairs(d.dex) do
		n += 1
	end
	return n
end

local function chapter(s)
	return Config.STORY[s.data.story.ch + 1]
end

local function storyReached(s, c)
	notify(s.player, "📜 Chapitre « " .. c.title .. " » terminé ! Réclame ta récompense (Missions > Histoire).", "claim")
end

-- Fait avancer le chapitre en cours si son type correspond. info = { rival = n, tier = n } selon l'événement.
local function sp(s, kind, n, info)
	local c = chapter(s)
	local st = s.data.story
	if not c or c.type ~= kind or st.prog >= c.goal then
		return
	end
	if c.rival and (not info or info.rival ~= c.rival) then
		return
	end
	if c.tier and (not info or (info.tier or 0) < c.tier) then
		return
	end
	st.prog = math.min(c.goal, st.prog + n)
	if st.prog >= c.goal then
		storyReached(s, c)
	end
end

-- Chapitres fondés sur un état (espèces découvertes, renaissances).
local function storyRefresh(s)
	local c = chapter(s)
	local st = s.data.story
	if not c or st.prog >= c.goal then
		return
	end
	local value
	if c.type == "species" then
		value = s.species
	elseif c.type == "rebirth" then
		value = s.data.rb
	end
	if value and value > st.prog then
		st.prog = math.min(c.goal, value)
		if st.prog >= c.goal then
			storyReached(s, c)
		end
	end
end

local function updateSign(s)
	local r = Config.rankFor(s.data.story.ch)
	s.plot.nameLabel.Text = "🏠 Base de " .. s.player.DisplayName .. " · " .. r.emoji .. " " .. r.name .. Config.crestText(s.data.up.crest) -- Blason du Nid (prestige, 2026-12-14)
end

---------------------------------------------------------------- Statistiques de succès (l'énigme du jour est dans HenQuest)
local function statValues(s)
	local d = s.data
	return { hatched = d.hatched, stolen = d.stolen, species = s.species, rb = d.rb, puzzles = d.puzzle.solved, tower = d.battle.best, fragments = d.puzzle.fragments, index = Config.indexCount(d.dex) } -- index : Grand Index (finalité, 2026-12-14), compté sur le dex du SERVEUR
end

---------------------------------------------------------------- Synchronisation client
local function snapshot(s)
	local d = s.data
	local slots = {}
	for i = 1, Config.SLOTS_MAX do
		local sl = d.slots[i]
		if sl and sl.k == "e" then
			slots[i] = { k = "e", t = sl.t, ends = sl.ends }
		elseif sl then
			slots[i] = { k = "p", p = sl.p, s = sl.s, m = sl.m, o = sl.o, f = sl.f } -- lot 10 : o absent (pet ancien) = « — » côté client ; idée 2 : f = 2 (forme 2)
		else
			slots[i] = false
		end
	end
	local today = os.time() // 86400
	local l15 = L15.view and L15.view(s) or nil -- lot 15 : série, sac, quêtes bonus et de la semaine, événements, réglage PNJ
	return {
		up = d.up,
		slots = slots,
		rb = d.rb,
		dex = d.dex,
		mult = gmult(s),
		evo = d.evo, -- idée 2 : évolutions par espèce
		cap = cap(s),
		baseLevelFloor = d.baseLevelFloor,
		carry = #s.carry,
		carryCap = carryCap(d),
		passes = s.passes,
		starter = s.data.starter == true,
		dailyReady = l15 ~= nil and l15.streak.state ~= "done" or d.daily ~= today, -- lot 15 : série de 7 jours (pastille rouge du menu Bonus)
		streak = l15 ~= nil and l15.streak.day or 1,
		l15 = l15,
		stolen = d.stolen,
		hatched = d.hatched,
		cine = d.cine,
		hf = Lot7.HatchFloor.sanitize(d.hf), -- éclosion 3D : plancher d'animation
		quests = d.quests,
		equip = d.equip,
		luckLeft = math.max(0, d.luckUntil - os.time()),
		story = { ch = d.story.ch, prog = d.story.prog },
		pity = d.pity,
		species = s.species,
		collection = Config.collectionBonus(s.species),
		runes = s.runes,
		hen = Hen and Hen.snapshot(s) or nil, -- énigme de la Mère Poule : étape, plumes, indices (lot 6) ; aucun indice n'est envoyé avant le ramassage de la plume
		puzzleDone = d.puzzle.day == today,
		puzzleSolved = d.puzzle.solved,
		ach = d.ach,
		stats = statValues(s),
		baseScore = d.baseScore,
		away = math.floor(d.pendingAway),
		battle = { pvp = { trophies = d.battle.pvp.trophies, season = d.battle.pvp.season, wins = d.battle.pvp.wins, losses = d.battle.pvp.losses, hasDefense = #d.battle.pvp.defense > 0, fightsLeft = math.max(0, Config.PVP.dailyFights - (d.battle.pvp.day == os.time() // 86400 and d.battle.pvp.fights or 0)) }, team = d.battle.team, best = d.battle.best, fightsLeft = math.max(0, Config.TOWER.dailyFights + Lot7.L16.arenaExtra(s) - (d.battle.day == os.time() // 86400 and d.battle.fights or 0)), repeatsLeft = math.max(0, Config.TOWER.dailyRepeats + Lot7.L16.arenaExtra(s) - (d.battle.day == os.time() // 86400 and d.battle.repeats or 0)),
			duel = { w = d.battle.duel and d.battle.duel.w or 0, l = d.battle.duel and d.battle.duel.l or 0 }, pve = { w = d.battle.pve and d.battle.pve.w or 0, l = d.battle.pve and d.battle.pve.l or 0 }, league = L15.Duel.leagueText(Config.LEAGUES, d.battle.pvp.trophies) }, -- lot 13 : ratios duel / PvE, ligue
		baseLevel = s.baseLevel,
		welcome = s.welcome, -- œuf de bienvenue : wait / offered / none (onboarding)
		newbie = s.newbie == true, -- protection débutant active (lot 4)
		tokens = d.tokens.remoteSteal, -- lot 7 : jetons du Corbeau, réglage, journal « Qui m'a volé ? », offres masquées (PolicyService), bonus serveur
		ravenLeft = Lot7.ravenLeft and Lot7.ravenLeft(s) or 0,
		settings = { blockFriendRavens = d.settings.blockFriendRavens == true, duelOff = d.settings.duelOff == true },
		stealLog = d.stealLog,
		restricted = s.restricted ~= false, -- vrai tant que PolicyService n'a pas confirmé « non restreint » (repli prudent : offres à hasard masquées)
		srv = Lot7.serverBuffs and Lot7.serverBuffs() or { luck = 0 },
		cal = Lot7.Cal.snapshot and Lot7.Cal.snapshot(s) or nil, -- lot 9b : vue du calendrier (le jour est décidé ICI, jamais par le client)
		l16 = Lot7.L16.view and Lot7.L16.view(s) or nil, -- lot 16 : achats uniques, saison (résumé), débordement, Double chance, pose, tickets d'arène
		dd = d.dd, -- 2026-12-16 : défi des espèces du jour (état serveur ; affichage par DailyDex.view côté client)
		onb = L15.Onb.view(s.data.onb, os.time()), -- lot 17 : étape de l'onboarding { index, total, text, target, prog, goal } ; nil = terminé, passé ou coupé
	}
end

local function pushStats(s)
	local d = s.data
	local p = s.player
	p:SetAttribute("Coins", d.coins)
	p:SetAttribute("Speed", d.speed)
	p:SetAttribute("Income", income(s))
	s.lsCoins.Value = math.floor(math.min(d.coins, 9e15))
	s.lsSpeed.Value = math.floor(d.speed)
	s.lsRb.Value = d.rb
	s.lsRank.Value = Config.rankFor(d.story.ch).name
end

local function sync(s)
	pushStats(s)
	RState:FireClient(s.player, snapshot(s))
end

---------------------------------------------------------------- Vigilance des territoires et protection débutant (lot 4)
-- Vols réussis par territoire (horodatages os.clock) : Guard.vigilance en tire le bonus de vue et d'ouïe des gardiens de CE territoire.
local vigilSteals = {}
local function recordSteal(terr)
	local now = os.clock()
	local list = Guard.vigilancePrune(vigilSteals[terr] or {}, now, Config.VIGILANCE)
	list[#list + 1] = now
	vigilSteals[terr] = list
end
local function vigilanceOf(terr)
	return Guard.vigilance(vigilSteals[terr] or {}, os.clock(), Config.VIGILANCE)
end
-- Protection débutant : moins de Config.NEWBIE.minutes de jeu cumulées ET maison sous le niveau Config.NEWBIE.untilLevel (sauf fin anticipée).
local function isNewbie(s)
	return Config.isNewbie(s.data.played, s.baseLevel, s.data.newbieOff)
end

---------------------------------------------------------------- Vitesse / étourdissement
-- Rarétés des œufs portés (liste d'indices) : le poids du portage dépend de la rareté (Config.CARRY.weight, produit, plancher 0,70).
local function carryTiers(s)
	local out = {}
	for i, e in ipairs(s.carry) do
		out[i] = e.t
	end
	return out
end
-- Boue (Mara) : vitesse x Config.TRAPS.mudMul tant que le joueur est encore « embourbé » dans l'un des territoires (états de Traps par territoire).
local function mudMulOf(s)
	local m = 1
	local now = os.clock()
	for _, ps in pairs(s.traps or {}) do
		m = math.min(m, Traps.mudMul(ps, now, Config.TRAPS))
	end
	return m
end
local function applySpeed(s)
	local hum = getHum(s.player)
	if hum and s.stun <= 0 then
		local ws = Config.walkSpeed(s.data.speed) * speedMul(s) * Config.carryMul(carryTiers(s)) * mudMulOf(s) * ((s.slowUntil or 0) > os.clock() and (s.slowMul or 1) or 1)
		if math.abs(hum.WalkSpeed - ws) > 0.05 then
			hum.WalkSpeed = ws
		end
	end
end

---------------------------------------------------------------- Badge débutant, porte de base (lot 4)
-- Met à jour la protection débutant d'un joueur : attribut `Newbie` (le client l'affiche), badge 🐣 au-dessus de la tête (recréé après chaque réapparition).
local function refreshNewbie(s)
	local nb = isNewbie(s)
	if nb ~= s.newbie then
		local was = s.newbie
		s.newbie = nb
		s.player:SetAttribute("Newbie", nb)
		if was == true and not nb then
			notify(s.player, "⚔️ Protection débutant terminée : tu peux voler les autres joueurs, et ils peuvent te voler.")
		end
	end
	local char = s.player.Character
	local adornee = char and (char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart"))
	if nb and adornee and not (s.badge and s.badge.Parent and s.badge.Adornee == adornee) then -- recréé après chaque réapparition (nouveau personnage)
		if s.badge then
			s.badge:Destroy()
			s.badge = nil
		end
		do
			local gui = Instance.new("BillboardGui")
			gui.Name = "NewbieBadge"
			gui.Adornee = adornee
			-- lot taille 2 (retour Studio : poussin posé sur l'œuf porté) : 0,9 stud (taille en studs, plus 44 px fixes), texte <= 14 px, masqué pendant
			-- qu'un œuf est porté (rebuildCarry) ; le joueur lui-même ne le voit pas (bouton « Je suis prêt pour le PvP » pour lui)
			gui.Size = UDim2.fromScale(0.9, 0.9)
			gui.StudsOffsetWorldSpace = Vector3.new(0, 1.9, 0)
			gui.MaxDistance = 80
			gui.PlayerToHideFrom = s.player
			gui.Enabled = #s.carry == 0
			local t = Instance.new("TextLabel")
			t.BackgroundTransparency = 1
			t.Size = UDim2.fromScale(1, 1)
			t.Font = Enum.Font.GothamBold
			t.TextScaled = true
			t.TextSize = 14
			t.Text = "🐣"
			t.Parent = gui
			local lim = Instance.new("UITextSizeConstraint")
			lim.MaxTextSize = 14
			lim.Parent = t
			gui.Parent = adornee
			s.badge = gui
		end
	elseif not nb and s.badge then
		s.badge:Destroy()
		s.badge = nil
	end
end

-- Barrière lumineuse de la porte de base : un mur de lumière sur le bord de la base qui regarde la place (aucune collision : le serveur refuse le vol).
local function setDoorBarrier(s, on)
	if on and not s.doorPart and s.plot then
		local half = math.max(s.plot.platform.Size.X / 2, (Config.baseExtent(s.baseLevel or 1)))
		local p = Instance.new("Part")
		p.Name = "DoorBarrier"
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.Material = Enum.Material.Neon
		p.Color = Color3.fromRGB(255, 120, 90)
		p.Transparency = 0.6
		p.Size = Vector3.new(half * 2, 7, 0.4)
		p.CFrame = s.plot.cf * CFrame.new(0, 4.5, -(half + 0.2))
		p.Parent = s.plot.model
		s.doorPart = p
	elseif not on and s.doorPart then
		s.doorPart:Destroy()
		s.doorPart = nil
	end
end

---------------------------------------------------------------- Œufs portés
local function rebuildCarry(s)
	s.player:SetAttribute("Carry", #s.carry) -- le client évite les plans de caméra quand un œuf est porté
	if s.badge then
		s.badge.Enabled = #s.carry == 0 -- lot taille 2 : rien d'empilé au-dessus de l'œuf porté
	end
	for _, p in ipairs(s.carryParts) do
		p:Destroy()
	end
	s.carryParts = {}
	local char = s.player.Character
	local root = getRoot(s.player)
	if not (char and root) then
		return
	end
	-- lot taille 2 : œuf porté de 1,1 stud (Builder.carryEgg : ni lumière ni effets), tenu 0,3 stud au-dessus du HAUT de la tête (Config.carryOffset) ;
	-- avant : œuf de 1,8 à 2,9 studs soudé 3,4 studs au-dessus du centre du HumanoidRootPart (dans la tête) avec PointLight, halo et orbite
	local head = char:FindFirstChild("Head")
	local anchor = (head and head:IsA("BasePart")) and head or root
	for i, e in ipairs(s.carry) do
		local egg = Builder.carryEgg(e.t)
		local off = CFrame.new(0, Config.carryOffset(i, anchor == head and head.Size.Y or nil), 0)
		egg.CFrame = anchor.CFrame * off
		local w = Instance.new("Weld")
		w.Part0 = anchor
		w.Part1 = egg
		w.C0 = off
		w.Parent = egg
		egg.Parent = char
		CollectionService:AddTag(egg, "CarryEgg") -- balancement pendant la course (client)
		s.carryParts[i] = egg
	end
	-- colonne de lumière : le porteur d'un œuf Légendaire ou plus est visible de loin (BillboardGui, portée Config.CARRY.beamRange, détruit avec les œufs)
	local top = 0
	for _, e in ipairs(s.carry) do
		top = math.max(top, e.t)
	end
	if top >= Config.CARRY.beamTier then
		local gui = Instance.new("BillboardGui")
		gui.Name = "CarryBeam"
		gui.Adornee = root
		gui.Size = UDim2.fromOffset(22, 640)
		gui.ExtentsOffset = Vector3.new(0, 0.5, 0)
		gui.MaxDistance = Config.CARRY.beamRange
		gui.AlwaysOnTop = true
		gui.PlayerToHideFrom = s.player -- lot taille 2 : repère pour les AUTRES joueurs ; le porteur ne voit pas la colonne (elle lui masquait la vue)
		local col = Instance.new("Frame")
		col.Name = "Column"
		col.Size = UDim2.fromScale(1, 1)
		col.BorderSizePixel = 0
		col.BackgroundColor3 = Config.TIERS[top].color
		col.BackgroundTransparency = 0.25
		col.Parent = gui
		local fade = Instance.new("UIGradient")
		fade.Rotation = 90
		fade.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) })
		fade.Parent = col
		gui.Parent = root
		s.carryParts[#s.carryParts + 1] = gui
	end
end

---------------------------------------------------------------- Nids des rivaux
local function setNestEgg(n, tier)
	n.egg = tier
	n.born = os.clock() -- mission vol/gardiens : un œuf intact depuis Heist.CFG.staleSeconds est remplacé (slowTick)
	if n.eggPart then
		n.eggPart:Destroy()
		n.eggPart = nil
	end
	if not tier then
		return
	end
	local egg = Builder.egg(tier, true)
	egg.CFrame = CFrame.new(n.ground and (n.ground + Vector3.new(0, Builder.nestEggY(tier), 0)) or n.pos) -- retours Studio 4 : posé dans la paille du nid
	egg:SetAttribute("Guarded", Config.TERR[n.terr] ~= nil and (Config.TERR[n.terr].guards or 0) > 0) -- lot graphismes 4 : bulle « nid surveillé » côté client
	egg.Parent = n.folder
	n.eggPart = egg
	CollectionService:AddTag(egg, "EggShake") -- animé côté client (rebond ; pas d'attribut Ends = pas de tremblement)
	local pr = Instance.new("ProximityPrompt")
	pr.ActionText = "Voler l'œuf"
	pr.ObjectText = "Œuf " .. Config.TIERS[tier].name
	pr.HoldDuration = Config.stealTime(0, n.terr) -- temps de vol propre au territoire (sauvage 0,8 / Gus 1,3 / Mara 2,2 / Zed 3,5)
	pr.MaxActivationDistance = 10
	pr.RequiresLineOfSight = false
	pr:SetAttribute("Terr", n.terr)
	pr:SetAttribute("Kind", "Nest")
	pr:SetAttribute("Nest", n.index)
	pr:SetAttribute("Rival", n.rival) -- le client masque le prompt tant que la zone est verrouillée
	pr:SetAttribute("Tier", tier) -- mission vol/gardiens : le client affiche le verrou de rareté (Heist) ; le serveur décide
	pr.Parent = egg
	CollectionService:AddTag(pr, "StealPrompt")
	Builder.sign(egg, Config.TIERS[tier].name, Config.TIERS[tier].color, 3, 160)
end

for i, n in ipairs(world.nests) do
	n.index = i
	setNestEgg(n, wpick(Config.foldWeights(n.weights or Config.RIVALS[n.rival].weights))) -- enclos sauvage : poids propres (Config.TERR.wild)
end

---------------------------------------------------------------- Pads d'une base
local hatch, speedUpEgg -- déclarations anticipées

local function clearPad(s, i)
	local pad = s.plot.pads[i]
	if pad.content then
		local gp = pad.content:GetAttribute("GuardParts")
		if s.guardBudget and gp then
			s.guardBudget.used = math.max(0, s.guardBudget.used - gp)
		end
		pad.content:Destroy()
		pad.content = nil
	end
	s.labels[i] = nil
end

local function refreshPad(s, i, animate)
	clearPad(s, i)
	local d = s.data
	local pad = s.plot.pads[i]
	local locked = i > cap(s)
	pad.locked = locked
	pad.lock.Enabled = locked
	if locked then
		local lbl = pad.lock:FindFirstChild("Text")
		if lbl then
			lbl.Text = Config.slotHint(i, cap(s), s.data.up.slots, s.baseLevel or 1, s.passes.ExtraSlots == true) -- cadenas + coût du prochain emplacement
		end
	end
	pad.part.Transparency = locked and 0.25 or 0.7
	pad.part.Color = locked and Color3.fromRGB(40, 40, 45) or Color3.new(1, 1, 1)
	pad.frame.Color = locked and Color3.fromRGB(50, 52, 58) or s.plot.color
	pad.frame.Material = locked and Enum.Material.SmoothPlastic or Enum.Material.Neon
	local sl = d.slots[i]
	if locked or not sl then
		return
	end
	local content = Instance.new("Model")
	content.Name = "Content"
	content.Parent = pad.part
	pad.content = content

	if sl.k == "e" then
		local egg = Builder.egg(sl.t, true)
		egg.CFrame = pad.part.CFrame * CFrame.new(0, 1.9, 0)
		egg:SetAttribute("Ends", sl.ends)
		egg:SetAttribute("ShieldUntil", type(sl.shield) == "number" and sl.shield or 0) -- lot graphismes 4 : bulle de protection côté client tant que le bouclier dure
		CollectionService:AddTag(egg, "EggShake")
		egg.Parent = content
		s.guardBudget = s.guardBudget or { used = 0 }
		Builder.nest(pad.part.Position + Vector3.new(0, 0.3, 0), content, sl.t, s.guardBudget) -- l'œuf repose sur une protection selon sa rareté
		local pr = Instance.new("ProximityPrompt")
		pr.ActionText = "Voler l'œuf"
		pr.ObjectText = "Œuf de " .. s.player.DisplayName
		pr.HoldDuration = Config.stealTime(0)
		pr.MaxActivationDistance = 10
		pr.RequiresLineOfSight = false
		pr:SetAttribute("Kind", "Pad")
		pr:SetAttribute("Owner", s.player.UserId)
		pr:SetAttribute("Slot", i)
		pr.Parent = egg
		CollectionService:AddTag(pr, "StealPrompt")
		local cd = Instance.new("ClickDetector")
		cd.MaxActivationDistance = 40
		cd.Parent = egg
		cd.MouseClick:Connect(function(who)
			speedUpEgg(s, i, who)
		end)
		-- texte écrit dès la pose (jamais d'étiquette vide avant le premier passage du client ou du tick serveur) et clé d'état mémorisée : le tick
		-- serveur ne le réécrit qu'au prochain changement de EggTimer.serverKey (audit perf #12)
		local now = os.time()
		local lbl = Builder.sign(egg, K8.EggTimer.text(Config, sl.ends, sl.shield, now) or "", Config.TIERS[sl.t].color, 3, 200)
		K8.timerKey[lbl] = lbl.Text ~= "" and K8.EggTimer.serverKey(sl.ends, sl.shield, now) or nil
		s.labels[i] = lbl
	else
		local model, lift, labelY = Builder.pet(sl.p, sl.s, sl.m, sl.f) -- idée 2 : forme 2 (agrandie, anneau)
		model.Parent = content
		model:PivotTo(pad.part.CFrame * CFrame.new(0, 0.2 + lift, 0))
		CollectionService:AddTag(model, "Bob")
		model:SetAttribute("Seed", i * 17 + sl.p) -- désynchronise les clignements et les regards entre pets
		if animate then
			model:SetAttribute("Born", workspace:GetServerTimeNow())
			CollectionService:AddTag(model, "PopIn")
		end
		-- étiquette de pet : visible à travers les murs, à 60 studs ; icône PNG de l'espèce à gauche (emoji de repli si l'icône manque)
		local iconKey = Lot7.IconKeys.known(Config.ICONS, Lot7.IconKeys.species(Config.BESTIARY, sl.p))
		s.labels[i] = Builder.sign(model.PrimaryPart, "", Config.TIERS[Config.PETS[sl.p].tier].color, labelY, 220, { alwaysOnTop = true, maxDist = 60, icon = iconKey ~= nil, iconUrl = Lot7.iconUrl(iconKey) })
		if iconKey then
			s.labels[i]:SetAttribute("IconKey", iconKey)
		end
	end
end

local function refreshAllPads(s)
	for i = 1, Config.SLOTS_MAX do
		refreshPad(s, i)
	end
end

-- Capacité modifiée (niveau de maison, pass) : seuls les emplacements dont l'état verrouillé change, ou qui affichent un coût, sont rafraîchis ;
-- les emplacements occupés ne sont JAMAIS recréés.
local function refreshLocks(s)
	local c = cap(s)
	for i = 1, Config.SLOTS_MAX do
		local pad = s.plot.pads[i]
		if pad and (pad.locked ~= (i > c) or i == c + 1 or pad.hintShown) then
			refreshPad(s, i)
			pad.hintShown = (i > c) and i == c + 1 or nil
		end
	end
end

---------------------------------------------------------------- Retour / chute des œufs portés
local function returnEgg(e)
	if e.rival then
		local home = e.nest and world.nests[e.nest]
		if home then -- l'œuf regagne SON nid (même si un autre œuf y est réapparu entre-temps : le nid est remis tel qu'il était)
			setNestEgg(home, e.t)
			return
		end
		for pass = 1, 2 do -- d'abord un nid libre de SON territoire (clé `terr`), à défaut n'importe quel nid libre du même rival
			for _, n in ipairs(world.nests) do
				if n.rival == e.rival and not n.egg and (pass == 2 or n.terr == e.terr) then
					setNestEgg(n, e.t)
					return
				end
			end
		end
	elseif e.from then
		local vp = Players:GetPlayerByUserId(e.from)
		local vs = vp and sessions[vp]
		if vs then
			local i = freeSlot(vs)
			if i then
				vs.data.slots[i] = { k = "e", t = e.t, ends = os.time() + e.rem, shield = os.time() + shieldTime(vs), nst = e.nst, rv = e.rv, rvAt = e.rvAt, og = e.og, fx = e.fx } -- vitrine : l'origine suit l'œuf ; lot 18 : la créature garantie aussi
				refreshPad(vs, i)
				notify(vs.player, "🥚 Ton œuf t'a été rendu !")
				sync(vs)
			end
		end
	end
end

local function dropCarry(s)
	if #s.carry == 0 then
		return
	end
	for _, e in ipairs(s.carry) do
		returnEgg(e)
	end
	s.carry = {}
	rebuildCarry(s)
	applySpeed(s)
	if s.player.Parent then
		sync(s)
	end
end

local function afterTake(s, msg, sfx)
	rebuildCarry(s)
	applySpeed(s)
	sync(s)
	notify(s.player, msg or "🥚 Œuf volé ! Rapporte-le vite à ta base.", sfx or "steal")
end

---------------------------------------------------------------- Pets suiveurs (le déplacement est calculé côté client, le serveur ne fait que créer les modèles)
local followersFolder = Instance.new("Folder")
followersFolder.Name = "Followers"
followersFolder.Parent = workspace

local function clearFollowers(s)
	for _, m in ipairs(s.followers) do
		m:Destroy()
	end
	s.followers = {}
end

local function rebuildFollowers(s)
	clearFollowers(s)
	local d = s.data
	local clean = {}
	for _, i in ipairs(d.equip) do
		local sl = validSlot(i) and d.slots[i]
		if sl and sl.k == "p" then
			clean[#clean + 1] = i
		end
	end
	d.equip = clean
	local root = getRoot(s.player)
	if not root or not alive(s.player) then
		return
	end
	for n, i in ipairs(d.equip) do
		local sl = d.slots[i]
		local m = Builder.follower(sl.p, sl.s, sl.m, sl.f)
		m.Name = "Follower"
		m:SetAttribute("OwnerId", s.player.UserId)
		m:SetAttribute("Idx", n)
		m:PivotTo(root.CFrame * CFrame.new((n - 2) * 3, -2, 4))
		m.Parent = followersFolder
		CollectionService:AddTag(m, "Follower")
		s.followers[#s.followers + 1] = m
	end
end

---------------------------------------------------------------- Annonces (ce serveur + tous les serveurs)
-- Lot 20 : iconKey (facultatif) = icône PNG de la créature citée (le texte ne contient plus d'emoji de créature) ; transmise aussi aux autres serveurs.
local function announce(text, iconKey)
	for _, pl in ipairs(Players:GetPlayers()) do
		notify(pl, text, nil, iconKey)
	end
	task.spawn(function()
		pcall(function()
			MessagingService:PublishAsync("ChipeAnnounce", { sid = Data.SERVER_ID, text = text, ik = type(iconKey) == "string" and iconKey or nil })
		end)
	end)
end
task.spawn(function() -- SubscribeAsync attend le réseau : ne pas bloquer le démarrage du serveur
	pcall(function()
		MessagingService:SubscribeAsync("ChipeAnnounce", function(msg)
			local m = msg.Data
			if type(m) == "table" and m.sid ~= Data.SERVER_ID and type(m.text) == "string" then
				local ik = (type(m.ik) == "string" and Config.ICONS[m.ik] ~= nil) and m.ik or nil -- clé inconnue d'un autre serveur : ignorée
				for _, pl in ipairs(Players:GetPlayers()) do
					notify(pl, m.text, nil, ik)
				end
			end
		end)
	end)
end)

---------------------------------------------------------------- Progression de la base (niveau d'après le score pondéré par la rareté)
-- Niveau de maison d'après le score pondéré par la rareté, la rareté découverte (niveaux 7 et 8) et le plancher sauvegardé (jamais de recul).
-- Lot Mythique (2026-12-13) : le niveau atteint devient le plancher sauvegardé, pour qu'un seuil relevé (niveaux 6 et 7) ne fasse jamais reculer
-- une maison déjà construite (le score ne baisse jamais en jeu : aucun effet pour un joueur qui progresse normalement).
local function levelOf(s)
	local lv = Config.baseLevel(s.data.baseScore, s.data.dex, s.data.baseLevelFloor)
	if lv > (tonumber(s.data.baseLevelFloor) or 1) then
		s.data.baseLevelFloor = lv
	end
	return lv
end
-- Reconstruit l'apparence de la base au niveau courant et publie le niveau (attributs lus par le client : animation de montée de niveau, interface).
-- Une vraie montée (célébration demandée, niveau supérieur à celui déjà construit) lance l'animation : l'ancienne maison reste le temps de l'effet (Config.UPGRADE_FX),
-- les pads ne sont pas recréés (refreshLocks). `force` reconstruit sans animation (modèles Blender arrivés, renaissance).
-- Lot 8B-meubles : meubles des lots 18 et 19 dans la maison BaseUpgrade que Builder.baseUpgrade vient de créer. Repère : attributs DecorY / DecorZ
-- posés par Builder (centre du bâtiment au plancher, repère de plot.cf). Idempotent (HouseDecor), part avec la maison quand elle est démolie.
function K8.houseDecor(plot, level)
	local house = plot and plot.model and plot.model:FindFirstChild("BaseUpgrade")
	if not house then
		return
	end
	if house:GetAttribute("Furnished") == true then -- lot modèles texturés : maison r2 déjà meublée (lit, table, chaises...) : aucun meuble en double
		return
	end
	local y, z = house:GetAttribute("DecorY"), house:GetAttribute("DecorZ")
	task.spawn(function()
		local ok, err = pcall(K8.HouseDecor.apply, house, level, {
			offset = { 0, type(y) == "number" and y or 1.6, type(z) == "number" and z or 0 }, data = K8.HouseDecorData, useAssets = Config.Assets.Enabled == true,
			Config = Config, -- audit 2 (B6) : filtre Config.isBlockedClass sur les modèles chargés
		})
		if not ok then
			K8.warn("HouseDecor", tostring(err))
		end
	end)
end
-- Lot modèles texturés : porte et portail des maisons entrables. Le serveur revalide tout : la base du prompt, la distance (12 studs), le propriétaire.
-- Un autre joueur ne peut qu'OUVRIR la porte, et seulement s'il est DANS la maison (jamais coincé à l'intérieur) ; elle se referme seule 4 s plus tard.
function K8.houseDoor(player, prompt)
	local ss, r = sessions[player], getRoot(player)
	local kind = prompt:GetAttribute("Kind") == "gate" and "gate" or "door"
	local idx = prompt:GetAttribute("Plot")
	if not (ss and r and alive(player) and type(idx) == "number" and prompt.Parent and prompt.Parent:IsA("BasePart")) then
		return
	end
	if (r.Position - prompt.Parent.Position).Magnitude > 12 then
		return
	end
	local owner = nil
	for _, other in pairs(sessions) do
		if other.plot and other.plot.index == idx then
			owner = other
		end
	end
	if not owner then
		return
	end
	if owner == ss then
		Builder.toggleHouseDoor(ss.plot, kind)
	elseif kind == "door" and Builder.insideHouse(owner.plot, r.Position) then
		Builder.toggleHouseDoor(owner.plot, "door", true)
		local plot = owner.plot
		task.delay(4, function()
			Builder.toggleHouseDoor(plot, "door", false)
		end)
	end
end
local function applyBase(s, celebrate, force)
	local level = levelOf(s)
	local before = s.baseLevel
	s.baseLevel = level
	local built = s.baseBuilt
	local rose = celebrate and built ~= nil and level > built
	if s.plot and (built ~= level or force) then
		s.plot.padsChanged = nil
		Builder.baseUpgrade(s.plot, level, rose and { animate = true } or nil)
		s.baseBuilt = level
		if s.plot.padsChanged then -- lot modèles texturés : pads déplacés vers les SlotPet / hors des murs de la maison : pets et œufs reposés dessus
			s.plot.padsChanged = nil
			refreshAllPads(s)
		end
		Lot7.secRefresh(s) -- mission Monde : postes et appareils de sécurité reposés (la clôture suit la taille de la base)
		K8.houseDecor(s.plot, level) -- lot 8B-meubles : décor intérieur cumulé du niveau, posé sur la nouvelle maison (hors du thread courant : LoadAsset cède la main)
		if rose then
			local plot = s.plot
			task.delay(Config.UPGRADE_FX.seconds, function()
				if plot.upgrading then
					Builder.finishUpgrade(plot)
				end
			end)
		end
	end
	if before ~= nil and level > before then
		tele.log(s.player, "house_level_reached", s.data.played, "_l" .. level)
	end
	if s.plot and before ~= level then
		refreshLocks(s) -- la capacité dépend du niveau : cadenas et coûts à jour, pets déjà posés intacts
	end
	s.player:SetAttribute("BaseLevel", level)
	s.player:SetAttribute("BaseScore", s.data.baseScore)
	if rose or (celebrate and before and level > before) then
		local lv = Config.BASE_LEVELS[level]
		local text = Config.upgradeBanner(level)
		local player = s.player
		-- la bannière, la fanfare et les confettis arrivent au début de la fête (après échafaudage, poussière et échange des maisons : 2,7 s)
		task.delay(Config.UPGRADE_FX.scaffold + Config.UPGRADE_FX.dust + Config.UPGRADE_FX.swap, function()
			notify(player, text, "levelup")
		end)
		if level >= Config.UPGRADE_FX.announceFrom then
			announce("🏠 " .. player.DisplayName .. " passe au niveau " .. level .. " : " .. lv.emoji .. " " .. lv.name .. " !")
		end
		sync(s)
	end
end

-- Les modèles Blender arrivent APRÈS l'entrée des premiers joueurs : une fois un groupe chargé, on reconstruit la base et les pads déjà affichés
-- (sinon le repli procédural resterait visible jusqu'au prochain changement de niveau).
onAssetsLoaded = function()
	pcall(Builder.refreshCarousel) -- lot taille : œufs du carrousel à la vraie forme (modèles des raretés)
	for _, s in pairs(sessions) do
		pcall(function()
			applyBase(s, false, true)
			refreshAllPads(s)
		end)
	end
end

---------------------------------------------------------------- Éclosion
-- Lot 10 : annonces d'un tirage d'après Odds.fx. Monde (N >= 1 000 000 ou rareté >= Secret) et ancienne règle (bandeau serveur, mutation >= Alien, Colossal) :
-- tous les serveurs ; serveur seul : N >= 10 000 ou Ultra Rare ; panneau « 1 sur N » au-dessus du pad pendant quelques secondes dès N >= 1 000 (visible de tous).
function Lot7.oddsAnnounce(s, i, def, p, odds, fx)
	-- lot 20 : texte sans emoji de créature ; l'interface affiche l'icône PNG de l'espèce (iconKey) si elle est publiée
	local text = "🌟 " .. s.player.DisplayName .. " vient d'obtenir " .. Config.petName(p.p, p.s, p.m) .. " !" .. (odds and (" (" .. Lot7.Odds.label(odds) .. ")") or "")
	local ik = Lot7.IconKeys.species(Config.BESTIARY, p.p)
	if Config.tierAtLeast(def.tier, "serverBanner") or p.m >= 5 or p.s == 5 or fx.announceWorld then
		announce(text, ik)
	elseif fx.announceServer then
		for _, pl in ipairs(Players:GetPlayers()) do
			notify(pl, text, nil, ik)
		end
	end
	local pad = s.plot and s.plot.pads[i]
	if fx.billboard and Config.HATCH_FX.Enabled and pad and pad.part then
		pcall(function()
			local bb = Instance.new("BillboardGui")
			bb.Name = "OddsBillboard"
			bb.Size = UDim2.fromOffset(220, 44)
			bb.StudsOffsetWorldSpace = Vector3.new(0, 9, 0)
			bb.AlwaysOnTop = true
			bb.MaxDistance = 160
			local lab = Instance.new("TextLabel")
			lab.Size = UDim2.fromScale(1, 1)
			lab.BackgroundTransparency = 1
			lab.Font = Enum.Font.GothamBold
			lab.TextScaled = true
			lab.Text = "✦ " .. Lot7.Odds.label(odds) .. " ✦"
			lab.TextColor3 = Config.TIERS[def.tier].color
			lab.TextStrokeTransparency = 0
			lab.Parent = bb
			local cap = Instance.new("UITextSizeConstraint") -- polish : TextScaled borné
			cap.MaxTextSize, cap.MinTextSize = 30, 12
			cap.Parent = lab
			bb.Parent = pad.part
			game:GetService("Debris"):AddItem(bb, Config.HATCH_FX.billboardSeconds)
		end)
	end
end

-- Vague 1 (A4-02) : fin du mode « discret » (arrivée) au premier vrai geste du joueur (déplacement, action, invite) : les éclosions faites
-- en silence depuis l'arrivée (œufs finis hors ligne) sont résumées en UN message, sans rafale d'animations.
function Lot7.endQuiet(s)
	if not s or not s.quiet then
		return
	end
	s.quiet = false
	local list = s.quietList or {}
	s.quietList = nil
	if #list > 0 then
		local shown = {}
		for n = 1, math.min(#list, 4) do
			shown[n] = list[n]
		end
		notify(s.player, "🐣 Pendant ton absence, " .. #list .. " œuf(s) ont éclos : " .. table.concat(shown, ", ") .. (#list > 4 and "…" or "") .. ". Va voir ta base !", "claim")
	end
end
-- Vague 1 (vente) : base pleine : comment libérer un emplacement (le bouton « Vendre » est dans 📖 Pets, onglets Œufs et Pets).
Lot7.FULL_MSG = "Base pleine ! Ouvre 📖 Pets et touche « Vendre » sur un œuf ou un pet : tu récupères des pièces et libères un emplacement."
-- Vague 1 (vente) : un emplacement vendu quitte la liste des suiveurs ET l'équipe de combat (sinon l'équipe pointait un emplacement vide ou un autre pet).
function Lot7.dropSlot(s, i)
	for _, list in ipairs({ s.data.equip, s.data.battle and s.data.battle.team or {} }) do
		for n = #list, 1, -1 do
			if list[n] == i then
				table.remove(list, n)
			end
		end
	end
end
Lot7.PASSIVE = {

 sync = true, shopEv = true, seasonView = true, top = true, ravenList = true, cineSeen = true, evoPreview = true, onbSkip = true, onbNext = true, onbReplay = true, hatchSeen = true }

function hatch(s, i, quiet)
	local d = s.data
	local sl = d.slots[i]
	if not sl or sl.k ~= "e" then
		return
	end
	local eggT = Config.debugForceTier(RunService:IsStudio()) or sl.t -- A9 : Config.Debug.forceHatch, Studio seulement (nil en production)
	local fixedEgg = sl.fx ~= nil -- vague 1 : œuf acheté à rareté fixe : ni amélioration, ni pitié ; lot 18 : fx = indice d'espèce GARANTIE
	local guaranteed = not fixedEgg and Config.PITY_ENABLED and eggT <= Config.UPGRADE.maxEggTier and d.pity >= Config.PITY_EVERY - 1
	local p, upPoints, alienBoost, open
	local gsp = type(sl.fx) == "number" and Config.PETS[sl.fx] and sl.fx or nil
	if gsp then -- lot 18 : œuf garanti : la créature choisie avant paiement, taille Normale, sans mutation (AUCUN tirage)
		p, upPoints, alienBoost, open = Lot7.L18.fixedPet(gsp), 0, false, nil
	else
		p, upPoints, alienBoost, open = rollPet(s, eggT, guaranteed, fixedEgg)
	end
	local oneIn = Reveal.oneIn(Config, Rules, eggT, upPoints, alienBoost, p.p, p.s, p.m, guaranteed, open)
	if p.tier > eggT then
		d.pity = 0
	elseif eggT <= Config.UPGRADE.maxEggTier and not fixedEgg then
		d.pity += 1
	end
	local firstOfTier = true -- lot 9 (mesure) : première fois que cette rareté est obtenue ?
	for k, e in pairs(d.dex) do
		local dd = Config.PETS[tonumber(k) or 0]
		if dd and dd.tier == p.tier and type(e) == "table" and type(e.n) == "number" and e.n > 0 then
			firstOfTier = false
		end
	end
	-- lot 10 : compteur « 1 sur N » de référence calculé UNE fois ici et figé dans le slot (jamais recalculé ; aucun bonus n'entre dans le calcul)
	local odds = Lot7.Odds.forPet(Config, p.p, p.s, p.m)
	d.slots[i] = { k = "p", p = p.p, s = p.s, m = p.m, o = odds, ov = odds and Config.ODDS.version or nil }
	L15.qk(s, "hatch", { odds = odds }) -- A11 : quête « 1 sur 1 000 ou plus rare » (compteur de référence, sans bonus)
	d.hatched += 1
	if d.hatched == 1 then
		tele.log(s.player, "first_hatch_seconds", d.played)
		tele.event(s.player, "onboarding", "first_hatch") -- lot 16 (I.2)
	end
	if Lot7.L16.hatchQualifies(p.tier) then
		Lot7.L16.addXp(s, "hatch") -- lot 16 : éclosion Épique ou mieux
	end
	if firstOfTier then
		tele.log(s.player, "tier_first_reached", d.played, "_r" .. p.tier)
		if Config.TIERS[p.tier] and Config.TIERS[p.tier].name == "Légendaire" then
			s.l16Legend = os.time() -- lot 16 : première éclosion Légendaire (déclencheur d'offre « Double chance », valable 10 min)
			Lot7.L16.event(s, "firstLegend")
			tele.retention(s.player, "first_legendary", d.played) -- 2026-12-16 : entonnoir Retention, étape 3
		elseif Config.TIERS[p.tier] and Config.TIERS[p.tier].name == "Épique" then
			tele.retention(s.player, "first_epic", d.played) -- 2026-12-16 : entonnoir Retention, étape 2
		end
	end
	tele.log(s.player, "hatch_tier", 1, "_r" .. p.tier)
	d.baseScore += Config.baseGain(p.tier) -- la base grandit avec chaque pet éclos, d'autant plus que le pet est rare
	local key = tostring(p.p)
	local dx = d.dex[key]
	if not dx then
		dx = { n = 0, b = 0 }
		d.dex[key] = dx
		s.species += 1
		qp(s, "discover", 1)
	end
	dx.n += 1
	dx.b = math.max(dx.b, Config.SIZES[p.s].mult * Config.MUTS[p.m].mult)
	if Config.SHOWCASE.enabled and L15.SC.originOk(sl.og) and L15.SC.featured(p.p, os.time()) then -- idée 3 : espèce en vitrine, œuf GAGNÉ (origine figée sl.og) ; le DataStore ne bloque jamais l'éclosion
		task.spawn(function()
			local okStore, store = pcall(function()
				return game:GetService("DataStoreService"):GetDataStore(Config.SHOWCASE.storeName)
			end)
			if okStore and s.player.Parent then
				local r = L15.SC.tryClaim(store, d.showcase, p.p, { userId = s.player.UserId, name = s.player.DisplayName, og = sl.og }, os.time(), task.wait)
				if r == "won" then
					notify(s.player, "🏆 Vitrine du jour : " .. Config.PETS[p.p].name .. " ! +5 % de revenus pendant 24 h.", "claim")
				end
			end
		end)
	end
	refreshPad(s, i, not quiet)
	qp(s, "hatch", 1)
	if K8.ddHatch then
		K8.ddHatch(s, p.p) -- 2026-12-16 : défi des espèces du jour (DailyDex, décidé ici)
	end
	local def = Config.PETS[p.p]
	L15.onHatch(s, def.tier) -- lot 15 : quête bonus « éclosion Épique+ », calme des PNJ après une grande révélation
	sp(s, "hatch", 1)
	applyBase(s, true)
	sp(s, "tier", 1, { tier = def.tier })
	if p.m > 1 then
		sp(s, "mut", 1)
	end
	if Config.tierAtLeast(def.tier, "shine") then
		qp(s, "rare", 1)
	end
	storyRefresh(s)
	if quiet then -- vague 1 (A4-02) : éclosion à l'arrivée, avant tout geste du joueur : aucune animation, résumé plus tard (Lot7.endQuiet)
		s.quietList = s.quietList or {}
		s.quietList[#s.quietList + 1] = Config.petName(p.p, p.s, p.m)
		sync(s)
		return
	end
	local big = Config.tierAtLeast(def.tier, "announce") or p.m > 1 or (Config.sizeRank(p.s) or 0) >= 4
	local col = Config.MUTS[p.m].color or Config.TIERS[def.tier].color
	Builder.burst(s.plot.pads[i].part.Position + Vector3.new(0, 3, 0), col, big and 90 or 25, big)
	-- Rareté élevée ou tirage secret : cercle runique au sol, particules, pilier de lumière et contour lumineux du pet (Config.AURA)
	local oddsFx = Lot7.Odds.fx(odds, def.tier, Config) -- lot 10 : annonces sociales (serveur, monde, pilier, panneau au-dessus du pad)
	local secretHit = oneIn >= Config.REVEAL.secret.oneInAtLeast or oddsFx.pillar
	if Config.AURA.Enabled and (def.tier >= Config.AURA.minTier or secretHit) then
		Builder.aura(s.plot.pads[i].part.Position, col, def.tier, secretHit)
		local holder = s.plot.pads[i].content
		local petModel = holder and holder:FindFirstChild("Pet")
		if Config.AURA.highlight and petModel then
			local hl = Instance.new("Highlight")
			hl.FillTransparency = 1
			hl.OutlineColor = col
			hl.OutlineTransparency = 0.1
			hl.Parent = petModel
			game:GetService("Debris"):AddItem(hl, Config.AURA.seconds)
		end
	end
	-- éclosion 3D : envoi numéroté ; s'il peut faire monter le plancher (rareté = plancher), il attend le signalement « vu » du client (actions.hatchSeen)
	s.hatchSeq = (s.hatchSeq or 0) + 1
	s.hatchPend = s.hatchPend or {}
	Lot7.HatchFloor.track(s.hatchPend, s.hatchSeq, def.tier, s.data.hf, os.clock())
	RHatch:FireClient(s.player, { hid = s.hatchSeq, p = p.p, s = p.s, m = p.m, slot = i, inc = Config.petIncome(p.p, p.s, p.m) * gmult(s), oneIn = oneIn < math.huge and oneIn or 0, egg = eggT, upgraded = p.tier > eggT, o = odds, first = firstOfTier })
	Lot7.oddsAnnounce(s, i, def, p, odds, oddsFx)
	sync(s)
end

function speedUpEgg(s, i, who)
	if who ~= s.player then
		return
	end
	local sl = s.data.slots[i]
	if not sl or sl.k ~= "e" then
		return
	end
	Lot7.chase(s, i) -- un corbeau vise cet œuf : le toucher (dans sa base) le chasse
	local now = os.clock()
	if now - s.lastTap < 0.12 then
		return
	end
	s.lastTap = now
	sl.ends -= 1
	local content = s.plot.pads[i].content
	local eggPart = content and content:FindFirstChild("Egg")
	if eggPart then
		eggPart:SetAttribute("Ends", sl.ends)
	end
	if os.time() >= sl.ends then
		hatch(s, i)
	end
end

---------------------------------------------------------------- Vol (nids PNJ et bases des joueurs)
-- Le serveur mesure lui-même la durée de maintien du bouton (le client ne fait qu'afficher la barre).
local holds = {}
local pendingCharges = {} -- lot 8A : alarmes de nid en attente { player, terr, at } (Mara et Zed ; traitées par guardsStep)
ProximityPromptService.PromptButtonHoldBegan:Connect(function(prompt, player)
	holds[player] = { prompt = prompt, t = os.clock() } -- exigé par tout vol (Nest / Pad) : voir PromptTriggered
end)

-- Secrets de la carte : une récompense par jour et par secret, distance et existence vérifiées côté serveur.
local function claimSecret(s, root, prompt)
	local id = prompt:GetAttribute("SecretId")
	local sct = type(id) == "string" and Config.secret(id)
	local holder = prompt.Parent
	if not sct or not holder or not holder:IsA("BasePart") or (root.Position - holder.Position).Magnitude > 18 then
		return
	end
	local today = os.time() // 86400
	if s.data.secrets[sct.id] == today then
		notify(s.player, "💤 Tu as déjà fouillé ici aujourd'hui. Reviens demain !")
		return
	end
	local reward = Config.secretReward(sct, income(s))
	s.data.secrets[sct.id] = today
	s.data.coins += reward
	Builder.burst(holder.Position, Color3.fromRGB(255, 214, 90), 24, true)
	qp(s, "secret", 1)
	notify(s.player, sct.emoji .. " " .. sct.name .. " : +" .. Config.fmt(reward) .. " 🪙", "secret_decouvert") -- secret de la carte (lot 8A)
	sync(s)
end

-- Lot 8B : kiosque central. Classement mis en cache 30 s (Data.pvpTop lit un DataStore : quota), quel que soit le nombre de joueurs.
function K8.topCached(season, n)
	local c = K8.top
	if c.season ~= season or os.clock() - c.at > 30 then
		c.at, c.season = os.clock(), season
		local ok, list = pcall(Data.pvpTop, season, n)
		c.list = (ok and type(list) == "table") and list or {}
	end
	return c.list
end
-- Un prompt du kiosque : TOUT est revalidé par Kiosk.handle (liste blanche d'actions, distance mesurée ici, pause par joueur). Un refus ne répond rien.
-- Le kiosque ne fait qu'ouvrir : réclamer le calendrier ou acheter passe par les chemins existants (RAction calClaim, achats Robux), déjà validés.
function K8.prompt(player, prompt)
	local res = K8.Kiosk.handle(player, prompt:GetAttribute("KioskAction"), {
		Config = Config,
		inRange = function(p)
			local r = getRoot(p)
			local info = K8.info
			if not (r and alive(p) and info and sessions[p]) then
				return false
			end
			local c = info.center
			return math.sqrt((r.Position.X - c.X) ^ 2 + (r.Position.Z - c.Z) ^ 2) <= K8.KioskData.SERVER_RANGE
		end,
		calView = function(p)
			local ss = sessions[p]
			return ss and Lot7.Cal.snapshot and Lot7.Cal.snapshot(ss) or nil
		end,
		top = K8.topCached,
		mine = function(p)
			local ss = sessions[p]
			local pv = ss and ss.data.battle and ss.data.battle.pvp
			return type(pv) == "table" and { trophies = pv.trophies, wins = pv.wins, losses = pv.losses } or nil
		end,
	})
	if res.ok then
		K8.remote:FireClient(player, res.payload)
	end
end
-- Pastille rouge du calendrier sur le kiosque : allumée dès qu'un joueur présent a une récompense réclamable (Calendar, via Lot7.Cal.snapshot). Toutes les 5 s.
task.spawn(function()
	while true do
		task.wait(5)
		if K8.info then
			local any = false
			for _, ss in pairs(sessions) do
				local okV, view = pcall(function()
					return Lot7.Cal.snapshot and Lot7.Cal.snapshot(ss) or nil
				end)
				if okV and K8.Kiosk.badgeNeeded(view) then
					any = true
					break
				end
			end
			K8.Kiosk.setBadge(K8.info, any)
		end
	end
end)

ProximityPromptService.PromptTriggered:Connect(function(prompt, player)
	Lot7.endQuiet(sessions[player]) -- vague 1 (A4-02) : une invite utilisée = le joueur a commencé
	if CollectionService:HasTag(prompt, "EggCarousel") then
		-- mission Monde : carrousel d'œufs. Offre FIXE : seule la rareté de l'œuf (attribut posé par le serveur) et la distance au centre comptent, jamais sa position visuelle.
		local ss, rr = sessions[player], getRoot(player)
		local tier = prompt:GetAttribute("Tier")
		local C = Config.CAROUSEL
		if ss and rr and alive(player) and ss.stun <= 0 and type(tier) == "number" and Config.TIERS[tier] and math.sqrt((rr.Position.X - C.x) ^ 2 + (rr.Position.Z - C.z) ^ 2) <= C.range then
			if (Config.EGG_PRICE[tier] or 0) > 0 then
				Lot7.carouselBuy(ss, tier)
			else
				K8.remote:FireClient(player, { panel = "shop", tab = "eggs", vendor = "eggs" }) -- Exclusif : onglet des œufs en Robux (produit garanti)
			end
		end
		return
	end
	if CollectionService:HasTag(prompt, "SecBuy") then
		local ss, rr = sessions[player], getRoot(player)
		if ss and rr and alive(player) then
			Lot7.secBuy(ss, rr, prompt) -- mission Monde : poste d'achat d'un module de sécurité (tout est revalidé côté serveur)
		end
		return
	end
	if CollectionService:HasTag(prompt, "KioskPrompt") then
		K8.prompt(player, prompt)
		return
	end
	if CollectionService:HasTag(prompt, "HouseDoor") then
		K8.houseDoor(player, prompt)
		return
	end
	if CollectionService:HasTag(prompt, "SellerPrompt") then
		-- lot 16 : vendeur PNJ -> ouvre la boutique sur SON onglet. Tout est revalidé par Sellers.handle (liste blanche, distance mesurée ici, pause par joueur).
		local res = K8.Sellers.handle(player, prompt:GetAttribute("SellerAction"), {
			Config = Config,
			inRange = function(p, id)
				local r = getRoot(p)
				if r ~= nil and prompt:GetAttribute("EggShop") == true then -- boutique d'œufs de la halle : distance à la boutique, mesurée ici
					return alive(p) and sessions[p] ~= nil and K8.HubShop.near(K8.hubShop, r.Position.X, r.Position.Z)
				end
				return r ~= nil and alive(p) and sessions[p] ~= nil and K8.Sellers.inRange(K8.sellers, id, r.Position.X, r.Position.Z)
			end,
		})
		if res.ok then
			K8.remote:FireClient(player, res.payload)
		end
		return
	end
	if CollectionService:HasTag(prompt, "CastleEntry") then
		local ss, rr = sessions[player], getRoot(player)
		if ss and rr and alive(player) and ss.stun <= 0 and (rr.Position - prompt.Parent.Position).Magnitude <= 20 then
			Lot7.Hall.enter(ss) -- mission vol/gardiens : la porte du donjon mène au salon du Château (la Porte de l'Arène lance les salles à pièges)
		end
		return
	elseif CollectionService:HasTag(prompt, "HallArena") or CollectionService:HasTag(prompt, "HallExit") then
		local ss, rr = sessions[player], getRoot(player)
		if ss and rr and alive(player) and ss.hall and ss.stun <= 0 and (rr.Position - prompt.Parent.Position).Magnitude <= 20 then
			if CollectionService:HasTag(prompt, "HallExit") then
				Lot7.Hall.exit(ss)
			else
				ss.hall = nil
				castleEnter(ss)
			end
		end
		return
	elseif CollectionService:HasTag(prompt, "CastleChest") then
		local ss, rr = sessions[player], getRoot(player)
		if ss and rr and alive(player) then
			castleFinish(ss, rr, prompt)
		end
		return
	end
	if CollectionService:HasTag(prompt, "SecretPrompt") then
		local ss, rr = sessions[player], getRoot(player)
		if ss and rr and alive(player) and ss.stun <= 0 then
			claimSecret(ss, rr, prompt)
		end
		return
	end
	local kind = prompt:GetAttribute("Kind")
	if kind ~= "Nest" and kind ~= "Pad" and kind ~= "Rune" and kind ~= "RuneConfirm" and kind ~= "HenTalk" and kind ~= "Feather" then
		return
	end
	local s = sessions[player]
	local root = getRoot(player)
	if not s or not root or not alive(player) or s.stun > 0 then
		return
	end
	if kind == "Rune" or kind == "RuneConfirm" or kind == "HenTalk" or kind == "Feather" then
		if Hen then -- énigme de la Mère Poule (toutes les validations sont dans HenQuest)
			if kind == "Rune" then
				Hen.stoneTap(s, root, prompt)
			elseif kind == "RuneConfirm" then
				Hen.confirmRunes(s, root)
			elseif kind == "HenTalk" then
				Hen.talk(s, root)
			else
				Hen.pickFeather(s, root, prompt)
			end
		end
		return
	end
	local now = os.clock()
	if now - s.lastSteal < 0.3 then
		return
	end
	s.lastSteal = now
	do -- audit sécurité (ÉLEVÉ 2) : maintien TOUJOURS exigé (avant : seulement après un premier PromptButtonHoldBegan vu, un client qui n'en envoyait
		-- jamais volait instantanément et contournait Protections.onHold) ; (ÉLEVÉ 1) aucun vol juste après un recalage du contrôle de déplacement
		local h = holds[player]
		holds[player] = nil
		if not h or h.prompt ~= prompt or now - h.t < Config.stealTime(s.data.up.fing, prompt:GetAttribute("Terr")) * 0.7 then
			return
		end
		if now - (s.snapAt or -1e9) < K8.AntiTp.ACTION_LOCK then
			return
		end
	end
	if #s.carry >= carryCap(s.data) then
		notify(player, "Sac plein ! Rapporte tes œufs à ta base.")
		return
	end

	if kind == "Nest" then
		local n = world.nests[prompt:GetAttribute("Nest")]
		if not n or not n.egg or (root.Position - n.pos).Magnitude > 18 then
			return
		end
		local zone = Config.ZONES[n.rival]
		if not Config.zoneUnlocked(s.data.story.ch, n.rival) then
			notify(player, "🔒 " .. zone.name .. " : termine d'abord le chapitre " .. zone.chapter .. " de l'histoire.", "caught")
			return
		end
		do -- mission vol/gardiens (audit C, V2/V4/V5) : zone sûre de l'entrée, délai par joueur et par territoire, verrou de rareté selon la progression
			local code, info = Lot7.Heist.decide(Config, { terr = n.terr, tier = n.egg, best = Lot7.Heist.bestTier(Config, s.data.dex), x = root.Position.X, z = root.Position.Z, now = os.time(), cd = s.data.heist.cd })
			if code ~= "ok" then
				notify(player, Lot7.Heist.refusal(Config, code, info), "refuse")
				return
			end
		end
		local t = n.egg
		setNestEgg(n, nil)
		Builder.flyEgg(t, n.pos, player.UserId)
		Builder.burst(n.pos, Config.TIERS[t].color, 14, false)
		n.rt = Lot7.Heist.respawn(Config, n.terr, rng:NextNumber()) -- Config.TERR[terr].respawn (enfin lu : sauvage 20-30 s, Gus 20-32, Mara 40-70, Zed 60-100)
		Lot7.Heist.startCooldown(s.data.heist.cd, n.terr, os.time())
		s.carry[#s.carry + 1] = { t = t, rem = hatchTime(s, t), rival = n.rival, terr = n.terr, nest = n.index, nst = true, fresh = Traps.freshDeadline(Config, t, n.terr, os.clock()), og = "g" } -- vitrine : œuf de nid = gagné en jouant ; nst = pris dans un nid (revente plafonnée)
		recordSteal(n.terr) -- vigilance : les gardiens de ce territoire voient et entendent plus loin pendant un moment
		s.data.stolen += 1
		qp(s, "steal", 1)
		sp(s, "steal", 1, { rival = n.rival })
		local alarm = Config.TERR[n.terr] and Config.TERR[n.terr].nestAlarm
		if alarm then -- alarme du nid (Mara, Zed) : le gardien le plus proche chargera le voleur dans alarm.delay s (voir guardsStep)
			if #pendingCharges < 64 then -- borne de sécurité (une entrée par vol, purgée en alarm.delay s)
				pendingCharges[#pendingCharges + 1] = { player = player, terr = n.terr, at = os.clock() + alarm.delay }
			end
			afterTake(s, "🥚 Œuf chipé ! " .. (n.rival == 3 and "🐻 L'ours" or "🐺 Le loup") .. " a senti le nid se vider : file vers la sortie !")
		else
			afterTake(s)
		end
	else
		local vp = Players:GetPlayerByUserId(prompt:GetAttribute("Owner") or 0)
		local vs = vp and sessions[vp]
		local i = prompt:GetAttribute("Slot")
		if not vs or vs == s or type(i) ~= "number" then
			return
		end
		local sl = vs.data.slots[i]
		if not sl or sl.k ~= "e" then
			return
		end
		if isNewbie(s) then
			notify(player, "🐣 Protection débutant : tu ne peux pas encore voler d'autres joueurs (menu : « Je suis prêt pour le PvP »).")
			return
		end
		if isNewbie(vs) then
			notify(player, "🐣 Ce joueur est sous protection débutant : ses œufs ne peuvent pas être volés.")
			return
		end
		if (vs.lockUntil or 0) > os.clock() then
			notify(player, "🔒 La porte de cette base est fermée !")
			return
		end
		if (sl.shield or 0) > os.time() or (vs.graceUntil or 0) > os.time() then
			notify(player, "🛡 Cet œuf est encore protégé !")
			return
		end
		local pad = vs.plot.pads[i].part
		if (root.Position - pad.Position).Magnitude > 20 then
			return
		end
		vs.data.slots[i] = false
		refreshPad(vs, i)
		Builder.flyEgg(sl.t, pad.Position + Vector3.new(0, 2, 0), player.UserId)
		s.carry[#s.carry + 1] = { t = sl.t, rem = math.max(0, sl.ends - os.time()), from = vp.UserId, nst = sl.nst, rv = sl.rv, rvAt = sl.rvAt, og = sl.og, fx = sl.fx } -- lot 18 : fx (créature garantie) ; rv/rvAt suivent l'œuf (lot 7b) ; og aussi (vitrine : un œuf payé volé reste payé)
		s.data.stolen += 1
		qp(s, "steal", 1)
		qp(s, "pvp", 1)
		sp(s, "steal", 1, {})
		notify(vp, "😡 " .. player.DisplayName .. " a volé ton œuf ! Rattrape-le !", "caught")
		Lot7.onPhysicalSteal(vs, player.DisplayName, sl.t) -- journal « Qui m'a volé ? » + bouclier post-vol de 5 min contre les corbeaux
		sync(vs)
		afterTake(s)
	end
end)

---------------------------------------------------------------- Gardiens PNJ : perception, états, dégâts non mortels (voir Guard.lua)
local GC = Config.GUARD

-- Réglages de perception propres à chaque gardien (délai de réaction : Gus 1,6 s, Mara 0,9 s, Zed 0,5 s).
local gcCache = {}
local function gcFor(rival)
	local c = gcCache[rival]
	if not c then
		c = setmetatable({ alertDelay = Config.RIVALS[rival].alertDelay or GC.alertDelay, searchTime = Lot7.GuardAI.pick(Config.INTERCEPT.searchTime, rival, GC.loseDelay), interceptMax = 4 }, { __index = GC }) -- mission vol/gardiens : durée de la recherche, de l'interception
		gcCache[rival] = c
	end
	return c
end

local function setHp(s, hp)
	s.hp = hp
	s.player:SetAttribute("Hp", math.floor(hp + 0.5))
	s.player:SetAttribute("MaxHp", GC.maxHp)
end

-- Défaite (0 pv) : œufs portés rendus à leur nid, retour à la base avec tous les pv et une courte invulnérabilité. Jamais en un seul coup.
local function defeatAtBase(s)
	dropCarry(s)
	local root = getRoot(s.player)
	if root and s.plot then
		root.CFrame = s.plot.spawn.CFrame + Vector3.new(0, 4, 0)
		root.AssemblyLinearVelocity = Vector3.zero
	end
	s.noCheckUntil = os.clock() + 2
	s.iframes, s.sinceHit = GC.respawnIframes, 0
	setHp(s, GC.maxHp)
	notify(s.player, "🏠 Tu as été vaincu : retour à ta base, œufs rendus, pv rétablis.", "caught")
end

-- Dépôt NORMAL d'un œuf porté dans l'emplacement libre `i` de sa base (slowTick quand le joueur entre dans sa base ; retour Studio : aussi au retour à la base
-- après une prise par le chien de Gus). Un seul œuf par appel, jamais de copie (retiré de la cargaison avant d'être posé).
function K8.depositOne(s, i)
	local e = table.remove(s.carry, 1)
	if not e then
		return false
	end
	s.data.slots[i] = { k = "e", t = e.t, ends = os.time() + e.rem, shield = os.time() + shieldTime(s), rv = e.rv == true or nil, nst = e.nst, rvAt = e.rvAt, og = e.og, fx = e.fx } -- lot 18 : fx (créature garantie) suit l'œuf ; vitrine : origine figée portée par l'œuf ; lot 7b : un œuf gratuit (bienvenue) ou volé par corbeau reste non indemnisable
	refreshPad(s, i)
	if s.plot and s.plot.pads[i] then
		Builder.burst(s.plot.pads[i].part.Position + Vector3.new(0, 2, 0), Config.TIERS[e.t].color, 12, false)
	end
	rebuildCarry(s)
	applySpeed(s)
	sync(s)
	return true
end

local function hitPlayer(s, g)
	local r = g.stats
	if r.gentle then
		-- gardien clément (Gus) : jamais de dégâts ; la prise renvoie à la base, puis 6 s de répit.
		-- Retour Studio : un « coup » minimal VISIBLE d'abord (le chien aboie et mord : petit recul, flash rouge et « Aïe ! » côté client via l'attribut GuardBite,
		-- aucun pv perdu), puis le retour à la base 0,6 s plus tard. Le joueur GARDE les œufs portés : à la base, ils passent par le dépôt NORMAL (slowTick :
		-- un œuf par emplacement libre, sinon il reste porté) ; rien n'est dupliqué ni rendu au nid (pas de chemin de dépôt spécial à exploiter).
		if os.clock() < (s.gentleUntil or 0) then
			return false
		end
		s.gentleUntil = os.clock() + GC.gentleRecover
		s.stun = GC.stun + K8.BITE.delay
		s.noCheckUntil = os.clock() + 2 + K8.BITE.delay
		local root0 = getRoot(s.player)
		if root0 then
			local away = (root0.Position - g.pos) * Vector3.new(1, 0, 1)
			away = away.Magnitude > 0.01 and away.Unit or Vector3.new(0, 0, 1)
			root0.AssemblyLinearVelocity = away * K8.BITE.push + Vector3.new(0, K8.BITE.lift, 0) -- petit recul
		end
		s.player:SetAttribute("GuardBite", (tonumber(s.player:GetAttribute("GuardBite")) or 0) + 1)
		notify(s.player, "🐕 Ouaf ! Aïe ! " .. r.name .. " t'a attrapé : retour à ta base" .. (#s.carry > 0 and ", tu gardes ton œuf." or "."), "hurt")
		task.delay(K8.BITE.delay, function()
			if not (s.player.Parent and sessions[s.player] == s and alive(s.player)) then
				return
			end
			local root1 = getRoot(s.player)
			if root1 and s.plot then
				s.noCheckUntil = os.clock() + 2
				s.lastPos = nil -- téléportation voulue : le contrôle de déplacement repart de la base
				root1.CFrame = s.plot.spawn.CFrame + Vector3.new(0, 4, 0)
				root1.AssemblyLinearVelocity = Vector3.zero
				local guard = 0
				while #s.carry > 0 and guard < 32 do -- œufs gardés : posés à couver tant qu'il y a de la place (sinon ils restent portés)
					guard = guard + 1
					local i = freeSlot(s)
					if not i or not K8.depositOne(s, i) then
						break
					end
				end
			end
		end)
		return true
	end
	local hp, hit, inv = Guard.applyDamage(s.hp, r.damage, s.iframes, GC)
	if not hit then
		return false
	end
	s.iframes, s.sinceHit = inv, 0
	setHp(s, hp)
	s.stun = GC.stun
	s.noCheckUntil = os.clock() + 1.2
	local root, hum = getRoot(s.player), getHum(s.player)
	if hum then
		hum.PlatformStand = true
	end
	if root then
		local away = (root.Position - g.pos) * Vector3.new(1, 0, 1)
		away = away.Magnitude > 0.01 and away.Unit or Vector3.new(0, 0, 1)
		root.AssemblyLinearVelocity = away * GC.knockback + Vector3.new(0, 18, 0) -- recul
	end
	notify(s.player, "🐕 " .. r.name .. " t'a mordu : -" .. r.damage .. " ❤️ (" .. math.floor(hp + 0.5) .. "/" .. GC.maxHp .. ")", "hurt")
	if hp <= 0 then
		defeatAtBase(s)
		return true
	end
	-- lot 8A (B.4 « prise par un gardien ») : le gardien qui CHARGE après l'alarme du nid reprend les œufs de SON territoire (ils regagnent leur nid)
	local back = false
	local AW = Lot7.alarmWin and Lot7.alarmWin[g.terr]
	if g.charge == s.player or (AW ~= nil and AW.player == s.player and os.clock() < AW.untilT and g.st.state == "chase") then -- mission Monde : dans un territoire à alarme (Mara, Zed), tout gardien qui rattrape le porteur reprend l'œuf (interception : ce n'est plus toujours le gardien réveillé qui frappe)
		g.charge = nil
		for i = #s.carry, 1, -1 do
			local e = s.carry[i]
			if e.rival and e.terr == g.terr then
				table.remove(s.carry, i)
				returnEgg(e)
				back = true
			end
		end
	end
	if back then
		rebuildCarry(s)
		applySpeed(s)
		sync(s)
		notify(s.player, "↩️ " .. r.name .. " a repris l'œuf : il retourne à son nid.", "caught")
	end
	return true
end

-- Cible la plus proche dans la zone de perception maximale du gardien (seuls les joueurs dont le domaine est ouvert sont ciblables).
local function inPlot(s, root)
	local rel = s.plot.cf:PointToObjectSpace(root.Position)
	return Config.inBase(s.baseLevel or 1, rel.X, rel.Z, rel.Y) -- la plateforme grandit avec le niveau de la maison
end

-- Intrusion dans la base de `host` par `visitor` (mission Monde) : AUCUNE sécurité intégrée, seuls les modules achetés par l'hôte (alarme, caméra, lasers, garde,
-- clôture électrique : Security.onEntry) agissent. Jamais d'effet sur un ami de l'hôte ni sur l'hôte ; jamais d'œuf ni de pet perdu. L'amitié est un appel
-- réseau (cache 5 min) : tout se passe dans une tâche à part, la boucle des joueurs ne cède jamais.
local function onIntrusion(host, visitor)
	if type(host.data.sec) ~= "table" or next(host.data.sec) == nil or not host.plot then -- aucun module acheté : rien ne se passe
		return
	end
	task.spawn(function()
		host.secFriend = host.secFriend or {}
		local uid = visitor.player.UserId
		local c = host.secFriend[uid]
		local friend
		if c and os.clock() - c.t < 300 then
			friend = c.v
		else
			local ok, res = pcall(function()
				return host.player:IsFriendsWith(uid)
			end)
			friend = (not ok) or res == true -- échec réseau : traité en ami (aucun effet, repli prudent)
			host.secFriend[uid] = { v = friend, t = os.clock() }
		end
		if not (host.player.Parent and visitor.player.Parent and visitor.intruderIn == host) then
			return
		end
		host.secState = host.secState or Lot7.Security.newState()
		local now = os.clock()
		local acts = Lot7.Security.onEntry(Config, host.data.sec, host.secState, { id = uid, name = visitor.player.DisplayName, friend = friend, hostName = host.player.DisplayName }, now)
		for _, a in ipairs(acts) do
			if a.kind == "notifyHost" then
				notify(host.player, a.text)
			elseif a.kind == "slow" or a.kind == "shock" then
				visitor.slowUntil, visitor.slowMul = now + a.seconds, a.mul
				applySpeed(visitor)
				if a.kind == "shock" then
					local root = getRoot(visitor.player)
					if root and host.plot then
						local out = (root.Position - host.plot.cf.Position) * Vector3.new(1, 0, 1)
						out = out.Magnitude > 0.01 and out.Unit or host.plot.cf.LookVector
						visitor.noCheckUntil = os.clock() + 1.5 -- recul : l'anti-triche ne le prend pas pour un déplacement anormal
						root.AssemblyLinearVelocity = out * a.push + Vector3.new(0, 14, 0)
					end
				end
				notify(visitor.player, a.text, "hurt")
				task.delay(a.seconds + 0.1, function()
					if visitor.player.Parent then
						applySpeed(visitor)
					end
				end)
			elseif a.kind == "escort" then
				notify(visitor.player, a.text)
				task.delay(a.after, function()
					local root = getRoot(visitor.player)
					if root and visitor.player.Parent and host.plot and visitor.intruderIn == host and alive(visitor.player) then
						local ex, ez = Lot7.Security.escortPoint(Config)
						visitor.noCheckUntil = os.clock() + 2
						root.CFrame = host.plot.cf * CFrame.new(ex, 4, ez)
						root.AssemblyLinearVelocity = Vector3.zero
					end
				end)
			end
		end
	end)
end

-- Zone de sécurité (A.5) : la base du joueur, toute la place du marché et les safeRadius studs autour de l'entrée du territoire du gardien ne sont
-- jamais ciblés.
local PLAZA = Config.Map2.plaza
local function safeSpot(s, root, g)
	if s.plot and inPlot(s, root) then
		return true
	end
	local p = root.Position
	if math.sqrt((p.X - PLAZA.x) ^ 2 + (p.Z - PLAZA.z) ^ 2) < PLAZA.r then
		return true
	end
	for _, e in ipairs(s.carry) do -- mission vol/gardiens (audit C, V2) : le porteur d'un œuf de CE territoire n'est plus à l'abri à l'entrée (place et base le restent)
		if e.rival and e.terr == g.terr then
			return false
		end
	end
	local ex, ez = Config.territoryEntry(g.terr)
	return math.sqrt((p.X - ex) ^ 2 + (p.Z - ez) ^ 2) < GC.safeRadius
end

local function candidate(g, r)
	local best, bd = nil, math.max(r.viewDist, r.hearRadius) + 2
	for player, s in pairs(sessions) do
		if Config.zoneUnlocked(s.data.story.ch, g.rival) and alive(player) then
			local root = getRoot(player)
			if root and not safeSpot(s, root, g) then
				local dd = math.sqrt((root.Position.X - g.pos.X) ^ 2 + (root.Position.Z - g.pos.Z) ^ 2)
				if dd < bd then
					best, bd = player, dd
				end
			end
		end
	end
	return best
end

-- Chemin : PathfindingService en tâche de fond (ComputeAsync cède) ; sans résultat, ligne droite (repli). Retourne le point visé.
local PathfindingService = game:GetService("PathfindingService")
local function aimPoint(g, goal, dt)
	g.pathT = (g.pathT or 0) - dt
	if g.pathT <= 0 and not g.pathBusy then
		g.pathT, g.pathBusy = GC.pathInterval, true
		local from = g.pos
		task.spawn(function()
			local ok, wps = pcall(function()
				local path = PathfindingService:CreatePath({ AgentRadius = 2, AgentHeight = 5, AgentCanJump = false })
				path:ComputeAsync(from, goal)
				if path.Status ~= Enum.PathStatus.Success then
					return nil
				end
				local out = {}
				for _, w in ipairs(path:GetWaypoints()) do
					out[#out + 1] = w.Position
				end
				return out
			end)
			g.wps = ok and wps or nil
			g.pathBusy = false
		end)
	end
	if g.wps then
		while #g.wps > 0 and ((g.wps[1].X - g.pos.X) ^ 2 + (g.wps[1].Z - g.pos.Z) ^ 2) < 4 do
			table.remove(g.wps, 1)
		end
		if g.wps[1] then
			return Vector3.new(g.wps[1].X, g.pos.Y, g.wps[1].Z)
		end
	end
	return goal
end

local MARKS = { patrol = "", alert = "❓", chase = "❗", intercept = "❗", lostChase = "❓", ["return"] = "" }

for _, g in ipairs(world.guards) do -- marque d'état au-dessus de chaque gardien (❓ alerte, ❗ poursuite)
	local ok, label = pcall(Builder.sign, g.model.PrimaryPart, "", Color3.fromRGB(255, 230, 90), 7, 80)
	if ok then
		label.TextSize = 34
		g.mark = label
	end
end

-- Réglages de chaque gardien d'après SON territoire (Config.guardStats : vitesses, vue, ouïe, coup de Config.TERR ; Gus = son rival, clément).
-- Mission vol/gardiens : profondeur de la patrouille 2D (Config.INTERCEPT.depth, réduite pour que le rectangle de patrouille reste dans le disque).
for gi, g in ipairs(world.guards) do
	g.stats = Config.guardStats(g.terr)
	g.pers = Lot7.GuardAI.personality(gi, g.rival) -- retours Studio 4 : avance de visée et regard de recherche propres à chaque gardien (aucun bonus de vitesse ni de dégâts)
	g.depth = Lot7.GuardAI.fitDepth(g.cx, g.patrolZ, g.patrolHalf, Lot7.GuardAI.pick(Config.INTERCEPT.depth, g.rival, 0), g.tx, g.tz, g.clampR - 0.5)
end

-- Mission vol/gardiens (audit C §B, Config.INTERCEPT) : quand un gardien se met à poursuivre un voleur, les autres gardiens du MÊME territoire
-- (maxHelpers au plus, les plus proches du voleur) passent en interception : ils courent au point de sortie prédit du voleur.
function Lot7.guardHelp(chaser, target, troot)
	local IC = Config.INTERCEPT
	if not (IC and IC.enabled == true) or not troot then
		return
	end
	local list, me = {}, 0
	for i, g in ipairs(world.guards) do
		list[#list + 1] = { id = i, terr = g.terr, state = g.st and g.st.state or "patrol", x = g.pos.X, z = g.pos.Z }
		if g == chaser then
			me = i
		end
	end
	for _, i in ipairs(Lot7.GuardAI.helpers(list, chaser.terr, me, troot.Position.X, troot.Position.Z, IC.maxHelpers or 2)) do
		local g = world.guards[i]
		g.st = Lot7.GuardAI.intercept(g.st)
		g.target, g.wps, g.pt, g.igoal = target, nil, nil, nil
		if g.mark then
			g.mark.Text = MARKS.intercept
		end
	end
end

local function guardsStep(dt)
	for _, s in pairs(sessions) do -- invulnérabilité et temps depuis le dernier coup
		s.iframes = math.max(0, (s.iframes or 0) - dt)
		s.sinceHit = (s.sinceHit or 99) + dt
	end
	local AI, IC = Lot7.GuardAI, Config.INTERCEPT
	local nowc = os.clock()
	for i = #pendingCharges, 1, -1 do -- alarmes de nid échues (lot 8A) : le gardien du territoire le plus proche du voleur le charge
		local pc = pendingCharges[i]
		if nowc >= pc.at then
			table.remove(pendingCharges, i)
			local ps = sessions[pc.player]
			local proot = ps and alive(pc.player) and getRoot(pc.player)
			if proot then
				local best, bd = nil, math.huge
				for _, g in ipairs(world.guards) do
					if g.terr == pc.terr then
						local d = (Vector3.new(g.pos.X, 0, g.pos.Z) - Vector3.new(proot.Position.X, 0, proot.Position.Z)).Magnitude
						if d < bd then
							best, bd = g, d
						end
					end
				end
				if best and not safeSpot(ps, proot, best) then -- déjà à l'abri (place, base) : aucune charge
					Lot7.alarmWin = Lot7.alarmWin or {}
					Lot7.alarmWin[pc.terr] = { player = pc.player, untilT = nowc + 10 } -- 10 s : tout gardien du territoire qui rattrape CE voleur reprend l'œuf (interception)
					best.st = Guard.charge(best.st)
					best.target, best.charge, best.wps = pc.player, pc.player, nil
					best.last = Vector3.new(proot.Position.X, best.pos.Y, proot.Position.Z)
					do -- vague 1 : réveillé par l'alarme, l'ours fait face au voleur tout de suite (pas de rotation progressive pour une charge)
						local to = Vector3.new(proot.Position.X - best.pos.X, 0, proot.Position.Z - best.pos.Z)
						if to.Magnitude > 0.01 then
							best.look = to.Unit
						end
					end
					if best.mark then
						best.mark.Text = "❗"
					end
					Lot7.guardHelp(best, pc.player, proot) -- mission vol/gardiens : les autres gardiens du territoire coupent la route
					local key = Config.guardSoundKey(Config.Assets.guardKinds[best.rival])
					for pl in pairs(sessions) do
						local pr = getRoot(pl)
						if pr and (pr.Position - best.pos).Magnitude < 60 then
							notify(pl, "", key)
						end
					end
				end
			end
		end
	end
	for _, g in ipairs(world.guards) do
		local r = g.stats
		local bonus = vigilanceOf(g.terr)
		if bonus ~= g.vigBonus or not g.rv then -- vue et ouïe majorées par la vigilance du territoire (recalculé seulement quand le bonus change)
			g.vigBonus, g.rv = bonus, Guard.boosted(r, bonus)
		end
		local rv = g.rv
		g.cd -= dt
		g.st = g.st or { state = "patrol", timer = 0, lost = 0 }
		g.look = g.look or Vector3.new(g.dir, 0, 0)
		-- perception de la cible (poursuivie, interceptée, ou la plus proche) ; une cible à l'abri (place, base) est lâchée
		local target = g.target
		local ts = target and sessions[target]
		local troot = ts and alive(target) and getRoot(target) or nil
		if not (ts and troot and Config.zoneUnlocked(ts.data.story.ch, g.rival)) or safeSpot(ts, troot, g) then
			target, ts, troot = nil, nil, nil
		end
		-- mission vol/gardiens : AUCUN état aveugle : sans cible, le gardien cherche des joueurs dans tous les états (sauf poursuite, qui a sa cible)
		if not target and g.st.state ~= "chase" then
			g.scan = (g.scan or 0) - dt
			if g.scan <= 0 then
				g.scan = (g.st.state == "patrol") and 0.15 or (IC.scanAll or 0.25)
				target = candidate(g, rv)
				ts = target and sessions[target]
				troot = target and getRoot(target) or nil
			end
		end
		local percept = { sees = false, hears = false, dist = math.huge, atHome = false }
		local tvx, tvz, twalk = 0, 0, 16
		if troot then
			local v = troot.AssemblyLinearVelocity
			tvx, tvz = v.X, v.Z
			local speed = math.sqrt(v.X * v.X + v.Z * v.Z)
			local hum = getHum(target)
			twalk = hum and hum.WalkSpeed or 16
			percept = AI.perceive(Guard,
				{ x = g.pos.X, z = g.pos.Z, fx = g.look.X, fz = g.look.Z },
				{ x = troot.Position.X, z = troot.Position.Z, speed = speed },
				rv, GC, AI.pick(IC.near, g.rival, 0)
			)
			if percept.sees or percept.hears then
				g.last = Vector3.new(troot.Position.X, g.pos.Y, troot.Position.Z)
				g.lastVel = percept.sees and Vector3.new(tvx, 0, tvz) or nil -- recherche prédite (GuardAI.searchGoal) : seulement d'après ce qui a été VU
			end
		end
		if troot and g.charge ~= nil and g.charge == target and g.st.state == "chase" then
			percept.sees = true -- alarme du nid : le gardien réveillé connaît la position du voleur et le poursuit sans le « voir » (sinon lostChase dès le premier pas, charge annulée)
			percept.dist = math.min(percept.dist, ((Vector3.new(troot.Position.X, 0, troot.Position.Z) - Vector3.new(g.pos.X, 0, g.pos.Z))).Magnitude)
			g.last = Vector3.new(troot.Position.X, g.pos.Y, troot.Position.Z)
		end
		local hx, hz = AI.home(g.pos.X, g.pos.Z, g.cx, g.patrolZ, g.patrolHalf, g.depth or 0)
		local home = Vector3.new(hx, g.pos.Y, hz)
		percept.atHome = (home - g.pos).Magnitude < 1
		percept.atGoal = g.igoal ~= nil and ((g.igoal - g.pos) * Vector3.new(1, 0, 1)).Magnitude < 2
		local prev = g.st.state
		local ev
		local cfg = gcFor(g.rival)
		g.st, ev = AI.nextState(g.st, dt, percept, cfg)
		local state = g.st.state
		if state ~= prev then
			if state == "alert" or state == "chase" then -- aboiement ou grognement pour les joueurs proches (une fois par changement d'état)
				local key = Config.guardSoundKey(Config.Assets.guardKinds[g.rival])
				for pl in pairs(sessions) do
					local pr = getRoot(pl)
					if pr and (pr.Position - g.pos).Magnitude < 60 then
						notify(pl, "", key)
					end
				end
			end
			local mark = g.mark
			if mark then
				mark.Text = MARKS[state] or ""
			end
			if state ~= "chase" then
				g.charge = nil -- l'alarme du nid s'arrête avec la poursuite
			end
			if state ~= "intercept" then
				g.igoal = nil
			end
			if state == "chase" then
				g.target = target or g.target
				if prev ~= "intercept" and troot then
					Lot7.guardHelp(g, g.target, troot) -- mission vol/gardiens : il voit le voleur et se lance : les autres coupent la route
				end
			elseif state == "return" or state == "patrol" then
				g.target = nil
				g.wps = nil
			elseif state == "alert" then
				g.target = target
			end
		end
		local look = nil
		local prevPos = g.pos
		local want = false -- le gardien DEVRAIT-il avancer ? (sert à la détection de blocage)
		if state ~= "patrol" then
			g.pt = nil -- vague 1 : la patrouille repart d'un point neuf au retour
		end
		local fast = AI.chaseSpeed(r.guardSpeed, twalk, AI.pick(IC.speed, g.rival, { k = 0 }).k, AI.pick(IC.speed, g.rival, { cap = 0 }).cap)
		if state == "patrol" then
			-- mission vol/gardiens : patrouille en 2D (x ET z) dans le rectangle du poste, pauses avec un regard qui fait le tour (aucun angle mort durable)
			g.pt = g.pt or {}
			local mode, gx, gz = AI.patrol2D(g.pt, dt, g.pos.X, g.pos.Z, g.cx, g.patrolZ, g.patrolHalf, g.depth or 0, rng:NextNumber(), rng:NextNumber(), GC.patrol)
			g.sub = mode
			if mode == "walk" and gx then
				local dv = Vector3.new(gx - g.pos.X, 0, gz - g.pos.Z)
				if dv.Magnitude > 0.01 then
					want = true
					look = dv.Unit
					g.dir = dv.X >= 0 and 1 or -1
					g.pos += look * math.min(dv.Magnitude, r.patrolSpeed * dt)
				end
				g.idleBase = nil
			else
				g.idleBase = g.idleBase or g.look
				local a = (g.pt.scan or 0) * math.pi * 2 / 5 -- un tour complet en 5 s pendant la pause
				local c, sn = math.cos(a), math.sin(a)
				look = Vector3.new(g.idleBase.X * c - g.idleBase.Z * sn, 0, g.idleBase.X * sn + g.idleBase.Z * c)
			end
		elseif state == "alert" then
			local to = g.last and (g.last - g.pos) or g.look -- s'arrête et se tourne vers le bruit ou la dernière position vue
			look = Vector3.new(to.X, 0, to.Z)
			g.sub = "alert"
			if g.last and not percept.sees and (g.st.timer or 0) < GC.alertMax - 0.5 and Vector3.new(to.X, 0, to.Z).Magnitude > 3 then
				-- vague 1 (A2-F5) : « enquête » : un bruit sans le voir -> il va voir, au pas, d'où il vient (puis rentre si rien)
				g.sub = "investigate"
				local step = Vector3.new(to.X, 0, to.Z)
				g.pos += step.Unit * math.min(step.Magnitude - 3, r.patrolSpeed * 0.7 * dt)
			end
		elseif state == "intercept" then
			-- mission vol/gardiens : court au point de sortie prédit du voleur (position + vitesse x lead, dans la laisse du territoire)
			local R = AI.leashRadius(g.clampR, state, AI.pick(IC.leash, g.rival, 0))
			local ix, iz
			if troot then
				ix, iz = AI.interceptPoint(troot.Position.X, troot.Position.Z, tvx, tvz, (IC.lead or 0.6) * (g.pers and g.pers.lead or 1), g.tx, g.tz, R)
			elseif g.last then
				ix, iz = g.last.X, g.last.Z
			end
			if ix then
				g.igoal = Vector3.new(ix, g.pos.Y, iz)
				local dv = Vector3.new(ix - g.pos.X, 0, iz - g.pos.Z)
				want = dv.Magnitude > 2
				if dv.Magnitude > 0.01 then
					look = dv.Unit
					g.pos += look * math.min(dv.Magnitude, fast * dt)
				end
			end
		elseif state == "chase" or state == "lostChase" then
			local goal = nil
			if state == "chase" and troot then -- visée avec avance : plus de poursuite en ligne droite derrière un joueur rapide
				local ld = (IC.lead or 0.6) * 0.5 * (g.pers and g.pers.lead or 1)
				goal = Vector3.new(troot.Position.X + tvx * ld, g.pos.Y, troot.Position.Z + tvz * ld)
				-- approche finale : voleur à portée de l'avance + frappe -> on vise le voleur lui-même. Sinon, un voleur immobile dont la vitesse lue reste
				-- celle d'un recul (coup précédent) ou d'une poussée contre un mur fait viser un point AU-DELÀ de lui : l'ours s'y arrête, hors de portée de frappe.
				local lead = math.sqrt((tvx * ld) ^ 2 + (tvz * ld) ^ 2)
				if ((troot.Position - g.pos) * Vector3.new(1, 0, 1)).Magnitude <= lead + GC.attackRange then
					goal = Vector3.new(troot.Position.X, g.pos.Y, troot.Position.Z)
				end
			elseif g.last and g.lastVel and state == "lostChase" then -- retours Studio 4 : cherche là où le voleur allait (prédiction bornée au territoire)
				local sx, sz = AI.searchGoal(g.last.X, g.last.Z, g.lastVel.X, g.lastVel.Z, 2 * (IC.lead or 0.6), g.tx, g.tz, AI.leashRadius(g.clampR, "chase", AI.pick(IC.leash, g.rival, 0)))
				goal = Vector3.new(sx, g.pos.Y, sz)
			else
				goal = g.last
			end
			if goal then
				local aim = aimPoint(g, goal, dt)
				local dv = Vector3.new(aim.X - g.pos.X, 0, aim.Z - g.pos.Z)
				want = (goal - g.pos).Magnitude > GC.attackRange
				if state == "lostChase" and (goal - g.pos).Magnitude <= 2.5 then
					want = false
					local fx, fz = AI.sweep(g.st.lost or 0, g.pers and g.pers.sweep or 3) -- arrivé à la dernière position : tour complet du regard (recherche)
					look = Vector3.new(fx, 0, fz)
				elseif dv.Magnitude > 0.01 then
					look = dv.Unit
					g.pos += look * math.min(dv.Magnitude, (state == "chase" and fast or r.guardSpeed) * dt)
				end
				local flat = troot and Vector3.new(troot.Position.X - g.pos.X, 0, troot.Position.Z - g.pos.Z) or nil
				if state == "chase" and ts and flat and flat.Magnitude < GC.attackRange and g.cd <= 0 and not safeSpot(ts, troot, g) then -- jamais de coup dans la zone sûre (A.5, comme la simulation)
					if hitPlayer(ts, g) then
						g.cd = GC.attackCd
					end
				end
			else
				local fx, fz = AI.sweep(g.st.lost or 0, g.pers and g.pers.sweep or 3)
				look = Vector3.new(fx, 0, fz)
			end
		else -- retour
			local dv = home - g.pos
			want = dv.Magnitude >= 1
			if dv.Magnitude >= 1 then
				look = dv.Unit
				g.pos += look * math.min(dv.Magnitude, r.patrolSpeed * 1.6 * dt)
			end
		end
		-- le gardien reste dans le disque de SON territoire (Config.TERR), avec une courte laisse en poursuite ou en interception (Config.INTERCEPT.leash)
		do
			local leash = AI.pick(IC.leash, g.rival, 0)
			local AWg = Lot7.alarmWin and Lot7.alarmWin[g.terr]
			if (g.charge ~= nil or (AWg ~= nil and AWg.player == g.target and os.clock() < AWg.untilT)) and state == "chase" then
				leash = math.max(leash, IC.chargeLeash or 16) -- alarme du nid : le gardien réveillé peut sortir de son disque pour rattraper le voleur qui reste au nid
			end
			local nx, nz = Guard.clampToDisc(g.pos.X, g.pos.Z, g.tx, g.tz, AI.leashRadius(g.clampR, state, leash))
			g.pos = Vector3.new(nx, g.pos.Y, nz)
		end
		-- blocage : devrait bouger mais n'avance pas depuis plus de 4 s -> retour doux à son poste, état remis à zéro
		g.stuck = g.stuck or { t = 0 }
		local moved = (g.pos - prevPos).Magnitude
		if Guard.stuckStep(g.stuck, dt, moved, want, GC) then
			g.pos = Vector3.new(g.cx, g.pos.Y, g.patrolZ)
			g.wps, g.target, g.last, g.igoal, g.lastVel = nil, nil, nil, nil, nil
			g.st = { state = "patrol", timer = 0, lost = 0 }
			g.pt = nil
			g.stuckFixes = (g.stuckFixes or 0) + 1
			pcall(function()
				g.model:SetAttribute("StuckFixes", g.stuckFixes)
			end)
			look = Vector3.new(g.dir, 0, 0)
		end
		if look and look.Magnitude > 0.01 then
			-- vague 1 (A2-F2) : demi-tour progressif (turnRate degrés/s, plus vif en poursuite) : le cône de vue suit le visuel, plus de pivot de 180 degrés en une image
			local lu = look.Unit
			local rate = math.rad(GC.turnRate or 270) * ((state == "chase" or state == "lostChase" or state == "intercept") and (GC.chaseTurn or 2.5) or 1)
			local nx, nz = Guard.turn(g.look.X, g.look.Z, lu.X, lu.Z, rate * dt)
			g.look = Vector3.new(nx, 0, nz)
		end
		-- orientation vers la marche + animation procédurale (rebond et roulis en marchant, respiration à l'arrêt)
		g.speedNow = (g.speedNow or 0) * 0.8 + (moved / math.max(dt, 1e-3)) * 0.2
		local by, roll = Guard.walkPose(os.clock(), g.speedNow)
		g.model:PivotTo(CFrame.lookAt(g.pos + Vector3.new(0, by, 0), g.pos + Vector3.new(0, by, 0) + g.look) * CFrame.Angles(0, 0, roll))
	end
end

---------------------------------------------------------------- Pièges des territoires (lot 4) : fils à clochettes, boue, herse, dalles d'alarme, lanternes
-- Traps (pur) décide, ce code applique : alarme = les gardiens du territoire foncent vers l'endroit (état « perte de cible » = ils vont à la dernière
-- position connue puis reprennent leur poste, et repèrent le joueur s'il y est toujours) ; boue = vitesse x0,6 (applySpeed) ; herse = Part animée à 10 Hz.
local trapsWorld = world.traps or { layouts = {}, lights = {}, plates = {} }
local ALARM_TEXT = { bell = "🔔 Un fil à clochettes a sonné : les gardiens accourent !", plate = "🚨 Dalle d'alarme : les gardiens accourent !", light = "🔦 Une lanterne t'a repéré : les gardiens accourent !" }

local function alarmGuards(terr, x, z)
	for _, g in ipairs(world.guards) do
		if g.terr == terr and g.st and g.st.state ~= "chase" then
			g.st = Lot7.GuardAI.search(g.st) -- mission vol/gardiens : recherche ACTIVE (va voir, balaie à 360°, cherche des cibles) : l'alarme ne rend plus aveugle
			g.last = Vector3.new(x, g.pos.Y, z)
			g.target, g.wps, g.scan = nil, nil, 0
			if g.mark then
				g.mark.Text = "❗"
			end
		end
	end
end

local function trapsStep(_dt)
	local now = os.clock()
	for player, s in pairs(sessions) do
		local root = getRoot(player)
		if root and alive(player) then
			local px, pz = root.Position.X, root.Position.Z
			for key, L in pairs(trapsWorld.layouts) do
				local ps = s.traps[key]
				if (px - L.cx) ^ 2 + (pz - L.cz) ^ 2 <= (L.r + 8) ^ 2 then
					if not ps then
						ps = Traps.newPlayerState()
						s.traps[key] = ps
					end
					for _, ev in ipairs(Traps.playerStep(ps, L, Config.TRAPS, now, px, pz)) do
						if ev.kind == "mud" then
							applySpeed(s)
							notify(player, "🟤 De la boue ! Tu es ralenti.")
						else
							alarmGuards(key, px, pz)
							notify(player, ALARM_TEXT[ev.kind] or "🔔", "caught")
							if ev.kind == "plate" then
								for _, pl in ipairs(trapsWorld.plates) do
									if pl.key == key and pl.index == ev.index then
										pl.part.Color = Color3.fromRGB(255, 220, 90)
										task.delay(0.8, function()
											pl.part.Color = Color3.fromRGB(150, 60, 60)
										end)
									end
								end
							end
						end
					end
				elseif ps then
					s.traps[key] = nil
					applySpeed(s)
				end
			end
		end
	end
	for _, ln in ipairs(trapsWorld.lights) do -- lanternes : le faisceau tourne (0,5 tour/s)
		local l = ln.light
		local a = Traps.lanternAngle(now, l)
		local dx, dz = math.cos(a), math.sin(a)
		local mid = Vector3.new(l.x + dx * l.range / 2, ln.y, l.z + dz * l.range / 2)
		ln.part.CFrame = CFrame.lookAt(mid, mid + Vector3.new(dx, 0, dz))
	end
	local gt = trapsWorld.gate
	local gl = trapsWorld.layouts.zed
	if gt and gl and gl.gate then -- herse de la cour de Zed : cycle 3 s ouverte / 3 s fermée, solide quand elle est descendue
		local lift = Traps.gateLift(now, gl.gate, Config.TRAPS.gateWindow)
		if lift ~= gt.lift then
			gt.lift = lift
			gt.part.CFrame = gt.baseCF + Vector3.new(0, -5.5 + 8.5 * lift, 0)
		end
		local solid = Traps.gateSolid(now, gl.gate, Config.TRAPS.gateWindow)
		if gt.solid ~= solid then
			gt.solid = solid
			gt.part.CanCollide = solid
		end
	end
end

---------------------------------------------------------------- Mode Château : salles à pièges, chrono, coffre final, classement des temps
local serverMode = "arena" -- « castle » si le premier joueur arrive du hub avec TeleportData.mode == "castle"
local castleWorld = world.castle

local function castleTeleport(s, room, depth)
	local root = getRoot(s.player)
	if root then
		local wx, wz = Castle.toWorld(room, 0, depth or 3)
		root.CFrame = CFrame.new(wx, 4, wz)
		root.AssemblyLinearVelocity = Vector3.zero
		s.noCheckUntil = os.clock() + 2
	end
end

function castleEnter(s)
	s.castle = { deaths = 0, maxRoom = 1, t0 = nil, finished = false }
	castleTeleport(s, 1, -4)
	notify(s.player, "🏰 Le Château : traverse 5 salles à pièges (pics, lames, boulets, portes). Le chrono démarre à la première salle. Coffre final : œuf rare !", "event")
end

---------------------------------------------------------------- Mission vol/gardiens : salon du Château (castle_interior_r2) hors de la carte
-- L'invite du Château (porte du donjon) téléporte au salon (Lot7.Hall.enter) ; la Porte de l'Arène lance les salles à pièges (castleEnter) ; la Sortie
-- ramène devant la porte du donjon. Plan, points et anti-coincé : module pur CastleHall. Tout est décidé par le serveur (invites + distance).
function Lot7.Hall.build(assets)
	local H, M = Lot7.Hall, Lot7.Hall.M
	if H.folder then
		H.folder:Destroy()
		H.folder = nil
	end
	local folder = Instance.new("Folder")
	folder.Name = "CastleHall"
	folder.Parent = workspace
	H.folder = folder
	local model = assets and assets.cloneModel and assets.cloneModel("castle", "interior") or nil
	local L, porteRef, teleRef = nil, nil, nil
	if model then
		local ok = pcall(function()
			model.Name = "CastleInterior"
			model.Parent = folder
			local cf, size = model:GetBoundingBox()
			local O = M.ORIGIN
			model:PivotTo(model:GetPivot() + (Vector3.new(O.x, O.y + size.Y / 2, O.z) - cf.Position)) -- bas de la boîte sur le plancher du salon
			local cf2, size2 = model:GetBoundingBox()
			local slotParts = {}
			for _, d in ipairs(model:GetDescendants()) do
				if d:IsA("BasePart") then
					d.Anchored = true
					if d.Name:sub(1, 7) == "SlotPet" then
						d.CanCollide = false
						slotParts[#slotParts + 1] = d
					elseif d.Name:sub(1, 8) == "Teleport" then
						d.CanCollide = false
						d.Transparency = 1 -- repère d'arrivée du modeleur (invisible, sans collision)
						teleRef = d
					elseif d.Name:sub(1, 10) == "PorteArene" then
						d.CanCollide = false -- la porte est un passage (invite), jamais un mur qui coince
						porteRef = d
					end
				end
			end
			table.sort(slotParts, function(a, b)
				return a.Name < b.Name
			end)
			local sl = {}
			for i, p in ipairs(slotParts) do
				sl[i] = { x = p.Position.X, y = p.Position.Y + p.Size.Y / 2, z = p.Position.Z }
			end
			L = M.layout({ cx = cf2.Position.X, cy = cf2.Position.Y, cz = cf2.Position.Z, sx = size2.X, sy = size2.Y, sz = size2.Z }, sl, porteRef and { x = porteRef.Position.X, y = porteRef.Position.Y, z = porteRef.Position.Z } or nil, teleRef and { x = teleRef.Position.X, z = teleRef.Position.Z } or nil)
		end)
		if not ok then
			pcall(function()
				model:Destroy()
			end)
			model, L, porteRef = nil, nil, nil
		end
	end
	L = L or M.fallback()
	local b = L.box
	local function part(props)
		local p = Instance.new("Part")
		p.Anchored = true
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		for k, v in pairs(props) do
			p[k] = v
		end
		p.Parent = folder
		return p
	end
	-- dalle de sécurité (fond sûr) sous tout le salon, avec une marge
	part({ Name = "HallSafeFloor", Size = Vector3.new(b.sx + M.MARGIN * 2, 2, b.sz + M.MARGIN * 2), Position = Vector3.new(b.cx, L.floorY - 1, b.cz), Color = Color3.fromRGB(120, 112, 104), Material = Enum.Material.Slate })
	if not model then -- salon procédural : murs, plafond, lumière
		local F = M.FALLBACK
		for _, w in ipairs({ { 0, -F.d / 2, F.w, 1.5 }, { 0, F.d / 2, F.w, 1.5 }, { -F.w / 2, 0, 1.5, F.d }, { F.w / 2, 0, 1.5, F.d } }) do
			part({ Name = "HallWall", Size = Vector3.new(w[3], F.h, w[4]), Position = Vector3.new(b.cx + w[1], L.floorY + F.h / 2, b.cz + w[2]), Color = Color3.fromRGB(150, 142, 132), Material = Enum.Material.Slate })
		end
		local roof = part({ Name = "HallRoof", Size = Vector3.new(F.w, 1.5, F.d), Position = Vector3.new(b.cx, L.floorY + F.h, b.cz), Color = Color3.fromRGB(96, 70, 52), Material = Enum.Material.Wood })
		local lamp = Instance.new("PointLight")
		lamp.Range, lamp.Brightness, lamp.Color = 60, 1.4, Color3.fromRGB(255, 214, 160)
		lamp.Parent = roof
	end
	-- socles (procédural) et galerie : les 9 créatures les plus rares du bestiaire, une par SlotPet
	local gallery = M.gallery(Config, M.SLOTS)
	for i, sp in ipairs(L.slots) do
		if not model then
			part({ Name = "HallPedestal", Size = Vector3.new(4, 1, 4), Position = Vector3.new(sp.x, sp.y - 0.5, sp.z), Color = Color3.fromRGB(210, 196, 170), Material = Enum.Material.Marble })
		end
		local idx = gallery[i]
		if idx then
			pcall(function()
				local pm, lift = Builder.pet(idx, 1, 1)
				pm.Parent = folder
				pm:PivotTo(CFrame.new(sp.x, sp.y + (lift or 1.5), sp.z))
				for _, d in ipairs(pm:GetDescendants()) do
					if d:IsA("BasePart") then
						d.Anchored = true
						d.CanCollide = false
					end
				end
			end)
		end
	end
	-- Porte de l'Arène (invite) : sur la pièce PorteArene du modèle, sinon une arche procédurale
	local porte = porteRef
	if not porte then
		local P = L.porte
		porte = part({ Name = "PorteArene", Size = Vector3.new(10, 8, 1), Position = Vector3.new(P.x, L.floorY + 4, P.z), Color = Color3.fromRGB(255, 120, 60), Material = Enum.Material.Neon, Transparency = 0.35, CanCollide = false })
		part({ Name = "PorteAreneTop", Size = Vector3.new(14, 2, 2), Position = Vector3.new(P.x, L.floorY + 9, P.z), Color = Color3.fromRGB(96, 92, 104), Material = Enum.Material.Slate })
	end
	local pr = Instance.new("ProximityPrompt")
	pr.ActionText, pr.ObjectText = "Entrer", "⚔️ Porte de l'Arène (salles à pièges)"
	pr.HoldDuration, pr.MaxActivationDistance, pr.RequiresLineOfSight = 0.6, 12, false
	CollectionService:AddTag(pr, "HallArena")
	pr.Parent = porte
	-- Sortie : dalle lumineuse près du point d'arrivée
	local ex = part({ Name = "HallExit", Size = Vector3.new(6, 0.4, 6), Position = Vector3.new(L.exit.x, L.floorY + 0.2, L.exit.z), Color = Color3.fromRGB(110, 210, 255), Material = Enum.Material.Neon, Transparency = 0.3, CanCollide = false })
	local px = Instance.new("ProximityPrompt")
	px.ActionText, px.ObjectText = "Sortir", "🚪 Retour devant le donjon"
	px.HoldDuration, px.MaxActivationDistance, px.RequiresLineOfSight = 0.4, 10, false
	CollectionService:AddTag(px, "HallExit")
	px.Parent = ex
	H.L = L
	workspace:SetAttribute("HallCenter", Vector3.new(b.cx, L.floorY, b.cz)) -- client : cinématique de première entrée (ZoneIntro « hall »)
	workspace:SetAttribute("HallBox", Vector3.new(b.sx, b.sy, b.sz))
	return model ~= nil
end

function Lot7.Hall.ensure()
	if not Lot7.Hall.L then
		Lot7.Hall.build(nil)
	end
	return Lot7.Hall.L
end

function Lot7.Hall.put(s, x, y, z)
	local root = getRoot(s.player)
	if root then
		root.CFrame = CFrame.new(x, y, z)
		root.AssemblyLinearVelocity = Vector3.zero
		s.noCheckUntil = os.clock() + 2 -- téléportation voulue : pas de faux positif du contrôle de vitesse
		s.lastPos = nil
	end
end

function Lot7.Hall.enter(s)
	local L = Lot7.Hall.ensure()
	if #s.carry > 0 then
		return notify(s.player, "🥚 Rapporte d'abord tes œufs à ta base avant d'entrer au Château.")
	end
	s.hall = true
	Lot7.Hall.put(s, L.spawn.x, L.spawn.y, L.spawn.z)
	notify(s.player, "🏰 Le salon du Château : la Porte de l'Arène mène aux salles à pièges, la dalle bleue te ramène dehors.", "event")
end

function Lot7.Hall.exit(s)
	s.hall = nil
	local e = castleWorld and castleWorld.entry
	if e then
		local x, z = Lot7.Hall.M.outside(e.Position.X, e.Position.Z, 12)
		Lot7.Hall.put(s, x, e.Position.Y + 4, z)
	elseif s.plot then
		Lot7.Hall.put(s, s.plot.spawn.Position.X, s.plot.spawn.Position.Y + 4, s.plot.spawn.Position.Z)
	end
end

-- Anti-coincé (4 fois par seconde, boucle fastTick) : un joueur du salon tombé sous la dalle ou sorti de la boîte est replacé ; très loin (réapparu à sa base) : n'est plus « au salon ».
function Lot7.Hall.step()
	local L = Lot7.Hall.L
	if not L then
		return
	end
	for player, s in pairs(sessions) do
		if s.hall then
			local root = getRoot(player)
			if root then
				local p = root.Position
				if math.abs(p.X - L.box.cx) > L.box.sx / 2 + 150 or math.abs(p.Z - L.box.cz) > L.box.sz / 2 + 150 then
					s.hall = nil -- loin à l'horizontale (réapparu à sa base, téléporté ailleurs) : plus au salon ; tombé SOUS le salon : replacé ci-dessous
				elseif Lot7.Hall.M.needsRescue(L, p.X, p.Y, p.Z) then
					Lot7.Hall.put(s, L.spawn.x, L.spawn.y, L.spawn.z)
					notify(player, "🏰 Replacé dans le salon du Château.")
				end
			end
		end
	end
end

-- Donne un œuf dans un emplacement libre (protégé quelques secondes) ; base pleine : l'équivalent de la moitié du prix en pièces. Retourne true si l'œuf est placé.
-- og = origine de l'œuf (vitrine : "g" gagné en jouant ; absent = inconnu, jamais compté).
local function giveEgg(s, tier, og)
	local d = s.data
	local i = freeSlot(s)
	if not i then
		d.coins += Config.eggCoinValue(tier) * 0.5
		return false
	end
	d.slots[i] = { k = "e", t = tier, ends = os.time() + hatchTime(s, tier), shield = os.time() + shieldTime(s), og = og }
	refreshPad(s, i)
	return true
end

local function castleDamage(s, kind, room)
	local dmg = Config.CASTLE.damage[kind] or 20
	local hp, hit, inv = Guard.applyDamage(s.hp, dmg, s.iframes, GC)
	if not hit then
		return
	end
	s.iframes, s.sinceHit = inv, 0
	setHp(s, hp)
	local label = kind == "spikes" and "des pics" or (kind == "blade" and "une lame" or (kind == "knight" and "un chevalier" or "un boulet"))
	notify(s.player, "💥 Touché par " .. label .. " : -" .. dmg .. " ❤️ (" .. math.floor(hp + 0.5) .. "/" .. GC.maxHp .. ")", "hurt")
	if hp <= 0 then -- défaite : retour au début de la salle, pv rétablis (jamais de perte d'œuf)
		local rootNow = getRoot(s.player)
		if rootNow and Config.purchasable(Config.PRODUCTS.Revive) then -- offre « Relancer maintenant » (produit payant, non bloquante)
			s.revive = { pos = rootNow.Position, room = room, expires = os.clock() + Config.REVIVE.offerSeconds }
			s.player:SetAttribute("ReviveUntil", os.time() + Config.REVIVE.offerSeconds)
		end
		s.castle.deaths += 1
		setHp(s, GC.maxHp)
		s.iframes = GC.respawnIframes
		castleTeleport(s, room, 3)
		notify(s.player, "🏰 Tu retentes la salle " .. room .. " (" .. s.castle.deaths .. " défaite(s)).", "caught")
	end
end

local castleBoardTimer = 0
local function castleBoardRefresh()
	task.spawn(function()
		local top = Data.castleTop(Config.CASTLE.boardSize)
		if castleWorld and castleWorld.board then
			local lines = { "🏰 Meilleurs temps" }
			for i, e in ipairs(top) do
				lines[#lines + 1] = i .. ". " .. e.name .. "  " .. Castle.formatTime(e.time)
			end
			if #top == 0 then
				lines[#lines + 1] = "(aucun pour l'instant)"
			end
			castleWorld.board.Text = table.concat(lines, "\n")
		end
	end)
end

local function castleStep(dt)
	Builder.animProps(os.clock())
	if not castleWorld then
		return
	end
	local T = os.clock()
	-- animation des pièges (positions répliquées 10 fois par seconde)
	for r, rec in ipairs(castleWorld.rooms) do
		local room = Castle.room(r)
		for i, sp in ipairs(Castle.spikes(room)) do
			local v = rec.spikes[i]
			local state = Castle.spikeState(T, sp, room)
			if state == "warning" and v.lastState ~= "warning" then
				rec.newWarn = true
			end
			v.lastState = state
			local tipY = state == "danger" and 0.9 or (state == "warning" and 0.05 or -1)
			v.tip.Position = Vector3.new(v.wx, tipY, v.wz)
			Builder.animSpike(v, tipY, state)
			v.tip.Color = state == "danger" and Color3.fromRGB(255, 90, 90) or (state == "warning" and Color3.fromRGB(255, 214, 90) or Color3.fromRGB(210, 214, 222))
		end
		for i, bl in ipairs(Castle.blades(room)) do
			local v = rec.blades[i]
			local angle = Castle.bladeAngle(T, bl, room)
			v.arm.CFrame = CFrame.new(v.wx, 1.4, v.wz) * CFrame.Angles(0, angle, 0)
			Builder.animBlade(v, angle)
		end
		for i, ba in ipairs(Castle.balls(room)) do
			local v = rec.balls[i]
			local bx = Castle.ballX(T, ba, room)
			local bp = bx and Vector3.new(Castle.ORIGIN.x + bx, ba.radius, v.wz) or Vector3.new(Castle.ORIGIN.x, -10, v.wz)
			v.part.Position = bp
			Builder.animBall(v, bp.X, bp.Y, bp.Z)
		end
		if rec.newWarn then -- pics qui sortent : un son par salle (au plus toutes les 0,8 s) pour les joueurs de la salle
			rec.newWarn = false
			if T - (rec.lastSpikeSfx or -9) > 0.8 then
				rec.lastSpikeSfx = T
				for pl, ps in pairs(sessions) do
					local pr = ps.castle and getRoot(pl)
					if pr and Castle.roomAt(pr.Position.X, pr.Position.Z) == r then
						notify(pl, "", "spikes")
					end
				end
			end
		end
		for i, kn in ipairs(Castle.knights(room)) do
			local v = rec.knights[i]
			local kx, dir = Castle.knightPos(T, kn)
			v.part.Position = Vector3.new(Castle.ORIGIN.x + kx, 3, v.wz)
			Builder.animKnight(v, Castle.ORIGIN.x + kx, v.wz, dir, 4 * kn.amp / kn.period)
		end
		local open = Castle.doorIsOpen(T, room)
		rec.door.Position = Vector3.new(rec.doorX, open and 14 or rec.doorClosedY, rec.doorZ)
		rec.door.CanCollide = not open
		Builder.animDoor(rec, open)
	end
	-- joueurs dans le donjon : chrono, touches
	for player, s in pairs(sessions) do
		local root = getRoot(player)
		if s.castle and root and alive(player) and not s.castle.finished then
			local r, lx, lz = Castle.roomAt(root.Position.X, root.Position.Z)
			if r then
				s.castle.maxRoom = K8.AntiTp.nextRoom(s.castle.maxRoom, r) -- audit sécurité (ÉLEVÉ 1) : salles comptées dans l'ordre (r <= maxRoom + 1), aucun saut vers la salle finale
				if r == 1 and lz > 2 and not s.castle.t0 then
					s.castle.t0 = T
					notify(player, "⏱ Chrono lancé !")
				end
				local kind = Castle.hit(T, Castle.room(r), lx, lz)
				if kind then
					castleDamage(s, kind, r)
				end
			end
		end
	end
	castleBoardTimer += dt
	if castleBoardTimer >= Config.CASTLE.boardSeconds then
		castleBoardTimer = 0
		castleBoardRefresh()
	end
end
task.defer(castleBoardRefresh)

function castleFinish(s, root, prompt)
	local c = s.castle
	local holder = prompt.Parent
	if not (c and c.t0 and not c.finished and holder and (root.Position - holder.Position).Magnitude <= 18) then
		return
	end
	if c.maxRoom < Castle.ROOMS then
		return notify(s.player, "Il faut traverser les " .. Castle.ROOMS .. " salles avant d'ouvrir le coffre.")
	end
	c.finished = true
	notify(s.player, "", "fanfare")
	Builder.openChest()
	local seconds = os.clock() - c.t0
	local reward = Castle.reward(seconds, income(s), c.deaths)
	reward.eggTier = Lot7.Heist.castleEgg(Config, s.data.heist, reward.eggTier, os.time()) -- mission vol/gardiens (audit C, V8) : 3 œufs Légendaire du Château par jour UTC, au-delà Épique
	s.data.coins += reward.coins
	local placed = giveEgg(s, reward.eggTier, "g") -- vitrine : coffre du Château = gagné en jouant
	qp(s, "castle", 1)
	Lot7.L16.addXp(s, "pve") -- lot 16 : victoire au Château = victoire PvE
	Data.castleSubmit(s.player, seconds)
	notify(s.player, "🏆 Château terminé en " .. Castle.formatTime(seconds) .. " (" .. c.deaths .. " défaite(s)) : +" .. Config.fmt(reward.coins) .. " 🪙 et un œuf " .. Config.TIERS[reward.eggTier].name .. (placed and " dans ta base !" or " (base pleine : converti en pièces)."), "claim")
	sync(s)
	task.delay(4, function()
		if s.player.Parent and sessions[s.player] == s then
			s.castle = nil
			local root2 = getRoot(s.player)
			if root2 and s.plot then
				root2.CFrame = s.plot.spawn.CFrame + Vector3.new(0, 4, 0)
				root2.AssemblyLinearVelocity = Vector3.zero
				s.noCheckUntil = os.clock() + 2 -- téléportation voulue (fin du Château) : pas de recalage par le contrôle de déplacement
			end
			castleBoardRefresh()
		end
	end)
end

---------------------------------------------------------------- Événements serveur
local tint = Instance.new("ColorCorrectionEffect")
tint.Name = "EventTint"
tint.Parent = Lighting
local function setEvent(cfg, seconds)
	if cfg then
		currentEvent = { cfg = cfg, ends = os.time() + (type(seconds) == "number" and seconds or Config.EVENT_DURATION) } -- seconds : événement offert plus long (énigme, lot 6)
		workspace:SetAttribute("EventKey", cfg.key)
		workspace:SetAttribute("EventEnds", currentEvent.ends)
		tint.TintColor = cfg.tint
		for _, p in ipairs(Players:GetPlayers()) do
			notify(p, cfg.emoji .. " " .. cfg.name .. " ! " .. cfg.desc, "event")
		end
	else
		currentEvent = nil
		workspace:SetAttribute("EventKey", nil)
		workspace:SetAttribute("EventEnds", nil)
		tint.TintColor = Color3.new(1, 1, 1)
	end
	for _, s in pairs(sessions) do
		sync(s)
	end
end

-- Retour Studio : plus AUCUNE rotation automatique d'événements (Biome Alien, Ruée vers l'or, Marathon supprimés). Seule la fin de la Pluie de chance offerte
-- par l'énigme de la Mère Poule est gérée ici.
local function eventStep(_dt)
	if currentEvent and os.time() >= currentEvent.ends then
		setEvent(nil)
	end
end

-- Énigme de la Mère Poule (lot 6) : construite ici car elle déclenche l'événement « Pluie de chance » (setEvent) ; le gestionnaire de prompts la lit via `Hen`.
Hen = HenQuest.new({
	Config = Config, Riddle = Riddle, Builder = Builder, world = world, sessions = sessions, RHen = RHen,
	notify = notify, sync = sync, getRoot = getRoot, freeSlot = freeSlot, hatchTime = hatchTime, shieldTime = shieldTime, refreshPad = refreshPad,
	income = income, story = sp, setEvent = setEvent,
	onSolved = function(s)
		tele.log(s.player, "puzzle_solved")
		L15.weekly(s, "riddle", 1) -- lot 15 : quête de la semaine « énigmes »
	end,
})

---------------------------------------------------------------- Boucles de jeu
local function fastTick(dt)
	for player, s in pairs(sessions) do
		local ok, err = pcall(function()
			local d = s.data
			local root = getRoot(player)
			local hum = getHum(player)
			if s.stun > 0 then
				s.stun -= dt
				if s.stun <= 0 and hum then
					hum.PlatformStand = false
					hum:ChangeState(Enum.HumanoidStateType.GettingUp)
				end
			end
			if not (root and hum and hum.Health > 0) then
				return
			end
			-- terrain d'entraînement : il faut courir dessus
			if s.stun <= 0 and world.treadmillContains(root.Position) and hum.MoveDirection.Magnitude > 0.1 then
				local rate = 0.8 * (1 + 0.35 * d.up.tm)
				d.speed += rate * dt
				qp(s, "train", dt)
				sp(s, "train", dt)
			end
			applySpeed(s)
			-- contrôle de vitesse : si le joueur parcourt bien plus que sa vitesse autorisée, on le remet en place
			local pos = root.Position
			-- audit sécurité (ÉLEVÉ 1) : une téléportation (écart > 2 x la limite, horizontal OU en montée) est recalée DÈS la première fois et ce tick ne
			-- compte ni dépôt d'œufs ni vol (s.snapAt). Les téléportations voulues par le serveur posent noCheckUntil / vident lastPos (voir AntiTeleport).
			local snapped = false
			if s.lastPos and s.stun <= 0 and os.clock() > s.noCheckUntil then
				local lenient = script.Parent:GetAttribute("TestHarnessLenientMove") == true -- banc de test seulement (tests/FakeRuntime) : ancien contrôle
				local verdict, nf = K8.AntiTp.judge(s.flags, pos.X - s.lastPos.X, pos.Y - s.lastPos.Y, pos.Z - s.lastPos.Z, Config.walkSpeed(d.speed) * speedMul(s), dt, lenient)
				s.flags = nf
				if verdict == "snap" then
					root.CFrame = CFrame.new(s.lastPos) * root.CFrame.Rotation
					root.AssemblyLinearVelocity = Vector3.zero
					K8.warn("AntiCheat", player.Name .. " remis en place (déplacement anormal)")
					pos = s.lastPos
					if not lenient then
						snapped = true
						s.snapAt = os.clock()
					end
				end
			end
			if s.lastPos and (pos - s.lastPos).Magnitude > 0.3 then
				s.lastActive = os.clock() -- déplacement = joueur actif
			end
			if s.quiet then -- vague 1 (A4-02) : premier vrai déplacement (6 studs à l'horizontale depuis l'arrivée) = le joueur a commencé
				s.quietPos = s.quietPos or pos
				if Vector3.new(pos.X - s.quietPos.X, 0, pos.Z - s.quietPos.Z).Magnitude > 6 then
					Lot7.endQuiet(s)
				end
			end
			s.lastPos = pos
			-- intrusion : un autre joueur entre dans la base d'un hôte (alarme au niveau 3, chien de garde au niveau 5)
			do
				local host = nil
				for _, o in pairs(sessions) do
					if o ~= s and o.plot then
						local rel = o.plot.cf:PointToObjectSpace(pos)
						if Config.inBase(o.baseLevel or 1, rel.X, rel.Z, rel.Y) then
							host = o
							break
						end
					end
				end
				if host ~= s.intruderIn then
					s.intruderIn = host
					if host then
						onIntrusion(host, s)
					end
				end
			end
			-- dépôt des œufs dans sa base
			if #s.carry > 0 and not snapped and inPlot(s, root) then
				local i = freeSlot(s)
				if not i then
					if os.clock() - s.lastFull > 4 then
						s.lastFull = os.clock()
						notify(player, Lot7.FULL_MSG)
					end
				else
					K8.depositOne(s, i)
				end
			end
			-- fraîcheur : un œuf Légendaire+ pris chez Zed refroidit s'il n'atteint pas la base à temps -> il regagne son nid
			if #s.carry > 0 then
				local nowc, cooled, soonest = os.clock(), false, 0
				for i = #s.carry, 1, -1 do
					local e = s.carry[i]
					if Traps.expired(e, nowc) then
						table.remove(s.carry, i)
						returnEgg(e)
						cooled = true
					elseif e.fresh then
						soonest = (soonest == 0) and (e.fresh - nowc) or math.min(soonest, e.fresh - nowc)
					end
				end
				if cooled then
					notify(player, "🧊 L'œuf a refroidi et regagne son nid")
					rebuildCarry(s)
					applySpeed(s)
					sync(s)
				end
				player:SetAttribute("FreshLeft", math.ceil(soonest))
			elseif player:GetAttribute("FreshLeft") ~= 0 then
				player:SetAttribute("FreshLeft", 0)
			end
			-- porte de base : fin de la fermeture
			if s.doorPart and os.clock() >= (s.lockUntil or 0) then
				setDoorBarrier(s, false)
			end
		end)
		if not ok then
			K8.warn("FastTick", tostring(err))
		end
	end
end

-- Texte de l'étiquette d'un pet sur son emplacement. Polish UI : jamais d'emoji de créature (règle du thème icônes) : sans PNG, le nom seul.
local function petLabel(s, sl)
	local head = Config.petName(sl.p, sl.s, sl.m) .. (sl.f == 2 and " ★2" or "") -- idée 2 : forme 2
	return head .. "\n+" .. Config.fmt(Config.petIncome(sl.p, sl.s, sl.m, sl.f) * gmult(s)) .. "/s"
end
-- URL de l'icône PNG d'une clé (publiée par le chargement d'icônes au démarrage) ; nil tant qu'elle n'est pas prête.

local function slowTick(dt)
	-- Fiabilité serveur (audit #7) : chaque étape globale est isolée (pcall + K8.warn anti-spam) : une erreur d'événement, de télémétrie ou de nid
	-- n'arrête plus les revenus, les éclosions et la régénération des joueurs (boucle par joueur plus bas, déjà protégée).
	local okE, errE = pcall(eventStep, dt)
	if not okE then
		K8.warn("SlowTick", "eventStep : " .. tostring(errE))
	end
	local okTl, errTl = pcall(function()
		tele.ccu(Players:GetPlayers(), serverMode) -- lot 14 : fréquentation du serveur, 1 échantillon / 60 s au plus (Telemetry.ccu)
		tele.step()
	end)
	if not okTl then
		K8.warn("SlowTick", "tele : " .. tostring(errTl))
	end
	local okN, errN = pcall(function()
		for _, n in ipairs(world.nests) do
			if not n.egg then
				n.rt -= dt
				if n.rt <= 0 then
					setNestEgg(n, wpick(Config.foldWeights(n.weights or Config.RIVALS[n.rival].weights)))
				end
			elseif os.clock() - (n.born or 0) > Lot7.Heist.CFG.staleSeconds then -- mission vol/gardiens : œuf intact trop longtemps (verrouillé pour les présents) : nouveau tirage
				local held = false
				for _, h in pairs(holds) do
					if n.eggPart and h.prompt and h.prompt.Parent == n.eggPart then
						held = true
					end
				end
				if not held then
					setNestEgg(n, wpick(Config.foldWeights(n.weights or Config.RIVALS[n.rival].weights)))
				end
			end
		end
	end)
	if not okN then
		K8.warn("SlowTick", "nids : " .. tostring(errN))
	end
	local now = os.time()
	for player, s in pairs(sessions) do
		local ok, err = pcall(function()
			local d = s.data
			d.played += dt -- temps de jeu cumulé (secondes, sauvegardé) : protection débutant
			refreshNewbie(s)
			Lot7.Cal.tick(s)
			if K8.ddTick then
				K8.ddTick(s) -- 2026-12-16 : défi des espèces du jour (création au changement de jour UTC)
			end
			L15.tick(s, dt) -- lot 15 : jour UTC (compteurs PNJ, semaine, plumes), rencontres de PNJ toutes les 5 s, offres expirées
			local inc = income(s)
			local active = os.clock() - s.lastActive <= Config.IDLE.seconds
			if (player:GetAttribute("Idle") == true) == active then
				player:SetAttribute("Idle", not active) -- le client affiche « 💤 revenus en pause »
			end
			if active then
				d.coins += inc * dt
				qp(s, "earn", inc * dt)
				L15.onb(s, "earn", inc * dt) -- lot 17 : étape « premier revenu » (revenu réellement versé)
			end
			L15.onbTick(s, dt) -- lot 17 : faits lus côté serveur (base, éclosion, niveau de maison), 1 fois par seconde
			ensureQuests(s)
			storyRefresh(s)
			s.syncT += dt
			if s.syncT >= 10 then
				s.syncT = 0
				RState:FireClient(player, snapshot(s))
			end
			for i = 1, cap(s) do
				local sl = d.slots[i]
				if sl and sl.k == "e" then
					if now >= sl.ends then
						hatch(s, i, s.quiet == true and sl.ends <= (s.quietBefore or 0)) -- vague 1 (A4-02) : œuf fini hors ligne (avant l'arrivée) : discret tant que le joueur n'a rien fait
					else
						local lbl = s.labels[i]
						local key = lbl and K8.EggTimer.serverKey(sl.ends, sl.shield, now)
						if key and K8.timerKey[lbl] ~= key then -- audit perf #12 : plus de réécriture chaque seconde (le client tient la seconde)
							K8.timerKey[lbl] = key
							local txt = K8.EggTimer.text(Config, sl.ends, sl.shield, now)
							if txt and lbl.Text ~= txt then
								lbl.Text = txt
							end
						end
					end
				elseif sl and sl.k == "p" then
					local lbl = s.labels[i]
					if lbl then
						local key = lbl:GetAttribute("IconKey")
						local img = lbl.Parent and lbl.Parent:FindFirstChild("Icon")
						if img and img.Image == "" then
							img.Image = Lot7.iconUrl(key) or "" -- l'URL peut arriver après la pose : relue à chaque passage
						end
						local txt = petLabel(s, sl)
						if lbl.Text ~= txt then
							lbl.Text = txt
						end
					end
				end
			end
			-- régénération des pv (rapide dans la base, lente ailleurs après un délai sans coup)
			if s.hp < GC.maxHp then
				local root = getRoot(player)
				local atBase = root ~= nil and s.plot ~= nil and (root.Position - s.plot.spawn.Position).Magnitude < 40
				local newHp = Guard.regen(s.hp, s.sinceHit, dt, atBase, GC)
				if newHp ~= s.hp then
					setHp(s, newHp)
				end
			end
			pushStats(s)
		end)
		if not ok then
			K8.warn("SlowTick", tostring(err))
		end
	end
end

local acc1, acc2, acc3, acc4 = 0, 0, 0, 0
RunService.Heartbeat:Connect(function(dt)
	K8.guardAcc = (K8.guardAcc or 0) + dt -- vague 1 (A2-F3) : gardiens à 30 Hz au plus (au lieu de chaque image) : moins de PivotTo répliqués
	if K8.guardAcc >= 1 / (GC.stepHz or 30) then
		local dg = K8.guardAcc
		K8.guardAcc = 0
		local okG, errG = pcall(guardsStep, dg) -- fiabilité serveur (audit #6) : une erreur des gardiens ne saute plus le reste du Heartbeat
		if not okG then
			K8.warn("Guards", tostring(errG))
		end
	end

	acc4 += dt
	if acc4 >= 0.1 then
		local d4 = acc4
		acc4 = 0
		local okT, errT = pcall(trapsStep, d4)
		if not okT then
			K8.warn("Traps", tostring(errT))
		end
	end
	acc3 += dt
	if acc3 >= Config.CASTLE.step then
		local d3 = acc3
		acc3 = 0
		local okC, errC = pcall(castleStep, d3)
		if not okC then
			K8.warn("Castle", tostring(errC))
		end
	end
	acc2 += dt
	if acc2 >= 0.25 then
		local d2 = acc2
		acc2 = 0
		local okF, errF = pcall(fastTick, d2)
		if not okF then
			K8.warn("FastTick", tostring(errF))
		end
		if Lot7.Hall.L then
			local okH, errH = pcall(Lot7.Hall.step) -- mission vol/gardiens : anti-coincé du salon du Château (4 fois par seconde)
			if not okH then
				K8.warn("Salon", tostring(errH))
			end
		end
	end
	acc1 += dt
	if acc1 >= 1 then
		local d1 = acc1
		acc1 = 0
		local okS, errS = pcall(slowTick, d1)
		if not okS then
			K8.warn("SlowTick", tostring(errS))
		end
	end
end)

---------------------------------------------------------------- Œuf de bienvenue
-- Donné directement dans la base, une fois par profil (champ wg), Config.WELCOME.delay secondes après l'arrivée, tant que hatched < Config.WELCOME.maxHatched.
-- Base pleine : nouvel essai toutes les 1,5 s (8 essais au plus), puis abandon silencieux (welcome = none). Aucun objet du monde, aucune invite.
-- Retour Studio (« je débloque des œufs alors que je n'ai même pas commencé à jouer ») : RIEN n'est donné ni offert tant que le tutoriel (qui suit la visite)
-- est en cours. L'œuf de bienvenue attend la fin ou le passage du tutoriel (vérifié toutes les 2 s, tant que le joueur est là).
function K8.introBusy(s)
	return L15.Onb.active(s.data.onb)
end
local function giveWelcome(player, s)
	while player.Parent and sessions[player] == s and K8.introBusy(s) do
		task.wait(2)
	end
	for _ = 1, 8 do
		if not (player.Parent and sessions[player] == s) then
			return
		end
		if s.data.wg == true or s.data.hatched >= Config.WELCOME.maxHatched then
			s.welcome = "none"
			return
		end
		local i = freeSlot(s)
		if i then
			s.data.wg = true
			s.data.fe = s.data.fe == 0 and 1 or s.data.fe -- œuf « premier pic » en attente (profil neuf seulement : Config.FIRST_EPIC)
			s.data.slots[i] = { k = "e", t = Config.WELCOME.eggTier or 1, ends = os.time() + Config.FIRST_EGG_SECONDS, shield = os.time() + shieldTime(s), og = "g", rv = true } -- 2026-12-14 : œuf RARE
			refreshPad(s, i)
			s.welcome = "offered"
			notify(player, "🎁 Un œuf de bienvenue t'attend dans ta base : il est gratuit, et il est à toi !", "event")
			sync(s)
			return
		end
		task.wait(1.5) -- base pleine : on réessaie
	end
	s.welcome = "none"
end

-- Œuf « premier pic » (2026-12-14, Config.FIRST_EPIC) : un œuf Épique, une seule fois par profil. Champ fe : 0 = jamais (anciens profils), 1 = en attente
-- (posé quand l'œuf de bienvenue est donné : profil NEUF), 2 = traité (posé AVANT le don : jamais deux fois, même en cas d'erreur ; reprise à la session
-- suivante si le joueur part avant). Jamais pendant le tutoriel, au plus tôt à atPlayed secondes de jeu cumulé. Profil déjà avancé (pet Épique ou mieux,
-- ou trop d'éclosions) : rien, champ posé. Rangé par Lot7.L16.storeEgg (base, sinon sac, sinon coffre de débordement : jamais perdu). Tout est décidé ici, côté serveur.
function K8.firstEpic(player, s)
	local FE = Config.FIRST_EPIC
	while player.Parent and sessions[player] == s and s.data.fe == 1 and (K8.introBusy(s) or s.data.played < FE.atPlayed) do
		task.wait(2)
	end
	if not (player.Parent and sessions[player] == s) or s.data.fe ~= 1 then
		return
	end
	local d = s.data
	d.fe = 2
	if Config.dexTopTier(d.dex) >= FE.tier or d.hatched >= FE.maxHatched then
		return
	end
	local where, i = Lot7.L16.storeEgg(s, FE.tier, "g")
	notify(player, "🎁 Cadeau : un œuf " .. Config.TIERS[FE.tier].name .. " ! " .. Lot7.L16.whereText(where, i) .. ".", "event")
	sync(s)
end

---------------------------------------------------------------- Défi des espèces du jour (2026-12-16, Grand Index)
-- Règles pures : Shared/DailyDex. Le serveur décide de tout : jour UTC du serveur, rareté et espèces cibles, comptage à l'éclosion (hatch), récompense
-- versée d'office à la réussite (aucune action client, donc aucun remote à valider). Une seule notification par événement : « nouveau défi » (seulement
-- en cours de session, jamais à l'arrivée où d'autres messages s'affichent déjà) et « défi réussi ». Fonctions rangées dans K8 (limite de 200 locales).
K8.DailyDex = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("DailyDex"))
function K8.ddTick(s)
	local d = s.data
	if not K8.DailyDex.eligible(Config, d.played, K8.introBusy(s)) then
		return
	end
	local nst, changed = K8.DailyDex.ensure(Config, d.dd, os.time() // 86400, Config.dexTopTier(d.dex), income(s), d.dex)
	if not changed then
		return
	end
	d.dd = nst
	if os.clock() - (s.joinClock or os.clock()) > 60 then
		local tn = Config.TIERS[nst.t] and Config.TIERS[nst.t].name or ""
		notify(s.player, "Nouveau défi du jour : fais éclore une des 3 espèces " .. tn .. " (Missions).", "event")
	end
	sync(s)
end
function K8.ddHatch(s, petIdx)
	local d = s.data
	local r = K8.DailyDex.onHatch(Config, d.dd, os.time() // 86400, petIdx)
	if r ~= "done" then
		return
	end
	local rw = K8.DailyDex.reward(Config, d.dd, income(s))
	d.coins += rw.coins
	local tn = Config.TIERS[rw.egg] and Config.TIERS[rw.egg].name or ""
	local where = L15.storeEggs and L15.storeEggs(s, { rw.egg }, "g") or nil
	local eggText
	if where then
		eggText = " et un œuf " .. tn .. ((where[1] == "bag") and " (sac d'œufs)" or "")
	else
		eggText = giveEgg(s, rw.egg, "g") and (" et un œuf " .. tn) or " (base pleine : œuf converti en pièces)"
	end
	tele.retention(s.player, "daily_dex_done", d.dd.t, d.dd.how == "species" and "_species" or "_guarantee")
	notify(s.player, "Défi du jour réussi : +" .. Config.fmt(rw.coins) .. " pièces" .. eggText .. ". Nouveau défi demain.", "claim")
end

---------------------------------------------------------------- Actions du client
local actions = {}

-- Retour au hub : la progression est sauvegardée d'abord ; si la téléportation échoue, le joueur reste en jeu avec un message clair.
-- Éclosion 3D : le client a vu la scène complète (jusqu'à la carte, sans « Passer ») de l'envoi hid. Validé par HatchFloor.consume : envoi réel en attente,
-- rareté = plancher actuel, délai au moins égal à la scène la plus courte (version éclair) ; un hid inventé, rejoué ou trop rapide ne change rien.
function actions.hatchSeen(s, hid)
	local HF = Lot7.HatchFloor
	local ok, nf = HF.consume(s.hatchPend, hid, s.data.hf, os.clock(), function(r)
		return Lot7.Hatch3DPlan.plan(r, { mode = "burst" }).t.card
	end)
	if ok then
		s.data.hf = nf
		sync(s)
	end
end

function actions.toHub(s)
	local now = os.clock()
	if s.leaving or now - (s.toHubAt or -100) < 15 then
		return
	end
	if Config.Game.roleFor(game.PlaceId) ~= "game" then
		return notify(s.player, "Le hub n'est pas disponible depuis ce lieu.")
	end
	s.toHubAt = now
	if not s.noSave then
		Data.save(s.player, s.data)
	end
	local res = Party.returnToHub(Config, {
		teleport = function(players, placeId, _, data)
			local opts = Instance.new("TeleportOptions")
			opts:SetTeleportData(data)
			TeleportService:TeleportAsync(placeId, players, opts)
		end,
		log = warn,
	}, s.player, serverPartyId)
	if res.ok then
		notify(s.player, "🏠 Retour au hub…")
	else
		notify(s.player, "⚠️ " .. res.message)
	end
end

-- Retour Studio (refonte v3) : les voyages rapides sont retirés ; reste ce bouton « Retour à ma base » du menu Plus. Le serveur valide TOUT
-- (joueur vivant, base attribuée, hors château / salon / combat / duel, non étourdi, délai Config.HOME_RETURN.cooldown, AUCUN œuf porté :
-- on ne téléporte jamais un œuf) ; la destination est le spawn de SA base, jamais une valeur du client (l'argument est ignoré).
function actions.toBase(s)
	local H = Config.HOME_RETURN
	local root = getRoot(s.player)
	if not root or not alive(s.player) or not s.plot or s.leaving then
		return
	end
	if s.castle or s.hall then
		return notify(s.player, "🏰 Pas de retour à la base depuis le Château : sors d'abord.", "refuse")
	end
	if s.stun > 0 or s.sinceHit < H.combatLock or s.battle then
		return notify(s.player, "⚔️ Pas de retour à la base en plein combat.", "refuse")
	end
	if H.blockWhileCarrying and #s.carry > 0 then
		return notify(s.player, "🥚 Tu portes un œuf : rapporte-le à pied !", "refuse")
	end
	local now = os.clock()
	if now - (s.homeAt or -999) < H.cooldown then
		return notify(s.player, "🏠 Retour à la base possible dans " .. math.ceil(H.cooldown - (now - (s.homeAt or -999))) .. " s.", "refuse")
	end
	s.homeAt = now
	s.noCheckUntil = now + 2
	s.lastPos = nil -- téléportation voulue : le contrôle de déplacement repart de la base
	root.CFrame = s.plot.spawn.CFrame + Vector3.new(0, 4, 0)
	root.AssemblyLinearVelocity = Vector3.zero
	s.lastActive = now
	notify(s.player, "🏠 Retour à ta base.", "portal")
end

-- Porte de base : ferme la base pendant Config.lockSeconds(niveau) secondes (aucun vol d'emplacement), puis recharge Config.DOOR.cooldown secondes.
function actions.lockDoor(s)
	local now = os.clock()
	if (s.lockUntil or 0) > now then
		return notify(s.player, "🔒 Ta porte est déjà fermée : encore " .. math.ceil(s.lockUntil - now) .. " s.") -- vague 1 : plus de refus silencieux
	end
	-- (protection débutant : la porte reste utilisable ; le client masque seulement le bouton)
	if (s.lockReadyAt or 0) > now then
		notify(s.player, "🔒 La porte se recharge : encore " .. math.ceil(s.lockReadyAt - now) .. " s.")
		return
	end
	local dur = Config.lockSeconds(s.baseLevel or 1)
	s.lockUntil = now + dur
	s.lockReadyAt = s.lockUntil + Config.DOOR.cooldown
	local okT, server = pcall(function()
		return workspace:GetServerTimeNow()
	end)
	if not okT or type(server) ~= "number" then
		server = os.time()
	end
	s.player:SetAttribute("DoorUntil", server + dur)
	s.player:SetAttribute("DoorReady", server + dur + Config.DOOR.cooldown)
	setDoorBarrier(s, true)
	notify(s.player, "🔒 Porte fermée pendant " .. dur .. " s : aucun vol possible, ni à pied ni par corbeau. Recharge ensuite " .. Config.DOOR.cooldown .. " s.") -- vague 1 (A2-E1) : le Corbeau est aussi bloqué
end

-- Fin anticipée de la protection débutant (« Je suis prêt pour le PvP »).
function actions.newbieOff(s)
	if isNewbie(s) then
		s.data.newbieOff = true
		refreshNewbie(s)
		sync(s)
	end
end

-- Lot 17 : onboarding. Le serveur décide de tout (Onboarding.lua) : le client ne fournit AUCUN fait ; « Passer l'étape » (onbNext) et « Arrêter » (onbSkip) ne font qu'avancer ou terminer.
function L15.onb(s, kind, arg, facts)
	local d = s.data
	if not L15.Onb.active(d.onb) then
		return
	end
	local advanced, info = L15.Onb.event(d.onb, kind, arg, os.time(), facts)
	if advanced then
		if info == "done" then
			notify(s.player, "🎉 Tutoriel terminé : à toi de jouer !", "buy")
			tele.event(s.player, "onboarding", "tut_done")
			tele.retention(s.player, "tutorial_end", d.played, "_done") -- 2026-12-16 : entonnoir Retention, étape 1
		else
			tele.event(s.player, "onboarding", "tut_step" .. tostring(d.onb.step)) -- étape atteinte (2 à 5) ; noms fermés dans Telemetry.ONBOARDING
		end
		RState:FireClient(s.player, snapshot(s))
	end
end

function L15.onbTick(s, dt)
	if not L15.Onb.active(s.data.onb) then
		return
	end
	s.onbT = (s.onbT or 0) + dt
	if s.onbT < 1 then
		return
	end
	s.onbT = 0
	local root = getRoot(s.player)
	L15.onb(s, "tick", { near = root ~= nil and s.plot ~= nil and alive(s.player) and inPlot(s, root), hatched = s.data.hatched, level = s.baseLevel or 1, stolen = s.data.stolen })
end

function actions.onbSkip(s)
	if L15.Onb.skip(s.data.onb) then
		tele.event(s.player, "onboarding", "tut_skip")
		tele.retention(s.player, "tutorial_end", s.data.played, "_skip") -- 2026-12-16 : fin du tutoriel par « Arrêter »
		RState:FireClient(s.player, snapshot(s))
	end
end

-- Refonte du début de jeu : « Passer › » saute l'étape EN COURS seulement (aucune récompense), une demande par seconde au plus (un double appui ne saute pas deux étapes).
function actions.onbNext(s)
	local t = os.clock()
	if s.onbNextAt and t - s.onbNextAt < 1 then
		return
	end
	s.onbNextAt = t
	local advanced, info = L15.Onb.next(s.data.onb, os.time())
	if advanced then
		tele.event(s.player, "onboarding", info == "done" and "tut_done" or "tut_next")
		if info == "done" then
			tele.retention(s.player, "tutorial_end", s.data.played, "_done") -- 2026-12-16 : entonnoir Retention, étape 1
			notify(s.player, "🎉 Tutoriel terminé : à toi de jouer !", "buy")
		end
		RState:FireClient(s.player, snapshot(s))
	end
end

-- Nettoyage 2026-12-16 : l'action « onbSeen » (accusé d'écran) est retirée : aucun client ne l'envoyait et Onboarding.SEEN est vide (aucune étape
-- n'attend d'accusé). Une action inconnue est ignorée par le routeur ; l'événement pur « seen » d'Onboarding reste disponible s'il faut la rebrancher.

-- Tutoriel unifié : « Rejouer le tutoriel » (bouton du menu Plus). Seulement si la séquence est terminée ou passée ; une demande toutes les 5 s au plus.
function actions.onbReplay(s)
	local t = os.clock()
	if s.onbReplayAt and t - s.onbReplayAt < 5 then
		return
	end
	s.onbReplayAt = t
	if L15.Onb.replay(s.data.onb) then
		L15.Onb.resume(s.data.onb, os.time())
		tele.event(s.player, "onboarding", "tut_replay")
		notify(s.player, "🎓 Tutoriel relancé : suis la carte d'objectif en haut de l'écran.")
		RState:FireClient(s.player, snapshot(s))
	end
end

function actions.sync(s)
	sync(s)
end

function actions.buyEgg(s, tier)
	if type(tier) ~= "number" or tier % 1 ~= 0 or tier < 1 or tier > #Config.TIERS then
		return
	end
	if not Config.tierLive(tier) then -- lot 9 : rareté sans espèce publiée (Peu commun tant que le lot 11 n'est pas livré)
		return notify(s.player, "🥚 Les œufs " .. Config.TIERS[tier].name .. " arrivent bientôt !", "refuse")
	end
	if tier > Config.SHOP_MAX_TIER or (Config.EGG_PRICE[tier] or 0) <= 0 then -- un prix nul = jamais vendu en pièces (Exclusif)
		return notify(s.player, "🥚 Les œufs " .. Config.TIERS[tier].name .. " ne se vendent pas en pièces.", "refuse")
	end
	local d = s.data
	local price = Config.EGG_PRICE[tier]
	if d.coins < price then
		return notify(s.player, "Pas assez de pièces !", "refuse")
	end
	local i = freeSlot(s)
	if not i then
		return notify(s.player, Lot7.FULL_MSG, "refuse")
	end
	d.coins -= price
	tele.economy(s.player, price, d.coins, "egg_r" .. tier) -- lot 9 : pièces dépensées en œufs
	d.slots[i] = { k = "e", t = tier, ends = os.time() + hatchTime(s, tier), shield = os.time() + shieldTime(s), og = "c" } -- vitrine : boutique en pièces
	refreshPad(s, i)
	notify(s.player, "", "buy")
	sync(s)
end

function Lot7.carouselBuy(s, tier)
	actions.buyEgg(s, tier) -- mission Monde : même validation serveur que la boutique (pièces, base pleine, rareté publiée, prix > 0)
end

function actions.buyUp(s, key)
	local u = type(key) == "string" and Config.upgrade(key)
	if not u then
		return
	end
	local d = s.data
	local l = d.up[key]
	if l >= u.max then
		return
	end
	local cost = u.cost(l)
	if d.coins < cost then
		return notify(s.player, "Pas assez de pièces !", "refuse")
	end
	d.coins -= cost
	notify(s.player, "", "buy")
	d.up[key] = l + 1
	if key == "slots" then
		refreshAllPads(s)
	elseif key == "crest" then
		updateSign(s) -- Blason du Nid : prestige affiché sur le panneau, aucun effet de jeu
	end
	sync(s)
end

function actions.sell(s, i)
	if not validSlot(i) then
		return
	end
	local sl = s.data.slots[i]
	if not sl or sl.k ~= "p" then
		return
	end
	local gain = Config.sellValue(sl.p, sl.s, sl.m)
	s.data.coins += gain
	s.data.slots[i] = false
	Lot7.dropSlot(s, i) -- vague 1 : un pet vendu ne suit plus le joueur et quitte l'équipe de combat
	qp(s, "sell", 1)
	refreshPad(s, i)
	rebuildFollowers(s)
	notify(s.player, "🪙 +" .. Config.fmt(gain) .. " : " .. Config.petName(sl.p, sl.s, sl.m) .. " vendu, emplacement " .. i .. " libéré.", "buy") -- vague 1 : vente confirmée
	if Lot7.Act then
		Lot7.Act.giveMap(s, "sell") -- carte au trésor : une vente peut en remettre une (au plus 1 active, 1 par heure, plafond du jour : Activities)
	end
	sync(s)
end

-- Revend un œuf d'un emplacement (25 % du prix). Validé côté serveur : emplacement existant, contient un œuf.
function actions.sellEgg(s, i)
	if not validSlot(i) then
		return
	end
	local sl = s.data.slots[i]
	if not sl or sl.k ~= "e" then
		return
	end
	local gain = Lot7.Heist.sellValue(Config, sl.t, income(s), sl.nst == true) -- mission vol/gardiens (audit C, V7) : œuf pris dans un nid = min(25 % du prix, 3 min de revenu)
	s.data.coins += gain
	s.data.slots[i] = false
	refreshPad(s, i)
	qp(s, "sell", 1)
	notify(s.player, "🪙 +" .. Config.fmt(gain) .. " : œuf " .. Config.TIERS[sl.t].name .. " vendu, emplacement " .. i .. " libéré.", "buy") -- vague 1 : vente confirmée
	if Lot7.Act then
		Lot7.Act.giveMap(s, "sell")
	end
	sync(s)
end

-- Revend les doublons de pets (garde le meilleur de chaque espèce). Les pets revendus quittent la liste de ceux qui suivent le joueur.
function actions.sellDupes(s)
	local d = s.data
	local list, total = Config.dupesToSell(d.slots, cap(s))
	if #list == 0 then
		return notify(s.player, "Aucun doublon à revendre.")
	end
	for _, i in ipairs(list) do
		d.slots[i] = false
		Lot7.dropSlot(s, i) -- vague 1 : quitte aussi l'équipe de combat
		refreshPad(s, i)
		for n = #d.equip, 1, -1 do
			if d.equip[n] == i then
				table.remove(d.equip, n)
			end
		end
		qp(s, "sell", 1)
	end
	d.coins += total
	rebuildFollowers(s)
	notify(s.player, "⭐ " .. #list .. " doublon(s) échangé(s) : +" .. Config.fmt(total) .. " 🪙", "claim")
	sync(s)
end

-- IDÉE 2 : évolution d'un pet en forme 2 (règles : Shared/Evolution). Le client n'envoie que l'emplacement (et le prix maximal vu) ; doublons, coût et
-- interdits sont calculés ici. Sauvegarde PUIS octroi : la copie « après » est sauvegardée, le profil vivant n'est modifié qu'en cas de succès.
function Lot7.evoCtx(s, maxCost)
	return { capacity = cap(s), income = income(s), maxCost = maxCost, busy = (s.battle or s.castle or s.pvpPending or s.evoBusy or s.leaving) and true or nil }
end
function actions.evoPreview(s, i)
	if Config.EVOLUTION.enabled ~= true then
		return
	end
	Lot7.REvo:FireClient(s.player, { k = "preview", view = Lot7.Evolution.view(Config, s.data, i, Lot7.evoCtx(s)) })
end
function actions.evolve(s, arg)
	local E = Lot7.Evolution
	if type(arg) ~= "table" or (arg.maxCost ~= nil and type(arg.maxCost) ~= "number") then
		return
	end
	local plan, code = E.plan(Config, s.data, arg.i, Lot7.evoCtx(s, arg.maxCost))
	if not plan then
		notify(s.player, "✨ " .. (E.REFUSE[code] or E.REFUSE.slot), "refuse")
		Lot7.REvo:FireClient(s.player, { k = "preview", view = E.view(Config, s.data, arg.i, Lot7.evoCtx(s)) })
		return
	end
	local d, player = s.data, s.player
	s.evoBusy = true
	local okRun, errRun = pcall(function()
		if not s.noSave and not Data.save(player, E.stage(d, plan), s.leaving == true) then
			notify(player, "✨ " .. E.REFUSE.save, "refuse")
			return
		end
		if s.data ~= d or not E.apply(d, plan) then -- impossible tant que les actions sont gelées : la sauvegarde « après » est alors réécrite avec l'état vivant
			if not s.noSave then
				Data.save(player, s.data, s.leaving == true)
			end
			notify(player, "✨ " .. E.REFUSE.changed, "refuse")
			return
		end
		E.dropIndices(d.equip, plan.sac)
		for _, j in ipairs(plan.sac) do
			refreshPad(s, j)
		end
		refreshPad(s, plan.i, true)
		rebuildFollowers(s)
		local def = Config.PETS[plan.p]
		notify(player, "✨ " .. def.name .. " évolue en forme 2 ! Revenu +" .. math.floor((Config.EVOLUTION.incomeMul - 1) * 100 + 0.5) .. " %, force +" .. math.floor((Config.EVOLUTION.powerMul - 1) * 100 + 0.5) .. " %.", "claim", Lot7.IconKeys.species(Config.BESTIARY, plan.p))
		Lot7.REvo:FireClient(player, { k = "done", i = plan.i, p = plan.p, n = d.evo[tostring(plan.p)] })
	end)
	s.evoBusy = nil
	if not okRun then
		K8.warn("Evolution", tostring(errRun))
	end
	if sessions[player] == s then
		sync(s)
	end
end

-- Dialogue de la Mère Poule (lot 6) : boutons « J'y vais ! », « Explique encore », « 💡 Un coup de bec », « 🔁 Réécouter » (intentions seulement).
function actions.henGo(s)
	return Hen and Hen.go(s)
end
function actions.henExplain(s)
	return Hen and Hen.explain(s)
end
function actions.henHint(s)
	return Hen and Hen.hint(s)
end
function actions.henReplay(s)
	return Hen and Hen.replay(s)
end

function actions.rebirth(s)
	local d = s.data
	if d.coins < Config.rebirthCost(d.rb) then
		return notify(s.player, "Pas assez de pièces pour renaître.", "refuse")
	end
	-- Correctif : remise à zéro par LISTE BLANCHE (le profil n'est plus reconstruit). Repartent de zéro : pièces, améliorations, emplacements de la base (pets
	-- et œufs posés ; l'œuf de départ gratuit revient), suiveurs, gains hors ligne non récupérés, horodatage des revenus. TOUT le reste survit : achats uniques
	-- (once, starter), passe de combat (season), calendrier et séries (cal, calStreak, calLast, grace, streak), quêtes (jour, semaine, bonus), plumes d'événement,
	-- sac d'œufs et coffre de débordement, PNJ, réglages, combat / ligues / duels (battle), jetons, parchemins, plumes, titres, cosmétiques, pose, boosts
	-- payés ou gagnés, XP de dresseur, tickets d'arène, temps de jeu (protection débutant), reçus, succès, index, journal de vol, Corbeau.
	-- Lot 17 : onb (onboarding), showcase (vitrine : bonus daté et recharge d'une semaine) et evo (compteur d'évolutions par espèce) ne sont PAS dans la liste :
	-- ils survivent. Les formes 2 (slot.f) partent avec les pets posés (slots), comme l'XP des pets.
	local fresh = Data.default()
	dropCarry(s)
	local crest = d.up.crest -- Blason du Nid (prestige acheté, sans effet de jeu) : survit à la renaissance
	for _, k in ipairs({ "coins", "up", "slots", "equip", "pendingAway", "last" }) do
		d[k] = fresh[k]
	end
	d.up.crest = crest
	d.rb = d.rb + 1
	refreshAllPads(s)
	rebuildFollowers(s)
	storyRefresh(s)
	sync(s)
	notify(s.player, string.format("🌅 Renaissance ! Revenus x%.1f", 1 + 0.5 * d.rb), "claim")
end

function actions.equip(s, i)
	if not validSlot(i) then
		return
	end
	local d = s.data
	local sl = d.slots[i]
	if not sl or sl.k ~= "p" then
		return
	end
	local at
	for n, v in ipairs(d.equip) do
		if v == i then
			at = n
		end
	end
	if at then
		table.remove(d.equip, at)
	else
		if #d.equip >= Lot7.L16.followerMax(s) then
			return notify(s.player, "Maximum " .. Lot7.L16.followerMax(s) .. " pets qui te suivent.")
		end
		d.equip[#d.equip + 1] = i
	end
	rebuildFollowers(s)
	sync(s)
end

function actions.claimQuest(s, i)
	local q = type(i) == "number" and s.data.quests[i]
	if not q or q.claimed or q.prog < q.goal then
		return
	end
	q.claimed = true
	Lot7.Calendar.addQuest(Config, s.data.cal) -- lot 9b : une mission réclamée compte pour le rattrapage « 3 missions » du calendrier
	L15.plume(s, "quest") -- lot 15 : plumes d'événement (plafond du jour)
	tele.log(s.player, "daily_quest_completed")
	Lot7.L16.addXp(s, "daily") -- lot 16 : XP du passe de combat (quête du jour réclamée)
	s.data.coins += q.rew
	local extra = ""
	if (q.re or 0) > 0 and Config.TIERS[q.re] then
		extra = extra .. (giveEgg(s, q.re, "g") and (" + œuf " .. Config.TIERS[q.re].name) or " (base pleine : œuf converti en pièces)")
	end
	if (q.rb or 0) > 0 then
		s.data.luckUntil = math.max(os.time(), s.data.luckUntil) + q.rb
		extra = extra .. " + boost de chance"
	end
	notify(s.player, "🎯 Mission accomplie : +" .. Config.fmt(q.rew) .. " 🪙" .. extra, "claim")
	if Lot7.Act then
		Lot7.Act.giveMap(s, "quest") -- carte au trésor (au plus 1 active, 1 par heure, plafond du jour : Activities)
	end
	sync(s)
end

function actions.claimStory(s)
	local st = s.data.story
	local c = chapter(s)
	if not c or st.prog < c.goal then
		return
	end
	local rankBefore = Config.rankFor(st.ch).name
	local reward = Config.storyReward(c, income(s))
	s.data.coins += reward
	st.ch += 1
	st.prog = 0
	updateSign(s)
	notify(s.player, "📜 « " .. c.title .. " » accompli : +" .. Config.fmt(reward) .. " 🪙", "claim")
	local nextChapter = chapter(s)
	if nextChapter then
		notify(s.player, "📖 Chapitre " .. (st.ch + 1) .. " : " .. nextChapter.title .. " (Missions > Histoire)")
	else
		notify(s.player, "👑 Histoire terminée : tu es Roi des Couvées !", "event")
	end
	for _, z in ipairs(Config.ZONES) do
		if z.chapter > 0 and z.chapter == st.ch then
			notify(s.player, "🔓 " .. z.name .. " est ouvert ! Ses œufs sont plus rares.", "event")
		end
	end
	local rank = Config.rankFor(st.ch)
	if rank.name ~= rankBefore then
		notify(s.player, "🎖 Nouveau rang : " .. rank.emoji .. " " .. rank.name .. " !", "event")
	end
	storyRefresh(s) -- le chapitre suivant peut être déjà accompli (espèces déjà découvertes...)
	sync(s)
end

-- Mémorise qu'une cinématique a été vue (ou passée) : elle ne se rejouera pas à la prochaine connexion.
function actions.cineSeen(s, id)
	if type(id) ~= "string" then
		return
	end
	for _, known in ipairs(Config.CINE_IDS) do
		if known == id then
			if not s.data.cine[id] then
				s.data.cine[id] = true
				sync(s)
			end
			return
		end
	end
	if id == "fightTuto" and not s.data.cine[id] then -- retour Studio : mini-tutoriel du premier combat vu ou passé (Onboarding.FIGHT_TUTO_ID)
		s.data.cine[id] = true
		sync(s)
		return
	end
	if Lot7.ZoneIntro.isId(id) and not s.data.cine[id] then -- mission vol/gardiens : cinématique de première entrée dans une zone (liste blanche ZoneIntro.IDS)
		s.data.cine[id] = true
		sync(s)
	end
end

function actions.claimAch(s, id)
	local a = type(id) == "string" and Config.achievement(id)
	if not a then
		return
	end
	local d = s.data
	local tier = d.ach[a.id] or 0
	if tier >= #a.goals then
		return
	end
	local value = statValues(s)[a.stat]
	if not value or value < a.goals[tier + 1] then
		return
	end
	local reward = Config.achReward(tier + 1, income(s))
	d.ach[a.id] = tier + 1
	d.coins += reward
	notify(s.player, "🏅 Succès « " .. a.name .. " » (palier " .. (tier + 1) .. ") : +" .. Config.fmt(reward) .. " 🪙", "claim")
	sync(s)
end

local topCache = {}
function actions.top(s)
	RTop:FireClient(s.player, topCache)
end

function actions.claimAway(s)
	local gain = math.floor(s.data.pendingAway)
	if gain < 1 then
		return
	end
	s.data.pendingAway = 0
	s.data.coins += gain
	notify(s.player, "💰 Gains récupérés : +" .. Config.fmt(gain) .. " 🪙", "claim")
	RState:FireClient(s.player, snapshot(s))
end

-- Lot 15 : série de 7 jours (remplace l'ancien bonus quotidien). arg = nil (suite normale ou jour de grâce automatique), { how = "quest" } (sauvetage gratuit :
-- 3 missions du jour terminées) ou { how = "reset" } (repartir du jour 1). Le sauvetage payant (« product ») n'est JAMAIS accepté du client : seul le reçu
-- StreakRestore le déclenche (ProcessReceipt).
function actions.daily(s, arg)
	local how = type(arg) == "table" and arg.how or nil
	if how ~= "quest" and how ~= "reset" then
		how = nil
	end
	L15.streakClaim(s, how)
end

---------------------------------------------------------------- Lot 9b : calendrier des œufs sur 30 jours
-- Le serveur possède tout : jour UTC (os.time() // 86400), éligibilité, ressources de rattrapage, tirage du jour 30, œuf placé. Le client n'envoie que { day, how }.
-- Une réclamation : verrou s.calBusy (aucune seconde réclamation pendant la sauvegarde), validation (Calendar.check), jour MARQUÉ dans le profil, sauvegarde réussie,
-- ENFIN octroi. Sauvegarde échouée = jour démarqué, rien n'est donné. Mort du serveur entre la sauvegarde et l'octroi : récompense perdue (jamais doublée), limite documentée.
do
	local Calendar, CalSys, CAL = Lot7.Calendar, Lot7.Cal, Config.CALENDAR
	local function age(player)
		local ok, a = pcall(function()
			return player.AccountAge
		end)
		return (ok and type(a) == "number" and a == a) and a or 0
	end
	local function eligible(s)
		return Calendar.eligible(Config, age(s.player), s.data.played)
	end
	local function today()
		return os.time() // 86400
	end
	local refusal = {
		ineligible = "📅 Le calendrier n'est pas encore débloqué pour toi.", day = "📅 Jour invalide.", notStarted = "📅 Le calendrier n'a pas encore commencé.",
		future = "📅 Ce jour n'est pas encore arrivé : reviens à la date prévue !", claimed = "📅 Récompense déjà réclamée.", monthCap = "📅 Les 30 récompenses du cycle sont déjà réclamées.",
		dayCap = "📅 Reviens demain : une seule réclamation de rattrapage par jour.", how = "📅 Choisis comment rattraper ce jour.",
		noResource = "📅 Il te manque de quoi rattraper ce jour (jour de grâce, 3 missions ou un rattrapage).",
	}
	-- Vue du calendrier pour le client : normalise le cycle (renouvelé après 30 jours) ; ne démarre jamais un cycle (voir CalSys.tick).
	function CalSys.snapshot(s)
		local d = s.data
		Calendar.normalize(Config, d.cal, today())
		local ok, why = eligible(s)
		local v = Calendar.view(Config, d.cal, today(), ok, why)
		v.scrolls, v.plumes, v.ftokens = d.scrolls, d.plumes, d.fightTokens
		v.cosm, v.titles = d.cosm, { cal10 = d.titles.cal10 == true, cal25 = d.titles.cal25 == true, cal30 = d.titles.cal30 == true }
		v.playLeft = math.max(0, math.ceil(CAL.minPlayMinutes - d.played / 60))
		v.last = d.calLast
		return v
	end
	-- Une fois par seconde et par joueur (slowTick) : démarre le cycle d'un joueur devenu éligible, renouvelle un cycle fini, prévient d'une récompense disponible.
	function CalSys.tick(s)
		local d = s.data
		local day = today()
		local changed = false
		if d.cal.start == 0 then
			if eligible(s) and not K8.introBusy(s) and Calendar.begin(Config, d.cal, day) then -- retour Studio : rien de débloqué pendant le tutoriel
				changed = true
				notify(s.player, "📅 Calendrier des œufs débloqué ! Ouvre Bonus > Calendrier : un œuf Légendaire t'attend au jour 3.", "claim")
			end
		elseif Calendar.normalize(Config, d.cal, day) then
			changed = true
			notify(s.player, "📅 Nouveau cycle de 30 jours : la récompense du jour 1 t'attend.", "claim")
		end
		if changed or s.calSeenDay ~= day then
			s.calSeenDay = day
			sync(s)
		end
	end
	local function applyReward(s, plan, og) -- og : origine des œufs (vitrine) : "r" pour un rattrapage payant, "g" sinon
		local d = s.data
		local bits = {}
		if plan.coins > 0 then
			d.coins += plan.coins
			bits[#bits + 1] = "🪙 " .. Config.fmt(plan.coins)
		end
		if plan.egg then
			-- lot 15 : base puis sac d'œufs (place vérifiée avant la sauvegarde). Si le joueur a tout rempli PENDANT la sauvegarde, repli de giveEgg (pièces) :
			-- la récompense n'est jamais perdue ni doublée.
			local where = L15.storeEggs(s, { plan.egg }, og)
			if not where then
				giveEgg(s, plan.egg, og)
			end
			bits[#bits + 1] = "🥚 Œuf " .. Config.TIERS[plan.egg].name .. ((where and where[1] == "bag") and " (rangé dans ton sac d'œufs)" or (where and "" or " (base et sac pleins : converti en pièces)"))
		end
		if plan.scrolls > 0 then
			d.scrolls = math.min(CAL.caps.scrolls, d.scrolls + plan.scrolls)
			bits[#bits + 1] = "📜 +" .. plan.scrolls
		end
		if plan.plumes > 0 then
			d.plumes = math.min(CAL.caps.plumes, d.plumes + plan.plumes)
			bits[#bits + 1] = "🪶 +" .. plan.plumes
		end
		if plan.tokens > 0 then
			d.fightTokens = math.min(CAL.caps.tokens, d.fightTokens + plan.tokens)
			bits[#bits + 1] = "⚔️ +" .. plan.tokens
		end
		if plan.cosm and CAL.cosmetics[plan.cosm] then
			d.cosm[plan.cosm] = true
			bits[#bits + 1] = CAL.cosmetics[plan.cosm].emoji .. " " .. CAL.cosmetics[plan.cosm].name
		end
		if plan.title and CAL.titles[plan.title] then
			d.titles[plan.title] = true
			bits[#bits + 1] = "🏷 " .. CAL.titles[plan.title].name
		end
		return table.concat(bits, " · ")
	end
	function CalSys.claim(s, day, how)
		local d = s.data
		local cal = d.cal
		if s.leaving or s.calBusy ~= true then
			return
		end
		if how ~= "grace" and how ~= "quest" and how ~= "paid" then
			how = "today"
		end
		-- un rattrapage PAYANT d'un jour au tirage aléatoire (jour 30) : seulement si PolicyService a confirmé « non restreint » (rien n'est débité ici : le jeton est déjà acheté)
		-- lot 18 : plus AUCUN hasard payant : ce jour se rattrape gratuitement (jour de grâce, 3 missions), pour TOUS les comptes
		if how == "paid" and type(day) == "number" and Calendar.isRandom(Config, day) then
			notify(s.player, "📅 Ce jour contient un tirage gratuit : il se rattrape avec le jour de grâce ou 3 missions, jamais avec un achat (ton rattrapage acheté reste disponible).")
			return
		end
		if s.leaving or sessions[s.player] ~= s then
			return
		end
		local now = today()
		local okE, why = eligible(s)
		if okE and cal.start == 0 then
			Calendar.begin(Config, cal, now)
		end
		Calendar.normalize(Config, cal, now)
		local ok, code = Calendar.check(Config, cal, now, day, how, okE)
		if not ok then
			if code == "ineligible" then
				notify(s.player, why == "age" and ("📅 Il faut un compte Roblox d'au moins " .. CAL.minAccountAgeDays .. " jour pour le calendrier.") or ("📅 Encore " .. math.max(1, math.ceil(CAL.minPlayMinutes - d.played / 60)) .. " min de jeu avant de débloquer le calendrier."))
			else
				notify(s.player, refusal[code] or refusal.day)
			end
			sync(s)
			return
		end
		local plan = Calendar.plan(Config, day, rng:NextNumber(), income(s))
		if plan.egg and not L15.Rewards.canStore(Lot7.L16.bagCfg(s), d.slots, cap(s), d.eggBag, 1) then -- lot 15 : base OU sac d'œufs
			notify(s.player, "📅 Ta base et ton sac d'œufs sont pleins : libère une place, un œuf t'attend (rien n'est perdu).")
			return
		end
		-- 1. jour marqué dans le profil (état d'avant gardé pour l'annuler), 2. sauvegarde, 3. octroi
		local before = { days = cal.days, grace = cal.grace, catch = cal.catch, qc = cal.qc, dayD = cal.dayD, dayN = cal.dayN, streak = d.calStreak, last = d.calLast }
		local streak = Calendar.apply(Config, cal, now, day, how)
		d.calStreak, d.calLast = streak, now
		if not s.noSave and not Data.save(s.player, d, false) then
			cal.days, cal.grace, cal.catch, cal.qc, cal.dayD, cal.dayN = before.days, before.grace, before.catch, before.qc, before.dayD, before.dayN
			d.calStreak, d.calLast = before.streak, before.last
			notify(s.player, "📅 Sauvegarde impossible pour l'instant : réessaie dans un moment (rien n'a été perdu).")
			sync(s)
			return
		end
		local text = applyReward(s, plan, how == "paid" and "r" or "g") -- vitrine : un jour rattrapé avec un jeton PAYANT (CalendarCatchup) ne compte jamais
		notify(s.player, "📅 Jour " .. day .. (how == "today" and "" or " rattrapé") .. " : " .. text, (function()
			for _, m in ipairs(CAL.milestones) do
				if m == day then
					return "calendar_milestone"
				end
			end
			return "calendar_claim"
		end)()) -- lot 10 : sons approuvés
		tele.log(s.player, "calendar_claim_day", day, how == "today" and "_today" or nil)
		if how ~= "today" then
			tele.log(s.player, "calendar_catchup", day, "_" .. how)
		end
		tele.log(s.player, "calendar_streak", streak)
		if Calendar.claimedCount(cal) >= CAL.days then
			tele.log(s.player, "calendar_cycle_complete", cal.cycle)
		end
		sync(s)
		if not s.noSave then -- l'octroi est sauvegardé tout de suite (au mieux) : la sauvegarde automatique le reprendrait sinon dans la minute
			task.spawn(function()
				Data.save(s.player, d, s.leaving == true)
			end)
		end
	end
end

function actions.calClaim(s, arg)
	if type(arg) ~= "table" or s.calBusy then
		return
	end
	s.calBusy = true
	local ok, err = pcall(Lot7.Cal.claim, s, arg.day, arg.how)
	s.calBusy = nil
	if not ok then
		K8.warn("Calendrier", tostring(err))
	end
end

-- >>> TRADE (lot 21) : échanges entre joueurs. Toute la logique est dans ServerScriptService/TradeSys (serveur) et Shared/Trade (règles pures) ; ici : branchement seulement.
Lot7.Trade = require(script.Parent:WaitForChild("TradeSys")).new({
	Config = Config, Trade = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Trade")), sessions = sessions, remote = newRemote("Trade"), notify = notify, cap = cap,
	refreshPad = refreshPad, sync = sync, getRoot = getRoot, alive = alive, Players = Players, PolicyService = game:GetService("PolicyService"), DataStoreService = game:GetService("DataStoreService"),
	save = function(ss)
		return ss.noSave == true or Data.save(ss.player, ss.data, ss.leaving == true)
	end,
	ravenTargets = function(ss) -- audit 2 (B3) : emplacements de ss visés par un corbeau en vol (bloc Lot 7 plus bas) ; nil si aucun
		return Lot7.ravenSlots and Lot7.ravenSlots(ss.player) or nil
	end,
	busy = function(ss) -- combat, vol (œufs portés), Château, évolution, calendrier, départ, scène d'éclosion récente (8 s)
		if ss.battle or ss.pvpPending then
			return "combat"
		elseif ss.castle or ss.hall then
			return "castle"
		elseif ss.carry and #ss.carry > 0 then
			return "steal"
		elseif ss.evoBusy or ss.calBusy or ss.leaving then
			return "busy"
		end
		for _, e in pairs(ss.hatchPend or {}) do
			if type(e) == "table" and type(e.at) == "number" and os.clock() - e.at < 8 then
				return "hatch"
			end
		end
		return nil
	end,
}).start()
function actions.trade(s, arg)
	Lot7.Trade.action(s, arg)
end
-- <<< TRADE
-- >>> ACTIVITES (lot 23) : carte au trésor (remise : mission réclamée, vente), boss collectif, couveuse de base, panneau « Activités ». Toute la logique est dans ServerScriptService/Activities
-- (règles pures : Shared/ActivitiesRules). AUCUNE variable locale ajoutée (limite de 200) : l'API est rangée dans Lot7.Act.
Lot7.Act = require(script.Parent:WaitForChild("Activities")).start({ Config = Config, sessions = sessions, notify = notify, income = income, freeSlot = freeSlot, cap = cap,
	refreshPad = refreshPad, shieldTime = shieldTime, hatchTime = hatchTime, sync = sync, getRoot = getRoot, alive = alive, world = world.folder, plots = world.plots, remotes = Remotes })
function actions.act(s, arg) -- { k = "hit" | "inc" | "dig" | "snap" } : revalidé par Activities (phase, distance, délai, plafonds du jour)
	Lot7.Act.action(s, arg)
end
-- <<< ACTIVITES

RAction.OnServerEvent:Connect(function(player, action, arg)
	local s = sessions[player]
	if not s or type(action) ~= "string" or #action > 32 or actions[action] == nil then
		return -- audit sécurité (MOYEN 7) : action inconnue rejetée AVANT toute écriture (s.lastActBy ne grossit qu'avec des noms d'actions réelles)
	end
	local now = os.clock()
	-- vague 1 (« Combattre » ne marchait pas) : l'anti-rafale est PAR ACTION. Avant, il était global : le client envoie « setTeam » puis « towerStart »
	-- (ou « pvpDefense », « liveQueue ») dans la même image, et la seconde demande était jetée en silence (moins de 0,08 s après la première).
	s.lastActBy = s.lastActBy or {}
	if now - (s.lastActBy[action] or -1) < 0.08 then
		return
	end
	s.lastActBy[action] = now
	s.lastAct = now
	s.lastActive = now -- toute action = joueur actif
	if s.quiet and actions[action] and not Lot7.PASSIVE[action] then
		Lot7.endQuiet(s) -- vague 1 (A4-02) : premier geste du joueur
	end
	if s.evoBusy and action ~= "sync" then -- idée 2 : aucune autre action pendant la sauvegarde d'une évolution (quelques secondes au plus)
		return
	end
	local fn = actions[action]
	if fn then
		local ok, err = pcall(fn, s, arg)
		if not ok then
			K8.warn("Action", tostring(action) .. " : " .. tostring(err))
		end
	end
end)

---------------------------------------------------------------- Arène des pets (PvE : tour des Dresseurs)
-- Le serveur possède tout : l'équipe est relue dans le profil à chaque combat, la graine est tirée ici, le client n'envoie qu'une intention par tour
-- (« attack », « skill », « swap1 » à « swap3 ») et rejoue les événements reçus. Récompense versée UNE fois (s.battle est vidé avant le paiement).
local Battle = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Battle"))
local TW = Config.TOWER
-- LOT 14 : classé en direct (file MemoryStore, apparieur élu, serveur réservé « ranked »). Règles pures : Shared/Ranked ; transport : PvpLive
-- (runtime injecté). Fermé tant que Config.PVP_LIVE.enabled = false ou que l'expérience compte moins de PVP_LIVE.minCCU joueurs simultanés.
-- Rangé dans la table Lot7 : AUCUNE nouvelle variable locale (le bloc principal est à la limite de 200).
Lot7.Live = (function()
	local PvpLive = require(script.Parent:WaitForChild("PvpLive"))
	return PvpLive.new(Config, require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Ranked")), Battle, PvpLive.robloxRuntime(Config, {
		save = function(player, d)
			local ss = sessions[player]
			if ss and ss.noSave then
				return true -- profil en lecture seule (version plus récente, Studio) : rien à écrire
			end
			return Data.save(player, d)
		end,
		send = function(player, msg)
			RBattle:FireClient(player, msg)
		end,
		notify = notify,
		sync = function(ss)
			RState:FireClient(ss.player, snapshot(ss))
		end,
		log = warn,
	}))
end)()

local function battleDay(s)
	local day = os.time() // 86400
	local b = s.data.battle
	if b.day ~= day then
		b.day, b.fights, b.repeats = day, 0, 0
	end
	return b
end

-- Au moins un pet posé dans la base (sélecteur d'équipe : sinon il n'y a rien à choisir).
function K8.hasPet(s)
	for i = 1, Config.SLOTS_MAX do
		local sl = s.data.slots[i]
		if type(sl) == "table" and sl.k == "p" then
			return true
		end
	end
	return false
end

local function battleUnits(s)
	local units = {}
	for _, idx in ipairs(s.data.battle.team) do
		local sl = validSlot(idx) and s.data.slots[idx]
		if sl and sl.k == "p" then
			units[#units + 1] = Battle.unit(Config, sl, Lot7.Evolution.powerScale(Config, sl)) -- idée 2 : forme 2 = pv et attaque x Config.EVOLUTION.powerMul
		end
	end
	return units
end

function actions.setTeam(s, arg)
	if s.battle or type(arg) ~= "table" then
		return
	end
	local team, seen = {}, {}
	for i = 1, TW.teamSize do
		local v = arg[i]
		if type(v) == "number" and v == v and v % 1 == 0 and validSlot(v) and not seen[v] then
			local sl = s.data.slots[v]
			if sl and sl.k == "p" then
				seen[v] = true
				team[#team + 1] = v
			end
		end
	end
	s.data.battle.team = team
	RState:FireClient(s.player, snapshot(s))
end

-- PvP : saison en cours, remise à zéro douce des trophées et récompense de la saison écoulée (une seule fois, selon le palier atteint).
local function pvpState(s)
	local pv = s.data.battle.pvp
	local season = Config.pvpSeason(os.time())
	if pv.season ~= season then
		local rw = pv.season > 0 and L15.Duel.seasonReward(Config.LEAGUE_SEASON.rewards, pv.trophies) or nil -- lot 13 (E.4) : paliers étendus (100 à 1500)
		if rw then
			local parts = {}
			local seasonCoins = Config.seasonCoins(rw, income(s)) -- retours Studio 4 : minutes de revenu (plus de montant fixe)
			if seasonCoins > 0 then
				s.data.coins += seasonCoins
				parts[#parts + 1] = "+" .. Config.fmt(seasonCoins) .. " 🪙"
			end
			local eggT = rw.eggName and Config.tierIndexByName(rw.eggName) or rw.eggTier
			if rw.eggName and eggT then -- palier 1500 : base, puis sac d'œufs, puis coffre de débordement (jamais perdu, un seul crédit)
				local where = Lot7.L16.storeEgg(s, eggT, "g")
				parts[#parts + 1] = "un œuf " .. Config.TIERS[eggT].name .. (where == "bag" and " (dans ton sac d'œufs)" or (where == "overflow" and " (dans le coffre de débordement)" or ""))
			elseif eggT and Config.TIERS[eggT] then
				giveEgg(s, eggT, "g")
				parts[#parts + 1] = "un œuf " .. Config.TIERS[eggT].name
			end
			if rw.potion or rw.potionSeconds then
				local secs = rw.potionSeconds or Config.LUCK_POTION_SECONDS
				s.data.luckUntil = math.max(os.time(), s.data.luckUntil) + secs
				parts[#parts + 1] = "potion de chance (" .. math.floor(secs / 60) .. " min)"
			end
			notify(s.player, "🏆 Fin de saison PvP : " .. pv.trophies .. " trophées -> " .. table.concat(parts, " + ") .. (rw.title and (" · 👑 " .. rw.title .. " " .. pv.season) or ""), "claim")
		end
		pv.season, pv.trophies, pv.wins, pv.losses = season, L15.Duel.seasonReset(pv.trophies, Config.LEAGUE_SEASON.resetAbove, Config.LEAGUE_SEASON.resetFactor), 0, 0 -- lot 13 (E.4) : max(300, floor(t x 0,6)) au-delà de 300
	end
	local day = os.time() // 86400
	if pv.day ~= day then
		pv.day, pv.fights = day, 0
	end
	return pv
end

local function pvpPublishAsync(s)
	local pv = s.data.battle.pvp
	local team, season, trophies, player = {}, pv.season, pv.trophies, s.player
	for _, e in ipairs(pv.defense) do
		team[#team + 1] = { p = e.p, s = e.s, m = e.m }
	end
	if #team > 0 then
		task.spawn(function()
			pcall(Data.pvpPublish, player, team, trophies, season)
		end)
	end
end

-- LOT 12 B : cartes de récompense (D.5). Le tirage est enregistré dans le profil (battle.pendingPick) AVANT l'envoi : déconnexion ou relance ne retire pas la récompense.
-- Délai de 15 s tenu par le SERVEUR (première carte d'office). Jamais exposé par snapshot : les cartes ne sortent que par { k = "pick" }.
function L15.pickHooks(s)
	local h = { where = nil }
	-- Carte Œuf : place libre cherchée AVANT ; base pleine -> sac d'œufs puis coffre de débordement (lot 15/16), jamais l'ancien giveEgg (demi-prix) ni de perte.
	h.giveEgg = function(t)
		if freeSlot(s) then
			h.where = "slot"
			return giveEgg(s, t, "g") -- vitrine : carte Œuf d'un combat = gagnée en jouant
		end
		h.where = Lot7.L16.storeEgg(s, t, "g")
		return h.where == "bag" or h.where == "overflow" or h.where == "slot"
	end
	return h
end
function L15.sendPick(s)
	local pk = s.data.battle.pendingPick
	if not pk then
		return
	end
	if L15.BR.expired(pk, os.time()) then
		return L15.claimPick(s, nil, nil)
	end
	local v = L15.BR.view(Config, pk, os.time())
	RBattle:FireClient(s.player, { k = "pick", id = v.id, cards = v.cards, seconds = v.seconds, floor = v.floor })
	task.delay(v.seconds + 1, function()
		local cur = s.data.battle.pendingPick
		if s.player.Parent and sessions[s.player] == s and cur and cur.id == v.id then
			L15.claimPick(s, nil, nil)
		end
	end)
end
function L15.claimPick(s, id, index)
	local b = s.data.battle
	local card, auto = L15.BR.claim(b.pendingPick, id, index, os.time())
	if not card then
		return -- index ou identifiant invalide : rien n'est consommé
	end
	b.pendingPick = nil -- vidé AVANT d'attribuer : aucun double gain
	local hooks = L15.pickHooks(s)
	local out = L15.BR.grant(Config, s.data, card, hooks, os.time(), L15.PetXp)
	local _, _, desc = L15.BR.cardText(Config, card)
	local note = (out and out.converted and " (converti en pièces)") or (hooks.where == "bag" and " (base pleine : rangé dans ton sac d'œufs)") or (hooks.where == "overflow" and " (base et sac pleins : rangé dans le coffre de débordement)") or ""
	RBattle:FireClient(s.player, { k = "picked", text = desc .. note, auto = auto })
	RState:FireClient(s.player, snapshot(s))
end
-- Propose les 3 cartes à la fin d'un combat gagné (mode « first » / « repeat » / « npc »), puis les envoie.
function L15.offerPick(s, floor, mode)
	local b = s.data.battle
	local pick = L15.BR.offer(Config, b.pendingPick, { floor = floor, income = income(s), mode = mode }, rng:NextInteger(1, 2147483000), os.time(), game:GetService("HttpService"):GenerateGUID(false))
	b.pendingPick = pick
	return pick
end
function actions.battlePick(s, arg) -- arg = { id, i } ; le dispatcher RAction fournit déjà la limitation de fréquence ; tout est revalidé par L15.BR.claim
	if type(arg) == "table" and type(arg.id) == "string" and #arg.id <= 64 and type(arg.i) == "number" then
		L15.claimPick(s, arg.id, arg.i)
	end
end

local function battleFinish(s)
	local bt = s.battle
	s.battle = nil -- vidé AVANT tout paiement : aucune double récompense possible
	local st, win = bt.st, bt.st.winner == 1
	local b = s.data.battle
	local rewards = {}
	if not bt.pvp then -- lot 13 (B.4) : ratio PvE (tour et PNJ) affiché dans l'intro
		b.pve = type(b.pve) == "table" and b.pve or { w = 0, l = 0 }
		if win then
			b.pve.w = math.min(1e7, (b.pve.w or 0) + 1)
		else
			b.pve.l = math.min(1e7, (b.pve.l or 0) + 1)
		end
	end
	if bt.npc then
		return L15.fightEnd(s, bt, win) -- lot 15 : combat de PNJ (résultat déclaré par le serveur, une seule fois)
	end
	if bt.pvp then
		local pv = pvpState(s)
		if win then
			local gain = Config.pvpGain(pv.trophies, bt.pvp.trophies)
			pv.trophies, pv.wins = pv.trophies + gain, pv.wins + 1
			rewards.trophies = gain
		else
			local loss = math.min(pv.trophies, Config.PVP.loss)
			pv.trophies, pv.losses = pv.trophies - loss, pv.losses + 1
			rewards.trophies = -loss
		end
		rewards.total = pv.trophies
		if win then
			L15.weekly(s, "pvp", 1) -- lot 15 : quête de la semaine « duels »
			Lot7.L16.addXp(s, "pvp") -- lot 16 : XP du passe de combat (victoire PvP, validée par le serveur)
		end
		pvpPublishAsync(s)
		L15.PetXp.addToTeam(s.data.slots, b.team, L15.PetXp.award("pvp", L15.PetXp.combat("pvp", win, 0), L15.PetXp.boostMul(s.data, os.time()))) -- lot 12 B : XP de pet (PvP)
		RBattle:FireClient(s.player, { k = "end", win = win, rewards = rewards, best = b.best, floor = 0, pvp = true, foe = bt.pvp.name, view = Battle.view(st) })
		RState:FireClient(s.player, snapshot(s))
		return
	end
	local sendAfter = false
	if win then
		L15.onPve(s) -- lot 15 : quête bonus, quête de la semaine et plumes d'une victoire PvE
		local first = bt.floor > b.best
		if first then
			b.best = bt.floor
			tele.log(s.player, "tower_floor_reached", bt.floor)
		end
		if first or b.repeats < TW.dailyRepeats + Lot7.L16.arenaExtra(s) then -- lot 16 : les tickets d'arène ajoutent des combats RÉCOMPENSÉS
			if not first then
				b.repeats += 1
			end
			rewards.first = first
			L15.qk(s, "pveWin", { rewarded = true, units = st.sides[1].units, weekType = L15.Rewards.rotation(Config, L15.Rewards.weekOf(os.time() // 86400)).type }) -- A11 : victoire de tour RÉCOMPENSÉE
			rewards.pick = true -- lot 12 B : le client attend { k = "pick" } (3 cartes) et masque « Continuer » ; remplace Config.towerReward
			L15.offerPick(s, bt.floor, first and "first" or "repeat")
			sendAfter = true
		else
			rewards.limited = true
		end
	end
	L15.PetXp.addToTeam(s.data.slots, b.team, L15.PetXp.award("pve", L15.PetXp.combat("pve", win, bt.floor), L15.PetXp.boostMul(s.data, os.time()))) -- lot 12 B : XP de pet (tour)
	RBattle:FireClient(s.player, { k = "end", win = win, rewards = rewards, best = b.best, floor = bt.floor, view = Battle.view(st) })
	RState:FireClient(s.player, snapshot(s))
	if sendAfter then
		L15.sendPick(s)
	end
end

local function battleStep(s, act)
	local bt = s.battle
	if not bt or bt.st.over then
		return
	end
	local events = Battle.turn(bt.st, act)
	bt.deadline = os.clock() + TW.turnSeconds
	if bt.st.over then
		RBattle:FireClient(s.player, { k = "turn", events = events, view = Battle.view(bt.st) })
		battleFinish(s)
	else
		RBattle:FireClient(s.player, { k = "turn", events = events, view = Battle.view(bt.st), seconds = TW.turnSeconds })
	end
end

function actions.pvpDefense(s)
	if s.battle then
		return
	end
	local pv = pvpState(s)
	local def = {}
	for _, idx in ipairs(s.data.battle.team) do
		local sl = validSlot(idx) and s.data.slots[idx]
		if sl and sl.k == "p" then
			def[#def + 1] = { p = sl.p, s = sl.s, m = sl.m }
		end
	end
	if #def == 0 then
		notify(s.player, "🛡 Choisis d'abord une équipe de pets.", "refuse")
		return
	end
	pv.defense = def
	pvpPublishAsync(s)
	notify(s.player, "🛡 Équipe de défense enregistrée (" .. #def .. " pet" .. (#def > 1 and "s" or "") .. "). Les autres joueurs peuvent l'affronter.", "buy")
	RState:FireClient(s.player, snapshot(s))
end

function actions.pvpStart(s)
	if s.battle or s.castle or s.pvpPending then
		return
	end
	local pv = pvpState(s)
	if #pv.defense == 0 then
		notify(s.player, "🛡 Enregistre d'abord ton équipe de défense pour entrer au classement.", "refuse")
		return
	end
	if pv.fights >= Config.PVP.dailyFights then
		notify(s.player, "🏆 Limite de combats classés atteinte pour aujourd'hui (" .. Config.PVP.dailyFights .. ").", "refuse")
		return
	end
	local mine = battleUnits(s)
	if #mine == 0 then
		notify(s.player, "⚔️ Compose d'abord une équipe de pets.", "refuse")
		return
	end
	s.pvpPending = true -- la recherche d'adversaire attend le DataStore : un seul départ à la fois
	local player = s.player
	task.spawn(function()
		local okOpp, opp = pcall(Data.pvpOpponent, player.UserId, pv.trophies, pv.season, rng:NextInteger(0, 4))
		s.pvpPending = nil
		if not (okOpp and sessions[player] == s) or s.battle then
			return
		end
		if not opp then -- aucun autre joueur classé : adversaire fantôme de la tour, au niveau des trophées
			local floor = math.min(Config.TOWER.floors, 1 + pv.trophies // 40)
			local ghost = {}
			for _, u in ipairs(Battle.towerTeam(Config, floor)) do
				ghost[#ghost + 1] = { p = u.p, s = u.s, m = u.m }
			end
			opp = { name = "Dresseur fantôme", team = ghost, trophies = pv.trophies }
		end
		local foes = {}
		for _, e in ipairs(opp.team) do
			foes[#foes + 1] = Battle.unit(Config, e)
		end
		pv.fights += 1
		s.battle = { st = Battle.new(rng:NextInteger(1, 2147483000), battleUnits(s), foes, { ai = Battle.AI_PVP }), floor = 0, pvp = { name = opp.name, trophies = opp.trophies }, deadline = os.clock() + TW.turnSeconds }
		RBattle:FireClient(player, { k = "start", floor = 0, foe = "🏆 " .. opp.name, pvp = true, view = Battle.view(s.battle.st), seconds = TW.turnSeconds })
	end)
end

-- LOT 14 : file en direct. Fermée (désactivée, moins de 60 joueurs simultanés, comptage inconnu) = classé asynchrone directement.
function actions.liveQueue(s)
	local ok, why = Lot7.Live.enqueue(s, { busy = s.battle ~= nil or s.castle ~= nil or s.pvpPending == true or #s.carry > 0 or s.leaving == true, serverMode = serverMode, party = serverPartyId })
	if ok then
		return
	elseif why == "closed" then
		return actions.pvpStart(s)
	elseif why == "fights" then
		notify(s.player, "🏆 Limite de combats classés en direct atteinte pour aujourd'hui (" .. Config.PVP_LIVE.dailyFights .. ").", "refuse")
	elseif why == "cap" then
		notify(s.player, "🏆 Plafond de trophées du jour atteint en direct (" .. Config.PVP_LIVE.dailyTrophyCap .. ") : reviens demain ou joue en classé enregistré.", "refuse")
	elseif why == "team" then
		notify(s.player, "⚔️ Compose d'abord une équipe de pets.", "refuse")
	elseif why == "busy" then
		notify(s.player, "⚔️ Termine d'abord ce que tu fais (combat, œuf porté, château).", "refuse")
	end
end

function actions.liveCancel(s)
	Lot7.Live.cancel(s)
end

function actions.towerStart(s, floor)
	if type(floor) ~= "number" or floor ~= floor or floor % 1 ~= 0 then
		return
	end
	if s.battle then
		return notify(s.player, "⚔️ Un combat est déjà en cours.", "refuse") -- vague 1 : plus de refus silencieux
	end
	if s.castle then
		return notify(s.player, "⚔️ Pas de combat de l'arène pendant le Château.", "refuse")
	end
	local b = battleDay(s)
	if floor < 1 or floor > TW.floors or floor > b.best + 1 then
		notify(s.player, "🔒 Étage verrouillé : bats d'abord l'étage " .. (b.best + 1) .. ".", "refuse")
		return
	end
	if b.fights >= TW.dailyFights + Lot7.L16.arenaExtra(s) then -- lot 16 : tickets d'arène du jour (combats en plus)
		notify(s.player, "⚔️ Limite de combats atteinte pour aujourd'hui (" .. (TW.dailyFights + Lot7.L16.arenaExtra(s)) .. "). Reviens demain !", "refuse")
		Lot7.L16.event(s, "towerQuotaExhausted") -- lot 16 : offre contextuelle « Ticket d'arène » (si elle est permise)
		return
	end
	local mine = battleUnits(s)
	if #mine == 0 then
		notify(s.player, K8.hasPet(s) and ("⚔️ Choisis d'abord ton équipe : touche 1 à " .. TW.teamSize .. " pets dans la liste, puis « Combattre ».") or "⚔️ Il te faut au moins un pet : fais éclore un œuf d'abord.", "refuse")
		return
	end
	b.fights += 1
	L15.onb(s, "arena") -- lot 17 : étape « premier pet à l'Arène » (le combat est accepté et l'équipe n'est pas vide)
	local seed = rng:NextInteger(1, 2147483000)
	L15.boostUnits(mine) -- lot 15 : type « en forme » de la semaine (+20 % d'attaque, PvE seulement)
	s.battle = { st = Battle.new(seed, mine, Battle.towerTeam(Config, floor), { ai = Battle.towerAI(floor) }), floor = floor, deadline = os.clock() + TW.turnSeconds }
	RBattle:FireClient(s.player, { k = "start", floor = floor, foe = Config.towerFoeName(floor), view = Battle.view(s.battle.st), seconds = TW.turnSeconds })
end

function actions.battleAct(s, arg)
	if Lot7.Live.act(s, arg) then
		return -- lot 14 : combat classé en direct (deux joueurs)
	end
	local bt = s.battle
	if bt and bt.duel then
		return L15.duel.act(s, arg) -- lot 13 : duel local (deux joueurs)
	end
	if not bt or type(arg) ~= "string" then
		return
	end
	local act
	if arg == "attack" or arg == "skill" then
		act = { kind = arg }
	else
		local n = tonumber(arg:match("^swap(%d)$"))
		if n then
			act = { kind = "swap", to = n }
		end
	end
	if not act or Battle.validate(bt.st, 1, act) then
		notify(s.player, "⚔️ Action impossible.", "refuse")
		return
	end
	battleStep(s, act)
end

function actions.battleQuit(s)
	if Lot7.Live.quit(s) then
		return -- lot 14 : abandon d'un combat en direct = forfait
	end
	if s.battle and s.battle.duel then
		return L15.duel.quit(s) -- lot 13 : abandon d'un duel = forfait
	end
	if s.battle then
		s.battle.st.over, s.battle.st.winner = true, 2 -- abandon = défaite (le combat compte dans la limite du jour)
		battleFinish(s)
	end
end

task.spawn(function() -- tour limité à 10 s : action par défaut (attaque)
	while true do
		task.wait(1)
		for _, s in pairs(sessions) do
			local bt = s.battle
			if bt and not bt.duel and os.clock() > bt.deadline then -- lot 13 : les duels ont leur propre minuteur (L15.duel)
				local okB, errB = pcall(battleStep, s, { kind = "attack" })
				if not okB then -- fiabilité serveur (audit #8) : tour par défaut en erreur : combat clos (sinon joueur « en combat » indéfiniment, une erreur par seconde)
					K8.warn("Battle", "tour par défaut : " .. tostring(errB))
					if s.battle == bt then
						s.battle = nil
						pcall(function()
							RBattle:FireClient(s.player, { k = "end", win = false, rewards = {}, best = s.data.battle.best, floor = 0 })
						end)
					end
				end
			end
		end
	end
end)

---------------------------------------------------------------- Duel local (lot 13, E.1 E.2 B.4) : défis, sable du colisée, tours à deux, spectateurs ; AUCUN trophée
-- Règles PURES dans ReplicatedStorage/Duel.lua (tests/lot13.luau) ; ce bloc lit l'état des joueurs et applique les décisions. Une seule variable locale (D, rangée
-- aussi dans L15.duel) : le bloc principal est proche de la limite Luau de 200 variables locales.
-- Le client n'envoie que : duelChallenge(userId), duelAnswer({ from, accept }), duelOff(bool) et, pendant le duel, battleAct / battleQuit (routés ici).
-- Chaque demande est revalidée par le serveur (distance, états des DEUX joueurs relus à l'acceptation, cooldown, défis en attente, équipe, réglage « refuser »).
do
	local D = { book = L15.Duel.newBook(), matches = {}, C = Config.DUEL }
	L15.duel = D
	D.REFUSE = {
		self = "⚔️ Tu ne peux pas te défier toi-même.", range = "⚔️ Trop loin pour un duel (approche-toi).", egg = "⚔️ Pas de duel avec un œuf dans les mains.", chased = "⚔️ Pas de duel pendant une poursuite.",
		dialogue = "⚔️ Un dialogue est en cours.", castle = "⚔️ Pas de duel en mode Château.", newbie = "⚔️ Protection débutant : désactive-la pour combattre.", busy = "⚔️ Un combat est déjà en cours.",
		flying = "⚔️ Pas de duel pendant un vol d'œuf.", cinematic = "⚔️ Pas de duel pendant une éclosion.",
		cooldown = "⚔️ Tu as déjà défié ce joueur : attends un peu.", pendingOut = "⚔️ Ton défi précédent est encore en attente.", crowded = "⚔️ Ce joueur a déjà plusieurs défis.",
		expired = "⚔️ Ce défi a expiré.", none = "⚔️ Ce défi n'est plus valable.", off = "⚔️ Ce joueur refuse les duels (réglage).", team = "⚔️ Compose d'abord une équipe de pets (Arène).",
		foeTeam = "⚔️ Ce joueur n'a pas encore d'équipe de pets.",
	}
	function D.flags(s)
		local root = getRoot(s.player)
		local c = root and L15.ctx and L15.ctx(s, root) or {}
		return {
			userId = s.player.UserId, carryingEgg = c.carrying == true or #s.carry > 0, chased = c.chased == true, inDialogue = c.pending == true,
			inCastle = s.castle ~= nil or serverMode == "castle", newbie = isNewbie(s), busy = s.battle ~= nil or s.pvpPending == true or s.leaving == true or serverMode == "ranked" or (Lot7.Live ~= nil and Lot7.Live.queued[s.player.UserId] ~= nil), -- lot 14 : en file classée = occupé
			flying = holds[s.player] ~= nil, inCinematic = os.clock() < (s.cineUntil or 0),
		}
	end
	function D.ctx(s, t)
		local r1, r2 = getRoot(s.player), getRoot(t.player)
		if not r1 or not r2 then
			return nil
		end
		return { a = D.flags(s), b = D.flags(t), distance = (r1.Position - r2.Position).Magnitude }
	end
	function D.find(s) -- duel en cours du joueur (id, match, côté 1 = défieur / 2 = défié)
		for id, d in pairs(D.matches) do
			if d.a == s then
				return id, d, 1
			elseif d.b == s then
				return id, d, 2
			end
		end
		return nil
	end
	function D.spectators(d) -- joueurs proches du colisée (hors duellistes) : reçoivent le bandeau du duel
		local A, out = Config.Map2.arena, {}
		for p, ss in pairs(sessions) do
			if ss ~= d.a and ss ~= d.b then
				local r = getRoot(p)
				if r and (Vector3.new(r.Position.X - A.x, 0, r.Position.Z - A.z)).Magnitude <= D.C.spectatorRange then
					out[#out + 1] = p
				end
			end
		end
		return out
	end
	function D.broadcast(d, msg) -- msg du point de vue du défieur (camp 1)
		for _, p in ipairs(D.spectators(d)) do
			RBattle:FireClient(p, msg)
		end
	end
	function D.watch(d, events)
		return { k = "duelWatch", a = d.a.player.DisplayName, b = d.b.player.DisplayName, view = Battle.view(d.st), events = events, over = d.st.over, winner = d.winnerName }
	end
	function D.place(s, side) -- sur le sable, face à face (±sandOffset en X), personnage figé pendant le duel
		local root = getRoot(s.player)
		if not root then
			return
		end
		local A = Config.Map2.arena
		local x = A.x + (side == 1 and -D.C.sandOffset or D.C.sandOffset)
		s.duelBack = root.Position
		root.CFrame = CFrame.lookAt(Vector3.new(x, 4, A.z), Vector3.new(A.x, 4, A.z))
		root.AssemblyLinearVelocity = Vector3.zero
		root.Anchored = true
		s.noCheckUntil, s.lastPos = os.clock() + 2, nil
	end
	function D.release(s) -- personnage libéré et ramené où il était avant le duel
		local root = getRoot(s.player)
		if root then
			root.Anchored = false
			if s.duelBack then
				root.CFrame = CFrame.new(s.duelBack + Vector3.new(0, 1, 0))
				root.AssemblyLinearVelocity = Vector3.zero
			end
		end
		s.duelBack, s.noCheckUntil, s.lastPos = nil, os.clock() + 2, nil
	end

	function actions.duelOff(s, v)
		if type(v) ~= "boolean" then
			return
		end
		s.data.settings.duelOff = v
		RState:FireClient(s.player, snapshot(s))
	end

	function actions.duelChallenge(s, arg) -- arg = userId du joueur défié
		if type(arg) ~= "number" or arg ~= arg or arg % 1 ~= 0 then
			return
		end
		local target = Players:GetPlayerByUserId(arg)
		local t = target and sessions[target]
		if not t then
			return
		end
		if t == s then
			notify(s.player, D.REFUSE.self, "refuse")
			return
		end
		if #battleUnits(s) == 0 then
			notify(s.player, D.REFUSE.team, "refuse")
			return
		end
		if t.data.settings.duelOff == true then
			notify(s.player, D.REFUSE.off, "refuse")
			return
		end
		if #battleUnits(t) == 0 then
			notify(s.player, D.REFUSE.foeTeam, "refuse")
			return
		end
		local ctx = D.ctx(s, t)
		if not ctx then
			return
		end
		local ok, why = L15.Duel.request(D.book, ctx, os.clock(), D.C)
		if not ok then
			notify(s.player, D.REFUSE[why] or D.REFUSE.busy, "refuse")
			return
		end
		notify(s.player, "⚔️ Défi envoyé à " .. target.DisplayName .. " (" .. D.C.requestTimeout .. " s pour répondre).", "buy")
		RBattle:FireClient(target, { k = "duelAsk", from = s.player.DisplayName, fromId = s.player.UserId, seconds = D.C.requestTimeout })
	end

	function D.start(f, s, id)
		local unitsA, unitsB = battleUnits(f), battleUnits(s)
		local st = Battle.new(rng:NextInteger(1, 2147483000), unitsA, unitsB)
		local d = { id = id, m = L15.Duel.newMatch(f.player.UserId, s.player.UserId), a = f, b = s, st = st, act = {}, deadline = os.clock() + D.C.turnSeconds + D.C.introSeconds }
		D.matches[id] = d
		f.battle = { duel = id, st = st, deadline = math.huge } -- s.battle occupé : tour, PvP, PNJ, équipe et nouveaux défis bloqués par les gardes existantes
		s.battle = { duel = id, st = st, deadline = math.huge }
		D.place(f, 1)
		D.place(s, 2)
		local view = Battle.view(st)
		local function side(me, foe, mineView)
			local w, l = L15.Duel.recordFor("duel", me.data.battle)
			local fw, fl = L15.Duel.recordFor("duel", foe.data.battle)
			return {
				me = { name = me.player.DisplayName, userId = me.player.UserId, wins = w, losses = l, trophies = me.data.battle.pvp.trophies, league = L15.Duel.leagueText(Config.LEAGUES, me.data.battle.pvp.trophies) },
				foe = { name = foe.player.DisplayName, userId = foe.player.UserId, wins = fw, losses = fl, trophies = foe.data.battle.pvp.trophies, league = L15.Duel.leagueText(Config.LEAGUES, foe.data.battle.pvp.trophies) },
				view = mineView,
			}
		end
		local ia, ib = side(f, s, view), side(s, f, L15.Duel.mirrorView(view))
		local A = Config.Map2.arena
		RBattle:FireClient(f.player, { k = "start", floor = 0, duel = true, foe = "⚔️ " .. s.player.DisplayName, view = ia.view, seconds = D.C.turnSeconds + D.C.introSeconds, intro = { me = ia.me, foe = ia.foe }, arena = { x = A.x, z = A.z, side = 1 } })
		RBattle:FireClient(s.player, { k = "start", floor = 0, duel = true, foe = "⚔️ " .. f.player.DisplayName, view = ib.view, seconds = D.C.turnSeconds + D.C.introSeconds, intro = { me = ib.me, foe = ib.foe }, arena = { x = A.x, z = A.z, side = 2 } })
		D.broadcast(d, D.watch(d, {}))
	end

	function actions.duelAnswer(s, arg) -- arg = { from = userId, accept = bool }
		if type(arg) ~= "table" or type(arg.from) ~= "number" or arg.from ~= arg.from then
			return
		end
		local fromPlayer = Players:GetPlayerByUserId(arg.from)
		local f = fromPlayer and sessions[fromPlayer]
		if not f or f == s then
			L15.Duel.decline(D.book, s.player.UserId, arg.from, os.clock(), D.C)
			return
		end
		local accept = arg.accept == true
		if accept and (#battleUnits(s) == 0 or #battleUnits(f) == 0) then
			L15.Duel.decline(D.book, s.player.UserId, arg.from, os.clock(), D.C)
			notify(s.player, #battleUnits(s) == 0 and D.REFUSE.team or D.REFUSE.foeTeam, "refuse")
			notify(f.player, "⚔️ Duel annulé : une équipe de pets est vide.", "refuse")
			return
		end
		local ok, id, cancelled = L15.Duel.answer(D.book, s.player.UserId, arg.from, accept, os.clock(), D.C, accept and D.ctx(f, s) or nil)
		if not ok then
			if id == "declined" then
				notify(f.player, "⚔️ " .. s.player.DisplayName .. " a refusé ton défi.", "refuse")
			elseif id ~= "none" then
				notify(f.player, D.REFUSE[id] or "⚔️ Défi annulé.", "refuse")
				notify(s.player, D.REFUSE[id] or "⚔️ Défi annulé.", "refuse")
			end
			return
		end
		for _, c in ipairs(cancelled) do
			local p = Players:GetPlayerByUserId(c.from)
			if p then
				notify(p, "⚔️ Défi annulé : ce joueur est déjà en duel.", "refuse")
			end
			local q = Players:GetPlayerByUserId(c.to)
			if q then
				RBattle:FireClient(q, { k = "duelAskEnd", fromId = c.from })
			end
		end
		D.start(f, s, id)
	end

	function D.act(s, arg) -- intention d'un duelliste pour le tour en cours (une seule par tour, validée par le moteur)
		local id, d, side = D.find(s)
		if not id or d.st.over then
			return
		end
		local act = L15.Duel.parseAction(arg)
		if not act or Battle.validate(d.st, side, act) then
			notify(s.player, "⚔️ Action impossible.", "refuse")
			return
		end
		if d.act[side] then
			return -- déjà choisie pour ce tour
		end
		d.act[side] = act
		if d.act[1] and d.act[2] then
			D.resolve(id)
		end
	end

	function D.resolve(id) -- joue le tour (action manquante = attaque), compte l'inactivité, diffuse
		local d = D.matches[id]
		if not d then
			return
		end
		local actedA, actedB = d.act[1] ~= nil, d.act[2] ~= nil
		local events = Battle.turn(d.st, d.act[1] or { kind = "attack" }, d.act[2] or { kind = "attack" })
		d.act = {}
		d.deadline = os.clock() + D.C.turnSeconds
		local verdict = L15.Duel.noteTurn(d.m, actedA, actedB, D.C)
		local winner
		if d.st.over then
			winner = d.st.winner == 1 and "a" or "b"
		elseif verdict == "forfeitA" then
			winner = "b"
		elseif verdict == "forfeitB" then
			winner = "a"
		end
		local view = Battle.view(d.st)
		local over = d.st.over or verdict ~= "continue"
		RBattle:FireClient(d.a.player, { k = "turn", duel = true, events = events, view = view, seconds = (not over) and D.C.turnSeconds or nil })
		RBattle:FireClient(d.b.player, { k = "turn", duel = true, events = L15.Duel.mirrorEvents(events), view = L15.Duel.mirrorView(view), seconds = (not over) and D.C.turnSeconds or nil })
		if over then
			D.finish(id, winner, verdict == "cancelled" and "cancelled" or (d.st.over and "ko" or "afk"))
		else
			D.broadcast(d, D.watch(d, events))
		end
	end

	-- Fin du duel (KO, forfait d'inactivité, abandon, départ, annulation). winner = "a" | "b" | nil. Récompenses : Duel.settle (10/jour, 3/paire/jour),
	-- pièces seulement (jamais de trophée ni de Robux) ; départ / abandon avant earlyMinTurns tours = personne n'est payé. leaver = session qui part (pas de pièces).
	function D.finish(id, winner, reason, leaver)
		local d = D.matches[id]
		if not d then
			return
		end
		D.matches[id] = nil -- retiré AVANT tout paiement : aucune double récompense
		d.m.over, d.m.winner = true, winner
		local early = reason == "leave" or reason == "quit"
		local oa, ob = L15.Duel.outcomes(d.m)
		d.winnerName = winner == "a" and d.a.player.DisplayName or (winner == "b" and d.b.player.DisplayName or nil)
		for _, e in ipairs({ { d.a, d.b, oa, 1 }, { d.b, d.a, ob, 2 } }) do
			local me, foe, outcome, side = e[1], e[2], e[3], e[4]
			me.battle = nil
			if sessions[me.player] == me then
				local res = L15.Duel.settle(me.data.battle.duel, foe.player.UserId, outcome, os.time(), income(me), D.C)
				local coins = me ~= leaver and L15.Duel.payable(res, d.m.turns, early, D.C.earlyMinTurns) or 0
				if coins > 0 then
					L15.qk(me, "duelPaid", { coins = coins }) -- A11 : quête « duel » (duels payés seulement : plafonds jour et paire de Duel.settle)
					me.data.coins += coins
					L15.PetXp.addToTeam(me.data.slots, me.data.battle.team, L15.PetXp.award("pvp", L15.PetXp.combat("pvp", res.won, 0), L15.PetXp.boostMul(me.data, os.time()))) -- XP de pet : seulement les duels payés (plafonnés)
				end
				if me ~= leaver then
					D.release(me)
					local view = Battle.view(d.st)
					local text = reason == "cancelled" and "⚔️ Duel annulé (personne n'a joué)." or ((res.won and "⚔️ Duel gagné" or "⚔️ Duel perdu")
						.. (reason == "afk" and " (forfait d'inactivité)" or (early and (me == (winner == "a" and d.a or d.b) and (reason == "leave" and " (l'adversaire est parti)" or " (abandon de l'adversaire)") or " (abandon)") or ""))
						.. (coins > 0 and (" : +" .. Config.fmt(coins) .. " 🪙") or (res.reason == "dayCap" and " · limite de 10 duels récompensés atteinte aujourd'hui" or (res.reason == "pairCap" and " · déjà 3 duels récompensés contre ce joueur aujourd'hui" or " · amical : pas de récompense"))))
					RBattle:FireClient(me.player, { k = "end", duel = true, win = res.won, rewards = { coins = coins > 0 and coins or nil, duelText = text, cancelled = reason == "cancelled" }, best = me.data.battle.best, floor = 0, foe = foe.player.DisplayName, view = side == 1 and view or L15.Duel.mirrorView(view) })
					notify(me.player, text, res.won and "claim" or "refuse")
					RState:FireClient(me.player, snapshot(me))
				end
			end
		end
		L15.Duel.finish(D.book, d.a.player.UserId)
		L15.Duel.finish(D.book, d.b.player.UserId)
		d.st.over = true
		D.broadcast(d, D.watch(d, {}))
	end

	function D.quit(s) -- abandon = forfait
		local id, d, side = D.find(s)
		if id then
			d.st.over = true
			D.finish(id, side == 1 and "b" or "a", "quit")
		end
	end

	function L15.duelLeave(s) -- départ d'un joueur (appelé par PlayerRemoving AVANT la sauvegarde) : forfait, défis retirés, rien ne reste en mémoire
		local id, _, side = D.find(s)
		if id then
			D.finish(id, side == 1 and "b" or "a", "leave", s)
		end
		for _, p in pairs(D.book.pending) do
			if p.to == s.player.UserId then
				local q = Players:GetPlayerByUserId(p.from)
				if q then
					notify(q, "⚔️ Défi annulé : ce joueur est parti.", "refuse")
				end
			elseif p.from == s.player.UserId then
				local q = Players:GetPlayerByUserId(p.to)
				if q then
					RBattle:FireClient(q, { k = "duelAskEnd", fromId = p.from })
				end
			end
		end
		L15.Duel.finish(D.book, s.player.UserId)
		s.duelBack = nil
	end

	task.spawn(function() -- délais : défis expirés, tours de 10 s (action par défaut = attaque), purge des cooldowns
		while true do
			task.wait(0.5)
			pcall(function()
				local now = os.clock()
				for _, e in ipairs(L15.Duel.expire(D.book, now, D.C)) do
					local p, q = Players:GetPlayerByUserId(e.from), Players:GetPlayerByUserId(e.to)
					if p then
						notify(p, "⚔️ Pas de réponse : défi expiré.", "refuse")
					end
					if q then
						RBattle:FireClient(q, { k = "duelAskEnd", fromId = e.from })
					end
				end
				for id, d in pairs(D.matches) do
					if now > d.deadline then
						local ok, err = pcall(D.resolve, id)
						if not ok then
							K8.warn("Duel", tostring(err))
							D.finish(id, nil, "cancelled")
						end
					end
				end
				L15.Duel.prune(D.book, now, D.C)
			end)
		end
	end)
end

task.spawn(function() -- lot 14 : file, apparieur, arène et retours, une fois par seconde (chaque appel réseau est dans un pcall côté PvpLive)
	pcall(function()
		TeleportService.TeleportInitFailed:Connect(function(player)
			Lot7.Live.teleportFailed(player)
		end)
	end)
	while true do
		task.wait(1)
		local ok, err = pcall(Lot7.Live.step, sessions)
		if not ok then
			K8.warn("PvpLive", tostring(err))
		end
	end
end)

---------------------------------------------------------------- Lot 15 : PNJ, série de 7 jours, quêtes bonus et hebdomadaires, sac d'œufs, rotation, événements
-- Le SERVEUR décide de tout (jour UTC, rencontres, offres, résultats des combats) ; le client n'envoie que des identifiants ou des booléens (actions npcAnswer,
-- npcOff, daily, bagPlace, bonusClaim, weeklyClaim, plumeBuy) et n'affiche que des vues. Modules purs : ReplicatedStorage/Npc et Rewards (tests/lot15.luau).
-- Tous les œufs donnés passent par L15.storeEggs (base puis sac d'œufs, ATOMIQUE : tout ou rien, jamais de perte). Aucun Robux dans un dialogue de PNJ,
-- aucun échange entre joueurs, aucune rareté interdite (FORBIDDEN_GIFT_TIERS) donnée par un PNJ, la série ou les quêtes.
do
	local Npc, Rewards = L15.Npc, L15.Rewards
	local E = Config.NPC_ENCOUNTER
	L15.QP_WEEKLY = { hatch = "hatch", steal = "steal", discover = "collect" } -- types de missions du jour (qp) -> thèmes de la semaine
	local MSG = {
		unknown = "Cette offre n'est plus valable.", used = "Cette offre n'est plus valable.", owner = "Cette offre n'est plus valable.", state = "Cette offre n'est plus valable.",
		expired = "Trop tard : le PNJ est reparti.", coins = "Il te manque des pièces pour cette offre.", changed = "Tes pets ont changé depuis l'offre : elle est annulée.",
		bagFull = "Ta base et ton sac d'œufs sont pleins : libère une place d'abord (rien n'est perdu).",
	}
	local function today()
		return os.time() // 86400
	end
	local function tierName(t)
		return Config.TIERS[t] and Config.TIERS[t].name or "?"
	end
	function L15.book(s)
		local b = L15.books[s.player]
		if not b then
			b = Npc.newBook()
			L15.books[s.player] = b
		end
		return b
	end
	-- Fabrique d'emplacement d'œuf (incubation et bouclier comme tous les œufs posés).
	-- og = origine figée des œufs posés (vitrine) : "g" gagné en jouant, "r" payé ; absent = inconnu (sac d'œufs, coffre de débordement : jamais compté).
	function L15.mkEgg(s, og, fixed)
		return function(tier)
			local fx = (fixed == true or type(fixed) == "number") and fixed or false -- lot 18 : nombre = indice d'espèce garantie
			if fixed == "take" then -- vague 1 : œuf sorti du sac ou du coffre : il garde sa rareté fixe s'il venait d'un achat (compteur d.fixEgg)
				local k = tostring(tier)
				local n = s.data.fixEgg[k]
				if type(n) == "number" and n > 0 then
					s.data.fixEgg[k] = n > 1 and n - 1 or nil
					fx = true
					local list = s.data.fixSp[k] -- lot 18 : créature garantie rangée hors base (premier arrivé, premier sorti)
					if type(list) == "table" and #list > 0 then
						fx = table.remove(list, 1)
						if #list == 0 then
							s.data.fixSp[k] = nil
						end
					end
				end
			end
			return { k = "e", t = tier, ends = os.time() + hatchTime(s, tier), shield = os.time() + shieldTime(s), og = og, fx = fx or nil }
		end
	end
	-- Range des œufs (base puis sac, tout ou rien) et rafraîchit les pads remplis. Retourne la liste « slot » / « bag » ou (nil, "bagFull") sans rien modifier.
	function L15.storeEggs(s, tiers, og, fixed)
		local d = s.data
		local before = {}
		for i = 1, cap(s) do
			before[i] = not d.slots[i]
		end
		local ok, where = Rewards.storeEggs(Lot7.L16.bagCfg(s), d.slots, cap(s), d.eggBag, tiers, L15.mkEgg(s, og, fixed))
		if not ok then
			return nil, where
		end
		for i = 1, cap(s) do
			if before[i] and d.slots[i] then
				refreshPad(s, i)
			end
		end
		return where
	end
	local function saveSoon(s)
		if not s.noSave then
			task.spawn(function()
				Data.save(s.player, s.data, s.leaving == true)
			end)
		end
	end
	-- Missions du jour TERMINÉES (progression au but), pour la quête bonus et le sauvetage gratuit de la série.
	function L15.questsDone(s)
		local n = 0
		if s.data.qday == today() then
			for _, q in ipairs(s.data.quests) do
				if q.prog >= q.goal then
					n = n + 1
				end
			end
		end
		return n
	end
	-- Synchronise le jour UTC : compteurs des PNJ, semaine des quêtes, plumes (événement en cours ; connexion créditée une fois par jour).
	function L15.daySync(s)
		local d, t = s.data, today()
		Npc.rollDay(d.npc, t)
		Rewards.weeklySync(Config, d.weekly, Rewards.weekOf(t))
		local ev, key = Rewards.limitedEvent(Config, t)
		Rewards.plumeSync(Config, d.event, t, key)
		if ev and Rewards.plumeAdd(Config, d.event, "login", true) > 0 then
			notify(s.player, "🪶 " .. ev.name .. " : +" .. Config.PLUMES.login .. " plumes d'événement (connexion du jour).", "claim")
		end
		return ev
	end
	function L15.weekly(s, key, n)
		L15.daySync(s)
		Rewards.weeklyAdd(Config, s.data.weekly, key, n)
	end
	function L15.plume(s, source)
		local ev = L15.daySync(s)
		local got = Rewards.plumeAdd(Config, s.data.event, source, ev ~= nil)
		if got > 0 then
			notify(s.player, "🪶 +" .. got .. " plumes d'événement (" .. s.data.event.p .. ")")
		end
	end
	function L15.onHatch(s, tier)
		s.revealAt, s.revealTier = os.time(), tier
		if Config.tierAtLeast(tier, "fullCine") then
			s.cineUntil = os.clock() + 20 -- grande cinématique d'éclosion côté client : aucun PNJ pendant ce temps
		end
		L15.daySync(s)
		Rewards.bonusEvent(Config, s.data.weekly, today(), s.data.story.ch, L15.questsDone(s) >= 3, { kind = "hatch", tier = tier })
	end
	function L15.onPve(s)
		Lot7.L16.addXp(s, "pve") -- lot 16 : XP du passe de combat (victoire PvE : tour, PNJ, château), décidée par le serveur
		L15.daySync(s)
		Rewards.bonusEvent(Config, s.data.weekly, today(), s.data.story.ch, L15.questsDone(s) >= 3, { kind = "pve" })
		Rewards.weeklyAdd(Config, s.data.weekly, "pve", 1)
		L15.plume(s, "pve")
	end
	-- Type « en forme » de la semaine : +20 % d'attaque en PvE (tour, PNJ). Les types de Battle (Nature) suivent les noms de la rotation (Plante).
	function L15.boostUnits(units)
		local rot = Rewards.rotation(Config, Rewards.weekOf(today()))
		for _, u in ipairs(units) do
			local ty = u.type == "Nature" and "Plante" or u.type
			local mul = Rewards.typeDamage(Config, rot, ty, true)
			if mul ~= 1 then
				u.atk = math.floor(u.atk * mul + 0.5)
			end
		end
	end

	---------------------------------------------------------------- PNJ : inventaire, contexte, emplacement, rencontre
	function L15.inv(s)
		local d = s.data
		local eq, team, pets, seen, teamTiers = {}, {}, {}, {}, {}
		for _, i in ipairs(d.equip) do
			eq[i] = true
		end
		for _, i in ipairs(d.battle.team) do
			team[i] = true
		end
		for i = 1, Config.SLOTS_MAX do
			local sl = d.slots[i]
			if sl and sl.k == "p" then
				local def = false
				for _, e in ipairs(d.battle.pvp.defense) do -- défense PvP = copies : tout pet identique est protégé (prudent)
					if e.p == sl.p and e.s == sl.s and e.m == sl.m then
						def = true
					end
				end
				pets[#pets + 1] = { slot = i, p = sl.p, s = sl.s, m = sl.m, follower = eq[i] == true, team = team[i] == true, defense = def }
				if team[i] and Config.PETS[sl.p] then
					teamTiers[#teamTiers + 1] = Config.PETS[sl.p].tier
				end
			end
		end
		for k in pairs(d.dex) do
			local n = tonumber(k)
			if n then
				seen[n] = true
			end
		end
		return {
			coins = d.coins, pets = pets, seen = seen, avgLevel = 1, teamTiers = teamTiers,
			typeOf = function(p)
				local ty = Battle.SPECIES_TYPE[p]
				return ty == "Nature" and "Plante" or ty
			end,
		}
	end
	local function chased(player)
		for _, g in ipairs(world.guards) do
			if g.target == player and g.st and g.st.state == "chase" then
				return true
			end
		end
		return false
	end
	-- Point d'apparition : à approachRange studs du joueur, sur la place ou un chemin (zone « arena »), jamais dans un territoire ni sur une base, dans la carte.
	function L15.spot(root)
		local B = Config.Map2.bounds
		local px, pz = root.Position.X, root.Position.Z
		local a0 = rnd() * math.pi * 2
		for k = 0, 7 do
			local a = a0 + k * math.pi / 4
			local x, z = px + math.cos(a) * E.approachRange, pz + math.sin(a) * E.approachRange
			local ok = x > B.x0 + 10 and x < B.x1 - 10 and z > B.z0 + 10 and z < B.z1 - 10 and Config.zoneAt(x, z) == "arena"
			for _, pl in ipairs(world.plots) do
				if ok and pl.spawn and (Vector3.new(x, 0, z) - Vector3.new(pl.spawn.Position.X, 0, pl.spawn.Position.Z)).Magnitude < 34 then
					ok = false
				end
			end
			if ok then
				return x, z
			end
		end
		return nil
	end
	-- Contexte F.2 connu du serveur. « flying » = vol d'œuf en cours (appui long sur un nid ou un œuf) ; cinématique = grande éclosion récente.
	function L15.ctx(s, root)
		local zone = Config.zoneAt(root.Position.X, root.Position.Z)
		return {
			sessionStart = s.npcStart, carrying = #s.carry > 0, chased = chased(s.player), inDuel = s.battle ~= nil or s.pvpPending == true,
			inCastle = s.castle ~= nil or serverMode == "castle", inCinematic = os.clock() < (s.cineUntil or 0), flying = holds[s.player] ~= nil,
			inTerritory = zone ~= "arena", pending = L15.book(s).current ~= nil, lastRevealAt = s.revealAt, lastRevealTier = s.revealTier,
		}
	end
	local function offerText(o)
		if o.sub == "buy" then
			return Npc.say(Config, "pip", "offer1", { rarity = tierName(o.getEgg), price = Config.fmt(o.price) })
		elseif o.sub == "dupes" then
			return Npc.say(Config, "pip", "offer2", { r = tierName(o.dupeTier), r2 = tierName(o.getEgg) })
		elseif o.sub == "species" then
			return Npc.say(Config, "nora", "offer", { species = Config.PETS[o.getSpecies.p].name, dupe = Config.PETS[o.take[1].p].name, fee = Config.fmt(o.price) })
		end
		local names = {}
		for _, e in ipairs(o.team or {}) do
			local def = Config.PETS[e.p]
			names[#names + 1] = def and def.name or "?" -- lot 20 : sans emoji de créature
		end
		return "Équipe adverse : " .. table.concat(names, ", ") .. (o.kind == "champion" and " · victoire = Œuf " .. tierName(o.guaranteedEgg) .. " garanti" or "")
	end
	-- Une tentative de rencontre (toutes les 5 s par joueur). Rien n'est consommé si elle échoue (Npc.encounter est atomique).
	function L15.tryEncounter(s)
		local root = getRoot(s.player)
		if not (root and alive(s.player)) then
			return
		end
		local d = s.data
		local now = os.time()
		local okSpawn = Npc.canSpawn(Config, d.npc, now, today(), L15.ctx(s, root))
		if not okSpawn then
			return
		end
		local x, z = L15.spot(root)
		if not x then
			return
		end
		local o = Npc.encounter(Config, d.npc, L15.book(s), s.player.UserId, now, today(), L15.ctx(s, root), L15.inv(s), rnd)
		if not o then
			return
		end
		local def = Config.NPCS[o.npc]
		L15.remote:FireClient(s.player, {
			k = "offer", id = o.id, npc = o.npc, kind = o.kind, name = def.name, emoji = def.emoji, model = o.npc,
			approach = Npc.say(Config, o.npc, "approach"), text = offerText(o), buttons = Config.DIALOGUES[o.npc].buttons,
			view = Npc.view(Config, o, Lot7.Odds), x = x, z = z, seconds = E.offerSeconds,
		})
		tele.log(s.player, "npc_encounter", 1, "_" .. o.npc)
	end
	function L15.tick(s, dt)
		s.npcT = (s.npcT or 0) + dt
		if s.npcT < 5 then
			return
		end
		s.npcT = 0
		L15.daySync(s)
		Npc.sweep(L15.book(s), os.time()) -- le PNJ repart sans pénalité après 60 s (le client le fait disparaître de son côté)
		L15.tryEncounter(s)
	end

	---------------------------------------------------------------- PNJ : réponses du joueur
	local function said(s, npcKey, text, ok)
		L15.remote:FireClient(s.player, { k = "said", npc = npcKey, text = text, ok = ok == true })
	end
	function L15.decline(s, id)
		local ok, res = Npc.decline(Config, s.data.npc, L15.book(s), id, s.player.UserId, os.time())
		if not ok then
			return said(s, nil, MSG[res] or MSG.unknown, false)
		end
		said(s, res.npc, res.gone and (Npc.say(Config, res.npc, "gone") ~= "" and Npc.say(Config, res.npc, "gone") or "Je ne reviendrai pas aujourd'hui. À demain !") or Npc.say(Config, res.npc, "refuse"), true)
	end
	-- Équipe adverse : 3 espèces existantes dont la puissance totale = puissance de l'équipe du joueur x powerMul (U(0,9 ; 1,1), Kaï x1,3).
	function L15.foes(o, mine)
		local pp, fp = 0, 0
		for _, u in ipairs(mine) do
			pp = pp + Battle.power(u)
		end
		for _, e in ipairs(o.team) do
			fp = fp + Battle.power(Battle.unit(Config, { p = e.p, s = 2, m = 1 }))
		end
		local scale = fp > 0 and math.clamp(pp * o.powerMul / fp, 0.2, 20) or 1
		local foes = {}
		for _, e in ipairs(o.team) do
			foes[#foes + 1] = Battle.unit(Config, { p = e.p, s = 2, m = 1 }, scale)
		end
		return foes
	end
	function L15.accept(s, id, confirm2)
		local d, book, now, uid = s.data, L15.book(s), os.time(), s.player.UserId
		local o = book.offers[id]
		if not o or o.userId ~= uid then
			return said(s, nil, MSG.unknown, false)
		end
		if o.kind == "trade" then
			local freed = 0
			for _, t in ipairs(o.take) do
				if t.slot <= cap(s) then
					freed = freed + 1
				end
			end
			if o.getEgg and Rewards.freeSlots(d.slots, cap(s)) + freed + (Lot7.L16.bagCfg(s).EGG_BAG.size - #d.eggBag) < 1 then
				return said(s, o.npc, MSG.bagFull, false)
			end
			local ok, eff = Npc.accept(Config, book, id, uid, now, L15.inv(s), { confirm2 = confirm2 })
			if not ok then
				if eff == "confirm2" then
					return L15.remote:FireClient(s.player, { k = "confirm2", id = id })
				end
				return said(s, o.npc, MSG[eff] or MSG.unknown, false)
			end
			-- effet appliqué EN UNE FOIS (aucune attente entre le retrait et le don) ; l'offre est déjà retirée du carnet : aucun rejeu possible
			d.coins = d.coins + eff.coins
			for _, i in ipairs(eff.take) do
				d.slots[i] = false
			end
			local got = {}
			if eff.species then
				local i = eff.take[1]
				local sp = eff.species
				local odds = Lot7.Odds.forPet(Config, sp.p, sp.s, sp.m)
				d.slots[i] = { k = "p", p = sp.p, s = sp.s, m = sp.m, o = odds, ov = odds and Config.ODDS.version or nil }
				local key = tostring(sp.p)
				if not d.dex[key] then
					d.dex[key] = { n = 0, b = 0 }
					s.species = s.species + 1
					qp(s, "discover", 1)
				end
				d.dex[key].n = d.dex[key].n + 1
				d.dex[key].b = math.max(d.dex[key].b, Config.SIZES[sp.s].mult * Config.MUTS[sp.m].mult)
				got[#got + 1] = Config.PETS[sp.p].name -- lot 20 : sans emoji de créature
			end
			for _, i in ipairs(eff.take) do
				refreshPad(s, i)
			end
			if eff.egg then
				local where = L15.storeEggs(s, { eff.egg }) -- place garantie (vérifiée avant l'acceptation, les emplacements donnés sont libérés)
				got[#got + 1] = "🥚 Œuf " .. tierName(eff.egg) .. ((where and where[1] == "bag") and " (dans ton sac d'œufs)" or "")
			end
			rebuildFollowers(s)
			Npc.noteAccepted(d.npc, eff.npc)
			L15.weekly(s, "npc", 1)
			L15.qk(s, "npcTrade") -- A11 : échange de PNJ conclu (offre déjà retirée du carnet)
			said(s, eff.npc, "Marché conclu ! Tu reçois : " .. table.concat(got, ", ") .. ".", true)
			notify(s.player, "🤝 Échange avec " .. Config.NPCS[eff.npc].name .. " : " .. table.concat(got, ", "), "claim")
			tele.log(s.player, "npc_trade", 1, "_" .. eff.npc)
			sync(s)
			saveSoon(s)
			return
		end
		-- combat (Lina, Bruno) ou Champion errant (Kaï)
		if s.battle or s.castle or s.pvpPending then
			return said(s, o.npc, "Termine d'abord ce que tu fais, je t'attends !", false)
		end
		local mine = battleUnits(s)
		if #mine == 0 then
			-- retour Studio : « Combattre » ne faisait rien sans équipe. Message clair ET ouverture du sélecteur d'équipe (client : BattleUi.openTeam) ; l'offre
			-- reste valable, le bouton « Combattre » du sélecteur la relance. Sans aucun pet : on le dit (rien à choisir).
			if not K8.hasPet(s) then
				return said(s, o.npc, "Il te faut au moins un pet : fais éclore un œuf, puis reviens me voir !", false)
			end
			local def0 = Config.NPCS[o.npc]
			L15.remote:FireClient(s.player, { k = "needTeam", id = id, foe = def0 and (def0.emoji .. " " .. def0.name) or "" })
			return said(s, o.npc, "Choisis d'abord ton équipe (1 à " .. TW.teamSize .. " pets), puis touche « ⚔️ Combattre » !", false)
		end
		if o.kind == "champion" and not Rewards.canStore(Lot7.L16.bagCfg(s), d.slots, cap(s), d.eggBag, 1) then
			return said(s, o.npc, MSG.bagFull, false)
		end
		local ok, acc = Npc.accept(Config, book, id, uid, now, L15.inv(s), {})
		if not ok then
			return said(s, o.npc, MSG[acc] or MSG.unknown, false)
		end
		local foes = L15.foes(acc, mine)
		L15.boostUnits(mine)
		local def = Config.NPCS[acc.npc]
		s.battle = { st = Battle.new(rng:NextInteger(1, 2147483000), mine, foes, { ai = Battle.AI_NPC }), floor = 0, npc = { id = acc.id, key = acc.npc, name = def.emoji .. " " .. def.name }, deadline = os.clock() + TW.turnSeconds }
		L15.remote:FireClient(s.player, { k = "fight", id = acc.id })
		RBattle:FireClient(s.player, { k = "start", floor = 0, foe = def.emoji .. " " .. def.name, npc = true, view = Battle.view(s.battle.st), seconds = TW.turnSeconds })
	end
	-- Fin d'un combat de PNJ (appelé par battleFinish, s.battle déjà vidé). Npc.resolve est à usage unique : la récompense ne peut pas être versée deux fois.
	function L15.fightEnd(s, bt, win)
		local d = s.data
		local ok, out = Npc.resolve(Config, L15.book(s), bt.npc.id, s.player.UserId, os.time(), win)
		local rewards = {}
		local text = ""
		local pickAfter = false
		if ok then
			if out.won then
				L15.onPve(s)
				L15.qk(s, "pveWin", { rewarded = true, units = bt.st.sides[1].units, weekType = Rewards.rotation(Config, Rewards.weekOf(today())).type }) -- A11 : victoire de PNJ (Npc.resolve : une fois)
				local coins = math.floor(math.max(Config.STREAK.coinFloor, income(s) * 300) * (out.rewardMul or 1))
				d.coins = d.coins + coins
				rewards.coins = coins
				local eggT = out.egg
				if not eggT and out.cardEgg and rnd() * 100 < (out.cardPct or 0) then
					eggT = out.cardEgg
				end
				if eggT then
					if L15.storeEggs(s, { eggT }, "g") then -- vitrine : victoire PvE = gagné en jouant
						rewards.egg = eggT
					else
						local c2 = math.floor(Config.eggCoinValue(eggT) * 0.5)
						d.coins = d.coins + c2
						rewards.coins = coins + c2
					end
				end
				text = Npc.say(Config, out.npc, "win")
			else
				-- défaite : rien n'est perdu ; l'XP de pet (PetXp) est versée plus bas, victoire ou défaite
				text = Npc.say(Config, out.npc, "lose", { tip = Npc.tip(Config, { npc = out.npc }) })
			end
			L15.PetXp.addToTeam(d.slots, d.battle.team, L15.PetXp.award("npc", L15.PetXp.combat("npc", out.won, 0), L15.PetXp.boostMul(d, os.time()))) -- lot 12 B : XP de pet (PNJ), seule source d'XP
			if out.won then
				L15.offerPick(s, 0, "npc") -- lot 12 B : 3 cartes (valeurs x0,6) après une victoire contre un PNJ
				rewards.pick = true
				pickAfter = true
			end
			L15.weekly(s, "npc", 1)
			tele.log(s.player, "npc_fight", out.won and 1 or 0, "_" .. out.npc)
		end
		RBattle:FireClient(s.player, { k = "end", win = win, rewards = rewards, best = d.battle.best, floor = 0, npc = true, foe = bt.npc.name, view = Battle.view(bt.st) })
		if pickAfter then
			L15.sendPick(s)
		end
		if text ~= "" then
			said(s, bt.npc.key, text, win)
		end
		RState:FireClient(s.player, snapshot(s))
		saveSoon(s)
	end
	function actions.npcAnswer(s, arg)
		if type(arg) ~= "table" or type(arg.id) ~= "string" or #arg.id > 48 then
			return
		end
		if arg.action == "decline" then
			L15.decline(s, arg.id)
		elseif arg.action == "accept" then
			L15.accept(s, arg.id, arg.confirm2 == true)
		end
	end
	-- « Ne plus être interpellé » : réglage sauvegardé ; l'activer retire aussi l'offre en cours (sans pénalité).
	function actions.npcOff(s, v)
		if type(v) ~= "boolean" then
			return
		end
		s.data.npc.off = v
		if v then
			local book = L15.book(s)
			if book.current then
				book.offers[book.current] = nil
				book.current = nil
			end
			L15.remote:FireClient(s.player, { k = "clear" })
		end
		notify(s.player, v and "🤫 Les PNJ ne t'interpelleront plus (réglage dans Plus)." or "👋 Les PNJ peuvent de nouveau t'interpeller.")
		sync(s)
	end

	---------------------------------------------------------------- Série de 7 jours, sac d'œufs, quêtes bonus et de la semaine, plumes
	local STREAK_MSG = {
		done = "🔥 Série déjà réclamée aujourd'hui : reviens demain !", rescue = "🔥 Ta série va se perdre : choisis comment la sauver (menu Bonus).",
		noQuest = "🔥 Termine d'abord les 3 missions du jour pour sauver ta série gratuitement.", noProduct = "🔥 Le sauvetage payant a déjà servi cette semaine.",
		bagFull = "🔥 Ta base et ton sac d'œufs sont pleins : libère une place, ta récompense t'attend (rien n'est perdu).",
	}
	-- Réclame la série du jour. how : nil, "quest", "reset" (client) ou "product" (reçu StreakRestore vérifié). Retourne (true) ou (false, code).
	function L15.streakClaim(s, how)
		if s.streakBusy then
			return false, "busy"
		end
		s.streakBusy = true
		local d = s.data
		local g = { daily = d.daily, streak = d.streak, grace = d.grace }
		local ctx = { income = income(s), vip = s.passes.VipBase == true, questsDone = L15.questsDone(s), slots = d.slots, cap = cap(s), bag = d.eggBag, mkEgg = L15.mkEgg(s, how == "product" and "r" or "g") } -- vitrine : série sauvée par le produit payant StreakRestore = "r"
		local before = {}
		for i = 1, cap(s) do
			before[i] = not d.slots[i]
		end
		local ok, res = Rewards.streakClaim(Lot7.L16.bagCfg(s), g, today(), how, ctx)
		s.streakBusy = nil
		if not ok then
			if how ~= "product" then
				notify(s.player, STREAK_MSG[res] or STREAK_MSG.done, "refuse")
				sync(s)
			end
			return false, res
		end
		d.daily, d.streak = g.daily, g.streak
		for i = 1, cap(s) do
			if before[i] and d.slots[i] then
				refreshPad(s, i)
			end
		end
		local gr, bits = res.grant, {}
		if gr.coins > 0 then
			d.coins = d.coins + gr.coins
			bits[#bits + 1] = "🪙 " .. Config.fmt(gr.coins)
		end
		for _, t in ipairs(gr.eggs) do
			bits[#bits + 1] = "🥚 Œuf " .. tierName(t)
		end
		if gr.luck then
			d.luckUntil = math.max(os.time(), d.luckUntil) + gr.luck.minutes * 60
			bits[#bits + 1] = "🧪 Potion de chance " .. gr.luck.minutes .. " min"
		end
		if gr.boost then
			d.xp2Until = math.max(os.time(), d.xp2Until) + gr.boost.minutes * 60
			bits[#bits + 1] = "📜 XP x" .. gr.boost.mul .. " " .. gr.boost.minutes .. " min"
		end
		if gr.fragments > 0 then
			d.puzzle.fragments = d.puzzle.fragments + gr.fragments
			bits[#bits + 1] = "🧩 +" .. gr.fragments .. " fragment du Grand Œuf"
		end
		local bagged = false
		for _, w in ipairs(res.where or {}) do
			bagged = bagged or w == "bag"
		end
		notify(s.player, "🔥 Série jour " .. res.day .. "/7" .. (res.state == "grace" and " (jour de grâce utilisé)" or "") .. " : " .. table.concat(bits, " · ") .. (bagged and " (œuf rangé dans ton sac)" or ""), res.day == #Config.STREAK.days and "calendar_milestone" or "calendar_claim")
		tele.log(s.player, "streak_claim", res.day, "_" .. tostring(res.state))
		sync(s)
		saveSoon(s)
		return true
	end
	function actions.bagPlace(s)
		local d = s.data
		local ok, tier, i = Rewards.bagTake(d.slots, cap(s), d.eggBag, L15.mkEgg(s, nil, "take"))
		if not ok then
			notify(s.player, tier == "empty" and "🎒 Ton sac d'œufs est vide." or "🎒 Ta base est pleine : libère un emplacement pour poser l'œuf.", "refuse")
			return
		end
		refreshPad(s, i)
		notify(s.player, "🎒 Œuf " .. tierName(tier) .. " posé dans ta base.", "claim")
		sync(s)
	end
	local function eggsText(gr)
		local bits = {}
		for _, t in ipairs(gr.eggs) do
			bits[#bits + 1] = "Œuf " .. tierName(t)
		end
		return table.concat(bits, ", ")
	end
	local function store(s, og) -- og : origine des œufs posés (vitrine) ; quêtes bonus / de la semaine et plumes d'événement = "g"
		local before = {}
		for i = 1, cap(s) do
			before[i] = not s.data.slots[i]
		end
		return { slots = s.data.slots, cap = cap(s), bag = s.data.eggBag, mkEgg = L15.mkEgg(s, og) }, before
	end
	local function refreshFilled(s, before)
		for i = 1, cap(s) do
			if before[i] and s.data.slots[i] then
				refreshPad(s, i)
			end
		end
	end
	function actions.bonusClaim(s)
		L15.daySync(s)
		local st, before = store(s, "g")
		local ok, gr = Rewards.bonusClaim(Lot7.L16.bagCfg(s), s.data.weekly, today(), s.data.story.ch, st)
		if not ok then
			notify(s.player, gr == "claimed" and "⭐ Quête bonus déjà réclamée aujourd'hui." or (gr == "bagFull" and MSG.bagFull or "⭐ Quête bonus pas encore terminée."), "refuse")
			return
		end
		refreshFilled(s, before)
		notify(s.player, "⭐ Quête bonus : " .. eggsText(gr), "claim")
		sync(s)
		saveSoon(s)
	end
	function actions.weeklyClaim(s, which)
		if which ~= 5 and which ~= 7 then
			return
		end
		L15.daySync(s)
		local st, before = store(s, "g")
		local ok, gr = Rewards.weeklyClaim(Lot7.L16.bagCfg(s), s.data.weekly, which, st)
		if not ok then
			notify(s.player, gr == "claimed" and "📆 Récompense de la semaine déjà réclamée." or (gr == "bagFull" and MSG.bagFull or "📆 Pas encore assez de quêtes de la semaine terminées."), "refuse")
			return
		end
		refreshFilled(s, before)
		local sx = (gr.seasonXp or 0) > 0 and Lot7.L16.addXp(s, "weekly") or nil -- lot 16 : quêtes de la semaine 7/7 -> XP du passe de combat (remplace l'ancien seasonXp)
		notify(s.player, "📆 Quêtes de la semaine " .. which .. "/7 : " .. eggsText(gr) .. ((sx and sx.gained > 0) and (" + " .. sx.gained .. " XP de passe de combat") or ""), "claim")
		sync(s)
		saveSoon(s)
	end
	function actions.plumeBuy(s)
		local ev = L15.daySync(s)
		local st, before = store(s, "g")
		local ok, t = Rewards.plumeBuyExclusive(Lot7.L16.bagCfg(s), s.data.event, ev ~= nil, st, Lot7.L16.openEv(os.time()))
		if not ok then
			local m = { inactive = "🪶 Aucun événement en cours.", limit = "🪶 Tu as déjà obtenu le maximum d'Œufs Exclusifs de cet événement.", plumes = "🪶 Il te faut " .. Config.PLUMES.exclusiveCost .. " plumes d'événement.",
				notLive = "🪶 L'Œuf Exclusif arrive bientôt : garde tes plumes pour cet événement.", closed = "🪶 Aucune espèce Exclusif n'est disponible pendant cet événement : garde tes plumes.", bagFull = MSG.bagFull }
			notify(s.player, m[t] or m.inactive, "refuse")
			return
		end
		refreshFilled(s, before)
		notify(s.player, "🪶 Œuf " .. tierName(t) .. " obtenu contre " .. Config.PLUMES.exclusiveCost .. " plumes !", "jackpot_rare")
		sync(s)
		saveSoon(s)
	end
	-- Vue envoyée au client (snapshot) : série, récompenses des 7 jours, sac, quêtes bonus et de la semaine, événements, rotation, réglage PNJ.
	function L15.view(s)
		local d, t = s.data, today()
		L15.daySync(s)
		local plan = Rewards.streakPlan(Config, { daily = d.daily, streak = d.streak, grace = d.grace }, t, { questsDone = L15.questsDone(s) })
		local days = {}
		for i = 1, #Config.STREAK.days do
			local gr = Rewards.streakReward(Config, i, d.grace.weeks, income(s), s.passes.VipBase == true)
			days[i] = { eggs = gr.eggs, coins = gr.coins, luck = gr.luck and gr.luck.minutes or nil, boost = gr.boost and gr.boost.minutes or nil, fragments = gr.fragments, mythic = gr.mythicWeek }
		end
		local q = Rewards.bonusQuest(Config, t, d.story.ch)
		local bq = (type(d.weekly.bq) == "table" and d.weekly.bq.d == t) and d.weekly.bq or { prog = 0, claimed = false }
		local themes = {}
		for i, th in ipairs(Config.QUESTS.weekly.themes) do
			themes[i] = { text = th.text, prog = d.weekly.prog[i], goal = th.goal }
		end
		local act = Rewards.activeEvents(Config, os.time())
		local rot = Rewards.rotation(Config, Rewards.weekOf(t))
		local exIdx = Rewards.tierIdx(Config, Config.PLUMES.exclusiveName)
		return {
			streak = { state = plan.state, day = plan.day, missed = plan.missed, streak = plan.streak, canQuest = plan.canQuest == true, canProduct = plan.canProduct == true and Config.purchasable(Config.PRODUCTS.StreakRestore), lost = plan.lost, weeks = d.grace.weeks, graceFree = not (d.grace.week == Rewards.weekOf(t) and d.grace.used >= 1) },
			days = days, bag = #d.eggBag, bagMax = Lot7.L16.bagCfg(s).EGG_BAG.size, questsDone = L15.questsDone(s),
			bonus = { text = q.text, prog = math.min(bq.prog, q.goal), goal = q.goal, egg = q.egg, unlocked = L15.questsDone(s) >= 3, claimed = bq.claimed == true },
			weekly = { themes = themes, done = Rewards.weeklyDone(Config, d.weekly), c5 = d.weekly.c5, c7 = d.weekly.c7 },
			ev = { weekend = act.weekend, golden = act.golden, limited = act.limited and act.limited.name or nil, plumes = d.event.p, got = d.event.x, cost = Config.PLUMES.exclusiveCost, max = Config.PLUMES.maxExclusivePerEvent, exclusiveLive = exIdx ~= nil and Config.tierLive(exIdx) },
			rot = { type = rot.type, featured = rot.featured },
			npcOff = d.npc.off == true,
		}
	end

	---------------------------------------------------------------- Modèles : PNJ publiés aux clients, calendrier mural, décor d'événement
	function L15.publishNpc(assets)
		local n = 0
		pcall(function()
			local folder = ReplicatedStorage:FindFirstChild("NpcTemplates") or Instance.new("Folder")
			folder.Name = "NpcTemplates"
			for key in pairs(Config.Assets.models.npc) do
				local clone = key ~= "raven" and assets.cloneModel("npc", key) or nil -- lot 19 : le corbeau (serveur seul) n'est pas un PNJ publié
				if clone then
					local old = folder:FindFirstChild(key)
					if old then
						old:Destroy()
					end
					clone.Name = key
					for _, dd in ipairs(clone:GetDescendants()) do
						if dd:IsA("BasePart") then
							dd.Anchored, dd.CanCollide, dd.CanQuery, dd.CanTouch = true, false, false, false
						end
					end
					clone.Parent = folder
					n = n + 1
				end
			end
			folder.Parent = ReplicatedStorage
		end)
		return n
	end
	-- Angle (degrés) qui tourne la face avant (-Z) d'un modèle posé en (x, z) vers le point (tx, tz) (sans math.atan2).
	local function faceDeg(x, z, tx, tz)
		local dx, dz = x - tx, z - tz
		local r = math.sqrt(dx * dx + dz * dz)
		if r < 1e-3 then
			return 0
		end
		local a = math.acos(math.clamp(dz / r, -1, 1))
		return math.deg(dx < 0 and -a or a)
	end
	-- Calendrier mural (hub.calendar) à côté du kiosque, tourné vers la place ; prompt « Calendrier » validé par Kiosk.handle (même action que le kiosque).
	function L15.placeCalendar(assets)
		if not K8.world or K8.world:FindFirstChild("CalendarBoard") then
			return false
		end
		local model = assets.cloneModel("hub", "calendar")
		if not model then
			return false
		end
		local K, B, P = Config.Map2.kiosk, Config.CALENDAR_BOARD, Config.Map2.plaza
		local x, z = K.x + B.dx, K.z + B.dz
		model.Name = "CalendarBoard"
		if not assets.place(model, x, z, faceDeg(x, z, P.x, P.z), B.height, K8.world) then
			return false
		end
		local part = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
		if part then
			local pr = Instance.new("ProximityPrompt")
			pr.Name = "KioskPrompt_calendarBoard"
			pr.ActionText, pr.ObjectText, pr.HoldDuration, pr.MaxActivationDistance, pr.RequiresLineOfSight = "Calendrier", "📅 Calendrier des œufs", 0, 12, false
			pr:SetAttribute("KioskAction", "calendar")
			CollectionService:AddTag(pr, "KioskPrompt")
			pr.Parent = part
		end
		return true
	end
	-- Décor de l'événement limité du jour (EVENTS_CAL) : modèle Blender ou repli procédural ; retiré à la fin de l'événement. force = reconstruire.
	function L15.placeEventDecor(force)
		if not K8.world then
			return
		end
		local ev = Rewards.limitedEvent(Config, today())
		local key = ev and ev.decor or ""
		if L15.decorKey == key and not force then
			return
		end
		L15.decorKey = key
		local old = K8.world:FindFirstChild("EventDecor")
		if old then
			old:Destroy()
		end
		if not ev then
			return
		end
		local folder = Instance.new("Folder")
		folder.Name = "EventDecor"
		folder.Parent = K8.world
		local spot, mk = Config.EVENT_DECOR_SPOT, Config.EVENT_DECOR[key]
		local model = mk and L15.assets and L15.assets.cloneModel("event", mk)
		if model and L15.assets.place(model, spot.x, spot.z, faceDeg(spot.x, spot.z, 0, 0), spot.height, folder) then
			return
		end
		local ball = Instance.new("Part") -- repli procédural : une grosse boule aux couleurs de l'événement et son nom
		ball.Name = "EventDecorFallback"
		ball.Shape = Enum.PartType.Ball
		ball.Size = Vector3.new(6, 6, 6)
		ball.Anchored, ball.CanCollide = true, false
		ball.Material = Enum.Material.SmoothPlastic
		ball.Color = ev.id == "halloween" and Color3.fromRGB(255, 140, 30) or (ev.id == "xmas" and Color3.fromRGB(40, 160, 70) or Color3.fromRGB(255, 170, 220))
		ball.Position = Vector3.new(spot.x, 3, spot.z)
		ball.Parent = folder
		local bb = Instance.new("BillboardGui")
		bb.Size, bb.StudsOffset, bb.MaxDistance = UDim2.fromOffset(220, 40), Vector3.new(0, 5, 0), 80
		bb.Parent = ball
		local lbl = Instance.new("TextLabel")
		lbl.Size, lbl.BackgroundTransparency, lbl.Text, lbl.TextScaled, lbl.Font, lbl.TextColor3 = UDim2.fromScale(1, 1), 1, "🎉 " .. ev.name, true, Enum.Font.GothamBold, Color3.new(1, 1, 1)
		lbl.TextStrokeTransparency = 0.3 -- polish : blanc lisible sur le ciel clair
		lbl.Parent = bb
		local cap = Instance.new("UITextSizeConstraint")
		cap.MaxTextSize, cap.MinTextSize = 24, 10
		cap.Parent = lbl
	end
	L15.placeEventDecor(false)
	task.spawn(function()
		while true do
			task.wait(600)
			pcall(L15.placeEventDecor, false)
		end
	end)
end

function actions.ravenList(s)
	return Lot7.ravenList(s)
end
function actions.ravenGo(s, arg)
	return Lot7.ravenGo(s, arg)
end
function actions.setBlockRavens(s, v)
	return Lot7.setBlockRavens(s, v)
end

---------------------------------------------------------------- Lot 7 : Corbeau chipeur, bonus serveur, PolicyService
-- Tout est décidé ICI, par le serveur : le client n'envoie que des intentions (ravenList, ravenGo { u, i }, setBlockRavens), jamais un contexte. Les règles pures sont dans
-- Raven.lua (canLaunch, settle, compensation...), testées une par une ; ce bloc construit les contextes d'après les sessions et applique les décisions.
do
	local RV = Config.REMOTE_STEAL
	local flights = {} -- [Player voleur] = vol en cours (un seul par voleur)
	local bySlot = {} -- [Player victime] = { [emplacement] = vol } : un seul corbeau par œuf
	local ravensFolder = Instance.new("Folder")
	ravensFolder.Name = "Ravens"
	ravensFolder.Parent = workspace

	local MSG = {
		invalid = "🐦 Cible invalide.", self = "🐦 Tu ne peux pas viser ta propre base.", noToken = "🐦 Tu n'as plus de jeton de corbeau (Bonus > Corbeau chipeur).",
		alreadyFlying = "🐦 Ton corbeau est déjà en vol.", dailyLimit = "🐦 Limite atteinte : " .. RV.dailyMax .. " vols à distance réussis par jour.",
		castle = "🐦 Pas de corbeau dans le mode Château.", newbie = "🐣 Protection débutant : pas de corbeau pour toi, ni contre toi.",
		tooYoung = "🐦 Le corbeau demande " .. RV.minPlayMinutes .. " min de jeu à toi et " .. RV.victimMinMinutes .. " min à ta cible.",
		accountAge = "🐦 Le corbeau demande un compte Roblox de " .. RV.minAccountAgeDays .. " jours au moins, pour toi comme pour ta cible.", recentlyStolen = "🛡 Cet œuf vient d'être volé par un corbeau : il est protégé un moment.", noSlot = "🐦 Libère un emplacement dans ta base d'abord.",
		levelGap = "🐦 Cette base est trop petite pour ton corbeau.", victimShield = "🛡 Cette base est protégée pour l'instant.", victimCooldown = "🛡 Cette base a déjà reçu un corbeau récemment.",
		grace = "🛡 Ce joueur vient d'arriver : ses œufs sont protégés.", doorClosed = "🔒 La porte de cette base est fermée : reviens dans quelques secondes.",
 friendBlocked = "🐦 Ce joueur refuse les corbeaux de ses amis.", notEgg = "🐦 Il faut un œuf en incubation.",
		tier = "🐦 Cet œuf est trop rare pour un corbeau.", eggShield = "🛡 Cet œuf est encore protégé.", tooLate = "🐦 Cet œuf éclôt trop bientôt.",
		targeted = "🐦 Un corbeau vise déjà cet œuf.", gone = "🐦 Joueur ou œuf introuvable.", busy = "🐦 Patiente un instant.", cooldown = "🐦 Ton corbeau se repose : encore quelques secondes.",
	}

	local function inCastleMode(s)
		return s.castle ~= nil or serverMode == "castle"
	end
	local function rollDaily(d)
		d.raven.day, d.raven.n = Raven.rollDaily(d.raven.day, d.raven.n, os.time())
	end
	function Lot7.ravenLeft(s) -- vols à distance restants aujourd'hui (sans modifier le profil)
		local _, n = Raven.rollDaily(s.data.raven.day, s.data.raven.n, os.time())
		return math.max(0, RV.dailyMax - n)
	end
	function Lot7.serverBuffs()
		return { luck = math.max(0, math.floor(Lot7.luckUntil - os.time())), luckBy = Lot7.luckBy }
	end

	-- Journal serveur : print + DataStore RavenLog (en arrière-plan, jamais bloquant). File BORNÉE (Config.REMOTE_STEAL.logQueueMax : au-delà, la plus ancienne entrée est jetée avec un
	-- avertissement) vidée par UN seul travailleur, par lots de logBatch entrées ; Data.logRavenBatch réessaie un nombre borné de fois, un lot définitivement échoué est abandonné (journal
	-- de secours : les warn/print serveur). Un DataStore lent ou en panne ne peut donc ni bloquer le jeu ni faire grossir la mémoire.
	local logQueue, logWorker = {}, false
	Lot7.logDropped = 0
	function Lot7.logPending()
		return #logQueue + (logWorker and 1 or 0)
	end
	local function pumpLog()
		if logWorker then
			return
		end
		logWorker = true
		task.spawn(function()
			while #logQueue > 0 do
				local batch = {}
				while #logQueue > 0 and #batch < RV.logBatch do
					batch[#batch + 1] = table.remove(logQueue, 1)
				end
				local ok, res = pcall(Data.logRavenBatch, batch)
				if not (ok and res) then
					Lot7.logDropped += #batch
					K8.warn("Raven", "journal : lot de " .. #batch .. " entrée(s) abandonné après essais (" .. tostring(res) .. ")")
				end
			end
			logWorker = false
		end)
	end
	function Lot7.logEnqueue(entry)
		if #logQueue >= RV.logQueueMax then
			table.remove(logQueue, 1)
			Lot7.logDropped += 1
			K8.warn("Raven", "journal : file pleine (" .. RV.logQueueMax .. "), entrée la plus ancienne jetée")
		end
		logQueue[#logQueue + 1] = entry
		pumpLog()
	end
	local function logEvent(f, result)
		K8.log(string.format("[Raven] %s (%d) -> %s (%d) : œuf %s, résultat %s", f.thiefName, f.thiefId, f.victimName, f.victimId, Config.TIERS[f.tier].name, result))
		Lot7.logEnqueue({ thief = f.thiefId, thiefName = f.thiefName, victim = f.victimId, victimName = f.victimName, tier = f.tier, result = result, at = os.time() })
	end

	-- Amitié (appel réseau, avec cache de 5 min par session). Échec = considéré ami : le refus de la victime est respecté (repli prudent).
	local function friendsWith(s, other)
		s.friendCache = s.friendCache or {}
		local c = s.friendCache[other.UserId]
		if c and os.clock() - c.t < 300 then
			return c.v
		end
		local ok, res = pcall(function()
			return s.player:IsFriendsWith(other.UserId)
		end)
		local v = (not ok) or res == true
		s.friendCache[other.UserId] = { v = v, t = os.clock() }
		return v
	end

	-- Ancienneté du compte en jours : valeur d'origine incertaine (propriété Roblox) -> nombre ou 0 (refusé).
	local function ageDays(player)
		local ok, a = pcall(function()
			return player.AccountAge
		end)
		return (ok and type(a) == "number" and a == a) and a or 0
	end
	-- CONTEXTES de Raven.canLaunch : construits ICI d'après les sessions (aucun champ ne vient du client).
	local function thiefCtx(s)
		rollDaily(s.data)
		return { userId = s.player.UserId, tokens = s.data.tokens.remoteSteal, level = s.baseLevel or 1, playMinutes = s.data.played / 60, freeSlot = freeSlot(s) ~= nil,
			dailyDone = s.data.raven.n, flying = flights[s.player] ~= nil, newbie = isNewbie(s), inCastle = inCastleMode(s), accountAgeDays = ageDays(s.player) }
	end
	local function victimCtx(vs, friend)
		local doorLeft = (vs.lockUntil or 0) - os.clock() -- vague 1 (A2-E1) : porte fermée = aucun corbeau (lockUntil est en os.clock, converti en os.time)
		return { userId = vs.player.UserId, level = vs.baseLevel or 1, playMinutes = vs.data.played / 60, newbie = isNewbie(vs), inCastle = inCastleMode(vs), graceUntil = vs.graceUntil or 0,
			doorUntil = doorLeft > 0 and (os.time() + math.ceil(doorLeft)) or 0,
			shieldUntil = vs.data.raven.sh, ravenCooldownUntil = vs.data.raven.cd, friendOfThief = friend == true, blockFriendRavens = vs.data.settings.blockFriendRavens == true, accountAgeDays = ageDays(vs.player) }
	end
	local function eggCtx(vs, i)
		local sl = vs.data.slots[i]
		if i > cap(vs) or type(sl) ~= "table" or sl.k ~= "e" then
			return nil
		end
		return { tier = sl.t, incubating = true, eggShieldUntil = sl.shield or 0, endsAt = sl.ends, rvAt = type(sl.rvAt) == "number" and sl.rvAt or nil }
	end

	function Lot7.addLog(vs, name, tier, kind)
		Raven.logPush(vs.data.stealLog, { n = string.sub(tostring(name), 1, 24), t = tier, at = os.time(), k = kind }, RV.logMax)
	end
	-- Vol PHYSIQUE subi : journal et bouclier post-vol de 5 min (il protège contre les corbeaux ; le vol physique garde ses propres règles).
	function Lot7.onPhysicalSteal(vs, thiefName, tier)
		Lot7.addLog(vs, thiefName, tier, "p")
		vs.data.raven.sh = math.max(vs.data.raven.sh, os.time() + RV.postStealShield)
	end

	---------------------------------------------------------------- Oiseau
	local function lerpPos(a, b, u)
		return a.x + (b.x - a.x) * u, a.y + (b.y - a.y) * u, a.z + (b.z - a.z) * u
	end
	local function placeBird(bird, x, y, z, ax, ay, az)
		local dx, dy, dz = ax - x, ay - y, az - z
		if dx * dx + dy * dy + dz * dz < 1e-4 then
			bird:PivotTo(CFrame.new(x, y, z))
		else
			bird:PivotTo(CFrame.lookAt(Vector3.new(x, y, z), Vector3.new(ax, ay, az)))
		end
	end
	local function moveBird(f, now)
		local bird = f.bird
		if not (bird and bird.Parent) then
			return
		end
		local t = (now - f.t0) / RV.flightSeconds
		local x, y, z = Raven.birdPos(f.from, f.to, t, 0.3)
		local ax, ay, az = Raven.birdPos(f.from, f.to, math.min(1, t + 0.06), 0.3)
		placeBird(bird, x, y, z, ax, ay, az)
		f.flap = not f.flap
		Builder.ravenFlap(bird, f.flap)
	end
	-- Départ après le vol (réussi : vers la base du voleur ; chassé : loin). Temporaire et borné : l'oiseau est TOUJOURS détruit à la fin.
	local function depart(bird, from, to, secs)
		if not bird then
			return
		end
		task.spawn(function()
			local t0, flap = os.clock(), false
			while bird.Parent and os.clock() - t0 < secs do
				local u = math.min(1, (os.clock() - t0) / secs)
				local x, y, z = lerpPos(from, to, u)
				placeBird(bird, x, y, z, to.x, to.y, to.z)
				flap = not flap
				Builder.ravenFlap(bird, flap)
				task.wait(0.1)
			end
			pcall(function()
				bird:Destroy()
			end)
		end)
	end

	---------------------------------------------------------------- Fin d'un vol
	local function release(f)
		flights[f.thief.player] = nil
		local list = bySlot[f.victim.player]
		if list then
			list[f.slot] = nil
			if next(list) == nil then
				bySlot[f.victim.player] = nil
			end
		end
	end
	local function refund(f)
		if f.refunded then
			return -- jamais deux fois
		end
		f.refunded = true
		local tk = f.thief.data.tokens
		tk.remoteSteal = math.min(RV.tokenMax, tk.remoteSteal + 1) -- le jeton en vol est compté dans le plafond d'achat : jamais perdu
	end

	local function finish(f, decision, reason)
		release(f) -- d'abord : plus aucun état partagé ne dépend de ce vol, même si la suite lève une erreur
		local s, vs = f.thief, f.victim
		local bird = f.bird
		f.bird = nil
		local result = decision == "aborted" and ("aborted:" .. reason) or decision
		if decision == "success" then
			local now = os.time()
			local rem = math.max(0, f.ref.ends - now)
			local ti = freeSlot(s)
			local rvv = vs.data.raven
			rvv.icDay, rvv.ic = Raven.rollDaily(rvv.icDay, rvv.ic, now) -- indemnités reçues aujourd'hui (jour UTC)
			local comp = Raven.indemnity(Config, f.tier, f.ref.rv == true, rvv.ic) -- 0 si l'œuf est non indemnisable ; plafonné par jour et par victime (lot 7b)
			-- 1. données (opérations de table seulement : rien ne peut échouer à mi-chemin)
			s.data.slots[ti] = { k = "e", t = f.tier, ends = now + rem, shield = now + shieldTime(s), nst = f.ref.nst, rv = true, rvAt = now, og = f.ref.og, fx = f.ref.fx } -- lot 18 : fx suit l'œuf ; temps restant conservé, bouclier d'œuf normal ; marqué : plus jamais indemnisé, pas de revol avant 20 min
			vs.data.slots[f.slot] = false
			vs.data.coins += comp
			rvv.ic += comp
			Lot7.compPaid += comp -- compteur de session (tests, journal)
			vs.data.raven.cd = now + RV.victimCooldown
			vs.data.raven.sh = math.max(vs.data.raven.sh, now + RV.postStealShield)
			rollDaily(s.data)
			s.data.raven.n += 1 -- compte aux 3 vols par jour ; ne compte PAS dans `stolen` ni dans les quêtes de vol (classement)
			Lot7.addLog(vs, f.thiefName, f.tier, "r")
			-- 2. visuels et messages (un échec ici ne défait pas le vol)
			local okV, errV = pcall(function()
				local pad = vs.plot.pads[f.slot].part
				refreshPad(vs, f.slot)
				refreshPad(s, ti)
				Builder.flyEgg(f.tier, pad.Position + Vector3.new(0, 2, 0), s.player.UserId)
				local tp = s.plot.pads[ti].part.Position
				depart(bird, f.to, { x = tp.X, y = tp.Y + 9, z = tp.Z }, 2)
				bird = nil
			end)
			if not okV then
				K8.warn("Raven", "visuels : " .. tostring(errV))
			end
			if bird then
				pcall(function()
					bird:Destroy()
				end)
			end
			local tn = Config.TIERS[f.tier].name
			notify(vs.player, "🐦 Le corbeau de " .. f.thiefName .. " a emporté ton œuf " .. tn .. ". " .. (comp > 0 and ("Tu reçois 🪙 " .. Config.fmt(comp)) or "Pas d'indemnité (œuf non indemnisable ou plafond du jour atteint)") .. " et " .. math.floor(RV.postStealShield / 60) .. " min à l'abri des corbeaux.", "caught")
			notify(s.player, "🐦 Ton corbeau rapporte un œuf " .. tn .. " de " .. f.victimName .. " ! (temps restant conservé)", "steal")
		else
			refund(f) -- chassé ou annulé : jeton rendu, sans remboursement Robux
			if bird then
				if decision == "chased" then
					depart(bird, f.to, { x = f.to.x + 40, y = f.to.y + 30, z = f.to.z }, 1.5)
				else
					pcall(function()
						bird:Destroy()
					end)
				end
			end
			if decision == "chased" then
				notify(s.player, "🐦 " .. f.victimName .. " a chassé ton corbeau. Jeton rendu.", "refuse")
				notify(vs.player, "🐦 Tu as chassé le corbeau de " .. f.thiefName .. " !", "claim")
			elseif reason == "victimGone" then
				notify(s.player, "🐦 " .. f.victimName .. " a quitté la partie : ton corbeau rentre. Jeton rendu.")
			elseif reason == "eggGone" then
				notify(s.player, "🐦 L'œuf n'est plus là (éclos ou volé) : ton corbeau rentre. Jeton rendu.")
			elseif reason == "thiefGone" then
				notify(vs.player, "🐦 Le corbeau de " .. f.thiefName .. " est reparti.")
			elseif reason == "castle" then
				notify(s.player, "🐦 Un des deux joueurs est entré au Château : ton corbeau rentre. Jeton rendu.")
				notify(vs.player, "🐦 Le corbeau de " .. f.thiefName .. " est reparti.")
			elseif reason == "newbie" then
				notify(s.player, "🐣 Protection débutant : ton corbeau rentre. Jeton rendu.")
			elseif reason == "door" then
				notify(s.player, "🔒 " .. f.victimName .. " a fermé sa porte : ton corbeau rentre. Jeton rendu.")
				notify(vs.player, "🔒 Ta porte fermée a arrêté le corbeau de " .. f.thiefName .. " !", "claim")
			elseif reason == "shutdown" then
				notify(s.player, "🐦 Le serveur ferme : ton corbeau rentre. Jeton rendu.")
			else
				K8.warn("Raven", "vol interrompu : " .. tostring(reason)) -- code technique dans la Sortie seulement, jamais affiché au joueur
				notify(s.player, "🐦 Le vol a échoué. Jeton rendu.", "refuse")
			end
		end
		RRaven:FireClient(vs.player, "end", { slot = f.slot, result = result })
		if sessions[s.player] == s and not s.leaving then
			RRaven:FireClient(s.player, "end", { slot = f.slot, result = result })
		end
		logEvent(f, result)
		if sessions[s.player] == s then
			sync(s)
		end
		if sessions[vs.player] == vs then
			sync(vs)
		end
	end

	local function worldOf(f, now)
		local s, vs = f.thief, f.victim
		local sl = vs.data.slots[f.slot]
		local still = sl == f.ref and type(sl) == "table" and sl.k == "e"
		local t = os.time()
		return { thiefHere = sessions[s.player] == s and not s.leaving, victimHere = sessions[vs.player] == vs and not vs.leaving, eggStill = still, eggLeft = still and (sl.ends - t) or 0,
			chased = f.chased, shielded = vs.data.raven.sh > t, thiefFreeSlot = freeSlot(s) ~= nil, now = now, endsAt = f.endsAt,
			inCastle = inCastleMode(s) or inCastleMode(vs), newbie = isNewbie(s) or isNewbie(vs), doorClosed = (vs.lockUntil or 0) > os.clock() } -- château et protection débutant relus à chaque pas (lot 7b) ; vague 1 : porte
	end

	local function step()
		local now = os.clock()
		local list = {}
		for _, f in pairs(flights) do
			list[#list + 1] = f
		end
		for _, f in ipairs(list) do
			local ok, err = pcall(function()
				local decision, reason = Raven.settle(worldOf(f, now))
				if decision == "pending" and now > f.endsAt + 5 then
					decision, reason = "aborted", "timeout" -- filet de sécurité : un vol ne reste jamais bloqué
				end
				if decision == "pending" then
					moveBird(f, now)
				else
					finish(f, decision, reason)
				end
			end)
			if not ok then
				K8.warn("Raven", tostring(err))
				if flights[f.thief.player] == f then
					pcall(finish, f, "aborted", "error")
					flights[f.thief.player] = nil
				end
			end
		end
	end
	task.spawn(function()
		while true do
			task.wait(0.1)
			if next(flights) then
				step()
			end
		end
	end)

	-- Départ d'un joueur : tout vol qui le concerne est annulé AVANT sa sauvegarde (le jeton du voleur lui est rendu dans son profil).
	function Lot7.onLeave(s)
		local list = {}
		for _, f in pairs(flights) do
			if f.thief == s or f.victim == s then
				list[#list + 1] = f
			end
		end
		for _, f in ipairs(list) do
			pcall(finish, f, "aborted", f.thief == s and "thiefGone" or "victimGone")
		end
		flights[s.player] = nil
		bySlot[s.player] = nil
		s.friendCache, s.priv = nil, nil
	end
	-- Fermeture du serveur (BindToClose, AVANT les sauvegardes) : tout vol en cours est annulé et son jeton rendu dans le profil, qui est sauvegardé juste après.
	function Lot7.abortAll()
		local list = {}
		for _, f in pairs(flights) do
			list[#list + 1] = f
		end
		for _, f in ipairs(list) do
			local ok, err = pcall(finish, f, "aborted", "shutdown")
			if not ok then
				K8.warn("Raven", "abortAll : " .. tostring(err))
				release(f)
				refund(f) -- repli : le jeton est rendu quoi qu'il arrive (sans effet s'il l'a déjà été)
			end
		end
	end
	function Lot7.flightCount()
		local n, m = 0, 0
		for _ in pairs(flights) do
			n += 1
		end
		for _, l in pairs(bySlot) do
			for _ in pairs(l) do
				m += 1
			end
		end
		return n, m, #ravensFolder:GetChildren()
	end

	-- Audit 2 (B3) : { [emplacement] = vol } des corbeaux en vol vers les œufs de ce joueur (lu par l'échange : ces œufs ne sont pas proposables).
	function Lot7.ravenSlots(player)
		return bySlot[player]
	end

	-- La victime touche son œuf (dans sa base) : le corbeau est chassé.
	function Lot7.chase(s, i)
		local list = bySlot[s.player]
		local f = list and list[i]
		if not f or f.chased then
			return
		end
		local root = getRoot(s.player)
		if not root or not alive(s.player) or not inPlot(s, root) then
			if os.clock() - (s.lastChaseMsg or -10) > 2 then
				s.lastChaseMsg = os.clock()
				notify(s.player, "🐦 Reviens dans ta base pour chasser le corbeau !", "refuse")
			end
			return
		end
		f.chased = true -- résolu au prochain pas (0,1 s) par Raven.settle
	end

	---------------------------------------------------------------- Actions du client
	-- Liste des cibles : joueurs éligibles et leurs œufs éligibles (rareté et temps restant), calculée par le serveur avec les MÊMES règles que le lancement.
	function Lot7.ravenList(s)
		local clock = os.clock()
		if clock - (s.lastRavenList or -10) < RV.tryGap then
			return
		end
		s.lastRavenList = clock
		local cands = {}
		for _, vs in pairs(sessions) do
			if vs ~= s and not vs.leaving then
				cands[#cands + 1] = vs
			end
		end
		table.sort(cands, function(a, b)
			return a.player.UserId < b.player.UserId
		end)
		local friends = {}
		for _, vs in ipairs(cands) do
			friends[vs] = friendsWith(s, vs.player) -- peut attendre le réseau (mis en cache) : tout est relu ensuite
		end
		if sessions[s.player] ~= s or s.leaving then
			return
		end
		local t = thiefCtx(s)
		local now = os.time()
		local ideal = { userId = -1, level = t.level, playMinutes = 1e9, newbie = false, inCastle = false, graceUntil = 0, shieldUntil = 0, ravenCooldownUntil = 0, friendOfThief = false, blockFriendRavens = false, accountAgeDays = 1e9 }
		local okSelf, whySelf = Raven.canLaunch(Config, t, ideal, { tier = 1, incubating = true, eggShieldUntil = 0, endsAt = math.huge }, now)
		local targets = {}
		for _, vs in ipairs(cands) do
			if sessions[vs.player] == vs and not vs.leaving then
				local vctx = victimCtx(vs, friends[vs])
				local eggs = {}
				for i = 1, cap(vs) do
					local ectx = eggCtx(vs, i)
					if ectx and not (bySlot[vs.player] and bySlot[vs.player][i]) and Raven.canLaunch(Config, t, vctx, ectx, now) then
						eggs[#eggs + 1] = { i = i, t = ectx.tier, left = math.max(0, math.floor(ectx.endsAt - now)) }
					end
				end
				if #eggs > 0 then
					targets[#targets + 1] = { u = vs.player.UserId, name = vs.player.DisplayName, eggs = eggs }
				end
			end
		end
		RRaven:FireClient(s.player, "list", { tokens = s.data.tokens.remoteSteal, left = Lot7.ravenLeft(s), blocked = (not okSelf) and (MSG[whySelf] or MSG.invalid) or nil, targets = targets })
	end

	function Lot7.ravenGo(s, arg)
		if type(arg) ~= "table" then
			return
		end
		local uid, slot = arg.u, arg.i
		if type(uid) ~= "number" or uid % 1 ~= 0 or not validSlot(slot) then
			return
		end
		local clock = os.clock()
		if s.ravenBusy or clock - (s.lastRavenTry or -10) < RV.tryGap then
			return notify(s.player, MSG.busy, "refuse")
		end
		s.lastRavenTry = clock
		if clock - (s.lastRavenGo or -100) < RV.launchCooldown then
			return notify(s.player, MSG.cooldown, "refuse")
		end
		local vp = Players:GetPlayerByUserId(uid)
		local vs = vp and sessions[vp]
		if not vs or vs.leaving or vs == s then
			return notify(s.player, vs == s and MSG.self or MSG.gone, "refuse")
		end
		s.ravenBusy = true
		local friend = friendsWith(s, vp) -- seul point d'attente : tout ce qui suit est relu après lui
		s.ravenBusy = nil
		if sessions[s.player] ~= s or s.leaving or sessions[vp] ~= vs or vs.leaving then
			return
		end
		if bySlot[vp] and bySlot[vp][slot] then
			return notify(s.player, MSG.targeted, "refuse")
		end
		local ectx = eggCtx(vs, slot)
		if not ectx then
			return notify(s.player, MSG.notEgg, "refuse")
		end
		local ok, why = Raven.canLaunch(Config, thiefCtx(s), victimCtx(vs, friend), ectx, os.time())
		if not ok then
			return notify(s.player, MSG[why] or MSG.invalid, "refuse")
		end
		-- Décollage : le jeton est débité D'ABORD, avant toute construction ; si la construction échoue (erreur, pad introuvable...), il est rendu et rien n'est enregistré.
		local sl = vs.data.slots[slot]
		s.data.tokens.remoteSteal -= 1
		local f, bird
		local okF, errF = pcall(function()
			local pad = vs.plot.pads[slot].part
			local plaza = Config.Map2.plaza
			f = {
				thief = s, victim = vs, slot = slot, ref = sl, tier = sl.t, t0 = os.clock(), endsAt = os.clock() + RV.flightSeconds, chased = false, flap = false,
				thiefId = s.player.UserId, victimId = vp.UserId, thiefName = s.player.DisplayName, victimName = vp.DisplayName,
				from = { x = plaza.x, y = 30, z = plaza.z }, to = { x = pad.Position.X, y = pad.Position.Y + 12, z = pad.Position.Z },
			}
			local okB, b = pcall(Builder.raven, ravensFolder)
			bird = okB and b or nil -- sans oiseau visible le vol reste valable
			f.bird = bird
		end)
		if not okF then
			K8.warn("Raven", "décollage impossible, jeton rendu : " .. tostring(errF))
			if bird then
				pcall(function()
					bird:Destroy()
				end)
			end
			s.data.tokens.remoteSteal = math.min(RV.tokenMax, s.data.tokens.remoteSteal + 1)
			return notify(s.player, "🐦 Ton corbeau n'a pas pu décoller. Jeton rendu.", "refuse")
		end
		-- enregistrement (opérations de table seulement : ne peut pas échouer à mi-chemin)
		s.lastRavenGo = os.clock()
		vs.data.raven.cd = math.max(vs.data.raven.cd, os.time() + RV.victimFailCooldown) -- anti-harcèlement : 3 min de répit dès l'alerte ; les 20 min ne sont posées qu'en cas de SUCCÈS (finish)
		flights[s.player] = f
		bySlot[vp] = bySlot[vp] or {}
		bySlot[vp][slot] = f
		local okN, errN = pcall(function()
			local tn = Config.TIERS[sl.t].name
			RRaven:FireClient(vp, "alert", { who = f.thiefName, tier = sl.t, slot = slot, secs = RV.flightSeconds })
			notify(vp, "🐦 Le corbeau de " .. f.thiefName .. " vise ton œuf " .. tn .. " ! Touche l'œuf pour le chasser (" .. RV.flightSeconds .. " s).", "caught")
			notify(s.player, "🐦 Ton corbeau s'envole vers l'œuf " .. tn .. " de " .. f.victimName .. " (" .. RV.flightSeconds .. " s).", "event")
			RRaven:FireClient(s.player, "flight", { to = f.victimName, tier = sl.t, secs = RV.flightSeconds })
		end)
		if not okN then
			K8.warn("Raven", "messages de décollage : " .. tostring(errN)) -- le vol est enregistré : il se règle normalement
		end
		logEvent(f, "launched")
		sync(s)
	end

	function Lot7.setBlockRavens(s, v)
		if type(v) ~= "boolean" then
			return
		end
		s.data.settings.blockFriendRavens = v
		sync(s)
	end

	---------------------------------------------------------------- Achats : jetons, pluie de pièces
	-- Retourne true (livré), (false, message) = reçu NON traité (Roblox le rappellera : rien n'est perdu), ou nil si ce n'est pas un produit du lot 7.
	function Lot7.grant(s, name)
		local n = Raven.tokensFor(Config, name)
		if n > 0 then
			local held = Raven.held(s.data.tokens.remoteSteal, flights[s.player] ~= nil)
			if not Raven.canBuy(Config, held, n) then
				return false, "🐦 Tu as déjà " .. held .. " jeton(s) : le maximum est " .. RV.tokenMax .. ". Utilise-en avant de finaliser cet achat (il sera livré automatiquement, rien n'est perdu)."
			end
			s.data.tokens.remoteSteal = Raven.addTokens(Config, s.data.tokens.remoteSteal, n)
			notify(s.player, "🐦 +" .. n .. " jeton(s) de corbeau (" .. s.data.tokens.remoteSteal .. "/" .. RV.tokenMax .. ").", "buy")
			return true
		elseif name == "ServerLuck" or name == "GoldenBelt" then -- GoldenBelt : ancienne offre retirée de la vente ; un reçu tardif est livré en pluie de pièces (même durée, 10 min)
			local L = Config.SERVER_LUCK
			local left, ok = Raven.stack(math.max(0, Lot7.luckUntil - os.time()), L.seconds, L.maxSeconds)
			if not ok then
				return false, "🌧️ La pluie de pièces est déjà presque au maximum (" .. Config.fmtTime(left) .. "). Ton achat sera livré dès qu'il y aura de la place, rien n'est perdu."
			end
			Lot7.luckUntil, Lot7.luckBy, Lot7.luckById = os.time() + left, s.player.DisplayName, s.player.UserId
			announce("🌧️ " .. s.player.DisplayName .. " offre une pluie de pièces : revenus x" .. Config.TRANSPARENT.serverCoinMul .. " pour TOUS les joueurs du serveur pendant " .. math.floor(L.seconds / 60) .. " min !") -- lot 18 : bonus de pièces FIXE, aucune probabilité
			return true
		end
		return nil
	end

	-- Bonus serveur et fermeture du serveur : la fin de la pluie de pièces est écrite (os.time) dans le profil du DERNIER donateur encore présent à la fermeture
	-- (BindToClose), puis rendue UNE fois (et effacée) à son arrivée sur un autre serveur. Un donateur déjà parti avant la fermeture n'a rien à restituer : limite documentée (CHANGELOG 7b).
	function Lot7.persistBuffs()
		local now = os.time()
		local ll = math.floor(Lot7.luckUntil - now)
		for player, s in pairs(sessions) do
			if not s.noSave then
				if ll > 30 and Lot7.luckById == player.UserId then
					s.data.srvBuff.l = now + ll
				end
			end
		end
	end
	function Lot7.restoreBuffs(s)
		local b, now = s.data.srvBuff, os.time()
		if type(b) ~= "table" then
			return
		end
		local L = Config.SERVER_LUCK
		local name, uid = s.player.DisplayName, s.player.UserId
		-- b.g : champ HÉRITÉ (ancien bonus serveur retiré) : un reste encore valable est rendu en pluie de pièces (le plus long des deux, jamais cumulé)
		local lLeft = math.max((b.l or 0) - now, (b.g or 0) - now)
		b.g, b.l = 0, 0 -- restitué une seule fois (jamais de duplication d'un serveur à l'autre)
		if lLeft > 30 then
			local target = now + math.min(lLeft, L.maxSeconds)
			if target > Lot7.luckUntil then
				Lot7.luckUntil, Lot7.luckBy, Lot7.luckById = target, name, uid
				announce("🌧️ La pluie de pièces de " .. name .. " est de retour : " .. Config.fmtTime(target - now) .. " restantes pour tout le serveur !")
			end
		end
	end

	---------------------------------------------------------------- PolicyService
	-- Passes à hasard : actives seulement si PolicyService a confirmé « non restreint » ET que le joueur les possède ; sinon forcées à faux (lot 7b).
	local function applyRandomPasses(s)
		for name, def in pairs(Config.PASSES) do
			if def.random == true then
				s.passes[name] = s.restricted == false and s.ownedRandom[name] == true
			end
		end
		sync(s)
	end
	function Lot7.fetchPolicy(s)
		task.spawn(function()
			local ok, info = pcall(function()
				return game:GetService("PolicyService"):GetPolicyInfoForPlayerAsync(s.player)
			end)
			if sessions[s.player] ~= s then
				return
			end
			if ok and type(info) == "table" then
				s.restricted = info.ArePaidRandomItemsRestricted ~= false -- seul « false » confirme que les offres à hasard sont permises
			elseif s.restricted == nil then
				s.restricted = true -- échec : repli prudent (offres à hasard masquées et refusées)
				K8.warn("Policy", s.player.Name .. " : PolicyService indisponible, offres à hasard masquées")
			end
			applyRandomPasses(s)
		end)
		task.delay(8, function() -- délai dépassé : repli prudent (une réponse tardive pourra encore lever la restriction)
			if sessions[s.player] == s and s.restricted == nil then
				s.restricted = true
				applyRandomPasses(s)
			end
		end)
	end
	function Lot7.awaitPolicy(s) -- ProcessReceipt : attend (au plus 10 s) la réponse de PolicyService avant de décider
		local t0 = os.clock()
		while s.restricted == nil and os.clock() - t0 < 10 and sessions[s.player] == s do
			task.wait(0.25)
		end
		return s.restricted ~= false
	end

	---------------------------------------------------------------- Modules de sécurité de la base (mission Monde)
	function Lot7.secRefresh(s)
		if s.plot and not s.leaving then
			Builder.security(s.plot, s.data.sec, levelOf(s), s.player.UserId)
		end
	end
	Lot7.SEC_MSG = { unknown = "Module inconnu.", owned = "Déjà installé dans ta base.", level = "Ta maison est trop petite pour ce module (niveau %d requis).", coins = "Pas assez de pièces !" } -- table dans Lot7 : la limite de 200 locales est atteinte
	function Lot7.secBuy(s, root, prompt)
		local now = os.clock()
		if now - (s.lastSec or -10) < 0.3 then
			return
		end
		s.lastSec = now
		local key = prompt:GetAttribute("Module")
		-- REFONTE V3 : postes du comptoir de sécurité du marché (Builder.securityDesk) : achat pour SA propre base, poste revalidé (bon dossier, bon
		-- nom, à moins de 16 studs) ; il faut avoir une base.
		local desk = Builder.secDesk
		local post = desk and desk.Parent and type(key) == "string" and desk:FindFirstChild("SecPost_" .. key)
		if not post or prompt.Parent ~= post or not s.plot then
			return
		end
		if (root.Position - post.Position).Magnitude > 16 then
			return notify(s.player, "🛡️ Approche-toi du comptoir de sécurité.", "refuse")
		end
		local ok, res = Lot7.Security.canBuy(Config, s.data.sec, key, s.data.coins, levelOf(s))
		if not ok then
			local def = Config.SECURITY.modules[key]
			return notify(s.player, "🛡️ " .. string.format(Lot7.SEC_MSG[res] or "Achat impossible.", def and def.level or 1), "refuse")
		end
		s.data.coins = res
		s.data.sec[key] = true
		local def = Config.SECURITY.modules[key]
		notify(s.player, "🛡️ " .. def.emoji .. " " .. def.name .. " installé(e) : " .. def.desc, "buy")
		Lot7.secRefresh(s)
		sync(s)
	end

	-- Crochet INTERNE pour les tests (jamais exposé aux clients) : accès aux sessions et compteurs.
	Builder.lot7Hooks = { session = function(p)
		return sessions[p]
	end, guards = function() -- vague 1 : gardiens du monde (tests de bout en bout seulement)
		return world.guards
	end, nests = function() -- vol/gardiens : nids du monde et salon du Château (tests de bout en bout seulement)
		return world.nests
	end, hall = Lot7.Hall, logEnqueue = Lot7.logEnqueue, logPending = Lot7.logPending, logDropped = function()
		return Lot7.logDropped
	end, luckPoints = luckPoints, passOn = passOn, income = income, hatchTime = hatchTime, flights = Lot7.flightCount, serverBuffs = Lot7.serverBuffs, compPaid = function() -- lot 18 : income, hatchTime (avantages fixes)
		return Lot7.compPaid
	end, duel = function() -- lot 13 : état des duels (tests de bout en bout seulement)
		return L15.duel
	end, live = function() -- lot 14 : état du classé en direct (tests de bout en bout seulement)
		return Lot7.Live
	end, tele = function() -- lot 14 : télémétrie (échantillons de fréquentation)
		return tele
	end, showcase = function() -- vitrine : module de la vitrine du serveur (tests de bout en bout seulement : espion de tryClaim)
		return L15.SC
	end }
end

---------------------------------------------------------------- Lot 16 : boutique en 8 catégories, passe de combat, offres contextuelles, vendeurs, télémétrie
-- Tout vit dans Lot7.L16 (AUCUNE variable locale de plus au niveau du script : limite de 200). Le client n'envoie que des clés ou des numéros (shopBuy, shopEv,
-- seasonView, seasonClaim, seasonAck, overflowTake, emoteSet, offerClose) ; le serveur revalide tout : Shop.canBuy AVANT l'invite d'achat (rien n'est débité
-- si l'achat est refusé : base et sac pleins, possédé, PolicyService, rareté sans espèce), ProcessReceipt livre UNE fois par reçu (L16.grant), la saison
-- ne crédite que ce que Season décide (aucune valeur venue du client). Aucun produit ne touche les stats de combat, l'XP de pet (champ x), les boucliers ou les trophées.
do
	local L16 = Lot7.L16
	local Shared = ReplicatedStorage:WaitForChild("Shared")
	local Shop = require(Shared:WaitForChild("Shop"))
	local SD = require(Shared:WaitForChild("SeasonData"))
	local S = require(Shared:WaitForChild("Season")).new(Config, SD)
	local Offers = require(Shared:WaitForChild("Offers"))
	local OffersData = require(Shared:WaitForChild("OffersData"))
	local LC = Config.LOT16
	L16.Shop, L16.Season = Shop, S
	local offerState = {} -- [Player] = état des offres de la session (jamais enregistré, libéré au départ)
	local gaps = {} -- [Player] = { [clé] = os.clock() } : pauses anti-rafale des demandes (libérées au départ)
	local bagPlus = setmetatable({ EGG_BAG = { size = Config.EGG_BAG.sizePlus } }, { __index = Config })

	-- A5 : fenêtres ouvertes des espèces d'événement / de saison (événement limité en cours, saison en cours), calculées par le SERVEUR seul.
	function L16.openEv(now)
		return L15.Rewards.openSpeciesEvents(Config, now, S.currentSeason(now).n)
	end
	-- Config vue par les règles du sac d'œufs : 20 places avec le passe EggBagPlus, 10 sinon.
	function L16.bagCfg(s)
		return (s and s.passes and s.passes.EggBagPlus == true) and bagPlus or Config
	end
	function L16.followerMax(s)
		return s.passes.Collector == true and Config.MAX_FOLLOWERS_COLLECTOR or Config.MAX_FOLLOWERS
	end
	-- Points de chance : Double chance = x2 puis 70 au plus ; sans elle, 70 au plus (= Rules.MAX_UP).
	function L16.luckTotal(points, doubled)
		return Shop.luckTotal(points, doubled)
	end
	function L16.hatchQualifies(tier)
		return S.hatchQualifies(tier)
	end
	-- Tickets d'arène du jour UTC en cours (combats de tour récompensés en plus).
	function L16.arenaExtra(s)
		local a = s.data.arenaTk
		return (type(a) == "table" and a.day == os.time() // 86400) and a.n or 0
	end
	local function gap(s, key, sec)
		local g = gaps[s.player]
		if not g then
			g = {}
			gaps[s.player] = g
		end
		local now = os.clock()
		if g[key] and now - g[key] < sec and now >= g[key] then
			return false
		end
		g[key] = now
		return true
	end
	local function restrictedFlag(s)
		return not (s.restricted == false) -- Shop / Offers : nil ou true = restreint (repli prudent), false = autorisé
	end
	local function ownedPasses(s)
		local out = {}
		for name in pairs(Config.PASSES) do
			out[name] = s.passes[name] == true or s.ownedRandom[name] == true
		end
		return out
	end
	-- Profil vu par Shop (forme du module pur) : base, sac, passes possédés, achats uniques, saison en cours.
	function L16.shopProfile(s)
		local d = s.data
		local se, cur = S.migrate(d, os.time())
		local once = {}
		for k, v in pairs(d.once) do
			once[k] = v
		end
		return { cap = cap(s), slots = d.slots, eggBag = d.eggBag, passes = ownedPasses(s), once = once, season = { cur = cur.n, premium = se.premium, plus = se.plus }, open = L16.openEv(os.time()) }
	end

	---------------------------------------------------------------- Rangement des œufs : base, puis sac, puis coffre de débordement (jamais de perte)
	-- vague 1 : `fixed` = œuf acheté à rareté FIXE (aucune amélioration à l'éclosion : champ fx du slot ; dans le sac ou le coffre, compteur d.fixEgg par rareté).
	-- Retourne "slot" et son numéro, "bag" ou "overflow" (jamais de perte).
	function L16.storeEgg(s, tier, og, fixed) -- og (vitrine) : origine posée seulement si l'œuf va dans la base ; sac et coffre de débordement la perdent (inconnue = exclue)
		local first
		for i = 1, cap(s) do
			if not first and not s.data.slots[i] then
				first = i
			end
		end
		local isFixed = fixed == true or type(fixed) == "number" -- lot 18 : nombre = indice d'espèce garantie
		local function keepFixed()
			local k = tostring(tier)
			s.data.fixEgg[k] = (s.data.fixEgg[k] or 0) + 1
			if type(fixed) == "number" then
				s.data.fixSp[k] = s.data.fixSp[k] or {}
				table.insert(s.data.fixSp[k], fixed)
			end
		end
		local where = L15.storeEggs(s, { tier }, og, isFixed and fixed or nil)
		if where then
			if where[1] == "bag" and isFixed then
				keepFixed()
			end
			return where[1], where[1] == "slot" and first or nil
		end
		Shop.overflowAdd(s.data, tier, 1)
		if isFixed then
			keepFixed()
		end
		return "overflow"
	end
	function L16.whereText(where, i)
		if where == "slot" then
			return "ton œuf est sur l'emplacement " .. tostring(i or "?") .. " de ta base"
		elseif where == "bag" then
			return "ton œuf est dans ton sac d'œufs (base pleine : ouvre le sac pour le poser)"
		end
		return "ton œuf est dans le coffre de débordement (base et sac pleins : bouton « Sortir »)"
	end
	function actions.overflowTake(s)
		if not gap(s, "ovf", 0.3) then
			return
		end
		local d = s.data
		for t = #Config.TIERS, 1, -1 do
			local k = tostring(t)
			local n = d.overflow[k]
			if type(n) == "number" and n > 0 then
				local where = L15.storeEggs(s, { t }, nil, "take")
				if not where then
					return notify(s.player, Shop.MSG_ROOM, "refuse")
				end
				d.overflow[k] = n > 1 and n - 1 or nil
				notify(s.player, "📦 Œuf " .. Config.TIERS[t].name .. " sorti du coffre de débordement (" .. (where[1] == "slot" and "dans ta base" or "dans ton sac") .. ").", "claim")
				sync(s)
				return
			end
		end
	end

	---------------------------------------------------------------- Passe de combat (Season.lua décide de tout)
	local function coinsFor(s, minutes)
		return math.floor(math.max(Config.COIN_PACK_MIN * minutes / Config.COIN_PACK_MINUTES, income(s) * minutes * 60))
	end
	-- Applique les grants de Season (paliers réclamés, premium crédité). Retourne un texte court.
	function L16.applyGrants(s, grants)
		local d, bits = s.data, {}
		for _, g in ipairs(grants or {}) do
			if g.kind == "coins" and type(g.minutes) == "number" then
				local c = coinsFor(s, g.minutes)
				d.coins += c
				bits[#bits + 1] = "🪙 " .. Config.fmt(c)
			elseif g.kind == "egg" and type(g.tier) == "number" and Config.TIERS[g.tier] then
				for i = 1, math.max(1, math.floor(g.n or 1)) do
					local sp = type(g.species) == "table" and g.species[i] or nil -- lot 18 : piste premium = créature précise (Season.exactEgg)
					if type(sp) == "number" and Config.PETS[sp] and Config.PETS[sp].tier == g.tier then
						L16.storeEgg(s, g.tier, nil, sp)
					else
						L16.storeEgg(s, g.tier)
					end
				end
				bits[#bits + 1] = "🥚 " .. (g.n or 1) .. " x Œuf " .. (type(g.label) == "string" and g.label or Config.TIERS[g.tier].name)
			elseif g.kind == "token" and type(g.n) == "number" then
				d.fightTokens = math.min(Config.CALENDAR.caps.tokens, d.fightTokens + g.n)
				bits[#bits + 1] = "⚔️ " .. g.n .. " jeton(s) de combat"
			elseif g.kind == "scroll" and type(g.n) == "number" then
				d.scrolls = math.min(Config.CALENDAR.caps.scrolls, d.scrolls + g.n)
				bits[#bits + 1] = "📜 " .. g.n .. " parchemin(s)"
			elseif (g.kind == "cosmetic" or g.kind == "aura") and type(g.id) == "string" then
				d.cosm[g.id] = true
				bits[#bits + 1] = "🎀 " .. tostring(g.label or g.id)
			elseif g.kind == "species" and type(g.name) == "string" then
				-- espèce Exclusif FIXE de la saison : posée comme pet si une place est libre, sinon un œuf de sa rareté (débordement : jamais perdu)
				local idx
				for i, p in ipairs(Config.PETS) do
					if p.name == g.name then
						idx = i
					end
				end
				local slot = freeSlot(s)
				if idx and slot then
					d.slots[slot] = { k = "p", p = idx, s = 2, m = 1 } -- audit 2 (B7) : taille Normal (indice 2 ; 1 = Mini x0,8), sans mutation
					local key = tostring(idx)
					d.dex[key] = d.dex[key] or { n = 0, b = 0 }
					d.dex[key].n += 1
					d.dex[key].b = math.max(d.dex[key].b, 1)
					refreshPad(s, slot)
				else
					L16.storeEgg(s, g.tier)
				end
				bits[#bits + 1] = "✨ " .. g.name
			end
		end
		return table.concat(bits, ", ")
	end
	function L16.addXp(s, source)
		local r = S.addXp(s.data, source, os.time())
		if source == "pve" or source == "pvp" or source == "duel" then
			L16.victory(s)
		end
		if r.ok and #r.tiersUp > 0 and r.tier > 0 then
			notify(s.player, "🏅 Passe de combat : palier " .. r.tier .. " atteint ! Récompense à réclamer (Boutique › Passe de combat).", "claim")
			tele.event(s.player, "progression", "season", r.tier)
		end
		return r
	end
	function L16.seasonPush(s)
		local now = os.time()
		K8.remote:FireClient(s.player, { panel = "season", view = S.view(s.data, now), recap = S.recap(s.data, now), startsAt = Config.SEASON.start })
	end
	function actions.seasonView(s)
		if gap(s, "sview", 0.5) then
			L16.seasonPush(s)
		end
	end
	local CLAIM_MSG = { bad = "Palier inconnu.", locked = "🔒 Palier pas encore atteint.", premium = "🏅 Piste premium : il faut le passe premium de cette saison.", already = "✅ Déjà réclamé.",
		none = "Rien à réclamer sur ce palier.", expired = "⌛ La saison précédente est close : ces récompenses sont perdues.", noseason = "🏅 Le passe de combat n'a pas encore commencé." }
	function actions.seasonClaim(s, arg)
		if type(arg) ~= "table" or not gap(s, "sclaim", 0.25) then
			return
		end
		local which = arg.prev == true and "prev" or nil
		local now = os.time()
		local grants, label
		if arg.all == true then
			local r = S.claimAll(s.data, now, which)
			if r.claimed == 0 then
				return notify(s.player, "Rien à réclamer pour l'instant.", "refuse")
			end
			grants, label = r.grants, r.claimed .. " récompense(s)"
		else
			local r = S.claim(s.data, arg.tier, arg.track, now, which)
			if not r.ok then
				return notify(s.player, CLAIM_MSG[r.reason] or CLAIM_MSG.bad, "refuse")
			end
			grants, label = r.grants, "palier " .. r.tier
		end
		notify(s.player, "🏅 Passe de combat (" .. label .. ") : " .. L16.applyGrants(s, grants), "claim")
		sync(s)
		L16.seasonPush(s)
	end
	function actions.seasonAck(s)
		if gap(s, "sack", 0.5) then
			S.ackRecap(s.data, os.time())
			L16.seasonPush(s)
		end
	end

	---------------------------------------------------------------- Poses de victoire (cosmétiques, achat unique)
	function actions.emoteSet(s, n)
		if type(n) ~= "number" or n ~= n or n % 1 ~= 0 or n < 0 or n > #LC.emotes then
			return
		end
		if n > 0 and s.data.once["EmoteVictory" .. n] ~= true then
			return notify(s.player, "🎭 Cette pose n'est pas à toi.", "refuse")
		end
		s.data.emote = n
		sync(s)
	end
	function L16.victory(s)
		local n = s.data.emote
		if type(n) == "number" and n > 0 and s.data.once["EmoteVictory" .. n] == true then
			s.player:SetAttribute("VictoryPose", n)
			s.player:SetAttribute("VictoryAt", os.clock()) -- le client joue la pose (effet visuel seulement)
		end
		if not s.l16Win and (s.data.played or 0) < 7200 then
			s.l16Win = true
			tele.event(s.player, "onboarding", "first_battle_win")
		end
	end

	---------------------------------------------------------------- Boutique : contrôles AVANT l'invite d'achat (rien n'est débité en cas de refus)
	local WHY = {
		unknown = "🛒 Cet achat n'existe pas.", noId = Config.UNAVAILABLE_MESSAGE, policy = "🛒 Cette offre n'est pas disponible pour ton compte.",
		notLive = "🥚 Cet œuf n'est pas encore disponible.", owned = "✅ Tu possèdes déjà cet achat.", needPremium = "🏅 Il faut d'abord le passe de combat premium de la saison.",
		hasPremium = "🏅 Tu as déjà le passe premium : prends la version « suite » ou « sans passe ».", faisDeLaPlace = Shop.MSG_ROOM .. " Rien n'est débité.",
		noseason = "🏅 Le passe de combat n'a pas encore commencé (1er décembre 2026, UTC).",
	}
	-- Limites de RÉSERVE du moteur (pas des plafonds d'achat) : jetons de corbeau, rattrapages du calendrier ; série à sauver ; relance seulement après une défaite.
	local function engineBlock(s, key)
		local d = s.data
		local pack = Config.REMOTE_STEAL.packs[key]
		if pack and d.tokens.remoteSteal + pack > Config.REMOTE_STEAL.tokenMax then
			return "🐦 Tu as déjà " .. d.tokens.remoteSteal .. " jeton(s) de corbeau (" .. Config.REMOTE_STEAL.tokenMax .. " en réserve au plus) : utilise-en d'abord. Rien n'est débité."
		end
		if key == "CalendarCatchup" and (tonumber(d.cal.catch) or 0) >= Config.CALENDAR.catchupMax then
			return "📅 Tu as déjà " .. Config.CALENDAR.catchupMax .. " rattrapages en réserve : utilises-en d'abord. Rien n'est débité."
		end
		if key == "StreakRestore" then
			local plan = L15.Rewards.streakPlan(Config, { daily = d.daily, streak = d.streak, grace = d.grace }, os.time() // 86400, { questsDone = L15.questsDone(s) })
			if plan.state ~= "rescue" then
				return "🔥 Ta série n'est pas en danger : rien à sauver. Rien n'est débité."
			end
		end
		if key == "LuckPotionMini" then -- lot 18 : Potion express (temps d'incubation restant / 2) : inutile sans œuf en incubation
			local any = false
			for i = 1, cap(s) do
				local sl = d.slots[i]
				if sl and sl.k == "e" and type(sl.ends) == "number" and sl.ends > os.time() then
					any = true
				end
			end
			if not any then
				return "🧪 Aucun œuf en incubation dans ta base : la Potion express n'aurait aucun effet. Rien n'est débité."
			end
		end
		if key == "Revive" and not (s.revive and s.castle and not s.castle.finished) then
			return "💫 La relance se propose juste après une défaite au Château."
		end
		return nil
	end
	function L16.canBuy(s, key)
		local ok, why = Shop.canBuy(L16.shopProfile(s), L16.bagCfg(s), key, restrictedFlag(s))
		if not ok then
			return false, WHY[why] or WHY.unknown
		end
		local block = engineBlock(s, key)
		if block then
			return false, block
		end
		return true
	end
	function actions.shopBuy(s, key)
		if type(key) ~= "string" or #key > 40 then
			return
		end
		if not gap(s, "buy", 1) then
			return notify(s.player, "🛒 Un instant : l'achat précédent s'ouvre encore.", "refuse") -- vague 1 (A2-B1) : plus de refus silencieux
		end
		local isPass = type(Config.PASSES[key]) == "table" and Config.PASSES[key].cat ~= nil
		local def = isPass and Config.PASSES[key] or Config.PRODUCTS[key]
		if type(def) ~= "table" or def.cat == nil then
			return notify(s.player, WHY.unknown, "refuse")
		end
		if def.random == true and s.restricted == nil then
			return notify(s.player, "⏳ Vérification de ton compte en cours (quelques secondes) : réessaie dans un instant.", "refuse") -- PolicyService pas encore répondu
		end
		local ok, msg = L16.canBuy(s, key)
		if not ok then
			return notify(s.player, msg, "refuse")
		end
		if not isPass and Lot7.L18.EggChoice.tierOf(key) and not Lot7.L18.EggChoice.freshPending(s.data.eggSel, key, os.time()) then
			-- lot 18 : un œuf garanti ne s'achète qu'après le choix EXPLICITE de la créature (eggSelect) : jamais d'invite sans contenu connu
			K8.remote:FireClient(s.player, { panel = "eggChoice", key = key })
			return notify(s.player, "🥚 Choisis d'abord ta créature : tu sauras exactement ce que tu reçois avant de payer.", "refuse")
		end
		L16.prompt(s, key, def, isPass)
	end
	-- Invite d'achat Roblox (après toutes les vérifications serveur). Erreur de l'invite : message, rien n'est débité.
	function L16.prompt(s, key, def, isPass)
		tele.event(s.player, "funnel", "prompt", s.funnel)
		local player = s.player
		local okP, errP = pcall(function()
			if isPass then
				MarketplaceService:PromptGamePassPurchase(player, def.id)
			else
				MarketplaceService:PromptProductPurchase(player, def.id)
			end
		end)
		if not okP then
			K8.warn("Shop", "invite d'achat impossible pour « " .. key .. " » (id " .. tostring(def.id) .. ") : " .. tostring(errP))
			notify(player, "🛒 L'achat n'a pas pu s'ouvrir. Rien n'est débité : réessaie dans un instant.", "refuse")
		end
	end

	---------------------------------------------------------------- Lot 18 : œufs GARANTIS (système A : créature choisie dans la liste de la rareté ;
	-- système B : trois créatures du jour au choix). Le client n'envoie que { mode, key|tier, speciesIdx } ; le serveur valide (EggChoice.validate : espèce
	-- de la rareté du palier, dans l'offre B du jour pour le mode B), garde la sélection EN ATTENTE par palier (d.eggSel, sauvegardée AVANT l'invite),
	-- puis ouvre l'invite. ProcessReceipt livre exactement cette espèce (L16.grant) : jamais de rollPet dans ce chemin.
	local EggChoice = require(Shared:WaitForChild("EggChoice"))
	local L18 = Lot7.L18
	L18.EggChoice = EggChoice
	L18.WHY = {
		args = "🥚 Choix invalide.", mode = "🥚 Choix invalide.", key = "🥚 Cet œuf n'existe pas.", species = "🥚 Cette créature n'existe pas.",
		offer = "🥚 Cette créature ne fait pas partie de l'offre (l'offre du jour a peut-être changé : rouvre la boutique).",
	}
	function L18.day()
		return os.time() // 86400
	end
	-- Pet livré par un œuf garanti : l'espèce choisie, taille Normale, aucune mutation (annoncé sur la fiche). XP absente = niveau 1.
	-- Avantages FIXES payants sur les revenus (lot 18) : Potion de pièces / Double pièces (d.doubleUntil, x2), Pluie de pièces pour tous (Lot7.luckUntil, x1,5),
	-- passes Lucky (« Revenus +10 % ») et Lucky2 (« Confort+ » : +15 %). Aucun ne touche une probabilité.
	function L18.incomeMul(s)
		local now, X = os.time(), Config.TRANSPARENT
		local m = 1
		if now < (s.data.doubleUntil or 0) then
			m = m * X.coinPotionMul
		end
		if now < Lot7.luckUntil then
			m = m * X.serverCoinMul
		end
		if s.passes.Lucky == true then
			m = m * X.luckyIncomeMul
		end
		if s.passes.Lucky2 == true then
			m = m * X.lucky2IncomeMul
		end
		return m
	end
	function L18.fixedPet(sp)
		return { p = sp, s = EggChoice.SIZE, m = EggChoice.MUT, tier = Config.PETS[sp].tier }
	end
	function actions.eggSelect(s, arg)
		if type(arg) ~= "table" then
			return
		end
		if not gap(s, "eggSel", 0.5) then
			return notify(s.player, "🥚 Un instant : ton choix précédent s'enregistre.", "refuse")
		end
		local now = os.time()
		local ok, key, sp, mode = EggChoice.validate(Config, { mode = arg.mode, key = arg.key, tier = arg.tier, sp = arg.speciesIdx }, L18.day(), L16.openEv(now))
		if not ok then
			return notify(s.player, L18.WHY[key] or L18.WHY.args, "refuse")
		end
		local def = Config.PRODUCTS[key]
		if type(def) ~= "table" or not Config.purchasable(def) then
			return notify(s.player, Config.UNAVAILABLE_MESSAGE, "refuse")
		end
		local okB, msg = L16.canBuy(s, key)
		if not okB then
			return notify(s.player, msg, "refuse")
		end
		EggChoice.setPending(s.data.eggSel, key, mode, sp, now)
		notify(s.player, "🥚 " .. EggChoice.receiveText(Config, sp) .. " Confirme le paiement dans la fenêtre Roblox.", "buy")
		local player = s.player
		task.spawn(function()
			if not s.noSave then
				local okS, errS = pcall(function()
					return Data.save(player, s.data, false) -- sélection sauvegardée AVANT l'invite : elle survit à une déconnexion
				end)
				if not okS then
					K8.warn("Shop", "sauvegarde de la sélection : " .. tostring(errS))
				end
			end
			if sessions[player] == s and EggChoice.freshPending(s.data.eggSel, key, os.time()) then
				L16.prompt(s, key, def, false)
			end
		end)
	end
	-- Mesure de l'entonnoir d'achat (vue de la boutique, ouverture d'une fiche) : aucune donnée personnelle, pause par joueur.
	function actions.shopEv(s, arg)
		if type(arg) ~= "table" or not gap(s, "shopEv", 0.5) then
			return
		end
		if arg.k == "view" then
			s.funnel = "f" .. (os.time() % 1000000) .. "_" .. rng:NextInteger(1, 999999)
			tele.event(s.player, "funnel", "shop_view", s.funnel)
			if not s.l16Shop and s.data.hatched < 30 then
				s.l16Shop = true
				tele.event(s.player, "onboarding", "first_shop_view")
			end
		elseif arg.k == "card" and type(arg.key) == "string" and (Config.PRODUCTS[arg.key] or Config.PASSES[arg.key]) then
			tele.event(s.player, "funnel", "card_open", s.funnel)
		end
	end

	---------------------------------------------------------------- Livraison d'un reçu (appelée par ProcessReceipt, PolicyService déjà vérifié, reçu non encore traité)
	-- Retourne true (livré), false + message (NotProcessedYet : RIEN n'a été modifié, Roblox rejouera), ou nil (produit livré par l'ancien code).
	local SEASON_KIND = { SeasonPremium = "premium", SeasonPremiumPlus = "premiumPlus", SeasonUpgradePlus = "upgradePlus" }
	local L16_KEYS = { StarterPack = true, CoinPack = true, CoinPackS = true, LuckPotion = true, LuckPotionMini = true, DoubleLuck = true, ArenaTickets = true, BundleLegend = true, BundleRoyal = true, BundleRoyalNoPass = true }
	function L16.grant(s, name, def)
		local d, now = s.data, os.time()
		if not (L16_KEYS[name] or SEASON_KIND[name] or type(def.eggTier) == "number" or (def.once == true and def.cat == "cosmetics")) then
			return nil
		end
		local eggs = Shop.eggsOf(name)
		for _, e in ipairs(eggs) do
			if not Config.tierLive(e.tier) then
				return false, "🥚 Cet œuf n'est pas encore disponible : ton achat sera livré plus tard (rien n'est perdu)."
			end
		end
		local withPremium = SEASON_KIND[name] ~= nil or name == "BundleRoyal" or name == "BundleRoyalNoPass"
		if withPremium and S.currentSeason(now).n == 0 then
			return false, "🏅 Le passe de combat n'a pas encore commencé : ton achat sera livré à son ouverture (rien n'est perdu)."
		end
		local bits, comp = {}, 0
		if def.once == true and d.once[name] == true then
			comp = def.robux -- achat unique déjà fait (course entre deux invites) : compensé en pièces, jamais un second octroi
		else
			if EggChoice.tierOf(name) then
				-- lot 18 : palier d'œuf garanti : la créature choisie avant paiement (sélection en attente), sinon le premier choix de l'offre du jour
				local sp, how = EggChoice.resolve(Config, d.eggSel, name, L18.day(), now, L16.openEv(now))
				if not sp then
					return false, "🥚 Aucune créature de cet œuf n'est disponible en ce moment : ton achat sera livré plus tard (rien n'est perdu)."
				end
				local where, at = L16.storeEgg(s, Config.PETS[sp].tier, nil, sp)
				bits[#bits + 1] = "🥚 " .. Config.PETS[sp].name .. " garanti (" .. Config.TIERS[Config.PETS[sp].tier].name .. ") : " .. L16.whereText(where, at)
					.. (how == "fallback" and " (aucun choix enregistré : premier choix de l'offre du jour)" or "")
			else
				for _, e in ipairs(eggs) do
					for i = 1, e.n do
						local sp = e.species and e.species[i] or nil -- lot 18 : packs = créatures PRÉCISES (Shop.EFFECTS[...].eggs[k][3])
						local where, at = L16.storeEgg(s, e.tier, nil, sp or true)
						bits[#bits + 1] = "🥚 " .. (sp and (Config.PETS[sp].name .. " garanti") or ("Œuf " .. Config.TIERS[e.tier].name)) .. " (" .. Config.TIERS[e.tier].name .. ") : " .. L16.whereText(where, at)
					end
				end
			end
			if SEASON_KIND[name] then
				local r = S.buyPremium(d, SEASON_KIND[name], now)
				if not r.ok and r.reason == "needPremium" then
					r = S.buyPremium(d, "premium", now) -- complément (400) payé sans premium (invite lancée hors de la boutique) : le premium (399) est donné, jamais plus que le prix payé
				end
				if r.ok then
					bits[#bits + 1] = "🏅 " .. def.name .. (r.credited > 0 and (" (" .. r.credited .. " palier(s) crédité(s) : " .. L16.applyGrants(s, r.grants) .. ")") or "")
				else
					comp = def.robux -- déjà possédé cette saison (course) : compensé en pièces
				end
			elseif name == "BundleRoyal" or name == "BundleRoyalNoPass" then
				local r = S.buyPremium(d, "premium", now) -- « sans passe » payé sans premium (course) : le premium est donné aussi (décision : équivalent plein)
				if r.ok then
					bits[#bits + 1] = "🏅 Passe de combat premium" .. (r.credited > 0 and (" (" .. L16.applyGrants(s, r.grants) .. ")") or "")
				elseif name == "BundleRoyal" then
					comp = Config.PRODUCTS.SeasonPremium.robux -- premium déjà possédé : la part « passe » est compensée en pièces
				end
			end
			if name == "StarterPack" then
				d.coins += Config.STARTER_PACK.coins
				d.doubleUntil = math.max(now, d.doubleUntil) + Config.TRANSPARENT.potionSeconds -- lot 18 : Potion de pièces (revenus x2, 15 min) au lieu d'une potion de chance
				bits[#bits + 1] = "🪙 " .. Config.fmt(Config.STARTER_PACK.coins) .. " et une Potion de pièces (revenus x2, 15 min)"
			elseif name == "CoinPack" or name == "CoinPackS" then
				local c = name == "CoinPack" and math.max(Config.COIN_PACK_MIN, income(s) * Config.COIN_PACK_MINUTES * 60) or math.max(LC.coinPackS.min, income(s) * LC.coinPackS.minutes * 60)
				d.coins += math.floor(c)
				bits[#bits + 1] = "🪙 " .. Config.fmt(c)
			elseif name == "LuckPotionMini" then
				-- lot 18 : Potion express : le temps d'incubation RESTANT de chaque œuf de la base est divisé par 2, tout de suite (avantage fixe, aucune probabilité)
				local n = 0
				for i = 1, cap(s) do
					local sl = d.slots[i]
					if sl and sl.k == "e" and type(sl.ends) == "number" and sl.ends > now then
						sl.ends = now + math.ceil((sl.ends - now) * Config.TRANSPARENT.expressFactor)
						n += 1
						refreshPad(s, i)
					end
				end
				bits[#bits + 1] = "🧪 Potion express : " .. n .. " œuf(s) éclosent 2 fois plus tôt"
			elseif name == "LuckPotion" then
				d.doubleUntil = math.max(now, d.doubleUntil) + Config.TRANSPARENT.potionSeconds -- lot 18 : Potion de pièces : revenus x2 pendant 15 min (durées cumulables)
				bits[#bits + 1] = "🧪 Potion de pièces : revenus x2 pendant " .. math.floor(Config.TRANSPARENT.potionSeconds / 60) .. " min"
			elseif name == "DoubleLuck" or name == "BundleLegend" then
				d.doubleUntil = math.max(now, d.doubleUntil) + (name == "DoubleLuck" and LC.doubleSeconds or LC.legendDoubleSeconds) -- lot 18 : Double pièces (revenus x2), durées cumulables
				bits[#bits + 1] = "💰 Double pièces : revenus x2 pendant " .. math.floor((name == "DoubleLuck" and LC.doubleSeconds or LC.legendDoubleSeconds) / 60) .. " min"
			elseif name == "ArenaTickets" then
				local today = now // 86400
				local a = d.arenaTk
				d.arenaTk = { day = today, n = (a.day == today and a.n or 0) + LC.arenaTickets }
				bits[#bits + 1] = "🎫 +" .. LC.arenaTickets .. " combats de tour aujourd'hui"
			end
			if def.once == true then
				d.once[name] = true
				if name == "StarterPack" then
					d.starter = true
				end
				if def.cat == "cosmetics" then
					local n = tonumber(name:match("(%d+)$"))
					if n and d.emote == 0 then
						d.emote = n -- première pose achetée : choisie d'office (modifiable dans le menu)
					end
					bits[#bits + 1] = "🎭 " .. def.name
				end
			end
		end
		if comp > 0 then
			local coins = math.floor(math.max(Config.COIN_PACK_MIN, income(s) * Config.timeRobux(comp)))
			d.coins += coins
			bits[#bits + 1] = "🪙 " .. Config.fmt(coins) .. " (déjà possédé : compensé en pièces)"
		end
		notify(s.player, "🛒 " .. def.name .. " : " .. table.concat(bits, " · "), "buy")
		return true
	end

	---------------------------------------------------------------- Offres contextuelles (Offers.lua : 3 par session, 300 s d'écart, jamais en action, jamais après un achat)
	local function offerProfile(s)
		local d = s.data
		local owned = {}
		for k, v in pairs(d.once) do
			owned[k] = v
		end
		local best = 0
		for k in pairs(d.dex) do
			local p = Config.PETS[tonumber(k) or 0]
			if p and p.tier > best then
				best = p.tier
			end
		end
		return { owned = owned, passes = ownedPasses(s), dayNumber = math.max(1, os.time() // 86400 - (d.firstSeen > 0 and d.firstSeen or os.time() // 86400) + 1), bestTier = best, hatchedTotal = d.hatched }
	end
	local function offerCtx(s, flags)
		local d = s.data
		local now = os.time()
		local baseFull = freeSlot(s) == nil
		local bagFull = #d.eggBag >= L16.bagCfg(s).EGG_BAG.size
		local plan = L15.Rewards.streakPlan(Config, { daily = d.daily, streak = d.streak, grace = d.grace }, now // 86400, { questsDone = L15.questsDone(s) })
		local b = d.battle
		local ctx = {
			Config = Config, data = OffersData, restricted = restrictedFlag(s),
			baseFull = baseFull, bagFull = bagFull, streakAtRisk = plan.state == "rescue",
			firstLegend = s.l16Legend ~= nil and now - s.l16Legend < 600,
			towerQuotaExhausted = b.day == now // 86400 and b.fights >= Config.TOWER.dailyFights + L16.arenaExtra(s),
			inCombat = s.battle ~= nil or s.pvpPending == true, carrying = #s.carry > 0, castleTimer = s.castle ~= nil, flying = s.flying == true,
			calm = s.battle == nil and s.castle == nil and #s.carry == 0 and os.clock() - (s.lastSteal or 0) > 60,
			tutorial = L15.Onb.active(d.onb), -- refonte du début de jeu : aucune offre (Pack de départ compris) pendant le tutoriel : un seul message à la fois
		}
		for k, v in pairs(flags or {}) do
			ctx[k] = v
		end
		return ctx
	end
	function L16.tryOffer(s, flags)
		local st = offerState[s.player]
		if not st or s.leaving then
			return
		end
		local now = os.time()
		if st.current then
			if Offers.expired(st, now, offerCtx(s)) then
				st.current = nil
			else
				return
			end
		end
		local ok, o = pcall(Offers.pick, st, offerProfile(s), now, offerCtx(s, flags))
		if ok and o then
			Offers.onShown(st, o, now)
			K8.remote:FireClient(s.player, { panel = "offer", offer = o })
		end
	end
	function L16.event(s, flag)
		L16.tryOffer(s, { [flag] = true })
	end
	function actions.offerClose(s)
		local st = offerState[s.player]
		if st and gap(s, "offerClose", 0.3) then
			Offers.onClosed(st, os.time())
		end
	end
	function L16.bought(s, key)
		local st = offerState[s.player]
		if st then
			Offers.onBought(st, key, os.time()) -- aucune offre pendant 600 s après TOUT achat (pas de relance incitative)
		end
	end
	task.spawn(function() -- moments calmes et drapeaux durables (série en danger, base pleine, quota de tour) : un essai toutes les 20 s par joueur
		while true do
			task.wait(20)
			for _, ss in pairs(sessions) do
				pcall(L16.tryOffer, ss, nil)
			end
		end
	end)

	---------------------------------------------------------------- Arrivée / départ / vue
	function L16.join(s)
		local now = os.time()
		offerState[s.player] = Offers.newState(now)
		S.migrate(s.data, now)
		tele.event(s.player, "version", Config.BUILD)
		L15.Onb.resume(s.data.onb, os.time()) -- lot 17 : l'étape en cours repart de maintenant
		if s.data.hatched == 0 then
			tele.event(s.player, "onboarding", "join")
		end
		local rc = S.recap(s.data, now)
		if rc and not rc.expired then
			task.delay(10, function()
				if sessions[s.player] == s then
					notify(s.player, "🏅 La saison " .. rc.n .. " du passe de combat est terminée (palier " .. rc.tier .. ") : " .. (rc.unclaimedFree + rc.unclaimedPremium) .. " récompense(s) à réclamer encore " .. rc.graceDaysLeft .. " jour(s).", "claim")
				end
			end)
		end
	end
	function L16.leave(s)
		offerState[s.player] = nil
		gaps[s.player] = nil
	end
	local function hasBit(mask, t)
		return math.floor((tonumber(mask) or 0) / 2 ^ (t - 1)) % 2 == 1
	end
	function L16.view(s)
		local d, now = s.data, os.time()
		local se, cur = S.migrate(d, now)
		local tier = S.tierOf(se.xp)
		local claimable = false
		if cur.n > 0 then
			for t = 1, tier do
				if (SD.FREE[t] and not hasBit(se.claimedFree, t)) or (se.premium == se.n and SD.PREMIUM_TRACK[t] and not hasBit(se.claimedPrem, t)) then
					claimable = true
				end
			end
		end
		return {
			once = d.once, overflow = Shop.overflowCount(d), bagMax = L16.bagCfg(s).EGG_BAG.size, emote = d.emote, followerMax = L16.followerMax(s),
			doubleLeft = math.max(0, d.doubleUntil - now), arenaLeft = L16.arenaExtra(s), owned = ownedPasses(s), open = L16.openEv(now), -- A5 : affichage seulement (le serveur recalcule)
			eggDay = now // 86400, eggSel = d.eggSel, -- lot 18 : jour de l'offre B (horloge du serveur) et créatures choisies en attente (affichage)
			season = { cur = cur.n, premium = se.premium, plus = se.plus, tier = tier, xp = se.xp, daysLeft = cur.daysLeft or 0, startsAt = Config.SEASON.start, claimable = claimable, prev = se.prev ~= nil and not se.prev.seen },
		}
	end
end

---------------------------------------------------------------- Game Passes
MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, purchased)
	local s = sessions[player]
	if not (s and purchased == true and type(passId) == "number") then
		return
	end
	if not RunService:IsStudio() then
		-- audit sécurité (MOYEN 8) : le booléen « purchased » n'est jamais une preuve ; la possession est confirmée auprès de Roblox (en cas d'échec réseau :
		-- rien n'est livré ici, la vérification de l'arrivée suivante (UserOwnsGamePassAsync) rendra le passe). Studio : achats de test, non confirmables.
		local okOwn, owns = pcall(function()
			return MarketplaceService:UserOwnsGamePassAsync(player.UserId, passId)
		end)
		if not (okOwn and owns == true) or sessions[player] ~= s then
			if sessions[player] == s then
				K8.warn("Pass", player.Name .. " : achat du passe " .. tostring(passId) .. " non confirmé (" .. (okOwn and "non possédé" or tostring(owns)) .. ")")
			end
			return
		end
	end
	for name, def in pairs(Config.PASSES) do
		if Config.purchasable(def) and def.id == passId then
			if def.random == true and s.restricted ~= false then
				K8.warn("Policy", player.Name .. " : achat du pass « " .. name .. " » refusé (offres à hasard restreintes)") -- jamais livré à un joueur restreint
				notify(player, "🛒 Cette offre n'est pas disponible pour ton compte.")
			else
				s.passes[name] = true
				if def.random == true then
					s.ownedRandom[name] = true
				end
			end
		end
	end
	if passId == Config.PASSES.ExtraSlots.id and s.plot then
		refreshLocks(s) -- +4 emplacements : cadenas levés sans recréer les pads occupés
	end
	Lot7.L16.bought(s, "pass") -- lot 16 : aucune offre à l'écran juste après un achat
	sync(s)
end)

-- >>> PROTECTIONS (lot 22) : protections de base achetables en pièces et en Robux (logique : Shared/Defense, ServerScriptService/Protections). Aucune locale ajoutée.
Lot7.Prot = require(script.Parent:WaitForChild("Protections")).init({ Config = Config, sessions = sessions, holds = holds, notify = notify, sync = sync, levelOf = levelOf, income = income, secRefresh = Lot7.secRefresh, prompt = function(s, key, def)
	Lot7.L16.prompt(s, key, def, false) -- invite Roblox après validation serveur (rien n'est débité en cas d'erreur)
end })
Lot7.Prot.prevGrant = Lot7.grant
function Lot7.grant(s, name) -- reçus des produits « Prot* » livrés par Protections.grant (true, ou compensé en pièces) ; les autres produits inchangés
	local ok, msg = Lot7.Prot.grant(s, name)
	if ok ~= nil then
		return ok, msg
	end
	return Lot7.Prot.prevGrant(s, name)
end
function actions.protBuy(s, arg)
	Lot7.Prot.buy(s, arg)
end
function actions.protRobux(s, arg)
	Lot7.Prot.buyRobux(s, arg)
end
function actions.protRepair(s, arg)
	Lot7.Prot.repair(s, arg)
end
-- <<< PROTECTIONS

---------------------------------------------------------------- Produits développeur (achats Robux ponctuels)
MarketplaceService.ProcessReceipt = function(info)
	local player = Players:GetPlayerByUserId(info.PlayerId)
	local s = player and sessions[player]
	if not s then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	if s.noSave and not RunService:IsStudio() then
		-- audit sécurité (ÉLEVÉ 3) : profil en lecture seule (version plus récente du jeu, DataStore bloqué) : rien ne peut être sauvegardé, donc rien
		-- n'est livré ; Roblox rappellera ProcessReceipt dans une session qui sauvegarde (avant : PurchaseGranted sans sauvegarde = achat perdu)
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local rid = tostring(info.PurchaseId)
	local function persist()
		-- PurchaseGranted seulement une fois la sauvegarde réussie ; sinon Roblox rappellera ProcessReceipt (le reçu en mémoire n'est
		-- compté « traité » qu'après une sauvegarde réussie, la livraison n'est donc jamais refaite : s.pendingReceipts).
		if not s.noSave and not Data.save(player, s.data, s.leaving == true) then -- joueur en train de partir : libère aussi le verrou (sinon ce reçu le reprendrait après sa sauvegarde de départ)
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		s.pendingReceipts[rid] = nil
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	if s.pendingReceipts[rid] then
		return persist() -- déjà livré en mémoire, il ne reste qu'à sauvegarder
	end
	if s.data.receipts[rid] then
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	local granted = false
	for name, def in pairs(Config.PRODUCTS) do
		if Config.purchasable(def) and def.id == info.ProductId then
			if def.random == true and Lot7.awaitPolicy(s) then
				notify(player, "🛒 Cette offre n'est pas disponible pour ton compte.")
				return Enum.ProductPurchaseDecision.NotProcessedYet -- offre à hasard refusée côté serveur (PolicyService) : rien n'est livré
			end
			if s.pendingReceipts[rid] or s.data.receipts[rid] then
				return Enum.ProductPurchaseDecision.NotProcessedYet -- reçu livré pendant l'attente (appel concurrent du même reçu) : le deuxième appel ne livre rien
			end
			local l16ok, l16msg = Lot7.L16.grant(s, name, def) -- lot 16 : œufs (base, sac, débordement), packs, saison, chance, pièces, tickets, poses
			local l7ok, l7msg
			if l16ok == nil then
				l7ok, l7msg = Lot7.grant(s, name)
			end
			if l16ok == false then
				notify(player, l16msg)
				return Enum.ProductPurchaseDecision.NotProcessedYet
			elseif l16ok == true then
				-- livré par le lot 16 ; le reçu est enregistré plus bas
			elseif l7ok == false then
				notify(player, l7msg)
				return Enum.ProductPurchaseDecision.NotProcessedYet
			elseif l7ok == true then
				-- livré par le lot 7 (jetons, pluie de pièces) ; le reçu est enregistré plus bas
			elseif name == "CalendarCatchup" then
				-- lot 9b : un jeton de rattrapage du calendrier (plafond Config.CALENDAR.catchupMax : au-delà, rien n'est débité, le reçu sera rejoué)
				if not Lot7.Calendar.addCatch(Config, s.data.cal) then
					notify(player, "📅 Tu as déjà " .. Config.CALENDAR.catchupMax .. " rattrapages : utilises-en avant de finaliser cet achat (il sera livré automatiquement, rien n'est perdu).")
					return Enum.ProductPurchaseDecision.NotProcessedYet
				end
				notify(player, "📅 +1 rattrapage du calendrier (" .. s.data.cal.catch .. "/" .. Config.CALENDAR.catchupMax .. ").", "buy")
			elseif name == "StreakRestore" then
				-- lot 15 : sauvetage payant de la série (lot 16 : sans plafond d'achat), seulement si la série est réellement à sauver (vérifié aussi AVANT l'invite) ; sinon rien n'est livré (rejoué plus tard)
				local okS, why = L15.streakClaim(s, "product")
				if not okS then
					notify(player, why == "bagFull" and "🔥 Base et sac d'œufs pleins : libère une place, ton achat sera livré automatiquement." or "🔥 Ta série n'a pas besoin d'être sauvée : ton achat n'est pas livré (rien n'est perdu).")
					return Enum.ProductPurchaseDecision.NotProcessedYet
				end
			elseif name == "InstantHatch" then
				for i = 1, cap(s) do
					hatch(s, i)
				end
			elseif name == "Revive" then
				local rv = s.revive
				s.revive = nil
				player:SetAttribute("ReviveUntil", nil)
				local root = getRoot(player)
				if s.castle and not s.castle.finished and rv and os.clock() <= rv.expires + 5 and root then
					-- relance sur place : retour là où il est tombé, pv pleins, invulnérable un moment, la défaite n'est pas comptée
					root.CFrame = CFrame.new(rv.pos + Vector3.new(0, 3, 0))
					root.AssemblyLinearVelocity = Vector3.zero
					s.noCheckUntil = os.clock() + 2
					setHp(s, GC.maxHp)
					s.iframes = Config.REVIVE.iframes
					s.castle.deaths = math.max(0, s.castle.deaths - 1)
					notify(player, "💫 Relance ! Tu repars de là où tu es tombé.", "claim")
				else
					-- l'offre a expiré (ou il a quitté le château) : l'achat n'est jamais perdu, il est remplacé par une Potion de pièces (lot 18 : avantage fixe, plus de chance)
					s.data.doubleUntil = math.max(os.time(), s.data.doubleUntil) + Config.TRANSPARENT.potionSeconds
					notify(player, "💫 L'offre de relance avait expiré : une Potion de pièces (revenus x2, 15 min) t'est offerte à la place.", "claim")
				end
			end
			granted = true
			tele.log(player, "purchase_tier", def.robux, "_p" .. tele.priceTier(def.robux))
			tele.event(player, "funnel", "receipt", s.funnel) -- lot 16 (I.2) : entonnoir d'achat
			Lot7.L16.bought(s, name) -- lot 16 : aucune offre à l'écran juste après un achat
		end
	end
	if not granted then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local now = os.time()
	for k, t in pairs(s.data.receipts) do
		if type(t) ~= "number" or now - t > 30 * 86400 then
			s.data.receipts[k] = nil
		end
	end
	s.data.receipts[rid] = now
	s.pendingReceipts[rid] = true
	sync(s)
	return persist()
end

---------------------------------------------------------------- Cycle de vie des joueurs
local function claimPlot(player)
	for _, pl in ipairs(world.plots) do
		if not pl.owner then
			pl.owner = player
			pl.nameLabel.Text = "🏠 Base de " .. player.DisplayName
			return pl
		end
	end
	return nil
end

local function releasePlot(s)
	setDoorBarrier(s, false)
	Builder.clearSecurity(s.plot)
	if s.badge then
		s.badge:Destroy()
		s.badge = nil
	end
	for i = 1, Config.SLOTS_MAX do
		clearPad(s, i)
		s.plot.pads[i].lock.Enabled = true
		s.plot.pads[i].part.Transparency = 0.7
		s.plot.pads[i].frame.Color = Color3.fromRGB(50, 52, 58)
		s.plot.pads[i].frame.Material = Enum.Material.SmoothPlastic
	end
	s.plot.owner = nil
	s.plot.nameLabel.Text = "Base libre"
	Builder.clearBase(s.plot)
end

-- Partie pleine (5 joueurs au plus) ou lieu de jeu ouvert en trop : le joueur est renvoyé au hub (ou expulsé avec un message si le hub est injoignable).
local function bounceToHub(player, message)
	local hub = Config.Game.Places.hub
	local role = Config.Game.roleFor(game.PlaceId)
	if role == "game" and type(hub) == "number" and hub > 0 then
		local opts = Instance.new("TeleportOptions")
		opts:SetTeleportData({ from = "game", reason = "full" })
		local ok = pcall(function()
			TeleportService:TeleportAsync(hub, { player }, opts)
		end)
		if ok then
			return
		end
	end
	player:Kick(message)
end


local function onJoin(player)
	local okJ, joinData = pcall(function()
		return player:GetJoinData().TeleportData
	end)
	local admitted, why = Party.admitJoin(serverPartyId, okJ and joinData or nil, #Players:GetPlayers() - 1, Config.Game.MaxPlayers, Config.Game.roleFor(game.PlaceId))
	if not admitted then
		bounceToHub(player, why == "full" and ("Cette partie est pleine (" .. Config.Game.MaxPlayers .. " joueurs maximum). Réessaie avec une autre partie.") or "Tu ne fais pas partie de cette partie.")
		return
	end
	-- audit sécurité (MOYEN 6) : le TeleportData vient du client. Identifiant de partie et mode ne sont acceptés que sur un serveur RÉSERVÉ
	-- (PrivateServerId non vide : on n'y entre que téléporté par le hub) ; sur un serveur public, le premier venu ne peut plus verrouiller le serveur
	-- (faux partyId) ni imposer le mode Château / classé.
	local reserved = game.PrivateServerId ~= nil and game.PrivateServerId ~= ""
	if reserved and serverPartyId == nil and okJ and type(joinData) == "table" and type(joinData.partyId) == "string" and #joinData.partyId <= 64 then
		serverPartyId = joinData.partyId
	end
	if reserved and okJ and type(joinData) == "table" and joinData.mode == "castle" and next(sessions) == nil then
		serverMode = "castle" -- le premier joueur détermine le mode du serveur réservé
	elseif reserved and okJ and type(joinData) == "table" and joinData.mode == "ranked" and next(sessions) == nil then
		serverMode = "ranked" -- lot 14 : serveur réservé d'un match classé en direct (le match est vérifié dans PvpMatch_v1, pas dans le TeleportData)
	end
	local late = next(sessions) ~= nil -- arrivée dans une partie déjà commencée
	local waitedLeave = 0
	while leavingSave[player.UserId] and waitedLeave < 20 and player.Parent do -- il vient de partir : attendre la fin de sa sauvegarde (sinon on lirait un profil périmé puis on l'écraserait)
		task.wait(0.25)
		waitedLeave += 0.25
	end
	local d, noSave, storedLast = Data.load(player)
	if not d then
		player:Kick("Impossible de charger tes données. Reconnecte-toi dans un instant.")
		return
	end
	do -- il revient avant que sa dernière sauvegarde ait réussi : ce profil fait foi SEULEMENT s'il est plus récent que le profil chargé (audit sécurité,
		-- MOYEN 5 : s'il a joué et sauvegardé sur un autre serveur entre-temps, le profil chargé est le bon et l'ancien est jeté)
		local ps = pendingSaves[player.UserId]
		if ps and not noSave then
			pendingSaves[player.UserId] = nil
			if (tonumber(storedLast) or 0) <= ps.at then
				d = ps.d
			end
		end
	end
	if not player.Parent then
		if not noSave then
			Data.save(player, d, true) -- libère le verrou de session
		end
		return
	end
	local plot = claimPlot(player)
	if not plot then
		if not noSave then
			Data.save(player, d, true) -- libère le verrou de session avant de refuser
		end
		player:Kick("Serveur plein. Réessaie dans un autre serveur.")
		return
	end

	local ls = Instance.new("Folder")
	ls.Name = "leaderstats"
	local function stat(name)
		local v = Instance.new("IntValue")
		v.Name = name
		v.Parent = ls
		return v
	end
	local rankStat = Instance.new("StringValue")
	rankStat.Name = "Rang"
	rankStat.Parent = ls
	local s = {
		species = speciesCount(d), lsRank = rankStat,
		quiet = true, -- vague 1 (A4-02) : éclosions sans animation jusqu'au premier geste du joueur (Lot7.endQuiet)
		quietBefore = os.time() + 3, -- œufs finis avant l'arrivée (hors ligne) seulement
		player = player, data = d, plot = plot, carry = {}, carryParts = {}, labels = {}, passes = {},

		graceUntil = late and (os.time() + Config.Game.LateJoinGrace) or 0, hp = Config.GUARD.maxHp, iframes = 0, sinceHit = 99, stun = 0, lastAct = 0, lastActive = os.clock(), lastTap = 0, lastSteal = 0, lastFull = 0, noSave = noSave,
		followers = {}, ownedRandom = {}, pendingReceipts = {}, flags = 0, noCheckUntil = 0, syncT = 0, leaving = false, traps = {},
		runes = { 1, 1, 1, 1 }, lastRune = 0, runeLock = 0,
		lsCoins = stat("Pièces"), lsSpeed = stat("Vitesse"), lsRb = stat("Renaissances"),
	}
	ls.Parent = player
	player:SetAttribute("Hp", Config.GUARD.maxHp)
	player:SetAttribute("MaxHp", Config.GUARD.maxHp)
	sessions[player] = s
	do -- lot 9 (mesure de rétention) : jours UTC de première et de dernière connexion, aucune donnée personnelle
		local today = os.time() // 86400
		if d.firstSeen == 0 then
			d.firstSeen = today
		end
		local back = d.lastSeen ~= today and tele.retentionDay(d.firstSeen, today) or nil
		if back then
			tele.log(player, "retention_day" .. back)
		end
		if d.lastSeen ~= today then
			local days, sfx = tele.returnBucket(d.firstSeen, today)
			if days then
				tele.retention(player, "return_day", days, sfx) -- 2026-12-16 : jour de retour (une fois par jour UTC)
			end
		end
		d.lastSeen = today
		if Config.SHOWCASE.enabled then -- idée 3 : propriétaire de la vitrine du jour dont le bonus n'a pas été enregistré (arrêt serveur) : accordé une fois, ce jour seulement
			task.spawn(function()
				local okStore, store = pcall(function()
					return game:GetService("DataStoreService"):GetDataStore(Config.SHOWCASE.storeName)
				end)
				if okStore and player.Parent and L15.SC.onLogin(store, d.showcase, { userId = player.UserId, name = player.DisplayName }, os.time(), task.wait) == "granted" then
					notify(player, "🏆 Vitrine du jour : +5 % de revenus pendant 24 h.", "claim")
				end
			end)
		end
		s.joinClock = os.clock()
		s.npcStart = os.time() -- lot 15 : 8 premières minutes de la session sans PNJ
	end
	if plot and plot.spawn then
		player:SetAttribute("BaseX", plot.spawn.Position.X) -- le client affiche la distance à la base sur la bannière de zone
		player:SetAttribute("BaseZ", plot.spawn.Position.Z)
	end
	if late and not L15.Onb.active(d.onb) then -- retour Studio : pas de notification de protection pendant la visite et le tutoriel
		notify(player, "🛡 Tu arrives en cours de partie : tes œufs sont protégés " .. Config.Game.LateJoinGrace .. " s.")
	end

	for name, def in pairs(Config.PASSES) do
		s.passes[name] = false
		if Config.purchasable(def) then
			local ok, owns = pcall(function()
				return MarketplaceService:UserOwnsGamePassAsync(player.UserId, def.id)
			end)
			if def.random == true then
				s.ownedRandom[name] = ok and owns == true -- passe à hasard : possédée mais INACTIVE tant que PolicyService n'a pas confirmé « non restreint » (voir fetchPolicy)
			else
				s.passes[name] = ok and owns == true
			end
		end
	end

	-- Fiabilité serveur (audit #3) : UserOwnsGamePassAsync, PolicyService et le lot 16 attendent le réseau ; un départ pendant ces attentes arrête l'arrivée.
	if sessions[player] ~= s or not player.Parent then
		return -- parti pendant l'attente réseau : PlayerRemoving a déjà sauvegardé et libéré la base (rien à reconstruire)
	end
	Lot7.restoreBuffs(s) -- pluie de pièces offerte par ce joueur sur un serveur fermé depuis : le temps restant est rendu une fois
	Lot7.fetchPolicy(s) -- offres à hasard : masquées et refusées tant que PolicyService n'a pas confirmé qu'elles sont permises
	if sessions[player] ~= s or not player.Parent then
		return -- parti pendant l'attente (audit #3)
	end
	Lot7.L16.join(s) -- lot 16 : passe de combat (saison à jour, récapitulatif), offres contextuelles, version publiée (télémétrie)
	if sessions[player] ~= s or not player.Parent then
		return -- parti pendant l'attente (audit #3)
	end
	s.baseLevel = levelOf(s) -- le revenu (gains hors ligne compris) dépend du niveau de maison ; la base est construite plus bas par applyBase
	-- gains hors-ligne (les œufs éclosent seuls grâce aux horodatages)
	local away = math.clamp(os.time() - d.last, 0, Config.IDLE.offlineMaxSeconds)
	if away > 30 then
		local gain = income(s) * away * Config.IDLE.offlineRate
		d.pendingAway = math.min(d.pendingAway + gain, math.max(income(s), 1) * Config.IDLE.offlineMaxSeconds * Config.IDLE.offlineRate) -- mis de côté (plafonné) : se récupère d'un clic (claimAway)
	end
	if d.pendingAway >= 1 then
		notify(player, "💤 Gains pendant ton absence : " .. Config.fmt(d.pendingAway) .. " 🪙 : touche « Récupérer »")
	end

	ensureQuests(s)
	pvpState(s) -- nouvelle saison : récompense de la précédente et remise à zéro douce
	if serverMode == "ranked" then
		Lot7.Live.arenaJoin(s, okJ and joinData or nil) -- lot 14 : joueur du match (sinon renvoyé chez lui)
	end
	if sessions[player] ~= s or not player.Parent then
		return -- parti pendant l'attente (audit #3)
	end
	applyBase(s, false)
	updateSign(s)
	refreshAllPads(s)
	if #d.pb > 0 then -- champ HÉRITÉ (ancien passe retiré) : ses œufs en attente sont rangés (base, sac ou coffre : jamais perdus), puis le champ est vidé
		local n = #d.pb
		for _, t in ipairs(d.pb) do
			Lot7.L16.storeEgg(s, t, "r")
		end
		d.pb = {}
		refreshAllPads(s)
		notify(player, "🥚 " .. n .. " œuf(s) en attente d'une ancienne offre ont été rangés dans ta base ou ton sac d'œufs.", "claim")
	end
	s.welcome = "wait"
	task.delay(5, function() -- lot 12 B : reconnexion avec un tirage de cartes en attente : mêmes cartes, temps restant (échu : première carte d'office)
		if player.Parent and sessions[player] == s and not s.battle then
			L15.sendPick(s)
		end
	end)
	task.delay(Config.WELCOME.delay, function()
		giveWelcome(player, s) -- œuf de bienvenue (une fois par profil, 20 s après l'arrivée)
		K8.firstEpic(player, s) -- œuf « premier pic » (Config.FIRST_EPIC), après l'œuf de bienvenue
	end)
	player:SetAttribute("PlotCF", plot.cf) -- position de la base : sert aux caméras des cinématiques (réplication sûre)
	player.RespawnLocation = plot.spawn
	player.CharacterAdded:Connect(function(char)
		local hum = char:WaitForChild("Humanoid")
		s.stun = 0
		s.carry = {}
		s.carryParts = {}
		s.lastPos = nil
		s.hall = nil -- mission vol/gardiens : réapparition = plus au salon du Château
		s.followers = {}
		applySpeed(s)
		task.spawn(function()
			char:WaitForChild("HumanoidRootPart", 10)
			if player.Parent and sessions[player] == s then
				rebuildFollowers(s)
				if serverMode == "castle" and not s.castle then
					castleEnter(s) -- serveur de mode Château : arrivée directement à l'entrée du donjon
				end
			end
		end)
		hum.Died:Connect(function()
			dropCarry(s)
			clearFollowers(s)
			task.delay(3, function()
				if player.Parent and sessions[player] == s then
					pcall(function()
						player:LoadCharacterAsync()
					end)
				end
			end)
		end)
	end)
	if player.Parent then
		local ok, err = pcall(function()
			player:LoadCharacterAsync()
		end)
		if not ok then
			K8.warn("OnJoin", "LoadCharacterAsync : " .. tostring(err))
		end
		if player.Parent then
			sync(s)
		end
	end
end

Players.PlayerAdded:Connect(onJoin)
-- Filet de sécurité : personnage garanti dans la zone, replacement si chute (voir Spawn / SpawnGuard, traces [Spawn] en console serveur)
require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SpawnGuard")).attach({
	role = "game",
	safeCFrame = function(p)
		local ss = sessions[p]
		local sp = ss and ss.plot and ss.plot.spawn
		if sp then
			return sp.CFrame + Vector3.new(0, 4, 0)
		end
		local pa = Config.Map2.plazaArrival
		return CFrame.new(pa.x, 8, pa.z) -- sur la place du marché (point sûr au nord du carrousel) : toujours au sol
	end,
	exempt = function(p) -- mission vol/gardiens : le salon du Château est hors de la zone (anti-coincé propre : Lot7.Hall.step)
		local ss = sessions[p]
		return ss ~= nil and ss.hall == true
	end,
	onPlace = function(p) -- audit sécurité (ÉLEVÉ 1) : sauvetage voulu (chute, coincé) : jamais recalé par le contrôle de déplacement de fastTick
		local ss = sessions[p]
		if ss then
			ss.noCheckUntil = os.clock() + 2
			ss.lastPos = nil
		end
	end,
})
for _, p in ipairs(Players:GetPlayers()) do
	task.spawn(onJoin, p)
end

-- Profils dont la sauvegarde de départ a échoué : réessayée en arrière-plan (délais croissants, 10 essais), abandonnée si le joueur est revenu
-- (sa nouvelle session reprend ce profil au chargement) ; vidée aussi à la fermeture du serveur (BindToClose).
-- Entrée : { d = profil, at = os.time() du départ } (audit sécurité, MOYEN 5) : jamais écrite par-dessus un profil sauvegardé APRÈS « at » (Data.save notAfter),
-- retirée à l'abandon (10 essais) ou dès que le profil stocké est plus récent ; préférée au chargement seulement si elle est plus récente que lui.
function saveLater(player, d)
	local uid = player.UserId
	local entry = { d = d, at = os.time() }
	pendingSaves[uid] = entry
	task.spawn(function()
		local delay = 4
		for _ = 1, 10 do
			task.wait(delay)
			delay = math.min(delay * 2, 60)
			if pendingSaves[uid] ~= entry then
				return
			end
			if Players:GetPlayerByUserId(uid) then
				return -- revenu : le chargement a repris pendingSaves, rien à écraser
			end
			local okSave, why = Data.save(player, d, true, entry.at)
			if okSave or why == "stale" then
				pendingSaves[uid] = nil
				return
			end
		end
		if pendingSaves[uid] == entry then
			pendingSaves[uid] = nil -- abandon : plus aucune réécriture tardive (retour sur ce serveur, BindToClose) d'un profil devenu périmé
			K8.warn("Data", "sauvegarde différée abandonnée pour " .. tostring(uid))
		end
	end)
end

Players.PlayerRemoving:Connect(function(player)
	local s = sessions[player]
	if not s then
		return
	end
	-- Fiabilité serveur (audit #2) : posé DÈS LA PREMIÈRE LIGNE (avant les crochets et l'attente du calendrier) : une reconnexion rapide sur ce serveur attend
	-- la fin de la sauvegarde de départ au lieu de charger l'autosave précédente (retour en arrière ou duplication avec les échanges).
	leavingSave[player.UserId] = true
	s.leaving = true -- l'autosave ne doit plus reprendre le verrou de session après ce point
	-- Fiabilité serveur (audit #1) : chaque crochet de départ est isolé (pcall + K8.warn) : une erreur dans l'un d'eux ne saute plus la sauvegarde, la libération
	-- de la base ni le retrait de la session (sinon : verrou gardé 120 s, base « occupée », et après 5 incidents plus aucune base libre : « Serveur plein »).
	local function step(tag, fn, ...)
		local ok, err = pcall(fn, ...)
		if not ok then
			K8.warn("Leave", tag .. " : " .. tostring(err))
		end
	end
	step("duelLeave", L15.duelLeave, s) -- lot 13 : duel en cours = forfait (défaite comptée dans le profil AVANT la sauvegarde ci-dessous), défis retirés
	step("calBusy", function() -- lot 9b : une réclamation du calendrier en cours (sauvegarde puis octroi) se termine AVANT la sauvegarde de départ
		local t0 = os.clock()
		while s.calBusy and os.clock() - t0 < 15 do
			task.wait(0.1)
		end
	end)
	step("Kiosk.forget", K8.Kiosk.forget, player) -- lot 8B : pause du kiosque (table à clés faibles : facultatif)
	step("Sellers.forget", K8.Sellers.forget, player) -- lot 16 : pause des vendeurs
	step("L16.leave", Lot7.L16.leave, s) -- lot 16 : état des offres et des pauses du joueur libéré (aucune fuite)
	L15.books[player] = nil -- lot 15 : carnet d'offres libéré (pas de fuite mémoire) ; les compteurs du profil restent (aucune rencontre relancée en se reconnectant)
	step("tele", function()
		local early = tele.earlyLeave(s.data.played) -- 2026-12-16 : départ avant 10 min de jeu cumulé
		if early then
			tele.retention(player, "early_leave", s.data.played, L15.Onb.active(s.data.onb) and "_tut" or "")
		end
		tele.log(player, "session_length", os.clock() - (s.joinClock or os.clock()))
		tele.flush(player, early and 2 or 1)
	end)
	step("Live.onLeave", Lot7.Live.onLeave, s) -- lot 14 : retrait de la file ; combat en direct en cours = forfait écrit dans le profil AVANT la sauvegarde ci-dessous
	step("onLeave", Lot7.onLeave, s) -- annule tout vol de corbeau en cours (jeton rendu au voleur AVANT la sauvegarde), vide les états du joueur
	step("dropCarry", dropCarry, s)
	step("clearFollowers", clearFollowers, s)
	holds[player] = nil
	-- Fin TOUJOURS exécutée : sauvegarde (libère le verrou), base libérée, session retirée.
	if not s.noSave then
		local okCall, okSave = pcall(Data.save, player, s.data, true) -- libère le verrou
		if not (okCall and okSave) then
			if not okCall then
				K8.warn("Leave", "Data.save : " .. tostring(okSave))
			end
			saveLater(player, s.data) -- DataStore en panne ou lent : on réessaie en arrière-plan (la progression n'est pas perdue)
		end
		step("submit", Data.submit, player, s.data)
	end
	leavingSave[player.UserId] = nil -- retiré seulement après la sauvegarde (ou sa mise en attente : pendingSaves, repris au chargement)
	step("releasePlot", releasePlot, s)
	if s.plot and s.plot.owner == player then
		s.plot.owner = nil -- libération partielle (erreur dans releasePlot) : la base redevient au moins attribuable
	end
	sessions[player] = nil
end)

-- sauvegarde automatique toutes les 60 s
task.spawn(function()
	while true do
		task.wait(60)
		for player, s in pairs(sessions) do
			if not s.noSave and not s.leaving then
				task.spawn(function()
					Data.save(player, s.data)
					Data.submit(player, s.data)
				end)
			end
		end
	end
end)

game:BindToClose(function()
	pcall(Lot7.abortAll) -- d'abord : tout vol de corbeau en cours est annulé et son jeton rendu dans le profil, AVANT les sauvegardes ci-dessous
	pcall(Lot7.persistBuffs) -- fin de la pluie de pièces écrite dans le profil du donateur présent
	local pending = 0
	for uid, e in pairs(pendingSaves) do -- profils de joueurs déjà partis dont la sauvegarde a échoué (jamais par-dessus un profil plus récent : notAfter)
		pending += 1
		task.spawn(function()
			local ghost = Players:GetPlayerByUserId(uid) or { UserId = uid, Name = "joueur " .. uid }
			if Data.save(ghost, e.d, true, e.at) then
				pendingSaves[uid] = nil
			end
			pending -= 1
		end)
	end
	for player, s in pairs(sessions) do
		if not s.noSave then
			pending += 1
			task.spawn(function()
				Data.save(player, s.data, true)
				pending -= 1
			end)
		end
	end
	local t0 = os.clock()
	while (pending > 0 or Lot7.logPending() > 0) and os.clock() - t0 < 25 do -- (le journal RavenLog est vidé dans la même limite de temps)
		task.wait()
	end
end)

-- classement global : rafraîchi toutes les 2 minutes
task.spawn(function()
	while true do
		topCache = Data.top(10)
		task.wait(120)
	end
end)

print("[Chipe-Œufs] serveur prêt")
