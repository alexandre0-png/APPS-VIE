-- Dans quelles conditions le moteur applique-t-il AnimationConstraint.Transform ? (racine ancrée / libre, instant d'écriture, Animator, R6 témoin)
local Run = game:GetService("RunService")
local P = game:GetService("Players")
local floor = Instance.new("Part")
floor.Size = Vector3.new(400, 2, 400)
floor.Position = Vector3.new(0, 499, 0)
floor.Anchored = true
floor.Parent = workspace
local R = {}
local n = 0
local function test(label, rigType, anchored, hook, opts)
	n += 1
	local m = P:CreateHumanoidModelFromDescriptionAsync(Instance.new("HumanoidDescription"), rigType)
	m:PivotTo(CFrame.new(n * 12 - 100, 504, 0))
	m.HumanoidRootPart.Anchored = anchored
	m.Parent = workspace
	if opts and opts.noKin then
		for _, d in m:GetDescendants() do
			if d:IsA("AnimationConstraint") then
				d.IsKinematic = false
			end
		end
	end
	if opts and opts.owner then
		pcall(function()
			m.HumanoidRootPart:SetNetworkOwner(nil)
		end)
	end
	task.wait(0.6)
	local r6 = rigType == Enum.HumanoidRigType.R6
	local arm = m:FindFirstChild(if r6 then "Right Arm" else "RightUpperArm")
	local j = m:FindFirstChild(if r6 then "Right Shoulder" else "RightShoulder", true)
	local torso = m:FindFirstChild(if r6 then "Torso" else "UpperTorso")
	local before = torso.CFrame:ToObjectSpace(arm.CFrame)
	local writes = 0
	local c = hook(function()
		writes += 1
		j.Transform = CFrame.Angles(math.rad(80), 0, 0)
	end)
	task.wait(0.8)
	local after = torso.CFrame:ToObjectSpace(arm.CFrame)
	local _, ang = (before:Inverse() * after):ToAxisAngle()
	table.insert(
		R,
		("%s : bras tourné de %.0f° (%d écritures, moteur actif %s, y racine %.1f)"):format(
			label,
			math.deg(math.abs(ang)),
			writes,
			tostring(j.Transform.Rotation ~= CFrame.identity),
			m.HumanoidRootPart.Position.Y
		)
	)
	c()
	m:Destroy()
end
local function on(signal)
	return function(f)
		local k = signal:Connect(f)
		return function()
			k:Disconnect()
		end
	end
end
local R15, R6 = Enum.HumanoidRigType.R15, Enum.HumanoidRigType.R6
test("R15 ancré PreSimulation", R15, true, on(Run.PreSimulation))
test("R15 libre PreSimulation", R15, false, on(Run.PreSimulation))
test("R15 libre Stepped", R15, false, on(Run.Stepped))
test("R15 libre Heartbeat", R15, false, on(Run.Heartbeat))
test("R15 libre PreAnimation", R15, false, on(Run.PreAnimation))
test("R15 libre, non cinématique", R15, false, on(Run.PreSimulation), { noKin = true })
test("R6 ancré PreSimulation", R6, true, on(Run.PreSimulation))
test("R6 libre PreSimulation", R6, false, on(Run.PreSimulation))
local okB, e = pcall(function()
	test("R15 libre BindToSimulation", R15, false, function(f)
		local b = Run:BindToSimulation(f, Enum.StepFrequency.Hz60)
		return function()
			pcall(function()
				b:Disconnect()
			end)
		end
	end)
end)
if not okB then
	table.insert(R, "BindToSimulation : " .. tostring(e))
end
return R
