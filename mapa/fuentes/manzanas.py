"""Arreglos de manzana sobre las huellas ML (metros del juego, +X este, +Z sur).

Las huellas de Google/Microsoft tienen dos defectos en la ciudad real:

1. **Huecos en las hileras** (colonias populares, p. ej. Oblatos): las casas son
   corridas y pegadas, pero las huellas dejan espacios de 1-10 m entre vecinas.
   `rellenar_huecos` recorre cada lado de cada calle, junta los frentes que ya hay
   (OSM, huellas, lotes) y tapa cada hueco angosto con una casa pegada a sus
   vecinas (misma línea de fachada, fondo y altura parecidos). Los huecos largos
   dentro de un frente denso se parten en casas de 6-12 m. El resto lo llena el
   relleno de siempre (mapa/rellenar_manzanas.py).

2. **Manzanas enteras como un solo polígono** (Centro): `subdividir` parte las
   huellas grandes en **lotes por fachada**: a lo largo de cada arista que da a la
   calle, tiras de 6-15 m de frente (semilla estable) con un fondo fijo por
   arista; las esquinas se reparten por la bisectriz (el punto va con la calle
   más cercana). Cada lote es un edificio propio (altura, color y fachada). El
   centro de la manzana queda como un cuerpo bajo (o patio si la huella no es
   convexa). Las paredes compartidas se marcan en "oc" ([[arista, alto del
   vecino]]) para que el generador no dibuje lo que no se ve.

Todo es determinista: la misma entrada da los mismos lotes (los sectores
vecinos del importador los calculan igual y cada uno se queda con los suyos).
"""
import math, random, zlib


# ---------------------------------------------------------------- geometría
def area(pts):
    return sum(pts[k][0] * pts[(k + 1) % len(pts)][1] - pts[(k + 1) % len(pts)][0] * pts[k][1]
               for k in range(len(pts))) / 2


def dentro(x, z, pts):
    ok = False
    j = len(pts) - 1
    for i in range(len(pts)):
        xi, zi = pts[i]; xj, zj = pts[j]
        if (zi > z) != (zj > z) and x < (xj - xi) * (z - zi) / (zj - zi + 1e-12) + xi:
            ok = not ok
        j = i
    return ok


def recortar(pts, nx, nz, c):
    """Sutherland-Hodgman: la parte del polígono con nx*x + nz*z <= c."""
    sal, n = [], len(pts)
    for i in range(n):
        p, q = pts[i], pts[(i + 1) % n]
        fp = nx * p[0] + nz * p[1] - c
        fq = nx * q[0] + nz * q[1] - c
        if fp <= 0:
            sal.append(p)
        if (fp < 0 < fq) or (fq < 0 < fp):
            t = fp / (fp - fq)
            sal.append((p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t))
    return sal


def limpiar(pts, tol=0.05):
    """Quita puntos repetidos y colineales."""
    out = []
    for p in pts:
        if not out or math.hypot(p[0] - out[-1][0], p[1] - out[-1][1]) > tol:
            out.append(p)
    if len(out) > 1 and math.hypot(out[0][0] - out[-1][0], out[0][1] - out[-1][1]) <= tol:
        out.pop()
    cambio = True
    while cambio and len(out) > 3:
        cambio = False
        for i in range(len(out)):
            a, b, c = out[i - 1], out[i], out[(i + 1) % len(out)]
            cr = (b[0] - a[0]) * (c[1] - b[1]) - (b[1] - a[1]) * (c[0] - b[0])
            if abs(cr) < tol * max(1e-6, math.hypot(c[0] - a[0], c[1] - a[1])):
                out.pop(i)
                cambio = True
                break
    return out


def simple(pts, tol=0.05):
    """¿El polígono no se cruza ni se toca a sí mismo? (el recorte de una huella
    cóncava puede dejar "puentes" de ancho cero; esos lotes se tiran)."""
    def o(a, b, c):
        return (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
    n = len(pts)
    for i in range(n):
        p1, p2 = pts[i], pts[(i + 1) % n]
        for j in range(i + 2, n):
            if i == 0 and j == n - 1:
                continue
            p3, p4 = pts[j], pts[(j + 1) % n]
            d1, d2, d3, d4 = o(p3, p4, p1), o(p3, p4, p2), o(p1, p2, p3), o(p1, p2, p4)
            if (d1 > 0) != (d2 > 0) and (d3 > 0) != (d4 > 0):
                return False
        for j in range(n):  # un vértice pegado a una arista que no es suya
            if j == i or j == (i + 1) % n:
                continue
            if dist_seg(pts[j][0], pts[j][1], p1[0], p1[1], p2[0], p2[1])[0] < tol:
                return False
    return True


def casco(pts):
    """Envolvente convexa (monotone chain)."""
    p = sorted(set((round(x, 3), round(z, 3)) for x, z in pts))
    if len(p) < 3:
        return p
    cr = lambda o, a, b: (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])
    lo, hi = [], []
    for q in p:
        while len(lo) >= 2 and cr(lo[-2], lo[-1], q) <= 0:
            lo.pop()
        lo.append(q)
    for q in reversed(p):
        while len(hi) >= 2 and cr(hi[-2], hi[-1], q) <= 0:
            hi.pop()
        hi.append(q)
    return lo[:-1] + hi[:-1]


def dist_seg(px, pz, x0, z0, x1, z1):
    dx, dz = x1 - x0, z1 - z0
    l2 = dx * dx + dz * dz or 1e-9
    t = max(0.0, min(1.0, ((px - x0) * dx + (pz - z0) * dz) / l2))
    cx, cz = x0 + t * dx, z0 + t * dz
    return math.hypot(px - cx, pz - cz), cx, cz, t


class Rejilla:
    """Índice espacial simple por cajas."""

    def __init__(self, celda=40.0):
        self.celda, self.d = celda, {}

    def meter(self, cosa, xmin, zmin, xmax, zmax):
        c = self.celda
        for i in range(math.floor(xmin / c), math.floor(xmax / c) + 1):
            for j in range(math.floor(zmin / c), math.floor(zmax / c) + 1):
                self.d.setdefault((i, j), []).append(cosa)

    def cerca(self, xmin, zmin, xmax, zmax):
        c, vistos = self.celda, set()
        for i in range(math.floor(xmin / c), math.floor(xmax / c) + 1):
            for j in range(math.floor(zmin / c), math.floor(zmax / c) + 1):
                for cosa in self.d.get((i, j), ()):
                    if id(cosa) not in vistos:
                        vistos.add(id(cosa))
                        yield cosa


def caja(pts):
    xs = [p[0] for p in pts]; zs = [p[1] for p in pts]
    return min(xs), min(zs), max(xs), max(zs)


# ---------------------------------------------------------------- densidad urbana
def densidad(vias, cfg_relleno):
    """urbano(x, z): misma regla que el relleno (metros de calle en 3x3 celdas)."""
    celda = cfg_relleno.get("densidad_celda_m", 100.0)
    dmin = cfg_relleno.get("densidad_calles_min_m", 0)
    no_cuentan = set(cfg_relleno.get("calles_sin_densidad", []))
    dens = {}
    for v in vias:
        if v["t"] in no_cuentan:
            continue
        for (x0, z0), (x1, z1) in zip(v["p"], v["p"][1:]):
            l = math.hypot(x1 - x0, z1 - z0)
            n = max(1, int(l / (celda / 2)))
            for k in range(n):
                t = (k + 0.5) / n
                c = (math.floor((x0 + (x1 - x0) * t) / celda), math.floor((z0 + (z1 - z0) * t) / celda))
                dens[c] = dens.get(c, 0.0) + l / n

    def urbano(x, z):
        if dmin <= 0:
            return True
        cx, cz = math.floor(x / celda), math.floor(z / celda)
        return sum(dens.get((cx + dx, cz + dz), 0.0) for dx in (-1, 0, 1) for dz in (-1, 0, 1)) >= dmin
    return urbano


def rejilla_vias(vias, celda=40.0, sin=("footway", "path", "cycleway", "steps")):
    r = Rejilla(celda)
    for v in vias:
        if v["t"] in sin:
            continue
        m = v["w"] / 2
        for (x0, z0), (x1, z1) in zip(v["p"], v["p"][1:]):
            r.meter((x0, z0, x1, z1, m, v["t"]), min(x0, x1) - m, min(z0, z1) - m, max(x0, x1) + m, max(z0, z1) + m)
    return r


# ---------------------------------------------------------------- frentes de una huella
def frentes(pts, rv, dist_max=10.0, largo_min=4.0, banqueta=2.5):
    """Aristas que dan a una calle: [(k, ax, az, ux, uz, largo, nx_in, nz_in, borde)]
    (borde = distancia de la arista a la orilla de la banqueta).
    La calle debe estar afuera, casi paralela y a menos de dist_max de la orilla
    de la banqueta."""
    sal = []
    n = len(pts)
    for k in range(n):
        (ax, az), (bx, bz) = pts[k], pts[(k + 1) % n]
        L = math.hypot(bx - ax, bz - az)
        if L < largo_min:
            continue
        ux, uz = (bx - ax) / L, (bz - az) / L
        mx, mz = (ax + bx) / 2, (az + bz) / 2
        nx, nz = -uz, ux
        if dentro(mx + nx * 0.3, mz + nz * 0.3, pts):
            nin = (nx, nz)
        else:
            nin = (-nx, -nz)
        mejor = None
        r = dist_max + 30
        for x0, z0, x1, z1, m, t in rv.cerca(mx - r, mz - r, mx + r, mz + r):
            if t in ("service",):
                continue
            sl = math.hypot(x1 - x0, z1 - z0) or 1e-9
            if abs(ux * (x1 - x0) / sl + uz * (z1 - z0) / sl) < 0.8:
                continue
            d, cx, cz, _ = dist_seg(mx, mz, x0, z0, x1, z1)
            if (cx - mx) * nin[0] + (cz - mz) * nin[1] > 0:
                continue  # la calle queda adentro: no es este lado
            borde = d - m - banqueta
            if borde <= dist_max and (mejor is None or borde < mejor):
                mejor = borde
        if mejor is not None:
            sal.append((k, ax, az, ux, uz, L, nin[0], nin[1], mejor))
    return sal


def adelantar(e, rv, rb, C, banqueta):
    """Lleva la fachada de una huella a la orilla de la banqueta si quedó metida
    unos metros (las huellas de ML son el techo visto desde arriba; las casas de la
    colonia están al paño de la banqueta). Cambia e["p"]; True si la movió."""
    pts = [list(p) for p in e["p"]]
    fr = frentes([tuple(p) for p in pts], rv, C["adelantar_max_m"] + 0.5, 3.0, banqueta)
    mov = [[0.0, 0.0] for _ in pts]
    hubo = False
    n = len(pts)
    for k, ax, az, ux, uz, L, nx, nz, borde in fr:
        if not (0.3 < borde <= C["adelantar_max_m"]):
            continue
        d = borde - 0.1
        bx, bz = ax + ux * L, az + uz * L
        # la franja que se agrega no debe pisar otro edificio ni otra calle
        q = [(ax, az), (bx, bz), (bx - nx * d, bz - nz * d), (ax - nx * d, az - nz * d)]
        if fraccion_ocupada(q, rb, rv, banqueta, yo=e) > 0.1:
            continue
        for v in (k, (k + 1) % n):
            mov[v][0] -= nx * d
            mov[v][1] -= nz * d
        hubo = True
    if hubo:
        nuevo = [[round(p[0] + m[0], 2), round(p[1] + m[1], 2)] for p, m in zip(pts, mov)]
        if not simple(nuevo):
            return False  # mover el frente la torció: se queda como estaba
        e["p"] = nuevo
    return hubo


def fraccion_ocupada(q, rb, rv, banqueta, yo=None, n=5):
    """Fracción de una rejilla n x n de puntos del cuadrilátero q que cae dentro de
    otro edificio (rb) o sobre una calle con su banqueta (rv)."""
    A, B, Cc, D = q
    malos = 0
    for a_ in range(n):
        for b_ in range(n):
            fu, fv = (a_ + 0.5) / n, (b_ + 0.5) / n
            x = A[0] + (B[0] - A[0]) * fu + (D[0] - A[0]) * fv
            z = A[1] + (B[1] - A[1]) * fu + (D[1] - A[1]) * fv
            if any(o is not yo and dentro(x, z, o["p"]) for o in rb.cerca(x, z, x, z)):
                malos += 1
                continue
            for x0, z0, x1, z1, m, t in rv.cerca(x, z, x, z):
                if dist_seg(x, z, x0, z0, x1, z1)[0] < m + banqueta * 0.9:
                    malos += 1
                    break
    return malos / (n * n)


# ---------------------------------------------------------------- lotes por fachada
def subdividir(e, rv, C, pisos, pesos, alto_piso):
    """Parte la huella e en lotes por fachada. Devuelve [] si no hace falta.

    Cada arista de frente k tiene un fondo D_k y se parte en tiras de 6-15 m.
    Contra las otras aristas de frente g:
    - opuestas (casi paralelas, de cara): el lote llega hasta la mitad (bisectriz);
    - del mismo lado (seguidas): se corta en el vértice que comparten;
    - en esquina: la arista más larga se queda con la esquina (lote rectangular,
      como en el Centro) y la otra empieza detrás de su fondo (d_g >= D_g)."""
    pts = [tuple(p) for p in e["p"]]
    fr = frentes(pts, rv, C["lote_frente_dist_m"], 4.0)
    if not fr:
        return []
    a = abs(area(pts))
    largo_max = max(f[5] for f in fr)
    if a < C["lote_area_min_m2"] and largo_max < C["lote_frente_min_m"]:
        return []
    hid = str(e["id"])
    rnd = random.Random(zlib.crc32(hid.encode()))
    hull = casco(pts)
    convexa = len(hull) >= 3 and a >= 0.9 * abs(area(hull))
    fondo_min, fondo_max = C["lote_fondo_m"]
    # fondo por arista (todos sus lotes igual, para que el centro cuadre)
    fondos = {f[0]: rnd.uniform(fondo_min, fondo_max) for f in fr}
    prio = {f[0]: (f[5], -f[0]) for f in fr}
    lotes = []
    for f in fr:
        k, ax, az, ux, uz, L, nx, nz, _ = f
        D = fondos[k]
        na = nx * ax + nz * az
        ua = ux * ax + uz * az
        cortes_extra = []   # half-planes (cx, cz, c): cx*x + cz*z <= c
        lineas_oc = []      # (nx, nz, c, alto): aristas del lote sobre esa línea quedan tapadas
        ini_libre = fin_libre = True
        for g in fr:
            if g[0] == k:
                continue
            gk, gax, gaz, gux, guz, gL, gnx, gnz, _ = g
            gbx, gbz = gax + gux * gL, gaz + guz * gL
            if not convexa:
                cerca_ = min(dist_seg(ax, az, gax, gaz, gbx, gbz)[0], dist_seg(ax + ux * L, az + uz * L, gax, gaz, gbx, gbz)[0],
                             dist_seg(gax, gaz, ax, az, ax + ux * L, az + uz * L)[0])
                if cerca_ > 2 * max(D, fondos[gk]):
                    continue
            cosn = nx * gnx + nz * gnz
            gna = gnx * gax + gnz * gaz
            if cosn > 0.7:  # mismo lado de la calle: se corta en el vértice compartido
                if math.hypot(ax + ux * L - gax, az + uz * L - gaz) < 0.5:
                    fin_libre = False
                elif math.hypot(gbx - ax, gbz - az) < 0.5:
                    ini_libre = False
            elif cosn < -0.7:  # de cara: hasta la mitad
                cortes_extra.append((nx - gnx, nz - gnz, na - gna))
                lineas_oc.append((nx - gnx, nz - gnz, na - gna, ("lotes", gk)))
            elif prio[gk] > prio[k]:  # esquina: la otra arista se queda con ella
                cortes_extra.append((-gnx, -gnz, -(gna + fondos[gk])))
                lineas_oc.append((gnx, gnz, gna + fondos[gk], ("lotes", gk)))
        # anchos de 6-15 m al azar; el último absorbe el sobrante chico
        anchos, s = [], 0.0
        wmin, wmax = C["lote_ancho_m"]
        while s < L - 1e-6:
            w = rnd.uniform(wmin, wmax)
            if L - (s + w) < wmin:
                w = L - s if L - s <= wmax * 1.3 else (L - s) / 2
            anchos.append(w)
            s += w
        cortes = [0.0]
        for w in anchos:
            cortes.append(cortes[-1] + w)
        n = len(anchos)
        for i in range(n):
            q = list(pts)
            t0, t1 = cortes[i], cortes[i + 1]
            lo = t0 if i > 0 else (-D / 2 if ini_libre else 0.0)
            hi = t1 if i < n - 1 else (L + D / 2 if fin_libre else L)
            q = recortar(q, -ux, -uz, -(ua + lo))
            q = recortar(q, ux, uz, ua + hi) if q else q
            q = recortar(q, nx, nz, na + D) if q else q  # fondo
            for cx_, cz_, c_ in cortes_extra:
                q = recortar(q, cx_, cz_, c_) if q else q
            q = limpiar(q) if q else q
            if len(q) < 3 or abs(area(q)) < C["lote_area_minima_m2"] or not simple(q):
                continue
            # la arista del frente va primero (f = 0 en el importador)
            mejor, kf = None, 0
            for j in range(len(q)):
                p0, p1 = q[j], q[(j + 1) % len(q)]
                l = math.hypot(p1[0] - p0[0], p1[1] - p0[1])
                if l < 1.0:
                    continue
                d0 = abs((p0[0] - ax) * nx + (p0[1] - az) * nz)
                d1 = abs((p1[0] - ax) * nx + (p1[1] - az) * nz)
                par = abs(((p1[0] - p0[0]) * ux + (p1[1] - p0[1]) * uz) / l)
                cal = d0 + d1 + (1 - par) * 10
                if mejor is None or cal < mejor:
                    mejor, kf = cal, j
            q = q[kf:] + q[:kf]
            if area(q) * area(pts) < 0:
                # mismo sentido de giro que la huella, sin perder el frente en la 0
                q = [q[1], q[0]] + list(reversed(q[2:]))
            h = rnd.choices(pisos, pesos)[0] * alto_piso
            if e.get("h_real"):
                h = max(alto_piso, e["h"] + rnd.choice((-1, 0, 0, 1)) * alto_piso)
            lotes.append({"id": f"{hid}_{k}_{i}", "p": [[round(x, 2), round(z, 2)] for x, z in q],
                          "h": round(h, 1), "ml": e.get("ml"), "gen": True, "lote": 1,
                          "_c": (k, i, n, t0, t1, ux, uz, ua, D, na, nx, nz, lineas_oc)})
    if not lotes:
        return []
    alto_min = {}
    for l in lotes:
        k = l["_c"][0]
        alto_min[k] = min(alto_min.get(k, 1e9), l["h"])
    # centro de la manzana: cuerpo bajo (solo si la huella es convexa)
    centro = None
    if convexa:
        q = list(pts)
        for f in fr:
            k, ax, az, ux, uz, L, nx, nz, _ = f
            q = recortar(q, -nx, -nz, -(nx * ax + nz * az + fondos[k])) if q else q
        q = limpiar(q) if q else q
        if q and len(q) >= 3 and abs(area(q)) >= C["lote_area_minima_m2"] and simple(q):
            if area(q) * area(pts) < 0:
                q.reverse()
            hc = min(l["h"] for l in lotes)
            centro = {"id": f"{hid}_c", "p": [[round(x, 2), round(z, 2)] for x, z in q], "h": round(min(hc, alto_piso), 1),
                      "ml": e.get("ml"), "lote": 2, "oc": [[j, round(hc, 1)] for j in range(len(q))]}
    # paredes compartidas (pegadas a un vecino): vecino de la misma arista, centro,
    # lotes de la esquina o de enfrente. Alto tapado = el del vecino más bajo posible.
    por = {(l["_c"][0], l["_c"][1]): l for l in lotes}
    for l in lotes:
        k, i, n, t0, t1, ux, uz, ua, D, na, nx, nz, lineas_oc = l["_c"]
        oc = []
        p = l["p"]
        for j in range(len(p)):
            p0, p1 = p[j], p[(j + 1) % len(p)]
            s0, s1 = ux * p0[0] + uz * p0[1] - ua, ux * p1[0] + uz * p1[1] - ua
            alto = None
            if i > 0 and abs(s0 - t0) < 0.05 and abs(s1 - t0) < 0.05:
                alto = por[(k, i - 1)]["h"] if (k, i - 1) in por else None
            elif i < n - 1 and abs(s0 - t1) < 0.05 and abs(s1 - t1) < 0.05:
                alto = por[(k, i + 1)]["h"] if (k, i + 1) in por else None
            if alto is None and centro is not None:
                d0, d1 = nx * p0[0] + nz * p0[1] - na, nx * p1[0] + nz * p1[1] - na
                if abs(d0 - D) < 0.05 and abs(d1 - D) < 0.05:
                    alto = centro["h"]
            if alto is None:
                for cx_, cz_, c_, (_, gk) in lineas_oc:
                    nn = math.hypot(cx_, cz_) or 1e-9
                    if abs(cx_ * p0[0] + cz_ * p0[1] - c_) / nn < 0.05 and abs(cx_ * p1[0] + cz_ * p1[1] - c_) / nn < 0.05:
                        alto = alto_min.get(gk)
                        break
            if alto is not None:
                oc.append([j, round(min(alto, l["h"]), 1)])
        if oc:
            l["oc"] = oc
        del l["_c"]
    return lotes + ([centro] if centro else [])


# ---------------------------------------------------------------- huecos de las hileras
def _proyectar(poli, acum, ks, x, z):
    """(s, d) del punto sobre los segmentos ks de la polilínea: s = distancia a lo
    largo, d con signo (positivo a la izquierda (-dz, dx))."""
    mejor = None
    for k in ks:
        (x0, z0), (x1, z1) = poli[k], poli[k + 1]
        d, cx, cz, t = dist_seg(x, z, x0, z0, x1, z1)
        if mejor is None or d < mejor[0]:
            dx, dz = x1 - x0, z1 - z0
            l = math.hypot(dx, dz) or 1e-9
            lado = 1 if (-(dz) * (x - cx) + dx * (z - cz)) >= 0 else -1
            mejor = (d, acum[k] + t * l, lado * d)
    return mejor[1], mejor[2]


def _punto_en(poli, acum, s):
    for k in range(1, len(acum)):
        if acum[k] >= s:
            t = (s - acum[k - 1]) / max(acum[k] - acum[k - 1], 1e-9)
            (x0, z0), (x1, z1) = poli[k - 1], poli[k]
            return (x0 + (x1 - x0) * t, z0 + (z1 - z0) * t)
    return tuple(poli[-1])


def rellenar_huecos(edificios, vias, rv, urbano, en_region, C, cfg_relleno, alto_piso):
    """Casas pegadas en los huecos de las hileras. `edificios`: todo lo que ya hay
    (OSM, huellas y lotes). Devuelve los edificios nuevos (gen, ml "hueco")."""
    banq = cfg_relleno["banqueta_m"]
    sin_lotes = set(cfg_relleno["calles_sin_lotes"]) | {"footway", "path", "cycleway", "steps", "pedestrian", "track"}
    rb = Rejilla(30.0)
    for e in edificios:
        rb.meter(e, *caja(e["p"]))
    hmax, hdenso = C["hueco_max_m"], C["hueco_denso_max_m"]
    nuevos = []

    for v in vias:
        if v["t"] in sin_lotes or len(v["p"]) < 2:
            continue
        poli = v["p"]
        acum = [0.0]
        for (x0, z0), (x1, z1) in zip(poli, poli[1:]):
            acum.append(acum[-1] + math.hypot(x1 - x0, z1 - z0))
        if acum[-1] < 10:
            continue
        frente = v["w"] / 2 + banq
        r = frente + 25
        segs = Rejilla(40.0)
        cands = {}
        for k in range(len(poli) - 1):
            (x0, z0), (x1, z1) = poli[k], poli[k + 1]
            segs.meter(k, min(x0, x1) - r, min(z0, z1) - r, max(x0, x1) + r, max(z0, z1) + r)
            for e in rb.cerca(min(x0, x1) - r, min(z0, z1) - r, max(x0, x1) + r, max(z0, z1) + r):
                cands[id(e)] = e
        lados = {1: [], -1: []}
        for e in sorted(cands.values(), key=lambda e: str(e["id"])):
            ex0, ez0, ex1, ez1 = caja(e["p"])
            ks = sorted(set(segs.cerca(ex0 - 5, ez0 - 5, ex1 + 5, ez1 + 5)))
            if not ks:
                continue
            sd = [_proyectar(poli, acum, ks, x, z) for x, z in e["p"]]
            lado = 1 if sum(d for _, d in sd) >= 0 else -1
            ds = [abs(d) for s, d in sd if (d >= 0) == (lado > 0)]
            if not ds:
                continue
            fr0 = min(ds)
            if not (frente - 3.0 <= fr0 <= frente + 8.0):
                continue
            delante = [s for s, d in sd if (d >= 0) == (lado > 0) and abs(d) <= fr0 + 3.0]
            s0, s1 = min(delante), max(delante)
            if s1 - s0 < 2.0 or s1 < 0 or s0 > acum[-1]:
                continue
            fondo = max(abs(d) for _, d in sd) - fr0
            lados[lado].append([s0, s1, fr0, fondo, e["h"]])
        for lado, iv in lados.items():
            if len(iv) < 2:
                continue
            iv.sort()
            # une los que se enciman (el frente corrido)
            unidos = [list(iv[0])]
            for s0, s1, f0, fo, h in iv[1:]:
                u = unidos[-1]
                if s0 <= u[1] + 0.3:
                    if s1 > u[1]:
                        u[1], u[2], u[3], u[4] = s1, f0, fo, h  # el de adelante manda en la punta
                else:
                    unidos.append([s0, s1, f0, fo, h])
            ocupado = [(u[0], u[1]) for u in unidos]
            for a, b in zip(unidos, unidos[1:]):
                g = b[0] - a[1]
                if g < C["hueco_min_m"] or g > hdenso:
                    continue
                if g > hmax:
                    # hueco largo: solo si el frente alrededor está casi lleno (manzana densa)
                    c0, c1 = a[1] - 50, b[0] + 50
                    lleno = sum(max(0.0, min(e1, c1) - max(e0, c0)) for e0, e1 in ocupado)
                    if lleno / max(1.0, (c1 - c0) - g) < C["hueco_denso_lleno"]:
                        continue
                s0, s1 = a[1], b[0]
                fr0 = max(frente - 0.2, (a[2] + b[2]) / 2)
                fondo = max(C["hueco_fondo_m"][0], min(C["hueco_fondo_m"][1], min(a[3], b[3])))
                partes = max(1, math.ceil(g / hmax))
                rnd = random.Random(f"h{v['id']}:{lado}:{s0:.1f}")
                corte = [s0]
                for k in range(1, partes):
                    corte.append(s0 + g * k / partes + rnd.uniform(-1.0, 1.0))
                corte.append(s1)
                for k in range(partes):
                    A0 = _punto_en(poli, acum, corte[k])
                    B0 = _punto_en(poli, acum, corte[k + 1])
                    dx, dz = B0[0] - A0[0], B0[1] - A0[1]
                    l = math.hypot(dx, dz)
                    if l < (corte[k + 1] - corte[k]) * 0.8 or l < 1.0:
                        continue  # curva cerrada
                    nx, nz = -dz / l * lado, dx / l * lado
                    A = (A0[0] + nx * fr0, A0[1] + nz * fr0)
                    B = (B0[0] + nx * fr0, B0[1] + nz * fr0)
                    if not (en_region(*A) and en_region(*B) and urbano(*A)):
                        continue
                    puesto = None
                    for fo in (fondo, fondo * 0.6, 5.0):
                        q = [A, B, (B[0] + nx * fo, B[1] + nz * fo), (A[0] + nx * fo, A[1] + nz * fo)]
                        if fraccion_ocupada(q, rb, rv, banq) <= C["hueco_traslape_max"]:
                            puesto = q
                            break
                    if puesto is None:
                        continue
                    hv = [a[4], b[4]]
                    pis = max(1, min(4, round(rnd.choice(hv) / alto_piso) + rnd.choice((-1, 0, 0, 0, 1))))
                    e = {"id": f"r{v['id']}_{lado}_{int(corte[k] * 10)}",
                         "p": [[round(x, 2), round(z, 2)] for x, z in puesto],
                         "h": round(pis * alto_piso, 1), "ml": "hueco", "gen": True}
                    nuevos.append(e)
                    rb.meter(e, *caja(e["p"]))
    return nuevos
