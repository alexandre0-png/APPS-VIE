-- Banc de ressenti : rapport texte + CSV / JSON (build/ressenti/, non versionné) à partir du noyau tools/lib/feel_bench.
-- Usage (depuis jeu-ski/) :
--   lune run tools/banc_ressenti.luau            -> origine ET actuel, tableau avant / après (≈ 8 min)
--   lune run tools/banc_ressenti.luau actuel     -> réglages actuels seulement
--   lune run tools/banc_ressenti.luau origine    -> réglages d'origine (tools/lib/feel_baseline.luau) seulement
--   option --rapide : 6 pistes (une par couleur) et 2 graines au plus par pilote
-- Puis : python3 tools/plot_ressenti.py   (courbes PNG dans assets/apercu/ressenti/)
-- Déterministe : deux exécutions donnent des fichiers identiques (aucune date, aucune horloge dans les sorties).
-- Tout est SIMULÉ sous Lune (physique réelle, pistes réelles, joueurs simulés) : rien n'est joué dans Studio.
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local FB = require("./lib/feel_bench")

local OUT = "build/ressenti"
local mode, quick = "compare", false
for _, a in process.args do
	if a == "--rapide" then
		quick = true
	else
		mode = a
	end
end
local configs = if mode == "compare" then { "origine", "actuel" } else { mode }
if not fs.isDir("build") then
	fs.writeDir("build")
end
if not fs.isDir(OUT) then
	fs.writeDir(OUT)
end

local SLOPES = { 8, 12, 18, 25, 32 }
local SPEEDS = { 20, 40, 60, 80, 100, 120 }
local STOP_SPEEDS = { 30, 60, 90, 120 }
local PROFILE_TRACKS = { verte_ecureuils = true, bleue_meleze = true, rouge_chamois = true, noire_bosses = true }
local QUICK_TRACKS = { verte_ecureuils = true, bleue_meleze = true, rouge_chamois = true, noire_bosses = true, freeride_combe = true, snowpark_lepark = true }

local function num(x: any, digits: number?): string
	if x == nil then
		return ""
	elseif x == math.huge then
		return "inf"
	end
	return (("%." .. (digits or 3) .. "f"):format(x))
end

local csv: { [string]: { string } } = {}
local function row(file: string, header: string, values: { any })
	if not csv[file] then
		csv[file] = { header }
	end
	local cells = {}
	for i, v in values do
		cells[i] = if type(v) == "number" then num(v) elseif type(v) == "boolean" then (if v then "1" else "0") else tostring(v)
	end
	table.insert(csv[file], table.concat(cells, ","))
end

local report: { string } = {}
local function say(line: string?)
	table.insert(report, line or "")
	print(line or "")
end

local tracks = {}
for _, t in FB.openTracks() do
	if not quick or QUICK_TRACKS[t.id] then
		table.insert(tracks, t)
	end
end

-- Géométrie des pistes (indépendante de la configuration) ------------------------------------------------------------
local minRadiusByColor: { [string]: number } = {}
for _, t in tracks do
	local env = FB.env(t)
	minRadiusByColor[t.difficulty] = math.min(minRadiusByColor[t.difficulty] or math.huge, env.minRadius)
	row(
		"pistes_geo",
		"piste,couleur,longueur,denivele,rayon_mini,demi_largeur_piste,demi_largeur_jouable",
		{ t.id, t.difficulty, env.prep.length, env.prep.drop, env.minRadius, t.bounds.pisteHalfWidth, t.bounds.playableHalfWidth }
	)
end

local summary: { [string]: any } = {}

for _, which in configs do
	local cfg = FB.config(which)
	local S: any = { schuss = {}, radius = {}, steer = {}, stop = {}, ollie = {}, colors = {}, tracks = {}, assistSchuss = {} }
	summary[which] = S
	say(("==================== Réglages : %s ===================="):format(which))

	-- 1. Schuss -----------------------------------------------------------------------------------------------------
	say("\n-- Schuss depuis l'arrêt, neige damée (recherche de vitesse tenue ; « debout » = aucune touche)")
	say("discipline  pente  t30(s)  t60%vmax(s)  v à 20 s   | debout : t30(s)  v à 20 s")
	for _, d in FB.DISCIPLINES do
		S.schuss[d] = {}
		for _, deg in SLOPES do
			local r = FB.schuss(cfg, d, deg)
			local r0 = FB.schuss(cfg, d, deg, { tuck = 0 })
			S.schuss[d][tostring(deg)] = { t30 = r.t30, t75 = r.t75, vEnd = r.vEnd, t30Stand = r0.t30, vEndStand = r0.vEnd }
			say(("%-10s  %3d°   %5s   %6s       %5.0f      |          %5s     %5.0f"):format(d, deg, num(r.t30, 2), num(r.t75, 2), r.vEnd, num(r0.t30, 2), r0.vEnd))
			row("schuss_resume", "config,discipline,pente_deg,t30,t60pct,v20s,t30_debout,v20s_debout", { which, d, deg, r.t30 or "", r.t75 or "", r.vEnd, r0.t30 or "", r0.vEnd })
			for _, p in r.series do
				if p[1] <= 15 then
					row("schuss", "config,discipline,pente_deg,t,vitesse", { which, d, deg, p[1], p[2] })
				end
			end
		end
		-- équité : en schuss, une aide ne va jamais plus vite que sans aide (à tout instant)
		local worst = -math.huge
		for _, deg in SLOPES do
			local off = FB.schuss(cfg, d, deg, { assist = "off", duration = 12 })
			for _, level in { "light", "strong" } do
				local a = FB.schuss(cfg, d, deg, { assist = level, duration = 12 })
				for i, p in a.series do
					worst = math.max(worst, p[2] - off.series[i][2])
				end
			end
		end
		S.assistSchuss[d] = worst
	end

	-- 2. Rayon de virage --------------------------------------------------------------------------------------------
	say("\n-- Rayon de virage établi (studs) : braquage à fond / à 50 % / à fond en recherche de vitesse")
	for _, d in FB.DISCIPLINES do
		S.radius[d] = {}
		local line = ("%-10s"):format(d)
		for _, v in SPEEDS do
			local a, b, c = FB.turnRadius(cfg, d, v, 1), FB.turnRadius(cfg, d, v, 0.5), FB.turnRadius(cfg, d, v, 1, { tuck = 1 })
			S.radius[d][tostring(v)] = { full = a.radius, half = b.radius, tuck = c.radius, latAccel = a.latAccel, carving = a.carving }
			line ..= ("  v%d : %.0f / %.0f / %.0f"):format(v, a.radius, b.radius, c.radius)
			row("rayon", "config,discipline,vitesse,rayon_fond,rayon_50,rayon_tuck,acc_laterale,carving", { which, d, v, a.radius, b.radius, c.radius, a.latAccel, a.carving })
		end
		say(line)
	end

	-- 3. Réponse du braquage ----------------------------------------------------------------------------------------
	say("\n-- Réponse du braquage : entrée brute à fond -> lacet (vitesse 40 et 80 studs/s)")
	say("discipline  périph.   aide    v   lacet établi  t50(s)  t90(s)  10°(s)  45°(s)  inversion : lacet nul / 90 % opposé")
	for _, d in FB.DISCIPLINES do
		S.steer[d] = {}
		for _, dev in { "keyboard", "gamepad", "touch" } do
			for _, level in { "off", "light", "strong" } do
				for _, v in { 40, 80 } do
					if level == "off" or (dev ~= "gamepad" and v == 40) then
						local r = FB.steerResponse(cfg, d, dev, v, { assist = level })
						S.steer[d][dev .. "_" .. level .. "_" .. v] =
							{ steady = r.steady, t50 = r.t50, t90 = r.t90, t10deg = r.t10deg, t45deg = r.t45deg, rev0 = r.reversal.t0, rev90 = r.reversal.t90 }
						say(
							("%-10s  %-8s  %-6s %3d   %5.2f rad/s   %5s   %5s   %5s   %5s    %5s / %5s"):format(
								d,
								dev,
								level,
								v,
								r.steady,
								num(r.t50, 2),
								num(r.t90, 2),
								num(r.t10deg, 2),
								num(r.t45deg, 2),
								num(r.reversal.t0, 2),
								num(r.reversal.t90, 2)
							)
						)
						row(
							"reponse_resume",
							"config,discipline,peripherique,aide,vitesse,lacet_etabli,t50,t90,t10deg,t45deg,inversion_t0,inversion_t90",
							{ which, d, dev, level, v, r.steady, r.t50 or "", r.t90 or "", r.t10deg or "", r.t45deg or "", r.reversal.t0 or "", r.reversal.t90 or "" }
						)
						if level == "off" and v == 40 then
							for _, p in r.series do
								row("reponse", "config,discipline,peripherique,t,lacet", { which, d, dev, p[1], p[2] })
							end
						end
					end
				end
			end
		end
		local ta = FB.steerResponse(cfg, d, "touch", 40, { turnAssist = true })
		S.steer[d].touch_aide_virage_40 = { steady = ta.steady, t50 = ta.t50, t90 = ta.t90, t10deg = ta.t10deg }
		say(("%-10s  tactile + aide au virage  40   %5.2f rad/s   %5s   %5s   %5s"):format(d, ta.steady, num(ta.t50, 2), num(ta.t90, 2), num(ta.t10deg, 2)))
	end

	-- 4. Arrêt --------------------------------------------------------------------------------------------------------
	say("\n-- Arrêt, frein tenu au clavier : temps (s) / distance (studs) ; « non » = ne s'arrête pas en 12 s (vitesse mini)")
	for _, d in FB.DISCIPLINES do
		S.stop[d] = {}
		for _, deg in { 10, 20 } do
			for _, snow in { "damee", "glacee" } do
				local line = ("%-10s %2d° %-6s"):format(d, deg, snow)
				for _, v in STOP_SPEEDS do
					local st = FB.stop(cfg, d, v, deg, snow)
					S.stop[d][("%d_%s_%d"):format(deg, snow, v)] = { stopped = st.stopped, time = st.time, distance = st.distance, crashed = st.crashed, minSpeed = st.minSpeed }
					line ..= if st.stopped
						then ("  v%d : %.1f s / %.0f%s"):format(v, st.time, st.distance, if st.crashed then " CHUTE" else "")
						else ("  v%d : non (%.0f)%s"):format(v, st.minSpeed, if st.crashed then " CHUTE" else "")
					row("arret", "config,discipline,pente_deg,neige,v0,arrete,temps,distance,vitesse_mini,chute", { which, d, deg, snow, v, st.stopped, st.time, st.distance, st.minSpeed, st.crashed })
				end
				say(line)
			end
		end
	end

	-- 5. Sauts (ollie) ------------------------------------------------------------------------------------------------
	say("\n-- Ollie sur pente de 12° à 50 studs/s : vol (s), hauteur (studs), distance (studs), impact (studs/s), flottement")
	for _, d in FB.DISCIPLINES do
		S.ollie[d] = {}
		for _, charge in { 0, 1 } do
			local o = FB.ollie(cfg, d, charge, 50, 12)
			local name = if charge == 0 then "mini" else "charge"
			S.ollie[d][name] = { airTime = o.airTime, maxHeight = o.maxHeight, distance = o.distance, impact = o.impact, floatRatio = o.floatRatio, crashed = o.crashed }
			say(("%-10s ollie %-6s : %.2f s, %.1f, %.0f, %.0f, ×%.2f%s"):format(d, name, o.airTime, o.maxHeight, o.distance, o.impact, o.floatRatio, if o.crashed then " CHUTE" else ""))
			row("sauts", "config,discipline,source,piste,vol,hauteur,distance,impact,flottement", { which, d, "ollie_" .. name, "", o.airTime, o.maxHeight, o.distance, o.impact, o.floatRatio })
		end
	end

	-- 6. Descentes des pistes par les joueurs types ----------------------------------------------------------------
	say("\n-- Descentes (moyenne des graines) : temps, vitesse moy. / max, chutes (dont injustes), hors piste, tenue de cap")
	say("piste               disc.      pilote        fini  temps  (pire)  vmoy vmax  chutes inj.  recal.  hors piste  hors zone  plafond  cap°  causes")
	local colorAgg: { [string]: any } = {}
	for _, t in tracks do
		for _, d in FB.DISCIPLINES do
			local byPilot = {}
			for _, p in FB.PILOT_ORDER do
				local seeds = if quick then math.min(2, FB.PILOTS[p].seeds) else nil
				local a = FB.runPilot(cfg, t, d, p, seeds)
				byPilot[p] = a
				local reasons = {}
				for k, v in a.reasons do
					table.insert(reasons, k .. "=" .. v)
				end
				table.sort(reasons)
				local level = FB.PILOTS[p].levels[t.difficulty] == true
				say(
					("%-19s %-10s %-12s %4.0f%% %6.1f (%5.1f)  %4.0f %4.0f  %5.2f %5.2f  %5.2f   %7.1f%%  %7.1f%%  %6.0f%%  %4.0f  %s%s"):format(
						t.id,
						d,
						p,
						a.finishRate * 100,
						a.time,
						a.worstTime,
						a.avgSpeed,
						a.maxSpeed,
						a.crashes,
						a.unfair,
						a.respawns,
						a.offPiste * 100,
						a.offPlayable * 100,
						a.ceilingShare * 100,
						a.rmsHeading,
						table.concat(reasons, " "),
						if level then "" else "  (hors niveau)"
					)
				)
				row(
					"pistes",
					"config,discipline,pilote,piste,couleur,de_son_niveau,graines,taux_fini,temps,pire_temps,vitesse_moy,vitesse_max,chutes,chutes_injustes,pire_chutes,recalages,hors_piste,pire_hors_piste,hors_zone,part_au_plafond,position_plafond,cap_rms_deg,nan,causes",
					{
						which,
						d,
						p,
						t.id,
						t.difficulty,
						level,
						a.runs,
						a.finishRate,
						a.time,
						a.worstTime,
						a.avgSpeed,
						a.maxSpeed,
						a.crashes,
						a.unfair,
						a.worstCrashes,
						a.respawns,
						a.offPiste,
						a.worstOffPiste,
						a.offPlayable,
						a.ceilingShare,
						a.sPlateau,
						a.rmsHeading,
						a.nan,
						table.concat(reasons, " "),
					}
				)
				for _, air in a.airs do
					row(
						"sauts",
						"config,discipline,source,piste,vol,hauteur,distance,impact,flottement",
						{ which, d, "piste_" .. p, t.id, air.airTime, air.maxHeight, air.distance, air.impact, FB.ROBLOX_GRAVITY / cfg.world.gravity }
					)
				end
				if PROFILE_TRACKS[t.id] and a.profile then
					local bins = math.floor(FB.env(t).prep.length / 10)
					for i = 1, bins do
						if a.profile[i] then
							row("profil", "config,discipline,pilote,piste,s,vitesse", { which, d, p, t.id, i * 10, a.profile[i] })
						end
					end
				end
				local key = t.difficulty .. "|" .. d .. "|" .. p
				local c = colorAgg[key]
				if not c then
					c = {
						n = 0,
						time = 0,
						avgSpeed = 0,
						maxSpeed = 0,
						crashes = 0,
						unfair = 0,
						offPiste = 0,
						offPlayable = 0,
						finish = 0,
						ceiling = 0,
						heading = 0,
						nan = 0,
						worstCrashes = 0,
						airs = 0,
						airTime = 0,
						airMax = 0,
						impactMax = 0,
					}
					colorAgg[key] = c
				end
				c.n += 1
				c.time += a.time
				c.avgSpeed += a.avgSpeed
				c.maxSpeed = math.max(c.maxSpeed, a.maxSpeed)
				c.crashes += a.crashes
				c.unfair += a.unfair
				c.worstCrashes = math.max(c.worstCrashes, a.worstCrashes)
				c.offPiste += a.offPiste
				c.offPlayable += a.offPlayable
				c.finish += a.finishRate
				c.ceiling += a.ceilingShare
				c.heading += a.rmsHeading
				c.nan += a.nan
				for _, air in a.airs do
					c.airs += 1 / a.runs
					c.airTime += air.airTime
					c.airMax = math.max(c.airMax, air.airTime)
					c.impactMax = math.max(c.impactMax, air.impact)
				end
				c.airCount = (c.airCount or 0) + #a.airs
			end
			-- écart débutant / expert et effet de l'aide pour cette piste
			local ratio = byPilot.expert.time / byPilot.debutant.time
			S.tracks[t.id .. "|" .. d] = {
				color = t.difficulty,
				ratio = ratio,
				expert = byPilot.expert.time,
				debutant = byPilot.debutant.time,
				moyenOff = byPilot.moyen_off.time,
				moyenLight = byPilot.moyen_light.time,
			}
			row(
				"ecart",
				"config,discipline,piste,couleur,temps_expert,temps_debutant,rapport,temps_moyen_off,temps_moyen_light",
				{ which, d, t.id, t.difficulty, byPilot.expert.time, byPilot.debutant.time, ratio, byPilot.moyen_off.time, byPilot.moyen_light.time }
			)
		end
	end

	say("\n-- Par couleur (moyenne des pistes) : vitesse moy. / max, chutes et chutes injustes par descente, hors piste, fini")
	say("couleur    disc.      pilote        vmoy  vmax  chutes  inj.  hors piste  hors zone  fini   plafond  cap°  vols/desc.  vol moy. / max (s)  impact max")
	for _, color in FB.COLORS do
		for _, d in FB.DISCIPLINES do
			for _, p in FB.PILOT_ORDER do
				local c = colorAgg[color .. "|" .. d .. "|" .. p]
				if c then
					local n = c.n
					local airMean = if (c.airCount or 0) > 0 then c.airTime / c.airCount else 0
					local rec = {
						avgSpeed = c.avgSpeed / n,
						maxSpeed = c.maxSpeed,
						crashes = c.crashes / n,
						unfair = c.unfair / n,
						worstCrashes = c.worstCrashes,
						offPiste = c.offPiste / n,
						offPlayable = c.offPlayable / n,
						finish = c.finish / n,
						ceiling = c.ceiling / n,
						heading = c.heading / n,
						nan = c.nan,
						airs = c.airs / n,
						airMean = airMean,
						airMax = c.airMax,
						impactMax = c.impactMax,
						time = c.time / n,
					}
					S.colors[color .. "|" .. d .. "|" .. p] = rec
					say(
						("%-9s  %-10s %-12s  %4.0f  %4.0f  %5.2f  %5.2f   %7.1f%%  %7.1f%%  %4.0f%%  %5.0f%%  %4.0f   %6.1f      %5.2f / %5.2f     %6.0f"):format(
							FB.COLOR_FR[color],
							d,
							p,
							rec.avgSpeed,
							rec.maxSpeed,
							rec.crashes,
							rec.unfair,
							rec.offPiste * 100,
							rec.offPlayable * 100,
							rec.finish * 100,
							rec.ceiling * 100,
							rec.heading,
							rec.airs,
							rec.airMean,
							rec.airMax,
							rec.impactMax
						)
					)
					row(
						"couleurs",
						"config,couleur,discipline,pilote,vitesse_moy,vitesse_max,chutes,chutes_injustes,hors_piste,hors_zone,taux_fini,part_au_plafond,cap_rms_deg,vols_par_descente,vol_moyen,vol_max,impact_max,temps_moyen",
						{
							which,
							color,
							d,
							p,
							rec.avgSpeed,
							rec.maxSpeed,
							rec.crashes,
							rec.unfair,
							rec.offPiste,
							rec.offPlayable,
							rec.finish,
							rec.ceiling,
							rec.heading,
							rec.airs,
							rec.airMean,
							rec.airMax,
							rec.impactMax,
							rec.time,
						}
					)
				end
			end
		end
	end

	-- 7. Rayon de virage à la vitesse de croisière de chaque couleur, comparé au rayon mini des pistes ----------
	say("\n-- Rayon de virage à la vitesse de croisière (vitesse moyenne du pilote moyen sans aide) vs rayon mini des pistes")
	S.radiusVsTrack = {}
	for _, color in FB.COLORS do
		for _, d in FB.DISCIPLINES do
			local c = S.colors[color .. "|" .. d .. "|moyen_off"]
			local e = S.colors[color .. "|" .. d .. "|expert"]
			if c and minRadiusByColor[color] then
				local r = FB.turnRadius(cfg, d, c.avgSpeed, 1).radius
				local re = FB.turnRadius(cfg, d, e.maxSpeed, 1).radius
				local minR = minRadiusByColor[color]
				S.radiusVsTrack[color .. "|" .. d] = { cruise = c.avgSpeed, radius = r, minRadius = minR, share = r / minR, expertMax = e.maxSpeed, expertRadius = re, expertShare = re / minR }
				say(
					("%-9s %-10s croisière %3.0f studs/s : rayon %3.0f = %3.0f %% du rayon mini (%.0f) ; expert à sa vitesse max %3.0f : rayon %3.0f = %3.0f %%"):format(
						FB.COLOR_FR[color],
						d,
						c.avgSpeed,
						r,
						r / minR * 100,
						minR,
						e.maxSpeed,
						re,
						re / minR * 100
					)
				)
				row(
					"rayon_pistes",
					"config,couleur,discipline,vitesse_croisiere,rayon,rayon_mini_piste,part,vitesse_max_expert,rayon_expert,part_expert",
					{ which, color, d, c.avgSpeed, r, minR, r / minR, e.maxSpeed, re, re / minR }
				)
			end
		end
	end
	say("")
end

-- Tableau avant / après des indicateurs clés ------------------------------------------------------------------------
local function pick(which: string, f: (any) -> any): string
	local S = summary[which]
	if not S then
		return "-"
	end
	local ok, v = pcall(f, S)
	if not ok or v == nil then
		return "-"
	end
	return if type(v) == "number" then num(v, 2) else tostring(v)
end
local function meanOver(S: any, pred: (string, any) -> boolean, field: string): number?
	local sum, n = 0, 0
	for key, rec in S.colors do
		if pred(key, rec) then
			sum += rec[field]
			n += 1
		end
	end
	return if n > 0 then sum / n else nil
end
local function ratioMean(S: any, colors: { [string]: boolean }): number?
	local sum, n = 0, 0
	for _, rec in S.tracks do
		if colors[rec.color] then
			sum += rec.ratio
			n += 1
		end
	end
	return if n > 0 then sum / n else nil
end
local function assistGain(S: any): number?
	-- temps du pilote moyen avec aide légère / sans aide, moyenne des pistes (≥ 1 = l'aide ne fait pas gagner de temps)
	local sum, n = 0, 0
	for _, rec in S.tracks do
		sum += rec.moyenLight / rec.moyenOff
		n += 1
	end
	return if n > 0 then sum / n else nil
end
local function stopStr(S: any, d: string, key: string): string
	local st = S.stop[d][key]
	return if st.stopped then ("%.1f s / %.0f studs"):format(st.time, st.distance) else ("non (%.0f studs/s)"):format(st.minSpeed)
end
local indicators = {
	{
		"ski : 30 studs/s en schuss à 8° (s)",
		"≤ 2,0",
		function(S)
			return S.schuss.ski["8"].t30
		end,
	},
	{
		"planche : 30 studs/s en schuss à 8° (s)",
		"≤ 2,7",
		function(S)
			return S.schuss.snowboard["8"].t30
		end,
	},
	{
		"ski : 60 % vmax en schuss à 12° (s)",
		"4 à 6",
		function(S)
			return S.schuss.ski["12"].t75 or "jamais"
		end,
	},
	{
		"planche : vitesse à 20 s, 12°, recherche de vitesse",
		"68 à 85",
		function(S)
			return S.schuss.snowboard["12"].vEnd
		end,
	},
	{
		"ski : 60 % vmax en schuss à 18° (s)",
		"2 à 4",
		function(S)
			return S.schuss.ski["18"].t75 or "jamais"
		end,
	},
	{
		"ski : vitesse à 20 s, 12°, recherche de vitesse",
		"≥ 85",
		function(S)
			return S.schuss.ski["12"].vEnd
		end,
	},
	{
		"ski : vitesse à 20 s, 12°, debout",
		"50 à 60",
		function(S)
			return S.schuss.ski["12"].vEndStand
		end,
	},
	{
		"ski clavier : 50 % du lacet (s)",
		"≤ 0,15",
		function(S)
			return S.steer.ski.keyboard_off_40.t50
		end,
	},
	{
		"ski clavier : 10° de cap à 40 studs/s (s)",
		"≤ 0,30",
		function(S)
			return S.steer.ski.keyboard_off_40.t10deg
		end,
	},
	{
		"planche clavier : 50 % du lacet (s)",
		"≤ 0,22",
		function(S)
			return S.steer.snowboard.keyboard_off_40.t50
		end,
	},
	{
		"ski tactile : 50 % du lacet (s)",
		"≤ 0,15",
		function(S)
			return S.steer.ski.touch_off_40.t50
		end,
	},
	{
		"ski clavier : inversion, lacet nul (s)",
		"≤ 0,25",
		function(S)
			return S.steer.ski.keyboard_off_40.rev0
		end,
	},
	{
		"ski : pivot max à 40 studs/s (rad/s)",
		"2,2 à 3,0",
		function(S)
			return S.steer.ski.keyboard_off_40.steady
		end,
	},
	{
		"ski : accélération latérale max (studs/s²)",
		"120 à 180",
		function(S)
			return S.radius.ski["80"].latAccel
		end,
	},
	{
		"ski : rayon mini à 60 studs/s (studs)",
		"≤ 35",
		function(S)
			return S.radius.ski["60"].full
		end,
	},
	{
		"ski : arrêt depuis 60, pente 10°",
		"1,0 à 1,6 s / 30 à 50",
		function(S)
			return stopStr(S, "ski", "10_damee_60")
		end,
	},
	{
		"planche : arrêt depuis 60, pente 10°",
		"0,8 à 1,6 s / 30 à 50",
		function(S)
			return stopStr(S, "snowboard", "10_damee_60")
		end,
	},
	{
		"ski : arrêt depuis 60, pente 20°",
		"arrêt ≤ 2,5 s",
		function(S)
			return stopStr(S, "ski", "20_damee_60")
		end,
	},
	{
		"ski : arrêt depuis 30, pente 20°",
		"arrêt ≤ 1,5 s",
		function(S)
			return stopStr(S, "ski", "20_damee_30")
		end,
	},
	{
		"ollie chargé ski : vol (s) / flottement",
		"0,4 à 0,7 / ≤ 1,7",
		function(S)
			return ("%.2f / ×%.2f"):format(S.ollie.ski.charge.airTime, S.ollie.ski.charge.floatRatio)
		end,
	},
	{
		"débutant, vertes : hors piste (% du temps)",
		"< 5",
		function(S)
			return (meanOver(S, function(k)
				return k:find("^green|") ~= nil and k:find("debutant") ~= nil
			end, "offPiste") :: number) * 100
		end,
	},
	{
		"débutant, vertes + bleues : chutes injustes / descente",
		"0",
		function(S)
			return meanOver(S, function(k)
				return (k:find("^green|") ~= nil or k:find("^blue|") ~= nil) and k:find("debutant") ~= nil
			end, "unfair")
		end,
	},
	{
		"débutant, vertes + bleues : tenue de cap (° RMS)",
		"< 35",
		function(S)
			return meanOver(S, function(k)
				return (k:find("^green|") ~= nil or k:find("^blue|") ~= nil) and k:find("debutant") ~= nil
			end, "heading")
		end,
	},
	{
		"moyen clavier sans aide, bleues : hors piste (%)",
		"< 5",
		function(S)
			return (meanOver(S, function(k)
				return k:find("^blue|") ~= nil and k:find("moyen_off") ~= nil
			end, "offPiste") :: number) * 100
		end,
	},
	{
		"moyen, rouges : chutes injustes / descente",
		"≤ 0,3",
		function(S)
			return meanOver(S, function(k)
				return k:find("^red|") ~= nil and k:find("moyen") ~= nil
			end, "unfair")
		end,
	},
	{
		"expert clavier, bleues : hors piste (%)",
		"< 5",
		function(S)
			return (meanOver(S, function(k)
				return k:find("^blue|") ~= nil and k:find("expert") ~= nil
			end, "offPiste") :: number) * 100
		end,
	},
	{
		"tactile, noires : chutes / descente",
		"≤ 1",
		function(S)
			return meanOver(S, function(k)
				return k:find("^black|") ~= nil and k:find("tactile") ~= nil
			end, "crashes")
		end,
	},
	{
		"tactile, noires : descentes terminées (%)",
		"100",
		function(S)
			return (meanOver(S, function(k)
				return k:find("^black|") ~= nil and k:find("tactile") ~= nil
			end, "finish") :: number) * 100
		end,
	},
	{
		"toutes pistes, tous pilotes : descentes terminées (%)",
		"100",
		function(S)
			return (meanOver(S, function()
				return true
			end, "finish") :: number) * 100
		end,
	},
	{
		"expert ski, rouges : vitesse max (studs/s)",
		"85 à 110",
		function(S)
			return S.colors["red|ski|expert"].maxSpeed
		end,
	},
	{
		"expert ski, rouges : part du temps au plafond (%)",
		"< 35",
		function(S)
			return S.colors["red|ski|expert"].ceiling * 100
		end,
	},
	{
		"temps expert / débutant, vertes",
		"0,55 à 0,75",
		function(S)
			return ratioMean(S, { green = true })
		end,
	},
	{
		"temps expert / débutant, bleues",
		"0,45 à 0,75",
		function(S)
			return ratioMean(S, { blue = true })
		end,
	},
	{
		"aide légère : temps moyen / sans aide (pilote moyen)",
		"≥ 0,98",
		function(S)
			return assistGain(S)
		end,
	},
	{
		"aide : avance max en schuss sur « sans aide » (studs/s)",
		"≤ 0",
		function(S)
			return math.max(S.assistSchuss.ski, S.assistSchuss.snowboard)
		end,
	},
	{
		"rayon à la croisière / rayon mini, bleues ski (%)",
		"≤ 50",
		function(S)
			return S.radiusVsTrack["blue|ski"].share * 100
		end,
	},
	{
		"rayon à la croisière / rayon mini, rouges ski (%)",
		"≤ 50",
		function(S)
			return S.radiusVsTrack["red|ski"].share * 100
		end,
	},
	{
		"NaN récupérés (toutes descentes)",
		"0",
		function(S)
			local n = 0
			for _, r in S.colors do
				n += r.nan
			end
			return n
		end,
	},
}
local indicatorLines = { "indicateur;cible;origine;actuel" }
say("==================== Indicateurs clés : cible | origine | actuel ====================")
for _, ind in indicators do
	say(("%-58s | %-22s | %-22s | %s"):format(ind[1], ind[2], pick("origine", ind[3]), pick("actuel", ind[3])))
	table.insert(indicatorLines, ind[1] .. ";" .. ind[2] .. ";" .. pick("origine", ind[3]) .. ";" .. pick("actuel", ind[3]))
end

for name, lines in csv do
	fs.writeFile(OUT .. "/" .. name .. ".csv", table.concat(lines, "\n") .. "\n")
end
fs.writeFile(OUT .. "/indicateurs.csv", table.concat(indicatorLines, "\n") .. "\n")
fs.writeFile(OUT .. "/rapport.txt", table.concat(report, "\n") .. "\n")
fs.writeFile(OUT .. "/resume.json", serde.encode("json", summary, true) .. "\n")
print(("\nSorties : %s/*.csv, rapport.txt, resume.json  (%s%s)"):format(OUT, table.concat(configs, " + "), if quick then ", mode rapide" else ""))
