#!/usr/bin/env python3
"""Arma mapa/monumentos/templos.json: los templos católicos de OSM (con huella de
edificio y nombre) a menos de RADIO_M del centro de la versión pública, para el
generador paramétrico de templos (scripts/monumentos/templos.gd +
templo_generico.gd).

Por templo saca de OSM la huella y el nombre, y de mapa/intermedio la altura de
la caja que ya está en los cuadros (el templo se dibuja ENCIMA de esa caja, un
poco más grande, así que no hay que regenerar el mapa y la colisión es la de la
caja). Parámetros (se pueden corregir a mano en templos_manual.json, por id
"way/…" o "relation/…"; este script los respeta y nunca los pisa):
  - torres: 0 (espadaña), 1 o 2 — de building=cathedral/basilica, tower:*,
    o por tamaño de la huella;
  - cupula: true/false — por tamaño y proporción;
  - color: cantera/aplanado (determinista por id);
  - fachada: el extremo corto de la huella más cerca de una calle;
  - alto: de height/building:levels o por el ancho, nunca menos que la caja.
Los que ya tienen modelo propio (mapa/monumentos/monumentos.json, "osm" o su
huella) se saltan.

Uso: python3 -I mapa/monumentos/templos_osm.py [--pbf mapa/osm/zmg.osm.pbf]
Necesita osmium-tool. Datos © colaboradores de OpenStreetMap, ODbL.
"""
import argparse, glob, json, math, os, re, subprocess, tempfile, zlib

AQUI = os.path.dirname(os.path.abspath(__file__))
MAPA = os.path.dirname(AQUI)
CENTRO = (-14.3, -30.6)   # centro del límite público (recursos/modos/limite_publico.tres)
RADIO_M = 8000.0
TAM_CUADRO = 250.0
AREA_MIN, AREA_MAX = 60.0, 6000.0
# Nombres que en la ZMG son de templos católicos aunque no traigan religion/denomination.
NOMBRE_TEMPLO = re.compile(r"^(Templo|Parroquia|Capilla|Santuario|Bas[ií]lica|Rector[ií]a|Iglesia|Catedral|Ermita|"
                           r"Nuestra Señora|San |Santa |Santo |Sagrad|Sant[ií]sim|Divin|Cristo|Señor|Virgen|Inmaculad|"
                           r"Esp[ií]ritu Santo|Purísima|Mar[ií]a)", re.I)
NO_CATOLICO = re.compile(r"Testigos|Sal[oó]n del Reino|Evang[eé]l|Bautista|Adventista|Mormon|Santos de los [UÚ]ltimos|"
                         r"Presbiterian|Pentecost|Metodista|Luz del Mundo|Cristiana|Asamblea|Ministerio|Centro Cristiano|"
                         r"Sinagoga|Mezquita|Budista|Ortodox|Anglican|Luterana|Nazareno|Apost[oó]lica", re.I)
COLORES = {
    "cantera": [0.86, 0.8, 0.68], "cantera_rosa": [0.88, 0.7, 0.62], "cantera_amarilla": [0.93, 0.82, 0.55],
    "cantera_gris": [0.74, 0.72, 0.68], "aplanado_blanco": [0.95, 0.93, 0.88], "aplanado_ocre": [0.9, 0.76, 0.52],
    "aplanado_rosa": [0.92, 0.72, 0.66], "ladrillo": [0.72, 0.42, 0.32],
}
COLORES_AL_AZAR = ["cantera", "cantera", "cantera_rosa", "cantera_amarilla", "cantera_gris", "aplanado_blanco",
                   "aplanado_ocre", "aplanado_rosa", "ladrillo"]
CUPULAS = ["azulejo_amarillo", "azulejo_azul", "liso", "liso"]


def proyeccion():
    cfg = json.load(open(os.path.join(MAPA, "config_mapa.json"), encoding="utf-8"))
    lat0, lon0 = cfg["origen"]["lat"], cfg["origen"]["lon"]
    kx = 111320 * math.cos(math.radians(lat0))
    return lambda lo, la: ((lo - lon0) * kx, -(la - lat0) * 110574)


def area(p):
    return sum(p[i][0] * p[i - 1][1] - p[i - 1][0] * p[i][1] for i in range(len(p))) / 2.0


def dentro(q, p):
    x, z = q
    c = False
    for i in range(len(p)):
        a, b = p[i], p[i - 1]
        if (a[1] > z) != (b[1] > z) and x < (b[0] - a[0]) * (z - a[1]) / (b[1] - a[1]) + a[0]:
            c = not c
    return c


def centroide(p):
    return (sum(q[0] for q in p) / len(p), sum(q[1] for q in p) / len(p))


def rect_minimo(p):
    """Rectángulo de área mínima (por las aristas): (ángulo del eje largo, largo, ancho, centro)."""
    mejor = None
    for i in range(len(p)):
        a, b = p[i - 1], p[i]
        ang = math.atan2(b[1] - a[1], b[0] - a[0])
        c, s = math.cos(ang), math.sin(ang)
        us = [q[0] * c + q[1] * s for q in p]
        vs = [-q[0] * s + q[1] * c for q in p]
        du, dv = max(us) - min(us), max(vs) - min(vs)
        if mejor is None or du * dv < mejor[0]:
            uc, vc = (max(us) + min(us)) / 2, (max(vs) + min(vs)) / 2
            centro = (uc * c - vc * s, uc * s + vc * c)
            if du >= dv:
                mejor = (du * dv, ang, du, dv, centro)
            else:
                mejor = (du * dv, ang + math.pi / 2, dv, du, centro)
    return mejor[1:]


def envolvente(pts):
    pts = sorted(set(pts))
    if len(pts) < 3:
        return pts
    def giro(o, a, b):
        return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])
    abajo, arriba = [], []
    for q in pts:
        while len(abajo) >= 2 and giro(abajo[-2], abajo[-1], q) <= 0:
            abajo.pop()
        abajo.append(q)
    for q in reversed(pts):
        while len(arriba) >= 2 and giro(arriba[-2], arriba[-1], q) <= 0:
            arriba.pop()
        arriba.append(q)
    return abajo[:-1] + arriba[:-1]


def dist_seg(q, a, b):
    dx, dz = b[0] - a[0], b[1] - a[1]
    l2 = dx * dx + dz * dz
    t = 0.0 if l2 == 0 else max(0.0, min(1.0, ((q[0] - a[0]) * dx + (q[1] - a[1]) * dz) / l2))
    return math.hypot(q[0] - a[0] - t * dx, q[1] - a[1] - t * dz)


class Intermedio:
    def __init__(self):
        self.cache = {}

    def cuadro(self, i, j):
        k = (i, j)
        if k not in self.cache:
            ruta = os.path.join(MAPA, "intermedio", "c_%d_%d.json" % k)
            self.cache[k] = json.load(open(ruta, encoding="utf-8")) if os.path.exists(ruta) else {}
        return self.cache[k]

    def alrededor(self, x, z, r):
        for i in range(math.floor((x - r) / TAM_CUADRO), math.floor((x + r) / TAM_CUADRO) + 1):
            for j in range(math.floor((z - r) / TAM_CUADRO), math.floor((z + r) / TAM_CUADRO) + 1):
                yield self.cuadro(i, j)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--pbf", default=os.path.join(MAPA, "osm", "zmg.osm.pbf"))
    a = ap.parse_args()
    xy = proyeccion()
    mons = json.load(open(os.path.join(AQUI, "monumentos.json"), encoding="utf-8"))["monumentos"]
    ids_mon = {i for m in mons for i in m.get("osm", [])}
    huellas_mon = [e for m in mons for e in m.get("exclusion", [])]
    ruta_manual = os.path.join(AQUI, "templos_manual.json")
    manual = json.load(open(ruta_manual, encoding="utf-8")) if os.path.exists(ruta_manual) else {}

    with tempfile.TemporaryDirectory() as tmp:
        # bbox de ~8.5 km alrededor del centro
        lat0, lon0 = 20.67685, -103.3469
        dla, dlo = 8600 / 110574, 8600 / (111320 * math.cos(math.radians(lat0)))
        caja = "%f,%f,%f,%f" % (lon0 - dlo, lat0 - dla, lon0 + dlo, lat0 + dla)
        subprocess.run(["osmium", "extract", "-b", caja, a.pbf, "-o", tmp + "/z.pbf", "--overwrite"], check=True,
                       capture_output=True)
        subprocess.run(["osmium", "tags-filter", tmp + "/z.pbf", "nwr/amenity=place_of_worship", "wr/building",
                        "-o", tmp + "/f.pbf", "--overwrite"], check=True, capture_output=True)
        subprocess.run(["osmium", "export", tmp + "/f.pbf", "-f", "geojsonseq", "-o", tmp + "/f.geojsonseq",
                        "--overwrite", "--add-unique-id=type_id"], check=True, capture_output=True)
        culto, edificios = [], []
        for linea in open(tmp + "/f.geojsonseq", encoding="utf-8"):
            linea = linea.strip("\x1e\n")
            if not linea:
                continue
            f = json.loads(linea)
            p, g = f["properties"], f["geometry"]
            fid = "%s/%s" % ({"n": "node", "w": "way", "r": "relation"}.get(f["id"][0], "area"), f["id"][1:])
            if g["type"] == "Point":
                if p.get("amenity") == "place_of_worship":
                    culto.append({"id": fid, "tags": p, "punto": xy(*g["coordinates"])})
                continue
            if g["type"] not in ("Polygon", "MultiPolygon"):
                continue
            pol = g["coordinates"][0] if g["type"] == "Polygon" else max(g["coordinates"], key=lambda q: len(q[0]))[0]
            pts = [xy(lo, la) for lo, la in pol[:-1]]
            if area(pts) < 0:
                pts.reverse()  # (las de mapa/intermedio también se orientan abajo)
            if f["id"][0] == "a":  # osmium: área de way (par) o relación (impar)
                n = int(f["id"][1:])
                fid = ("way/%d" % (n // 2)) if n % 2 == 0 else ("relation/%d" % (n // 2))
            if p.get("amenity") == "place_of_worship":
                culto.append({"id": fid, "tags": p, "pol": pts})
            elif "building" in p:
                edificios.append({"id": fid, "tags": p, "pol": pts})

    # nodos de culto sin huella propia → el edificio que los contiene
    for c in culto:
        if "punto" in c:
            for e in edificios:
                if dentro(c["punto"], e["pol"]):
                    c["pol"], c["id_edificio"] = e["pol"], e["id"]
                    c["tags"] = dict(e["tags"], **c["tags"])
                    break
    inter = Intermedio()
    # nodos de culto sin edificio en OSM → la huella del mapa que los contiene
    # (huellas ML de Google/Microsoft o relleno; las piezas de un edificio partido
    # "h…_i_j" se juntan en su envolvente convexa)
    for c in culto:
        if "pol" in c or "punto" not in c:
            continue
        x, z = c["punto"]
        for d in inter.alrededor(x, z, 30):
            for e in d.get("edificios", []):
                if dentro((x, z), e["p"]):
                    base = re.sub(r"_-?\d+_-?\d+$", "", str(e["id"]))
                    pts = [tuple(q) for d2 in inter.alrededor(x, z, 80) for e2 in d2.get("edificios", [])
                           if re.sub(r"_-?\d+_-?\d+$", "", str(e2["id"])) == base for q in e2["p"]]
                    c["pol"], c["id_edificio"] = envolvente(pts) if len(pts) > len(e["p"]) else [tuple(q) for q in e["p"]], "mapa/" + base
                    break
            if "pol" in c:
                break
    culto.sort(key=lambda c: ("id_edificio" in c and c["id_edificio"].startswith("mapa/"), c["id"]))
    salida, vistos, saltados = [], set(), {"sin_huella": 0, "no_catolico": 0, "sin_nombre": 0, "lejos": 0,
                                          "monumento": 0, "tamaño": 0, "repetido": 0, "sin_caja": 0}
    for c in culto:
        t = c["tags"]
        nombre = t.get("name", "").strip()
        if "pol" not in c:
            saltados["sin_huella"] += 1
            continue
        if not nombre:
            saltados["sin_nombre"] += 1
            continue
        rel, den = t.get("religion", ""), t.get("denomination", "")
        catolico = den in ("catholic", "roman_catholic") or (rel in ("", "christian") and not den and
                                                              NOMBRE_TEMPLO.search(nombre))
        if not catolico or NO_CATOLICO.search(nombre):
            saltados["no_catolico"] += 1
            continue
        pol = c["pol"]
        if area(pol) < 0:
            pol = list(reversed(pol))
        cx, cz = centroide(pol)
        if math.hypot(cx - CENTRO[0], cz - CENTRO[1]) > RADIO_M:
            saltados["lejos"] += 1
            continue
        clave = c.get("id_edificio", c["id"])
        if clave in vistos or any(math.hypot(cx - d["cx"], cz - d["cz"]) < 4.0 for d in salida):
            saltados["repetido"] += 1
            continue
        if c["id"] in ids_mon or clave in ids_mon or any(dentro((cx, cz), h) for h in huellas_mon):
            saltados["monumento"] += 1
            continue
        A = area(pol)
        if not AREA_MIN <= A <= AREA_MAX:
            saltados["tamaño"] += 1
            continue
        # altura de la caja que ya está en los cuadros (piezas del edificio en mapa/intermedio)
        h_caja = 0.0
        for d in inter.alrededor(cx, cz, 60):
            for e in d.get("edificios", []):
                if dentro(centroide(e["p"]), pol):
                    h_caja = max(h_caja, float(e.get("h", 0)))
        if h_caja <= 0:
            saltados["sin_caja"] += 1
            continue
        vistos.add(clave)
        ang, largo, ancho, centro = rect_minimo(pol)
        eje = (math.cos(ang), math.sin(ang))
        # fachada: el extremo corto más cerca de una calle con nombre
        extremos = [(centro[0] + s * eje[0] * largo / 2, centro[1] + s * eje[1] * largo / 2) for s in (-1, 1)]
        dmin = [1e9, 1e9]
        for d in inter.alrededor(cx, cz, largo):
            for v in d.get("calles", []):
                s = v["s"]
                for k in range(0, len(s) - 2, 2):
                    for i, q in enumerate(extremos):
                        dmin[i] = min(dmin[i], dist_seg(q, (s[k], s[k + 1]), (s[k + 2], s[k + 3])))
        lado = 0 if dmin[0] <= dmin[1] else 1
        m = manual.get(c["id"], manual.get(clave, {}))
        if m.get("invertir_fachada"):
            lado = 1 - lado
        sgn = -1 if lado == 0 else 1
        afuera = (eje[0] * sgn, eje[1] * sgn)       # dirección (real) a la que mira la fachada
        rot = math.degrees(math.atan2(-afuera[0], -afuera[1]))  # Basis(UP, rot) lleva -z local a `afuera`
        r = math.radians(-rot)
        local = [[round((q[0] - centro[0]) * math.cos(r) + (q[1] - centro[1]) * math.sin(r), 2),
                  round(-(q[0] - centro[0]) * math.sin(r) + (q[1] - centro[1]) * math.cos(r), 2)] for q in pol]
        b = t.get("building", "")
        semilla = zlib.crc32(clave.encode())
        if b in ("cathedral", "basilica") or re.search(r"Catedral|Bas[ií]lica", nombre):
            torres = 2
        elif b == "chapel" or re.match(r"Capilla|Ermita", nombre, re.I):
            torres = 0
        elif A > 1300:
            torres = 2
        elif A > 380:
            torres = 1
        else:
            torres = 0
        relleno = A / max(1.0, largo * ancho)
        cupula = A > 650 and largo / max(1.0, ancho) > 1.5 and relleno > 0.7
        alto = h_caja
        if "height" in t:
            try:
                alto = max(alto, float(re.sub(r"[^0-9.]", "", t["height"]) or 0))
            except ValueError:
                pass
        alto = max(alto + 0.4, min(16.0, max(7.0, ancho * 0.75)))
        datos = {
            "id": clave, "nombre": nombre, "cx": round(cx, 1), "cz": round(cz, 1), "x": round(centro[0], 2), "z": round(centro[1], 2), "rot": round(rot, 2),
            "largo": round(largo, 2), "ancho": round(ancho, 2), "alto": round(alto, 1), "h_caja": h_caja,
            "huella": local, "torres": torres, "cupula": cupula,
            "color": COLORES_AL_AZAR[semilla % len(COLORES_AL_AZAR)],
            "casilla_cupula": CUPULAS[(semilla >> 4) % len(CUPULAS)],
            "torre_lado": 1 if (semilla >> 8) % 2 else -1, "salomonicas": False, "rectangular": relleno > 0.85,
        }
        for k_, v_ in m.items():
            if k_ != "invertir_fachada" and not k_.startswith("_"):
                datos[k_] = v_
        datos["rgb"] = COLORES.get(datos["color"], COLORES["cantera"])
        salida.append(datos)
    salida.sort(key=lambda d: (d["x"], d["z"]))
    ruta = os.path.join(AQUI, "templos.json")
    with open(ruta, "w", encoding="utf-8") as f:
        json.dump({"_nota": "Generado por mapa/monumentos/templos_osm.py (no editar: correcciones en "
                            "templos_manual.json). Datos © colaboradores de OpenStreetMap, ODbL.",
                   "templos": salida}, f, ensure_ascii=False, indent=0)
    print("%d templos → %s" % (len(salida), ruta))
    print("saltados:", saltados)
    print("torres:", {n: sum(1 for d in salida if d["torres"] == n) for n in (0, 1, 2)},
          "cúpula:", sum(1 for d in salida if d["cupula"]))


if __name__ == "__main__":
    main()
