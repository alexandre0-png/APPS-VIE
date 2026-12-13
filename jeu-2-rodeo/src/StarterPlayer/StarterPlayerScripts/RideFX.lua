-- RideFX (client) : rendu LOCAL et cosmetique du cavalier et de sa monture, par-dessus la pose que le serveur replique.
--  1. Lissage : le serveur ecrit la pose a 60 Hz mais Roblox ne replique les pieces ancrees qu'a ~20 Hz (cause du mouvement
--     saccade). On detecte chaque nouvelle valeur serveur, on en deduit la vitesse et on extrapole (RideSmooth, pur).
--  2. Monture : balancement de course, cabrage au saut, ruade a l'atterrissage et au changement de monture (RideAnim, pur).
--     Si le modele est rigge (tag WRAnimal), AnimalAnimator anime en plus les membres a partir de l'attribut AnimState.
--  3. Cavalier : pose assise (Motor6D.Transform R15 : bassin, genoux, buste, bras) et enfoncement dans la selle.
--  4. Source UNIQUE de pose lissee : la racine (RideSmooth) ; la monture est placee a racine lissee + decalage serveur
--     (mediane de 3, lisse), donc monture et cavalier bougent d'un bloc ; la camera suit RideFX.Focus (la meme pose, SANS
--     balancement cosmetique). Avant (v80) : deux lissages independants + camera sur la racine apres rotations cosmetiques.
--  5. Secousse de colere pleine (attribut de monture « Tantrum ») : cabrage, ruades, tremblement (RideAnim).
--  6. Atterrissage en selle (LandingPose, pur) : fin du tir du canon, atterrissage sur un animal, retour en selle. La
--     monture s'ecrase (descend, pique du nez ; pattes flechies si elle est riggee : attribut LOCAL WRLand lu par
--     AnimalAnimator), le cavalier s'enfonce puis rebondit, petite poussiere (deps.OnLand). Repli sans rig : pivot seul ;
--     sans monture visible : rien. La camera n'est jamais touchee (Focus calcule avant ces decalages).
-- Degradation : sans monture, sans joints R15 (R6) ou racine non ancree (ejection, physique), on ne touche a rien.
-- NON TESTE hors Studio : axes des Motor6D R15, ordre d'execution face a l'Animator, rendu des selles.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WildRush = ReplicatedStorage:WaitForChild("WildRush")
local GameConfig = require(WildRush:WaitForChild("GameConfig"))
local AnimalConfig = require(WildRush:WaitForChild("AnimalConfig"))
local RideSmooth = require(WildRush:WaitForChild("RideSmooth"))
local RideAnim = require(WildRush:WaitForChild("RideAnim"))
local LandingPose = require(WildRush:WaitForChild("LandingPose"))

local RideFX = {}
RideFX.__index = RideFX

-- deps : { IsActive = () -> boolean (course en cours), IsFlying = () -> boolean (saut-lasso),
--          OnLand = (kind, ground: Vector3, dust: number) -> () (facultatif : poussiere d'atterrissage) }
function RideFX.new(player: Player, deps)
	local self = setmetatable({}, RideFX)
	self.Player = player
	self.Deps = deps
	self:Reset()
	return self
end

function RideFX:Reset()
	self.RootS = RideSmooth.new()
	self.MountS = RideSmooth.new()
	self.Anim = RideAnim.new()
	self.RootRot = nil
	self.MountRot = nil
	self.LastMount = nil
	self.Motors = nil
	self.MotorsFor = nil
	self.NextTrackStop = 0
	self.OffS = RideSmooth.newOffset() -- decalage lisse monture - racine (studs)
	self.Focus = nil -- { x, y, z } : pose lissee du cavalier pour la camera (nil = indisponible, la camera lit la racine)
	self.Land = LandingPose.new()
	self.WasFlying = false
	self:ClearLandAttr()
end

-- Atterrissage demande par le client (remotes Cannon, Mounted, Remount, Revived) : joue des que la monture est visible.
function RideFX:Landing(kind: string?)
	return LandingPose.request(self.Land, kind or "mount")
end

-- Attribut LOCAL (jamais replique : ecrit par le client) lu par AnimalAnimator pour flechir les pattes du rig.
function RideFX:SetLandAttr(mount, w: number)
	if mount and mount.Parent then
		local cur = mount:GetAttribute("WRLand")
		if w > 0.005 then
			if cur == nil or math.abs(cur - w) > 0.005 then
				mount:SetAttribute("WRLand", math.floor(w * 1000 + 0.5) / 1000)
			end
		elseif cur ~= nil then
			mount:SetAttribute("WRLand", nil)
		end
	end
	if self.LandAttrOn and self.LandAttrOn ~= mount then
		pcall(function()
			self.LandAttrOn:SetAttribute("WRLand", nil)
		end)
	end
	self.LandAttrOn = (w > 0.005) and mount or nil
end

function RideFX:ClearLandAttr()
	if self.LandAttrOn then
		pcall(function()
			self.LandAttrOn:SetAttribute("WRLand", nil)
		end)
	end
	self.LandAttrOn = nil
end

-- Decalage monture - racine (difference des derniers echantillons SERVEUR), filtre par RideSmooth.offset (mediane + lissage).
function RideFX:MountOffset(dt: number)
	local r, m = self.RootS, self.MountS
	return RideSmooth.offset(self.OffS, m.Sx - r.Sx, m.Sy - r.Sy, m.Sz - r.Sz, dt)
end

-- Dossier de piste du joueur (workspace.WildRushWorld.Tracks.<UserId>).
function RideFX:TrackFolder()
	local folder = self.Track
	if folder and folder.Parent then
		return folder
	end
	local world = workspace:FindFirstChild("WildRushWorld")
	local tracks = world and world:FindFirstChild("Tracks")
	folder = tracks and tracks:FindFirstChild(tostring(self.Player.UserId))
	self.Track = folder
	return folder
end

function RideFX:FindMount()
	local cached = self.MountRef
	local folder = self:TrackFolder()
	if not folder then
		return nil
	end
	if cached and cached.Parent == folder and cached.Name ~= "Runaway" then
		return cached
	end
	self.MountRef = nil
	for _, child in ipairs(folder:GetChildren()) do
		-- « Runaway » = monture fantome du saut-lasso (clone de l'ancienne monture) : jamais la monture du joueur
		if child.Name ~= "Runaway" and child:GetAttribute("WRMount") == true then
			self.MountRef = child
			return child
		end
	end
	return nil
end

-- Articulations R15 du personnage (nil si absentes : R6 ou personnage incomplet).
function RideFX:FindMotors(character)
	if self.MotorsFor == character then
		return self.Motors
	end
	local motors, count = {}, 0
	for key, info in pairs(RideAnim.R15Joints) do
		local part = character:FindFirstChild(info[2])
		local motor = part and part:FindFirstChild(info[1])
		if motor and motor:IsA("Motor6D") then
			motors[key] = motor
			count += 1
		end
	end
	self.MotorsFor = character
	self.Motors = count >= 6 and motors or nil
	self.Posed = false
	return self.Motors
end

-- Rend les articulations a leur pose neutre (fin de course, saut-lasso, ejection).
function RideFX:Release()
	if self.Posed and self.Motors then
		for _, motor in pairs(self.Motors) do
			pcall(function()
				motor.Transform = CFrame.new()
			end)
		end
	end
	self.Posed = false
end

-- L'animation par defaut (Animate) ecrase Motor6D.Transform : on la fait taire pendant la pose assise.
function RideFX:QuietAnimations(character, now)
	if now < self.NextTrackStop then
		return
	end
	self.NextTrackStop = now + 0.3
	pcall(function()
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
		if animator then
			for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
				track:Stop(0.1)
			end
		end
	end)
end

function RideFX:Pose(character, anim, now, land)
	local motors = self:FindMotors(character)
	if not motors then
		return
	end
	self:QuietAnimations(character, now)
	for key, motor in pairs(motors) do
		local angles = anim.Joints[key]
		if angles then
			local extra = 0
			if land and land.Active then
				if key == "Waist" then
					extra = land.Waist
				elseif key == "RightKnee" or key == "LeftKnee" then
					extra = land.Knee
				elseif key == "RightHip" or key == "LeftHip" then
					extra = land.Hip
				end
			end
			motor.Transform = CFrame.Angles(angles[1] + extra, angles[2], angles[3])
		end
	end
	self.Posed = true
end

function RideFX:Step(dt: number)
	local deps = self.Deps
	local character = self.Player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not deps.IsActive() or not root or root.Anchored ~= true then
		if self.Posed then
			self:Release()
		end
		if self.RootS.Has or self.MountS.Has then
			self:Reset()
		end
		self.Focus = nil
		return
	end
	local now = os.clock()

	-- cavalier : pose repliquee lissee (extrapolation)
	local cf = root.CFrame
	local p = cf.Position
	if RideSmooth.observe(self.RootS, p.X, p.Y, p.Z, now) or not self.RootRot then
		self.RootRot = CFrame.new(p):Inverse() * cf -- rotation serveur seule (jamais celle que le client a ecrite)
	end
	local rx, ry, rz = RideSmooth.sample(self.RootS, now, dt)
	self.Focus = { x = rx, y = ry, z = rz } -- cible de camera : pose lissee, sans cosmetique
	local flying = deps.IsFlying()
	local mount = (not flying) and self:FindMount() or nil
	if self.WasFlying and not flying then
		LandingPose.request(self.Land, "mount") -- fin du saut : atterrissage (doublon du remote ignore)
	end
	self.WasFlying = flying
	if not mount then
		LandingPose.step(self.Land, dt, false)
		self:ClearLandAttr()
		if self.Posed then
			self:Release()
		end
		root.CFrame = CFrame.new(rx, ry, rz) * self.RootRot
		return
	end

	-- nouvelle monture : on repart de sa pose serveur et elle se cabre
	if self.LastMount ~= mount then
		-- changement de monture SANS atterrissage (rare) : elle se cabre ; a l'atterrissage, la compression la remplace
		if self.LastMount ~= nil and not (self.Land.Pending or LandingPose.active(self.Land)) then
			RideAnim.swap(self.Anim)
		end
		self.LastMount = mount
		self.MountS = RideSmooth.new()
		self.MountRot = nil
		self.OffS = RideSmooth.newOffset()
	end
	local pivot = mount:GetPivot()
	local mp = pivot.Position
	-- MountS ne sert qu'a DETECTER les echantillons serveur de la monture (Sx, Sy, Sz) : sa position affichee vient de la
	-- racine lissee + decalage (une seule source de verite, monture et cavalier d'un bloc)
	if RideSmooth.observe(self.MountS, mp.X, mp.Y, mp.Z, now) or not self.MountRot then
		self.MountRot = CFrame.new(mp):Inverse() * pivot
	end
	local ox, oy, oz = self:MountOffset(dt)
	local mx, my, mz = rx + ox, ry + oy, rz + oz

	local state = mount:GetAttribute("AnimState")
	local anim = RideAnim.step(self.Anim, dt, {
		State = state,
		Speed01 = mount:GetAttribute("AnimSpeed"),
		Anger01 = state == "angry" and 1 or 0,
		Tantrum = mount:GetAttribute("Tantrum") == true,
	})

	local land = LandingPose.step(self.Land, dt, true)
	if land.Started and deps.OnLand then
		local def0 = AnimalConfig.Animals[mount:GetAttribute("AnimalName") or mount.Name]
		local seat0 = (def0 and def0.RideHeight or 5) + GameConfig.SeatHeight
		pcall(deps.OnLand, self.Land.Kind, Vector3.new(rx, ry - seat0, rz), land.Dust)
	end
	self:SetLandAttr(mount, land.Crouch)
	local mountCF = CFrame.new(mx, my - land.MountDrop, mz)
		* self.MountRot
		* CFrame.Angles(anim.Pitch + land.MountPitch, 0, anim.Roll)
	mount:PivotTo(mountCF)
	RideSmooth.mark(self.MountS, mx, my - land.MountDrop, mz) -- ce que le client a ecrit n'est pas un echantillon serveur

	-- le serveur place la racine a (dos de la monture + SeatHeight) ; on retrouve le sol, puis on assoit le cavalier sur le vrai dos
	local def = AnimalConfig.Animals[mount:GetAttribute("AnimalName") or mount.Name]
	local serverSeat = (def and def.RideHeight or 5) + GameConfig.SeatHeight
	local visualSeat = mount:GetAttribute("SeatY") or serverSeat
	local ground = Vector3.new(rx, ry - serverSeat, rz)
	root.CFrame = CFrame.new(ground)
		* self.RootRot
		* CFrame.Angles(anim.Pitch + land.MountPitch, 0, anim.Roll)
		* CFrame.new(0, visualSeat - anim.SeatDrop + anim.RiderDip - land.MountDrop - land.RiderDrop, 0)
	local written = root.Position
	RideSmooth.mark(self.RootS, written.X, written.Y, written.Z) -- la racine ecrite n'est pas au point rendu par sample
	self:Pose(character, anim, now, land)
end

return RideFX
