"""Gancho entre las capas de mapa/fuentes/ y el importador (mapa/importar_osm.py).

El importador solo llama a estas funciones; toda la lógica de las capas vive aquí
para no estorbar los cambios del importador. Coordenadas: metros del juego
(+X este, +Z sur, origen en config_mapa.json).

- huellas(...)        edificios reales de ML que no se enciman con OSM ni con calles,
                      con los arreglos de manzana (fachada al paño, lotes por
                      fachada y casas en los huecos de las hileras; manzanas.py).
- negocios_denue(...) negocios del DENUE con su giro (fachada) ya resuelto.
- asignar_denue(...)  pone la fachada de cada negocio DENUE en su edificio (OSM gana).
- zona_cuadro(...)    colonia / CP / municipio en rejilla de 50 m para un cuadro.
- num_tramo(...)      rango de numeración [ini, fin, pares] de un tramo de calle.
"""
import json, math, os, sys, zlib

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import comun, denue, edificios as capa_edificios, colonias, numeracion, manzanas

_P = None
_CFGM = None
_zonas = None
_num = None
_rv = None  # calles del último sector (rejilla de manzanas.rejilla_vias), para asignar_denue


def iniciar(cfg_mapa):
    global _P, _CFGM
    _CFGM = cfg_mapa
    _P = comun.Proyeccion(cfg_mapa["origen"]["lat"], cfg_mapa["origen"]["lon"])


def huella(activas):
    """Hash de todo lo de mapa/fuentes que afecta al importador (código, config y
    el indice.json de cada capa activa): si cambia, los sectores se rehacen."""
    import hashlib
    h = hashlib.sha1(json.dumps(activas, sort_keys=True).encode())
    rutas = [os.path.join(comun.AQUI, n) for n in sorted(os.listdir(comun.AQUI)) if n.endswith((".py", ".json"))]
    carpetas = {"denue": denue.CAPA, "huellas": capa_edificios.CAPA, "colonias": colonias.CAPA, "numeracion": numeracion.CAPA}
    rutas += [os.path.join(carpetas[k], "indice.json") for k, v in sorted(activas.items()) if v]
    for r in rutas:
        with open(r, "rb") as f:
            h.update(f.read())
    return h.hexdigest()


def disponibles():
    return {"denue": denue.hay_capa(), "huellas": capa_edificios.hay_capa(),
            "colonias": colonias.hay_capa(), "numeracion": numeracion.hay_capa()}


def _caja_latlon(x0, z0, x1, z1):
    la0, lo0 = _P.a_latlon(x0, z1)
    la1, lo1 = _P.a_latlon(x1, z0)
    return min(la0, la1), min(lo0, lo1), max(la0, la1), max(lo0, lo1)


def _centro(pts):
    return sum(p[0] for p in pts) / len(pts), sum(p[1] for p in pts) / len(pts)


def _dentro(x, z, pts):
    ok = False
    j = len(pts) - 1
    for i in range(len(pts)):
        xi, zi = pts[i]; xj, zj = pts[j]
        if (zi > z) != (zj > z) and x < (xj - xi) * (z - zi) / (zj - zi + 1e-12) + xi:
            ok = not ok
        j = i
    return ok


def _muestras(pts, n=4):
    """Puntos de una rejilla n x n dentro del polígono (para medir traslapes)."""
    xs = [p[0] for p in pts]; zs = [p[1] for p in pts]
    sal = []
    for i in range(n):
        for j in range(n):
            x = min(xs) + (max(xs) - min(xs)) * (i + 0.5) / n
            z = min(zs) + (max(zs) - min(zs)) * (j + 0.5) / n
            if _dentro(x, z, pts):
                sal.append((x, z))
    return sal or [_centro(pts)]


# ---------------------------------------------------------------- huellas
def huellas(ventana, osm, vias, en_region, pisos_por_defecto, celda=40.0):
    """Huellas ML de la ventana (x0, z0, x1, z1) que no se enciman con edificios de
    OSM (OSM gana) ni caen sobre calles. Devuelve edificios en el formato del
    importador: {"id", "p", "h", "ml": fuente}."""
    G = _CFGM_fuentes()
    tras = G["traslape_max"]
    urbano = manzanas.densidad(vias, _CFGM["relleno"])
    rej = {}

    def meter(clave, cosa, xs, zs):
        for cx in range(math.floor(min(xs) / celda), math.floor(max(xs) / celda) + 1):
            for cz in range(math.floor(min(zs) / celda), math.floor(max(zs) / celda) + 1):
                rej.setdefault((clave, cx, cz), []).append(cosa)

    for e in osm:
        meter("o", e["p"], [p[0] for p in e["p"]], [p[1] for p in e["p"]])
    for v in vias:
        if v["t"] in ("footway", "path"):
            continue
        for (x0, z0), (x1, z1) in zip(v["p"], v["p"][1:]):
            m = v["w"] / 2
            meter("v", (x0, z0, x1, z1, m), [x0 - m, x1 + m], [z0 - m, z1 + m])

    def en_calle(x, z):
        for x0, z0, x1, z1, m in rej.get(("v", math.floor(x / celda), math.floor(z / celda)), ()):
            dx, dz = x1 - x0, z1 - z0
            l2 = dx * dx + dz * dz or 1e-9
            t = max(0.0, min(1.0, ((x - x0) * dx + (z - z0) * dz) / l2))
            if math.hypot(x - x0 - t * dx, z - z0 - t * dz) < m:
                return True
        return False

    def en_osm(x, z):
        return any(_dentro(x, z, p) for p in rej.get(("o", math.floor(x / celda), math.floor(z / celda)), ()))

    sal, motivos = [], {"osm": 0, "calle": 0, "confianza": 0}
    x0, z0, x1, z1 = ventana
    for ft in capa_edificios.leer_capa(*_caja_latlon(x0, z0, x1, z1)):
        anillo = ft["geometry"]["coordinates"][0][:-1]
        pts = [[round(c, 2) for c in _P.a_metros(lat, lon)] for lon, lat in anillo]
        cx, cz = _centro(pts)
        if not (x0 <= cx <= x1 and z0 <= cz <= z1) or not en_region(cx, cz):
            continue
        pr = ft["properties"]
        # la capa trae Google desde confianza_min (0.70); fuera de la ciudad densa se
        # pide confianza_min_rural (0.75): ahí lo de 0.70-0.75 suele ser falso
        if pr["fuente"] == "google" and pr.get("confianza", 1.0) < G["confianza_min_rural"] and not urbano(cx, cz):
            motivos["confianza"] += 1
            continue
        m = _muestras(pts)
        if sum(en_osm(x, z) for x, z in m) > tras * len(m) or \
                any(_dentro(*_centro(o), pts) for o in rej.get(("o", math.floor(cx / celda), math.floor(cz / celda)), ())):
            motivos["osm"] += 1
            continue
        if sum(en_calle(x, z) for x, z in m) > tras * len(m):
            motivos["calle"] += 1
            continue
        if _area(pts) < 0:
            pts.reverse()  # mismo sentido de giro que los polígonos de OSM proyectados
        hid = "h%08x" % zlib.crc32(("%.6f,%.6f" % tuple(anillo[0])).encode())
        h = pr.get("altura_m") or pisos_por_defecto({}, hid)
        e = {"id": hid, "p": pts, "h": round(h, 1), "ml": pr["fuente"]}
        if pr.get("altura_m"):
            e["h_real"] = True
        sal.append(e)
    sal.sort(key=lambda e: e["id"])
    if G.get("arreglar_manzanas", True):
        sal = _arreglar_manzanas(sal, ventana, osm, vias, en_region, urbano, motivos)
    for e in sal:
        e.pop("h_real", None)
    return sal, motivos


def _arreglar_manzanas(sal, ventana, osm, vias, en_region, urbano, motivos):
    """Huellas -> fachadas al paño de la banqueta, lotes por fachada en las huellas
    grandes y casas pegadas en los huecos de las hileras (ver manzanas.py)."""
    global _rv
    G = _CFGM_fuentes()
    R = _CFGM["relleno"]
    banq = R["banqueta_m"]
    piso = _CFGM["edificios"]["altura_por_piso"]
    pisos, pesos = zip(*[(int(k), w) for k, w in R["pisos_pesos"].items()])
    rv = _rv = manzanas.rejilla_vias(vias)
    rb = manzanas.Rejilla(30.0)
    for e in osm:
        rb.meter(e, *manzanas.caja(e["p"]))
    for e in sal:
        rb.meter(e, *manzanas.caja(e["p"]))
    # 1) fachada al paño de la banqueta
    adelantadas = 0
    for e in sal:
        if urbano(*_centro(e["p"])):
            adelantadas += manzanas.adelantar(e, rv, rb, G, banq)
    # 2) lotes por fachada (no en edificios de una institución grande del DENUE)
    grandes = manzanas.Rejilla(60.0)
    if denue.hay_capa():
        nog = set(G["no_subdividir_giros"])
        for n in negocios_denue(ventana, en_region):
            if n["giros"] and n["giros"][0] in nog and n["estrato"] >= G["no_subdividir_estrato"]:
                grandes.meter((n["x"], n["z"]), n["x"], n["z"], n["x"], n["z"])
    salida, subdivididas, lotes = [], 0, 0
    for e in sal:
        a = abs(_area(e["p"]))
        cx, cz = _centro(e["p"])
        if a <= G["lote_area_max_m2"] and urbano(cx, cz) and not any(
                _dentro(x, z, e["p"]) for x, z in grandes.cerca(*manzanas.caja(e["p"]))):
            ls = manzanas.subdividir(e, rv, G, pisos, pesos, piso)
            if ls:
                salida += ls
                subdivididas += 1
                lotes += len(ls)
                continue
        salida.append(e)
    # 3) casas en los huecos de las hileras
    huecos = manzanas.rellenar_huecos(osm + salida, vias, rv, urbano, en_region, G, R, piso)
    motivos.update(adelantadas=adelantadas, subdivididas=subdivididas, lotes=lotes, huecos=len(huecos))
    return salida + huecos


def _area(pts):
    return sum(pts[k][0] * pts[(k + 1) % len(pts)][1] - pts[(k + 1) % len(pts)][0] * pts[k][1] for k in range(len(pts))) / 2


def _CFGM_fuentes():
    return comun.CFG["gancho"]


# ---------------------------------------------------------------- DENUE
def negocios_denue(ventana, en_region):
    """[{"id", "x", "z", "giros", "estrato"}] de la ventana (x0, z0, x1, z1)."""
    x0, z0, x1, z1 = ventana
    sal = []
    for d in denue.leer_capa(*_caja_latlon(x0, z0, x1, z1)):
        x, z = _P.a_metros(float(d["lat"]), float(d["lon"]))
        if not (x0 <= x <= x1 and z0 <= z <= z1) or not en_region(x, z):
            continue
        sal.append({"id": "d%s,%s,%s" % (d["lat"], d["lon"], d["scian"]), "x": x, "z": z,
                    "giros": denue.giro_de(d["scian"], d["cencom"]), "estrato": int(d["estrato"] or 0)})
    sal.sort(key=lambda n: (-n["estrato"], n["id"]))  # los grandes escogen primero
    return sal


def hay_denue_en(x, z):
    """¿La capa DENUE cubre este punto? (hay archivo para su mosaico)."""
    lat, lon = _P.a_latlon(x, z)
    return os.path.exists(os.path.join(denue.CAPA, comun.nombre_mosaico(*comun.mosaico(lat, lon), "csv")))


def asignar_denue(edificios, negocios, osm_puestos, locales, celda=30.0):
    """Fachada de cada negocio DENUE en el frente de su edificio: el que lo contiene
    o el frente más cercano a < distancia_max_m; si no hay, el frente libre más
    cercano de la misma manzana (sin cruzar calle) a < distancia_manzana_m. Cada
    edificio aguanta un local por cada ancho_local_m de frente (varios locales
    por edificio, en bahías distintas: "tiendas": [[giro, bahía], ...]; "tienda"
    es el primero). OSM gana: los edificios que ya tienen tienda de OSM no se
    tocan, y si a < distancia_duplicado_osm_m hay un negocio de OSM del mismo giro
    se toma como el mismo (no se duplica). osm_puestos: [(x, z, opciones)]. Giros
    sin fachada en el atlas: el edificio queda con "giro" (planta baja genérica)."""
    G = comun.CFG["denue_giros"]
    dmax, ddup = G["distancia_max_m"], G["distancia_duplicado_osm_m"]
    dext = G.get("distancia_manzana_m", dmax) if _rv is not None else dmax
    ancho_local = G.get("ancho_local_m", 1e9)
    fmin, fmin_grande = G.get("frente_min_local_m", 0.0), G.get("frente_min_grande_m", 0.0)
    grandes = set(_CFGM_fuentes().get("no_subdividir_giros", []))
    bahia_m = _CFGM["texturas"]["ancho_bahia_m"]
    pisos_grandes = G.get("pisos_grandes", {})
    alto_piso = _CFGM["edificios"]["altura_por_piso"]
    rejilla = {}
    for e in edificios:
        if "f" not in e or "tienda" in e or e.get("lote") == 2:
            continue
        n = len(e["p"])
        a, b = e["p"][e["f"] % n], e["p"][(e["f"] + 1) % n]
        L = math.hypot(b[0] - a[0], b[1] - a[1])
        cap = max(1, int(L / ancho_local))
        for x, z in (a, b, ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)):
            rejilla.setdefault((math.floor(x / celda), math.floor(z / celda)), set()).add(id(e))
        e["_seg"] = (a[0], a[1], b[0], b[1], L, cap)
    por_id = {id(e): e for e in edificios if "_seg" in e}
    osm_rej = {}
    for x, z, ops in osm_puestos:
        osm_rej.setdefault((math.floor(x / celda), math.floor(z / celda)), []).append((x, z, set(ops)))
    r = {"puestos": 0, "sin_fachada": 0, "sin_giro": 0, "sin_edificio": 0, "duplicado_osm": 0, "en_manzana": 0}
    usados = {}  # id(e) -> [giros]

    def cruza_calle(x0, z0, x1, z1):
        for vx0, vz0, vx1, vz1, m, t in _rv.cerca(min(x0, x1), min(z0, z1), max(x0, x1), max(z0, z1)):
            if t in ("footway", "path", "service"):
                continue
            d1 = (vx1 - vx0) * (z0 - vz0) - (vz1 - vz0) * (x0 - vx0)
            d2 = (vx1 - vx0) * (z1 - vz0) - (vz1 - vz0) * (x1 - vx0)
            d3 = (x1 - x0) * (vz0 - z0) - (z1 - z0) * (vx0 - x0)
            d4 = (x1 - x0) * (vz1 - z0) - (z1 - z0) * (vx1 - x0)
            if (d1 > 0) != (d2 > 0) and (d3 > 0) != (d4 > 0):
                return True
        return False

    alcance = math.ceil(dext / celda)
    for n in negocios:
        giros = n["giros"]
        if not giros:
            r["sin_giro"] += 1
            continue
        cx, cz = math.floor(n["x"] / celda), math.floor(n["z"] / celda)
        con = [g for g in giros if g in locales]
        if con and any(math.hypot(x - n["x"], z - n["z"]) < ddup and ops & set(con)
                       for dx in (-1, 0, 1) for dz in (-1, 0, 1) for x, z, ops in osm_rej.get((cx + dx, cz + dz), ())):
            r["duplicado_osm"] += 1
            continue
        minimo = fmin_grande if giros[0] in grandes else fmin
        cand = set()
        for dx in range(-alcance, alcance + 1):
            for dz in range(-alcance, alcance + 1):
                cand |= rejilla.get((cx + dx, cz + dz), set())
        opciones = []
        for k in cand:
            e = por_id[k]
            x0, z0, x1, z1, L, cap = e["_seg"]
            u = usados.get(k, ())
            if len(u) >= cap or L < minimo or (u and (giros[0] in grandes or u[0] in grandes)):
                continue  # escuela, templo, hospital...: el edificio entero es suyo
            if _dentro(n["x"], n["z"], e["p"]):
                d, px, pz = 0.0, n["x"], n["z"]
            else:
                d, px, pz, _ = manzanas.dist_seg(n["x"], n["z"], x0, z0, x1, z1)
            if d <= dext:
                opciones.append((d, len(usados.get(k, ())), str(e["id"]), k, px, pz))
        opciones.sort()
        mejor = None
        for d, _, _, k, px, pz in opciones:
            if d <= dmax:
                mejor = (k, False)
                break
            if not cruza_calle(n["x"], n["z"], px, pz):  # más lejos: solo en la misma manzana
                mejor = (k, True)
                break
        if mejor is None:
            r["sin_edificio"] += 1
            continue
        k, lejos = mejor
        e = por_id[k]
        if con:
            usados.setdefault(k, []).append(con[zlib.crc32(n["id"].encode()) % len(con)])
            r["puestos"] += 1
            r["en_manzana"] += lejos
        elif k not in usados:
            e["giro"] = giros[0]  # sin fachada todavía (ver reporte_giros.json)
            usados[k] = []
            r["sin_fachada"] += 1
        else:
            r["sin_edificio"] += 1
    for k, gs in usados.items():
        e = por_id[k]
        if not gs:
            continue
        e["tienda"] = gs[0]
        e["fuente_tienda"] = "denue"
        if gs[0] in pisos_grandes and (e.get("ml") or e.get("gen")):  # (OSM trae su altura) una escuela o un templo no es una casa de 3 pisos
            e["h"] = round(pisos_grandes[gs[0]] * alto_piso, 1)
        if len(gs) > 1:
            L = e["_seg"][4]
            B = max(1, math.floor(L / bahia_m + 0.5))  # mismas bahías que el generador
            e["tiendas"] = [[g, math.floor((i + 0.5) * B / len(gs))] for i, g in enumerate(gs)]
    for e in por_id.values():
        del e["_seg"]
    return r


# ---------------------------------------------------------------- zonas y numeración
def zona_cuadro(ci, cj, tam, paso=50.0):
    """Colonia/CP/municipio en una rejilla de `paso` m del cuadro (ci, cj):
    {"paso": 50, "nombres": [[colonia, cp, municipio], ...], "celdas": [índice o -1]}
    con celdas por renglones (z) y luego columnas (x), desde la esquina (ci*tam, cj*tam)."""
    global _zonas
    if _zonas is None:
        _zonas = colonias.Consulta()
    n = int(round(tam / paso))
    nombres, idx, celdas = [], {}, []
    for j in range(n):
        for i in range(n):
            lat, lon = _P.a_latlon(ci * tam + (i + 0.5) * paso, cj * tam + (j + 0.5) * paso)
            z = _zonas.zona(lat, lon)
            if z is None:
                celdas.append(-1)
                continue
            if z not in idx:
                idx[z] = len(nombres)
                nombres.append(list(z))
            celdas.append(idx[z])
    if not nombres:
        return None
    return {"paso": paso, "nombres": nombres, "celdas": celdas}


def num_tramo(via_id, k):
    global _num
    if _num is None:
        _num = numeracion.Consulta()
    return _num.num(via_id, k)
