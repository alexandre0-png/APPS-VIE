# Televerse les FBX du lot « bateau » (art/out/bateau/*.fbx : boat_s1..3, launch_cannon, cloud_a..d, farship_a..c) via
# l'Assets API Roblox (copie de upload_islands.py) ; ecrit art/out/bateau/ids_bateau.json {id: {assetId, moderation}}.
# L'authentification est injectee par le proxy de l'environnement : aucune cle ici. Reprise sur 429, pause entre envois.
# Seuls les ids dont la moderation est « Approved » sont branches dans Assets.lua (tests/art_bateau.luau le verifie).
# Usage : python3 tools/blender/upload_bateau.py [boat_s1 ...]
import json, os, subprocess, sys, time
D = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "art", "out", "bateau")
OUTJ = os.path.join(D, "ids_bateau.json"); OWNER = "11905484366"
def curl(args):
    return subprocess.run(["curl", "-sS", "-w", "\n%{http_code}"] + args, capture_output=True, text=True).stdout
def call(args):
    body = ""
    for i in range(8):
        out = curl(args); body, _, code = out.rpartition("\n")
        if code == "429": time.sleep(10 * (i + 1)); continue
        return body
    return body
names = sys.argv[1:] or sorted(f[:-4] for f in os.listdir(D) if f.endswith(".fbx"))
res = json.load(open(OUTJ)) if os.path.exists(OUTJ) else {}
ops = {}
for n in names:
    req = json.dumps({"assetType": "Model", "displayName": "rodeo_v5_" + n, "description": n + " : bateau-zoo volant, canon et ciel low-poly pour Rodeo (lot bateau V5)", "creationContext": {"creator": {"userId": OWNER}}})
    body = call(["-X", "POST", "https://apis.roblox.com/assets/v1/assets", "--form-string", "request=" + req, "-F", "fileContent=@%s/%s.fbx;type=model/fbx" % (D, n)])
    try: ops[n] = json.loads(body)["operationId"]
    except Exception: print("ECHEC envoi", n, body[:300]); ops[n] = None
    time.sleep(2)
done = {}
for _ in range(40):
    pend = [n for n in names if n not in done and ops.get(n)]
    if not pend: break
    time.sleep(5)
    for n in pend:
        try: r = json.loads(call(["https://apis.roblox.com/assets/v1/operations/" + ops[n]]) or "{}")
        except Exception: continue
        if r.get("done"):
            resp = r.get("response", {}); done[n] = 1
            res[n] = {"assetId": resp.get("assetId"), "moderation": (resp.get("moderationResult") or {}).get("moderationState"), "error": r.get("error")}
json.dump(res, open(OUTJ, "w"), indent=1, sort_keys=True)
for n in names: print(n, res.get(n))
