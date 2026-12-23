#!/usr/bin/env python3
"""Capa de numeración de calles: rangos de número exterior por tramo de calle de OSM.

Uso:  python3 mapa/fuentes/numeracion.py procesar
      (necesita el zip crudo del DENUE y la caché de OSM de mapa/osm/)

PRIVACIDAD: el número exterior del DENUE se lee del crudo solo en memoria y se
guarda ÚNICAMENTE agregado: para cada tramo (segmento k de una vía de OSM) el
número estimado al inicio y al final, sacado de un ajuste lineal con al menos
`min_registros` negocios de la misma calle. Nunca se escribe el número de un
negocio, ni junto a sus datos ni suelto.

Cómo: cada negocio con número limpio (solo dígitos, > 0) se pega a la vía de OSM
más cercana (< distancia_max_m) cuyo nombre coincide con su vialidad. Las vías
con el mismo nombre que se tocan forman una "calle"; sobre su eje principal se
ajusta número ~ posición en una ventana de ±ventana_m alrededor de cada tramo
(así se respetan los reinicios de numeración, p. ej. en Calzada Independencia).
Si los números no crecen de forma consistente, el tramo se queda sin número. Los
tramos sin negocios toman el ajuste de sus vecinos (interpolación) si caen
dentro de la ventana. El lado de los pares se deduce si >= 75 % coincide.

Salida: mapa/fuentes/numeracion/capa/z14_X_Y.json
  {"<id de vía OSM>": {"n": nombre, "t": {"<k>": [num_inicio, num_fin, pares]}}}
  pares: 1 = a la izquierda del sentido p[k] -> p[k+1] (lado (-dz, dx) en metros
  del juego, +X este, +Z sur), -1 = a la derecha, 0 = no se sabe.
"""
import json, math, os, re, shutil, sys, time, unicodedata

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import comun, denue

CARPETA = os.path.join(comun.AQUI, "numeracion")
CAPA = os.path.join(CARPETA, "capa")
C = comun.CFG["numeracion"]
OSM = os.environ.get("KARAVUN_OSM") or os.path.join(comun.MAPA, "osm")  # caché de mapa/osm/
CFGM = json.load(open(os.path.join(comun.MAPA, "config_mapa.json")))
P = comun.Proyeccion(CFGM["origen"]["lat"], CFGM["origen"]["lon"])
PREFIJOS = r"^(avenida|av|calle|calzada|calz|boulevard|blvd|prolongacion|prol|privada|priv|periferico|anillo|" \
           r"carretera|carr|circuito|cto|andador|and|paseo|retorno|camino|glorieta|pasaje|la|el|de|del)\b\.?\s*"


def norma(t):
    t = "".join(c for c in unicodedata.normalize("NFD", (t or "").lower()) if unicodedata.category(c) != "Mn")
    t = re.sub(r"[^a-z0-9 ]", " ", t)
    t = " ".join(t.split())
    for _ in range(3):
        t = re.sub(PREFIJOS, "", t)
    for sufijo in (" norte", " sur", " oriente", " poniente", " ote", " pte", " nte"):
        if t.endswith(sufijo):
            t = t[: -len(sufijo)]
    return t.strip()


def coincide(a, b):
    if not a or not b:
        return False
    if a == b or (len(a) >= 5 and a in b) or (len(b) >= 5 and b in a):
        return True
    ta, tb = set(a.split()), set(b.split())
    return len(ta & tb) >= 2


def cargar_vias():
    """Vías de OSM con nombre: {id: (nombre, norma, [(x, z)])}."""
    vias = {}
    ignorar = set(CFGM["calles"]["se_ignoran"])
    for nom in sorted(os.listdir(OSM)):
        if not (nom.startswith("t_") and nom.endswith(".json")):
            continue
        for el in json.load(open(os.path.join(OSM, nom)))["elements"]:
            t = el.get("tags", {})
            if el["type"] != "way" or el["id"] in vias or "highway" not in t or t["highway"] in ignorar:
                continue
            if not t.get("name") or "geometry" not in el:
                continue
            vias[el["id"]] = (t["name"], norma(t["name"]), [P.a_metros(p["lat"], p["lon"]) for p in el["geometry"]])
    return vias


def calles(vias):
    """Agrupa vías con la misma norma que comparten un nodo -> lista de [ids]."""
    padre = {i: i for i in vias}

    def raiz(i):
        while padre[i] != i:
            padre[i] = padre[padre[i]]
            i = padre[i]
        return i

    puntas = {}
    for i, (_, n, pts) in vias.items():
        for p in pts:
            puntas.setdefault((n, round(p[0], 1), round(p[1], 1)), []).append(i)
    for ids in puntas.values():
        for o in ids[1:]:
            padre[raiz(o)] = raiz(ids[0])
    grupos = {}
    for i in vias:
        grupos.setdefault(raiz(i), []).append(i)
    return list(grupos.values())


def ajuste(datos):
    """Mínimos cuadrados num = a + b*s. Devuelve (a, b) o None si no es consistente."""
    if len(datos) < C["min_registros"] or len({n for _, n in datos}) < C["min_registros"]:
        return None
    ms = sum(s for s, _ in datos) / len(datos)
    mn = sum(n for _, n in datos) / len(datos)
    sxx = sum((s - ms) ** 2 for s, _ in datos)
    if sxx < 1:
        return None
    b = sum((s - ms) * (n - mn) for s, n in datos) / sxx
    a = mn - b * ms
    if not (C["pendiente_min"] <= abs(b) <= C["pendiente_max"]):
        return None
    res = sorted(abs(n - a - b * s) for s, n in datos)
    if res[len(res) // 2] > C["residuo_max"]:
        return None
    # concordancia: parejas que crecen en el mismo sentido que el ajuste
    bien = total = 0
    for i in range(len(datos)):
        for j in range(i + 1, min(len(datos), i + 25)):
            ds, dn = datos[j][0] - datos[i][0], datos[j][1] - datos[i][1]
            if abs(ds) > 5 and dn:
                total += 1
                bien += ((ds > 0) == (dn > 0)) == (b > 0)
    if total and bien / total < C["min_concordancia"]:
        return None
    return a, b


def _nodo(p):
    return (round(p[0], 1), round(p[1], 1))


def saltos(del_grupo, vias):
    """Cuántos nodos tienen tramos que llegan con números distintos (> salto_max)."""
    nodos = {}
    for i, tramos in del_grupo.items():
        pts = vias[i][2]
        for k, (ini, fin, _) in tramos.items():
            k = int(k)
            nodos.setdefault(_nodo(pts[k]), []).append(ini)
            nodos.setdefault(_nodo(pts[k + 1]), []).append(fin)
    return sum(1 for v in nodos.values() if len(v) > 1 and max(v) - min(v) > C["salto_max"])


def _pav(vals, pesos):
    """Regresión isotónica (no decreciente), pool adjacent violators."""
    bloques = []  # [suma, peso, cuantos]
    for v, w in zip(vals, pesos):
        bloques.append([v * w, w, 1])
        while len(bloques) > 1 and bloques[-2][0] / bloques[-2][1] > bloques[-1][0] / bloques[-1][1]:
            s2, w2, n2 = bloques.pop()
            bloques[-1][0] += s2; bloques[-1][1] += w2; bloques[-1][2] += n2
    sal = []
    for s_, w, n in bloques:
        sal += [s_ / w] * n
    return sal


def suavizar(del_grupo, vias, eje):
    """Rangos continuos y monótonos a lo largo de una calle: (1) los tramos que se
    tocan comparten el número del nodo (promedio de los que llegan); (2) sobre el
    eje de la calle los nodos se ordenan y se hacen monótonos (regresión
    isotónica) en el sentido en que crece la numeración, partiendo donde la
    numeración se reinicia (caída grande) o donde no hay datos en 2 ventanas."""
    nodos = {}
    for i, tramos in del_grupo.items():
        pts = vias[i][2]
        for k, (ini, fin, _) in tramos.items():
            k = int(k)
            for p, v in ((pts[k], ini), (pts[k + 1], fin)):
                nodos.setdefault(_nodo(p), [eje(*p), []])[1].append(v)
    if len(nodos) < 2:
        return
    # sentido de la numeración sobre el eje (mayoría pesada por largo)
    sube = 0.0
    for i, tramos in del_grupo.items():
        pts = vias[i][2]
        for k, (ini, fin, _) in tramos.items():
            k = int(k)
            ds = eje(*pts[k + 1]) - eje(*pts[k])
            sube += (fin - ini) * (1 if ds >= 0 else -1)
    sigma = 1 if sube >= 0 else -1
    orden = sorted(nodos.items(), key=lambda kv: kv[1][0])
    vals = [sum(v) / len(v) for _, (_, v) in orden]
    ss = [s for _, (s, _) in orden]
    corridas, ini = [], 0
    for j in range(1, len(orden) + 1):
        if j == len(orden):
            corridas.append((ini, j))
            break
        a, b = vals[j - 1], vals[j]
        caida = sigma * (b - a) < -max(C["reinicio_min"], C["reinicio_frac"] * max(a, b))
        if caida or ss[j] - ss[j - 1] > 2 * C["ventana_m"]:
            corridas.append((ini, j))
            ini = j
    final = {}
    for a, b in corridas:
        v = [sigma * x for x in vals[a:b]]
        w = [len(orden[j][1][1]) for j in range(a, b)]
        for j, x in zip(range(a, b), _pav(v, w)):
            final[orden[j][0]] = max(1, round(sigma * x))
    for i, tramos in del_grupo.items():
        pts = vias[i][2]
        for k, t in tramos.items():
            k = int(k)
            t[0], t[1] = final[_nodo(pts[k])], final[_nodo(pts[k + 1])]


def procesar():
    t0 = time.time()
    vias = cargar_vias()
    print(f"{len(vias):,} vías con nombre de OSM ({time.time() - t0:.0f} s)")
    celda = 60.0
    rej = {}
    for i, (_, n, pts) in vias.items():
        for k, ((x0, z0), (x1, z1)) in enumerate(zip(pts, pts[1:])):
            for cx in range(math.floor(min(x0, x1) / celda), math.floor(max(x0, x1) / celda) + 1):
                for cz in range(math.floor(min(z0, z1) / celda), math.floor(max(z0, z1) / celda) + 1):
                    rej.setdefault((cx, cz), []).append((i, k))
    # 1) negocios con número -> (vía, punto) en memoria; nada de esto se escribe
    por_via, usados, n_total = {}, 0, 0
    dmax = C["distancia_max_m"]
    for r in denue.leer_crudo():
        num = r["NUMERO_EXT"].strip()
        if not num.isdigit() or not (0 < int(num) <= C["num_max"]) or r["LETRA_EXT"].strip().upper().startswith("KM"):
            continue
        try:
            x, z = P.a_metros(float(r["LATITUD"]), float(r["LONGITUD"]))
        except ValueError:
            continue
        n_total += 1
        nv = norma(r["NOM_VIAL"])
        mejor = None
        for i, k in rej.get((math.floor(x / celda), math.floor(z / celda)), ()):
            nombre, n, pts = vias[i]
            if not coincide(nv, n):
                continue
            (x0, z0), (x1, z1) = pts[k], pts[k + 1]
            dx, dz = x1 - x0, z1 - z0
            l2 = dx * dx + dz * dz or 1e-9
            t = max(0.0, min(1.0, ((x - x0) * dx + (z - z0) * dz) / l2))
            d = math.hypot(x - x0 - t * dx, z - z0 - t * dz)
            if d < dmax and (mejor is None or d < mejor[0]):
                mejor = (d, i)
        if mejor:
            por_via.setdefault(mejor[1], []).append((x, z, int(num)))
            usados += 1
    print(f"{n_total:,} negocios con número; {usados:,} pegados a su calle ({time.time() - t0:.0f} s)")
    # 2) por calle: eje principal, ajuste local por tramo
    salida, n_tramos, n_vias = {}, 0, 0
    saltos_antes = saltos_despues = 0
    W = C["ventana_m"]
    for grupo in calles(vias):
        puntos = [p for i in grupo for p in por_via.get(i, [])]
        if len(puntos) < C["min_registros"]:
            continue
        todos = [p for i in grupo for p in vias[i][2]]
        mx = sum(p[0] for p in todos) / len(todos)
        mz = sum(p[1] for p in todos) / len(todos)
        sxx = sum((p[0] - mx) ** 2 for p in todos); szz = sum((p[1] - mz) ** 2 for p in todos)
        sxz = sum((p[0] - mx) * (p[1] - mz) for p in todos)
        ang = 0.5 * math.atan2(2 * sxz, sxx - szz)
        ex, ez = math.cos(ang), math.sin(ang)
        eje = lambda x, z: (x - mx) * ex + (z - mz) * ez
        datos = sorted((eje(x, z), n) for x, z, n in puntos)
        # de qué lado del eje (lado (-ez, ex)) caen los pares
        izq = [((x - mx) * -ez + (z - mz) * ex) for x, z, n in puntos if n % 2 == 0]
        izq_non = [((x - mx) * -ez + (z - mz) * ex) for x, z, n in puntos if n % 2 == 1]
        pares_eje = 0
        if len(izq) + len(izq_non) >= 4:
            pi = sum(1 for v in izq if v > 0) + sum(1 for v in izq_non if v < 0)
            pd = len(izq) + len(izq_non) - pi
            if pi / (pi + pd) >= 0.75:
                pares_eje = 1
            elif pd / (pi + pd) >= 0.75:
                pares_eje = -1
        del_grupo = {}
        for i in grupo:
            nombre, _, pts = vias[i]
            tramos = {}
            for k, ((x0, z0), (x1, z1)) in enumerate(zip(pts, pts[1:])):
                s0, s1 = eje(x0, z0), eje(x1, z1)
                ventana = [d for d in datos if min(s0, s1) - W <= d[0] <= max(s0, s1) + W]
                f = ajuste(ventana)
                if f is None:
                    continue
                a, b = f
                ini, fin = round(a + b * s0), round(a + b * s1)
                if ini < 1 or fin < 1:
                    continue
                # el lado (-dz, dx) del tramo coincide con el (-ez, ex) del eje si van igual
                mismo = (x1 - x0) * ex + (z1 - z0) * ez >= 0
                tramos[str(k)] = [ini, fin, pares_eje if mismo else -pares_eje]
            if tramos:
                del_grupo[i] = tramos
        saltos_antes += saltos(del_grupo, vias)
        suavizar(del_grupo, vias, eje)
        saltos_despues += saltos(del_grupo, vias)
        for i, tramos in del_grupo.items():
            nombre, _, pts = vias[i]
            lat, lon = P.a_latlon(*pts[len(pts) // 2])
            salida.setdefault(comun.mosaico(lat, lon), {})[str(i)] = {"n": nombre, "t": tramos}
            n_tramos += len(tramos); n_vias += 1
    tmp = CAPA + ".nuevo"
    shutil.rmtree(tmp, ignore_errors=True)
    os.makedirs(tmp)
    for (x, y), dic in sorted(salida.items()):
        with open(os.path.join(tmp, comun.nombre_mosaico(x, y, "json")), "w") as f:
            json.dump(dic, f, ensure_ascii=False, separators=(",", ":"))
    comun.escribir_indice(tmp, {
        "capa": "numeracion", "formato": "JSON por mosaico XYZ (del punto medio de la vía): {id vía OSM: {n, t: {k: [ini, fin, pares]}}}",
        "zoom": comun.ZOOM, "vias": n_vias, "tramos": n_tramos, "parametros": {k: v for k, v in C.items() if k != "_nota"},
        "saltos": {"antes": saltos_antes, "despues": saltos_despues},
        "privacidad": "Solo rangos agregados por tramo (ajuste de >= min_registros negocios); ningún número individual.",
        "atribucion": [comun.CFG["denue"]["atribucion"], "Calles: © colaboradores de OpenStreetMap, ODbL 1.0"],
        "generado": time.strftime("%Y-%m-%d"), "mosaicos": sorted(f"{x}_{y}" for x, y in salida)})
    shutil.rmtree(CAPA, ignore_errors=True)
    os.replace(tmp, CAPA)
    print(f"Numeración: {n_tramos:,} tramos en {n_vias:,} vías; saltos entre tramos vecinos "
          f"(> {C['salto_max']}): {saltos_antes:,} antes de suavizar, {saltos_despues:,} después ({time.time() - t0:.0f} s)")


class Consulta:
    """num(way_id, k) -> [ini, fin, pares] o None. Carga todo el índice (es chico)."""

    def __init__(self):
        self.t = {}
        if os.path.isdir(CAPA):
            for nom in os.listdir(CAPA):
                if nom.startswith("z") and nom.endswith(".json"):
                    for i, v in json.load(open(os.path.join(CAPA, nom))).items():
                        self.t[int(i)] = v["t"]

    def num(self, via, k):
        return self.t.get(via, {}).get(str(k))


def hay_capa():
    return os.path.exists(os.path.join(CAPA, "indice.json"))


if __name__ == "__main__":
    if sys.argv[1:] != ["procesar"]:
        sys.exit(__doc__)
    procesar()
