-- ModuleScript : ReplicatedStorage/Shared/PetAnim   (éclosion 3D + animations, d'après roblox/blender/animations/PetAnim.lua)
-- Animation PROCÉDURALE des pets Blender par NOM DE PIÈCE : aucune animation à téléverser, aucun rig. États : Idle (respiration, tête, queue, oreilles),
-- Walk (pattes en diagonale, balancement), Happy (saut + queue), Sleep (tête baissée), Hatch (sortie d'œuf : squash & stretch, 0,9 s).
-- Pièces reconnues (préfixe du nom avant « _ » ou « . ») : Corps, Tete, Queue*, Aile*, Ala*, Oreilles, Patte*, Pata*, Pierna*, Brazo*, Tentaculo*, Seg1..Seg9,
-- Cola, Cuello (+ alias anglais Body, Head, Tail, Wing, Ear, Leg, Foot, Arm, Neck). La pièce RACINE (PrimaryPart, ou opts.root) n'est jamais animée.
--
-- Deux parties :
--   1. PURE (testée hors Roblox, tests/hatch3d.luau) : PetAnim.prefix, PetAnim.role, PetAnim.pose, PetAnim.phase, PetAnim.worldState. Pas de service Roblox.
--   2. PILOTE (Roblox) : PetAnim.new(model, opts) -> objet { Play, SetSpeed, Step, Recapture, Destroy, state }.
--      opts.mode = "motor" (défaut, comportement d'origine : les WeldConstraint des pièces animées deviennent des Motor6D ; modèle non ancré soudé à la racine)
--               | "cframe" (pièces ANCRÉES déplacées directement : racine.CFrame * repos * pose ; marche dans un ViewportFrame et sur les pets du monde,
--                 ancrés par le serveur, sans toucher à la réplication : seul le client voit l'animation).
--      opts.manual = true : pas de connexion Heartbeat, l'appelant appelle :Step(dt) (un seul pilote pour tous les pets du monde).
--      opts.root = BasePart racine (défaut : model.PrimaryPart, sinon la plus grosse pièce).
--      opts.species = nom du modèle (« PetChat_v2 », « pet_loup_gris_v2 ») : famille et variantes d'attaque (PetAnimMap) ; opts.scale = studs par unité
--      des courbes de combat (hauteur du pet) ; opts.moveRoot = true (mode cframe) : le mouvement global des attaques (charge, saut, roulis) déplace AUSSI la racine.
-- LOT 19 : états de combat Attack1 (mêlée), Attack2 (spécial), Hurt (coup reçu) = 0,4 à 1,2 s puis retour seul à Idle (pose de repos garantie, OnFinished(état)),
-- Faint (K.O., pose tenue jusqu'au prochain Play non-combat). Courbes pures : PetAnimCurves (roblox/blender/animations, commit 1d9f557) ; espèce -> famille :
-- PetAnimMap. SIGNES DE ROTATION NON VÉRIFIÉS dans Studio (convention des courbes : rx > 0 = tête vers le bas ; devant -Z).
-- LOT 20 : états hors combat de PetAnimMotion (roblox/blender/animations, commit ccfb68d) : IdleBreath / IdleLook / IdleTic (gigues d'Idle one-shot ;
-- a.AutoIdle = true ou opts.autoIdle les déclenche seules toutes les 6 à 12 s), Defend (guard / dodge / shield), Run / Fly / Swim (boucles ; a:Stop() = fondu
-- de sortie puis Idle ; a:PlayMove() = déplacement naturel de l'espèce), Jump, Land, Getup (relevé progressif : Play("Idle") depuis Faint passe par Getup).
-- Sans PetAnimMotion (module absent) : ces états sont refusés (Play renvoie false), PlayMove retombe sur Walk, et Faint -> Idle reste immédiat (comportement du lot 19).
-- Lua 5.x compatible (pas de +=, pas de continue, pas d'annotation de type) : la partie pure tourne aussi sous lupa (tools/run_tests.py).
local PetAnim = {}

PetAnim.HATCH_SECONDS = 0.9
PetAnim.STATES = { Idle = true, Walk = true, Happy = true, Sleep = true, Hatch = true, Attack1 = true, Attack2 = true, Hurt = true, Faint = true }
PetAnim.COMBAT = { Attack1 = true, Attack2 = true, Hurt = true, Faint = true }
-- Lot 20 : états de PetAnimMotion (courbes pures) ; refusés pendant Faint / Getup : combat + Defend ; gigues d'Idle tirées par AutoIdle.
PetAnim.MOTION = { IdleBreath = true, IdleLook = true, IdleTic = true, Defend = true, Run = true, Fly = true, Swim = true, Jump = true, Land = true, Getup = true }
PetAnim.LOOPS = { Run = true, Fly = true, Swim = true }
PetAnim.REFUSED_DOWN = { Attack1 = true, Attack2 = true, Hurt = true, Defend = true, Faint = true }
PetAnim.FIDGETS = { "IdleBreath", "IdleLook", "IdleTic" }
PetAnim.IDLE_LIKE = { Idle = true, IdleBreath = true, IdleLook = true, IdleTic = true, Getup = true }
for k in pairs(PetAnim.MOTION) do
	PetAnim.STATES[k] = true
end
-- Modules de courbes (frères dans ReplicatedStorage.Shared) ; absents hors Roblox : les tests les injectent (PetAnim.Curves, PetAnim.Map).
pcall(function()
	PetAnim.Curves = require(script.Parent:WaitForChild("PetAnimCurves"))
	PetAnim.Map = require(script.Parent:WaitForChild("PetAnimMap"))
end)
pcall(function()
	PetAnim.Motion = require(script.Parent:WaitForChild("PetAnimMotion"))
end)
-- Module Motion lié aux courbes de combat (Getup part de la pose finale de Faint) ; nil si absent. Les tests injectent PetAnim.Motion.
function PetAnim.motion()
	local M = PetAnim.Motion
	if type(M) ~= "table" or type(M.part) ~= "function" then
		return nil
	end
	if M.__boundTo ~= PetAnim.Curves and type(M.bind) == "function" and type(PetAnim.Curves) == "table" then
		M.bind(PetAnim.Curves)
		M.__boundTo = PetAnim.Curves
	end
	return M
end

-- DÉCISION PURE d'un pilote du monde (PetAnimWorld) : état courant `cur` (avec `stopping` = fondu de sortie d'une boucle en cours) et état voulu `want`.
-- Retourne "keep" (ne rien faire : la gigue d'Idle, le relevé ou le fondu continuent), "stop" (arrêt doux d'une boucle) ou "play" (jouer `want`).
function PetAnim.decide(cur, stopping, want)
	if want == nil or want == cur then
		if PetAnim.LOOPS[cur] and stopping then
			return "play" -- boucle voulue de nouveau pendant son fondu de sortie : on la relance
		end
		return "keep"
	end
	if want == "Idle" then
		if PetAnim.LOOPS[cur] then
			return stopping and "keep" or "stop"
		end
		if PetAnim.IDLE_LIKE[cur] then
			return "keep"
		end
	end
	return "play"
end
PetAnim.WALK_SPEED = 1.5 -- studs/s horizontaux au-delà desquels un pet du monde « marche »
PetAnim.HAPPY_AFTER_BORN = 2.4 -- s : un pet qui vient d'éclore dans le monde joue Hatch puis Happy pendant ce temps

PetAnim.ROLE = {
	Tete = "head",
	Cabeza = "head",
	Cabeza2 = "head",
	Head = "head",
	Queue = "tail",
	Cola = "tail",
	Tail = "tail",
	Aile = "wing",
	Ala = "wing",
	AileOs = "wing",
	Wing = "wing",
	Oreilles = "ear",
	Oreille = "ear",
	Oreja = "ear",
	Ear = "ear",
	Patte = "leg",
	Pata = "leg",
	Pierna = "leg",
	Muslo = "leg",
	Leg = "leg",
	Foot = "leg",
	Brazo = "arm",
	Manga = "arm",
	Arm = "arm",
	Tentaculo = "tentacle",
	Tentacule = "tentacle",
	Tentacle = "tentacle",
	Cuello = "neck",
	Cou = "neck",
	Neck = "neck",
	Corps = "body",
	Cuerpo = "body",
	Torso = "body",
	Body = "body",
}

-- Préfixe du nom avant le premier « _ » ou « . » (« Patte_AV__FF0000 » -> « Patte », « Queue.001 » -> « Queue »).
function PetAnim.prefix(name)
	if type(name) ~= "string" then
		return ""
	end
	return string.match(name, "^[^_%.]+") or name
end

-- Rôle d'une pièce d'après son nom, ou nil (pièce non animée). Les suffixes de côté / numéro (PatteL, PatteR, Aile1, QueueBout) restent reconnus.
function PetAnim.role(name)
	local p = PetAnim.prefix(name)
	local r = PetAnim.ROLE[p]
	if r then
		return r
	end
	if string.match(p, "^Seg%d") then
		return "seg"
	end
	local stem = string.match(p, "^(%a-)[LRGD]?%d*$") -- « PatteL » -> « Patte », « Aile2 » -> « Aile »
	if stem and stem ~= "" and PetAnim.ROLE[stem] then
		return PetAnim.ROLE[stem]
	end
	local base = string.match(p, "^(%u%l+)") -- « QueueBout » -> « Queue », « FootL » -> « Foot »
	if base and PetAnim.ROLE[base] then
		return PetAnim.ROLE[base]
	end
	return nil
end

-- Phase de désynchronisation d'une pièce (gauche / droite, avant / arrière en diagonale) : x, z = position relative à la racine, n = rang de la pièce.
function PetAnim.phase(x, z, n)
	return ((x or 0) >= 0 and 0 or math.pi) + ((z or 0) >= 0 and 0 or math.pi) + (n or 0) * 0.13
end

local function sideOf(d)
	return (d.x or 0) >= 0 and 1 or -1
end

-- POSE PURE : décalage local d'une pièce (px, py, pz en studs ; rx, ry, rz en radians, ordre CFrame.Angles) pour un état, un rôle, un temps t (s)
-- et une description d = { x, idx, phase }. Jamais d'erreur : état ou rôle inconnu -> pose neutre. Amplitudes reprises du module Blender.
function PetAnim.pose(state, role, t, d)
	d = type(d) == "table" and d or {}
	t = (type(t) == "number" and t == t) and t or 0
	local idx, ph = d.idx or 0, d.phase or 0
	local px, py, pz, rx, ry, rz = 0, 0, 0, 0, 0, 0
	if state == "Idle" then
		if role == "body" then
			py = math.sin(t * 1.6) * 0.015
		elseif role == "head" or role == "neck" then
			rx, ry = math.sin(t * 0.9) * 0.05, math.sin(t * 0.6) * 0.12
		elseif role == "tail" or role == "seg" then
			ry = math.sin(t * 2 + idx * 0.5) * 0.25
		elseif role == "ear" then
			rx = math.max(0, math.sin(t * 3 + ph)) * 0.12
		elseif role == "wing" then
			rz = math.sin(t * 1.2) * 0.06 * sideOf(d)
		elseif role == "tentacle" then
			rx, rz = math.sin(t * 1.5 + ph) * 0.1, math.sin(t * 1.1 + ph) * 0.1
		end
	elseif state == "Walk" then
		local w = t * 8
		if role == "leg" or role == "arm" then
			rx = math.sin(w + ph) * 0.55
		elseif role == "body" then
			py, rz = math.abs(math.sin(w)) * 0.03, math.sin(w) * 0.04
		elseif role == "head" or role == "neck" then
			rx = math.sin(w * 2) * 0.04
		elseif role == "tail" or role == "seg" then
			ry = math.sin(w + idx * 0.6) * 0.35
		elseif role == "wing" then
			rz = math.sin(w * 1.5) * 0.25 * sideOf(d)
		elseif role == "tentacle" then
			rx = math.sin(w + ph) * 0.3
		end
	elseif state == "Happy" then
		if role == "body" then
			py, rz = math.abs(math.sin(t * 6)) * 0.12, math.sin(t * 6) * 0.06
		elseif role == "tail" or role == "seg" then
			ry = math.sin(t * 14 + idx * 0.4) * 0.6
		elseif role == "wing" then
			rz = math.sin(t * 14) * 0.5 * sideOf(d)
		elseif role == "ear" or role == "head" then
			rx = math.sin(t * 6) * 0.12
		elseif role == "leg" then
			rx = math.sin(t * 6 + ph) * 0.2
		end
	elseif state == "Sleep" then
		if role == "body" then
			py = -0.02 + math.sin(t * 0.8) * 0.01
		elseif role == "head" or role == "neck" then
			rx = 0.35
		elseif role == "ear" then
			rx = 0.3
		end
	elseif state == "Hatch" then
		local k = math.min(1, math.max(0, t / PetAnim.HATCH_SECONDS))
		if role == "body" then
			py, rx = (1 - k) * -0.1, math.sin(k * 20) * 0.15 * (1 - k)
		elseif role == "head" or role == "neck" then
			rx = -(1 - k) * 0.6
		end
	end
	return px, py, pz, rx, ry, rz
end

-- Rebond global (racine) propre à l'état Happy : hauteur en studs (multipliée par la taille du pet par l'appelant). Pur.
function PetAnim.rootHop(state, t)
	if state == "Happy" then
		return math.abs(math.sin((t or 0) * 6)) * 0.12
	end
	return 0
end

-- ÉTAT D'UN PET DU MONDE (pur) : info = { speed (studs/s horizontaux), bornAgo (s depuis l'éclosion ou nil), night (booléen) }.
-- Hatch pendant HATCH_SECONDS après l'éclosion, puis Happy jusqu'à HAPPY_AFTER_BORN ; Walk au-delà de WALK_SPEED ; Sleep la nuit ; sinon Idle.
function PetAnim.worldState(info)
	info = type(info) == "table" and info or {}
	local born = info.bornAgo
	if type(born) == "number" and born >= 0 then
		if born < PetAnim.HATCH_SECONDS then
			return "Hatch"
		elseif born < PetAnim.HAPPY_AFTER_BORN then
			return "Happy"
		end
	end
	if type(info.speed) == "number" and info.speed > PetAnim.WALK_SPEED then
		return "Walk"
	end
	if info.night == true then
		return "Sleep"
	end
	return "Idle"
end

-- Lot 20 : état VOULU d'un pet du monde (pur). info = worldState + { follower = true (pet suiveur), move = "Run" | "Fly" | "Swim" (profil de l'espèce),
-- moveOn = false (déplacements Motion coupés : Walk) }. Suiveur : déplacement de sa famille au-delà de WALK_SPEED, sinon Idle (jamais Sleep : il suit
-- son propriétaire). Pet de la base : PetAnim.worldState.
function PetAnim.worldWant(info)
	info = type(info) == "table" and info or {}
	if info.follower == true then
		if type(info.speed) == "number" and info.speed > PetAnim.WALK_SPEED then
			if info.moveOn ~= false and PetAnim.LOOPS[info.move] then
				return info.move
			end
			return "Walk"
		end
		return "Idle"
	end
	return PetAnim.worldState(info)
end

-- Famille d'animation de combat d'un nom de modèle (« PetChat_v2 » -> quad, « pet_aigle_v2 » -> bird) : { family, a1, a2 } ; inconnu -> Map.FALLBACK (quad).
-- Pur ; `Map` facultatif (défaut : PetAnim.Map). Jamais nil si une table de correspondance est disponible.
function PetAnim.familyOf(name, Map)
	Map = Map or PetAnim.Map
	if type(Map) ~= "table" then
		return { family = "quad", a1 = "pounce", a2 = "howl" }
	end
	local n = type(name) == "string" and string.gsub(name, "_[vV]2$", "") or nil
	return (n and Map.lookup and Map.lookup(n)) or Map.FALLBACK or { family = "quad", a1 = "pounce", a2 = "howl" }
end

-- Pose de combat PURE d'une pièce (px, py, pz, rx, ry, rz ; translations multipliées par `scale`) et du mouvement global (root), via PetAnimCurves.
function PetAnim.combatPose(Curves, family, state, variant, role, t, d, scale)
	if type(Curves) ~= "table" then
		return 0, 0, 0, 0, 0, 0
	end
	d = type(d) == "table" and d or {}
	local k = scale or 1
	local px, py, pz, rx, ry, rz = Curves.part(family, state, variant, role, t, d.x or 0, d.z or 0, d.phase or 0, d.idx or 0)
	return px * k, py * k, pz * k, rx, ry, rz
end
function PetAnim.combatRoot(Curves, family, state, variant, t, scale)
	if type(Curves) ~= "table" then
		return 0, 0, 0, 0, 0, 0
	end
	local k = scale or 1
	local px, py, pz, rx, ry, rz = Curves.root(family, state, variant, t)
	return px * k, py * k, pz * k, rx, ry, rz
end

-- Nuit d'après l'heure de Lighting (ClockTime) : avant 6 h ou après 19 h 30.
function PetAnim.isNight(clock)
	return type(clock) == "number" and (clock < 6 or clock >= 19.5)
end

---------------------------------------------------------------- Pilote (Roblox uniquement)
PetAnim.__index = PetAnim

local function biggest(model)
	local best, vol = nil, -1
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") then
			local v = p.Size.X * p.Size.Y * p.Size.Z
			if v > vol then
				best, vol = p, v
			end
		end
	end
	return best
end

function PetAnim.new(model, opts)
	opts = type(opts) == "table" and opts or {}
	local self = setmetatable({}, PetAnim)
	self.model = model
	self.mode = opts.mode == "cframe" and "cframe" or "motor"
	self.root = opts.root or model.PrimaryPart or biggest(model)
	self.state = "Idle"
	self.t = 0
	self.speed = 1
	self.parts = {}
	self.scale = (type(opts.scale) == "number" and opts.scale == opts.scale and opts.scale > 0) and opts.scale or 1
	self.moveRoot = opts.moveRoot == true and self.mode == "cframe"
	self.partsOnly = opts.partsOnly == true -- lot 20 : états Motion sans mouvement global (pets du monde : le suivi et la respiration du client déplacent déjà le modèle)
	local entry = PetAnim.familyOf(opts.species)
	self.family, self.variants, self.variant = entry.family, { Attack1 = entry.a1, Attack2 = entry.a2 }, nil
	self.stopAt, self.after = nil, nil
	self.AutoIdle = opts.autoIdle == true
	self.random = type(opts.random) == "function" and opts.random or math.random
	self.idleTimer = (type(opts.idleDelay) == "number" and opts.idleDelay >= 0) and opts.idleDelay or 6
	local M = PetAnim.motion()
	self.profile = nil
	if M and type(M.profile) == "function" then
		local okP, prof = pcall(M.profile, self.family, type(opts.species) == "string" and opts.species or nil)
		self.profile = okP and prof or nil
	end
	if self.root == nil then
		return self -- modèle vide : objet inerte (Step ne fait rien)
	end
	self:Recapture()
	if not opts.manual then
		local RunService = game:GetService("RunService")
		self.conn = RunService.Heartbeat:Connect(function(dt)
			self:Step(dt)
		end)
	end
	return self
end

-- (Re)mesure la pose de repos de chaque pièce animée par rapport à la racine (à appeler si le modèle a été remis à l'échelle).
function PetAnim:Recapture()
	if self.lastG and self.root then -- racine déplacée par le mouvement global (moveRoot) : retour à sa base avant de remesurer
		pcall(function()
			self.root.CFrame = self.root.CFrame * self.lastG:Inverse()
		end)
		self.lastG = nil
	end
	for _, d in ipairs(self.parts) do
		if d.m then
			pcall(function()
				d.m:Destroy()
			end)
		end
	end
	self.parts = {}
	local root = self.root
	local n = 0
	for _, p in ipairs(self.model:GetDescendants()) do
		if p:IsA("BasePart") and p ~= root then
			local role = PetAnim.role(p.Name)
			if role then
				local rest = root.CFrame:ToObjectSpace(p.CFrame)
				local rel = rest.Position
				n = n + 1
				local d = { p = p, role = role, rest = rest, x = rel.X, z = rel.Z, phase = PetAnim.phase(rel.X, rel.Z, n), idx = tonumber(string.match(PetAnim.prefix(p.Name), "%d+$")) or 0 }
				if self.mode == "motor" then
					for _, w in ipairs(p:GetChildren()) do
						if w:IsA("WeldConstraint") then
							w:Destroy()
						end
					end
					local m = Instance.new("Motor6D")
					m.Part0 = root
					m.Part1 = p
					m.C0 = rest
					m.C1 = CFrame.new()
					m.Parent = p
					d.m = m
				end
				self.parts[#self.parts + 1] = d
			end
		end
	end
	self.rootSize = root.Size
end

-- Joue un état. Combat : rejoue même si l'état est déjà en cours ; `variant` (Attack1 / Attack2) force une variante de PetAnimCurves, (états Motion) une
-- variante de PetAnimMotion (Defend : "guard" | "dodge" | "shield"). Retourne false si refusé (état inconnu, état Motion sans module, pet K.O. ou en train
-- de se relever à qui l'on demande Attack / Hurt / Defend / Faint). Lot 20 : depuis Faint, tout autre état passe d'abord par Getup (si Motion est là).
function PetAnim:Play(state, variant)
	if not PetAnim.STATES[state] then
		return false
	end
	local M = PetAnim.motion()
	if PetAnim.MOTION[state] and not M then
		return false
	end
	if self.state == "Faint" or self.state == "Getup" then
		if PetAnim.REFUSED_DOWN[state] then
			return false
		end
		if self.state == "Getup" then
			if state ~= "Getup" then
				self.after = state -- joué à la fin du relevé
			end
			return true
		end
		if M then
			self.after = (state == "Getup") and "Idle" or state
			state = "Getup"
		end
	end
	if PetAnim.COMBAT[state] then
		self.state, self.t, self.stopAt = state, 0, nil
		self.variant = (state == "Attack1" or state == "Attack2") and (variant or self.variants[state]) or nil
		return true
	end
	if PetAnim.MOTION[state] then
		if self.state == state and PetAnim.LOOPS[state] and not self.stopAt and variant == self.variant then
			return true
		end
		self.state, self.t, self.stopAt, self.variant = state, 0, nil, variant
		return true
	end
	if state ~= self.state then
		self.state = state
		self.t = 0
		self.variant = nil
		self.stopAt = nil
	end
	return true
end

-- Lot 20 : déplacement naturel de l'espèce (Run, Fly ou Swim : PetAnimMotion.profile) ; sans Motion : Walk.
function PetAnim:PlayMove()
	local p = self.profile
	if p and type(p.move) == "string" and PetAnim.motion() then
		return self:Play(p.move)
	end
	return self:Play("Walk")
end

-- Lot 20 : arrêt doux d'une boucle Run / Fly / Swim (fondu de sortie Motion.FADE_OUT puis Idle). Sans effet sur les autres états.
function PetAnim:Stop()
	if PetAnim.LOOPS[self.state] and not self.stopAt then
		self.stopAt = self.t
	end
end

-- Lot 20 : pilote du monde : applique PetAnim.decide (ne coupe jamais une gigue d'Idle, un relevé ou un fondu en cours). Retourne la décision.
function PetAnim:Want(state)
	local act = PetAnim.decide(self.state, self.stopAt ~= nil, state)
	if act == "stop" then
		self:Stop()
	elseif act == "play" then
		if PetAnim.LOOPS[state] and self.state == state then
			self.stopAt = nil -- relance pendant le fondu de sortie, sans saut
		else
			self:Play(state)
		end
	end
	return act
end

-- Durée (s, vitesse 1) d'un état de combat (défaut : l'état courant) ; nil pour un état en boucle ou sans courbes.
function PetAnim:GetDuration(state, variant)
	local C = PetAnim.Curves
	local st = state or self.state
	local M = PetAnim.motion()
	if M and PetAnim.MOTION[st] then
		return M.duration(self.family, st, variant or self.variant)
	end
	if not (C and PetAnim.COMBAT[st]) then
		return nil
	end
	return C.duration(self.family, st, variant or self.variants[st])
end

function PetAnim:IsBusy()
	return self.state == "Attack1" or self.state == "Attack2" or self.state == "Hurt" or self.state == "Defend" or self.state == "Getup"
end

function PetAnim:SetSpeed(s)
	if type(s) == "number" and s == s then
		self.speed = s
	end
end

function PetAnim:Step(dt)
	if self.dead or self.root == nil then
		return
	end
	self.t = self.t + (dt or 0) * self.speed
	local t, st = self.t, self.state
	local rootCf = self.root.CFrame
	local C = PetAnim.Curves
	local combat = PetAnim.COMBAT[st] and C ~= nil
	local M = PetAnim.motion()
	local mot = (not combat) and M ~= nil and PetAnim.MOTION[st] == true
	local stopAt = self.stopAt
	local G = nil
	if self.lastG then -- mode cframe + moveRoot : la racine porte encore le mouvement global du pas précédent ; on retrouve sa base
		rootCf = rootCf * self.lastG:Inverse()
	end
	if combat then
		local gx, gy, gz, grx, gry, grz = PetAnim.combatRoot(C, self.family, st, self.variant, t, self.scale)
		G = CFrame.new(gx, gy, gz) * CFrame.Angles(grx, gry, grz)
	elseif mot and not self.partsOnly then
		local k = self.scale
		local gx, gy, gz, grx, gry, grz = M.root(self.family, st, self.variant, t, stopAt)
		G = CFrame.new(gx * k, gy * k, gz * k) * CFrame.Angles(grx, gry, grz)
	end
	for _, d in ipairs(self.parts) do
		local px, py, pz, rx, ry, rz
		if combat then
			px, py, pz, rx, ry, rz = PetAnim.combatPose(C, self.family, st, self.variant, d.role, t, d, self.scale)
		elseif mot then
			local k = self.scale
			px, py, pz, rx, ry, rz = M.part(self.family, st, self.variant, d.role, t, d.x or 0, d.z or 0, d.phase or 0, d.idx or 0, stopAt)
			px, py, pz = px * k, py * k, pz * k
		else
			px, py, pz, rx, ry, rz = PetAnim.pose(st, d.role, t, d)
		end
		local cf = CFrame.new(px, py, pz) * CFrame.Angles(rx, ry, rz)
		if d.m then
			d.m.Transform = G and (d.rest:Inverse() * G * d.rest * cf) or cf -- Transform = C0^-1 * G * C0 * L (module Blender)
		elseif d.p.Parent then
			d.p.CFrame = G and (rootCf * G * d.rest * cf) or (rootCf * d.rest * cf)
		end
	end
	if self.moveRoot then
		if G then
			self.root.CFrame = rootCf * G
			self.lastG = G
		elseif self.lastG then
			self.root.CFrame = rootCf
			self.lastG = nil
		end
	end
	-- fin d'un état de combat à durée (Attack1 / Attack2 / Hurt) : retour à Idle (la pose écrite ci-dessus est déjà le repos) ; Faint reste tenu
	if combat and not C.holds(st) then
		local D = C.duration(self.family, st, self.variant)
		if not D or t >= D then
			self.state, self.t, self.variant = "Idle", 0, nil
			local cb = self.OnFinished
			if type(cb) == "function" then
				pcall(cb, st)
			end
		end
	elseif mot then
		-- lot 20 : fin d'un état Motion (one-shot à durée, ou boucle après son fondu de sortie) : retour à Idle ; après Getup, l'état mis en attente
		local done
		if PetAnim.LOOPS[st] then
			done = stopAt ~= nil and t >= stopAt + (M.FADE_OUT or 0.25)
		else
			local D = M.duration(self.family, st, self.variant)
			done = (not D) or t >= D
		end
		if done then
			local nxt = (st == "Getup") and self.after or nil
			self.after, self.stopAt, self.state, self.t, self.variant = nil, nil, "Idle", 0, nil
			if nxt and nxt ~= "Idle" then
				self:Play(nxt)
			end
			local cb = self.OnFinished
			if type(cb) == "function" then
				pcall(cb, st)
			end
		end
	elseif st == "Idle" and self.AutoIdle and M then
		-- lot 20 : gigue d'Idle occasionnelle (respiration, regard, tic de la famille) toutes les 6 à 12 s ; aucun coût de plus que le pas d'Idle
		self.idleTimer = self.idleTimer - (dt or 0) * self.speed
		if self.idleTimer <= 0 then
			local r = self.random
			self.idleTimer = 6 + r() * 6
			self:Play(PetAnim.FIDGETS[r(1, #PetAnim.FIDGETS)])
		end
	end
end

-- Repos immédiat (toutes les pièces à leur pose de repos, racine comprise) et état Idle.
function PetAnim:Reset()
	self.state, self.t, self.variant = "Idle", 0, nil
	self.stopAt, self.after = nil, nil
	if self.root == nil then
		return
	end
	local rootCf = self.root.CFrame
	if self.lastG then
		rootCf = rootCf * self.lastG:Inverse()
		self.root.CFrame = rootCf
		self.lastG = nil
	end
	for _, d in ipairs(self.parts) do
		if d.m then
			d.m.Transform = CFrame.new()
		elseif d.p.Parent then
			d.p.CFrame = rootCf * d.rest
		end
	end
end

-- Remet la pose de repos (mode cframe) puis libère tout ; en mode motor, les Motor6D créés sont détruits.
function PetAnim:Destroy()
	if self.dead then
		return
	end
	self.OnFinished = nil
	if self.lastG and self.root and self.root.Parent then -- la racine revient à sa base
		pcall(function()
			self.root.CFrame = self.root.CFrame * self.lastG:Inverse()
		end)
	end
	self.lastG = nil
	self.dead = true
	if self.conn then
		self.conn:Disconnect()
		self.conn = nil
	end
	for _, d in ipairs(self.parts) do
		if d.m then
			pcall(function()
				d.m:Destroy()
			end)
		elseif self.root and d.p.Parent then
			pcall(function()
				d.p.CFrame = self.root.CFrame * d.rest
			end)
		end
	end
	self.parts = {}
end

return PetAnim
