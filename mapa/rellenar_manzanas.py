"""Rellena las manzanas que OSM no tiene dibujadas con lotes generados.

Idea: una cuadrícula de ocupación de 1 m (por pedazos perezosos y comprimidos, para que escale) donde se
marcan calles+banqueta, parques/plazas y edificios reales. Luego se recorre cada
calle por ambos lados poniendo lotes pegados a la banqueta, alineados con la
calle (fachada corrida, como el Centro). Si un lote choca, se prueba más
angosto/menos profundo o se salta. El interior de la manzana queda libre (patios).
Todo es determinista: la misma entrada da el mismo mapa.
"""
import math, random, zlib

CELDA = 1.0   # metros por celda
BLOQUE = 250  # celdas por lado de cada pedazo de la cuadrícula
CALIENTES = 400  # pedazos descomprimidos a la vez (~25 MB)


class Ocupacion:
    """Cuadrícula perezosa: cada pedazo se arma la primera vez que se usa, marcando
    las figuras fijas (calles, áreas, edificios) registradas que lo tocan. Solo
    `calientes` pedazos viven descomprimidos; el resto se guarda con zlib. Así la
    RAM no crece con el radio del anillo, y el resultado es idéntico a marcar
    todo de golpe (marcar solo pone unos; el orden no importa)."""

    def __init__(self, calientes=CALIENTES):
        self.pedazos = {}    # (bx, bz) -> bytearray (calientes, en orden de llegada)
        self.frios = {}      # (bx, bz) -> bytes comprimidos
        self.fijas = {}      # (bx, bz) -> [figura] aún sin marcar
        self.calientes = calientes
        self._ventana = None  # pedazo que se está armando (recorta las marcas)

    def registrar_capsula(self, x0, z0, x1, z1, radio):
        self._registrar(("c", x0, z0, x1, z1, radio),
                        min(x0, x1) - radio, max(x0, x1) + radio, min(z0, z1) - radio, max(z0, z1) + radio)

    def registrar_poligono(self, pts, margen=0.0):
        xs = [p[0] for p in pts]; zs = [p[1] for p in pts]
        self._registrar(("p", pts, margen), min(xs) - margen, max(xs) + margen, min(zs) - margen, max(zs) + margen)

    def _registrar(self, figura, xmin, xmax, zmin, zmax):
        for bz in range(math.floor(zmin / CELDA) // BLOQUE, math.floor(zmax / CELDA) // BLOQUE + 1):
            for bx in range(math.floor(xmin / CELDA) // BLOQUE, math.floor(xmax / CELDA) // BLOQUE + 1):
                self.fijas.setdefault((bx, bz), []).append(figura)

    def _pedazo(self, bx, bz, crear):
        k = (bx, bz)
        p = self.pedazos.get(k)
        if p is not None:
            return p
        z = self.frios.pop(k, None)
        if z is not None:
            p = bytearray(zlib.decompress(z))
            self.pedazos[k] = p
        elif k in self.fijas:
            p = self.pedazos[k] = bytearray(BLOQUE * BLOQUE)
            self._ventana = k
            for f in self.fijas.pop(k):
                if f[0] == "c":
                    self.marcar_capsula(*f[1:])
                else:
                    self.marcar_poligono(f[1], margen=f[2])
            self._ventana = None
        elif crear:
            p = self.pedazos[k] = bytearray(BLOQUE * BLOQUE)
        else:
            return None
        while len(self.pedazos) > self.calientes:
            viejo = next(iter(self.pedazos))
            self.frios[viejo] = zlib.compress(self.pedazos.pop(viejo), 1)
        return p

    def _filas(self, czmin, czmax):
        """Filas a recorrer; si se arma un pedazo, solo las suyas."""
        if self._ventana is not None:
            czmin = max(czmin, self._ventana[1] * BLOQUE)
            czmax = min(czmax, self._ventana[1] * BLOQUE + BLOQUE - 1)
        return range(czmin, czmax + 1)

    def marcar(self, cx, cz):
        bx, bz = cx // BLOQUE, cz // BLOQUE
        self._pedazo(bx, bz, True)[(cz - bz * BLOQUE) * BLOQUE + (cx - bx * BLOQUE)] = 1

    def ocupado(self, x, z):
        cx, cz = math.floor(x / CELDA), math.floor(z / CELDA)
        bx, bz = cx // BLOQUE, cz // BLOQUE
        p = self._pedazo(bx, bz, False)
        return p is not None and p[(cz - bz * BLOQUE) * BLOQUE + (cx - bx * BLOQUE)] == 1

    def _marcar_fila(self, cz, inicio, fin):
        """Marca un intervalo inclusivo, dividido en los bloques que atraviesa."""
        bz, fila = divmod(cz, BLOQUE)
        if self._ventana is not None:
            if bz != self._ventana[1]:
                return
            inicio = max(inicio, self._ventana[0] * BLOQUE)
            fin = min(fin, self._ventana[0] * BLOQUE + BLOQUE - 1)
        while inicio <= fin:
            bx, columna = divmod(inicio, BLOQUE)
            cantidad = min(fin - inicio + 1, BLOQUE - columna)
            pedazo = self._pedazo(bx, bz, True)
            indice = fila * BLOQUE + columna
            pedazo[indice:indice + cantidad] = b"\x01" * cantidad
            inicio += cantidad

    def marcar_capsula(self, x0, z0, x1, z1, radio):
        """Celdas a distancia <= radio del segmento (una calle con su banqueta)."""
        dx, dz = x1 - x0, z1 - z0
        l2 = dx * dx + dz * dz or 1e-9
        xmin = math.floor((min(x0, x1) - radio) / CELDA)
        xmax = math.floor((max(x0, x1) + radio) / CELDA)
        radio2 = radio * radio
        for cz in self._filas(math.floor((min(z0, z1) - radio) / CELDA), math.floor((max(z0, z1) + radio) / CELDA)):
            pz = (cz + 0.5) * CELDA
            def pertenece(cx):
                px = (cx + 0.5) * CELDA
                t = max(0.0, min(1.0, ((px - x0) * dx + (pz - z0) * dz) / l2))
                ex, ez = px - (x0 + t * dx), pz - (z0 + t * dz)
                return ex * ex + ez * ez <= radio2

            # La intersección de una cápsula convexa con una fila es un intervalo.
            t = max(0.0, min(1.0, (pz - z0) / dz)) if dz else 0.5
            centro = max(xmin, min(xmax, round((x0 + t * dx) / CELDA - 0.5)))
            if not pertenece(centro):
                if centro > xmin and pertenece(centro - 1): centro -= 1
                elif centro < xmax and pertenece(centro + 1): centro += 1
                else: continue
            lo, hi = xmin, centro
            while lo < hi:
                medio = (lo + hi) // 2
                if pertenece(medio): hi = medio
                else: lo = medio + 1
            inicio = lo
            lo, hi = centro, xmax
            while lo < hi:
                medio = (lo + hi + 1) // 2
                if pertenece(medio): lo = medio
                else: hi = medio - 1
            self._marcar_fila(cz, inicio, lo)

    def marcar_poligono(self, pts, margen=0.0):
        xs = [p[0] for p in pts]; zs = [p[1] for p in pts]
        xmin = math.floor((min(xs) - margen) / CELDA)
        xmax = math.floor((max(xs) + margen) / CELDA)
        aristas = list(zip(pts, pts[-1:] + pts[:-1]))
        for cz in self._filas(math.floor((min(zs) - margen) / CELDA), math.floor((max(zs) + margen) / CELDA)):
            z = (cz + 0.5) * CELDA
            cortes = sorted((xj - xi) * (z - zi) / (zj - zi + 1e-12) + xi
                            for (xi, zi), (xj, zj) in aristas if (zi > z) != (zj > z))
            for izquierda, derecha in zip(cortes[::2], cortes[1::2]):
                inicio = max(xmin, math.ceil(izquierda / CELDA - 0.5))
                fin = min(xmax, math.floor(derecha / CELDA - 0.5))
                # Los extremos se comprueban con la prueba original, también en
                # caso de que un corte caiga exactamente en el centro de celda.
                while inicio <= fin and not dentro((inicio + 0.5) * CELDA, z, pts): inicio += 1
                while fin >= inicio and not dentro((fin + 0.5) * CELDA, z, pts): fin -= 1
                if inicio <= fin: self._marcar_fila(cz, inicio, fin)
        if margen > 0:  # contorno engordado
            for a, b in zip(pts, pts[1:] + pts[:1]):
                self.marcar_capsula(a[0], a[1], b[0], b[1], margen)

    def libre_rect(self, esquinas, paso=1.5, hueco=0.8):
        """¿Está libre el rectángulo A,B,C,D (con un hueco hacia adentro)?"""
        a, b, c, d = esquinas
        ux, uz = b[0] - a[0], b[1] - a[1]
        vx, vz = d[0] - a[0], d[1] - a[1]
        lu, lv = math.hypot(ux, uz), math.hypot(vx, vz)
        if lu < 2 * hueco or lv < 2 * hueco:
            return False
        nu, nv = max(2, int(lu / paso) + 1), max(2, int(lv / paso) + 1)
        # Probar primero una muestra central acelera los choques frecuentes.
        # Se conservan exactamente las operaciones de la cuadrícula original.
        i, j = nu // 2, nv // 2
        fu = (hueco + (lu - 2 * hueco) * i / (nu - 1)) / lu
        fv = (hueco + (lv - 2 * hueco) * j / (nv - 1)) / lv
        if self.ocupado(a[0] + ux * fu + vx * fv, a[1] + uz * fu + vz * fv):
            return False
        pedazos = self.pedazos
        floor = math.floor
        for i in range(nu):
            fu = (hueco + (lu - 2 * hueco) * i / (nu - 1)) / lu
            for j in range(nv):
                fv = (hueco + (lv - 2 * hueco) * j / (nv - 1)) / lv
                cx = floor((a[0] + ux * fu + vx * fv) / CELDA)
                cz = floor((a[1] + uz * fu + vz * fv) / CELDA)
                bx, bz = cx // BLOQUE, cz // BLOQUE
                pedazo = pedazos.get((bx, bz))
                if pedazo is None:
                    pedazo = self._pedazo(bx, bz, False)
                if pedazo is not None and pedazo[(cz - bz * BLOQUE) * BLOQUE + cx - bx * BLOQUE] == 1:
                    return False
        return True


def dentro(x, z, pts):
    ok = False
    n = len(pts)
    j = n - 1
    for i in range(n):
        xi, zi = pts[i]; xj, zj = pts[j]
        if (zi > z) != (zj > z) and x < (xj - xi) * (z - zi) / (zj - zi + 1e-12) + xi:
            ok = not ok
        j = i
    return ok


def _punto_en(poli, acum, s):
    """Punto y dirección a la distancia s sobre la polilínea."""
    for k in range(1, len(acum)):
        if acum[k] >= s:
            t = (s - acum[k - 1]) / max(acum[k] - acum[k - 1], 1e-9)
            (x0, z0), (x1, z1) = poli[k - 1], poli[k]
            return (x0 + (x1 - x0) * t, z0 + (z1 - z0) * t)
    return poli[-1]


def _tramo_en_zona(poli, acum, zona, margen):
    """Rango [s0, s1] de la polilínea cuyos segmentos tocan la zona (agrandada
    por `margen`), o None si no la toca."""
    x0, z0, x1, z1 = zona[0] - margen, zona[1] - margen, zona[2] + margen, zona[3] + margen
    s0 = s1 = None
    for k, ((ax, az), (bx, bz)) in enumerate(zip(poli, poli[1:])):
        if max(ax, bx) >= x0 and min(ax, bx) <= x1 and max(az, bz) >= z0 and min(az, bz) <= z1:
            if s0 is None:
                s0 = acum[k]
            s1 = acum[k + 1]
    return None if s0 is None else (s0, s1)


def rellenar(vias, areas, edificios, radio, cfg, zona=None, fijos=(), es_mio=None, en_region=None):
    """vias: [{t,w,p}], areas: [{t,p}], edificios: [{id,p,h}]. Devuelve edificios nuevos.

    Por sectores (importar_osm.py): `zona` = (x0, z0, x1, z1) del sector; solo se
    devuelven lotes cuyo centro cae en la zona (medio abierta, como los cuadros).
    `fijos` = lotes ya generados por sectores vecinos (estorban, no se devuelven).
    `es_mio(p)` decide si un lote es del sector (por omisión, su centro en la zona).
    `en_region(x, z)`, si se da, sustituye a la prueba del radio (p. ej. el
    polígono de la ZMG).

    Solo hay lotes donde la red de calles es densa (urbana): la suma de calles a
    menos de ~1.5 celdas debe pasar `densidad_calles_min_m`. Una carretera que
    cruza el campo o el cerro no se llena de casas.
    Cada calle se recorre solo en el tramo que toca la zona."""
    r = cfg["relleno"]
    banq = r["banqueta_m"]
    occ = Ocupacion()
    for v in vias:
        for (x0, z0), (x1, z1) in zip(v["p"], v["p"][1:]):
            occ.registrar_capsula(x0, z0, x1, z1, v["w"] / 2 + banq)
    for a in areas:
        occ.registrar_poligono(a["p"])
    for e in edificios:
        occ.registrar_poligono(e["p"], margen=0.5)
    for p in fijos:
        occ.registrar_poligono(p)

    # Densidad de calles por celda (m de calle). Cada tramo suma su largo a las
    # celdas que toca su punto medio (los tramos largos se parten).
    celda = r.get("densidad_celda_m", 100.0)
    dmin = r.get("densidad_calles_min_m", 0)
    densidad = {}
    if dmin > 0:
        no_cuentan = set(r.get("calles_sin_densidad", []))
        for v in vias:
            if v["t"] in no_cuentan:
                continue
            for (x0, z0), (x1, z1) in zip(v["p"], v["p"][1:]):
                l = math.hypot(x1 - x0, z1 - z0)
                n = max(1, int(l / (celda / 2)))
                for k in range(n):
                    t = (k + 0.5) / n
                    c = (math.floor((x0 + (x1 - x0) * t) / celda), math.floor((z0 + (z1 - z0) * t) / celda))
                    densidad[c] = densidad.get(c, 0.0) + l / n

    def urbano(x, z):
        if dmin <= 0:
            return True
        cx, cz = math.floor(x / celda), math.floor(z / celda)
        return sum(densidad.get((cx + dx, cz + dz), 0.0) for dx in (-1, 0, 1) for dz in (-1, 0, 1)) >= dmin

    if en_region is None:
        en_region = lambda x, z: math.hypot(x, z) <= radio

    def en_zona(p):
        if es_mio is not None:
            return es_mio(p)
        cx = sum(q[0] for q in p) / len(p)
        cz = sum(q[1] for q in p) / len(p)
        return zona[0] <= cx < zona[2] and zona[1] <= cz < zona[3]

    pisos, pesos = zip(*[(int(k), w) for k, w in r["pisos_pesos"].items()])
    nuevos = []
    for v in vias:
        if v["t"] in r["calles_sin_lotes"] or len(v["p"]) < 2:
            continue
        poli = v["p"]
        acum = [0.0]
        for (x0, z0), (x1, z1) in zip(poli, poli[1:]):
            acum.append(acum[-1] + math.hypot(x1 - x0, z1 - z0))
        largo = acum[-1]
        frente = v["w"] / 2 + banq
        s_ini, s_fin = 0.0, largo
        if zona is not None:
            rango = _tramo_en_zona(poli, acum, zona, frente + max(r["fondos_m"]) + r["ancho_max_m"] + 5)
            if rango is None:
                continue
            s_ini, s_fin = rango
        for lado in (1, -1):
            # Sin sectores (o si la calle empieza en el sector) es la semilla de siempre.
            rnd = random.Random(f"{v['id']}:{lado}" if s_ini == 0 else f"{v['id']}:{lado}:{s_ini:.1f}")
            s = s_ini
            while s < min(largo, s_fin) - r["ancho_min_m"]:
                w = rnd.uniform(r["ancho_min_m"], r["ancho_max_m"])
                puesto = False
                for ancho in (w, r["ancho_min_m"]):
                    if s + ancho > largo:
                        continue
                    a0 = _punto_en(poli, acum, s)
                    b0 = _punto_en(poli, acum, s + ancho)
                    dx, dz = b0[0] - a0[0], b0[1] - a0[1]
                    l = math.hypot(dx, dz)
                    if l < ancho * 0.8:  # curva cerrada: no cabe un lote derecho
                        continue
                    nx, nz = -dz / l * lado, dx / l * lado
                    A = (a0[0] + nx * frente, a0[1] + nz * frente)
                    B = (b0[0] + nx * frente, b0[1] + nz * frente)
                    if not en_region(*A) or not en_region(*B) or not urbano(*A):
                        continue
                    for fondo in r["fondos_m"]:
                        C = (B[0] + nx * fondo, B[1] + nz * fondo)
                        D = (A[0] + nx * fondo, A[1] + nz * fondo)
                        if zona is not None and not en_zona((A, B, C, D)):
                            continue  # su centro cae en otro sector: lo pone el vecino
                        if occ.libre_rect((A, B, C, D)):
                            p = [A, B, C, D]
                            nuevos.append({"id": f"g{v['id']}_{lado}_{int(s)}",
                                           "p": [[round(x, 2), round(z, 2)] for x, z in p],
                                           "h": round(rnd.choices(pisos, pesos)[0] * cfg["edificios"]["altura_por_piso"], 1),
                                           "gen": True})
                            occ.marcar_poligono(p)
                            puesto = True
                            break
                    if puesto:
                        s += ancho
                        break
                if not puesto:
                    s += r["paso_si_no_cabe_m"]
    return nuevos
