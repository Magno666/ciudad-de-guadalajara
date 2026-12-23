#!/usr/bin/env python3
"""Plazas que faltaban en mapa/intermedio (corre después de importar_osm.py).

Las descargas de Overpass de mapa/osm/ (t_*.json / p_*.json) solo traen WAYS: las
plazas mapeadas en OSM como RELACIÓN (multipolígono) no llegaban al mapa y salían
como pasto con edificios de relleno encima: Plaza Tapatía, Paseo Degollado, Paseo
Hospicio, Plaza de la Liberación, Plaza de Armas, Rotonda, Plaza de la Reforma…
Este script las toma del extracto mapa/osm/zmg.osm.pbf y, en cada cuadro de
mapa/intermedio que tocan:
  - agrega su anillo exterior a "areas" como "plaza" (highway=pedestrian,
    place=square, o un parque que se llama "Plaza …") o "parque";
  - cambia a "plaza" los parques (ways) que se llaman "Plaza …" (Plaza
    Guadalajara, Plaza Universidad, Plaza Fundadores…: en la realidad son de
    cantera, no de pasto);
  - quita los edificios de RELLENO (ids "g…", rellenar_manzanas.py) cuyo centro
    cae en una plaza.
Es idempotente: lo agregado lleva "rel" y se repone en cada corrida.
generar_cuadros.gd dibuja los parques un poco arriba de las plazas, así que los
jardines dentro de una plaza se ven.

Uso: python3 -I mapa/plazas_relaciones.py [--pbf mapa/osm/zmg.osm.pbf] [--solo-listar]
Necesita osmium-tool. Datos © colaboradores de OpenStreetMap, ODbL.
"""
import argparse, glob, json, math, os, re, subprocess, tempfile

MAPA = os.path.dirname(os.path.abspath(__file__))
TAM = 250.0
ES_PLAZA = re.compile(r"^(Plaza|Plazoleta|Explanada|Paseo|Andador|Atrio)\b", re.I)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--pbf", default=os.path.join(MAPA, "osm", "zmg.osm.pbf"))
    ap.add_argument("--solo-listar", action="store_true")
    a = ap.parse_args()
    cfg = json.load(open(os.path.join(MAPA, "config_mapa.json"), encoding="utf-8"))
    lat0, lon0 = cfg["origen"]["lat"], cfg["origen"]["lon"]
    kx = 111320 * math.cos(math.radians(lat0))
    xy = lambda lo, la: (round((lo - lon0) * kx, 2), round(-(la - lat0) * 110574, 2))
    cuadros = {}
    for r in glob.glob(os.path.join(MAPA, "intermedio", "c_*_*.json")):
        i, j = map(int, os.path.basename(r)[2:-5].split("_"))
        cuadros[(i, j)] = r
    if not cuadros:
        print("No hay mapa/intermedio")
        return
    xs = [k[0] for k in cuadros]
    zs = [k[1] for k in cuadros]
    lo0, lo1 = lon0 + min(xs) * TAM / kx, lon0 + (max(xs) + 1) * TAM / kx
    la0, la1 = lat0 - (max(zs) + 1) * TAM / 110574, lat0 - min(zs) * TAM / 110574
    rel, nombres_way = [], {}
    with tempfile.TemporaryDirectory() as tmp:
        subprocess.run(["osmium", "extract", "-b", "%f,%f,%f,%f" % (lo0, la0, lo1, la1), a.pbf, "-o", tmp + "/z.pbf",
                        "--overwrite"], check=True, capture_output=True)
        subprocess.run(["osmium", "tags-filter", tmp + "/z.pbf", "wr/highway=pedestrian", "wr/place=square",
                        "wr/leisure=park", "-o", tmp + "/f.pbf", "--overwrite"], check=True, capture_output=True)
        subprocess.run(["osmium", "export", tmp + "/f.pbf", "-f", "geojsonseq", "-o", tmp + "/f.geojsonseq",
                        "--overwrite", "--add-unique-id=type_id", "--geometry-types=polygon"], check=True,
                       capture_output=True)
        for linea in open(tmp + "/f.geojsonseq", encoding="utf-8"):
            linea = linea.strip("\x1e\n")
            if not linea:
                continue
            f = json.loads(linea)
            p, g = f["properties"], f["geometry"]
            n = int(f["id"][1:])
            es_rel = n % 2 == 1
            nombre = p.get("name", "")
            plaza = (p.get("highway") == "pedestrian" or p.get("place") == "square" or bool(ES_PLAZA.match(nombre)))
            pols = [g["coordinates"]] if g["type"] == "Polygon" else g["coordinates"]
            anillos = [[xy(lo, la) for lo, la in pol[0][:-1]] for pol in pols]
            if es_rel:
                rel.append({"id": "relation/%d" % (n // 2), "nombre": nombre, "t": "plaza" if plaza else "parque",
                            "anillos": anillos})
            elif plaza and p.get("leisure") == "park":
                for an in anillos:
                    nombres_way[tuple(an[0])] = (nombre, an)
    print("%d relaciones de plaza/parque; %d parques que se llaman Plaza" % (len(rel), len(nombres_way)))
    if a.solo_listar:
        for r in rel:
            print("  ", r["id"], r["t"], r["nombre"])
        return
    cambios = {"plazas": 0, "parques": 0, "parque_a_plaza": 0, "relleno_fuera": 0, "cuadros": 0}
    todos = [(r, an) for r in rel for an in r["anillos"]]
    objetivo = set()
    for an in [an for _, an in todos] + [an for _, an in nombres_way.values()]:
        for i in range(math.floor(min(q[0] for q in an) / TAM), math.floor(max(q[0] for q in an) / TAM) + 1):
            for j in range(math.floor(min(q[1] for q in an) / TAM), math.floor(max(q[1] for q in an) / TAM) + 1):
                objetivo.add((i, j))
    for (i, j), ruta in sorted(cuadros.items()):
        if (i, j) not in objetivo:
            continue
        x0, z0, x1, z1 = i * TAM, j * TAM, (i + 1) * TAM, (j + 1) * TAM
        aqui = [(r, an) for r, an in todos if max(q[0] for q in an) >= x0 and min(q[0] for q in an) <= x1
                and max(q[1] for q in an) >= z0 and min(q[1] for q in an) <= z1]
        d = json.load(open(ruta, encoding="utf-8"))
        antes = json.dumps(d, sort_keys=True)
        d["areas"] = [ar for ar in d["areas"] if "rel" not in ar]
        for ar in d["areas"]:
            if ar["t"] == "parque" and ar["p"] and tuple(ar["p"][0]) in nombres_way:
                ar["t"] = "plaza"
                cambios["parque_a_plaza"] += 1
        # relaciones al principio: los parques (jardines) de adentro se dibujan encima
        nuevas = [{"t": r["t"], "p": [list(q) for q in an], "rel": r["id"]} for r, an in aqui]
        d["areas"] = nuevas + d["areas"]
        plazas = [ar["p"] for ar in d["areas"] if ar["t"] == "plaza"]
        quedan = []
        for e in d["edificios"]:
            if str(e.get("id", "")).startswith("g"):
                c = (sum(q[0] for q in e["p"]) / len(e["p"]), sum(q[1] for q in e["p"]) / len(e["p"]))
                if any(dentro(c, pl) for pl in plazas):
                    cambios["relleno_fuera"] += 1
                    continue
            quedan.append(e)
        d["edificios"] = quedan
        if json.dumps(d, sort_keys=True) != antes:
            cambios["cuadros"] += 1
            cambios["plazas"] += sum(1 for n_ in nuevas if n_["t"] == "plaza")
            cambios["parques"] += sum(1 for n_ in nuevas if n_["t"] == "parque")
            if os.environ.get("RESPALDO"):
                import shutil
                os.makedirs(os.environ["RESPALDO"], exist_ok=True)
                shutil.copy2(ruta, os.path.join(os.environ["RESPALDO"], os.path.basename(ruta)))
            tmp = ruta + ".tmp"
            with open(tmp, "w", encoding="utf-8") as f:
                json.dump(d, f, ensure_ascii=False, separators=(",", ":"))
            os.replace(tmp, ruta)
            print("  c_%d_%d" % (i, j))
    print(cambios)


def dentro(q, p):
    x, z = q
    c = False
    for k in range(len(p)):
        a, b = p[k], p[k - 1]
        if (a[1] > z) != (b[1] > z) and x < (b[0] - a[0]) * (z - a[1]) / (b[1] - a[1]) + a[0]:
            c = not c
    return c


if __name__ == "__main__":
    main()
