--!strict
-- AnimKit : moteur d'animation PUR (aucune dépendance Roblox, testé sous Lune par tests/animkit.luau).
-- Les clips (Config/AnimClips, générés par assets/animations/build.py) sont des pistes de quaternions par articulation R15
-- (clés + interpolation sphérique) et une piste de translation de la racine. Le moteur les échantillonne, les mélange
-- (couches, masques, additif), gère transitions à fondu, miroir, vitesse, événements et paramètres continus. Le rendu
-- (écriture de Motor6D.Transform) est fait côté client par StarterPlayerScripts/Anim/AnimRunner.
--
-- Convention : quaternion (x, y, z, w) = Transform du Motor6D (CFrame.new(0,0,0, x, y, z, w)). Une pose = tampon réutilisable
--   { q = { x1, y1, z1, w1, … } (15 articulations), p = { x, y, z } (translation du Transform de Root), has = { [j] = bool },
--     hasP = bool }.
-- Additif : Transform' = D * Transform (delta exprimé dans le repère parent de l'articulation).
-- Miroir : échange gauche/droite et (x, y, z, w) -> (x, -y, -z, w) ; translation x -> -x.

local AnimKit = {}

AnimKit.FPS = 30
AnimKit.JOINTS = { "R", "W", "N", "LS", "LE", "LW", "RS", "RE", "RW", "LH", "LK", "LA", "RH", "RK", "RA" }
local JN = 15
local INDEX: { [string]: number } = {}
for i, name in AnimKit.JOINTS do
	INDEX[name] = i
end
AnimKit.INDEX = INDEX
local MIRROR = { 1, 2, 3, 7, 8, 9, 4, 5, 6, 13, 14, 15, 10, 11, 12 }
AnimKit.MIRROR_INDEX = MIRROR

-- Masques par groupes d'articulations (poids 0..1 par articulation, tableau de 15).
local function maskOf(names: { string }, w: number?): { number }
	local m = table.create(JN, 0)
	for _, n in names do
		m[INDEX[n]] = w or 1
	end
	return m
end
AnimKit.maskOf = maskOf
AnimKit.Masks = {
	all = maskOf(AnimKit.JOINTS),
	legs = maskOf({ "LH", "LK", "LA", "RH", "RK", "RA" }),
	torso = maskOf({ "R", "W" }),
	arms = maskOf({ "LS", "LE", "LW", "RS", "RE", "RW" }),
	head = maskOf({ "N" }),
	upper = maskOf({ "W", "N", "LS", "LE", "LW", "RS", "RE", "RW" }),
	rightArm = maskOf({ "RS", "RE", "RW" }),
	leftArm = maskOf({ "LS", "LE", "LW" }),
}

-- Courbes d'easing (t dans 0..1) ----------------------------------------------------------------------------------------
AnimKit.Ease = {
	linear = function(t: number): number
		return t
	end,
	smooth = function(t: number): number
		return t * t * (3 - 2 * t)
	end,
	smoother = function(t: number): number
		return t * t * t * (t * (6 * t - 15) + 10)
	end,
	easeIn = function(t: number): number
		return t * t
	end,
	easeOut = function(t: number): number
		return 1 - (1 - t) * (1 - t)
	end,
	-- dépassement léger puis retour (accentuation)
	back = function(t: number): number
		local c1 = 1.70158
		local c3 = c1 + 1
		local u = t - 1
		return 1 + c3 * u * u * u + c1 * u * u
	end,
}

-- Poses ------------------------------------------------------------------------------------------------------------------
function AnimKit.newPose(): any
	local q = table.create(JN * 4, 0)
	for j = 1, JN do
		q[(j - 1) * 4 + 4] = 1
	end
	local has = table.create(JN, false)
	return { q = q, p = { 0, 0, 0 }, has = has, hasP = false }
end

function AnimKit.resetPose(pose: any)
	local q = pose.q
	for j = 1, JN do
		local o = (j - 1) * 4
		q[o + 1], q[o + 2], q[o + 3], q[o + 4] = 0, 0, 0, 1
		pose.has[j] = true
	end
	pose.p[1], pose.p[2], pose.p[3] = 0, 0, 0
	pose.hasP = true
end

function AnimKit.copyPose(dst: any, src: any)
	for i = 1, JN * 4 do
		dst.q[i] = src.q[i]
	end
	for j = 1, JN do
		dst.has[j] = src.has[j]
	end
	dst.p[1], dst.p[2], dst.p[3] = src.p[1], src.p[2], src.p[3]
	dst.hasP = src.hasP
end

-- Quaternions (sans allocation) ----------------------------------------------------------------------------------------
-- Interpolation sphérique le long du plus court chemin ; retourne x, y, z, w normalisés.
local function slerp(ax: number, ay: number, az: number, aw: number, bx: number, by: number, bz: number, bw: number, t: number)
	local d = ax * bx + ay * by + az * bz + aw * bw
	if d < 0 then
		bx, by, bz, bw, d = -bx, -by, -bz, -bw, -d
	end
	local ka, kb
	if d > 0.9995 then
		ka, kb = 1 - t, t
	else
		local th = math.acos(d)
		local s = math.sin(th)
		ka, kb = math.sin((1 - t) * th) / s, math.sin(t * th) / s
	end
	local x, y, z, w = ka * ax + kb * bx, ka * ay + kb * by, ka * az + kb * bz, ka * aw + kb * bw
	local n = math.sqrt(x * x + y * y + z * z + w * w)
	if n < 1e-9 then
		return 0, 0, 0, 1
	end
	return x / n, y / n, z / n, w / n
end
AnimKit.slerp = slerp

local function qmul(ax: number, ay: number, az: number, aw: number, bx: number, by: number, bz: number, bw: number)
	return aw * bx + ax * bw + ay * bz - az * by, aw * by - ax * bz + ay * bw + az * bx, aw * bz + ax * by - ay * bx + az * bw, aw * bw - ax * bx - ay * by - az * bz
end
AnimKit.qmul = qmul

-- Clips ------------------------------------------------------------------------------------------------------------------
-- compile : prépare un clip généré (données brutes) pour l'échantillonnage. Idempotent.
function AnimKit.compile(data: any): any
	if data._compiled then
		return data._compiled
	end
	local frames = math.max(1, math.floor(data.dur * AnimKit.FPS + 0.5))
	local tracks = {}
	for j = 1, JN do
		local tr = data.tracks[AnimKit.JOINTS[j]]
		tracks[j] = if tr then { f = tr.f, q = tr.q, n = #tr.f } else false
	end
	local events = {}
	for _, e in data.events do
		table.insert(events, { t = e.t, n = e.n })
	end
	table.sort(events, function(a, b)
		return a.t < b.t
	end)
	local c = {
		name = data.name,
		dur = data.dur,
		frames = frames,
		loop = data.loop == true,
		partial = data.partial == true,
		additive = data.additive == true,
		tracks = tracks,
		root = data.root,
		events = events,
	}
	data._compiled = c
	return c
end

-- Recherche de segment : plus grand i tel que f[i] <= frame (recherche dichotomique).
local function segment(f: { number }, n: number, frame: number): number
	if frame <= f[1] then
		return 1
	end
	if frame >= f[n] then
		return n - 1
	end
	local lo, hi = 1, n
	while hi - lo > 1 do
		local mid = (lo + hi) // 2
		if f[mid] <= frame then
			lo = mid
		else
			hi = mid
		end
	end
	return lo
end

-- Position en images (flottant) d'un instant, avec boucle ou plafonnement.
function AnimKit.frameAt(clip: any, t: number): number
	local N = clip.frames
	local f = t * AnimKit.FPS
	if clip.loop then
		f = f % N
	elseif f < 0 then
		f = 0
	elseif f > N then
		f = N
	end
	return f
end

-- Échantillonne `clip` à l'instant t (secondes) dans `pose` ; mirror : échange gauche / droite.
function AnimKit.sample(clip: any, t: number, pose: any, mirror: boolean?)
	local frame = AnimKit.frameAt(clip, t)
	local q, has = pose.q, pose.has
	local partial = clip.partial
	for j = 1, JN do
		local o = (j - 1) * 4
		local tr = clip.tracks[if mirror then MIRROR[j] else j]
		if tr then
			local f, kq, n = tr.f, tr.q, tr.n
			local x, y, z, w
			if n == 1 then
				x, y, z, w = kq[1], kq[2], kq[3], kq[4]
			else
				local i = segment(f, n, frame)
				local f0, f1 = f[i], f[i + 1]
				local u = (frame - f0) / (f1 - f0)
				if u < 0 then
					u = 0
				elseif u > 1 then
					u = 1
				end
				local a, b = (i - 1) * 4, i * 4
				x, y, z, w = slerp(kq[a + 1], kq[a + 2], kq[a + 3], kq[a + 4], kq[b + 1], kq[b + 2], kq[b + 3], kq[b + 4], u)
			end
			if mirror then
				y, z = -y, -z
			end
			q[o + 1], q[o + 2], q[o + 3], q[o + 4] = x, y, z, w
			has[j] = true
		elseif partial then
			has[j] = false
		else
			q[o + 1], q[o + 2], q[o + 3], q[o + 4] = 0, 0, 0, 1
			has[j] = true
		end
	end
	local rt = clip.root
	local p = pose.p
	if rt then
		local f, kp = rt.f, rt.p
		local n = #f
		local px, py, pz
		if n == 1 then
			px, py, pz = kp[1], kp[2], kp[3]
		else
			local i = segment(f, n, frame)
			local u = (frame - f[i]) / (f[i + 1] - f[i])
			if u < 0 then
				u = 0
			elseif u > 1 then
				u = 1
			end
			local a, b = (i - 1) * 3, i * 3
			px = kp[a + 1] + (kp[b + 1] - kp[a + 1]) * u
			py = kp[a + 2] + (kp[b + 2] - kp[a + 2]) * u
			pz = kp[a + 3] + (kp[b + 3] - kp[a + 3]) * u
		end
		if mirror then
			px = -px
		end
		p[1], p[2], p[3] = px, py, pz
		pose.hasP = true
	else
		p[1], p[2], p[3] = 0, 0, 0
		pose.hasP = not partial
	end
end

-- Événements franchis entre t0 (exclu) et t1 (inclus) ; gère la boucle. Appelle fn(nom, clip).
function AnimKit.eventsBetween(clip: any, t0: number, t1: number, fn: (string, any) -> ())
	local evs = clip.events
	if #evs == 0 or t1 <= t0 then
		return
	end
	local dur = clip.dur
	if clip.loop then
		local c0 = math.floor(t0 / dur)
		local c1 = math.floor(t1 / dur)
		for cyc = c0, c1 do
			local base = cyc * dur
			for _, e in evs do
				local te = base + e.t
				if te > t0 and te <= t1 then
					fn(e.n, clip)
				end
			end
		end
	else
		for _, e in evs do
			if e.t > t0 and e.t <= t1 then
				fn(e.n, clip)
			end
		end
	end
end

-- Mélange ----------------------------------------------------------------------------------------------------------------
-- Remplacement pondéré : dst <- slerp(dst, src, w * masque) pour les articulations connues de src.
function AnimKit.blend(dst: any, src: any, w: number, mask: { number }?)
	if w <= 0 then
		return
	end
	local dq, sq = dst.q, src.q
	for j = 1, JN do
		if src.has[j] then
			local wj = if mask then w * mask[j] else w
			if wj > 0 then
				local o = (j - 1) * 4
				if wj > 1 then
					wj = 1
				end
				if dst.has[j] then
					dq[o + 1], dq[o + 2], dq[o + 3], dq[o + 4] = slerp(dq[o + 1], dq[o + 2], dq[o + 3], dq[o + 4], sq[o + 1], sq[o + 2], sq[o + 3], sq[o + 4], wj)
				else
					dq[o + 1], dq[o + 2], dq[o + 3], dq[o + 4] = sq[o + 1], sq[o + 2], sq[o + 3], sq[o + 4]
					dst.has[j] = true
				end
			end
		end
	end
	if src.hasP then
		local wj = if mask then w * mask[1] else w
		if wj > 0 then
			if wj > 1 then
				wj = 1
			end
			local dp, sp = dst.p, src.p
			if dst.hasP then
				dp[1] += (sp[1] - dp[1]) * wj
				dp[2] += (sp[2] - dp[2]) * wj
				dp[3] += (sp[3] - dp[3]) * wj
			else
				dp[1], dp[2], dp[3] = sp[1], sp[2], sp[3]
				dst.hasP = true
			end
		end
	end
end

-- Additif : dst <- delta(src * w * masque) * dst.
function AnimKit.add(dst: any, src: any, w: number, mask: { number }?)
	if w == 0 then
		return
	end
	local dq, sq = dst.q, src.q
	for j = 1, JN do
		if src.has[j] then
			local wj = if mask then w * mask[j] else w
			if wj ~= 0 then
				local o = (j - 1) * 4
				local dx, dy, dz, dw
				if wj == 1 then
					dx, dy, dz, dw = sq[o + 1], sq[o + 2], sq[o + 3], sq[o + 4]
				else
					dx, dy, dz, dw = slerp(0, 0, 0, 1, sq[o + 1], sq[o + 2], sq[o + 3], sq[o + 4], wj)
				end
				dq[o + 1], dq[o + 2], dq[o + 3], dq[o + 4] = qmul(dx, dy, dz, dw, dq[o + 1], dq[o + 2], dq[o + 3], dq[o + 4])
				dst.has[j] = true
			end
		end
	end
	if src.hasP then
		local wj = if mask then w * mask[1] else w
		dst.p[1] += src.p[1] * wj
		dst.p[2] += src.p[2] * wj
		dst.p[3] += src.p[3] * wj
		dst.hasP = true
	end
end

-- Contrôleur -------------------------------------------------------------------------------------------------------------
-- Graphe (données, voir Config/AnimGraphs) :
--   states = { [nom] = { clip = "…", speed?, mirror?, blend? = { param, points = { { v, clip, mirror? }, … } },
--                        add? = { { clip, param, mirrorNeg?, scale?, mask? }, … } } },
--   fade = { default = 0.2, ["a>b"] = 0.15, ["*>b"] = 0.1 },
--   params = { [nom] = { value?, rate? (lissage exponentiel, 1/s), min?, max? } }
local Controller = {}
Controller.__index = Controller
AnimKit.Controller = Controller

-- getClip(nom) -> clip compilé (ou nil : le clip manquant est ignoré sans erreur).
function AnimKit.newController(graph: any, getClip: (string) -> any?): any
	local self = setmetatable({
		graph = graph,
		getClip = getClip,
		stack = {}, -- instances de la base, de la plus ancienne à la plus récente
		overlays = {},
		params = {},
		speed = 1,
		mirrorAll = false, -- true : tout le contrôleur en miroir (planche « goofy »)
		onEvent = nil :: ((string, string) -> ())?,
		scratch = AnimKit.newPose(),
		scratch2 = AnimKit.newPose(),
		state = nil :: string?,
	}, Controller)
	for name, def in graph.params or {} do
		self.params[name] = { value = def.value or 0, target = def.value or 0, rate = def.rate, min = def.min, max = def.max }
	end
	return self
end

local function clampNumber(v: number, lo: number?, hi: number?): number
	if lo and v < lo then
		return lo
	end
	if hi and v > hi then
		return hi
	end
	return v
end

function Controller:setParam(name: string, value: number, immediate: boolean?)
	local p = self.params[name]
	if p == nil then
		p = { value = value, target = value }
		self.params[name] = p
	end
	value = clampNumber(value, p.min, p.max)
	p.target = value
	if immediate or p.rate == nil then
		p.value = value
	end
end

function Controller:getParam(name: string): number
	local p = self.params[name]
	return if p then p.value else 0
end

local function fadeTime(graph: any, from: string?, to: string): number
	local f = graph.fade
	if f == nil then
		return 0.2
	end
	return (from and f[from .. ">" .. to]) or f["*>" .. to] or f.default or 0.2
end

-- Passe à un état avec fondu enchaîné. restart : relance même si c'est déjà l'état courant.
function Controller:play(stateName: string, opts: any?)
	local def = self.graph.states[stateName]
	if def == nil then
		return
	end
	if self.state == stateName and not (opts and opts.restart) then
		return
	end
	local fade = if opts and opts.fade then opts.fade else fadeTime(self.graph, self.state, stateName)
	local inst = { name = stateName, def = def, time = if opts and opts.time then opts.time else 0, alpha = if fade <= 0 or #self.stack == 0 then 1 else 0, fade = fade }
	if inst.alpha >= 1 then
		self.stack = { inst }
	else
		table.insert(self.stack, inst)
		if #self.stack > 4 then
			table.remove(self.stack, 1)
		end
	end
	self.state = stateName
end

-- Surcouche : clip joué par-dessus la base, avec masque, fondu et mode ("override" | "additive").
-- Retourne l'identifiant. opts : { id?, mask?, weight?, fadeIn?, fadeOut?, mode?, speed?, mirror?, hold? }.
function Controller:overlay(clipName: string, opts: any?): string?
	local clip = self.getClip(clipName)
	if clip == nil then
		return nil
	end
	local o = opts or {}
	local id = o.id or clipName
	self.overlays[id] = {
		clip = clip,
		time = 0,
		prevTime = 0,
		weight = o.weight or 1,
		fadeIn = o.fadeIn or 0.15,
		fadeOut = o.fadeOut or 0.2,
		mask = o.mask,
		additive = o.mode == "additive" or clip.additive,
		speed = o.speed or 1,
		mirror = o.mirror == true,
		hold = o.hold == true,
		alpha = 0,
		ending = false,
	}
	return id
end

function Controller:stopOverlay(id: string, fadeOut: number?)
	local ov = self.overlays[id]
	if ov then
		ov.ending = true
		if fadeOut then
			ov.fadeOut = fadeOut
		end
	end
end

function Controller:hasOverlay(id: string): boolean
	return self.overlays[id] ~= nil
end

-- Échantillonne une instance de base (clip simple ou arbre 1D) dans `out`.
local function evalInstance(self: any, inst: any, out: any)
	local def = inst.def
	local scratch = self.scratch2
	if def.blend then
		local b = def.blend
		local pv = self.params[b.param]
		local v = if pv then pv.value else 0
		local pts = b.points
		local n = #pts
		local lo, hi = pts[1], pts[n]
		local a, c, u = lo, lo, 0
		if v <= lo.v then
			a, c = lo, lo
		elseif v >= hi.v then
			a, c = hi, hi
		else
			for i = 1, n - 1 do
				if v >= pts[i].v and v <= pts[i + 1].v then
					a, c = pts[i], pts[i + 1]
					u = (v - a.v) / (c.v - a.v)
					break
				end
			end
		end
		local ca, cc = self.getClip(a.clip), self.getClip(c.clip)
		-- temps normalisé (phase) pour garder les clips synchrones même de durées différentes
		local ref = ca or cc
		if ref == nil then
			AnimKit.resetPose(out)
			return
		end
		local phase = if ref.loop then (inst.time / ref.dur) % 1 else math.min(1, inst.time / ref.dur)
		if ca then
			AnimKit.sample(ca, phase * ca.dur, out, (a.mirror == true) ~= (self.mirrorAll == true))
		else
			AnimKit.resetPose(out)
		end
		if u > 0 and cc and c ~= a then
			AnimKit.sample(cc, phase * cc.dur, scratch, (c.mirror == true) ~= (self.mirrorAll == true))
			AnimKit.blend(out, scratch, u, nil)
		end
	else
		local clip = self.getClip(def.clip)
		if clip == nil then
			AnimKit.resetPose(out)
			return
		end
		AnimKit.sample(clip, inst.time, out, (def.mirror == true) ~= (self.mirrorAll == true))
	end
	-- couches additives de l'état (ex. inclinaison de virage continue selon le braquage)
	if def.add then
		for _, ad in def.add do
			local pv = self.params[ad.param]
			local v = if pv then pv.value else 0
			local w = v * (ad.scale or 1)
			local mir = false
			if ad.mirrorNeg and w < 0 then
				mir, w = true, -w
			elseif w < 0 then
				w = 0
			end
			if w > 0.001 then
				local clip = self.getClip(ad.clip)
				if clip then
					local t = inst.time
					if ad.sync then
						local ref = self.getClip(def.clip or (def.blend and def.blend.points[1].clip))
						if ref then
							t = ((inst.time / ref.dur) % 1) * clip.dur
						end
					end
					AnimKit.sample(clip, t, scratch, mir ~= (self.mirrorAll == true))
					AnimKit.add(out, scratch, w, ad.mask)
				end
			end
		end
	end
end

local EVENT_BUF = {}

-- Avance de dt secondes et écrit la pose finale dans `out`. Retourne la liste (réutilisée) des événements { n, clip } franchis.
function Controller:update(dt: number, out: any): { any }
	table.clear(EVENT_BUF)
	if dt < 0 then
		dt = 0
	end
	-- paramètres lissés
	for _, p in self.params do
		if p.rate and p.value ~= p.target then
			p.value += (p.target - p.value) * (1 - math.exp(-p.rate * dt))
			if math.abs(p.target - p.value) < 1e-4 then
				p.value = p.target
			end
		end
	end
	local stack = self.stack
	local sdt = dt * self.speed
	-- fondus : l'instance la plus récente entre ; quand elle est pleine, les anciennes sont retirées
	for i, inst in stack do
		local def = inst.def
		local before = inst.time
		inst.time += sdt * (def.speed or 1)
		if i == #stack and def.event ~= false then
			local clip = if def.blend then nil else self.getClip(def.clip)
			if clip then
				AnimKit.eventsBetween(clip, before, inst.time, function(n, c)
					table.insert(EVENT_BUF, { n = n, clip = c.name })
				end)
			end
		end
		if i > 1 and inst.alpha < 1 then
			inst.alpha = math.min(1, inst.alpha + dt / math.max(1e-3, inst.fade))
		end
	end
	local last = stack[#stack]
	if last and last.alpha >= 1 and #stack > 1 then
		self.stack = { last }
		stack = self.stack
	end
	if #stack == 0 then
		AnimKit.resetPose(out)
	else
		evalInstance(self, stack[1], out)
		for i = 2, #stack do
			local inst = stack[i]
			evalInstance(self, inst, self.scratch)
			AnimKit.blend(out, self.scratch, AnimKit.Ease.smooth(inst.alpha), nil)
		end
	end
	-- surcouches
	for id, ov in self.overlays do
		local before = ov.time
		ov.time += sdt * ov.speed
		local clip = ov.clip
		if not ov.ending then
			ov.alpha = math.min(1, ov.alpha + dt / math.max(1e-3, ov.fadeIn))
			if not clip.loop and not ov.hold and ov.time >= clip.dur - ov.fadeOut then
				ov.ending = true
			end
		else
			ov.alpha -= dt / math.max(1e-3, ov.fadeOut)
		end
		AnimKit.eventsBetween(clip, before, math.min(ov.time, if clip.loop then math.huge else clip.dur), function(n, c)
			table.insert(EVENT_BUF, { n = n, clip = c.name })
		end)
		if ov.alpha <= 0 and ov.ending then
			self.overlays[id] = nil
		else
			AnimKit.sample(clip, ov.time, self.scratch, ov.mirror ~= (self.mirrorAll == true))
			local w = ov.weight * AnimKit.Ease.smooth(math.max(0, math.min(1, ov.alpha)))
			if ov.additive then
				AnimKit.add(out, self.scratch, w, ov.mask)
			else
				AnimKit.blend(out, self.scratch, w, ov.mask)
			end
		end
	end
	if self.onEvent then
		for _, e in EVENT_BUF do
			(self.onEvent :: any)(e.n, e.clip)
		end
	end
	return EVENT_BUF
end

return AnimKit
