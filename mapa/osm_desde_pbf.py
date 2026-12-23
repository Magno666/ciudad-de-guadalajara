#!/usr/bin/env python3
"""Llena la caché de tiles (mapa/osm/t_I_J.json y p_I_J.json) desde un extracto
.osm.pbf de Geofabrik, sin preguntarle nada a Overpass. Mucho más rápido para
áreas grandes (toda la ZMG en minutos en vez de horas).

Uso:
  # una vez, desde el extracto de México (Geofabrik): recorta y guarda el recorte
  python3 mapa/osm_desde_pbf.py mapa/osm/mexico-latest.osm.pbf --poligono mapa/zmg_limite.json \
      --recortar-a mapa/osm/zmg.osm.pbf
  # después (sin red, poca RAM): desde el recorte
  python3 mapa/osm_desde_pbf.py mapa/osm/zmg.osm.pbf --poligono mapa/zmg_limite.json [--solo-faltantes]

Necesita osmium-tool (apt-get install osmium-tool). Pasos:
1. (--recortar-a) osmium extract al rectángulo de los tiles de la región + 3 km.
2. osmium add-locations-to-ways a OPL; aquí se filtra con las mismas reglas que
   las consultas de Overpass de importar_osm.py (way building/highway/leisure/
   landuse/place=square; nwr shop/amenity/craft).
3. Se lee el OPL en flujo y cada elemento se reparte a los tiles que toca su
   caja (como el bbox de Overpass), en el mismo JSON que da Overpass
   ("out tags geom" para t_*, "out tags center" para p_*).

Datos © colaboradores de OpenStreetMap, licencia ODbL.
"""
import argparse, json, math, os, re, shutil, subprocess, sys, tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import importar_osm as imp  # noqa: E402

TILE = imp.TILE
AMENITY = {"restaurant", "fast_food", "pharmacy", "cafe", "ice_cream", "veterinary", "doctors", "clinic",
           "dentist", "internet_cafe"}
CRAFT = {"locksmith", "tailor", "shoemaker"}


def es_t(tags):
    return ("building" in tags or "highway" in tags
            or tags.get("leisure") in ("park", "garden", "pitch", "playground")
            or tags.get("landuse") in ("grass", "recreation_ground", "village_green")
            or tags.get("place") == "square")


def es_p(tags):
    return "shop" in tags or tags.get("amenity") in AMENITY or tags.get("craft") in CRAFT


def _des(s):
    """Quita el escape de OPL (%XXXX% = carácter Unicode)."""
    return re.sub(r"%([0-9a-fA-F]+)%", lambda m: chr(int(m.group(1), 16)), s)


def leer_tags(campo):
    tags = {}
    if campo:
        for kv in campo.split(","):
            k, _, v = kv.partition("=")
            tags[_des(k)] = _des(v)
    return tags


def tiles_de_caja(minlat, minlon, maxlat, maxlon):
    x0, z1 = imp.a_metros(minlat, minlon)  # minlat -> z mayor (sur)
    x1, z0 = imp.a_metros(maxlat, maxlon)
    for i in range(math.floor(x0 / TILE), math.floor(x1 / TILE) + 1):
        for j in range(math.floor(z0 / TILE), math.floor(z1 / TILE) + 1):
            yield i, j


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("pbf", help="extracto .osm.pbf (el de México con --recortar-a, o el recorte ya hecho)")
    ap.add_argument("--recortar-a", default=None, help="recortar primero el extracto a la región + 3 km y guardarlo aquí")
    ap.add_argument("--radio-km", type=float, default=None)
    ap.add_argument("--poligono", default=None)
    ap.add_argument("--solo-faltantes", action="store_true", help="no reescribir tiles que ya están en la caché")
    ap.add_argument("--tiles", default=None, help="solo estos tiles (I,J;I,J) — para pruebas")
    ap.add_argument("--destino", default=os.path.join(imp.RAIZ, "osm"))
    a = ap.parse_args()
    region = imp.Region(a.radio_km * 1000 if a.radio_km else None, os.path.abspath(a.poligono) if a.poligono else None)
    tiles = region.tiles()
    if a.tiles:
        tiles = [tuple(int(v) for v in t.split(",")) for t in a.tiles.split(";")]
    quiero = set(tiles)
    print(f"{len(tiles)} tiles", flush=True)

    # rectángulo (lat/lon) de todos los tiles, con 3 km de margen (vías que salen)
    xs = [i * TILE for i, _ in tiles] + [(i + 1) * TILE for i, _ in tiles]
    zs = [j * TILE for _, j in tiles] + [(j + 1) * TILE for _, j in tiles]
    lat_n, lon_o = imp.a_latlon(min(xs) - 3000, min(zs) - 3000)
    lat_s, lon_e = imp.a_latlon(max(xs) + 3000, max(zs) + 3000)
    caja = f"{lon_o},{lat_s},{lon_e},{lat_n}"

    tmp = tempfile.mkdtemp(prefix="tmp_pbf_", dir=os.path.join(imp.RAIZ, "osm"))  # en disco, no en /tmp
    try:
        opl = os.path.join(tmp, "datos.opl")
        entrada = a.pbf
        if a.recortar_a:
            # Recortar el extracto grande (México) una sola vez: osmium usa ~2 GB de
            # RAM aquí (mapas de IDs de todo el país). Lo de abajo, sobre el
            # recorte, usa ~100 MB, así que regenerar desde el recorte es barato.
            subprocess.run(["osmium", "extract", "-b", caja, "-s", "simple", "-O", "-o", a.recortar_a, a.pbf], check=True)
            entrada = a.recortar_a
        # Coordenadas a las vías (OPL de texto); el filtro de etiquetas lo hace
        # este script (es_t/es_p, las mismas reglas que Overpass). Sobre el
        # recorte usa ~100 MB de RAM.
        subprocess.run(["osmium", "add-locations-to-ways", "--ignore-missing-nodes", "-O", "-f", "opl", "-o", opl, entrada], check=True)

        # Primero a archivos por tile (una línea JSON por elemento), así la RAM no
        # depende del tamaño del área.
        partes = os.path.join(tmp, "partes")
        os.makedirs(partes)
        abiertos = {}

        def escribir(tipo, t, el):
            k = (tipo, t)
            f = abiertos.get(k)
            if f is None:
                if len(abiertos) > 400:
                    for g in abiertos.values():
                        g.close()
                    abiertos.clear()
                f = abiertos[k] = open(os.path.join(partes, f"{tipo}_{t[0]}_{t[1]}.jsonl"), "a")
            f.write(json.dumps(el, ensure_ascii=False, separators=(",", ":")) + "\n")

        n = {"t": 0, "p": 0}
        with open(opl) as f:
            for linea in f:
                campos = {c[0]: c[1:] for c in linea.rstrip("\n").split(" ") if c}
                tipo = linea[0]
                oid = int(campos[tipo])
                tags = leer_tags(campos.get("T", ""))
                if not tags:
                    continue
                if tipo == "n":
                    if not es_p(tags) or "x" not in campos or not campos["x"]:
                        continue
                    lon, lat = float(campos["x"]), float(campos["y"])
                    el = {"type": "node", "id": oid, "lat": lat, "lon": lon, "tags": tags}
                    for t in tiles_de_caja(lat, lon, lat, lon):
                        if t in quiero:
                            escribir("p", t, el)
                            n["p"] += 1
                elif tipo == "w":
                    geo = []
                    for ref in campos.get("N", "").split(","):
                        m = re.match(r"n-?\d+x(-?[\d.]+)y(-?[\d.]+)", ref)
                        if m:
                            geo.append({"lat": float(m.group(2)), "lon": float(m.group(1))})
                    if len(geo) < 2:
                        continue
                    lats = [g["lat"] for g in geo]; lons = [g["lon"] for g in geo]
                    caja_w = (min(lats), min(lons), max(lats), max(lons))
                    ts = [t for t in tiles_de_caja(*caja_w) if t in quiero]
                    if not ts:
                        continue
                    if es_t(tags):
                        el = {"type": "way", "id": oid,
                              "bounds": {"minlat": caja_w[0], "minlon": caja_w[1], "maxlat": caja_w[2], "maxlon": caja_w[3]},
                              "geometry": geo, "tags": tags}
                        for t in ts:
                            escribir("t", t, el)
                            n["t"] += 1
                    if es_p(tags):
                        # "out center" de Overpass: el centro de la caja de la vía
                        c = {"lat": (caja_w[0] + caja_w[2]) / 2, "lon": (caja_w[1] + caja_w[3]) / 2}
                        el = {"type": "way", "id": oid, "center": c, "tags": tags}
                        for t in ts:  # como Overpass: en todos los tiles que toca la vía
                            escribir("p", t, el)
                            n["p"] += 1
                # relaciones (p. ej. un negocio dibujado como multipolígono): no van, son muy pocas
        for g in abiertos.values():
            g.close()

        escritos = saltados = 0
        for t in tiles:
            for tipo in "tp":
                ruta = imp.ruta_tile(*t, tipo) if a.destino == os.path.join(imp.RAIZ, "osm") else \
                    os.path.join(a.destino, f"{tipo}_{t[0]}_{t[1]}.json")
                if a.solo_faltantes and os.path.exists(ruta):
                    saltados += 1
                    continue
                parte = os.path.join(partes, f"{tipo}_{t[0]}_{t[1]}.jsonl")
                elems = []
                if os.path.exists(parte):
                    with open(parte) as f:
                        elems = [json.loads(l) for l in f]
                js = {"version": 0.6, "generator": "karavun osm_desde_pbf (osmium)", "elements": elems}
                os.makedirs(os.path.dirname(ruta), exist_ok=True)
                with open(ruta + ".tmp", "w") as f:
                    json.dump(js, f, ensure_ascii=False)
                os.replace(ruta + ".tmp", ruta)
                escritos += 1
        print(f"Tiles escritos: {escritos} (ya estaban: {saltados}); elementos t: {n['t']}, p: {n['p']}")
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


if __name__ == "__main__":
    main()
