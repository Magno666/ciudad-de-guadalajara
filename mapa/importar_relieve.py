#!/usr/bin/env python3
"""Capa de RELIEVE de la ZMG: alturas reales del terreno por cuadro de 250 m.

Uso:  python3 mapa/importar_relieve.py                 (toda la ZMG: polígono + 1 km)
      python3 mapa/importar_relieve.py --radio-km 12   (solo un círculo alrededor de la Catedral)
      python3 mapa/importar_relieve.py --centro-m 3800,-5900 --radio-km 3  (zona de prueba)
      python3 mapa/importar_relieve.py --salida /otra/carpeta

1. Baja el DEM Copernicus GLO-30 (tiles COG de 1°, bucket público de AWS, sin
   credenciales) a mapa/relieve/fuente/ (caché; no se vuelve a bajar).
2. Lo lee con un lector mínimo de GeoTIFF (deflate + predictor flotante), sin
   librerías fuera de la estándar de Python.
3. Lo suaviza un poco (el GLO-30 es un modelo de SUPERFICIE: trae ruido de
   edificios y árboles) y lo remuestrea a la proyección del juego (la de
   mapa/importar_osm.py: equirectangular, origen Catedral, +X este, +Z sur).
4. Escribe un archivo por cuadro de 250 m: mapa/relieve/c_I_J.r16 =
   base int32 (cm) + 33×33 alturas int16 (cm sobre la base), little-endian,
   relativas a la altura de la Catedral, + mapa/relieve/indice.json.
   Formato completo: docs/relieve.md.

Datos: Copernicus DEM GLO-30, produced using Copernicus WorldDEM-30
© DLR e.V. 2010-2014 and © Airbus Defence and Space GmbH 2014-2018 provided
under COPERNICUS by the European Union and ESA; all rights reserved.
"""
import argparse, array, itertools, json, math, os, struct, sys, time, urllib.request, zlib

RAIZ = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, RAIZ)  # (se corre con python3 -I: el directorio del script no entra solo)
from importar_osm import a_latlon, a_metros, CUADRO, LAT0, LON0  # misma proyección que el mapa

URL = "https://copernicus-dem-30m.s3.amazonaws.com/{n}/{n}.tif"
AGENTE = "karavun-mapa/0.1"
N = 33              # alturas por lado de cada cuadro (32 celdas de 7.8125 m)
UNIDAD = 0.01       # metros por unidad (base int32 y alturas int16)
FORMATO = "karavun-relieve-1"
FUENTE = ("Copernicus DEM GLO-30 (produced using Copernicus WorldDEM-30 © DLR e.V. 2010-2014 "
          "and © Airbus Defence and Space GmbH 2014-2018 provided under COPERNICUS by the "
          "European Union and ESA; all rights reserved)")


# ---------------------------------------------------------------- descarga

def nombre_tile(lat, lon):
    """Tile de 1° de Copernicus que contiene (lat, lon) (esquina SO)."""
    la, lo = math.floor(lat), math.floor(lon)
    ns = f"N{la:02d}" if la >= 0 else f"S{-la:02d}"
    eo = f"E{lo:03d}" if lo >= 0 else f"W{-lo:03d}"
    return f"Copernicus_DSM_COG_10_{ns}_00_{eo}_00_DEM"


def bajar(nombre, carpeta):
    ruta = os.path.join(carpeta, nombre + ".tif")
    if os.path.exists(ruta):
        return ruta
    os.makedirs(carpeta, exist_ok=True)
    url = URL.format(n=nombre)
    for intento in range(5):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": AGENTE})
            with urllib.request.urlopen(req, timeout=300) as r, open(ruta + ".tmp", "wb") as f:
                while True:
                    b = r.read(1 << 20)
                    if not b:
                        break
                    f.write(b)
            os.replace(ruta + ".tmp", ruta)
            print(f"  bajado {nombre} ({os.path.getsize(ruta) / 1e6:.1f} MB)", flush=True)
            return ruta
        except Exception as e:
            if getattr(e, "code", 0) == 404:
                return None  # tile de puro mar: Copernicus no lo publica
            print(f"  {nombre}: {e}; reintento en {10 * (intento + 1)} s", file=sys.stderr)
            time.sleep(10 * (intento + 1))
    sys.exit(f"No se pudo bajar {url}")


# ------------------------------------------------- lector mínimo de GeoTIFF

TAM_TIPO = {1: 1, 2: 1, 3: 2, 4: 4, 5: 8, 11: 4, 12: 8, 16: 8}
FMT_TIPO = {1: "B", 2: "c", 3: "H", 4: "I", 5: "II", 11: "f", 12: "d", 16: "Q"}


class GeoTiff:
    """Solo lo que trae un COG de Copernicus: TIFF clásico little-endian, un
    canal float32 en mosaicos, deflate (8) con predictor 1 o 3 (flotante)."""

    def __init__(self, ruta):
        self.f = open(ruta, "rb")
        cab = self.f.read(8)
        if cab[:4] != b"II*\x00":
            raise ValueError(f"{ruta}: no es un TIFF clásico little-endian")
        off = struct.unpack("<I", cab[4:8])[0]
        self.f.seek(off)
        n = struct.unpack("<H", self.f.read(2))[0]
        ent = self.f.read(12 * n)
        t = {}
        for k in range(n):
            tag, typ, cnt, val = struct.unpack("<HHI4s", ent[12 * k:12 * k + 12])
            tam = TAM_TIPO.get(typ, 1) * cnt
            if tam <= 4:
                raw = val[:tam]
            else:
                pos = self.f.tell()
                self.f.seek(struct.unpack("<I", val)[0])
                raw = self.f.read(tam)
                self.f.seek(pos)
            fmt = FMT_TIPO.get(typ)
            if typ == 2:
                t[tag] = raw.rstrip(b"\x00").decode("latin-1")
            elif typ == 5:
                v = struct.unpack("<%dI" % (2 * cnt), raw)
                t[tag] = [v[2 * m] / v[2 * m + 1] for m in range(cnt)]
            elif fmt:
                t[tag] = list(struct.unpack("<%d%s" % (cnt, fmt), raw))
        self.ancho, self.alto = t[256][0], t[257][0]
        if t.get(258, [32])[0] != 32 or t.get(339, [3])[0] != 3:
            raise ValueError("se esperaba float32")
        self.compresion = t.get(259, [1])[0]
        self.predictor = t.get(317, [1])[0]
        if self.compresion not in (1, 8, 32946) or self.predictor not in (1, 3):
            raise ValueError(f"compresión {self.compresion} / predictor {self.predictor} no soportados")
        self.tw, self.th = t[322][0], t[323][0]
        self.offsets, self.cuentas = t[324], t[325]
        self.nodata = float(t[42113]) if 42113 in t else None
        escala, punto = t[33550], t[33922]
        # GeoKey 1025 (RasterType): 1 = PixelIsArea (el amarre es la esquina del píxel)
        geokeys = t.get(34735, [])
        es_punto = False
        for m in range(4, len(geokeys), 4):
            if geokeys[m] == 1025 and geokeys[m + 3] == 2:
                es_punto = True
        # lon/lat del CENTRO del píxel (0, 0) y paso por píxel
        self.dlon, self.dlat = escala[0], -escala[1]
        media = 0.0 if es_punto else 0.5
        self.lon0 = punto[3] + (media - punto[0]) * self.dlon
        self.lat0 = punto[4] + (media - punto[1]) * self.dlat
        self.mosaicos_x = (self.ancho + self.tw - 1) // self.tw

    def mosaico(self, mx, my):
        """Filas (array 'f') del mosaico (mx, my), ya decodificadas."""
        k = my * self.mosaicos_x + mx
        self.f.seek(self.offsets[k])
        datos = self.f.read(self.cuentas[k])
        if self.compresion != 1:
            datos = zlib.decompress(datos)
        tw, filas = self.tw, []
        paso = tw * 4
        for r in range(self.th):
            fila = datos[r * paso:(r + 1) * paso]
            if self.predictor == 3:
                # deshace la diferencia horizontal por bytes y junta los 4 planos (big-endian)
                fila = bytes(map((255).__and__, itertools.accumulate(fila)))
                junta = bytearray(paso)
                for b in range(4):
                    junta[b::4] = fila[b * tw:(b + 1) * tw]
                a = array.array("f", junta)
                if sys.byteorder == "little":
                    a.byteswap()  # los planos vienen de mayor a menor
            else:
                a = array.array("f", fila)
                if sys.byteorder != "little":
                    a.byteswap()
            filas.append(a)
        return filas


# ------------------------------------------------------------- mosaico DEM

class Rejilla:
    """El DEM de una caja lat/lon (varios tiles de 1° pegados), en filas array('f').
    fila 0 = norte. lat(fila) = lat0 + fila * dlat; lon(col) = lon0 + col * dlon."""

    def __init__(self, lat_s, lat_n, lon_o, lon_e, carpeta):
        tiles = {}
        for la in range(math.floor(lat_s), math.floor(lat_n) + 1):
            for lo in range(math.floor(lon_o), math.floor(lon_e) + 1):
                ruta = bajar(nombre_tile(la + 0.5, lo + 0.5), carpeta)
                if ruta:
                    tiles[(la, lo)] = GeoTiff(ruta)
        ej = next(iter(tiles.values()))
        self.dlon, self.dlat = ej.dlon, ej.dlat  # 1": todos los tiles a esta latitud igual
        m = 2  # margen en píxeles para el suavizado y el remuestreo
        self.lon0 = ej.lon0 + math.floor((lon_o - ej.lon0) / self.dlon) * self.dlon - m * self.dlon
        self.lat0 = ej.lat0 + math.floor((lat_n - ej.lat0) / self.dlat) * self.dlat - m * self.dlat
        self.ancho = int(math.ceil((lon_e - self.lon0) / self.dlon)) + m + 1
        self.alto = int(math.ceil((lat_s - self.lat0) / self.dlat)) + m + 1
        print(f"  DEM de la zona: {self.ancho}×{self.alto} píxeles", flush=True)
        self.filas = [array.array("f", bytes(4 * self.ancho)) for _ in range(self.alto)]
        for (la, lo), g in tiles.items():
            # píxeles del tile que caen en la rejilla
            c0 = round((g.lon0 - self.lon0) / self.dlon)
            r0 = round((g.lat0 - self.lat0) / self.dlat)
            for my in range((g.alto + g.th - 1) // g.th):
                for mx in range(g.mosaicos_x):
                    gx0, gy0 = mx * g.tw, my * g.th
                    if (c0 + gx0 >= self.ancho or c0 + gx0 + g.tw <= 0 or
                            r0 + gy0 >= self.alto or r0 + gy0 + g.th <= 0):
                        continue
                    filas = g.mosaico(mx, my)
                    for r, fila in enumerate(filas):
                        rr = r0 + gy0 + r
                        if not (0 <= rr < self.alto) or gy0 + r >= g.alto:
                            continue
                        a = max(0, -(c0 + gx0))
                        b = min(g.tw, self.ancho - (c0 + gx0), g.ancho - gx0)
                        if b > a:
                            self.filas[rr][c0 + gx0 + a:c0 + gx0 + b] = fila[a:b]
        self.nodata = ej.nodata

    def suavizar(self, pasadas):
        """Filtro binomial [1 4 6 4 1]/16 separable (σ ≈ 1 píxel ≈ 30 m), `pasadas` veces."""
        for _ in range(pasadas):
            nuevas = []
            for f in self.filas:
                l = f.tolist()
                ext = [l[0], l[0]] + l + [l[-1], l[-1]]
                nuevas.append(array.array("f", [(a + 4 * b + 6 * c + 4 * d + e) * 0.0625 for a, b, c, d, e in
                                                zip(ext, ext[1:], ext[2:], ext[3:], ext[4:])]))
            self.filas = nuevas
            ext = [self.filas[0], self.filas[0]] + self.filas + [self.filas[-1], self.filas[-1]]
            nuevas = []
            for k in range(self.alto):
                a, b, c, d, e = ext[k:k + 5]
                nuevas.append(array.array("f", [(p + 4 * q + 6 * r + 4 * s + t) * 0.0625 for p, q, r, s, t in
                                                zip(a, b, c, d, e)]))
            self.filas = nuevas

    def altura(self, lat, lon):
        """Bilineal en (lat, lon). Solo para puntos sueltos (la Catedral)."""
        x = (lon - self.lon0) / self.dlon
        y = (lat - self.lat0) / self.dlat
        c, r = int(x), int(y)
        fx, fy = x - c, y - r
        f0, f1 = self.filas[r], self.filas[r + 1]
        return ((f0[c] * (1 - fx) + f0[c + 1] * fx) * (1 - fy) +
                (f1[c] * (1 - fx) + f1[c + 1] * fx) * fy)


# --------------------------------------------------------------- cuadros

# Caja de la ZMG por si todavía no existe mapa/zmg_limite.json (lat/lon).
CAJA_ZMG = (20.32, 21.00, -103.70, -102.86)


def cuadros_zmg(margen_m, ruta_limite):
    """Cuadros que tocan el polígono de la ZMG (mapa/zmg_limite.json) + margen.
    Sin ese archivo, todos los de la caja CAJA_ZMG."""
    if not os.path.exists(ruta_limite):
        print(f"  (no hay {ruta_limite}: se usa la caja {CAJA_ZMG})", flush=True)
        xa, za = a_metros(CAJA_ZMG[1], CAJA_ZMG[2])
        xb, zb = a_metros(CAJA_ZMG[0], CAJA_ZMG[3])
        return {(i, j) for i in range(math.floor(xa / CUADRO), math.floor(xb / CUADRO) + 1)
                for j in range(math.floor(za / CUADRO), math.floor(zb / CUADRO) + 1)}
    lim = json.load(open(ruta_limite))
    anillos = [a for m in lim["municipios"] for a in m["anillos"]]
    xs = [p[0] for a in anillos for p in a]
    zs = [p[1] for a in anillos for p in a]
    # rasteriza el polígono a la rejilla de cuadros (paridad par-impar por fila) y luego dilata
    i0, i1 = math.floor((min(xs) - margen_m) / CUADRO), math.floor((max(xs) + margen_m) / CUADRO)
    j0, j1 = math.floor((min(zs) - margen_m) / CUADRO), math.floor((max(zs) + margen_m) / CUADRO)
    dentro = set()
    for j in range(j0, j1 + 1):
        z = (j + 0.5) * CUADRO
        cortes = []
        for a in anillos:
            for k in range(len(a)):
                (xa, za), (xb, zb) = a[k], a[(k + 1) % len(a)]
                if (za <= z) != (zb <= z):
                    cortes.append(xa + (z - za) / (zb - za) * (xb - xa))
        cortes.sort()
        for k in range(0, len(cortes) - 1, 2):
            for i in range(math.floor(cortes[k] / CUADRO), math.floor(cortes[k + 1] / CUADRO) + 1):
                dentro.add((i, j))
    r = math.ceil(margen_m / CUADRO)
    todos = set()
    for (i, j) in dentro:
        for di in range(-r, r + 1):
            for dj in range(-r, r + 1):
                todos.add((i + di, j + dj))
    return todos


def cuadros_circulo(cx, cz, radio_m):
    r = math.ceil(radio_m / CUADRO) + 1
    ci, cj = math.floor(cx / CUADRO), math.floor(cz / CUADRO)
    res = set()
    for i in range(ci - r, ci + r + 1):
        for j in range(cj - r, cj + r + 1):
            dx = max(i * CUADRO - cx, 0, cx - (i + 1) * CUADRO)
            dz = max(j * CUADRO - cz, 0, cz - (j + 1) * CUADRO)
            if math.hypot(dx, dz) <= radio_m:
                res.add((i, j))
    return res


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--radio-km", type=float, help="solo un círculo (por defecto: toda la ZMG)")
    ap.add_argument("--centro-m", default="0,0", help="centro del círculo en metros del mapa: x,z")
    ap.add_argument("--margen-km", type=float, default=1.0, help="margen alrededor del polígono de la ZMG")
    ap.add_argument("--limite", default=os.path.join(RAIZ, "zmg_limite.json"),
                    help="polígono de la ZMG (salida de otro script; ver docs/relieve.md)")
    ap.add_argument("--suavizado", type=int, default=4, help="pasadas del filtro [1 4 6 4 1] (0 = crudo)")
    ap.add_argument("--salida", default=os.path.join(RAIZ, "relieve"))
    ap.add_argument("--fuente", default=os.path.join(RAIZ, "relieve_fuente"),
                    help="caché de los tiles DEM bajados")
    args = ap.parse_args()
    t0 = time.time()
    if args.radio_km:
        cx, cz = (float(v) for v in args.centro_m.split(","))
        cuadros = cuadros_circulo(cx, cz, args.radio_km * 1000.0)
    else:
        cuadros = cuadros_zmg(args.margen_km * 1000.0, args.limite)
    if not cuadros:
        sys.exit("No hay cuadros que generar")
    i0 = min(c[0] for c in cuadros); i1 = max(c[0] for c in cuadros) + 1
    j0 = min(c[1] for c in cuadros); j1 = max(c[1] for c in cuadros) + 1
    print(f"{len(cuadros)} cuadros, i {i0}..{i1 - 1}, j {j0}..{j1 - 1}", flush=True)
    lat_n, lon_o = a_latlon(i0 * CUADRO, j0 * CUADRO)
    lat_s, lon_e = a_latlon(i1 * CUADRO, j1 * CUADRO)
    # la Catedral entra siempre (es el cero de las alturas)
    lat_n, lat_s = max(lat_n, LAT0 + 0.002), min(lat_s, LAT0 - 0.002)
    lon_o, lon_e = min(lon_o, LON0 - 0.002), max(lon_e, LON0 + 0.002)
    dem = Rejilla(lat_s, lat_n, lon_o, lon_e, args.fuente)
    print(f"  leído en {time.time() - t0:.0f} s", flush=True)
    if args.suavizado:
        dem.suavizar(args.suavizado)
        print(f"  suavizado en {time.time() - t0:.0f} s", flush=True)
    h0 = dem.altura(LAT0, LON0)
    print(f"  Catedral: {h0:.1f} msnm", flush=True)

    # Rejilla del juego: paso = CUADRO/(N-1) m; columna global g -> x = g * paso.
    # Como la proyección es lineal, columna g -> píxel x = a + g*b (y lo mismo en filas).
    paso = CUADRO / (N - 1)
    g0, g1 = i0 * (N - 1), i1 * (N - 1)          # columnas globales [g0, g1]
    cols_px = [((LON0 + g * paso / (a_metros(LAT0, LON0 + 1)[0]) - dem.lon0) / dem.dlon) for g in range(g0, g1 + 1)]
    ci = [min(max(int(math.floor(x)), 0), dem.ancho - 2) for x in cols_px]
    cf = [x - c for x, c in zip(cols_px, ci)]
    m_lat = -a_metros(LAT0 + 1, LON0)[1]         # metros por grado de latitud
    cache_h = {}

    def fila_h(r):
        """Fila r del DEM interpolada a las columnas del juego (en caché)."""
        if r not in cache_h:
            f = dem.filas[r]
            cache_h[r] = [f[c] + (f[c + 1] - f[c]) * w for c, w in zip(ci, cf)]
            if len(cache_h) > 8:
                del cache_h[min(cache_h)]
        return cache_h[r]

    os.makedirs(args.salida, exist_ok=True)
    meta_cuadros = []
    hmin, hmax = 1e9, -1e9
    for j in range(j0, j1):
        en_fila = sorted(i for (i, jj) in cuadros if jj == j)
        if not en_fila:
            continue
        banda = []  # N filas del juego, cada una con todas las columnas
        for k in range(N):
            z = (j * (N - 1) + k) * paso
            y = (-(z / m_lat) + LAT0 - dem.lat0) / dem.dlat
            r = min(max(int(math.floor(y)), 0), dem.alto - 2)
            w = y - r
            a, b = fila_h(r), fila_h(r + 1)
            banda.append([(p + (q - p) * w - h0) for p, q in zip(a, b)])
        for i in en_fila:
            c = (i - i0) * (N - 1)
            crudos = []
            for k in range(N):
                for v in banda[k][c:c + N]:
                    if v != v or v < -3000 or v > 3200:  # nodata / mar: a la altura de la Catedral
                        v = 0.0
                    crudos.append(int(round(v / UNIDAD)))
            lo, hi = min(crudos) * UNIDAD, max(crudos) * UNIDAD
            base = (min(crudos) + max(crudos)) // 2
            if max(crudos) - base > 32767 or min(crudos) - base < -32768:
                print(f"  aviso: c_{i}_{j} tiene {hi - lo:.0f} m de desnivel; se recorta a ±327 m", file=sys.stderr)
            vals = array.array("h", [max(-32768, min(32767, v - base)) for v in crudos])
            if sys.byteorder != "little":
                vals.byteswap()
            with open(os.path.join(args.salida, f"c_{i}_{j}.r16"), "wb") as f:
                f.write(struct.pack("<i", base))
                f.write(vals.tobytes())
            meta_cuadros.append([i, j, round(lo, 1), round(hi, 1)])
            hmin, hmax = min(hmin, lo), max(hmax, hi)
    indice = {
        "formato": FORMATO,
        "_nota": "Ver docs/relieve.md. Archivo c_I_J.r16 = base int32 + N×N int16, little-endian (fila = z de "
                 "norte a sur, columna = x de oeste a este); altura_m = (base + valor) * unidad_m, relativa a la Catedral.",
        "tamano_cuadro_m": CUADRO,
        "muestras_por_lado": N,
        "paso_m": paso,
        "unidad_m": UNIDAD,
        "origen": {"lat": LAT0, "lon": LON0, "altura_msnm": round(h0, 2)},
        "proyeccion": {"tipo": "equirectangular", "m_por_grado_lat": m_lat,
                       "m_por_grado_lon": a_metros(LAT0, LON0 + 1)[0],
                       "x": "(lon - lon0) * m_por_grado_lon (este +)", "z": "-(lat - lat0) * m_por_grado_lat (sur +)"},
        "fuente": FUENTE,
        "suavizado_pasadas": args.suavizado,
        "altura_min_m": round(hmin, 1),
        "altura_max_m": round(hmax, 1),
        "cuadros": sorted(meta_cuadros),
    }
    with open(os.path.join(args.salida, "indice.json"), "w") as f:
        json.dump(indice, f, separators=(",", ":"))
    print(f"Relieve: {len(meta_cuadros)} cuadros en {args.salida}, {hmin:.0f}..{hmax:.0f} m "
          f"respecto a la Catedral ({h0:.0f} msnm), {time.time() - t0:.0f} s")


if __name__ == "__main__":
    main()
