#!/usr/bin/env python3
"""Calcas de los carros realistas (arte propio, sin marcas): placa genérica,
rótulos de taxi y de patrulla. Escribe recursos/vehiculos/reales/calcas/*.png.

    python3 -I scripts/herramientas/generar_calcas_carros.py

Necesita Pillow y la fuente DejaVu Sans Bold (/usr/share/fonts/truetype/dejavu/).
Las usa scripts/herramientas/hornear_carros_reales.gd (ver recursos/vehiculos/reales/*.tres).
"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

DIR = Path(__file__).resolve().parents[2] / "recursos" / "vehiculos" / "reales" / "calcas"
FUENTE = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"


def fuente(tam):
    return ImageFont.truetype(FUENTE, tam)


def centrado(d, caja, texto, f, color):
    x0, y0, x1, y1 = caja
    b = d.textbbox((0, 0), texto, font=f)
    w, h = b[2] - b[0], b[3] - b[1]
    d.text((x0 + (x1 - x0 - w) / 2 - b[0], y0 + (y1 - y0 - h) / 2 - b[1]), texto, font=f, fill=color)


def placa():
    im = Image.new("RGBA", (256, 128), (232, 234, 230, 255))
    d = ImageDraw.Draw(im)
    d.rectangle((0, 0, 255, 127), outline=(40, 40, 40, 255), width=5)
    d.rectangle((6, 6, 249, 30), fill=(150, 30, 45, 255))
    centrado(d, (6, 6, 249, 30), "KARAVUN", fuente(18), (240, 240, 240, 255))
    centrado(d, (6, 34, 249, 120), "JXR-27-14", fuente(44), (25, 25, 30, 255))
    im.save(DIR / "placa.png")


def taxi_puerta():
    im = Image.new("RGBA", (512, 192), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle((8, 8, 503, 183), radius=22, outline=(20, 20, 20, 255), width=8)
    centrado(d, (8, 10, 503, 120), "TAXI", fuente(92), (20, 20, 20, 255))
    centrado(d, (8, 118, 503, 180), "SITIO 27 · LIBRE", fuente(40), (20, 20, 20, 255))
    im.save(DIR / "taxi_puerta.png")


def taxi_letrero():
    im = Image.new("RGBA", (256, 96), (245, 245, 238, 255))
    d = ImageDraw.Draw(im)
    d.rectangle((0, 0, 255, 95), outline=(30, 30, 30, 255), width=6)
    centrado(d, (0, 0, 255, 95), "TAXI", fuente(64), (20, 20, 20, 255))
    im.save(DIR / "taxi_letrero.png")


def patrulla_puerta():
    im = Image.new("RGBA", (512, 96), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    centrado(d, (0, 0, 512, 96), "POLICÍA", fuente(78), (250, 250, 250, 255))
    im.save(DIR / "patrulla_puerta.png")


def patrulla_numero():
    im = Image.new("RGBA", (256, 96), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    centrado(d, (0, 0, 256, 96), "P-0427", fuente(64), (20, 30, 70, 255))
    im.save(DIR / "patrulla_numero.png")


if __name__ == "__main__":
    DIR.mkdir(parents=True, exist_ok=True)
    placa()
    taxi_puerta()
    taxi_letrero()
    patrulla_puerta()
    patrulla_numero()
    print("calcas en", DIR)
