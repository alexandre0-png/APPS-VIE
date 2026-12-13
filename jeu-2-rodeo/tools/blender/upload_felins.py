# Televerse les FBX du lot ART BIBLE V3 « animaux felins » (Leopard, Hyene, Guepard) (art/out/animaux_felins/*.fbx) via l Assets API Roblox ;
# ecrit art/out/animaux_felins/ids_animaux_felins.json {modele: {assetId, moderation, error}}. Authentification injectee par le proxy.
# Usage : python3 tools/blender/upload_felins.py [modele ...]
import json, os, subprocess, sys, time
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "art", "out")
D = os.path.join(ROOT, "animaux_felins"); OUTJ = os.path.join(D, "ids_animaux_felins.json"); OWNER = "11905484366"
def curl(args):
    return subprocess.run(["curl", "-sS", "-w", "\n%{http_code}"] + args, capture_output=True, text=True).stdout
def call(args):
    for i in range(8):
        out = curl(args); body, _, code = out.rpartition("\n")
        if code == "429": time.sleep(10 * (i + 1)); continue
        return body
    return body
names = sys.argv[1:] or sorted(f[:-4] for f in os.listdir(D) if f.endswith(".fbx"))
res = json.load(open(OUTJ)) if os.path.exists(OUTJ) else {}
ops = {}
for n in names:
    req = json.dumps({"assetType": "Model", "displayName": n, "description": n + " modele low-poly v5 (art bible V3) pour Rodeo", "creationContext": {"creator": {"userId": OWNER}}})
    body = call(["-X", "POST", "https://apis.roblox.com/assets/v1/assets", "--form-string", "request=" + req, "-F", "fileContent=@%s/%s.fbx;type=model/fbx" % (D, n)])
    try: ops[n] = json.loads(body)["operationId"]
    except Exception: print("ECHEC envoi", n, body[:200]); ops[n] = None
    time.sleep(2)
done = {}
for _ in range(30):
    pend = [n for n in names if n not in done and ops.get(n)]
    if not pend: break
    time.sleep(5)
    for n in pend:
        try: r = json.loads(call(["https://apis.roblox.com/assets/v1/operations/" + ops[n]]) or "{}")
        except Exception: continue
        if r.get("done"):
            resp = r.get("response", {}); done[n] = 1
            res[n] = {"assetId": resp.get("assetId"), "moderation": (resp.get("moderationResult") or {}).get("moderationState"), "error": r.get("error")}
json.dump(res, open(OUTJ, "w"), indent=1)
for n in names: print(n, res.get(n))
