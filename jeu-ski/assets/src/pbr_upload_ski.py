# Téléverse assets/textures_pbr/gen/*.png (cartes PBR des MaterialVariant) comme Images Open Cloud. Écrit assets/textures_pbr/ids.json
# {nom: {id, mod, err}}. Les cartes livrées à la racine (rameaux_*.png, atlas des branches) sont prises aussi.
# Relançable (saute les déjà faits). La clé est injectée par le proxy : l'en-tête ci-dessous est factice.
import json, os, subprocess, time, sys
OWNER = "11905484366"; A = os.path.join(os.path.dirname(__file__), "..", "textures_pbr"); D = os.path.join(A, "gen")
def curl(a): return subprocess.run(["curl", "-sS", "-H", "x-api-key: proxy"] + a, capture_output=True, text=True).stdout
src = {f[:-4]: os.path.join(A, f) for f in os.listdir(A) if f.startswith("rameaux_") and f.endswith(".png")}
if os.path.isdir(D): src.update({f[:-4]: os.path.join(D, f) for f in os.listdir(D) if f.endswith(".png")})
names = sorted(src)
ids_path = os.path.join(A, "ids.json"); res = json.load(open(ids_path)) if os.path.exists(ids_path) else {}
ops = {}
for n in names:
    if n in res and res[n].get("id"): continue
    req = json.dumps({"assetType": "Image", "displayName": "ski_pbr_" + n, "description": f"ski_pbr_{n} (texture PBR tuilable, Ski & Snow Battle)", "creationContext": {"creator": {"userId": OWNER}}})
    out = curl(["-X", "POST", "https://apis.roblox.com/assets/v1/assets", "--form-string", f"request={req}", "-F", f"fileContent=@{src[n]};type=image/png"])
    try: ops[n] = json.loads(out)["operationId"]
    except Exception: print("ECHEC", n, out[:200]); ops[n] = None
    time.sleep(1.2)
for _ in range(40):
    pend = [n for n in ops if n not in res and ops[n]]
    if not pend: break
    time.sleep(6)
    for n in pend:
        r = json.loads(curl([f"https://apis.roblox.com/assets/v1/operations/{ops[n]}"]) or "{}")
        if r.get("done"):
            resp = r.get("response", {}); res[n] = {"id": resp.get("assetId"), "mod": resp.get("moderationResult", {}).get("moderationState"), "err": r.get("error")}
json.dump(res, open(ids_path, "w"), indent=1, sort_keys=True)
from collections import Counter
print(Counter((v["mod"], bool(v["id"])) for v in res.values()), "sur", len(names))
print([(k, v["err"]) for k, v in res.items() if v["err"]][:3])
