--!nocheck
-- Émulateur Roblox : assemblage. Construit l'arbre d'instances depuis default.project.json (règles de Rojo), démarre le serveur,
-- fait entrer des joueurs, avance le temps, et expose les aides de scénario (marcher, déclencher une invite, cliquer un bouton).
local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")

local E = require("./engine")
require("./services")(E)
require("./terrain")(E)
require("./net")(E)

local Vector3, CFrame = roblox.Vector3, roblox.CFrame
local ROOT = E.ROOT
local PROJ = ROOT -- racine du projet Rojo chargé (opts.root : une autre révision du jeu, pour rejouer un défaut)
local I = E.IMPL.Instance
local function P(inst)
	return rawget(inst, "_p")
end

local M = { E = E }

----------------------------------------------------------------------------------------------------------------------
-- Arbre Rojo
----------------------------------------------------------------------------------------------------------------------
local function scriptClass(file: string): (string?, string?)
	if string.sub(file, -12) == ".server.luau" then
		return "Script", string.sub(file, 1, -13)
	elseif string.sub(file, -12) == ".client.luau" then
		return "LocalScript", string.sub(file, 1, -13)
	elseif string.sub(file, -5) == ".luau" then
		return "ModuleScript", string.sub(file, 1, -6)
	end
	return nil, nil
end

local function fromPath(peer, path: string, name: string)
	if fs.isDir(path) then
		local inst
		local entries = fs.readDir(path)
		table.sort(entries)
		local initFile = nil
		for _, e in entries do
			if e == "init.luau" or e == "init.server.luau" or e == "init.client.luau" then
				initFile = e
			end
		end
		if initFile then
			local cls = scriptClass(initFile)
			inst = E.rawNew(peer, cls)
			P(inst).Source = fs.readFile(path .. "/" .. initFile)
			rawset(inst, "_file", path .. "/" .. initFile)
		else
			inst = E.rawNew(peer, "Folder")
		end
		P(inst).Name = name
		for _, e in entries do
			if e ~= initFile then
				local childPath = path .. "/" .. e
				local childName = e
				if not fs.isDir(childPath) then
					local cls, n = scriptClass(e)
					if not cls then
						continue
					end
					childName = n
				end
				local child = fromPath(peer, childPath, childName)
				if child then
					rawset(child, "_par", inst)
					table.insert(rawget(inst, "_ch"), child)
				end
			end
		end
		return inst
	end
	local cls = scriptClass(string.match(path, "[^/]+$"))
	if not cls then
		return nil
	end
	local inst = E.rawNew(peer, cls)
	P(inst).Name = name
	P(inst).Source = fs.readFile(path)
	rawset(inst, "_file", path)
	return inst
end

local function applyNode(peer, parent, name: string, node, isRoot: boolean?)
	local inst
	local cls = node["$className"]
	if isRoot then
		inst = peer.game
	elseif cls and E.classInfo(cls) and E.classInfo(cls).tags.Service then
		inst = peer:service(cls)
	elseif node["$path"] and not cls then
		inst = fromPath(peer, PROJ .. "/" .. node["$path"], name)
		E.setParent(inst, parent)
	else
		inst = E.rawNew(peer, cls or "Folder")
		P(inst).Name = name
		E.setParent(inst, parent)
	end
	if cls and node["$path"] then
		-- service ou conteneur dont les enfants viennent d'un dossier
		local path = PROJ .. "/" .. node["$path"]
		local entries = fs.readDir(path)
		table.sort(entries)
		for _, e in entries do
			local childPath = path .. "/" .. e
			local childName = e
			if not fs.isDir(childPath) then
				local c, n = scriptClass(e)
				if not c then
					continue
				end
				childName = n
			end
			local child = fromPath(peer, childPath, childName)
			if child then
				E.setParent(child, inst)
			end
		end
	end
	for k, v in node["$properties"] or {} do
		E.trusted = true
		inst[k] = v
		E.trusted = false -- passe par le contrôle de type (les enums donnés en chaîne sont convertis comme dans Rojo)
	end
	for k, v in node do
		if string.sub(k, 1, 1) ~= "$" then
			applyNode(peer, inst, k, v)
		end
	end
	return inst
end

-- Signature de l'arbre (classe + nom), pour la comparaison avec `rojo sourcemap`.
function M.treeSignature(inst, out, prefix)
	out = out or {}
	prefix = prefix or ""
	for _, c in rawget(inst, "_ch") do
		local cls = rawget(c, "_c")
		if cls ~= "Terrain" and cls ~= "Camera" then
			local path = prefix .. "/" .. P(c).Name
			table.insert(out, path .. ":" .. cls)
			M.treeSignature(c, out, path)
		end
	end
	return out
end

----------------------------------------------------------------------------------------------------------------------
-- Monde
----------------------------------------------------------------------------------------------------------------------
function M.new(opts)
	opts = opts or {}
	local w = E.newWorld(opts)
	w.task = E.makeTask(w)
	w.terrain = E.newTerrainStore()
	local server = E.newServer(w)
	PROJ = opts.root or ROOT
	local project = serde.decode("json", fs.readFile(PROJ .. "/default.project.json"))
	applyNode(server, nil, project.name, project.tree, true)
	w.project = project
	-- Autre version d'un module sur CE serveur (opts.sourcePatches = { ["ReplicatedStorage/Config/Season"] = function(source) … end }) :
	-- le scénario déploie une nouvelle configuration (changement de saison) ; la source est remplacée avant tout démarrage.
	for path, patch in opts.sourcePatches or {} do
		local cur = nil
		for name in string.gmatch(path, "[^/]+") do
			cur = if cur then I.FindFirstChild(cur, name) else server.services[name]
			if not cur then
				error("sourcePatches : module introuvable : " .. path)
			end
		end
		P(cur).Source = patch(P(cur).Source)
	end
	for k, v in opts.workspaceAttributes or {} do
		I.SetAttribute(server.services.Workspace, k, v)
	end

	local streamAcc = 0
	w.afterFrame = function(dt)
		streamAcc += dt
		local tick = streamAcc >= 0.25
		if tick then
			streamAcc = 0
		end
		M.physics(w, dt)
		E.solveDirtyCharacters(w) -- les pièces suivent la racine et les articulations écrites pendant l'image
		for _, c in w.clients do
			if tick then
				c:streamTick()
			end
			c:pump()
		end
	end
	return w
end

-- Lance les Script du serveur (ordre des enfants, comme au démarrage d'un serveur).
function M.start(w)
	local server = w.server
	server.running = true
	local scripts = {}
	for _, svc in { "ServerScriptService", "Workspace" } do
		E.forDescendants(server.services[svc], function(d)
			-- opts.skipServerScripts = { Nom = true } : serveur ALLÉGÉ (2e serveur d'une campagne de sauvegarde, sans construction du monde)
			if rawget(d, "_c") == "Script" and P(d).Enabled ~= false and not (w.opts.skipServerScripts and w.opts.skipServerScripts[P(d).Name]) then
				table.insert(scripts, d)
			end
		end)
	end
	if w.opts.serverScriptOrder == "reverse" then
		local rev = {}
		for i = #scripts, 1, -1 do
			table.insert(rev, scripts[i])
		end
		scripts = rev
	end
	for _, s in scripts do
		E.runScript(server, s)
	end
	w:flushDeferred()
end

-- Physique minimale des personnages (serveur) : chute vers le sol (terrain ou pièce solide), mort sous FallenPartsDestroyHeight.
function M.physics(w, dt)
	local server = w.server
	for _, pl in E.IMPL.Players.GetPlayers(server.services.Players) do
		local char = P(pl).Character
		local hrp = char and I.FindFirstChild(char, "HumanoidRootPart")
		local driven = rawget(pl, "_clientMovedAt")
		-- Sous FallenPartsDestroyHeight, Roblox détruit les pièces : un personnage qui y passe meurt, quel que soit celui qui le
		-- déplace (physique de l'émulateur ou client propriétaire). Modélisé par Health = 0, une seule fois par personnage.
		if hrp and not rawget(char, "_fellOut") and E.partCF(hrp).Position.Y < (server.services.Workspace.FallenPartsDestroyHeight or -500) then
			rawset(char, "_fellOut", true)
			w:note("personnage tombé sous FallenPartsDestroyHeight (chute dans le vide)", ("%s, apparu à %s"):format(P(pl).Name, tostring(rawget(pl, "_spawnedAt") and rawget(pl, "_spawnedAt").pos)))
			local hum = I.FindFirstChildOfClass(char, "Humanoid")
			if hum then
				hum.Health = 0
			end
			rawset(char, "_emuHeld", true)
		end
		if hrp and not P(hrp).Anchored and not rawget(char, "_emuHeld") and not (driven and w.now - driven < 0.25) then
			local cf = E.partCF(hrp)
			local pos = cf.Position
			local st = rawget(char, "_phys")
			if not st then
				st = { vy = 0, fell = 0, grounded = false }
				rawset(char, "_phys", st)
			end
			local params = server.globals.RaycastParams.new()
			params.FilterDescendantsInstances = { char }
			params.RespectCanCollide = true
			local hit = E.raycast(server, pos + Vector3.new(0, 2, 0), Vector3.new(0, -3000, 0), params)
			local ground = hit and hit.Position.Y
			local feet = pos.Y - E.HIP
			if ground and feet <= ground + 0.05 then
				st.vy = 0
				st.grounded = true
				st.ground = hit.Instance
				if feet < ground - 0.05 and feet > ground - 6 then
					M.setCharacterCFrame(w, pl, CFrame.new(pos.X, ground + E.HIP, pos.Z) * (cf - cf.Position))
				end
			else
				st.grounded = false
				st.vy = math.max(st.vy - 196.2 * dt, -300)
				local ny = pos.Y + st.vy * dt
				if ground and ny - E.HIP < ground then
					ny = ground + E.HIP
					st.vy = 0
					st.grounded = true
				end
				st.fell += pos.Y - ny
				M.setCharacterCFrame(w, pl, CFrame.new(pos.X, ny, pos.Z) * (cf - cf.Position))
			end
		end
	end
end

-- Déplace le personnage comme le ferait la physique du client propriétaire : serveur et client voient la même position.
function M.setCharacterCFrame(w, sPlayer, cf)
	local char = P(sPlayer).Character
	if not char then
		return
	end
	local hrp = I.FindFirstChild(char, "HumanoidRootPart")
	local delta = cf * E.partCF(hrp):Inverse()
	local client = w.clientOf and w.clientOf[sPlayer]
	for _, d in I.GetDescendants(char) do
		if E.isA(d, "BasePart") then
			local ncf = delta * E.partCF(d)
			P(d).CFrame = ncf
			if rawget(d, "_inWs") then
				E.indexPart(w.server, d)
				E.streamIndex(w.server, d, true)
			end
			local c = client and client.map[d]
			if c then
				P(c).CFrame = ncf
				if rawget(c, "_inWs") then
					E.indexPart(client.peer, c)
				end
			end
		end
	end
	if client then
		local cam = client.peer.camera
		P(cam).CFrame = CFrame.new(cf.Position + Vector3.new(0, 6, 14), cf.Position)
		P(cam).Focus = CFrame.new(cf.Position)
	end
end

function M.characterPosition(sPlayer)
	local char = P(sPlayer).Character
	local hrp = char and I.FindFirstChild(char, "HumanoidRootPart")
	return hrp and E.partCF(hrp).Position
end

function M.groundAt(w, x: number, z: number, fromY: number?, ignore)
	local server = w.server
	local params = server.globals.RaycastParams.new()
	params.FilterDescendantsInstances = ignore or {}
	params.RespectCanCollide = true
	local hit = E.raycast(server, Vector3.new(x, fromY or 6000, z), Vector3.new(0, -9000, 0), params)
	return hit and hit.Position.Y, hit and hit.Instance
end

-- Marche en ligne droite jusqu'à (x, z) à `speed` studs/s, posé sur le sol. Retourne vrai si arrivé.
-- Vitesse du personnage à pied (serveur et chaque client) : lue par les règles d'emote, d'animation et d'anti-triche.
function M.setWalkVelocity(w, sPlayer, v)
	local char = P(sPlayer).Character
	local roots = { char and I.FindFirstChild(char, "HumanoidRootPart") }
	for _, client in w.clientOf do
		local seen = char and client.map[char]
		table.insert(roots, seen and I.FindFirstChild(seen, "HumanoidRootPart") or nil)
	end
	for _, root in roots do
		if root then
			P(root).AssemblyLinearVelocity = v
		end
	end
end

function M.walkTo(w, sPlayer, x: number, z: number, speed: number?, maxSeconds: number?)
	speed = speed or 16
	local deadline = w.now + (maxSeconds or 600)
	while w.now < deadline do
		local pos = M.characterPosition(sPlayer)
		if not pos then
			return false
		end
		local dx, dz = x - pos.X, z - pos.Z
		local dist = math.sqrt(dx * dx + dz * dz)
		if dist < 0.5 then
			M.setWalkVelocity(w, sPlayer, Vector3.zero)
			return true
		end
		M.setWalkVelocity(w, sPlayer, Vector3.new(dx / dist * speed, 0, dz / dist * speed))
		local stepLen = math.min(dist, speed * w.dt)
		local nx, nz = pos.X + dx / dist * stepLen, pos.Z + dz / dist * stepLen
		local char = P(sPlayer).Character
		local gy = M.groundAt(w, nx, nz, pos.Y + 40, { char })
		local ny = if gy then gy + E.HIP else pos.Y
		M.setCharacterCFrame(w, sPlayer, CFrame.new(Vector3.new(nx, ny, nz), Vector3.new(nx + dx, ny, nz + dz)))
		local hum = I.FindFirstChildOfClass(char, "Humanoid")
		if hum then
			P(hum).MoveDirection = Vector3.new(dx / dist, 0, dz / dist)
		end
		w:step()
	end
	M.setWalkVelocity(w, sPlayer, Vector3.zero)
	return false
end

-- Déclenche une ProximityPrompt comme le ferait le joueur (elle doit exister chez le client, être active et à portée).
function M.triggerPrompt(w, sPlayer, sPrompt): (boolean, string?)
	local client = w.clientOf[sPlayer]
	local c = client.map[sPrompt]
	if not c then
		return false, "invite absente chez le client (non répliquée / hors rayon de streaming)"
	end
	if P(sPrompt).Enabled == false then
		return false, "invite désactivée"
	end
	local par = rawget(sPrompt, "_par")
	local pos = M.characterPosition(sPlayer)
	local ppos = if par and E.isA(par, "BasePart") then E.partCF(par).Position elseif par and E.isA(par, "Attachment") then par.WorldPosition else nil
	if not pos or not ppos then
		return false, "invite sans pièce parente ou joueur sans personnage"
	end
	local maxD = sPrompt.MaxActivationDistance
	if (pos - ppos).Magnitude > maxD then
		return false, ("hors de portée (%.1f > %.1f studs)"):format((pos - ppos).Magnitude, maxD)
	end
	local sig = rawget(sPrompt, "_sig").Triggered
	if sig then
		sig:_fire(sPlayer)
	end
	local csig = rawget(c, "_sig").Triggered
	if csig then
		csig:_fire(client.peer.localPlayer)
	end
	return true
end

-- Clique un bouton d'interface chez le client (Activated + MouseButton1Click).
function M.click(w, button)
	for _, name in { "MouseButton1Down", "MouseButton1Up", "MouseButton1Click", "Activated" } do
		local sig = rawget(button, "_sig")[name]
		if sig then
			if name == "Activated" then
				sig:_fire(nil, 1)
			else
				sig:_fire()
			end
		end
	end
	w:flushDeferred()
end

-- Touche du clavier tenue ou relâchée chez le client (UserInputService:IsKeyDown).
function M.setKey(client, keyName: string, down: boolean)
	-- passe par le périphérique émulé : IsKeyDown ET InputBegan / InputEnded, actions de ContextActionService comprises
	E.Input.key(client.peer, keyName, down == true)
end

function M.addPlayer(w, userId: number, name: string, copts)
	local client = E.addPlayer(w, userId, name, copts)
	w:flushDeferred()
	return client
end

function M.removePlayer(w, sPlayer)
	E.removePlayer(w, sPlayer)
	w:flushDeferred()
end

-- Fermeture du serveur : BindToClose.
function M.close(w)
	for _, c in w.server.closeFns do
		local co = coroutine.create(c.fn)
		w.threads[co] = c.info or { peer = w.server }
		w:resume(co)
	end
	w:run(5)
end

----------------------------------------------------------------------------------------------------------------------
-- Inventaires et rapport
----------------------------------------------------------------------------------------------------------------------
function M.count(inst, pred): number
	local n = 0
	E.forDescendants(inst, function(d)
		if pred(d) then
			n += 1
		end
	end)
	return n
end

function M.countParts(inst): number
	return M.count(inst, function(d)
		return E.isA(d, "BasePart")
	end)
end

-- Pièces du Workspace non ancrées et non soudées (hors personnages) : elles tomberaient dans Roblox.
function M.looseParts(peer)
	local out = {}
	local ws = peer.services.Workspace
	local welded = {}
	E.forDescendants(ws, function(d)
		local cls = rawget(d, "_c")
		if cls == "WeldConstraint" or cls == "Weld" or cls == "Motor6D" or cls == "AnimationConstraint" or cls == "Motor" then
			local p0, p1 = P(d).Part0, P(d).Part1
			if p0 and p1 and P(d).Enabled ~= false then
				welded[p0] = p1
				welded[p1] = p0
			end
		end
	end)
	E.forDescendants(ws, function(d)
		if E.isA(d, "BasePart") and rawget(d, "_c") ~= "Terrain" and P(d).Anchored ~= true then
			local cur, char = d, false
			while cur do
				if rawget(cur, "_character") or (rawget(cur, "_c") == "Model" and I.FindFirstChildOfClass(cur, "Humanoid")) then
					char = true
					break
				end
				cur = rawget(cur, "_par")
			end
			if not char then
				-- soudée (directement ou en chaîne) à une pièce ancrée ?
				local seen, node, anchored = {}, d, false
				while node and not seen[node] do
					seen[node] = true
					if P(node).Anchored == true then
						anchored = true
						break
					end
					node = welded[node]
				end
				if not anchored then
					table.insert(out, d)
				end
			end
		end
	end)
	return out
end

-- Threads encore bloqués sur WaitForChild sans délai.
function M.blockedWaits(w)
	local out = {}
	for rec in w.waiting or {} do
		if not rec.timeout and w.now - rec.t >= 5 then
			table.insert(out, ('%s : %s:WaitForChild("%s") depuis %.0f s (%s)'):format(rec.peer, E.fullName(rec.inst), rec.name, w.now - rec.t, rec.script and E.fullName(rec.script) or "?"))
		end
	end
	table.sort(out)
	return out
end

function M.rojoAvailable(): boolean
	local ok, r = pcall(process.exec, "rojo", { "--version" })
	return ok and r.ok
end

-- Signature de l'arbre selon Rojo lui-même (rojo sourcemap).
function M.rojoSignature(): { string }?
	if not M.rojoAvailable() then
		return nil
	end
	local r = process.exec("rojo", { "sourcemap", ROOT .. "/default.project.json", "--include-non-scripts" })
	if not r.ok then
		return nil
	end
	local map = serde.decode("json", r.stdout)
	local out = {}
	local function walk(node, prefix)
		for _, c in node.children or {} do
			local path = prefix .. "/" .. c.name
			table.insert(out, path .. ":" .. c.className)
			walk(c, path)
		end
	end
	walk(map, "")
	return out
end

return M
