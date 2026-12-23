#!/usr/bin/env python3
"""Genera las texturas de la ciudad (recursos/texturas/):
- atlas_ciudad.png: 16x8 casillas de 256 px (4096x2048), color + máscara de tinte.
- atlas_ciudad_normal.webp: el mismo acomodo con normal (G, A) y rugosidad (R).
- atlas_suelos.webp + atlas_suelos_normal.webp: 4x4 casillas de 512 px con las fotos
  de pisos, terreno, ladrillo y teja a más resolución (ver SUELOS y el shader).
Las casillas base (muros, piso, calles...) usan fotos CC0 (Poly Haven y ambientCG)
de recursos/fotos_cc0/ (ver FOTOS, mapa/fotos_cc0.py y su LEEME.md); si falta una
foto, o con KARAVUN_TEXTURAS_PROCEDURALES=1, se dibuja la versión procedural de antes.
Si existe recursos/arte_fachadas/<nombre>.png se usa en vez
de la procedural; recursos/arte_fachadas/<nombre>_mascara.png (blanco = se tiñe con el
color del edificio) es opcional. Ver recursos/arte_fachadas/LEEME.md.
Canal alfa = máscara de tinte: 255 = se pinta con el color del edificio
(muro), 0 = color propio (vidrio, metal, asfalto...).
El orden de las casillas debe coincidir con CASILLAS en generar_cuadros.gd.
"""
import os, random
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageStat

# Nombre de cada casilla, en orden (debe coincidir con CASILLAS en generar_cuadros.gd)
NOMBRES = ["ventana", "ventana_colonial", "cortina", "puerta",
           "azotea", "calle", "avenida", "banqueta",
           "pasto", "plaza", "patio", "liso",
           "asfalto"]
BASE = len(NOMBRES)
import json as _json
_CFG = _json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "config_mapa.json")))
NOMBRES += _CFG["locales"]["nombres"]  # tiendas: van después de las casillas base
import sys as _sys
_sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import fachadas_procedurales
# Casillas extra de edificios especiales (barda de escuela/fábrica, remate de templo):
# al final, después de las tiendas (mismo orden que EXTRAS en generar_cuadros.gd).
NOMBRES += fachadas_procedurales.EXTRAS
ARTE_PROPIO = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "recursos", "arte_fachadas")

T = 256
N = 16   # columnas del atlas
FILAS = 8  # 16 x 8 casillas de 256 px = 4096 x 2048 (128 lugares)
assert len(NOMBRES) <= N * FILAS, f'Demasiadas casillas ({len(NOMBRES)}); máximo {N * FILAS}'
rnd = random.Random(1234)
atlas = Image.new("RGBA", (T * N, T * FILAS), (0, 0, 0, 0))


def casilla(indice):
    img = Image.new("RGBA", (T, T))
    return img, ImageDraw.Draw(img), ((indice % N) * T, (indice // N) * T)


def grano(img, fuerza, solo_alfa=None):
    px = img.load()
    for y in range(T):
        for x in range(T):
            r, g, b, a = px[x, y]
            if solo_alfa is not None and a != solo_alfa:
                continue
            d = rnd.randint(-fuerza, fuerza)
            px[x, y] = (max(0, min(255, r + d)), max(0, min(255, g + d)), max(0, min(255, b + d)), a)


def manchas(img, n, radio, oscuro):
    """Oscurece suavemente unas zonas (desgaste), sin tocar la máscara alfa; repite sin costura."""
    capa = Image.new("L", (T, T), 0)
    d = ImageDraw.Draw(capa)
    for _ in range(n):
        x, y, r = rnd.randint(0, T), rnd.randint(0, T), rnd.randint(radio // 3, radio)
        for dx in (-T, 0, T):
            for dy in (-T, 0, T):
                d.ellipse([x + dx - r, y + dy - r, x + dx + r, y + dy + r], fill=255)
    capa = capa.filter(ImageFilter.GaussianBlur(radio / 3))
    px, m = img.load(), capa.load()
    for y in range(T):
        for x in range(T):
            f = 1.0 - m[x, y] / 255.0 * oscuro / 255.0
            r, g, b, a = px[x, y]
            px[x, y] = (int(r * f), int(g * f), int(b * f), a)


# ---- Fotos CC0 (Poly Haven y ambientCG) --------------------------------------------
# Cada material trae color, normal (convención OpenGL) y rugosidad, reducidos a 512 px
# en recursos/fotos_cc0/<id>_{diff,nor_gl,rough}_512.jpg (ver mapa/fotos_cc0.py y su
# LEEME). Cada entrada de FOTOS / SUELOS: foto, cuántas veces se repite por lado
# dentro de la casilla ("rep"), si va en gris (para que el tinte del vértice la
# coloree), brillo medio deseado (gris o RGB), desviación (contraste) deseada del
# gris, "sat" opcional (saturación) y, opcional, "plano": radio (px de una casilla de
# 256) bajo el cual se quitan las manchas grandes de la foto, para que la repetición
# no se note. "normal" escala la fuerza del relieve del mapa de normales.
USAR_FOTOS = os.environ.get("KARAVUN_TEXTURAS_PROCEDURALES", "") in ("", "0")
FOTOS_CC0 = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "recursos", "fotos_cc0")
FOTOS = {
    # aplanado pintado, ~2 m por foto -> 2x2 = bahía de 3.6 m
    "muro":     {"id": "painted_plaster_wall", "rep": 2, "gris": True, "media": 232, "desv": 4, "plano": 24, "normal": 1.6},
    # impermeabilizante/concreto de azotea (se tiñe con color_azotea), 3 m -> 4 m
    "azotea":   {"id": "dirty_concrete", "rep": 1, "gris": True, "media": 196, "desv": 7, "plano": 8},
    # asfalto, 4 m por foto -> 2x2 = 8 m (largo de raya)
    "asfalto":  {"id": "asphalt_04", "rep": 2, "gris": False, "media": (96, 95, 97), "desv": 9, "plano": 5},
    # losas de concreto de ~60x30 cm, 1.8 m -> banqueta de 2 m
    "banqueta": {"id": "concrete_pavement", "rep": 1, "gris": False, "media": (176, 172, 164), "desv": 13, "sat": 0.45},
    # pasto (en el juego lo pinta la mezcla de terreno del shader con SUELOS; esta
    # casilla queda para la silueta lejana y como respaldo)
    "pasto":    {"id": "Ground037", "rep": 2, "gris": False, "media": (98, 112, 62), "desv": 16, "sat": 0.9, "plano": 20},
    # losa de cantera, 2.15 m -> 3 m (piezas de ~70 cm, como en el Centro)
    "plaza":    {"id": "red_sandstone_pavement", "rep": 1, "gris": False, "media": (192, 168, 138), "desv": 16},
    # concreto viejo con tierra, 2 m -> 2x2 = 5 m
    "patio":    {"id": "damaged_concrete_floor_03", "rep": 2, "gris": False, "media": (152, 140, 122), "desv": 9, "sat": 0.8, "plano": 30},
}

# Atlas de SUELOS (recursos/texturas/atlas_suelos.png): 4x4 casillas de 512 px con las
# fotos a más resolución. El shader (recursos/ciudad.gdshader) los usa en vez de la
# casilla del atlas de la ciudad para pisos, terreno con relieve, ladrillo y teja; el
# orden (índice = fila * 4 + columna) debe coincidir con las constantes S_* del shader.
# "metros" = lo que cubre una repetición de la casilla en el juego (comentario).
SUELOS = [
    # 0 asfalto nuevo (calles y avenidas; el shader lo repite cada 4 m)
    ("asfalto",   {"id": "asphalt_04", "rep": 1, "gris": False, "media": (96, 95, 97), "desv": 9, "plano": 5}),
    # 1 asfalto parchado (manchones al azar sobre las calles; 4 m)
    ("parchado",  {"id": "Asphalt019", "rep": 1, "gris": False, "media": (84, 84, 86), "desv": 10, "plano": 6, "sat": 0.5}),
    # 2 banqueta: losas de concreto (casilla banqueta, 2 m)
    ("banqueta",  {"id": "concrete_pavement", "rep": 1, "gris": False, "media": (176, 172, 164), "desv": 13, "sat": 0.45}),
    # 3 cantera del Centro (plazas y calles peatonales, 3 m)
    ("cantera",   {"id": "red_sandstone_pavement", "rep": 1, "gris": False, "media": (192, 168, 138), "desv": 16}),
    # 4 patio / predio: concreto viejo con tierra (5 m)
    ("patio",     {"id": "damaged_concrete_floor_03", "rep": 2, "gris": False, "media": (152, 140, 122), "desv": 9, "sat": 0.8, "plano": 30}),
    # 5 pasto verde de temporal (4 m)
    ("pasto_verde", {"id": "Ground037", "rep": 2, "gris": False, "media": (88, 104, 60), "desv": 14, "sat": 0.75, "plano": 20}),
    # 6 pasto seco (4 m)
    ("pasto_seco", {"id": "leafy_grass", "rep": 2, "gris": False, "media": (150, 134, 88), "desv": 15, "sat": 0.85, "plano": 20}),
    # 7 tierra roja (4 m)
    ("tierra_roja", {"id": "red_laterite_soil_stones", "rep": 2, "gris": False, "media": (152, 104, 78), "desv": 12, "sat": 0.85, "plano": 24}),
    # 8 roca de barranca (5 m)
    ("roca",      {"id": "Rock030", "rep": 1, "gris": False, "media": (146, 136, 122), "desv": 24, "sat": 0.6, "normal": 1.3}),
    # 9 terracería (4 m)
    ("terraceria", {"id": "gravel_road", "rep": 2, "gris": False, "media": (160, 140, 110), "desv": 12, "plano": 24}),
    # 10 concreto de guarniciones, zócalos y postes (se tiñe; 2.5 m, proyección del shader)
    ("concreto",  {"id": "Concrete036", "rep": 1, "gris": True, "media": 200, "desv": 12, "plano": 16}),
    # 11 concreto de azotea (se tiñe con color_azotea; 4 m)
    ("azotea",    {"id": "dirty_concrete", "rep": 1, "gris": True, "media": 196, "desv": 9, "plano": 8}),
    # 12 adoquín (listo para calles empedradas; 2.4 m)
    ("adoquin",   {"id": "cobblestone_floor_03", "rep": 1, "gris": False, "media": (128, 122, 112), "desv": 22, "sat": 0.7}),
    # 13 teja (azoteas con el tinte de teja; 2x2 en 4 m)
    ("teja",      {"id": "clay_roof_tiles_02", "rep": 2, "gris": False, "media": (164, 88, 58), "desv": 26}),
    # 14 ladrillo aparente (muros con el tinte de ladrillo; 2x2 por bahía de 3.6 x 3.3 m)
    ("ladrillo",  {"id": "large_red_bricks", "rep": 2, "gris": False, "media": (166, 96, 70), "desv": 24, "normal": 1.4}),
    # 15 aplanado (respaldo/variación de muros, en gris)
    ("aplanado",  {"id": "painted_plaster_wall", "rep": 2, "gris": True, "media": 232, "desv": 5, "plano": 24}),
]
TS = 512                  # px por casilla del atlas de suelos
NS = 4                    # 4 x 4 casillas = 2048 x 2048
RS = 32                   # relleno por lado (misma fracción que el atlas de la ciudad: 1/16)
CS = TS - 2 * RS          # px útiles
_cache_fotos = {}


def _reescalar_periodico(img, lado):
    """Reescala una imagen que se repite sin crear costura: rellena con su propia
    repetición antes de reescalar y recorta el centro."""
    w, h = img.size
    m = w // 8
    grande = Image.new(img.mode, (w + 2 * m, h + 2 * m))
    for dx in (-1, 0, 1):
        for dy in (-1, 0, 1):
            grande.paste(img, (m + dx * w, m + dy * h))
    k = lado / w
    mg = round(m * k)
    grande = grande.resize((lado + 2 * mg, lado + 2 * mg), Image.LANCZOS)
    return grande.crop((mg, mg, mg + lado, mg + lado))


def _mosaico(img, rep, lado):
    una = _reescalar_periodico(img, lado // rep)
    out = Image.new(img.mode, (lado, lado))
    for i in range(rep):
        for j in range(rep):
            out.paste(una, (i * (lado // rep), j * (lado // rep)))
    return out


def _ruta_foto(id_, mapa):
    for nombre in (f"{id_}_{mapa}_512.jpg", f"{id_}_{mapa}_1k.jpg"):
        ruta = os.path.join(FOTOS_CC0, nombre)
        if os.path.exists(ruta):
            return ruta
    return None


def material(f, lado):
    """(color RGB, normal RGB, rugosidad L) de lado x lado px para la entrada `f`
    (de FOTOS o SUELOS), o None si falta la foto. Normal sin foto = plana."""
    clave = (f["id"], lado, repr(sorted(f.items())))
    if clave in _cache_fotos:
        return tuple(x.copy() for x in _cache_fotos[clave])
    ruta = _ruta_foto(f["id"], "diff")
    if ruta is None:
        return None
    img = Image.open(ruta).convert("RGB")
    if f["gris"]:
        img = img.convert("L").convert("RGB")
    elif "sat" in f:
        gris = img.convert("L").convert("RGB")
        img = Image.blend(gris, img, f["sat"])
    rep = f["rep"]
    img = _mosaico(img, rep, lado)
    if f.get("plano"):
        # quita lo de baja frecuencia (desenfoque periódico) y deja el grano fino
        r = f["plano"] * lado / T
        mosaico = Image.new("RGB", (3 * lado, 3 * lado))
        for i in range(3):
            for j in range(3):
                mosaico.paste(img, (i * lado, j * lado))
        borroso = mosaico.filter(ImageFilter.GaussianBlur(r)).crop((lado, lado, 2 * lado, 2 * lado))
        img = ImageChops.subtract(img, borroso, 1.0, 128)
    # brillo y contraste normalizados: (x - media) * k + media_deseada, por canal
    st = ImageStat.Stat(img)
    k = f["desv"] / max(1.0, ImageStat.Stat(img.convert("L")).stddev[0])
    media = f["media"] if isinstance(f["media"], tuple) else (f["media"],) * 3
    canales = [c.point(lambda x, m0=st.mean[i], m1=media[i]: max(0, min(255, round((x - m0) * k + m1))))
               for i, c in enumerate(img.split())]
    img = Image.merge("RGB", canales)
    ruta_n = _ruta_foto(f["id"], "nor_gl")
    if ruta_n:
        nor = _mosaico(Image.open(ruta_n).convert("RGB"), rep, lado)
        fuerza = f.get("normal", 1.0)
        if fuerza != 1.0:
            r_, g_, b_ = nor.split()
            ajuste = lambda v: max(1, min(255, round(128 + (v - 128) * fuerza)))
            nor = Image.merge("RGB", (r_.point(ajuste), g_.point(ajuste), b_))
    else:
        nor = Image.new("RGB", (lado, lado), (128, 128, 255))
    ruta_r = _ruta_foto(f["id"], "rough")
    rug = _mosaico(Image.open(ruta_r).convert("L"), rep, lado) if ruta_r else Image.new("L", (lado, lado), 220)
    _cache_fotos[clave] = (img, nor, rug)
    return img.copy(), nor.copy(), rug.copy()


# Capas de la casilla en construcción: (color de fondo tal como se pintó, normal,
# rugosidad). Lo que se dibuje encima (ventanas, rayas) queda con normal plana.
fondo = None
PLANA = (128, 128, 255)
RUGOSIDAD_DIBUJO = 150  # ventanas, cortinas, pintura: un poco más lisos que el muro


def foto(clave):
    """Casilla T x T (RGB) hecha con la foto CC0 de FOTOS[clave], o None si no hay.
    Deja sus capas de normal y rugosidad en `fondo`."""
    global fondo
    if not USAR_FOTOS or clave not in FOTOS:
        return None
    capas = material(FOTOS[clave], T)
    if capas is None:
        print(f"  {clave}: falta la foto {FOTOS[clave]['id']}, uso la procedural")
        return None
    print(f"  {clave}: foto CC0 {FOTOS[clave]['id']}")
    fondo = capas
    return capas[0].copy()


def base_foto(img, clave, mascara):
    """Pinta la foto de `clave` como fondo de la casilla con la máscara dada (255 = se
    tiñe, 0 = color propio). Devuelve False si no hay foto (y no toca nada)."""
    f = foto(clave)
    if f is None:
        return False
    f.putalpha(mascara)
    img.paste(f, (0, 0))
    return True


def muro(d, tono=232, img=None):
    """Fondo de pared (se tiñe). Con `img` usa el aplanado fotográfico y devuelve True."""
    global fondo
    if img is not None and FOTOS.get("muro") is not None:
        f = foto("muro")
        if f is not None:
            # misma foto, brillo ajustado al tono pedido para esa casilla
            f = f.point(lambda x: max(0, min(255, x + tono - FOTOS["muro"]["media"])))
            fondo = (f.copy(), fondo[1], fondo[2])
            f.putalpha(255)
            img.paste(f, (0, 0))
            return True
    d.rectangle([0, 0, T, T], fill=(tono, tono, tono, 255))
    return False


def vidrio(d, caja):
    x0, y0, x1, y1 = caja
    d.rectangle(caja, fill=(52, 66, 80, 0))
    d.rectangle([x0, y0, x1, y0 + (y1 - y0) // 3], fill=(84, 102, 118, 0))  # reflejo arriba
    d.line([((x0 + x1) // 2, y0), ((x0 + x1) // 2, y1)], fill=(30, 30, 32, 0), width=4)  # parteluz


RELLENO = 16                 # px de relleno envolvente por lado (evita que se mezclen casillas lejos)
CONTENIDO = T - 2 * RELLENO  # px útiles por casilla
atlas_n = Image.new("RGBA", (T * N, T * FILAS), (220, 128, 0, 128))  # normales: ver capa_normal()


def envolver(img, lado, relleno):
    """Casilla de `lado` px: el contenido (lado - 2·relleno) rodeado de su propia
    repetición (así el filtrado y los mipmaps no toman color de las vecinas)."""
    c = img.size[0]
    mosaico = Image.new(img.mode, (3 * c, 3 * c))
    for dx in range(3):
        for dy in range(3):
            mosaico.paste(img, (dx * c, dy * c))
    return mosaico.crop((c - relleno, c - relleno, c - relleno + lado, c - relleno + lado))


def capa_normal(nor, rug):
    """Empaqueta normal (RGB, OpenGL) y rugosidad (L) como lo lee el shader:
    R = rugosidad, G = normal Y, B = 0, A = normal X (DXT5 guarda bien el alfa y el
    verde; la Z se reconstruye en el shader)."""
    r_, g_, _ = nor.split()
    return Image.merge("RGBA", (rug, g_, Image.new("L", nor.size, 0), r_))


def biselar(alfa, fuerza=6):
    """Normales de un relieve hecho con la máscara (muro = alto, vidrio/cortina = hundido)."""
    h = alfa.filter(ImageFilter.GaussianBlur(1.5))
    nx = h.filter(ImageFilter.Kernel((3, 3), [1, 0, -1, 2, 0, -2, 1, 0, -1], fuerza, 128))
    ny = h.filter(ImageFilter.Kernel((3, 3), [1, 2, 1, 0, 0, 0, -1, -2, -1], fuerza, 128))
    return nx, ny


def pegar(img, pos):
    """Encoge la casilla a CONTENIDO px, la rodea con su propia repetición y arma su
    normal y rugosidad (foto de fondo donde no se dibujó nada encima; plana en lo
    dibujado, con bisel en los muros)."""
    global fondo
    indice = (pos[1] // T) * N + pos[0] // T
    nombre = NOMBRES[indice]
    original = img
    img = arte_propio_o(img, nombre)
    rgb_t = img.convert("RGB")
    alfa_t = img.getchannel("A")
    if fondo is not None and img is original:
        igual = ImageChops.difference(rgb_t, fondo[0]).convert("L").point(lambda v: 255 if v == 0 else 0)
        nor = Image.composite(fondo[1], Image.new("RGB", (T, T), PLANA), igual)
        rug = Image.composite(fondo[2], Image.new("L", (T, T), RUGOSIDAD_DIBUJO), igual)
    else:
        nor = Image.new("RGB", (T, T), PLANA)
        rug = Image.new("L", (T, T), 200)
    if indice < 4 and img is original:  # muros: marcos y ventanas con un poco de bisel
        bx, by = biselar(alfa_t)
        r_, g_, b_ = nor.split()
        nor = Image.merge("RGB", (ImageChops.add(r_, bx, 1.0, -128), ImageChops.add(g_, by, 1.0, -128), b_))
    fondo = None
    # color y máscara por separado (PIL premultiplica el alfa y ennegrecería lo transparente)
    rgb = rgb_t.resize((CONTENIDO, CONTENIDO), Image.LANCZOS)
    alfa = alfa_t.resize((CONTENIDO, CONTENIDO), Image.LANCZOS)
    chica = rgb.copy(); chica.putalpha(alfa)
    atlas.paste(envolver(chica, T, RELLENO), pos)
    n4 = capa_normal(nor, rug).resize((CONTENIDO, CONTENIDO), Image.LANCZOS)
    atlas_n.paste(envolver(n4, T, RELLENO), pos)


def arte_propio_o(img, nombre):
    """Si hay arte hecho a mano/IA para esta casilla, úsalo (con su máscara si la trae)."""
    ruta = os.path.join(ARTE_PROPIO, nombre + ".png")
    if not os.path.exists(ruta):
        return img
    arte = Image.open(ruta).convert("RGB").resize((T, T), Image.LANCZOS)
    ruta_m = os.path.join(ARTE_PROPIO, nombre + "_mascara.png")
    if os.path.exists(ruta_m):
        mascara = Image.open(ruta_m).convert("L").resize((T, T), Image.LANCZOS)
    else:
        mascara = Image.new("L", (T, T), 0)  # sin máscara: el arte se ve con sus colores
    arte.putalpha(mascara)
    print(f"  {nombre}: usando arte de recursos/arte_fachadas/")
    return arte


# 0: piso alto, ventana con marco (una bahía de ~3.5 m x 3.3 m)
img, d, pos = casilla(0)
muro(d, 232, img) or grano(img, 6)
d.rectangle([64, 52, 192, 190], fill=(205, 205, 205, 255))     # marco (se tiñe más claro)
vidrio(d, (76, 64, 180, 178))
d.rectangle([58, 190, 198, 200], fill=(190, 190, 190, 255))    # repisa
d.rectangle([0, 236, T, T], fill=(200, 200, 200, 255))         # cornisa entre pisos
pegar(img, pos)

# 1: piso alto colonial: ventana alta con balcón de herrería
img, d, pos = casilla(1)
muro(d, 236, img) or grano(img, 6)
d.rectangle([84, 30, 172, 220], fill=(200, 200, 200, 255))
vidrio(d, (94, 40, 162, 214))
d.rectangle([70, 214, 186, 222], fill=(40, 38, 36, 0))         # piso del balcón
for x in range(74, 186, 12):
    d.line([(x, 170), (x, 214)], fill=(30, 30, 30, 0), width=3)
d.line([(70, 170), (186, 170)], fill=(30, 30, 30, 0), width=4)
pegar(img, pos)

# 2: planta baja con cortina metálica de negocio
img, d, pos = casilla(2)
muro(d, 225, img) or grano(img, 6)
d.rectangle([22, 40, 234, 256], fill=(150, 152, 155, 0))
for y in range(44, 256, 9):
    d.line([(22, y), (234, y)], fill=(118, 120, 124, 0), width=3)
d.rectangle([22, 30, 234, 44], fill=(90, 92, 96, 0))           # caja de la cortina
d.rectangle([0, 0, T, 22], fill=(200, 200, 200, 255))
cortina_base = img
pegar(img, pos)

# 3: planta baja con puerta de madera y ventana con reja
img, d, pos = casilla(3)
muro(d, 228, img) or grano(img, 6)
d.rectangle([30, 60, 110, 256], fill=(96, 60, 36, 0))           # puerta
d.rectangle([38, 70, 102, 160], fill=(80, 50, 30, 0))
d.rectangle([38, 170, 102, 250], fill=(80, 50, 30, 0))
vidrio(d, (146, 70, 226, 180))
for x in range(150, 226, 14):
    d.line([(x, 70), (x, 180)], fill=(28, 28, 28, 0), width=4)
d.rectangle([0, 236, T, T], fill=(150, 150, 150, 255))          # rodapié sucio
pegar(img, pos)

# 4: azotea (impermeabilizante, se tiñe con color_azotea)
img, d, pos = casilla(4)
if not base_foto(img, "azotea", 255):
    d.rectangle([0, 0, T, T], fill=(200, 200, 200, 255)); grano(img, 14); manchas(img, 14, 40, 40)
pegar(img, pos)

# 5: calle: asfalto con orillas blancas (u = a lo ancho, v = a lo largo, 8 m)
img, d, pos = casilla(5)
if not base_foto(img, "asfalto", 0):
    d.rectangle([0, 0, T, T], fill=(58, 58, 62, 0)); grano(img, 10); manchas(img, 10, 30, 45)
# Las rayas van con alfa 255: en calles el tinte es blanco (no cambian) y el shader
# sabe que ahí hay pintura (no pone encima el asfalto fotográfico de SUELOS).
d.rectangle([6, 0, 12, T], fill=(200, 200, 195, 255)); d.rectangle([T - 12, 0, T - 6, T], fill=(200, 200, 195, 255))
pegar(img, pos)

# 6: avenida: asfalto con doble línea amarilla y carriles punteados
img, d, pos = casilla(6)
if not base_foto(img, "asfalto", 0):
    d.rectangle([0, 0, T, T], fill=(50, 50, 54, 0)); grano(img, 10); manchas(img, 10, 30, 45)
d.rectangle([121, 0, 125, T], fill=(214, 172, 40, 255)); d.rectangle([131, 0, 135, T], fill=(214, 172, 40, 255))
for x in (64, 192):
    d.rectangle([x - 2, 0, x + 2, 120], fill=(205, 205, 200, 255))
d.rectangle([4, 0, 9, T], fill=(205, 205, 200, 255)); d.rectangle([T - 9, 0, T - 4, T], fill=(205, 205, 200, 255))
pegar(img, pos)

# 7: banqueta: losetas de concreto 50 cm (la casilla = 2 m)
img, d, pos = casilla(7)
if not base_foto(img, "banqueta", 0):
    d.rectangle([0, 0, T, T], fill=(178, 174, 166, 0)); grano(img, 8); manchas(img, 8, 30, 35)
    for k in range(0, T, 64):
        d.line([(k, 0), (k, T)], fill=(140, 136, 130, 0), width=2); d.line([(0, k), (T, k)], fill=(140, 136, 130, 0), width=2)
pegar(img, pos)

# 8: pasto
img, d, pos = casilla(8)
if not base_foto(img, "pasto", 0):
    d.rectangle([0, 0, T, T], fill=(74, 118, 52, 0)); grano(img, 20); manchas(img, 16, 36, 50)
pegar(img, pos)

# 9: plaza: piso de cantera
img, d, pos = casilla(9)
if not base_foto(img, "plaza", 0):
    d.rectangle([0, 0, T, T], fill=(196, 172, 140, 0)); grano(img, 10)
    for y in range(0, T, 64):
        off = 0 if (y // 64) % 2 == 0 else 64
        d.line([(0, y), (T, y)], fill=(160, 138, 110, 0), width=3)
        for x in range(off, T + 128, 128):
            d.line([(x % T, y), (x % T, y + 64)], fill=(160, 138, 110, 0), width=3)
pegar(img, pos)

# 10: patio / predio: concreto viejo con tierra
img, d, pos = casilla(10)
if not base_foto(img, "patio", 0):
    d.rectangle([0, 0, T, T], fill=(150, 140, 124, 0)); grano(img, 16); manchas(img, 20, 40, 50)
pegar(img, pos)

# 11: liso (se pinta solo con el color del vértice: árboles, postes)
img, d, pos = casilla(11)
d.rectangle([0, 0, T, T], fill=(255, 255, 255, 255)); grano(img, 10)
pegar(img, pos)

# 12: asfalto liso (parches de cruceros, sin rayas)
img, d, pos = casilla(12)
if not base_foto(img, "asfalto", 0):
    d.rectangle([0, 0, T, T], fill=(56, 56, 60, 0)); grano(img, 10); manchas(img, 10, 30, 45)
pegar(img, pos)

# Locales: arte propio (recursos/arte_fachadas/<nombre>.png) si lo hay; si no, la fachada
# procedural con rótulo pintado (mapa/fachadas_procedurales.py) y, si tampoco, la
# cortina genérica. Al final, las casillas extra (barda, remate).
for indice in range(BASE, len(NOMBRES)):
    nombre = NOMBRES[indice]
    propia = None
    if not os.path.exists(os.path.join(ARTE_PROPIO, nombre + ".png")):
        propia = fachadas_procedurales.fachada(nombre) or fachadas_procedurales.extra(nombre)
        if propia is not None:
            print(f"  {nombre}: fachada procedural")
    pegar(propia or cortina_base, ((indice % N) * T, (indice // N) * T))

TEXTURAS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "recursos", "texturas")
ruta = os.path.join(TEXTURAS, "atlas_ciudad.png")
atlas.save(ruta, optimize=True)
print("atlas ->", os.path.normpath(ruta))
# normales + rugosidad del atlas de la ciudad (WebP con pérdida leve: el juego lo
# recomprime a DXT5 al importar; ver recursos/texturas/*.import)
atlas_n.save(os.path.join(TEXTURAS, "atlas_ciudad_normal.webp"), quality=92, alpha_quality=100, method=4)
print("normales ->", os.path.normpath(os.path.join(TEXTURAS, "atlas_ciudad_normal.webp")))

# ---- Atlas de suelos (fotos a 512 px) ---------------------------------------------
suelos = Image.new("RGB", (TS * NS, TS * NS), (128, 128, 128))
suelos_n = Image.new("RGBA", (TS * NS, TS * NS), (200, 128, 0, 128))
for k, (nombre, f) in enumerate(SUELOS):
    capas = material(f, CS) if USAR_FOTOS else None
    if capas is None:
        print(f"  suelos/{nombre}: falta la foto {f['id']} (queda gris)")
        continue
    p = ((k % NS) * TS, (k // NS) * TS)
    suelos.paste(envolver(capas[0], TS, RS), p)
    suelos_n.paste(envolver(capa_normal(capas[1], capas[2]), TS, RS), p)
    print(f"  suelos/{nombre}: foto CC0 {f['id']}")
suelos.save(os.path.join(TEXTURAS, "atlas_suelos.webp"), quality=94, method=4)
suelos_n.save(os.path.join(TEXTURAS, "atlas_suelos_normal.webp"), quality=92, alpha_quality=100, method=4)
print("suelos ->", os.path.normpath(os.path.join(TEXTURAS, "atlas_suelos.webp")))
