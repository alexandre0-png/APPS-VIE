-- Emotes : arbre Rojo réel. Les require des scripts d'emotes résolvent des ModuleScript existants, les classes, enums et
-- propriétés utilisés existent dans la base de réflexion de Lune, les scripts sont du bon type (Script / LocalScript /
-- ModuleScript) et la remote est déclarée. Limite : méthodes et événements (PreSimulation, GetAttributeChangedSignal…)
-- ne sont pas dans la base de réflexion : « à valider dans Studio ».
local roblox = require("@lune/roblox")
local fs = require("@lune/fs")
local process = require("@lune/process")
local H = require("./lib/harness")

local out = (process.env.TMPDIR or "/tmp") .. "/emotes_arbre_" .. tostring(os.time()) .. ".rbxl"
local res = process.exec("rojo", { "build", "-o", out, "default.project.json" })
H.ok(res.ok, "rojo build : " .. tostring(res.stderr))
local game = roblox.deserializePlace(fs.readFile(out))
fs.removeFile(out)
local db = roblox.getReflectionDatabase()
local RS = game:GetService("ReplicatedStorage")
local SSS = game:GetService("ServerScriptService")
local SPS = game:GetService("StarterPlayer"):FindFirstChild("StarterPlayerScripts")

local scripts = {}
local function collect(root)
	if root then
		for _, d in root:GetDescendants() do
			if d:IsA("LuaSourceContainer") then
				table.insert(scripts, d)
			end
		end
		if root:IsA("LuaSourceContainer") then
			table.insert(scripts, root)
		end
	end
end
collect(SSS:FindFirstChild("Emotes"))
collect(SPS and SPS:FindFirstChild("Emotes"))
collect(SPS and SPS:FindFirstChild("UIController") and SPS.UIController:FindFirstChild("EmoteView"))
collect(RS.Shared:FindFirstChild("EmoteRules"))
collect(RS.Shared:FindFirstChild("EmoteAnim"))
collect(RS.Shared:FindFirstChild("EmoteState"))
collect(RS.Shared.UI:FindFirstChild("EmoteModel"))
collect(RS.Config:FindFirstChild("Emotes"))

H.test("scripts d'emotes présents et du bon type", function()
	H.ok(#scripts >= 10, "scripts trouvés : " .. #scripts)
	H.eq(SSS.Emotes.ClassName, "ModuleScript")
	H.eq(SSS.Emotes.EmoteCore.ClassName, "ModuleScript")
	H.eq(SPS.Emotes.EmoteBootstrap.ClassName, "LocalScript")
	H.eq(SPS.Emotes.EmoteController.ClassName, "ModuleScript")
	H.eq(SPS.Emotes.EmoteRig.ClassName, "ModuleScript")
	H.eq(SPS.UIController.EmoteView.ClassName, "ModuleScript")
end)

local function resolve(sc, expr)
	-- expr : suite de .Nom, :WaitForChild("Nom"), .Parent à partir de ReplicatedStorage | script
	local cur
	local rest
	if expr:sub(1, 17) == "ReplicatedStorage" then
		cur, rest = RS, expr:sub(18)
	elseif expr:sub(1, 6) == "script" then
		cur, rest = sc, expr:sub(7)
	else
		return nil
	end
	while rest ~= "" and cur do
		local name = rest:match("^%.([%w_]+)")
		local wait = rest:match('^:WaitForChild%("([%w_]+)"%)')
		if name then
			cur = if name == "Parent" then cur.Parent else cur:FindFirstChild(name)
			rest = rest:sub(#name + 2)
		elseif wait then
			cur = cur:FindFirstChild(wait)
			rest = rest:sub(#wait + 18)
		else
			return nil
		end
	end
	return cur
end

H.test("require résolus vers des ModuleScript de l'arbre", function()
	local n = 0
	for _, sc in scripts do
		for line in sc.Source:gmatch("[^\n]+") do
			local expr = line:match("require%((.*)%)")
			if expr and (string.find(expr, "ReplicatedStorage", 1, true) or string.sub(expr, 1, 6) == "script") then
				local target = resolve(sc, expr)
				n += 1
				H.ok(target ~= nil and target.ClassName == "ModuleScript", sc.Name .. " : require(" .. expr .. ") non résolu")
			end
		end
	end
	H.ok(n >= 15, "require vérifiés : " .. n)
end)

H.test("classes, enums et propriétés utilisés existent", function()
	local function hasProp(className, prop)
		local c = db:GetClass(className)
		while c do
			if c.Properties[prop] then
				return true
			end
			c = c.Superclass and db:GetClass(c.Superclass)
		end
		return false
	end
	local seen = {}
	for _, sc in scripts do
		for cls in sc.Source:gmatch('Instance%.new%("(%w+)"%)') do
			H.ok(db:GetClass(cls) ~= nil, "classe " .. cls)
		end
		for en, item in sc.Source:gmatch("Enum%.(%w+)%.(%w+)") do
			local key = en .. "." .. item
			if not seen[key] and item ~= "Value" and item ~= "Name" then
				seen[key] = true
				local e = db:GetEnum(en)
				H.ok(e ~= nil and e.Items[item] ~= nil, "Enum." .. key)
			end
		end
	end
	for _, pair in
		{
			{ "Part", "Shape" },
			{ "Part", "CanQuery" },
			{ "Part", "CanTouch" },
			{ "Part", "CanCollide" },
			{ "Part", "Massless" },
			{ "Part", "CastShadow" },
			{ "Part", "Material" },
			{ "Part", "Color" },
			{ "Weld", "C0" },
			{ "Weld", "C1" },
			{ "Weld", "Part0" },
			{ "Weld", "Part1" },
			{ "Motor6D", "Transform" },
			{ "Motor6D", "C0" },
			{ "Humanoid", "RigType" },
			{ "Humanoid", "SeatPart" },
			{ "Humanoid", "Health" },
			{ "Humanoid", "MoveDirection" },
			{ "Humanoid", "Jump" },
			{ "BasePart", "AssemblyLinearVelocity" },
			{ "ScreenGui", "ScreenInsets" },
		}
	do
		H.ok(hasProp(pair[1], pair[2]), pair[1] .. "." .. pair[2])
	end
	H.ok(seen["HumanoidStateType.Flying"] and seen["HumanoidRigType.R6"] and seen["PartType.Cylinder"], "enums attendus vus")
end)

H.test("remote PlayEmote déclarée dans l'arbre de définitions", function()
	local src = RS.Remotes.Definitions.Source
	H.ok(src:find('PlayEmote = "PlayEmote"', 1, true) ~= nil)
	H.ok(src:find("[Names.PlayEmote]", 1, true) ~= nil)
end)

H.finish("emotes_arbre")
