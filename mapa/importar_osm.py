#!/usr/bin/env python3
"""Importa la ZMG desde OpenStreetMap por anillos alrededor del Centro.

Uso:  python3 mapa/importar_osm.py --radio-km 1.5

1. Baja de Overpass los tiles (cuadros de 2 km) que tocan el círculo del radio.
   Se guardan en mapa/osm/ (caché; no se vuelven a bajar).
2. Proyecta todo a metros locales (origen = Catedral; +X = este, -Z = norte).
3. Reparte calles, áreas y edificios en cuadros de 250 m -> mapa/intermedio/.
   Se procesa por sectores (los mismos tiles de 2 km) con un halo de 200 m, así
   la RAM no crece con el radio. Cada cosa es del sector donde cae su centro.
Luego: godot --headless --script res://scripts/herramientas/generar_cuadros.gd

Datos © colaboradores de OpenStreetMap, licencia ODbL.
"""
import argparse, hashlib, json, math, os, shutil, sys, time, urllib.error, urllib.parse, urllib.request, zlib

import desnivel  # pasos a desnivel: puentes, deprimidos y túneles (mapa/desnivel.py)

RAIZ = os.path.dirname(os.path.abspath(__file__))
CFG = json.load(open(os.path.join(RAIZ, "config_mapa.json")))
DESNIVEL = CFG.get("desnivel", {})  # pasos a desnivel (mapa/desnivel.py, docs/pasos_desnivel.md)
LAT0, LON0 = CFG["origen"]["lat"], CFG["origen"]["lon"]
M_LAT = 110574.0
M_LON = 111320.0 * math.cos(math.radians(LAT0))
TILE = CFG["tamano_tile_descarga_m"]
CUADRO = CFG["tamano_cuadro_m"]
# Servidores públicos de Overpass (espejos); se alternan si uno falla.
OVERPASS = ["https://overpass-api.de/api/interpreter",
            "https://overpass.kumi.systems/api/interpreter",
            "https://overpass.private.coffee/api/interpreter"]


def a_metros(lat, lon):
    return ((lon - LON0) * M_LON, -(lat - LAT0) * M_LAT)  # (x, z)


def a_latlon(x, z):
    return (LAT0 - z / M_LAT, LON0 + x / M_LON)


def tiles_en_radio(radio_m):
    n = math.ceil(radio_m / TILE) + 1
    for i in range(-n, n):
        for j in range(-n, n):
            # distancia del origen al punto más cercano del tile
            dx = max(i * TILE - 0, 0, 0 - (i + 1) * TILE)
            dz = max(j * TILE - 0, 0, 0 - (j + 1) * TILE)
            if math.hypot(dx, dz) <= radio_m:
                yield i, j


class Region:
    """Dónde va el mapa: el círculo del radio (si hay) recortado al polígono
    (si hay; p. ej. mapa/zmg_limite.json, los 10 municipios de la ZMG)."""

    def __init__(self, radio=None, poligono=None):
        self.radio = radio if radio else math.inf
        self.ruta = poligono
        self.anillos = []  # [(xmin, zmin, xmax, zmax, pts)]
        if poligono:
            for mu in json.load(open(poligono))["municipios"]:
                for a in mu["anillos"]:
                    xs = [q[0] for q in a]; zs = [q[1] for q in a]
                    self.anillos.append((min(xs), min(zs), max(xs), max(zs), a))

    def en_poligono(self, x, z):
        if not self.anillos:
            return True
        import rellenar_manzanas
        return any(x0 <= x <= x1 and z0 <= z <= z1 and rellenar_manzanas.dentro(x, z, a)
                   for x0, z0, x1, z1, a in self.anillos)

    def dentro(self, x, z):
        return math.hypot(x, z) <= self.radio and self.en_poligono(x, z)

    def _muestras(self, x0, z0, x1, z1, n=9):
        return [(x0 + (x1 - x0) * u / (n - 1), z0 + (z1 - z0) * v / (n - 1)) for u in range(n) for v in range(n)]

    def toca_rect(self, x0, z0, x1, z1):
        dx = max(x0, 0, -x1); dz = max(z0, 0, -z1)
        if math.hypot(dx, dz) > self.radio:
            return False
        if not self.anillos:
            return True
        if any(x0 <= q[0] <= x1 and z0 <= q[1] <= z1 for *_, a in self.anillos for q in a):
            return True
        return any(self.en_poligono(x, z) for x, z in self._muestras(x0, z0, x1, z1, 5))

    def cubre_rect(self, x0, z0, x1, z1):
        """¿Todo el rectángulo está dentro? (el polígono se prueba con una rejilla
        de puntos y sin vértices del contorno exterior adentro)."""
        if max(math.hypot(x, z) for x in (x0, x1) for z in (z0, z1)) > self.radio:
            return False
        return all(self.en_poligono(x, z) for x, z in self._muestras(x0, z0, x1, z1))

    def para_ventana(self, x0, z0, x1, z1):
        """Función dentro(x, z) para una ventana: si la cubre toda, no prueba nada."""
        if self.cubre_rect(x0, z0, x1, z1):
            # el centro de una vía larga puede caer fuera de la ventana
            return lambda x, z: (x0 <= x <= x1 and z0 <= z <= z1) or self.dentro(x, z)
        return self.dentro

    def huella_ventana(self, x0, z0, x1, z1):
        if self.cubre_rect(x0, z0, x1, z1):
            return "dentro"
        return [self.radio if self.radio != math.inf else None, huella_archivo(self.ruta) if self.ruta else None]

    def tiles(self):
        if self.anillos:
            xs = [b for x0, z0, x1, z1, _ in self.anillos for b in (x0, x1)]
            zs = [b for x0, z0, x1, z1, _ in self.anillos for b in (z0, z1)]
            ri, rj = (math.floor(min(xs) / TILE), math.floor(max(xs) / TILE)), (math.floor(min(zs) / TILE), math.floor(max(zs) / TILE))
        else:
            n = math.ceil(self.radio / TILE) + 1
            ri = rj = (-n, n - 1)
        if self.radio != math.inf:
            n = math.ceil(self.radio / TILE) + 1
            ri, rj = (max(ri[0], -n), min(ri[1], n - 1)), (max(rj[0], -n), min(rj[1], n - 1))
        # del centro hacia afuera: lo urbano se baja primero
        todos = [(i, j) for i in range(ri[0], ri[1] + 1) for j in range(rj[0], rj[1] + 1)
                 if self.toca_rect(i * TILE, j * TILE, (i + 1) * TILE, (j + 1) * TILE)]
        return sorted(todos, key=lambda t: (math.hypot(t[0] + 0.5, t[1] + 0.5), t))


CASTIGO = {}  # espejo -> hora hasta la que no se le pregunta (respondió 502/503)


class TileFallido(Exception):
    pass


CONSULTA_NEGOCIOS = """[out:json][timeout:120];
(
  nwr["shop"]({bbox});
  nwr["amenity"~"^(restaurant|fast_food|pharmacy|cafe|ice_cream|veterinary|doctors|clinic|dentist|internet_cafe)$"]({bbox});
  nwr["craft"~"^(locksmith|tailor|shoemaker)$"]({bbox});
);
out tags center;"""


def ruta_tile(i, j, tipo="t"):
    return os.path.join(RAIZ, "osm", f"{tipo}_{i}_{j}.json")


def leer_tile(i, j, tipo="t"):
    with open(ruta_tile(i, j, tipo)) as f:
        return json.load(f)


def bajar_tile(i, j, tipo="t"):
    """Asegura que el tile esté en la caché (no lo deja en memoria)."""
    ruta = ruta_tile(i, j, tipo)
    if os.path.exists(ruta):
        return
    lat_n, lon_o = a_latlon(i * TILE, j * TILE)
    lat_s, lon_e = a_latlon((i + 1) * TILE, (j + 1) * TILE)
    bbox = f"{min(lat_n, lat_s)},{lon_o},{max(lat_n, lat_s)},{lon_e}"
    q = CONSULTA_NEGOCIOS.replace("{bbox}", bbox) if tipo == "p" else f"""[out:json][timeout:120];
(
  way["building"]({bbox});
  way["highway"]({bbox});
  way["leisure"~"^(park|garden|pitch|playground)$"]({bbox});
  way["landuse"~"^(grass|recreation_ground|village_green)$"]({bbox});
  way["place"="square"]({bbox});
);
out tags geom;"""
    datos = urllib.parse.urlencode({"data": q}).encode()
    js = None
    lentos = 0  # fallos con espera larga (429/504/502): a los 6 se rinde
    for intento in range(18):
        # el primer espejo que no esté castigado (si todos lo están, esperar al primero)
        ahora = time.time()
        servidor = min(OVERPASS, key=lambda u: (max(CASTIGO.get(u, 0), ahora), OVERPASS.index(u)))
        if CASTIGO.get(servidor, 0) > ahora:
            time.sleep(CASTIGO[servidor] - ahora)
        try:
            req = urllib.request.Request(servidor, data=datos, headers={"User-Agent": "karavun-mapa/0.1"})
            with urllib.request.urlopen(req, timeout=180) as r:
                js = json.load(r)
            # Si Overpass se queda sin tiempo/memoria responde 200 con un "remark"
            # de error y los datos a medias: no se guarda en la caché.
            if "error" in js.get("remark", "").lower():
                raise ValueError(js["remark"][:120])
            break
        except Exception as e:  # Overpass a veces responde 429/504: esperar y reintentar
            js = None
            if isinstance(e, json.JSONDecodeError):
                espera = 5  # página de error al instante (un nodo del espejo caído): otro intento pronto
            else:
                lentos += 1
                if lentos > 6:
                    break
                espera = 15 * lentos
                if isinstance(e, urllib.error.HTTPError) and e.code in (502, 503):
                    CASTIGO[servidor] = time.time() + 600  # caído: no molestarlo en 10 min
                    espera = 5
            print(f"  {tipo}-tile {i},{j} ({servidor.split('/')[2]}): {e}; reintento en {espera} s", file=sys.stderr)
            time.sleep(espera)
    else:
        raise TileFallido(f"{i},{j}")
    if js is None:
        raise TileFallido(f"{i},{j}")
    os.makedirs(os.path.dirname(ruta), exist_ok=True)
    with open(ruta + ".tmp", "w") as f:
        json.dump(js, f)
    os.replace(ruta + ".tmp", ruta)  # sin archivos a medias en la caché
    print(f"  {tipo}-tile {i},{j}: {len(js['elements'])} elementos", flush=True)
    time.sleep(2)  # ser amables con el servidor público


def bajar_todos(tiles, rondas=3, tipo="t"):
    """Baja a la caché todos los tiles; los que fallan se reintentan al final (hasta
    `rondas`). Si alguno no baja, se sale sin generar (un hueco en el mapa sería peor).
    No devuelve los datos: se leen de uno en uno (leer_tile) para no llenar la RAM."""
    pendientes = list(tiles)
    for ronda in range(rondas):
        fallidos = []
        for t in pendientes:
            try:
                bajar_tile(*t, tipo=tipo)
            except TileFallido:
                fallidos.append(t)
        if not fallidos:
            return
        print(f"Ronda {ronda + 1}: fallaron {len(fallidos)} tiles; se reintentan en 2 min", file=sys.stderr)
        pendientes = fallidos
        time.sleep(120)
    sys.exit(f"No se pudieron bajar: {pendientes}. Vuelve a correr más tarde (lo bajado queda en caché).")


def num(v):
    try:
        return float(str(v).replace("m", "").replace(",", ".").split(";")[0].strip())
    except (TypeError, ValueError):
        return None


def ancho_calle(tags):
    c = CFG["calles"]
    if tags.get("width") and num(tags["width"]):
        return max(2.5, num(tags["width"]))
    carriles = num(tags.get("lanes"))
    base = c["anchos"].get(tags["highway"], 6)
    if carriles:
        return max(base * 0.6, carriles * c["ancho_carril"])
    return base


def sentido_unico(tags):
    """1 si la vía es de un solo sentido (en el orden de sus puntos), -1 si va al
    revés, 0 si es de doble sentido. Las glorietas cuentan como sentido único."""
    o = tags.get("oneway", "").lower()
    if o in ("yes", "1", "true"):
        return 1
    if o == "-1":
        return -1
    if o in ("no", "false", "0"):
        return 0
    return 1 if tags.get("junction") in ("roundabout", "circular") else 0


def pisos_edificio(tags, wid):
    e = CFG["edificios"]
    if num(tags.get("height")):
        return num(tags["height"])
    if num(tags.get("building:levels")):
        return max(1, num(tags["building:levels"])) * e["altura_por_piso"]
    # sin dato: altura "al azar" pero estable (la misma cada vez que se genera)
    r = zlib.crc32(str(wid).encode()) % 1000 / 1000.0
    p = e["pisos_minimo_por_defecto"] + int(r * (e["pisos_maximo_por_defecto"] - e["pisos_minimo_por_defecto"] + 1))
    return p * e["altura_por_piso"]


def cuadro_de(x, z):
    return (math.floor(x / CUADRO), math.floor(z / CUADRO))


HALO = 200.0  # m alrededor del sector: lo que hace falta para relleno, frentes, cruces y cortes
BORDE = 80.0  # lotes a menos de esto del borde del sector se guardan para los vecinos


def sector_de(x, z):
    """Sector (tile de 2 km) del cuadro donde cae (x, z): misma cuenta que
    cuadro_de, para que cada cuadro sea de un solo sector."""
    ci, cj = cuadro_de(x, z)
    return (ci // (TILE // CUADRO), cj // (TILE // CUADRO))


def _via(el, t, pts):
    """Vía (calle) del importador a partir del way de OSM ya proyectado."""
    tipo = t["highway"]
    via = {"id": el["id"], "t": tipo, "w": round(ancho_calle(t), 1), "p": pts}
    sentido = sentido_unico(t)
    if sentido:
        via["o"] = sentido
    nombre = t.get("name") or t.get("ref")
    if nombre:
        via["n"] = nombre
    nv = nivel_via(t, pts)
    if nv:
        via["nv"] = nv  # >0 puente, <0 túnel/deprimido (mapa/desnivel.py)
        if t.get("location") == "underground":
            via["sub"] = True
    return via


def nivel_via(t, pts):
    """Nivel de una calle para los pasos a desnivel (0 = al ras). Túneles de
    servicio/peatonales (estacionamientos) siguen fuera; las zonas de
    config "desnivel.excluir_zonas" se quedan como antes."""
    nv = desnivel.nivel_tags(t)
    if nv == 0:
        return 0
    if nv < 0 and t["highway"] in ("service", "pedestrian"):
        return None
    cx, cz = centroide(pts)
    for x0, z0, x1, z1 in DESNIVEL.get("excluir_zonas", []):
        if x0 <= cx <= x1 and z0 <= cz <= z1:
            return None if nv < 0 else 0
    return nv


def desniveles_cerca(i, j, tiles, ids_ya):
    """Para que todos los sectores calculen igual un puente/túnel que se sale de
    su ventana: puentes y túneles de los 3x3 tiles y las calles que pasan a
    menos de 300 m de ellos (aunque no toquen la ventana)."""
    des, cajas = [], []
    for di in (-1, 0, 1):
        for dj in (-1, 0, 1):
            if (i + di, j + dj) not in tiles:
                continue
            for el in leer_tile(i + di, j + dj)["elements"]:
                t = el.get("tags", {})
                if el["type"] != "way" or "geometry" not in el or "highway" not in t or "building" in t:
                    continue
                if t["highway"] in CFG["calles"]["se_ignoran"] or not desnivel.nivel_tags(t):
                    continue
                pts = [a_metros(p["lat"], p["lon"]) for p in el["geometry"]]
                if not nivel_via(t, pts):
                    continue
                xs = [p[0] for p in pts]; zs = [p[1] for p in pts]
                cajas.append((min(xs) - 300, min(zs) - 300, max(xs) + 300, max(zs) + 300))
    if not cajas:
        return []
    vistos = set(ids_ya)
    for di in (-1, 0, 1):
        for dj in (-1, 0, 1):
            if (i + di, j + dj) not in tiles:
                continue
            for el in leer_tile(i + di, j + dj)["elements"]:
                t = el.get("tags", {})
                if el["type"] != "way" or el["id"] in vistos or "geometry" not in el or "highway" not in t:
                    continue
                if t["highway"] in CFG["calles"]["se_ignoran"] or "building" in t or t.get("area") == "yes":
                    continue
                b = el.get("bounds")
                if b:
                    xa, za = a_metros(b["minlat"], b["minlon"])
                    xb, zb = a_metros(b["maxlat"], b["maxlon"])
                    if not any(min(xa, xb) <= c[2] and max(xa, xb) >= c[0] and min(za, zb) <= c[3] and max(za, zb) >= c[1]
                               for c in cajas):
                        continue
                pts = [a_metros(p["lat"], p["lon"]) for p in el["geometry"]]
                if nivel_via(t, pts) is None:
                    continue
                vistos.add(el["id"])
                des.append(_via(el, t, pts))
    return des


def cargar_sector(i, j, tiles, dentro):
    """Vías, áreas y edificios de OSM que tocan el sector (i, j) más su halo.
    Se leen los 3x3 tiles de alrededor y se descarta lo que no toca la ventana."""
    vx0, vz0 = i * TILE - HALO, j * TILE - HALO
    vx1, vz1 = (i + 1) * TILE + HALO, (j + 1) * TILE + HALO
    vistos = set()
    vias, areas, edificios = [], [], []
    redondear = lambda pts: [[round(x, 2), round(z, 2)] for x, z in pts]
    for di in (-1, 0, 1):
        for dj in (-1, 0, 1):
            if (i + di, j + dj) not in tiles:
                continue
            for el in leer_tile(i + di, j + dj)["elements"]:
                if el["type"] != "way" or el["id"] in vistos or "geometry" not in el:
                    continue
                b = el.get("bounds")
                if b:  # descarte rápido sin proyectar toda la geometría
                    xa, za = a_metros(b["minlat"], b["minlon"])
                    xb, zb = a_metros(b["maxlat"], b["maxlon"])
                    if max(xa, xb) < vx0 or min(xa, xb) > vx1 or max(za, zb) < vz0 or min(za, zb) > vz1:
                        continue
                vistos.add(el["id"])
                t = el.get("tags", {})
                pts = [a_metros(p["lat"], p["lon"]) for p in el["geometry"]]
                if not b:
                    xs = [p[0] for p in pts]; zs = [p[1] for p in pts]
                    if max(xs) < vx0 or min(xs) > vx1 or max(zs) < vz0 or min(zs) > vz1:
                        continue
                cerrado = len(pts) > 3 and pts[0] == pts[-1]
                cx = sum(p[0] for p in pts) / len(pts)
                cz = sum(p[1] for p in pts) / len(pts)
                if not dentro(cx, cz):
                    continue  # solo lo que cae dentro de la región (círculo y/o polígono)
                subterraneo = t.get("tunnel") in ("yes", "building_passage") or t.get("layer", "0").startswith("-")
                if subterraneo and not ("highway" in t and "building" not in t and t["highway"] not in CFG["calles"]["se_ignoran"]
                                        and not (cerrado and t.get("area") == "yes") and nivel_via(t, pts)):
                    continue  # lo subterráneo que no es un túnel de calle (estacionamientos, sótanos) no va
                if "building" in t and cerrado:
                    edificios.append({"id": el["id"], "p": redondear(pts[:-1]), "h": round(pisos_edificio(t, el["id"]), 1)})
                elif "highway" in t:
                    tipo = t["highway"]
                    if tipo in CFG["calles"]["se_ignoran"]:
                        continue
                    if cerrado and t.get("area") == "yes":
                        areas.append({"t": "plaza", "p": redondear(pts[:-1])})
                    else:
                        vias.append(_via(el, t, pts))
                elif cerrado:
                    areas.append({"t": "plaza" if t.get("place") == "square" else "parque", "p": redondear(pts[:-1])})
    return vias, areas, edificios


def negocios_de_sector(i, j, tiles, dentro):
    """Negocios de OSM dentro del sector y su halo."""
    vx0, vz0 = i * TILE - HALO, j * TILE - HALO
    vx1, vz1 = (i + 1) * TILE + HALO, (j + 1) * TILE + HALO
    vistos, negocios = set(), []
    for di in (-1, 0, 1):
        for dj in (-1, 0, 1):
            if (i + di, j + dj) not in tiles:
                continue
            for el in leer_tile(i + di, j + dj, "p")["elements"]:
                clave = f"{el['type']}{el['id']}"
                lat = el.get("lat", el.get("center", {}).get("lat"))
                lon = el.get("lon", el.get("center", {}).get("lon"))
                if lat is None or clave in vistos:
                    continue
                x, z = a_metros(lat, lon)
                if vx0 <= x <= vx1 and vz0 <= z <= vz1 and dentro(x, z):
                    vistos.add(clave)
                    negocios.append({"id": clave, "x": x, "z": z, "tags": el.get("tags", {})})
    return negocios


def procesar_sector(i, j, tiles, region, a, previos, sal):
    """Arma y escribe los cuadros del sector (i, j). Cada cosa es del sector donde
    cae su centro (o punto medio), igual que el cuadro al que va; el halo solo da
    contexto. `previos` = sectores vecinos ya hechos (de fases anteriores): sus
    lotes del borde (sal/sectores/s_I_J.json) estorban. Devuelve (resumen, frontera)."""
    import rellenar_manzanas
    dueno = lambda x, z: sector_de(x, z) == (i, j)
    res = {"osm": 0, "gen": 0, "negocios": 0, "puestos": 0, "calles": 0, "areas": 0, "cuadros": [], "mejor": None}
    frontera = []
    dentro = region.para_ventana(i * TILE - HALO, j * TILE - HALO, (i + 1) * TILE + HALO, (j + 1) * TILE + HALO)
    vias, areas, osm = cargar_sector(i, j, tiles, dentro)
    al_ras = [v for v in vias if v.get("nv", 0) >= 0]  # los túneles van por debajo: no parten manzanas ni dan frente
    edificios = [e for e in osm if dueno(*centroide(e["p"]))]
    res["osm"] = len(edificios)
    if FUENTES.get("huellas"):  # huellas reales (ML) donde OSM no tiene: mapa/fuentes/gancho.py
        hs = fuentes_gancho.huellas(ventana_sector(i, j), osm, al_ras, dentro, pisos_edificio)[0]
        osm += hs
        mias = [e for e in hs if dueno(*centroide(e["p"]))]
        edificios += mias
        res["ml"] = len(mias)
    if not a.sin_relleno:
        fijos = []
        for k in previos:
            with open(os.path.join(sal, "sectores", f"s_{k[0]}_{k[1]}.json")) as f:
                fijos += json.load(f)["frontera"]
        zona = (i * TILE, j * TILE, (i + 1) * TILE, (j + 1) * TILE)
        nuevos = rellenar_manzanas.rellenar(al_ras, areas, osm, math.inf, CFG, zona=zona, fijos=fijos, en_region=dentro,
                                            es_mio=lambda p: dueno(*centroide([[round(x, 2), round(z, 2)] for x, z in p])))
        del fijos
        # Los lotes pegados al borde estorban a los sectores vecinos que faltan.
        frontera = [e["p"] for e in nuevos if not all(
            zona[0] + BORDE <= x < zona[2] - BORDE and zona[1] + BORDE <= z < zona[3] - BORDE for x, z in e["p"])]
        edificios += nuevos
        res["gen"] = len(nuevos)
    # pasos a desnivel: altura de cada nodo (dy), nivel final, cruces y techos
    externas = desniveles_cerca(i, j, tiles, [v["id"] for v in vias])
    techos = [ar["p"] for ar in areas] + [e["p"] for e in osm if "p" in e]
    dn = desnivel.calcular(vias + externas, DESNIVEL, techos, rellenar_manzanas.dentro)
    ingletes = desnivel.inglete(vias + externas, dn["dy"], dn["nv"])
    marcar_frentes(edificios, al_ras)
    if not a.sin_negocios:
        negocios = negocios_de_sector(i, j, tiles, dentro)
        r = asignar_tiendas(edificios, negocios)
        res["negocios"] = sum(dueno(n["x"], n["z"]) for n in negocios)
        res["puestos"] = r[0]
    if FUENTES.get("denue"):  # negocios del DENUE en su edificio (OSM gana): mapa/fuentes/gancho.py
        osm_p = [] if a.sin_negocios else [(n["x"], n["z"], fachada_para(n["tags"])) for n in negocios if fachada_para(n["tags"])]
        nd = [n for n in fuentes_gancho.negocios_denue(ventana_sector(i, j), dentro) if dueno(n["x"], n["z"])]
        r = fuentes_gancho.asignar_denue(edificios, nd, osm_p, set(CFG["locales"]["nombres"]))
        res["denue"] = len(nd)
        for k2, v2 in r.items():
            res["denue_" + k2] = v2
    del osm

    cuadros = {}

    def cuadro(k):
        return cuadros.setdefault(k, {"calles": [], "areas": [], "edificios": [], "arboles": [], "cruces": []})

    cortes = cortes_de_banqueta(vias)
    for v in vias:  # cada segmento va al cuadro de su punto medio
        for k, ((x0, z0), (x1, z1)) in enumerate(zip(v["p"], v["p"][1:])):
            mx, mz = (x0 + x1) / 2, (z0 + z1) / 2
            if not dueno(mx, mz):
                continue
            tramo = {"t": v["t"], "w": v["w"], "s": [round(x0, 2), round(z0, 2), round(x1, 2), round(z1, 2)],
                     "r": cortes.get((v["id"], k), [0, 0, 0, 0])}
            if "o" in v:
                tramo["o"] = v["o"]  # 1 = solo en el sentido de "s"; -1 = al revés
            if "n" in v:
                tramo["n"] = v["n"]  # nombre de la calle (o su clave, p. ej. "MEX 15")
            tramo.update(datos_desnivel(v, k, dn, ingletes))
            if FUENTES.get("numeracion"):
                num = fuentes_gancho.num_tramo(v["id"], k)
                if num:
                    tramo["num"] = num  # [número al inicio, al final, lado de los pares] (agregado, DENUE)
            cuadro(cuadro_de(mx, mz))["calles"].append(tramo)
    for ar in areas:
        if dueno(*centroide(ar["p"])):
            cuadro(cuadro_de(*centroide(ar["p"])))["areas"].append(ar)
    # cruceros: nodos que comparten 2+ vías vehiculares -> parche de asfalto liso
    nodos = {}
    for v in vias:
        if v["t"] in ("pedestrian", "service"):
            continue
        for n, (x, z) in enumerate(v["p"]):
            k = (round(x, 1), round(z, 1))
            ids, ancho, ang = nodos.get(k, (set(), 0.0, 0.0))
            ids.add(v["id"])
            if v["w"] >= ancho:  # orientación de la vía más ancha que pasa por aquí
                ox, oz = v["p"][n + 1] if n + 1 < len(v["p"]) else v["p"][n - 1]
                ang = math.atan2(oz - z, ox - x)
            nodos[k] = (ids, max(ancho, v["w"]), ang)
    for (x, z), (ids, ancho, ang) in nodos.items():
        if abs(dn["dy"].get((x, z), 0.0)) > 0.05:
            continue  # crucero en una rampa o sobre un puente: sin parche ni semáforos
        if len(ids) >= 2 and dueno(x, z):
            cuadro(cuadro_de(x, z))["cruces"].append([x, z, round(ancho / 2 + 0.5, 1), round(ang, 3)])
    for e in edificios:
        cuadro(cuadro_de(*centroide(e["p"])))["edificios"].append(e)
    import rellenar_manzanas
    # tramos a desnivel (de todas las vías cargadas): sin árboles encima/debajo, y
    # los de trinchera van también a "dv" de cada cuadro que tocan (ahí se corta el terreno)
    franjas = desnivel.franjas(vias + externas, dn, ingletes)
    rej_f = desnivel.rejilla_franjas([f for f in franjas if f["dato"].get("cr") != [[0.0, 1.0]] or f["dato"].get("nv", 0) > 0])
    for x, z, h in arboles_en_areas(areas, rellenar_manzanas.dentro):
        if dueno(x, z) and not desnivel.en_franja(rej_f, x, z, 1.5):
            cuadro(cuadro_de(x, z))["arboles"].append([round(x, 2), round(z, 2), h])
    for f in franjas:
        if f["y"][0] >= -0.02 and f["y"][1] >= -0.02:
            continue
        x0, z0, x1, z1 = f["caja"]
        for ci in range(math.floor(x0 / CUADRO), math.floor(x1 / CUADRO) + 1):
            for cj in range(math.floor(z0 / CUADRO), math.floor(z1 / CUADRO) + 1):
                if sector_de((ci + 0.5) * CUADRO, (cj + 0.5) * CUADRO) == (i, j):
                    cuadro((ci, cj)).setdefault("dv", []).append(f["dato"])

    mejor = None  # punto de calle (no peatonal) más cercano a la Catedral
    for v in vias:
        if v["t"] == "pedestrian" or v.get("nv"):
            continue  # (ni en un puente ni en un túnel)
        for x, z in v["p"]:
            d = math.hypot(x, z)
            if mejor is None or d < mejor[0]:
                mejor = (d, x, z)

    for (ci, cj), c in cuadros.items():
        if FUENTES.get("colonias"):
            z = fuentes_gancho.zona_cuadro(ci, cj, CUADRO)
            if z:
                c["zona"] = z  # colonia / CP / municipio en rejilla de 50 m
        if FUENTES.get("denue") and fuentes_gancho.hay_denue_en((ci + 0.5) * CUADRO, (cj + 0.5) * CUADRO):
            c["negocios"] = "denue"  # hay datos reales: sin tiendas de relleno al azar
        with open(os.path.join(sal, f"c_{ci}_{cj}.json"), "w") as f:
            json.dump(c, f, separators=(",", ":"))
        res["cuadros"].append([ci, cj])
        res["calles"] += len(c["calles"]); res["areas"] += len(c["areas"])
    res["mejor"] = mejor
    return res, frontera


# --- Fases, procesos y caché -------------------------------------------------
# Los sectores se hacen en 4 fases por color (paridad de i y j): los 8 vecinos de
# un sector siempre son de otro color, así que en una fase ningún sector depende
# de otro y van en paralelo; cada uno usa la frontera de los vecinos de fases
# anteriores. Cada sector lleva una huella (hash) de todo lo que lo afecta: sus
# 3x3 tiles, la config, el código, el límite (si le pasa cerca) y las huellas de
# los vecinos previos. Si la huella no cambió, sus cuadros se reusan del
# intermedio anterior (enlace duro) en vez de rehacerse.

def datos_desnivel(v, k, dn, ingletes):
    return desnivel.datos_tramo(v, k, dn, ingletes)


def color(t):
    return (t[0] % 2) * 2 + t[1] % 2


def huella_archivo(ruta, _cache={}):
    if ruta not in _cache:
        h = hashlib.sha1()
        if os.path.exists(ruta):
            with open(ruta, "rb") as f:
                for b in iter(lambda: f.read(1 << 20), b""):
                    h.update(b)
        _cache[ruta] = h.hexdigest()
    return _cache[ruta]


def huella_codigo():
    return "".join(huella_archivo(os.path.join(RAIZ, n)) for n in
                   ("importar_osm.py", "rellenar_manzanas.py", "config_mapa.json", "desnivel.py"))


_G = {}  # lo que comparten los procesos (se llena antes de crearlos)


def _trabajo(args):
    i, j, huella, previos = args
    g = _G
    viejo_s = os.path.join(g["viejo"], "sectores", f"s_{i}_{j}.json")
    if os.path.exists(viejo_s):
        with open(viejo_s) as f:
            guardado = json.load(f)
        if guardado.get("huella") == huella:
            for ci, cj in guardado["res"]["cuadros"]:
                nombre = f"c_{ci}_{cj}.json"
                os.link(os.path.join(g["viejo"], nombre), os.path.join(g["sal"], nombre))
            os.link(viejo_s, os.path.join(g["sal"], "sectores", f"s_{i}_{j}.json"))
            return (i, j), guardado["res"], True
    res, frontera = procesar_sector(i, j, g["tiles"], g["region"], g["a"], previos, g["sal"])
    ruta = os.path.join(g["sal"], "sectores", f"s_{i}_{j}.json")
    with open(ruta + ".tmp", "w") as f:
        json.dump({"huella": huella, "res": res, "frontera": frontera}, f, separators=(",", ":"))
    os.replace(ruta + ".tmp", ruta)
    return (i, j), res, False


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--radio-km", type=float, default=None, help="círculo alrededor de la Catedral")
    ap.add_argument("--poligono", default=None, help="límite (p. ej. mapa/zmg_limite.json); con --radio-km se recortan")
    ap.add_argument("--sin-relleno", action="store_true", help="no generar edificios en manzanas vacías")
    ap.add_argument("--sin-negocios", action="store_true", help="no colocar las tiendas reales de OSM")
    ap.add_argument("--sin-denue", action="store_true", help="no usar la capa DENUE (mapa/fuentes/denue)")
    ap.add_argument("--sin-huellas", action="store_true", help="no usar las huellas ML (mapa/fuentes/edificios)")
    ap.add_argument("--sin-zonas", action="store_true", help="sin colonias/CP ni numeración de calles")
    ap.add_argument("--salida", default=os.path.join(RAIZ, "intermedio"), help="carpeta destino (pruebas)")
    ap.add_argument("--procesos", type=int, default=3, help="sectores a la vez (~100 MB de RAM cada uno)")
    ap.add_argument("--solo-bajar", action="store_true", help="solo bajar los tiles a la caché")
    ap.add_argument("--tipo", default="tp", help="con --solo-bajar: t (calles/edificios), p (negocios) o tp")
    a = ap.parse_args()
    if a.radio_km is None and not a.poligono:
        a.radio_km = 1.5
    radio = a.radio_km * 1000 if a.radio_km else None
    region = Region(radio, os.path.abspath(a.poligono) if a.poligono else None)
    activar_fuentes(a)
    assert TILE % CUADRO == 0, "los cuadros deben caber exactos en los sectores (tiles)"

    tiles = region.tiles()
    print(f"Radio {a.radio_km} km, polígono {a.poligono} -> {len(tiles)} tiles de {TILE} m", flush=True)
    if a.solo_bajar:
        for tipo in a.tipo:
            bajar_todos(tiles, tipo=tipo)
        print("LISTO")
        return
    bajar_todos(tiles)
    if not a.sin_negocios:
        bajar_todos(tiles, tipo="p")
    conjunto = set(tiles)

    # Se escribe aparte y al final se cambia por la buena: el juego lee
    # mapa/intermedio en vivo (calles, nombres) y no debe verlo a medias.
    final = os.path.abspath(a.salida)
    sal = final + ".nuevo"
    shutil.rmtree(sal, ignore_errors=True)
    os.makedirs(sal)
    # Por sectores (los tiles de 2 km) con un halo: la RAM depende del sector,
    # no del radio. Orden fijo -> el mismo mapa cada vez.
    os.makedirs(os.path.join(sal, "sectores"))
    _G.update(tiles=conjunto, region=region, a=a, sal=sal, viejo=final)
    tot = {"osm": 0, "gen": 0, "negocios": 0, "puestos": 0, "calles": 0, "areas": 0, "cuadros": []}
    vistos, mejor, t0, hechos, copiados = set(), None, time.time(), 0, 0
    base = hashlib.sha1(json.dumps([huella_codigo(), a.sin_relleno, a.sin_negocios,
                                    fuentes_gancho.huella(FUENTES)]).encode()).hexdigest()
    huellas = {}
    import multiprocessing
    with multiprocessing.get_context("fork").Pool(a.procesos) as pool:
        for fase in range(4):
            trabajos = []
            for t in sorted(x for x in tiles if color(x) == fase):
                i, j = t
                vecinos = [(i + di, j + dj) for di in (-1, 0, 1) for dj in (-1, 0, 1)]
                previos = [k for k in vecinos if k in conjunto and color(k) < fase]
                h = hashlib.sha1(json.dumps([
                    base, region.huella_ventana(i * TILE - HALO, j * TILE - HALO, (i + 1) * TILE + HALO, (j + 1) * TILE + HALO),
                    [k for k in vecinos if k in conjunto],
                    [huella_archivo(ruta_tile(*k, tipo)) for k in vecinos if k in conjunto for tipo in "tp"],
                    [huellas[k] for k in previos]]).encode()).hexdigest()
                huellas[t] = h
                trabajos.append((i, j, h, previos))
            for t, res, copiado in pool.imap_unordered(_trabajo, trabajos):
                for c in res["cuadros"]:
                    assert tuple(c) not in vistos, f"cuadro {c} repetido entre sectores"
                    vistos.add(tuple(c))
                for k in ("osm", "gen", "negocios", "puestos", "calles", "areas"):
                    tot[k] += res[k]
                for k in res:  # cuentas de las capas de mapa/fuentes (ml, denue_*)
                    if k == "ml" or k.startswith("denue"):
                        tot[k] = tot.get(k, 0) + res[k]
                tot["cuadros"] += res["cuadros"]
                m = res["mejor"]
                if m and (mejor is None or m[0] < mejor[0]):
                    mejor = m
                hechos += 1
                copiados += copiado
                if hechos % 20 == 0 or hechos == len(tiles):
                    print(f"  sector {hechos}/{len(tiles)} ({copiados} sin cambios; {time.time() - t0:.0f} s)", flush=True)
    tot["cuadros"].sort()
    json.dump({"radio_km": a.radio_km, "poligono": a.poligono, "cuadros": tot["cuadros"],
               "aparicion": [round(mejor[1], 2), round(mejor[2], 2)] if mejor else [0, 0]},
              open(os.path.join(sal, "indice.json"), "w"))
    viejo = final + ".viejo"
    shutil.rmtree(viejo, ignore_errors=True)
    if os.path.exists(final):
        os.rename(final, viejo)
    os.rename(sal, final)
    shutil.rmtree(viejo, ignore_errors=True)
    if not a.sin_negocios:
        print(f"Negocios reales de OSM: {tot['negocios']} — {tot['puestos']} puestos en su edificio")
    print(f"{len(tot['cuadros'])} cuadros: {tot['osm'] + tot.get('ml', 0) + tot['gen']} edificios ({tot['osm']} de OSM, "
          f"{tot.get('ml', 0)} huellas ML, {tot['gen']} de relleno), {tot['calles']} tramos de calle, {tot['areas']} áreas")
    if FUENTES.get("denue"):
        print("DENUE: %d negocios — %d con fachada en su edificio, %d giro sin fachada, %d repetidos con OSM, "
              "%d sin edificio cerca, %d sin giro" % (tot.get("denue", 0), tot.get("denue_puestos", 0), tot.get("denue_sin_fachada", 0),
                                                       tot.get("denue_duplicado_osm", 0), tot.get("denue_sin_edificio", 0),
                                                       tot.get("denue_sin_giro", 0)))


# ---- capas de mapa/fuentes/ (DENUE, huellas ML, colonias, numeración); se prenden solas si existen
FUENTES = {}
fuentes_gancho = None


def activar_fuentes(a):
    global fuentes_gancho
    sys.path.insert(0, os.path.join(RAIZ, "fuentes"))
    import gancho as fuentes_gancho
    fuentes_gancho.iniciar(CFG)
    hay = fuentes_gancho.disponibles()
    FUENTES.update(denue=hay["denue"] and not a.sin_denue, huellas=hay["huellas"] and not a.sin_huellas,
                   colonias=hay["colonias"] and not a.sin_zonas, numeracion=hay["numeracion"] and not a.sin_zonas)
    print("Capas de mapa/fuentes: " + (", ".join(k for k, v in FUENTES.items() if v) or "ninguna"))


def ventana_sector(i, j):
    return (i * TILE - HALO, j * TILE - HALO, (i + 1) * TILE + HALO, (j + 1) * TILE + HALO)


def marcar_frentes(edificios, vias, max_dist=14.0, celda=50.0):
    """Para cada edificio de OSM, la arista que da a la calle ("f": índice), si
    hay una calle a menos de max_dist. Los generados ya traen el frente en la 0."""
    rejilla = {}
    for v in vias:
        if v["t"] in ("service",):
            continue
        for (x0, z0), (x1, z1) in zip(v["p"], v["p"][1:]):
            for cx in range(math.floor(min(x0, x1) / celda), math.floor(max(x0, x1) / celda) + 1):
                for cz in range(math.floor(min(z0, z1) / celda), math.floor(max(z0, z1) / celda) + 1):
                    rejilla.setdefault((cx, cz), []).append((x0, z0, x1, z1, v["w"] / 2))

    def dist(px, pz, s):
        x0, z0, x1, z1, medio = s
        dx, dz = x1 - x0, z1 - z0
        l2 = dx * dx + dz * dz or 1e-9
        t = max(0.0, min(1.0, ((px - x0) * dx + (pz - z0) * dz) / l2))
        return math.hypot(px - x0 - t * dx, pz - z0 - t * dz) - medio

    for e in edificios:
        if e.get("gen"):
            e["f"] = 0
            continue
        pts = e["p"]
        mejor = (max_dist, None)
        for k in range(len(pts)):
            (ax, az), (bx, bz) = pts[k], pts[(k + 1) % len(pts)]
            if math.hypot(bx - ax, bz - az) < 3.0:  # muy angosta para una tienda
                continue
            mx, mz = (ax + bx) / 2, (az + bz) / 2
            for s in rejilla.get((math.floor(mx / celda), math.floor(mz / celda)), []):
                d = dist(mx, mz, s)
                if d < mejor[0]:
                    mejor = (d, k)
        if mejor[1] is not None:
            e["f"] = mejor[1]


def _sin_acentos(t):
    import unicodedata
    return "".join(c for c in unicodedata.normalize("NFD", t.lower()) if unicodedata.category(c) != "Mn")


def fachada_para(tags):
    """Fachada genérica (de config "tiendas_osm") para un negocio de OSM, o None."""
    reglas = CFG["tiendas_osm"]
    nombre = _sin_acentos(tags.get("name", ""))
    for palabra, opciones in reglas["palabras_en_nombre"].items():
        if palabra in nombre:
            return opciones
    for c in tags.get("cuisine", "").split(";"):
        if c.strip() in reglas["cocina"]:
            return reglas["cocina"][c.strip()]
    for clave in ("shop", "amenity", "craft"):
        if clave in tags and f"{clave}={tags[clave]}" in reglas["etiquetas"]:
            return reglas["etiquetas"][f"{clave}={tags[clave]}"]
    return None


def asignar_tiendas(edificios, negocios, celda=30.0):
    """Pone la fachada de cada negocio real en el frente de SU edificio: el que lo
    contiene o, si no, el de frente más cercano (sin repetir edificio)."""
    import rellenar_manzanas
    dmax = CFG["tiendas_osm"]["distancia_max_m"]
    rejilla = {}
    for e in edificios:
        if "f" not in e:
            continue
        a, b = e["p"][e["f"]], e["p"][(e["f"] + 1) % len(e["p"])]
        mx, mz = (a[0] + b[0]) / 2, (a[1] + b[1]) / 2
        rejilla.setdefault((math.floor(mx / celda), math.floor(mz / celda)), []).append((mx, mz, e))
    puestos = sin_giro = sin_edificio = 0
    for n in negocios:
        opciones = fachada_para(n["tags"])
        if not opciones:
            sin_giro += 1
            continue
        cx, cz = math.floor(n["x"] / celda), math.floor(n["z"] / celda)
        candidatos = []
        for dx in (-1, 0, 1):
            for dz in (-1, 0, 1):
                for mx, mz, e in rejilla.get((cx + dx, cz + dz), []):
                    if "tienda" in e:
                        continue
                    d = 0.0 if rellenar_manzanas.dentro(n["x"], n["z"], e["p"]) else math.hypot(mx - n["x"], mz - n["z"])
                    if d <= dmax:
                        candidatos.append((d, id(e), e))
        if not candidatos:
            sin_edificio += 1
            continue
        e = min(candidatos)[2]
        e["tienda"] = opciones[zlib.crc32(n["id"].encode()) % len(opciones)]
        puestos += 1
    return puestos, sin_giro, sin_edificio


def cortes_de_banqueta(vias):
    """Cuánto recortar la banqueta de cada tramo en sus puntas para no invadir
    la calle que cruza. Devuelve {(via_id, k): [ini_izq, ini_der, fin_izq, fin_der]}.
    Izquierda = lado (-dz, dx) del tramo p0->p1 (igual que en generar_cuadros.gd)."""
    nodos = {}
    for v in vias:
        for k, ((x0, z0), (x1, z1)) in enumerate(zip(v["p"], v["p"][1:])):
            l = math.hypot(x1 - x0, z1 - z0)
            if l < 0.01:
                continue
            dx, dz = (x1 - x0) / l, (z1 - z0) / l
            # dirección que "se aleja" del nodo hacia el tramo
            nodos.setdefault((round(x0, 1), round(z0, 1)), []).append((v, k, 0, dx, dz))
            nodos.setdefault((round(x1, 1), round(z1, 1)), []).append((v, k, 1, -dx, -dz))
    cortes = {}
    for lista in nodos.values():
        if len(lista) < 2:
            continue
        for (v, k, punta, ax, az) in lista:
            # dirección propia del tramo (p0->p1) y su lado izquierdo
            dx, dz = (ax, az) if punta == 0 else (-ax, -az)
            izq = (-dz, dx)
            r = cortes.setdefault((v["id"], k), [0.0, 0.0, 0.0, 0.0])
            for (v2, k2, _, bx, bz) in lista:
                if v2 is v and k2 == k:
                    continue
                if ax * bx + az * bz < -0.9:  # la continuación en línea recta: no corta
                    continue
                lado = bx * izq[0] + bz * izq[1]
                corte = v2["w"] / 2 + 0.3
                if lado > 0.2:
                    r[punta * 2] = max(r[punta * 2], corte)
                elif lado < -0.2:
                    r[punta * 2 + 1] = max(r[punta * 2 + 1], corte)
    return {k: [round(x, 2) for x in r] for k, r in cortes.items()}


def arboles_en_areas(areas, dentro):
    """Árboles deterministas dentro de parques (densos) y plazas (ralos)."""
    import random
    cfg = CFG["arboles"]
    for ar in areas:
        sep = cfg["separacion_parque_m"] if ar["t"] == "parque" else cfg["separacion_plaza_m"]
        xs = [p[0] for p in ar["p"]]; zs = [p[1] for p in ar["p"]]
        rnd = random.Random(f"{xs[0]}:{zs[0]}")
        x = min(xs) + sep / 2
        while x < max(xs):
            z = min(zs) + sep / 2
            while z < max(zs):
                px, pz = x + rnd.uniform(-sep, sep) * 0.35, z + rnd.uniform(-sep, sep) * 0.35
                if dentro(px, pz, ar["p"]) and rnd.random() < cfg["probabilidad"]:
                    yield px, pz, round(rnd.uniform(cfg["altura_min_m"], cfg["altura_max_m"]), 1)
                z += sep
            x += sep


def centroide(pts):
    return (sum(p[0] for p in pts) / len(pts), sum(p[1] for p in pts) / len(pts))


if __name__ == "__main__":
    main()
