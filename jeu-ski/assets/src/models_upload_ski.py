# Téléverse les FBX (fbx_v2 prioritaire, sinon fbx) comme Models Open Cloud. Écrit models/ids.json {nom: {id, mod, err}}.
import json, os, subprocess, time
OWNER = "11905484366"; A = os.path.join(os.path.dirname(__file__), "..")
def curl(a): return subprocess.run(["curl", "-sS"] + a, capture_output=True, text=True).stdout
files = {f[:-4]: os.path.join(A, "fbx", f) for f in os.listdir(os.path.join(A, "fbx")) if f.endswith(".fbx")}
files.update({f[:-4]: os.path.join(A, "fbx_v2", f) for f in os.listdir(os.path.join(A, "fbx_v2")) if f.endswith(".fbx")})
ids_path = os.path.join(A, "models", "ids.json"); res = json.load(open(ids_path)) if os.path.exists(ids_path) else {}
ops = {}
for n, p in sorted(files.items()):
    if n in res and res[n].get("id"): continue
    req = json.dumps({"assetType": "Model", "displayName": "ski_" + n, "description": f"ski_{n} modèle Blender (Ski & Snow Battle)", "creationContext": {"creator": {"userId": OWNER}}})
    out = curl(["-X", "POST", "https://apis.roblox.com/assets/v1/assets", "--form-string", f"request={req}", "-F", f"fileContent=@{p};type=model/fbx"])
    try: ops[n] = json.loads(out)["operationId"]
    except Exception: print("ECHEC", n, out[:200]); ops[n] = None
    time.sleep(1.0)
for _ in range(40):
    pend = [n for n in ops if n not in res and ops[n]]
    if not pend: break
    time.sleep(8)
    for n in pend:
        r = json.loads(curl([f"https://apis.roblox.com/assets/v1/operations/{ops[n]}"]) or "{}")
        if r.get("done"):
            resp = r.get("response", {}); res[n] = {"id": resp.get("assetId"), "mod": resp.get("moderationResult", {}).get("moderationState"), "err": r.get("error")}
json.dump(res, open(ids_path, "w"), indent=1)
from collections import Counter
print(Counter((v["mod"], bool(v["id"])) for v in res.values()), "sur", len(files))
print([ (k, v["err"]) for k, v in res.items() if v["err"]][:3])
