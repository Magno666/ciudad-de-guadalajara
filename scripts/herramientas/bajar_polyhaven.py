# Baja un modelo glTF de Poly Haven (CC0) con sus texturas a una carpeta NUEVA.
# Uso: python3 -I scripts/herramientas/bajar_polyhaven.py <id> 1k <carpeta_nueva>
# Ver docs/modelos_reales.md.
import json, sys, os, urllib.request
UA = {"User-Agent": "karavun-build/0.1"}
def get(u): return urllib.request.urlopen(urllib.request.Request(u, headers=UA), timeout=120).read()
ident, res, dest = sys.argv[1], sys.argv[2], sys.argv[3]
os.makedirs(dest, exist_ok=False)
f = json.loads(get("https://api.polyhaven.com/files/" + ident))
g = f["gltf"][res]["gltf"]
open(os.path.join(dest, os.path.basename(g["url"])), "wb").write(get(g["url"]))
total = g["size"]
for rel, inc in g.get("include", {}).items():
    p = os.path.normpath(os.path.join(dest, rel))
    assert p.startswith(os.path.abspath(dest)) or p.startswith(dest), rel
    os.makedirs(os.path.dirname(p), exist_ok=True)
    open(p, "wb").write(get(inc["url"])); total += inc["size"]
print(ident, res, "bytes", total)
