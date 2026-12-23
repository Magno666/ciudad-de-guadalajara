#!/usr/bin/env python3
"""Saca del pbf local (mapa/osm/zmg.osm.pbf) las líneas del Tren Ligero de
Guadalajara (route=light_rail/subway con ref TL-*) y sus estaciones con su
nombre real, y escribe mapa/tren_ligero/tren_ligero.json (chico, versionable).

No toca los cuadros ni el intermedio: el juego lo lee aparte
(scripts/tren/tren_ligero.gd). Coordenadas en metros locales igual que
mapa/importar_osm.py (origen = Catedral; +X = este, -Z = norte).

Uso:  python3 -I mapa/tren_ligero/extraer_tren.py [--pbf ruta] [--salida ruta]
Necesita el comando `osmium` (osmium-tool). Datos © colaboradores de
OpenStreetMap (ODbL).
"""
import argparse, json, math, os, re, subprocess, sys, tempfile

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CFG = json.load(open(os.path.join(RAIZ, "config_mapa.json")))
LAT0, LON0 = CFG["origen"]["lat"], CFG["origen"]["lon"]
M_LAT = 110574.0
M_LON = 111320.0 * math.cos(math.radians(LAT0))

# Una relación por línea (un sentido basta: el trazo y las estaciones son los mismos).
LINEAS = {
    "TL-1": {"id": "L1", "nombre": "Línea 1"},
    "TL-2": {"id": "L2", "nombre": "Línea 2"},
    "TL-3": {"id": "L3", "nombre": "Línea 3"},
    "TL-4": {"id": "L4", "nombre": "Línea 4"},
}
COLORES = {"orange": "#f08a00"}
# Paradas de líneas distintas a menos de esto (m) son la misma estación (transbordo).
RADIO_TRANSBORDO = 450.0
RADIO_ACCESO = 140.0   # busca un acceso a la calle (subway_entrance) hasta aquí
TOLERANCIA_TRAZO = 6.0  # simplificación Douglas-Peucker (m)
# Nombres reales de las estaciones que en OSM vienen sin acentos o con sufijos.
CORRECCIONES = {
    "Division del Norte": "División del Norte",
    "Avila Camacho": "Ávila Camacho",
    "Cristobal de Oñate": "Cristóbal de Oñate",
    "Belisario Dominguez": "Belisario Domínguez",
    "Independencia L3": "Independencia",
}

# Nombre final por id, cotejado con es.wikipedia (Línea 2 y Línea 3 del Tren
# Ligero de Guadalajara), 2026-12-20. OSM las junta en una sola parada de
# transbordo: la L2 la llama Plaza Universidad y la L3 Guadalajara Centro.
NOMBRE_FINAL = {
    "l2_plaza_universidad": "Plaza Universidad / Guadalajara Centro",
    "l3_la_normal_cetram": "La Normal",
}


def a_metros(lat, lon):
    return ((lon - LON0) * M_LON, -(lat - LAT0) * M_LAT)


def dec(s):
    return re.sub(r"%([0-9a-fA-F]+)%", lambda m: chr(int(m.group(1), 16)), s)


def leer_opl(ruta):
    objs = {}
    for linea in open(ruta, encoding="utf-8"):
        partes = linea.rstrip("\n").split(" ")
        o = {"id": partes[0], "tags": {}}
        for f in partes[1:]:
            if f:
                o[f[0]] = f[1:]
        if o.get("T"):
            for kv in o["T"].split(","):
                k, _, v = kv.partition("=")
                o["tags"][dec(k)] = dec(v)
        if partes[0][0] == "n" and o.get("x"):
            o["xz"] = a_metros(float(o["y"]), float(o["x"]))
        objs[partes[0]] = o
    return objs


def miembros(rel):
    for m in rel.get("M", "").split(","):
        if m:
            ref, _, rol = m.partition("@")
            yield ref, rol


def encadenar(vias):
    """Une las vías (listas de ids de nodo) en el orden de la relación, volteando
    las que vengan al revés. Devuelve [(id_nodo, id_via)]."""
    trazo = []
    for wid, nds in vias:
        if not trazo:
            trazo = [(n, wid) for n in nds]
            continue
        ult = trazo[-1][0]
        if nds[0] == ult:
            trazo += [(n, wid) for n in nds[1:]]
        elif nds[-1] == ult:
            trazo += [(n, wid) for n in reversed(nds[:-1])]
        elif len(trazo) > 1 and trazo[0][0] in (nds[0], nds[-1]) and len(trazo) == len(vias[0][1]):
            # la primera vía venía al revés
            trazo.reverse()
            trazo += [(n, wid) for n in (nds[1:] if nds[0] == trazo[-1][0] else reversed(nds[:-1]))]
        else:
            # hueco: se pega por el extremo más cercano
            trazo += [(n, wid) for n in nds]
    return trazo


def douglas(pts, tol):
    if len(pts) < 3:
        return list(range(len(pts)))
    keep = [False] * len(pts)
    keep[0] = keep[-1] = True
    pila = [(0, len(pts) - 1)]
    while pila:
        a, b = pila.pop()
        ax, az = pts[a]
        bx, bz = pts[b]
        dx, dz = bx - ax, bz - az
        L = math.hypot(dx, dz) or 1e-9
        mejor, im = -1.0, -1
        for i in range(a + 1, b):
            d = abs((pts[i][0] - ax) * dz - (pts[i][1] - az) * dx) / L
            if d > mejor:
                mejor, im = d, i
        if mejor > tol:
            keep[im] = True
            pila += [(a, im), (im, b)]
    return [i for i, k in enumerate(keep) if k]


def nivel_via(tags):
    if tags.get("tunnel") in ("yes", "building_passage") or tags.get("location") == "underground":
        return "subterranea"
    if tags.get("bridge") in ("yes", "viaduct"):
        return "elevada"
    try:
        capa = float(tags.get("layer", "0"))
    except ValueError:
        capa = 0.0
    if capa < 0:
        return "subterranea"
    if capa > 0:
        return "elevada"
    return "superficie"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--pbf", default=os.path.join(RAIZ, "osm", "zmg.osm.pbf"))
    ap.add_argument("--salida", default=os.path.join(RAIZ, "tren_ligero", "tren_ligero.json"))
    a = ap.parse_args()

    with tempfile.TemporaryDirectory() as tmp:
        filtrado = os.path.join(tmp, "tren.osm.pbf")
        opl = os.path.join(tmp, "tren.opl")
        subprocess.run(["osmium", "tags-filter", a.pbf,
                        "r/route=light_rail,subway", "n/railway=station,stop,subway_entrance",
                        "-o", filtrado, "--overwrite"], check=True)
        subprocess.run(["osmium", "cat", filtrado, "-f", "opl", "-o", opl, "--overwrite"], check=True)
        objs = leer_opl(opl)

    # elige por línea la relación con más paradas
    elegidas = {}
    for o in objs.values():
        t = o["tags"]
        if o["id"][0] != "r" or t.get("type") != "route" or t.get("ref") not in LINEAS:
            continue
        paradas = sum(1 for ref, rol in miembros(o) if ref[0] == "n" and rol.startswith("stop"))
        if paradas > elegidas.get(t["ref"], (None, -1))[1]:
            elegidas[t["ref"]] = (o, paradas)

    estaciones_osm = [o for o in objs.values() if o["id"][0] == "n" and o["tags"].get("railway") == "station" and "xz" in o]
    accesos = [o for o in objs.values() if o["id"][0] == "n" and o["tags"].get("railway") == "subway_entrance"
               and o["tags"].get("level", "0") not in ("-1", "-2") and "xz" in o]

    lineas, estaciones = [], []
    for ref in sorted(elegidas):
        rel, _ = elegidas[ref]
        info = LINEAS[ref]
        vias = []
        paradas = []
        for mref, rol in miembros(rel):
            o = objs.get(mref)
            if o is None:
                continue
            if mref[0] == "w" and rol not in ("platform",) and o["tags"].get("railway") in ("light_rail", "subway", "rail"):
                vias.append((mref, o["N"].split(",")))
            elif mref[0] == "n" and rol.startswith("stop") and "xz" in o:
                paradas.append(o)
        cadena = [(n, w) for n, w in encadenar(vias) if "xz" in objs.get(n, {})]
        pts = [objs[n]["xz"] for n, _ in cadena]
        niveles = [nivel_via(objs[w]["tags"]) for _, w in cadena]
        # distancia acumulada sobre el trazo completo
        acum = [0.0]
        for i in range(1, len(pts)):
            acum.append(acum[-1] + math.dist(pts[i - 1], pts[i]))
        huecos = [round(math.dist(pts[i - 1], pts[i])) for i in range(1, len(pts)) if math.dist(pts[i - 1], pts[i]) > 400]
        if huecos:
            print("  ojo: %s tiene saltos de %s m en el trazo" % (info["nombre"], huecos))
        idx = douglas(pts, TOLERANCIA_TRAZO)
        # guarda también los cambios de nivel para no perder túneles cortos
        cambios = {i for i in range(1, len(niveles)) if niveles[i] != niveles[i - 1]} | {i - 1 for i in range(1, len(niveles)) if niveles[i] != niveles[i - 1]}
        idx = sorted(set(idx) | cambios)
        trazo = [[round(pts[i][0], 1), round(pts[i][1], 1)] for i in idx]
        nivel_trazo = [niveles[i] for i in idx]

        def proyectar(xz):
            mejor = (1e18, 0.0, 0)
            for i in range(1, len(pts)):
                ax, az = pts[i - 1]
                bx, bz = pts[i]
                dx, dz = bx - ax, bz - az
                L2 = dx * dx + dz * dz or 1e-9
                t = max(0.0, min(1.0, ((xz[0] - ax) * dx + (xz[1] - az) * dz) / L2))
                px, pz = ax + dx * t, az + dz * t
                d = math.hypot(xz[0] - px, xz[1] - pz)
                if d < mejor[0]:
                    mejor = (d, acum[i - 1] + math.sqrt(L2) * t, i)
            return mejor

        ids_linea = []
        for p in paradas:
            nombre = p["tags"].get("name", "").strip()
            xz = p["xz"]
            # el nombre de la estación (railway=station) suele traer acentos completos
            cerca = min(estaciones_osm, key=lambda s: math.dist(s["xz"], xz), default=None)
            if cerca and math.dist(cerca["xz"], xz) < 120 and cerca["tags"].get("name"):
                n2 = cerca["tags"]["name"].replace("Estación ", "").strip()
                if n2.lower().replace("á", "a").replace("í", "i").replace("é", "e").replace("ó", "o").replace("ú", "u") == \
                        nombre.lower().replace("á", "a").replace("í", "i").replace("é", "e").replace("ó", "o").replace("ú", "u"):
                    nombre = n2
            nombre = CORRECCIONES.get(nombre, nombre)
            if not nombre:
                continue
            d, km, i = proyectar(xz)
            nivel = niveles[min(i, len(niveles) - 1)]
            # acceso a la calle: entrada más cercana (subway_entrance a nivel de calle)
            acceso = list(xz)
            if nivel == "subterranea":
                ent = min(accesos, key=lambda s: math.dist(s["xz"], xz), default=None)
                if ent and math.dist(ent["xz"], xz) < RADIO_ACCESO:
                    acceso = list(ent["xz"])
            # dirección de la vía en la parada (para orientar el letrero)
            i2 = max(1, min(i, len(pts) - 1))
            dirx, dirz = pts[i2][0] - pts[i2 - 1][0], pts[i2][1] - pts[i2 - 1][1]
            # ¿transbordo con una estación ya registrada de otra línea?
            existe = None
            for e in estaciones:
                mismo = _norm(e["nombre"]) == _norm(nombre)
                dist = math.dist(e["pos"], xz)
                if info["id"] not in e["lineas"] and (dist < 120 or (mismo and dist < RADIO_TRANSBORDO)):
                    existe = e
                    break
            if existe:
                existe["lineas"].append(info["id"])
                existe["km"][info["id"]] = round(km, 1)
                ids_linea.append(existe["id"])
                continue
            eid = "%s_%s" % (info["id"].lower(), _norm(nombre).replace(" ", "_"))
            estaciones.append({
                "id": eid, "nombre": nombre, "lineas": [info["id"]],
                "pos": [round(xz[0], 1), round(xz[1], 1)],
                "acceso": [round(acceso[0], 1), round(acceso[1], 1)],
                "rumbo": round(math.atan2(dirx, dirz), 3),
                "nivel": nivel, "km": {info["id"]: round(km, 1)},
            })
            ids_linea.append(eid)
        # ordena las estaciones por su distancia sobre el trazo
        ids_linea.sort(key=lambda e: next(x for x in estaciones if x["id"] == e)["km"][info["id"]])
        color = rel["tags"].get("colour", "#888888")
        lineas.append({
            "id": info["id"], "nombre": info["nombre"], "ref": ref,
            "color": COLORES.get(color, color),
            "desde": rel["tags"].get("from", ""), "hasta": rel["tags"].get("to", ""),
            "largo_m": round(acum[-1]),
            "trazo": trazo, "nivel": nivel_trazo,
            "estaciones": ids_linea, "osm_relacion": int(rel["id"][1:]),
        })
        print("%s: %d estaciones, %.1f km, %d puntos de trazo" % (info["nombre"], len(ids_linea), acum[-1] / 1000, len(trazo)))

    for e in estaciones:
        e["nombre"] = NOMBRE_FINAL.get(e["id"], e["nombre"])
    salida = {
        "_nota": "Generado por mapa/tren_ligero/extraer_tren.py desde OpenStreetMap "
                 "(© colaboradores de OpenStreetMap, ODbL). Metros locales, origen = Catedral.",
        "lineas": lineas, "estaciones": estaciones,
    }
    os.makedirs(os.path.dirname(a.salida), exist_ok=True)
    with open(a.salida, "w", encoding="utf-8") as f:
        json.dump(salida, f, ensure_ascii=False, separators=(",", ":"))
    print("%d estaciones (%d con transbordo) → %s (%d KB)" % (
        len(estaciones), sum(1 for e in estaciones if len(e["lineas"]) > 1), a.salida, os.path.getsize(a.salida) // 1024))


def _norm(s):
    s = s.lower()
    for a, b in (("á", "a"), ("é", "e"), ("í", "i"), ("ó", "o"), ("ú", "u"), ("ñ", "n")):
        s = s.replace(a, b)
    return re.sub(r"[^a-z0-9 ]", "", s).strip()


if __name__ == "__main__":
    sys.exit(main())
