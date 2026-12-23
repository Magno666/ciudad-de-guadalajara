#!/usr/bin/env python3
"""Capa de zonas: colonia, código postal y municipio por rejilla (~50 m).

Uso:
  python3 mapa/fuentes/colonias.py bajar      # lugares de OSM (place=*, admin_level 9-10)
  python3 mapa/fuentes/colonias.py procesar   # -> mapa/fuentes/colonias/capa/z14_X_Y.csv

Fuentes:
  - DENUE (INEGI): cada negocio trae su asentamiento (colonia), CP y municipio. Son
    datos de ZONA, no del negocio. Se toma de la capa limpia mapa/fuentes/denue/capa.
  - OpenStreetMap: place=neighbourhood/suburb/quarter (puntos o áreas) y límites
    admin_level 9-10 (en GDL casi no hay). Solo de respaldo donde el DENUE no llega.

Cada celda de la rejilla (paso en grados de config_fuentes.json, ~50 m) toma por
voto ponderado de los k negocios más cercanos (a menos de radio_m) la terna
(colonia, CP, municipio) dominante; así un negocio mal ubicado no mancha la zona.
"""
import argparse, csv, json, math, os, shutil, sys, time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import comun, denue

CARPETA = os.path.join(comun.AQUI, "colonias")
CRUDO = os.path.join(CARPETA, "crudo")
CAPA = os.path.join(CARPETA, "capa")
C = comun.CFG["colonias"]
CAMPOS = ["lat", "lon", "colonia", "cp", "municipio", "fuente", "votos"]
M_LAT = 110574.0


def bajar():
    destino = os.path.join(CRUDO, "osm_lugares.json")
    if os.path.exists(destino):
        return
    b = comun.BBOX
    caja = f"{b[0]},{b[1]},{b[2]},{b[3]}"
    q = f"""[out:json][timeout:150];
(node["place"~"^(neighbourhood|suburb|quarter)$"]({caja});
 way["place"~"^(neighbourhood|suburb|quarter)$"]({caja});
 relation["boundary"="administrative"]["admin_level"~"^(9|10)$"]({caja}););
out tags center;"""
    import urllib.parse
    url = "https://overpass-api.de/api/interpreter?" + urllib.parse.urlencode({"data": q})
    comun.bajar(url, destino)
    print(f"OSM: {len(json.load(open(destino))['elements'])} lugares")


def lugares_osm():
    ruta = os.path.join(CRUDO, "osm_lugares.json")
    if not os.path.exists(ruta):
        return []
    sal = []
    for e in json.load(open(ruta))["elements"]:
        t = e.get("tags", {})
        lat = e.get("lat", e.get("center", {}).get("lat"))
        lon = e.get("lon", e.get("center", {}).get("lon"))
        if lat is not None and t.get("name"):
            sal.append((lat, lon, t["name"]))
    return sal


def procesar():
    paso = C["paso_grados"]
    radio, k = C["radio_m"], C["vecinos"]
    m_lon = 111320.0 * math.cos(math.radians((comun.BBOX[0] + comun.BBOX[2]) / 2))
    # negocios en una rejilla gruesa (celda = radio) para buscar vecinos rápido
    gruesa, n = {}, 0
    b = comun.BBOX
    for d in denue.leer_capa(*b):
        if not d["colonia"]:
            continue
        x, z = float(d["lon"]) * m_lon, float(d["lat"]) * M_LAT
        gruesa.setdefault((math.floor(x / radio), math.floor(z / radio)), []).append(
            (x, z, (d["colonia"], d["cp"], d["municipio"])))
        n += 1
    print(f"{n:,} negocios con colonia")
    osm = [(lon * m_lon, lat * M_LAT, nombre) for lat, lon, nombre in lugares_osm()]
    celdas = set()
    for (gi, gj) in gruesa:  # solo celdas a menos de `radio` de algún negocio
        x0, x1 = gi * radio, (gi + 1) * radio
        z0, z1 = gj * radio, (gj + 1) * radio
        for i in range(math.floor((x0 - radio) / m_lon / paso), math.floor((x1 + radio) / m_lon / paso) + 1):
            for j in range(math.floor((z0 - radio) / M_LAT / paso), math.floor((z1 + radio) / M_LAT / paso) + 1):
                celdas.add((i, j))
    por_mosaico, cuenta = {}, {"denue": 0, "osm": 0}
    for i, j in sorted(celdas):
        lon, lat = (i + 0.5) * paso, (j + 0.5) * paso
        if not comun.en_bbox(lat, lon):
            continue
        x, z = lon * m_lon, lat * M_LAT
        gi, gj = math.floor(x / radio), math.floor(z / radio)
        cerca = []
        for di in (-1, 0, 1):
            for dj in (-1, 0, 1):
                for px, pz, terna in gruesa.get((gi + di, gj + dj), ()):
                    dd = math.hypot(px - x, pz - z)
                    if dd <= radio:
                        cerca.append((dd, terna))
        fila = None
        if cerca:
            cerca.sort()
            votos = {}
            for dd, terna in cerca[:k]:
                votos[terna] = votos.get(terna, 0.0) + 1.0 / (dd + C["suavizado_m"])
            terna = max(votos, key=lambda t: (votos[t], t))
            fila = {"colonia": terna[0], "cp": terna[1], "municipio": terna[2], "fuente": "denue",
                    "votos": min(k, len(cerca))}
        if fila is None:
            continue
        fila.update(lat=f"{lat:.6f}", lon=f"{lon:.6f}")
        cuenta[fila["fuente"]] += 1
        por_mosaico.setdefault(comun.mosaico(lat, lon), []).append(fila)
    # Respaldo de OSM: celdas sin DENUE a menos de osm_radio_m de un lugar con nombre.
    if osm:
        ya = set()
        for filas in por_mosaico.values():
            for f in filas:
                ya.add((math.floor(float(f["lon"]) / paso), math.floor(float(f["lat"]) / paso)))
        r = C["osm_radio_m"]
        for ox, oz, nombre in osm:
            for i in range(math.floor((ox - r) / m_lon / paso), math.floor((ox + r) / m_lon / paso) + 1):
                for j in range(math.floor((oz - r) / M_LAT / paso), math.floor((oz + r) / M_LAT / paso) + 1):
                    if (i, j) in ya:
                        continue
                    lon, lat = (i + 0.5) * paso, (j + 0.5) * paso
                    if math.hypot(lon * m_lon - ox, lat * M_LAT - oz) > r or not comun.en_bbox(lat, lon):
                        continue
                    ya.add((i, j))
                    cuenta["osm"] += 1
                    por_mosaico.setdefault(comun.mosaico(lat, lon), []).append(
                        {"lat": f"{lat:.6f}", "lon": f"{lon:.6f}", "colonia": nombre, "cp": "", "municipio": "",
                         "fuente": "osm", "votos": 0})
    tmp = CAPA + ".nuevo"
    shutil.rmtree(tmp, ignore_errors=True)
    os.makedirs(tmp)
    for (x, y), filas in sorted(por_mosaico.items()):
        filas.sort(key=lambda f: (f["lat"], f["lon"]))
        with open(os.path.join(tmp, comun.nombre_mosaico(x, y, "csv")), "w", newline="") as f:
            w = csv.DictWriter(f, fieldnames=CAMPOS)
            w.writeheader()
            w.writerows(filas)
    comun.escribir_indice(tmp, {
        "capa": "colonias", "formato": "CSV (UTF-8) por mosaico XYZ; un renglón por celda de la rejilla",
        "rejilla": {"paso_grados": paso, "celda": "i = floor(lon / paso), j = floor(lat / paso); lat/lon = centro"},
        "zoom": comun.ZOOM, "campos": CAMPOS, "celdas": cuenta, "voto": {k2: C[k2] for k2 in ("radio_m", "vecinos", "suavizado_m")},
        "atribucion": [comun.CFG["denue"]["atribucion"], "Lugares: © colaboradores de OpenStreetMap, ODbL 1.0"],
        "generado": time.strftime("%Y-%m-%d"), "mosaicos": sorted(f"{x}_{y}" for x, y in por_mosaico)})
    shutil.rmtree(CAPA, ignore_errors=True)
    os.replace(tmp, CAPA)
    print(f"Colonias: {sum(cuenta.values()):,} celdas ({cuenta})")


# ---------------------------------------------------------------- consulta (importador)
class Consulta:
    """Busca la zona de un punto (lat, lon): carga los mosaicos que hagan falta."""

    def __init__(self):
        self.paso = C["paso_grados"]
        self.mosaicos = {}

    def zona(self, lat, lon):
        m = comun.mosaico(lat, lon)
        if m not in self.mosaicos:
            dic = {}
            ruta = os.path.join(CAPA, comun.nombre_mosaico(*m, "csv"))
            if os.path.exists(ruta):
                with open(ruta, newline="") as f:
                    for d in csv.DictReader(f):
                        dic[(math.floor(float(d["lon"]) / self.paso), math.floor(float(d["lat"]) / self.paso))] = \
                            (d["colonia"], d["cp"], d["municipio"])
            if len(self.mosaicos) > 64:
                self.mosaicos.clear()
            self.mosaicos[m] = dic
        return self.mosaicos[m].get((math.floor(lon / self.paso), math.floor(lat / self.paso)))


def hay_capa():
    return os.path.exists(os.path.join(CAPA, "indice.json"))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("accion", choices=["bajar", "procesar"])
    a = ap.parse_args()
    bajar() if a.accion == "bajar" else procesar()


if __name__ == "__main__":
    main()
