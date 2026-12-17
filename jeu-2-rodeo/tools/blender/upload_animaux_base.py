# Televerse les FBX animal_*.fbx du lot V5 « animaux de base » (art/out/animaux_base/) via l Assets API Roblox ; ecrit art/out/assets_ids_iles.json.
# L'authentification est injectee par le proxy de l'environnement : aucune cle ici. Reprise sur 429, pause entre envois.
# Usage : python3 tools/blender/upload_animaux_base.py [animal_buffalo ...]  -> art/out/animaux_base/ids_animaux_base.json
import json, os, subprocess, sys, time
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "art", "out")
D = os.path.join(ROOT, "animaux_base"); OUTJ = os.path.join(D, "ids_animaux_base.json"); OWNER = "11905484366"
def curl(args):
    return subprocess.run(["curl", "-sS", "-w", "\n%{http_code}"] + args, capture_output=True, text=True).stdout
def call(args):
    for i in range(8):
        out = curl(args); body, _, code = out.rpartition("\n")
        if code == "429": time.sleep(10 * (i + 1)); continue
        return body
    return body
names = sys.argv[1:] or sorted(f[:-4] for f in os.listdir(D) if f.startswith("animal_") and f.endswith(".fbx"))
res = json.load(open(OUTJ)) if os.path.exists(OUTJ) else {}
ops = {}
for n in names:
    tag = "_v7" if os.environ.get("V7") else ("_v6" if os.environ.get("V6") else "_v5")
    label = "V7 detail" if os.environ.get("V7") else ("V6 retours 2" if os.environ.get("V6") else "V5")
    req = json.dumps({"assetType": "Model", "displayName": n + tag, "description": n + " modele " + label + " Blender (animaux de base) pour Rodeo", "creationContext": {"creator": {"userId": OWNER}}})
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
