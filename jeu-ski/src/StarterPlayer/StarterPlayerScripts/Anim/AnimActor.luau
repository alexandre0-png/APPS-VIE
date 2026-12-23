--!strict
-- AnimActor : pilote le personnage LOCAL à pied avec les clips AnimKit (foot_*, lift_sit, don/doff_skis, race_*, snow_*, podium_*).
-- Une seule liaison + un contrôleur par personnage, une seule connexion PreSimulation tant qu'une base ou une surcouche est active.
-- Prise de contrôle comptée (AnimBinding.acquire/release) : le script Animate d'origine est restauré dès que plus rien n'est joué.
-- Cosmétique et local : aucune écriture physique, aucune autorité. Refuse de piloter un joueur qui glisse (GlisseAnimator a la main).
-- NON vérifié hors Studio (docs/CHECKLIST-TEST-STUDIO.md, section Animations).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local EmoteState = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("EmoteState")) :: any
local Kit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("AnimKit")) :: any
local AnimGraphs = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("AnimGraphs")) :: any
local AnimBinding = require(script.Parent:WaitForChild("AnimBinding")) :: any

local player = Players.LocalPlayer
local AnimActor = {}

type Actor = { character: Model, bind: any, ctl: any, pose: any, base: string?, conn: RBXScriptConnection?, forced: boolean, pinState: string?, pinUntil: number }
local actor: Actor? = nil

local function release()
	local a = actor
	if not a then
		return
	end
	actor = nil
	if a.conn then
		a.conn:Disconnect()
	end
	if a.forced then
		EmoteState.set(a.character, false) -- GlisseAnimator reprend les articulations
	end
	a.bind:release()
end

local function step(dt: number)
	local a = actor
	if not a then
		return
	end
	if not a.bind:valid() or a.character ~= player.Character then
		release()
		return
	end
	if a.pinState ~= nil and os.clock() >= a.pinUntil then
		a.pinState = nil
		a.bind.system = "foot"
		a.base = nil -- scène terminée : la base repart de FootAnim (ou Animate / GlisseAnimator reprennent)
		if a.forced then
			release()
			return
		end
	end
	if a.pinState == nil and player:GetAttribute("Ski_Riding") == true then
		release()
		return
	end
	if a.base == nil and next(a.ctl.overlays) == nil then
		release() -- plus rien à jouer : Animate repris
		return
	end
	a.ctl:update(dt, a.pose)
	a.bind:write(a.pose)
end

local function ensure(force: boolean?): Actor?
	local character = player.Character
	if not character then
		return nil
	end
	if actor and actor.character == character then
		return actor
	end
	release()
	local riding = player:GetAttribute("Ski_Riding") == true
	if riding and not force then
		return nil
	end
	local bind = AnimBinding.new(character, "foot")
	if not bind then
		return nil -- R6 ou rig incomplet : on laisse Animate
	end
	bind:acquire()
	local a: Actor = {
		character = character,
		bind = bind,
		ctl = Kit.newController(AnimGraphs.foot, AnimBinding.getClip),
		pose = Kit.newPose(),
		base = nil,
		conn = nil,
		forced = riding,
		pinState = nil,
		pinUntil = 0,
	}
	if riding then
		EmoteState.set(character, true) -- à ski : GlisseAnimator n'écrit pas pendant la scène
	end
	a.conn = RunService.PreSimulation:Connect(step)
	actor = a
	return a
end

-- Base en boucle (état du graphe AnimGraphs.foot) ; nil = plus de base (la surcouche en cours finit, puis Animate revient).
function AnimActor.setBase(state: string?, rate: number?)
	if state == nil then
		if actor then
			actor.base = nil
		end
		return
	end
	local a = ensure()
	if not a or a.pinState ~= nil then
		return -- une scène épinglée (départ, arrivée, podium) garde la main
	end
	if a.base ~= state then
		a.base = state
		a.ctl:play(state)
	end
	a.ctl.speed = rate or 1
end

-- Clip joué une fois par-dessus la base (boucle : jusqu'à stop). opts : { hold?, fadeIn?, fadeOut?, speed?, onEvent? }.
-- Retourne l'identifiant ou nil (joueur à ski, R6, clip absent).
function AnimActor.cue(clipName: string, opts: any?): string?
	local a = ensure()
	if not a then
		return nil
	end
	if a.base == nil then
		a.base = "idle"
		a.ctl:play("idle")
	end
	local o = opts or {}
	a.ctl.onEvent = o.onEvent
	local id = a.ctl:overlay(clipName, { fadeIn = o.fadeIn or 0.12, fadeOut = o.fadeOut or 0.25, hold = o.hold, speed = o.speed })
	return id
end

-- Scène : impose un état du graphe pendant `seconds` (départ de course, arrivée, podium), même à ski (GlisseAnimator cède via
-- EmoteState). Retourne false si indisponible (R6, rig incomplet, clip absent).
function AnimActor.pin(state: string, seconds: number): boolean
	if AnimGraphs.foot.states[state] == nil then
		return false
	end
	local a = ensure(true)
	if not a then
		return false
	end
	a.pinState = state
	a.bind.system = "scene" -- fondu propre à la scène (AnimHandoff) depuis la marche ou la glisse
	a.pinUntil = os.clock() + seconds
	a.base = state
	a.ctl.speed = 1
	a.ctl:play(state, { restart = true })
	return true
end

function AnimActor.unpin()
	if actor and actor.pinState then
		actor.pinUntil = 0
	end
end

function AnimActor.stop(id: string?, fadeOut: number?)
	if actor and id then
		actor.ctl:stopOverlay(id, fadeOut)
	end
end

function AnimActor.hasCue(id: string?): boolean
	return actor ~= nil and id ~= nil and actor.ctl:hasOverlay(id)
end

function AnimActor.active(): boolean
	return actor ~= nil
end

player.CharacterRemoving:Connect(release)

return AnimActor
