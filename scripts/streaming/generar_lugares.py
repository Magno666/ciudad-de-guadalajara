#!/usr/bin/env python3
"""Genera recursos/streaming/lugares_streaming.tres para "¿Dónde está streameando?".

Saca LUGARES PÚBLICOS del mapa ya generado (mapa/intermedio/c_I_J.json):
parques y plazas (areas), filas de locales (edificios con "tienda") y esquinas
de avenida (cruces de calles primary/secondary/trunk). Les suma una lista curada
de lugares públicos conocidos del Centro (coordenadas reales lat/lon, misma
proyección que mapa/importar_osm.py) con una pista inventada.

REGLA FIRME: solo lugares públicos. Nada de casas/domicilios ni nada que sirva
para ubicar a una persona real. Esto es un juego de escondidillas.

Uso (desde la raíz del proyecto):
    python3 scripts/streaming/generar_lugares.py [radio_m=4000]
"""
import glob
import json
import math
import os
import random
import sys

RAIZ = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
CFG = json.load(open(os.path.join(RAIZ, "mapa", "config_mapa.json")))
LAT0, LON0 = CFG["origen"]["lat"], CFG["origen"]["lon"]
M_LAT = 110574.0
M_LON = 111320.0 * math.cos(math.radians(LAT0))
SALIDA = os.path.join(RAIZ, "recursos", "streaming", "lugares_streaming.tres")

RADIO = float(sys.argv[1]) if len(sys.argv) > 1 else 4000.0
SEPARACION = 220.0          # distancia mínima entre dos lugares del mismo tipo
AREA_MIN_PARQUE = 1500.0    # m² (no cuenta camellones con pasto)
LOCALES_MIN = 3             # locales juntos para que cuente como "fila de locales"
CELDA_LOCALES = 45.0
MAX_POR_TIPO = {"parque": 140, "plaza": 60, "locales": 90, "esquina": 90}
AVENIDAS = {"primary", "secondary", "trunk"}

# Lugares públicos curados (lat, lon, tipo, pista). Nombres inventados/descriptivos.
CURADOS = [
    (20.67650, -103.34745, "plaza", "En la plaza del kiosco, frente a la catedral de dos torres."),
    (20.67700, -103.34470, "plaza", "En la plaza larga detrás de la catedral, frente al teatro de columnas."),
    (20.67700, -103.34880, "plaza", "En la explanada al poniente de la catedral, junto a la fuente."),
    (20.67660, -103.34000, "plaza", "En el andador peatonal largo que acaba en el edificio de la cúpula."),
    (20.67380, -103.33900, "plaza", "Donde tocan los mariachis, cerca del mercado grandote."),
    (20.67270, -103.34740, "parque", "En el jardincito de los dos templos viejos, con palomas."),
    (20.67430, -103.35950, "parque", "En el parque de los universitarios, el de las bancas rojas."),
    (20.66200, -103.34900, "parque", "Junto al parque enorme del sur, el de las mariposas."),
    (20.68940, -103.35020, "esquina", "En una glorieta con monumento, al norte del Centro."),
    (20.66610, -103.36980, "esquina", "En la glorieta de los cadetes, sobre la avenida con camellón ancho."),
    (20.68000, -103.33950, "parque", "En un parque al oriente, con árboles viejos y un kiosco."),
]

NOMBRES_TIENDA = {
    "cocina_economica": "cocina económica", "tortas_ahogadas": "tortas ahogadas",
    "taller_mecanico": "taller mecánico", "papeleria": "papelería", "optica": "óptica",
    "floreria": "florería", "neveria": "nevería", "carniceria": "carnicería",
    "panaderia": "panadería", "peluqueria": "peluquería", "dulceria": "dulcería",
    "polleria": "pollería", "refaccionaria": "refaccionaria", "tlapaleria": "tlapalería",
    "muebleria": "mueblería", "ferreteria": "ferretería", "lavanderia": "lavandería",
    "merceria": "mercería", "zapateria": "zapatería", "cremeria": "cremería",
    "cerrajeria": "cerrajería", "fruteria": "frutería", "estetica": "estética",
}

PISTAS = {
    "parque": [
        "Junto a un parque con árboles; se oyen pájaros y un señor de los elotes.",
        "A la orilla de un parque; dice que \"la naturaleza es de alfas\".",
        "En un parque de colonia, cerca de unas bancas.",
        "Junto a un parquecito; hay pasto y unos niños jugando.",
    ],
    "plaza": [
        "En una plaza abierta, con bancas y palomas.",
        "En una plaza; dice que el piso de cantera \"le da energía\".",
        "En una explanada donde pasa mucha gente.",
    ],
    "locales": [
        "Frente a una fila de locales: %s.",
        "En la banqueta de unos negocios: %s.",
    ],
    "esquina": [
        "En una esquina de avenida ancha, pasan muchos carros.",
        "En el cruce de dos avenidas; se oyen claxonazos.",
        "Parado en una esquina de avenida, esperando el verde.",
    ],
}


def a_metros(lat, lon):
    return ((lon - LON0) * M_LON, -(lat - LAT0) * M_LAT)


def area_y_centroide(p):
    a = cx = cz = 0.0
    for i in range(len(p)):
        x0, z0 = p[i]
        x1, z1 = p[(i + 1) % len(p)]
        c = x0 * z1 - x1 * z0
        a += c
        cx += (x0 + x1) * c
        cz += (z0 + z1) * c
    if abs(a) < 1e-6:
        return 0.0, p[0]
    return abs(a) / 2.0, (cx / (3.0 * a), cz / (3.0 * a))


def punto_borde_mas_cercano(p, q):
    """Punto del contorno del polígono más cercano a q (queda junto a la calle)."""
    mejor, dmin = p[0], 1e18
    for i in range(len(p)):
        ax, az = p[i]
        bx, bz = p[(i + 1) % len(p)]
        dx, dz = bx - ax, bz - az
        l2 = dx * dx + dz * dz
        t = 0.0 if l2 == 0 else max(0.0, min(1.0, ((q[0] - ax) * dx + (q[1] - az) * dz) / l2))
        px, pz = ax + dx * t, az + dz * t
        d = (px - q[0]) ** 2 + (pz - q[1]) ** 2
        if d < dmin:
            mejor, dmin = (px, pz), d
    return mejor


def separados(lista, sep):
    """Filtra para que no queden dos lugares a menos de `sep` m (rejilla)."""
    celda = {}
    salida = []
    for item in lista:
        x, z = item[0], item[1]
        k = (int(x // sep), int(z // sep))
        ok = True
        for dx in (-1, 0, 1):
            for dz in (-1, 0, 1):
                for o in celda.get((k[0] + dx, k[1] + dz), []):
                    if (o[0] - x) ** 2 + (o[1] - z) ** 2 < sep * sep:
                        ok = False
        if ok:
            celda.setdefault(k, []).append(item)
            salida.append(item)
    return salida


def main():
    rnd = random.Random(18)
    parques, plazas, tiendas, nodos_av = [], [], [], {}
    calles_nombradas = []
    for f in sorted(glob.glob(os.path.join(RAIZ, "mapa", "intermedio", "c_*.json"))):
        d = json.load(open(f))
        for a in d.get("areas", []):
            area, c = area_y_centroide(a["p"])
            if math.hypot(*c) > RADIO:
                continue
            ref = punto_borde_mas_cercano(a["p"], c)
            if a["t"] == "plaza":
                plazas.append((ref[0], ref[1], area))
            elif a["t"] == "parque" and area >= AREA_MIN_PARQUE:
                parques.append((ref[0], ref[1], area))
        for e in d.get("edificios", []):
            if "tienda" not in e:
                continue
            xs = [p[0] for p in e["p"]]
            zs = [p[1] for p in e["p"]]
            c = (sum(xs) / len(xs), sum(zs) / len(zs))
            if math.hypot(*c) <= RADIO:
                tiendas.append((c[0], c[1], str(e["tienda"]).rsplit("_", 1)[0]))
        for c in d.get("calles", []):
            if c.get("n"):
                calles_nombradas.append(c)
            if c["t"] not in AVENIDAS:
                continue
            s = c["s"]
            for x, z in ((s[0], s[1]), (s[2], s[3])):
                if math.hypot(x, z) > RADIO:
                    continue
                k = (round(x), round(z))
                nodos_av.setdefault(k, set()).add(round(math.degrees(math.atan2(s[3] - s[1], s[2] - s[0])) / 30) % 6)

    lugares = []  # (x, z, tipo, pista)
    # parques y plazas: los más grandes primero
    for tipo, lista in (("parque", parques), ("plaza", plazas)):
        lista.sort(key=lambda t: -t[2])
        for x, z, _ in separados(lista, SEPARACION)[: MAX_POR_TIPO[tipo]]:
            lugares.append((x, z, tipo, rnd.choice(PISTAS[tipo])))
    # filas de locales: celdas con varios negocios
    grupos = {}
    for x, z, t in tiendas:
        grupos.setdefault((int(x // CELDA_LOCALES), int(z // CELDA_LOCALES)), []).append((x, z, t))
    filas = []
    for g in grupos.values():
        if len(g) >= LOCALES_MIN:
            x = sum(p[0] for p in g) / len(g)
            z = sum(p[1] for p in g) / len(g)
            tipos = []
            for p in g:
                n = NOMBRES_TIENDA.get(p[2], p[2].replace("_", " "))
                if n not in tipos:
                    tipos.append(n)
            filas.append((x, z, len(g), tipos[:3]))
    filas.sort(key=lambda t: -t[2])
    for x, z, _, tipos in separados(filas, SEPARACION)[: MAX_POR_TIPO["locales"]]:
        lista = ", ".join(tipos[:-1]) + (" y " + tipos[-1] if len(tipos) > 1 else tipos[0])
        lugares.append((x, z, "locales", rnd.choice(PISTAS["locales"]) % lista))
    # esquinas de avenida: nodos con calles en 2+ direcciones distintas
    esquinas = [(k[0], k[1]) for k, dirs in nodos_av.items() if len(dirs) >= 2]
    rnd.shuffle(esquinas)
    for x, z in separados(esquinas, SEPARACION * 1.5)[: MAX_POR_TIPO["esquina"]]:
        lugares.append((x, z, "esquina", rnd.choice(PISTAS["esquina"])))
    # curados
    for lat, lon, tipo, pista in CURADOS:
        x, z = a_metros(lat, lon)
        lugares.append((x, z, tipo, pista))

    # nombre de calle más cercano, si el importador ya trae "n"
    nombres = []
    for x, z, _, _ in lugares:
        mejor, dmin = "", 30.0
        for c in calles_nombradas:
            s = c["s"]
            if abs(s[0] - x) > 300 and abs(s[2] - x) > 300:
                continue
            dx, dz = s[2] - s[0], s[3] - s[1]
            l2 = dx * dx + dz * dz or 1.0
            t = max(0.0, min(1.0, ((x - s[0]) * dx + (z - s[1]) * dz) / l2))
            dd = math.hypot(s[0] + dx * t - x, s[1] + dz * t - z)
            if dd < dmin:
                mejor, dmin = c["n"], dd
        nombres.append(mejor)

    def cad(s):
        return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'

    pos = ", ".join("%.1f, 0, %.1f" % (x, z) for x, z, _, _ in lugares)
    with open(SALIDA, "w") as o:
        o.write('[gd_resource type="Resource" script_class="LugaresStreaming" load_steps=2 format=3]\n\n')
        o.write('[ext_resource type="Script" path="res://scripts/streaming/lugares_streaming.gd" id="1"]\n\n')
        o.write("[resource]\nscript = ExtResource(\"1\")\n")
        o.write("posiciones = PackedVector3Array(%s)\n" % pos)
        o.write("tipos = PackedStringArray(%s)\n" % ", ".join(cad(l[2]) for l in lugares))
        o.write("pistas = PackedStringArray(%s)\n" % ", ".join(cad(l[3]) for l in lugares))
        o.write("calles = PackedStringArray(%s)\n" % ", ".join(cad(n) for n in nombres))
    cuenta = {}
    for l in lugares:
        cuenta[l[2]] = cuenta.get(l[2], 0) + 1
    print("lugares:", len(lugares), cuenta, "con calle:", sum(1 for n in nombres if n), "->", SALIDA)


if __name__ == "__main__":
    main()
