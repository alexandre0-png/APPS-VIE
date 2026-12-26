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
local process = require("@lune/process")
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

-- EMU_LIGHT=1 : serveur ALLÉGÉ (sans construction de la montagne, démarrage en quelques secondes) pour mettre au point un
-- scénario. Les sections qui ont besoin du monde s'y déclarent « non jouées ». Le passage officiel se fait SANS cette variable.
B.LIGHT = process.env.EMU_LIGHT == "1"
B.LIGHT_SKIP = { MountainBootstrap = true }

function B.boot(extra)
	local opts = {
		skipServerScripts = if B.LIGHT then B.LIGHT_SKIP else nil,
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

-- Monde prêt : complet (kit) ou allégé (quelques secondes, sans personnage posé).
function B.ready(ctx): boolean
	if B.LIGHT then
		ctx:run(8)
		ctx.steadyAt = ctx.w.now
		return true
	end
	return ctx:ready()
end

-- Attente longue (confirmation d'une passe, réessais de sauvegarde…) à 5 pas par seconde simulée au lieu de 30 images.
function B.wait(ctx, seconds: number)
	ctx.w:jump(seconds, 0.2)
	ctx.perfNext = ctx.w.now
end

-- Attend une condition en avançant à 5 pas par seconde simulée.
function B.waitUntil(ctx, cond: () -> boolean, maxSeconds: number): boolean
	local deadline = ctx.w.now + maxSeconds
	while ctx.w.now < deadline do
		if cond() then
			return true
		end
		ctx.w:jump(0.2, 0.2)
	end
	ctx.perfNext = ctx.w.now
	return cond()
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

-- Deux appels de la même RemoteFunction dans la même image (double clic, client qui rejoue une requête). Retour : r1, r2.
function B.invokeTwice(ctx, pl, remoteName: string, ...)
	local args = table.pack(...)
	local results, done = {}, 0
	for n = 1, 2 do
		ctx.w:resume(ctx.w:newThread(function()
			local Remotes = E.require(pl.peer, child(pl.peer.services.ReplicatedStorage, "Remotes", "Client"))
			results[n] = Remotes.get(remoteName):InvokeServer(table.unpack(args, 1, args.n))
			done += 1
		end, { peer = pl.peer }))
	end
	ctx:waitFor(function()
		return done == 2
	end, 30)
	return results[1], results[2]
end

-- Minuit UTC suivant l'heure du monde (secondes Unix).
function B.nextMidnight(ctx): number
	return (math.floor(B.unix(ctx) / B.DAY) + 1) * B.DAY
end

-- Jour de la semaine ISO (1 = lundi … 7 = dimanche) de l'heure du monde.
function B.weekday(ctx): number
	return (math.floor(B.unix(ctx) / B.DAY) + 3) % 7 + 1
end

-- Date lisible de l'heure du monde (UTC).
function B.date(ctx): string
	return os.date("!%a %Y-%m-%d %H:%M", math.floor(B.unix(ctx)))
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

-- Arrivée (ou retour) d'un joueur en cours de campagne : attend son profil et le démarrage de ses scripts clients.
function B.join(ctx, userId: number, name: string, maxSeconds: number?)
	local pl = ctx:join(userId, name)
	local okL = B.waitLoaded(ctx, pl, maxSeconds or 40)
	ctx:waitFor(function()
		local rs = pl.peer.services.ReplicatedStorage
		return child(rs, "Remotes", "Client") ~= nil and child(rs, "Remotes", "Events") ~= nil
	end, 20)
	ctx:run(3)
	return pl, okL
end

-- Deuxième serveur du même jeu : un second monde ALLÉGÉ (sans construction de la montagne) branché sur le MÊME stockage
-- (DataStore, passes, reçus) que le premier, avec son propre JobId et une horloge alignée. Retour : contexte du 2e serveur.
-- Ses étapes s'inscrivent dans le rapport du premier (ctx:step) ; ses erreurs de script se lisent avec B.errorsOf(ctx2, depuis).
function B.secondServer(ctx, extra)
	local opts = B.boot(extra)
	opts.platform = E.platformOf(ctx.w)
	opts.jobId = opts.jobId ~= ctx.w.opts.jobId and opts.jobId or "22222222-0000-4000-8000-000000000002"
	opts.skipServerScripts = B.LIGHT_SKIP
	opts.epoch = ctx.w.epoch + ctx.w.now
	local ctx2 = Kit.new(opts)
	ctx2.w.epoch = ctx.w.epoch + ctx.w.now - ctx2.w.now
	return ctx2
end

-- Fait avancer deux serveurs ensemble (tranches de 0,2 s), jusqu'à `seconds` ou jusqu'à ce que cond() soit vraie.
function B.both(ctxA, ctxB, seconds: number, cond: (() -> boolean)?): boolean
	local done = 0
	while done < seconds do
		if cond and cond() then
			return true
		end
		ctxA.w:jump(0.2, 0.2)
		ctxB.w:jump(0.2, 0.2)
		done += 0.2
	end
	ctxA.perfNext, ctxB.perfNext = ctxA.w.now, ctxB.w.now
	return cond == nil or cond()
end

-- Erreurs de script d'un monde depuis l'indice `from` (texte), pour les mondes sans section propre.
function B.errorsOf(ctx, from: number): { string }
	local out = {}
	for i = from + 1, #ctx.w.errors do
		table.insert(out, tostring(ctx.w.errors[i].msg))
	end
	return out
end

-- Dernière exclusion (Player:Kick) du joueur nommé depuis l'instant t0, ou nil. Retire aussi le joueur exclu du contexte.
function B.kicked(ctx, pl, t0: number?)
	local found = nil
	for _, k in ctx.w.kicks or {} do
		if k.player == pl.name and k.t >= (t0 or 0) then
			found = k
		end
	end
	if found then
		local idx = table.find(ctx.players, pl)
		if idx then
			table.remove(ctx.players, idx)
			pl.left = true
		end
	end
	return found
end

-- Comparaison profonde de deux valeurs de profil. Retour : "" si égales, sinon le premier chemin différent.
function B.same(x, y, path: string?): string
	path = path or ""
	if type(x) ~= type(y) then
		return ("%s : %s ≠ %s"):format(path, tostring(x), tostring(y))
	end
	if type(x) ~= "table" then
		return if x == y then "" else ("%s : %s ≠ %s"):format(path, tostring(x), tostring(y))
	end
	for k, v in x do
		local d = B.same(v, y[k], path .. "." .. tostring(k))
		if d ~= "" then
			return d
		end
	end
	for k in y do
		if x[k] == nil then
			return ("%s.%s : absent ≠ %s"):format(path, tostring(k), tostring(y[k]))
		end
	end
	return ""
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
	local Progression = ctx:smod("ServerScriptService", "Progression")
	-- dans un fil serveur : la première lecture d'une passe interroge Roblox (appel qui cède la main)
	local okF, errF = ctx:onServer(function()
		for _, activity in { "race", "slalom", "freestyle", "battle", "mission", "descent", "exploration" } do
			for _, currency in { "xp", "coins" } do
				out[("multiplier.%s.%s"):format(activity, currency)] = Boutique.GamePasses.multiplier(pl.sp, currency, activity)
			end
		end
		local summary = Progression.summary(pl.sp)
		out["progression.level"] = summary.level
		out["progression.rank"] = tostring(type(summary.rank) == "table" and (summary.rank.id or summary.rank.key) or summary.rank)
		return true
	end, 30)
	if not okF then
		out["erreur"] = tostring(errF)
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
