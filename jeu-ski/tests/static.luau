-- Contrôles statiques sur src/ :
--  1. chaque require(...) se résout dans l'arbre Rojo réel (cf. Pieges n°1 : script serveur mort au démarrage) ;
--  2. aucune valeur économique en dur hors src/ReplicatedStorage/Config (montant littéral de pièces/jetons/XP/robux) ;
--  3. aucune API dépréciée (wait/spawn/delay globaux) ;
--  4. le client ne référence jamais Economy/PlayerData serveur.
local fs = require("@lune/fs")
local H = require("./lib/harness")

local ROOT = if fs.isDir("src") then "src" else "jeu-ski/src"

-- Correspondance dossier -> chemin d'instance (doit refléter default.project.json).
local MOUNTS = {
	{ dir = "ReplicatedStorage", inst = { "ReplicatedStorage" } },
	{ dir = "ServerScriptService", inst = { "ServerScriptService" } },
	{ dir = "StarterPlayer/StarterPlayerScripts", inst = { "StarterPlayer", "StarterPlayerScripts" } },
}

local instances = {} -- [chemin "A.B.C"] = true
local files = {} -- { path, inst = {..}, source }

local function join(parts)
	return table.concat(parts, ".")
end

local function register(parts)
	for i = 1, #parts do
		instances[join(table.move(parts, 1, i, 1, {}))] = true
	end
end

local function walk(dir, inst)
	register(inst)
	for _, name in fs.readDir(dir) do
		local path = dir .. "/" .. name
		if fs.isDir(path) then
			local child = table.clone(inst)
			table.insert(child, name)
			walk(path, child)
		elseif string.match(name, "%.luau?$") then
			local base = string.gsub(string.gsub(name, "%.luau?$", ""), "%.server$", "")
			base = string.gsub(base, "%.client$", "")
			local fileInst = table.clone(inst)
			if base ~= "init" then
				table.insert(fileInst, base)
			end
			register(fileInst)
			local source = fs.readFile(path)
			-- X:WaitForChild("Y") / X:FindFirstChild("Y") ramenés à X.Y pour la résolution des require
			local normalized = string.gsub(source, ':WaitForChild%("([%w_]+)"[^)]*%)', ".%1")
			normalized = string.gsub(normalized, ':FindFirstChild%("([%w_]+)"%)', ".%1")
			table.insert(files, { path = path, inst = fileInst, source = source, normalized = normalized })
		end
	end
end

for _, m in MOUNTS do
	walk(ROOT .. "/" .. m.dir, m.inst)
end

-- Résout une expression d'instance (ex. "script.Parent.X", "Config.Economy") avec les alias locaux du fichier.
local function resolve(expr, file, aliases)
	local parts = string.split(expr, ".")
	local head = table.remove(parts, 1)
	local cur
	if head == "script" then
		cur = table.clone(file.inst)
	elseif aliases[head] then
		cur = table.clone(aliases[head])
	else
		return nil
	end
	for _, p in parts do
		if p == "Parent" then
			table.remove(cur)
		else
			table.insert(cur, p)
		end
	end
	return cur
end

local function aliasesOf(file)
	local aliases = {}
	for var, service in string.gmatch(file.source, 'local%s+([%w_]+)%s*=%s*game:GetService%("([%w_]+)"%)') do
		aliases[var] = { service }
	end
	-- alias d'instance (« local Config = ReplicatedStorage.Config »), dans l'ordre du fichier
	for var, expr in string.gmatch(file.normalized, "local%s+([%w_]+)%s*=%s*([%w_]+[%.%w_]*)[^\n]*\n") do
		if not aliases[var] then
			local r = resolve(expr, file, aliases)
			if r then
				aliases[var] = r
			end
		end
	end
	return aliases
end

H.test(string.format("%d fichiers sources trouvés", #files), function()
	H.ok(#files >= 20, "arbre incomplet : " .. #files)
end)

H.test("chaque require se résout dans l'arbre Rojo", function()
	local unresolved, count = {}, 0
	for _, file in files do
		local aliases = aliasesOf(file)
		for expr in string.gmatch(file.normalized, "require%(([%w_%.]+)%)") do
			count += 1
			local r = resolve(expr, file, aliases)
			if not r or not instances[join(r)] then
				table.insert(unresolved, file.path .. " : require(" .. expr .. ")")
			end
		end
		-- require dynamique de Main : safeRequire("Nom") -> ServerScriptService.Nom
		for name in string.gmatch(file.source, 'safeRequire%("([%w_]+)"%)') do
			count += 1
			if not instances["ServerScriptService." .. name] then
				table.insert(unresolved, file.path .. " : safeRequire(" .. name .. ")")
			end
		end
	end
	H.ok(count > 20, "trop peu de require analysés : " .. count)
	H.ok(#unresolved == 0, "non résolus :\n" .. table.concat(unresolved, "\n"))
end)

H.test("aucune valeur économique en dur hors src/ReplicatedStorage/Config", function()
	local offenders = {}
	local patterns = {
		"coins%s*=%s*%d+",
		"tokens%s*=%s*%d+",
		"xp%s*=%s*%d+",
		"robux%s*=%s*%d+",
		"[Pp]rice%s*=%s*%d+",
	}
	for _, file in files do
		if not string.find(file.path, "/Config/") then
			for _, line in string.split(file.source, "\n") do
				local code = string.gsub(line, "%-%-.*$", "")
				for _, pat in patterns do
					if string.find(code, pat) and not string.find(code, "=%s*0[^%d]") and not string.find(code, "=%s*0$") then
						table.insert(offenders, file.path .. " : " .. line)
					end
				end
			end
		end
	end
	H.ok(#offenders == 0, "valeurs en dur :\n" .. table.concat(offenders, "\n"))
end)

H.test("aucune API dépréciée (wait, spawn, delay globaux)", function()
	local offenders = {}
	for _, file in files do
		for _, line in string.split(file.source, "\n") do
			local code = string.gsub(line, "%-%-.*$", "")
			for _, fn in { "wait", "spawn", "delay" } do
				if string.find(code, "[^%w_%.:]" .. fn .. "%(") or string.find(code, "^" .. fn .. "%(") then
					table.insert(offenders, file.path .. " : " .. line)
				end
			end
		end
	end
	H.ok(#offenders == 0, table.concat(offenders, "\n"))
end)

H.test("le client ne référence pas les services serveur", function()
	for _, file in files do
		if file.inst[1] ~= "ServerScriptService" then
			local code = string.gsub(file.source, "%-%-[^\n]*", "")
			H.ok(not string.find(code, "ServerScriptService"), file.path)
			H.ok(not string.find(code, "DataStoreService"), file.path)
		end
	end
end)

H.test("champs de Config/Limits référencés existent (ex. Limits.Movement.GlideAttribute)", function()
	local Limits = require("../src/ReplicatedStorage/Config/Limits")
	local missing = {}
	for _, file in files do
		local code = string.gsub(file.source, "%-%-[^\n]*", "")
		for path in string.gmatch(code, "%f[%w_]Limits%.([%w_%.]+)") do
			local node = Limits
			for part in string.gmatch(path, "[%w_]+") do
				if type(node) == "table" then
					node = node[part]
				else
					node = nil
				end
			end
			if node == nil then
				table.insert(missing, file.path .. " : Limits." .. path)
			end
		end
	end
	H.ok(#missing == 0, "champs absents :\n" .. table.concat(missing, "\n"))
end)

H.finish("static")
