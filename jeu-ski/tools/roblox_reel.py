#!/usr/bin/env python3
"""Exécute un script Luau sur un VRAI serveur Roblox (Open Cloud, Luau Execution) avec la dernière version publiée de la place.

Usage : python3 tools/roblox_reel.py <script.luau> [délai en secondes, 300 au plus]
Les scripts du jeu ne démarrent PAS d'eux-mêmes : le script fourni `require` les modules qu'il veut éprouver. Rien n'est enregistré
dans la place. Règle : aucun DataStore, aucun MarketplaceService, aucun message vers l'extérieur dans ces scripts.
La clé est injectée par le proxy : l'en-tête ci-dessous est factice. Sortie : journal, puis résultat JSON ; code 1 si échec.
"""
import json, re, subprocess, sys, time
U, P, API = "10785783231", "89525919353800", "https://apis.roblox.com/cloud/v2/"
INTERDITS = ("DataStoreService", "MarketplaceService", "MessagingService", "HttpService:Post", "HttpService:Request", "TeleportService")
def curl(url, data=None):
    a = ["curl", "-sS", "-H", "x-api-key: dummy", "-H", "Content-Type: application/json", url]
    if data is not None: a += ["-X", "POST", "--data-binary", "@-"]
    return json.loads(subprocess.run(a, input=data, capture_output=True, text=True).stdout or "{}")
src = open(sys.argv[1], encoding="utf8").read(); delai = min(int(sys.argv[2]) if len(sys.argv) > 2 else 120, 300)
# `--@inclure <fichier.server.luau> <chemin d'instance>` : exécute un Script du jeu tel quel, `script` désignant son instance dans la place.
JEU = __import__("os").path.dirname(__import__("os").path.dirname(__import__("os").path.abspath(__file__)))
def inclure(m):
    f, inst = m.group(1), m.group(2)
    code = re.sub(r"^--!\w+.*$", "", open(f"{JEU}/src/{f}", encoding="utf8").read(), flags=re.M)
    return f"do local function __inclus(script)\n{code}\nend; __inclus({inst}) end"
src = re.sub(r"^--@inclure (\S+) (\S+)$", inclure, src, flags=re.M)
for mot in INTERDITS:
    if mot in src: sys.exit("refusé : le script utilise " + mot)
VERSION = __import__("os").environ.get("REEL_VERSION")  # version enregistrée non publiée ; défaut : version publiée
t = curl(f"{API}universes/{U}/places/{P}/{f'versions/{VERSION}/' if VERSION else ''}luau-execution-session-tasks", json.dumps({"script": src, "timeout": f"{delai}s"}))
if "path" not in t: sys.exit("envoi refusé : " + json.dumps(t)[:600])
fin = time.time() + delai + 120
while t.get("state") in ("PROCESSING", "QUEUED", "STATE_UNSPECIFIED", None) and time.time() < fin:
    time.sleep(4); t = {**t, **curl(API + t["path"])}
page = curl(f"{API}{t['path']}/logs?maxPageSize=100&view=STRUCTURED")
for bloc in page.get("luauExecutionSessionTaskLogs", []):
    for m in bloc.get("structuredMessages", []): print(f"[{m.get('messageType','')[:7]}] {m.get('message')}")
    for m in bloc.get("messages", []): print(m)
print("ÉTAT", t.get("state"), t["path"].split("/versions/")[1].split("/")[0]); print(json.dumps(t.get("output", {}).get("results", t.get("error")), ensure_ascii=False, indent=1)[: int(__import__("os").environ.get("REEL_MAX", 6000))])
sys.exit(0 if t.get("state") == "COMPLETE" else 1)
