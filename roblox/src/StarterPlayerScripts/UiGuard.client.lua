-- LocalScript : StarterPlayer/StarterPlayerScripts/UiGuard
-- Garde-fou d'affichage (retour Studio du 2026-12-16, capture 3 : grandes formes translucides en « W / X » au premier plan). La cause exacte n'a PAS pu
-- être reproduite hors de Studio : ce script masque, s'il en reste, tout décor d'interface PASSIF, tourné, semi-transparent, qui couvre une grande part
-- de l'écran plus de 6 s (règle pure UiStyle.fxOrphan, testée). Il ne touche ni aux textes, ni aux boutons, ni aux fonds plein écran non tournés
-- (assombrissement d'une fenêtre, écran de chargement). Coût : un test de classe par objet ajouté ; balayage des seuls candidats toutes les 2 s.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local UiStyle = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UiStyle"))
local playerGui = player:WaitForChild("PlayerGui")

local tracked = setmetatable({}, { __mode = "k" }) -- objet -> heure d'arrivée (clés faibles : un objet détruit sort tout seul)
local warned = false

local function consider(o)
	if o:IsA("Frame") or o:IsA("ImageLabel") then
		tracked[o] = os.clock()
	end
end
for _, d in ipairs(playerGui:GetDescendants()) do
	consider(d)
end
playerGui.DescendantAdded:Connect(consider)

task.spawn(function()
	while true do
		task.wait(2)
		local cam = workspace.CurrentCamera
		local vs = cam and cam.ViewportSize
		if vs and vs.X > 0 then
			local now = os.clock()
			for o, born in pairs(tracked) do
				if not o.Parent then
					tracked[o] = nil
				elseif o.Visible and o.Rotation % 90 ~= 0 then
					local ok, bad = pcall(function()
						local tr = o.BackgroundTransparency
						if o:IsA("ImageLabel") then
							tr = math.min(tr, o.ImageTransparency)
						end
						return UiStyle.fxOrphan({
							w = o.AbsoluteSize.X,
							h = o.AbsoluteSize.Y,
							sw = vs.X,
							sh = vs.Y,
							transparency = tr,
							rotation = o.Rotation,
							age = now - born,
							hasText = false,
							interactive = o.Active,
						})
					end)
					if ok and bad then
						o.Visible = false
						tracked[o] = nil
						if not warned then
							warned = true
							warn("[UiGuard] décor d'interface translucide orphelin masqué : " .. o:GetFullName())
						end
					end
				end
			end
		end
	end
end)
