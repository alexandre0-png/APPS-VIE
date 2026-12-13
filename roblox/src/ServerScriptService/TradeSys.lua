-- ModuleScript : ServerScriptService/TradeSys   (lot 21 : échanges entre joueurs, Jeu 3 / Chipe-Œufs)
-- Partie SERVEUR des échanges : demandes, fenêtre à deux côtés, confirmations, transaction, journal d'audit. Les règles pures sont dans Shared/Trade (testées).
-- Tout passe par UNE action client (« trade », table { op = ... }) que Main enregistre ; le serveur répond sur le RemoteEvent « Trade » (serveur -> client).
-- Le client n'envoie que des intentions : userId visé, liste d'emplacements, pièces, version vue. Tout est revalidé ici (anti-rafale par joueur compris).
-- Transaction : contrôles + plan + application SANS AUCUN appel qui rende la main (aucun task.wait, aucun DataStore) entre la vérification et l'écriture :
-- aucune autre action, aucun vol ni aucune éclosion ne peut s'intercaler. Les deux profils sont ensuite sauvegardés aussitôt (en parallèle).
-- Limite connue (documentée) : un arrêt brutal du serveur ENTRE les deux écritures DataStore laisserait un profil à jour et l'autre à sa dernière sauvegarde
-- (fenêtre de quelques millisecondes à quelques secondes) ; le journal d'audit (TradeLog_v1) garde l'identifiant et les empreintes pour réparer à la main.
-- Dépendances injectées (testable avec le runtime factice) : voir TradeSys.new.
local TradeSys = {}

-- deps = { Config, Trade, sessions, remote, notify(player, msg, sfx), cap(s), refreshPad(s, i), sync(s), save(s) -> bool, getRoot(player), alive(player),
--          busy(s) -> code|nil, Players, PolicyService (facultatif), DataStoreService (facultatif), now = os.time, clock = os.clock, warn }
function TradeSys.new(deps)
	local Config, T = deps.Config, deps.Trade
	local C = T.CONFIG
	local now = deps.now or os.time
	local clock = deps.clock or os.clock
	local warnf = deps.warn or warn
	local S = {
		trades = {}, -- [Player] = échange ouvert (le même objet pour les deux joueurs)
		invites = {}, -- [Player cible] = { [Player demandeur] = horloge de la demande }
		buckets = {}, -- [Player] = seau à jetons
		policy = {}, -- [Player] = true (échanges permis) | false | nil (pas encore connu)
		asking = {}, -- [Player] = true pendant la demande à PolicyService
		lastReq = {}, -- [Player] = horloge de la dernière demande envoyée
		targetCd = {}, -- [Player demandeur] = { [userId cible] = horloge de fin }
		names = {}, -- [Player] = nom affiché (pour les messages après le départ)
		seq = 0,
		log = {}, -- 200 dernières entrées du journal (mémoire, tests)
		logQueue = {}, -- entrées à écrire dans le DataStore TradeLog_v1
		lastFlush = -1e9,
		spamMsg = {},
	}

	local function say(player, code, n, sfx)
		if player and player.Parent then
			deps.notify(player, T.message(code, n), sfx or "refuse")
		end
	end
	local function send(player, msg)
		if player and player.Parent then
			pcall(function()
				deps.remote:FireClient(player, msg)
			end)
		end
	end
	local function sess(player)
		local s = player and deps.sessions[player]
		if s and not s.leaving then
			return s
		end
		return nil
	end
	local function dist(pa, pb)
		local ra, rb = deps.getRoot(pa), deps.getRoot(pb)
		if not ra or not rb or not deps.alive(pa) or not deps.alive(pb) then
			return math.huge
		end
		local a, b = ra.Position, rb.Position
		local dx, dy, dz = a.X - b.X, a.Y - b.Y, a.Z - b.Z
		return math.sqrt(dx * dx + dy * dy + dz * dz)
	end
	local function ctxOf(s)
		local team, equip = T.locks(s.data)
		local raven = deps.ravenTargets and deps.ravenTargets(s) or nil -- audit 2 (B3) : œufs visés par un corbeau en vol
		return { team = team, equip = equip, raven = type(raven) == "table" and raven or nil, now = now(), paidOk = S.policy[s.player] == true }
	end
	local function who(s)
		if not s then
			return nil
		end
		local okAge, age = pcall(function()
			return s.player.AccountAge
		end)
		return {
			uid = s.player.UserId, accountAge = okAge and age or 0, playMinutes = (tonumber(s.data.played) or 0) / 60, policy = S.policy[s.player],
			busy = deps.busy(s) or (S.trades[s.player] and "trading") or nil, st = s.data.trade, noSave = s.noSave == true,
		}
	end
	-- Contrôle complet d'une paire ; « trading » est remplacé par le bon message.
	local function check(sa, sb, ignoreTrade)
		local a, b = who(sa), who(sb)
		if not a or not b then
			return "gone"
		end
		if ignoreTrade then
			a.busy = a.busy ~= "trading" and a.busy or nil
			b.busy = b.busy ~= "trading" and b.busy or nil
		else
			if a.busy == "trading" then
				return "trading"
			end
			if b.busy == "trading" then
				return "otherTrading"
			end
		end
		return T.pairCheck(a, b, dist(sa.player, sb.player), now())
	end

	---------------------------------------------------------------- PolicyService
	-- IsPaidItemTradingAllowed doit valoir true (sinon : échanges fermés pour ce compte). Échec ou réponse absente = fermé (repli prudent).
	local function fetchPolicy(player)
		if S.policy[player] ~= nil or S.asking[player] or not deps.PolicyService then
			if not deps.PolicyService then
				S.policy[player] = true -- aucun service (hors Roblox) : rien à restreindre
			end
			return
		end
		S.asking[player] = true -- une seule demande en cours par joueur
		task.spawn(function()
			local ok, info = pcall(function()
				return deps.PolicyService:GetPolicyInfoForPlayerAsync(player)
			end)
			S.asking[player] = nil
			if not player.Parent then
				return
			end
			S.policy[player] = ok and type(info) == "table" and info.IsPaidItemTradingAllowed == true
			if not ok then
				warnf("[Trade] PolicyService indisponible pour " .. tostring(player.Name) .. " : échanges fermés pour ce joueur (repli prudent)")
			end
		end)
	end

	---------------------------------------------------------------- Journal d'audit
	local function logEntry(e)
		e.at = now()
		S.log[#S.log + 1] = e
		while #S.log > 200 do
			table.remove(S.log, 1)
		end
		S.logQueue[#S.logQueue + 1] = e
	end
	local function flushLog(force)
		if #S.logQueue == 0 or not deps.DataStoreService or (not force and clock() - S.lastFlush < 20) then
			return
		end
		S.lastFlush = clock()
		local batch = S.logQueue
		S.logQueue = {}
		task.spawn(function()
			local okS, store = pcall(function()
				return deps.DataStoreService:GetDataStore("TradeLog_v1")
			end)
			if not okS then
				return
			end
			local ok, err = pcall(function()
				store:UpdateAsync("D" .. tostring(math.floor(now() / 86400)), function(old)
					local list = type(old) == "table" and old or {}
					for _, e in ipairs(batch) do
						list[#list + 1] = e
					end
					while #list > C.logMax do
						table.remove(list, 1)
					end
					return list
				end)
			end)
			if not ok then
				warnf("[Trade] journal d'audit non écrit (" .. #batch .. " entrées) : " .. tostring(err))
			end
		end)
	end

	---------------------------------------------------------------- Vues et fin d'échange
	local function players(t)
		return t.pa, t.pb
	end
	local function push(t)
		local pa, pb = players(t)
		local sa, sb = sess(pa), sess(pb)
		if not sa or not sb then
			return
		end
		local tnow = now()
		send(pa, { k = "view", view = T.view(Config, t, 1, sa.data, sb.data, ctxOf(sa), deps.cap(sa), tnow, S.names[pb]) })
		send(pb, { k = "view", view = T.view(Config, t, 2, sb.data, sa.data, ctxOf(sb), deps.cap(sb), tnow, S.names[pa]) })
	end
	local function close(t, code, byPlayer)
		if t.state ~= "open" then
			return
		end
		t.state = "closed"
		local pa, pb = players(t)
		if S.trades[pa] == t then
			S.trades[pa] = nil
		end
		if S.trades[pb] == t then
			S.trades[pb] = nil
		end
		for _, p in ipairs({ pa, pb }) do
			send(p, { k = "closed", reason = code })
			if p ~= byPlayer then
				say(p, code)
			end
		end
	end

	---------------------------------------------------------------- Transaction
	local function commit(t)
		if t.state ~= "open" then
			return
		end
		local pa, pb = players(t)
		local sa, sb = sess(pa), sess(pb)
		if not sa or not sb then
			return close(t, "left")
		end
		-- ===== section atomique : AUCUN appel qui rende la main jusqu'à la fin de T.apply =====
		local code = check(sa, sb, true)
		if code then
			if code == "far" or code == "gone" then
				return close(t, "movedAway")
			end
			t.side[1].ok, t.side[2].ok = false, false
			say(pa, code, nil)
			say(pb, code, nil)
			return push(t)
		end
		local ca, cb = ctxOf(sa), ctxOf(sb)
		if T.revalidate(Config, t, sa.data, sb.data, ca, cb, now()) then
			say(pa, "changed")
			say(pb, "changed")
			logEntry({ id = t.id, a = pa.UserId, b = pb.UserId, r = "changed" })
			return push(t)
		end
		local plan, why = T.plan(Config, t, sa.data, sb.data, deps.cap(sa), deps.cap(sb), ca, cb)
		if not plan then
			t.side[1].ok, t.side[2].ok = false, false
			say(pa, why)
			say(pb, why)
			return push(t)
		end
		local fps = { {}, {} }
		for k = 1, 2 do
			for _, i in ipairs(plan.give[k]) do
				fps[k][#fps[k] + 1] = t.side[k].fps[i]
			end
		end
		t.state = "done"
		S.trades[pa], S.trades[pb] = nil, nil
		local tnow = now()
		local res = T.apply(Config, plan, sa.data, sb.data, tnow)
		sa.data.trade = T.sanitize(sa.data.trade)
		sb.data.trade = T.sanitize(sb.data.trade)
		T.markDone(sa.data.trade, tnow)
		T.markDone(sb.data.trade, tnow)
		-- ===== fin de la section atomique =====
		local entry = { id = t.id, a = pa.UserId, b = pb.UserId, ga = fps[1], gb = fps[2], ca = plan.coins[1], cb = plan.coins[2], r = "ok" }
		logEntry(entry)
		pcall(function()
			for _, i in ipairs(res.changed[1]) do
				deps.refreshPad(sa, i)
			end
			for _, i in ipairs(res.changed[2]) do
				deps.refreshPad(sb, i)
			end
		end)
		local gotA, gotB = T.summary(Config, res.got[1], plan.coins[2]), T.summary(Config, res.got[2], plan.coins[1])
		send(pa, { k = "done", got = res.got[1], coins = plan.coins[2] })
		send(pb, { k = "done", got = res.got[2], coins = plan.coins[1] })
		deps.notify(pa, gotA ~= "" and T.message("done", gotA) or T.message("doneNothing"), "claim")
		deps.notify(pb, gotB ~= "" and T.message("done", gotB) or T.message("doneNothing"), "claim")
		pcall(deps.sync, sa)
		pcall(deps.sync, sb)
		-- double sauvegarde aussitôt (en parallèle) ; un échec est rattrapé par la sauvegarde automatique ou de départ (le profil vivant fait foi)
		for _, s in ipairs({ sa, sb }) do
			task.spawn(function()
				local ok, saved = pcall(deps.save, s)
				if not ok or saved ~= true then
					-- audit 2 (B5) : entrée DISTINCTE (l'entrée « ok » est déjà partie avec flushLog(true) : un champ posé dessus après coup
					-- n'atteignait jamais le journal) ; écrite au prochain flushLog (boucle, au plus 20 s)
					logEntry({ id = t.id, u = s.player.UserId, r = "saveFail" })
					warnf("[Trade] sauvegarde après l'échange " .. tostring(t.id) .. " échouée pour " .. tostring(s.player.Name) .. " : reprise par la sauvegarde automatique")
				end
			end)
		end
		flushLog(true)
	end

	---------------------------------------------------------------- Opérations du client
	local ops = {}
	function ops.request(s, arg)
		local target = type(arg.u) == "number" and deps.Players:GetPlayerByUserId(arg.u) or nil
		local ts = sess(target)
		if not ts then
			return say(s.player, "gone")
		end
		local c = clock()
		if c - (S.lastReq[s.player] or -1e9) < C.requestCooldown then
			return say(s.player, "requestCd")
		end
		local cds = S.targetCd[s.player]
		if cds and (cds[target.UserId] or -1e9) > c then
			return say(s.player, "targetCd")
		end
		fetchPolicy(s.player)
		fetchPolicy(target)
		local code, n = check(s, ts, false)
		if code then
			return say(s.player, code, n)
		end
		S.lastReq[s.player] = c
		S.invites[target] = S.invites[target] or {}
		S.invites[target][s.player] = c
		send(target, { k = "invite", u = s.player.UserId, name = S.names[s.player], ttl = C.inviteTtl })
		deps.notify(s.player, T.message("sent", S.names[target] or "?"), "click")
	end
	function ops.accept(s, arg)
		local from = type(arg.u) == "number" and deps.Players:GetPlayerByUserId(arg.u) or nil
		local list = S.invites[s.player]
		local at = from and list and list[from]
		if not at or clock() - at > C.inviteTtl then
			if list and from then
				list[from] = nil
			end
			return say(s.player, "noInvite")
		end
		list[from] = nil
		local fs = sess(from)
		if not fs then
			return say(s.player, "gone")
		end
		local code, n = check(s, fs, false)
		if code then
			say(s.player, code, n)
			if code ~= "far" then
				say(from, code == "trading" and "otherTrading" or "cancel")
			end
			return
		end
		S.seq = S.seq + 1
		local t = T.new(tostring(game and game.JobId or "srv"):sub(1, 8) .. "-" .. S.seq, from.UserId, s.player.UserId, now())
		t.pa, t.pb = from, s.player
		S.trades[from], S.trades[s.player] = t, t
		push(t)
	end
	function ops.decline(s, arg)
		local from = type(arg.u) == "number" and deps.Players:GetPlayerByUserId(arg.u) or nil
		local list = S.invites[s.player]
		if from and list and list[from] then
			list[from] = nil
			S.targetCd[from] = S.targetCd[from] or {}
			S.targetCd[from][s.player.UserId] = clock() + C.targetCooldown
			say(from, "declined", S.names[s.player] or "?")
		end
	end
	function ops.offer(s, arg)
		local t = S.trades[s.player]
		local k = t and T.sideOf(t, s.player.UserId)
		if not k then
			return
		end
		local coins = arg.coins
		if coins ~= nil and type(coins) ~= "number" then
			return
		end
		local ok, code = T.setOffer(Config, t, k, s.data, arg.items, coins and math.floor(coins) or 0, ctxOf(s), deps.cap(s), now())
		if not ok then
			say(s.player, code == "coins" and "coins" or "invalid")
		end
		push(t)
	end
	function ops.confirm(s, arg)
		local t = S.trades[s.player]
		local k = t and T.sideOf(t, s.player.UserId)
		if not k then
			return
		end
		local sa, sb = sess(t.pa), sess(t.pb)
		if sa and sb and T.revalidate(Config, t, sa.data, sb.data, ctxOf(sa), ctxOf(sb), now()) then
			say(t.pa, "changed")
			say(t.pb, "changed")
			return push(t)
		end
		local ok, code, both = T.confirm(t, k, arg.v, now())
		if not ok then
			say(s.player, code, code == "wait" and both or nil)
			return push(t)
		end
		if both then
			return commit(t)
		end
		push(t)
	end
	function ops.unconfirm(s)
		local t = S.trades[s.player]
		local k = t and T.sideOf(t, s.player.UserId)
		if k and T.unconfirm(t, k, now()) then
			push(t)
		end
	end
	function ops.cancel(s)
		local t = S.trades[s.player]
		if t then
			close(t, "cancel", s.player)
		end
	end
	-- Liste des joueurs proches (le client l'affiche ; chaque ligne dit si l'échange est possible). Tout est recalculé à la demande.
	function ops.near(s)
		fetchPolicy(s.player)
		local out = {}
		for _, p in ipairs(deps.Players:GetPlayers()) do
			local ps = p ~= s.player and sess(p)
			if ps then
				fetchPolicy(p)
				local d = dist(s.player, p)
				if d <= C.range * 2 then
					local code, n = check(s, ps, false)
					out[#out + 1] = { u = p.UserId, name = S.names[p] or p.Name, d = math.floor(d), ok = code == nil, why = code and T.message(code, n) or nil }
				end
			end
		end
		table.sort(out, function(a, b)
			return a.d < b.d
		end)
		send(s.player, { k = "near", list = out, today = T.todayCount(s.data.trade, now()), dailyMax = C.dailyMax })
	end

	---------------------------------------------------------------- API
	local api = { S = S }
	-- Point d'entrée de l'action « trade » (déjà filtrée par l'anti-rafale global de Main).
	function api.action(s, arg)
		if type(s) ~= "table" or not s.player or s.leaving or type(arg) ~= "table" or type(arg.op) ~= "string" then
			return
		end
		S.buckets[s.player] = S.buckets[s.player] or {}
		if not T.take(S.buckets[s.player], clock()) then
			if clock() - (S.spamMsg[s.player] or -1e9) > 5 then
				S.spamMsg[s.player] = clock()
				deps.notify(s.player, "Doucement : trop de demandes d'échange d'un coup.", "refuse")
			end
			return
		end
		local fn = ops[arg.op]
		if not fn then
			return
		end
		S.names[s.player] = S.names[s.player] or s.player.DisplayName or s.player.Name
		local ok, err = pcall(fn, s, arg)
		if not ok then
			warnf("[Trade] " .. tostring(arg.op) .. " : " .. tostring(err))
		end
	end
	-- Départ d'un joueur : échange ouvert annulé (rien n'a bougé), demandes effacées, états libérés (aucune fuite).
	function api.leave(player)
		local t = S.trades[player]
		if t then
			close(t, "left", player)
		end
		S.invites[player] = nil
		for _, list in pairs(S.invites) do
			list[player] = nil
		end
		S.buckets[player], S.policy[player], S.lastReq[player], S.targetCd[player], S.names[player], S.spamMsg[player], S.asking[player] = nil, nil, nil, nil, nil, nil, nil
	end
	-- Pas d'une seconde : demandes expirées, échanges inactifs, joueurs éloignés ou occupés, offres périmées (objet vendu, volé, éclos).
	function api.tick()
		local c, tnow = clock(), now()
		for target, list in pairs(S.invites) do
			for from, at in pairs(list) do
				if c - at > C.inviteTtl then
					list[from] = nil
					S.targetCd[from] = S.targetCd[from] or {}
					S.targetCd[from][target.UserId] = c + C.targetCooldown
					say(from, "expired", S.names[target] or "?", "click")
					send(target, { k = "inviteGone", u = from.UserId })
				end
			end
			if next(list) == nil then
				S.invites[target] = nil
			end
		end
		local seen = {}
		for _, t in pairs(S.trades) do
			if not seen[t] then
				seen[t] = true
				local sa, sb = sess(t.pa), sess(t.pb)
				if not sa or not sb then
					close(t, "left")
				elseif tnow - t.lastAct > C.idleTtl then
					close(t, "idle")
				elseif dist(t.pa, t.pb) > C.farRange then
					close(t, "movedAway")
				elseif deps.busy(sa) or deps.busy(sb) then
					close(t, "busyStop")
				elseif T.revalidate(Config, t, sa.data, sb.data, ctxOf(sa), ctxOf(sb), tnow) then
					say(t.pa, "changed")
					say(t.pb, "changed")
					push(t)
				end
			end
		end
		flushLog(false)
	end
	function api.start()
		if deps.Players then
			deps.Players.PlayerRemoving:Connect(api.leave)
			deps.Players.PlayerAdded:Connect(fetchPolicy)
			for _, p in ipairs(deps.Players:GetPlayers()) do
				fetchPolicy(p)
			end
		end
		task.spawn(function()
			while true do
				task.wait(1)
				local ok, err = pcall(api.tick)
				if not ok then
					warnf("[Trade] tick : " .. tostring(err))
				end
			end
		end)
		return api
	end
	api.flush = flushLog
	return api
end

return TradeSys
