"""Calles A NIVEL alrededor de una losa de monumento (lo llama mapa/tunel_losa.py).

La Plaza Tapatía es una losa sobre la Calzada Independencia y el Macrobús. Lo
de alrededor salía mal con las reglas generales del importador:

- El carril del Macrobús llevaba banquetas a los dos lados (y la Calzada, del
  lado que da al Macrobús): como en OSM las líneas van a 4–9 m, esas banquetas
  (con guarnición y postes) caían ENCIMA de los carriles de la Calzada.
- Hidalgo y República cruzan la Calzada en PUENTE (OSM: bridge=yes, layer=1),
  pero la caja "excluir_zonas" de config_mapa.json (para no romper la losa) los
  dejaba al ras: con sus banquetas y guarniciones atravesadas sobre la Calzada.
- Las laterales a nivel que bajan a la Calzada junto al puente salen de OSM más
  anchas de lo que caben al lado del puente.

Con "losa": {"entorno": {...}} en mapa/monumentos/monumentos.json:
  "caja": [x0, z0, x1, z1]        zona (metros reales) donde se ajusta
  "sin_banqueta_tipos": [...]     tipos de vía sin banquetas en la zona (busway)
  "lado_sin_banqueta": {"nombres": [...], "junto_a": "busway", "dist_m": 12}
                                  esas calles pierden la banqueta del lado que da al Macrobús
  "puentes_osm": [ids]            puentes a elevar (cadena), con mapa/desnivel.py
  "puentes_ancho_m"               ancho del arroyo del puente
  "rampa_dentro": true            las rampas van dentro del mismo puente (no sobre
                                  la calle que sigue: ahí corren las laterales pegadas)
  "laterales_osm": [ids], "laterales_ancho_m"   laterales más angostas
Idempotente: guarda lo original en "_orig" (tramos) y "_losa_quitados" (cuadro) y lo
repone antes de volver a ajustar.

Datos © colaboradores de OpenStreetMap, licencia ODbL.
"""
import json, math, os

import desnivel

MAPA = os.path.dirname(os.path.abspath(__file__))
SIN = 999.0
CAMPOS = ("r", "w", "y", "nv", "cr", "m")


def _cfg():
    return json.load(open(os.path.join(MAPA, "config_mapa.json"), encoding="utf-8"))


def _vias_osm(caja, cfg):
    """Vías de OSM (highway, no ignoradas) que tocan la caja: {id: {id, t, w, p, tags}}."""
    lat0, lon0 = cfg["origen"]["lat"], cfg["origen"]["lon"]
    kx = 111320.0 * math.cos(math.radians(lat0))
    xy = lambda la, lo: ((lo - lon0) * kx, -(la - lat0) * 110574.0)
    tile = float(cfg["tamano_tile_descarga_m"])
    ign = set(cfg["calles"]["se_ignoran"])
    x0, z0, x1, z1 = caja
    out = {}
    for i in range(math.floor(x0 / tile), math.floor(x1 / tile) + 1):
        for j in range(math.floor(z0 / tile), math.floor(z1 / tile) + 1):
            ruta = os.path.join(MAPA, "osm", "t_%d_%d.json" % (i, j))
            if not os.path.exists(ruta):
                continue
            for el in json.load(open(ruta, encoding="utf-8"))["elements"]:
                t = el.get("tags", {})
                if el.get("type") != "way" or "geometry" not in el or "highway" not in t or "building" in t:
                    continue
                if t["highway"] in ign or el["id"] in out:
                    continue
                pts = [xy(p["lat"], p["lon"]) for p in el["geometry"]]
                if not any(x0 <= x <= x1 and z0 <= z <= z1 for x, z in pts):
                    continue
                out[el["id"]] = {"id": el["id"], "t": t["highway"], "w": _ancho(t, cfg), "p": pts, "tags": t}
    return out


def _ancho(t, cfg):
    c = cfg["calles"]
    try:
        carriles = float(str(t.get("lanes", "")).split(";")[0])
    except ValueError:
        carriles = 0.0
    base = c["anchos"].get(t["highway"], 6)
    return round(max(base * 0.6, carriles * c["ancho_carril"]) if carriles else base, 1)


def _igual(s, a, b, tol=0.06):
    """¿El tramo s = [x0, z0, x1, z1] es el segmento a-b (en cualquier sentido)?"""
    d1 = max(abs(s[0] - a[0]), abs(s[1] - a[1]), abs(s[2] - b[0]), abs(s[3] - b[1]))
    d2 = max(abs(s[0] - b[0]), abs(s[1] - b[1]), abs(s[2] - a[0]), abs(s[3] - a[1]))
    return min(d1, d2) < tol, d2 < d1


def _tocar(tramo):
    if "_orig" not in tramo:
        tramo["_orig"] = {k: tramo.get(k) for k in CAMPOS}


def _reponer(d):
    for c in d["calles"]:
        o = c.pop("_orig", None)
        if o is None:
            continue
        for k, v in o.items():
            if v is None:
                c.pop(k, None)
            else:
                c[k] = v
    q = d.pop("_losa_quitados", None)
    if q:
        d.setdefault("cruces", []).extend(q.get("cruces", []))
        d.setdefault("arboles", []).extend(q.get("arboles", []))


def _quitar(d, clave, item):
    d.setdefault("_losa_quitados", {}).setdefault(clave, []).append(item)


def ajustar(m, cfg=None, solo_listar=False):
    cfg = cfg or _cfg()
    ent = m["losa"]["entorno"]
    caja = ent["caja"]
    tam = float(cfg["tamano_cuadro_m"])
    x0, z0, x1, z1 = caja
    claves = [(i, j) for i in range(math.floor(x0 / tam), math.floor(x1 / tam) + 1)
              for j in range(math.floor(z0 / tam), math.floor(z1 / tam) + 1)]
    cuadros = {}
    for k in claves:
        ruta = os.path.join(MAPA, "intermedio", "c_%d_%d.json" % k)
        if os.path.exists(ruta):
            d = json.load(open(ruta, encoding="utf-8"))
            antes = json.dumps(d, sort_keys=True)
            _reponer(d)
            cuadros[k] = (ruta, d, antes)
    dentro = lambda x, z: x0 <= x <= x1 and z0 <= z <= z1
    tramos = [(k, c) for k, (_, d, _) in cuadros.items() for c in d["calles"]
              if "losa" not in c and dentro((c["s"][0] + c["s"][2]) / 2, (c["s"][1] + c["s"][3]) / 2)]
    n_banq = 0

    # 1) sin banquetas en el carril del Macrobús
    tipos = set(ent.get("sin_banqueta_tipos", []))
    for _, c in tramos:
        if c["t"] in tipos and c.get("r") != [SIN] * 4:
            _tocar(c)
            c["r"] = [SIN] * 4
            n_banq += 2
    # 2) la Calzada sin la banqueta del lado que da al Macrobús
    lado = ent.get("lado_sin_banqueta")
    if lado:
        nombres = set(lado["nombres"])
        junto = [c["s"] for _, c in tramos if c["t"] == lado["junto_a"]]
        dmax = float(lado.get("dist_m", 12.0))
        for _, c in tramos:
            if c.get("n") not in nombres:
                continue
            s = c["s"]
            mx, mz = (s[0] + s[2]) / 2, (s[1] + s[3]) / 2
            l = math.hypot(s[2] - s[0], s[3] - s[1])
            if l < 0.05:
                continue
            izq = (-(s[3] - s[1]) / l, (s[2] - s[0]) / l)
            mejor = None
            for b in junto:
                q = _cercano((mx, mz), (b[0], b[1]), (b[2], b[3]))
                dd = math.hypot(q[0] - mx, q[1] - mz)
                if dd < dmax and (mejor is None or dd < mejor[0]):
                    mejor = (dd, q)
            if mejor is None:
                continue
            i = 0 if (mejor[1][0] - mx) * izq[0] + (mejor[1][1] - mz) * izq[1] > 0 else 1
            r = list(c.get("r", [0, 0, 0, 0]))
            if r[i] == SIN and r[2 + i] == SIN:
                continue
            _tocar(c)
            r[i] = r[2 + i] = SIN
            c["r"] = r
            n_banq += 1

    # 3) laterales más angostas y puentes elevados
    osm = _vias_osm([x0 - 150, z0 - 150, x1 + 150, z1 + 150], cfg)
    ids_lat = set(int(x) for x in ent.get("laterales_osm", []))
    ids_pte = [int(x) for x in ent.get("puentes_osm", [])]
    ancho_lat = ent.get("laterales_ancho_m")
    ancho_pte = ent.get("puentes_ancho_m")
    por_seg = []  # (via, k, tramo)
    for wid in sorted(ids_lat | set(ids_pte)):
        v = osm.get(wid)
        if v is None:
            print("tunel_losa_entorno: AVISO, la vía %d no está en mapa/osm" % wid)
            continue
        nuevo = ancho_pte if wid in ids_pte else ancho_lat
        if nuevo:
            v["w"] = float(nuevo)
        for kk, (a, b) in enumerate(zip(v["p"], v["p"][1:])):
            for _, c in tramos:
                ok, _ = _igual(c["s"], a, b)
                if ok:
                    por_seg.append((v, kk, c))
    for v, _, c in por_seg:
        if v["id"] in ids_lat and ancho_lat and c["w"] != float(ancho_lat):
            _tocar(c)
            c["w"] = float(ancho_lat)
    n_pte = n_cr = n_arb = 0
    if ids_pte:
        nodos_pte = {desnivel.clave(*p) for w in ids_pte if w in osm for p in osm[w]["p"]}
        vias = []
        for v in osm.values():
            nv = 0
            if v["id"] in ids_pte:
                nv = max(1, desnivel.nivel_tags(v["tags"]))
            elif ent.get("rampa_dentro", True) and any(desnivel.clave(*p) in nodos_pte for p in v["p"]):
                continue  # la que sigue al puente no se vuelve rampa
            vias.append({"id": v["id"], "t": v["t"], "w": v["w"], "p": v["p"], "nv": nv})
        dcfg = dict(cfg.get("desnivel", {}))
        if ent.get("puentes_alto_m"):
            dcfg["alto_nivel_m"] = float(ent["puentes_alto_m"])
        dn = desnivel.calcular(vias, dcfg)
        for r in dn["cadenas"]:
            print("tunel_losa_entorno: puente %s nivel %s, cruza: %s" % (r["vias"], r["nv_final"], ", ".join(r["cruzan"])))
        ing = desnivel.inglete(vias, dn["dy"], dn["nv"])
        for v, kk, c in por_seg:
            if v["id"] not in ids_pte:
                continue
            datos = desnivel.datos_tramo(v, kk, dn, ing)
            _, al_reves = _igual(c["s"], v["p"][kk], v["p"][kk + 1])
            if al_reves:  # el tramo del intermedio va al revés que la vía de OSM
                print("tunel_losa_entorno: AVISO, tramo al revés de OSM (%s): sin elevar" % c["s"])
                continue
            _tocar(c)
            c["w"] = v["w"]
            for k2 in ("y", "nv", "cr", "m"):
                c.pop(k2, None)
            c.update(datos)
            n_pte += 1
        altos = [(k, h) for k, h in dn["dy"].items() if abs(h) > 0.05]
        sel = [v for v in vias if v["id"] in ids_pte]
        rej = desnivel.rejilla_franjas(desnivel.franjas(sel, dn, ing))
        for k, (_, d, _) in cuadros.items():
            for cz in list(d.get("cruces", [])):
                if any(abs(cz[0] - q[0]) < 0.3 and abs(cz[1] - q[1]) < 0.3 for q, _ in altos):
                    d["cruces"].remove(cz)
                    _quitar(d, "cruces", cz)
                    n_cr += 1
            for ar in list(d.get("arboles", [])):
                if desnivel.en_franja(rej, ar[0], ar[1], 1.5):
                    d["arboles"].remove(ar)
                    _quitar(d, "arboles", ar)
                    n_arb += 1
    cambiados = []
    for k, (ruta, d, antes) in sorted(cuadros.items()):
        if json.dumps(d, sort_keys=True) == antes:
            continue
        cambiados.append("%d_%d" % k)
        if solo_listar:
            continue
        tmp = ruta + ".tmp"
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump(d, f, ensure_ascii=False, separators=(",", ":"))
        os.replace(tmp, ruta)
    print("tunel_losa_entorno: %s: %d banquetas quitadas, %d tramos de puente, %d cruceros y %d árboles quitados"
          % (m["id"], n_banq, n_pte, n_cr, n_arb))
    print("tunel_losa_entorno: cuadros cambiados: %s" % (",".join(cambiados) or "ninguno"))
    return cambiados


def _cercano(p, a, b):
    dx, dz = b[0] - a[0], b[1] - a[1]
    l2 = dx * dx + dz * dz
    if l2 < 1e-9:
        return a
    t = max(0.0, min(1.0, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dz) / l2))
    return (a[0] + dx * t, a[1] + dz * t)
