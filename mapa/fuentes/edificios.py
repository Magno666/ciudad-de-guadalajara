#!/usr/bin/env python3
"""Capa de huellas reales de edificios (detectadas con ML en imágenes de satélite).

Fuentes (ver mapa/fuentes/LEEME.md y recursos/CREDITOS.md):
  - Microsoft Global ML Building Footprints — ODbL 1.0. Trae altura en algunas zonas.
  - Google Open Buildings v3 — CC BY 4.0 o ODbL 1.0 (a elegir).

Uso:
  python3 mapa/fuentes/edificios.py bajar [--fuente ms|google|ambas]
  python3 mapa/fuentes/edificios.py procesar

bajar:    crudos en mapa/fuentes/edificios/crudo/ (ignorados por git). De Microsoft
          se bajan solo los quadkeys (nivel 9) que tocan la ZMG (~105 MB). De Google
          el tile S2 nivel 4 que cubre la ZMG pesa 1.7 GB: se lee en streaming y
          solo se guarda lo que cae en la caja de la ZMG.
procesar: limpia (área mínima, confianza, simplificación) y escribe la capa
          mapa/fuentes/edificios/capa/z14_X_Y.geojson (un FeatureCollection por
          mosaico XYZ; formato en LEEME.md).
"""
import argparse, csv, gzip, io, json, math, os, shutil, sys, time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import comun

CARPETA = os.path.join(comun.AQUI, "edificios")
CRUDO = os.path.join(CARPETA, "crudo")
CAPA = os.path.join(CARPETA, "capa")
C = comun.CFG["edificios"]


# ---------------------------------------------------------------- descarga
def quadkey(lat, lon, z):
    x, y = comun.mosaico(lat, lon, z)
    k = ""
    for i in range(z, 0, -1):
        m = 1 << (i - 1)
        k += str((1 if x & m else 0) + (2 if y & m else 0))
    return k


def bajar_ms():
    lista = comun.bajar(C["ms"]["lista_url"], os.path.join(CRUDO, "ms", "dataset-links.csv"))
    b = comun.BBOX
    claves = set()
    pasos = 40
    for i in range(pasos + 1):
        for j in range(pasos + 1):
            claves.add(quadkey(b[0] + (b[2] - b[0]) * i / pasos, b[1] + (b[3] - b[1]) * j / pasos, 9))
    urls = [r for r in csv.DictReader(open(lista)) if r["QuadKey"] in claves and r["Location"] == "Mexico"]
    print(f"Microsoft: {len(urls)} quadkeys ({', '.join(r['QuadKey'] + ' ' + r['Size'] for r in urls)})")
    for r in urls:
        comun.bajar(r["Url"], os.path.join(CRUDO, "ms", f"{r['QuadKey']}.csv.gz"))


def bajar_google():
    """Lee el tile S2 de Google en streaming y guarda solo la ZMG (no se guarda el
    archivo completo: 1.7 GB)."""
    destino = os.path.join(CRUDO, "google", "zmg.csv.gz")
    if os.path.exists(destino):
        return
    os.makedirs(os.path.dirname(destino), exist_ok=True)
    t0, n, dentro_ = time.time(), 0, 0
    with comun.abrir_url(C["google"]["tile_url"]) as r, gzip.open(destino + ".tmp", "wt") as sal:
        texto = io.TextIOWrapper(gzip.GzipFile(fileobj=r), encoding="utf-8")
        sal.write(texto.readline())
        for linea in texto:
            n += 1
            lat, lon, _ = linea.split(",", 2)
            try:
                if comun.en_bbox(float(lat), float(lon)):
                    sal.write(linea)
                    dentro_ += 1
            except ValueError:
                continue
            if n % 2000000 == 0:
                print(f"  google: {n:,} leídos, {dentro_:,} en la ZMG ({time.time() - t0:.0f} s)", flush=True)
    os.replace(destino + ".tmp", destino)
    print(f"Google: {dentro_:,} de {n:,} edificios en la caja de la ZMG")


# ---------------------------------------------------------------- lectura de crudos
def _area_lonlat(pts):
    return sum(pts[k][0] * pts[(k + 1) % len(pts)][1] - pts[(k + 1) % len(pts)][0] * pts[k][1] for k in range(len(pts))) / 2


def _anillo_wkt(wkt):
    """Anillo exterior [(lon, lat)] de un POLYGON/MULTIPOLYGON en WKT (el mayor)."""
    anillos = []
    for parte in wkt[wkt.index("("):].replace("(", " ").split(")"):
        parte = parte.strip(" ,")
        if not parte:
            continue
        pts = []
        for par in parte.split(","):
            v = par.split()
            if len(v) >= 2:
                pts.append((float(v[0]), float(v[1])))
        if len(pts) >= 3:
            anillos.append(pts)
    if not anillos:
        return None
    if wkt.startswith("MULTI"):
        return max(anillos, key=lambda a: abs(_area_lonlat(a)))
    return anillos[0]  # en POLYGON el primero es el exterior


def leer_google(bbox=None):
    """(anillo [(lon, lat)], confianza, altura|None)"""
    ruta = os.path.join(CRUDO, "google", "zmg.csv.gz")
    if not os.path.exists(ruta):
        return
    with gzip.open(ruta, "rt") as f:
        for r in csv.DictReader(f):
            if bbox and not comun.en_bbox(float(r["latitude"]), float(r["longitude"]), bbox):
                continue
            anillo = _anillo_wkt(r["geometry"])
            if anillo:
                yield anillo, float(r["confidence"]), None


def leer_ms(bbox=None):
    carpeta = os.path.join(CRUDO, "ms")
    if not os.path.isdir(carpeta):
        return
    for nom in sorted(os.listdir(carpeta)):
        if not nom.endswith(".csv.gz"):
            continue
        with gzip.open(os.path.join(carpeta, nom), "rt") as f:
            for linea in f:  # cada renglón es un Feature de GeoJSON
                ft = json.loads(linea)
                g = ft["geometry"]
                if g["type"] == "Polygon":
                    anillo = g["coordinates"][0]
                elif g["type"] == "MultiPolygon":
                    anillo = max((p[0] for p in g["coordinates"]), key=lambda a: abs(_area_lonlat(a)))
                else:
                    continue
                if not comun.en_bbox(anillo[0][1], anillo[0][0], bbox or comun.BBOX):
                    continue
                pr = ft.get("properties", {})
                h = pr.get("height")
                h = float(h) if h is not None and float(h) > 0 else None
                c = pr.get("confidence")
                c = float(c) if c is not None and float(c) >= 0 else None
                yield [tuple(p[:2]) for p in anillo], c, h


# ---------------------------------------------------------------- limpieza
def _a_metros_local(anillo):
    """Proyección local (equirrectangular centrada en el polígono)."""
    lon0, lat0 = anillo[0]
    ml = 111320.0 * math.cos(math.radians(lat0))
    return [((lon - lon0) * ml, (lat - lat0) * 110574.0) for lon, lat in anillo], (lon0, lat0, ml)


def _dp(pts, tol):
    """Douglas-Peucker (con pila) sobre una polilínea abierta."""
    if len(pts) < 3:
        return pts
    marca = [False] * len(pts)
    marca[0] = marca[-1] = True
    pila = [(0, len(pts) - 1)]
    while pila:
        a, b = pila.pop()
        (ax, ay), (bx, by) = pts[a], pts[b]
        dx, dy = bx - ax, by - ay
        l = math.hypot(dx, dy) or 1e-9
        mejor, k = -1.0, -1
        for i in range(a + 1, b):
            d = abs((pts[i][0] - ax) * dy - (pts[i][1] - ay) * dx) / l
            if d > mejor:
                mejor, k = d, i
        if mejor > tol:
            marca[k] = True
            pila += [(a, k), (k, b)]
    return [p for p, m in zip(pts, marca) if m]


def simplificar(pts, tol):
    """Anillo (sin repetir el primero al final) -> anillo simplificado."""
    if pts[0] == pts[-1]:
        pts = pts[:-1]
    if len(pts) <= 4:
        return list(pts)
    # se parte en el vértice más lejano al primero para que el anillo no se colapse
    lejos = max(range(len(pts)), key=lambda i: (pts[i][0] - pts[0][0]) ** 2 + (pts[i][1] - pts[0][1]) ** 2)
    a = _dp(list(pts[: lejos + 1]), tol)
    b = _dp(list(pts[lejos:]) + [pts[0]], tol)
    return a[:-1] + b[:-1]


def area(pts):
    return abs(sum(pts[k][0] * pts[(k + 1) % len(pts)][1] - pts[(k + 1) % len(pts)][0] * pts[k][1]
                   for k in range(len(pts)))) / 2


def limpiar(anillo, confianza, altura, fuente):
    """(Feature limpio, None) o (None, motivo del descarte)."""
    if confianza is not None and confianza < C[fuente]["confianza_min"]:
        return None, "confianza"
    pts, (lon0, lat0, ml) = _a_metros_local(anillo)
    a = area(pts)
    if a < C["area_min_m2"]:
        return None, "diminuta"
    if a > C["area_max_m2"]:
        return None, "enorme"
    s = simplificar(pts, C["simplificar_m"])
    if len(s) > C["vertices_max"]:
        s = simplificar(pts, C["simplificar_m"] * 3)
    if len(s) < 3 or area(s) < C["area_min_m2"]:
        return None, "diminuta"
    coords = [[round(lon0 + x / ml, 7), round(lat0 + y / 110574.0, 7)] for x, y in s]
    coords.append(coords[0])
    if altura is not None and not (C["altura_min_m"] <= altura <= C["altura_max_m"]):
        altura = None
    props = {"fuente": fuente, "area_m2": round(area(s), 1)}
    if altura is not None:
        props["altura_m"] = round(altura, 1)
    if confianza is not None:
        props["confianza"] = round(confianza, 3)
    return {"type": "Feature", "properties": props, "geometry": {"type": "Polygon", "coordinates": [coords]}}, None


def centroide_ll(coords):
    pts = coords[:-1] if coords[0] == coords[-1] else coords
    return sum(p[1] for p in pts) / len(pts), sum(p[0] for p in pts) / len(pts)


def dentro(x, z, pts):
    ok = False
    j = len(pts) - 1
    for i in range(len(pts)):
        xi, zi = pts[i][0], pts[i][1]
        xj, zj = pts[j][0], pts[j][1]
        if (zi > z) != (zj > z) and x < (xj - xi) * (z - zi) / (zj - zi + 1e-15) + xi:
            ok = not ok
        j = i
    return ok


# ---------------------------------------------------------------- capa
def combinar(dic, motivos):
    """Con "ambas": la fuente principal gana; de la otra solo entran las huellas
    cuyo centro no cae dentro de una de la principal (ni al revés)."""
    principal = C["principal"]
    otra = "google" if principal == "ms" else "ms"
    if not dic.get(otra) or not dic.get(principal):
        return
    celda = 0.0003
    rej = {}
    for ft in dic[principal]:
        co = ft["geometry"]["coordinates"][0]
        lons = [p[0] for p in co]; lats = [p[1] for p in co]
        for i in range(math.floor(min(lons) / celda), math.floor(max(lons) / celda) + 1):
            for j in range(math.floor(min(lats) / celda), math.floor(max(lats) / celda) + 1):
                rej.setdefault((i, j), []).append(co)
    quedan = []
    for ft in dic[otra]:
        co = ft["geometry"]["coordinates"][0]
        lat, lon = centroide_ll(co)
        vecinas = rej.get((math.floor(lon / celda), math.floor(lat / celda)), [])
        choca = any(dentro(lon, lat, b) for b in vecinas) or \
            any(dentro(blon, blat, co) for blat, blon in (centroide_ll(b) for b in vecinas))
        if choca:
            motivos[f"{otra}:repetida"] = motivos.get(f"{otra}:repetida", 0) + 1
        else:
            quedan.append(ft)
    dic[otra] = quedan


def procesar():
    """Dos pasadas para no llenar la RAM: (1) cada huella limpia va a un archivo
    temporal por mosaico y fuente (una línea JSON); (2) mosaico por mosaico se
    combinan las fuentes y se escribe el GeoJSON."""
    fuente = C["fuente"]
    lectores = {"ms": leer_ms, "google": leer_google}
    elegidas = ["ms", "google"] if fuente == "ambas" else [fuente]
    tmp = CAPA + ".nuevo"
    shutil.rmtree(tmp, ignore_errors=True)
    partes = os.path.join(tmp, "_partes")
    os.makedirs(partes)
    motivos, total, mosaicos = {}, {}, set()
    for f in elegidas:
        n, abiertos = 0, {}
        for anillo, conf, alt in lectores[f]():
            n += 1
            ft, motivo = limpiar(anillo, conf, alt, f)
            if ft is None:
                motivos[f"{f}:{motivo}"] = motivos.get(f"{f}:{motivo}", 0) + 1
                continue
            lat, lon = centroide_ll(ft["geometry"]["coordinates"][0])
            if not comun.en_bbox(lat, lon):
                continue
            m = comun.mosaico(lat, lon)
            mosaicos.add(m)
            fh = abiertos.get(m)
            if fh is None:
                fh = abiertos[m] = open(os.path.join(partes, f"{f}_{m[0]}_{m[1]}.jsonl"), "a")
            fh.write(json.dumps(ft, separators=(",", ":")) + "\n")
        for fh in abiertos.values():
            fh.close()
        total[f] = n
        print(f"{f}: {n:,} leídos", flush=True)
    cuenta, con_altura = {}, 0
    for x, y in sorted(mosaicos):
        dic = {}
        for f in elegidas:
            ruta = os.path.join(partes, f"{f}_{x}_{y}.jsonl")
            if os.path.exists(ruta):
                with open(ruta) as fh:
                    dic[f] = [json.loads(l) for l in fh]
                os.remove(ruta)
        if fuente == "ambas":
            combinar(dic, motivos)
        feats = [ft for f in elegidas for ft in dic.get(f, [])]
        if not feats:
            continue
        for ft in feats:
            cuenta[ft["properties"]["fuente"]] = cuenta.get(ft["properties"]["fuente"], 0) + 1
            con_altura += "altura_m" in ft["properties"]
        with open(os.path.join(tmp, comun.nombre_mosaico(x, y, "geojson")), "w") as fh:
            json.dump({"type": "FeatureCollection", "features": feats}, fh, separators=(",", ":"))
    shutil.rmtree(partes)
    comun.escribir_indice(tmp, {
        "capa": "edificios", "formato": "GeoJSON (WGS84), un FeatureCollection por mosaico XYZ",
        "zoom": comun.ZOOM, "fuente": fuente, "principal": C["principal"], "leidos": total, "guardados": cuenta,
        "con_altura": con_altura, "descartados": motivos,
        "limpieza": {k: C[k] for k in ("area_min_m2", "area_max_m2", "simplificar_m", "vertices_max")},
        "confianza_min": {f: C[f]["confianza_min"] for f in elegidas},
        "atribucion": [C[f]["atribucion"] for f in elegidas], "generado": time.strftime("%Y-%m-%d"),
        "mosaicos": sorted(f"{x}_{y}" for x, y in mosaicos)})
    shutil.rmtree(CAPA, ignore_errors=True)
    os.replace(tmp, CAPA)
    print(f"Capa: {sum(cuenta.values()):,} edificios {cuenta}, {con_altura:,} con altura; descartados {motivos}")


# ---------------------------------------------------------------- lectura de la capa (importador)
def hay_capa():
    return os.path.exists(os.path.join(CAPA, "indice.json"))


def leer_capa(lat_min, lon_min, lat_max, lon_max):
    """Features de los mosaicos que tocan la caja dada."""
    for x, y in comun.mosaicos_en(lat_min, lon_min, lat_max, lon_max):
        ruta = os.path.join(CAPA, comun.nombre_mosaico(x, y, "geojson"))
        if os.path.exists(ruta):
            with open(ruta) as f:
                yield from json.load(f)["features"]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("accion", choices=["bajar", "procesar"])
    ap.add_argument("--fuente", default=None, help="ms, google o ambas (por omisión, la de config)")
    a = ap.parse_args()
    if a.accion == "bajar":
        f = a.fuente or C["fuente"]
        if f in ("ms", "ambas"):
            bajar_ms()
        if f in ("google", "ambas"):
            bajar_google()
    else:
        procesar()


if __name__ == "__main__":
    main()
