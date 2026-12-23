#!/usr/bin/env python3
"""Genera las rutas de las carreras clandestinas (recursos/carreras/ruta_*.tres)
siguiendo calles reales de mapa/intermedio/c_I_J.json.

Cada carrera se define abajo (RUTAS) con puntos de paso aproximados en
coordenadas reales (x = este, z = sur, origen = Catedral). Entre cada par de
puntos se busca el camino más corto por la red de calles, prefiriendo avenidas
(costo por tipo). Del trazo resultante salen los puntos de control, repartidos
por distancia.

Uso (desde la raíz del proyecto, con el mapa generado):
    python3 scripts/carreras/generar_rutas.py [--png=/ruta/mapa.png]
"""
import glob
import heapq
import json
import math
import os
import sys

RAIZ = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
INTERMEDIO = os.path.join(RAIZ, "mapa", "intermedio")
SALIDA = os.path.join(RAIZ, "recursos", "carreras")

# Tipos por los que se puede correr y cuánto "cuesta" cada metro (las avenidas
# salen más baratas: la ruta se pega a ellas).
COSTO = {
    "trunk": 1.0, "primary": 1.0, "secondary": 1.05, "tertiary": 1.6,
    "trunk_link": 1.3, "primary_link": 1.3, "secondary_link": 1.4, "tertiary_link": 1.8,
    "residential": 4.0, "unclassified": 4.0, "living_street": 8.0,
}
ANCHO_MIN = 6.0
RADIO = 8000.0          # solo cuadros dentro de esto (m) desde la Catedral (= límite de la versión pública)
RADIO_TRAZO = 7800.0    # ningún punto del trazo más lejos que esto (aviso del límite público a 150 m del borde)
SEPARACION_CP = 320.0   # m entre puntos de control (aprox.)
CP_MIN, CP_MAX = 6, 12
CASTIGO_BUS = 8.0       # × costo de un tramo con busway encimado (banquetas/postes a media calle)
SIMPLIFICAR = 1.5       # m de tolerancia al quitar vértices casi alineados

HUENTITAN = [(3597, -6643), (2900, -5950), (2390, -5100)]

# Carreras: nombre inventado, puntos de paso reales (x, z), vuelta (regresa al
# inicio), premios.
RUTAS = [
    {
        "archivo": "ruta_arrancon.tres",
        "nombre": "Arrancón de la Avenida",
        "paso": [(420, 215), (-1000, 245), (-2450, 245)],
        "premio_dinero": 800, "premio_seguidores": 15,
    },
    {
        "archivo": "ruta_circuito.tres",
        "nombre": "Circuito del Centro",
        "paso": [(-830, 300), (-850, 1100), (-1310, 1100), (-1300, 240), (-900, 232)],
        "premio_dinero": 1200, "premio_seguidores": 25,
    },
    {
        "archivo": "ruta_oriente.tres",
        "nombre": "Bajada del Oriente",
        "paso": [(2480, -2120), (2060, -160), (1000, -95)],
        "premio_dinero": 1000, "premio_seguidores": 20,
    },
    {
        # misión «Carrera en la Barranca de Huentitán»: baja del Mirador por la
        # Calzada Independencia Norte (el Mirador mismo queda a 8.08 km, fuera
        # del mapa público: la salida es ~300 m al sur, a 7.5 km)
        "archivo": "ruta_huentitan.tres",
        "nombre": "Bajada de Huentitán",
        "paso": HUENTITAN,
        "costo_max_paso": 1.6,    # la Calzada Independencia Norte es «tertiary» junto al Mirador
        "premio_dinero": 1100, "premio_seguidores": 22,
    },
    {
        # misión «Persecución en López Mateos»: de la Minerva al sur por las
        # LATERALES (los carriles centrales se meten a los deprimidos de la
        # Minerva, Niños Héroes, Las Águilas y Mariano Otero)
        "archivo": "ruta_lopez_mateos.tres",
        "nombre": "Persecución en López Mateos",
        # sale después del cruce con Inglaterra: con los pasos a desnivel la
        # lateral sube a la rampa del puente de Inglaterra (joroba de 5.6 m)
        "paso": [(-4545, 762), (-5000, 1500), (-5560, 2750)],
        "excluir": ["Avenida Adolfo López Mateos Sur|primary"],   # «nombre» o «nombre|tipo»
        "costo_max_paso": 1.1,
        "premio_dinero": 900, "premio_seguidores": 18,
    },
]


def clave(x, z):
    return (round(x * 10), round(z * 10))


def _dist_seg(p, a, b):
    ab = (b[0] - a[0], b[1] - a[1])
    l2 = ab[0] ** 2 + ab[1] ** 2
    t = 0.0 if l2 < 1e-9 else max(0.0, min(1.0, ((p[0] - a[0]) * ab[0] + (p[1] - a[1]) * ab[1]) / l2))
    return math.hypot(p[0] - a[0] - ab[0] * t, p[1] - a[1] - ab[1] * t)


def _encima_de_carril_bus(buses, x0, z0, x1, z1, w):
    """¿Hay un carril de autobús (busway) encimado a lo largo de este tramo? El
    mapa le pone banquetas y postes al busway, que quedan a media avenida."""
    for t in (0.25, 0.5, 0.75):
        p = (x0 + (x1 - x0) * t, z0 + (z1 - z0) * t)
        celda = (int(p[0] // 50), int(p[1] // 50))
        cerca = False
        for dx in (-1, 0, 1):
            for dz in (-1, 0, 1):
                for (a, b, wb) in buses.get((celda[0] + dx, celda[1] + dz), []):
                    if _dist_seg(p, a, b) < (w + wb) * 0.5 + 2.0:
                        cerca = True
        if not cerca:
            return False
    return True


def cargar_red():
    nodos = {}   # clave -> (x, z)
    ady = {}     # clave -> list[(clave, costo, largo, ancho, tipo)]
    todas = []
    buses = {}   # celda de 50 m -> [(a, b, ancho)]
    for ruta in glob.glob(os.path.join(INTERMEDIO, "c_*.json")):
        i, j = (int(v) for v in os.path.basename(ruta)[2:-5].split("_"))
        if max(abs(i), abs(j)) * 250 > RADIO:
            continue
        with open(ruta) as f:
            datos = json.load(f)
        for c in datos.get("calles", []):
            todas.append(c)
            if c.get("t") == "busway":
                x0, z0, x1, z1 = c["s"]
                n = max(1, int(math.hypot(x1 - x0, z1 - z0) // 25))
                for k in range(n + 1):
                    px, pz = x0 + (x1 - x0) * k / n, z0 + (z1 - z0) * k / n
                    buses.setdefault((int(px // 50), int(pz // 50)), []).append(((x0, z0), (x1, z1), float(c.get("w", 6))))
    encimadas = 0
    for c in todas:
        t = c.get("t", "")
        w = float(c.get("w", 0))
        if t not in COSTO or w < ANCHO_MIN:
            continue
        x0, z0, x1, z1 = c["s"]
        largo = math.hypot(x1 - x0, z1 - z0)
        if largo < 0.3:
            continue
        a, b = clave(x0, z0), clave(x1, z1)
        if a == b:
            continue
        nodos[a] = (x0, z0)
        nodos[b] = (x1, z1)
        costo = largo * COSTO[t]
        if _encima_de_carril_bus(buses, x0, z0, x1, z1, w):
            costo *= CASTIGO_BUS
            encimadas += 1
        n = c.get("n", "")
        ady.setdefault(a, []).append((b, costo, w, t, n))
        ady.setdefault(b, []).append((a, costo, w, t, n))
    print("tramos con carril de autobús encimado (castigados): %d" % encimadas)
    return nodos, ady


def mas_cercano(nodos, ady, p, costo_max=1.1, excluir=()):
    mejor, dmin = None, 1e18
    for k, (x, z) in nodos.items():
        # que sea de una avenida si se puede (evita caer en una cerrada)
        if not any(COSTO[e[3]] <= costo_max and e[4] not in excluir and ("%s|%s" % (e[4], e[3])) not in excluir for e in ady[k]):
            continue
        d = (x - p[0]) ** 2 + (z - p[1]) ** 2
        if d < dmin:
            mejor, dmin = k, d
    return mejor, math.sqrt(dmin)


def dijkstra(ady, ini, fin, prohibidas, excluir=()):
    dist = {ini: 0.0}
    prev = {}
    cola = [(0.0, ini)]
    while cola:
        d, k = heapq.heappop(cola)
        if k == fin:
            break
        if d > dist.get(k, 1e18):
            continue
        for (v, c, w, t, n) in ady.get(k, []):
            if (k, v) in prohibidas or n in excluir or ("%s|%s" % (n, t)) in excluir:
                continue
            nd = d + c
            if nd < dist.get(v, 1e18):
                dist[v] = nd
                prev[v] = (k, w)
                heapq.heappush(cola, (nd, v))
    if fin not in dist:
        return None
    camino = [(fin, 0.0)]
    while camino[-1][0] != ini:
        k, w = prev[camino[-1][0]]
        camino[-1] = (camino[-1][0], w)
        camino.append((k, w))
    camino.reverse()
    return camino   # [(clave, ancho de la arista que llega/sale)]


def simplificar(pts, anchos):
    """Quita vértices casi alineados (la red trae muchos tramos cortos)."""
    sal, sal_w = [pts[0]], [anchos[0]]
    for i in range(1, len(pts) - 1):
        a, b, c = sal[-1], pts[i], pts[i + 1]
        ab = (c[0] - a[0], c[1] - a[1])
        l = math.hypot(*ab)
        if l > 1e-6:
            d = abs((b[0] - a[0]) * ab[1] - (b[1] - a[1]) * ab[0]) / l
            if d < SIMPLIFICAR and math.hypot(b[0] - a[0], b[1] - a[1]) < 150:
                continue
        sal.append(b)
        sal_w.append(anchos[i])
    sal.append(pts[-1])
    sal_w.append(anchos[-1])
    return sal, sal_w


def largo_acumulado(pts):
    s = [0.0]
    for i in range(1, len(pts)):
        s.append(s[-1] + math.hypot(pts[i][0] - pts[i - 1][0], pts[i][1] - pts[i - 1][1]))
    return s


def punto_en(pts, acum, s):
    for i in range(1, len(pts)):
        if acum[i] >= s:
            t = (s - acum[i - 1]) / max(acum[i] - acum[i - 1], 1e-6)
            return (pts[i - 1][0] + (pts[i][0] - pts[i - 1][0]) * t,
                    pts[i - 1][1] + (pts[i][1] - pts[i - 1][1]) * t), i - 1
    return pts[-1], len(pts) - 2


def armar(definicion, nodos, ady):
    claves = []
    for p in definicion["paso"]:
        k, d = mas_cercano(nodos, ady, p, definicion.get("costo_max_paso", 1.1), set(definicion.get("excluir", ())))
        if d > 80:
            print("  ¡ojo! punto de paso %s a %.0f m de la avenida más cercana" % (p, d))
        claves.append(k)
    camino = []
    usadas = set()
    for a, b in zip(claves, claves[1:]):
        tramo = dijkstra(ady, a, b, usadas, set(definicion.get("excluir", ())))
        if tramo is None:
            raise SystemExit("sin camino entre %s y %s" % (nodos[a], nodos[b]))
        for (u, _), (v, _) in zip(tramo, tramo[1:]):
            usadas.add((v, u))   # no regresar por la misma calle en sentido contrario
        if camino:
            tramo = tramo[1:]
        camino.extend(tramo)
    pts = [nodos[k] for k, _ in camino]
    anchos = [w for _, w in camino]
    anchos[-1] = anchos[-2] if len(anchos) > 1 else anchos[-1]
    pts, anchos = simplificar(pts, anchos)
    acum = largo_acumulado(pts)
    total = acum[-1]
    n = max(CP_MIN, min(CP_MAX, round(total / SEPARACION_CP)))
    cps = []
    for i in range(1, n + 1):
        p, seg = punto_en(pts, acum, total * i / n)
        cps.append((p, total * i / n))
    return pts, anchos, cps, total


def f(v):
    return ("%.2f" % v).rstrip("0").rstrip(".")


def escribir(definicion, pts, anchos, cps):
    os.makedirs(SALIDA, exist_ok=True)
    lineas = [
        '[gd_resource type="Resource" script_class="RutaCarrera" format=3]',
        "",
        '[ext_resource type="Script" path="res://scripts/carreras/ruta_carrera.gd" id="1"]',
        "",
        "[resource]",
        'script = ExtResource("1")',
        'nombre = "%s"' % definicion["nombre"],
        "trazo = PackedVector2Array(%s)" % ", ".join("%s, %s" % (f(x), f(z)) for x, z in pts),
        "anchos = PackedFloat32Array(%s)" % ", ".join(f(w) for w in anchos),
        "controles = PackedFloat32Array(%s)" % ", ".join(f(s) for _, s in cps),
        "premio_dinero = %d" % definicion["premio_dinero"],
        "premio_seguidores = %d" % definicion["premio_seguidores"],
        "",
    ]
    with open(os.path.join(SALIDA, definicion["archivo"]), "w") as fh:
        fh.write("\n".join(lineas))


def dibujar(ruta_png, resultados):
    from PIL import Image, ImageDraw
    todos = [p for (_, pts, _, _) in resultados for p in pts] + [(0.0, 0.0)]
    cx = (min(p[0] for p in todos) + max(p[0] for p in todos)) * 0.5
    cz = (min(p[1] for p in todos) + max(p[1] for p in todos)) * 0.5
    r = max(max(abs(p[0] - cx), abs(p[1] - cz)) for p in todos) + 300.0
    tam = 1200
    k = tam / (2 * r)
    im = Image.new("RGB", (tam, tam), (255, 255, 255))
    d = ImageDraw.Draw(im)

    def a_png(x, z):
        return ((x - cx + r) * k, (z - cz + r) * k)

    for ruta in glob.glob(os.path.join(INTERMEDIO, "c_*.json")):
        i, j = (int(v) for v in os.path.basename(ruta)[2:-5].split("_"))
        if abs(i * 250 + 125 - cx) > r + 250 or abs(j * 250 + 125 - cz) > r + 250:
            continue
        with open(ruta) as fh:
            for c in json.load(fh)["calles"]:
                if c["t"] not in COSTO:
                    continue
                x0, z0, x1, z1 = c["s"]
                col = (235, 150, 80) if COSTO[c["t"]] <= 1.1 else (215, 215, 215)
                d.line([a_png(x0, z0), a_png(x1, z1)], fill=col, width=1)
    colores = [(200, 0, 0), (0, 120, 0), (0, 0, 220)]
    for n, (definicion, pts, _, cps) in enumerate(resultados):
        c = colores[n % 3]
        d.line([a_png(x, z) for x, z in pts], fill=c, width=3)
        for (x, z), _ in cps:
            px, pz = a_png(x, z)
            d.ellipse([px - 5, pz - 5, px + 5, pz + 5], outline=c, width=2)
        px, pz = a_png(*pts[0])
        d.rectangle([px - 7, pz - 7, px + 7, pz + 7], fill=c)
        d.text((px + 10, pz - 6), definicion["nombre"], fill=c)
    px, pz = a_png(0.0, 0.0)
    d.ellipse([px - 4, pz - 4, px + 4, pz + 4], fill=(0, 0, 0))
    im.save(ruta_png)


def main():
    png = None
    solo = None
    for a in sys.argv[1:]:
        if a.startswith("--png="):
            png = a[6:]
        elif a.startswith("--solo="):
            solo = a[7:]     # solo esta ruta (nombre del archivo): no reescribe las demás
    nodos, ady = cargar_red()
    print("red: %d nodos" % len(nodos))
    resultados = []
    for definicion in RUTAS:
        if solo and definicion["archivo"] != solo:
            continue
        pts, anchos, cps, total = armar(definicion, nodos, ady)
        lejos = max(math.hypot(x, z) for x, z in pts)
        if lejos > RADIO_TRAZO:
            raise SystemExit("%s: el trazo llega a %.0f m de la Catedral (máx. %.0f)" % (definicion["nombre"], lejos, RADIO_TRAZO))
        print("%s: %.0f m, %d vértices, %d puntos de control, inicio (%.0f, %.0f)" % (
            definicion["nombre"], total, len(pts), len(cps), pts[0][0], pts[0][1]))
        escribir(definicion, pts, anchos, cps)
        resultados.append((definicion, pts, anchos, cps))
    if png:
        dibujar(png, resultados)


if __name__ == "__main__":
    main()
