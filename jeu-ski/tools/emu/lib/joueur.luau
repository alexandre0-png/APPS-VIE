--!nocheck
-- Aides du domaine « joueur » pour les campagnes de l'émulateur : périphériques (clavier-souris, tactile, manette), audit de
-- l'interface (bouton hors écran, recouvert, cible tactile trop petite), pose du personnage, et TRACE DES ÉCRITURES
-- d'animation (qui écrit Motor6D.Transform / C0 / C1 et HumanoidRootPart.CFrame, image par image).
-- Rien ici n'agit à la place du joueur : les appuis passent par le périphérique émulé (tools/emu/services.luau, E.Input).
local roblox = require("@lune/roblox")
local Kit = require("../kit")
local E, I, P, M = Kit.E, Kit.I, Kit.P, Kit.M
local Vector2, Vector3 = roblox.Vector2, roblox.Vector3

local J = {}

-- Mise au point : EMU_SECTIONS="figures,retour" ne lance que ces sections d'une campagne (toutes par défaut).
local process = require("@lune/process")
function J.want(id: string): boolean
	local only = process.env.EMU_SECTIONS
	if only == nil or only == "" then
		return true
	end
	for name in string.gmatch(only, "[^,]+") do
		if name == id then
			return true
		end
	end
	return false
end
function J.section(ctx, id: string, title: string, fn)
	if J.want(id) then
		ctx:section(id, title, fn)
	end
end

----------------------------------------------------------------------------------------------------------------------
-- Périphériques
----------------------------------------------------------------------------------------------------------------------
J.PROFILES = {
	clavier = { label = "clavier-souris 1280×720", copts = { viewport = Vector2.new(1280, 720) } },
	tel_portrait = { label = "tactile 390×844", copts = { touch = true, keyboard = false, viewport = Vector2.new(390, 844), safeInset = { 0, 47, 0, 34 } } },
	tel_paysage = { label = "tactile 800×360", copts = { touch = true, keyboard = false, viewport = Vector2.new(800, 360), safeInset = { 44, 0, 44, 21 } } },
	manette = { label = "manette 1280×720", copts = { gamepad = true, viewport = Vector2.new(1280, 720) } },
}

function J.key(pl, keyName: string, down: boolean)
	return E.Input.key(pl.peer, keyName, down)
end
function J.keyTap(ctx, pl, keyName: string, hold: number?)
	E.Input.key(pl.peer, keyName, true)
	ctx:run(hold or 0.1)
	E.Input.key(pl.peer, keyName, false)
end
function J.pad(pl, button: string, down: boolean)
	return E.Input.padButton(pl.peer, button, down)
end
function J.padTap(ctx, pl, button: string, hold: number?)
	E.Input.padButton(pl.peer, button, true)
	ctx:run(hold or 0.1)
	E.Input.padButton(pl.peer, button, false)
end
function J.stick(pl, name: string, x: number, y: number)
	E.Input.padStick(pl.peer, name, x, y)
end
function J.trigger(pl, name: string, z: number)
	E.Input.padTrigger(pl.peer, name, z)
end
function J.tap(pl, x: number, y: number)
	return E.Input.tap(pl.peer, x, y)
end

local function center(inst, memo)
	local x, y, w, h = E.Layout.clipped(inst, memo)
	return x + w / 2, y + h / 2, w, h
end
J.center = center

-- Appuie sur un bouton d'interface PAR LE PÉRIPHÉRIQUE du joueur : doigt au centre (tactile), clic de souris (clavier-souris),
-- sélection puis bouton A (manette seule). Retourne vrai si le bouton a bien reçu l'appui, sinon faux et la raison
-- (masqué, hors écran, recouvert par un autre objet).
function J.press(ctx, pl, button, how: string?): (boolean, string?)
	if not button or rawget(button, "_destroyed") then
		return false, "bouton absent"
	end
	if not E.Layout.shown(button) then
		return false, "bouton masqué"
	end
	local peer = pl.peer
	how = how or (if peer.touch and not peer.keyboard then "touch" elseif peer.keyboard then "mouse" else "pad")
	if how == "pad" then
		if P(button).Selectable == false then
			return false, "bouton non sélectionnable à la manette"
		end
		peer:service("GuiService").SelectedObject = button
		E.Input.padButton(peer, "ButtonA", true)
		ctx:run(0.05)
		E.Input.padButton(peer, "ButtonA", false)
		return true
	end
	local x, y, w, h = center(button)
	if w <= 0 or h <= 0 then
		return false, ("hors écran ou entièrement découpé (rectangle %s)"):format(J.rectText(button))
	end
	local top = E.guiAt(peer, x, y)
	if top ~= button then
		-- un enfant du bouton qui prend l'appui à sa place n'est pas un recouvrement si c'est un simple décor inactif
		return false, ("recouvert en (%.0f, %.0f) par %s"):format(x, y, top and E.fullName(top) or "rien (le bouton ne prend pas l'appui)")
	end
	if how == "touch" then
		E.Input.tap(peer, x, y)
	else
		E.Input.mouseClick(peer, x, y)
	end
	return true
end

function J.rectText(inst): string
	local r = E.Layout.rectOf(inst)
	return ("x=%.0f y=%.0f l=%.0f h=%.0f"):format(r[1], r[2], r[3], r[4])
end

----------------------------------------------------------------------------------------------------------------------
-- Audit de l'interface affichée
----------------------------------------------------------------------------------------------------------------------
-- Parcourt les boutons affichés du PlayerGui (ou de `under`). Retourne { buttons, offscreen, small, covered } :
--   offscreen : moins de la moitié du bouton est visible à l'écran, sans ancêtre défilant qui permette d'y accéder ;
--   small     : cible de moins de `minTarget` pixels dans une dimension (profils tactiles) ;
--   covered   : le centre visible du bouton ne reçoit pas l'appui (un autre objet actif est dessus).
function J.audit(ctx, pl, under, minTarget: number?)
	local peer = pl.peer
	local memo = E.Layout.newMemo()
	local out = { buttons = 0, offscreen = {}, small = {}, covered = {} }
	local root = under or ctx:gui(pl)
	if not root then
		return out
	end
	E.forDescendants(root, function(d)
		if not E.isA(d, "GuiButton") or not E.Layout.shown(d) or P(d).Active == false then
			return
		end
		if rawget(d, "_ci").members.Interactable and d.Interactable == false then
			return
		end
		out.buttons += 1
		local r = E.Layout.rectOf(d, memo)
		local x, y, w, h, scroller = E.Layout.clipped(d, memo)
		local area, seen = r[3] * r[4], math.max(w, 0) * math.max(h, 0)
		local name = E.fullName(d)
		if area <= 0 then
			table.insert(out.offscreen, ("%s : taille nulle (%s)"):format(name, J.rectText(d)))
			return
		end
		if seen < area * 0.5 then
			if not scroller then
				table.insert(out.offscreen, ("%s : %.0f %% visible (%s)"):format(name, seen / area * 100, J.rectText(d)))
			end
			return
		end
		if minTarget and math.min(r[3], r[4]) < minTarget - 0.5 then
			table.insert(out.small, ("%s : %.0f × %.0f px"):format(name, r[3], r[4]))
		end
		local top = E.guiAt(peer, x + w / 2, y + h / 2, memo)
		if top ~= d then
			local inside = false
			local cur = top
			while cur do
				if cur == d then
					inside = true
					break
				end
				cur = rawget(cur, "_par")
			end
			if not inside then
				table.insert(out.covered, ("%s : recouvert par %s"):format(name, top and E.fullName(top) or "rien"))
			end
		end
	end)
	return out
end

function J.short(list, n: number?): string
	local out = {}
	for i = 1, math.min(#list, n or 4) do
		out[i] = list[i]
	end
	if #list > #out then
		table.insert(out, ("… (%d au total)"):format(#list))
	end
	return table.concat(out, " | ")
end

----------------------------------------------------------------------------------------------------------------------
-- Pose du personnage (copie du client propriétaire, articulations résolues par l'émulateur)
----------------------------------------------------------------------------------------------------------------------
local function finiteCF(cf): boolean
	local c = { cf:GetComponents() }
	for i = 1, 12 do
		local v = c[i]
		if v ~= v or v == math.huge or v == -math.huge then
			return false
		end
	end
	return true
end

-- Défauts détectables d'une pose : valeur non finie, rotation dégénérée (non orthonormée), pièce à plus de `maxReach` studs
-- de la racine, articulation sans pièce. Retourne la liste des défauts (vide = rien de détectable).
function J.poseDefects(ctx, pl, maxReach: number?)
	local out = {}
	local schar = ctx:character(pl)
	local char = schar and pl.client.map[schar]
	if not char then
		return { "pas de personnage chez le client" }
	end
	local root = I.FindFirstChild(char, "HumanoidRootPart")
	if not root then
		return { "pas de HumanoidRootPart" }
	end
	local rcf = P(root).CFrame
	if not finiteCF(rcf) then
		table.insert(out, "HumanoidRootPart.CFrame non fini")
		return out
	end
	E.forDescendants(char, function(d)
		if E.isA(d, "BasePart") then
			local cf = P(d).CFrame
			if not finiteCF(cf) then
				table.insert(out, P(d).Name .. " : CFrame non fini")
			else
				local dist = (cf.Position - rcf.Position).Magnitude
				if dist > (maxReach or 9) then
					table.insert(out, ("%s : à %.1f studs de la racine"):format(P(d).Name, dist))
				end
				local x, y, z = cf.XVector, cf.YVector, cf.ZVector
				if math.abs(x.Magnitude - 1) > 0.02 or math.abs(y.Magnitude - 1) > 0.02 or math.abs(z.Magnitude - 1) > 0.02 or math.abs(x:Dot(y)) > 0.02 then
					table.insert(out, P(d).Name .. " : rotation dégénérée")
				end
			end
		elseif rawget(d, "_c") == "Motor6D" or rawget(d, "_c") == "AnimationConstraint" then
			local t = P(d).Transform
			if t and not finiteCF(t) then
				table.insert(out, P(d).Name .. " : Transform non fini")
			elseif t and t.Position.Magnitude > 6 then
				table.insert(out, ("%s : Transform décalé de %.1f studs"):format(P(d).Name, t.Position.Magnitude))
			end
			if not P(d).Part0 or not P(d).Part1 then
				table.insert(out, P(d).Name .. " : articulation sans Part0 / Part1")
			end
		end
	end)
	return out
end

-- Angle (degrés) entre le haut de la tête et le haut du buste, chez le client propriétaire. Une tête couchée sur l'épaule
-- (rotation appliquée dans le mauvais repère d'articulation) donne un angle élevé.
function J.headTilt(ctx, pl): (number, string?)
	local schar = ctx:character(pl)
	local char = schar and pl.client.map[schar]
	if not char then
		return 0, "pas de personnage"
	end
	local head = I.FindFirstChild(char, "Head")
	local torso = I.FindFirstChild(char, "UpperTorso") or I.FindFirstChild(char, "Torso")
	if not head or not torso then
		return 0, "tête ou buste absent"
	end
	local dot = math.clamp(P(head).CFrame.UpVector:Dot(P(torso).CFrame.UpVector), -1, 1)
	return math.deg(math.acos(dot)), nil
end

-- Plus grand écart à l'identité des Transform du personnage (0 = pose de repos partout). Sert à vérifier un rendu propre.
function J.maxTransform(ctx, pl): (number, string?)
	local schar = ctx:character(pl)
	local char = schar and pl.client.map[schar]
	local worst, name = 0, nil
	if char then
		E.forDescendants(char, function(d)
			if rawget(d, "_c") == "Motor6D" or rawget(d, "_c") == "AnimationConstraint" then
				local t = P(d).Transform
				if t then
					local _, angle = t:ToAxisAngle()
					local dev = math.abs(angle) + t.Position.Magnitude
					if dev > worst then
						worst, name = dev, P(d).Name
					end
				end
			end
		end)
	end
	return worst, name
end

----------------------------------------------------------------------------------------------------------------------
-- Trace des écritures d'animation
----------------------------------------------------------------------------------------------------------------------
-- J.trace(ctx) installe, une fois, un compteur sur les écritures de Motor6D.Transform / C0 / C1 et de HumanoidRootPart.CFrame
-- (et Position / Orientation) des personnages. Pour chaque image et chaque côté (serveur, chaque client), il retient QUEL
-- module a écrit quelle propriété de quelle articulation. Deux modules différents sur la même propriété de la même instance
-- dans la même image = « double écriture ».
-- Module qui écrit, avec ses appelants : « AnimBinding ← AnimActor ← FootAnim ». Plusieurs systèmes écrivent par le même
-- module (AnimBinding) : sans la chaîne d'appel, deux systèmes qui se marchent dessus passeraient pour un seul écrivain.
local function writerOf(): string
	local chain, last = nil, nil
	local count = 0
	for level = 3, 30 do
		local src = debug.info(level, "s")
		if src == nil then
			break
		end
		if not string.find(src, "emu", 1, true) and not string.find(src, "run_campaign", 1, true) and src ~= "[C]" then
			local name = string.match(src, '([^%."]+)"%]$') or src
			if name ~= last then
				chain = if chain then chain .. " ← " .. name else name
				last = name
				count += 1
				if count >= 3 then
					break
				end
			end
		end
	end
	return chain or "(émulateur)"
end

function J.trace(ctx)
	if ctx._trace then
		return ctx._trace
	end
	local w = ctx.w
	local T = {
		on = true,
		frame = {}, -- [peer] = { t, keys = { [inst] = { [prop] = { [writer] = n } } } }
		totals = {}, -- [peerName] = { [writer .. " → " .. prop] = n }
		doubles = {}, -- [peerName .. " : " .. joint.prop .. " : A + B"] = { n, first = t, differ = n }
		samples = {},
		frames = 0,
	}
	ctx._trace = T
	local function peerName(peer)
		return if peer.kind == "server" then "serveur" else (peer.localPlayer and P(peer.localPlayer).Name or "client")
	end
	local function flush(peer, f)
		local pn = peerName(peer)
		for inst, props in f.keys do
			for prop, rec in props do
				local names = rec.seq
				if #names >= 2 then
					local key = ("%s : %s.%s : %s"):format(pn, rec.label, prop, table.concat(names, " puis "))
					local d = T.doubles[key]
					if not d then
						d = { n = 0, first = f.t, differ = 0, gap = 0 }
						T.doubles[key] = d
					end
					d.n += 1
					if rec.differ then
						d.differ += 1
					end
					d.gap = math.max(d.gap, rec.gap or 0)
				end
			end
		end
	end
	local function record(self, prop: string, v)
		if not T.on then
			return
		end
		local peer = rawget(self, "_peer")
		local wr = writerOf()
		if wr == "(émulateur)" then
			return
		end
		local f = T.frame[peer]
		if not f or f.t ~= w.now then
			if f then
				flush(peer, f)
			end
			f = { t = w.now, keys = {} }
			T.frame[peer] = f
			T.frames += 1
		end
		local props = f.keys[self]
		if not props then
			props = {}
			f.keys[self] = props
		end
		local rec = props[prop]
		if not rec then
			local par = rawget(self, "_par")
			local model = par and rawget(par, "_par")
			local owner = if par and rawget(par, "_c") == "Model" then P(par).Name elseif model and rawget(model, "_c") == "Model" then P(model).Name else "?"
			rec = { by = {}, seq = {}, label = owner .. "/" .. P(self).Name, last = nil }
			props[prop] = rec
		end
		if rec.last ~= nil and rec.lastBy ~= wr and rec.last ~= v then
			rec.differ = true
			-- ampleur du désaccord : distance (studs) + angle (rad) entre les deux valeurs
			local okG, gap = pcall(function()
				local rel = rec.last:ToObjectSpace(v)
				local _, angle = rel:ToAxisAngle()
				return rel.Position.Magnitude + math.abs(angle)
			end)
			if okG and gap > (rec.gap or 0) then
				rec.gap = gap
			end
		end
		if rec.lastBy ~= wr and #rec.seq < 6 then
			table.insert(rec.seq, wr) -- ordre des écrivains dans l'image : « A puis B » (le dernier impose sa valeur)
		end
		rec.last, rec.lastBy = v, wr
		rec.by[wr] = (rec.by[wr] or 0) + 1
		local pn = peerName(peer)
		local tot = T.totals[pn]
		if not tot then
			tot = {}
			T.totals[pn] = tot
		end
		local k = wr .. " → " .. (if prop == "Transform" or prop == "C0" or prop == "C1" then "Motor6D." .. prop else "HumanoidRootPart." .. prop)
		tot[k] = (tot[k] or 0) + 1
	end
	for _, prop in { "Transform", "C0", "C1" } do
		local prev = E.SET[prop]
		E.SET[prop] = function(self, v)
			local cls = rawget(self, "_c")
			if cls == "Motor6D" or cls == "AnimationConstraint" or cls == "Weld" then
				record(self, prop, v)
			end
			if prev then
				return prev(self, v)
			end
			return false
		end
	end
	for _, prop in { "CFrame", "Position", "Orientation" } do
		local prev = E.SET[prop]
		E.SET[prop] = function(self, v)
			if rawget(self, "_p").Name == "HumanoidRootPart" then
				record(self, prop, v)
			end
			if prev then
				return prev(self, v)
			end
			return false
		end
	end
	return T
end

-- Remet les compteurs à zéro (début d'une section).
function J.traceReset(ctx)
	local T = J.trace(ctx)
	T.frame, T.totals, T.doubles, T.frames = {}, {}, {}, 0
	return T
end

-- Doubles écritures relevées depuis la dernière remise à zéro : lignes triées (les plus fréquentes d'abord).
-- filter(key) → faux pour écarter une ligne. onlyDiffer : ne garder que celles où les deux modules ont écrit des valeurs
-- différentes (un module qui remet à zéro puis un autre qui pose : la valeur finale dépend de l'ordre).
function J.traceDoubles(ctx, filter, onlyDiffer: boolean?)
	local T = J.trace(ctx)
	for peer, f in T.frame do
		if f.t ~= ctx.w.now then
			-- image terminée, pas encore comptée
			T.frame[peer] = nil
			local pn = if peer.kind == "server" then "serveur" else (peer.localPlayer and P(peer.localPlayer).Name or "client")
			for inst, props in f.keys do
				for prop, rec in props do
					local names = rec.seq
					if #names >= 2 then
						local key = ("%s : %s.%s : %s"):format(pn, rec.label, prop, table.concat(names, " puis "))
						local d = T.doubles[key] or { n = 0, first = f.t, differ = 0, gap = 0 }
						T.doubles[key] = d
						d.n += 1
						if rec.differ then
							d.differ += 1
						end
						d.gap = math.max(d.gap, rec.gap or 0)
					end
				end
			end
		end
	end
	local rows = {}
	for key, d in T.doubles do
		if (not filter or filter(key)) and (not onlyDiffer or d.differ > 0) then
			table.insert(rows, { key = key, n = d.n, differ = d.differ, first = d.first, gap = d.gap })
		end
	end
	table.sort(rows, function(a, b)
		if a.n ~= b.n then
			return a.n > b.n
		end
		return a.key < b.key
	end)
	local lines = {}
	for _, r in rows do
		table.insert(lines, ("%s — %d image(s), dont %d à valeurs différentes (écart max %.2f studs+rad), première à t=%.2f"):format(r.key, r.n, r.differ, r.gap or 0, r.first))
	end
	return lines, rows
end

-- Qui a écrit quoi, par côté : { "Alice : GlisseAnimLink → Motor6D.Transform ×1234", … }
function J.traceTotals(ctx, peerLabel: string?)
	local T = J.trace(ctx)
	local lines = {}
	for pn, tot in T.totals do
		if not peerLabel or pn == peerLabel then
			for k, n in tot do
				table.insert(lines, ("%s : %s ×%d"):format(pn, k, n))
			end
		end
	end
	table.sort(lines)
	return lines
end

----------------------------------------------------------------------------------------------------------------------
-- Parcours du jeu (lecture des configurations du serveur, accès par les vraies remotes)
----------------------------------------------------------------------------------------------------------------------
function J.tracks(ctx)
	return ctx:smod("ReplicatedStorage", "Config", "Tracks").list(false)
end

-- Piste de descente la plus proche du point donné (hors snowpark), ou celle dont l'id est demandé.
function J.pickTrack(ctx, near, id: string?, park: boolean?)
	local best, bestD = nil, math.huge
	for _, def in J.tracks(ctx) do
		local a = def.trace and def.trace[1]
		if a and (def.park ~= nil) == (park == true) then
			local d = if id == def.id then -1 elseif near then Kit.dist2(near, Vector3.new(a.x, 0, a.z)) else 0
			if d < bestD then
				best, bestD = def, d
			end
		end
	end
	return best
end

-- « Aller au départ » par la vraie remote, puis quelques pas dans l'axe de la piste (l'aire de départ est une zone à pied).
-- Le jeu n'accepte la demande que près de l'arrivée d'une remontée qui dessert le départ (Config/GoToStart) : si le joueur
-- n'y est pas, il y est d'abord placé par le contrat du serveur (comme s'il venait de prendre cette remontée).
-- Retourne vrai, nil, position de départ si le joueur est au départ ; sinon faux et la raison donnée par le serveur.
function J.goToStart(ctx, pl, def, steps: number?): (boolean, string?)
	local a, b = def.trace[1], def.trace[2]
	local start = Vector3.new(a.x, a.y or 0, a.z)
	pl._goLog = pl._goLog or ctx:listen(pl, "GoToStartResult")
	local rules = ctx:smod("ReplicatedStorage", "Config", "GoToStart")
	local function near(): boolean
		local p = ctx:pos(pl)
		return p ~= nil and Kit.dist2(p, start) <= 80
	end
	local reason = nil
	for attempt = 1, 2 do
		-- délai entre deux demandes (Config/GoToStart.cooldownSeconds)
		local wait = (pl._goAt or -math.huge) + rules.cooldownSeconds + 0.5 - ctx.w.now
		if wait > 0 then
			ctx:run(wait)
		end
		local n = #pl._goLog
		pl._goAt = ctx.w.now
		ctx:fire(pl, "RequestGoToStart", def.id)
		ctx:waitFor(function()
			return #pl._goLog > n
		end, 4)
		ctx:run(1.5)
		local res = pl._goLog[#pl._goLog]
		if #pl._goLog > n and res.args[1] == true and near() then
			reason = nil
			break
		end
		reason = if #pl._goLog > n then tostring(res.args[2]) else "aucune réponse"
		if attempt == 1 then
			-- arrivée de la remontée ouverte la plus proche du départ, sur le même plateau
			local best, bestD = nil, math.huge
			for _, lift in ctx:smod("ReplicatedStorage", "Config", "Lifts").list(false) do
				if lift.enabled then
					local d = Kit.dist2(Vector3.new(lift.top.x, 0, lift.top.z), start)
					if d < bestD and d <= rules.serveMaxDistance then
						best, bestD = lift, d
					end
				end
			end
			if not best then
				return false, reason .. " (aucune remontée ne dessert ce départ)"
			end
			-- délai entre deux demandes écoulé AVANT le placement : la pente emporterait le joueur hors de l'aire pendant l'attente
			local rest = pl._goAt + rules.cooldownSeconds - 1 - ctx.w.now
			if rest > 0 then
				ctx:run(rest)
			end
			ctx:place(pl, best.top.x, best.top.y + 4, best.top.z, "lift_exit")
			if process.env.EMU_DEBUG_GO then
				for _ = 1, 12 do
					ctx:run(0.25)
					local sc, cc = pl.sp.Character, ctx:character(pl)
					local sr, cr = sc and I.FindFirstChild(sc, "HumanoidRootPart"), cc and I.FindFirstChild(cc, "HumanoidRootPart")
					print(
						("       [aller] t=%.2f serveur %s client %s glisse %s"):format(
							ctx.w.now,
							tostring(sr and E.partCF(sr).Position),
							tostring(cr and E.partCF(cr).Position),
							tostring(I.GetAttribute(pl.peer.localPlayer, "Ski_Riding"))
						)
					)
				end
			end
			ctx:run(1.5)
		end
	end
	if reason then
		return false, reason
	end
	local p0 = ctx:pos(pl)
	local startPos = p0
	local ax, az = b.x - a.x, b.z - a.z
	local an = math.max(math.sqrt(ax * ax + az * az), 1e-3)
	M.walkTo(ctx.w, pl.sp, p0.X + ax / an * (steps or 60), p0.Z + az / an * (steps or 60), 16, 6)
	return true, nil, startPos
end

-- Mise en état d'un profil plus avancé (niveau requis par une licence) : versements d'XP par le contrat serveur de l'économie
-- (Economy.grant, raison « mission », identifiants uniques), jusqu'à ce que la piste soit accessible. Ce n'est PAS une action
-- du joueur : c'est l'équivalent d'un profil déjà progressé. Retourne vrai si la piste est accessible.
function J.unlockTrack(ctx, pl, trackId: string): boolean
	local Economy = ctx:smod("ServerScriptService", "Economy")
	local Progression = ctx:smod("ServerScriptService", "Progression")
	for i = 1, 80 do
		local ok, res = ctx:onServer(function()
			return Progression.canEnterTrack(pl.sp, trackId)
		end)
		if ok and type(res) == "table" and res.ok then
			return true
		end
		ctx:onServer(function()
			return Economy.grant(pl.sp, "mission:emu_profil_" .. i, { xp = 400 }, { txId = ("emu:%d:%d:%d"):format(pl.userId, i, math.floor(ctx.w.now * 30)) })
		end)
	end
	return false
end

-- Pièces de départ pour un scénario d'achat (même contrat serveur, mêmes réserves). Retourne le solde de pièces.
function J.giveCoins(ctx, pl, coins: number): number
	local Economy = ctx:smod("ServerScriptService", "Economy")
	for i = 1, 60 do
		local _, bal = ctx:onServer(function()
			return Economy.getBalance(pl.sp)
		end)
		if type(bal) == "table" and (bal.coins or 0) >= coins then
			return bal.coins
		end
		ctx:onServer(function()
			return Economy.grant(pl.sp, "mission:emu_pieces_" .. i, { coins = 2000 }, { txId = ("emuc:%d:%d:%d"):format(pl.userId, i, math.floor(ctx.w.now * 30)) })
		end)
	end
	local _, bal = ctx:onServer(function()
		return Economy.getBalance(pl.sp)
	end)
	return type(bal) == "table" and bal.coins or 0
end

-- Écart vertical entre les pieds du joueur et le sol (négatif = sous le sol), ou nil sans sol.
function J.groundGap(ctx, pl): number?
	local p = ctx:pos(pl)
	if not p then
		return nil
	end
	local h = M.groundAt(ctx.w, p.X, p.Z, p.Y + 6, { ctx:character(pl) })
	return if h then (p.Y - E.HIP) - h else nil
end

-- Remontée libre d'accès la plus proche. Retourne def, socle, invite.
function J.pickLift(ctx, near, id: string?)
	local lifts = ctx:smod("ReplicatedStorage", "Config", "Lifts").list(false)
	local best, bestD = nil, math.huge
	for _, def in lifts do
		if def.enabled and not def.license and not def.anyLicense and not def.gateTrack then
			local d = if id == def.id then -1 elseif near then Kit.dist2(near, Vector3.new(def.bottom.x, 0, def.bottom.z)) else 0
			if d < bestD then
				best, bestD = def, d
			end
		end
	end
	if not best then
		return nil
	end
	local folder = Kit.child(ctx.server.services.Workspace, "Lifts", best.id)
	local pad = folder and I.FindFirstChild(folder, "StationBottom")
	local prompt = pad and I.FindFirstChildOfClass(pad, "ProximityPrompt")
	return best, pad, prompt
end

-- Amène le joueur au pied de la remontée (contrat serveur) et le fait marcher jusqu'au socle. Retourne vrai s'il y est.
function J.walkToLift(ctx, pl, pad): boolean
	local padPos = E.partCF(pad).Position
	ctx:place(pl, padPos.X + 9, padPos.Y + 4, padPos.Z + 2, "lift_board")
	ctx:run(2)
	local arrived = M.walkTo(ctx.w, pl.sp, padPos.X + 3, padPos.Z + 1, 12, 20)
	ctx:run(1)
	return arrived
end

return J
