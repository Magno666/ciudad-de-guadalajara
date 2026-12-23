#!/usr/bin/env python3
"""Vías que pasan POR DEBAJO de una losa de monumento (corre después de importar_osm.py).

importar_osm.py tira todo lo subterráneo (tunnel=yes / layer<0). Pero hay túneles
que en el juego son calles de verdad porque encima va una losa caminable modelada
como monumento: la Calzada Independencia y el Macrobús pasan bajo la Plaza Tapatía
(OSM: ways 912522733/737 y 912522734/738, tunnel=yes, layer=-1; la plaza encima,
con la Inmolación de Quetzalcóatl). Sin esas vías la Calzada se cortaba en la
plaza: sin asfalto, sin tránsito y el letrero no decía «Calzada».

En mapa/monumentos/monumentos.json, un monumento con
    "losa": {"vias_osm": [id, …], …}
hace que este script meta esas vías de OSM (mapa/osm/t_*.json) a mapa/intermedio
como tramos normales, en el cuadro de su punto medio (igual que importar_osm.py),
con "losa": <id del monumento> y SIN banquetas (r = [999]*4: sin postes ni árboles
de banqueta bajo la losa). El monumento dibuja la losa, sus muros y escalinatas.
Idempotente: antes de meter quita lo que tenga "losa" y cualquier tramo con las
mismas puntas (por si un importador futuro ya trae el túnel).

Además, con "losa": {"entorno": {...}}, ajusta las calles A NIVEL de alrededor
(mapa/tunel_losa_entorno.py): sin banquetas en el carril del Macrobús ni del lado
de la Calzada que da a él, laterales más angostas y los puentes de OSM que cruzan
la Calzada junto a la losa (Hidalgo/República) elevados con rampas, con los datos
de mapa/desnivel.py (la caja "excluir_zonas" del config los dejaba al ras).

Uso: python3 mapa/tunel_losa.py [--solo-listar]
Datos © colaboradores de OpenStreetMap, ODbL.
"""
import argparse, glob, json, math, os, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))  # con -I no se agrega solo
import tunel_losa_entorno as entorno  # alrededor de la losa: banquetas, laterales y puentes

MAPA = os.path.dirname(os.path.abspath(__file__))
TAM = 250.0
SIN_BANQUETA = [999.0, 999.0, 999.0, 999.0]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--solo-listar", action="store_true")
    a = ap.parse_args()
    cfg = json.load(open(os.path.join(MAPA, "config_mapa.json"), encoding="utf-8"))
    lat0, lon0 = cfg["origen"]["lat"], cfg["origen"]["lon"]
    kx = 111320 * math.cos(math.radians(lat0))
    xy = lambda la, lo: ((lo - lon0) * kx, -(la - lat0) * 110574)
    anchos = cfg["calles"]["anchos"]
    carril = cfg["calles"]["ancho_carril"]

    mons = json.load(open(os.path.join(MAPA, "monumentos", "monumentos.json"), encoding="utf-8"))["monumentos"]
    pedidas = {}  # id OSM -> id del monumento
    anchos_losa = {}  # id del monumento -> {tipo: ancho} bajo la losa ("ancho_vias_m")
    for m in mons:
        anchos_losa[m["id"]] = m.get("losa", {}).get("ancho_vias_m", {})
        for w in m.get("losa", {}).get("vias_osm", []):
            pedidas[int(w)] = m["id"]
    if not pedidas:
        print("tunel_losa: ningún monumento con losa.vias_osm")
        return

    vias = {}
    for ruta in sorted(glob.glob(os.path.join(MAPA, "osm", "t_*.json"))):
        if len(vias) == len(pedidas):
            break
        try:
            els = json.load(open(ruta, encoding="utf-8"))["elements"]
        except (OSError, ValueError, KeyError):
            continue
        for el in els:
            if el.get("type") == "way" and el["id"] in pedidas and el["id"] not in vias and "geometry" in el:
                vias[el["id"]] = el
    faltan = sorted(set(pedidas) - set(vias))
    if faltan:
        print("tunel_losa: AVISO, no están en mapa/osm: %s" % faltan)

    tramos = {}  # (i, j) -> [tramo]
    for wid, el in sorted(vias.items()):
        t = el.get("tags", {})
        pts = [xy(p["lat"], p["lon"]) for p in el["geometry"]]
        tipo = t.get("highway", "primary")
        base = anchos.get(tipo, 6)
        carriles = float(t.get("lanes", "1" if tipo == "busway" else "0") or 0)
        if tipo == "busway":
            base = 6
        ancho = max(base * 0.6, carriles * carril) if carriles else base
        ancho = float(anchos_losa[pedidas[wid]].get(tipo, ancho))
        o = t.get("oneway", "")
        sentido = 1 if o in ("yes", "1", "true") else (-1 if o == "-1" else 0)
        for (x0, z0), (x1, z1) in zip(pts, pts[1:]):
            mx, mz = (x0 + x1) / 2, (z0 + z1) / 2
            tramo = {"t": tipo, "w": round(ancho, 1), "s": [round(x0, 2), round(z0, 2), round(x1, 2), round(z1, 2)],
                     "r": SIN_BANQUETA, "losa": pedidas[wid]}
            if sentido:
                tramo["o"] = sentido
            if t.get("name") or t.get("ref"):
                tramo["n"] = t.get("name") or t.get("ref")
            tramos.setdefault((math.floor(mx / TAM), math.floor(mz / TAM)), []).append(tramo)

    for (i, j), nuevos in sorted(tramos.items()):
        ruta = os.path.join(MAPA, "intermedio", "c_%d_%d.json" % (i, j))
        print("tunel_losa: c_%d_%d: %d tramos (%s)" % (i, j, len(nuevos),
              ", ".join(sorted({n.get("n", n["t"]) for n in nuevos}))))
        if a.solo_listar:
            continue
        if not os.path.exists(ruta):
            print("tunel_losa: AVISO, no existe %s (¿mapa sin generar ahí?)" % ruta)
            continue
        d = json.load(open(ruta, encoding="utf-8"))
        puntas = {tuple(n["s"]) for n in nuevos} | {tuple(n["s"][2:] + n["s"][:2]) for n in nuevos}
        cerca = lambda s: any(max(abs(s[k] - p[k]) for k in range(4)) < 0.5 for p in puntas)
        antes = len(d["calles"])
        d["calles"] = [c for c in d["calles"] if "losa" not in c and not cerca(c["s"])]
        quitados = antes - len(d["calles"])
        d["calles"].extend(nuevos)
        tmp = ruta + ".tmp"
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump(d, f, ensure_ascii=False, separators=(",", ":"))
        os.replace(tmp, ruta)
        if quitados:
            print("tunel_losa:   (se repusieron %d tramos de una corrida anterior)" % quitados)

    if not a.solo_listar:
        for m in mons:
            if m.get("losa", {}).get("entorno"):
                entorno.ajustar(m, cfg, a.solo_listar)


if __name__ == "__main__":
    main()
