--!strict
-- GlisseAnimator : applique GlissePose aux Motor6D (R15) du joueur local, et anime aussi les autres skieurs à partir
-- de ce qui est répliqué (CFrame/vitesse de la HumanoidRootPart, attributs GlisseDiscipline / GlisseState),
-- car Motor6D.Transform n'est pas répliqué. Écrit en PreSimulation, après l'Animator.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Registre local des personnages animés par un emote (Shared/EmoteState) : leurs articulations appartiennent à l'emote.
local EmoteState = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("EmoteState")) :: any
-- Moteur d'animation par clips (AnimKit) : rendu principal en R15 ; l'ancien rendu procédural (GlissePose) reste le repli
-- R6 / clips absents. Cosmétique pur : lecture de l'état physique, aucune écriture dans la physique ni côté serveur.
local Kit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("AnimKit")) :: any
local Lod = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("AnimLod")) :: any
local AnimConfig = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("AnimConfig")) :: any
local AnimGraphs = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("AnimGraphs")) :: any
local GlisseAnimGraph = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("Glisse"):WaitForChild("GlisseAnimGraph")) :: any
local AnimBinding = require(script.Parent.Parent:WaitForChild("Anim"):WaitForChild("AnimBinding")) :: any
-- Liaison animation <-> physique (lot 3 du ressenti) : inclinaison lissée, carre des skis, flexions, pieds posés par cinématique
-- inverse. Logique pure (GlisseAnimLink, AnimIK, AnimRig) ; ce module ne fait que lire la CFrame de la racine et lancer les rayons.
local Rig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("AnimRig")) :: any
local IK = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("AnimIK")) :: any
local Link = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("Glisse"):WaitForChild("GlisseAnimLink")) :: any
local LinkConfig = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("GlisseLink")) :: any
Link.use(Rig, IK)
local UserInputService = game:GetService("UserInputService")

local GlisseAnimator = {}
GlisseAnimator.__index = GlisseAnimator

local JOINTS = {
	"LeftHip",
	"RightHip",
	"LeftKnee",
	"RightKnee",
	"LeftAnkle",
	"RightAnkle",
	"Waist",
	"Neck",
	"LeftShoulder",
	"RightShoulder",
	"LeftElbow",
	"RightElbow",
}

local function findMotors(character: Model): { [string]: any }
	local motors = {}
	for _, d in character:GetDescendants() do
		if Rig.isJoint(d) then
			motors[d.Name] = d
		end
	end
	return motors
end

-- R6 : écrit la pose sur les 6 Motor6D. Angles donnés dans le repère de la pièce parente (rotation de C0 retirée, comme EmoteRig).
local HIP_R6 = Vector3.new(0, -1, 0) -- hanches dans le repère du buste (demi-hauteur du Torso)
local function angles(a: { number }): CFrame
	return CFrame.Angles(a[1], a[2], a[3])
end
local function writeR6(motor: any, cf: CFrame)
	if motor then
		local rc = motor.C0.Rotation
		motor.Transform = rc:Inverse() * cf * rc
	end
end
local function applyR6(m: { [string]: any }, p: any)
	-- pivot vertical d'abord, flexion ensuite : les hanches restent à la même hauteur, aucun pied ne se soulève
	local torso = CFrame.Angles(0, p.torso[2], 0) * CFrame.Angles(p.torso[1], 0, p.torso[3])
	local back = torso:Inverse()
	writeR6(m.RootJoint, CFrame.new(HIP_R6 - torso * HIP_R6) * torso) -- pivot aux hanches : les pieds ne bougent pas
	writeR6(m["Left Hip"], back * angles(p.legL))
	writeR6(m["Right Hip"], back * angles(p.legR))
	writeR6(m["Left Shoulder"], angles(p.armL))
	writeR6(m["Right Shoulder"], angles(p.armR))
	writeR6(m.Neck, angles(p.neck))
end

function GlisseAnimator.new(cfg: any, Pose: any): any
	return setmetatable({
		cfg = cfg,
		Pose = Pose,
		rigs = {} :: { [Model]: any }, -- personnage -> { motors, pose, lastPos }
	}, GlisseAnimator)
end

-- Sans Motor6D « Root » (R6, rig incomplet, personnage en cours de chargement) le rig n'est PAS reconstruit à chaque image :
-- les moteurs sont recherchés de nouveau au plus une fois par seconde, et la mémoire de liaison (inclinaison, lèvre, sol)
-- survit à toute reconstruction.
local MOTOR_RETRY = 1
local TURN_FADE = 0.35 -- s : demi-tour du regard et du buste quand la planche repart par l'autre bout
function GlisseAnimator:_rig(character: Model): any
	local rig = self.rigs[character]
	local rebuild = rig == nil
	if rig ~= nil then
		local rootMotor = rig.motors.Root
		if rootMotor ~= nil then
			rebuild = rootMotor.Parent == nil
		else
			rebuild = os.clock() - rig.checked >= MOTOR_RETRY
		end
	end
	if rebuild then
		local old = rig
		rig = { motors = findMotors(character), pose = self.Pose.new(), proxy = nil, checked = os.clock() }
		self.rigs[character] = rig
		if old == nil then
			-- une seule connexion par personnage (pas à chaque reconstruction du rig)
			character.Destroying:Once(function()
				self.rigs[character] = nil
			end)
		else
			rig.link, rig.hrp, rig.ground = old.link, old.hrp, old.ground
		end
	end
	return rig
end

-- Mémoire de liaison d'un personnage (créée à la demande).
function GlisseAnimator:_link(rig: any): any
	local link = rig.link
	if link == nil then
		link = Link.new()
		rig.link = link
		rig.hrp = { r = table.create(9, 0), p = { 0, 0, 0 } }
	end
	return link
end

-- Joueur local : avance l'inclinaison visuelle et l'angle des skis AVANT l'écriture de la CFrame de la racine (GlisseClient
-- l'incline avec `bank`). Retourne la mémoire de liaison (champs bank, edgeL, edgeR…).
function GlisseAnimator:drive(character: Model, s: any, discipline: string, dt: number): any
	local rig = self:_rig(character)
	local link = self:_link(rig)
	local disc = self.cfg.disciplines[discipline]
	Link.drive(link, LinkConfig, s, if disc then disc.skidMaxAngle else 0, self.cfg.pose.leanMax, dt)
	rig.driven = true
	return link
end

-- Sol lu par les pieds d'un personnage : fermeture créée une fois par personnage (aucune allocation par image), réglée à
-- chaque image par `_applyLink` : soit un plan (point + normale, unités du rig), soit le lecteur de terrain (rayons).
local function newGround(): any
	local g: any = { probe = nil, refY = 0, scale = 1, px = 0, py = 0, pz = 0, nx = 0, ny = 1, nz = 0 }
	g.fn = function(x: number, z: number): (number?, number?, number?, number?)
		local probe = g.probe
		if probe then
			local scale = g.scale
			local y, nx, ny, nz = probe(x * scale, g.refY, z * scale)
			if y == nil then
				return nil
			end
			return y / scale, nx, ny, nz
		end
		local ny = g.ny
		if ny < 0.05 then
			return nil
		end
		return g.py - (g.nx * (x - g.px) + g.nz * (z - g.pz)) / ny, g.nx, ny, g.nz
	end
	return g
end

local function setPlane(g: any, px: number, py: number, pz: number, nx: number, ny: number, nz: number)
	g.probe = nil
	g.px, g.py, g.pz, g.nx, g.ny, g.nz = px, py, pz, nx, ny, nz
end

-- Pieds sur la neige. env (joueur local) : { probe = lecteur hauteur + normale (GlisseGround.newProbe), rootOffset, tLip, rays } ;
-- nil = autre joueur (aucun rayon : plan de la racine). Modifie rig.out sur place.
function GlisseAnimator:_applyLink(character: Model, rig: any, s: any, discipline: string, dt: number, state: string, env: any?)
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	local link = self:_link(rig)
	local scale = math.max(rig.bind.rootScale or 1, 0.1)
	local hrp = rig.hrp
	local cf = root.CFrame
	local r = hrp.r
	local x, y, z
	x, y, z, r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[8], r[9] = cf:GetComponents()
	-- unités du rig : le monde est ramené à l'échelle des jambes de l'avatar
	hrp.p[1], hrp.p[2], hrp.p[3] = x / scale, y / scale, z / scale
	local board = discipline == "snowboard"
	local mode = if board then LinkConfig.ik.board else LinkConfig.ik.ski
	local planted = s.grounded ~= false and not s.crashed and not s.grinding
	local contact = if planted then 1 else 0
	local offset = (if env then env.rootOffset else 3 * scale) / scale
	local ux, uy, uz = r[2], r[5], r[8]
	local g = rig.ground
	if g == nil then
		g = newGround()
		rig.ground = g
	end
	if board then
		-- la planche est soudée à la racine : les pieds restent sur son dessus, en l'air aussi
		contact = if s.crashed then 0 else 1
		local o = -(offset - mode.top)
		setPlane(g, hrp.p[1] + ux * o, hrp.p[2] + uy * o, hrp.p[3] + uz * o, ux, uy, uz)
	elseif env and env.rays and env.probe and s.pos then
		g.probe, g.scale, g.refY = env.probe, scale, s.pos.Y
		if not planted and not s.crashed and not s.grinding and s.vel and s.vel.Y < 0 then
			-- en descente, près de la neige : les jambes vont chercher le sol avant la réception
			local gy = env.probe(s.pos.X, s.pos.Y, s.pos.Z)
			if gy then
				contact = math.clamp(1 - (s.pos.Y - gy) / LinkConfig.ik.airReach, 0, 1)
			end
		end
	elseif env and s.pos and s.normal and planted then
		-- budget bas : plan du sol lu par la physique (aucun rayon de plus)
		local n = s.normal
		setPlane(g, s.pos.X / scale, s.pos.Y / scale, s.pos.Z / scale, n.X, n.Y, n.Z)
	else
		-- autre joueur (ou budget bas en l'air) : plan de la racine (son roulis porte déjà l'inclinaison), carre non ajoutée
		link.edgeL, link.edgeR = 0, 0
		setPlane(g, hrp.p[1] - ux * offset, hrp.p[2] - uy * offset, hrp.p[3] - uz * offset, ux, uy, uz)
	end
	local comp = Link.compress(link, LinkConfig, s, if env then env.tLip else nil, dt)
	link.keepLift = state == "push"
	-- bascule visuelle puis jambes ; la racine elle-même reste exacte. Joueur local à ski seulement : l'état physique est
	-- connu, et une planche est soudée à la racine (le corps la suit d'un bloc, sinon les jambes encaissent l'écart)
	Link.body(link, LinkConfig, rig.out, hrp, if env and s.pos and not board then s else nil, offset, g.fn, mode, contact, planted, comp, dt)
end

-- Rendu par clips. Retourne false si indisponible (R6, clips absents) : l'appelant retombe sur GlissePose.
function GlisseAnimator:_applyClips(character: Model, rig: any, s: any, discipline: string, dt: number, grab: string?, env: any?): boolean
	local bind = rig.bind
	if bind == false then
		return false -- R6 ou rig incomplet : repli GlissePose (déjà constaté)
	end
	if bind == nil or not bind:valid() then
		if bind then
			bind:release() -- ancienne liaison invalide : rend sa prise de contrôle
		end
		bind = AnimBinding.new(character, "glisse")
		rig.bind = bind or false
		rig.ctl = nil
		if bind then
			bind:acquire() -- Animate coupé tant que le clip pilote le corps ; restauré par clear()
		end
	end
	if not bind then
		return false
	end
	local graph = if discipline == "snowboard" then AnimGraphs.board else AnimGraphs.ski
	if rig.ctl == nil or rig.ctlDiscipline ~= discipline then
		rig.ctl = Kit.newController(graph, AnimBinding.getClip)
		rig.ctlDiscipline = discipline
		rig.mem = GlisseAnimGraph.new()
		rig.out = Kit.newPose()
	end
	-- planche : les clips regardent vers la pointe qui MÈNE (-X, regular). En switch (ou goofy) c'est l'autre bout : tout le contrôleur
	-- est mis en miroir, sinon le skieur regarderait l'amont. Fondu depuis la pose affichée (aucun saut à la réception en switch).
	local side = 1
	if discipline == "snowboard" then
		side = Link.leadSide(rig, self.cfg.disciplines.snowboard.stanceSide or 1, s)
		local mirror = side < 0
		if rig.ctl.mirrorAll ~= mirror then
			if rig.led then
				rig.turnFrom = rig.turnFrom or Kit.newPose()
				Kit.copyPose(rig.turnFrom, rig.out)
				rig.turn = 0
			end
			rig.ctl.mirrorAll = mirror
		end
		rig.led = true
	else
		rig.led, rig.turn = nil, nil
	end
	local leanMax = self.cfg.pose.leanMax
	local state, params = GlisseAnimGraph.decide(rig.mem, s, discipline, dt, leanMax, AnimGraphs.leanSign)
	-- inclinaison des clips : valeur lissée de la liaison (aucun saut quand l'état physique change)
	local link = self:_link(rig)
	if not rig.driven then
		local disc = self.cfg.disciplines[discipline]
		Link.drive(link, LinkConfig, s, if disc then disc.skidMaxAngle else 0, leanMax, dt)
	end
	rig.driven = false
	local lean = math.clamp(link.lean * AnimGraphs.leanSign, -1, 1)
	if discipline == "snowboard" then
		-- lean > 0 = virage à gauche : carre de talons en regular (le corps regarde à droite de la descente), d'orteils quand l'autre bout mène
		params.toe, params.heel = math.clamp(-lean * side, 0, 1), math.clamp(lean * side, 0, 1)
	else
		params.lean = lean
	end
	local ctl = rig.ctl
	for name, v in params do
		ctl:setParam(name, v)
	end
	ctl:play(state)
	-- grab : surcouche partielle tant qu'il est tenu et que le personnage est en l'air
	local gid = rig.grabId
	local clipName = if grab and not s.grounded then AnimGraphs.grabClip[grab] else nil
	if clipName ~= rig.grabClip then
		if gid then
			ctl:stopOverlay(gid, 0.15)
			rig.grabId = nil
		end
		rig.grabClip = clipName
		if clipName then
			rig.grabId = ctl:overlay(clipName, { id = "grab", hold = true, fadeIn = 0.12, fadeOut = 0.18 })
		end
	end
	ctl:update(dt, rig.out)
	if rig.turn then
		rig.turn = math.min(1, rig.turn + dt / TURN_FADE)
		Kit.blend(rig.out, rig.turnFrom, 1 - Kit.Ease.smooth(rig.turn), nil)
		if rig.turn >= 1 then
			rig.turn = nil
		end
	end
	self:_applyLink(character, rig, s, discipline, dt, state, env)
	bind:write(rig.out)
	return true
end

-- env : seulement pour le joueur local (voir _applyLink).
function GlisseAnimator:apply(character: Model, s: any, discipline: string, dt: number, grab: string?, env: any?)
	if EmoteState.isActive(character) then
		return -- un emote pilote les Motor6D de ce personnage : on ne les réécrit pas
	end
	local rig = self:_rig(character)
	if self:_applyClips(character, rig, s, discipline, dt, grab, env) then
		return
	end
	local out = self.Pose.update(rig.pose, self.cfg, s, discipline, dt)
	local m = rig.motors
	if m.RootJoint then
		applyR6(m, self.Pose.toR6(out, s.crashed == true))
		return
	end
	for _, name in JOINTS do
		local motor = m[name]
		local a = out.joints[name]
		if motor then
			if a then
				-- angles exprimés dans le repère de la pièce parente : Transform = rc⁻¹ · pose · rc, rc = rotation de C0
				-- (identité en R15 ; en R6 le Neck a un C0 tourné, sans quoi le lacet de la tête devient un roulis)
				local rc = motor.C0.Rotation
				motor.Transform = rc:Inverse() * CFrame.Angles(a[1], a[2], a[3]) * rc
			else
				motor.Transform = CFrame.identity
			end
		end
	end
	local root = m.Root
	if root then
		root.Transform = CFrame.new(0, -out.rootDrop, 0)
	end
end

function GlisseAnimator:clear(character: Model)
	local rig = self.rigs[character]
	if rig then
		if rig.bind then
			rig.bind:release() -- restaure Animate (si le joueur n'est plus piloté ailleurs) et remet les Transform à zéro
		else
			-- repli sans liaison (R6, rig incomplet) : ce module est le seul écrivain, il remet lui-même à zéro
			for _, motor in rig.motors do
				motor.Transform = CFrame.identity
			end
		end
		self.rigs[character] = nil
	end
end

-- Autres joueurs : état approximé depuis la réplication.
function GlisseAnimator:updateOthers(localPlayer: Player, dt: number)
	local cam = workspace.CurrentCamera
	local eye = if cam then cam.CFrame.Position else Vector3.zero
	local maxD = self.cfg.pose.othersMaxDistance
	-- LOD d'animation : pleine qualité près de la caméra, 15 Hz au milieu, rien au loin ; plafonds par qualité (AnimLod)
	local lodCfg = Lod.resolve(AnimConfig, localPlayer:GetAttribute("Ski_Quality"), UserInputService.TouchEnabled)
	local cands = {}
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if player ~= localPlayer and character and root then
			table.insert(cands, { id = character, dist = (root.Position - eye).Magnitude })
		end
	end
	self.lodPrev = Lod.plan(lodCfg, cands, self.lodPrev)
	-- personnages qui ne sont plus pilotés (parti, hors portée, plus à ski) : relâche la prise de contrôle
	local seen: { [Model]: boolean } = {}
	self.lodClock = (self.lodClock or 0) + dt
	for _, player in Players:GetPlayers() do
		if player ~= localPlayer then
			local character = player.Character
			local disc = character and character:GetAttribute("GlisseDiscipline")
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			local level = if character then self.lodPrev[character] or 0 else 0
			if character and root and (disc == "ski" or disc == "snowboard") and (root.Position - eye).Magnitude <= maxD and level > 0 then
				seen[character] = true
				local rig = self:_rig(character)
				local pdt = dt
				if level == 1 then
					-- demi-qualité : pose recalculée à cadence réduite, avec le dt cumulé
					rig.acc = (rig.acc or 0) + dt
					if rig.acc < Lod.interval(lodCfg, 1) then
						continue
					end
					pdt = rig.acc
					rig.acc = 0
				else
					rig.acc = 0
				end
				local proxy = rig.proxy
				if not proxy then
					proxy = { tuck = 0, jumpCharge = 0, lastImpact = 0, bumpOffset = 0, stability = 1, bank = 0 }
					rig.proxy = proxy
				end
				local vel = root.AssemblyLinearVelocity
				local speed = vel.Magnitude
				local state = character:GetAttribute("GlisseState")
				proxy.speed = speed
				proxy.vel = vel -- vitesse verticale d'impact : flexion d'amorti à la réception
				proxy.crashed = state == 2
				proxy.along = vel:Dot(root.CFrame.RightVector) -- planche : bout qui mène
				proxy.grounded = state ~= 1
				proxy.tuck = math.clamp((speed - 55) / 30, 0, 1)
				-- roulis de la racine (la racine porte l'inclinaison de virage)
				-- (ski : axe droit du corps ; planche de profil : axe avant du corps). Signe à valider dans Studio.
				local axis = if disc == "snowboard" then root.CFrame.LookVector else root.CFrame.RightVector
				proxy.bank = math.asin(math.clamp(-axis.Y, -1, 1))
				self:apply(character, proxy, disc, pdt)
			end
		end
	end
	for character in self.rigs do
		if not seen[character] and character ~= localPlayer.Character then
			self:clear(character)
		end
	end
end

return GlisseAnimator
