#!/usr/bin/env python3
"""Genera TODOS los sonidos de Karavun por síntesis (sin samples de terceros).

Salida: recursos/sonido/*.ogg (Vorbis mono 22 050 Hz, calidad baja: pesan poco
porque la versión web ya es grande). Son arte propio del proyecto (anotado en
recursos/CREDITOS.md). Python puro (sin numpy) + ffmpeg con libvorbis.

    python3 scripts/sonido/generar_sonidos.py            # todo
    python3 scripts/sonido/generar_sonidos.py motor      # solo los que empiecen así

Los loops (motor, claxon, sirena, ambiente) son periódicos por construcción: un
número entero de ciclos y el ruido filtrado sobre dos vueltas (se queda la
segunda, ya en régimen), así no truenan al repetirse. El .import de cada loop
lleva loop=true (Godot lo conserva al reimportar).
"""
import math
import os
import random
import struct
import subprocess
import sys
import tempfile
import wave

SR = 22050
RAIZ = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SALIDA = os.path.join(RAIZ, "recursos", "sonido")
CALIDAD_OGG = "1"   # -q:a de libvorbis (≈ 32-45 kb/s en mono 22 kHz)

TAU = 2.0 * math.pi


# ------------------------------------------------------------------ filtros

def una_polo(x, corte, pasa_altos=False):
    """Paso bajo (o alto) de un polo."""
    a = math.exp(-TAU * corte / SR)
    y, s = [0.0] * len(x), 0.0
    for i, v in enumerate(x):
        s = (1.0 - a) * v + a * s
        y[i] = v - s if pasa_altos else s
    return y


def biquad(x, tipo, f, q=0.707):
    """Filtro RBJ: 'bajo', 'alto' o 'banda' (ganancia 0 dB en el pico)."""
    w = TAU * f / SR
    c, s = math.cos(w), math.sin(w)
    al = s / (2.0 * q)
    if tipo == "bajo":
        b0, b1, b2 = (1 - c) / 2, 1 - c, (1 - c) / 2
    elif tipo == "alto":
        b0, b1, b2 = (1 + c) / 2, -(1 + c), (1 + c) / 2
    else:
        b0, b1, b2 = al, 0.0, -al
    a0, a1, a2 = 1 + al, -2 * c, 1 - al
    b0, b1, b2, a1, a2 = b0 / a0, b1 / a0, b2 / a0, a1 / a0, a2 / a0
    y = [0.0] * len(x)
    x1 = x2 = y1 = y2 = 0.0
    for i, v in enumerate(x):
        o = b0 * v + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        x2, x1, y2, y1 = x1, v, y1, o
        y[i] = o
    return y


def periodico(x, *filtros):
    """Aplica filtros a una señal periódica sin costura: filtra dos vueltas y
    devuelve la segunda (el estado del filtro ya 'dio la vuelta')."""
    y = x + x
    for f in filtros:
        y = f(y)
    return y[len(x):]


def ruido(n, azar):
    return [azar.uniform(-1.0, 1.0) for _ in range(n)]


def envolvente_suave(n, por_segundo, azar, minimo=0.0):
    """Envolvente aleatoria periódica: puntos al azar unidos con coseno."""
    puntos = max(2, int(n / SR * por_segundo))
    vals = [azar.uniform(minimo, 1.0) for _ in range(puntos)]
    y = [0.0] * n
    for i in range(n):
        p = i / n * puntos
        k = int(p)
        f = p - k
        a, b = vals[k % puntos], vals[(k + 1) % puntos]
        y[i] = a + (b - a) * (0.5 - 0.5 * math.cos(math.pi * f))
    return y


def mezcla(*pares):
    n = max(len(s) for _, s in pares)
    y = [0.0] * n
    for g, s in pares:
        for i, v in enumerate(s):
            y[i] += g * v
    return y


def normalizar(x, pico=0.89):
    m = max(1e-9, max(abs(v) for v in x))
    return [v * pico / m for v in x]


def fundido(x, entrada_s=0.0, salida_s=0.0):
    n = len(x)
    ne, ns = int(entrada_s * SR), int(salida_s * SR)
    for i in range(min(ne, n)):
        x[i] *= i / ne
    for i in range(min(ns, n)):
        x[n - 1 - i] *= i / ns
    return x


# ------------------------------------------------------------------ sonidos

def motor(carga):
    """Motor de 4 cilindros a ~1200 rpm (40 explosiones/s); el juego le sube el
    tono con pitch_scale. 'carga' = acelerando (más áspero y con más agudos)."""
    azar = random.Random(11 if carga else 7)
    f0 = 40.0
    ciclos = 60                     # 1.5 s exactos
    n = int(SR * ciclos / f0)
    amp = []
    patron = [1.0, 0.82, 0.93, 0.78]    # cilindros desparejos: da el "rrr" grave
    for k in range(ciclos):
        amp.append(patron[k % 4] * azar.uniform(0.85, 1.15))
    ruido_c = ruido(n, azar)
    x = [0.0] * n
    decae = 4.0 if carga else 6.0
    for i in range(n):
        fase = i * f0 / SR
        k = int(fase)
        p = fase - k
        a = amp[k % ciclos]
        golpe = math.exp(-p * decae) * math.sin(TAU * p * (2.0 if carga else 1.5))
        chasquido = math.exp(-p * 18.0) * ruido_c[i] * (0.55 if carga else 0.25)
        x[i] = a * (golpe + chasquido)
    if carga:
        x = [math.tanh(2.2 * v) for v in x]
        x = periodico(x, lambda s: biquad(s, "bajo", 2400.0), lambda s: una_polo(s, 30.0, True))
    else:
        x = periodico(x, lambda s: biquad(s, "bajo", 900.0), lambda s: una_polo(s, 25.0, True))
    return normalizar(x)


def claxon():
    """Claxon de dos bocinas (tonos de 410 y 515 Hz, 1 s exacto de loop)."""
    n = SR
    x = [0.0] * n
    for i in range(n):
        t = i / SR
        a = math.tanh(3.0 * math.sin(TAU * 410.0 * t))
        b = math.tanh(3.0 * math.sin(TAU * 515.0 * t))
        x[i] = a + 0.85 * b
    x = periodico(x, lambda s: biquad(s, "bajo", 2800.0), lambda s: biquad(s, "banda", 1300.0, 0.6))
    return normalizar(x)


def sirena():
    """Sirena 'wail' de patrulla: sube y baja de ~620 a ~1450 Hz en 4 s."""
    T = 4.0
    n = int(SR * T)
    # frecuencia instantánea; luego se escala para que la fase cierre en un entero
    f = [620.0 + 830.0 * (0.5 - 0.5 * math.cos(TAU * i / n)) ** 0.8 for i in range(n)]
    total = sum(f) / SR
    k = round(total) / total
    x = [0.0] * n
    fase = 0.0
    for i in range(n):
        fase += f[i] * k / SR
        s = math.sin(TAU * fase)
        x[i] = s + 0.28 * math.sin(3 * TAU * fase) + 0.12 * math.sin(5 * TAU * fase)
    x = periodico(x, lambda s: biquad(s, "bajo", 3500.0))
    return normalizar(x)


def choque(variante):
    """Golpe de carro: trancazo grave + lámina (parciales metálicos) + vidrio/
    piezas sueltas en la variante fuerte."""
    azar = random.Random(100 + variante)
    dur = 1.1 if variante == 2 else 0.8
    n = int(SR * dur)
    x = [0.0] * n
    # trancazo
    fase = 0.0
    for i in range(n):
        t = i / SR
        fase += (38.0 + 60.0 * math.exp(-t * 25.0)) / SR
        x[i] += 1.2 * math.exp(-t * 9.0) * math.sin(TAU * fase)
    # ruido de impacto
    rr = biquad(ruido(n, azar), "banda", azar.uniform(500, 900), 0.7)
    for i in range(n):
        x[i] += 2.2 * rr[i] * math.exp(-i / SR * 14.0)
    # lámina: parciales inarmónicos
    for _ in range(9):
        fr = azar.uniform(380.0, 3200.0)
        de = azar.uniform(4.0, 11.0)
        ga = azar.uniform(0.08, 0.25)
        ph = azar.uniform(0, TAU)
        for i in range(n):
            t = i / SR
            x[i] += ga * math.exp(-t * de) * math.sin(TAU * fr * t + ph)
    if variante == 2:
        # vidrio y piezas: chasquidos agudos dispersos
        for _ in range(26):
            t0 = azar.uniform(0.03, 0.7)
            i0 = int(t0 * SR)
            fr = azar.uniform(2500.0, 6000.0)
            ga = azar.uniform(0.1, 0.35) * math.exp(-t0 * 3.0)
            for j in range(int(0.05 * SR)):
                if i0 + j < n:
                    x[i0 + j] += ga * math.exp(-j / SR * 90.0) * math.sin(TAU * fr * j / SR)
    x = una_polo(x, 20.0, True)
    return fundido(normalizar([math.tanh(1.3 * v) for v in x]), 0.0, 0.08)


def golpe_suave():
    """Golpe sordo (atropello, empujón): solo el trancazo apagado."""
    azar = random.Random(55)
    n = int(SR * 0.35)
    rr = biquad(ruido(n, azar), "bajo", 500.0)
    x = [0.0] * n
    fase = 0.0
    for i in range(n):
        t = i / SR
        fase += (70.0 + 70.0 * math.exp(-t * 30.0)) / SR
        x[i] = math.exp(-t * 16.0) * (math.sin(TAU * fase) + 1.5 * rr[i])
    return fundido(normalizar(x), 0.0, 0.05)


def paso(variante):
    """Paso en banqueta: talón + punta, ruido con paso bajo."""
    azar = random.Random(300 + variante)
    n = int(SR * 0.16)
    base = ruido(n, azar)
    x = [0.0] * n
    punta = int(SR * azar.uniform(0.022, 0.034))
    for i in range(n):
        t = i / SR
        e = math.exp(-t * 70.0) * min(1.0, i / 30.0)
        if i >= punta:
            e += 0.55 * math.exp(-(i - punta) / SR * 90.0)
        x[i] = base[i] * e
    x = biquad(x, "bajo", azar.uniform(1300.0, 1900.0))
    x = biquad(x, "alto", 90.0)
    return fundido(normalizar(x, 0.8), 0.0, 0.02)


def ambiente():
    """Ciudad de fondo (16 s): rumor grave de tránsito, coches que pasan lejos y
    murmullo de gente (ruido con 'sílabas'). Muy suave en el juego."""
    azar = random.Random(2026)
    T = 16.0
    n = int(SR * T)
    # rumor grave con oleaje lento
    rum = periodico(ruido(n, azar), lambda s: una_polo(s, 140.0), lambda s: una_polo(s, 140.0),
                    lambda s: una_polo(s, 20.0, True))
    ola = [0.75 + 0.15 * math.sin(TAU * 2 * i / n) + 0.1 * math.sin(TAU * 5 * i / n + 1.0) for i in range(n)]
    rum = [a * b for a, b in zip(rum, ola)]
    # coches lejanos: banda media que sube y baja (campanas periódicas)
    pasa = periodico(ruido(n, azar), lambda s: biquad(s, "banda", 650.0, 0.5))
    env = [0.0] * n
    for _ in range(7):
        c = azar.uniform(0, n)
        ancho = azar.uniform(1.2, 2.8) * SR
        g = azar.uniform(0.4, 1.0)
        for i in range(n):
            d = min(abs(i - c), n - abs(i - c))   # distancia circular: loop sin costura
            env[i] += g * math.exp(-(d / ancho) ** 2)
    pasa = [a * (0.25 + b) for a, b in zip(pasa, env)]
    # murmullo: varias "voces" de banda angosta con sílabas
    mur = [0.0] * n
    for v in range(5):
        fc = azar.uniform(350.0, 900.0)
        voz = periodico(ruido(n, azar), lambda s, fc=fc: biquad(s, "banda", fc, 2.5),
                        lambda s, fc=fc: biquad(s, "banda", fc * 1.9, 1.5))
        sil = envolvente_suave(n, azar.uniform(3.5, 5.5), azar)
        hab = envolvente_suave(n, 0.35, azar)           # a ratos callan
        for i in range(n):
            mur[i] += voz[i] * sil[i] ** 2 * max(0.0, hab[i] - 0.3)
    x = mezcla((1.0, normalizar(rum)), (0.45, normalizar(pasa)), (0.3, normalizar(mur)))
    return normalizar(x, 0.7)


SONIDOS = {
    "motor_bajo": lambda: motor(False),
    "motor_carga": lambda: motor(True),
    "claxon": claxon,
    "sirena": sirena,
    "choque_1": lambda: choque(1),
    "choque_2": lambda: choque(2),
    "golpe_suave": golpe_suave,
    "paso_1": lambda: paso(1),
    "paso_2": lambda: paso(2),
    "paso_3": lambda: paso(3),
    "paso_4": lambda: paso(4),
    "ambiente_ciudad": ambiente,
}
LOOPS = {"motor_bajo", "motor_carga", "claxon", "sirena", "ambiente_ciudad"}


def guardar(nombre, x):
    with tempfile.TemporaryDirectory() as tmp:
        wav = os.path.join(tmp, nombre + ".wav")
        with wave.open(wav, "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(SR)
            w.writeframes(b"".join(struct.pack("<h", int(max(-1.0, min(1.0, v)) * 32767)) for v in x))
        ogg = os.path.join(SALIDA, nombre + ".ogg")
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", wav, "-c:a", "libvorbis",
                        "-q:a", CALIDAD_OGG, "-map_metadata", "-1", ogg], check=True)
    imp = os.path.join(SALIDA, nombre + ".ogg.import")
    if nombre in LOOPS and os.path.exists(imp):
        texto = open(imp, encoding="utf-8").read().replace("loop=false", "loop=true")
        open(imp, "w", encoding="utf-8").write(texto)
    print("%-16s %5.2f s  %6.1f KB" % (nombre, len(x) / SR, os.path.getsize(ogg) / 1024))


def main():
    os.makedirs(SALIDA, exist_ok=True)
    filtro = sys.argv[1:]
    for nombre, fn in SONIDOS.items():
        if filtro and not any(nombre.startswith(f) for f in filtro):
            continue
        guardar(nombre, fn())


if __name__ == "__main__":
    main()
