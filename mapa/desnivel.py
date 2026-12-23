"""Pasos a desnivel (puentes vehiculares, pasos deprimidos y túneles) para el
importador (mapa/importar_osm.py). Ver docs/pasos_desnivel.md.

En OSM un puente es una vía con bridge=* (y layer>=1) y un deprimido o túnel una
vía con tunnel=* (layer<=-1). Las rampas casi nunca vienen marcadas: son las
vías normales que siguen al puente/túnel. Aquí se calcula, para cada nodo de
las vías cargadas del sector, cuánto sube o baja la calle respecto al terreno
(`dy`, metros), con rampas de pendiente fija hacia afuera del puente/túnel.

Reglas (generales, sin casos a mano):
- Un puente solo se eleva si de verdad pasa SOBRE otra calle de nivel más bajo
  (si no, es un puente sobre un arroyo/canal: se queda al ras).
- Un túnel siempre se deprime; lo que está bajo una calle de nivel más alto es
  la parte TECHADA (`cr`); lo demás es trinchera abierta (paso deprimido). Si
  nada lo cruza por arriba (bajo vías del tren, edificios, plazas), todo va
  techado.
- Las rampas siguen la vía que continúa más derecho (≤ 50°), hasta `pendiente`.
  Si no alcanza, la rampa se mete dentro del mismo puente/túnel.
- Las vías que se cruzan sin compartir nodo nunca hacen crucero (ya era así);
  los cruceros con |dy| > 5 cm no llevan parche ni semáforos.

Datos © colaboradores de OpenStreetMap, licencia ODbL.
"""
import heapq
import math

NO_CRUZAN = ("service", "pedestrian")  # calles que no cuentan como "pasa por debajo/encima"


def _capa(t):
    try:
        return int(float(str(t.get("layer", "0")).split(";")[0]))
    except ValueError:
        return 0


def nivel_tags(t):
    """Nivel de la vía según OSM: >0 puente, <0 túnel/deprimido, 0 al ras."""
    if t.get("bridge", "no") not in ("no", ""):
        c = _capa(t)
        return c if c >= 1 else 1
    if t.get("tunnel", "no") not in ("no", "", "building_passage"):
        c = _capa(t)
        return c if c <= -1 else -1
    return 0


def clave(x, z):
    return (round(x, 1), round(z, 1))


def _cruce(a, b, c, d):
    """t en [0,1] sobre a-b donde cruza c-d (propio, sin tocar puntas), o None."""
    rx, rz = b[0] - a[0], b[1] - a[1]
    sx, sz = d[0] - c[0], d[1] - c[1]
    den = rx * sz - rz * sx
    if abs(den) < 1e-9:
        return None
    qx, qz = c[0] - a[0], c[1] - a[1]
    t = (qx * sz - qz * sx) / den
    u = (qx * rz - qz * rx) / den
    if 0.0 < t < 1.0 and 0.0 < u < 1.0:
        return t
    return None


class _Rejilla:
    def __init__(self, celda=40.0):
        self.c = celda
        self.m = {}

    def _celdas(self, a, b):
        c = self.c
        for i in range(math.floor(min(a[0], b[0]) / c), math.floor(max(a[0], b[0]) / c) + 1):
            for j in range(math.floor(min(a[1], b[1]) / c), math.floor(max(a[1], b[1]) / c) + 1):
                yield (i, j)

    def meter(self, a, b, dato):
        for k in self._celdas(a, b):
            self.m.setdefault(k, []).append(dato)

    def cerca(self, a, b):
        vistos = set()
        for k in self._celdas(a, b):
            for d in self.m.get(k, ()):
                if id(d) not in vistos:
                    vistos.add(id(d))
                    yield d


def calcular(vias, cfg, techos=(), dentro=None):
    """vias: [{"id", "t", "w", "p": [(x, z)...], "nv": int, "sub": bool}] (todas las
    cargadas del sector con su halo, ya en metros; "sub" = location=underground:
    túnel techado entero). techos: polígonos (plazas, parques, edificios) que
    también techan un túnel que pasa por debajo; dentro(x, z, pol) = punto en polígono.
    Devuelve un dict:
      "dy":  {clave_nodo: metros}   (solo nodos con |dy| > 0)
      "nv":  {via_id: nivel final}  (0 si el puente no pasa sobre nada)
      "cr":  {(via_id, k): [[t0, t1], ...]}  tramos de otra vía que cruzan el tramo k
             (puente: las calles de abajo, sin pilas; túnel: la parte techada)
    """
    alto = float(cfg.get("alto_nivel_m", 6.0))
    hondo = float(cfg.get("hondo_nivel_m", 6.5))
    pend = float(cfg.get("pendiente", 0.08))
    giro_max = math.radians(float(cfg.get("giro_rampa_max_grados", 50)))
    margen = float(cfg.get("margen_cruce_m", 3.0))
    excluir = set(int(x) for x in cfg.get("excluir_vias", []))

    adj = {}
    for vi, v in enumerate(vias):
        for n, (x, z) in enumerate(v["p"]):
            adj.setdefault(clave(x, z), []).append((vi, n))
    des = [vi for vi, v in enumerate(vias) if v.get("nv", 0) != 0 and v["id"] not in excluir]
    nv_final = {vias[vi]["id"]: vias[vi]["nv"] for vi in des}
    if not des:
        return {"dy": {}, "nv": {}, "cr": {}, "cadenas": []}

    # cadenas: puentes (o túneles) del mismo nivel que comparten nodo
    padre = {vi: vi for vi in des}

    def raiz(a):
        while padre[a] != a:
            padre[a] = padre[padre[a]]
            a = padre[a]
        return a

    for lista in adj.values():
        ds = [vi for vi, _ in lista if vi in padre]
        for a in ds[1:]:
            if vias[a]["nv"] == vias[ds[0]]["nv"]:
                ra, rb = raiz(a), raiz(ds[0])
                if ra != rb:
                    padre[ra] = rb
    cadenas = {}
    for vi in des:
        cadenas.setdefault(raiz(vi), []).append(vi)

    # cruces con vías de otro nivel (sin nodo compartido)
    rej = _Rejilla()
    for vi, v in enumerate(vias):
        for k, (a, b) in enumerate(zip(v["p"], v["p"][1:])):
            rej.meter(a, b, (vi, k, a, b))
    rej_t = None
    if techos and dentro:
        rej_t = _Rejilla(60.0)
        for pol in techos:
            xs = [q[0] for q in pol]; zs = [q[1] for q in pol]
            rej_t.meter((min(xs), min(zs)), (max(xs), max(zs)), pol)
    cr = {}
    resumen = []
    for raiz_c, miembros in cadenas.items():
        nv = vias[miembros[0]]["nv"]
        hay = False
        cruzan = set()
        puntos = []
        for vi in miembros:
            v = vias[vi]
            for k, (a, b) in enumerate(zip(v["p"], v["p"][1:])):
                largo = math.hypot(b[0] - a[0], b[1] - a[1])
                if largo < 0.01:
                    continue
                for (vj, kj, c, d) in rej.cerca(a, b):
                    o = vias[vj]
                    if vj == vi or o["t"] in NO_CRUZAN or o["id"] in excluir:
                        continue
                    nvo = o.get("nv", 0)
                    if (nv > 0 and nvo >= nv) or (nv < 0 and nvo <= nv):
                        continue
                    t = _cruce(a, b, c, d)
                    if t is None:
                        continue
                    # medio ancho de la otra calle medido a lo largo de este tramo
                    ux, uz = (b[0] - a[0]) / largo, (b[1] - a[1]) / largo
                    lo = math.hypot(d[0] - c[0], d[1] - c[1]) or 1.0
                    seno = abs(ux * (d[1] - c[1]) / lo - uz * (d[0] - c[0]) / lo)
                    medio = (o["w"] / 2 + margen) / max(seno, 0.3)
                    cr.setdefault((v["id"], k), []).append([t - medio / largo, t + medio / largo])
                    cruzan.add(o.get("n") or o["t"])
                    puntos.append([round(a[0] + (b[0] - a[0]) * t, 1), round(a[1] + (b[1] - a[1]) * t, 1), round(ux, 3), round(uz, 3),
                                   round((d[0] - c[0]) / lo, 3), round((d[1] - c[1]) / lo, 3), o.get("n") or o["t"], o["w"], v["w"]])
                    hay = True
        resumen.append({"vias": [vias[vi]["id"] for vi in miembros], "nv": nv, "cruzan": sorted(cruzan), "puntos": puntos})
        if nv > 0 and not hay:
            for vi in miembros:  # puente sobre arroyo/canal/nada: al ras
                nv_final[vias[vi]["id"]] = 0
        elif nv < 0 and (not hay or any(vias[vi].get("sub") for vi in miembros)):
            for vi in miembros:  # nada encima que sepamos (tren) o subterráneo: techado entero
                v = vias[vi]
                for k in range(len(v["p"]) - 1):
                    cr[(v["id"], k)] = [[0.0, 1.0]]
        elif nv < 0 and techos:
            for vi in miembros:  # bajo una plaza, parque o edificio también va techado
                v = vias[vi]
                for k, (a, b) in enumerate(zip(v["p"], v["p"][1:])):
                    largo = math.hypot(b[0] - a[0], b[1] - a[1])
                    n = max(2, int(largo / 2.0))
                    polys = list(rej_t.cerca(a, b)) if rej_t else []
                    if not polys:
                        continue
                    for m in range(n):
                        t0, t1 = m / n, (m + 1) / n
                        x, z = a[0] + (b[0] - a[0]) * (t0 + t1) / 2, a[1] + (b[1] - a[1]) * (t0 + t1) / 2
                        if any(dentro(x, z, pol) for pol in polys):
                            cr.setdefault((v["id"], k), []).append([t0, t1])
    for k, ints in cr.items():  # juntar intervalos encimados, recortados a [0, 1]
        ints.sort()
        out = []
        for t0, t1 in ints:
            t0, t1 = max(0.0, t0), min(1.0, t1)
            if t1 <= t0:
                continue
            if out and t0 <= out[-1][1]:
                out[-1][1] = max(out[-1][1], t1)
            else:
                out.append([t0, t1])
        cr[k] = [[round(a, 4), round(b, 4)] for a, b in out]

    dy = {}

    def poner(k, val):
        if abs(val) > abs(dy.get(k, 0.0)):
            dy[k] = val

    for raiz_c, miembros in cadenas.items():
        nv = nv_final[vias[miembros[0]]["id"]]
        if nv == 0:
            continue
        meta = nv * alto if nv > 0 else nv * hondo
        largo_rampa = abs(meta) / pend
        en_cadena = set(miembros)
        # vecinos dentro de la cadena (para las distancias)
        vec = {}
        for vi in miembros:
            p = vias[vi]["p"]
            for n in range(len(p) - 1):
                a, b = clave(*p[n]), clave(*p[n + 1])
                l = math.hypot(p[n + 1][0] - p[n][0], p[n + 1][1] - p[n][1])
                vec.setdefault(a, []).append((b, l))
                vec.setdefault(b, []).append((a, l))
        # puntas: nodos de la cadena sin salida dentro de ella (ahí empieza la rampa)
        fuentes = []
        uniones = []  # nodos de en medio a los que llega otra vía (gazas): rampa por esa vía
        for k in vec:
            otras = [(vi, n) for vi, n in adj[k] if vi not in en_cadena]
            if len(vec[k]) >= 2:
                if otras:
                    uniones.append((k, otras))
                continue
            # dirección de llegada (desde la cadena hacia la punta)
            k2, _ = vec[k][0]
            hacia = (k[0] - k2[0], k[1] - k2[1])
            camino = _rampa(vias, adj, en_cadena, k, hacia, largo_rampa, giro_max)
            hecho = camino[-1][1] if camino else 0.0
            for kn, d in camino:
                poner(kn, meta * max(0.0, (hecho - d)) / largo_rampa)
            fuentes.append((hecho, k))
        if not fuentes:  # anillo cerrado: todo a la altura
            fuentes = [(largo_rampa, k) for k in vec]
        # dentro de la cadena: s = lo que ya subió afuera + distancia desde la punta
        mejor = {}
        cola = [(s, k) for s, k in fuentes]
        heapq.heapify(cola)
        while cola:
            s, k = heapq.heappop(cola)
            if k in mejor:
                continue
            mejor[k] = s
            for k2, l in vec.get(k, ()):
                if k2 not in mejor:
                    heapq.heappush(cola, (s + l, k2))
        for k, s in mejor.items():
            poner(k, meta * min(1.0, s / largo_rampa))
        for k, otras in uniones:
            v_k = meta * min(1.0, mejor.get(k, largo_rampa) / largo_rampa)
            l_k = abs(v_k) / pend
            if l_k < 1.0:
                continue
            for vi, n in otras:
                p = vias[vi]["p"]
                for m in (n - 1, n + 1):
                    if 0 <= m < len(p):
                        hacia = (p[m][0] - p[n][0], p[m][1] - p[n][1])
                        if math.hypot(*hacia) < 0.05:
                            continue
                        # arranca con un paso virtual hacia atrás para que _rampa tome esta vía
                        camino = _rampa(vias, adj, en_cadena, k, hacia, l_k, giro_max, solo=vi)
                        for kn, d in camino[1:]:
                            poner(kn, v_k * max(0.0, 1.0 - d / l_k))
    dy = {k: round(v, 2) for k, v in dy.items() if abs(v) >= 0.01}
    for r in resumen:
        r["nv_final"] = nv_final[r["vias"][0]]
    return {"dy": dy, "nv": nv_final, "cr": cr, "cadenas": resumen}


def _rampa(vias, adj, en_cadena, k0, hacia, largo, giro_max, solo=None):
    """Camino hacia afuera desde la punta k0 siguiendo la vía más derecha.
    Devuelve [(clave, distancia desde k0)] con la distancia creciente; el último
    punto es hasta donde llegó (≤ largo)."""
    camino = []
    d = 0.0
    k = k0
    dx, dz = hacia
    vistos = {k0}
    while d < largo:
        l0 = math.hypot(dx, dz) or 1.0
        ux, uz = dx / l0, dz / l0
        mejor = None
        for vi, n in adj.get(k, ()):
            if vi in en_cadena or (solo is not None and k == k0 and vi != solo):
                continue
            p = vias[vi]["p"]
            for m in (n - 1, n + 1):
                if 0 <= m < len(p):
                    q = p[m]
                    ex, ez = q[0] - p[n][0], q[1] - p[n][1]
                    le = math.hypot(ex, ez)
                    if le < 0.05 or clave(*q) in vistos:
                        continue
                    ang = math.acos(max(-1.0, min(1.0, (ex * ux + ez * uz) / le)))
                    if ang <= giro_max and (mejor is None or ang < mejor[0]):
                        mejor = (ang, q, le)
        if mejor is None:
            break
        _, q, le = mejor
        kq = clave(*q)
        vistos.add(kq)
        dx, dz = q[0] - k[0], q[1] - k[1]
        d += le
        camino.append((kq, min(d, largo)))
        k = kq
    if not camino:
        return [(k0, 0.0)]
    return [(k0, 0.0)] + camino


def inglete(vias, dy, nv):
    """Cortes en inglete para los tramos a desnivel: en un nodo donde se unen
    exactamente dos tramos, las orillas de ambos se cortan en la misma línea (así
    losa, barandal, muros y hueco del terreno empatan sin cuñas). Devuelve
    {(via_id, k): [ai, ad, bi, bd]}: cuánto se corre cada esquina (izquierda/derecha,
    en a=p0 y b=p1) a lo largo del tramo; 0 = corte recto."""
    extremos = {}
    for v in vias:
        for k, (a, b) in enumerate(zip(v["p"], v["p"][1:])):
            if math.hypot(b[0] - a[0], b[1] - a[1]) < 0.05:
                continue
            extremos.setdefault(clave(*a), []).append((v, k, 0))
            extremos.setdefault(clave(*b), []).append((v, k, 1))
    out = {}
    for lista in extremos.values():
        if len(lista) != 2:
            continue
        if not any(nv.get(v["id"], 0) != 0 or clave(*v["p"][k + punta]) in dy for v, k, punta in lista):
            continue
        datos = []
        for v, k, punta in lista:
            a, b = v["p"][k], v["p"][k + 1]
            l = math.hypot(b[0] - a[0], b[1] - a[1])
            ux, uz = (b[0] - a[0]) / l, (b[1] - a[1]) / l
            datos.append((v, k, punta, a if punta == 0 else b, (ux, uz), (-uz, ux), v["w"] / 2))
        for yo in range(2):
            v, k, punta, p, u, nrm, w = datos[yo]
            ov, ok, opunta, op, ou, onrm, ow = datos[1 - yo]
            # misma orientación si uno termina donde el otro empieza
            mismo = punta != opunta
            r = out.setdefault((v["id"], k), [0.0, 0.0, 0.0, 0.0])
            for lado, s in ((0, 1.0), (1, -1.0)):
                so = s if mismo else -s
                # orilla propia: p + nrm*w*s + t*u ; la otra: op + onrm*ow*so + t'*ou
                px, pz = p[0] + nrm[0] * w * s, p[1] + nrm[1] * w * s
                qx, qz = op[0] + onrm[0] * ow * so, op[1] + onrm[1] * ow * so
                den = u[0] * ou[1] - u[1] * ou[0]
                if abs(den) < 1e-4:
                    continue  # en línea recta: corte recto
                t = ((qx - px) * ou[1] - (qz - pz) * ou[0]) / den
                t = max(-2.0 * w, min(2.0 * w, t))
                r[punta * 2 + lado] = round(t, 2)
    return out


def datos_tramo(v, k, dn, ingletes):
    """Campos del tramo k de la vía v para los pasos a desnivel (vacío si va al ras):
    "y" = [dy inicio, dy fin] (m sobre/bajo el terreno), "nv" = nivel (>0 puente,
    <0 túnel), "cr" = [[t0, t1]] cruces con calles de otro nivel (puente: sin
    pilas ahí; túnel: la parte techada), "m" = inglete [ai, ad, bi, bd]."""
    a, b = v["p"][k], v["p"][k + 1]
    y0 = dn["dy"].get(clave(*a), 0.0)
    y1 = dn["dy"].get(clave(*b), 0.0)
    nv = dn["nv"].get(v["id"], 0)
    out = {}
    if y0 or y1 or nv:
        out["y"] = [y0, y1]
        if nv:
            out["nv"] = nv
            if (v["id"], k) in dn["cr"]:
                out["cr"] = dn["cr"][(v["id"], k)]
        m = ingletes.get((v["id"], k))
        if m and any(m):
            out["m"] = m
    return out


def franjas(vias, dn, ingletes, holgura=1.5):
    """Franjas (tramos) a desnivel: [{"caja": (x0, z0, x1, z1), "esq": [4 esquinas],
    "y": [y0, y1], "dato": {s, w, y, nv, cr, m}}]. caja con `holgura` (muros)."""
    out = []
    for v in vias:
        for k, (a, b) in enumerate(zip(v["p"], v["p"][1:])):
            d = datos_tramo(v, k, dn, ingletes)
            if not d:
                continue
            l = math.hypot(b[0] - a[0], b[1] - a[1])
            if l < 0.05:
                continue
            ux, uz = (b[0] - a[0]) / l, (b[1] - a[1]) / l
            nx, nz = -uz, ux
            w = v["w"] / 2
            m = d.get("m", [0.0, 0.0, 0.0, 0.0])
            esq = [(a[0] + nx * w + ux * m[0], a[1] + nz * w + uz * m[0]),
                   (b[0] + nx * w + ux * m[2], b[1] + nz * w + uz * m[2]),
                   (b[0] - nx * w + ux * m[3], b[1] - nz * w + uz * m[3]),
                   (a[0] - nx * w + ux * m[1], a[1] - nz * w + uz * m[1])]
            xs = [q[0] for q in esq]; zs = [q[1] for q in esq]
            dato = {"s": [round(a[0], 2), round(a[1], 2), round(b[0], 2), round(b[1], 2)], "w": v["w"]}
            dato.update(d)
            out.append({"caja": (min(xs) - holgura, min(zs) - holgura, max(xs) + holgura, max(zs) + holgura),
                        "esq": esq, "y": d["y"], "dato": dato})
    return out


def rejilla_franjas(fs):
    r = _Rejilla(50.0)
    for f in fs:
        x0, z0, x1, z1 = f["caja"]
        r.meter((x0, z0), (x1, z1), f)
    return r


def en_franja(rej, x, z, holgura=0.0):
    """¿(x, z) cae dentro de alguna franja a desnivel (más la holgura)?"""
    for f in rej.cerca((x, z), (x, z)):
        e = f["esq"]
        dentro = True
        for q in range(4):
            a, b = e[q], e[(q + 1) % 4]
            lx, lz = b[0] - a[0], b[1] - a[1]
            l = math.hypot(lx, lz) or 1.0
            # distancia con signo a la orilla (negativa = del lado de adentro)
            dist = ((z - a[1]) * lx - (x - a[0]) * lz) / l
            if dist > holgura:
                dentro = False
                break
        if dentro:
            return True
    return False
