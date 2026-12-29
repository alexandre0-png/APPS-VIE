-- Squelette R15 réel : parent, pièces reliées et repères de chaque articulation, comparés à Shared/AnimRig ; effet d'un Transform écrit.
local AnimRig = require(game.ReplicatedStorage.Shared.AnimRig)
local R = { joints = {} }
local m = game:GetService("Players"):CreateHumanoidModelFromDescriptionAsync(Instance.new("HumanoidDescription"), Enum.HumanoidRigType.R15)
m.HumanoidRootPart.Anchored = true
m.Parent = workspace
m:PivotTo(CFrame.new(0, 500, 0))
for _, d in m:GetDescendants() do
	if d:IsA("AnimationConstraint") then
		local a, b = d.Attachment0, d.Attachment1
		local rx, ry, rz = a.CFrame:ToOrientation()
		table.insert(
			R.joints,
			("%s dans %s : %s.%s (%s) rot %.2f %.2f %.2f -> %s.%s (%s) kin %s"):format(
				d.Name,
				d.Parent.Name,
				a.Parent.Name,
				a.Name,
				tostring(a.Position),
				rx,
				ry,
				rz,
				b.Parent.Name,
				b.Name,
				tostring(b.Position),
				tostring(d.IsKinematic)
			)
		)
	end
end
table.sort(R.joints)
local arm = m.RightUpperArm
local j = arm:FindFirstChild("RightShoulder") or m:FindFirstChild("RightShoulder", true)
local before = m.UpperTorso.CFrame:ToObjectSpace(arm.CFrame)
local c
c = game:GetService("RunService").PreSimulation:Connect(function()
	j.Transform = CFrame.Angles(math.rad(90), 0, 0)
end)
task.wait(1)
local after = m.UpperTorso.CFrame:ToObjectSpace(arm.CFrame)
local want = j.Attachment0.CFrame * CFrame.Angles(math.rad(90), 0, 0) * j.Attachment1.CFrame:Inverse()
c:Disconnect()
R.avant, R.apres, R.attendu = tostring(before), tostring(after), tostring(want)
R.armes = {}
for _, d in m.LeftFoot:GetChildren() do
	table.insert(R.armes, d.ClassName .. ":" .. d.Name)
end
return R
