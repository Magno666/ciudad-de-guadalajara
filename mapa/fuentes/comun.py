"""Utilidades compartidas por las capas de datos abiertos (mapa/fuentes/*).

Las capas no dependen de Godot ni del juego: se guardan en WGS84 (lat/lon),
repartidas en mosaicos XYZ estándar (Web Mercator, zoom de config_fuentes.json),
para que sirvan en cualquier otro proyecto (QGIS, web, otro motor). Solo el
gancho del importador (mapa/importar_osm.py) las proyecta a metros del juego.
"""
import json, math, os, sys, time, urllib.request

AQUI = os.path.dirname(os.path.abspath(__file__))
MAPA = os.path.dirname(AQUI)
CFG = json.load(open(os.path.join(AQUI, "config_fuentes.json")))
USER_AGENT = CFG["user_agent"]
ZOOM = CFG["zoom_mosaicos"]
BBOX = CFG["zmg_bbox"]  # [lat_min, lon_min, lat_max, lon_max]


def en_bbox(lat, lon, bbox=BBOX):
    return bbox[0] <= lat <= bbox[2] and bbox[1] <= lon <= bbox[3]


def mosaico(lat, lon, z=ZOOM):
    """(x, y) del mosaico XYZ (Web Mercator) que contiene el punto."""
    n = 2 ** z
    s = math.sin(math.radians(lat))
    x = int((lon + 180.0) / 360.0 * n)
    y = int((0.5 - math.log((1 + s) / (1 - s)) / (4 * math.pi)) * n)
    return x, y


def limites_mosaico(x, y, z=ZOOM):
    """(lat_min, lon_min, lat_max, lon_max) del mosaico XYZ."""
    n = 2 ** z
    lat = lambda yy: math.degrees(math.atan(math.sinh(math.pi * (1 - 2 * yy / n))))
    return lat(y + 1), x / n * 360.0 - 180.0, lat(y), (x + 1) / n * 360.0 - 180.0


def mosaicos_en(lat_min, lon_min, lat_max, lon_max, z=ZOOM):
    x0, y1 = mosaico(lat_min, lon_min, z)
    x1, y0 = mosaico(lat_max, lon_max, z)
    return [(x, y) for x in range(x0, x1 + 1) for y in range(y0, y1 + 1)]


def nombre_mosaico(x, y, ext, z=ZOOM):
    return f"z{z}_{x}_{y}.{ext}"


def bajar(url, destino, intentos=4):
    """Baja url a destino (atómico: .tmp y luego rename). Si ya existe, no hace nada."""
    if os.path.exists(destino):
        return destino
    os.makedirs(os.path.dirname(destino), exist_ok=True)
    for k in range(intentos):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
            with urllib.request.urlopen(req, timeout=300) as r, open(destino + ".tmp", "wb") as f:
                while True:
                    b = r.read(1 << 20)
                    if not b:
                        break
                    f.write(b)
            os.replace(destino + ".tmp", destino)
            return destino
        except Exception as e:
            print(f"  {url}: {e}; reintento {k + 1}", file=sys.stderr)
            time.sleep(10 * (k + 1))
    sys.exit(f"No se pudo bajar {url}")


def abrir_url(url):
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    return urllib.request.urlopen(req, timeout=300)


class Proyeccion:
    """lat/lon -> metros locales del juego (misma cuenta que importar_osm.py:
    +X = este, -Z = norte, origen en config_mapa.json)."""

    def __init__(self, lat0, lon0):
        self.lat0, self.lon0 = lat0, lon0
        self.m_lat = 110574.0
        self.m_lon = 111320.0 * math.cos(math.radians(lat0))

    def a_metros(self, lat, lon):
        return ((lon - self.lon0) * self.m_lon, -(lat - self.lat0) * self.m_lat)

    def a_latlon(self, x, z):
        return (self.lat0 - z / self.m_lat, self.lon0 + x / self.m_lon)


def escribir_indice(carpeta, datos):
    with open(os.path.join(carpeta, "indice.json"), "w") as f:
        json.dump(datos, f, ensure_ascii=False, indent=1)
