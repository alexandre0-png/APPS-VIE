-- Charge (require) chaque ModuleScript partagé et serveur sur un vrai serveur : erreurs de compilation, d'API ou de dépendance. Aucun init.
-- Puis : squelettes réels R15 / R6 (articulations que l'animation de glisse pilote), sons et images accessibles à l'expérience.
local R = { modules = 0, erreurs = {} }
for _, root in { game.ReplicatedStorage, game.ServerScriptService } do
	for _, m in root:GetDescendants() do
		if m:IsA("ModuleScript") then
			R.modules += 1
			local done, ok, err = false, false, "délai dépassé (10 s)"
			local th = task.spawn(function()
				ok, err = pcall(require, m)
				done = true
			end)
			local t = 0
			while not done and t < 10 do
				t += task.wait()
			end
			if not done then
				task.cancel(th)
			end
			if not ok then
				table.insert(R.erreurs, m:GetFullName() .. " : " .. tostring(err))
			end
		end
	end
end
R.rigs = {}
for _, rig in { Enum.HumanoidRigType.R15, Enum.HumanoidRigType.R6 } do
	local ok, m = pcall(function()
		return game:GetService("Players"):CreateHumanoidModelFromDescriptionAsync(Instance.new("HumanoidDescription"), rig)
	end)
	if not ok then
		table.insert(R.rigs, rig.Name .. " : " .. tostring(m))
		continue
	end
	local j = {}
	for _, d in m:GetDescendants() do
		if d:IsA("JointInstance") or d:IsA("Constraint") or d:IsA("AnimationConstraint") then
			local c0 = d:IsA("JointInstance") and d.C0 or CFrame.new()
			table.insert(j, ("%s:%s(%.2f %.2f %.2f)"):format(d.ClassName, d.Name, c0.X, c0.Y, c0.Z))
		end
	end
	table.sort(j)
	table.insert(R.rigs, rig.Name .. " hip " .. m.Humanoid.HipHeight .. " : " .. table.concat(j, " "))
	m:Destroy()
end
return R
