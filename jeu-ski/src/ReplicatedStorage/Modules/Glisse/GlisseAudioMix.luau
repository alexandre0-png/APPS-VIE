--!strict
-- GlisseAudioMix : mixage PUR des sons de glisse (testé sous Lune). GlisseAudio (client) applique ces valeurs aux Sound.
--   loops(cfg, st, reduced) -> { wind = {volume, pitch}, carve = {...}, skid = {...} }
--   oneShot(cfg, event)     -> nom du son ponctuel et volume, ou nil
-- cfg.audio = { windMinSpeed, windRefSpeed, windAirBoost, carveMinSpeed, sounds = { [nom] = { id, volume, pitch?, looped? } } }

local Mix = {}

local function clamp(x: number, a: number, b: number): number
	return if x < a then a elseif x > b then b else x
end

local function num(x: any): number
	return if type(x) == "number" and x == x and x ~= math.huge and x ~= -math.huge then x else 0
end

-- Un son est jouable si son identifiant est renseigné (id vide = son manquant : silence, voir docs/SONS_GLISSE.md).
function Mix.available(cfg: any, name: string): boolean
	local s = cfg.audio.sounds[name]
	return s ~= nil and type(s.id) == "string" and s.id ~= ""
end

function Mix.loops(cfg: any, st: any): any
	local ac = cfg.audio
	local speed = num(st and st.speed)
	local frac = clamp((speed - ac.windMinSpeed) / math.max(1, ac.windRefSpeed - ac.windMinSpeed), 0, 1)
	local airborne = st ~= nil and not st.grounded and not st.crashed
	local wind = frac * (if airborne then ac.windAirBoost else 1)
	local onSnow = st ~= nil and st.grounded and not st.crashed and speed >= ac.carveMinSpeed
	local edge = clamp(math.abs(num(st and st.edge)), 0, 1)
	local skid = clamp(num(st and st.skid), 0, 1)
	local carveVol = if onSnow and st.carving then edge * (0.4 + 0.6 * frac) else 0
	local skidVol = if onSnow and (st.skidding or st.plowing) then math.max(skid, 0.35) * (0.5 + 0.5 * frac) else 0
	return {
		wind = { volume = clamp(wind, 0, 1), pitch = 0.8 + 0.5 * frac },
		carve = { volume = clamp(carveVol, 0, 1), pitch = 0.9 + 0.3 * frac },
		skid = { volume = clamp(skidVol, 0, 1), pitch = 0.85 + 0.25 * frac },
	}
end

-- Événement physique ou de chrono -> son ponctuel (nom) et volume relatif 0..1.
function Mix.oneShot(cfg: any, e: any): (string?, number)
	if type(e) ~= "table" then
		return nil, 0
	end
	if e.type == "land" then
		return "land", clamp(0.35 + num(e.impact) / 80, 0, 1)
	elseif e.type == "crash" then
		return "crash", 1
	elseif e.type == "takeoff" then
		return "takeoff", clamp(num(e.speed) / cfg.audio.windRefSpeed, 0.3, 1)
	elseif e.type == "chrono_start" then
		return "gateStart", 1
	elseif e.type == "chrono_finish" then
		return "gateFinish", 1
	end
	return nil, 0
end

return Mix
