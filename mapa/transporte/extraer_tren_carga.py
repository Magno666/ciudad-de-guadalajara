#!/usr/bin/env python3
"""Recorridos del TREN DE CARGA que circula en el juego, sacados de las vías de
OSM que ya están en mapa/transporte/ferrocarril.json (extraer_ferrocarril.py).

Arma un grafo con TODOS los nodos de las vías (las vías de OSM comparten nodos
en los cambios) y busca el camino más corto entre dos puntas de las troncales,
prefiriendo troncal > ladero/cambio > patio > espuela (las abandonadas no
cuentan). Guarda solo lo que cae a menos de RADIO_DATOS de la Catedral (el juego
recorta con su `radio_ferrocarril`), con los cruces a nivel que toca y las vías
de OSM que usa (ahí no se estacionan carros del patio).

Escribe mapa/transporte/tren_carga.json (versionado; lo lee
scripts/transporte/tren_carga.gd, ver docs/transporte.md § Tren de carga).
Coordenadas en metros locales (origen = Catedral; +X este, +Z sur).

Uso:  python3 -I mapa/transporte/extraer_tren_carga.py
Datos © colaboradores de OpenStreetMap (ODbL).
"""
import heapq, json, math, os
from collections import defaultdict

AQUI = os.path.dirname(os.path.abspath(__file__))
ENTRADA = os.path.join(AQUI, "ferrocarril.json")
SALIDA = os.path.join(AQUI, "tren_carga.json")
RADIO_DATOS = 20000.0
# costo por metro según el uso de la vía (lo más barato es la troncal)
PESO = {"troncal": 1.0, "ladero": 1.3, "cambio": 1.3, "patio": 2.0, "ramal": 3.0, "espuela": 6.0}
# Recorridos: puntas (aprox., m locales) de las troncales en OSM. La troncal
# del noroeste (rumbo a Nogales) baja por el patio de Guadalajara y sale al sur
# (rumbo a Manzanillo): es la que cruza la ciudad dentro de los 8 km.
RECORRIDOS = [
    {"id": "noroeste_sur", "desde": "Noroeste", "hacia": "Sur", "a": (-38652, -17554), "b": (-27134, 42877)},
]
CRUCE_MAX = 15.0   # m del cruce a nivel a la vía del recorrido


def main():
    d = json.load(open(ENTRADA, encoding="utf-8"))
    ady = defaultdict(list)
    for v in d["vias"]:
        peso = PESO.get(v["uso"])
        if peso is None:
            continue
        p = [tuple(q) for q in v["p"]]
        for a, b in zip(p, p[1:]):
            largo = math.dist(a, b)
            ady[a].append((b, largo * peso, v["osm"]))
            ady[b].append((a, largo * peso, v["osm"]))
    salida = []
    for r in RECORRIDOS:
        a = min(ady, key=lambda k: math.dist(k, r["a"]))
        b = min(ady, key=lambda k: math.dist(k, r["b"]))
        camino, vias = dijkstra(ady, a, b)
        if not camino:
            print("  %s: sin camino" % r["id"])
            continue
        dentro = [i for i, q in enumerate(camino) if math.hypot(*q) < RADIO_DATOS]
        i0, i1 = dentro[0], dentro[-1]
        pts = [[round(q[0], 1), round(q[1], 1)] for q in camino[i0:i1 + 1]]
        usadas = sorted(set(vias[i0:i1]))
        acum = [0.0]
        for p, q in zip(pts, pts[1:]):
            acum.append(acum[-1] + math.dist(p, q))
        cruces = []
        for c in d.get("cruces", []):
            if c.get("tipo") != "a_nivel":
                continue
            s, dist = proyectar(pts, acum, c["pos"])
            if dist < CRUCE_MAX and not any(abs(s - x["s"]) < 20 for x in cruces):
                cruces.append({"s": round(s, 1), "pos": c["pos"], "calle": c.get("calle", "")})
        cruces.sort(key=lambda x: x["s"])
        salida.append({"id": r["id"], "desde": r["desde"], "hacia": r["hacia"], "p": pts,
                       "largo": round(acum[-1]), "vias": usadas, "cruces": cruces})
        print("%s: %d pts, %.1f km (a < %.0f km), %d vías de OSM, %d cruces a nivel" % (
            r["id"], len(pts), acum[-1] / 1000, RADIO_DATOS / 1000, len(usadas), len(cruces)))
    json.dump({"_nota": "Generado por mapa/transporte/extraer_tren_carga.py desde ferrocarril.json "
                        "(© colaboradores de OpenStreetMap, ODbL). Recorridos del tren de carga del juego "
                        "(nombre y colores genéricos, sin marcas). Metros locales, origen = Catedral, +Z = sur.",
               "recorridos": salida},
              open(SALIDA, "w", encoding="utf-8"), ensure_ascii=False, separators=(",", ":"))


def dijkstra(ady, a, b):
    dist, prev, h = {a: 0.0}, {}, [(0.0, a)]
    while h:
        c, u = heapq.heappop(h)
        if u == b:
            break
        if c > dist[u]:
            continue
        for v, w, osm in ady[u]:
            if c + w < dist.get(v, 1e18):
                dist[v] = c + w
                prev[v] = (u, osm)
                heapq.heappush(h, (c + w, v))
    if b not in dist:
        return None, None
    camino, vias = [b], []
    while camino[-1] != a:
        u, osm = prev[camino[-1]]
        camino.append(u)
        vias.append(osm)
    return camino[::-1], vias[::-1]


def proyectar(pts, acum, p):
    mejor, s_mejor = 1e18, 0.0
    for i in range(len(pts) - 1):
        ax, az = pts[i]
        bx, bz = pts[i + 1]
        dx, dz = bx - ax, bz - az
        l2 = dx * dx + dz * dz
        t = 0.0 if l2 < 1e-9 else max(0.0, min(1.0, ((p[0] - ax) * dx + (p[1] - az) * dz) / l2))
        q = (ax + dx * t, az + dz * t)
        dd = math.dist(q, p)
        if dd < mejor:
            mejor, s_mejor = dd, acum[i] + math.sqrt(l2) * t
    return s_mejor, mejor


main()
