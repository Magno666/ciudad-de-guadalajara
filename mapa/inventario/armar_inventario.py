#!/usr/bin/env python3
"""Arma el inventario de lo reconocible de la ZMG (docs/inventario_gdl.md y
mapa/inventario_gdl.json) cruzando:

- Wikipedia/Wikidata (mapa/inventario/crudo/*.json, los baja
  mapa/inventario/bajar_wikipedia.py): artículos con coordenada (P625 o la
  ficha) a < 35 km de la Catedral, y los de las categorías de cada municipio.
- OSM (mapa/inventario/osm_lugares.py sobre mapa/osm/zmg.osm.pbf): esculturas,
  fuentes, memoriales, museos, bibliotecas, parques, plazas, panteones…
  con nombre, aunque no tengan artículo; y coordenada para los artículos sin
  ella (por nombre).
- Lo que ya tiene el juego: mapa/monumentos/monumentos.json (modelo propio =
  HECHO), rotonda_estatuas.json (35 estatuas = HECHO), templos.json (templo
  paramétrico = GENÉRICO), y el intermedio de los cuadros (mapa/intermedio/:
  parques y plazas = GENÉRICO, edificios OSM = GENÉRICO «caja»). Si existe
  mapa/transporte/transporte.json (ya en master) sus parques y
  estadios cuentan como «parque con identidad».
- Correcciones a mano: mapa/inventario/curado.json (privados → genérico,
  prioridades, cómo se ve, lo que falta de ubicar).

Estado: HECHO / GENÉRICO / FALTA (≤ 8 km) / FUERA (> 8 km; el campo
`en_juego` dice igual si sale genérico allá).

Uso: python3 -I mapa/inventario/armar_inventario.py [--osm lugares.json]
"""
import argparse, glob, json, math, os, re, subprocess, sys, tempfile, unicodedata

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))   # mapa/
REPO = os.path.dirname(RAIZ)
AQUI = os.path.join(RAIZ, "inventario")
CFG = json.load(open(os.path.join(RAIZ, "config_mapa.json")))
LAT0, LON0 = CFG["origen"]["lat"], CFG["origen"]["lon"]
M_LAT = 110574.0
M_LON = 111320.0 * math.cos(math.radians(LAT0))
CUADRO = CFG["tamano_cuadro_m"]
LIMITE_PUBLICO_KM = 8.0
RADIO_KM = 35.0
ZMG = re.compile(r"guadalajara|zapopan|tlaquepaque|tonal[aá]|tlajomulco|el salto", re.I)
MUNICIPIOS_ZMG = {"Guadalajara", "Zapopan", "San Pedro Tlaquepaque", "Tonalá",
                  "Tlajomulco de Zúñiga", "El Salto"}


def a_metros(lat, lon):
    return ((lon - LON0) * M_LON, -(lat - LAT0) * M_LAT)


def norm(s):
    s = unicodedata.normalize("NFKD", s or "").encode("ascii", "ignore").decode().lower()
    return re.sub(r"[^a-z0-9 ]+", " ", s).strip()


VACIAS = set(("de del la las los el y en a al san santa santo nuestra senora jalisco guadalajara "
              "zapopan tlaquepaque tonala templo parroquia iglesia museo parque plaza jardin "
              "fuente monumento estatua statue of glorieta edificio casa calle avenida").split())


def fichas(s):
    return {w for w in norm(s).split() if len(w) > 2 and w not in VACIAS}


def parecido(a, b):
    fa, fb = fichas(a), fichas(b)
    if not fa or not fb:
        return norm(a) == norm(b)
    return len(fa & fb) / min(len(fa), len(fb))


# ------------------------------------------------------------------ categorías
CATS = [
    ("monumento", "Monumentos, esculturas y estatuas"),
    ("fuente", "Fuentes"),
    ("glorieta", "Glorietas"),
    ("plaza", "Plazas, explanadas y andadores"),
    ("parque", "Parques, bosques y jardines"),
    ("templo", "Templos y santuarios"),
    ("edificio", "Edificios públicos e históricos"),
    ("museo", "Museos y centros culturales"),
    ("teatro", "Teatros, auditorios y salas"),
    ("biblioteca", "Bibliotecas"),
    ("mercado", "Mercados"),
    ("universidad", "Universidades y escuelas icónicas"),
    ("hospital", "Hospitales"),
    ("estadio", "Estadios, arenas y deportivos"),
    ("panteon", "Panteones"),
    ("barrio", "Barrios y colonias tradicionales"),
    ("puente", "Puentes y pasos a desnivel"),
    ("arco", "Arcos y puertas"),
    ("corredor", "Calles y corredores"),
    ("ferrocarril", "Ferrocarril (Ferromex, estaciones, patios)"),
    ("naturaleza", "Barrancas, cerros, ríos y presas"),
    ("recreacion", "Zoológico, planetario y recreación"),
    ("transporte", "Terminales y otros"),
]
NOMBRE_CAT = dict(CATS)

TIPO_A_CAT = [
    (r"biblioteca|library", "biblioteca"),
    (r"fuente|fountain", "fuente"),
    (r"rotonda", "glorieta"),
    (r"estatua|escultura|monumento|obra de arte|statue|memorial|busto", "monumento"),
    (r"cementerio|panteón", "panteon"),
    (r"catedral|templo|iglesia|basílica|santuario|capilla|convento|edificio religioso|parroquia", "templo"),
    (r"museo|acuario", "museo"),
    (r"teatro|auditorio|recinto|lugar para eventos|cine", "teatro"),
    (r"mercado", "mercado"),
    (r"estadio|\barena\b|velódromo|instalación deportiva|plaza de toros|autódromo|unidad deportiva", "estadio"),
    (r"hospital|hospicio", "hospital"),
    (r"universidad|institución académica|escuela|departamento universitario|colegio", "universidad"),
    (r"zoológico|parque de atracciones|observatorio|planetario", "recreacion"),
    (r"parque|bosque|reserva|área de protección|jardín", "parque"),
    (r"plaza", "plaza"),
    (r"puente", "puente"),
    (r"calle|avenida|calzada", "corredor"),
    (r"barrio|colonia|asentamiento", "barrio"),
    (r"estación de autobús|aeropuerto|base aérea", "transporte"),
    (r"edificio de la estación|línea de tren de pasajeros", "ferrocarril"),
    (r"valle|montaña|volcán|río|lago|cascada|mirador|yacimiento", "naturaleza"),
    (r"palacio|edificio|torre|rascacielos|casa consistorial|poder judicial|parlament|construcción|hotel", "edificio"),
]
TITULO_A_CAT = [
    (r"^estatua|^statue|^equestrian statue|^busto", "monumento"),
    (r"^biblioteca", "biblioteca"), (r"^fuente|fountain", "fuente"), (r"glorieta|rotonda", "glorieta"),
    (r"^arcos?\b|^puerta\b", "arco"), (r"monumento|escultura|antimonument|^letras", "monumento"),
    (r"panteón|cementerio", "panteon"), (r"^museo|museum", "museo"),
    (r"^templo|^parroquia|^iglesia|^santuario|^capilla|^basílica|catedral|convento|sagrario", "templo"),
    (r"^teatro|auditorio|foro", "teatro"), (r"^mercado|parián|parian", "mercado"),
    (r"estadio|\barena\b|unidad deportiva|plaza de toros|velódromo|gimnasio|complejo", "estadio"),
    (r"hospital|clínica", "hospital"), (r"universi|centro universitario|preparatoria|instituto|colegio", "universidad"),
    (r"zoológico|planetario|selva|acuario", "recreacion"), (r"^parque|^bosque|^jardín|^jardin", "parque"),
    (r"^plaza|explanada|^paseo|andador", "plaza"), (r"^puente|paso a desnivel|nodo vial", "puente"),
    (r"^calle|^avenida|^calzada|^corredor", "corredor"), (r"^barrio|^colonia", "barrio"),
    (r"barranca|cerro|río|presa|cascada|laguna|salto", "naturaleza"),
    (r"estación de ferrocarril|ferrocarril|tren", "ferrocarril"),
    (r"^palacio|^edificio|^casa|^torre|^antigua|^ex ", "edificio"),
]


def cat_osm(t):
    a = t.get("amenity"); tu = t.get("tourism"); hi = t.get("historic"); le = t.get("leisure")
    if a == "library": return "biblioteca"
    if a == "fountain": return "fuente"
    if tu in ("artwork",) or hi in ("memorial", "monument", "statue") or t.get("memorial"): return "monumento"
    if a == "grave_yard" or t.get("landuse") == "cemetery" or hi == "cemetery": return "panteon"
    if a == "place_of_worship" or t.get("building") in ("cathedral", "church", "chapel"): return "templo"
    if tu in ("museum", "gallery") or a == "arts_centre": return "museo"
    if a in ("theatre",): return "teatro"
    if a == "marketplace": return "mercado"
    if le == "stadium" or t.get("building") == "stadium": return "estadio"
    if a == "hospital": return "hospital"
    if a in ("university", "college"): return "universidad"
    if tu in ("zoo", "theme_park", "aquarium") or a == "planetarium": return "recreacion"
    if le in ("park", "garden", "nature_reserve") or t.get("natural") == "wood":
        return "plaza" if re.match(r"(plaza|plazuela|explanada)\b", t.get("_nombre", ""), re.I) else "parque"
    if t.get("place") == "square": return "plaza"
    if t.get("highway") == "pedestrian" and re.match(r"(plaza|jard[ií]n|explanada|paseo|andador|plazuela)\b", t.get("_nombre", ""), re.I):
        return "plaza"
    if t.get("place") in ("neighbourhood", "quarter", "suburb"): return "barrio"
    if t.get("natural") in ("valley", "cliff", "peak", "gorge"): return "naturaleza"
    if t.get("railway") in ("station", "halt"): return "ferrocarril"
    if a in ("townhall", "courthouse", "public_building") or t.get("office") == "government" \
            or hi in ("building", "castle", "manor", "palace", "church", "monastery") \
            or t.get("building") in ("government", "public", "train_station"): return "edificio"
    if tu in ("attraction", "viewpoint"): return "edificio"
    return None


# OSM que entra aunque no tenga artículo (por categoría): radio máximo y área mínima.
OSM_SOLO = {
    "monumento": (RADIO_KM, 0), "fuente": (RADIO_KM, 0), "biblioteca": (RADIO_KM, 0),
    "museo": (RADIO_KM, 0), "teatro": (RADIO_KM, 0), "mercado": (RADIO_KM, 0),
    "panteon": (RADIO_KM, 5000), "recreacion": (RADIO_KM, 0), "plaza": (RADIO_KM, 0),
    "parque": (RADIO_KM, 30000), "estadio": (RADIO_KM, 20000),
    "naturaleza": (RADIO_KM, 0), "edificio": (12.0, 0), "templo": (LIMITE_PUBLICO_KM, 300),
}
DESCARTAR_OSM = re.compile(r"hotel|motel|airbnb|loft|bolerama|club de leones|oxxo|seven|7-eleven|"
                           r"banco|bbva|santander|walmart|soriana|liverpool|starbucks|cinépolis|cinemex|"
                           r"centro comercial|plaza comercial|outlet|galerías|^mural|graffiti|grafiti", re.I)


def limpiar_nombre(n):
    n = re.sub(r"^Equestrian statue of ", "Estatua ecuestre de ", n)
    n = re.sub(r"^Statue of ", "Estatua de ", n)
    n = re.sub(r"^Statues of ", "Estatuas de ", n)
    n = re.sub(r",? \((Centro, )?(Guadalajara|Jalisco|Zapopan|Tlaquepaque)[^)]*\)$", "", n)
    n = re.sub(r",? Guadalajara$", "", n) if n.startswith(("Estatua", "Monumento")) else n
    n = re.sub(r" \((University of Guadalajara)\)$", " (UdeG)", n)
    return n.strip()


GENERICOS = {"biblioteca", "biloteca", "edificio b", "mercado", "plaza", "auditorio", "calle 2",
             "locales comerciales", "zoologico", "museo", "fuente", "fuente central", "escultura",
             "escultura metalica", "parque", "jardin", "templo", "capilla", "pila seca", "espejo de agua"}


AFINES = [{"parque", "plaza", "recreacion", "naturaleza"}, {"templo", "edificio", "museo", "biblioteca"},
          {"monumento", "fuente", "glorieta", "arco"}, {"edificio", "museo", "teatro", "universidad", "hospital",
                                                       "biblioteca", "mercado", "estadio", "ferrocarril", "transporte"}]


def compatible(cat, o):
    """¿El objeto OSM puede ser el mismo lugar que una entrada de esta categoría?"""
    c = cat_osm(dict(o["tags"], _nombre=o["nombre"]))
    if c is None or c == cat:
        return True
    return any(cat in g and c in g for g in AFINES)


def municipio_de(x, z, munis):
    for nombre, anillos in munis:
        dentro = False
        for anillo in anillos:
            for (x1, z1), (x2, z2) in zip(anillo, anillo[1:] + anillo[:1]):
                if (z1 > z) != (z2 > z) and x < (x2 - x1) * (z - z1) / (z2 - z1 + 1e-12) + x1:
                    dentro = not dentro
        if dentro:
            return nombre
    return "fuera de la ZMG"


def punto_en(poly, x, z):
    dentro = False
    for (x1, z1), (x2, z2) in zip(poly, poly[1:] + poly[:1]):
        if (z1 > z) != (z2 > z) and x < (x2 - x1) * (z - z1) / (z2 - z1 + 1e-12) + x1:
            dentro = not dentro
    return dentro


class Intermedio:
    """Lo que ya dibuja el mapa base en cada cuadro de 250 m (parques, plazas,
    edificios OSM)."""
    def __init__(self, carpeta):
        self.carpeta = carpeta
        self.cache = {}

    def cuadro(self, i, j):
        k = (i, j)
        if k not in self.cache:
            ruta = os.path.join(self.carpeta, "c_%d_%d.json" % k)
            self.cache[k] = json.load(open(ruta)) if os.path.exists(ruta) else None
        return self.cache[k]

    def que_hay(self, x, z):
        i, j = math.floor(x / CUADRO), math.floor(z / CUADRO)
        hay = set(); alguno = False
        for di in (-1, 0, 1):
            for dj in (-1, 0, 1):
                c = self.cuadro(i + di, j + dj)
                if c is None:
                    continue
                alguno = True
                for a in c.get("areas", []):
                    if punto_en(a["p"], x, z):
                        hay.add(a["t"])
                for e in c.get("edificios", []):
                    if e.get("id") and punto_en(e["p"], x, z):
                        hay.add("edificio")
        return hay if alguno else None


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--osm", help="lugares.json de osm_lugares.py (si no, se genera)")
    ap.add_argument("--salida", default=os.path.join(RAIZ, "inventario_gdl.json"))
    ap.add_argument("--md", default=os.path.join(REPO, "docs", "inventario_gdl.md"))
    a = ap.parse_args()

    cur = json.load(open(os.path.join(AQUI, "curado.json")))
    if a.osm:
        osm = json.load(open(a.osm))
    else:
        tmp = tempfile.mktemp(suffix=".json")
        subprocess.run([sys.executable, "-I", os.path.join(AQUI, "osm_lugares.py"), "--salida", tmp], check=True)
        osm = json.load(open(tmp)); os.remove(tmp)
    osm_por_id = {o["osm"]: o for o in osm}
    osm_por_wd = {}
    for o in osm:
        if o["tags"].get("wikidata"):
            osm_por_wd.setdefault(o["tags"]["wikidata"], []).append(o)
    munis = [(m["nombre"], m["anillos"]) for m in json.load(open(os.path.join(RAIZ, "zmg_limite.json")))["municipios"]]

    # ---------------------------------------------------------- lo que tiene el juego
    mon = json.load(open(os.path.join(RAIZ, "monumentos", "monumentos.json")))["monumentos"]
    rot = json.load(open(os.path.join(RAIZ, "monumentos", "rotonda_estatuas.json")))["estatuas"]
    tem = json.load(open(os.path.join(RAIZ, "monumentos", "templos.json")))["templos"]
    hechos_osm = {}
    for m in mon:
        for oid in m.get("osm", []) + m.get("plazas_osm", []):
            hechos_osm[oid] = m["id"]
    templos_osm = {t["id"]: t for t in tem}
    trans = os.path.join(RAIZ, "transporte", "transporte.json")
    parques_id = []
    if os.path.exists(trans):
        tj = json.load(open(trans))
        parques_id = [(p["nombre"], p["poly"]) for p in tj.get("parques", [])]
        parques_id += [(e["nombre"], e["poly"]) for e in tj.get("estadios", [])]
    inter = Intermedio(os.path.join(RAIZ, "intermedio"))

    # ---------------------------------------------------------- candidatos
    ent = {}   # clave -> entrada

    def nueva(clave, **kw):
        e = ent.setdefault(clave, {"nombre": None, "categoria": None, "lat": None, "lon": None,
                                   "fuentes": [], "osm": [], "wikidata": None, "tipos": []})
        for k, v in kw.items():
            if v is not None and (e.get(k) in (None, [], "") or k in ("fuentes", "osm")):
                if isinstance(v, list):
                    e[k] = e[k] + [x for x in v if x not in e[k]]
                else:
                    e[k] = v
        return e

    excluir = set(cur["excluir_wikidata"])
    excl_tipo = re.compile(cur["excluir_tipos_regex"], re.I)
    wd_items = json.load(open(os.path.join(AQUI, "crudo", "wikidata_35km.json")))["items"]
    wd_mun = json.load(open(os.path.join(AQUI, "crudo", "wikidata_municipios.json")))["items"]
    vistos_q = set()
    for it in wd_items + [i for i in wd_mun if i["q"] not in {w["q"] for w in wd_items}]:
        q = it["q"]
        if q in vistos_q or q in excluir:
            continue
        vistos_q.add(q)
        tipos = [t for t in it["tipos"] if not re.match(r"^Q\d+$", t)]
        titulo = it.get("es") or it.get("en")
        nombre = it.get("nombre") or titulo
        if tipos and all(excl_tipo.search(t) for t in tipos):
            continue
        cat = None
        for rx, c in TITULO_A_CAT:
            if re.search(rx, nombre, re.I) or re.search(rx, titulo, re.I):
                cat = c; break
        if not cat:
            for rx, c in TIPO_A_CAT:
                if any(re.search(rx, t, re.I) for t in tipos):
                    cat = c; break
        if cat is None and not tipos:
            continue
        if cat is None:
            continue
        f = []
        if it.get("es"): f.append("https://es.wikipedia.org/wiki/" + it["es"].replace(" ", "_"))
        if it.get("en"): f.append("https://en.wikipedia.org/wiki/" + it["en"].replace(" ", "_"))
        f.append("https://www.wikidata.org/wiki/" + q)
        nueva("wd:" + q, nombre=limpiar_nombre(nombre), categoria=cat, lat=it.get("lat"), lon=it.get("lon"),
              fuentes=f, wikidata=q, tipos=tipos, coord_fuente="Wikidata P625" if it.get("lat") else None)

    # artículos de las categorías que no traía Wikidata
    rcat = os.path.join(AQUI, "crudo", "wikipedia_categorias.json")
    if os.path.exists(rcat):
        conocidos = {norm(e["fuentes"][0].rsplit("/", 1)[1].replace("_", " ")) for e in ent.values() if e["fuentes"]}
        for p in json.load(open(rcat))["paginas"]:
            if p.get("wikidata") and ("wd:" + p["wikidata"] in ent or p["wikidata"] in excluir):
                continue
            if norm(p["title"]) in conocidos or p["title"].startswith("Anexo:"):
                continue
            cat = None
            for rx, c in TITULO_A_CAT:      # solo por el título: las categorías traen personas
                if re.search(rx, p["title"], re.I):
                    cat = c; break
            if not cat or re.search(cur["excluir_titulos_regex"], p["title"], re.I):
                continue
            if p.get("lat") is not None:
                xx, zz = a_metros(p["lat"], p["lon"])
                if math.hypot(xx, zz) / 1000 > RADIO_KM:
                    continue
            elif not (ZMG.search(p["title"]) or any(ZMG.search(c) for c in p.get("cats", []))):
                continue
            url = "https://%s.wikipedia.org/wiki/%s" % (p["lang"], p["title"].replace(" ", "_"))
            nueva("wp:%s:%s" % (p["lang"], p["title"]), nombre=re.sub(r" \((Guadalajara|Jalisco|Zapopan|Tlaquepaque)[^)]*\)", "", p["title"]),
                  categoria=cat, lat=p.get("lat"), lon=p.get("lon"), fuentes=[url], wikidata=p.get("wikidata"),
                  coord_fuente="ficha de Wikipedia" if p.get("lat") else None)

    # ---------------------------------------------------------- OSM: enlazar y sumar
    usados = set()
    for clave, e in ent.items():
        cands = []
        if e["wikidata"] and e["wikidata"] in osm_por_wd:
            cands = osm_por_wd[e["wikidata"]]
        elif e["lat"] is not None:
            x, z = a_metros(e["lat"], e["lon"])
            cands = [o for o in osm if abs(o["x"] - x) < 250 and abs(o["z"] - z) < 250
                     and math.hypot(o["x"] - x, o["z"] - z) < 250 and parecido(e["nombre"], o["nombre"]) >= 0.99
                     and fichas(e["nombre"]) and compatible(e["categoria"], o)]
        else:
            cands = [o for o in osm if parecido(e["nombre"], o["nombre"]) >= 0.99 and len(fichas(e["nombre"])) >= 2
                     and o["km"] <= RADIO_KM and compatible(e["categoria"], o)]
            if cands and max(math.hypot(o["x"] - c["x"], o["z"] - c["z"]) for o in cands for c in cands) > 500:
                if all(o["tags"].get("highway") for o in cands):   # calle larga: el tramo más cercano
                    cands = [min(cands, key=lambda o: o["km"])]
                else:
                    cands = []   # nombre ambiguo (lugares distintos con el mismo nombre): no se adivina
            if cands:
                e["coord_fuente"] = "OSM por nombre"
        for o in cands:
            e["osm"] = e["osm"] + [o["osm"]] if o["osm"] not in e["osm"] else e["osm"]
            usados.add(o["osm"])
        if e["lat"] is None and cands:
            o = max(cands, key=lambda o: o["area_m2"])
            e["lat"], e["lon"] = o["lat"], o["lon"]

    for o in osm:
        if o["osm"] in usados:
            continue
        cat = cat_osm(dict(o["tags"], _nombre=o["nombre"]))
        if cat is None or cat not in OSM_SOLO or DESCARTAR_OSM.search(o["nombre"]):
            continue
        if norm(o["nombre"]) in GENERICOS or not fichas(o["nombre"]) and len(norm(o["nombre"])) < 4:
            continue
        if o["tags"].get("tourism") == "gallery" and not o["tags"].get("wikidata"):
            continue
        if cat == "mercado" and not re.search(r"mercado|tianguis|pari[aá]n|abastos", o["nombre"], re.I):
            continue
        rmax, amin = OSM_SOLO[cat]
        chico_con_nombre = cat in ("parque", "plaza") and o["km"] <= LIMITE_PUBLICO_KM and o["area_m2"] >= 1000 and \
            re.match(r"(jard[ií]n|plaza|plazuela|explanada)\b", o["nombre"], re.I)
        if o["km"] > rmax or (amin and o["area_m2"] < amin and not chico_con_nombre):
            continue
        if cat == "edificio" and not (o["tags"].get("historic") or o["tags"].get("heritage")
                                      or o["tags"].get("tourism") == "attraction"
                                      or o["tags"].get("amenity") in ("townhall", "courthouse")):
            continue
        if cat == "plaza" and o["area_m2"] < 1500:
            continue
        if cat == "universidad":
            continue
        # junta con una entrada cercana del mismo nombre
        junto = None
        for e in ent.values():
            if e["lat"] is None:
                continue
            x, z = a_metros(e["lat"], e["lon"])
            d = math.hypot(o["x"] - x, o["z"] - z)
            if compatible(e["categoria"], o) and ((d < 150 and parecido(e["nombre"], o["nombre"]) >= 0.6) or
                                                  (d < 400 and norm(e["nombre"]) == norm(o["nombre"]))):
                junto = e; break
        if junto:
            junto["osm"].append(o["osm"]); continue
        nueva("osm:" + o["osm"], nombre=limpiar_nombre(o["nombre"]), categoria=cat, lat=o["lat"], lon=o["lon"],
              fuentes=["https://www.openstreetmap.org/" + o["osm"]], osm=[o["osm"]],
              wikidata=o["tags"].get("wikidata"), coord_fuente="OSM", area_m2=o["area_m2"])

    # barrios tradicionales (curado.json): place=* de OSM con ese nombre
    for b in cur.get("barrios", []):
        b, _, qfijo = b.partition("|")
        if any(norm(e["nombre"]) == norm(b) or norm(e["nombre"]).startswith(norm(b) + " ") for e in ent.values()
               if e["categoria"] == "barrio"):
            continue
        nb = norm(b)
        os_ = [o for o in osm if o["tags"].get("place") in ("neighbourhood", "quarter", "suburb", "village", "town", "city")
               and norm(o["nombre"]) in (nb, "colonia " + nb, "barrio de " + nb, "barrio " + nb) and o["km"] <= RADIO_KM]
        wd = [i for i in wd_items if i.get("lat") is not None and (i["q"] == qfijo or not qfijo and
              norm(i.get("nombre") or "") in (nb, nb + " jalisco"))]
        if not os_ and not wd:
            os_ = [o for o in osm if o["tags"].get("place") in ("neighbourhood", "quarter", "suburb")
                   and norm(o["nombre"]).startswith(nb + " ") and o["km"] <= RADIO_KM]
        if wd:
            i = min(wd, key=lambda i: len(i["tipos"]))
            nueva("wd:" + i["q"], nombre=b, categoria="barrio", lat=i["lat"], lon=i["lon"],
                  fuentes=[u for u in ("https://es.wikipedia.org/wiki/" + (i["es"] or "").replace(" ", "_") if i["es"] else None,
                                       "https://www.wikidata.org/wiki/" + i["q"]) if u],
                  wikidata=i["q"], coord_fuente="Wikidata P625")
        elif os_:
            o = max(os_, key=lambda o: (o["area_m2"], -o["km"]))
            nueva("osm:" + o["osm"], nombre=b, categoria="barrio", lat=o["lat"], lon=o["lon"],
                  fuentes=["https://www.openstreetmap.org/" + o["osm"]], osm=[o["osm"]], coord_fuente="OSM")
        else:
            nueva("man:" + b, nombre=b, categoria="barrio", fuentes=[])

    # barrios que OSM no tiene como place=*: la colonia del intermedio (zona por celda de 50 m)
    faltan = {norm(e["nombre"]): k for k, e in ent.items() if k.startswith("man:") and e["categoria"] == "barrio"}
    if faltan:
        acum = {}
        for ruta in glob.glob(os.path.join(RAIZ, "intermedio", "c_*.json")):
            m = re.search(r"c_(-?\d+)_(-?\d+)\.json$", ruta)
            txt = open(ruta, encoding="utf-8").read()
            k0 = txt.find('"zona"')
            if k0 < 0:
                continue
            try:
                zona = json.loads(txt[k0 + 7:txt.find("}", k0) + 1])
            except ValueError:
                continue
            idx = [i for i, n in enumerate(zona.get("nombres", [])) if norm(n[0]) in faltan
                   or norm(n[0]).replace("colonia ", "") in faltan]
            if not idx:
                continue
            paso = zona["paso"]; lado = int(CUADRO / paso)
            ci, cj = int(m.group(1)), int(m.group(2))
            for c, v in enumerate(zona["celdas"]):
                if v in idx:
                    n = norm(zona["nombres"][v][0]).replace("colonia ", "")
                    x = ci * CUADRO + (c % lado + 0.5) * paso; z = cj * CUADRO + (c // lado + 0.5) * paso
                    ac = acum.setdefault((n, zona["nombres"][v][2]), [0, 0.0, 0.0])
                    ac[0] += 1; ac[1] += x; ac[2] += z
        for nb, k in faltan.items():
            cands = [(mun, ac) for (n, mun), ac in acum.items() if n == nb]
            if not cands:
                continue
            mun, ac = max(cands, key=lambda c: c[1][0])   # la colonia más grande con ese nombre
            x, z = ac[1] / ac[0], ac[2] / ac[0]
            e = ent[k]
            e["lat"], e["lon"] = LAT0 - z / M_LAT, LON0 + x / M_LON
            e["coord_fuente"] = "colonia del intermedio del mapa (%s, %d celdas de 50 m)" % (mun, ac[0])
            e["fuentes"] = e["fuentes"] or ["mapa/intermedio (zona)"]

    # conjuntos: 6+ esculturas OSM sin artículo a < 150 m una de otra → una sola fila
    solos = [k for k, e in ent.items() if k.startswith("osm:") and e["categoria"] == "monumento"]
    hechos = set()
    for k in solos:
        if k in hechos or k not in ent:
            continue
        e = ent[k]; x, z = a_metros(e["lat"], e["lon"])
        grupo = [j for j in solos if j not in hechos and j in ent and
                 math.hypot(*(a - b for a, b in zip(a_metros(ent[j]["lat"], ent[j]["lon"]), (x, z)))) < 150]
        if len(grupo) < 6:
            continue
        hechos.update(grupo)
        cx = sum(a_metros(ent[j]["lat"], ent[j]["lon"])[0] for j in grupo) / len(grupo)
        cz = sum(a_metros(ent[j]["lat"], ent[j]["lon"])[1] for j in grupo) / len(grupo)
        cerca = min((o for o in osm if (o["tags"].get("leisure") in ("park", "garden") or o["tags"].get("place") == "square"
                                         or o["tags"].get("highway") == "pedestrian") and o["area_m2"] > 0),
                    key=lambda o: math.hypot(o["x"] - cx, o["z"] - cz))
        nombres = sorted(ent[j]["nombre"] for j in grupo)
        lat = LAT0 - cz / M_LAT; lon = LON0 + cx / M_LON
        c = nueva("grupo:" + k, nombre="Conjunto de %d esculturas · %s" % (len(grupo), cerca["nombre"]),
                  categoria="monumento", lat=lat, lon=lon, fuentes=[ent[j]["fuentes"][0] for j in grupo],
                  osm=[o for j in grupo for o in ent[j]["osm"]], coord_fuente="OSM (centro del conjunto)")
        c["nota"] = ", ".join(nombres)
        for j in grupo:
            ent.pop(j)

    # manuales (curado.json: lo que se pidió y no sale solo)
    for m in cur.get("manuales", []):
        e = nueva("man:" + m["nombre"], nombre=m["nombre"], categoria=m["categoria"], lat=m.get("lat"),
                  lon=m.get("lon"), fuentes=m.get("fuentes", []), osm=m.get("osm", []),
                  coord_fuente=m.get("coord_fuente"))
        if m.get("linea_ferrocarril") and e["lat"] is None:
            fc = json.load(open(os.path.join(RAIZ, "transporte", "ferrocarril.json")))
            pts = [pt for v in fc["vias"] if v["linea"] == m["linea_ferrocarril"] and v["uso"] == "troncal" for pt in v["p"]]
            if pts:
                pt = min(pts, key=lambda pt: math.hypot(*pt))
                e["lat"], e["lon"] = LAT0 - pt[1] / M_LAT, LON0 + pt[0] / M_LON
                e["coord_fuente"] = "OSM (punto de la línea más cercano a la Catedral)"
        if m.get("osm") and e["lat"] is None:
            fc = json.load(open(os.path.join(RAIZ, "transporte", "ferrocarril.json")))
            est = next((x for x in fc["estaciones"] if x["osm"] == m["osm"][0]), None)
            if est:
                e["lat"], e["lon"] = LAT0 - est["pos"][1] / M_LAT, LON0 + est["pos"][0] / M_LON
                e["coord_fuente"] = "OSM"
        if m.get("osm") and e["lat"] is None and m["osm"][0] in osm_por_id:
            o = osm_por_id[m["osm"][0]]; e["lat"], e["lon"] = o["lat"], o["lon"]; e["coord_fuente"] = "OSM"
        if m.get("nota"):
            e["nota"] = m["nota"]

    # ---------------------------------------------------------- curado: renombres, fusiones
    fusion = cur.get("fusionar", {})
    for dst, srcs in fusion.items():
        if dst not in ent:
            continue
        for s in srcs:
            if s in ent:
                d = ent[dst]; o = ent.pop(s)
                d["fuentes"] += [f for f in o["fuentes"] if f not in d["fuentes"]]
                d["osm"] += [f for f in o["osm"] if f not in d["osm"]]
                if d["lat"] is None:
                    d["lat"], d["lon"], d["coord_fuente"] = o["lat"], o["lon"], o.get("coord_fuente")
    for clave in cur.get("quitar", []):
        ent.pop(clave, None)
    for clave, oid in cur.get("ubicar", {}).items():   # artículo sin coordenada → objeto OSM elegido a mano
        if clave in ent and oid in osm_por_id:
            e = ent[clave]; o = osm_por_id[oid]
            e["lat"], e["lon"], e["coord_fuente"] = o["lat"], o["lon"], "OSM (%s, elegido a mano)" % oid
            if oid not in e["osm"]:
                e["osm"].append(oid)

    # ---------------------------------------------------------- estado, prioridad
    privados = cur["privados"]
    prio = cur["prioridad"]
    como = cur.get("como_se_ve", {})
    hecho_man = cur.get("hecho", {})
    cat_man = cur.get("categoria", {})
    nombre_man = cur.get("nombre", {})
    rot_n = [norm(r["nombre"]) for r in rot]
    sal = []
    for clave, e in ent.items():
        if clave in cat_man:
            e["categoria"] = cat_man[clave]
        if clave in nombre_man:
            e["nombre"] = nombre_man[clave]
        r = {"id": clave, "nombre": e["nombre"], "categoria": e["categoria"],
             "categoria_nombre": NOMBRE_CAT[e["categoria"]]}
        if clave in privados or (e["wikidata"] and e["wikidata"] in privados):
            r["nombre_real"] = e["nombre"]
            r["nombre"] = privados.get(clave) or privados[e["wikidata"]]
            r["privado"] = True
        if e["lat"] is None:
            r.update(lat=None, lon=None, x=None, z=None, km=None, municipio=None, estado="SIN UBICAR",
                     en_juego="sin ubicar")
        else:
            x, z = a_metros(e["lat"], e["lon"])
            km = math.hypot(x, z) / 1000
            r.update(lat=round(e["lat"], 6), lon=round(e["lon"], 6), x=round(x, 1), z=round(z, 1),
                     km=round(km, 2), municipio=municipio_de(x, z, munis), coord=e.get("coord_fuente"))
            en_juego, modelo = "falta", None
            for oid in e["osm"]:
                if oid in hechos_osm:
                    modelo = hechos_osm[oid]
            if clave in hecho_man:
                modelo = hecho_man[clave]
            if not modelo:
                for m in mon:
                    if math.hypot(m["x"] - x, m["z"] - z) < max(60, m.get("radio_nombre_m", 30)) and \
                            (parecido(m["nombre"], e["nombre"]) >= 0.5):
                        modelo = m["id"]; break
            if not modelo and e["categoria"] == "monumento" and km < 0.25:
                nn = norm(e["nombre"])
                for rn in rot_n:
                    if fichas(rn) and len(fichas(rn) & fichas(nn)) >= min(2, len(fichas(rn)), len(fichas(nn))):
                        modelo = "rotonda"; break
            if modelo:
                en_juego = "HECHO (modelo `%s`)" % modelo
            else:
                tp = next((templos_osm[o] for o in e["osm"] if o in templos_osm), None)
                if not tp and e["categoria"] == "templo":
                    tp = next((t for t in tem if math.hypot(t["x"] - x, t["z"] - z) < 45), None)
                if tp:
                    en_juego = "GENÉRICO (templo paramétrico)"
                elif e["categoria"] in ("monumento", "fuente", "glorieta", "arco", "puente"):
                    en_juego = "falta"
                elif e["categoria"] == "ferrocarril" and clave.startswith("man:"):
                    en_juego = "falta (el mapa no dibuja vías de Ferromex)"
                elif e["categoria"] == "barrio":
                    en_juego = "GENÉRICO (calles y casas del mapa)"
                elif e["categoria"] in ("parque", "plaza", "panteon") and any(
                        o in osm_por_id and (osm_por_id[o]["tags"].get("leisure") in ("park", "garden")
                                             or osm_por_id[o]["tags"].get("place") == "square"
                                             or osm_por_id[o]["tags"].get("natural") == "wood")
                        and osm_por_id[o]["area_m2"] > 0 for o in e["osm"]):
                    pid = next((n for n, poly in parques_id if punto_en(poly, x, z)), None)
                    en_juego = ("GENÉRICO (parque con identidad, transporte.json: %s)" % pid) if pid \
                        else "GENÉRICO (%s del mapa)" % ("plaza" if e["categoria"] == "plaza" else "parque")
                else:
                    pid = next((n for n, poly in parques_id if punto_en(poly, x, z)), None)
                    hay = inter.que_hay(x, z)
                    if pid:
                        en_juego = "GENÉRICO (parque o estadio con identidad, transporte.json: %s)" % pid
                    elif hay is None:
                        en_juego = "sin cuadro"
                    elif e["categoria"] in ("parque", "plaza", "panteon", "recreacion", "naturaleza") and (hay & {"parque", "plaza"}):
                        en_juego = "GENÉRICO (%s del mapa)" % ("plaza" if "plaza" in hay else "parque")
                    elif "edificio" in hay:
                        en_juego = "GENÉRICO (caja OSM)"
                    elif hay & {"parque", "plaza"}:
                        en_juego = "GENÉRICO (%s del mapa, sin edificio)" % ("plaza" if "plaza" in hay else "parque")
                    elif e["categoria"] in ("corredor", "barrio", "puente", "ferrocarril"):
                        en_juego = "GENÉRICO (calles/vías del mapa)"
            r["en_juego"] = en_juego
            if en_juego.startswith("HECHO"):
                r["estado"] = "HECHO"
            elif km > LIMITE_PUBLICO_KM:
                r["estado"] = "FUERA"
            elif en_juego.startswith("GENÉRICO"):
                r["estado"] = "GENÉRICO"
            else:
                r["estado"] = "FALTA"
        p = prio.get(clave) or (prio.get(e["wikidata"]) if e["wikidata"] else None)
        if p is None:
            tiene_wp = any("wikipedia.org" in f for f in e["fuentes"])
            if r.get("privado"):
                p = 3
            elif tiene_wp and r["categoria"] not in ("barrio", "universidad", "hospital", "transporte"):
                p = 2
            elif r["categoria"] in ("fuente", "monumento", "biblioteca", "museo", "teatro", "mercado") \
                    and r.get("km") is not None and r["km"] < 1.5:
                p = 2
            else:
                p = 3
        r["prioridad"] = p
        if clave in como:
            r["como_se_ve"] = como[clave]
        if e.get("nota"):
            r["nota"] = e["nota"]
        r["osm"] = e["osm"]
        r["wikidata"] = e["wikidata"]
        r["fuentes"] = e["fuentes"]
        sal.append(r)

    orden_cat = [c for c, _ in CATS]
    sal.sort(key=lambda r: (orden_cat.index(r["categoria"]), r["prioridad"], r["km"] if r["km"] is not None else 999))
    resumen = {}
    for r in sal:
        resumen[r["estado"]] = resumen.get(r["estado"], 0) + 1
    out = {"_nota": "Inventario de lo reconocible de la ZMG cruzado con el juego. Lo arma "
                    "mapa/inventario/armar_inventario.py; ver docs/inventario_gdl.md. Fuentes: Wikipedia "
                    "(CC BY-SA), Wikidata (CC0), OpenStreetMap (© colaboradores de OpenStreetMap, ODbL). "
                    "x/z en metros locales (origen = Catedral, +Z = sur); km = distancia a la Catedral.",
           "resumen": resumen, "categorias": dict(CATS), "lugares": sal}
    json.dump(out, open(a.salida, "w"), ensure_ascii=False, indent=1)
    escribir_md(out, a.md, cur)
    print(json.dumps(resumen, ensure_ascii=False), len(sal), "lugares")


def celda(s):
    return str(s if s is not None else "—").replace("|", "/").replace("\n", " ")


def escribir_md(out, ruta, cur):
    L = out["lugares"]
    md = []
    md.append(open(os.path.join(AQUI, "encabezado.md")).read().rstrip() + "\n")
    # resumen por estado y categoría
    estados = ["HECHO", "GENÉRICO", "FALTA", "FUERA", "SIN UBICAR"]
    md.append("## Resumen\n")
    md.append("| Categoría | " + " | ".join(estados) + " | Total |")
    md.append("|---|" + "---|" * (len(estados) + 1))
    for c, n in out["categorias"].items():
        fila = [sum(1 for r in L if r["categoria"] == c and r["estado"] == s) for s in estados]
        if sum(fila):
            md.append("| %s | %s | %d |" % (n, " | ".join(map(str, fila)), sum(fila)))
    tot = [sum(1 for r in L if r["estado"] == s) for s in estados]
    md.append("| **Total** | %s | **%d** |\n" % (" | ".join("**%d**" % t for t in tot), sum(tot)))

    top = [r for r in L if r["prioridad"] in (1, 2) and r["km"] is not None and r["km"] <= LIMITE_PUBLICO_KM
           and (r["estado"] == "FALTA" or r["en_juego"] == "GENÉRICO (caja OSM)" or r["id"] in cur.get("top_extra", []))
           and r["id"] not in cur.get("top_quitar", [])]
    top.sort(key=lambda r: (r["prioridad"], 0 if r.get("como_se_ve") else 1, r["km"]))
    top = top[:40]
    md.append("## TOP 40 por modelar (prioridad 1 y 2, dentro de 8 km)\n")
    md.append("FALTA = no sale nada; «caja OSM» = sale como edificio genérico de OSM "
              "(no se reconoce). Orden: prioridad, luego distancia a la Catedral.\n")
    md.append("| # | Lugar | Categoría | lat, lon | km | P | En el juego | Cómo se ve |")
    md.append("|---|---|---|---|---|---|---|---|")
    for k, r in enumerate(top, 1):
        md.append("| %d | %s | %s | %.5f, %.5f | %.1f | %d | %s | %s |" % (
            k, celda(r["nombre"]), r["categoria"], r["lat"], r["lon"], r["km"], r["prioridad"],
            celda(r["en_juego"]), celda(r.get("como_se_ve", "—"))))
    md.append("")
    md.append(open(os.path.join(AQUI, "ferrocarril.md")).read().rstrip() + "\n")
    fc = os.path.join(RAIZ, "transporte", "ferrocarril.json")
    if os.path.exists(fc):
        f = json.load(open(fc))
        md.append("Resumen de vías (metros de vía; `m_8km` = de las vías que tocan los 8 km):\n")
        md.append("| Uso | Vías | m | m ≤ 8 km |")
        md.append("|---|---|---|---|")
        for u, v in sorted(f["resumen"].items(), key=lambda kv: -kv[1]["m"]):
            md.append("| %s | %d | %d | %d |" % (u, v["vias"], v["m"], v["m_8km"]))
        md.append("")
        grupos = {}
        for c in f["cruces"]:
            if c["highway"].split("_")[0] in ("motorway", "trunk", "primary", "secondary", "tertiary"):
                g = grupos.setdefault((c["calle"] or "(sin nombre)", c["tipo"]), [])
                g.append(c)
        md.append("Cruces de vía con calles grandes (agrupados por calle y tipo; `a_nivel` = "
                  "plumas/cruce; `calle_abajo` = paso inferior; `puente_calle` = la calle pasa "
                  "por arriba; `puente_tren` = la vía pasa por arriba):\n")
        md.append("| Calle | Tipo | Cruces | km mín. | x, z (el más cercano) | Uso de la vía |")
        md.append("|---|---|---|---|---|---|")
        for (calle, tipo), g in sorted(grupos.items(), key=lambda kv: min(c["km"] for c in kv[1])):
            c0 = min(g, key=lambda c: c["km"])
            md.append("| %s | %s | %d | %.1f | %.0f, %.0f | %s |" % (
                celda(calle), tipo, len(g), c0["km"], c0["pos"][0], c0["pos"][1],
                ", ".join(sorted({c["uso_via"] for c in g}))))
        md.append("")
    md.append("## Inventario por categoría\n")
    md.append("Columnas: nombre real (o genérico si es privado), municipio, coordenadas, km a la "
              "Catedral, estado, prioridad (P), qué sale hoy en el juego y fuente. "
              "Las filas «SIN UBICAR» no tienen coordenada verificable (no se inventó).\n")
    for c, n in out["categorias"].items():
        filas = [r for r in L if r["categoria"] == c]
        if not filas:
            continue
        md.append("### %s (%d)\n" % (n, len(filas)))
        md.append("| Lugar | Municipio | lat, lon | km | Estado | P | En el juego | Fuente |")
        md.append("|---|---|---|---|---|---|---|---|")
        for r in filas:
            f = r["fuentes"][0] if r["fuentes"] else ""
            corta = re.sub(r"^https?://(www\.)?", "", f)
            corta = corta if len(corta) < 60 else corta[:57] + "…"
            nombre = r["nombre"] + (" *(privado: genérico)*" if r.get("privado") else "")
            md.append("| %s | %s | %s | %s | %s | %d | %s | [%s](%s) |" % (
                celda(nombre), celda(r["municipio"]),
                "%.5f, %.5f" % (r["lat"], r["lon"]) if r["lat"] is not None else "sin ubicar",
                "%.1f" % r["km"] if r["km"] is not None else "—", r["estado"], r["prioridad"],
                celda(r["en_juego"]), celda(corta), f.replace(")", "%29").replace("(", "%28")))
        md.append("")
    open(ruta, "w").write("\n".join(md) + "\n")


main()
