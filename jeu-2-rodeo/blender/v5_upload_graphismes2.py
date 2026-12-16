# Televerse les FBX du lot « graphismes2 » (art/out/graphismes2/*.fbx : 5 decors de course) via l'Assets API Roblox
# (meme procedure que tools/blender/upload_islands.py : authentification injectee par le proxy, aucune cle ici).
# Ecrit art/out/graphismes2/ids_graphismes2.json {id: {assetId, moderation, error}} (fusionne). Ne renvoie que les modeles absents ou
# non « Approved » sauf si des ids sont donnes. Aucun produit, aucun prix.
# Usage : python3 blender/v5_upload_decor.py [id ...]
import json, os, subprocess, sys, time
D = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "art", "out", "graphismes2")
OUTJ = os.path.join(D, "ids_graphismes2.json"); OWNER = "11905484366"

def curl(args):
    return subprocess.run(["curl", "-sS", "-w", "\n%{http_code}"] + args, capture_output=True, text=True).stdout

def call(args):
    body = ""
    for i in range(8):
        out = curl(args); body, _, code = out.rpartition("\n")
        if code == "429": time.sleep(10 * (i + 1)); continue
        return body
    return body

res = json.load(open(OUTJ)) if os.path.exists(OUTJ) else {}
allf = sorted(f[:-4] for f in os.listdir(D) if f.endswith(".fbx"))
names = sys.argv[1:] or [n for n in allf if (res.get(n) or {}).get("moderation") != "Approved"]
ops = {}
for n in names:
    req = json.dumps({"assetType": "Model", "displayName": n, "description": n + " modele low-poly Rodeo (decor de course)",
                      "creationContext": {"creator": {"userId": OWNER}}})
    body = call(["-X", "POST", "https://apis.roblox.com/assets/v1/assets", "--form-string", "request=" + req,
                 "-F", "fileContent=@%s/%s.fbx;type=model/fbx" % (D, n)])
    try: ops[n] = json.loads(body)["operationId"]
    except Exception: print("ECHEC envoi", n, body[:200]); ops[n] = None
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
json.dump(dict(sorted(res.items())), open(OUTJ, "w"), indent=1)
for n in names: print(n, res.get(n))
