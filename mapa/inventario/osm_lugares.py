#!/usr/bin/env python3
"""Índice de lugares con nombre del pbf local (mapa/osm/zmg.osm.pbf) para
cruzar el inventario de Wikipedia/Wikidata (docs/inventario_gdl.md).

Escribe un JSON con {osm, nombre, tags clave, lat, lon, area_m2, km}: centroide
de cada objeto con name y alguna etiqueta de lugar (turismo, historia, culto,
parques, plazas, bibliotecas, puentes, vías...). Coordenadas en grados;
`x`, `z` en metros locales como mapa/importar_osm.py (origen = Catedral).

Uso: python3 -I mapa/inventario/osm_lugares.py [--pbf ruta] --salida ruta.json
Necesita osmium. Datos © colaboradores de OpenStreetMap (ODbL).
"""
import argparse, json, math, os, subprocess, tempfile

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CFG = json.load(open(os.path.join(RAIZ, "config_mapa.json")))
LAT0, LON0 = CFG["origen"]["lat"], CFG["origen"]["lon"]
M_LAT = 110574.0
M_LON = 111320.0 * math.cos(math.radians(LAT0))
FILTROS = ["nwr/tourism", "nwr/historic", "nwr/memorial", "nwr/artwork_type",
           "nwr/amenity=place_of_worship,library,theatre,arts_centre,marketplace,fountain,"
           "grave_yard,hospital,university,college,townhall,cinema,planetarium,community_centre,"
           "public_building,courthouse,clock,bus_station",
           "nwr/leisure=park,stadium,garden,nature_reserve,sports_centre,water_park",
           "nwr/place=square,neighbourhood,quarter,suburb", "nwr/landuse=cemetery,religious",
           "nwr/man_made=tower,bridge,water_tower,obelisk",
           "nwr/building=cathedral,church,chapel,stadium,train_station,government,museum,public,university",
           "nwr/railway=station,halt", "w/bridge", "nwr/natural=wood,valley,cliff,peak,gorge",
           "nwr/office=government", "nwr/aeroway=aerodrome", "w/highway=pedestrian"]
CLAVES = ("tourism", "historic", "memorial", "artwork_type", "amenity", "leisure", "place",
          "landuse", "man_made", "building", "railway", "bridge", "natural", "office",
          "aeroway", "highway", "religion", "denomination", "operator", "wikidata",
          "wikipedia", "alt_name", "old_name", "official_name", "heritage")


def a_metros(lat, lon):
    return ((lon - LON0) * M_LON, -(lat - LAT0) * M_LAT)


def anillo(coords):
    """Centroide y área (m²) de un anillo en grados."""
    pts = [a_metros(la, lo) for lo, la in coords]
    a = cx = cz = 0.0
    for (x1, z1), (x2, z2) in zip(pts, pts[1:] + pts[:1]):
        c = x1 * z2 - x2 * z1
        a += c; cx += (x1 + x2) * c; cz += (z1 + z2) * c
    if abs(a) < 1e-6:
        return sum(p[0] for p in pts) / len(pts), sum(p[1] for p in pts) / len(pts), 0.0
    return cx / (3 * a), cz / (3 * a), abs(a) / 2


def centro(g):
    t, c = g["type"], g["coordinates"]
    if t == "Point":
        x, z = a_metros(c[1], c[0]); return x, z, 0.0, 0.0
    if t == "LineString":
        pts = [a_metros(la, lo) for lo, la in c]
        largo = sum(math.dist(p, q) for p, q in zip(pts, pts[1:]))
        m = pts[len(pts) // 2]; return m[0], m[1], 0.0, largo
    polis = [c] if t == "Polygon" else c
    mejor = max((anillo(p[0]) for p in polis), key=lambda r: r[2])
    area = sum(anillo(p[0])[2] for p in polis)
    return mejor[0], mejor[1], area, 0.0


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--pbf", default=os.path.join(RAIZ, "osm", "zmg.osm.pbf"))
    ap.add_argument("--salida", required=True)
    a = ap.parse_args()
    with tempfile.TemporaryDirectory() as tmp:
        f = os.path.join(tmp, "f.pbf"); js = os.path.join(tmp, "f.geojsonseq")
        subprocess.run(["osmium", "tags-filter", a.pbf] + FILTROS + ["-o", f, "--overwrite"], check=True)
        subprocess.run(["osmium", "export", f, "-f", "geojsonseq", "-o", js, "--overwrite",
                        "-a", "type,id"], check=True, stderr=subprocess.DEVNULL)
        sal = {}
        for linea in open(js, encoding="utf-8"):
            o = json.loads(linea.strip("\x1e\n"))
            p = o["properties"]
            if not p.get("name"):
                continue
            x, z, area, largo = centro(o["geometry"])
            lat = LAT0 - z / M_LAT; lon = LON0 + x / M_LON
            oid = f"{p['@type']}/{p['@id']}"
            if oid in sal and sal[oid]["area_m2"] >= area:
                continue  # osmium exporta una way cerrada como área y como línea
            sal[oid] = ({"osm": oid, "nombre": p["name"],
                        "tags": {k: p[k] for k in CLAVES if k in p},
                        "lat": round(lat, 6), "lon": round(lon, 6), "x": round(x, 1), "z": round(z, 1),
                        "km": round(math.hypot(x, z) / 1000, 2), "area_m2": round(area), "largo_m": round(largo)})
    sal = sorted(sal.values(), key=lambda o: (o["km"], o["osm"]))
    json.dump(sal, open(a.salida, "w"), ensure_ascii=False, indent=0)
    print(len(sal), "lugares con nombre")


main()
