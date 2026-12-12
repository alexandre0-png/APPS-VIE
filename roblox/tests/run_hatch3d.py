#!/usr/bin/env python3
"""Exécute roblox/tests/hatch3d.luau (éclosion 3D + animations des pets) SANS Lune, avec lupa (même conversion que tools/run_tests.py :
`x += y` -> `x = x + (y)` ; `@lune/fs`, `@lune/luau`, `@lune/process` simulés). Avec Lune : `cd roblox && lune run tests/hatch3d.luau`.
Usage : python3 roblox/tests/run_hatch3d.py   (depuis n'importe où). Limites : Lua 5.x, pas Luau. Ne remplace pas un playtest Studio."""
import os, re, sys
try:
    from lupa import LuaRuntime
except ImportError:
    print("lupa manquant : pip install --only-binary :all: lupa")
    sys.exit(2)

GAME = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
COMPOUND = re.compile(r"^(\s*)([A-Za-z_][\w.\[\]\"']*)\s*([+\-*/%^])=\s*(.+?)\s*$")

def luau_to_lua(src):
    out = []
    for line in src.split("\n"):
        m = COMPOUND.match(line)
        if m and not line.lstrip().startswith("--"):
            indent, lhs, op, rhs = m.groups()
            comment = ""
            cut = rhs.find(" --")
            if cut >= 0:
                rhs, comment = rhs[:cut].rstrip(), rhs[cut:]
            line = f"{indent}{lhs} = {lhs} {op} ({rhs}){comment}"
        out.append(line)
    return "\n".join(out)

def read_file(path):
    with open(os.path.join(GAME, path), encoding="utf-8") as f:  # chemins relatifs au dossier du jeu (roblox/)
        return f.read()

lua = LuaRuntime(unpack_returned_tuples=True)
lua.globals().py_read = read_file
lua.globals().py_convert = luau_to_lua
runner = lua.execute(r'''
local function shim_load(src, opts)
	local env = setmetatable((opts and opts.environment) or {}, { __index = _G })
	local fn, err = load(py_convert(src), (opts and opts.debugName) or "chunk", "t", env)
	if not fn then error(err) end
	return fn
end
local code = 0
local shims = {
	["@lune/fs"] = { readFile = function(p) return py_read(p) end },
	["@lune/luau"] = { load = shim_load },
	["@lune/process"] = { exit = function(c) code = c; error("__EXIT__") end },
}
function require(name) return shims[name] or error("require inconnu : " .. tostring(name)) end
return function()
	local ok, err = pcall(function() shim_load(py_read("tests/hatch3d.luau"), { debugName = "hatch3d" })() end)
	if not ok and not string.find(tostring(err), "__EXIT__", 1, true) then print("ERREUR : " .. tostring(err)); return 1 end
	return code
end
''')
rc = runner()
print("code de sortie :", rc)
sys.exit(1 if rc else 0)
