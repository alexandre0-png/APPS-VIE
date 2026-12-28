--!nocheck
-- Scénario d'exécution réelle : serveur vide, 1 joueur rejoint, attend 90 s simulées, marche au village, prend une remontée,
-- descend une piste, ouvre chaque écran, quitte. Retourne un rapport : erreurs, alertes, lignes [Monde], étapes, inventaires.
-- opts : { root = autre révision du jeu, wait = 90, steps = { walk, lift, descent, screens, leave } (tout par défaut), … options du monde }
local M = require("./world")
local roblox = require("@lune/roblox")
local E = M.E
local I = E.IMPL.Instance
local Vector3 = roblox.Vector3

local function P(inst)
	return rawget(inst, "_p")
end

local S = {}

-- Exécute f dans un thread du côté `peer` (les yields avancent le temps simulé). Retourne ok, résultat.
local function call(w, peer, f, maxSeconds: number?)
	local done, result = false, nil
	local co = w:newThread(function()
		result = table.pack(f())
		done = true
	end, { peer = peer })
	local before = #w.errors
	w:resume(co)
	w:runUntil(function()
		return done or #w.errors > before
	end, maxSeconds or 20)
	if done then
		return true, table.unpack(result, 1, result.n)
	end
	return false, if #w.errors > before then w.errors[#w.errors].msg else "délai dépassé"
end
S.call = call

local function child(inst, ...)
	local cur = inst
	for _, name in { ... } do
		cur = cur and I.FindFirstChild(cur, name)
	end
	return cur
end

local function dist2(a, b)
	local dx, dz = a.X - b.X, a.Z - b.Z
	return math.sqrt(dx * dx + dz * dz)
end

function S.run(opts)
	opts = opts or {}
	local want = opts.steps or { walk = true, lift = true, descent = true, screens = true, leave = true }
	local t0 = os.clock()
	local w = M.new(opts)
	local report = { world = w, steps = {}, monde = {}, problems = {} }
	local function step(name: string, ok: boolean, detail: string?)
		table.insert(report.steps, { name = name, ok = ok, detail = detail or "", t = w.now })
		if not ok then
			table.insert(report.problems, name .. " : " .. (detail or ""))
		end
	end

	M.start(w)
	local client = M.addPlayer(w, opts.userId or 1001, opts.name or "Testeur", opts.client or {})
	report.client = client
	local sp = client.player
	local server, cpeer = w.server, client.peer
	local sws, cws = server.services.Workspace, cpeer.services.Workspace
	w:run(opts.wait or 90)

	-- A. état après l'attente ---------------------------------------------------------------------------------------
	step("serveur : Workspace.TerrainReady", I.GetAttribute(sws, "TerrainReady") == true, tostring(I.GetAttribute(sws, "TerrainReady")))
	local stages = I.GetAttribute(sws, "WorldStages")
	local failed = {}
	for part in string.gmatch(tostring(stages or ""), "[^;]+") do
		if not string.find(part, "=ok", 1, true) then
			table.insert(failed, part)
		end
	end
	step("serveur : étapes de construction (WorldStages)", stages ~= nil and #failed == 0, if stages == nil then "attribut absent" else table.concat(failed, " ; "))

	for _, list in { w.prints, w.warnings } do
		for _, e in list do
			if string.find(e.text, "[Monde]", 1, true) then
				table.insert(report.monde, { t = e.t, peer = e.peer, text = e.text })
			end
		end
	end
	table.sort(report.monde, function(a, b)
		return a.t < b.t
	end)
	local sawServer, sawClient = false, false
	for _, l in report.monde do
		local found, expected = string.match(l.text, "trouvé (%d+) / attendu ≥ (%d+)")
		if string.find(l.text, "rapport du monde (serveur)", 1, true) then
			sawServer = true
		elseif string.find(l.text, "rapport du monde (client)", 1, true) then
			sawClient = true
		end
		if found and tonumber(found) < tonumber(expected) then
			local isDecor = string.find(l.text, "modèles de décor", 1, true) ~= nil
			-- LoadAsset échoue par défaut dans l'émulateur (pire cas) : le repli procédural est attendu, ce n'est pas un défaut.
			if not (isDecor and w.opts.loadAsset ~= "ok") then
				step("[Monde] " .. l.peer, false, l.text)
			end
		end
	end
	step("[Monde] rapport serveur émis", sawServer)
	step("[Monde] rapport client émis", sawClient)

	local char = P(sp).Character
	local pos = M.characterPosition(sp)
	step("joueur : personnage présent", char ~= nil and pos ~= nil)
	local spawnLoc = nil
	E.forDescendants(sws, function(d)
		if rawget(d, "_c") == "SpawnLocation" then
			spawnLoc = d
		end
	end)
	step("serveur : SpawnLocation présente", spawnLoc ~= nil)
	if pos and spawnLoc then
		local d = dist2(pos, E.partCF(spawnLoc).Position)
		step("joueur : au village (≤ 150 studs de la SpawnLocation)", d <= 150, ("%.0f studs, position %s"):format(d, tostring(pos)))
		local st = rawget(char, "_phys")
		step("joueur : posé sur le sol", st ~= nil and st.grounded == true, st and st.ground and E.fullName(st.ground) or "en chute")
	end
	local function clientParts(name)
		local f = I.FindFirstChild(cws, name)
		return f and M.countParts(f) or 0
	end
	for _, name in { "Village", "Lifts", "ForestLocal", "PolesLocal" } do
		step(("client : %s visible (pièces > 0)"):format(name), clientParts(name) > 0, tostring(clientParts(name)))
	end
	step("client : terrain sous le joueur", pos ~= nil and E.terrainHeight(cpeer, pos.X, pos.Z) ~= nil)
	local gui = child(cpeer.localPlayer, "PlayerGui")
	step("client : interface construite (PlayerGui non vide)", gui ~= nil and #rawget(gui, "_ch") > 0, gui and tostring(#rawget(gui, "_ch")) or "PlayerGui absent")
	local blocked = M.blockedWaits(w)
	step("aucun WaitForChild bloqué", #blocked == 0, table.concat(blocked, " | "))
	local loose = M.looseParts(server)
	step("serveur : aucune pièce non ancrée ni soudée (elle tomberait)", #loose == 0, #loose > 0 and (#loose .. " dont " .. E.fullName(loose[1])) or "")

	local Config = child(server.services.ReplicatedStorage, "Config")

	-- B. marche au village -----------------------------------------------------------------------------------------
	if want.walk and pos then
		local ok = true
		local detail = ""
		for _, off in { { 30, 0 }, { 30, 30 }, { -20, 30 }, { 0, 0 } } do
			local tx, tz = pos.X + off[1], pos.Z + off[2]
			if not M.walkTo(w, sp, tx, tz, 16, 30) then
				ok, detail = false, ("point (%d, %d) non atteint"):format(tx, tz)
				break
			end
		end
		local p2 = M.characterPosition(sp)
		if ok and p2 and math.abs(p2.Y - pos.Y) > 25 then
			ok, detail = false, ("altitude passée de %.0f à %.0f"):format(pos.Y, p2.Y)
		end
		step("marche au village", ok, detail)
	end

	-- C. remontée --------------------------------------------------------------------------------------------------
	local topPos = nil
	if want.lift and M.characterPosition(sp) then
		local here = M.characterPosition(sp)
		local okL, lifts = call(w, server, function()
			return E.require(server, child(Config, "Lifts")).list(false)
		end)
		local best, bestD = nil, math.huge
		if okL then
			for _, def in lifts do
				if def.enabled and not def.license and not def.anyLicense and not def.gateTrack then
					local d = dist2(here, Vector3.new(def.bottom.x, 0, def.bottom.z))
					if opts.lift == def.id then
						d = -1
					end
					if d < bestD then
						best, bestD = def, d
					end
				end
			end
		end
		if not best then
			step("remontée : choix", false, okL and "aucune remontée libre d'accès" or tostring(lifts))
		else
			local folder = child(sws, "Lifts", best.id)
			local pad = folder and I.FindFirstChild(folder, "StationBottom")
			local prompt = pad and I.FindFirstChildOfClass(pad, "ProximityPrompt")
			step(("remontée %s : gare basse et invite présentes côté serveur"):format(best.id), prompt ~= nil)
			if prompt then
				local padPos = E.partCF(pad).Position
				-- Accès : le serveur place le joueur près de la gare par son propre contrat (AntiExploit.reposition), puis marche jusqu'au socle.
				local okR, moved = call(w, server, function()
					local AE = E.require(server, child(server.services.ServerScriptService, "AntiExploit"))
					return AE.reposition(sp, roblox.CFrame.new(padPos.X + 9, padPos.Y + 4, padPos.Z + 2), "lift_board")
				end)
				step(("remontée %s : placement près de la gare (AntiExploit.reposition, %.0f studs)"):format(best.id, bestD), okR and moved == true, tostring(moved))
				w:run(2)
				local arrived = M.walkTo(w, sp, padPos.X + 3, padPos.Z + 1, 12, 20)
				local pNow = M.characterPosition(sp)
				step(("remontée %s : marche jusqu'au socle"):format(best.id), arrived, pNow and tostring(pNow) or "")
				w:run(1)
				local okT, why = M.triggerPrompt(w, sp, prompt)
				step(("remontée %s : invite « Monter » déclenchée"):format(best.id), okT, why)
				if okT then
					local top = Vector3.new(best.top.x, best.top.y, best.top.z)
					local length = (top - Vector3.new(best.bottom.x, best.bottom.y, best.bottom.z)).Magnitude
					local maxT = length / math.max(best.speed or 5, 1) + 60
					local reached = w:runUntil(function()
						local p = M.characterPosition(sp)
						return p ~= nil and dist2(p, top) < 40 and I.GetAttribute(sp, "OnLift") ~= true
					end, maxT)
					local p = M.characterPosition(sp)
					step(
						("remontée %s : arrivée en gare haute"):format(best.id),
						reached,
						p and ("à %.0f studs du sommet après %.0f s max, position %s"):format(dist2(p, top), maxT, tostring(p)) or "plus de personnage"
					)
					w:run(3)
					topPos = M.characterPosition(sp)
				end
			end
		end
	end

	-- D. descente --------------------------------------------------------------------------------------------------
	if want.descent and M.characterPosition(sp) then
		local here = M.characterPosition(sp)
		local okT, tracks = call(w, server, function()
			return E.require(server, child(Config, "Tracks")).list(false)
		end)
		local best, bestD = nil, math.huge
		if okT then
			for _, def in tracks do
				local a = def.trace and def.trace[1]
				if a and not def.park then
					local d = dist2(here, Vector3.new(a.x, 0, a.z))
					if opts.track == def.id then
						d = -1
					end
					if d < bestD then
						best, bestD = def, d
					end
				end
			end
		end
		if not best then
			step("descente : choix de piste", false, okT and "aucune piste" or tostring(tracks))
		else
			local folder = child(sws, "Tracks", best.id)
			step(("descente %s : piste construite (attribut Built)"):format(best.id), folder ~= nil and I.GetAttribute(folder, "Built") == true)
			local a = best.trace[1]
			local last = best.trace[#best.trace]
			-- Accès par le vrai chemin du jeu : le client demande « Aller au départ », le serveur décide et place.
			local before = #w.errors
			local warnBefore = #w.warnings
			local okF, errF = call(w, cpeer, function()
				local Remotes = E.require(cpeer, child(cpeer.services.ReplicatedStorage, "Remotes", "Client"))
				Remotes.get("RequestGoToStart"):FireServer(best.id)
			end)
			w:run(4)
			local p0 = M.characterPosition(sp)
			local dStart = p0 and dist2(p0, Vector3.new(a.x, 0, a.z)) or math.huge
			local routerErr = nil
			for i = warnBefore + 1, #w.warnings do
				if string.find(w.warnings[i].text, "gestionnaire en erreur", 1, true) then
					routerErr = w.warnings[i].text
				end
			end
			step(("descente %s : RequestGoToStart traité sans erreur côté serveur"):format(best.id), routerErr == nil, routerErr)
			step(
				("descente %s : « Aller au départ » place le joueur au départ"):format(best.id),
				okF and dStart < 80,
				if not okF then tostring(errF) else ("à %.0f studs du départ, position %s"):format(dStart, tostring(p0))
			)
			if p0 and dStart < 80 then
				-- Glisse réelle : la touche « avancer » tenue, c'est la physique de GlisseClient qui descend (aucune position imposée).
				-- Le départ est une aire à pied (zone sans glisse) : le joueur fait quelques pas vers le tracé, puis la glisse prend la main.
				-- Marche droit dans l'axe de la piste (pas en travers : voir « talus » dans docs/EXECUTION-REELLE.md).
				local b = best.trace[2]
				local ax, az = b.x - a.x, b.z - a.z
				local an = math.max(math.sqrt(ax * ax + az * az), 1e-3)
				M.walkTo(w, sp, p0.X + ax / an * 60, p0.Z + az / an * 60, 16, 6)
				p0 = M.characterPosition(sp) or p0
				M.setKey(client, "W", true)
				local minGap, maxGap, lost = math.huge, -math.huge, false
				local worst = ""
				local tEnd = w.now + (opts.descentSeconds or 45)
				while w.now < tEnd do
					w:run(0.5)
					local p = M.characterPosition(sp)
					if not p then
						lost = true
						break
					end
					-- sol à la verticale du joueur (rayon tiré 6 studs au-dessus de la tête) ; aucun sol dessous = chute dans le vide
					local h = M.groundAt(w, p.X, p.Z, p.Y + 6, { P(sp).Character })
					local gap = if h then (p.Y - E.HIP) - h else 9999
					if (gap < -6 or gap > 40) and #worst < 900 then
						worst ..= ("\n        t=%.1f %s sol=%s solClient=%s"):format(w.now, tostring(p), tostring(h), tostring(E.terrainHeight(cpeer, p.X, p.Z)))
					end
					minGap, maxGap = math.min(minGap, gap), math.max(maxGap, gap)
				end
				M.setKey(client, "W", false)
				local p1 = M.characterPosition(sp)
				local run = p1 and dist2(p1, p0) or 0
				step(
					("descente %s : la glisse avance (≥ 60 studs en %d s)"):format(best.id, opts.descentSeconds or 45),
					not lost and run >= 60,
					p1 and ("%.0f studs parcourus, altitude %.0f → %.0f"):format(run, p0.Y, p1.Y) or "plus de personnage"
				)
				step(("descente %s : le joueur descend"):format(best.id), p1 ~= nil and p1.Y < p0.Y - 3, p1 and ("%.1f → %.1f"):format(p0.Y, p1.Y) or "")
				step(
					("descente %s : reste au contact du terrain (ni sous le sol, ni en l'air)"):format(best.id),
					minGap > -6 and maxGap < 40,
					("écart au sol de %.1f à %.1f studs ; extrême : %s"):format(minGap, maxGap, worst)
				)
				local flagged = {}
				for i = warnBefore + 1, #w.warnings do
					local t = w.warnings[i].text
					if string.find(t, "AntiExploit", 1, true) or string.find(t, "infraction", 1, true) then
						table.insert(flagged, t)
					end
				end
				step(("descente %s : aucune alerte AntiExploit sur un joueur honnête"):format(best.id), #flagged == 0, flagged[1] or "")
			end
			w:run(5)
			step(("descente %s : aucune erreur de script pendant la descente"):format(best.id), #w.errors == before, #w.errors > before and w.errors[#w.errors].msg or "")
			local _ = last
		end
	end

	-- E. écrans ----------------------------------------------------------------------------------------------------
	if want.screens then
		local cConfig = child(cpeer.services.ReplicatedStorage, "Config")
		local ps = child(cpeer.localPlayer, "PlayerScripts")
		local uiModule = ps and I.FindFirstChild(ps, "UIController")
		local okU, UIC, UI = call(w, cpeer, function()
			return E.require(cpeer, uiModule), E.require(cpeer, child(cConfig, "UI"))
		end)
		if not okU then
			step("écrans : UIController chargé", false, tostring(UIC))
		else
			local clicks = 0
			for _, entry in UI.Menu.Screens do
				local before = #w.errors
				local okO, errO = call(w, cpeer, function()
					UIC.openMenu(entry.id)
				end)
				w:run(0.6)
				local menuGui = gui and I.FindFirstChild(gui, "SkiMenu")
				local buttons = {}
				if menuGui then
					E.forDescendants(menuGui, function(d)
						if E.isA(d, "GuiButton") and P(d).Name ~= "OpenMenu" then
							table.insert(buttons, d)
						end
					end)
				end
				for _, b in buttons do
					if rawget(b, "_par") and P(b).Visible ~= false and P(b).Active ~= false then
						M.click(w, b)
						clicks += 1
						w:run(0.05)
						-- un clic peut fermer le menu ou changer d'écran : on y revient
						call(w, cpeer, function()
							UIC.openMenu(entry.id)
						end)
					end
				end
				w:run(0.4)
				call(w, cpeer, function()
					UIC.closeMenu()
				end)
				w:run(0.3)
				local errs = {}
				for i = before + 1, #w.errors do
					table.insert(errs, w.errors[i].msg)
				end
				step(("écran « %s » : ouverture, %d bouton(s) cliqué(s), fermeture"):format(entry.id, #buttons), okO and #errs == 0, if not okO then tostring(errO) else table.concat(errs, " | "))
			end
			report.clicks = clicks
		end
	end

	-- F. départ du joueur et fermeture du serveur -------------------------------------------------------------------
	if want.leave then
		local before = #w.errors
		M.removePlayer(w, sp)
		w:run(5)
		M.close(w)
		step("départ du joueur et BindToClose sans erreur", #w.errors == before, #w.errors > before and w.errors[#w.errors].msg or "")
	end

	-- Synthèse --------------------------------------------------------------------------------------------------------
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
	report.errors = dedupe(w.errors, "msg")
	report.warnings = dedupe(w.warnings, "text")
	report.notes = w.notes or {}
	report.unimplemented = w.unimplemented or {}
	report.blockedWaits = M.blockedWaits(w)
	report.longResumes = w.longResumes
	report.cpu = w.cpu
	report.real = os.clock() - t0
	report.simulated = w.now
	report.inventory = {}
	for _, c in rawget(sws, "_ch") do
		local name = P(c).Name
		local cc = I.FindFirstChild(cws, name)
		table.insert(report.inventory, { name = name, class = rawget(c, "_c"), server = M.countParts(c), client = cc and M.countParts(cc) or -1 })
	end
	for _, c in rawget(cws, "_ch") do
		if not I.FindFirstChild(sws, P(c).Name) then
			table.insert(report.inventory, { name = P(c).Name, class = rawget(c, "_c"), server = -1, client = M.countParts(c) })
		end
	end
	for _, e in report.warnings do
		if string.find(e.text, "gestionnaire en erreur", 1, true) or string.find(e.text, "en échec", 1, true) then
			table.insert(report.problems, "alerte de défaut : " .. string.sub(e.text, 1, 300))
		end
	end
	if #report.errors > 0 then
		table.insert(report.problems, 1, #report.errors .. " erreur(s) de script distincte(s)")
	end
	return report
end

function S.print(report, verbose: boolean?)
	print(("== exécution émulée : %.0f s simulées, %.0f s de calcul des scripts, %.0f s réelles"):format(report.simulated, report.cpu, report.real))
	print("-- étapes")
	for _, s in report.steps do
		print(("  [%s] t=%6.1f  %s%s"):format(if s.ok then "OK " else "KO ", s.t, s.name, if s.detail ~= "" and (verbose or not s.ok) then " — " .. s.detail else ""))
	end
	print(("-- erreurs de script (%d distinctes)"):format(#report.errors))
	for _, e in report.errors do
		print(("  [%.1f][%s] %s ×%d : %s"):format(e.t, e.peer, e.script, e.count, e.text))
		if verbose and e.trace then
			print("      " .. string.gsub(tostring(e.trace), "\n", "\n      "))
		end
	end
	print(("-- alertes (%d distinctes)"):format(#report.warnings))
	for _, e in report.warnings do
		if verbose or not string.find(e.text, "[DecorLoader]", 1, true) then
			print(("  [%.1f][%s] %s ×%d : %s"):format(e.t, e.peer, e.script, e.count, string.sub(e.text, 1, 300)))
		end
	end
	print("-- rapport [Monde]")
	for _, l in report.monde do
		print(("  [%.1f][%s] %s"):format(l.t, l.peer, string.sub(l.text, 1, 260)))
	end
	print("-- notes de l'émulateur (comportements Roblox à risque rencontrés)")
	for k, v in report.notes do
		print("  ", k, type(v) == "table" and (v.n or "") or v, type(v) == "table" and (v.example or v.detail or "") or "")
	end
	print("-- API appelée mais non émulée (résultat neutre)")
	for k, v in report.unimplemented do
		print("  ", k, v)
	end
	print("-- Workspace : pièces serveur / client")
	for _, r in report.inventory do
		print(("  %-22s %-8s serveur %6s | client %6s"):format(r.name, r.class, r.server >= 0 and tostring(r.server) or "—", r.client >= 0 and tostring(r.client) or "ABSENT"))
	end
	print(("-- %d problème(s)"):format(#report.problems))
	for _, p in report.problems do
		print("  ✗ " .. p)
	end
end

return S
