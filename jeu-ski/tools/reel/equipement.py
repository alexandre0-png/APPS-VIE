#!/usr/bin/env python3
"""Assemble un script pour tools/roblox_reel.py : charge les modèles Equip_* sur un vrai serveur Roblox avec DecorLoader, les pose sur un R15 et un R6
avec le code ACTUEL du dépôt (GlisseEquipment, EquipmentModels, Config/Equipment, DecorMaterials, AvatarLook) et mesure leur emprise dans le
repère du pavé remplacé. Aucune version de la place n'est enregistrée ni publiée.
Usage (depuis jeu-ski/) : python3 tools/reel/equipement.py <sortie.luau> && REEL_MAX=30000 python3 tools/roblox_reel.py <sortie.luau> 150
"""
import json, re, sys
R='src/'; rd=lambda p: open(R+p).read()
ids=json.load(open('assets/models/ids.json')); sizes=re.findall(r'\t(Equip_\w+) = (\{.*?\}),',rd('ReplicatedStorage/Config/DecorSizes.luau'))
mod=lambda n,src: f"local {n} = (function(script)\n"+re.sub(r'^--!\w+.*$','',src,flags=re.M)+"\nend)(nil)\n"
em=rd('ServerScriptService/Glisse/EquipmentModels.luau').replace('require(Config:WaitForChild("Equipment")) :: any','Equipment')
ge=rd('ServerScriptService/Glisse/GlisseEquipment.luau').replace('require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Equipment")) :: any','Equipment').replace('require(script.Parent:WaitForChild("EquipmentModels")) :: any','EquipmentModels')
dm=rd('ReplicatedStorage/Shared/DecorMaterials.luau'); al=rd('ReplicatedStorage/Shared/AvatarLook.luau')
out='local RS = game:GetService("ReplicatedStorage")\n'+mod('Equipment',rd('ReplicatedStorage/Config/Equipment.luau').replace('local Equipment','local E0').replace('return Equipment','return E0'))
for n,s in (('EquipmentModels',em),('GlisseEquipment',ge),('DM',dm),('AvatarLook',al)): out+=mod(n,s)
out+='local Sizes = require(RS.Config.DecorSizes) :: any\nlocal old = require(RS.Shared.DecorMaterials) :: any\nold.resolve = DM.resolve\n'+"".join(f"Sizes.{k} = {v}\n" for k,v in sizes)
out+="local A = { "+", ".join(f"{k} = {v['id']}" for k,v in ids.items() if k.startswith('Equip'))+" }\n"
out+='''
local out = {}
local function bounds(ref, folder, prefix)
	local lo, hi, n = Vector3.one * 1e9, Vector3.one * -1e9, 0
	for _, p in folder:GetChildren() do
		if p:IsA("BasePart") and string.sub(p.Name, 1, #prefix) == prefix then
			n += 1
			for _, x in { -1, 1 } do for _, y in { -1, 1 } do for _, z in { -1, 1 } do
				local c = ref:PointToObjectSpace((p.CFrame * CFrame.new(p.Size.X * x / 2, p.Size.Y * y / 2, p.Size.Z * z / 2)).Position)
				lo, hi = lo:Min(c), hi:Max(c)
			end end end
		end
	end
	return ("%s n=%d min=(%.3f, %.3f, %.3f) max=(%.3f, %.3f, %.3f)"):format(prefix, n, lo.X, lo.Y, lo.Z, hi.X, hi.Y, hi.Z)
end
local function show(tag, ch, to, off, folder, prefix)
	table.insert(out, tag .. " " .. bounds(to.CFrame * off, folder, prefix))
end
local rigs = {}
for _, rt in { Enum.HumanoidRigType.R15, Enum.HumanoidRigType.R6 } do
	local m = game:GetService("Players"):CreateHumanoidModelFromDescriptionAsync(Instance.new("HumanoidDescription"), rt)
	m.Parent = workspace
	m:PivotTo(CFrame.new(10, 50, 20) * CFrame.Angles(0.3, 1.1, 0.2))
	rigs[rt.Name] = m
end
local r15 = rigs.R15
local footOff = CFrame.new(0, -r15.LeftFoot.Size.Y / 2 - 0.06, -0.4)
GlisseEquipment.equip(r15, "ski")
show("AVANT chargement R15", r15, r15.LeftFoot, footOff, r15.GlisseEquipment, "SkiG")
table.insert(out, "repli marqué " .. tostring(r15.GlisseEquipment:GetAttribute("EquipRepli")))
local arrivals = 0
EquipmentModels.onArrival(function() arrivals += 1 end)
local t0 = os.clock()
require(game:GetService("ServerScriptService").Tracks.DecorLoader).start(A)
repeat task.wait(0.2) until RS.DecorModels:GetAttribute("Loaded") or os.clock() - t0 > 60
task.wait(1)
table.insert(out, ("chargés en %.1f s, arrivées regroupées %d"):format(os.clock() - t0, arrivals))
local names = {}
for _, c in game:GetService("ServerStorage").DecorModels:GetChildren() do table.insert(names, c.Name) end
table.insert(out, table.concat(names, " "))
for name, m in rigs do
	GlisseEquipment.equip(m, "ski")
	local f = m.GlisseEquipment
	if name == "R15" then show("ski R15 / pavé", m, m.LeftFoot, footOff, f, "SkiG") else show("ski R6 / racine", m, m.HumanoidRootPart, CFrame.new(-0.5, -GlisseEquipment.rootOffset(m) + 0.06, -0.4), f, "SkiG") end
	table.insert(out, "repli " .. tostring(f:GetAttribute("EquipRepli")) .. " pièces " .. #f:GetChildren())
	if name == "R15" then for _, p in f:GetChildren() do table.insert(out, ("  %s %s %s refl %.2f ombre %s ancré %s teinte %s couleur %s"):format(p.Name, p.Material.Name, p.MaterialVariant, p.Reflectance, tostring(p.CastShadow), tostring(p.Anchored), tostring(p:GetAttribute("EquipTeinte")), tostring(p.Color))) end end
	GlisseEquipment.equip(m, "snowboard")
	show("planche " .. name .. " / pavé", m, m.HumanoidRootPart, CFrame.new(0, -GlisseEquipment.rootOffset(m) + 0.09, 0), m.GlisseEquipment, "Planche")
	local look = AvatarLook.compute(require(RS.Config.Items), require(RS.Config.Colors), { helmet = "helmet_fox", goggles = "goggles_x", bag = "bag_x", poles = "poles_x" }, {}, "ski", name)
	local folder = Instance.new("Folder", m)
	local at = { Head = m.Head, Torso = m:FindFirstChild("UpperTorso") or m:FindFirstChild("Torso"), LeftHand = m:FindFirstChild("LeftHand") or m:FindFirstChild("Left Arm"), LeftFoot = m:FindFirstChild("LeftFoot") or m:FindFirstChild("Left Leg") }
	for _, s in {
		{ "Casque", "Equip_Casque", "Head", 0, 0.55, 0 }, { "Masque", "Equip_Masque", "Head", 0, 0.05, -0.62 }, { "Sac", "Equip_Sac", "Torso", 0, 0.1, 0.75 },
		{ "BatonG", "Equip_Baton", "LeftHand", 0, -0.5, 0 }, { "Accessoire", "Equip_Cou", "Torso", 0, 0.95, 0 }, { "FixationG", "Equip_Fixation", "LeftFoot", 0, -0.2, 0 }, { "BotteG", "Equip_Botte", "LeftFoot", 0, -0.7, 0 } } do
		local ok = EquipmentModels.build(s[2], s[1], folder, at[s[3]], CFrame.new(s[4], s[5], s[6]), Color3.new(0, 0, 1))
		show(name .. " " .. tostring(ok) .. " dans " .. s[3], m, at[s[3]], CFrame.identity, folder, s[1])
	end
	if name == "R15" then for _, p in folder:GetChildren() do table.insert(out, ("  %s %s %s refl %.2f"):format(p.Name, p.Material.Name, p.MaterialVariant, p.Reflectance)) end end
	-- la soudure tient : la racine bouge, le ski et le casque suivent
	local before = m.Head.CFrame:ToObjectSpace(folder.Casque_Coque.CFrame)
	m:PivotTo(CFrame.new(0, 80, 0))
	local d = (before.Position - m.Head.CFrame:ToObjectSpace(folder.Casque_Coque.CFrame).Position).Magnitude
	table.insert(out, name .. " écart après déplacement " .. ("%.4f"):format(d))
end
return out
'''
open(sys.argv[1],'w').write(out)
