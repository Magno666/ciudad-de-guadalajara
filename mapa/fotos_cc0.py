#!/usr/bin/env python3
"""Baja las fotos CC0 de texturas (Poly Haven y ambientCG) y las deja reducidas en
recursos/fotos_cc0/ para mapa/generar_texturas.py.

Uso:  python3 -I mapa/fotos_cc0.py [--desde CARPETA]
  Sin --desde baja cada material (1K, JPG: color, normal OpenGL y rugosidad) a una
  carpeta temporal nueva y vacía; con --desde usa lo ya bajado (CARPETA/<id>/...).
Escribe, por material, <id>_diff_512.jpg, <id>_nor_gl_512.jpg y <id>_rough_512.jpg
(512 px; la reducción es periódica: siguen repitiéndose sin costura). Solo se usa
Pillow; no se ejecuta nada de lo bajado (los zip de ambientCG solo se leen).

Licencias: Poly Haven https://polyhaven.com/license y ambientCG
https://docs.ambientcg.com/license/ — ambas CC0 1.0. Créditos en
recursos/fotos_cc0/LEEME.md y recursos/CREDITOS.md.
"""
import io, json, os, re, sys, tempfile, urllib.request, zipfile
from PIL import Image

AQUI = os.path.dirname(os.path.abspath(__file__))
DESTINO = os.path.join(AQUI, "..", "recursos", "fotos_cc0")
UA = {"User-Agent": "karavun-build/0.1"}
LADO = 512

# id -> fuente ("ph" = Poly Haven, "acg" = ambientCG). Qué casilla usa cada uno: ver
# FOTOS y SUELOS en mapa/generar_texturas.py.
MATERIALES = {
    "asphalt_04": "ph", "concrete_pavement": "ph", "red_sandstone_pavement": "ph",
    "painted_plaster_wall": "ph", "dirty_concrete": "ph", "leafy_grass": "ph",
    "damaged_concrete_floor_03": "ph", "cobblestone_floor_03": "ph",
    "red_laterite_soil_stones": "ph", "gravel_road": "ph", "large_red_bricks": "ph",
    "clay_roof_tiles_02": "ph",
    "Asphalt019": "acg", "Ground037": "acg", "Rock030": "acg", "Concrete036": "acg",
}
# nombre del mapa en la carpeta bajada -> sufijo en recursos/fotos_cc0
MAPAS_PH = {"diff": "Diffuse", "nor_gl": "nor_gl", "rough": "Rough"}
MAPAS_ACG = {"diff": "Color", "nor_gl": "NormalGL", "rough": "Roughness"}


def _get(url):
    return urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=120).read()


def bajar(id_, fuente, carpeta):
    """Baja los tres mapas 1K del material a `carpeta` (nueva y vacía)."""
    os.makedirs(carpeta)
    if fuente == "ph":
        archivos = json.loads(_get(f"https://api.polyhaven.com/files/{id_}"))
        for suf, clave in MAPAS_PH.items():
            url = archivos[clave]["1k"]["jpg"]["url"]
            assert url.startswith("https://dl.polyhaven.org/"), url
            open(os.path.join(carpeta, f"{id_}_{suf}_1k.jpg"), "wb").write(_get(url))
        return
    a = json.loads(_get(f"https://ambientcg.com/api/v2/full_json?id={id_}&include=downloadData"))["foundAssets"][0]
    dl = [x for x in a["downloadFolders"]["default"]["downloadFiletypeCategories"]["zip"]["downloads"]
          if x["attribute"] == "1K-JPG"][0]
    assert dl["fullDownloadPath"].startswith("https://ambientcg.com/"), dl
    with zipfile.ZipFile(io.BytesIO(_get(dl["fullDownloadPath"]))) as zf:
        for n in zf.namelist():
            if re.fullmatch(rf"{id_}_1K-JPG_(Color|NormalGL|Roughness)\.jpg", n):  # nada de rutas raras
                open(os.path.join(carpeta, n), "wb").write(zf.read(n))


def _ruta_bajada(carpeta, id_, fuente, suf):
    if fuente == "ph":
        return os.path.join(carpeta, f"{id_}_{suf}_1k.jpg")
    return os.path.join(carpeta, f"{id_}_1K-JPG_{MAPAS_ACG[suf]}.jpg")


def reducir_periodico(img, lado):
    """Reescala una imagen que se repite sin crear costura (rellena con su propia
    repetición, reescala y recorta el centro)."""
    w, h = img.size
    m = w // 8
    grande = Image.new(img.mode, (w + 2 * m, h + 2 * m))
    for dx in (-1, 0, 1):
        for dy in (-1, 0, 1):
            grande.paste(img, (m + dx * w, m + dy * h))
    mg = round(m * lado / w)
    grande = grande.resize((lado + 2 * mg, lado + 2 * mg), Image.LANCZOS)
    return grande.crop((mg, mg, mg + lado, mg + lado))


def main():
    desde = None
    if "--desde" in sys.argv:
        desde = sys.argv[sys.argv.index("--desde") + 1]
    tmp = None if desde else tempfile.mkdtemp(prefix="karavun_fotos_")
    for id_, fuente in MATERIALES.items():
        carpeta = os.path.join(desde or tmp, id_)
        if not desde:
            bajar(id_, fuente, carpeta)
        for suf in MAPAS_PH:
            img = Image.open(_ruta_bajada(carpeta, id_, fuente, suf))
            img = img.convert("L" if suf == "rough" else "RGB")
            reducir_periodico(img, LADO).save(os.path.join(DESTINO, f"{id_}_{suf}_{LADO}.jpg"), quality=92)
        print("listo:", id_)
    if tmp:
        print("bajado en", tmp, "(se puede borrar)")


if __name__ == "__main__":
    main()
