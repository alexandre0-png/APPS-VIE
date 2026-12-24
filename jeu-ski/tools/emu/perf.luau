--!nocheck
-- Sonde de comptage de l'émulateur (docs/EXECUTION-REELLE.md, « Budget par comptage »).
-- L'émulateur ne mesure NI les images par seconde NI la mémoire du processus Roblox. Il compte, côté client simulé et côté serveur,
-- ce qui coûte : instances, pièces, MeshParts, triangles ESTIMÉS (Config/PerfBudget.Tris), lumières, émetteurs, sons, objets
-- d'interface, connexions vivantes, tâches en attente, mémoire Lua du processus. Une série de relevés permet de chercher les
-- FUITES (croissance monotone) et de comparer aux plafonds de docs/PERF.md.
local Perf = {}

local function P(inst)
	return rawget(inst, "_p")
end

local LIGHT = { PointLight = true, SpotLight = true, SurfaceLight = true }
local EMITTER = { ParticleEmitter = true, Trail = true, Beam = true, Fire = true, Smoke = true, Sparkles = true }
local PRIMITIVE_TRIS = { Part = 12, WedgePart = 8, CornerWedgePart = 6, TrussPart = 60, SpawnLocation = 12, Seat = 12 }

-- Triangles estimés d'une pièce : table du jeu pour les MeshParts (nom de la pièce, sinon du modèle parent), 12 pour un pavé.
local function trisOf(E, budget, d, cls): number
	if cls == "MeshPart" then
		if budget then
			local name = P(d).Name
			local t = budget.Tris[name]
			if not t then
				local par = rawget(d, "_par")
				t = par and budget.Tris[P(par).Name]
			end
			if t then
				return t
			end
			local def = budget.DefaultTris
			if def then
				if string.sub(name, -5) == "_LOD2" then
					return def.mesh_lod2 or def.mesh
				elseif string.sub(name, -5) == "_LOD1" then
					return def.mesh_lod1 or def.mesh
				end
				return def.mesh
			end
		end
		return 1000
	end
	local shape = P(d).Shape
	if shape and shape.Name == "Ball" then
		return 320
	elseif shape and shape.Name == "Cylinder" then
		return 96
	end
	return PRIMITIVE_TRIS[cls] or 12
end

-- Compte un côté (serveur ou client). budget : Config/PerfBudget déjà chargé de ce côté, ou nil.
function Perf.count(E, peer, budget)
	local w = peer.world
	local m = {
		instances = 0,
		parts = 0,
		meshes = 0,
		tris = 0,
		lights = 0,
		emitters = 0,
		sounds = 0,
		soundsPlaying = 0,
		gui = 0,
		connTree = 0,
		scripts = 0,
	}
	local roots = {}
	local function walk(inst, rootKey)
		for _, d in rawget(inst, "_ch") do
			local cls = rawget(d, "_c")
			m.instances += 1
			if rootKey then
				roots[rootKey] = (roots[rootKey] or 0) + 1
			end
			if E.isA(d, "BasePart") and cls ~= "Terrain" then
				m.parts += 1
				if cls == "MeshPart" then
					m.meshes += 1
				end
				if rawget(d, "_inWs") then
					m.tris += trisOf(E, budget, d, cls)
				end
			elseif LIGHT[cls] then
				m.lights += 1
			elseif EMITTER[cls] then
				m.emitters += 1
			elseif cls == "Sound" then
				m.sounds += 1
				if P(d).Playing == true or P(d).IsPlaying == true then
					m.soundsPlaying += 1
				end
			elseif E.isA(d, "GuiObject") then
				m.gui += 1
			elseif cls == "LocalScript" or cls == "Script" or cls == "ModuleScript" then
				m.scripts += 1
			end
			for _, s in rawget(d, "_sig") do
				for _, h in s._handlers do
					if h.on then
						m.connTree += 1
					end
				end
			end
			walk(d, rootKey)
		end
	end
	for name, svc in peer.services do
		if name == "Workspace" or name == "Players" then
			-- un compteur par enfant direct : c'est là qu'une fuite se localise
			for _, c in rawget(svc, "_ch") do
				local key = name .. "." .. P(c).Name
				if name == "Players" then
					for _, cc in rawget(c, "_ch") do
						local k2 = "Players." .. rawget(cc, "_c")
						m.instances += 1
						roots[k2] = (roots[k2] or 0) + 1
						walk(cc, k2)
					end
					m.instances += 1
				else
					m.instances += 1
					roots[key] = (roots[key] or 0) + 1
					local cls = rawget(c, "_c")
					if E.isA(c, "BasePart") and cls ~= "Terrain" then
						m.parts += 1
						m.tris += trisOf(E, budget, c, cls)
					end
					walk(c, key)
				end
			end
		else
			walk(svc, name)
		end
		for _, s in rawget(svc, "_sig") do
			for _, h in s._handlers do
				if h.on then
					m.connTree += 1
				end
			end
		end
	end
	-- signaux d'image (Heartbeat, RenderStepped…) et liaisons BindToRenderStep
	m.frameConns = 0
	for _, s in peer.frameSignals do
		m.frameConns += s:_count()
	end
	m.renderSteps = 0
	for _ in peer.renderSteps do
		m.renderSteps += 1
	end
	m.connCounter = peer.connLive or 0 -- compteur brut : inclut les connexions d'objets déjà ramassés (Tween terminé…)
	m.made = peer.made or 0 -- total d'instances créées depuis le début (la différence entre deux relevés = rotation)
	m.connMade = peer.connMade or 0
	m.alive = peer.count -- instances créées et non détruites (dans l'arbre ou non)
	m.orphans = math.max(0, peer.count - m.instances) -- hors arbre, jamais détruites (gabarits, caches… ou oublis)
	-- instances hors arbre, non détruites, encore référencées (registre faible) : par classe et par script créateur
	-- Connexions vivantes : celles des instances ENCORE EN VIE de ce côté (registre faible : dans l'arbre ou retenues par un
	-- script), plus les signaux d'image. Les connexions d'un objet ramassé (Tween terminé et lâché) ne comptent pas : Roblox les libère aussi.
	m.held = 0
	m.connLive = m.frameConns
	local heldBy, connBy = {}, {}
	for _, s in peer.frameSignals do
		for _, h in s._handlers do
			if h.on and h.key then
				connBy[h.key] = (connBy[h.key] or 0) + 1
			end
		end
	end
	for inst in peer.registry or {} do
		if not rawget(inst, "_destroyed") then
			for _, s in rawget(inst, "_sig") do
				for _, h in s._handlers do
					if h.on then
						m.connLive += 1
						local key = h.key or "?"
						connBy[key] = (connBy[key] or 0) + 1
					end
				end
			end
			local top = inst
			local guard = 0
			while rawget(top, "_par") and guard < 200 do
				top = rawget(top, "_par")
				guard += 1
			end
			if rawget(top, "_c") ~= "DataModel" then
				m.held += 1
				local by = rawget(inst, "_by")
				local key = (if by then E.fullName(by) else "?") .. " : " .. rawget(inst, "_c")
				heldBy[key] = (heldBy[key] or 0) + 1
			end
		end
	end
	m.heldBy = heldBy
	m.connBy = connBy
	-- tâches en attente (task.wait / task.delay) de ce côté
	m.tasks = 0
	for _, e in w.heap do
		local info = w.threads[e.co]
		if info and info.peer == peer and not (w.cancelled and w.cancelled[e.co]) then
			m.tasks += 1
		end
	end
	m.roots = roots
	return m
end

-- Série de relevés. sample() ajoute une ligne ; analyse() cherche les croissances monotones.
function Perf.newSeries(label: string)
	return { label = label, t = {}, rows = {} }
end

function Perf.push(series, t: number, row)
	table.insert(series.t, t)
	table.insert(series.rows, row)
end

local SCALARS = { "instances", "parts", "meshes", "tris", "lights", "emitters", "sounds", "soundsPlaying", "gui", "connTree", "connLive", "frameConns", "renderSteps", "tasks", "held" }
Perf.SCALARS = SCALARS

-- Croissance monotone d'une métrique sur la fenêtre [from, to] (indices) : la valeur finale dépasse l'initiale de plus de
-- minAbs ET de minRel, et au moins 70 % des pas ne diminuent pas, et la seconde moitié est encore en hausse (pas un palier atteint).
local function trend(values: { number }, minAbs: number, minRel: number)
	local n = #values
	if n < 6 then
		return nil
	end
	local first, last = values[1], values[n]
	local grow = last - first
	if grow < minAbs or grow < math.abs(first) * minRel then
		return nil
	end
	local up = 0
	for i = 2, n do
		if values[i] >= values[i - 1] then
			up += 1
		end
	end
	if up / (n - 1) < 0.7 then
		return nil
	end
	local mid = values[math.floor(n / 2)]
	local q3 = values[math.floor(n * 3 / 4)]
	-- un plateau atteint dans la seconde moitié n'est pas une fuite
	if last - mid < grow * 0.25 or last - q3 < grow * 0.1 then
		return nil
	end
	return { first = first, last = last, grow = grow }
end

-- Retourne la liste des fuites suspectes : { metric, first, last, perMinute, minutes }.
-- opts.from : heure simulée à partir de laquelle analyser (après l'état stable), opts.minAbs / minRel : seuils.
function Perf.leaks(series, opts)
	opts = opts or {}
	local out = {}
	local idx = {}
	for i, t in series.t do
		if t >= (opts.from or 0) then
			table.insert(idx, i)
		end
	end
	if #idx < 6 then
		return out
	end
	local minutes = (series.t[idx[#idx]] - series.t[idx[1]]) / 60
	local function check(metric: string, get, minAbs: number)
		local vals = {}
		for _, i in idx do
			table.insert(vals, get(series.rows[i]) or 0)
		end
		local tr = trend(vals, minAbs, opts.minRel or 0.03)
		if tr then
			table.insert(out, { metric = metric, first = tr.first, last = tr.last, perMinute = tr.grow / math.max(minutes, 1e-6), minutes = minutes })
		end
	end
	for _, k in SCALARS do
		check(k, function(r)
			return r[k]
		end, opts.minAbs or 12)
	end
	-- par racine (enfant direct de Workspace, service, PlayerGui…)
	local keys = {}
	for _, i in idx do
		for k in series.rows[i].roots or {} do
			keys[k] = true
		end
	end
	for k in keys do
		check("racine " .. k, function(r)
			return r.roots and r.roots[k]
		end, opts.minAbs or 12)
	end
	table.sort(out, function(a, b)
		return a.perMinute > b.perMinute
	end)
	return out
end

-- Maximum de chaque métrique sur la série (pour la comparaison aux plafonds).
function Perf.peaks(series)
	local out = {}
	for _, r in series.rows do
		for _, k in SCALARS do
			if r[k] and (out[k] == nil or r[k] > out[k]) then
				out[k] = r[k]
			end
		end
		if r.luaMb and (out.luaMb == nil or r.luaMb > out.luaMb) then
			out.luaMb = r.luaMb
		end
	end
	return out
end

function Perf.formatRow(t: number, label: string, r): string
	return ("[Compte] t=%4.0f %-14s inst=%d pièces=%d mesh=%d tris≈%d lum=%d émet=%d sons=%d/%d gui=%d conn=%d (arbre %d) image=%d+%d tâches=%d retenues=%d créées=%d"):format(
		t,
		label,
		r.instances,
		r.parts,
		r.meshes,
		r.tris,
		r.lights,
		r.emitters,
		r.soundsPlaying,
		r.sounds,
		r.gui,
		r.connLive,
		r.connTree,
		r.frameConns,
		r.renderSteps,
		r.tasks,
		r.held,
		r.made
	)
end

return Perf
