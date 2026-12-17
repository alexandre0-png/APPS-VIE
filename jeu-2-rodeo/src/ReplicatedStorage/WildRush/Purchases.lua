-- Purchases : traitement des recus d'achat developpeur (ProcessReceipt). Logique pure : les acces au profil
-- et a la sauvegarde sont injectes (deps), ce qui permet de tester sans Roblox.
-- Regles : produit non branche ou inconnu -> "NotProcessedYet" (Roblox reessaie) ; recu deja accorde -> "PurchaseGranted"
-- sans nouvelle recompense ; sinon la recompense est ecrite, le recu enregistre, puis le profil sauvegarde.
-- Si la sauvegarde echoue, l'accord en memoire est annule et l'achat reste en attente (jamais de double recompense).
local ShopCatalog, Profile, Skins
if script and script.Parent then
	ShopCatalog = require(script.Parent:WaitForChild("ShopCatalog"))
	Profile = require(script.Parent:WaitForChild("Profile"))
	Skins = require(script.Parent:WaitForChild("Skins"))
else
	ShopCatalog = require("./ShopCatalog")
	Profile = require("./Profile")
	Skins = require("./Skins")
end

local Purchases = {}

Purchases.MAX_RECEIPTS = 1000

Purchases.GRACE_SECONDS = 3600 -- tolerance : achat commence juste avant la fin de la fenetre « nouveau joueur »
Purchases.SECONDS_PER_DAY = 86400

-- Un produit a achat unique / reserve aux nouveaux joueurs est-il achetable par ce joueur a cet instant ?
-- Renvoie (ok, raison). Sert a l'invite d'achat (interface, serveur) ET a la decision du recu : meme regle partout.
function Purchases.eligible(product, data, now)
	if type(product) ~= "table" or not product.OncePerPlayer then
		return true, nil
	end
	if type(data) ~= "table" then
		return false, "profil_absent"
	end
	if table.find(data.OneTimePacks or {}, product.Key) ~= nil then
		return false, "deja_achete"
	end
	if product.NewPlayerDays then
		local first = data.FirstSeen or 0
		if type(first) ~= "number" or first <= 0 then
			return false, "premiere_connexion_inconnue"
		end
		local t = type(now) == "number" and now or os.time()
		if t > first + product.NewPlayerDays * Purchases.SECONDS_PER_DAY + Purchases.GRACE_SECONDS then
			return false, "fenetre_expiree"
		end
	end
	return true, nil
end

-- receipt = { PurchaseId = string, ProductId = number, PlayerId = number }. processed = ensemble des PurchaseId deja accordes.
-- Renvoie { Decision = "Granted" | "NotProcessedYet", Grant = table|nil, Duplicate = bool, Key = string|nil }.
-- data/now (optionnels) : profil et heure serveur pour les produits a achat unique ; un recu non eligible est
-- LIVRE quand meme (Ineligible = true, pour la journalisation) : l'argent a ete depense, jamais d'achat sans livraison.
-- L'invite d'achat et l'offre affichee sont deja filtrees en amont par Purchases.eligible.
function Purchases.decide(receipt, processed, data, now)
	if type(receipt) ~= "table" or type(receipt.PurchaseId) ~= "string" or receipt.PurchaseId == "" then
		return { Decision = "NotProcessedYet", Grant = nil, Duplicate = false }
	end
	local product = ShopCatalog.byId(receipt.ProductId)
	if product == nil or product.Kind ~= "DeveloperProduct" then
		return { Decision = "NotProcessedYet", Grant = nil, Duplicate = false }
	end
	if processed and processed[receipt.PurchaseId] then
		return { Decision = "Granted", Grant = nil, Duplicate = true }
	end
	if product.OncePerPlayer and data ~= nil then
		local ok = Purchases.eligible(product, data, now)
		if not ok then
			-- Le joueur A PAYE (course entre deux invites, double clic, invite forgee) : on livre quand meme le contenu.
			-- L'eligibilite ne decide que de l'AFFICHAGE de l'offre et de l'invite ; jamais de garder l'argent sans livrer.
			return {
				Decision = "Granted",
				Grant = product.Grant,
				Duplicate = false,
				Key = product.Key,
				Once = true,
				Ineligible = true,
			}
		end
	end
	return {
		Decision = "Granted",
		Grant = product.Grant,
		Duplicate = false,
		Key = product.Key,
		Once = product.OncePerPlayer == true,
	}
end

local function copyList(list)
	local out = {}
	for i, v in ipairs(list) do
		out[i] = v
	end
	return out
end

-- Ecrit la recompense et le recu dans le profil. Renvoie une fonction qui annule exactement cette ecriture.
function Purchases.apply(data, receipt, decision, now)
	local t = type(now) == "number" and now or os.time()
	local before = {
		MuleUntil = data.MuleUntil,
		Coins = data.Coins or 0,
		Receipts = copyList(data.Receipts or {}),
		Revives = data.Revives or 0,
		Skins = copyList(data.Skins or {}),
		ZooNameCredits = data.ZooNameCredits or 0,
	}
	local grant = decision.Grant or {}
	if grant.Coins then
		data.Coins = math.min((data.Coins or 0) + grant.Coins, Profile.MAX_COINS)
	end
	if grant.Revive then
		data.Revives = math.min((data.Revives or 0) + 1, 1000)
	end
	if grant.Skins then
		-- Droit permanent : idempotent (un skin deja possede ne change rien ; le recu est tout de meme consomme).
		data.Skins = data.Skins or {}
		Skins.grant(data.Skins, grant.Skins)
	end
	if grant.ZooNameCredit then
		data.ZooNameCredits = math.min((data.ZooNameCredits or 0) + 1, 1000)
	end
	local muleAdded = 0
	if grant.MuleDays then
		-- Cumul : on prolonge a partir de la fin en cours (ou de maintenant si expiree) ; borne Profile.MAX_TIME.
		local base = math.max(data.MuleUntil or 0, t)
		local days = math.min(math.max(0, math.floor(grant.MuleDays)), ShopCatalog.MAX_MULE_DAYS)
		local newUntil = math.min(base + days * Purchases.SECONDS_PER_DAY, Profile.MAX_TIME)
		muleAdded = newUntil - (data.MuleUntil or 0)
		data.MuleUntil = newUntil
	end
	local packAdded = false
	if decision.Once and decision.Key and not table.find(data.OneTimePacks or {}, decision.Key) then
		data.OneTimePacks = data.OneTimePacks or {}
		table.insert(data.OneTimePacks, decision.Key)
		packAdded = true
	end
	data.Receipts = data.Receipts or {}
	table.insert(data.Receipts, receipt.PurchaseId)
	while #data.Receipts > Purchases.MAX_RECEIPTS do
		table.remove(data.Receipts, 1)
	end
	-- Annulation par DELTA (pas de valeurs absolues) : ce que le joueur a depense ou consomme pendant l'ecriture n'est pas ressuscite.
	local added = {
		Coins = (data.Coins or 0) - before.Coins,
		Revives = (data.Revives or 0) - before.Revives,
		Names = (data.ZooNameCredits or 0) - before.ZooNameCredits,
	}
	local afterMule = data.MuleUntil
	return function()
		-- MuleUntil : seul un achat l'ecrit, donc retour exact a la valeur d'avant (delta si elle a bouge entre-temps).
		if grant.MuleDays then
			if data.MuleUntil == afterMule then
				data.MuleUntil = before.MuleUntil
			else
				data.MuleUntil = math.max((data.MuleUntil or 0) - muleAdded, 0)
			end
		end
		if packAdded then
			local packs = data.OneTimePacks or {}
			for i = #packs, 1, -1 do
				if packs[i] == decision.Key then
					table.remove(packs, i)
					break
				end
			end
			data.OneTimePacks = packs
		end
		data.Skins = before.Skins
		data.Coins = math.max((data.Coins or 0) - added.Coins, 0)
		data.Revives = math.max((data.Revives or 0) - added.Revives, 0)
		data.ZooNameCredits = math.max((data.ZooNameCredits or 0) - added.Names, 0)
		local receipts = data.Receipts or {}
		for i = #receipts, 1, -1 do
			if receipts[i] == receipt.PurchaseId then
				table.remove(receipts, i)
				break
			end
		end
		data.Receipts = receipts
	end
end

-- Traitement complet d'un recu. deps = { dataOf(userId) -> data|nil, save(userId) -> boolean,
-- onGranted(userId, decision)?, canCredit(userId)? -> boolean (faux : credits geles, recu mis en attente) }. onGranted est appele apres la sauvegarde reussie d'un NOUVEL accord (jamais sur un
-- recu rejoue) ; une erreur dedans ne remet pas l'achat en cause (le credit est deja ecrit et sauvegarde).
-- Renvoie "PurchaseGranted" ou "NotProcessedYet" (valeurs a mapper sur Enum.ProductPurchaseDecision cote serveur).
local inFlight = {}
local unsaved = {} -- [PurchaseId] = { Decision, PlayerId } : accorde en memoire, ecriture pas encore confirmee (onGranted en attente)

function Purchases.process(receipt, deps)
	local id = type(receipt) == "table" and receipt.PurchaseId or nil
	if type(id) == "string" then
		if inFlight[id] then
			return "NotProcessedYet" -- meme recu deja en cours de traitement : Roblox reessaiera
		end
		inFlight[id] = true
		local ok, result = pcall(Purchases.processOnce, receipt, deps)
		inFlight[id] = nil
		if not ok then
			error(result, 0)
		end
		return result
	end
	return Purchases.processOnce(receipt, deps)
end

-- Recus mis en attente pendant un gel des credits (verrou de session perdu ou non confirme) : [PurchaseId] = recu.
-- Rien n'est ecrit ni credite ; Roblox rejouera le recu (NotProcessedYet) et le serveur le rejoue lui-meme des que
-- le verrou est repris (Purchases.replayDeferred). Un achat paye n'est donc jamais perdu ni credite deux fois.
local deferred = {}
Purchases.MAX_DEFERRED = 200

function Purchases.processOnce(receipt, deps)
	local data = deps.dataOf(receipt.PlayerId)
	if data == nil then
		return "NotProcessedYet"
	end
	if deps.canCredit and not deps.canCredit(receipt.PlayerId) then
		-- credits geles : aucun octroi, aucune ecriture (meme pour un recu deja en memoire : rien n'est confirme)
		local id = receipt.PurchaseId
		if type(id) == "string" and (deferred[id] or Purchases.deferredCount() < Purchases.MAX_DEFERRED) then
			deferred[id] = { PurchaseId = id, ProductId = receipt.ProductId, PlayerId = receipt.PlayerId }
		end
		return "NotProcessedYet"
	end
	local processed = {}
	for _, id in ipairs(data.Receipts or {}) do
		processed[id] = true
	end
	local now = deps.now and deps.now() or os.time()
	local decision = Purchases.decide(receipt, processed, data, now)
	if decision.Decision ~= "Granted" then
		return "NotProcessedYet"
	end
	if decision.Grant and decision.Grant.Zoo then
		-- achats du zoo : accordes dans le zoo (idempotents par identifiant de recu), ecrits AVANT de confirmer
		if deps.grantZoo == nil then
			return "NotProcessedYet"
		end
		return deps.grantZoo(receipt.PlayerId, decision.Grant.Zoo, receipt.PurchaseId) and "PurchaseGranted"
			or "NotProcessedYet"
	end
	-- Sauvegarde : une erreur est AMBIGUE (l'ecriture a pu aboutir). On ne defait jamais l'octroi : credit et recu restent
	-- en memoire (donc un achat n'est jamais perdu et le meme recu rejoue n'est jamais credite deux fois) ; Roblox rejoue
	-- le recu (NotProcessedYet) et le chemin « deja traite » ci-dessous ecrit AVANT de repondre PurchaseGranted.
	local function saved(userId)
		local ok, res = pcall(deps.save, userId)
		return ok and res == true
	end
	local id = receipt.PurchaseId
	if decision.Duplicate then
		if not saved(receipt.PlayerId) then
			return "NotProcessedYet" -- recu present en memoire mais pas prouve ecrit : on ne confirme pas
		end
		local pending = unsaved[id]
		if pending then
			unsaved[id] = nil
			if deps.onGranted then
				pcall(deps.onGranted, receipt.PlayerId, pending.Decision)
			end
		end
		return "PurchaseGranted"
	end
	Purchases.apply(data, receipt, decision, now) -- l'annulation retournee n'est volontairement pas utilisee ici
	if not saved(receipt.PlayerId) then
		unsaved[id] = { Decision = decision, PlayerId = receipt.PlayerId }
		return "NotProcessedYet"
	end
	if deps.onGranted then
		pcall(deps.onGranted, receipt.PlayerId, decision)
	end
	return "PurchaseGranted"
end

function Purchases.deferredCount(userId)
	local n = 0
	for _, r in pairs(deferred) do
		if userId == nil or r.PlayerId == userId then
			n += 1
		end
	end
	return n
end

-- Rejoue les recus mis en attente pour ce joueur (appele quand le verrou est repris). Renvoie le nombre accordes et,
-- parmi eux, le nombre de revives (produit « seconde chance » : l'appelant applique alors la reapparition si l'offre tient).
-- Un recu accorde ici sera confirme a Roblox au prochain rejeu (chemin « deja traite », sans nouvelle recompense).
function Purchases.replayDeferred(userId, deps)
	local list = {}
	for id, r in pairs(deferred) do
		if r.PlayerId == userId then
			table.insert(list, id)
		end
	end
	table.sort(list)
	local granted, revives = 0, 0
	for _, id in ipairs(list) do
		local r = deferred[id]
		if r then
			deferred[id] = nil
			local ok, res = pcall(Purchases.process, r, deps)
			if ok and res == "PurchaseGranted" then
				granted += 1
				local product = ShopCatalog.byId(r.ProductId)
				if product and product.Grant and product.Grant.Revive then
					revives += 1
				end
			end -- gel revenu : processOnce l'a remis en attente ; echec d'ecriture : Roblox le rejouera
		end
	end
	return granted, revives
end

-- Oublie les recus en attente d'un joueur parti (Roblox les rejouera sur son prochain serveur).
function Purchases.forgetDeferred(userId)
	for id, r in pairs(deferred) do
		if r.PlayerId == userId then
			deferred[id] = nil
		end
	end
	-- accords en memoire jamais confirmes ecrits (audit D12) : oublies aussi, Roblox rejouera le recu ailleurs
	for id, u in pairs(unsaved) do
		if u.PlayerId == userId then
			unsaved[id] = nil
		end
	end
end

-- Accords en memoire dont l'ecriture n'est pas confirmee (userId nil = tous).
function Purchases.unsavedCount(userId)
	local n = 0
	for _, u in pairs(unsaved) do
		if userId == nil or u.PlayerId == userId then
			n += 1
		end
	end
	return n
end

return Purchases
