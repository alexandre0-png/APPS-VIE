--!strict
-- EmoteRules : règles PURES des emotes, partagées par le serveur (autorité) et le client (préfiltre de l'interface).
-- Aucune dépendance Roblox : testé sous Lune (tests/emotes.luau). Le serveur ne fait jamais confiance au préfiltre client.
--
-- state (booléens et nombres déjà lus par l'appelant) :
--   alive, seated, grounded : booléens ; speed : studs/s du tronc ;
--   glisseState : 0 glisse | 1 air | 2 chute | nil ; onLift, raceLocked, inMatch, inCompetition : booléens.
-- check(cfg, req) -> ok, raison. Raisons : slot, empty, not_owned, unknown, cooldown, dead, seated, air, crash, fast,
-- lift, race, match, competition.

local Rules = {}

Rules.Reasons = {
	"slot",
	"empty",
	"not_owned",
	"unknown",
	"cooldown",
	"dead",
	"seated",
	"air",
	"crash",
	"fast",
	"lift",
	"race",
	"match",
	"competition",
}

-- Raisons qui verrouillent TOUTE la barre (état du joueur) et non une case isolée.
Rules.StateReasons = {
	dead = true,
	seated = true,
	air = true,
	crash = true,
	fast = true,
	lift = true,
	race = true,
	match = true,
	competition = true,
}

local function finite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

-- Premier motif de blocage lié à l'ÉTAT du joueur (hors possession et cooldown). playing = un emote est en cours :
-- seuil de vitesse d'interruption (plus large) au lieu du seuil de démarrage.
function Rules.stateBlock(cfg: any, state: any, playing: boolean?): string?
	if type(state) ~= "table" then
		return "dead"
	end
	if state.alive ~= true then
		return "dead"
	end
	if state.seated == true then
		return "seated"
	end
	if state.onLift == true then
		return "lift"
	end
	if state.raceLocked == true or state.inCompetition == true then
		return if state.raceLocked == true then "race" else "competition"
	end
	if state.inMatch == true then
		return "match"
	end
	if state.glisseState == 2 then
		return "crash"
	end
	if state.glisseState == 1 or state.grounded ~= true then
		return "air"
	end
	local limit = if playing then cfg.InterruptSpeed else cfg.StartMaxSpeed
	local speed = state.speed
	if not finite(speed) or (speed :: number) > limit then
		return "fast"
	end
	return nil
end

-- Case d'emote vue depuis les données du joueur : (itemId?, motif). Motif nil = jouable côté données.
function Rules.slotItem(cfg: any, slot: any, equipped: any, inventory: any): (string?, string?)
	if type(slot) ~= "number" or slot ~= slot or slot % 1 ~= 0 or slot < 1 or slot > #cfg.Slots then
		return nil, "slot"
	end
	local key = cfg.Slots[slot]
	local id = if type(equipped) == "table" then equipped[key] else nil
	if type(id) ~= "string" or id == "" then
		return nil, "empty"
	end
	if type(inventory) ~= "table" or inventory[id] ~= true then
		return id, "not_owned"
	end
	if cfg.Defs[id] == nil then
		return id, "unknown"
	end
	return id, nil
end

-- Décision complète. req = { slot, equipped, inventory, state, now, lastAt? }.
function Rules.check(cfg: any, req: any): (boolean, string?, string?)
	local id, why = Rules.slotItem(cfg, req.slot, req.equipped, req.inventory)
	if why then
		return false, why, id
	end
	local block = Rules.stateBlock(cfg, req.state, false)
	if block then
		return false, block, id
	end
	if finite(req.lastAt) and finite(req.now) and (req.now :: number) - (req.lastAt :: number) < cfg.Cooldown then
		return false, "cooldown", id
	end
	return true, nil, id
end

-- Un emote en cours doit-il s'arrêter ? overSince = horloge du premier instant au-dessus du seuil (nil si en dessous) :
-- une vitesse élevée n'interrompt qu'au bout de cfg.InterruptDelay ; tout autre motif interrompt aussitôt.
function Rules.shouldStop(cfg: any, state: any, overSince: number?, now: number): boolean
	local block = Rules.stateBlock(cfg, state, true)
	if block == nil then
		return false
	end
	if block == "fast" then
		return overSince ~= nil and now - overSince >= cfg.InterruptDelay
	end
	return true
end

return Rules
