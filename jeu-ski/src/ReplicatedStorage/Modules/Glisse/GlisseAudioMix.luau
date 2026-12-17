--!strict
-- GlisseAudioMix : mixage PUR des sons de glisse (testé sous Lune). GlisseAudio (client) applique ces valeurs aux Sound.
-- Identifiants et volumes de base : Config/Sounds (source unique, champ `vol` réglable à l'oreille) ; GlisseConfig.audio
-- ne fait que nommer quel son de Config/Sounds joue quel rôle et régler les courbes.
--   resolve(cfg, Sounds, role) -> SoundId ("rbxassetid://…") et entrée, ou nil (id 0 / absent : silence, sans avertissement)
--   loops(cfg, st)             -> { windLow, windHigh, glide, carve, skid = { volume 0..1, pitch } }
--   oneShot(cfg, event)        -> rôle du son ponctuel et volume relatif, ou nil
--   stepInterval(cfg, speed)   -> secondes entre deux pas dans la neige (à pied), ou nil à l'arrêt

local Mix = {}

local function clamp(x: number, a: number, b: number): number
	return if x < a then a elseif x > b then b else x
end

local function num(x: any): number
	return if type(x) == "number" and x == x and x ~= math.huge and x ~= -math.huge then x else 0
end

function Mix.resolve(cfg: any, Sounds: any, role: string): (string?, any)
	local key = cfg.audio.roles[role]
	local entry = if type(key) == "string" and type(Sounds) == "table" then Sounds[key] else nil
	if type(entry) ~= "table" then
		return nil, nil
	end
	local id = entry.id
	if type(id) == "number" and id > 0 and id == math.floor(id) then
		return "rbxassetid://" .. string.format("%d", id), entry
	elseif type(id) == "string" and (id:find("^rbxassetid://%d+$") or id:find("^rbxasset://")) then
		return id, entry
	end
	return nil, nil
end

function Mix.loops(cfg: any, st: any): any
	local ac = cfg.audio
	local speed = num(st and st.speed)
	local frac = clamp((speed - ac.windMinSpeed) / math.max(1, ac.windRefSpeed - ac.windMinSpeed), 0, 1)
	local airborne = st ~= nil and not st.grounded and not st.crashed
	local wind = frac * (if airborne then ac.windAirBoost else 1)
	-- vent léger aux vitesses moyennes, relayé par le vent fort (fondu croisé autour de windCrossover)
	local x = ac.windCrossover
	local high = clamp((frac - x * 0.6) / math.max(0.05, 1 - x * 0.6), 0, 1)
	local low = clamp(frac / math.max(0.05, x), 0, 1) * (1 - 0.7 * high)
	local grinding = st ~= nil and st.grinding == true
	local onSnow = st ~= nil and st.grounded and not st.crashed and not grinding and speed >= ac.carveMinSpeed
	local edge = clamp(math.abs(num(st and st.edge)), 0, 1)
	local skid = clamp(num(st and st.skid), 0, 1)
	local carveVol = if onSnow and st.carving then edge * (0.4 + 0.6 * frac) else 0
	local skidVol = if onSnow and (st.skidding or st.plowing) then math.max(skid, 0.35) * (0.5 + 0.5 * frac) else 0
	local glideVol = if onSnow then (0.35 + 0.65 * frac) * (1 - 0.5 * math.max(carveVol, skidVol)) else 0
	local boost = if airborne then ac.windAirBoost else 1
	return {
		windLow = { volume = clamp(low * boost, 0, 1), pitch = 0.9 + 0.2 * frac },
		windHigh = { volume = clamp(high * boost, 0, 1), pitch = 0.85 + 0.35 * frac },
		glide = { volume = clamp(glideVol, 0, 1), pitch = 0.85 + 0.3 * frac },
		-- sur un rail : crissement métallique figuré par la boucle de carre, plus aigu
		carve = { volume = clamp(if grinding then 0.75 else carveVol, 0, 1), pitch = if grinding then 1.35 + 0.2 * frac else 0.9 + 0.3 * frac },
		skid = { volume = clamp(skidVol, 0, 1), pitch = 0.85 + 0.25 * frac },
		wind = clamp(wind, 0, 1), -- niveau global (tests, réglages)
	}
end

Mix.LOOPS = { "windLow", "windHigh", "glide", "carve", "skid" }

-- Événement physique ou de chrono -> rôle du son ponctuel et volume relatif 0..1.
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
	elseif e.type == "chrono_split" then
		return "gateSplit", 1
	elseif e.type == "chrono_finish" then
		return "gateFinish", 1
	elseif e.type == "snow_stop" then
		return "snowStop", clamp(num(e.peak) / cfg.audio.windRefSpeed + 0.3, 0.3, 1)
	elseif e.type == "combo_banked" then
		return "comboBanked", 1
	elseif e.type == "combo_lost" then
		return "comboLost", 0.8
	end
	return nil, 0
end

-- Pas dans la neige à pied : cadence selon la vitesse de marche (studs/s).
function Mix.stepInterval(cfg: any, walkSpeed: any): number?
	local ac = cfg.audio
	local v = num(walkSpeed)
	if v < ac.stepMinSpeed then
		return nil
	end
	return clamp(ac.stepDistance / v, ac.stepMinInterval, ac.stepMaxInterval)
end

return Mix
