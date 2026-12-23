-- Fichier VOLONTAIREMENT faux : chaque ligne doit être signalée par tools/api_check.py (voir tests/api_static.luau).
local Workspace = game:GetService("Workspace")
local Faux = game:GetService("ServiceQuiNExistePas")
local p = Instance.new("Part")
p.Anchord = true
p:SetAtribute("x", 1)
p.Material = Enum.Material.Neige
local q = Instance.new("PartieInexistante")
local b = Instance.new("BasePart")
p.AssemblyMass = 3
Workspace:Raycst(Vector3.zero, Vector3.zero)
local bouton = creer(function()
	bouton.Visible = false
end)
return { p, q, b, Faux }
