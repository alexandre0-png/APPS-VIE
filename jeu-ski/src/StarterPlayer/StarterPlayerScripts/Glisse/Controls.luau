--!strict
-- Controls : lecture des périphériques (clavier, souris, manette, tactile) -> entrée brute pour GlisseInput.
-- Clavier : Q/A/← gauche, D/→ droite, Z/W/↑ recherche de vitesse (poussée à l'arrêt), S/↓ frein, Espace saut
-- (maintenir = charger). Actions : R recommencer, 1 ski, 2 snowboard, B assistance, C caméra confort, G déchausser.
-- Manette : stick gauche (virage / avant / frein), R2 vitesse, L2 frein, A saut, stick droit caméra,
-- Y changer de discipline, X recommencer, R1 figure (rotation), B grab, L3 déchausser / rechausser (la croix reste à la navigation de l'interface).
-- Clavier figures : Maj gauche = figure (le virage devient rotation en l'air), F = grab.
-- Tactile : joystick dynamique sur la moitié gauche, bouton saut, glisser à droite = caméra.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")

local Controls = {}
Controls.__index = Controls

local ACTION_KEYS = {
	[Enum.KeyCode.R] = "restart",
	[Enum.KeyCode.One] = "ski",
	[Enum.KeyCode.Two] = "snowboard",
	[Enum.KeyCode.B] = "assist",
	[Enum.KeyCode.C] = "comfort",
	[Enum.KeyCode.G] = "toggleRide",
	[Enum.KeyCode.ButtonY] = "switchDiscipline",
	[Enum.KeyCode.ButtonX] = "restart",
	[Enum.KeyCode.ButtonL3] = "toggleRide", -- clic du stick gauche : déchausser / rechausser
}

function Controls.new(cfg: any, onAction: (string) -> ()): any
	local self = setmetatable({
		cfg = cfg,
		onAction = onAction,
		enabled = true,
		touchStick = nil :: { id: InputObject, ox: number, oy: number, x: number, y: number }?,
		touchCam = nil :: InputObject?,
		touchJump = false,
		orbitDX = 0,
		orbitDY = 0,
		lastSource = "keyboard",
		connections = {} :: { RBXScriptConnection },
		gui = nil :: ScreenGui?,
	}, Controls)
	self:_connect()
	return self
end

function Controls:_connect()
	local c = self.connections
	table.insert(
		c,
		UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
			-- Menu principal ouvert (attribut posé par l'interface) : aucune commande de glisse, aucune action (Q/E, M, R, 1/2…).
			if Players.LocalPlayer:GetAttribute("Ski_MenuOpen") == true then
				return
			end
			if input.UserInputType == Enum.UserInputType.Touch then
				self.lastSource = "touch"
				if processed then
					return
				end
				local cam = workspace.CurrentCamera
				local half = if cam then cam.ViewportSize.X / 2 else 400
				if input.Position.X < half and self.touchStick == nil then
					self.touchStick = {
						id = input,
						ox = input.Position.X,
						oy = input.Position.Y,
						x = input.Position.X,
						y = input.Position.Y,
					}
				elseif input.Position.X >= half and self.touchCam == nil then
					self.touchCam = input
				end
				return
			end
			if processed then
				return
			end
			if input.UserInputType == Enum.UserInputType.Keyboard then
				self.lastSource = "keyboard"
			elseif input.UserInputType.Name:find("Gamepad") then
				self.lastSource = "gamepad"
			end
			local action = ACTION_KEYS[input.KeyCode]
			if action then
				self.onAction(action)
			end
		end)
	)
	table.insert(
		c,
		UserInputService.InputChanged:Connect(function(input: InputObject)
			local st = self.touchStick
			if st and input == st.id then
				st.x, st.y = input.Position.X, input.Position.Y
			elseif input == self.touchCam then
				self.orbitDX += input.Delta.X
				self.orbitDY += input.Delta.Y
			elseif input.UserInputType == Enum.UserInputType.MouseMovement then
				if UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
					self.orbitDX += input.Delta.X
					self.orbitDY += input.Delta.Y
				end
			end
		end)
	)
	table.insert(
		c,
		UserInputService.InputEnded:Connect(function(input: InputObject)
			local st = self.touchStick
			if st and input == st.id then
				self.touchStick = nil
			elseif input == self.touchCam then
				self.touchCam = nil
			end
		end)
	)
end

-- Entrée brute de l'image courante (voir GlisseInput).
function Controls:read(dt: number?): any
	local frames = math.clamp((dt or 1 / 60) * 60, 0, 6) -- vitesse de caméra au stick : par seconde, pas par image
	if not self.enabled or UserInputService:GetFocusedTextBox() or GuiService.MenuIsOpen or Players.LocalPlayer:GetAttribute("Ski_MenuOpen") == true then
		return { source = self.lastSource }
	end
	local function key(...: Enum.KeyCode): boolean
		for _, k in { ... } do
			if UserInputService:IsKeyDown(k) then
				return true
			end
		end
		return false
	end
	local raw: any = {
		left = key(Enum.KeyCode.Q, Enum.KeyCode.A, Enum.KeyCode.Left),
		right = key(Enum.KeyCode.D, Enum.KeyCode.Right),
		up = key(Enum.KeyCode.Z, Enum.KeyCode.W, Enum.KeyCode.Up),
		down = key(Enum.KeyCode.S, Enum.KeyCode.Down),
		jump = key(Enum.KeyCode.Space) or self.touchJump,
		trick = key(Enum.KeyCode.LeftShift) or self.touchTrick == true, -- figure : le virage devient rotation
		grab = key(Enum.KeyCode.F) or self.touchGrab == true,
		stickX = 0,
		stickY = 0,
		brakeTrigger = 0,
		tuckTrigger = 0,
		source = self.lastSource,
	}
	-- Manette 1
	if UserInputService.GamepadEnabled then
		for _, st in UserInputService:GetGamepadState(Enum.UserInputType.Gamepad1) do
			if st.KeyCode == Enum.KeyCode.Thumbstick1 then
				if st.Position.Magnitude > 0.1 then
					raw.stickX, raw.stickY = st.Position.X, st.Position.Y
					self.lastSource = "gamepad"
				end
			elseif st.KeyCode == Enum.KeyCode.Thumbstick2 then
				if st.Position.Magnitude > 0.15 then
					self.orbitDX += st.Position.X * 12 * frames
					self.orbitDY -= st.Position.Y * 8 * frames
				end
			elseif st.KeyCode == Enum.KeyCode.ButtonR2 then
				raw.tuckTrigger = st.Position.Z
			elseif st.KeyCode == Enum.KeyCode.ButtonL2 then
				raw.brakeTrigger = st.Position.Z
			end
		end
		if UserInputService:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.ButtonA) then
			raw.jump = true
		end
		if UserInputService:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.ButtonR1) then
			raw.trick = true
		end
		if UserInputService:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.ButtonB) then
			raw.grab = true
		end
	end
	-- Joystick tactile
	local ts = self.touchStick
	if ts then
		local GlisseInput = self.glisseInput
		if GlisseInput then
			raw.stickX, raw.stickY = GlisseInput.touchAxes(self.cfg, ts.ox, ts.oy, ts.x, ts.y)
		end
		raw.source = "touch"
	end
	return raw
end

-- Consomme le déplacement d'orbite caméra accumulé (pixels).
function Controls:takeOrbit(): (number, number)
	local dx, dy = self.orbitDX, self.orbitDY
	self.orbitDX, self.orbitDY = 0, 0
	return dx, dy
end

function Controls:destroy()
	for _, conn in self.connections do
		conn:Disconnect()
	end
	table.clear(self.connections)
end

return Controls
