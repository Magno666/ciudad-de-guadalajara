#!/usr/bin/env python3
"""Saca del pbf local (mapa/osm/zmg.osm.pbf) el FERROCARRIL pesado (Ferromex:
carga, más el José Cuervo Express) y escribe mapa/transporte/ferrocarril.json
para que el agente de transporte lo dibuje (mismo sistema de coordenadas y
mismo estilo de `vias` que mapa/transporte/transporte.json):

- `vias`: cada vía railway=rail|abandoned|disused|razed|construction|preserved
  (NO light_rail/subway: eso es el Tren Ligero) con
  `uso` = troncal | ramal | patio | ladero | espuela | cambio | abandonada,
  `linea` (Línea I, Línea T, …), `operador`, `n` = c (a nivel) | e (puente) |
  t (túnel), `km` = distancia mínima a la Catedral y `p` = [[x, z], …].
- `estaciones`: railway=station|halt|yard que no son del Tren Ligero (SITEUR).
- `cruces`: dónde una vía troncal/ramal/patio/ladero/espuela cruza una calle
  grande (motorway/trunk/primary/secondary/tertiary y sus enlaces). `tipo`:
  `a_nivel` (comparten nodo; `marcado` = OSM trae railway=level_crossing),
  `puente_tren` (la vía va en puente), `puente_calle` (la calle pasa por
  arriba), `calle_abajo` (paso inferior: la calle va en túnel bajo la vía),
  `tren_abajo` (la vía va en túnel/trinchera) o `sin_nodo` (se cruzan sin nodo común ni
  puente/túnel: error de OSM, probablemente a nivel).

Coordenadas en metros locales como mapa/importar_osm.py (origen = Catedral;
+X = este, +Z = sur). La versión pública llega a 8 km (`km`).

Uso:  python3 -I mapa/transporte/extraer_ferrocarril.py [--pbf ruta] [--salida ruta]
Necesita `osmium`. Datos © colaboradores de OpenStreetMap (ODbL).
"""
import argparse, json, math, os, re, subprocess, tempfile

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CFG = json.load(open(os.path.join(RAIZ, "config_mapa.json")))
LAT0, LON0 = CFG["origen"]["lat"], CFG["origen"]["lon"]
M_LAT = 110574.0
M_LON = 111320.0 * math.cos(math.radians(LAT0))
RIELES = {"rail", "abandoned", "disused", "razed", "construction", "preserved", "narrow_gauge"}
CALLES = {"motorway", "trunk", "primary", "secondary", "tertiary",
          "motorway_link", "trunk_link", "primary_link", "secondary_link", "tertiary_link"}
USO_SERVICIO = {"yard": "patio", "siding": "ladero", "spur": "espuela", "crossover": "cambio"}


def a_metros(lat, lon):
    return ((lon - LON0) * M_LON, -(lat - LAT0) * M_LAT)


def dec(s):
    return re.sub(r"%([0-9a-fA-F]+)%", lambda m: chr(int(m.group(1), 16)), s)


def leer_opl(ruta):
    """Ways con ubicaciones (osmium add-locations-to-ways) y nodos sueltos."""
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
        if partes[0][0] == "w":
            nodos = []
            for n in o.get("N", "").split(","):
                m = re.match(r"n(\d+)x([-\d.]+)y([-\d.]+)", n)
                if m:
                    nodos.append((m.group(1), *a_metros(float(m.group(3)), float(m.group(2)))))
            o["nodos"] = nodos
        elif o.get("x"):
            o["xz"] = a_metros(float(o["y"]), float(o["x"]))
        yield o


def uso_de(t):
    r = t.get("railway")
    if r in ("abandoned", "disused", "razed"):
        return "abandonada"
    if r == "construction":
        return "construccion"
    if t.get("service") in USO_SERVICIO:
        return USO_SERVICIO[t["service"]]
    if t.get("usage") == "tourism" or r == "preserved":
        return "turistica"
    if t.get("usage") == "branch":
        return "ramal"
    return "troncal"


def nivel(t):
    if t.get("tunnel") not in (None, "no") or t.get("layer", "0").lstrip("-").isdigit() and int(t.get("layer", "0")) < 0:
        return "t"
    if t.get("bridge") not in (None, "no") or t.get("layer", "0").isdigit() and int(t.get("layer", "0")) > 0:
        return "e"
    return "c"


def cruce_segs(p1, p2, q1, q2):
    d = (p2[0] - p1[0]) * (q2[1] - q1[1]) - (p2[1] - p1[1]) * (q2[0] - q1[0])
    if abs(d) < 1e-9:
        return None
    u = ((q1[0] - p1[0]) * (q2[1] - q1[1]) - (q1[1] - p1[1]) * (q2[0] - q1[0])) / d
    v = ((q1[0] - p1[0]) * (p2[1] - p1[1]) - (q1[1] - p1[1]) * (p2[0] - p1[0])) / d
    if 0 <= u <= 1 and 0 <= v <= 1:
        return (p1[0] + u * (p2[0] - p1[0]), p1[1] + u * (p2[1] - p1[1]))
    return None


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--pbf", default=os.path.join(RAIZ, "osm", "zmg.osm.pbf"))
    ap.add_argument("--salida", default=os.path.join(RAIZ, "transporte", "ferrocarril.json"))
    a = ap.parse_args()
    with tempfile.TemporaryDirectory() as tmp:
        f = os.path.join(tmp, "f.pbf"); opl = os.path.join(tmp, "f.opl")
        subprocess.run(["osmium", "tags-filter", a.pbf, "w/railway=" + ",".join(sorted(RIELES)),
                        "w/highway=" + ",".join(sorted(CALLES)),
                        "n/railway=station,halt,yard,level_crossing,crossing", "w/railway=station,halt,yard",
                        "-o", f, "--overwrite"], check=True, stderr=subprocess.DEVNULL)
        subprocess.run(["osmium", "add-locations-to-ways", "--ignore-missing-nodes", "--keep-untagged-nodes", f, "-f", "opl", "-o", opl, "--overwrite"],
                       check=True, stderr=subprocess.DEVNULL)
        objs = list(leer_opl(opl))

    vias, calles, estaciones, cruce_marcado = [], [], [], {}
    for o in objs:
        t = o["tags"]
        if o["id"][0] == "n":
            if t.get("railway") in ("level_crossing", "crossing"):
                cruce_marcado[o["id"][1:]] = t
            elif t.get("railway") in ("station", "halt", "yard") and t.get("operator") != "SITEUR" \
                    and t.get("station") not in ("subway", "light_rail") and "xz" in o:
                estaciones.append({"osm": "node/" + o["id"][1:], "nombre": t.get("name", ""),
                                   "tipo": t["railway"], "operador": t.get("operator", ""),
                                   "pos": [round(o["xz"][0], 1), round(o["xz"][1], 1)]})
            continue
        if not o.get("nodos"):
            continue
        r = t.get("railway"); h = t.get("highway")
        if r in ("station", "halt", "yard"):
            if t.get("operator") == "SITEUR" or t.get("station") in ("subway", "light_rail"):
                continue
            xs = [p[1] for p in o["nodos"]]; zs = [p[2] for p in o["nodos"]]
            estaciones.append({"osm": "way/" + o["id"][1:], "nombre": t.get("name", ""), "tipo": r,
                               "operador": t.get("operator", ""),
                               "pos": [round(sum(xs) / len(xs), 1), round(sum(zs) / len(zs), 1)],
                               "poly": [[round(p[1], 1), round(p[2], 1)] for p in o["nodos"]]})
        elif r in RIELES:
            vias.append({"osm": "way/" + o["id"][1:], "uso": uso_de(t), "linea": t.get("name", ""),
                         "operador": t.get("operator", ""), "n": nivel(t),
                         "km": round(min(math.hypot(p[1], p[2]) for p in o["nodos"]) / 1000, 2),
                         "_nodos": o["nodos"], "p": [[round(p[1], 1), round(p[2], 1)] for p in o["nodos"]]})
        elif h in CALLES:
            calles.append({"id": o["id"][1:], "nombre": t.get("name", ""), "highway": h, "n": nivel(t),
                           "nodos": o["nodos"]})

    # Cruces con calles grandes (rejilla de 200 m para no comparar todo con todo).
    celda = 200.0
    rej = {}
    for ci, c in enumerate(calles):
        for k in range(len(c["nodos"]) - 1):
            a1, b1 = c["nodos"][k], c["nodos"][k + 1]
            for gx in range(int(min(a1[1], b1[1]) // celda), int(max(a1[1], b1[1]) // celda) + 1):
                for gz in range(int(min(a1[2], b1[2]) // celda), int(max(a1[2], b1[2]) // celda) + 1):
                    rej.setdefault((gx, gz), []).append((ci, k))
    cruces, vistos = [], set()
    for v in vias:
        if v["uso"] in ("abandonada", "construccion", "cambio"):
            continue
        nod = v["_nodos"]
        ids = {n[0] for n in nod}
        for k in range(len(nod) - 1):
            p1, p2 = nod[k][1:], nod[k + 1][1:]
            cand = set()
            for gx in range(int(min(p1[0], p2[0]) // celda), int(max(p1[0], p2[0]) // celda) + 1):
                for gz in range(int(min(p1[1], p2[1]) // celda), int(max(p1[1], p2[1]) // celda) + 1):
                    cand.update(rej.get((gx, gz), ()))
            for ci, j in cand:
                c = calles[ci]
                q1, q2 = c["nodos"][j], c["nodos"][j + 1]
                comun = None
                for qq in (q1, q2):
                    if qq[0] in ids and qq[0] in (nod[k][0], nod[k + 1][0]):
                        comun = qq
                if comun:
                    pt = comun[1:]
                    tipo = "a_nivel"
                else:
                    pt = cruce_segs(p1, p2, q1[1:], q2[1:])
                    if not pt:
                        continue
                    tipo = {"e": "puente_tren", "t": "tren_abajo"}.get(v["n"]) or \
                        {"e": "puente_calle", "t": "calle_abajo"}.get(c["n"]) or "sin_nodo"
                clave = (round(pt[0] / 15), round(pt[1] / 15), c["nombre"] or c["id"])
                if clave in vistos:
                    continue
                vistos.add(clave)
                cr = {"pos": [round(pt[0], 1), round(pt[1], 1)], "tipo": tipo, "calle": c["nombre"],
                      "highway": c["highway"], "via": v["osm"], "uso_via": v["uso"],
                      "km": round(math.hypot(*pt) / 1000, 2)}
                if comun:
                    cr["marcado"] = comun[0] in cruce_marcado
                cruces.append(cr)
    for v in vias:
        del v["_nodos"]
    cruces.sort(key=lambda c: c["km"])
    resumen = {}
    for v in vias:
        largo = sum(math.dist(p, q) for p, q in zip(v["p"], v["p"][1:]))
        r = resumen.setdefault(v["uso"], {"vias": 0, "m": 0.0, "m_8km": 0.0})
        r["vias"] += 1; r["m"] += largo
        if v["km"] <= 8:
            r["m_8km"] += largo
    for r in resumen.values():
        r["m"] = round(r["m"]); r["m_8km"] = round(r["m_8km"])
    sal = {"_nota": "Generado por mapa/transporte/extraer_ferrocarril.py desde OpenStreetMap "
                    "(© colaboradores de OpenStreetMap, ODbL). Metros locales, origen = Catedral, +Z = sur. "
                    "Ferrocarril de CARGA (Ferromex) y el José Cuervo Express; el Tren Ligero va en "
                    "transporte.json. Ver docs/inventario_gdl.md § Ferrocarril.",
           "resumen": resumen, "vias": vias, "estaciones": estaciones, "cruces": cruces}
    os.makedirs(os.path.dirname(a.salida), exist_ok=True)
    json.dump(sal, open(a.salida, "w"), ensure_ascii=False, separators=(",", ":"))
    print("vías %d, estaciones %d, cruces %d (%d a nivel)" % (len(vias), len(estaciones), len(cruces),
          sum(1 for c in cruces if c["tipo"] == "a_nivel")))
    print(json.dumps(resumen, ensure_ascii=False))


main()
