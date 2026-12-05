-- Verifie que tous les scripts de src/ se compilent en Luau (syntaxe), y compris ceux qui dependent de Roblox.
-- Ne les execute pas. Lance par tools/run_tests.sh.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")

local checked, failed = 0, 0
local function walk(dir: string)
	for _, name in fs.readDir(dir) do
		local path = dir .. "/" .. name
		if fs.isDir(path) then
			walk(path)
		elseif string.match(name, "%.lua$") or string.match(name, "%.luau$") then
			checked += 1
			local ok, err = pcall(function()
				luau.compile(fs.readFile(path))
			end)
			if not ok then
				failed += 1
				print("ECHEC syntaxe : " .. path .. " : " .. tostring(err))
			end
		end
	end
end

walk("src")
walk("tests")
print(string.format("syntax : %d fichiers, %d echec(s)", checked, failed))
if failed > 0 then
	process.exit(1)
end
