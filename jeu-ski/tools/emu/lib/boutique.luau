--!nocheck
-- Aides de scénario du domaine « boutique, sauvegarde, temps long » (campagnes boutique, sauvegarde, saison).
-- Aucun achat réel : la Marketplace et le DataStore sont ceux de tools/emu/lib/platform.luau.
--   * B.boot(extra)            options de monde : prix CONFIGURÉS du jeu (Config/Products), invites tenues par le scénario, serveur
--                              « en ligne » (IsStudio = false : pas de repli sur le stockage en mémoire du jeu)
--   * B.invoke(ctx, pl, nom…)  RemoteFunction du jeu, appelée par le client comme le fait l'interface
--   * B.market(ctx) / B.store(ctx)   commandes de la Marketplace et du DataStore factices
--   * B.promptFor / B.buy      attendre l'invite d'achat du joueur, y répondre (accepter, refuser, fermer)
--   * B.profile / B.stored     profil en mémoire du serveur (lecture) / enregistrement brut dans le DataStore
--   * B.fingerprint            empreinte de tout ce qui pourrait donner un avantage de jeu (preuve du zéro pay-to-win)
--   * B.jump / B.jumpTo        saut d'horloge (World:jump), B.unix : heure Unix du monde
local Kit = require("../kit")
local E, I, P = Kit.E, Kit.I, Kit.P
local child = Kit.child

local B = {}

B.Products = require("../../../src/ReplicatedStorage/Config/Products")
B.STORE, B.SCOPE = "SkiPlayerData", "v1"
B.DAY = 86400

-- Catalogue de la Marketplace factice : les ids et prix de Config/Products (GetProductInfo renvoie le prix configuré).
function B.catalog(overrides)
	local cat = {}
	for key, def in B.Products.GamePasses do
		if def.id ~= 0 then
			cat[def.id] = { kind = "gamepass", price = def.robux, name = key, forSale = def.onSale }
		end
	end
	for key, def in B.Products.Bundles do
		if def.id ~= 0 then
			cat[def.id] = { kind = "product", price = def.robux, name = key, forSale = def.onSale }
		end
	end
	for id, v in overrides or {} do
		cat[id] = v
	end
	return cat
end

function B.boot(extra)
	local opts = {
		studio = false,
		placeId = 1234567,
		gameId = 7654321,
		jobId = "11111111-0000-4000-8000-000000000001",
		marketplace = { catalog = B.catalog(), policy = "manual" },
	}
	for k, v in extra or {} do
		opts[k] = v
	end
	return opts
end

function B.market(ctx)
	return E.marketControl(ctx.w)
end

function B.store(ctx)
	return E.dsControl(ctx.w)
end

function B.unix(ctx): number
	return ctx.w.epoch + ctx.w.now
end

-- Saut d'horloge de `seconds` s simulées (minuteries dues exécutées, une image jouée par pas). La sonde de comptage reprend après.
function B.jump(ctx, seconds: number, step: number?)
	ctx.w:jump(seconds, step)
	ctx.perfNext = ctx.w.now
end

function B.jumpTo(ctx, unix: number, step: number?)
	local d = unix - B.unix(ctx)
	if d > 0 then
		B.jump(ctx, d, step)
	end
	return d
end

-- Appelle une RemoteFunction du jeu depuis le client. Retour : ok (l'appel a abouti), résultat.
function B.invoke(ctx, pl, remoteName: string, ...)
	local args = table.pack(...)
	return ctx:onClient(pl, function()
		local Remotes = E.require(pl.peer, child(pl.peer.services.ReplicatedStorage, "Remotes", "Client"))
		return Remotes.get(remoteName):InvokeServer(table.unpack(args, 1, args.n))
	end, 60)
end

-- Profil chargé côté serveur (lecture seule : PlayerData.get renvoie une copie). section : "wallet", "inventory"…
function B.profile(ctx, pl, section: string?)
	local PlayerData = ctx:smod("ServerScriptService", "PlayerData")
	return PlayerData.get(pl.sp, section)
end

function B.loaded(ctx, pl): boolean
	return ctx:smod("ServerScriptService", "PlayerData").isLoaded(pl.sp)
end

-- Enregistrement brut du profil dans le DataStore ({ version, data, lock, savedAt }), sans passer par le jeu.
function B.stored(ctx, userId: number)
	return (B.store(ctx):raw(B.STORE, B.SCOPE, "u_" .. userId))
end

-- Dépose un profil dans le DataStore AVANT l'arrivée du joueur (joueur qui revient avec un historique, ancien profil à migrer).
-- data : sections partielles ; le jeu complète le reste au chargement (Schema.reconcile).
function B.seed(ctx, userId: number, data, version: number?)
	B.store(ctx):put(B.STORE, B.SCOPE, "u_" .. userId, { version = if version == nil then 1 else version, data = data, savedAt = B.unix(ctx) })
end

-- Attend que le profil du joueur soit chargé par le serveur.
function B.waitLoaded(ctx, pl, maxSeconds: number?): boolean
	local PlayerData = ctx:smod("ServerScriptService", "PlayerData")
	return ctx:waitFor(function()
		return PlayerData.isLoaded(pl.sp)
	end, maxSeconds or 30)
end

-- Invite d'achat ouverte pour ce joueur (attend son apparition). nil si aucune.
function B.promptFor(ctx, pl, maxSeconds: number?)
	local mk = B.market(ctx)
	ctx:waitFor(function()
		return mk:open(pl.userId) ~= nil
	end, maxSeconds or 5)
	return mk:open(pl.userId)
end

-- Le client demande l'achat par la vraie remote (comme le bouton de l'écran des produits) ; le scénario répond à l'invite.
-- answer : "accept" | "decline" | "close" | "none" (laisser ouverte). Retour : invite (ou nil si le serveur n'en a pas ouvert).
function B.buy(ctx, pl, kind: string, key: string, answer: string)
	ctx:fire(pl, "PromptPurchase", kind, key)
	local prompt = B.promptFor(ctx, pl, 4)
	if prompt and answer ~= "none" then
		local mk = B.market(ctx)
		ctx:run(0.5) -- le joueur lit l'invite
		if answer == "accept" then
			mk:accept(prompt)
		elseif answer == "decline" then
			mk:decline(prompt)
		else
			mk:close(prompt)
		end
	end
	return prompt
end

local function sortedKeys(t)
	local keys = {}
	for k in t do
		table.insert(keys, tostring(k))
	end
	table.sort(keys)
	return keys
end

-- Empreinte de l'état serveur qui porterait un avantage de jeu : soldes, vitesse et saut du personnage, attributs du personnage
-- et du joueur (hors rendu cosmétique « Boutique… »), multiplicateurs de récompense de chaque activité. Deux empreintes égales
-- avant / après un achat = l'achat n'a donné ni vitesse, ni score, ni récompense. `skip` : champs attendus différents.
function B.fingerprint(ctx, pl, skip)
	skip = skip or {}
	local out = {}
	local wallet = B.profile(ctx, pl, "wallet") or {}
	for _, k in sortedKeys(wallet) do
		out["wallet." .. k] = wallet[k]
	end
	local hum = ctx:humanoid(pl)
	if hum then
		for _, k in { "WalkSpeed", "JumpPower", "JumpHeight", "MaxHealth", "MaxSlopeAngle", "HipHeight" } do
			out["humanoid." .. k] = P(hum)[k]
		end
	end
	local char = ctx:character(pl)
	for label, inst in { character = char, player = pl.sp } do
		for name, v in (inst and rawget(inst, "_attrs")) or {} do
			if string.sub(name, 1, 8) ~= "Boutique" then
				out[label .. "@" .. name] = tostring(v)
			end
		end
	end
	local Boutique = ctx:smod("ServerScriptService", "Boutique")
	for _, activity in { "race", "slalom", "freestyle", "battle", "mission", "descent", "exploration" } do
		for _, currency in { "xp", "coins" } do
			out[("multiplier.%s.%s"):format(activity, currency)] = Boutique.GamePasses.multiplier(pl.sp, currency, activity)
		end
	end
	local Progression = ctx:smod("ServerScriptService", "Progression")
	local okS, summary = pcall(Progression.summary, pl.sp)
	if okS and type(summary) == "table" then
		out["progression.level"] = summary.level
		out["progression.rank"] = tostring(summary.rank and (summary.rank.id or summary.rank) or nil)
	end
	for k in skip do
		out[k] = nil
	end
	return out
end

-- Différences entre deux empreintes : "" si identiques.
function B.diff(a, b): string
	local seen, parts = {}, {}
	for k, v in a do
		seen[k] = true
		if b[k] ~= v then
			table.insert(parts, ("%s : %s → %s"):format(k, tostring(v), tostring(b[k])))
		end
	end
	for k, v in b do
		if not seen[k] then
			table.insert(parts, ("%s : nil → %s"):format(k, tostring(v)))
		end
	end
	table.sort(parts)
	return table.concat(parts, " ; ")
end

function B.count(t): number
	local n = 0
	for _ in t or {} do
		n += 1
	end
	return n
end

return B
