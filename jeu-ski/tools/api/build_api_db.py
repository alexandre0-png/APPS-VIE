#!/usr/bin/env python3
"""Compacte le dump officiel de l'API Roblox (Full-API-Dump.json) + les types de données de globalTypes.d.luau
en tools/api/roblox-api.json (classes, membres, sécurité, balises, valeurs par défaut utiles, enums, méthodes des types de données).
Usage : build_api_db.py <Full-API-Dump.json> <globalTypes.d.luau> <version.txt>
Sources (miroirs publics du dump officiel, setup.rbxcdn.com étant bloqué par le réseau du conteneur) :
  https://raw.githubusercontent.com/MaximumADHD/Roblox-Client-Tracker/roblox/Full-API-Dump.json
  https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/main/scripts/globalTypes.d.luau"""
import json, re, sys, os

dump = json.load(open(sys.argv[1]))
types_src = open(sys.argv[2]).read()
version = open(sys.argv[3]).read().strip() if len(sys.argv) > 3 else "?"

def sec(m):
    s = m.get("Security")
    if isinstance(s, dict):
        return [s.get("Read", "None"), s.get("Write", "None")]
    return s or "None"

def tags(m):
    return [t for t in m.get("Tags", []) if isinstance(t, str)]

classes = {}
for c in dump["Classes"]:
    members = {}
    for m in c["Members"]:
        e = {"k": m["MemberType"][0], "s": sec(m)}  # P(roperty) F(unction) E(vent) C(allback)
        t = tags(m)
        if t:
            e["t"] = t
        if m["MemberType"] == "Property":
            e["v"] = m["ValueType"]["Name"]
            e["c"] = m["ValueType"]["Category"]
            if "Default" in m and m["Default"] is not None:
                e["d"] = m["Default"]
        elif m["MemberType"] in ("Function", "Callback"):
            e["p"] = [[p["Name"], p["Type"]["Name"], 1 if "Default" in p else 0] for p in m.get("Parameters", [])]
            rt = m.get("ReturnType")
            e["r"] = rt["Name"] if isinstance(rt, dict) else [r["Name"] for r in rt or []]
        members[m["Name"]] = e
    classes[c["Name"]] = {"s": c["Superclass"], "t": tags(c), "m": members}

enums = {e["Name"]: {i["Name"]: {"v": i["Value"], **({"t": tags(i)} if tags(i) else {})} for i in e["Items"]} for e in dump["Enums"]}

# Types de données (CFrame, Vector3, RBXScriptSignal…) : absents du dump JSON, lus dans les définitions de luau-lsp.
datatypes = {}
dump_names = set(classes)
for m in re.finditer(r"^declare (?:extern type|class) (\w+)(?: extends \w+)?(?: with)?\n(.*?)^end", types_src, re.S | re.M):
    name, body = m.group(1), m.group(2)
    if name in dump_names or name.startswith("Enum"):
        continue
    meths = sorted(set(re.findall(r"^\s*function (\w+)\(", body, re.M)))
    props = sorted(set(re.findall(r"^\s*(\w+):", body, re.M)))
    datatypes[name] = {"f": meths, "p": props}
# Constructeurs / fonctions de bibliothèque : `declare X: { new: ..., fromRGB: ... }`
libs = {}
for m in re.finditer(r"^declare (\w+): \{\n(.*?)^\}", types_src, re.S | re.M):
    libs[m.group(1)] = sorted(set(re.findall(r"^\s*(\w+):", m.group(2), re.M)))

out = {"version": version, "classes": classes, "enums": enums, "datatypes": datatypes, "libs": libs}
dst = os.path.join(os.path.dirname(os.path.abspath(__file__)), "roblox-api.json")
json.dump(out, open(dst, "w"), separators=(",", ":"), sort_keys=True)
print(f"{dst}: {len(classes)} classes, {len(enums)} enums, {len(datatypes)} types de données, {len(libs)} bibliothèques, version {version}, {os.path.getsize(dst)//1024} Ko")
