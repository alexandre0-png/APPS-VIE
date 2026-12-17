-- RenderDiag (client) : diagnostic du RENDU de course, imprime dans l'Output de Studio (phase de test v80+).
-- Retour v80 : « au debut on voit rien, c'est flou » (aplat beige, silhouette sombre du buffle) alors que la meme session
-- montre une scene nette plus loin. Ce module ne change RIEN au jeu : au depart de chaque course puis toutes les 5 s pendant
-- 30 s, il imprime UNE ligne « [RenderDiag] ... » : ecran, camera, cavalier (projection ecran, transparence), monture,
-- occultation (rayon camera -> cavalier), decor proche, eclairage (Atmosphere / ColorCorrection / Bloom / flou / brouillard),
-- eau de Terrain, surcouches d'interface plein ecran, erreurs ; puis un VERDICT (codes lisibles, voir RenderDiag.verdict).
-- Desactivation : attribut ReplicatedStorage « RenderDiag » = false (actif par defaut pendant la phase de test).
-- Tout est sous pcall : une erreur ici n'affecte jamais le jeu. Les fonctions format / verdict sont PURES (tests Lune).
local RenderDiag = {}

RenderDiag.Interval = 5 -- s entre deux lignes
RenderDiag.Duration = 30 -- s de releves apres le depart
RenderDiag.FirstDelay = 0.5 -- s : premiere ligne juste apres le depart (camera et decor poses)
RenderDiag.EarlyDelay = 0.12 -- s : ligne precoce (R8 v95 « zone grise en rejouant vite » : etat juste apres RunStarted)
RenderDiag.LookReach = 800 -- studs : portee du rayon « axe de la camera » (sol vise ou vide gris)
RenderDiag.Near = 120 -- studs : rayon de comptage des pieces autour de la camera
RenderDiag.GiantSize = 200 -- studs : une piece plus grande que ca pres de la camera est suspecte
RenderDiag.Prefix = "[RenderDiag]"

-- Seuils du verdict (au-dela : la scene est probablement voilee ou masquee).
RenderDiag.Limits = {
	Density = 0.1,
	Haze = 0.5,
	Bloom = 0.3,
	CCContrastMin = -0.2,
	CCBrightnessMax = 0.3,
	HiddenAlpha = 0.9,
}

-- Actif sauf si l'attribut vaut explicitement false.
function RenderDiag.enabled(attr: any): boolean
	return attr ~= false
end

local function num(v: any, decimals: number?): string
	if type(v) ~= "number" or v ~= v then
		return "?"
	end
	return string.format("%." .. tostring(decimals or 1) .. "f", v)
end

local function vec(v: any, decimals: number?): string
	if type(v) ~= "table" then
		return "?"
	end
	return "(" .. num(v.x, decimals) .. "," .. num(v.y, decimals) .. "," .. num(v.z, decimals) .. ")"
end

local function rgb(c: any): string
	if type(c) ~= "table" then
		return "?"
	end
	return string.format(
		"(%d,%d,%d)",
		math.floor((c[1] or 0) + 0.5),
		math.floor((c[2] or 0) + 0.5),
		math.floor((c[3] or 0) + 0.5)
	)
end

-- Codes du verdict pour un releve (table simple, voir RenderDiag.sample). Liste vide => « OK ».
function RenderDiag.verdict(s): { string }
	local out = {}
	local L = RenderDiag.Limits
	local function add(code)
		table.insert(out, code)
	end
	if s.InRun and s.HubMode then
		add("HUB_CAMERA") -- camera du bateau active pendant une course
	end
	if s.CameraType and s.CameraType ~= "Scriptable" then
		add("CAM_NOT_SCRIPTABLE")
	end
	if not s.Rider then
		add("NO_ROOT")
	else
		if not s.RiderScreen or s.RiderScreen.on ~= true then
			add("RIDER_OFFSCREEN")
		end
		if s.Cam and s.Cam.y < s.Rider.y then
			add("CAM_BELOW_RIDER")
		end
	end
	if (s.RiderAlpha or 0) >= L.HiddenAlpha then
		add("RIDER_HIDDEN")
	end
	if (s.MountAlpha or 0) >= L.HiddenAlpha then
		add("MOUNT_HIDDEN")
	end
	if s.InRun and s.MountFound == false then
		add("NO_MOUNT")
	end
	if s.RayHit then
		add("OCCLUDED_BY:" .. tostring(s.RayHit))
	end
	-- R8 v95 : « zone grise » = la camera de course ne voit que le ciel / le brouillard (aucun sol dans l'axe) ou aucune
	-- piece de piste n'est encore la (piste en transit apres un depart rapide)
	if s.InRun and not s.HubMode then
		local why = {}
		if s.LookGround == false then
			table.insert(why, "NO_GROUND")
		end
		if s.TrackNear ~= nil and s.TrackNear == 0 then
			table.insert(why, "NO_TRACK")
		end
		if #why > 0 then
			add("GREY:" .. table.concat(why, "+"))
		end
	end
	if s.InRun and s.SceneryMode ~= nil and s.SceneryMode ~= "run" then
		add("DECOR_OFF")
	end
	if s.InRun and (s.DecorNear or 0) == 0 then
		add("NO_DECOR_NEAR")
	end
	if (s.Inside or 0) > 0 then
		add("CAM_INSIDE_PART")
	end
	if (s.Giant or 0) > 0 then
		add("GIANT_PART")
	end
	local atm = s.Atmosphere
	if atm and ((atm.Density or 0) > L.Density or (atm.Haze or 0) > L.Haze) then
		add("HAZE")
	end
	local bloom = s.Bloom
	if bloom and bloom.Enabled and (bloom.Intensity or 0) > L.Bloom then
		add("BLOOM")
	end
	local cc = s.CC
	if cc and ((cc.Contrast or 0) < L.CCContrastMin or (cc.Brightness or 0) > L.CCBrightnessMax) then
		add("CC_WASH")
	end
	if s.PostFx and #s.PostFx > 0 then
		add("POSTFX:" .. table.concat(s.PostFx, "+")) -- flou, profondeur de champ... (aucun n'est cree par le jeu)
	end
	if not atm and type(s.FogEnd) == "number" and s.FogEnd < 1000 then
		add("FOG")
	end
	if (s.Water or 0) > 0 then
		add("TERRAIN_WATER")
	end
	if (s.Overlays or 0) > 0 then
		add("UI_OVERLAY:" .. tostring(s.OverlayName or "?"))
	end
	if (s.Errors or 0) > 0 then
		add("ERRORS")
	end
	return out
end

-- Ligne compacte d'un releve (une seule ligne dans l'Output).
function RenderDiag.format(s): string
	local parts = { RenderDiag.Prefix }
	local function add(key, value)
		table.insert(parts, key .. "=" .. value)
	end
	add("t", num(s.T, 0))
	-- Version du lieu publie (0 pour un fichier local jamais publie) : dit tout de suite quelle version tourne.
	local okPv, pv = pcall(function()
		return game.PlaceVersion
	end)
	add("pv", okPv and type(pv) == "number" and tostring(pv) or "?")
	add("run", s.InRun and "1" or "0")
	add("tut", s.Tutorial and "1" or "0")
	add("hub", s.HubMode and "1" or "0")
	add("vp", num(s.ViewW, 0) .. "x" .. num(s.ViewH, 0))
	add("asp", num(s.Aspect, 2))
	if s.Rig then
		-- v98 S5 : profil de camera complet (CameraRig.Profile) : d distance / mode / p elevation / f champ / ry cavalier a
		-- l'ecran / see sol visible devant+derriere (studs) / nom du profil. A recopier avec une capture si l'angle deplait.
		local r = s.Rig
		add(
			"rig",
			"d"
				.. num(r.Distance, 1)
				.. "/"
				.. (r.Portrait and "port" or "land")
				.. "/p"
				.. num(r.PitchDeg, 1)
				.. "/f"
				.. num(r.Fov, 1)
				.. "/ry"
				.. num(r.RiderScreenY, 2)
				.. "/see"
				.. num(r.SeeAhead, 0)
				.. "+"
				.. num(r.SeeBehind, 0)
				.. "/"
				.. tostring(r.Profile or "?")
		)
	else
		add("rig", "?")
	end
	add("cam", vec(s.Cam))
	add("look", vec(s.Look, 2))
	-- elevation reelle de l'axe de la camera (degres sous l'horizontale), lue sur la CFrame : verifie le profil en jeu
	if type(s.Look) == "table" and type(s.Look.y) == "number" then
		add("pitch", num(math.deg(math.asin(math.clamp(-s.Look.y, -1, 1))), 1))
	end
	add("type", tostring(s.CameraType or "?"))
	add("subj", tostring(s.Subject or "nil"))
	add("fov", num(s.Fov, 1))
	add("focus", vec(s.Focus, 0))
	add("rider", vec(s.Rider))
	if s.RiderScreen then
		add(
			"scr",
			"("
				.. num(s.RiderScreen.x, 2)
				.. ","
				.. num(s.RiderScreen.y, 2)
				.. ","
				.. (s.RiderScreen.on and "on" or "off")
				.. ")"
		)
		add("depth", num(s.RiderScreen.depth, 0))
	else
		add("scr", "?")
	end
	add("riderA", num(s.RiderAlpha, 2))
	add("mount", s.MountFound and ("ok/A" .. num(s.MountAlpha, 2)) or "none")
	add("ray", s.RayHit and tostring(s.RayHit) or "none")
	add("lookhit", s.LookHit and tostring(s.LookHit) or (s.LookGround == false and "sky" or "?"))
	add(
		"decor",
		tostring(s.SceneryMode or "?")
			.. "/"
			.. tostring(s.DecorParts or "?")
			.. "p/near"
			.. tostring(s.DecorNear or 0)
			.. "/seg"
			.. tostring(s.Segments or "?")
	)
	add("track", tostring(s.TrackNear or 0))
	add("inside", tostring(s.Inside or 0))
	add("giant", tostring(s.Giant or 0))
	local atm = s.Atmosphere
	if atm then
		add(
			"atm",
			"d"
				.. num(atm.Density, 2)
				.. "/o"
				.. num(atm.Offset, 2)
				.. "/h"
				.. num(atm.Haze, 2)
				.. "/"
				.. rgb(atm.Color)
		)
	else
		add("atm", "none")
	end
	local cc = s.CC
	if cc then
		add(
			"cc",
			(cc.Enabled == false and "off/" or "")
				.. "b"
				.. num(cc.Brightness, 2)
				.. "/c"
				.. num(cc.Contrast, 2)
				.. "/s"
				.. num(cc.Saturation, 2)
				.. "/"
				.. rgb(cc.Tint)
		)
	else
		add("cc", "none")
	end
	local bloom = s.Bloom
	if bloom then
		add("bloom", bloom.Enabled and ("i" .. num(bloom.Intensity, 2) .. "/t" .. num(bloom.Threshold, 2)) or "off")
	else
		add("bloom", "none")
	end
	add("fx", (s.PostFx and #s.PostFx > 0) and table.concat(s.PostFx, "+") or "none")
	add("fog", num(s.FogEnd, 0))
	add("amb", rgb(s.Ambient))
	add("out", rgb(s.OutdoorAmbient))
	add("bri", num(s.Brightness, 2))
	add("exp", num(s.Exposure, 2))
	add("clock", num(s.ClockTime, 1))
	add("zone", tostring(s.Zone or "?"))
	add("water", tostring(s.Water or 0))
	add("ui", tostring(s.Overlays or 0))
	add("err", tostring(s.Errors or 0))
	local codes = RenderDiag.verdict(s)
	add("verdict", #codes == 0 and "OK" or table.concat(codes, ","))
	return table.concat(parts, " ")
end

-- RELEVE (services Roblox, client) -------------------------------------------------------------------------------------

local function v3(v)
	return { x = v.X, y = v.Y, z = v.Z }
end
local function c3(c)
	return { c.R * 255, c.G * 255, c.B * 255 }
end

local function maxAlpha(model)
	local a = 0
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" then
			a = math.max(a, math.min(d.Transparency + d.LocalTransparencyModifier, 1))
		end
	end
	return a
end

local function insideBox(part, point)
	local rel = part.CFrame:PointToObjectSpace(point)
	local h = part.Size / 2
	return math.abs(rel.X) <= h.X and math.abs(rel.Y) <= h.Y and math.abs(rel.Z) <= h.Z
end

-- ctx = { Player, GetRig = () -> rig?, GetState = () -> { InRun, HubMode, Tutorial }, Scenery = module?, Lighting = module?,
--         T0 = os.clock() du depart, Errors = () -> nombre d'erreurs depuis le depart }
function RenderDiag.sample(ctx)
	local s = { T = os.clock() - (ctx.T0 or os.clock()) }
	local st = ctx.GetState and ctx.GetState() or {}
	s.InRun, s.HubMode, s.Tutorial = st.InRun == true, st.HubMode == true, st.Tutorial == true
	local camera = workspace.CurrentCamera
	local vs = camera.ViewportSize
	s.ViewW, s.ViewH = vs.X, vs.Y
	s.Aspect = vs.Y > 0 and vs.X / vs.Y or nil
	s.Rig = ctx.GetRig and ctx.GetRig() or nil
	local cf = camera.CFrame
	s.Cam, s.Look = v3(cf.Position), v3(cf.LookVector)
	s.CameraType = camera.CameraType.Name
	s.Subject = camera.CameraSubject and camera.CameraSubject.Name or nil
	s.Fov = camera.FieldOfView
	s.Focus = v3(camera.Focus.Position)
	local player = ctx.Player
	local character = player and player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local exclude = {}
	if character then
		table.insert(exclude, character)
		s.RiderAlpha = maxAlpha(character)
	end
	if root then
		s.Rider = v3(root.Position)
		local p, on = camera:WorldToViewportPoint(root.Position)
		s.RiderScreen = {
			x = vs.X > 0 and p.X / vs.X or nil,
			y = vs.Y > 0 and p.Y / vs.Y or nil,
			on = on and p.Z > 0,
			depth = p.Z,
		}
	end
	-- monture (dossier de piste du joueur, attribut WRMount)
	local world = workspace:FindFirstChild("WildRushWorld")
	local tracks = world and world:FindFirstChild("Tracks")
	local track = tracks and player and tracks:FindFirstChild(tostring(player.UserId))
	s.MountFound = false
	if track then
		for _, child in ipairs(track:GetDescendants()) do
			if child:IsA("Model") and child:GetAttribute("WRMount") == true then
				s.MountFound = true
				s.MountAlpha = maxAlpha(child)
				table.insert(exclude, child)
				break
			end
		end
	end
	-- occultation : premier obstacle (interrogeable) entre la camera et le cavalier
	if root then
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = exclude
		params.IgnoreWater = false
		local dir = root.Position - cf.Position
		local hit = workspace:Raycast(cf.Position, dir, params)
		if hit and hit.Instance then
			s.RayHit = hit.Instance:GetFullName()
				.. "@"
				.. string.format("%.0f", (hit.Position - cf.Position).Magnitude)
			if hit.Material == Enum.Material.Water then
				s.RayHit ..= "(water)"
			end
		end
	end
	-- axe de la camera : premiere piece visee (sol de piste, decor) ; rien = ciel / brouillard (« zone grise »)
	pcall(function()
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = exclude
		local hit = workspace:Raycast(cf.Position, cf.LookVector * RenderDiag.LookReach, params)
		s.LookGround = hit ~= nil and hit.Instance ~= nil
		if s.LookGround then
			s.LookHit = hit.Instance:GetFullName()
				.. "@"
				.. string.format("%.0f", (hit.Position - cf.Position).Magnitude)
		end
	end)
	-- pieces proches de la camera (decor client + piste) ; pieces geantes ; camera DANS une piece
	-- audit v100 : camera 40 deg / FOV 38 a ~170-250 studs du cavalier (v98 S5) : les pieces « proches » (sol, decor) se
	-- comptent autour du CAVALIER (point vise) ; les pieces geantes et « camera dans une piece » restent autour de la camera.
	local near, giant, inside = RenderDiag.Near, RenderDiag.GiantSize, 0
	local center = root and root.Position or cf.Position
	local function scan(folder)
		local count, big = 0, 0
		if not folder then
			return 0, 0
		end
		for _, d in ipairs(folder:GetDescendants()) do
			if d:IsA("BasePart") then
				local size = d.Size
				local reach = math.max(size.X, size.Y, size.Z) / 2
				local dist = (d.Position - center).Magnitude
				if dist - reach <= near and d.Transparency < 1 then
					count += 1
				end
				if (d.Position - cf.Position).Magnitude - reach <= near and d.Transparency < 1 then
					if reach * 2 > giant then
						big += 1
					end
					if insideBox(d, cf.Position) then
						inside += 1
					end
				end
			end
		end
		return count, big
	end
	local decorNear, decorGiant = scan(workspace:FindFirstChild("WildRushScenery"))
	local trackNear, trackGiant = scan(track)
	local hubs = world and world:FindFirstChild("Hubs")
	local _, hubGiant = scan(hubs)
	s.DecorNear, s.TrackNear, s.Giant, s.Inside = decorNear, trackNear, decorGiant + trackGiant + hubGiant, inside
	if ctx.Scenery and ctx.Scenery.stats then
		local ok, stats = pcall(ctx.Scenery.stats)
		if ok and stats then
			s.SceneryMode, s.DecorParts, s.Segments = stats.Mode, stats.Parts, stats.Segments
		end
	end
	if ctx.Lighting and ctx.Lighting.zone then
		local ok, zone = pcall(ctx.Lighting.zone)
		s.Zone = ok and zone or nil
	end
	-- eclairage
	local lighting = game:GetService("Lighting")
	s.FogEnd, s.Brightness, s.ClockTime = lighting.FogEnd, lighting.Brightness, lighting.ClockTime
	s.Ambient, s.OutdoorAmbient = c3(lighting.Ambient), c3(lighting.OutdoorAmbient)
	pcall(function()
		s.Exposure = lighting.ExposureCompensation
	end)
	local atm = lighting:FindFirstChildOfClass("Atmosphere")
	if atm then
		s.Atmosphere = { Density = atm.Density, Offset = atm.Offset, Haze = atm.Haze, Color = c3(atm.Color) }
	end
	local cc = lighting:FindFirstChildOfClass("ColorCorrectionEffect")
	if cc then
		s.CC = {
			Enabled = cc.Enabled,
			Brightness = cc.Brightness,
			Contrast = cc.Contrast,
			Saturation = cc.Saturation,
			Tint = c3(cc.TintColor),
		}
	end
	local bloom = lighting:FindFirstChildOfClass("BloomEffect")
	if bloom then
		s.Bloom = { Enabled = bloom.Enabled, Intensity = bloom.Intensity, Threshold = bloom.Threshold }
	end
	s.PostFx = {}
	for _, holder in ipairs({ lighting, camera }) do
		for _, child in ipairs(holder:GetChildren()) do
			-- v95 : les rayons de soleil discrets du jeu (WildRushSunRays, intensite <= SunRaysMax) ne voilent pas la scene
			local ownRays = child.Name == "WildRushSunRays" and child:IsA("SunRaysEffect") and child.Intensity <= 0.1
			if
				(child:IsA("BlurEffect") or child:IsA("DepthOfFieldEffect") or child:IsA("SunRaysEffect"))
				and child.Enabled
				and not ownRays
			then
				table.insert(s.PostFx, child.ClassName .. (holder == camera and "@cam" or ""))
			elseif holder == camera and child:IsA("PostEffect") and child.Enabled then
				table.insert(s.PostFx, child.ClassName .. "@cam")
			end
		end
	end
	-- eau / matiere de Terrain autour du cavalier (le lieu n'en contient normalement pas)
	if root then
		pcall(function()
			local p = root.Position
			local region = Region3.new(p - Vector3.new(16, 16, 16), p + Vector3.new(16, 48, 16)):ExpandToGrid(4)
			local materials = workspace.Terrain:ReadVoxels(region, 4)
			local water = 0
			for _, plane in ipairs(materials) do
				for _, row in ipairs(plane) do
					for _, m in ipairs(row) do
						if m == Enum.Material.Water then
							water += 1
						end
					end
				end
			end
			s.Water = water
		end)
	end
	-- surcouches d'interface plein ecran opaques (>= 90 % de l'ecran, fond peu transparent)
	pcall(function()
		local gui = player and player:FindFirstChildOfClass("PlayerGui")
		local count, name = 0, nil
		for _, d in ipairs(gui and gui:GetDescendants() or {}) do
			if d:IsA("GuiObject") and d.Visible and d.BackgroundTransparency < 0.5 then
				local a = d.AbsoluteSize
				if a.X >= vs.X * 0.9 and a.Y >= vs.Y * 0.9 then
					local sg = d:FindFirstAncestorOfClass("ScreenGui")
					local shown = sg == nil or sg.Enabled
					local p = d.Parent
					while shown and p and p:IsA("GuiObject") do
						shown = p.Visible
						p = p.Parent
					end
					if shown then
						count += 1
						name = name or d:GetFullName()
					end
				end
			end
		end
		s.Overlays, s.OverlayName = count, name
	end)
	s.Errors = ctx.Errors and ctx.Errors() or 0
	return s
end

-- DIAGNOSTIC DU HUB (retour v87 « le bateau n'apparait pas ») ---------------------------------------------------------
-- Une ligne « [HubDiag] ... » 1 s apres l'arrivee au zoo puis toutes les 5 s pendant 20 s : version du lieu, camera
-- (position, elevation, cap), tailles reelles du bateau et d'un enclos (GetExtentsSize), source du bateau (asset /
-- procedural), distance camera -> bateau, pieces du bateau visibles, presence de la piste et du canon, cavalier cache.
RenderDiag.HubPrefix = "[HubDiag]"
RenderDiag.HubFirstDelay = 1
RenderDiag.HubInterval = 5
RenderDiag.HubDuration = 20

-- Codes d'alerte du hub (liste vide => OK). PURE.
function RenderDiag.hubVerdict(s): { string }
	local out = {}
	if not s.BoatFound then
		table.insert(out, "NO_BOAT")
	else
		local bs = s.BoatSize
		local longest = type(bs) == "table" and math.max(bs.x or 0, bs.z or 0) or 0
		if longest > 400 then
			table.insert(out, "BOAT_GIANT")
		elseif longest > 0 and longest < 30 then
			table.insert(out, "BOAT_TINY")
		end
		if (s.BoatVisible or 0) == 0 then
			table.insert(out, "BOAT_HIDDEN")
		end
		if type(s.CamDist) == "number" and s.CamDist > 400 then
			table.insert(out, "CAM_FAR")
		end
	end
	local ps = s.PenSize
	if type(ps) == "table" and math.max(ps.x or 0, ps.z or 0) > 40 then
		table.insert(out, "PEN_GIANT")
	end
	if s.TrackShown then
		table.insert(out, "TRACK_VISIBLE")
	end
	if s.CannonShown then
		table.insert(out, "CANNON_VISIBLE")
	end
	if s.RiderShown then
		table.insert(out, "RIDER_VISIBLE")
	end
	-- refonte C1 : zoo procedural (ZooDeck) : canon de depart present, parcelles completes, budget de pieces tenu
	if s.BoatFound and s.BoatSource == "procedural" then
		if not s.LaunchCannon then
			table.insert(out, "NO_LAUNCH_CANNON")
		end
		if type(s.Slots) == "number" and (s.Pens or 0) ~= s.Slots then
			table.insert(out, "PENS_MISSING")
		end
		if type(s.PartCount) == "number" and type(s.PartBudget) == "number" and s.PartCount > s.PartBudget then
			table.insert(out, "PARTS_OVER")
		end
	end
	return out
end

-- Ligne de diagnostic du hub. PURE (table simple -> texte).
function RenderDiag.hubFormat(s): string
	local parts = { RenderDiag.HubPrefix }
	local function add(key, value)
		table.insert(parts, key .. "=" .. value)
	end
	add("t", num(s.T, 0))
	add("pv", type(s.PlaceVersion) == "number" and tostring(s.PlaceVersion) or "?")
	add("hub", s.HubMode and "1" or "0")
	add("cam", vec(s.Cam))
	add("pitch", num(s.PitchDeg, 0))
	add("yaw", num(s.YawDeg, 0))
	add("fov", num(s.Fov, 0))
	-- angle du bateau (HubCamera.Profile) : classe d'ecran, elevation / cap / champ / recul du cadrage retenu, decalage
	add("camClass", tostring(s.CamClass or "?"))
	add(
		"profile",
		num(s.ProfPitch, 0) .. "/" .. num(s.ProfYaw, 0) .. "/" .. num(s.ProfFov, 0) .. "/" .. num(s.ProfDist, 0)
	)
	add("shift", num(s.ShiftX, 1) .. "," .. num(s.ShiftY, 1))
	add("boat", s.BoatFound and tostring(s.BoatSource or "?") or "none")
	add("boatSize", vec(s.BoatSize))
	add("penSize", vec(s.PenSize))
	add("pens", tostring(s.Pens or 0) .. "/" .. tostring(s.Slots or "?"))
	add("free", tostring(s.Free or 0))
	add("species", tostring(s.Captured or 0)) -- enclos d'especes capturees de ce pont (enclos manquants)
	add("deck", tostring(s.DeckPage or 1) .. "/" .. tostring(s.DeckPages or 1))
	add("deckLen", num(s.DeckLen, 0))
	add("scene", tostring(s.PartCount or "?") .. "/" .. tostring(s.PartBudget or "?"))
	add("launchCannon", s.LaunchCannon and "1" or "0")
	add("animals", tostring(s.Animals or 0))
	add("camDist", num(s.CamDist, 0))
	add("boatParts", tostring(s.BoatVisible or 0) .. "/" .. tostring(s.BoatParts or 0))
	add("track", s.TrackShown and "1" or "0")
	add("cannon", s.CannonShown and "1" or "0")
	add("rider", s.RiderShown and "1" or "0")
	local v = RenderDiag.hubVerdict(s)
	add("verdict", #v == 0 and "OK" or table.concat(v, ","))
	return table.concat(parts, " ")
end

local function ext(model)
	local ok, size = pcall(function()
		return model:GetExtentsSize()
	end)
	return ok and size and { x = size.X, y = size.Y, z = size.Z } or nil
end

-- Releve du hub (Roblox). ctx = { Player, Mode = function() -> "hub"/"run", Frame = function() -> cadrage HubCamera }.
function RenderDiag.hubSample(ctx)
	local s = {}
	local player = ctx.Player
	local camera = workspace.CurrentCamera
	s.T = os.clock() - (ctx.T0 or os.clock())
	local okPv, pv = pcall(function()
		return game.PlaceVersion
	end)
	s.PlaceVersion = okPv and pv or nil
	s.HubMode = ctx.Mode and ctx.Mode() == "hub"
	if camera then
		local cf = camera.CFrame
		s.Cam = v3(cf.Position)
		local lv = cf.LookVector
		s.PitchDeg = math.deg(math.asin(math.clamp(-lv.Y, -1, 1)))
		s.YawDeg = math.deg(math.atan2(-lv.X, -lv.Z))
		s.Fov = camera.FieldOfView
	end
	local okFr, fr = pcall(function()
		return ctx.Frame and ctx.Frame()
	end)
	if okFr and type(fr) == "table" then
		s.CamClass, s.ProfPitch, s.ProfYaw, s.ProfFov, s.ProfDist =
			fr.Class, fr.PitchDeg, fr.YawDeg, fr.Fov, fr.Distance
		s.ShiftX, s.ShiftY = fr.Shift and fr.Shift.x, fr.Shift and fr.Shift.y
	end
	local world = workspace:FindFirstChild("WildRushWorld")
	local hubs = world and world:FindFirstChild("Hubs")
	local boat = hubs and player and hubs:FindFirstChild("Boat" .. tostring(player.UserId))
	s.BoatFound = boat ~= nil
	if boat then
		s.BoatSource = boat:GetAttribute("BoatSource")
		-- taille du bateau : coque seule (le ciel de nuages autour fausserait la mesure)
		local stage = boat:FindFirstChild("BoatStage") or boat:FindFirstChild("BoatHull")
		s.BoatSize = ext(stage or boat)
		s.Slots = boat:GetAttribute("PenSlots")
		s.Free = boat:GetAttribute("FreePens")
		s.Captured = boat:GetAttribute("CapturedPens")
		s.DeckPage = boat:GetAttribute("DeckPage")
		s.DeckPages = boat:GetAttribute("DeckPages")
		s.DeckLen = boat:GetAttribute("DeckLength")
		s.PartCount = boat:GetAttribute("PartCount")
		s.PartBudget = boat:GetAttribute("PartBudget")
		s.LaunchCannon = boat:FindFirstChild("LaunchCannon") ~= nil
		local total, visible, pens, animals = 0, 0, 0, 0
		for _, d in ipairs(boat:GetDescendants()) do
			if d:IsA("BasePart") then
				total += 1
				if d.Transparency < 0.95 and d.LocalTransparencyModifier < 0.95 then
					visible += 1
				end
			elseif d:IsA("Model") and d:GetAttribute("HubPen") ~= nil then
				animals += 1
			end
		end
		for _, c in ipairs(boat:GetChildren()) do
			if c.Name == "PenAsset" or c.Name == "Pen" then
				pens += 1
				if not s.PenSize then
					s.PenSize = c:IsA("Model") and ext(c) or v3(c.Size)
				end
			end
		end
		s.BoatParts, s.BoatVisible, s.Pens, s.Animals = total, visible, pens, animals
		local okPos, pos = pcall(function()
			return (stage or boat):GetBoundingBox().Position
		end)
		if okPos and pos and camera then
			s.CamDist = (camera.CFrame.Position - pos).Magnitude
		end
	end
	local tracks = world and world:FindFirstChild("Tracks")
	local track = tracks and player and tracks:FindFirstChild(tostring(player.UserId))
	s.TrackShown = track ~= nil
	s.CannonShown = track ~= nil and track:FindFirstChild("Cannon", true) ~= nil
	local character = player and player.Character
	local head = character and (character:FindFirstChild("Head") or character:FindFirstChild("HumanoidRootPart"))
	s.RiderShown = head ~= nil
		and head:IsA("BasePart")
		and head.LocalTransparencyModifier < 0.95
		and head.Transparency < 0.95
	return s
end

-- BOUCLE ----------------------------------------------------------------------------------------------------------------

local state = { Token = 0, ErrorsTotal = 0, LogConn = nil }

local function watchErrors()
	if state.LogConn then
		return
	end
	pcall(function()
		state.LogConn = game:GetService("LogService").MessageOut:Connect(function(message, kind)
			if kind == Enum.MessageType.MessageError and not string.find(message, RenderDiag.Prefix, 1, true) then
				state.ErrorsTotal += 1
			end
		end)
	end)
end

local function isEnabled()
	local ok, attr = pcall(function()
		return game:GetService("ReplicatedStorage"):GetAttribute("RenderDiag")
	end)
	return RenderDiag.enabled(ok and attr or nil)
end

-- FLUIDITE (C) : ligne « [Perf] » toutes les PerfInterval s pendant TOUTE la course (cadence moyenne / mini sur 5 s,
-- sauvages animes, rigs, pieces de decor, particules par seconde) : l'utilisateur copie ces lignes depuis l'Output.
RenderDiag.PerfInterval = 10

local function perfLine(ctx)
	local PerfStats = require(game:GetService("ReplicatedStorage"):WaitForChild("WildRush"):WaitForChild("PerfStats"))
	local perf = PerfStats.shared
	local counts = table.clone(perf.Counts)
	local scen = ctx.Scenery and ctx.Scenery.stats and ctx.Scenery.stats()
	if scen then
		counts.Parts = (scen.Parts or 0) + (scen.Horizon or 0)
	end
	local rate = 0
	for _, d in ipairs(workspace:GetDescendants()) do
		if d:IsA("ParticleEmitter") and d.Enabled then
			rate += d.Rate
		end
	end
	counts.Particles = rate
	return PerfStats.format(PerfStats.summary(perf, os.clock()), counts)
end

-- Depart d'une course : une ligne tout de suite, puis toutes les Interval s pendant Duration s (une nouvelle course relance).
function RenderDiag.start(ctx)
	if not isEnabled() then
		return
	end
	watchErrors()
	state.Token += 1
	local token = state.Token
	local errors0 = state.ErrorsTotal
	ctx.T0 = os.clock()
	ctx.Errors = function()
		return state.ErrorsTotal - errors0
	end
	task.spawn(function()
		while state.Token == token do
			task.wait(RenderDiag.PerfInterval)
			if state.Token ~= token or not isEnabled() then
				return
			end
			local okP, line = pcall(perfLine, ctx)
			print(okP and line or ("[Perf] releve en erreur : " .. tostring(line)))
		end
	end)
	task.spawn(function()
		task.wait(RenderDiag.EarlyDelay) -- ligne precoce : la piste du nouveau run est-elle deja la ? (R8 v95)
		if state.Token == token and isEnabled() then
			local okE, early = pcall(function()
				return RenderDiag.format(RenderDiag.sample(ctx))
			end)
			print(okE and early or (RenderDiag.Prefix .. " releve en erreur : " .. tostring(early)))
		end
		task.wait(math.max(RenderDiag.FirstDelay - RenderDiag.EarlyDelay, 0)) -- camera et decor poses
		local elapsed = 0
		while state.Token == token and elapsed <= RenderDiag.Duration do
			if not isEnabled() then
				return
			end
			local ok, line = pcall(function()
				return RenderDiag.format(RenderDiag.sample(ctx))
			end)
			print(ok and line or (RenderDiag.Prefix .. " releve en erreur : " .. tostring(line)))
			task.wait(RenderDiag.Interval)
			elapsed += RenderDiag.Interval
		end
	end)
end

-- Fin de course / hub : les releves en cours s'arretent.
function RenderDiag.stop()
	state.Token += 1
end

-- Arrivee au zoo : une ligne [HubDiag] apres HubFirstDelay s, puis toutes les HubInterval s pendant HubDuration s.
function RenderDiag.hubStart(ctx)
	if not isEnabled() then
		return
	end
	state.HubToken = (state.HubToken or 0) + 1
	local token = state.HubToken
	ctx.T0 = os.clock()
	task.spawn(function()
		task.wait(RenderDiag.HubFirstDelay)
		local elapsed = 0
		while state.HubToken == token and elapsed <= RenderDiag.HubDuration do
			if not isEnabled() then
				return
			end
			local ok, line = pcall(function()
				return RenderDiag.hubFormat(RenderDiag.hubSample(ctx))
			end)
			print(ok and line or (RenderDiag.HubPrefix .. " releve en erreur : " .. tostring(line)))
			task.wait(RenderDiag.HubInterval)
			elapsed += RenderDiag.HubInterval
		end
	end)
end

function RenderDiag.hubStop()
	state.HubToken = (state.HubToken or 0) + 1
end

return RenderDiag
