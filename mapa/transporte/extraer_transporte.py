#!/usr/bin/env python3
"""Saca del pbf local (mapa/osm/zmg.osm.pbf) lo FÍSICO del transporte y los
parques grandes, y escribe mapa/transporte/transporte.json (versionado; lo lee
scripts/transporte/transporte_visible.gd, ver docs/transporte.md):

- Tren Ligero: las vías (railway=light_rail|subway, sin patios) con su nivel
  real de OSM (tunnel/bridge/layer), el recorrido de cada sentido de cada línea
  (relación route=light_rail|subway con ref TL-*) con la altura relativa de la
  vía por punto (viaducto, a nivel, túnel; rampas con pendiente máxima) y las
  bocas de las estaciones subterráneas (railway=subway_entrance) con el nombre
  de la estación más cercana.
- Macrobús: recorrido de cada sentido de las troncales (route=bus con ref MC-L1
  «Mi Macro Calzada» y MP-T01 «Mi Macro Periférico», con la ampliación oriente
  de MP-T04 hasta Los Conejos) y sus estaciones (miembros platform, más los
  andenes sueltos de la red de la ampliación) con nombre real.
- Parques: leisure=park / sports_centre / garden, natural=wood, landuse=forest
  con nombre a menos de RADIO_PARQUES de la Catedral y más de AREA_MIN m² (o
  en PARQUES_SIEMPRE), con lo que traen adentro (agua, andadores, juegos,
  bancas, canchas).

Coordenadas en metros locales igual que mapa/importar_osm.py (origen =
Catedral; +X = este, +Z = sur). No toca cuadros ni intermedio.

Uso:  python3 -I mapa/transporte/extraer_transporte.py [--pbf ruta] [--salida ruta]
Necesita `osmium` (osmium-tool). Datos © colaboradores de OpenStreetMap (ODbL).
"""
import argparse, json, math, os, re, subprocess, sys, tempfile

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CFG = json.load(open(os.path.join(RAIZ, "config_mapa.json")))
LAT0, LON0 = CFG["origen"]["lat"], CFG["origen"]["lon"]
M_LAT = 110574.0
M_LON = 111320.0 * math.cos(math.radians(LAT0))

LINEAS = {"TL-1": "L1", "TL-2": "L2", "TL-3": "L3", "TL-4": "L4"}
# Troncales del Macrobús (ref de OSM -> id en el juego).
MACRO = {"MC-L1": "MC", "MP-T01": "MP"}
MACRO_NOMBRE = {"MC": "Macrobús Calzada", "MP": "Macrobús Periférico"}
# Ampliación oriente del Periférico (Barranca de Huentitán → Los Conejos: Comisaría
# de Guadalajara, El Bethel, Colonia Jalisco, Zapotlanejo, Los Conejos). En OSM la
# relación MP-T01 acaba en Barranca de Huentitán; el tramo nuevo solo está en la
# relación MP-T04 (La Cantera ↔ Los Conejos, sin miembros platform) y sus andenes
# son vías public_transport=platform con network=Mi Macro Periférico sueltas.
AMPLIACION = {"MP": "MP-T04"}
RED_MACRO = {"MP": "Mi Macro Periférico"}
SERVICIOS_FUERA = {"yard", "siding", "spur"}

# Alturas relativas de la vía (m sobre la calle) y pendiente máxima de rampa.
ALTO_VIADUCTO = 9.0
HONDO_TUNEL = -12.0
PENDIENTE = 0.06
# Línea 4: OSM marca "superficie" tramos que en realidad son viaducto
# (docs/tren_ligero.md); si un tramo a nivel queda entre dos viaductos a menos
# de esto, se toma como viaducto.
UNIR_VIADUCTO_M = 900.0

RADIO_PARQUES = 8500.0
AREA_MIN = 20000.0          # m² (2 ha)
# Parques icónicos que van aunque sean chicos o tengan otra etiqueta.
PARQUES_SIEMPRE = ("Unidad Deportiva Tucson", "Bosque Los Colomos", "Parque Alcalde",
                   "Parque de la Revolución", "Parque Agua Azul", "Parque Ávila Camacho",
                   "Parque González Gallo", "Parque Liberación", "Parque Morelos",
                   "Jardín del Santuario de Nuestra Señora de Guadalupe", "Parque Rojo")
NOMBRE_JUEGO = {
    "Unidad Deportiva Tucson": "Unidad Deportiva Tucson («la Tucson»)",
    "Parque de la Revolución": "Parque Revolución (Parque Rojo)",
    "Jardín del Santuario de Nuestra Señora de Guadalupe": "Jardín del Santuario",
    # estación del Macro Periférico con nombre de club/marca → genérico (como el estadio)
    "Estadio Chivas": "Estadio de Zapopan",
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


def osm_a_opl(pbf, filtros, tmp, nombre):
    filtrado = os.path.join(tmp, nombre + ".pbf")
    opl = os.path.join(tmp, nombre + ".opl")
    subprocess.run(["osmium", "tags-filter", pbf] + filtros + ["-o", filtrado, "--overwrite"],
                   check=True, stderr=subprocess.DEVNULL)
    subprocess.run(["osmium", "cat", filtrado, "-f", "opl", "-o", opl, "--overwrite"], check=True)
    return leer_opl(opl)


def miembros(rel):
    for m in rel.get("M", "").split(","):
        if m:
            ref, _, rol = m.partition("@")
            yield ref, rol


def nodos_via(objs, w):
    return [n for n in objs[w].get("N", "").split(",") if n]


HUECOS = []


def encadenar(vias):
    """Une las vías (ids de nodo) en el orden de la relación, volteando las que
    vengan al revés. Devuelve [(id_nodo, id_via)]."""
    trazo = []
    for k, (wid, nds) in enumerate(vias):
        if not nds:
            continue
        if not trazo:
            trazo = [(n, wid) for n in nds]
            continue
        ult = trazo[-1][0]
        if nds[0] == ult:
            trazo += [(n, wid) for n in nds[1:]]
        elif nds[-1] == ult:
            trazo += [(n, wid) for n in reversed(nds[:-1])]
        elif trazo[0][0] in (nds[0], nds[-1]) and len(set(w for _, w in trazo)) == 1:
            trazo.reverse()
            trazo += [(n, wid) for n in (nds[1:] if nds[0] == trazo[-1][0] else reversed(nds[:-1]))]
        else:
            # hueco: no pega con lo anterior (relación desordenada o incompleta)
            HUECOS.append(wid)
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
        ax, az = pts[a][0], pts[a][1]
        bx, bz = pts[b][0], pts[b][1]
        ah = pts[a][2] if len(pts[a]) > 2 else 0.0
        bh = pts[b][2] if len(pts[b]) > 2 else 0.0
        dx, dz = bx - ax, bz - az
        L = math.hypot(dx, dz) or 1e-9
        mejor, im = -1.0, -1
        for i in range(a + 1, b):
            d = abs((pts[i][0] - ax) * dz - (pts[i][1] - az) * dx) / L
            if len(pts[i]) > 2:
                t = max(0.0, min(1.0, ((pts[i][0] - ax) * dx + (pts[i][1] - az) * dz) / (L * L)))
                d = max(d, abs(pts[i][2] - (ah + (bh - ah) * t)))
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


def acumulado(pts):
    acum = [0.0]
    for i in range(1, len(pts)):
        acum.append(acum[-1] + math.dist(pts[i - 1][:2], pts[i][:2]))
    return acum


def densificar(pts, niveles, paso):
    """Mete puntos cada `paso` m (para que la rampa y el relieve se sigan bien)."""
    out, niv = [pts[0]], [niveles[0]]
    for i in range(1, len(pts)):
        a, b = pts[i - 1], pts[i]
        d = math.dist(a, b)
        n = int(d // paso)
        for j in range(1, n + 1):
            t = j / (n + 1)
            out.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t))
            niv.append(niveles[i])
        out.append(b)
        niv.append(niveles[i])
    return out, niv


def perfil(niveles, acum):
    """Altura relativa de la vía por punto: viaducto/túnel/calle con rampas de
    pendiente máxima PENDIENTE que se comen el tramo a nivel de junto (como en
    la vida real: la rampa es terraplén o trinchera, no puente)."""
    h = [ALTO_VIADUCTO if n == "elevada" else HONDO_TUNEL if n == "subterranea" else 0.0 for n in niveles]
    n = len(h)
    for _ in range(2):
        for i in list(range(1, n)) + list(range(n - 2, -1, -1)):
            pass
    # subir hacia los viaductos (solo en lo que es "superficie")
    for orden in (range(1, n), range(n - 2, -1, -1)):
        paso = 1 if orden.step == 1 else -1
        for i in orden:
            j = i - paso
            if niveles[i] == "superficie" and h[j] > h[i]:
                h[i] = max(h[i], h[j] - PENDIENTE * abs(acum[i] - acum[j]))
    # bajar hacia los túneles (solo en lo que es "superficie" y no está en rampa de subida)
    for orden in (range(1, n), range(n - 2, -1, -1)):
        paso = 1 if orden.step == 1 else -1
        for i in orden:
            j = i - paso
            if niveles[i] == "superficie" and h[j] < h[i] and h[i] <= 0.0:
                h[i] = min(h[i], h[j] + PENDIENTE * abs(acum[i] - acum[j]))
    return h


def unir_viaductos(niveles, acum, linea):
    if linea != "L4":
        return niveles
    niv = list(niveles)
    i = 0
    while i < len(niv):
        if niv[i] != "superficie":
            i += 1
            continue
        j = i
        while j < len(niv) and niv[j] == "superficie":
            j += 1
        antes = niv[i - 1] if i > 0 else None
        despues = niv[j] if j < len(niv) else None
        if antes == "elevada" and despues == "elevada" and acum[j - 1] - acum[i] < UNIR_VIADUCTO_M:
            for k in range(i, j):
                niv[k] = "elevada"
        i = j
    return niv


def proyectar(pts, acum, xz):
    mejor = (1e18, 0.0, 0)
    for i in range(1, len(pts)):
        ax, az = pts[i - 1][0], pts[i - 1][1]
        bx, bz = pts[i][0], pts[i][1]
        dx, dz = bx - ax, bz - az
        L2 = dx * dx + dz * dz or 1e-9
        t = max(0.0, min(1.0, ((xz[0] - ax) * dx + (xz[1] - az) * dz) / L2))
        px, pz = ax + dx * t, az + dz * t
        d = math.hypot(xz[0] - px, xz[1] - pz)
        if d < mejor[0]:
            mejor = (d, acum[i - 1] + math.sqrt(L2) * t, i)
    return mejor


def r1(v):
    return round(v, 1)


def elegir_sentidos(lista, clave):
    """Las dos relaciones (una por sentido) con más `clave`, de distinto origen."""
    lista = sorted(lista, key=clave, reverse=True)
    vistos, elegidas = set(), []
    for r in lista:
        f = r["tags"].get("from", r["id"])
        if f in vistos:
            continue
        vistos.add(f)
        elegidas.append(r)
    return elegidas[:2]


# ------------------------------------------------------------------ relieve

_RELIEVE = {}


def altura_terreno(x, z):
    """Misma cuenta que scripts/relieve.gd (dos triángulos por celda). 0 si no hay capa."""
    car = os.path.join(RAIZ, "relieve")
    ind = _RELIEVE.get("ind")
    if ind is None:
        try:
            ind = json.load(open(os.path.join(car, "indice.json")))
        except OSError:
            ind = {}
        _RELIEVE["ind"] = ind
    if not ind:
        return 0.0
    tam, n, paso, uni = ind["tamano_cuadro_m"], ind["muestras_por_lado"], ind["paso_m"], ind["unidad_m"]
    i, j = math.floor(x / tam), math.floor(z / tam)
    a = _RELIEVE.get((i, j))
    if a is None:
        a = []
        ruta = os.path.join(car, "c_%d_%d.r16" % (i, j))
        if os.path.exists(ruta):
            b = open(ruta, "rb").read()
            if len(b) == 4 + n * n * 2:
                import struct
                base = struct.unpack_from("<i", b, 0)[0]
                a = [(base + v) * uni for v in struct.unpack_from("<%dh" % (n * n), b, 4)]
        _RELIEVE[(i, j)] = a
    if not a:
        return 0.0
    u = (x - i * tam) / paso
    v = (z - j * tam) / paso
    c = min(int(u), n - 2)
    f = min(int(v), n - 2)
    fu, fv = u - c, v - f
    k = f * n + c
    h10, h01 = a[k + 1], a[k + n]
    if fu + fv <= 1.0:
        h00 = a[k]
        return h00 + (h10 - h00) * fu + (h01 - h00) * fv
    h11 = a[k + n + 1]
    return h11 + (h01 - h11) * (1.0 - fu) + (h10 - h11) * (1.0 - fv)


# ------------------------------------------------------------------ tren

def eje_de(a, b, estaciones, lid):
    """Eje de la doble vía: punto medio entre el recorrido de ida (a) y el de
    vuelta (b), cada 10 m. Si el otro sentido está lejos (vía única o un
    hueco en OSM), se queda la de ida. Devuelve la polilínea [x, z, h] y las
    paradas (km sobre el eje)."""
    pa = [(q[0], q[1]) for q in a]
    ha = [q[2] for q in a]
    pts, alt = densificar(pa, ha, 10.0)
    # densificar repite el nivel del punto siguiente: la altura se interpola aquí
    acA = acumulado(pa)
    acP = acumulado(pts)
    def h_en(km):
        for i in range(1, len(acA)):
            if acA[i] >= km:
                t = (km - acA[i - 1]) / max(1e-6, acA[i] - acA[i - 1])
                return ha[i - 1] + (ha[i] - ha[i - 1]) * t
        return ha[-1]
    pb = [(q[0], q[1]) for q in b]
    acB = acumulado(pb)
    out = []
    for p, km in zip(pts, acP):
        d, _, i = proyectar(pb, acB, p)
        h = h_en(km)
        if d < 12.0:
            ax, az = pb[i - 1]
            bx, bz = pb[i]
            dx, dz = bx - ax, bz - az
            L2 = dx * dx + dz * dz or 1e-9
            t = max(0.0, min(1.0, ((p[0] - ax) * dx + (p[1] - az) * dz) / L2))
            q = (ax + dx * t, az + dz * t)
            p = ((p[0] + q[0]) / 2.0, (p[1] + q[1]) / 2.0)
        out.append((p[0], p[1], h))
    idx = douglas(out, 0.25)
    # no más de 40 m entre puntos (la altura del terreno "g" se interpola entre ellos)
    idx2 = [idx[0]]
    for i in idx[1:]:
        k = idx2[-1]
        while i - k > 4:
            k += 4
            idx2.append(k)
        idx2.append(i)
    eje = [[r1(out[i][0]), r1(out[i][1]), round(out[i][2], 2), round(altura_terreno(out[i][0], out[i][1]), 2)]
           for i in idx2]
    ac = acumulado(eje)
    paradas = []
    for e in estaciones:
        if lid not in e["lineas"]:
            continue
        # los transbordos guardan la posición de la primera línea: más holgura
        d, km, _ = proyectar(eje, ac, e["pos"])
        if d < (220 if len(e["lineas"]) > 1 else 60):
            paradas.append([e["id"], r1(km)])
        else:
            print("  ojo: %s %s queda a %.0f m del eje; sin parada" % (lid, e["nombre"], d))
    paradas.sort(key=lambda q: q[1])
    return {"p": eje, "largo": round(ac[-1]), "paradas": paradas}


def tren(pbf, tmp, datos_tren):
    objs = osm_a_opl(pbf, ["w/railway=light_rail,subway", "r/route=light_rail,subway",
                           "n/railway=subway_entrance"], tmp, "tren")
    rels = {}
    for o in objs.values():
        t = o["tags"]
        if o["id"][0] == "r" and t.get("type") == "route" and t.get("ref") in LINEAS:
            rels.setdefault(LINEAS[t["ref"]], []).append(o)

    rutas = {}
    via_linea = {}
    for lid, lista in sorted(rels.items()):
        rutas[lid] = []
        for r in elegir_sentidos(lista, lambda r: sum(1 for m, _ in miembros(r) if m[0] == "w")):
            HUECOS.clear()
            vias = []
            for mref, rol in miembros(r):
                o = objs.get(mref)
                if o and mref[0] == "w" and rol not in ("platform",) and o["tags"].get("railway") in ("light_rail", "subway"):
                    vias.append((mref, nodos_via(objs, mref)))
                    via_linea.setdefault(mref, set()).add(lid)
            cadena = [(n, w) for n, w in encadenar(vias) if "xz" in objs.get(n, {})]
            if HUECOS:
                print("  ojo: %s %s: %d vías no pegan con la anterior" % (lid, r["tags"].get("from"), len(HUECOS)))
            limpia = []
            for n, w in cadena:
                if not limpia or limpia[-1][0] != n:
                    limpia.append((n, w))
            pts = [objs[n]["xz"] for n, _ in limpia]
            niveles = [nivel_via(objs[w]["tags"]) for _, w in limpia]
            pts, niveles = densificar(pts, niveles, 20.0)
            acum = acumulado(pts)
            niveles = unir_viaductos(niveles, acum, lid)
            h = perfil(niveles, acum)
            idx = douglas([(p[0], p[1], hh) for p, hh in zip(pts, h)], 0.5)
            ruta = [[r1(pts[i][0]), r1(pts[i][1]), round(h[i], 2)] for i in idx]
            ac = acumulado(ruta)
            paradas = []
            for e in datos_tren["estaciones"]:
                if lid not in e["lineas"]:
                    continue
                d, km, _ = proyectar(ruta, ac, e["pos"])
                if d < 60:
                    paradas.append([e["id"], r1(km)])
            paradas.sort(key=lambda p: p[1])
            rutas[lid].append({"desde": r["tags"].get("from", ""), "hacia": r["tags"].get("to", ""),
                               "p": ruta, "largo": round(ac[-1]), "paradas": paradas,
                               "osm": int(r["id"][1:])})
            print("%s %s → %s: %d pts, %.1f km, %d paradas" % (lid, r["tags"].get("from"), r["tags"].get("to"),
                                                               len(ruta), ac[-1] / 1000, len(paradas)))

    ejes = {}
    for lid, rr in rutas.items():
        if len(rr) == 2:
            ejes[lid] = eje_de(rr[0]["p"], rr[1]["p"], datos_tren["estaciones"], lid)
            print("%s eje: %d pts, %.1f km, %d paradas" % (lid, len(ejes[lid]["p"]), ejes[lid]["largo"] / 1000,
                                                           len(ejes[lid]["paradas"])))

    # vías sueltas (las dos del doble riel), sin patios, con su nivel
    vias = []
    for o in objs.values():
        t = o["tags"]
        if o["id"][0] != "w" or t.get("railway") not in ("light_rail", "subway"):
            continue
        if t.get("service") in SERVICIOS_FUERA:
            continue
        lineas = sorted(via_linea.get(o["id"], []))
        pts = [objs[n]["xz"] for n in nodos_via(objs, o["id"]) if "xz" in objs.get(n, {})]
        if len(pts) < 2:
            continue
        idx = douglas(pts, 0.5)
        vias.append({"l": lineas[0] if lineas else "", "n": {"subterranea": "t", "elevada": "e"}.get(nivel_via(t), "c"),
                     "p": [[r1(pts[i][0]), r1(pts[i][1])] for i in idx]})

    # bocas de las estaciones subterráneas (a nivel de calle)
    accesos = []
    estaciones = datos_tren["estaciones"]
    for o in objs.values():
        t = o["tags"]
        if o["id"][0] != "n" or t.get("railway") != "subway_entrance" or "xz" not in o:
            continue
        if t.get("level", "0") in ("-1", "-2", "-3"):
            continue
        cerca = min(estaciones, key=lambda e: math.dist(e["pos"], o["xz"]))
        if math.dist(cerca["pos"], o["xz"]) > 220:
            continue
        accesos.append({"p": [r1(o["xz"][0]), r1(o["xz"][1])], "estacion": cerca["id"],
                        "nombre": cerca["nombre"], "lineas": cerca["lineas"]})
    con_boca = {a["estacion"] for a in accesos}
    for e in estaciones:
        if e["nivel"] == "subterranea" and e["id"] not in con_boca:
            accesos.append({"p": e["acceso"], "estacion": e["id"], "nombre": e["nombre"],
                            "lineas": e["lineas"], "supuesta": True})
    print("vías: %d, bocas: %d (%d supuestas)" % (len(vias), len(accesos), sum(1 for a in accesos if a.get("supuesta"))))
    return ejes, vias, accesos


# ------------------------------------------------------------------ macro

def macro(pbf, tmp):
    objs = osm_a_opl(pbf, ["r/route=bus"], tmp, "macro")
    sueltas = osm_a_opl(pbf, ["nw/public_transport=platform"], tmp, "macro_andenes")
    rels = {}
    for o in objs.values():
        t = o["tags"]
        if o["id"][0] == "r" and t.get("ref", "").rstrip("E") in MACRO:
            rels.setdefault(MACRO[t["ref"].rstrip("E")], []).append(o)
    rutas, estaciones = {}, []
    for mid, lista in sorted(rels.items()):
        rutas[mid] = []
        # todas las estaciones de todas las relaciones de la troncal (las de
        # «Parador» traen los andenes; las de «Carril exclusivo», las vías)
        plataformas = []
        vistas = set()
        for r in lista:
            for mref, rol in miembros(r):
                if rol.startswith("platform") and mref in objs and mref not in vistas:
                    vistas.add(mref)
                    plataformas.append(objs[mref])
        # andenes de la red que no son miembros de ninguna relación troncal (la
        # ampliación): al final, para no mover los ids de las estaciones de siempre.
        # Sin gtfs_id: esos son paradas de calle de las rutas complementarias.
        if mid in RED_MACRO:
            ya = {objs[m]["tags"].get("name", "") for m in vistas}
            for o in sorted(sueltas.values(), key=lambda o: o["id"]):
                t = o["tags"]
                if o["id"][0] not in "nw" or "gtfs_id" in t or not t.get("name") or t["name"] in ya:
                    continue
                if RED_MACRO[mid] not in t.get("network", "").split(";"):
                    continue
                if o["id"][0] == "w" and not all("xz" in sueltas.get(n, {}) for n in nodos_via(sueltas, o["id"])):
                    continue
                plataformas.append(o)
                print("  %s: andén suelto de la red «%s» (%s)" % (mid, t["name"], o["id"]))
        def con_vias(r):
            return sum(1 for m, rol in miembros(r) if m[0] == "w" and rol in ("", "forward", "backward")
                       and "highway" in objs.get(m, {"tags": {}})["tags"])
        for r in elegir_sentidos([r for r in lista if con_vias(r) > 0], con_vias):
            vias = []
            for mref, rol in miembros(r):
                o = objs.get(mref)
                if o is None:
                    continue
                if mref[0] == "w" and rol in ("", "forward", "backward") and "highway" in o["tags"]:
                    vias.append((mref, nodos_via(objs, mref)))
            HUECOS.clear()
            cadena = [(n, w) for n, w in encadenar(vias) if "xz" in objs.get(n, {})]
            pts = []
            for n, _ in cadena:
                if not pts or math.dist(pts[-1], objs[n]["xz"]) > 0.3:
                    pts.append(objs[n]["xz"])
            if len(pts) < 2:
                continue
            if HUECOS:
                print("  ojo: %s %s: %d vías no pegan (relación desordenada en OSM); se usa el otro sentido al revés" % (
                    mid, r["tags"].get("from"), len(HUECOS)))
                continue
            amp = None
            if mid in AMPLIACION:
                pts, amp = ampliar(objs, pts, AMPLIACION[mid])
            desde, hacia = r["tags"].get("from", ""), r["tags"].get("to", "")
            if amp and amp[0]:
                if amp[1]:
                    desde = amp[0]
                else:
                    hacia = amp[0]
            idx = douglas(pts, 0.8)
            ruta = [[r1(pts[i][0]), r1(pts[i][1])] for i in idx]
            ac = acumulado(ruta)
            paradas = []
            for o in plataformas:
                if o["id"][0] == "n":
                    xz = o.get("xz")
                else:
                    fuente = objs if o["id"] in objs else sueltas
                    ps = [fuente[n]["xz"] for n in nodos_via(fuente, o["id"]) if "xz" in fuente.get(n, {})]
                    xz = (sum(p[0] for p in ps) / len(ps), sum(p[1] for p in ps) / len(ps)) if ps else None
                nombre = o["tags"].get("name", "").replace("Estación ", "").strip()
                nombre = NOMBRE_JUEGO.get(nombre, nombre)  # marcas → genérico (regla del proyecto)
                if xz is None or not nombre:
                    continue
                d, km, i = proyectar(ruta, ac, xz)
                if d > 40:
                    continue
                i2 = max(1, min(i, len(ruta) - 1))
                rumbo = math.atan2(ruta[i2][0] - ruta[i2 - 1][0], ruta[i2][1] - ruta[i2 - 1][1])
                # misma estación del otro sentido (andén central compartido)
                existe = next((e for e in estaciones if e["linea"] == mid and math.dist(e["pos"], xz) < 70), None)
                if existe is None:
                    existe = {"id": "%s_%d" % (mid.lower(), len(estaciones)), "nombre": nombre, "linea": mid,
                              "pos": [r1(xz[0]), r1(xz[1])], "rumbo": round(rumbo, 3)}
                    estaciones.append(existe)
                paradas.append([existe["id"], r1(km)])
            paradas.sort(key=lambda p: p[1])
            # andenes escalonados (uno por sentido, con el mismo nombre): una parada
            nombre_de = {e["id"]: e["nombre"] for e in estaciones}
            unicas = []
            for q in paradas:
                if unicas and nombre_de[unicas[-1][0]] == nombre_de[q[0]] and q[1] - unicas[-1][1] < 250:
                    continue
                unicas.append(q)
            paradas = unicas
            rutas[mid].append({"desde": desde, "hacia": hacia,
                               "p": ruta, "largo": round(ac[-1]), "paradas": paradas, "osm": int(r["id"][1:])})
            print("%s %s → %s: %d pts, %.1f km, %d paradas" % (mid, desde, hacia,
                                                               len(ruta), ac[-1] / 1000, len(paradas)))
        if len(rutas[mid]) == 1:
            r0 = rutas[mid][0]
            largo = r0["largo"]
            rutas[mid].append({"desde": r0["hacia"], "hacia": r0["desde"], "p": list(reversed(r0["p"])),
                               "largo": largo, "osm": r0["osm"],
                               "paradas": sorted([[e, r1(largo - km)] for e, km in r0["paradas"]], key=lambda q: q[1])})
    return rutas, estaciones


def ampliar(objs, pts, ref):
    """Pega al trazo de una troncal el tramo de la relación `ref` que sigue más
    allá de una de sus puntas (la ampliación). La relación de la ampliación se
    encadena entera; se busca su punto más cercano a cada punta del trazo y lo
    que queda del otro lado (lo que el trazo no cubre) se pega a esa punta."""
    rels = [o for o in objs.values() if o["id"][0] == "r" and o["tags"].get("ref") == ref]
    mejor = None
    for r in rels:
        vias = [(m, nodos_via(objs, m)) for m, rol in miembros(r)
                if m[0] == "w" and rol in ("", "forward", "backward") and m in objs and "highway" in objs[m]["tags"]]
        HUECOS.clear()
        cad = [objs[n]["xz"] for n, _ in encadenar(vias) if "xz" in objs.get(n, {})]
        if HUECOS or len(cad) < 2:
            continue
        largo = sum(math.dist(a, b) for a, b in zip(cad, cad[1:]))
        if mejor is None or largo > mejor[0]:
            mejor = (largo, cad, r["id"], r["tags"])
    if mejor is None:
        print("  ojo: %s no está completa en OSM; la troncal queda sin ampliar" % ref)
        return pts, None
    _, cad, rid, tags = mejor
    for punta, al_inicio in ((pts[0], True), (pts[-1], False)):
        k = min(range(len(cad)), key=lambda i: math.dist(cad[i], punta))
        if math.dist(cad[k], punta) > 60:
            continue
        # el lado de la ampliación que NO va sobre el trazo: a ~500 m de la
        # punta, el que queda lejos de la troncal
        def lejania(lado):
            camino, q = 0.0, cad[k]
            for p in lado:
                camino += math.dist(q, p)
                q = p
                if camino > 500:
                    break
            return min(math.dist(q, t) for t in pts)
        antes, despues = cad[:k][::-1], cad[k + 1:]
        extra = max((l for l in (antes, despues) if l), key=lejania, default=[])
        if not extra or lejania(extra) < 60:
            continue
        largo = sum(math.dist(a, b) for a, b in zip([cad[k]] + extra, extra))
        terminal = tags.get("from" if extra is antes else "to", "")
        print("  ampliación %s (%s): +%.1f km desde %s de la troncal, nueva terminal «%s»" % (
            ref, rid, largo / 1000, "el inicio" if al_inicio else "el final", terminal))
        return ((extra[::-1] + [cad[k]] + pts) if al_inicio else (pts + [cad[k]] + extra)), (terminal, al_inicio)
    print("  ojo: %s no toca las puntas de la troncal" % ref)
    return pts, None


# ------------------------------------------------------------------ parques

def area_centro(poly):
    a = cx = cz = 0.0
    for i in range(len(poly)):
        x1, z1 = poly[i - 1]
        x2, z2 = poly[i]
        c = x1 * z2 - x2 * z1
        a += c
        cx += (x1 + x2) * c
        cz += (z1 + z2) * c
    if abs(a) < 1e-9:
        return 0.0, poly[0]
    return abs(a) / 2.0, (cx / (3 * a), cz / (3 * a))


def dentro(p, poly):
    x, z = p
    adentro = False
    j = len(poly) - 1
    for i in range(len(poly)):
        xi, zi = poly[i]
        xj, zj = poly[j]
        if (zi > z) != (zj > z) and x < (xj - xi) * (z - zi) / (zj - zi + 1e-12) + xi:
            adentro = not adentro
        j = i
    return adentro


def caja(poly):
    xs = [p[0] for p in poly]
    zs = [p[1] for p in poly]
    return min(xs), min(zs), max(xs), max(zs)


def exportar_geo(pbf, filtros, tmp, nombre):
    filtrado = os.path.join(tmp, nombre + ".pbf")
    geo = os.path.join(tmp, nombre + ".geojsonseq")
    subprocess.run(["osmium", "tags-filter", pbf] + filtros + ["-o", filtrado, "--overwrite"],
                   check=True, stderr=subprocess.DEVNULL)
    subprocess.run(["osmium", "export", filtrado, "-f", "geojsonseq", "-o", geo, "--overwrite",
                    "-a", "type,id"], check=True, stderr=subprocess.DEVNULL)
    out = []
    for linea in open(geo, encoding="utf-8"):
        linea = linea.strip().lstrip("\x1e")
        if linea:
            out.append(json.loads(linea))
    return out


def anillos(geom):
    """Anillos exteriores de un Polygon/MultiPolygon en metros locales."""
    t = geom["type"]
    polys = [geom["coordinates"]] if t == "Polygon" else geom["coordinates"] if t == "MultiPolygon" else []
    return [[a_metros(lat, lon) for lon, lat in p[0]] for p in polys]


def linea_m(geom):
    if geom["type"] == "LineString":
        return [[a_metros(lat, lon) for lon, lat in geom["coordinates"]]]
    if geom["type"] == "MultiLineString":
        return [[a_metros(lat, lon) for lon, lat in l] for l in geom["coordinates"]]
    return []


def es_parque(p):
    return p.get("leisure") in ("park", "sports_centre", "garden") or p.get("natural") == "wood" \
        or p.get("landuse") == "forest"


def parques(pbf, tmp):
    feats = exportar_geo(pbf, ["nwr/leisure=park,sports_centre,garden,playground,pitch,bandstand",
                               "nwr/natural=wood,water", "nwr/landuse=forest", "nwr/amenity=bench,fountain",
                               "w/highway=footway,path,pedestrian,cycleway", "nwr/water=lake,pond"], tmp, "parques")
    candidatos = []
    for f in feats:
        p = f["properties"]
        nombre = p.get("name", "").strip()
        if not nombre or f["geometry"]["type"] not in ("Polygon", "MultiPolygon") or not es_parque(p):
            continue
        for anillo in anillos(f["geometry"]):
            area, c = area_centro(anillo)
            if math.hypot(*c) > RADIO_PARQUES:
                continue
            if area < AREA_MIN and nombre not in PARQUES_SIEMPRE:
                continue
            if area < 1500:
                continue
            candidatos.append({"nombre": nombre, "poly": anillo, "area": area, "centro": c,
                               "tipo": p.get("leisure") or p.get("natural") or p.get("landuse")})
    # sin duplicados (mismo parque como relación y como vía; parque y bosque encimados)
    candidatos.sort(key=lambda c: (c["nombre"] not in PARQUES_SIEMPRE, -c["area"]))
    elegidos = []
    for c in candidatos:
        if any(dentro(c["centro"], e["poly"]) and (e["nombre"] == c["nombre"] or c["area"] > 0.5 * e["area"])
               for e in elegidos):
            continue
        if any(e["nombre"] == c["nombre"] and math.dist(c["centro"], e["centro"]) < 400 for e in elegidos):
            continue
        elegidos.append(c)
    salida = []
    for c in elegidos:
        x0, z0, x1, z1 = caja(c["poly"])
        agua, caminos, juegos, bancas, canchas, fuentes = [], [], [], [], [], []
        deportes, kioscos = [], []
        for f in feats:
            p = f["properties"]
            g = f["geometry"]
            if p.get("natural") == "water" or p.get("water") in ("lake", "pond"):
                for an in anillos(g):
                    a, cc = area_centro(an)
                    if a > 60 and dentro(cc, c["poly"]):
                        agua.append(an)
            elif p.get("highway") in ("footway", "path", "pedestrian", "cycleway"):
                for l in linea_m(g):
                    l2 = [q for q in l if x0 <= q[0] <= x1 and z0 <= q[1] <= z1]
                    if len(l2) >= 2 and sum(1 for q in l2 if dentro(q, c["poly"])) >= len(l2) * 0.6:
                        caminos.append(l2)
            elif p.get("leisure") == "playground":
                pts = [a_metros(g["coordinates"][1], g["coordinates"][0])] if g["type"] == "Point" else \
                    [area_centro(an)[1] for an in anillos(g)]
                juegos += [q for q in pts if dentro(q, c["poly"])]
            elif p.get("amenity") in ("bench", "fountain") and g["type"] == "Point":
                q = a_metros(g["coordinates"][1], g["coordinates"][0])
                if dentro(q, c["poly"]):
                    (bancas if p["amenity"] == "bench" else fuentes).append(q)
            elif p.get("leisure") == "pitch":
                for an in anillos(g):
                    a, cc = area_centro(an)
                    if dentro(cc, c["poly"]) and a < 0.5 * c["area"]:
                        canchas.append(an)
                        deportes.append(p.get("sport", ""))
            elif p.get("leisure") == "bandstand":
                if g["type"] == "Point":
                    q = a_metros(g["coordinates"][1], g["coordinates"][0])
                    r = 5.0
                else:
                    an = (anillos(g) or [[]])[0]
                    if len(an) < 3:
                        continue
                    a, q = area_centro(an)
                    r = max(3.0, min(9.0, math.sqrt(a / math.pi)))
                if dentro(q, c["poly"]):
                    kioscos.append([r1(q[0]), r1(q[1]), r1(r)])

        def rp(lst):
            return [[r1(q[0]), r1(q[1])] for q in lst]

        def simp(an, tol):
            if len(an) > 3 and math.dist(an[0], an[-1]) < 0.01:
                # anillo cerrado: se parte en el punto más lejano del inicio
                an = an[:-1]
                k = max(range(len(an)), key=lambda i: math.dist(an[0], an[i]))
                a1 = [an[i] for i in douglas(an[:k + 1], tol)]
                a2 = [an[k:] + [an[0]]][0]
                a2 = [a2[i] for i in douglas(a2, tol)]
                return rp(a1 + a2[1:-1])
            return rp([an[i] for i in douglas(an, tol)])
        salida.append({"nombre": NOMBRE_JUEGO.get(c["nombre"], c["nombre"]), "tipo": c["tipo"],
                       "area": round(c["area"]), "centro": rp([c["centro"]])[0], "poly": simp(c["poly"], 1.5),
                       "agua": [simp(a, 1.0) for a in agua], "caminos": [simp(l, 1.0) for l in caminos],
                       "juegos": rp(juegos), "bancas": rp(bancas), "fuentes": rp(fuentes),
                       "canchas": [simp(a, 1.0) for a in canchas], "deportes": deportes, "kioscos": kioscos})
    salida.sort(key=lambda p: -p["area"])
    for p in salida:
        print("  parque %-48s %6.1f ha  agua %d  caminos %d  juegos %d  bancas %d  fuentes %d  canchas %d  en %s" % (
            p["nombre"][:48], p["area"] / 10000, len(p["agua"]), len(p["caminos"]), len(p["juegos"]),
            len(p["bancas"]), len(p["fuentes"]), len(p["canchas"]), p["centro"]))
    faltan = [n for n in PARQUES_SIEMPRE if not any(p["nombre"] == NOMBRE_JUEGO.get(n, n) for p in salida)]
    print("parques: %d (no encontrados en OSM como área: %s)" % (len(salida), faltan))
    return salida


# Estadios (leisure=stadium de OSM) con su tipo y lo que no dice OSM (techumbre,
# alto de las gradas). Públicos con su nombre real; los de nombre comercial →
# nombre genérico inventado (regla del proyecto). El Estadio Jalisco lo modela
# scripts/monumentos (no va aquí).
# id de OSM (vía o relación) -> {nombre en el juego, tipo, alto de gradas (m), techo, colores}
#   tipo: futbol | atletismo | toros | velodromo
#   techo: "" | "principal" (la tribuna del lado largo más alto) | "completo"
ESTADIOS = {
    "r9097144": {"nombre": "Estadio 3 de Marzo", "tipo": "futbol", "alto": 17.0, "techo": "principal",
                 "asientos": ["#d9b21f", "#1f3f8f"]},
    "r15835200": {"nombre": "Estadio de Zapopan", "tipo": "futbol", "alto": 30.0, "techo": "completo",
                  "asientos": ["#b8262b", "#e8e8e8"], "talud": True},
    "w643700563": {"nombre": "Estadio Panamericano", "tipo": "atletismo", "alto": 14.0, "techo": "principal",
                   "asientos": ["#2f6fb0", "#c9c9c9"]},
    "w481829886": {"nombre": "Estadio Tlaquepaque", "tipo": "futbol", "alto": 8.0, "techo": "",
                   "asientos": ["#9a9a9a", "#2b7a3d"]},
    "w132676662": {"nombre": "Estadio de Atletismo", "tipo": "atletismo", "alto": 7.0, "techo": "principal",
                   "asientos": ["#a0a0a0", "#c04a2a"]},
    "w482555688": {"nombre": "Estadio Revolución Mexicana", "tipo": "futbol", "alto": 7.0, "techo": "",
                   "asientos": ["#9a9a9a", "#b03030"]},
    "w591931533": {"nombre": "Velódromo Panamericano", "tipo": "velodromo", "alto": 8.0, "techo": "principal",
                   "asientos": ["#c0c0c0", "#2060a0"]},
    "r9093296": {"nombre": "Plaza de Toros Nuevo Progreso", "tipo": "toros", "alto": 14.0, "techo": "",
                 "asientos": ["#b8b0a0", "#8a2a20"]},
}
RADIO_ESTADIOS = 14000.0


def _id_feat(f):
    p = f["properties"]
    t = str(p.get("@type", p.get("type", "")))
    i = str(p.get("@id", p.get("id", "")))
    return (t[:1] if t else "") + i


def edificios_en(poly):
    """Edificios del intermedio (mapa/intermedio) cuyo centro cae en poly: [h, area, centro]."""
    x0, z0, x1, z1 = caja(poly)
    out = []
    vistos = set()
    for i in range(math.floor(x0 / 250), math.floor(x1 / 250) + 1):
        for j in range(math.floor(z0 / 250), math.floor(z1 / 250) + 1):
            ruta = os.path.join(RAIZ, "intermedio", "c_%d_%d.json" % (i, j))
            if not os.path.exists(ruta):
                continue
            for e in json.load(open(ruta, encoding="utf-8")).get("edificios", []):
                pe = e.get("p", [])
                if len(pe) < 3:
                    continue
                a, c = area_centro(pe)
                if dentro(c, poly) and str(e.get("id")) not in vistos:
                    vistos.add(str(e.get("id")))
                    out.append({"h": e.get("h", 3.3), "area": round(a), "p": [[r1(q[0]), r1(q[1])] for q in pe]})
    return out


def estadios(pbf, tmp):
    feats = exportar_geo(pbf, ["nwr/leisure=stadium,pitch,track", "nwr/building=stadium"], tmp, "estadios")
    salida = []
    for f in feats:
        fid = _id_feat(f)
        if fid not in ESTADIOS:
            continue
        info = ESTADIOS[fid]
        rings = anillos(f["geometry"])
        if not rings:
            continue
        poly = max(rings, key=lambda r: area_centro(r)[0])
        area, c = area_centro(poly)
        if math.hypot(*c) > RADIO_ESTADIOS:
            continue
        canchas, pistas = [], []
        for g in feats:
            p = g["properties"]
            if p.get("leisure") not in ("pitch", "track"):
                continue
            for an in anillos(g["geometry"]):
                a, cc = area_centro(an)
                if dentro(cc, poly) and a > 400:
                    (pistas if p.get("leisure") == "track" else canchas).append({"a": a, "p": an})
        canchas.sort(key=lambda x: -x["a"])
        eds = edificios_en(poly)
        e = {"id": fid, "nombre": info["nombre"], "tipo": info["tipo"], "alto": info["alto"],
             "techo": info["techo"], "asientos": info["asientos"], "talud": info.get("talud", False),
             "centro": [r1(c[0]), r1(c[1])], "area": round(area),
             "poly": [[r1(q[0]), r1(q[1])] for q in poly],
             "cancha": [[r1(q[0]), r1(q[1])] for q in canchas[0]["p"]] if canchas else [],
             "terreno": round(altura_terreno(*c), 2),
             "edificios": eds}
        salida.append(e)
        print("  estadio %-34s %-9s %5.1f ha  cancha %s  edificios adentro %d (h máx %.1f)  en %s" % (
            info["nombre"], info["tipo"], area / 1e4, "sí" if canchas else "no", len(eds),
            max([x["h"] for x in eds] or [0]), e["centro"]))
    faltan = [v["nombre"] for k, v in ESTADIOS.items() if not any(s["id"] == k for s in salida)]
    print("estadios: %d (faltan: %s)" % (len(salida), faltan))
    return salida


def paradas(pbf, tmp, est_macro):
    """Paradas de camión urbano (highway=bus_stop) a menos de RADIO_PARQUES, sin
    las del Macrobús/Tren y sin las que OSM dice que no tienen techo."""
    feats = exportar_geo(pbf, ["n/highway=bus_stop"], tmp, "paradas")
    macro = [tuple(e["pos"]) for e in est_macro]
    out = []
    for f in feats:
        p = f["properties"]
        g = f["geometry"]
        if g["type"] != "Point" or p.get("shelter") == "no":
            continue
        red = (p.get("network", "") + " " + p.get("name", "")).lower()
        if "macro" in red or "tren" in red:
            continue
        q = a_metros(g["coordinates"][1], g["coordinates"][0])
        if math.hypot(*q) > RADIO_PARQUES:
            continue
        if any(math.dist(q, m) < 40 for m in macro):
            continue
        out.append([r1(q[0]), r1(q[1])])
    print("paradas de camión: %d" % len(out))
    return out


# ------------------------------------------------------------------ plazas comerciales
# Negocios privados: en el juego van con NOMBRE GENÉRICO inventado (las reglas del proyecto,
# decisión del autor 2026-12-20). Los nombres viven en recursos/transporte/
# plazas.json (se edita a mano; el extractor solo agrega las plazas nuevas).
NO_PLAZA = {"w431592569", "w436419794", "r21275658"}   # súper, mueblería, mercado: no son plazas
NOMBRES_INVENTADOS = [
    "Plaza Los Fresnos", "Centro Comercial Tres Lomas", "Paseo Las Jacarandas", "Plaza El Mezquite",
    "Galerías Río Verde", "Plaza La Cañada", "Centro Comercial Las Huertas", "Plaza Bugambilias",
    "Paseo del Agave", "Plaza Los Tabachines", "Centro Comercial El Roble", "Plaza Arroyo Hondo",
    "Galerías Cerro Alto", "Plaza San Gaspar", "Paseo Las Palomas", "Plaza Nogales",
    "Centro Comercial La Loma", "Plaza Real del Bosque", "Galerías del Valle Azul", "Plaza Los Pinos",
    "Paseo Las Higueras", "Plaza El Encino", "Centro Comercial Primavera", "Plaza La Ceiba",
    "Galerías El Sauce", "Plaza Las Fuentes", "Paseo Los Álamos", "Plaza Cantera Rosa",
    "Centro Comercial El Pedregal", "Plaza Los Laureles", "Galerías La Joya", "Plaza Mirador del Sol",
    "Paseo Las Rosas", "Plaza El Huizache", "Centro Comercial Las Lajas", "Plaza Tierra Blanca",
    "Galerías Los Cedros", "Plaza Agua Fría", "Paseo del Nopal", "Plaza Las Brisas",
    "Centro Comercial Los Olivos", "Plaza El Guayabo", "Galerías La Herradura", "Plaza Copal",
]


def _dist_poly(q, poly):
    if dentro(q, poly):
        return 0.0
    best = 1e18
    for i in range(len(poly)):
        ax, az = poly[i - 1]
        bx, bz = poly[i]
        dx, dz = bx - ax, bz - az
        L = dx * dx + dz * dz or 1e-9
        u = max(0.0, min(1.0, ((q[0] - ax) * dx + (q[1] - az) * dz) / L))
        best = min(best, math.dist(q, (ax + u * dx, az + u * dz)))
    return best


def plazas(pbf, tmp):
    feats = exportar_geo(pbf, ["nwr/shop=mall"], tmp, "plazas")
    estac = exportar_geo(pbf, ["nwr/amenity=parking"], tmp, "estacionamientos")
    entradas = exportar_geo(pbf, ["n/entrance"], tmp, "entradas")
    cand = []
    vistos = set()
    for f in feats:
        fid = _id_feat(f)
        if fid in vistos or fid in NO_PLAZA:
            continue
        rings = anillos(f["geometry"])
        if not rings:
            continue
        poly = max(rings, key=lambda r: area_centro(r)[0])
        a, c = area_centro(poly)
        nombre = f["properties"].get("name", "").strip()
        if math.hypot(*c) > RADIO_PARQUES or a < (1500 if nombre else 5000):
            continue
        vistos.add(fid)
        cand.append({"id": fid, "real": nombre, "poly": poly, "area": a, "centro": c})
    # la misma plaza mapeada dos veces (edificio dentro del predio): queda la grande
    cand.sort(key=lambda x: -x["area"])
    finales = []
    for p in cand:
        if any(dentro(p["centro"], q["poly"]) for q in finales):
            continue
        finales.append(p)
    pk = []
    for f in estac:
        if f["properties"].get("parking", "surface") not in ("surface", ""):
            continue
        for an in anillos(f["geometry"]):
            a, c = area_centro(an)
            if a > 150:
                pk.append((an, c))
    ent = []
    for f in entradas:
        g = f["geometry"]
        if g["type"] == "Point":
            ent.append(a_metros(g["coordinates"][1], g["coordinates"][0]))
    out = []
    for p in finales:
        x0, z0, x1, z1 = caja(p["poly"])
        lotes = [[[r1(q[0]), r1(q[1])] for q in an] for an, c in pk
                 if x0 - 120 < c[0] < x1 + 120 and z0 - 120 < c[1] < z1 + 120 and _dist_poly(c, p["poly"]) < 60]
        accesos = [[r1(q[0]), r1(q[1])] for q in ent
                   if x0 - 5 < q[0] < x1 + 5 and z0 - 5 < q[1] < z1 + 5 and _dist_poly(q, p["poly"]) < 4]
        out.append({"id": p["id"], "real": p["real"], "area": round(p["area"]),
                    "centro": [r1(p["centro"][0]), r1(p["centro"][1])],
                    "poly": [[r1(q[0]), r1(q[1])] for q in p["poly"]],
                    "estacionamientos": lotes, "accesos": accesos[:12],
                    "alto": max([e["h"] for e in edificios_en(p["poly"])] or [8.0])})
    print("plazas comerciales: %d (con estacionamiento %d, con accesos de OSM %d)" % (
        len(out), sum(1 for p in out if p["estacionamientos"]), sum(1 for p in out if p["accesos"])))
    return out


def nombres_plazas(lista):
    """recursos/transporte/plazas.json: conserva lo editado a mano y agrega las nuevas."""
    ruta = os.path.join(os.path.dirname(RAIZ), "recursos", "transporte", "plazas.json")
    d = json.load(open(ruta, encoding="utf-8")) if os.path.exists(ruta) else {}
    d.setdefault("_nota", "Nombres de las plazas comerciales. Por regla (regla del proyecto) van con nombre "
                 "GENÉRICO inventado. Para usar el nombre real: usar_nombre_real=true (todas) o "
                 "\"usar_real\": true en una. 'real' es el name de OSM (solo referencia).")
    d.setdefault("usar_nombre_real", False)
    pl = d.setdefault("plazas", {})
    usados = {v["generico"] for v in pl.values()}
    libres = [n for n in NOMBRES_INVENTADOS if n not in usados]
    for p in lista:
        if p["id"] not in pl:
            pl[p["id"]] = {"generico": libres.pop(0) if libres else "Plaza %d" % len(pl), "real": p["real"], "usar_real": False}
    with open(ruta, "w", encoding="utf-8") as f:
        json.dump(d, f, ensure_ascii=False, indent=1)
    print("→ %s (%d plazas)" % (ruta, len(pl)))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--pbf", default=os.path.join(RAIZ, "osm", "zmg.osm.pbf"))
    ap.add_argument("--salida", default=os.path.join(RAIZ, "transporte", "transporte.json"))
    a = ap.parse_args()
    datos_tren = json.load(open(os.path.join(RAIZ, "tren_ligero", "tren_ligero.json"), encoding="utf-8"))
    with tempfile.TemporaryDirectory() as tmp:
        ejes, vias, accesos = tren(a.pbf, tmp, datos_tren)
        rutas_macro, est_macro = macro(a.pbf, tmp)
        lista_parques = parques(a.pbf, tmp)
        lista_estadios = estadios(a.pbf, tmp)
        lista_paradas = paradas(a.pbf, tmp, est_macro)
        lista_plazas = plazas(a.pbf, tmp)
    nombres_plazas(lista_plazas)
    colores = {l["id"]: l["color"] for l in datos_tren["lineas"]}
    salida = {
        "_nota": "Generado por mapa/transporte/extraer_transporte.py desde OpenStreetMap "
                 "(© colaboradores de OpenStreetMap, ODbL). Metros locales, origen = Catedral, +Z = sur. "
                 "Ejes del tren: [x, z, altura relativa de la vía sobre la calle, altura del terreno (mapa/relieve)]; la doble vía va a ±2 m del eje.",
        "tren": {"ejes": ejes, "vias": vias, "accesos": accesos, "colores": colores,
                 "estaciones": [{k: e[k] for k in ("id", "nombre", "lineas", "pos", "rumbo", "nivel")}
                                for e in datos_tren["estaciones"]]},
        "macro": {"rutas": rutas_macro, "estaciones": est_macro, "nombres": MACRO_NOMBRE},
        "parques": lista_parques,
        "estadios": lista_estadios,
        "paradas": lista_paradas,
        "plazas": lista_plazas,
    }
    os.makedirs(os.path.dirname(a.salida), exist_ok=True)
    with open(a.salida, "w", encoding="utf-8") as f:
        json.dump(salida, f, ensure_ascii=False, separators=(",", ":"))
    print("→ %s (%d KB)" % (a.salida, os.path.getsize(a.salida) // 1024))


if __name__ == "__main__":
    sys.exit(main())
