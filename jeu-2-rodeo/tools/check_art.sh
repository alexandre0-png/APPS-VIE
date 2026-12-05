#!/usr/bin/env bash
# Liste les assets de art/MANIFEST.json qui n'ont pas encore de fichier de sortie. Ne modifie rien.
cd "$(dirname "$0")/.." || exit 2
missing=0
for id in $(python3 -c "import json;m=json.load(open('art/MANIFEST.json'));print(' '.join(x['id'] for x in m['models']))"); do
  [ -f "art/out/models/$id.fbx" ] || { echo "[MANQUANT] modèle $id"; missing=1; }
done
for id in $(python3 -c "import json;m=json.load(open('art/MANIFEST.json'));print(' '.join(x['id'] for x in m['decals']))"); do
  [ -f "art/out/decals/$id.png" ] || { echo "[MANQUANT] décal $id"; missing=1; }
done
[ $missing = 0 ] && echo "OK : tous les assets sont produits"
exit $missing
