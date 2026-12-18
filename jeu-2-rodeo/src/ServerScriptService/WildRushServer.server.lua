-- WILD RUSH - serveur. Autorite unique sur la course : mouvement, colere, lasso, obstacles, pieces, recompenses.
-- Le client n'envoie que des intentions (direction, saut, lasso, jouer) ; aucun montant, position ni duree n'est accepte.
-- Regles pures : ReplicatedStorage/WildRush/{Rules,Segments,Profile}. Piste : Services/Track. Sauvegarde : Services/DataService.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local WildRush = ReplicatedStorage:WaitForChild("WildRush")
local AnimalConfig = require(WildRush:WaitForChild("AnimalConfig"))
local GameConfig = require(WildRush:WaitForChild("GameConfig"))
local Rules = require(WildRush:WaitForChild("Rules"))
local Economy = require(WildRush:WaitForChild("Economy"))
local Segments = require(WildRush:WaitForChild("Segments"))
local Profile = require(WildRush:WaitForChild("Profile"))
local LionBoss = require(WildRush:WaitForChild("LionBoss"))
local Access = require(WildRush:WaitForChild("Access"))
local IslandProgress = require(WildRush:WaitForChild("IslandProgress"))
local Flight = require(WildRush:WaitForChild("Flight"))
local Variants = require(WildRush:WaitForChild("Variants"))
local Zones = require(WildRush:WaitForChild("Zones"))
local Album = require(WildRush:WaitForChild("Album"))
local Guide = require(WildRush:WaitForChild("Guide"))
local Revive = require(WildRush:WaitForChild("Revive"))
local ShopCatalog = require(WildRush:WaitForChild("ShopCatalog"))
local Entitlements = require(WildRush:WaitForChild("Entitlements"))
local Skins = require(WildRush:WaitForChild("Skins"))
local Capture = require(WildRush:WaitForChild("Capture"))
local AngerProfiles = require(WildRush:WaitForChild("AngerProfiles"))

local Services = script.Parent:WaitForChild("Services")
local AnimalRig = require(Services:WaitForChild("AnimalRig"))
local AssetLoader = require(Services:WaitForChild("AssetLoader"))
local Assets = require(WildRush:WaitForChild("Assets"))
local AssetGauge = require(WildRush:WaitForChild("AssetGauge"))
local SeatPose = require(WildRush:WaitForChild("SeatPose"))
for _, id in pairs(Assets.Animals) do
	task.spawn(AssetLoader.template, id) -- prechauffe le cache : evite un LoadAsset en pleine course
end
-- Decor approuve (acacias, rochers, termitiere...) : copies dans ReplicatedStorage.WildRushDecor pour SceneryClient,
-- qui les pose cote client quand ils sont assez legers ; absents => formes procedurales (aucune erreur).
do
	local decorFolder = Instance.new("Folder")
	decorFolder.Name = "WildRushDecor"
	decorFolder.Parent = ReplicatedStorage
	local decorIds = table.clone(Assets.Decor)
	-- props et tuiles de sol de la course (Scenery.assetFor : "prop_" / "tile_" .. cle) ; absents => recettes procedurales
	for prefix, group in pairs({ prop_ = Assets.Props, tile_ = Assets.Tiles }) do
		for key, id in pairs(type(group) == "table" and group or {}) do
			decorIds[prefix .. key] = id
		end
	end
	-- fluidite (A) : plus d'oiseau perche d'ambiance (AmbientFauna supprime) ; Assets.Ambient.Bird garde son id (retour arriere)
	for key, id in pairs(decorIds) do
		task.spawn(function()
			local okDecor, model = pcall(AssetLoader.clone, id)
			if okDecor and model then
				model.Name = key
				model.Parent = decorFolder
			end
		end)
	end
end
-- Apercus de la boutique 3D : modeles legers deposes dans ReplicatedStorage.WildRushShopPreview (lus par ShopUI),
-- remplis en tache de fond ; un modele manquant = forme de repli cote client.
do
	local ShopPreview = require(WildRush:WaitForChild("ShopPreview"))
	local okPreview, errPreview = pcall(function()
		require(Services:WaitForChild("ShopPreviewService")).populate({
			Parent = ReplicatedStorage,
			Folder = ShopPreview.FOLDER,
			Names = ShopPreview.names(),
			Max = ShopPreview.MAX_MODELS,
			Assets = Assets,
			AssetLoader = AssetLoader,
			ModelFactory = require(Services:WaitForChild("ModelFactory")),
			Animals = require(WildRush:WaitForChild("AnimalConfig")).Animals,
		})
	end)
	if not okPreview then
		warn("[WildRush] apercus boutique indisponibles : " .. tostring(errPreview))
	end
end
local DataService = require(Services:WaitForChild("DataService"))
local ModelFactory = require(Services:WaitForChild("ModelFactory"))
local PassVerify = require(Services:WaitForChild("PassVerify"))
local Track = require(Services:WaitForChild("Track"))
local ModelCache = require(Services:WaitForChild("ModelCache"))
local MOUNT_CACHE_MAX = 8 -- montures construites gardees par joueur (audit D5)
-- Carte de l'ile 1 (modele approuve) : copie dans ReplicatedStorage.WildRush.IslandMap pour la vue CARTE du client.
-- Absente si le chargement echoue : le client garde la liste des noeuds.
do
	local Assets = require(WildRush:WaitForChild("Assets"))
	local mapTemplate = require(Services:WaitForChild("AssetLoader")).clone(Assets.Maps.island1_diamond)
	if mapTemplate then
		mapTemplate.Name = "IslandMap"
		mapTemplate.Parent = WildRush
	end
end
local Progress = require(Services:WaitForChild("Progress"))
local ZooService = require(Services:WaitForChild("ZooService"))
local Tutorial = require(Services:WaitForChild("Tutorial"))
local TutorialCourse = require(WildRush:WaitForChild("TutorialCourse"))
local Capacity = require(WildRush:WaitForChild("Capacity"))
local PerkRuntime = require(WildRush:WaitForChild("PerkRuntime"))
local BoatFactory = require(Services:WaitForChild("BoatFactory"))
local HubScene = require(WildRush:WaitForChild("HubScene"))
local ZooDeck = require(WildRush:WaitForChild("ZooDeck"))
local PauseRules = require(WildRush:WaitForChild("PauseRules"))
local DeviceProfile = require(WildRush:WaitForChild("DeviceProfile")) -- tolerance de visee seule (parite des regles)

local Animals = AnimalConfig.Animals

-- REMOTES (le client ne peut que demander ; les arguments sont valides ci-dessous)

local Remotes = WildRush:FindFirstChild("Remotes")
if not Remotes then
	Remotes = Instance.new("Folder")
	Remotes.Name = "Remotes"
	Remotes.Parent = WildRush
end

local function createRemote(name)
	local remote = Remotes:FindFirstChild(name)
	if not remote then
		remote = Instance.new("RemoteEvent")
		remote.Name = name
		remote.Parent = Remotes
	end
	return remote
end

local MoveRemote = createRemote("Move")
local JumpRemote = createRemote("Jump")
local TameRemote = createRemote("Tame")
local RunRemote = createRemote("Run")
local UpdateRemote = createRemote("Update")
local MissionClaimRemote = createRemote("MissionClaim")
local ProgressRequestRemote = createRemote("ProgressRequest")
local HubEnterRemote = createRemote("HubEnter")
local ZoneUnlockRemote = createRemote("ZoneUnlock")
local AlbumRemote = createRemote("Album")
local GuideRemote = createRemote("Guide")
local EquipSkinRemote = createRemote("EquipSkin")
local StartMountRemote = createRemote("StartMount")
local OpenCrateRemote = createRemote("OpenCrate") -- client -> serveur : cle de caisse de niveau a ouvrir (lot 6)
local CrateResultRemote = createRemote("CrateResult") -- serveur -> client : resultat de l'ouverture (animation, message)
local PauseRemote = createRemote("Pause") -- client -> serveur : true = pause solo, false = reprise (PauseRules)

Progress.init(function(player, action, payload)
	UpdateRemote:FireClient(player, action, payload)
end)
ZooService.init(function(player, action, payload)
	UpdateRemote:FireClient(player, action, payload)
end)
Tutorial.init(function(player, action, payload)
	UpdateRemote:FireClient(player, action, payload)
end)
-- Zoo evolutif : un seul point d'entree ; le client envoie { action, identifiants, cases }, jamais un montant ni un temps.
local markHubDirty -- declaree ici (definie avec le bateau plus bas) : le handler du zoo en a besoin
local ZooActionRemote = createRemote("ZooAction")
ZooActionRemote.OnServerEvent:Connect(function(player, request)
	if type(request) ~= "table" then
		return
	end
	if request.action == "freeChest" then
		-- coffre gratuit (Retention, profil) : seule l'intention compte ; montant, horloge et cadence viennent du serveur
		Progress.claimChest(player)
		return
	end
	local result = ZooService.handle(player, request)
	-- Effets de bord communs a toutes les actions du zoo (B2) : solde a jour cote client, mission « Ameliorer un habitat »,
	-- bateau reconstruit (niveaux et enclos visibles). Rien ne vient du client : seul le resultat du serveur compte.
	if result and result.ok and request.action ~= "view" then
		local levelUp = request.action == "upgrade" or request.action == "useToken" -- jeton gratuit (P3) : meme effet
		if levelUp then
			Progress.event(player, { type = "habitat_upgrade" })
			Progress.checkLevels(player) -- objectif d'habitat rempli : niveau d'ile valide tout de suite
			markHubDirty(player, "levels") -- panneau, niveau et stade d'enclos sur place si possible (sinon reconstruction)
		elseif
			request.action == "autoPlace"
			or request.action == "place"
			or request.action == "move"
			or request.action == "remove"
			or request.action == "rotate"
		then
			markHubDirty(player)
		else
			-- decor gagne (calendrier de retour, boutique du zoo...) : decors du pont mis a jour sur place, sans reconstruire
			-- le bateau (aucun effet si la liste visible n'a pas change)
			markHubDirty(player, true)
		end
		Progress.push(player)
	end
end)

MissionClaimRemote.OnServerEvent:Connect(function(player, id)
	if type(id) == "string" then
		Progress.claim(player, id)
	end
end)
-- Equipement d'un skin possede : le serveur verifie la possession (jamais le client). skinId nil = retirer.
EquipSkinRemote.OnServerEvent:Connect(function(player, species, skinId)
	if type(species) == "string" and (skinId == nil or type(skinId) == "string") then
		local ok, reason = Progress.equipSkin(player, species, skinId)
		if not ok then
			UpdateRemote:FireClient(player, "Message", "SKIN : " .. tostring(reason))
		end
	end
end)
ProgressRequestRemote.OnServerEvent:Connect(function(player)
	Progress.request(player)
end)

-- MONDE

local World = workspace:FindFirstChild("WildRushWorld")
if World then
	World:Destroy()
end
World = Instance.new("Folder")
World.Name = "WildRushWorld"
World.Parent = workspace

local TracksFolder = Instance.new("Folder")
TracksFolder.Name = "Tracks"
TracksFolder.Parent = World

local runs = {} -- [player] = run

-- AVANTAGES D'HABITAT EN COURSE (PerkRuntime) : tout est calcule cote serveur, depuis l'etat du zoo relu a chaque startRun.
-- Config d'animal de la course : copie propre a la course (colere + bonus, capacite renforcee, casse) ; AnimalConfig.Animals
-- n'est jamais modifiee. Sans avantage pour l'espece, c'est la config globale elle-meme (comportement identique a l'ancien).
local function animalOf(run, name)
	local a = run.AnimalCfg[name]
	if a == nil then
		a = PerkRuntime.effectiveAnimal(Animals[name], run.Perks[name])
		run.AnimalCfg[name] = a
	end
	return a
end

-- Pieces bonus d'avantage : creditees au solde, plafonnees par course (PerkRuntime.grant) ; hors compteur CoinsRun (missions).
-- Choix « pieces de course = jeu local » : ces pieces d'habitat ne sont PAS gelees par le verrou de session (le delta
-- de SaveMerge les additionne a la sauvegarde ; elles sont plafonnees par course).
local function grantPerkCoins(run, amount)
	local granted = PerkRuntime.grant(run.Ledger, amount)
	if granted > 0 then
		local data = DataService.data(run.Player)
		if data then
			data.Coins = math.min(data.Coins + granted, Profile.MAX_COINS)
			DataService.markDirty(run.Player)
		end
	end
	return granted
end

-- Gain d'une action de la monture actuelle (CoinBonusAction), une fois par intervalle (anti-rafale).
local function perkAction(run, action)
	local value = PerkRuntime.actionCoins(run.Perks[run.Animal], action)
	if value > 0 and PerkRuntime.actionReady(run.Actions, action, run.PerkClock) then
		grantPerkCoins(run, value)
	end
end
-- Game Passes possedes (verifies a la connexion) -> multiplicateurs ; restaures a chaque connexion.
local passesOf = {}
local ownedKeysOf = {} -- [player] = { [cle] = true } : ensemble courant, modifie en place (un achat pendant une relecture n'est pas perdu)
local purchasedOf = {} -- [player] = { [cle] = true } : cles posees par l'evenement d'achat (provisoires), jamais retirees par refreshPasses
local confirmedOf = {} -- [player] = { [cle] = true } : cles confirmees par le serveur (relecture de connexion ou verification d'achat)
local function applyPasses(player)
	local owned = ownedKeysOf[player]
	if not owned or player.Parent ~= Players then
		return
	end
	passesOf[player] = Entitlements.fromOwned(owned)
	local keys = {}
	for key in pairs(owned) do
		table.insert(keys, key)
	end
	Progress.setOwnedPasses(player, keys)
end

-- Relit la possession. Part de l'ensemble precedent : une cle n'est retiree que sur reponse reussie ET non possedee
-- (une erreur transitoire de MarketplaceService ne retire jamais un pass).
local function refreshPasses(player)
	if player.Parent ~= Players then
		return
	end
	local owned = ownedKeysOf[player]
	if not owned then
		owned = {}
		ownedKeysOf[player] = owned
	end
	local okMarket, MS = pcall(function()
		return game:GetService("MarketplaceService")
	end)
	if okMarket and MS then
		for _, product in ipairs(ShopCatalog.Products) do
			if product.Kind == "GamePass" and product.Id then
				local ok, has = pcall(function()
					return MS:UserOwnsGamePassAsync(player.UserId, product.Id)
				end)
				if ok and has then
					owned[product.Key] = true
					confirmedOf[player] = confirmedOf[player] or {}
					confirmedOf[player][product.Key] = true -- confirmee : la verification d'achat ne la retirera jamais
				elseif ok and not has and ownedKeysOf[player] == owned then
					-- une cle posee par l'evenement d'achat n'est jamais retiree ici (la lecture peut etre en cache)
					local bought = purchasedOf[player]
					if not (bought and bought[product.Key]) then
						owned[product.Key] = nil
					end
				end
				if player.Parent ~= Players then
					ownedKeysOf[player] = nil -- parti pendant la relecture : rien ne doit rester
					return
				end
			end
		end
	end
	applyPasses(player)
end

-- Achat d'un Game Pass en jeu. PromptGamePassPurchaseFinished peut etre forge par un client : le droit est accorde
-- PROVISOIREMENT (effet immediat), puis verifie cote serveur par UserOwnsGamePassAsync (+3 s puis toutes les 10 s,
-- ~60 s). Confirme -> definitif ; toujours faux a la fin -> retire (PassVerify, logique pure testee sous Lune).
-- Une cle deja confirmee par la relecture de connexion n'est jamais retiree par ce mecanisme.
do
	local okMarket, MarketplaceService = pcall(function()
		return game:GetService("MarketplaceService")
	end)
	if okMarket and MarketplaceService and MarketplaceService.PromptGamePassPurchaseFinished then
		MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, wasPurchased)
			if not wasPurchased or player.Parent ~= Players then
				return -- joueur parti : on ne recree rien apres PlayerRemoving
			end
			for _, product in ipairs(ShopCatalog.Products) do
				if product.Kind == "GamePass" and product.Id and product.Id == passId then
					local key = product.Key
					if confirmedOf[player] and confirmedOf[player][key] then
						return -- deja confirmee : rien a verifier
					end
					if purchasedOf[player] and purchasedOf[player][key] then
						return -- verification deja en cours pour cette cle
					end
					purchasedOf[player] = purchasedOf[player] or {}
					purchasedOf[player][key] = true
					ownedKeysOf[player] = ownedKeysOf[player] or {}
					ownedKeysOf[player][key] = true
					applyPasses(player)
					task.spawn(function()
						local outcome = PassVerify.run({
							wait = task.wait,
							check = function()
								return pcall(function()
									return MarketplaceService:UserOwnsGamePassAsync(player.UserId, product.Id)
								end)
							end,
							isGone = function()
								return player.Parent ~= Players or purchasedOf[player] == nil
							end,
							isConfirmed = function()
								return confirmedOf[player] ~= nil and confirmedOf[player][key] == true
							end,
							onConfirm = function()
								confirmedOf[player] = confirmedOf[player] or {}
								confirmedOf[player][key] = true
							end,
							onRevoke = function()
								warn(
									("[WildRush] Game Pass %s non confirme pour %s : droit retire"):format(
										key,
										player.Name
									)
								)
								if purchasedOf[player] then
									purchasedOf[player][key] = nil
								end
								local owned = ownedKeysOf[player]
								if owned then
									owned[key] = nil
									applyPasses(player)
								end
							end,
						})
						if outcome == "unknown" then
							warn(
								("[WildRush] Game Pass %s : verification impossible pour %s, droit provisoire conserve"):format(
									key,
									player.Name
								)
							)
						end
					end)
					break
				end
			end
		end)
	end
end
local usedSlots = {} -- [index] = true

-- Cadence des remotes peu frequents (Album, Guide) : ~5 appels/s par joueur et par remote, le reste est ignore.
local REMOTE_MAX_PER_SECOND = 5
local remoteWindows = {} -- [player] = { [nom] = { Start, Count } }
local function remoteAllowed(player, name)
	local perPlayer = remoteWindows[player]
	if not perPlayer then
		perPlayer = {}
		remoteWindows[player] = perPlayer
	end
	local w = perPlayer[name]
	local now = os.clock()
	if not w or now - w.Start >= 1 then
		w = { Start = now, Count = 0 }
		perPlayer[name] = w
	end
	w.Count += 1
	return w.Count <= REMOTE_MAX_PER_SECOND
end

local MOVE_MAX_PER_SECOND = 60

local function firstFreeSlot()
	local i = 0
	while usedSlots[i] do
		i += 1
	end
	usedSlots[i] = true
	return i
end

-- OUTILS

local function sendHud(run, data)
	local ratio = Rules.angerRatio(run.Anger, animalOf(run, run.Animal))
	local tame = nil
	local flight = run.Flight
	if flight and flight.HoldTarget and flight.HoldNeeded > 0 then
		tame = math.clamp(flight.HoldT / flight.HoldNeeded, 0, 1)
	end
	UpdateRemote:FireClient(run.Player, "Hud", {
		Distance = math.floor(run.Distance),
		Coins = data and data.Coins or 0,
		Anger = ratio,
		Tame = tame,
		Speed = math.floor(run.Speed),
	})
end

-- Skin equipe pour l'espece (droit verifie contre les possessions du profil) : teinte appliquee au modele.
local function equippedSkin(run, name)
	local data = DataService.data(run.Player)
	if not data then
		return nil
	end
	local skin = Skins.equippedFor(data.EquippedSkins, data.Skins, name)
	return skin and skin.Color and skin or nil
end

-- Monture en modele approuve : garde-fou unique (AssetGauge famille Animal : pivot centre-bas, hauteur AnimalHeight,
-- longueur <= 11,5, aucune collision de monture), rig articule, teinte de variante. nil = repli procedural.
local function buildApprovedMount(name, variant)
	local id = Assets.Animals[name]
	local def = Animals[name]
	local height = Assets.AnimalHeight[name] or (def and def.RideHeight) or 6
	local approved = id and AssetLoader.guard(AssetLoader.clone(id), "Animal", { Id = id, Target = height })
	if not approved then
		return nil
	end
	local box = AssetLoader.bounds(approved) -- hauteur reelle apres gabarit (la longueur max peut l'avoir reduite)
	local realHeight = box and box.sy or height
	approved.Name = name
	pcall(AnimalRig.build, approved, name) -- echec = modele rigide, comme avant
	approved:SetAttribute("AnimalName", name)
	-- audit final E2 : selle sur le DOS (fraction de la hauteur par archetype, SeatPose), plus au sommet de la boite
	approved:SetAttribute("SeatY", SeatPose.seatY(name, realHeight, GameConfig.SeatHeight))
	if variant then
		approved:SetAttribute("VariantId", variant.Id)
		-- variante visible (retour v95 R9) : palette par piece (modeles V5), sinon recoloration generique ou teinte de
		-- repli (AssetLoader.applyVariant) : plus de Highlight « VariantTint » en double (limite Roblox de 31)
		pcall(AssetLoader.applyVariant, approved, name, variant)
	end
	return approved
end

local function getMount(run, name, variant)
	local skin = equippedSkin(run, name)
	local key = (variant and variant.Id or name) .. (skin and ("|" .. skin.Id) or "")
	local model = run.Mounts:get(key)
	if not model then
		-- FBX approuve + rig Motor6D (comme les sauvages, voir Track.addAnimal) ; sinon forme procedurale (repli sans rig)
		model = buildApprovedMount(name, variant)
		if not model then
			local shape = AssetGauge.shapeFor(name, SeatPose.archetypeOf(name), ModelFactory.hasSpecies)
			model = ModelFactory.buildAnimal(shape, Animals[name], variant)
			if model then
				model.Name = name
				model:SetAttribute("AnimalName", name)
				model:SetAttribute("SeatY", Animals[name].RideHeight + GameConfig.SeatHeight)
			end
		end
		if model then
			ModelFactory.addSaddle(model, model:GetAttribute("SeatY") - GameConfig.SeatHeight)
			model:SetAttribute("WRMount", true) -- repere pour le client (RideFX : lissage, balancement, pose du cavalier)
		end
		if model and skin then
			local tint = Instance.new("Highlight")
			tint.Name = "SkinTint"
			tint.FillColor = Color3.fromRGB(skin.Color[1], skin.Color[2], skin.Color[3])
			tint.OutlineColor = tint.FillColor
			tint.FillTransparency = 0.55
			tint.Parent = model
			model:SetAttribute("SkinId", skin.Id)
		end
		if model then
			run.Mounts:put(key, model)
			-- borne LRU (audit D5) : jamais la monture courante ni celle qui va la remplacer
			run.Mounts:trim({ [model] = true, [run.Mount or model] = true })
		end
	end
	return model
end

-- Change de monture : la nouvelle arrive depuis (fromX, fromZ) (position de l'animal lasse) en SwitchTime secondes.
-- Zones de l'ile 1 : annonce une seule fois par partie, quand la distance franchit le seuil de la zone.
local function checkZones(run)
	local found = Zones.reached(Zones.Savanna, run.ZoneMark or 0, run.Distance)
	run.ZoneMark = run.Distance
	for _, zone in ipairs(found) do
		Progress.zoneReached(run.Player, zone.Id) -- (audit v100 : plus d'envoi « TrackZone », aucun gestionnaire client)
	end
end

local function setMount(run, name, animate, fromX, fromZ, variant)
	if run.Mount then
		run.Mount.Parent = nil
	end
	run.Animal = name
	local mount = animalOf(run, name)
	run.BurstT = mount.Capacity and mount.Capacity.Duration or 0
	run.ChargeT = nil -- une charge ne survit pas au changement de monture
	run.Variant = variant
	run.Anger = 0
	run.Tantrum = nil
	run.AngerFx, run.AngerWarned = nil, nil -- l'effet de colere de l'ancienne monture s'arrete avec elle
	run.MountSet = run.MountSet or {}
	run.MountSet[name] = true
	if animate then
		run.Swaps = (run.Swaps or 0) + 1
	end
	run.Mount = getMount(run, name, variant)
	run.Mount.Parent = run.Track.Folder
	run.Switch = animate and { T = 0, FromX = fromX, FromZ = fromZ } or nil
end

local function jumpY(run)
	if run.JumpT then
		return Rules.jumpHeight(run.JumpT, GameConfig.JumpDuration, run.JumpPeak)
	end
	return 0
end

-- Colere pleine : la monture se secoue (cabrage, ruade, tremblement) pendant Rules.TANTRUM_TIME s, puis la jauge repart de
-- zero. Ce n'est NI une defaite NI une ejection : aucune fin de course, aucune offre de seconde chance, aucune penalite.
local function startTantrum(run)
	run.Tantrum = Rules.TANTRUM_TIME
	run.Anger = 0
	run.AngerWarned = nil
	run.Tantrums = (run.Tantrums or 0) + 1
	perkAction(run, "Buck") -- habitat niveau 7 « pieces en faisant des ruades » (herbivores) : la secousse de colere
	-- effet propre a l'espece (refonte B, AngerProfiles) : ruade, projection vers l'avant, sprint, oscillation, repas
	run.AngerFx = AngerProfiles.start(run.Animal, animalOf(run, run.Animal))
	if run.AngerFx.Effect == "throw" then
		run.AngerThrow = run.AngerFx.DistanceMult or 1.3 -- saut force, lance par stepRun (startLeap)
	end
	local pos = nil
	if run.Track then
		local p = run.Track:WorldPosition(run.X, 0, run.Z)
		pos = p
	end
	UpdateRemote:FireClient(
		run.Player,
		"Tantrum",
		{ Duration = Rules.TANTRUM_TIME, Pos = pos, Effect = run.AngerFx.Effect, Animal = run.Animal }
	)
end

-- Affichage : monture (galop, agitation, secousse de colere, transition) et cavalier ; en vol, seul le cavalier est visible.
local function applyVisuals(run)
	local character = run.Player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local flight = run.Flight
	if flight then
		if root and run.Active then
			root.CFrame = CFrame.new(run.Track:WorldPosition(flight.X, flight.Y, flight.Z))
				* CFrame.Angles(-0.25 * math.sin(math.pi * math.min(flight.T / flight.Duration, 1)), 0, 0)
		end
		return
	end
	local animal = animalOf(run, run.Animal)
	local y = jumpY(run)
	local x, z, lift = run.X, run.Z, 0
	if run.Switch then
		local s = Rules.smoothstep(run.Switch.T / GameConfig.SwitchTime)
		x = run.Switch.FromX + (run.X - run.Switch.FromX) * s
		z = run.Switch.FromZ + (run.Z - run.Switch.FromZ) * s
		lift = math.sin(math.pi * s) * 2
	end
	local bob = y == 0 and math.abs(math.sin(run.Distance * 0.22)) * 0.35 or 0
	local pitch = y > 0 and -0.12 or 0
	local ratio = Rules.angerRatio(run.Anger, animal)
	-- Aucun roulis de colere ecrit ici : un tremblement a 45 rad/s ecrit a 60 Hz puis replique a ~20 Hz arrivait
	-- sous-echantillonne (repliement) et secouait la monture image par image. Agitation et secousse sont jouees par le
	-- client (RideAnim, a la frequence d'image) et par les rigs (AnimState « angry » / « buck »).
	local base = run.Track:WorldPosition(x, y + bob + lift, z)
	run.Mount:PivotTo(CFrame.new(base) * CFrame.Angles(pitch, 0, 0))
	local tantrum = run.Tantrum ~= nil
	if run.Mount:GetAttribute("Tantrum") ~= tantrum then
		run.Mount:SetAttribute("Tantrum", tantrum)
	end
	-- etat d'animation (rig Motor6D : AnimalAnimator ; sinon seul le balancement procedural du client s'en sert)
	local state = "run"
	if y > 0 then
		state = "jump"
	elseif run.Switch or run.Tantrum then
		state = "buck" -- changement de monture (la nouvelle monture se cabre) ou secousse de colere pleine
	elseif ratio > 0.7 then
		state = "angry"
	elseif run.Speed < 1 then
		state = "idle"
	end
	AnimalRig.setState(run.Mount, state, run.Speed / GameConfig.MaxSpeed)

	if root and run.Active then
		root.CFrame =
			CFrame.new(run.Track:WorldPosition(run.X, y + bob + animal.RideHeight + GameConfig.SeatHeight, run.Z))
	end
end

-- Fin ou abandon d'un saut : l'ancienne monture qui court encore disparait.
local function clearRunaway(run)
	local runaway = run.Runaway
	if runaway then
		runaway.Model.Parent = nil -- fluidite (C) : fantome garde (run.Ghosts) et repris au prochain saut, jamais detruit
		run.Runaway = nil
	end
end

local function cancelFlight(run)
	run.Flight = nil
	clearRunaway(run)
end

local function getRoot(player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return root, humanoid
end

-- Pose procedurale (R15) : bras droit leve pendant le vol (lasso), remis a la normale ensuite. Sans effet sur R6.
local function setLassoPose(run, raised)
	local character = run.Player.Character
	local arm = character and character:FindFirstChild("RightUpperArm")
	local motor = arm and arm:FindFirstChild("RightShoulder")
	if not motor then
		return
	end
	-- pcall : en Studio la propriete C0 peut etre refusee (« Property is read only ») ; une pose cosmetique ne doit jamais
	-- faire echouer la course (erreur constatee au premier lasso, la course se terminait en erreur).
	if raised then
		local ok, base = pcall(function()
			return run.PoseBase or motor.C0
		end)
		if not ok then
			return
		end
		run.PoseBase = base
		local set = pcall(function()
			motor.C0 = base * CFrame.Angles(0, 0, math.rad(165))
		end)
		if not set then
			run.PoseBase = nil
		end
	elseif run.PoseBase then
		local base = run.PoseBase
		run.PoseBase = nil
		pcall(function()
			motor.C0 = base
		end)
	end
end

local function placeAtStart(run, anchored)
	local root, humanoid = getRoot(run.Player)
	if not root or not humanoid then
		return false
	end
	root.Anchored = true
	root.AssemblyLinearVelocity = Vector3.zero
	humanoid.PlatformStand = false
	humanoid.WalkSpeed = 0
	humanoid.JumpPower = 0
	humanoid.JumpHeight = 0
	humanoid.AutoRotate = false
	local seat = Animals[run.Animal].RideHeight + GameConfig.SeatHeight
	root.CFrame = CFrame.new(run.Track:WorldPosition(0, seat, 0))
	root.Anchored = anchored
	return true
end

-- BOSS : LION ANCESTRAL (machine a etats pure : LionBoss, 3 phases ; ici affichage et effets serveur)

local BOSS_HEIGHT = 9 -- hauteur du boss (studs, DEFAUT a valider)
local BOSS_ZONE_LENGTH = 90

-- Modele du boss (audit final E4) : modele approuve du boss (LionAncestral) sinon celui de son ESPECE (Minotaure, Kirin,
-- Hydre, Gorille...), passe par le garde-fou unique (AssetGauge famille Boss : hauteur config.Height bornee a 14 studs,
-- longueur <= 16, pivot centre-bas). Sans modele : forme procedurale de son archetype, mesuree et ramenee a la meme
-- hauteur (plus de facteur 2,2 : un elephant de 21 studs). Contour colore par boss et par phase.
local function buildBossModel(config)
	local target = AssetGauge.bossTarget(config.Height or BOSS_HEIGHT)
	local id = Assets.Animals[config.Id] or Assets.Animals[config.Species]
	local model = id and AssetLoader.guard(AssetLoader.clone(id), "Boss", { Id = id, Target = target }) or nil
	if model then
		model:SetAttribute("AnimalName", config.Species)
	else
		local species = Animals[config.Species] and config.Species or "Buffalo"
		local shape = AssetGauge.shapeFor(config.Species, SeatPose.archetypeOf(config.Species), ModelFactory.hasSpecies)
		model = ModelFactory.buildAnimal(shape, Animals[species])
		-- forme de repli : gardee meme hors gabarit (aucun autre repli), sans avertissement
		AssetLoader.guard(model, "Boss", { Id = "proc:" .. shape, Target = target, Keep = true, Silent = true })
	end
	local skin = Instance.new("Highlight")
	skin.Name = "BossSkin"
	skin.FillColor = Color3.fromRGB(190, 40, 30)
	skin.OutlineColor = Color3.fromRGB(255, 200, 60)
	skin.FillTransparency = 0.6
	skin.Parent = model
	model.Name = config.Id
	return model
end

local function bossParts(run)
	local config = run.Boss.Config
	if not run.BossFolder then
		local folder = Instance.new("Folder")
		folder.Name = "Boss"
		folder.Parent = run.Track.Folder
		run.BossFolder = folder
		run.BossLanes = {}
		for i = 1, GameConfig.LaneCount do
			local part = Instance.new("Part")
			part.Name = "Lane" .. i
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.CastShadow = false
			part.Material = Enum.Material.Neon
			part.Color = Color3.fromRGB(235, 45, 35)
			part.Size = Vector3.new(GameConfig.LaneWidth - 0.4, 0.3, BOSS_ZONE_LENGTH)
			run.BossLanes[i] = part
		end
	end
	-- un nouveau boss (course suivante) remplace l'ancien modele
	if run.BossModelId ~= config.Id then
		if run.BossModel then
			run.BossModel:Destroy()
		end
		run.BossModel = buildBossModel(config)
		run.BossModelId = config.Id
	end
	return run.BossFolder
end

local function hideBoss(run)
	if run.BossLanes then
		for _, part in ipairs(run.BossLanes) do
			part.Parent = nil
		end
	end
	if run.BossModel then
		run.BossModel.Parent = nil
	end
end

-- Couleur du contour du boss par phase : StageColors de sa configuration (la derniere couleur sert aux phases suivantes).
local function bossStageColor(config, stage)
	local colors = config.StageColors or { { 190, 40, 30 } }
	local c = colors[math.min(math.max(stage, 1), #colors)]
	return Color3.fromRGB(c[1], c[2], c[3])
end

local function updateBossVisuals(run)
	local state = run.Boss
	if not LionBoss.active(state) then
		return
	end
	local folder = bossParts(run)
	local attack = state.Attack
	local lanesShown = attack ~= nil
		and attack.Kind == "charge"
		and (state.State == "telegraph" or state.State == "active")
	local charging = state.State == "active"
	local centerZ = run.Z - BOSS_ZONE_LENGTH * 0.35
	for i, part in ipairs(run.BossLanes) do
		if lanesShown and table.find(attack.Lanes, i) then
			part.Transparency = charging and 0.15 or (0.65 + 0.2 * math.sin(os.clock() * 14))
			part.CFrame = CFrame.new(run.Track:WorldPosition(LionBoss.laneCenter(i, GameConfig), 0.2, centerZ))
			part.Parent = folder
		else
			part.Parent = nil
		end
	end
	local skin = run.BossModel:FindFirstChild("BossSkin")
	if skin then
		skin.FillColor = bossStageColor(state.Config, state.Stage)
		-- Skin de boss equipe (droit verifie cote serveur) : contour a sa couleur.
		local owned = equippedSkin(run, "Lion")
		if owned and owned.Kind == "boss" then
			skin.OutlineColor = Color3.fromRGB(owned.Color[1], owned.Color[2], owned.Color[3])
		end
	end
	if lanesShown then
		local progress = charging and (1 - math.max(state.Timer, 0) / math.max(attack.Active, 0.01)) or 0
		local bz = run.Z - 70 + 70 * progress
		-- audit final E4 : le boss FAIT FACE au cavalier (avant du modele = -Z, le cavalier est en +Z) : plus de charge a reculons
		run.BossModel:PivotTo(
			CFrame.new(run.Track:WorldPosition(LionBoss.laneCenter(attack.Lanes[1], GameConfig), 0, bz))
				* CFrame.Angles(0, AssetGauge.FACE_PLAYER_YAW, 0)
		)
	else
		-- introduction, epreuve, pause : le lion se tient au centre, devant le cavalier, tourne vers lui
		run.BossModel:PivotTo(
			CFrame.new(run.Track:WorldPosition(0, 0, run.Z - 70)) * CFrame.Angles(0, AssetGauge.FACE_PLAYER_YAW, 0)
		)
	end
	run.BossModel.Parent = folder
end

-- Epreuve de monture : fait apparaitre devant le cavalier une monture de la categorie demandee (sauf s'il la monte deja).
local function placeReinforcement(run, need, time)
	if LionBoss.category(Animals[run.Animal]) == need then
		return
	end
	local species = LionBoss.REINFORCEMENT[need]
	if not species or not Animals[species] then
		return
	end
	local lane = (run.Boss.Index + run.Boss.Hp + run.Boss.Wounds) % GameConfig.LaneCount + 1
	local ahead = math.max(40, (run.Speed or 40) * time * 0.4)
	-- hors des segments vivants : on rapproche la monture jusqu'a ce qu'elle trouve un segment
	for _ = 1, 4 do
		if run.Track:PlaceReinforcement(species, LionBoss.laneCenter(lane, GameConfig), run.Z - ahead) then
			return
		end
		ahead = math.max(20, ahead * 0.6)
	end
end

local function bossEvents(run, events)
	local player = run.Player
	for _, e in ipairs(events) do
		if e.type == "Start" then
			UpdateRemote:FireClient(
				player,
				"Boss",
				{ Phase = "Start", Id = e.Id, Name = e.Name, Hearts = e.Hearts, Stages = e.Stages }
			)
		elseif e.type == "StageStart" then
			UpdateRemote:FireClient(player, "Boss", {
				Phase = "Stage",
				Stage = e.Stage,
				Stages = e.Stages,
				Name = e.Name,
				Behaviour = e.Behaviour,
				Hp = e.Hp,
			})
		elseif e.type == "Telegraph" then
			UpdateRemote:FireClient(
				player,
				"Boss",
				{ Phase = "Telegraph", Lanes = e.Lanes, Aim = e.Aim, Stage = e.Stage, Time = e.Time }
			)
		elseif e.type == "Feint" then
			UpdateRemote:FireClient(player, "Boss", { Phase = "Feint", Lanes = e.Lanes })
		elseif e.type == "Charge" then
			UpdateRemote:FireClient(player, "Boss", { Phase = "Charge", Lanes = e.Lanes })
		elseif e.type == "Trial" or e.type == "TrialStep" then
			placeReinforcement(run, e.Need, e.Time)
			UpdateRemote:FireClient(player, "Boss", {
				Phase = "Trial",
				Id = e.Id,
				Need = e.Need,
				NeedLabel = LionBoss.CATEGORY_LABELS[e.Need],
				Step = e.Step,
				Steps = e.Steps,
				Time = e.Time,
			})
		elseif e.type == "TrialResult" then
			UpdateRemote:FireClient(player, "Boss", { Phase = "TrialResult", Ok = e.Ok, Need = e.Need, Got = e.Got })
		elseif e.type == "Damage" then
			UpdateRemote:FireClient(player, "Boss", { Phase = "Damage", Hp = e.Hp, Stage = e.Stage })
		elseif e.type == "Wound" then
			UpdateRemote:FireClient(player, "Boss", { Phase = "Wound", Hearts = e.Hearts, Cause = e.Cause })
		elseif e.type == "CaptureStart" or e.type == "CaptureReset" then
			-- boss a terre : cercle de capture (meme anneau que les animaux, plus long) ; sauter le remet a zero
			UpdateRemote:FireClient(player, "Boss", {
				Phase = e.type == "CaptureStart" and "Capture" or "CaptureReset",
				Time = e.Time,
			})
			if e.type == "CaptureStart" then
				UpdateRemote:FireClient(player, "Message", "Le boss faiblit : reste en selle pour le capturer !")
			end
		elseif e.type == "PhaseBreak" then
			UpdateRemote:FireClient(player, "Boss", { Phase = "PhaseBreak", Stage = e.Stage, Next = e.Next })
		elseif e.type == "Defeated" then
			hideBoss(run)
			local data = DataService.data(player)
			local rewards = nil
			Progress.event(player, { type = "boss", boss = run.Boss.BossId })
			Progress.addBoss(player)
			if data then
				-- Verrou de session non confirme : le boss reste battu mais FirstBonus / rejeu paye sont GELES (en attente,
				-- verses une fois a la reprise du verrou, Progress.onLockRecovered). Les pieces de COURSE (caisses d'argent,
				-- missions de course, pieces d'habitat) restent, elles, creditees : choix « pieces de course = jeu local ».
				local frozen = not DataService.canCredit(player)
				rewards = LionBoss.applyVictory(data, GameConfig, run.Boss.BossId, nil, frozen)
				if rewards.Deferred > 0 then
					Progress.holdBossCoins(player, rewards.Deferred)
					UpdateRemote:FireClient(
						player,
						"Message",
						"Récompense du boss en attente (synchronisation de ta session) : elle sera versée dans un instant."
					)
				end
				DataService.markDirty(player)
				Progress.checkLevels(player) -- niveau 5 : le boss final est vaincu, recompense de niveau versee une fois
				task.spawn(DataService.save, player) -- apres addBoss : le compteur Bosses est dans la sauvegarde immediate
			end
			run.BossWins += 1
			UpdateRemote:FireClient(player, "Boss", {
				Phase = "Defeated",
				Reward = rewards and rewards.Coins or 0,
				Rewards = rewards,
				Coins = data and data.Coins or 0,
			})
			Progress.push(player)
		end
	end
end

-- BATEAU DU ZOO (hub) : un bateau volant par joueur ; le zoo et les zones s'ouvrent ici. Hors course, c'est LA scene : le
-- joueur est fige (ancre) et cache sur le pont, la camera cadre le zoo (HubCamera.frameZoo), la piste et le canon sont
-- retires de la scene (setTrackShown). Depart de course : la piste revient, le joueur est tire du canon (startRun).
-- Retour v87 : le hub etait pile AU-DESSUS de la piste (160 studs) ; le joueur traversait le bateau importe geant et
-- tombait sur la piste, a cote du canon. Desormais : hub 1 500 studs derriere la piste (HubScene.HubOffsetZ), joueur ancre.
local HUB_HEIGHT = HubScene.HubHeight
local HubsFolder = Instance.new("Folder")
HubsFolder.Name = "Hubs"
HubsFolder.Parent = World
local hubs = {} -- [player] = { Origin, Model, Dirty }

local function refreshHub(player, run)
	local hub = hubs[player]
	if not hub then
		hub = { Origin = Vector3.new(run.Track.Origin.X, HUB_HEIGHT, HubScene.HubOffsetZ), Dirty = true }
		hubs[player] = hub
	end
	while hub.Building do
		task.wait() -- BoatFactory.build peut yielder : un seul bateau a la fois par joueur
	end
	-- Boucle tant que le plan a change pendant la construction (B1 : profil charge PENDANT le chargement du modele, sinon
	-- le bateau restait sans enclos). Au plus 4 passes : la derniere reflete l'etat le plus recent.
	local passes = 0
	while hub.Dirty and passes < 4 do
		passes += 1
		hub.Building = true
		hub.Dirty = false
		local layout = Progress.hubLayout(player, hub.Page)
		hub.Page = layout and layout.Page or 1 -- pont affiche (> 24 enclos : Hub.deckPage), ramene dans 1..Pages
		-- enclos : TOUTES les variantes possedees de chaque espece (retours 2 zoo ; avant : la plus rare seulement, v95 R9),
		-- lues dans le profil serveur (aucun champ ni remote en plus) ; VariantId = premier animal (base ou la moins rare).
		local owned = (DataService.data(player) or {}).Variants
		for _, entry in ipairs(layout and layout.Entries or {}) do
			if type(entry) == "table" and type(entry.Species) == "string" then
				local best = Variants.bestOwned(owned, entry.Species)
				entry.VariantIds = Variants.herdOrder(owned, entry.Species)
				entry.VariantId = entry.VariantIds[1] or (best and best.Id) or nil
			end
		end
		local ok, model = pcall(
			BoatFactory.build,
			hub.Origin,
			layout and layout.Tier or 1,
			layout and layout.Entries or {},
			ZooService.get(player) -- decors possedes du zoo (lecture seule) : decors du pont
		)
		hub.Building = false
		if not ok then
			-- audit D3 : jamais d'erreur relancee (Loaded doit partir) ; on garde l'ancien bateau, sinon une coque de secours.
			-- Dirty reste vrai : la prochaine entree au hub retente la construction complete.
			warn("[WildRush] construction du bateau en erreur :", model)
			hub.Dirty = true
			if hub.Model or hubs[player] ~= hub then
				return hub
			end
			local okFallback, fallback = pcall(BoatFactory.buildFallback, hub.Origin, layout and layout.Tier or 1)
			if not okFallback then
				warn("[WildRush] bateau de secours en erreur :", fallback)
				return hub
			end
			model = fallback
			passes = 4 -- fin de boucle apres la pose du bateau de secours
		end
		if hubs[player] ~= hub then
			model:Destroy() -- le joueur est parti pendant la construction
			return hub
		end
		if hub.Model then
			hub.Model:Destroy()
		end
		model.Name = "Boat" .. tostring(player.UserId)
		model.Parent = HubsFolder
		hub.Model = model
	end
	if hub.Model and not hub.Dirty then
		-- decor gagne hors du zoo (achat, pack) depuis la derniere construction : mise a jour incrementale (sans effet sinon)
		pcall(BoatFactory.syncDeckDecor, hub.Model, ZooService.get(player))
	end
	return hub
end

-- decorOnly : seuls les decors gagnes du pont ont pu changer => mise a jour sur place du bateau courant (jamais pendant
-- une construction : le plan est alors relu par une nouvelle passe).
-- decorOnly = "levels" (amelioration, jeton : P3) : niveaux et stades d'enclos mis a jour sur place
-- (BoatFactory.syncPenLevels) ; si une reconstruction est necessaire (apparence du diorama changee...), bateau a refaire.
function markHubDirty(player, decorOnly)
	local hub = hubs[player]
	if not hub then
		return
	end
	if decorOnly == "levels" and hub.Model and not hub.Building and not hub.Dirty then
		local ok, done = pcall(BoatFactory.syncPenLevels, hub.Model, Progress.hubLayout(player, hub.Page))
		if ok and done then
			return
		end
	elseif decorOnly == true and hub.Model and not hub.Building then
		pcall(BoatFactory.syncDeckDecor, hub.Model, ZooService.get(player))
		return
	end
	hub.Dirty = true
end

-- Piste privee (segments, canon, monture de course) dans la scene ou retiree (hub). Les instances sont gardees (Parent nil).
local function setTrackShown(run, shown)
	local folder = run and run.Track and run.Track.Folder
	if folder then
		local want = shown and TracksFolder or nil
		if folder.Parent ~= want then
			folder.Parent = want
		end
	end
end

-- Point ou le joueur est fige au hub : allee centrale du pont (entre les colonnes d'enclos), au-dessus du pont.
local function hubStandPos(hub)
	local deckY = hub.Model and hub.Model:GetAttribute("DeckY") or (hub.Origin.Y + BoatFactory.DeckTop)
	return Vector3.new(hub.Origin.X, deckY + 3, hub.Origin.Z)
end

-- Cadrage envoye au client : centre des parcelles affichees et leur plus grande dimension (ZooDeck.frame, refonte C1).
local function hubFrameInfo(hub)
	-- parcelles AFFICHEES (une coque Blender d'etape peut porter plus de rangees que ZooDeck.rows(PenCount))
	local n = hub.Model and (hub.Model:GetAttribute("PenSlots") or hub.Model:GetAttribute("PenCount")) or 0
	local foot = ZooDeck.frame(n)
	local deckY = hub.Model and hub.Model:GetAttribute("DeckY") or (hub.Origin.Y + BoatFactory.DeckTop)
	return Vector3.new(hub.Origin.X + foot.cx, deckY + (foot.cy or 0), hub.Origin.Z + foot.cz), foot.span
end

local function destroyHub(player)
	local hub = hubs[player]
	if hub then
		if hub.Model then
			hub.Model:Destroy()
		end
		hubs[player] = nil
	end
end

local function enterHub(player)
	local run = runs[player]
	if not run or run.Active or run.Starting then
		return -- course en cours ou en demarrage (JOUER puis ZOO) : transition refusee (audit D8)
	end
	local hub = refreshHub(player, run)
	if run.Active or runs[player] ~= run then
		return -- une course a demarre ou le joueur est parti pendant la construction du bateau
	end
	run.InHub = true
	cancelFlight(run)
	setTrackShown(run, false) -- hors course : ni piste, ni canon, ni ligne droite
	local root, humanoid = getRoot(player)
	if root and humanoid then
		-- fige (ancre) au milieu du pont : aucune chute possible, le client le cache (HubZoo) ; le zoo est la scene
		root.Anchored = true
		root.AssemblyLinearVelocity = Vector3.zero
		humanoid.PlatformStand = false
		humanoid.WalkSpeed = 0
		humanoid.JumpPower = 0
		humanoid.AutoRotate = false
		root.CFrame = CFrame.new(hubStandPos(hub))
	end
	local center, span = hubFrameInfo(hub)
	-- Tutorial : depart automatique de l'entrainement imminent (tutorialLaunch) : le client masque le hub (audit G6)
	UpdateRemote:FireClient(
		player,
		"Hub",
		{ Enabled = true, Center = center, Span = span, Tutorial = Tutorial.active(player) or nil }
	)
	Progress.push(player)
	Tutorial.push(player) -- l'etat du tutoriel est reaffiche (aucune bulle au hub)
end

-- Entree au hub protegee (audit D3) : une erreur est journalisee, l'appelant continue (Loaded, Progress, tutoriel).
local function safeEnterHub(player)
	local run = runs[player]
	if run then
		run.HubEntering = (run.HubEntering or 0) + 1 -- construction du bateau en cours (audit D7)
	end
	local ok, err = pcall(enterHub, player)
	if run then
		run.HubEntering -= 1
	end
	if not ok then
		warn("[WildRush] entree au hub en erreur :", err)
	end
end

HubEnterRemote.OnServerEvent:Connect(function(player, page)
	if GameConfig.Pause.Zoo then
		return
	end
	if not remoteAllowed(player, "HubEnter") then
		return
	end
	local current = runs[player]
	if current and (current.Active or current.Starting or (current.HubEntering or 0) > 0) then
		return -- audit D7 : ni visite comptee pendant une course, ni bateau reconstruit en double pendant sa construction
	end
	-- enclos manquants : pont demande (parcelle « PONT p/n » touchee, > 24 enclos) ; seul un entier borne est lu, le
	-- serveur le ramene dans 1..Pages (Hub.deckPage) et reconstruit le bateau
	if current and current.InHub and type(page) == "number" and page == page and hubs[player] then
		local wanted = math.clamp(math.floor(page), 1, 99)
		if wanted ~= hubs[player].Page then
			hubs[player].Page = wanted
			hubs[player].Dirty = true
		end
	end
	if current and current.InHub then
		-- deja au hub : pas de visite supplementaire ; mais un bateau en retard (plan change depuis) est reconstruit (B1)
		if hubs[player] and hubs[player].Dirty then
			safeEnterHub(player)
		end
		return
	end
	Progress.addVisit(player)
	markHubDirty(player)
	safeEnterHub(player)
end)

-- Caisse de niveau (lot 6) : le client envoie seulement la cle (« Palier@Ile », texte court) ; le serveur valide la cle, le
-- compteur et le contenu (fixe : pieces). Cadence limitee comme les autres remotes peu frequents.
OpenCrateRemote.OnServerEvent:Connect(function(player, key)
	if type(key) ~= "string" or #key > 24 or not remoteAllowed(player, "OpenCrate") then
		return
	end
	CrateResultRemote:FireClient(player, Progress.openCrate(player, key))
end)

-- Album : le serveur prend l'espece et la distance de la course EN COURS (jamais du client).
AlbumRemote.OnServerEvent:Connect(function(player, action, index)
	if not remoteAllowed(player, "Album") then
		return
	end
	local data = DataService.data(player)
	local run = runs[player]
	if not data or type(action) ~= "string" then
		return
	end
	local ok, reason = false, nil
	if action == "Add" or action == "Replace" then
		if not run or not run.Active then
			reason = "pas de course en cours"
		elseif action == "Add" then
			ok, reason = Album.add(data, run.Animal, run.Distance, os.time())
		else
			ok, reason = Album.replace(data, index, run.Animal, run.Distance, os.time())
		end
	elseif action == "Delete" then
		ok, reason = Album.remove(data, index)
	else
		reason = "action inconnue"
	end
	if ok then
		DataService.markDirty(player)
		Progress.push(player)
	elseif reason then
		UpdateRemote:FireClient(player, "Message", "ALBUM : " .. tostring(reason))
	end
end)

ZoneUnlockRemote.OnServerEvent:Connect(function(player, id)
	local run = runs[player]
	if GameConfig.Pause.Zoo or type(id) ~= "string" or not run then
		return
	end
	if Progress.unlockZone(player, id) then
		markHubDirty(player)
		if run.InHub then
			refreshHub(player, run)
		end
	end
end)

-- FIN DE COURSE

-- Reapparition en course (R30) : Revive.BACK m derriere ce qui a tue (run.KillZ), obstacles ET animaux sauvages ecartes
-- dans Revive.CLEAR_RADIUS m, puis Revive.PROTECT_SECONDS s de protection totale (vitesse qui remonte). Rien n'est retire
-- au joueur (ni pieces, ni captures). Une seule par credit.
local REVIVE_OFFER_SECONDS = 10 -- duree de l'offre « Continuer ? » apres une defaite (reference : 7 a 10 s)
-- free : reprise GRATUITE du tutoriel (aucun credit consomme, recul plus grand, vitesse remise a zero pour reprendre calmement).
local TUTORIAL_BACK = 45
-- Diagnostic [Revive] (drapeau Launch DIAGNOSTICS) : chaque etape du revive dans l'Output (offre, clic, decision du serveur,
-- refus avec sa raison, reapparition, fin de protection) pour reproduire « le revive ne marche pas » sans deviner.
local function reviveLog(player, step, detail)
	local okL, LaunchM = pcall(require, WildRush:FindFirstChild("Launch"))
	if okL and LaunchM and LaunchM.on("DIAGNOSTICS") then
		print(string.format("[Revive] %s %s %s", player and player.Name or "?", tostring(step), tostring(detail or "")))
	end
end
-- byCoins : seconde chance achetee en pieces (debit deja fait par Revive.buyWithCoins) : aucun credit Robux consomme.
local function reviveRun(run, data, free, reason, byCoins)
	if run.FreezeStart then
		run.FrozenTotal = (run.FrozenTotal or 0) + (os.clock() - run.FreezeStart) -- offre achetee : le gel est deduit de la duree
		run.FreezeStart = nil
	end
	if not free then
		if not byCoins then
			Revive.consume(data, run.ReviveUsed or 0)
		end
		run.ReviveUsed = (run.ReviveUsed or 0) + 1
	end
	cancelFlight(run)
	setLassoPose(run, false)
	run.Fall = nil
	run.JumpT, run.Switch = nil, nil
	if run.Mount and run.Track and run.Track.Folder then
		run.Mount.Parent = run.Track.Folder -- startLeap/fireCannon l'avaient retiree de la scene
	end
	run.Anger = 0
	run.Tantrum = nil
	if free then
		run.Z += TUTORIAL_BACK -- le joueur court vers -Z : reculer = Z plus grand
		run.Speed = 0
		run.Held = false
	else
		run.Z = Revive.respawnZ(run.Z, run.KillZ)
		run.Speed *= Revive.SPEED_START -- repart lentement, la vitesse remonte pendant la protection
	end
	run.KillZ = nil
	run.Dir, run.Vel = 0, 0
	run.Protect, run.ProtectRamp = Revive.PROTECT_SECONDS, not free
	for _, seg in ipairs(run.Track:LiveSegments()) do
		for _, o in ipairs(seg.Obstacles) do
			run.Track:RestoreObstacle(o)
			-- zone de reapparition degagee : aucun obstacle a moins de CLEAR_RADIUS m du point
			if Revive.inClearZone(o.Z, run.Z) then
				run.Track:HideObstacle(o)
			end
		end
		for _, a in ipairs(seg.Animals) do
			if not a.Taken and not free and Revive.inClearZone(a.Z, run.Z) then
				run.Track:TakeAnimal(a) -- animal sauvage ecarte de la zone de reapparition
			else
				run.Track:ResetWildAnimal(a)
			end
		end
	end
	DataService.markDirty(run.Player)
	reviveLog(
		run.Player,
		"reapparition",
		string.format(
			"cause=%s z=%.0f vitesse=%.0f solde=%s gratuit=%s par_or=%s utilises=%d",
			tostring(reason),
			run.Z,
			run.Speed,
			tostring(data and data.Coins),
			tostring(free == true),
			tostring(byCoins == true),
			run.ReviveUsed or 0
		)
	)
	UpdateRemote:FireClient(run.Player, "Revived", {
		Left = Revive.LIMIT_PER_RUN - (run.ReviveUsed or 0), -- revives encore possibles dans CETTE course (toast)
		Remaining = data and data.Revives or 0,
		Free = free == true,
		Reason = reason,
		ByCoins = byCoins == true,
		Coins = data and data.Coins or 0,
		Protect = Revive.PROTECT_SECONDS, -- compte a rebours 3 2 1 et clignotement cote client
	})
end

-- TUTORIEL : une chute, un choc ou un lasso rate ne terminent jamais la course d'entrainement : on reprend un peu avant
-- (obstacles remis, jamais d'offre payante). Chaque echec renforce l'aide ; apres plusieurs, l'etape peut etre passee.
local function tutorialRetry(run, reason)
	reviveRun(run, DataService.data(run.Player), true, reason)
	run.TutFails = (run.TutFails or 0) + 1
end

-- Etape courante du tutoriel relue (toutes les 0,2 s, ou tout de suite avec force) : evite de recalculer l'etat a 60 Hz.
local function tutorialRefresh(run, force)
	local now = os.clock()
	if force or now - (run.TutClock or -1) >= 0.2 then
		run.TutClock = now
		run.TutStep = Tutorial.step(run.Player)
		run.TutCap = TutorialCourse.cap(run.TutStep, (run.Captures or 0) > 0)
	end
end

-- Animal a lasser (aide du tutoriel) : UN SEUL animal facile, immobile et attrapable devant le cavalier, de l'etape « lasso »
-- jusqu'a la capture ; replace s'il est depasse. Espece de la lecon, variante de base (aucun hasard).
local function tutorialAssist(run)
	local step = run.TutStep
	local wanted = (step == 2 or step == 3) and (run.Captures or 0) == 0
	if not wanted or -run.Z < TutorialCourse.ANIMAL_FROM then
		return
	end
	if not TutorialCourse.needsAnimal(run.TutSpec, run.Z) then
		return
	end
	if run.TutSpec and not run.TutSpec.Taken then
		run.Track:TakeAnimal(run.TutSpec)
	end
	local x, z = TutorialCourse.animalSpot(-run.Z, run.X, run.TutCap)
	local variant = Variants.get(Variants.baseId(run.TutSpecies))
	run.TutSpec = run.Track:PlaceScripted(run.TutSpecies, x, z, { Still = true, Variant = variant, Tutorial = true })
	if run.TutSpec then
		run.TutSeen = (run.TutSeen or 0) + 1
	end
end

-- Pas de tutoriel de la course d'entrainement : etape courante, aide, validation du deplacement lateral.
local function tutorialStep(run, dt)
	tutorialRefresh(run)
	tutorialAssist(run)
	if run.TutStep == 1 and math.abs(run.X) >= TutorialCourse.STEER_MIN then
		-- le decalage vient des commandes de direction (Move) : run.X ne bouge pas autrement
		if Tutorial.event(run.Player, "Steered", { Offset = math.abs(run.X) }) then
			tutorialRefresh(run, true)
		end
	end
end

-- Offre de revive apres une defaite : la course est figee jusqu'a l'achat, au refus ou a la fin du delai. Deux voies :
-- le revive Robux (si le produit est en vente) et la seconde chance en pieces (une par course, comptee dans la limite de 3).
-- Retourne false si aucune des deux n'est disponible (boutique fermee, limite atteinte, pieces insuffisantes et pas de Robux).
local function offerRevive(run, reason)
	local product
	for _, p in ipairs(ShopCatalog.Products) do
		if p.Key == "Revive" then
			product = p
		end
	end
	if (run.ReviveUsed or 0) >= Revive.LIMIT_PER_RUN then
		reviveLog(run.Player, "pas_d_offre", "limite_course cause=" .. tostring(reason))
		-- jamais de silence : la fin de course arrive tout de suite, le joueur sait pourquoi il n'y a pas d'offre
		UpdateRemote:FireClient(run.Player, "Message", "Seconde chance impossible : limite_course")
		return false -- limite de revives atteinte pour cette course : plus d'offre
	end
	local robuxOk = ShopCatalog.onSale(product)
	local data = DataService.data(run.Player)
	local coinCost = Revive.coinCost(run.Zone)
	local coinWhy = Revive.coinRefusal(data, run.ReviveUsed or 0, run.CoinReviveUsed or 0, run.Zone)
	local coinOk = coinWhy == nil
	if not (robuxOk or coinOk) then
		reviveLog(run.Player, "pas_d_offre", "robux_hors_vente or=" .. tostring(coinWhy))
		UpdateRemote:FireClient(run.Player, "Message", "Seconde chance impossible : " .. tostring(coinWhy))
		return false
	end
	cancelFlight(run)
	setLassoPose(run, false)
	run.Fall = nil
	run.Dir = 0
	run.FreezeStart = os.clock() -- debut du gel : ce temps n'est pas du temps de survie
	run.PendingRevive = { Reason = reason, Deadline = os.clock() + REVIVE_OFFER_SECONDS }
	UpdateRemote:FireClient(run.Player, "ReviveOffer", {
		Seconds = REVIVE_OFFER_SECONDS,
		ProductId = robuxOk and product.Id or nil,
		Price = robuxOk and product.PriceHint or nil,
		CoinCost = coinCost, -- prix de la seconde chance en pieces (affiche avant confirmation)
		CoinAvailable = coinOk, -- vrai si la seconde chance en pieces est achetable maintenant (solde, limites)
		CoinReason = coinWhy, -- sinon pourquoi (legende du bouton grise : PAS ASSEZ, 1 PAR COURSE…)
		Left = Revive.LIMIT_PER_RUN - (run.ReviveUsed or 0), -- revives encore possibles dans cette course
		Max = Revive.LIMIT_PER_RUN,
	})
	reviveLog(
		run.Player,
		"offre",
		string.format(
			"cause=%s ile=%s cout=%d solde=%s achetable=%s robux=%s utilises=%d",
			tostring(reason),
			tostring(run.Zone),
			coinCost,
			tostring(data and data.Coins),
			tostring(coinWhy or "oui"),
			tostring(robuxOk),
			run.ReviveUsed or 0
		)
	)
	return true
end

-- Seconde chance en pieces, demandee par le client pendant l'offre. TOUT est decide ici : offre en cours, delai, limites,
-- solde. Le debit et la reapparition se font dans le meme pas (aucune attente entre les deux) : pas de debit sans
-- reapparition, pas de reapparition sans debit. L'offre est consommee d'abord : un second message identique est ignore.
local function buyCoinRevive(run)
	local pending = run.PendingRevive
	reviveLog(run.Player, "clic_pieces", pending and "offre_ouverte" or "sans_offre")
	-- jamais de silence (retour v116) : chaque refus est annonce au joueur et journalise
	if not (run.Active and pending) or os.clock() > pending.Deadline then
		reviveLog(run.Player, "refus", "fenetre_expiree")
		UpdateRemote:FireClient(run.Player, "Message", "Seconde chance impossible : fenetre_expiree")
		return false
	end
	local data = DataService.data(run.Player)
	if not data then
		reviveLog(run.Player, "refus", "profil_absent")
		UpdateRemote:FireClient(run.Player, "Message", "Seconde chance impossible : profil_absent")
		return false
	end
	-- debit puis reapparition ; une erreur de reapparition rembourse le debit (delta inverse), l'offre reste ouverte
	run.PendingRevive = nil -- offre consommee d'abord : un second message identique est ignore
	local usedBefore = run.ReviveUsed
	local ok, cost = Revive.buyAndRevive(data, run.ReviveUsed or 0, run.CoinReviveUsed or 0, run.Zone, function()
		reviveRun(run, data, false, pending.Reason, true)
	end)
	if not ok then
		run.PendingRevive = pending
		run.ReviveUsed = usedBefore -- reviveRun l'a peut-etre deja incremente avant son erreur
		reviveLog(run.Player, "refus", tostring(cost))
		UpdateRemote:FireClient(run.Player, "Message", "Seconde chance impossible : " .. tostring(cost))
		return false
	end
	run.CoinReviveUsed = (run.CoinReviveUsed or 0) + 1
	task.spawn(DataService.save, run.Player)
	return true
end

-- Avant la fin : seconde chance (credit, offre) et tutoriel. Renvoie vrai si la course continue (pas de fin maintenant).
local function endRunIntercepted(run, reason, declined)
	local deadReason = Rules.isDeath(reason) -- 3 causes (Rules.DEATHS) ; colere pleine : jamais (secousse)
	if run.Tutorial and deadReason then
		tutorialRetry(run, reason) -- jamais de fin de course ni d'offre Robux pendant l'entrainement
		return true
	end
	if run.PendingRevive then
		if deadReason and not declined then
			return true -- offre deja affichee
		end
		run.PendingRevive = nil
	end
	local reviveData = DataService.data(run.Player)
	-- la defaite contre le boss ne consomme pas de credit (l'etat « lost » du combat n'est pas remis a zero)
	if deadReason and reason ~= "Boss" and not declined then
		if reviveData and Revive.canUse(reviveData, run.ReviveUsed or 0) then
			reviveRun(run, reviveData)
			return true
		end
		if offerRevive(run, reason) then
			return true
		end
	end
	return false
end

-- Recompenses de fin (pieces bonus d'habitat, missions, record, exploration). Renvoie le bonus de fin.
local function endRunRewards(run, reason, distance)
	local player = run.Player
	local data = DataService.data(player)
	local distinctMounts = 0
	for _ in pairs(run.MountSet or {}) do
		distinctMounts += 1
	end
	-- pieces bonus de chevauchee (habitat) : une fois par espece montee pendant la course, sous le plafond de course
	for name in pairs(run.MountSet or {}) do
		grantPerkCoins(run, PerkRuntime.rideBonus(run.Perks[name]))
	end
	local bonus = 0 -- pieces creditees a la fin (missions en partie) ; l'argent de course = caisses, deja credite en course
	if not run.Tutorial then
		bonus = Progress.onRunEnd(player, {
			Distance = distance,
			DistanceReported = run.DistReported,
			CoinsRun = run.CoinsRun,
			Animal = run.Animal,
			DistinctAnimals = distinctMounts,
			Island = run.ProgIsland, -- ile courante au depart : les compteurs de progression vont a cette ile
			Swaps = run.Swaps or 0,
			Captures = run.Captures or 0,
			NewSpecies = run.NewSpecies or 0,
			Duration = math.max(
				0,
				(run.FreezeStart or os.clock()) - (run.StartedAt or os.clock()) - (run.FrozenTotal or 0)
			),
			Revived = (run.ReviveUsed or 0) > 0, -- seconde chance utilisee (objectif « sans seconde chance »)
			Died = Rules.isDeath(reason),
			Tantrums = run.Tantrums or 0, -- secousses de colere pleine (statistique : ni defaite ni penalite)
			Entitlements = passesOf[player],
		})
	end
	if data and not run.Tutorial then
		data.BestDistance = math.max(data.BestDistance, math.min(distance, Profile.MAX_DISTANCE))
		Progress.addExploration(player, run.ProgIsland, distance) -- v103 : compte seulement au-dela du seuil de l'ile
		DataService.markDirty(player)
	end
	return tonumber(bonus) or 0
end

-- Contenu de l'ecran de fin (detail reel calcule par le serveur).
local function runEndedPayload(run, reason, distance, bonus)
	local data = DataService.data(run.Player)
	local perkCoins = run.Ledger and run.Ledger.Granted or 0
	return {
		Distance = distance,
		Coins = data and data.Coins or 0,
		CoinsRun = run.CoinsRun or 0,
		PerkCoins = perkCoins, -- pieces bonus des habitats gagnees pendant cette course (deja ajoutees au solde)
		Bonus = bonus,
		-- detail reel calcule par le serveur (pieces creditees pendant la course + bonus de fin)
		Breakdown = {
			Zone = run.Zone,
			Mult = Economy.zoneMult(run.Zone),
			Distance = distance,
			-- ligne « Caisses » (D11) : caisses d'argent touchees et pieces encaissees ; plus de ligne distance ni captures
			Crates = run.CratesHit or 0,
			CrateCoins = run.CrateCoins or 0,
			MissionCoins = run.Tutorial and 0 or bonus,
			PerkCoins = perkCoins,
			Total = (run.CrateCoins or 0) + (run.Tutorial and 0 or bonus) + perkCoins,
		},
		Captures = run.Captures or 0,
		Best = data and data.BestDistance or distance,
		Reason = reason,
		Tutorial = run.Tutorial == true,
	}
end

-- Ecran de fin minimal (une etape de la fin a echoue) : toujours lisible par le client, aucune valeur inventee.
local function runEndedFallback(run, reason, distance)
	local data = DataService.data(run.Player)
	return {
		Distance = distance,
		Coins = data and tonumber(data.Coins) or 0,
		CoinsRun = 0,
		PerkCoins = 0,
		Bonus = 0,
		Breakdown = {
			Zone = run.Zone,
			Mult = 1,
			Distance = distance,
			Crates = 0,
			CrateCoins = 0,
			MissionCoins = 0,
			PerkCoins = 0,
			Total = 0,
		},
		Captures = 0,
		Best = data and tonumber(data.BestDistance) or distance,
		Reason = reason,
		Tutorial = run.Tutorial == true,
	}
end

-- declined : l'offre est refusee ou expiree, la course se termine sans nouvelle offre.
-- Robustesse (audit D1) : apres `Active = false`, chaque etape est protegee. Une erreur (recompense, boss, ejection) est
-- signalee par warn mais RunEnded part TOUJOURS (valeurs de repli au besoin) et la sauvegarde est TOUJOURS lancee.
local function endRun(run, reason, declined)
	if not run.Active then
		return
	end
	local okIntercept, intercepted = pcall(endRunIntercepted, run, reason, declined)
	if not okIntercept then
		warn("[WildRush] fin de course : seconde chance en erreur :", intercepted)
		run.PendingRevive = nil
	elseif intercepted then
		return
	end
	if not run.Active then
		return
	end
	run.Active = false
	run.Paused = nil -- fin de course pendant une pause (depart du joueur) : FreezeStart compte deja le gel
	local player = run.Player
	local okStop, stopErr = pcall(function()
		cancelFlight(run)
		setLassoPose(run, false)
		run.Fall = nil
		hideBoss(run)
		run.Dir = 0
	end)
	if not okStop then
		warn("[WildRush] fin de course : arret en erreur :", stopErr)
	end
	local distance = math.floor(tonumber(run.Distance) or 0)
	local okRewards, bonus = pcall(endRunRewards, run, reason, distance)
	if not okRewards then
		warn("[WildRush] fin de course : recompenses en erreur :", bonus)
		bonus = 0
	end

	-- Ejection : le cavalier est projete (sauf deconnexion/respawn). Jamais pour la colere : elle ne termine pas la course.
	if Rules.isDeath(reason) then
		pcall(function()
			local root, humanoid = getRoot(player)
			if root and humanoid then
				humanoid.PlatformStand = true
				root.Anchored = false
				root.AssemblyLinearVelocity = Vector3.new(0, 45, -25)
			end
		end)
	end

	-- caches de modeles (audit D5) : animaux hors scene et montures autres que la courante liberes a chaque fin de course
	pcall(function()
		run.Track:PurgeUnused()
		run.Mounts:purge({ [run.Mount or false] = true })
	end)

	local okPayload, payload = pcall(runEndedPayload, run, reason, distance, bonus)
	if not (okRewards and okPayload) then
		if not okPayload then
			warn("[WildRush] fin de course : ecran de fin en erreur :", payload)
		end
		local okFallback, fallback = pcall(runEndedFallback, run, reason, distance)
		payload = okFallback and fallback
			or { Distance = distance, Coins = 0, Bonus = 0, Captures = 0, Reason = reason, Breakdown = {} }
		payload.Degraded = true -- detail partiel : une etape de la fin a echoue (journal serveur)
	end
	local okFire, fireErr = pcall(function()
		UpdateRemote:FireClient(player, "RunEnded", payload)
	end)
	if not okFire then
		warn("[WildRush] fin de course : envoi de RunEnded impossible :", fireErr)
	end
	task.spawn(DataService.save, player)
end

-- SAUT-LASSO : relacher la monture projette le cavalier (Flight) ; maintenir avec une cible dans le cercle lance la
-- corde, le cavalier est tire vers l'animal et atterrit dessus ; sans cible, il tombe. Le serveur decide de tout :
-- le client ne fait qu'envoyer "maintien oui/non" et dessiner le cercle, la corde et les effets.

local function liveSpecs(run)
	local specs = {}
	for _, seg in ipairs(run.Track:LiveSegments()) do
		for _, spec in ipairs(seg.Animals) do
			if not spec.Taken then
				table.insert(specs, spec)
			end
		end
	end
	return specs
end

-- CAPTURE (refonte B, R21) : l'atterrissage MONTE l'animal (finishCapture) ; la capture (zoo, Dex, missions, toast) n'a lieu
-- qu'apres TameTime secondes passees dessus (Capture.lua, cercle client TameRing). Sauter, mourir ou changer de monture annule.
local function commitCapture(run, taming)
	local name = taming.Species
	local animal = Animals[name]
	local variant = taming.Variant or Variants.List[name][1]
	local player = run.Player
	local data = DataService.data(player)
	local reward = 0
	local isNew = false
	local newSpecies = false
	if data then
		local knownSpecies = table.find(data.Discovered, name) ~= nil
		newSpecies = not knownSpecies
		local knownVariant = table.find(data.Variants, variant.Id) ~= nil
		isNew = not knownVariant
		-- D11 : une capture ne rapporte AUCUNE piece (elle garde XP, collection et progression) ; l'argent vient des caisses
		-- v98 S11 : un animal deja possede (meme variante) ne rapporte rien (ni pieces, ni XP) : seule une nouveaute paie
		reward = isNew and Economy.CAPTURE_COINS or 0
		if not knownSpecies and #data.Discovered < Profile.MAX_LIST then
			table.insert(data.Discovered, name)
			data.XP = math.min((data.XP or 0) + 10, 1e12) -- XP (defaut D4) : 10 points par decouverte d'espece
			run.NewSpecies = (run.NewSpecies or 0) + 1
		end
		if not knownVariant and #data.Variants < Profile.MAX_VARIANTS then
			table.insert(data.Variants, variant.Id)
		end
		DataService.markDirty(player)
		Progress.onCapture(player, name, animal, variant, knownVariant)
		local rides = 0
		for _ in pairs(run.RideSet or {}) do
			rides += 1
		end
		Progress.addCapture(player, rides, name, reward, run.ProgIsland, not isNew)
		markHubDirty(player)
		task.spawn(DataService.save, player)
	end
	run.Captures += 1
	UpdateRemote:FireClient(player, "Captured", {
		Animal = name,
		DisplayName = animal.DisplayName,
		VariantName = variant.Name,
		VariantId = variant.Id, -- enclos cliquables D2a : plus de « NOUVELLE VARIANTE » sur cette variante (client)
		Rarity = variant.Rarity,
		RarityName = GameConfig.Variants.RarityNames[variant.Rarity],
		New = isNew,
		NewSpecies = newSpecies,
		Reward = reward,
		Coins = data and data.Coins or 0,
		Pos = run.Track:WorldPosition(run.X, 2, run.Z),
	})
	if run.Tutorial then
		run.TutReward = (run.TutReward or 0) + reward
		table.insert(run.TutCaptured, animal.DisplayName)
		tutorialRefresh(run, true) -- la capture leve le plafond de fin de course
	end
end

local function cancelTaming(run, reason)
	if run.Taming and Capture.cancel(run.Taming, reason) then
		UpdateRemote:FireClient(run.Player, "TameCancel", { Animal = run.Taming.Species, Reason = reason })
	end
	run.Taming = nil
end

-- Capture en cours : avance le cercle ; complete => commitCapture.
local function stepTaming(run, dt)
	local taming = run.Taming
	if not taming then
		return
	end
	local result = Capture.step(taming, dt, {
		Mounted = run.Flight == nil and run.Fall == nil,
		Serial = run.MountSerial,
	})
	if result == "done" then
		run.Taming = nil
		commitCapture(run, taming)
	elseif result == "cancelled" then
		UpdateRemote:FireClient(run.Player, "TameCancel", { Animal = taming.Species, Reason = taming.Reason })
		run.Taming = nil
	end
end

-- Atterrissage sur un animal sauvage : il devient la monture (rebond, avantages d'atterrissage) et la capture COMMENCE.
local function finishCapture(run, spec)
	local name = spec.Name
	local animal = Animals[name]
	local variant = spec.Variant or Variants.List[name][1]
	local player = run.Player
	run.Track:TakeAnimal(spec)
	run.RideSet = run.RideSet or {}
	run.RideSet[name] = true
	run.X, run.Z = spec.X, spec.Z
	run.Distance = math.max(run.Distance, -run.Z)
	checkZones(run)
	run.JumpPeak = Rules.jumpPeak(animalOf(run, name), GameConfig)
	run.Flight = nil
	setLassoPose(run, false)
	run.LastLand = os.clock()
	setMount(run, name, true, spec.X, spec.Z, variant) -- rebond d'atterrissage (SwitchTime) sur le nouvel animal
	run.MountSerial = (run.MountSerial or 0) + 1
	cancelTaming(run, "switched")
	run.Taming =
		Capture.start({ Species = name, Variant = variant, Serial = run.MountSerial }, Capture.tameTime(animal))
	-- avantages d'habitat a l'atterrissage : charge du Buffle (ChargeOnLand) et pieces des actions « bond / sprint »
	run.ChargeT = PerkRuntime.chargeDuration(run.Perks[name])
	if run.ChargeT then
		UpdateRemote:FireClient(player, "Message", "CHARGE !")
	end
	perkAction(run, "Sprint")
	perkAction(run, "Pounce")
	local data = DataService.data(player)
	UpdateRemote:FireClient(player, "Mounted", {
		Animal = name,
		DisplayName = animal.DisplayName,
		VariantName = variant.Name,
		Rarity = variant.Rarity,
		-- retours v103 : le client ne dessine le cercle que pour une nouveaute (Capture.showRing) ; la minuterie serveur
		-- (TameTime) est la meme dans tous les cas
		New = not (data and table.find(data.Variants, variant.Id) ~= nil),
		NewSpecies = not (data and table.find(data.Discovered, name) ~= nil),
		TameTime = run.Taming.Need,
		Coins = data and data.Coins or 0,
		Pos = run.Track:WorldPosition(spec.X, 2, spec.Z),
	})
end

-- Saut (R6) : l'ancienne monture (copie) s'arrete ; le cavalier part avec sa vitesse d'avant-saut, qui decroit en l'air.
local function startLeap(run, throwMult)
	cancelTaming(run, "released") -- sauter = lacher la monture : la capture en cours est annulee
	local animal = Animals[run.Animal]
	local seat = animal.RideHeight + GameConfig.SeatHeight
	local opts = PerkRuntime.leapOpts(run.Perks[run.Animal]) -- saut plus loin / lasso agrandi selon l'habitat de la monture
	if throwMult then
		-- colere « projection » (Elephant, Girafe) : saut force plus long (borne Flight.DISTANCE_MULT_MAX)
		local o = {}
		for k, v in pairs(opts or {}) do
			o[k] = v
		end
		o.DistanceMult = math.max(o.DistanceMult or 1, throwMult)
		opts = o
	end
	if run.Tutorial then
		-- entrainement indulgent : zone d'accroche et plongeon au maximum autorise (x Flight.RANGE_MULT_MAX)
		opts = { DistanceMult = opts and opts.DistanceMult or 1, RangeMult = Flight.RANGE_MULT_MAX }
	end
	-- tolerance de VISEE par appareil (attribut du joueur pose par l'action Guide « Input ») : portee du plongeon seulement, bornee
	-- (Flight.AIM_MULT_MAX) ; zone d'atterrissage, vitesse, mort et recompenses identiques sur tous les appareils
	local o = {}
	for k, v in pairs(opts or {}) do
		o[k] = v
	end
	o.AimMult = DeviceProfile.aimMult(run.Player:GetAttribute("WRInput"))
	-- saut adaptatif (equilibrage v112, T6) : l'arc s'ajuste a l'animal vise devant (bornes Flight.airBounds, identiques
	-- sur tous les appareils) ; jamais pour une projection de colere (saut force)
	o.Specs = liveSpecs(run)
	o.NoAim = throwMult ~= nil
	opts = o
	run.Flight = Flight.new(
		{ X = run.X, Z = run.Z, Y = seat, Speed = run.Speed, LateralVel = run.Vel, Distance = run.Distance },
		GameConfig,
		opts
	)
	-- projection par la colere (lot B) : la colere ne tue JAMAIS (regles de base) : une retombee sans animal apres une
	-- projection remet le cavalier en selle au lieu de faire perdre
	run.Flight.Thrown = throwMult ~= nil
	run.JumpT = nil
	run.Switch = nil
	clearRunaway(run)
	-- fluidite (C) : un fantome par modele de monture, clone UNE fois puis repris a chaque saut (avant : Clone d'un modele
	-- complet a chaque saut et Destroy a l'atterrissage, en pleine course). Cle faible : suit le cache des montures.
	run.Ghosts = run.Ghosts or setmetatable({}, { __mode = "k" })
	local ghost = run.Ghosts[run.Mount]
	if not ghost then
		ghost = run.Mount:Clone()
		ghost.Name = "Runaway"
		-- le clone copie les attributs : sans cela RideFX:FindMount (client) prendrait le fantome pour la monture du joueur
		ghost:SetAttribute("WRMount", nil)
		-- limite Roblox de 31 Highlight actifs : le fantome (temporaire) ne porte aucune teinte de variante / de skin
		for _, child in ipairs(ghost:GetChildren()) do
			if child.ClassName == "Highlight" then
				child:Destroy()
			end
		end
		run.Ghosts[run.Mount] = ghost
	end
	ghost:PivotTo(run.Mount:GetPivot())
	ghost.Parent = run.Track.Folder
	-- R6 : la monture quittee S'ARRETE (freinage MountStopDecel, animation de repos) : plus de course ni de glissement
	pcall(AnimalRig.setState, ghost, "idle", 0)
	run.Runaway = { Model = ghost, X = run.X, Z = run.Z, Speed = run.Speed, T = 0 }
	run.Mount.Parent = nil
	setLassoPose(run, true)
	UpdateRemote:FireClient(run.Player, "Leap", {
		Speed = math.floor(run.Speed),
		Duration = run.Flight.Duration,
		Radius = run.Flight.Radius, -- zone d'accroche (cercle au sol)
		DiveRange = run.Flight.DiveRange,
		Peak = run.Flight.Peak,
	})
end

-- Saut demande (Espace / glisser vers le haut / R2-A, ou bouton lasso en selle) : TOUJOURS permis en selle, sans
-- condition de cible (retour v87) ; seuls comptent la course active, l'absence de vol/chute et le delai apres atterrissage.
local function tryLeap(run, now)
	-- audit D4 : jamais pendant l'offre de seconde chance (course gelee)
	if
		not run.Active
		or run.PendingRevive
		or run.Paused
		or run.Fall
		or run.Flight
		or now - run.LastLand < GameConfig.Flight.Cooldown
	then
		return false
	end
	startLeap(run)
	return true
end

-- Retombee sans animal DANS LE TUTORIEL (plongeon rate ou saut libre) : pas de defaite. Le cavalier retombe en selle de sa monture, qui
-- revient sous lui (depuis la position du fantome qui courait encore) ; la course continue a la vitesse du saut.
local function remountAfterMiss(run, flight)
	local runaway = run.Runaway
	local fromX, fromZ = run.X, run.Z
	if runaway and math.abs(runaway.Z - run.Z) < 20 then
		fromX, fromZ = runaway.X, runaway.Z
	end
	run.Flight = nil
	clearRunaway(run)
	setLassoPose(run, false)
	run.LastLand = os.clock()
	run.Speed = math.max(0, flight and flight.Speed or run.Speed)
	run.Vel = 0
	if run.Mount and run.Track and run.Track.Folder then
		run.Mount.Parent = run.Track.Folder
	end
	run.Switch = { T = 0, FromX = fromX, FromZ = fromZ }
	UpdateRemote:FireClient(run.Player, "Remount", { Animal = run.Animal })
end

-- Monture de depart : choisie AVANT le depart (remote StartMount, variante possedee), sinon le buffle de depart.
-- Le choix est revalide a chaque course cote serveur : jamais de monture non possedee.
local function chooseStartMount(run, data)
	local variant = Variants.get(data.StartMount)
	if not (variant and table.find(data.Variants, variant.Id) and Animals[variant.Species]) then
		-- R3 : monture non possedee (ou inconnue) refusee : depart sur le buffle, choix invalide efface
		variant = Variants.get(Variants.baseId(AnimalConfig.StartingAnimal))
		data.StartMount = ""
	end
	setMount(run, variant.Species, false, nil, nil, variant)
	run.JumpPeak = Rules.jumpPeak(animalOf(run, run.Animal), GameConfig)
	return variant
end

-- Depart de course : le cavalier est tire du canon du bateau DEJA EN SELLE sur la monture choisie (jamais sans monture).
-- Le tir est un effet de depart (client) ; la course commence immediatement sur la monture, sans vol ni chute.
local function launchFromCannon(run)
	local seat = animalOf(run, run.Animal).RideHeight + GameConfig.SeatHeight
	run.Flight = nil
	run.Fall = nil
	-- R11 : depart LENT : la monture part a basse vitesse pendant le tir du canon puis rejoint la courbe de depart (0,6x)
	run.Speed = Rules.speed(animalOf(run, run.Animal).Speed, 0, GameConfig) * GameConfig.Protect.CannonSpeedFactor
	if run.Tutorial then
		run.Speed *= TutorialCourse.SPEED_FACTOR -- entrainement : allure reduite
	end
	run.LastLand = os.clock()
	run.Protect = GameConfig.Protect.StartSeconds -- depart : aucune collision mortelle pendant 3 s (zone de depart)
	setLassoPose(run, false)
	-- avantage d'habitat « atterrir sur un buffle le fait charger » : le depart du canon pose le cavalier sur la monture
	run.ChargeT = PerkRuntime.chargeDuration(run.Perks[run.Animal])
	if run.ChargeT then
		UpdateRemote:FireClient(run.Player, "Message", "CHARGE !")
	end
	UpdateRemote:FireClient(run.Player, "Cannon", {
		Pos = run.Track:WorldPosition(0, seat, -4),
		Mounted = true,
		Animal = run.Animal,
	})
end

local function stepRunaway(run, dt)
	local runaway = run.Runaway
	if not runaway then
		return
	end
	runaway.T += dt
	runaway.Speed = Rules.approach(runaway.Speed, 0, GameConfig.Flight.MountStopDecel * dt) -- R6 : freine jusqu'a l'arret
	runaway.Z -= runaway.Speed * dt
	local bob = runaway.Speed > 1 and math.abs(math.sin(runaway.T * 9)) * 0.4 * math.min(1, runaway.Speed / 20) or 0
	runaway.Model:PivotTo(CFrame.new(run.Track:WorldPosition(runaway.X, bob, runaway.Z)))
	-- tant que le cavalier est en l'air, la monture reste (il peut retomber en selle si le plongeon rate)
	if runaway.T >= GameConfig.Flight.RunawayTime and not run.Flight then
		clearRunaway(run)
	end
end

-- Avance le vol d'un pas ; retourne la raison de fin de course ou nil.
local function stepFlight(run, dt)
	local flight = run.Flight
	local target = flight.Target
	local ctx = {
		Dir = run.Dir,
		Held = run.Held or flight.Assist == true,
		Specs = liveSpecs(run),
		Animals = Animals,
		TargetY = target and (Animals[target.Name].RideHeight + GameConfig.SeatHeight) or nil,
		RadiusMults = run.TargetRange, -- lasso agrandi pour certaines especes cibles (habitat)
	}
	-- AirMagnet (Buffle) : en l'air, les animaux sauvages de l'espece derivent vers le cavalier (borne : PerkRuntime.MAGNET)
	if flight.Phase == "air" and run.MagnetSpecies then
		for _, spec in ipairs(ctx.Specs) do
			if run.MagnetSpecies[spec.Name] then
				spec.X0 = spec.X0 or spec.X
				local nx = PerkRuntime.magnetX(spec.X, spec.X0, flight.X, spec.Z - flight.Z, dt, GameConfig.FieldHalf)
				spec.X = nx
				if spec.BState then
					spec.BState.x = nx -- le comportement repart de la nouvelle position
				end
			end
		end
	end
	local events = Flight.step(flight, dt, ctx, GameConfig)
	run.X, run.Z = flight.X, flight.Z
	run.Distance = math.max(run.Distance, -run.Z)
	checkZones(run)
	local reason = nil
	for _, e in ipairs(events) do
		if e.type == "Candidate" then
			local animal = e.Spec and Animals[e.Spec.Name]
			UpdateRemote:FireClient(run.Player, "Target", {
				Valid = e.Spec ~= nil,
				Name = animal and animal.DisplayName or nil,
				-- cible choisie par le SERVEUR : le client surligne l'animal le plus proche de ce point (Highlight unique)
				Pos = e.Spec and run.Track:WorldPosition(e.Spec.X, 0, e.Spec.Z) or nil,
			})
		elseif e.type == "Brake" then
			-- freinage d'atterrissage (Flight) : aucun effet client pour l'instant ; garde comme trace (tests/sautattente)
			UpdateRemote:FireClient(run.Player, "Brake", { On = e.On == true })
		elseif e.type == "Rope" then
			local spec = e.Spec
			if run.Tutorial then
				Tutorial.event(run.Player, "RopeThrown", { Species = spec.Name })
				tutorialRefresh(run, true)
			end
			UpdateRemote:FireClient(run.Player, "Rope", {
				Animal = spec.Name,
				TargetPos = run.Track:WorldPosition(spec.X, Animals[spec.Name].RideHeight, spec.Z),
				RopeTime = GameConfig.Flight.RopeTime,
			})
		elseif e.type == "Captured" then
			finishCapture(run, e.Spec)
		elseif e.type == "Missed" then
			reason = "Missed" -- retombee sans animal : defaite (stepRun ; tutoriel : remountAfterMiss)
		end
	end
	return reason
end

-- Commande unique "maintien" : pressee en selle = saut ; maintenue en l'air = lasso. Le client envoie true/false.
TameRemote.OnServerEvent:Connect(function(player, held)
	if type(held) ~= "boolean" then
		return
	end
	local run = runs[player]
	if not run or not run.Active or run.Fall or run.PendingRevive then
		return -- offre de seconde chance : course gelee, aucun geste (audit D4)
	end
	if run.Paused then
		run.Held = held -- pause solo : l'etat du bouton suit, mais aucun saut (course gelee)
		return
	end
	local now = os.clock()
	if now - run.HoldWindow >= 1 then
		run.HoldWindow, run.HoldCount = now, 0
	end
	run.HoldCount += 1
	if run.HoldCount > MOVE_MAX_PER_SECOND then
		return
	end
	local pressed = held and not run.Held
	run.Held = held
	if pressed and not run.Flight then
		tryLeap(run, now) -- en selle : le bouton lasso fait sauter (sans cible) ; en l'air : maintien = plongeon (Flight)
	end
end)

-- COMMANDES

MoveRemote.OnServerEvent:Connect(function(player, direction)
	local run = runs[player]
	if not run or not run.Active or run.PendingRevive then
		return
	end
	if type(direction) ~= "number" or direction ~= direction then
		return
	end
	local now = os.clock()
	if now - run.MoveWindow >= 1 then
		run.MoveWindow, run.MoveCount = now, 0
	end
	run.MoveCount += 1
	if run.MoveCount > MOVE_MAX_PER_SECOND then
		return
	end
	run.Dir = direction > 0.1 and 1 or (direction < -0.1 and -1 or 0)
end)

-- Saut (Espace, glisser vers le haut, R2 / A) : v87, c'est le VRAI saut (vol, plongeon possible en l'air), toujours permis
-- en selle. Cadence : un saut au plus par vol, puis Flight.Cooldown apres l'atterrissage (tryLeap).
JumpRemote.OnServerEvent:Connect(function(player)
	local run = runs[player]
	if not run or not run.Active or run.PendingRevive or run.Paused or run.JumpT or run.Flight then
		return
	end
	if tryLeap(run, os.clock()) then
		perkAction(run, "Hop")
	end
end)

-- BOUCLE DE COURSE

-- MANGER (Lion, habitat >= 3) : au contact d'un animal sauvage eligible (PerkRuntime.eatContact), l'animal est retire comme un
-- animal capture mais SANS collection ni decouverte ; pieces bonus (plafond de course) et colere reculee. Au plus 1 repas par
-- 0,5 s et 40 par course (PerkRuntime.tryEat) ; jamais pendant un vol (lasso), ni contre le boss. Aucun input client.
local function stepEat(run)
	local perk = run.Perks[run.Animal]
	if not PerkRuntime.eatRule(perk) or run.Flight or LionBoss.active(run.Boss) then
		return
	end
	run.Eat = run.Eat or PerkRuntime.newEatState()
	for _, seg in ipairs(run.Track:LiveSegments()) do
		for _, spec in ipairs(seg.Animals) do
			if PerkRuntime.eatContact(perk, run.Animal, spec, run.X, run.Z, GameConfig) then
				if not PerkRuntime.tryEat(run.Eat, run.PerkClock) then
					return
				end
				run.Track:TakeAnimal(spec)
				grantPerkCoins(run, PerkRuntime.actionCoins(perk, "Eat"))
				run.Anger = PerkRuntime.angerAfterEat(run.Anger, perk)
				UpdateRemote:FireClient(run.Player, "Message", "MIAM !")
				return
			end
		end
	end
end

-- Especes RENCONTREES (objectifs « decouvrir », decision D7) : toutes les 0,25 s, un animal vivant a moins de
-- IslandProgress.SEEN_RANGE m du cavalier est marque dans le profil, une fois par espece et par course (Progress.markSeen
-- re-verifie : espece connue, une seule inscription, liste bornee). Jamais pendant le tutoriel ni l'entrainement.
local function stepSeen(run, dt)
	if run.Tutorial then
		return
	end
	run.SeenT = (run.SeenT or 0) + dt
	if run.SeenT < 0.25 then
		return
	end
	run.SeenT = 0
	run.SeenRun = run.SeenRun or {}
	for _, seg in ipairs(run.Track:LiveSegments()) do
		for _, spec in ipairs(seg.Animals) do
			if not spec.Taken and not run.SeenRun[spec.Name] and IslandProgress.inSeenRange(run.X, run.Z, spec) then
				run.SeenRun[spec.Name] = true
				Progress.markSeen(run.Player, spec.Name)
			end
		end
	end
end

-- CAISSE D'ARGENT (D11) : l'animal monte et le joueur touchent la caisse -> elle est consommee (une seule fois), le serveur
-- credite les pieces (base x ile de la caisse x facteur de distance de la course en cours, sous le garde-fou de course) et
-- previent le client (animation : pieces qui jaillissent, compteur flottant). Aucun arret, aucun degat : la course continue.
-- Choix « pieces de course = jeu local » : les caisses d'argent ne sont PAS gelees par le verrou de session (plafond de
-- course, delta de SaveMerge) ; seuls les gains hors course (zoo, missions, boss, caisses de niveau, achats) le sont.
local function crateHit(run, c, animal)
	run.Track:TakeCrate(c) -- consommee tout de suite : un seul encaissement meme si le joueur reste dans le rayon
	run.CratesHit = (run.CratesHit or 0) + 1
	local player = run.Player
	local data = DataService.data(player)
	local zone = c.Zone or run.Zone
	local gain = 0
	if data then
		local entitlements = passesOf[player]
		local mult = Capacity.coinMultiplier(animal) * ((entitlements and entitlements.CoinsMult) or 1)
		local value = Economy.crateValue(run.Distance, zone, mult)
		gain = Economy.crateGain(value, run.CrateCoins or 0, zone)
		if gain > 0 then
			run.CrateCoins = (run.CrateCoins or 0) + gain
			run.CoinsRun = (run.CoinsRun or 0) + gain
			data.Coins = math.min(data.Coins + gain, Profile.MAX_COINS)
			DataService.markDirty(player)
			-- CrateMult (habitat, « Collecteur ») : pieces en plus = (CrateMult - 1) x CrateMultShare x caisse (avant D11 il
			-- multipliait les pieces ramassees, environ 10 % du revenu de course), plafonnees par course avec les autres
			-- pieces bonus d'habitat (PerkRuntime.MAX_COINS_PER_RUN)
			local extra = PerkRuntime.crateExtra(run.Perks[run.Animal], Economy.CONFIG.CrateMultShare)
			if extra > 0 then
				run.CrateFrac = (run.CrateFrac or 0) + extra * gain
				local extraGain = math.floor(run.CrateFrac)
				run.CrateFrac -= extraGain
				grantPerkCoins(run, extraGain)
			end
		end
	end
	if data then
		Progress.event(player, { type = "crate" }) -- missions « ramasser des caisses » (serveur seulement)
	end
	UpdateRemote:FireClient(player, "CrateHit", {
		Pos = run.Track:WorldPosition(c.X, c.Y or 1.6, c.Z),
		Amount = gain,
		Total = run.CrateCoins or 0,
		Coins = data and data.Coins or 0,
	})
end

-- ANIMAUX SAUVAGES (regle A, cause b) : percuter un animal sans le chevaucher tue. Un animal capture, le vol (l'atterrissage
-- decide), la charge de la monture (l'animal est ecarte), le tutoriel et l'instant de l'atterrissage ne tuent pas.
-- Retourne l'animal mortel ou nil.
local function stepAnimalContacts(run, mountDef, hitCfg)
	hitCfg = hitCfg or GameConfig -- frolement pardonne (SafeCollision) : marge laterale bornee, PerkRuntime.hitCfg
	local charging = run.ChargeT ~= nil and run.ChargeT > 0
	local landing = os.clock() - (run.LastLand or -math.huge) < GameConfig.SwitchTime
	for _, seg in ipairs(run.Track:LiveSegments()) do
		for _, spec in ipairs(seg.Animals) do
			if
				not spec.Taken
				and math.abs(spec.Z - run.Z) < 12
				and Rules.animalHit(run.X, run.Z, mountDef, spec, Animals[spec.Name], hitCfg)
			then
				local verdict = Rules.animalContact({
					Taken = spec.Taken,
					Flying = run.Flight ~= nil,
					Charging = charging,
					Tutorial = run.Tutorial,
					Scripted = spec.Tutorial or spec.Still or spec.Reinforcement, -- lecon, monture de renfort (boss)
					Landing = landing,
					-- protection (depart, revive). La colere ne donne AUCUNE protection (v98 S13) : ses ecarts imposes ne
					-- creent jamais de contact (angerContact / AngerProfiles.safeShift)
					Protected = run.Protect ~= nil,
				})
				if verdict == "push" then
					run.Track:TakeAnimal(spec) -- charge : l'animal est ecarte du passage
				elseif verdict == "kill" then
					return spec
				end
			end
		end
	end
	return nil
end

-- Colere (v98 S13) : le cavalier toucherait-il un obstacle ou un animal sauvage a la position laterale x ? Sert a refuser
-- un ecart IMPOSE par la colere (ruade, pique) qui creerait un contact : la colere ne tue jamais, sans rien proteger.
local function angerContact(run, x, animal)
	local y = jumpY(run)
	for _, seg in ipairs(run.Track:LiveSegments()) do
		for _, o in ipairs(seg.Obstacles) do
			if
				not o.Destroyed
				and math.abs(o.Z - run.Z) < 12
				and Rules.obstacleHit(x, run.Z, y, o, GameConfig, animal)
			then
				return true
			end
		end
		for _, spec in ipairs(seg.Animals) do
			if
				not spec.Taken
				and math.abs(spec.Z - run.Z) < 12
				and Rules.animalHit(x, run.Z, animal, spec, Animals[spec.Name], GameConfig)
			then
				return true
			end
		end
	end
	return false
end

-- Fin de la protection d'un revive (Revive.EXIT_SECONDS) : ce qui serait touche dans la fraction de seconde suivante, DANS
-- le couloir du cavalier, est ecarte ; tout le reste de la piste reste en place (aucune immunite prolongee).
local function reviveExitClear(run)
	local animal = animalOf(run, run.Animal)
	local y = jumpY(run)
	local cleared = 0
	for _, seg in ipairs(run.Track:LiveSegments()) do
		for _, o in ipairs(seg.Obstacles) do
			if
				not o.Destroyed
				and Revive.inExitWindow(o.Z, run.Z, run.Speed)
				and Rules.obstacleHit(run.X, o.Z, y, o, GameConfig, animal)
			then
				run.Track:HideObstacle(o)
				cleared += 1
			end
		end
		for _, spec in ipairs(seg.Animals) do
			if
				not spec.Taken
				and Revive.inExitWindow(spec.Z, run.Z, run.Speed)
				and Rules.animalHit(run.X, spec.Z, animal, spec, Animals[spec.Name], GameConfig)
			then
				run.Track:TakeAnimal(spec)
				cleared += 1
			end
		end
	end
	reviveLog(run.Player, "fin_protection", string.format("z=%.0f vitesse=%.0f ecartes=%d", run.Z, run.Speed, cleared))
	return cleared
end

local function stepRun(run, dt)
	local player = run.Player
	local data = DataService.data(player)
	run.PerkClock += dt
	run.RunClock = (run.RunClock or 0) + dt -- horloge de course jouee (pause solo : MinRunBetween)
	local animal = animalOf(run, run.Animal)
	local flying = run.Flight ~= nil
	local flightEnd = nil

	if flying then
		-- vol : position, hauteur et capture decides par Flight ; la colere est suspendue (pas de monture)
		flightEnd = stepFlight(run, dt)
		flying = run.Flight ~= nil -- false si la capture vient de s'achever
		animal = animalOf(run, run.Animal)
	else
		-- vitesse lissee (transition de monture sans a-coup)
		local target = Rules.speed(animal.Speed, run.Distance, GameConfig)
		-- capacite LeapSprint (tigre) : +x % pendant CapacityDuration apres chaque monte
		run.BurstT = math.max(0, (run.BurstT or 0) - dt)
		local burst = Rules.capacityValue(animal, "LeapSprint")
		if run.BurstT > 0 and burst > 0 then
			target *= 1 + burst
		end
		if run.Tutorial then
			-- entrainement : allure reduite, et la monture ralentit puis s'arrete au plafond de l'etape tant qu'elle n'est pas validee
			target *= TutorialCourse.SPEED_FACTOR * TutorialCourse.paceFactor(-run.Z, run.TutCap)
		end
		target *= AngerProfiles.speedMult(run.AngerFx) -- colere : sprint (Autruche) ou ralenti (Lion)
		if run.ProtectRamp then
			target *= Revive.speedFactor(run.Protect) -- apres un revive : la vitesse remonte progressivement
		end
		run.Speed = Rules.approach(run.Speed, target, GameConfig.SpeedAccel * dt)

		-- capacite LateralSpeed (zebre) : vitesse laterale augmentee
		local lateral = Rules.capacityValue(animal, "LateralSpeed")
		local latCfg = GameConfig
		if lateral > 0 then
			latCfg = setmetatable({ LateralSpeed = GameConfig.LateralSpeed * (1 + lateral) }, { __index = GameConfig })
		end
		run.X, run.Vel =
			Rules.stepLateral(run.X, run.Vel, run.Dir, dt, latCfg, Rules.lateralScale(run.Distance, GameConfig))
		-- colere : piques des oiseaux, ruades (ecarts lateraux imposes, toujours dans la plaine) ; un ecart qui ferait
		-- toucher un obstacle ou un animal est refuse (AngerProfiles.safeShift) : jamais mortel, jamais une protection
		local forced = AngerProfiles.wobbleVel(run.AngerFx) * dt
		if forced ~= 0 then
			local nx = math.clamp(run.X + forced, -GameConfig.FieldHalf, GameConfig.FieldHalf)
			run.X = AngerProfiles.safeShift(run.X, nx - run.X, function(x)
				return angerContact(run, x, animal)
			end)
		end
		run.Z -= run.Speed * dt
		run.Distance += run.Speed * dt
		-- pieces d'action (habitat) : changement de couloir, vitesse max de l'espece
		local lane = PerkRuntime.laneOf(run.X, GameConfig)
		if run.LaneMark ~= nil and lane ~= run.LaneMark then
			perkAction(run, "Strafe")
		end
		run.LaneMark = lane
		if PerkRuntime.atTopSpeed(run.Speed, Rules.speed(animal.Speed, math.huge, GameConfig)) then
			perkAction(run, "TopSpeed")
		end
		if run.ChargeT then
			run.ChargeT -= dt
			if run.ChargeT <= 0 then
				run.ChargeT = nil
			end
		end
	end
	stepRunaway(run, dt)
	stepTaming(run, dt)
	if run.Protect then
		run.Protect -= dt
		if run.Protect <= 0 then
			if run.ProtectRamp and not run.Flight then
				reviveExitClear(run) -- revive : aucun contact inevitable a l'instant ou la protection finit
			end
			run.Protect, run.ProtectRamp = nil, nil
		end
	end
	if run.Tutorial then
		tutorialStep(run, dt)
	end

	if run.JumpT then
		run.JumpT += dt
		if run.JumpT >= GameConfig.JumpDuration then
			run.JumpT = nil
		end
	end
	if run.Switch then
		run.Switch.T += dt
		if run.Switch.T >= GameConfig.SwitchTime then
			run.Switch = nil
		end
	end

	-- Colere : jauge visuelle. Pleine => secousse de la monture (Rules.TANTRUM_TIME s), remise a zero, la course CONTINUE.
	run.Tantrum = Rules.stepTantrum(run.Tantrum, dt)
	if not flying and not run.Tantrum and not LionBoss.active(run.Boss) and not run.Tutorial then
		local tantrumNow
		run.Anger, tantrumNow = Rules.stepAnger(run.Anger, dt, animal)
		if not tantrumNow and not run.AngerWarned and AngerProfiles.shouldWarn(run.Anger, animal) then
			run.AngerWarned = true -- avertissement visuel 1,5 s avant la colere (une fois par cycle)
			local p = AngerProfiles.get(run.Animal, animal)
			UpdateRemote:FireClient(player, "AngerWarn", { Effect = p.Effect, Lead = p.Warn, Animal = run.Animal })
		end
		if tantrumNow then
			startTantrum(run)
		end
	end
	local fxEvent
	run.AngerFx, fxEvent = AngerProfiles.step(run.AngerFx, dt)
	if fxEvent == "toss" and not run.Flight and not run.Fall then
		-- colere d'un predateur (Lion, Tigre...) : apres avoir ralenti, il se cabre et desarconne le cavalier (projection
		-- courte, vol Thrown : remis en selle si rien dessous ; la colere ne tue jamais)
		run.AngerThrow = AngerProfiles.get(run.Animal).TossMult or 0.8
	end
	if run.AngerThrow then
		local mult = run.AngerThrow
		run.AngerThrow = nil
		if not run.Flight and not run.Fall then
			startLeap(run, mult) -- colere : le cavalier est projete vers l'avant (il doit retomber sur un animal)
		end
	end

	-- horloge des sauvages : le temps de pause solo en est retire (aucun saut de position a la reprise)
	run.Track:Animate(
		os.clock() - (run.PauseTotal or 0),
		run.X,
		run.Z,
		dt,
		run.Flight and run.Flight.Speed or run.Speed,
		run.Distance
	) -- sauvages : 20-45 % de cette vitesse (x1,4 -> x1 sur les 500 premiers metres)
	run.Track:Update(run.Z)
	stepEat(run)
	stepSeen(run, dt)
	local bossCtx = {
		X = run.X,
		Mount = run.Animal,
		Category = LionBoss.category(Animals[run.Animal]),
		Mounted = run.Flight == nil, -- capture du boss : rester en selle (refonte B)
	}
	local bossEventsNow = LionBoss.step(run.Boss, run.Distance, dt, bossCtx, GameConfig)
	bossEvents(run, bossEventsNow)
	local bossHit = run.Boss.State == "lost"
	updateBossVisuals(run)
	local y = run.Flight and run.Flight.Height or jumpY(run)
	local crashed = false
	-- Autruche niveau 5 (SafeCollision) : a pleine vitesse, marge d'effleurement laterale elargie et bornee pour les chocs
	-- mortels (obstacles, animaux) ; un choc franc tue toujours. Calcule ici, cote serveur, depuis le zoo serveur.
	local hitCfg = flying and GameConfig
		or PerkRuntime.hitCfg(
			GameConfig,
			PerkRuntime.grazeWidth(run.Perks[run.Animal], run.Speed, Rules.speed(animal.Speed, math.huge, GameConfig))
		)

	for _, seg in ipairs(run.Track:LiveSegments()) do
		for _, o in ipairs(seg.Obstacles) do
			if
				not o.Destroyed
				and math.abs(o.Z - run.Z) < 12
				and Rules.obstacleHit(run.X, run.Z, y, o, hitCfg, animal)
			then
				local roll = Variants.roll(run.Runs * 1000 + math.floor(o.X), math.floor(o.Z), 5)
				if run.Protect then
					run.Track:HideObstacle(o) -- protection (depart, revive) : l'obstacle ne tue pas, il s'efface
				elseif run.Flight and run.Flight.Thrown then
					-- la colere ne tue jamais : projection (Elephant, Girafe, predateurs) = vol impose au joueur ; l'obstacle
					-- touche pendant ce vol s'efface au lieu de tuer (les ecarts lateraux, eux, ne creent jamais de contact)
					run.Track:HideObstacle(o)
				elseif not flying and run.ChargeT and run.ChargeT > 0 then
					-- charge du Buffle (habitat) : tout ce qui est sur le passage est pulverise
					run.Track:HideObstacle(o)
					Progress.event(player, { type = "obstacle" })
					perkAction(run, "Smash")
					perkAction(run, "Punch")
				elseif not flying and Rules.resolveObstacle(o, animal, roll) == "break" then
					run.Track:HideObstacle(o)
					Progress.event(player, { type = "obstacle" })
					UpdateRemote:FireClient(player, "Message", "Obstacle détruit !")
					perkAction(run, "Smash")
					perkAction(run, "Punch")
				else
					crashed = true
					run.KillZ = o.Z
				end
			elseif
				not o.Destroyed
				and not flying
				and y > 0
				and o.PerkJumped ~= run.Runs
				and math.abs(o.Z - run.Z) < 12
				and Rules.obstacleHit(run.X, run.Z, 0, o, GameConfig, animal)
			then
				-- obstacle franchi en sautant (au-dessus de sa hauteur) : une seule fois par obstacle et par course
				o.PerkJumped = run.Runs
				perkAction(run, "Jump")
			end
		end
		-- Caisses d'argent (D11) : contact par proximite, jamais bloquant (la course continue), consommees une seule fois.
		for _, c in ipairs(seg.Crates or {}) do
			if
				not c.Taken
				and math.abs(c.Z - run.Z) < GameConfig.CrateRadius + 1
				and Rules.crateTouched(run.X, run.Z, c, GameConfig)
			then
				crateHit(run, c, animal)
			end
		end
	end

	if run.Distance - run.DistReported >= 100 and not run.Tutorial then
		run.DistReported += 100
		Progress.event(player, { type = "distance", amount = 100 })
	end

	local zone = Segments.zoneAt(run.Z, run.Cfg or GameConfig)
	if zone ~= run.Zone then
		run.Zone = zone
		table.insert(run.ZoneLog, { Zone = zone, From = run.Distance }) -- tronçons payes au multiplicateur de leur ile
		if data and not table.find(data.ZoneUnlocked, zone) and #data.ZoneUnlocked < Profile.MAX_LIST then
			table.insert(data.ZoneUnlocked, zone)
			DataService.markDirty(player)
		end
		UpdateRemote:FireClient(player, "Zone", GameConfig.ZoneNames[zone] or zone)
	end

	local killer = nil
	if not crashed and not run.Flight then
		killer = stepAnimalContacts(run, animal, hitCfg)
	end
	if killer then
		run.KillZ = killer.Z
	end
	local reason = Rules.endReason(crashed, killer ~= nil)
	if flightEnd == "Missed" and not reason and not run.Fall then
		-- Regle du jeu (utilisateur) : rater un animal fait PERDRE, c'est l'objectif principal. Le saut reste libre (aucune
		-- cible requise), mais une retombee sans animal = defaite (offre de revive habituelle). remountAfterMiss : tutoriel seulement.
		if run.Tutorial or run.Protect or (run.Flight and run.Flight.Thrown) then
			-- entrainement : on ne perd jamais (remis en selle) ; protection (depart, revive) : invincibilite totale ;
			-- projection par la colere : la colere ne tue jamais
			local thrown = run.Flight ~= nil and run.Flight.Thrown == true and not run.Protect and not run.Tutorial
			remountAfterMiss(run, run.Flight)
			if thrown then
				-- audit v100 : remis en selle a cote d'un obstacle ou d'un animal sauvage, le contact de la frame suivante
				-- tuerait : on decale vers le plus proche couloir libre, sinon on ecarte ce qui toucherait (aucune immunite)
				local hits = function(x)
					return angerContact(run, x, animal)
				end
				local safeX = AngerProfiles.safeLanding(run.X, hits, GameConfig.FieldHalf, 1, 12)
				if safeX then
					run.X = safeX
				else
					for _, seg in ipairs(run.Track:LiveSegments()) do
						for _, o in ipairs(seg.Obstacles) do
							if
								not o.Destroyed
								and math.abs(o.Z - run.Z) < 12
								and Rules.obstacleHit(run.X, run.Z, jumpY(run), o, GameConfig, animal)
							then
								run.Track:HideObstacle(o)
							end
						end
						for _, spec in ipairs(seg.Animals) do
							if
								not spec.Taken
								and math.abs(spec.Z - run.Z) < 12
								and Rules.animalHit(run.X, run.Z, animal, spec, Animals[spec.Name], GameConfig)
							then
								run.Track:TakeAnimal(spec)
							end
						end
					end
				end
			end
		else
			run.KillZ = run.Z
			reason = "Missed"
		end
	end
	if bossHit then
		reason = "Boss"
	end
	if not reason and run.Tutorial and not run.Flight and -run.Z >= TutorialCourse.LENGTH then
		-- ligne d'arrivee de l'entrainement : fin garantie (l'etape « course complete » ne se valide que si tout est fait)
		Tutorial.event(run.Player, "CourseFinished", { Length = -run.Z })
		applyVisuals(run)
		endRun(run, "TutorialDone")
		return
	end
	if reason then
		cancelTaming(run, "death") -- mourir annule la capture en cours
		applyVisuals(run)
		endRun(run, reason)
		return
	end

	applyVisuals(run)

	run.HudT += dt
	if run.HudT >= GameConfig.HudInterval then
		run.HudT = 0
		sendHud(run, data)
	end
end

-- PAUSE SOLO (PauseRules) : la course du joueur est gelee cote serveur. Le temps gele est retire de la duree de course
-- (FreezeStart / FrozenTotal, comme l'offre « Continuer ? ») et de l'horloge des sauvages (PauseTotal). Reprise par un
-- compte a rebours 3-2-1, toujours gele ; aucune protection a la reprise.
local function pauseRun(run)
	local obstacles = {}
	for _, seg in ipairs(run.Track:LiveSegments()) do
		for _, o in ipairs(seg.Obstacles) do
			table.insert(obstacles, o)
		end
	end
	local now = os.clock()
	local ok, reason = PauseRules.canPause({
		Active = run.Active,
		Tutorial = run.Tutorial,
		PendingRevive = run.PendingRevive ~= nil,
		Paused = run.Paused ~= nil,
		Used = run.PauseUsed or 0,
		Flight = run.Flight ~= nil,
		Fall = run.Fall ~= nil,
		JumpT = run.JumpT ~= nil,
		Switch = run.Switch ~= nil,
		SinceLand = now - (run.LastLand or -math.huge),
		Protect = run.Protect ~= nil,
		Tantrum = run.Tantrum ~= nil,
		AngerWarned = run.AngerWarned == true,
		AngerFx = run.AngerFx ~= nil,
		AngerThrow = run.AngerThrow ~= nil,
		Boss = LionBoss.active(run.Boss),
		RunClock = run.RunClock or 0,
		LastResume = run.LastResume or 0,
		Danger = PauseRules.dangerAhead(run.X, run.Z, run.Speed, obstacles),
	})
	if not ok then
		UpdateRemote:FireClient(run.Player, "Pause", { State = "refused", Reason = reason })
		return false
	end
	run.Paused = PauseRules.start(now)
	run.PauseUsed = (run.PauseUsed or 0) + 1
	run.FreezeStart = now -- le temps de pause n'est pas du temps de survie (Duration de fin de course)
	run.Dir, run.Held = 0, false
	pcall(AnimalRig.setState, run.Mount, "idle", 0)
	UpdateRemote:FireClient(run.Player, "Pause", {
		State = "paused",
		Left = PauseRules.MaxPerRun - run.PauseUsed,
		MaxPause = PauseRules.MaxPause,
		TameRatio = run.Taming and Capture.ratio(run.Taming) or nil,
	})
	return true
end

local function stepPause(run)
	local now = os.clock()
	local event = PauseRules.step(run.Paused, now)
	if event == "countdown" then
		UpdateRemote:FireClient(run.Player, "Pause", { State = "countdown", Seconds = PauseRules.Countdown })
	elseif event == "resume" then
		local frozen = now - (run.FreezeStart or now)
		run.FrozenTotal = (run.FrozenTotal or 0) + frozen
		run.PauseTotal = (run.PauseTotal or 0) + frozen
		run.FreezeStart, run.Paused = nil, nil
		run.LastResume = run.RunClock or 0
		UpdateRemote:FireClient(run.Player, "Pause", {
			State = "running",
			TameRatio = run.Taming and Capture.ratio(run.Taming) or nil,
		})
	end
end

PauseRemote.OnServerEvent:Connect(function(player, want)
	if type(want) ~= "boolean" or not remoteAllowed(player, "Pause") then
		return
	end
	local run = runs[player]
	if not run or not run.Active then
		return
	end
	if want then
		pauseRun(run)
	elseif run.Paused and PauseRules.requestResume(run.Paused, os.clock()) then
		UpdateRemote:FireClient(player, "Pause", { State = "countdown", Seconds = PauseRules.Countdown })
	end
end)

RunService.Heartbeat:Connect(function(deltaTime)
	local dt = math.min(deltaTime, GameConfig.MaxStep)
	for _, run in pairs(runs) do
		if run.Active and run.Paused then
			stepPause(run) -- pause solo : course gelee pour ce joueur seulement
		elseif run.Active and run.PendingRevive then
			if os.clock() >= run.PendingRevive.Deadline then
				local reason = run.PendingRevive.Reason
				reviveLog(run.Player, "offre_expiree", reason)
				run.PendingRevive = nil
				endRun(run, reason, true) -- delai ecoule : la defaite est confirmee
			end
		elseif run.Active and not run.Stepping then
			run.Stepping = true -- un chargement d'asset (yield) ne doit pas relancer stepRun sur la meme course
			local ok, err = pcall(stepRun, run, dt)
			run.Stepping = false
			if not ok then
				warn("[WildRush] erreur de course :", err)
				endRun(run, "Error")
			end
		end
	end
end)

-- DEMARRAGE D'UNE COURSE

local function startRun(player, mode)
	local run = runs[player]
	if not run or run.Active then
		return
	end
	local now = os.clock()
	if now - run.LastRun < GameConfig.RunStartCooldown then
		return
	end
	local root = getRoot(player)
	if not root then
		return
	end
	local profile = DataService.get(player)
	if not profile or not profile.Loaded then
		UpdateRemote:FireClient(player, "Message", "Chargement de tes données…")
		return
	end
	run.LastRun = now
	run.Runs += 1
	run.Starting = true -- demarrage en cours : l'entree au hub est refusee jusqu'a Active (audit D8)
	-- Tutoriel : « Tutorial » tant qu'il n'est pas termine, sinon course normale.
	-- Le mode est decide ICI par l'etat serveur : la demande du client ne peut pas forcer l'entrainement.
	local tutorialMode = Tutorial.runMode(player, mode)
	if tutorialMode then
		mode = nil -- ni boss ni autre mode pendant l'entrainement
	end
	run.Tutorial = tutorialMode ~= nil

	-- La mission boss n'est proposee qu'une fois le niveau 5 de la savane rempli (hors boss) ; sinon course normale.
	-- La jungle n'est jouable qu'apres la victoire contre le Lion ancestral (Access).
	local data = profile.Data
	local bossId = nil
	if mode == "Boss" then
		bossId = Progress.nextBoss(data)
	end
	local bossMission = bossId ~= nil
	-- refonte B (R22) : hors mission, un boss NOUVEAU peut surgir a 1 500 m si l'ile est au niveau d'exploration 5
	local roamingBoss, roamingStatus = nil, nil
	if not bossMission and not tutorialMode then
		roamingBoss, roamingStatus = Progress.nextBoss(data)
		if roamingStatus ~= "new" then
			roamingBoss = nil
		end
	end
	local exploreLevel = (Progress.exploreLevels(data))[Progress.activeIsland(data)] or 1
	run.BossMission = bossMission
	run.Cfg = Access.config(GameConfig, data)
	run.Cfg.ExploreLevels = Progress.exploreLevels(data) -- apparition progressive des especes (SpawnProgression)
	run.ProgIsland, run.SeenRun, run.SeenT = Progress.activeIsland(data), {}, 0
	-- avantages d'habitat : relus de l'etat serveur du zoo a CHAQUE depart (une amelioration faite au zoo compte des la course
	-- suivante) ; ils portent sur la frequence des especes, les variantes, la colere, les pouvoirs et les pieces de la course.
	run.Perks = run.Tutorial and {} or ZooService.runPerks(player) -- entrainement : aucun avantage d'habitat
	run.AnimalCfg = {}
	run.Ledger = PerkRuntime.newLedger()
	run.Actions = PerkRuntime.newActionState()
	run.Eat = PerkRuntime.newEatState()
	run.PerkClock, run.CrateFrac, run.ChargeT, run.LaneMark = 0, 0, nil, nil
	run.TargetRange = PerkRuntime.targetRangeMults(run.Perks)
	run.MagnetSpecies = nil
	for id, perk in pairs(run.Perks) do
		if perk.AirMagnet then
			run.MagnetSpecies = run.MagnetSpecies or {}
			run.MagnetSpecies[id] = true
		end
	end
	setTrackShown(run, true) -- la piste et le canon reviennent dans la scene (retires au hub)
	run.Track:SetContext(data.Variants, data.BestDistance, run.Perks, Progress.variantGate(data)) -- v95 : variantes introduites peu a peu
	if run.Tutorial then
		run.Track:Reset(os.time() + player.UserId + run.Runs * 977, nil, run.Cfg, TutorialCourse.newGenerator(run.Cfg))
	else
		-- poids du zoo + animal de la semaine (Retention : espece deja debloquee, x2,5 borne a 3 comme les avantages)
		local weights = Progress.weekWeights(data, ZooService.spawnWeights(player, run.Perks))
		run.Track:Reset(os.time() + player.UserId + run.Runs * 977, weights, run.Cfg)
	end
	run.X, run.Z, run.Vel, run.Dir = 0, 0, 0, 0
	run.Distance, run.CoinsRun, run.Captures, run.DistReported = 0, 0, 0, 0
	run.MountSet, run.Swaps = {}, 0
	run.NewSpecies, run.StartedAt = 0, os.clock()
	run.CrateCoins, run.CratesHit = 0, 0
	run.RideSet = {}
	run.Taming, run.MountSerial = nil, (run.MountSerial or 0) + 1 -- aucune capture en cours au depart (monture possedee)
	run.AngerFx, run.AngerThrow, run.AngerWarned = nil, nil, nil
	run.JumpT = nil
	cancelFlight(run)
	run.Fall = nil
	run.Held = false
	run.ReviveUsed = 0
	run.CoinReviveUsed = 0
	run.PendingRevive = nil
	run.FreezeStart, run.FrozenTotal = nil, 0
	run.Paused, run.PauseUsed, run.PauseTotal, run.RunClock, run.LastResume = nil, 0, 0, 0, 0
	run.LastLand = -math.huge
	run.Zone = Segments.zoneAt(0, run.Cfg)
	run.ZoneLog = { { Zone = run.Zone, From = 0 } }
	run.HudT = 0
	run.Boss = LionBoss.newState(
		os.time() + player.UserId + run.Runs * 31,
		LionBoss.startDistance(GameConfig, bossMission, exploreLevel, roamingBoss ~= nil),
		bossId or roamingBoss
	)
	hideBoss(run)
	chooseStartMount(run, data) -- monture choisie avant le depart
	setTrackShown(run, true) -- chargement d'asset possible ci-dessus : la piste est remise juste avant le depart (audit D8)
	placeAtStart(run, true)
	run.Active = true
	run.Starting = nil
	if run.Tutorial then
		run.TutSpecies = Tutorial.lesson(player, true) -- premier animal NOUVEAU : un seul animal facile a lasser
		run.TutSpec, run.TutSeen, run.TutReward, run.TutCaptured, run.TutFails = nil, 0, 0, {}, 0
		tutorialRefresh(run, true)
	end

	run.InHub = false
	UpdateRemote:FireClient(player, "Hub", { Enabled = false })
	UpdateRemote:FireClient(player, "RunStarted", {
		Animal = run.Animal,
		DisplayName = animalOf(run, run.Animal).DisplayName,
		BossMission = bossMission,
		Coins = data.Coins,
		Best = data.BestDistance,
		Zone = GameConfig.ZoneNames[run.Zone],
		SaveFailed = profile.Failed,
		Tutorial = run.Tutorial,
	})
	if profile.Failed then
		UpdateRemote:FireClient(player, "Message", "Sauvegarde indisponible : cette partie ne sera pas enregistrée.")
	end
	launchFromCannon(run)
	applyVisuals(run)
end

-- Choix de la monture de depart (avant le canon) : le serveur verifie la possession de la variante.
StartMountRemote.OnServerEvent:Connect(function(player, variantId)
	if type(variantId) ~= "string" or #variantId > 48 or not remoteAllowed(player, "StartMount") then
		return
	end
	local data = DataService.data(player)
	local variant = Variants.get(variantId)
	if not data or not variant or not Animals[variant.Species] or not table.find(data.Variants, variant.Id) then
		return
	end
	data.StartMount = variant.Id
	DataService.markDirty(player)
	Progress.push(player)
end)

RunRemote.OnServerEvent:Connect(function(player, mode)
	if (mode ~= nil and type(mode) ~= "string") or not remoteAllowed(player, "Run") then
		return -- cadence limitee comme les autres demandes peu frequentes (depart, refus ou achat en pieces du revive)
	end
	if mode == "ReviveCoins" then
		local run = runs[player]
		if run then
			buyCoinRevive(run)
		end
		return
	end
	if mode == "ReviveBuy" then
		-- clic sur REPRENDRE (Robux) : la fenetre d'achat Roblox s'ouvre cote client ; l'offre est prolongee (une fois)
		-- pour que l'achat ne finisse pas apres l'expiration (sinon : course finie, credit range pour plus tard)
		local run = runs[player]
		local pending = run and run.Active and run.PendingRevive
		reviveLog(player, "clic_robux", pending and "offre_ouverte" or "sans_offre")
		if pending and not pending.Prompted then
			pending.Prompted = true
			pending.Deadline = math.max(pending.Deadline, os.clock() + Revive.PROMPT_SECONDS)
			UpdateRemote:FireClient(player, "ReviveWait", { Seconds = Revive.PROMPT_SECONDS, Buying = true })
		end
		return
	end
	if mode == "DeclineRevive" then
		local run = runs[player]
		if run and run.Active and run.PendingRevive then
			reviveLog(player, "refus_joueur", run.PendingRevive.Reason)
			local reason = run.PendingRevive.Reason
			run.PendingRevive = nil
			endRun(run, reason, true)
		end
		return
	end
	local ok, err = pcall(startRun, player, mode == "Boss" and mode or nil)
	if not ok then
		local run = runs[player]
		if run then
			run.Starting = nil -- jamais de hub bloque apres un depart rate
		end
		warn("[WildRush] depart de course en erreur :", err)
	end
end)

-- Guide : le client ne peut valider AUCUNE etape. Ses seules demandes : « Skip » (PASSER, toujours accepte tant que le
-- tutoriel n'est pas termine) et « Help » (renvoie l'etat). Toute autre valeur est ignoree.
-- Retour v95 R4 : « Flags » (lecture des drapeaux d'interface vus une fois) et « Seen » + nom autorise (Tutorial.UI_FLAGS :
-- tutoriel d'accueil des menus, premiere variante). Rien d'autre : aucune etape, aucune recompense.
GuideRemote.OnServerEvent:Connect(function(player, action, name)
	if type(action) ~= "string" or not remoteAllowed(player, "Guide") then
		return
	end
	if action == "Skip" then
		Tutorial.skip(player)
	elseif action == "Help" then
		Tutorial.push(player)
	elseif action == "Input" then
		-- support d'entree du joueur (« Pc » | « Touch » | « Pad ») : seule la tolerance de visee en depend (bornee)
		player:SetAttribute("WRInput", DeviceProfile.sanitizeInput(name))
	elseif action == "Flags" or action == "Seen" then
		if action == "Seen" then
			Tutorial.markUiFlag(player, name)
		end
		local flags = Tutorial.uiFlags(player)
		if flags then
			UpdateRemote:FireClient(player, "GuideFlags", flags)
		end
	end
end)

-- Evenements du tutoriel traites ici car ils pilotent la course.
Tutorial.setListener(function(player, kind, step, state)
	local run = runs[player]
	if kind == "Coins" then
		Progress.push(player) -- bonus de depart : solde affiche a jour
		return
	end
	if not run or not step then
		return
	end
	if state.Step >= Guide.FINISHED and run.Active and run.Tutorial then
		endRun(run, "TutorialDone") -- arrivee ou PASSER : la course d'entrainement s'arrete proprement (retour au hub cote client)
	end
end)

-- Premiere connexion : le joueur est place directement au depart de la plaine d'entrainement (aucun ecran de hub).
-- Un tutoriel en cours repart de la meme facon (la course est courte). Delai court : le client a recu « Loaded ».
local tutorialLaunching = {} -- [player] = true : une seule boucle de depart par joueur
local function tutorialLaunch(player)
	if not Tutorial.active(player) or tutorialLaunching[player] then
		return
	end
	tutorialLaunching[player] = true
	-- Retour v123 : le joueur restait sur le sol de secours (« WildRushLobby ») quand le personnage n'etait pas encore
	-- charge au bout de 0,6 s : startRun sortait sans rien dire et n'etait jamais relance. On reessaie toutes les 0,5 s
	-- (jusqu'a 30 s) tant que le tutoriel est actif et qu'aucune course n'est lancee ni en cours de demarrage.
	task.spawn(function()
		task.wait(0.6)
		local errors = 0
		for _ = 1, 60 do
			local run = runs[player]
			if not player.Parent or not Tutorial.active(player) then
				break
			end
			if run and (run.Active or run.Starting) then
				break
			end
			if run then
				-- sans effet tant que le personnage, le profil ou la piste ne sont pas prets ; une erreur ne doit jamais
				-- laisser le joueur sur le sol de secours (meme garde que le remote Run : Starting remis a zero)
				local ok, err = pcall(startRun, player, nil)
				if not ok then
					run.Starting = nil
					errors += 1
					warn("[WildRush] depart du tutoriel en erreur (" .. errors .. "/3) :", err)
					if errors >= 3 then
						-- erreur qui se repete : on libere le joueur (PASSER) plutot que de le laisser bloque
						Tutorial.skip(player)
						safeEnterHub(player)
						break
					end
				end
			end
			task.wait(0.5)
		end
		tutorialLaunching[player] = nil
	end)
end

-- FILET DE SECURITE (anti-vide) : un sol de secours avec le point d'apparition par defaut, et un controle periodique.
-- Cause traitee : a la connexion/reapparition, le bateau du hub se construit en differe (chargement d'assets) ; sans sol,
-- le personnage tombait dans le vide, reapparaissait au meme endroit et retombait en boucle.
local LOBBY_POS = Vector3.new(0, 400, 900)
local VOID_Y = -40 -- sous le sol des pistes (Y = 0) : jamais atteint en jeu normal
do
	local old = workspace:FindFirstChild("WildRushLobby")
	if old then
		old:Destroy()
	end
	local lobby = Instance.new("Model")
	lobby.Name = "WildRushLobby"
	local floor = Instance.new("Part")
	floor.Name = "LobbyFloor"
	floor.Size = Vector3.new(120, 4, 120)
	floor.Position = LOBBY_POS - Vector3.new(0, 2, 0)
	floor.Anchored = true
	floor.CanCollide = true
	floor.Material = Enum.Material.Grass
	floor.Color = Color3.fromRGB(127, 138, 62) -- vert olive (direction artistique)
	floor.Parent = lobby
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "WildRushSpawn"
	spawn.Size = Vector3.new(12, 1, 12)
	spawn.Position = LOBBY_POS + Vector3.new(0, 0.5, 0)
	spawn.Anchored = true
	spawn.CanCollide = true
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Transparency = 1
	spawn.Parent = lobby
	lobby.Parent = workspace
end

-- Remet un joueur tombe sous le sol au bateau (ou au sol de secours si le bateau est absent ou si la chute se repete).
local function recoverFromVoid(player, run)
	local root, humanoid = getRoot(player)
	if not root or not humanoid then
		return
	end
	local y = root.Position.Y
	if y == y and y > VOID_Y then
		return -- position valide (y == y exclut NaN)
	end
	local now = os.clock()
	run.VoidHits = run.VoidHits or {}
	table.insert(run.VoidHits, now)
	while #run.VoidHits > 0 and now - run.VoidHits[1] > 12 do
		table.remove(run.VoidHits, 1)
	end
	warn(("[WildRush] %s est tombe dans le vide : recuperation"):format(player.Name))
	if run.Active then
		endRun(run, "Respawn") -- fin propre, pas de course fantome
	end
	root.Anchored = false
	root.AssemblyLinearVelocity = Vector3.zero
	humanoid.PlatformStand = false
	local hub = hubs[player]
	if hub and hub.Model and #run.VoidHits < 2 then
		root.CFrame = CFrame.new(hubStandPos(hub))
	else
		root.CFrame = CFrame.new(LOBBY_POS + Vector3.new(0, 4, 0)) -- sol de secours : plus de chute en boucle
	end
end

task.spawn(function()
	while true do
		task.wait(0.5)
		for player, run in pairs(runs) do
			local ok, err = pcall(recoverFromVoid, player, run)
			if not ok then
				warn("[WildRush] controle anti-vide :", err)
			end
		end
	end
end)

-- JOUEURS

local function newRunState(player, slot, track)
	local run = {
		Player = player,
		Slot = slot,
		Track = track,
		Active = false,
		X = 0,
		Z = 0,
		Vel = 0,
		Dir = 0,
		Speed = 0,
		Distance = 0,
		DistReported = 0,
		Boss = LionBoss.newState(player.UserId, math.huge),
		Cfg = GameConfig,
		BossMission = false,
		Variant = nil,
		BossWins = 0,
		BossFolder = nil,
		BossLanes = nil,
		BossModel = nil,
		Anger = 0,
		Animal = AnimalConfig.StartingAnimal,
		Mounts = ModelCache.new(MOUNT_CACHE_MAX), -- montures construites (cle variante|skin), borne LRU (audit D5)
		Perks = {}, -- avantages d'habitat de la course en cours (relus a chaque startRun)
		AnimalCfg = {},
		Ledger = PerkRuntime.newLedger(),
		Actions = PerkRuntime.newActionState(),
		PerkClock = 0,
		Mount = nil,
		JumpT = nil,
		JumpPeak = GameConfig.JumpHeight,
		Flight = nil,
		Fall = nil,
		PoseBase = nil,
		Runaway = nil,
		Held = false,
		HoldWindow = 0,
		HoldCount = 0,
		LastLand = -math.huge,
		Switch = nil,
		Zone = "Savanna",
		ZoneLog = { { Zone = "Savanna", From = 0 } },
		CrateCoins = 0,
		CratesHit = 0,
		CoinsRun = 0,
		Captures = 0,
		Runs = 0,
		LastRun = -math.huge,
		MoveWindow = 0,
		MoveCount = 0,
		HudT = 0,
	}
	return run
end

-- Piste privee + etat de course. Une erreur apres la creation de la piste la detruit (aucun dossier orphelin).
local function newRun(player, slot)
	local track = Track.new(player, slot, TracksFolder)
	local ok, run = pcall(newRunState, player, slot, track)
	if not ok then
		pcall(track.Destroy, track)
		error(run, 0)
	end
	return run
end

local function onCharacter(player, character)
	local run = runs[player]
	if not run then
		return
	end
	if run.Active then
		endRun(run, "Respawn")
	end
	character:WaitForChild("HumanoidRootPart", 10)
	character:WaitForChild("Humanoid", 10)
	if runs[player] ~= run or character.Parent == nil then
		return
	end
	cancelFlight(run)
	setMount(
		run,
		AnimalConfig.StartingAnimal,
		false,
		nil,
		nil,
		Variants.get(Variants.baseId(AnimalConfig.StartingAnimal))
	)
	run.X, run.Z, run.Distance = 0, 0, 0
	run.ReviveUsed = 0
	run.CoinReviveUsed = 0
	run.ZoneMark = 0
	run.JumpT = nil
	run.Active = false
	if GameConfig.Pause.Zoo then
		setTrackShown(run, true)
		placeAtStart(run, true)
		applyVisuals(run)
	else
		safeEnterHub(player)
	end
	local profile = DataService.get(player)
	if profile and profile.Loaded then
		UpdateRemote:FireClient(player, "Loaded", {
			Coins = profile.Data.Coins,
			Best = profile.Data.BestDistance,
			SaveFailed = profile.Failed,
			Ephemeral = profile.Ephemeral == true,
			ZooPaused = GameConfig.Pause.Zoo,
		})
		Tutorial.push(player)
		tutorialLaunch(player)
	end
end

local NEW_RUN_RETRY_DELAY = 1 -- s avant la seconde tentative de creation de la piste
local NEW_RUN_KICK_MESSAGE = "Ta piste n’a pas pu se charger : reconnecte-toi pour rejouer."
local creating = {} -- [player] = true : onPlayerAdded deja en cours (evenement + boucle GetPlayers = une seule piste)

-- Detruit la piste d'un joueur et libere son slot (depart ou echec de creation).
local function disposeRun(run)
	usedSlots[run.Slot] = nil
	run.Track:Destroy()
	run.Mounts:clear()
end

local function onPlayerAdded(player)
	if runs[player] or creating[player] then
		return
	end
	creating[player] = true
	local function tryCreate()
		local slot = firstFreeSlot()
		local ok, result = pcall(newRun, player, slot)
		if not ok then
			usedSlots[slot] = nil
		end
		return ok, result
	end
	-- Audit D2 : un echec de creation ne laisse jamais le joueur bloque. Seconde tentative apres 1 s, puis expulsion
	-- avec un message clair (le joueur se reconnecte sur une piste neuve) ; jamais d'ecran de chargement fige.
	local okRun, newRunResult = tryCreate()
	if not okRun then
		warn("[WildRush] creation de la piste impossible (1er essai) : " .. tostring(newRunResult))
		task.wait(NEW_RUN_RETRY_DELAY)
		if player.Parent ~= Players or creating[player] ~= true then
			creating[player] = nil
			return -- parti pendant l'attente
		end
		okRun, newRunResult = tryCreate()
	end
	if not okRun then
		creating[player] = nil
		warn("[WildRush] creation de la piste impossible (2e essai) : " .. tostring(newRunResult))
		local okKick, kickErr = pcall(function()
			player:Kick(NEW_RUN_KICK_MESSAGE)
		end)
		if not okKick then
			warn("[WildRush] expulsion impossible : " .. tostring(kickErr))
		end
		return
	end
	local run = newRunResult
	if player.Parent ~= Players then
		-- parti pendant la creation : ni piste vivante ni slot occupe
		disposeRun(run)
		creating[player] = nil
		return
	end
	runs[player] = run
	player.CharacterAdded:Connect(function(character)
		onCharacter(player, character)
	end)
	task.spawn(function()
		refreshPasses(player)
		if player.Parent ~= Players then
			return
		end
		DataService.load(player) -- ne cree rien si le joueur est deja parti
		local profile = DataService.get(player)
		if player.Parent ~= Players then
			return -- PlayerRemoving nettoie profil, zoo et piste
		end
		if profile and runs[player] then
			Progress.attach(player)
			local attached, attachErr
			if profile.LockBusy or profile.Failed then
				-- session active ailleurs ou profil non charge (donc non sauvegardable) : aucun zoo attache, aucune
				-- action zoo/calendrier/encaissement, aucun credit avant la deconnexion
				attached = true
				ZooService.markFailed(player)
			else
				attached, attachErr = pcall(ZooService.attach, player)
			end
			if not attached then
				warn("[WildRush] attache du zoo en erreur : " .. tostring(attachErr))
				ZooService.markFailed(player)
			end
			if player.Parent ~= Players or not runs[player] then
				-- parti pendant l'attache : on ne laisse aucun etat derriere (releases idempotents)
				Progress.release(player)
				ZooService.release(player)
				return
			end
			Progress.finishAttach(player) -- migration des niveaux APRES le zoo evolutif (pas de paiement retroactif)
			markHubDirty(player)
			if runs[player] and runs[player].InHub and not GameConfig.Pause.Zoo then
				safeEnterHub(player)
			end
			UpdateRemote:FireClient(player, "Loaded", {
				Coins = profile.Data.Coins,
				Best = profile.Data.BestDistance,
				SaveFailed = profile.Failed,
				Ephemeral = profile.Ephemeral == true,
				ZooPaused = GameConfig.Pause.Zoo,
			})
			Progress.push(player)
			Tutorial.push(player) -- reprise : l'etape en cours (sauvegardee) est reaffichee
			tutorialLaunch(player)
		end
	end)
	if player.Character then
		task.spawn(onCharacter, player, player.Character)
	end
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in ipairs(Players:GetPlayers()) do
	onPlayerAdded(player)
end

Players.PlayerRemoving:Connect(function(player)
	passesOf[player] = nil
	ownedKeysOf[player] = nil
	purchasedOf[player] = nil
	confirmedOf[player] = nil
	remoteWindows[player] = nil
	creating[player] = nil
	-- Audit D1 : chaque etape est protegee ; une erreur (fin de course, piste) n'empeche jamais l'ecriture finale, la
	-- liberation du verrou, du slot et de la piste.
	local function step(label, fn, ...)
		local ok, err = pcall(fn, ...)
		if not ok then
			warn("[WildRush] depart de " .. player.Name .. " : " .. label .. " en erreur :", err)
		end
	end
	step("passes", Progress.clearOwnedPasses, player)
	local run = runs[player]
	if run then
		step("fin de course", endRun, run, "Left")
		run.Active = false
		step("vol", cancelFlight, run)
		runs[player] = nil
		usedSlots[run.Slot] = nil -- slot rendu meme si la destruction de la piste echoue
		step("piste", disposeRun, run)
	end
	step("zoo (ecriture)", ZooService.flush, player) -- zoo d'abord : un encaissement en cours credite le profil avant son ecriture
	step("profil (ecriture)", DataService.flush, player)
	step("verrou", DataService.releaseLock, player) -- verrou rendu des l'ecriture finale : un autre serveur peut reprendre le joueur
	step("progression", Progress.release, player)
	step("zoo", ZooService.release, player)
	step("bateau", destroyHub, player)
	step("profil", DataService.release, player)
end)

game:BindToClose(function()
	-- profil et zoo en parallele : la limite de fermeture de Roblox (30 s) est partagee
	local pending = 2
	task.spawn(function()
		DataService.flushAll()
		pending -= 1
	end)
	task.spawn(function()
		ZooService.flushAll()
		pending -= 1
	end)
	local deadline = os.clock() + 27
	while pending > 0 and os.clock() < deadline do
		task.wait(0.1)
	end
end)

print("WILD RUSH SERVER READY")

-- Achats developpeur : ProcessReceipt passe par le registre des recus (Purchases). Seuls les produits du catalogue
-- (ShopCatalog) sont accordes ; les produits sont en vente quand ShopCatalog.ForSale est vrai (cote serveur et client).
do
	local Purchases = require(WildRush:WaitForChild("Purchases"))
	local okMarket, MarketplaceService = pcall(function()
		return game:GetService("MarketplaceService")
	end)
	if okMarket and MarketplaceService then
		local receiptDeps = {
			-- verrou de session non confirme : recu mis en attente (NotProcessedYet), rejoue a la reprise du verrou
			canCredit = function(userId)
				local p = Players:GetPlayerByUserId(userId)
				-- audit D9 : un profil en echec (ou jamais ecrit) ne recoit aucun achat en memoire : le recu attend
				-- (NotProcessedYet) et Roblox le rejoue sur un serveur ou le profil se charge
				local profile = p and DataService.get(p)
				return p ~= nil
					and profile ~= nil
					and not profile.Failed
					and not profile.NoSave
					and not DataService.isEphemeral(p)
					and DataService.canCredit(p) -- mode test Studio : aucun achat reel
			end,
			dataOf = function(userId)
				local p = Players:GetPlayerByUserId(userId)
				return p and DataService.data(p) or nil
			end,
			grantZoo = function(userId, key, purchaseId)
				local p = Players:GetPlayerByUserId(userId)
				return p ~= nil and ZooService.grantPurchase(p, key, purchaseId) == true
			end,
			save = function(userId)
				local p = Players:GetPlayerByUserId(userId)
				if not p then
					return false
				end
				-- un autosave en cours refuserait cette ecriture et l'achat serait rejoue plus tard : on attend sa fin
				local profile = DataService.get(p)
				local deadline = os.clock() + 10
				while profile and profile.Saving and os.clock() < deadline do
					task.wait(0.1)
				end
				return DataService.save(p)
			end,
			onGranted = ZooService.onReceiptGranted,
		}
		-- Revive Robux paye : offre en cours et encore valable -> reapparition immediate ; sinon le credit (Revives + 1, deja
		-- ecrit par l'octroi) reste stocke pour plus tard (Revive.settlePaid). Meme regle a l'achat et a la reprise du gel.
		local function settlePaidRevive(buyer)
			local buyerRun, buyerData = runs[buyer], DataService.data(buyer)
			if not buyerData then
				return
			end
			local offerOpen = buyerRun ~= nil and buyerRun.Active == true and buyerRun.PendingRevive ~= nil
			local settle = Revive.settlePaid(buyerData, offerOpen, buyerRun and buyerRun.ReviveUsed or 0)
			reviveLog(buyer, "recu_robux", settle .. " credits=" .. tostring(buyerData.Revives))
			if settle == "revive" then
				local reason = buyerRun.PendingRevive.Reason
				buyerRun.PendingRevive = nil
				reviveRun(buyerRun, buyerData, false, reason) -- achat pendant l'offre : reapparition immediate
			else
				-- offre expiree pendant l'achat : jamais de silence, le credit n'est pas perdu
				UpdateRemote:FireClient(buyer, "Message", "Revive : revive_stocke")
			end
		end
		local function isReviveProduct(productId)
			local product = ShopCatalog.byId(productId)
			return product ~= nil and product.Grant ~= nil and product.Grant.Revive == true
		end
		-- MODE TEST STUDIO (profil temporaire, StudioFallback : n'existe QUE si RunService:IsStudio()) : un achat dans Studio
		-- est un achat de TEST (aucun Robux debite). Avant, le recu restait « NotProcessedYet » (credits refuses aux profils
		-- jamais ecrits) : REPRENDRE ouvrait la fenetre d'achat puis ne faisait rien (retour v116). Le revive de test est
		-- accorde en memoire seulement (jamais sauvegarde), une fois par recu ; les autres produits restent refuses.
		local studioReceipts = {}
		local waitNotices = {}
		local function studioReceipt(receipt, buyer)
			local data = DataService.data(buyer)
			if not (data and isReviveProduct(receipt.ProductId)) then
				reviveLog(buyer, "recu_studio_ignore", tostring(receipt.ProductId))
				return Enum.ProductPurchaseDecision.NotProcessedYet
			end
			if not studioReceipts[receipt.PurchaseId] then
				studioReceipts[receipt.PurchaseId] = true
				data.Revives = math.min((data.Revives or 0) + 1, 1000)
				UpdateRemote:FireClient(buyer, "Message", "Revive : revive_studio")
				settlePaidRevive(buyer)
			end
			return Enum.ProductPurchaseDecision.PurchaseGranted
		end
		-- fenetre d'achat fermee SANS achat pendant l'offre : l'offre prolongee revient a quelques secondes (pas d'attente)
		local okSig, finished = pcall(function()
			return MarketplaceService.PromptProductPurchaseFinished
		end)
		if okSig and finished then
			finished:Connect(function(userId, productId, isPurchased)
				local buyer = Players:GetPlayerByUserId(userId)
				local run = buyer and runs[buyer]
				if not (run and run.Active and run.PendingRevive and isReviveProduct(productId)) then
					return
				end
				reviveLog(buyer, "fenetre_achat_fermee", "achete=" .. tostring(isPurchased))
				if isPurchased ~= true then
					local left =
						math.max(math.min(run.PendingRevive.Deadline - os.clock(), Revive.PROMPT_CANCEL_SECONDS), 0)
					run.PendingRevive.Deadline = os.clock() + left
					UpdateRemote:FireClient(buyer, "ReviveWait", { Seconds = left, Buying = false })
					UpdateRemote:FireClient(buyer, "Message", "Revive : achat_annule")
				end
			end)
		end
		DataService.setOnLockRecovered(function(player)
			local granted, revives = Purchases.replayDeferred(player.UserId, receiptDeps)
			if granted > 0 then
				Progress.push(player) -- achat paye pendant le gel : livre maintenant
			end
			if revives > 0 then
				settlePaidRevive(player) -- revive paye pendant le gel : reapparition si l'offre tient encore
			end
			Progress.onLockRecovered(player)
		end)
		Players.PlayerRemoving:Connect(function(player)
			Purchases.forgetDeferred(player.UserId) -- Roblox rejouera ces recus sur le prochain serveur du joueur
		end)
		MarketplaceService.ProcessReceipt = function(receipt)
			local buyer = type(receipt) == "table" and Players:GetPlayerByUserId(receipt.PlayerId) or nil
			if buyer and DataService.isEphemeral(buyer) then
				return studioReceipt(receipt, buyer)
			end
			local decision = Purchases.process(receipt, receiptDeps)
			local revive = type(receipt) == "table" and isReviveProduct(receipt.ProductId)
			if decision == "PurchaseGranted" then
				if buyer then
					Progress.push(buyer) -- possession affichee dans la boutique des l'achat
					if revive then
						settlePaidRevive(buyer) -- seul un revive fait reapparaitre (un autre achat ne touche pas l'offre)
					end
				end
				return Enum.ProductPurchaseDecision.PurchaseGranted
			end
			if buyer and revive and not waitNotices[receipt.PurchaseId] then
				-- recu mis en attente (verrou de session, profil en echec) : annonce une seule fois, jamais de silence
				waitNotices[receipt.PurchaseId] = true
				reviveLog(buyer, "recu_en_attente", tostring(receipt.PurchaseId))
				UpdateRemote:FireClient(buyer, "Message", "Revive : revive_attente")
			end
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
	end
end
