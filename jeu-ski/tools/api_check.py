#!/usr/bin/env python3
"""Analyse statique des accès à l'API Roblox dans src/, validés contre le dump officiel (tools/api/roblox-api.json).

Extrait : Enum.X.Y, Instance.new("C"), game:GetService("S"), IsA / FindFirstChildOfClass / … ("C"), tous les appels
`:Méthode(`, et, pour les variables dont la classe est connue (Instance.new, GetService, annotation `: Classe`,
`:: Classe`, FindFirstChildOfClass…), chaque `.Membre` et `:Méthode`.

Niveaux :
  ERREUR  : membre / classe / enum inexistant, classe non créable, API inaccessible aux scripts de jeu (sécurité),
            API réservée au serveur appelée dans un script client (et inversement), écriture d'une propriété en lecture seule.
  ALERTE  : membre déprécié, membre inconnu sur une variable annotée (peut être un enfant), contexte douteux en module partagé.
Sortie non nulle s'il reste une ERREUR hors liste d'exceptions (tools/api/allow.txt : `fichier:règle:nom`, justifié).

Limites (voir docs/EXECUTION-REELLE.md) : pas d'inférence de types entre modules (`require(...) :: any`), les accès sur
des variables non typées ne sont contrôlés que par le nom de méthode ; le dump n'indique pas serveur/client : la liste
CONTEXT ci-dessous est manuelle (documentation Roblox)."""
import json, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
DB = json.load(open(os.path.join(HERE, "api", "roblox-api.json")))
CL, EN, DT, LIBS = DB["classes"], DB["enums"], DB["datatypes"], DB["libs"]

# --- Index -----------------------------------------------------------------------------------------------------------
def chain(c):
    out = []
    while c in CL:
        out.append(c)
        c = CL[c]["s"]
    return out

def member(cls, name):
    for c in chain(cls):
        m = CL[c]["m"].get(name)
        if m is not None:
            return m, c
    return None, None

SUBS = {}
for c in CL:
    for a in chain(c)[1:]:
        SUBS.setdefault(a, []).append(c)

def member_any_sub(cls, name):
    """Membre défini dans une sous-classe (variable annotée BasePart mais objet Part, etc.)."""
    for s in SUBS.get(cls, []):
        if name in CL[s]["m"]:
            return CL[s]["m"][name], s
    return None, None

ALL_METHODS = {}  # nom -> [(classe, membre)]
for c, d in CL.items():
    for n, m in d["m"].items():
        if m["k"] == "F":
            ALL_METHODS.setdefault(n, []).append((c, m))
DT_METHODS = set()
for d in DT.values():
    DT_METHODS.update(d["f"])
LUA_METHODS = set("format sub gsub gmatch match find lower upper rep reverse byte len split".split())
SIGNAL_METHODS = {"Connect", "Once", "Wait", "ConnectParallel", "connect", "wait", "Disconnect", "disconnect"}

SCRIPT_SEC = {"None", "PluginSecurity_NO"}  # sécurités utilisables par un script de jeu
def usable(sec, write=False):
    if isinstance(sec, list):
        sec = sec[1 if write else 0]
    return sec == "None"

# API liées à un côté (documentation Roblox ; le dump n'a pas cette information).
SERVER_ONLY_SERVICES = {"DataStoreService", "MemoryStoreService", "MessagingService", "ServerStorage", "ServerScriptService", "InsertService"}
CLIENT_ONLY_SERVICES = {"UserInputService", "ContextActionService", "GuiService", "VRService", "HapticService"}
SERVER_ONLY_MEMBERS = {
    "FireClient", "FireAllClients", "OnServerEvent", "OnServerInvoke", "InvokeClient", "LoadCharacter", "LoadCharacterAsync",
    "SetNetworkOwner", "GetNetworkOwner", "SetNetworkOwnershipAuto", "ProcessReceipt", "Kick", "LoadAsset", "LoadAssetVersion",
    "GetDataStore", "GetOrderedDataStore", "GetGlobalDataStore", "PublishAsync", "SubscribeAsync", "BindToClose",
    "RequestStreamAroundAsync_NO", "AddPersistentPlayer", "RemovePersistentPlayer", "CreateHumanoidModelFromDescription",
    "GetHumanoidDescriptionFromUserId_NO", "UserOwnsGamePassAsync_NO", "PlayerOwnsAsset_NO", "FireAllClientsUnreliable",
}
CLIENT_ONLY_MEMBERS = {
    "FireServer", "OnClientEvent", "OnClientInvoke", "InvokeServer", "LocalPlayer", "RenderStepped", "BindToRenderStep",
    "UnbindFromRenderStep", "SetCore", "GetCore", "SetCoreGuiEnabled", "GetCoreGuiEnabled", "PlayLocalSound", "GetMouse",
    "CurrentCamera_NO", "PreRender", "RequestStreamAroundAsync_NO", "PlayerGui_NO", "RemoveDefaultLoadingScreen",
}

# --- Lecture du source -------------------------------------------------------------------------------------------------
def blank_comments_and_strings(src):
    """Retourne (code, chaînes) : commentaires effacés ; contenu des chaînes remplacé par des espaces (longueur conservée)
    sauf les chaînes courtes d'un seul mot (noms de classes / services), gardées."""
    out = []
    i, n = 0, len(src)
    while i < n:
        c = src[i]
        if src.startswith("--", i):
            m = re.match(r"--\[(=*)\[", src[i:])
            if m:
                end = src.find("]" + m.group(1) + "]", i)
                end = n if end < 0 else end + 2 + len(m.group(1))
            else:
                end = src.find("\n", i)
                end = n if end < 0 else end
            out.append(re.sub(r"[^\n]", " ", src[i:end]))
            i = end
        elif c in "\"'`":
            j = i + 1
            while j < n and src[j] != c and src[j] != "\n":
                j += 2 if src[j] == "\\" else 1
            body = src[i + 1 : j]
            keep = body if re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", body) else re.sub(r"[^\n]", " ", body)
            out.append(c + keep + (c if j < n else ""))
            i = j + 1
        elif src.startswith("[[", i) or re.match(r"\[=+\[", src[i:]):
            m = re.match(r"\[(=*)\[", src[i:])
            end = src.find("]" + m.group(1) + "]", i)
            end = n if end < 0 else end + 2 + len(m.group(1))
            out.append(re.sub(r"[^\n]", " ", src[i:end]))
            i = end
        else:
            out.append(c)
            i += 1
    return "".join(out)

def context_of(rel):
    if rel.startswith("src/ServerScriptService"):
        return "server"
    if rel.startswith("src/StarterPlayer") or rel.startswith("src/ReplicatedFirst"):
        return "client"
    return "shared"

CLASS_ARG = re.compile(r"[:.](IsA|FindFirstChildOfClass|FindFirstChildWhichIsA|FindFirstAncestorOfClass|FindFirstAncestorWhichIsA|GetService|FindService)\(\s*\"(\w+)\"")
NEW = re.compile(r"\bInstance\.new\(\s*\"(\w+)\"")
ENUM = re.compile(r"\bEnum\.(\w+)(?:\.(\w+))?")
METHOD = re.compile(r"([\w\)\]\"])\s*:\s*([A-Za-z_]\w*)\s*[\(\{\"]")
LOCAL_DEFS = [
    (re.compile(r"\b(?:local\s+)?([A-Za-z_]\w*)\s*(?::\s*\w+\??\s*)?=\s*Instance\.new\(\s*\"(\w+)\""), "new"),
    (re.compile(r"\b(?:local\s+)?([A-Za-z_]\w*)\s*(?::\s*\w+\??\s*)?=\s*game:GetService\(\s*\"(\w+)\"\)\s*(?:\n|$|;)", re.M), "service"),
    (re.compile(r"\blocal\s+([A-Za-z_]\w*)\s*:\s*([A-Z]\w*)\b(?!\.)"), "annot"),
    (re.compile(r"[\(,]\s*([A-Za-z_]\w*)\s*:\s*([A-Z]\w*)\s*(?=[,\)])"), "annot"),
    (re.compile(r"\b(?:local\s+)?([A-Za-z_]\w*)\s*=\s*[\w\.\(\)]+:(?:FindFirstChildOfClass|FindFirstChildWhichIsA|FindFirstAncestorOfClass)\(\s*\"(\w+)\"\)\s*(?:\n|$)", re.M), "annot"),
    (re.compile(r"\b(?:local\s+)?([A-Za-z_]\w*)\s*=\s*[^\n=]*::\s*([A-Z]\w*)\s*(?:\n|$)", re.M), "annot"),
]
ACCESS = re.compile(r"(?<![\w\.\:\)\]])([A-Za-z_]\w*)\s*([\.:])\s*([A-Za-z_]\w*)(\s*=(?!=))?")

def src_defined_methods():
    names = set()
    for dirpath, _, files in os.walk(os.path.join(ROOT, "src")):
        for f in files:
            if f.endswith(".luau"):
                s = open(os.path.join(dirpath, f), encoding="utf-8").read()
                names.update(re.findall(r"function\s+[\w\.]+:(\w+)\s*\(", s))
                names.update(re.findall(r"function\s+[\w\.]+\.(\w+)\s*\(\s*_?self\b", s))
                names.update(re.findall(r"\b(\w+)\s*=\s*function\s*\(\s*self\b", s))
    return names

def split_args(code, start):
    """Arguments de l'appel dont la parenthèse ouvrante est à `start` : (liste, position de fin) ou (None, None)."""
    depth, i, n, args, cur = 0, start, len(code), [], start + 1
    while i < n:
        c = code[i]
        if c in "([{":
            depth += 1
        elif c in ")]}":
            depth -= 1
            if depth == 0:
                last = code[cur:i].strip()
                if last or args:
                    args.append(last)
                return args, i
        elif c == "," and depth == 1:
            args.append(code[cur:i].strip())
            cur = i + 1
        elif c in "\"'`":
            j = code.find(c, i + 1)
            i = j if j > 0 else i
        i += 1
    return None, None

def module_signatures(paths):
    """nom de module (nom de fichier ou dossier d'un init) -> { fonction -> (min, max, fichier, ligne) } pour `function M.f(...)`."""
    sigs = {}
    for path in paths:
        base = os.path.basename(path)
        mod = os.path.basename(os.path.dirname(path)) if base.startswith("init.") else base.split(".")[0]
        code = blank_comments_and_strings(open(path, encoding="utf-8").read())
        ret = re.search(r"\breturn\s+(\w+)\s*$", code.strip())
        if not ret:
            continue
        table = ret.group(1)
        for m in re.finditer(r"\bfunction\s+" + re.escape(table) + r"\.(\w+)\s*(?:<[^>]*>)?\s*\(", code):
            params, _ = split_args(code, m.end() - 1)
            if params is None:
                continue
            lo = hi = 0
            for prm in params:
                if prm.startswith("..."):
                    hi = 99
                    continue
                hi += 1
                typ = prm.split(":", 1)[1].strip() if ":" in prm else "any"
                if not (typ.endswith("?") or typ == "any" or "nil" in typ):
                    lo = hi
            fns = sigs.setdefault(mod, {})
            # deux modules homonymes (Screens/…) : on ne garde que les signatures identiques
            prev = fns.get(m.group(1))
            fns[m.group(1)] = (lo, hi, path, code.count("\n", 0, m.start()) + 1) if prev is None or prev[:2] == (lo, hi) else None
    return sigs

def analyse(paths):
    own = src_defined_methods()
    sigs = module_signatures(paths)
    findings = []
    stats = {"enums": 0, "new": 0, "classArgs": 0, "methods": 0, "typed": 0, "files": 0}

    def add(level, rel, line, rule, name, msg):
        findings.append((level, rel, line, rule, name, msg))

    for path in paths:
        rel = os.path.relpath(path, ROOT)
        raw = open(path, encoding="utf-8").read()
        code = blank_comments_and_strings(raw)
        ctx = context_of(rel)
        guarded = "IsServer()" in code or "IsClient()" in code
        stats["files"] += 1
        line_of = lambda pos: code.count("\n", 0, pos) + 1

        for m in ENUM.finditer(code):
            e, item = m.group(1), m.group(2)
            stats["enums"] += 1
            if e not in EN:
                add("ERREUR", rel, line_of(m.start()), "enum", e, f"Enum.{e} n'existe pas")
            elif item and item not in EN[e] and item not in ("GetEnumItems", "FromName", "FromValue"):
                add("ERREUR", rel, line_of(m.start()), "enum", f"{e}.{item}", f"Enum.{e}.{item} n'existe pas")
            elif item and "Deprecated" in EN[e].get(item, {}).get("t", []):
                add("ALERTE", rel, line_of(m.start()), "deprecie", f"{e}.{item}", f"Enum.{e}.{item} est déprécié")

        for m in NEW.finditer(code):
            c = m.group(1)
            stats["new"] += 1
            if c not in CL:
                add("ERREUR", rel, line_of(m.start()), "classe", c, f'Instance.new("{c}") : classe inexistante')
            elif "NotCreatable" in CL[c]["t"]:
                add("ERREUR", rel, line_of(m.start()), "classe", c, f'Instance.new("{c}") : classe non créable')
            elif "Deprecated" in CL[c]["t"]:
                add("ALERTE", rel, line_of(m.start()), "deprecie", c, f'Instance.new("{c}") : classe dépréciée')

        for m in CLASS_ARG.finditer(code):
            fn, c = m.group(1), m.group(2)
            stats["classArgs"] += 1
            if c not in CL:
                add("ERREUR", rel, line_of(m.start()), "classe", c, f'{fn}("{c}") : classe inexistante')
            elif fn in ("GetService", "FindService"):
                if "Service" not in CL[c]["t"]:
                    add("ERREUR", rel, line_of(m.start()), "service", c, f'GetService("{c}") : {c} n\'est pas un service')
                if ctx == "client" and c in SERVER_ONLY_SERVICES:
                    add("ERREUR", rel, line_of(m.start()), "contexte", c, f'GetService("{c}") dans un script client : service du serveur')
                if ctx == "server" and c in CLIENT_ONLY_SERVICES:
                    add("ERREUR", rel, line_of(m.start()), "contexte", c, f'GetService("{c}") dans un script serveur : service du client')
                if ctx == "shared" and not guarded and (c in SERVER_ONLY_SERVICES or c in CLIENT_ONLY_SERVICES):
                    add("ALERTE", rel, line_of(m.start()), "contexte", c, f'GetService("{c}") dans un module partagé sans garde IsServer/IsClient')

        # Méthodes : le nom doit exister quelque part (classe Roblox, type de données, chaîne Luau, ou défini dans src/).
        for m in METHOD.finditer(code):
            name = m.group(2)
            stats["methods"] += 1
            pos = m.start(2)
            if name in SERVER_ONLY_MEMBERS and ctx == "client":
                add("ERREUR", rel, line_of(pos), "contexte", name, f":{name}() dans un script client : réservé au serveur")
            if name in CLIENT_ONLY_MEMBERS and ctx == "server":
                add("ERREUR", rel, line_of(pos), "contexte", name, f":{name}() dans un script serveur : réservé au client")
            if name in own or name in LUA_METHODS or name in DT_METHODS or name in SIGNAL_METHODS:
                continue
            defs = ALL_METHODS.get(name)
            if not defs:
                add("ERREUR", rel, line_of(pos), "methode", name, f":{name}() n'existe dans aucune classe Roblox ni dans src/")
                continue
            if not any(usable(d["s"]) for _, d in defs):
                add("ERREUR", rel, line_of(pos), "securite", name, f":{name}() inaccessible aux scripts de jeu ({defs[0][1]['s']})")
            elif all("Deprecated" in d.get("t", []) for _, d in defs):
                add("ALERTE", rel, line_of(pos), "deprecie", name, f":{name}() est déprécié ({defs[0][0]})")

        # Évènements liés à un côté (accès par point).
        for m in re.finditer(r"\.(OnServerEvent|OnClientEvent|RenderStepped|LocalPlayer|OnServerInvoke|OnClientInvoke|ProcessReceipt)\b", code):
            name = m.group(1)
            if name in SERVER_ONLY_MEMBERS and ctx == "client":
                add("ERREUR", rel, line_of(m.start()), "contexte", name, f".{name} dans un script client : réservé au serveur")
            if name in CLIENT_ONLY_MEMBERS and ctx == "server":
                add("ERREUR", rel, line_of(m.start()), "contexte", name, f".{name} dans un script serveur : réservé au client")

        # Arité : `local M = require(…"M"…)` puis `M.f(a, b)` comparé à `function M.f(...)` du module M.
        required = {}
        for m in re.finditer(r"\blocal\s+(\w+)\s*(?::\s*\w+\s*)?=\s*require\(([^\n]*)", code):
            names_in = re.findall(r"\"(\w+)\"|[\.]([A-Z]\w*)\s*\)", m.group(2))
            target = None
            for a, b in names_in:
                target = a or b or target
            if target in sigs:
                required[m.group(1)] = target
        own_ret = re.search(r"\breturn\s+(\w+)\s*$", code.strip())
        base = os.path.basename(path)
        own_mod = os.path.basename(os.path.dirname(path)) if base.startswith("init.") else base.split(".")[0]
        if own_ret and own_mod in sigs:
            required[own_ret.group(1)] = own_mod  # appels internes `M.f(...)` dans le module lui-même
        for var, mod in required.items():
            for m in re.finditer(r"(?<![\w\.])" + re.escape(var) + r"\.(\w+)\(", code):
                sig = sigs[mod].get(m.group(1))
                if not sig:
                    continue
                args, _ = split_args(code, m.end() - 1)
                if args is not None and any(re.search(r"\bfunction\b", a) for a in args):
                    continue  # corps de fonction en argument : virgules internes, décompte non fiable
                if code[max(0, m.start() - 9) : m.start()].strip().endswith("function"):
                    continue  # c'est la définition, pas un appel
                if args is None or (args and (args[-1].endswith("...") or re.search(r"\)\s*$", args[-1]) and "unpack" in args[-1])):
                    continue
                lo, hi = sig[0], sig[1]
                last_is_call = bool(args) and args[-1].endswith(")")  # un appel en dernier argument peut rendre plusieurs valeurs
                stats["calls"] = stats.get("calls", 0) + 1
                if len(args) > hi:
                    add("ERREUR", rel, line_of(m.start()), "arite", f"{mod}.{m.group(1)}", f"{var}.{m.group(1)}() reçoit {len(args)} arguments, la fonction en déclare {hi} ({os.path.relpath(sig[2], ROOT)}:{sig[3]})")
                elif len(args) < lo and not last_is_call:
                    add("ERREUR", rel, line_of(m.start()), "arite", f"{mod}.{m.group(1)}", f"{var}.{m.group(1)}() reçoit {len(args)} arguments, {lo} sont obligatoires ({os.path.relpath(sig[2], ROOT)}:{sig[3]})")

        # Auto-référence : `local x = f(function() … x … end)` : dans l'initialiseur, `x` désigne un GLOBAL (nil), pas le local.
        for m in re.finditer(r"\blocal\s+([A-Za-z_]\w*)\s*(?::[^=\n]+)?=\s*([\w\.:]+)\s*\(", code):
            name = m.group(1)
            _, end = split_args(code, m.end() - 1)
            if end is None:
                continue
            body = code[m.end() : end]
            use = re.search(r"(?<![\w\.:])" + re.escape(name) + r"\b(?!\s*=[^=])", body)
            if use and "function" in body[: use.start()]:
                before = code[: m.start()]
                declared = re.search(r"\blocal\s+(?:function\s+)?(?:[\w\s,]*,\s*)?" + re.escape(name) + r"\b", before) or re.search(r"[\(,]\s*" + re.escape(name) + r"\s*[:,\)]", before)
                inner = re.search(r"\blocal\s+(?:function\s+)?" + re.escape(name) + r"\b|[\(,]\s*" + re.escape(name) + r"\s*[:,\)]", body[: use.start()])
                if not declared and not inner:
                    add("ERREUR", rel, line_of(m.end() + use.start()), "autoReference", name, f"« {name} » est lu dans son propre initialiseur : c'est un global nil à l'exécution (déclarer `local {name}` avant)")

        # Variables de classe connue (portée approximative : la dernière définition avant la ligne d'usage, dans le fichier).
        defs = []  # (pos, nom, classe, origine)
        local_types = set(re.findall(r"\btype\s+(\w+)\s*(?:<[^>]*>)?\s*=", code))  # types du fichier homonymes d'une classe
        for rx, origin in LOCAL_DEFS:
            for m in rx.finditer(code):
                if m.group(2) in CL and m.group(2) not in local_types:
                    defs.append((m.start(), m.group(1), m.group(2), origin))
        # une redéfinition `local nom = <autre chose>` annule le type
        for m in re.finditer(r"\blocal\s+([A-Za-z_]\w*)\s*(?:=|\n)", code):
            defs.append((m.start(), m.group(1), None, "reset"))
        for m in re.finditer(r"[\(,]\s*([A-Za-z_]\w*)\s*(?::\s*([\w\.\{\}\[\]\?\s|]+?))?\s*(?=[,\)])", code):
            if not (m.group(2) and m.group(2).strip() in CL and m.group(2).strip() not in local_types):
                defs.append((m.start(), m.group(1), None, "reset"))
        for m in re.finditer(r"\bfor\s+([\w\s,]+)\s+in\b", code):
            for nm in re.findall(r"\w+", m.group(1)):
                defs.append((m.start(), nm, None, "reset"))
        defs.sort(key=lambda d: (d[0], d[3] == "reset"))
        by_name = {}
        for d in defs:
            by_name.setdefault(d[1], []).append(d)

        def type_at(name, pos):
            best = None
            for d in by_name.get(name, ()):
                if d[0] <= pos:
                    if best is None or d[0] > best[0] or (d[0] == best[0] and d[2]):
                        best = d
            return best

        for m in ACCESS.finditer(code):
            var, op, name, assign = m.group(1), m.group(2), m.group(3), m.group(4)
            if op == ":" and not re.match(r"\s*[\(\{\"]", code[m.end(3) :]):
                continue  # annotation de type `nom: Classe`, pas un appel de méthode
            d = type_at(var, m.start())
            if not d or not d[2]:
                continue
            cls, origin = d[2], d[3]
            stats["typed"] += 1
            mem, where = member(cls, name)
            line = line_of(m.start())
            if mem is None:
                sub, subc = member_any_sub(cls, name)
                if sub is not None:
                    continue  # membre d'une sous-classe : annotation large (BasePart → Part), admis
                if op == ":" and (name in own):
                    continue
                if origin == "new":
                    add("ERREUR", rel, line, "membre", f"{cls}.{name}", f"{var}{op}{name} : « {name} » n'est pas un membre de {cls} (objet créé par Instance.new)")
                elif op == ":":
                    add("ERREUR", rel, line, "membre", f"{cls}.{name}", f"{var}:{name}() : méthode absente de {cls}")
                elif origin == "service":
                    add("INFO", rel, line, "enfant", f"{cls}.{name}", f"{var}.{name} : enfant de {cls} lu par point (échoue s'il n'est pas encore répliqué)")
                else:
                    add("ALERTE", rel, line, "membre", f"{cls}.{name}", f"{var}.{name} : pas un membre de {cls} (enfant ? champ ?)")
                continue
            if op == ":" and mem["k"] != "F":
                add("ERREUR", rel, line, "membre", f"{cls}.{name}", f"{var}:{name}() : {name} est une propriété / un évènement de {where}, pas une méthode")
            if not usable(mem["s"], bool(assign)):
                add("ERREUR", rel, line, "securite", f"{cls}.{name}", f"{var}{op}{name} : inaccessible aux scripts de jeu ({mem['s']})")
            t = mem.get("t", [])
            if assign and mem["k"] == "P" and "ReadOnly" in t:
                add("ERREUR", rel, line, "lectureSeule", f"{cls}.{name}", f"{var}.{name} = … : propriété en lecture seule")
            if "NotScriptable" in t:
                add("ERREUR", rel, line, "securite", f"{cls}.{name}", f"{var}{op}{name} : non scriptable")
            if "Deprecated" in t:
                add("ALERTE", rel, line, "deprecie", f"{cls}.{name}", f"{var}{op}{name} : déprécié")
    return findings, stats

def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    verbose = "--tout" in sys.argv
    paths = []
    for base in args or [os.path.join(ROOT, "src")]:
        if os.path.isfile(base):
            paths.append(base)
        for dirpath, _, files in os.walk(base):
            if "AnimClips" in dirpath:
                continue  # données générées (tables de poses), aucun accès à l'API
            for f in sorted(files):
                if f.endswith(".luau"):
                    paths.append(os.path.join(dirpath, f))
    findings, stats = analyse(sorted(paths))
    allow = set()
    ap = os.path.join(HERE, "api", "allow.txt")
    if os.path.exists(ap):
        for ln in open(ap, encoding="utf-8"):
            ln = ln.split("#")[0].strip()
            if ln:
                allow.add(ln)
    order = {"ERREUR": 0, "ALERTE": 1, "INFO": 2}
    findings.sort(key=lambda f: (order[f[0]], f[1], f[2]))
    nerr = nwarn = nallowed = 0
    for level, rel, line, rule, name, msg in findings:
        key = f"{rel}:{rule}:{name}"
        if key in allow or f"*:{rule}:{name}" in allow:
            nallowed += 1
            continue
        if level == "ERREUR":
            nerr += 1
        elif level == "ALERTE":
            nwarn += 1
        if level != "INFO" or verbose:
            print(f"{level} {rel}:{line} [{rule}] {msg}")
    print(
        f"api_check (dump {DB['version']}) : {stats['files']} fichiers, {stats['enums']} enums, {stats['new']} Instance.new, "
        f"{stats['classArgs']} noms de classe, {stats['methods']} appels de méthode, {stats['typed']} accès typés ; "
        f"{nerr} erreur(s), {nwarn} alerte(s), {nallowed} exception(s) justifiée(s)"
    )
    sys.exit(1 if nerr else 0)

if __name__ == "__main__":
    main()
