-- Test de l'arbre Rojo réel et des noms d'API Roblox (base de réflexion de Lune) :
-- - chaque require(...:WaitForChild("X")) des scripts de glisse pointe vers un ModuleScript existant ;
-- - les classes d'Instance.new, les Enum.X.Y et une liste de propriétés utilisées existent.
-- Limite : la base de réflexion de Lune ne contient pas les méthodes ni les événements (Spherecast, PreSimulation…),
-- ceux-là restent « à valider dans Studio ».
local roblox = require("@lune/roblox")
local fs = require("@lune/fs")
local process = require("@lune/process")

local passed, failed = 0, 0
local function check(name: string, cond: boolean, detail: any?)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name .. (if detail ~= nil then " -> " .. tostring(detail) else ""))
	end
end

local out = (process.env.TMPDIR or "/tmp") .. "/glisse_arbre_" .. tostring(os.time()) .. ".rbxl"
local res = process.exec("rojo", { "build", "-o", out, "default.project.json" })
check("rojo build", res.ok, res.stderr)
if not res.ok then
	error("rojo indisponible ou projet invalide")
end
local game = roblox.deserializePlace(fs.readFile(out))
fs.removeFile(out)
local db = roblox.getReflectionDatabase()

local RS = game:GetService("ReplicatedStorage")
local mods = RS:FindFirstChild("Modules") and RS.Modules:FindFirstChild("Glisse")
check("ReplicatedStorage.Modules.Glisse présent", mods ~= nil)
local sss = game:GetService("ServerScriptService"):FindFirstChild("Glisse")
local sps = game:GetService("StarterPlayer"):FindFirstChild("StarterPlayerScripts")
sps = sps and sps:FindFirstChild("Glisse")
check("ServerScriptService.Glisse présent", sss ~= nil)
check("StarterPlayerScripts.Glisse présent", sps ~= nil)
check("GlisseServer est un Script", sss and sss:FindFirstChild("GlisseServer") and sss.GlisseServer.ClassName == "Script")
check("GlisseClient est un LocalScript", sps and sps:FindFirstChild("GlisseClient") and sps.GlisseClient.ClassName == "LocalScript")

-- Résolution des require
local scripts = {}
for _, root in { mods, sss, sps } do
	if root then
		for _, d in root:GetDescendants() do
			if d:IsA("LuaSourceContainer") then
				table.insert(scripts, d)
			end
		end
	end
end
check("scripts trouvés", #scripts >= 16, #scripts)
local function isModule(container, name)
	local c = container and container:FindFirstChild(name)
	return c ~= nil and c.ClassName == "ModuleScript"
end
local requireCount = 0
for _, sc in scripts do
	local src = sc.Source
	for var, name in src:gmatch('(%w[%w%.]*):WaitForChild%("([%w_]+)"%)%)') do
		-- seuls les require directs : motif X:WaitForChild("Nom")) en fin d'appel
		local container
		if var == "Mods" or var == "GlisseModules" then
			container = mods
		elseif var == "here" or var == "script.Parent" then
			container = sc.Parent
		elseif var:find("WaitForChild") == nil and var ~= "player" and var ~= "character" then
			container = nil
		end
		if container then
			requireCount += 1
			check(sc.Name .. " : require " .. name .. " résolu", isModule(container, name))
		end
	end
	-- require en chaîne depuis ReplicatedStorage (GlisseRuntime : Shared.Signal ; client : Remotes.Client)
	for folder, name in src:gmatch('WaitForChild%("(%w+)"%):WaitForChild%("([%w_]+)"%)%)') do
		local container = if folder == "Glisse" then mods else RS:FindFirstChild(folder)
		if container then
			requireCount += 1
			check(sc.Name .. " : module " .. folder .. "." .. name .. " résolu", isModule(container, name))
		end
	end
	-- require pointés (serveur) : require(ReplicatedStorage.A.B) et require(script.Parent.X)
	for path in src:gmatch("require%(([%w_%.]+)%)") do
		local parts = string.split(path, ".")
		local cur
		if parts[1] == "ReplicatedStorage" then
			cur = RS
		elseif parts[1] == "script" then
			cur = sc
		end
		if cur then
			for i = 2, #parts do
				if cur then
					cur = if parts[i] == "Parent" then cur.Parent else cur:FindFirstChild(parts[i])
				end
			end
			requireCount += 1
			check(sc.Name .. " : require(" .. path .. ") résolu", cur ~= nil and cur.ClassName == "ModuleScript")
		end
	end
end
check("au moins 20 require vérifiés", requireCount >= 20, requireCount)

-- Classes, enums, propriétés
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
local seenEnum, seenClass = {}, {}
for _, sc in scripts do
	local src = sc.Source
	for cls in src:gmatch('Instance%.new%("(%w+)"%)') do
		if not seenClass[cls] then
			seenClass[cls] = true
			check("classe " .. cls, db:GetClass(cls) ~= nil)
		end
	end
	for en, item in src:gmatch("Enum%.(%w+)%.(%w+)") do
		local key = en .. "." .. item
		if not seenEnum[key] and item ~= "Value" and item ~= "Name" then
			seenEnum[key] = true
			local e = db:GetEnum(en)
			check("Enum." .. key, e ~= nil and e.Items[item] ~= nil)
		end
	end
end
for _, pair in
	{
		{ "Humanoid", "PlatformStand" },
		{ "Humanoid", "HipHeight" },
		{ "Humanoid", "RigType" },
		{ "BasePart", "CollisionGroup" },
		{ "BasePart", "AssemblyLinearVelocity" },
		{ "BasePart", "AssemblyAngularVelocity" },
		{ "BasePart", "AssemblyMass" },
		{ "BasePart", "Massless" },
		{ "BasePart", "CanQuery" },
		{ "BasePart", "CanTouch" },
		{ "VectorForce", "ApplyAtCenterOfMass" },
		{ "VectorForce", "RelativeTo" },
		{ "VectorForce", "Force" },
		{ "Motor6D", "Transform" },
		{ "ParticleEmitter", "EmissionDirection" },
		{ "ParticleEmitter", "Rate" },
		{ "ParticleEmitter", "SpreadAngle" },
		{ "ParticleEmitter", "LightEmission" },
		{ "LocalScript", "Enabled" },
		{ "Camera", "FieldOfView" },
		{ "Camera", "CameraType" },
		{ "SpawnLocation", "Neutral" },
		{ "SpawnLocation", "Duration" },
		{ "ScreenGui", "IgnoreGuiInset" },
		{ "ScreenGui", "ResetOnSpawn" },
		{ "Workspace", "FallenPartsDestroyHeight" },
		{ "Workspace", "Gravity" },
		{ "Part", "Shape" },
		{ "GuiButton", "AutoButtonColor" },
		{ "UICorner", "CornerRadius" },
		{ "WeldConstraint", "Part0" },
		{ "Trail", "Lifetime" },
		{ "Trail", "MinLength" },
		{ "Trail", "FaceCamera" },
		{ "Trail", "WidthScale" },
		{ "Trail", "Attachment0" },
	}
do
	check("propriété " .. pair[1] .. "." .. pair[2], hasProp(pair[1], pair[2]))
end

print(string.format("glisse_arbre : %d réussis, %d échecs", passed, failed))
if failed > 0 then
	error("tests en échec")
end
