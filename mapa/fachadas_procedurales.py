"""Fachadas procedurales de giros sin arte propio (rótulo pintado a mano, estilo
mexicano): un letrero con el giro en español genérico y su planta baja (cortina,
puerta, portón, vitrina...). Sin marcas ni nombres reales.

Las usa mapa/generar_texturas.py para las casillas de `locales.nombres` que no
tienen recursos/arte_fachadas/<nombre>.png. También dibuja las casillas extra de
edificios especiales (barda de escuela/fábrica, remate de templo).

Letra: DejaVu Sans Condensed Bold (licencia Bitstream Vera/DejaVu, libre); el
dibujo es propio del proyecto. Ver recursos/CREDITOS.md.

Vista previa:  python3 mapa/fachadas_procedurales.py /ruta/catalogo.png
"""
import os, random, sys
from PIL import Image, ImageDraw, ImageFilter, ImageFont

G = 512  # se dibuja al doble y se reduce a la casilla (256)
FUENTES = ["/usr/share/fonts/truetype/dejavu/DejaVuSansCondensed-Bold.ttf",
           "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"]
FUENTES_SERIF = ["/usr/share/fonts/truetype/dejavu/DejaVuSerifCondensed-Bold.ttf"] + FUENTES

# Paleta de rótulo mexicano (paredes de cal pintada, zoclos, letras de brocha)
AMARILLO = (232, 178, 46); AZUL = (36, 86, 160); ROSA = (214, 70, 126); VERDE = (40, 128, 82)
NARANJA = (226, 120, 40); BLANCO = (236, 232, 220); CREMA = (232, 214, 170); ROJO = (186, 38, 34)
TERRACOTA = (176, 82, 52); TURQUESA = (40, 150, 156); MORADO = (110, 56, 132); NEGRO = (28, 26, 26)
GRIS = (150, 150, 146); OCRE = (196, 150, 74); CIELO = (120, 176, 214); VINO = (120, 30, 44)

# giro -> rótulo. pared, zoclo (banda de abajo), letra, sombra; planta = qué hay abajo
ROTULOS = {
    "vinos_licores":      {"texto": "VINOS Y LICORES", "pared": VINO, "zoclo": NEGRO, "letra": CREMA, "sombra": NEGRO, "planta": "cortina_puerta"},
    "deposito_cerveza":   {"texto": "DEPÓSITO", "sub": "CERVEZA FRÍA", "pared": AMARILLO, "zoclo": ROJO, "letra": ROJO, "sombra": NEGRO, "planta": "cortina"},
    "articulos_limpieza": {"texto": "LIMPIEZA", "sub": "ARTÍCULOS Y QUÍMICOS", "pared": TURQUESA, "zoclo": AZUL, "letra": BLANCO, "sombra": AZUL, "planta": "cortina_puerta"},
    "perfumeria":         {"texto": "PERFUMERÍA", "pared": ROSA, "zoclo": MORADO, "letra": BLANCO, "sombra": MORADO, "planta": "vitrina", "serif": True},
    "salon_fiestas":      {"texto": "SALÓN DE FIESTAS", "pared": MORADO, "zoclo": NEGRO, "letra": AMARILLO, "sombra": NEGRO, "planta": "porton_herreria", "adorno": "estrellas"},
    "hojalateria":        {"texto": "HOJALATERÍA", "sub": "Y PINTURA", "pared": BLANCO, "zoclo": AZUL, "letra": AZUL, "sombra": ROJO, "planta": "porton"},
    "motos":              {"texto": "MOTOS", "sub": "TALLER Y REFACCIONES", "pared": NARANJA, "zoclo": NEGRO, "letra": NEGRO, "sombra": BLANCO, "planta": "cortina"},
    "imprenta":           {"texto": "IMPRENTA", "sub": "TARJETAS · LONAS · VOLANTES", "pared": CIELO, "zoclo": AZUL, "letra": AZUL, "sombra": BLANCO, "planta": "cortina_puerta"},
    "naturista":          {"texto": "NATURISTA", "sub": "HIERBAS Y SUPLEMENTOS", "pared": VERDE, "zoclo": TERRACOTA, "letra": CREMA, "sombra": NEGRO, "planta": "puerta_vitrina", "adorno": "hojas"},
    "estacionamiento":    {"texto": "ESTACIONAMIENTO", "sub": "PENSIÓN", "pared": BLANCO, "zoclo": AMARILLO, "letra": AZUL, "sombra": BLANCO, "planta": "porton_abierto", "adorno": "e"},
    "vidrieria":          {"texto": "VIDRIERÍA", "sub": "VIDRIOS · ESPEJOS · CANCELES", "pared": CIELO, "zoclo": GRIS, "letra": NEGRO, "sombra": BLANCO, "planta": "vitrina"},
    "gasolinera":         {"texto": "GASOLINA", "sub": "DIÉSEL · GAS", "pared": BLANCO, "zoclo": VERDE, "letra": VERDE, "sombra": ROJO, "planta": "porton_abierto"},
    "deportes":           {"texto": "DEPORTES", "sub": "UNIFORMES · BALONES", "pared": AZUL, "zoclo": BLANCO, "letra": AMARILLO, "sombra": NEGRO, "planta": "vitrina"},
    "laboratorio":        {"texto": "LABORATORIO", "sub": "ANÁLISIS CLÍNICOS", "pared": BLANCO, "zoclo": AZUL, "letra": AZUL, "sombra": CIELO, "planta": "puerta_vitrina"},
    "jugueteria":         {"texto": "JUGUETERÍA", "pared": AMARILLO, "zoclo": AZUL, "letra": None, "sombra": NEGRO, "planta": "vitrina", "multicolor": True},
    "agencia_viajes":     {"texto": "VIAJES", "sub": "AGENCIA · BOLETOS", "pared": TURQUESA, "zoclo": BLANCO, "letra": BLANCO, "sombra": AZUL, "planta": "puerta_vitrina"},
    "desechables":        {"texto": "DESECHABLES", "sub": "VASOS · PLATOS · BOLSAS", "pared": ROSA, "zoclo": AZUL, "letra": BLANCO, "sombra": AZUL, "planta": "cortina"},
    "materiales_construccion": {"texto": "MATERIALES", "sub": "PARA CONSTRUCCIÓN", "pared": GRIS, "zoclo": ROJO, "letra": ROJO, "sombra": BLANCO, "planta": "porton_abierto"},
    "casa_empeno":        {"texto": "EMPEÑO", "sub": "PRÉSTAMOS AL MOMENTO", "pared": AMARILLO, "zoclo": VERDE, "letra": VERDE, "sombra": NEGRO, "planta": "puerta_vitrina"},
    "supermercado":       {"texto": "SUPERMERCADO", "pared": BLANCO, "zoclo": ROJO, "letra": ROJO, "sombra": AMARILLO, "planta": "vitrina_ancha"},
    "carpinteria":        {"texto": "CARPINTERÍA", "sub": "MUEBLES SOBRE PEDIDO", "pared": OCRE, "zoclo": TERRACOTA, "letra": NEGRO, "sombra": CREMA, "planta": "porton", "porton": (112, 72, 40), "serif": True},
    "herreria":           {"texto": "HERRERÍA", "sub": "PUERTAS · PROTECCIONES", "pared": GRIS, "zoclo": NEGRO, "letra": NEGRO, "sombra": AMARILLO, "planta": "porton_herreria"},
    "taller_fabrica":     {"texto": "TALLER", "sub": "FABRICACIÓN", "pared": CREMA, "zoclo": AZUL, "letra": AZUL, "sombra": BLANCO, "planta": "porton", "porton": (110, 112, 108)},
    "bodega_mayoreo":     {"texto": "BODEGA", "sub": "VENTA DE MAYOREO", "pared": AZUL, "zoclo": AMARILLO, "letra": AMARILLO, "sombra": NEGRO, "planta": "porton_abierto"},
    "escuela":            {"texto": "ESCUELA", "pared": BLANCO, "zoclo": VERDE, "letra": VERDE, "sombra": ROJO, "planta": "porton_escuela"},
    "despacho":           {"texto": "DESPACHO", "sub": "ABOGADOS · CONTADORES", "pared": CREMA, "zoclo": VINO, "letra": VINO, "sombra": CREMA, "planta": "puerta_vitrina", "serif": True},
    "templo":             {"texto": "TEMPLO", "pared": CREMA, "zoclo": TERRACOTA, "letra": TERRACOTA, "sombra": CREMA, "planta": "portal_templo", "serif": True},
    "oficina_gobierno":   {"texto": "OFICINAS PÚBLICAS", "pared": BLANCO, "zoclo": VINO, "letra": VINO, "sombra": CREMA, "planta": "puerta_vitrina", "serif": True},
    "hospital":           {"texto": "HOSPITAL", "sub": "URGENCIAS", "pared": BLANCO, "zoclo": AZUL, "letra": AZUL, "sombra": CIELO, "planta": "vitrina_ancha", "adorno": "h"},
}

# Casillas extra (no son giros): van al final del atlas, en este orden
EXTRAS = ["barda", "remate"]


def _fuente(tam, serif=False):
    for r in (FUENTES_SERIF if serif else FUENTES):
        if os.path.exists(r):
            return ImageFont.truetype(r, tam)
    return ImageFont.load_default()


def _texto_que_quepa(d, texto, ancho, alto, serif=False):
    tam = alto
    while tam > 10:
        f = _fuente(tam, serif)
        x0, y0, x1, y1 = d.textbbox((0, 0), texto, font=f)
        if x1 - x0 <= ancho and y1 - y0 <= alto:
            return f, (x1 - x0, y1 - y0, x0, y0)
        tam -= 2
    f = _fuente(10, serif)
    x0, y0, x1, y1 = d.textbbox((0, 0), texto, font=f)
    return f, (x1 - x0, y1 - y0, x0, y0)


def _letrero(d, texto, caja, letra, sombra, serif=False, multicolor=False, rnd=None):
    x0, y0, x1, y1 = caja
    f, (w, h, ox, oy) = _texto_que_quepa(d, texto, x1 - x0, y1 - y0, serif)
    x = x0 + (x1 - x0 - w) // 2 - ox
    y = y0 + (y1 - y0 - h) // 2 - oy
    sh = max(2, h // 12)
    if multicolor:
        colores = [ROJO, AZUL, VERDE, MORADO, NARANJA]
        cx = x
        for k, ch in enumerate(texto):
            d.text((cx + sh, y + sh), ch, font=f, fill=sombra)
            d.text((cx, y), ch, font=f, fill=colores[k % len(colores)])
            cx += d.textlength(ch, font=f)
        return
    d.text((x + sh, y + sh), texto, font=f, fill=sombra)
    d.text((x, y), texto, font=f, fill=letra)


def _cortina(d, caja, color=(150, 152, 155)):
    x0, y0, x1, y1 = caja
    d.rectangle(caja, fill=color)
    oscuro = tuple(max(0, c - 34) for c in color)
    for y in range(y0 + 8, y1, 14):
        d.line([(x0, y), (x1, y)], fill=oscuro, width=4)
    d.rectangle([x0 - 6, y0 - 22, x1 + 6, y0], fill=(84, 86, 90))  # caja de la cortina
    d.rectangle([(x0 + x1) // 2 - 22, y1 - 26, (x0 + x1) // 2 + 22, y1 - 14], fill=(60, 60, 64))  # jaladera


def _puerta(d, caja, color=(96, 60, 36)):
    x0, y0, x1, y1 = caja
    d.rectangle([x0 - 8, y0 - 8, x1 + 8, y1], fill=(70, 68, 64))
    d.rectangle(caja, fill=color)
    oscuro = tuple(max(0, c - 22) for c in color)
    m = (y0 + y1) // 2
    d.rectangle([x0 + 14, y0 + 16, x1 - 14, m - 10], fill=oscuro)
    d.rectangle([x0 + 14, m + 10, x1 - 14, y1 - 16], fill=oscuro)
    d.ellipse([x1 - 30, m - 6, x1 - 18, m + 6], fill=(200, 170, 80))


def _vidrio(d, caja):
    x0, y0, x1, y1 = caja
    d.rectangle(caja, fill=(52, 66, 80))
    d.polygon([(x0, y0), (x0 + (x1 - x0) // 2, y0), (x0, y0 + (y1 - y0) // 2)], fill=(84, 102, 118))
    d.rectangle([x0 - 6, y0 - 6, x1 + 6, y0], fill=(200, 200, 196))
    d.rectangle([x0 - 6, y1, x1 + 6, y1 + 6], fill=(200, 200, 196))


def _reja(d, caja, paso=22, color=(30, 30, 30)):
    x0, y0, x1, y1 = caja
    for x in range(x0 + paso // 2, x1, paso):
        d.line([(x, y0), (x, y1)], fill=color, width=5)
    d.line([(x0, y0 + 8), (x1, y0 + 8)], fill=color, width=6)
    d.line([(x0, y1 - 8), (x1, y1 - 8)], fill=color, width=6)


def _porton(d, caja, color=(58, 74, 96)):
    color = color or (58, 74, 96)
    x0, y0, x1, y1 = caja
    d.rectangle([x0 - 10, y0 - 10, x1 + 10, y1], fill=(70, 68, 64))
    d.rectangle(caja, fill=color)
    claro = tuple(min(255, c + 26) for c in color)
    for x in range(x0 + 10, x1, 26):
        d.line([(x, y0), (x, y1)], fill=claro, width=3)
    m = (x0 + x1) // 2
    d.line([(m, y0), (m, y1)], fill=(20, 20, 22), width=6)
    d.rectangle([m + 30, (y0 + y1) // 2 + 10, m + 110, y1 - 6], outline=(20, 20, 22), width=4)  # puertita


def _planta(d, tipo, rnd, color=None):
    """Planta baja: de y=200 a 512 (el letrero va arriba)."""
    abajo = G
    if tipo == "cortina":
        _cortina(d, (40, 210, 472, abajo))
    elif tipo == "cortina_puerta":
        _cortina(d, (30, 210, 320, abajo))
        _puerta(d, (360, 220, 476, abajo), color=(60, 70, 62))
    elif tipo == "puerta_vitrina":
        _vidrio(d, (40, 226, 280, 420))
        _reja(d, (40, 226, 280, 420), paso=28)
        _puerta(d, (330, 220, 470, abajo), color=(52, 52, 56))
    elif tipo == "vitrina":
        _vidrio(d, (30, 220, 300, 470))
        _vidrio(d, (330, 220, 482, abajo - 4))
        d.line([(406, 220), (406, abajo)], fill=(200, 200, 196), width=6)
    elif tipo == "vitrina_ancha":
        _vidrio(d, (20, 216, 492, abajo - 4))
        for x in (138, 256, 374):
            d.line([(x, 216), (x, abajo)], fill=(200, 200, 196), width=7)
    elif tipo == "porton":
        _porton(d, (30, 200, 482, abajo), color)
    elif tipo == "porton_herreria":
        d.rectangle([30, 200, 482, abajo], fill=(40, 36, 34))
        _reja(d, (30, 200, 482, abajo), paso=24, color=(20, 20, 20))
        for x in range(54, 482, 48):  # puntas
            d.polygon([(x - 8, 210), (x, 192), (x + 8, 210)], fill=(20, 20, 20))
    elif tipo == "porton_abierto":
        d.rectangle([24, 196, 488, abajo], fill=(70, 68, 64))
        d.rectangle([36, 208, 476, abajo], fill=(30, 30, 32))      # oscuro hacia adentro
        d.rectangle([36, abajo - 40, 476, abajo], fill=(80, 80, 82))  # piso de concreto
        d.rectangle([36, 208, 476, 226], fill=(64, 64, 66))
    elif tipo == "porton_escuela":
        d.rectangle([20, 196, 492, abajo], fill=(30, 90, 60))
        _reja(d, (20, 196, 492, abajo), paso=20, color=(16, 50, 34))
        d.rectangle([20, 196, 492, 214], fill=(16, 50, 34))
    elif tipo == "portal_templo":
        d.rectangle([110, 190, 402, abajo], fill=(196, 172, 140))        # marco de cantera
        d.pieslice([130, 150, 382, 330], 180, 360, fill=(96, 60, 36))     # arco
        d.rectangle([130, 240, 382, abajo], fill=(96, 60, 36))           # puerta de madera
        d.line([(256, 160), (256, abajo)], fill=(60, 36, 22), width=6)
        for y in range(270, abajo, 48):
            d.line([(140, y), (372, y)], fill=(76, 46, 28), width=4)
    return d


def _adorno(d, cual, caja, color):
    x0, y0, x1, y1 = caja
    if cual == "estrellas":
        for x in (x0 + 12, x1 - 34):
            cx, cy = x + 11, (y0 + y1) // 2
            d.polygon([(cx, cy - 18), (cx + 6, cy - 4), (cx + 20, cy - 4), (cx + 9, cy + 5), (cx + 13, cy + 19),
                       (cx, cy + 10), (cx - 13, cy + 19), (cx - 9, cy + 5), (cx - 20, cy - 4), (cx - 6, cy - 4)], fill=color)
    elif cual == "hojas":
        for x in (x0 + 8, x1 - 40):
            d.ellipse([x, y0 + 30, x + 32, y0 + 70], fill=(80, 170, 90))
    elif cual in ("e", "h"):
        # letrero cuadrado azul con letra blanca (señal genérica), pegado a la pared
        d.rectangle([x1 - 74, y0 + 4, x1 - 6, y0 + 72], fill=(30, 70, 160), outline=BLANCO, width=4)
        f = _fuente(56)
        letra = cual.upper()
        w = d.textlength(letra, font=f)
        d.text((x1 - 40 - w / 2, y0 + 8), letra, font=f, fill=BLANCO)


def _desgaste(img, rnd, n=16):
    """Manchas y grano para que no se vea de plástico."""
    capa = Image.new("L", img.size, 0)
    dc = ImageDraw.Draw(capa)
    for _ in range(n):
        x, y, r = rnd.randint(0, G), rnd.randint(0, G), rnd.randint(10, 60)
        dc.ellipse([x - r, y - r, x + r, y + r], fill=rnd.randint(30, 90))
    capa = capa.filter(ImageFilter.GaussianBlur(14))
    oscuro = Image.new("RGB", img.size, (40, 34, 28))
    img = Image.composite(oscuro, img, capa.point(lambda v: v // 3))
    px = img.load()
    for y in range(0, G, 2):
        for x in range(0, G, 2):
            dd = rnd.randint(-7, 7)
            r, g, b = px[x, y]
            px[x, y] = (max(0, min(255, r + dd)), max(0, min(255, g + dd)), max(0, min(255, b + dd)))
    return img


def fachada(nombre, lado=256):
    """Imagen RGBA lado x lado (alfa 0: conserva sus colores) del giro, o None si no
    está en ROTULOS."""
    r = ROTULOS.get(nombre)
    if r is None:
        return None
    rnd = random.Random("fachada:" + nombre)
    img = Image.new("RGB", (G, G), r["pared"])
    d = ImageDraw.Draw(img)
    d.rectangle([0, 404, G, G], fill=r["zoclo"])           # zoclo pintado
    d.rectangle([0, 0, G, 10], fill=tuple(max(0, c - 40) for c in r["pared"]))  # pretil
    # letrero: banda arriba (de 18 a 176 px), con filetes como en el arte propio
    sub = r.get("sub")
    caja_t = (24, 22, G - 24, 128 if sub else 170)
    if r.get("adorno") in ("e", "h"):
        caja_t = (24, 22, G - 96, 128 if sub else 170)
    _letrero(d, r["texto"], caja_t, r["letra"], r["sombra"], r.get("serif", False), r.get("multicolor", False), rnd)
    if sub:
        _letrero(d, sub, (40, 134, G - 40, 176), r["sombra"] if r["letra"] is None else r["letra"],
                 r["pared"], r.get("serif", False))
    for y in (182,):
        d.line([(30, y), (G - 30, y)], fill=r["letra"] or ROJO, width=5)
    if r.get("adorno"):
        _adorno(d, r["adorno"], (0, 18, G, 180), r["letra"] or ROJO)
    _planta(d, r["planta"], rnd, r.get("porton"))
    img = _desgaste(img, rnd)
    img = img.resize((lado, lado), Image.LANCZOS).convert("RGBA")
    img.putalpha(0)
    return img


def extra(nombre, lado=256):
    """Casillas extra. barda: muro de escuela/fábrica que se repite (se tiñe con el
    color del edificio, alfa 255 en el muro); remate: frontón de templo (cantera)."""
    rnd = random.Random("extra:" + nombre)
    if nombre == "barda":
        img = Image.new("RGBA", (G, G), (232, 232, 232, 255))
        d = ImageDraw.Draw(img)
        d.rectangle([0, 0, G, 26], fill=(200, 200, 200, 255))                 # remate de la barda
        d.rectangle([0, 360, G, G], fill=(90, 90, 92, 0))                     # zoclo gris
        d.rectangle([0, 340, G, 360], fill=(140, 40, 40, 0))                  # franja pintada
        for x in range(0, G, 128):                                            # castillos
            d.rectangle([x, 26, x + 22, 340], fill=(212, 212, 212, 255))
        rgb = img.convert("RGB").resize((lado, lado), Image.LANCZOS)  # sin premultiplicar el alfa
        rgb.putalpha(img.getchannel("A").resize((lado, lado), Image.LANCZOS))
        return rgb
    if nombre == "remate":
        img = Image.new("RGBA", (G, G), (196, 172, 140, 0))
        d = ImageDraw.Draw(img)
        piedra = (184, 158, 124, 0)
        for y in range(0, G, 64):
            off = 0 if (y // 64) % 2 == 0 else 64
            d.line([(0, y), (G, y)], fill=piedra, width=4)
            for x in range(off, G + 128, 128):
                d.line([(x % G, y), (x % G, y + 64)], fill=piedra, width=4)
        d.pieslice([176, 150, 336, 330], 180, 360, fill=(40, 36, 34, 0))      # hueco de campana
        d.rectangle([176, 240, 336, 400], fill=(40, 36, 34, 0))
        d.ellipse([226, 250, 286, 320], fill=(170, 130, 60, 0))               # campana
        d.rectangle([150, 400, 362, 420], fill=(170, 146, 112, 0))            # repisa
        img = img.convert("RGB")
        img = _desgaste(img, rnd, 10).resize((lado, lado), Image.LANCZOS).convert("RGBA")
        img.putalpha(0)
        return img
    return None


if __name__ == "__main__":
    nombres = list(ROTULOS) + EXTRAS
    col = 8
    filas = (len(nombres) + col - 1) // col
    cat = Image.new("RGB", (col * 256, filas * 256), (0, 0, 0))
    for k, n in enumerate(nombres):
        im = fachada(n) or extra(n)
        cat.paste(im.convert("RGB"), ((k % col) * 256, (k // col) * 256))
    cat.save(sys.argv[1] if len(sys.argv) > 1 else "catalogo_procedural.png")
