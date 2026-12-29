-- Lecture des alias C0 / C1 / Part0 / Part1 d'une articulation R15 actuelle et refus de l'écriture.
local m = game:GetService("Players"):CreateHumanoidModelFromDescriptionAsync(Instance.new("HumanoidDescription"), Enum.HumanoidRigType.R15)
local j = m.LowerTorso.Root
local out = {}
for _, p in { "C0", "C1", "Part0", "Part1", "Transform", "Enabled" } do
	local ok, v = pcall(function()
		return (j :: any)[p]
	end)
	table.insert(out, p .. " " .. tostring(ok) .. " " .. tostring(v))
end
table.insert(out, "écriture C0 " .. tostring(pcall(function()
	(j :: any).C0 = CFrame.new()
end)))
table.insert(out, "UseFixedSimulation " .. tostring(select(
	2,
	pcall(function()
		return (workspace :: any).UseFixedSimulation
	end)
)))
return out
