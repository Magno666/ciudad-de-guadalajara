#!/usr/bin/env python3
"""Capa de negocios del DENUE (INEGI) para la ZMG.

Uso:
  python3 mapa/fuentes/denue.py bajar      # zip de Jalisco -> mapa/fuentes/denue/crudo/ (ignorado)
  python3 mapa/fuentes/denue.py procesar   # -> mapa/fuentes/denue/capa/z14_X_Y.csv + reporte

PRIVACIDAD Y MARCAS (regla firme, ver LEEME.md): de cada registro se guarda SOLO
la coordenada, el código SCIAN, el estrato de personal, el tipo de vialidad, el
piso, si es fijo/semifijo, el tipo de plaza/mercado y los datos de ZONA
(colonia, CP, municipio). NUNCA el nombre del negocio, la razón social, el
teléfono, el correo, la web ni el número exterior: muchos son personas físicas y
el juego usa fachadas genéricas sin marcas. El número exterior solo se usa,
agregado por tramo de calle, en mapa/fuentes/numeracion.py.
"""
import argparse, csv, io, json, os, shutil, sys, time, zipfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import comun

CARPETA = os.path.join(comun.AQUI, "denue")
CRUDO = os.path.join(CARPETA, "crudo")
CAPA = os.path.join(CARPETA, "capa")
C = comun.CFG["denue"]
G = comun.CFG["denue_giros"]
CAMPOS = ["lat", "lon", "scian", "estrato", "vialidad", "piso", "tipo", "cencom", "colonia", "tipo_asent", "cp", "municipio"]
ESTRATOS = {"0 a 5": 1, "6 a 10": 2, "11 a 30": 3, "31 a 50": 4, "51 a 100": 5, "101 a 250": 6, "251 y m": 7}
MINUSCULAS = {"de", "del", "la", "las", "los", "el", "y", "en"}


def ruta_zip():
    return os.path.join(CRUDO, os.path.basename(C["url"]))


def bajar():
    comun.bajar(C["url"], ruta_zip())
    print(f"DENUE: {ruta_zip()} ({os.path.getsize(ruta_zip()) / 1e6:.0f} MB)")


def leer_crudo():
    """Renglones crudos (dict) de la ZMG. Solo para procesar/numeracion: no se guardan."""
    with zipfile.ZipFile(ruta_zip()) as z:
        nombre = next(n for n in z.namelist() if n.startswith("conjunto_de_datos/") and n.endswith(".csv"))
        with z.open(nombre) as f:
            for r in csv.DictReader(io.TextIOWrapper(f, encoding="latin-1")):
                if r["CVE_MUN"] in C["municipios"]:
                    yield r


def titulo(t):
    """'NIÑOS HEROES' -> 'Niños Heroes' (los nombres de zona van en minúsculas bonitas)."""
    pal = " ".join(t.split()).lower().split(" ")
    return " ".join(p if (k and p in MINUSCULAS) else p[:1].upper() + p[1:] for k, p in enumerate(pal))


def estrato(t):
    for k, v in ESTRATOS.items():
        if t.startswith(k):
            return v
    return 0


def piso(t):
    t = t.strip().upper()
    if not t or t == "PLANTA BAJA":
        return "" if not t else "PB"
    if t.startswith("PISO "):
        return "P" + t[5:].strip()
    if t.startswith("SOTANO"):
        return "S"
    return "otro"


def limpio(r):
    """Registro crudo -> registro de la capa (sin datos de identificación)."""
    try:
        lat, lon = float(r["LATITUD"]), float(r["LONGITUD"])
    except ValueError:
        return None
    return {"lat": f"{lat:.6f}", "lon": f"{lon:.6f}", "scian": r["CODIGO_ACT"], "estrato": estrato(r["PER_OCU"]),
            "vialidad": r["TIPO_VIAL"].strip().lower() if r["TIPO_VIAL"] != "OTRO(ESPECIFIQUE)" else "",
            "piso": piso(r["EDIFICIO_E"]), "tipo": "S" if r["TIPOUNIECO"].startswith("Semi") else "F",
            "cencom": r["TIPOCENCOM"].strip(), "colonia": titulo(r["NOMB_ASENT"]),
            "tipo_asent": r["TIPO_ASENT"].strip().lower(), "cp": r["COD_POSTAL"].strip(),
            "municipio": C["municipios"][r["CVE_MUN"]]}


# ---------------------------------------------------------------- giros
def giro_de(scian, cencom=""):
    """Lista de giros (fachadas) para un código SCIAN; gana el prefijo más largo.
    Si el negocio está en un mercado o plaza, manda el tipo de plaza."""
    if cencom in G["cencom"]:
        return G["cencom"][cencom]
    for n in range(len(scian), 1, -1):
        if scian[:n] in G["scian"]:
            return G["scian"][scian[:n]]
    return None


def procesar():
    locales = set(json.load(open(os.path.join(comun.MAPA, "config_mapa.json")))["locales"]["nombres"])
    tmp = CAPA + ".nuevo"
    shutil.rmtree(tmp, ignore_errors=True)
    os.makedirs(tmp)
    por_mosaico, n = {}, 0
    con_fachada, sin_fachada, sin_giro, nombres_act = 0, {}, {}, {}
    for r in leer_crudo():
        d = limpio(r)
        if d is None or not comun.en_bbox(float(d["lat"]), float(d["lon"])):
            continue
        n += 1
        por_mosaico.setdefault(comun.mosaico(float(d["lat"]), float(d["lon"])), []).append(d)
        giros = giro_de(d["scian"], d["cencom"])
        if giros is None:
            sin_giro[d["scian"]] = sin_giro.get(d["scian"], 0) + 1
            nombres_act[d["scian"]] = r["NOMBRE_ACT"]
        elif any(g in locales for g in giros):
            con_fachada += 1
        else:
            g = giros[0]
            ent = sin_fachada.setdefault(g, {"total": 0, "scian": {}})
            ent["total"] += 1
            ent["scian"][d["scian"]] = ent["scian"].get(d["scian"], 0) + 1
            nombres_act[d["scian"]] = r["NOMBRE_ACT"]
    for (x, y), regs in sorted(por_mosaico.items()):
        regs.sort(key=lambda d: (d["lat"], d["lon"], d["scian"]))  # orden fijo (no el del archivo de INEGI)
        with open(os.path.join(tmp, comun.nombre_mosaico(x, y, "csv")), "w", newline="") as f:
            w = csv.DictWriter(f, fieldnames=CAMPOS)
            w.writeheader()
            w.writerows(regs)
    reporte = {
        "_nota": "Giros del DENUE (ZMG) sin fachada en el atlas: candidatos.",
        "total": n, "con_fachada": con_fachada,
        "sin_fachada": dict(sorted(((g, {"total": v["total"], "scian": {k: [c, nombres_act[k]] for k, c in
                                                                         sorted(v["scian"].items(), key=lambda kv: -kv[1])}})
                                    for g, v in sin_fachada.items()), key=lambda kv: -kv[1]["total"])),
        "sin_giro": {k: [v, nombres_act[k]] for k, v in sorted(sin_giro.items(), key=lambda kv: -kv[1])},
    }
    with open(os.path.join(tmp, "reporte_giros.json"), "w") as f:
        json.dump(reporte, f, ensure_ascii=False, indent=1)
    comun.escribir_indice(tmp, {
        "capa": "denue", "formato": "CSV (UTF-8, WGS84) por mosaico XYZ", "zoom": comun.ZOOM, "campos": CAMPOS,
        "registros": n, "municipios": sorted(C["municipios"].values()), "atribucion": C["atribucion"],
        "privacidad": "Sin nombre, razón social, teléfono, correo, web ni número exterior.",
        "generado": time.strftime("%Y-%m-%d"), "mosaicos": sorted(f"{x}_{y}" for x, y in por_mosaico)})
    shutil.rmtree(CAPA, ignore_errors=True)
    os.replace(tmp, CAPA)
    print(f"DENUE: {n:,} negocios en la ZMG, {len(por_mosaico)} mosaicos; con fachada {con_fachada:,}, "
          f"giro sin fachada {sum(v['total'] for v in sin_fachada.values()):,}, sin giro {sum(sin_giro.values()):,}")


# ---------------------------------------------------------------- lectura de la capa (importador)
def hay_capa():
    return os.path.exists(os.path.join(CAPA, "indice.json"))


def leer_capa(lat_min, lon_min, lat_max, lon_max):
    for x, y in comun.mosaicos_en(lat_min, lon_min, lat_max, lon_max):
        ruta = os.path.join(CAPA, comun.nombre_mosaico(x, y, "csv"))
        if os.path.exists(ruta):
            with open(ruta, newline="") as f:
                for d in csv.DictReader(f):
                    lat, lon = float(d["lat"]), float(d["lon"])
                    if lat_min <= lat <= lat_max and lon_min <= lon <= lon_max:
                        yield d


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("accion", choices=["bajar", "procesar"])
    a = ap.parse_args()
    bajar() if a.accion == "bajar" else procesar()


if __name__ == "__main__":
    main()
