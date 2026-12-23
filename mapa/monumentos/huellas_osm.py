#!/usr/bin/env python3
"""Completa mapa/monumentos/monumentos.json con datos de OpenStreetMap.

Para cada monumento toma sus ids de OSM ("osm": ["way/89819878", ...]) del
extracto local mapa/osm/zmg.osm.pbf (sin preguntarle a Overpass) y escribe:
  - "exclusion": anillo exterior de cada huella, en metros REALES (origen =
    Catedral, x = este, z = sur; la misma proyección de importar_osm.py).
    Más los de "exclusion_manual" (metros reales, a mano).
  - "plazas": anillos de "plazas_osm" + "plazas_manual" (metros reales): ahí solo
    se quitan los edificios de RELLENO (ids "g…", mapa/rellenar_manzanas.py), que
    llenaban plazas; los de OSM (el kiosco) y los árboles se quedan.
  - "lat", "lon": WGS84 del ancla ("x", "z", en metros, se ponen a mano).
Uso: python3 -I mapa/monumentos/huellas_osm.py [--pbf mapa/osm/zmg.osm.pbf]
Necesita osmium-tool. Datos © colaboradores de OpenStreetMap, ODbL.
"""
import argparse, json, math, os, subprocess, tempfile

AQUI = os.path.dirname(os.path.abspath(__file__))
MAPA = os.path.dirname(AQUI)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--pbf", default=os.path.join(MAPA, "osm", "zmg.osm.pbf"))
    a = ap.parse_args()
    ruta = os.path.join(AQUI, "monumentos.json")
    datos = json.load(open(ruta, encoding="utf-8"))
    cfg = json.load(open(os.path.join(MAPA, "config_mapa.json"), encoding="utf-8"))
    lat0, lon0 = cfg["origen"]["lat"], cfg["origen"]["lon"]
    kx = 111320 * math.cos(math.radians(lat0))
    kz = 110574
    ids = sorted({i for m in datos["monumentos"] for i in m.get("osm", []) + m.get("plazas_osm", [])})
    tmp = tempfile.mkdtemp()
    sel, geo = os.path.join(tmp, "sel.pbf"), os.path.join(tmp, "sel.geojsonseq")
    subprocess.run(["osmium", "getid", "-r", "--overwrite", a.pbf, "-o", sel]
                   + [i[0] + i.split("/")[1] for i in ids], check=True)
    subprocess.run(["osmium", "export", "--overwrite", "-a", "type,id", "-f", "geojsonseq", sel, "-o", geo], check=True)
    anillos = {}
    for linea in open(geo, encoding="utf-8"):
        linea = linea.strip().lstrip("\x1e")
        if not linea:
            continue
        f = json.loads(linea)
        g, p = f["geometry"], f["properties"]
        if g["type"] not in ("Polygon", "MultiPolygon"):
            continue
        pols = [g["coordinates"]] if g["type"] == "Polygon" else g["coordinates"]
        anillos[f"{p['@type']}/{p['@id']}"] = [
            [[round((lo - lon0) * kx, 1), round(-(la - lat0) * kz, 1)] for lo, la in pol[0][:-1]] for pol in pols]
    for m in datos["monumentos"]:
        m["lat"] = round(lat0 - m["z"] / kz, 7)
        m["lon"] = round(lon0 + m["x"] / kx, 7)
        exc = []
        for i in m.get("osm", []):
            if i not in anillos:
                print("Aviso: %s (%s) no está en el extracto" % (i, m["id"]))
                continue
            exc.extend(anillos[i])
        exc.extend(m.get("exclusion_manual", []))  # a mano (p. ej. la losa de la Plaza Tapatía)
        if exc:
            m["exclusion"] = exc
        pla = []
        for i in m.get("plazas_osm", []):
            if i in anillos:
                pla.extend(anillos[i])
            else:
                print("Aviso: plaza %s (%s) no está en el extracto" % (i, m["id"]))
        pla.extend(m.get("plazas_manual", []))
        if pla:
            m["plazas"] = pla
    with open(ruta, "w", encoding="utf-8") as f:
        json.dump(datos, f, ensure_ascii=False, indent=1)
    print("%d monumentos, %d huellas de OSM" % (len(datos["monumentos"]), len(anillos)))


if __name__ == "__main__":
    main()
