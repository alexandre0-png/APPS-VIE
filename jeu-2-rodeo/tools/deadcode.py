#!/usr/bin/env python3
"""Detecteur de code mort du Jeu 2 (lecture seule, heuristique : a verifier a la main avant de supprimer).

Usage : python3 jeu-2-rodeo/tools/deadcode.py [modules|functions|constants|remotes|flags|todo|all]

- modules   : fichiers .lua dont le nom n'apparait dans aucun autre fichier (src, tests, default.project.json).
- functions : `function M.f(` / `M.f = function` jamais cites ailleurs (`.f`, `:f`, `"f"`) ; separe src / tests seulement.
- constants : cles de premier niveau de GameConfig / Theme / Assets (hors Legacy) jamais lues (`.Cle`, `["Cle"]`).
- remotes   : noms de RemoteEvent/Function crees cote serveur sans emetteur ou sans ecouteur.
- flags     : drapeaux Launch.Flags jamais lus (Launch.on("X") ou Flags.X).
- todo      : commentaires TODO/FIXME/XXX/obsolete, `if false then`, code apres `return` en fin de bloc.
Les appels dynamiques par chaine (module[nom]) ne sont pas suivis : un resultat n'est qu'un candidat.
"""
import os
import re
import sys

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
SRC = os.path.join(ROOT, "src")
TESTS = os.path.join(ROOT, "tests")


def files(base, exts):
    out = []
    for d, _, fs in os.walk(base):
        for f in fs:
            if f.endswith(exts):
                out.append(os.path.join(d, f))
    return sorted(out)


def read(p):
    with open(p, encoding="utf-8", errors="replace") as fh:
        return fh.read()


def strip_comments(text):
    text = re.sub(r"--\[(=*)\[.*?\]\1\]", "", text, flags=re.S)
    return re.sub(r"--[^\n]*", "", text)


SRC_FILES = files(SRC, (".lua", ".luau"))
TEST_FILES = files(TESTS, (".luau", ".lua"))
TEXT = {p: strip_comments(read(p)) for p in SRC_FILES + TEST_FILES}
PROJECT = read(os.path.join(ROOT, "default.project.json"))


def rel(p):
    return os.path.relpath(p, ROOT)


def mod_name(p):
    n = os.path.basename(p)
    for suf in (".server.lua", ".client.lua", ".lua", ".luau"):
        if n.endswith(suf):
            return n[: -len(suf)]
    return n


def hits(pattern, exclude=None, pool=None):
    rx = re.compile(pattern)
    src, tst = [], []
    for p in pool or (SRC_FILES + TEST_FILES):
        if p == exclude:
            continue
        if rx.search(TEXT[p]):
            (src if p in SRC_FILES else tst).append(rel(p))
    return src, tst


def cmd_modules():
    print("## Modules jamais cites ailleurs")
    for p in SRC_FILES:
        name = mod_name(p)
        if p.endswith((".server.lua", ".client.lua")):
            continue
        s, t = hits(r"\b%s\b" % re.escape(name), exclude=p)
        if not s:
            print(f"- {rel(p)} : src=0 tests={len(t)} {t[:3]}")


DEF_RX = [
    re.compile(r"^\s*function\s+([A-Za-z_]\w*)[.:]([A-Za-z_]\w*)\s*\(", re.M),
    re.compile(r"^\s*([A-Za-z_]\w*)\.([A-Za-z_]\w*)\s*=\s*function\b", re.M),
]


def cmd_functions():
    print("## Fonctions publiques jamais appelees hors de leur fichier (src) ")
    for p in SRC_FILES:
        text = TEXT[p]
        seen = set()
        for rx in DEF_RX:
            for m in rx.finditer(text):
                tbl, fn = m.group(1), m.group(2)
                if (tbl, fn) in seen or fn.startswith("_"):
                    continue
                seen.add((tbl, fn))
                pat = r"[.:]%s\b|[\"']%s[\"']" % (fn, fn)
                s, t = hits(pat, exclude=p)
                # usage interne au fichier (hors definition)
                inner = len(re.findall(r"[.:]%s\b" % fn, text)) - 1
                if not s and inner <= 0:
                    tag = "TESTS-SEULEMENT" if t else "AUCUN"
                    print(f"- {rel(p)} {tbl}.{fn} [{tag}] {t[:2]}")


def top_keys(path, table):
    """Cles `Table.Cle =` et cles du constructeur de premier niveau."""
    text = TEXT[path]
    keys = set(re.findall(r"^%s\.([A-Za-z_]\w*)\s*=" % table, text, re.M))
    return sorted(keys)


def cmd_constants():
    print("## Constantes jamais lues hors definition")
    targets = [
        ("ReplicatedStorage/WildRush/GameConfig.lua", "GameConfig"),
        ("ReplicatedStorage/WildRush/Theme.lua", "Theme"),
        ("ReplicatedStorage/WildRush/Assets.lua", "Assets"),
    ]
    for relp, tbl in targets:
        p = os.path.join(SRC, relp)
        text = TEXT[p]
        keys = set(top_keys(p, tbl))
        # cles des constructeurs internes `Cle = valeur,` indentees d'une tabulation
        keys |= set(re.findall(r"^\t([A-Za-z_]\w*)\s*=", text, re.M))
        for k in sorted(keys):
            if k == "Legacy":
                continue
            pat = r"\.%s\b|\[[\"']%s[\"']\]|[\"']%s[\"']" % (k, k, k)
            s, t = hits(pat, exclude=p)
            inner = len(re.findall(r"\.%s\b" % k, text)) - len(re.findall(r"^%s\.%s\s*=" % (tbl, k), text, re.M))
            if not s and inner <= 0:
                print(f"- {tbl}.{k} : src=0 tests={len(t)}")


def cmd_remotes():
    print("## Remotes")
    srv = [p for p in SRC_FILES if "ServerScriptService" in p]
    cli = [p for p in SRC_FILES if "StarterPlayer" in p]
    names = set()
    for p in srv:
        names |= set(re.findall(r"(?:makeRemote|remote|Remote|newRemote)\w*\(\s*\"(\w+)\"", TEXT[p]))
    for n in sorted(names):
        s_srv, _ = hits(r"\b%s\b" % n, pool=srv)
        s_cli, _ = hits(r"\b%s\b" % n, pool=cli)
        flag = "" if (s_srv and s_cli) else "  <-- un seul cote"
        print(f"- {n}: serveur={len(s_srv)} client={len(s_cli)}{flag}")


def cmd_flags():
    print("## Drapeaux Launch")
    p = os.path.join(SRC, "ReplicatedStorage/WildRush/Launch.lua")
    block = re.search(r"Launch\.Flags\s*=\s*\{(.*?)\n\}", TEXT[p], re.S).group(1)
    for k in re.findall(r"^\s*([A-Z_]+)\s*=", block, re.M):
        s, t = hits(r"\b%s\b" % k, exclude=p)
        print(f"- {k}: src={len(s)} tests={len(t)}")


def cmd_todo():
    print("## TODO / obsolete / if false / code apres return")
    for p in SRC_FILES:
        raw = read(p).split("\n")
        for i, line in enumerate(raw, 1):
            if re.search(r"--.*\b(TODO|FIXME|XXX|HACK|obsolete|OBSOLETE|deprecated|plus utilis)", line):
                print(f"- {rel(p)}:{i}: {line.strip()[:110]}")
            if re.search(r"\bif\s+false\s+then\b|\bwhile\s+false\s+do\b", line):
                print(f"- {rel(p)}:{i}: IF-FALSE {line.strip()[:100]}")
            cont = re.search(r"([{(,=+\-*/]|\.\.|\band|\bor|\bnot|\bfunction\b.*|\breturn)\s*(--.*)?$", line)
            if re.match(r"^\s*return\b", line) and i < len(raw) and not cont:
                nxt = raw[i].strip() if i < len(raw) else ""
                if nxt and not re.match(r"^(end|else|elseif|until|and\b|or\b|\+|-|\.\.|\}|\)|--)", nxt):
                    print(f"- {rel(p)}:{i}: APRES-RETURN -> {nxt[:80]}")


CMDS = {
    "modules": cmd_modules,
    "functions": cmd_functions,
    "constants": cmd_constants,
    "remotes": cmd_remotes,
    "flags": cmd_flags,
    "todo": cmd_todo,
}

if __name__ == "__main__":
    which = sys.argv[1:] or ["all"]
    for w in which:
        for name, fn in CMDS.items():
            if w in ("all", name):
                fn()
                print()
