# Téléverse les FBX comme Models Open Cloud (priorité fbx_v6 > fbx_v5 > fbx_v4 > fbx_v3 > fbx_v2 > fbx). Écrit models/ids.json {nom: {id, mod, err[, src, prev]}}.
# Un modèle refait (fbx_v3 : conifères ; fbx_v4 : neige des toits ; fbx_v5 : conifères en alpha mapping ; fbx_v6 : neige ronde de la fontaine et des souches) est retéléversé une fois : `src` note le dossier source, `prev` l'id remplacé (repli), `prev2` celui d'avant.
# La clé est injectée par le proxy pour apis.roblox.com : l'en-tête x-api-key ci-dessous est factice.
import json, os, subprocess, time
OWNER = "11905484366"; A = os.path.join(os.path.dirname(__file__), "..")
def curl(a): return subprocess.run(["curl", "-sS", "-H", "x-api-key: proxy"] + a, capture_output=True, text=True).stdout
files = {f[:-4]: os.path.join(A, "fbx", f) for f in os.listdir(os.path.join(A, "fbx")) if f.endswith(".fbx")}
files.update({f[:-4]: os.path.join(A, "fbx_v2", f) for f in os.listdir(os.path.join(A, "fbx_v2")) if f.endswith(".fbx")})
src = {}
for d in ("fbx_v3", "fbx_v4", "fbx_v5", "fbx_v6", "fbx_equip"):
    if os.path.isdir(os.path.join(A, d)):
        for f in os.listdir(os.path.join(A, d)):
            if f.endswith(".fbx"): files[f[:-4]] = os.path.join(A, d, f); src[f[:-4]] = d
ids_path = os.path.join(A, "models", "ids.json"); res = json.load(open(ids_path)) if os.path.exists(ids_path) else {}
ops = {}; done = set()
for n, p in sorted(files.items()):
    if n in res and res[n].get("id") and res[n].get("src") == src.get(n): continue
    req = json.dumps({"assetType": "Model", "displayName": "ski_" + n, "description": f"ski_{n} modèle Blender (Ski & Snow Battle)", "creationContext": {"creator": {"userId": OWNER}}})
    out = curl(["-X", "POST", "https://apis.roblox.com/assets/v1/assets", "--form-string", f"request={req}", "-F", f"fileContent=@{p};type=model/fbx"])
    try: ops[n] = json.loads(out)["operationId"]
    except Exception: print("ECHEC", n, out[:200]); ops[n] = None
    time.sleep(1.0)
for _ in range(40):
    pend = [n for n in ops if n not in done and ops[n]]
    if not pend: break
    time.sleep(8)
    for n in pend:
        r = json.loads(curl([f"https://apis.roblox.com/assets/v1/operations/{ops[n]}"]) or "{}")
        if r.get("done"):
            resp = r.get("response", {}); old = res.get(n, {})
            done.add(n)
            if not resp.get("assetId"): print("ECHEC", n, r.get("error")); continue
            res[n] = {"id": resp.get("assetId"), "mod": resp.get("moderationResult", {}).get("moderationState"), "err": r.get("error")}
            if src.get(n): res[n]["src"] = src[n]
            if old.get("id"): res[n]["prev"] = old["id"]
            if old.get("prev"): res[n]["prev2"] = old["prev"]
    json.dump(res, open(ids_path, "w"), indent=1)
json.dump(res, open(ids_path, "w"), indent=1)
from collections import Counter
print(Counter((v["mod"], bool(v["id"])) for v in res.values()), "sur", len(files))
print([ (k, v["err"]) for k, v in res.items() if v["err"]][:3])
print("refaits :", sorted(k for k, v in res.items() if v.get("src")))
