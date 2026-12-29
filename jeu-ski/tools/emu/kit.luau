--!nocheck
-- Kit de scénarios de l'émulateur (docs/EXECUTION-REELLE.md, « Scénarios étendus »).
-- Une CAMPAGNE (tools/emu/campaigns/<id>.luau) démarre UN monde (≈ 1 min de calcul) et y enchaîne des SECTIONS : chaque section
-- est un scénario (course, bataille, boutique…) rapporté sur UNE ligne « OK / KO ». Les vrais scripts serveur et client tournent,
-- les actions passent par les vraies remotes ; le temps est virtuel.
--
--   local Kit = require("../kit")
--   return { id = "exemple", title = "…", run = function(ctx)
--       local a = ctx:join(1001, "Alice")            -- joueur : { sp = Player serveur, client, peer, name, userId }
--       ctx:ready()                                   -- monde construit, personnages posés
--       ctx:section("marche", "Marche au village", function()
--           ctx:step("arrive", ctx:walk(a, x, z))     -- une étape = un contrôle ; KO → la section est KO
--       end)
--   end }
--
-- Rien de ceci n'est un test Studio : voir « Limites » dans docs/EXECUTION-REELLE.md.
local M = require("./world")
local Perf = require("./perf")
local roblox = require("@lune/roblox")
local E = M.E
local I = E.IMPL.Instance
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local function P(inst)
	return rawget(inst, "_p")
end

local Kit = { M = M, E = E, I = I, P = P, Perf = Perf }

local Ctx = {}
Ctx.__index = Ctx

function Kit.child(inst, ...)
	local cur = inst
	for _, name in { ... } do
		cur = cur and I.FindFirstChild(cur, name)
	end
	return cur
end
local child = Kit.child

function Kit.dist2(a, b): number
	local dx, dz = a.X - b.X, a.Z - b.Z
	return math.sqrt(dx * dx + dz * dz)
end

-- Démarre un monde. opts : options du monde (tools/emu/world.luau) + perfEvery (s simulées entre deux relevés, défaut 10).
function Kit.new(opts)
	opts = opts or {}
	local w = M.new(opts)
	local ctx = setmetatable({
		w = w,
		server = w.server,
		opts = opts,
		t0 = os.clock(),
		players = {},
		sections = {},
		steps = {}, -- étapes hors section (démarrage)
		cur = nil,
		perf = { server = Perf.newSeries("serveur"), clients = {} },
		perfEvery = opts.perfEvery or 10,
		perfNext = 0,
		marks = {},
	}, Ctx)
	M.start(w)
	return ctx
end

----------------------------------------------------------------------------------------------------------------------
-- Temps
----------------------------------------------------------------------------------------------------------------------
function Ctx:_tick()
	if self.w.now >= self.perfNext then
		self.perfNext = self.w.now + self.perfEvery
		self:probe()
	end
end

function Ctx:run(seconds: number)
	local w = self.w
	local target = w.now + seconds
	while w.now < target - 1e-9 do
		w:step()
		self:_tick()
	end
end

function Ctx:waitFor(cond: () -> boolean, maxSeconds: number): boolean
	local w = self.w
	local target = w.now + maxSeconds
	while w.now < target do
		if cond() then
			return true
		end
		w:step()
		self:_tick()
	end
	return cond()
end

----------------------------------------------------------------------------------------------------------------------
-- Étapes et sections
----------------------------------------------------------------------------------------------------------------------
function Ctx:step(name: string, ok: any, detail: any?)
	local rec = { name = name, ok = ok and true or false, detail = if detail == nil then "" else tostring(detail), t = self.w.now }
	table.insert(if self.cur then self.cur.steps else self.steps, rec)
	if self.opts.verbose then
		print(("    [%s] t=%6.1f %s%s"):format(if rec.ok then "OK " else "KO ", rec.t, name, if rec.detail ~= "" then " — " .. rec.detail else ""))
	end
	return rec.ok
end

-- Alerte attendue dans cette section (ex. « prix réel <> configuré » de la Marketplace factice) : motif en texte simple.
function Ctx:expectWarning(pattern: string)
	table.insert(if self.cur then self.cur.expected else self.marks, pattern)
end

local DEFECT = { "gestionnaire en erreur", "en échec", "Infinite yield" }

-- Une section = un scénario = une ligne du rapport. Les erreurs de script et alertes de défaut survenues pendant la section
-- lui sont imputées. Une erreur Lua dans fn (du scénario lui-même) rend la section KO sans arrêter la campagne.
function Ctx:section(id: string, title: string, fn: () -> ())
	local w = self.w
	local sec = { id = id, title = title, steps = {}, expected = {}, t0 = w.now, real0 = os.clock(), errors = {}, defects = {} }
	local e0, w0 = #w.errors, #w.warnings
	self.cur = sec
	if self.opts.verbose then
		print(("  == %s : %s"):format(id, title))
	end
	local ok, err = xpcall(fn, function(m)
		return tostring(m) .. "\n" .. debug.traceback()
	end)
	self.cur = nil
	if not ok then
		table.insert(sec.steps, { name = "scénario interrompu (erreur du scénario lui-même)", ok = false, detail = tostring(err), t = w.now })
	end
	for i = e0 + 1, #w.errors do
		table.insert(sec.errors, w.errors[i])
	end
	for i = w0 + 1, #w.warnings do
		local text = w.warnings[i].text
		for _, pat in DEFECT do
			if string.find(text, pat, 1, true) then
				local expected = false
				for _, e in sec.expected do
					if string.find(text, e, 1, true) then
						expected = true
					end
				end
				if not expected then
					table.insert(sec.defects, w.warnings[i])
				end
				break
			end
		end
	end
	sec.t1 = w.now
	sec.real = os.clock() - sec.real0
	sec.ko = 0
	for _, s in sec.steps do
		if not s.ok then
			sec.ko += 1
		end
	end
	sec.ok = sec.ko == 0 and #sec.errors == 0 and #sec.defects == 0
	table.insert(self.sections, sec)
	return sec.ok
end

function Ctx:mark()
	return { e = #self.w.errors, w = #self.w.warnings, p = #self.w.prints }
end

-- Alertes (warn) émises depuis la marque et contenant le motif (texte simple).
function Ctx:warningsSince(mark, pattern: string?)
	local out = {}
	for i = mark.w + 1, #self.w.warnings do
		local t = self.w.warnings[i].text
		if not pattern or string.find(t, pattern, 1, true) then
			table.insert(out, t)
		end
	end
	return out
end

function Ctx:printsSince(mark, pattern: string?)
	local out = {}
	for i = mark.p + 1, #self.w.prints do
		local t = self.w.prints[i].text
		if not pattern or string.find(t, pattern, 1, true) then
			table.insert(out, t)
		end
	end
	return out
end

function Ctx:errorsSince(mark)
	local out = {}
	for i = mark.e + 1, #self.w.errors do
		table.insert(out, self.w.errors[i].msg)
	end
	return out
end

----------------------------------------------------------------------------------------------------------------------
-- Exécution de code dans un côté
----------------------------------------------------------------------------------------------------------------------
-- Exécute f dans un thread du côté `peer` (les yields avancent le temps simulé). Retourne ok, résultats… ou false, message.
function Ctx:call(peer, f, maxSeconds: number?)
	local w = self.w
	local done, result = false, nil
	local co = w:newThread(function()
		result = table.pack(f())
		done = true
	end, { peer = peer })
	local before = #w.errors
	w:resume(co)
	self:waitFor(function()
		return done or #w.errors > before
	end, maxSeconds or 20)
	if done then
		return true, table.unpack(result, 1, result.n)
	end
	return false, if #w.errors > before then w.errors[#w.errors].msg else "délai dépassé"
end

function Ctx:onServer(f, maxSeconds: number?)
	return self:call(self.server, f, maxSeconds)
end

function Ctx:onClient(pl, f, maxSeconds: number?)
	return self:call(pl.peer, f, maxSeconds)
end

-- Module côté serveur. Chemin depuis le DataModel : ctx:smod("ServerScriptService", "AntiExploit"), ctx:smod("ReplicatedStorage", "Config", "Tracks").
-- Le require se fait dans un thread serveur (un module qui cède la main à son chargement est attendu). Erreur si introuvable.
function Ctx:smod(serviceName: string, ...)
	local target = child(self.server.services[serviceName], ...)
	if not target then
		error(("module serveur introuvable : %s.%s"):format(serviceName, table.concat({ ... }, ".")), 2)
	end
	local ok, mod = self:onServer(function()
		return E.require(self.server, target)
	end)
	if not ok then
		error("require serveur en échec : " .. tostring(mod), 2)
	end
	return mod
end

-- Module côté client. root = "ReplicatedStorage" | "PlayerScripts" | "PlayerGui" | autre service.
function Ctx:cmod(pl, root: string, ...)
	local base
	if root == "PlayerScripts" or root == "PlayerGui" then
		base = I.FindFirstChild(pl.peer.localPlayer, root)
	else
		base = pl.peer.services[root]
	end
	local target = child(base, ...)
	if not target then
		error(("module client introuvable chez %s : %s.%s"):format(pl.name, root, table.concat({ ... }, ".")), 2)
	end
	local ok, mod = self:onClient(pl, function()
		return E.require(pl.peer, target)
	end)
	if not ok then
		error("require client en échec : " .. tostring(mod), 2)
	end
	return mod
end

-- Le client tire une vraie remote (par le module Remotes/Client du jeu, comme le fait l'interface). Retourne ok, erreur.
function Ctx:fire(pl, remoteName: string, ...)
	local args = table.pack(...)
	return self:onClient(pl, function()
		local Remotes = E.require(pl.peer, child(pl.peer.services.ReplicatedStorage, "Remotes", "Client"))
		Remotes.get(remoteName):FireServer(table.unpack(args, 1, args.n))
	end)
end

-- Le client tire une remote BRUTE par son nom d'instance, avec n'importe quels arguments (client tricheur / malformé).
function Ctx:fireRaw(pl, instanceName: string, ...)
	local args = table.pack(...)
	return self:onClient(pl, function()
		local found = nil
		E.forDescendants(pl.peer.services.ReplicatedStorage, function(d)
			if not found and P(d).Name == instanceName and (rawget(d, "_c") == "RemoteEvent" or rawget(d, "_c") == "UnreliableRemoteEvent") then
				found = d
			end
		end)
		if not found then
			error("remote introuvable chez le client : " .. instanceName)
		end
		found:FireServer(table.unpack(args, 1, args.n))
	end)
end

-- Écoute une remote côté client (serveur → client) : retourne une liste qui se remplit avec { t, args }.
function Ctx:listen(pl, remoteName: string)
	local log = {}
	local w = self.w
	local ok, err = self:onClient(pl, function()
		local Remotes = E.require(pl.peer, child(pl.peer.services.ReplicatedStorage, "Remotes", "Client"))
		Remotes.get(remoteName).OnClientEvent:Connect(function(...)
			table.insert(log, { t = w.now, args = table.pack(...) })
		end)
	end)
	if not ok then
		error("écoute de " .. remoteName .. " impossible : " .. tostring(err), 2)
	end
	return log
end

----------------------------------------------------------------------------------------------------------------------
-- Joueurs
----------------------------------------------------------------------------------------------------------------------
-- copts : { viewport = Vector2, touch = bool, gamepad = bool, locale, rig = "R15" | "R6", scriptOrder… } (tools/emu/net.luau)
function Ctx:join(userId: number, name: string, copts)
	local client = M.addPlayer(self.w, userId, name, copts or {})
	local pl = { client = client, sp = client.player, peer = client.peer, name = name, userId = userId, copts = copts or {}, joinedAt = self.w.now }
	table.insert(self.players, pl)
	self.perf.clients[name] = self.perf.clients[name] or Perf.newSeries(name)
	return pl
end

function Ctx:leave(pl)
	M.removePlayer(self.w, pl.sp)
	pl.left = true
	local idx = table.find(self.players, pl)
	if idx then
		table.remove(self.players, idx)
	end
end

function Ctx:pos(pl)
	return M.characterPosition(pl.sp)
end

function Ctx:character(pl)
	return P(pl.sp).Character
end

function Ctx:humanoid(pl)
	local char = P(pl.sp).Character
	return char and I.FindFirstChildOfClass(char, "Humanoid")
end

function Ctx:grounded(pl): boolean
	local char = P(pl.sp).Character
	local st = char and rawget(char, "_phys")
	return st ~= nil and st.grounded == true
end

-- Attend que le monde soit construit et que chaque joueur ait un personnage posé. Enregistre les étapes de démarrage.
function Ctx:ready(maxSeconds: number?)
	local w, sws = self.w, self.server.services.Workspace
	local okWorld = self:waitFor(function()
		return I.GetAttribute(sws, "TerrainReady") == true and I.GetAttribute(sws, "WorldStages") ~= nil
	end, maxSeconds or 150)
	self:step("démarrage : monde construit (TerrainReady, WorldStages)", okWorld, ("t=%.0f s"):format(w.now))
	local okChars = self:waitFor(function()
		for _, pl in self.players do
			if not self:pos(pl) or not self:grounded(pl) then
				return false
			end
		end
		return true
	end, 60)
	local missing = {}
	for _, pl in self.players do
		if not self:pos(pl) or not self:grounded(pl) then
			table.insert(missing, pl.name)
		end
	end
	self:step("démarrage : chaque joueur a un personnage posé au sol", okChars, table.concat(missing, ", "))
	-- modèles de décor rangés et posés : les relevés d'instances des campagnes partent d'un monde complet
	local lib = I.FindFirstChild(self.server.services.ReplicatedStorage, "DecorModels")
	self:waitFor(function()
		return lib == nil or I.GetAttribute(lib, "Loaded") == true
	end, 60)
	self:run(8) -- interface, forêt locale, premiers envois
	self.steadyAt = w.now
	return okWorld and okChars
end

-- Placement par le contrat du serveur (AntiExploit.reposition) : aucun faux positif anti-triche.
-- `reason` doit être une raison connue de Config/Limits.Movement (défaut "lift_board") : une raison inconnue est refusée.
function Ctx:place(pl, x: number, y: number, z: number, reason: string?)
	local ok, moved = self:onServer(function()
		local AE = E.require(self.server, child(self.server.services.ServerScriptService, "AntiExploit"))
		return AE.reposition(pl.sp, CFrame.new(x, y, z), reason or "lift_board")
	end)
	self:run(0.5)
	return ok and moved == true, moved
end

-- Place le joueur au sol en (x, z) (hauteur lue par raycast serveur).
function Ctx:placeOnGround(pl, x: number, z: number, reason: string?)
	local gy = M.groundAt(self.w, x, z, nil, { P(pl.sp).Character })
	if not gy then
		return false, "aucun sol en (" .. x .. ", " .. z .. ")"
	end
	return self:place(pl, x, gy + E.HIP + 0.5, z, reason)
end

function Ctx:walk(pl, x: number, z: number, speed: number?, maxSeconds: number?): boolean
	local w = self.w
	speed = speed or 16
	local deadline = w.now + (maxSeconds or 120)
	while w.now < deadline do
		local pos = M.characterPosition(pl.sp)
		if not pos then
			return false
		end
		local dx, dz = x - pos.X, z - pos.Z
		local d = math.sqrt(dx * dx + dz * dz)
		if d < 0.5 then
			return true
		end
		-- un pas d'image par appel de M.walkTo (délai nul) : la sonde tourne entre deux
		M.walkTo(w, pl.sp, x, z, speed, w.dt * 0.5)
		self:_tick()
	end
	return false
end

function Ctx:key(pl, keyName: string, down: boolean)
	M.setKey(pl.client, keyName, down)
end

function Ctx:prompt(pl, serverPrompt)
	return M.triggerPrompt(self.w, pl.sp, serverPrompt)
end

function Ctx:click(button)
	M.click(self.w, button)
end

function Ctx:gui(pl)
	return I.FindFirstChild(pl.peer.localPlayer, "PlayerGui")
end

-- Bouton d'interface chez le client par nom (premier trouvé sous `under`, défaut PlayerGui).
function Ctx:findGui(pl, name: string, under)
	local found = nil
	E.forDescendants(under or self:gui(pl), function(d)
		if not found and P(d).Name == name then
			found = d
		end
	end)
	return found
end

----------------------------------------------------------------------------------------------------------------------
-- Sonde de comptage
----------------------------------------------------------------------------------------------------------------------
local function budgetOf(peer)
	if peer._perfBudget == nil then
		local mod = child(peer.services.ReplicatedStorage, "Config", "PerfBudget")
		local ok, b = false, nil
		if mod and peer.required[mod] and peer.required[mod].state == "done" then
			ok, b = true, peer.required[mod].value
		end
		if not ok then
			return nil -- pas encore chargé par le jeu : on n'y force pas un require (il changerait l'ordre de chargement)
		end
		peer._perfBudget = b
	end
	return peer._perfBudget
end

function Ctx:probe()
	local w = self.w
	local row = Perf.count(E, self.server, budgetOf(self.server))
	row.luaMb = gcinfo() / 1024
	Perf.push(self.perf.server, w.now, row)
	for _, pl in self.players do
		local r = Perf.count(E, pl.peer, budgetOf(pl.peer))
		r.luaMb = row.luaMb
		Perf.push(self.perf.clients[pl.name], w.now, r)
		if self.opts.verbose and self.opts.perfPrint then
			print(Perf.formatRow(w.now, pl.name, r))
		end
	end
	return row
end

----------------------------------------------------------------------------------------------------------------------
-- Rapport
----------------------------------------------------------------------------------------------------------------------
local function dedupe(list, key)
	local out, index = {}, {}
	for _, e in list do
		local k = e.peer .. "|" .. e.script .. "|" .. e[key]
		if index[k] then
			index[k].count += 1
		else
			local rec = { t = e.t, peer = e.peer, script = e.script, text = e[key], count = 1, trace = e.trace }
			index[k] = rec
			table.insert(out, rec)
		end
	end
	return out
end
Kit.dedupe = dedupe

function Ctx:finish()
	local w = self.w
	local report = {
		sections = self.sections,
		boot = self.steps,
		errors = dedupe(w.errors, "msg"),
		warnings = dedupe(w.warnings, "text"),
		notes = w.notes or {},
		unimplemented = w.unimplemented or {},
		blockedWaits = M.blockedWaits(w),
		simulated = w.now,
		cpu = w.cpu,
		real = os.clock() - self.t0,
		perf = self.perf,
		steadyAt = self.steadyAt,
	}
	report.ok = true
	for _, s in self.steps do
		if not s.ok then
			report.ok = false
		end
	end
	for _, s in self.sections do
		if not s.ok then
			report.ok = false
		end
	end
	return report
end

-- Une ligne par section : « [OK ] campagne/section — titre (n étapes, t simulé) » ou « [KO ] … : première cause ».
function Kit.print(campaignId: string, report, verbose: boolean?)
	local function clip(s: string, n: number): string
		s = string.gsub(s, "%s+", " ")
		return if #s > n then string.sub(s, 1, n) .. "…" else s
	end
	local bootKo = {}
	for _, s in report.boot do
		if not s.ok then
			table.insert(bootKo, s.name .. (if s.detail ~= "" then " — " .. s.detail else ""))
		end
	end
	print(
		("[%s] %s/démarrage — %d contrôle(s)%s"):format(
			if #bootKo == 0 then "OK " else "KO ",
			campaignId,
			#report.boot,
			if #bootKo > 0 then " : " .. clip(table.concat(bootKo, " | "), 400) else ""
		)
	)
	for _, sec in report.sections do
		local why = {}
		for _, s in sec.steps do
			if not s.ok then
				table.insert(why, s.name .. (if s.detail ~= "" then " — " .. s.detail else ""))
			end
		end
		for _, e in dedupe(sec.errors, "msg") do
			table.insert(why, ("erreur de script [%s] %s ×%d : %s"):format(e.peer, e.script, e.count, e.text))
		end
		for _, d in dedupe(sec.defects, "text") do
			table.insert(why, ("alerte [%s] ×%d : %s"):format(d.peer, d.count, d.text))
		end
		print(
			("[%s] %s/%s — %s (%d étapes, %.0f s simulées, %.0f s réelles)%s"):format(
				if sec.ok then "OK " else "KO ",
				campaignId,
				sec.id,
				sec.title,
				#sec.steps,
				sec.t1 - sec.t0,
				sec.real,
				if sec.ok then "" else " : " .. clip(table.concat(why, " | "), if verbose then 4000 else 600)
			)
		)
		if verbose then
			for _, s in sec.steps do
				print(("      [%s] t=%6.1f %s%s"):format(if s.ok then "ok" else "KO", s.t, s.name, if s.detail ~= "" then " — " .. clip(s.detail, 500) else ""))
			end
		end
	end
	if verbose then
		print(("  -- erreurs de script (%d distinctes)"):format(#report.errors))
		for _, e in report.errors do
			print(("  [%.1f][%s] %s ×%d : %s"):format(e.t, e.peer, e.script, e.count, e.text))
			if e.trace then
				print("      " .. string.gsub(tostring(e.trace), "\n", "\n      "))
			end
		end
		print(("  -- alertes (%d distinctes)"):format(#report.warnings))
		for _, e in report.warnings do
			if not string.find(e.text, "[DecorLoader]", 1, true) then
				print(("  [%.1f][%s] %s ×%d : %s"):format(e.t, e.peer, e.script, e.count, clip(e.text, 300)))
			end
		end
		print("  -- API appelée mais non émulée (résultat neutre)")
		for k, v in report.unimplemented do
			print("    ", k, v)
		end
		print("  -- notes de l'émulateur")
		for k, v in report.notes do
			print("    ", k, type(v) == "table" and (v.n or "") or v, type(v) == "table" and (v.example or "") or "")
		end
		if #report.blockedWaits > 0 then
			print("  -- WaitForChild bloqués : " .. table.concat(report.blockedWaits, " | "))
		end
	end
	print(("     %s : %.0f s simulées, %.0f s de calcul des scripts, %.0f s réelles"):format(campaignId, report.simulated, report.cpu, report.real))
end

Kit.Vector3 = Vector3
Kit.CFrame = CFrame
return Kit
