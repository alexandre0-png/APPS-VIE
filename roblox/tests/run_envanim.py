#!/usr/bin/env python3
"""Exécute roblox/tests/envanim.luau (lot 25 : environnement vivant, eau, vent, particules) SANS Lune, avec lupa (même logique que roblox/tools/run_tests.py : conversion des `+=`, simulation de
`@lune/fs`, `@lune/luau`, `@lune/process`). Le fichier de test attend `env = { check, suite, luau, fs, newRuntime }` : fourni ici.
Branché aussi dans run.luau (bloc « lot 25 ENV »).
Usage : python3 roblox/tests/run_envanim.py [chemin/vers/racine]
        python3 roblox/tests/run_envanim.py --mutants   (copie le dépôt, casse volontairement le code : remise en place, plafonds, drapeau ;
                                                        chaque mutant DOIT faire échouer les tests, sinon les tests ne protègent rien)
Limites : Lua 5.x, pas Luau (voir run_tests.py). Ne remplace pas un playtest Studio."""
import os, re, shutil, signal, subprocess, sys, tempfile
try:
    from lupa import LuaRuntime
except ImportError:
    print("lupa manquant : pip install --only-binary :all: lupa")
    sys.exit(2)

MUTANTS = [  # (fichier, texte d'origine, remplacement, ce que le mutant casse)
    ("roblox/src/ReplicatedStorage/EnvAnim.lua", "\t\t\t\thost.restore(obj, a.rest)\n", "", "remise en place hors rayon / à l'arrêt"),
    ("roblox/src/ReplicatedStorage/EnvAnim.lua", "for i = 1, math.min(max, #list) do", "for i = 1, #list do", "plafond des objets animés"),
    ("roblox/src/ReplicatedStorage/EnvAnim.lua", "if #rings < caps.maxRings then", "if true then", "plafond des anneaux"),
    ("roblox/src/ReplicatedStorage/EnvAnim.lua", ["for i = 1, math.min(#want, caps.maxEmitters) do", "if not w.em and #emitters < caps.maxEmitters then"], ["for i = 1, #want do", "if not w.em then"], "plafond des émetteurs (les deux garde-fous)"),
    ("roblox/src/StarterPlayerScripts/EnvAnim.client.lua", "if not cfg.enabled then\n\treturn\nend", "if false then\n\treturn\nend", "drapeau enabled = false"),
    ("roblox/src/StarterPlayerScripts/EnvAnim.client.lua", "\t\tdirector.pause()\n\t\treturn", "\t\treturn", "attribut EnvAnimOff (pause sans remise en place)"),
]
if len(sys.argv) > 1 and sys.argv[1] == "--mutants":
    here = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
    bad = 0
    for path, old, new, what in MUTANTS:
        tmp = tempfile.mkdtemp(prefix="envanim_mut_")
        for sub in ("roblox/src", "roblox/tests", "roblox/tools"):
            shutil.copytree(os.path.join(here, sub), os.path.join(tmp, sub))
        f = os.path.join(tmp, path)
        txt = open(f, encoding="utf-8").read()
        olds, news = (old, new) if isinstance(old, list) else ([old], [new])
        if any(txt.count(o) != 1 for o in olds):
            print(f"MUTANT INAPPLICABLE ({what}) : texte d'origine absent ou multiple")
            bad += 1
            shutil.rmtree(tmp)
            continue
        for o, n in zip(olds, news):
            txt = txt.replace(o, n)
        open(f, "w", encoding="utf-8").write(txt)
        r = subprocess.run([sys.executable, os.path.abspath(__file__), tmp], capture_output=True, text=True)
        shutil.rmtree(tmp)
        fails = [l for l in r.stdout.split("\n") if "ECHEC" in l or "ERREUR" in l]
        if r.returncode == 0:
            print(f"MUTANT SURVIVANT ({what}) : les tests passent alors que le code est cassé")
            bad += 1
        else:
            print(f"mutant tué ({what}) : {len(fails)} échec(s), ex. {fails[0].strip()[:150] if fails else r.stdout[-200:]}")
    print("mutants :", len(MUTANTS) - bad, "tués sur", len(MUTANTS))
    sys.exit(1 if bad else 0)
ROOT = os.path.abspath(sys.argv[1]) if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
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

lua = LuaRuntime(unpack_returned_tuples=True)

def read_file(path):
    with open(os.path.join(ROOT, path), encoding="utf-8") as f:
        return f.read()

lua.globals().py_read = read_file
lua.globals().py_listdir = lambda path: lua.table_from(sorted(os.listdir(os.path.join(ROOT, path)))) if os.path.isdir(os.path.join(ROOT, path)) else lua.table()
lua.globals().py_convert = luau_to_lua

prelude = r'''
local exit_code = 0
table.clone = table.clone or function(t) local c = {} for k, v in pairs(t) do c[k] = v end return c end
local function shim_load(src, opts)
	local env = setmetatable((opts and opts.environment) or {}, { __index = _G })
	local fn, err = load(py_convert(src), (opts and opts.debugName) or "chunk", "t", env)
	if not fn then error(err) end
	return fn
end
local shims = {
	["@lune/fs"] = { readFile = function(p) return py_read(p) end, readDir = function(p) return py_listdir(p) end },
	["@lune/luau"] = { load = shim_load },
	["@lune/process"] = { exit = function(c) exit_code = c; error("__EXIT__") end },
}
function require(name) return shims[name] or error("require inconnu : " .. tostring(name)) end
return function()
	local fs, luau = require("@lune/fs"), require("@lune/luau")
	local passed, failed = 0, 0
	local function suite(name) print("  > " .. name) end
	local function check(name, cond)
		if cond then passed = passed + 1 else failed = failed + 1; print("  ECHEC : " .. name) end
	end
	local FakeRuntime = luau.load(fs.readFile("roblox/tests/FakeRuntime.lua"), { debugName = "FakeRuntime" })()
	local function newRuntime(opts)
		opts.hook = opts.hook or function(co)
			if debug and debug.sethook then debug.sethook(co, function() error("boucle sans wait (garde d'instructions)") end, "", 4000000) end
		end
		local RT = FakeRuntime.runtime(opts)
		if not RT.selfCheck() then check("Runtime factice : environnement appliqué", false) return nil end
		return RT
	end
	local envanim = luau.load(fs.readFile("roblox/tests/envanim.luau"), { debugName = "envanim" })()
	envanim({ check = check, suite = suite, luau = luau, fs = fs, newRuntime = newRuntime })
	print(string.format("%d assertions réussies, %d échecs", passed, failed))
	return failed
end
'''
def _timeout(signum, frame):
    print("TIMEOUT global (240 s)")
    sys.stdout.flush()
    os._exit(3)
signal.signal(signal.SIGALRM, _timeout)
signal.alarm(240)
runner = lua.execute(prelude)
try:
    failed = runner()
except Exception as e:
    print("ERREUR D'EXÉCUTION dans les tests :", str(e).split("\n")[0][:400])
    sys.exit(1)
print("code de sortie :", 1 if failed else 0)
sys.exit(1 if failed else 0)
