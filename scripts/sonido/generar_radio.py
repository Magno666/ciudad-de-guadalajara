#!/usr/bin/env python3
"""Genera la RADIO del carro: música, cortinillas, locutores y anuncios parodia.

Todo es propio: la música la compone y sintetiza scripts/sonido/musica.py
(patrones de ritmo, bajo, acordes y melodías por género, con azar fijo por
semilla) y las voces salen de espeak-ng (TTS libre y offline, GPL-3.0; el audio
que produce no queda bajo la GPL). Si no hay espeak-ng, los cortes se generan
solo con su jingle y el texto se lee en pantalla (subtítulos).

Salida:
  recursos/sonido/radio/*.ogg              (Vorbis mono 22 050 Hz, calidad baja)
  recursos/sonido/radio/estacion_*.tres    (EstacionRadio: nombre, color, pistas, textos)

Las estaciones, canciones y textos se editan AQUÍ (los .tres se reescriben).
El comportamiento (teclas, volumen, letrero) va en recursos/sonido/config_radio.tres.

    python3 scripts/sonido/generar_radio.py               # todo (≈ 4-6 min)
    python3 scripts/sonido/generar_radio.py minerva       # solo esa estación (id)
    ESPEAK_NG=/ruta/espeak-ng ESPEAK_NG_DATA=/ruta/espeak-ng-data python3 ...

Python puro + ffmpeg con libvorbis (+ espeak-ng opcional).
"""
import math
import os
import random
import shutil
import struct
import subprocess
import sys
import tempfile
import wave

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import musica as mu  # noqa: E402
from musica import SR  # noqa: E402

RAIZ = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SALIDA = os.path.join(RAIZ, "recursos", "sonido", "radio")
RES = "res://recursos/sonido/radio/"
CALIDAD_OGG = "0"   # -q:a de libvorbis: ≈ 30-40 kb/s en mono 22 kHz (la web ya pesa mucho)


# ================================================================== voz (espeak-ng)

def _espeak():
    exe = os.environ.get("ESPEAK_NG") or shutil.which("espeak-ng")
    if not exe:
        return None
    datos = os.environ.get("ESPEAK_NG_DATA")
    return [exe] + (["--path=" + datos] if datos else [])


ESPEAK = _espeak()

# Perfiles de locutor: voz/variante de espeak-ng, velocidad (palabras/min), tono (0-99).
VOCES = {
    "grupero": ("es-419+m3", 165, 38),
    "sonidero": ("es-419+m7", 170, 55),
    "coach": ("es-419+m1", 140, 25),
    "dj": ("es-419+f2", 172, 62),
    "noticias": ("es-419+m2", 168, 48),
    "anuncio": ("es-419+f4", 185, 70),
    "anuncio2": ("es-419+m4", 180, 30),
}


def voz(texto, perfil):
    """Lista de muestras (22 050 Hz) con el texto dicho, con color de radio, o None."""
    if ESPEAK is None:
        return None
    v, vel, tono = VOCES[perfil]
    with tempfile.TemporaryDirectory() as tmp:
        wav = os.path.join(tmp, "v.wav")
        subprocess.run(ESPEAK + ["-v", v, "-s", str(vel), "-p", str(tono), "-a", "180", "-w", wav, texto],
                       check=True, capture_output=True)
        with wave.open(wav) as w:
            sr = w.getframerate()
            datos = w.readframes(w.getnframes())
    x = [s / 32768.0 for s in struct.unpack("<%dh" % (len(datos) // 2), datos)]
    if sr != SR:  # remuestreo lineal
        paso = sr / SR
        x = [x[min(int(i * paso), len(x) - 1)] for i in range(int(len(x) / paso))]
    # color de radio: banda 180-4200 Hz y un poco de saturación
    x = mu.svf(mu.svf(x, 180.0, 0.7, "alto"), 4200.0, 0.7)
    m = max(1e-9, max(abs(s) for s in x))
    return mu.saturar([s / m for s in x], 1.8)


# ================================================================== géneros

def _secuencia(forma, secciones):
    """[(compás_global, acorde, sección, compás_en_sección, vez)] para la forma dada."""
    out = []
    veces = {}
    for nombre in forma:
        veces[nombre] = veces.get(nombre, 0) + 1
        for k, ac in enumerate(secciones[nombre]):
            out.append((len(out), ac, nombre, k, veces[nombre]))
    return out


def _poner_melodia(c, pista, mel, t0, inst, g, transp=0, terceras=None, tonica=0, escala=mu.MAYOR):
    for s, d, m in mel:
        t = t0 + s * c.beat + c.humano()
        pista.poner(c.nota(inst, m + transp, d), t, g)
        if terceras:
            pista.poner(c.nota(terceras, mu.tercera_abajo(tonica, escala, m) + transp, d), t, g * 0.75)


def _mezclar(pistas, efectos=None):
    n = max(p.n for p in pistas.values())
    out = [0.0] * n
    for nombre, p in pistas.items():
        x = p.lista()
        if efectos and nombre in efectos:
            x = efectos[nombre](x)
        for i, v in enumerate(x):
            out[i] += v
    return out


def _gotas(pista, gotas, t_lista):
    """Pega voces ya hechas (con eco de sonidero) en los tiempos dados."""
    for x, t in zip(gotas, t_lista):
        if x:
            pista.poner(x, t, 0.9)


def banda(semilla, variante, gotas=()):
    """0 = banda (polka 2/4), 1 = norteño (acordeón y bajo sexto), 2 = vals ranchero 3/4."""
    vals = variante == 2
    bpm = 168 if vals else (126 if variante == 0 else 118)
    c = mu.Compositor(semilla, bpm)
    bc = 3 if vals else 2
    tonica = c.azar.choice((55, 57, 58, 60))
    I, IV, V = (0, "M"), (5, "M"), (7, "7")
    secc = {
        "intro": [V, V, I, I],
        "A": [I, I, V, V, V, V, I, I, I, I, IV, IV, V, V, I, I],
        "B": [IV, IV, I, I, V, V, I, I, IV, IV, I, I, V, V, I, I],
        "fin": [V, I],
    }
    forma = ["intro", "A", "A", "B", "A", "B", "fin"] if not vals else ["intro", "A", "B", "A", "fin"]
    seq = _secuencia(forma, secc)
    dur = len(seq) * bc * c.beat + 2.0
    P = {k: mu.Pista(dur) for k in ("bajo", "acordes", "mel", "perc")}
    mels = {s: mu.melodia(c.azar, tonica + 12, mu.MAYOR, secc[s], bc, (tonica + 7, tonica + 24),
                          mu.CELDAS if not vals else mu.CELDAS_LENTAS, 0.1) for s in ("A", "B")}
    mel_inst = ("metal", "clarinete") if variante == 0 else (("acordeon", "acordeon") if variante == 1 else ("metal", "clarinete"))
    for compas, ac, sec, k, vez in seq:
        t = compas * bc * c.beat
        raiz = tonica - 24 + ac[0]
        if raiz < tonica - 26:
            raiz += 12
        quinta = raiz + 7 - (12 if raiz + 7 > tonica - 12 else 0)
        bajo = "tuba" if variante != 1 else "bajo"
        # bajo: tónica en 1, quinta en 2 (alternando) — el "oom" del oom-pah
        P["bajo"].poner(c.nota(bajo, raiz, 0.8), t)
        if not vals:
            P["bajo"].poner(c.nota(bajo, quinta, 0.8), t + c.beat)
        # acordes en contratiempo — el "pah"
        voces = mu.voz_acorde(tonica, ac, tonica + 2)
        golpes = [1, 2] if vals else [0.5, 1.5]
        inst_ac = "metal" if variante != 1 else "bajo_sexto"
        for b in golpes:
            for m in voces:
                P["acordes"].poner(c.nota(inst_ac, m, 0.32), t + b * c.beat + c.humano(), 0.45)
        # percusión: tambora en 1 (y 2), platillo/caja en contratiempo
        if sec != "intro" or k >= 2:
            if variante == 1:
                P["perc"].poner(c.golpe("caja", tono=1.1), t + 0.5 * c.beat, 0.35)
                P["perc"].poner(c.golpe("caja", tono=1.1), t + 1.5 * c.beat, 0.35)
                for h in range(bc * 2):
                    P["perc"].poner(c.golpe("hat"), t + h * 0.5 * c.beat, 0.25)
            else:
                P["perc"].poner(c.golpe("bombo", tono=0.8, largo=0.4), t, 0.7)
                for b in golpes:
                    P["perc"].poner(c.golpe("platillo", largo=0.25), t + b * c.beat, 0.2)
                    P["perc"].poner(c.golpe("caja", tono=0.9, largo=0.15), t + b * c.beat, 0.25)
        if sec == "fin" and k == len(secc["fin"]) - 1:
            P["perc"].poner(c.golpe("platillo", largo=1.5), t, 0.7)
            P["perc"].poner(c.golpe("bombo", tono=0.8, largo=0.4), t, 0.9)
    # melodía por secciones (en terceras)
    t_sec = 0.0
    prev = None
    for compas, ac, sec, k, vez in seq:
        if sec != prev and sec in mels:
            t_sec = compas * bc * c.beat
            transp = 0 if vez == 1 or sec == "B" else 0
            _poner_melodia(c, P["mel"], mels[sec], t_sec, mel_inst[0], 0.55 if variante != 1 else 0.6, transp,
                           terceras=mel_inst[1], tonica=tonica + 12, escala=mu.MAYOR)
        prev = sec
    _gotas(P["mel"], gotas, (4 * bc * c.beat, len(seq) * bc * c.beat * 0.55))
    mezcla = _mezclar(P, {"mel": lambda x: mu.reverb(x, 0.18, 0.6)})
    return mu.fundido(mu.masterizar(mezcla, 1.4), 0.02, 1.5)


def cumbia(semilla, variante, gotas=()):
    """Cumbia sonidera: güiro, bajo de tónica-quinta, teclado en contratiempo,
    lead con eco. 0 = teclado lead, 1 = acordeón, 2 = guitarra (requinto)."""
    c = mu.Compositor(semilla, (94, 98, 90)[variante])
    bc = 4
    tonica = c.azar.choice((52, 55, 57))
    i, VII, VI, V, iv, III = (0, "m"), (10, "M"), (8, "M"), (7, "7"), (5, "m"), (3, "M")
    secc = {
        "intro": [i, i, V, V],
        "A": [i, i, VII, VII, VI, VI, V, V],
        "B": [iv, iv, i, i, VII, III, V, V],
        "fin": [i, i],
    }
    forma = ["intro", "A", "B", "A", "B", "fin"]
    seq = _secuencia(forma, secc)
    dur = len(seq) * bc * c.beat + 3.0
    P = {k: mu.Pista(dur) for k in ("bajo", "acordes", "mel", "perc", "voz")}
    mels = {s: mu.melodia(c.azar, tonica + 12, mu.MENOR_ARM, secc[s], bc, (tonica + 7, tonica + 24), mu.CELDAS, 0.2)
            for s in ("A", "B")}
    lead = ("lead", "acordeon", "guitarra")[variante]
    for compas, ac, sec, k, vez in seq:
        t = compas * bc * c.beat
        raiz = tonica - 24 + ac[0]
        if ac[0] >= 7:
            raiz -= 12
        quinta = raiz + 7
        for s, m, d in ((0, raiz, 0.9), (2, quinta, 0.9), (3, raiz + 12, 0.45), (3.5, quinta, 0.45)):
            P["bajo"].poner(c.nota("bajo", m, d), t + s * c.beat + c.humano(0.004), 0.9)
        voces = mu.voz_acorde(tonica, ac, tonica + 3)
        for b in range(bc):
            for m in voces:
                P["acordes"].poner(c.nota("teclado", m + 12, 0.3), t + (b + 0.5) * c.beat + c.humano(0.004), 0.35)
        if sec == "intro" and k < 2:
            for b in range(bc):
                P["perc"].poner(c.golpe("guiro"), t + b * c.beat, 0.5)
            continue
        for b in range(bc):
            tb = t + b * c.beat
            P["perc"].poner(c.golpe("guiro", largo=0.16), tb + c.humano(0.004), 0.45)
            P["perc"].poner(c.golpe("guiro", largo=0.06), tb + 0.5 * c.beat, 0.3)
            P["perc"].poner(c.golpe("guiro", largo=0.06), tb + 0.75 * c.beat, 0.3)
            P["perc"].poner(c.golpe("cencerro"), tb, 0.12 if b % 2 else 0.2)
            if b in (1, 3):
                P["perc"].poner(c.golpe("caja", tono=1.3, largo=0.12), tb, 0.3)
        P["perc"].poner(c.golpe("bombo", tono=1.1, largo=0.25), t, 0.5)
        if k % 4 == 3:  # repique de timbal al cerrar la frase
            for j, s in enumerate((3.0, 3.25, 3.5, 3.75)):
                P["perc"].poner(c.golpe("timbal", tono=1.0 + 0.12 * (j % 2)), t + s * c.beat, 0.45)
    prev = None
    for compas, ac, sec, k, vez in seq:
        if sec != prev and sec in mels:
            _poner_melodia(c, P["mel"], mels[sec], compas * bc * c.beat, lead, 0.55)
        prev = sec
    largo = len(seq) * bc * c.beat
    _gotas(P["voz"], gotas, (2.5 * bc * c.beat, largo * 0.42, largo * 0.78))
    eco = c.beat * 0.75
    mezcla = _mezclar(P, {"mel": lambda x: mu.retardo(x, eco, 0.35, 0.4),
                          "voz": lambda x: mu.retardo(x, c.beat * 0.5, 0.55, 0.6, 2500.0)})
    return mu.fundido(mu.masterizar(mezcla, 1.5), 0.02, 2.0)


def gimnasio(semilla, variante, gotas=()):
    """Fama Radio. 0 = épica orquestal, 1 = EDM de gimnasio, 2 = rock de pesas."""
    c = mu.Compositor(semilla, (140, 128, 150)[variante])
    bc = 4
    tonica = c.azar.choice((50, 52, 53))
    i, VI, III, VII, iv = (0, "m"), (8, "M"), (3, "M"), (10, "M"), (5, "m")
    secc = {"intro": [i, i, VI, VII], "A": [i, VI, III, VII, i, VI, III, VII],
            "B": [VI, VII, i, i, VI, VII, (7, "M"), (7, "M")], "fin": [i, i]}
    forma = ["intro", "A", "A", "B", "A", "B", "A", "fin"]
    seq = _secuencia(forma, secc)
    dur = len(seq) * bc * c.beat + 3.0
    P = {k: mu.Pista(dur) for k in ("bajo", "acordes", "mel", "perc", "voz")}
    mels = {s: mu.melodia(c.azar, tonica + 12, mu.MENOR, secc[s], bc, (tonica + 7, tonica + 22), mu.CELDAS_LENTAS, 0.1)
            for s in ("A", "B")}
    for compas, ac, sec, k, vez in seq:
        t = compas * bc * c.beat
        raiz = tonica - 12 + ac[0] - (12 if ac[0] >= 7 else 0)
        voces = mu.voz_acorde(tonica, ac, tonica + 5)
        lleno = sec in ("A", "B") and not (sec == "A" and vez == 1 and k < 4)
        if variante == 0:
            for b in range(bc * 2):        # ostinato de cuerdas en corcheas
                m = voces[(b % 3)] if b % 2 else raiz + 12
                P["acordes"].poner(c.nota("staccato", m, 0.4), t + b * 0.5 * c.beat, 0.5)
            for m in voces:
                P["acordes"].poner(c.nota("cuerdas", m - 12, bc), t, 0.4)
            if lleno:
                for m in voces:
                    P["acordes"].poner(c.nota("metal", m, 1.6), t, 0.35)
            P["perc"].poner(c.golpe("timpani", f=mu.mtof(raiz)), t, 0.8)
            P["perc"].poner(c.golpe("timpani", f=mu.mtof(raiz)), t + 2 * c.beat, 0.5)
            if lleno:
                P["perc"].poner(c.golpe("caja", tono=0.7, largo=0.4), t + c.beat, 0.4)
                P["perc"].poner(c.golpe("caja", tono=0.7, largo=0.4), t + 3 * c.beat, 0.4)
                P["perc"].poner(c.golpe("bombo", tono=0.7, largo=0.6), t, 0.8)
            P["bajo"].poner(c.nota("bajo", raiz, bc * 0.95), t, 0.6)
        elif variante == 1:
            for b in range(bc):
                tb = t + b * c.beat
                if sec != "intro":
                    P["perc"].poner(c.golpe("bombo", tono=1.0, largo=0.3, clic=0.5), tb, 0.9)
                P["perc"].poner(c.golpe("hat", abierto=True), tb + 0.5 * c.beat, 0.3)
                if b % 2:
                    P["perc"].poner(c.golpe("aplauso"), tb, 0.5)
                P["bajo"].poner(c.nota("bajo", raiz, 0.45), tb + 0.5 * c.beat, 0.8)
            for m in voces:
                P["acordes"].poner(c.nota("supersierra", m, bc * 0.98), t, 0.7)
        else:
            for b in range(bc * 2):
                P["acordes"].poner(c.nota("power", raiz + 12, 0.45), t + b * 0.5 * c.beat + c.humano(0.003), 0.6)
                P["bajo"].poner(c.nota("bajo", raiz, 0.45), t + b * 0.5 * c.beat, 0.6)
                P["perc"].poner(c.golpe("hat"), t + b * 0.5 * c.beat, 0.3)
            for s in ((0, 1.5, 2.5) if lleno else (0, 2)):
                P["perc"].poner(c.golpe("bombo", tono=0.9, largo=0.3), t + s * c.beat, 0.85)
            for s in (1, 3):
                P["perc"].poner(c.golpe("caja", tono=0.9, largo=0.25), t + s * c.beat, 0.7)
        if k == 0 and sec != "intro":
            P["perc"].poner(c.golpe("platillo", largo=1.4), t, 0.5)
    prev = None
    lead = ("metal", "pluck", "lead")[variante]
    for compas, ac, sec, k, vez in seq:
        if sec != prev and sec in mels and not (sec == "A" and vez == 1):
            _poner_melodia(c, P["mel"], mels[sec], compas * bc * c.beat, lead, 0.6)
        prev = sec
    largo = len(seq) * bc * c.beat
    _gotas(P["voz"], gotas, (1.5 * bc * c.beat, largo * 0.5))
    ef = {"mel": lambda x: mu.reverb(x, 0.3, 1.0), "voz": lambda x: mu.reverb(x, 0.5, 1.4)}
    if variante == 0:
        ef["acordes"] = lambda x: mu.reverb(x, 0.25, 1.2)
        ef["perc"] = lambda x: mu.reverb(x, 0.3, 1.2)
    if variante == 1:  # bombeo (sidechain) de los acordes y el bajo
        def bombeo(x):
            b = int(c.beat * SR)
            return [v * min(1.0, 0.25 + ((i % b) / (0.45 * b))) for i, v in enumerate(x)]
        ef["acordes"] = bombeo
    return mu.fundido(mu.masterizar(_mezclar(P, ef), 1.6), 0.02, 2.0)


def electro(semilla, variante, gotas=()):
    """Electro Chapu. 0 = house, 1 = ácido, 2 = synthwave."""
    c = mu.Compositor(semilla, (124, 132, 108)[variante])
    bc = 4
    tonica = c.azar.choice((53, 55, 57))
    i, VI, VII, iv, III = (0, "m7"), (8, "M"), (10, "M"), (5, "m7"), (3, "M")
    secc = {"intro": [i, i, i, i], "A": [i, i, VI, VII, i, i, iv, VII],
            "B": [VI, VII, III, iv, VI, VII, i, i], "fin": [i, i]}
    forma = ["intro", "A", "A", "B", "A", "B", "fin"]
    seq = _secuencia(forma, secc)
    dur = len(seq) * bc * c.beat + 3.0
    P = {k: mu.Pista(dur) for k in ("bajo", "acordes", "mel", "perc", "voz")}
    mels = {s: mu.melodia(c.azar, tonica + 12, mu.MENOR, secc[s], bc, (tonica + 7, tonica + 22), mu.CELDAS, 0.25)
            for s in ("A", "B")}
    patron_acido = [(c.azar.random() < 0.7, c.azar.choice((0, 0, 0, 12, 7, 3, 10)), c.azar.random() < 0.3) for _ in range(16)]
    for compas, ac, sec, k, vez in seq:
        t = compas * bc * c.beat
        raiz = tonica - 24 + ac[0] + (12 if ac[0] < 5 else 0)
        voces = mu.voz_acorde(tonica, ac, tonica + 4)
        intro = sec == "intro"
        for b in range(bc):
            tb = t + b * c.beat
            if variante != 2 or b % 2 == 0:
                P["perc"].poner(c.golpe("bombo", tono=1.05, largo=0.3, clic=0.4), tb, 0.9)
            if not intro:
                if variante == 2:
                    if b % 2:
                        P["perc"].poner(c.golpe("caja", tono=0.8, largo=0.35), tb, 0.6)
                elif b % 2:
                    P["perc"].poner(c.golpe("aplauso"), tb, 0.45)
            P["perc"].poner(c.golpe("hat", abierto=variante == 0), tb + 0.5 * c.beat, 0.3)
            if variante == 1:
                for q in (0.25, 0.75):
                    P["perc"].poner(c.golpe("hat"), tb + q * c.beat, 0.18)
        if variante == 0:
            for s in (0, 1.5, 2.5, 3.5) if not intro else (0, 2):
                for m in voces:
                    P["acordes"].poner(c.nota("organo", m + 12, 0.4), t + s * c.beat, 0.25)
            for b in range(bc):
                P["bajo"].poner(c.nota("bajo", raiz, 0.4), t + (b + 0.5) * c.beat, 0.8)
        elif variante == 1:
            for j, (toca, intervalo, acento) in enumerate(patron_acido):
                if toca:
                    P["bajo"].poner(c.nota("acido", raiz + 12 + intervalo, 0.24), t + j * 0.25 * c.beat,
                                    0.75 if acento else 0.5)
            if not intro and k % 2 == 0:
                for m in voces:
                    P["acordes"].poner(c.nota("pad", m + 12, bc * 2), t, 0.5)
        else:
            for m in voces:
                P["acordes"].poner(c.nota("pad", m, bc), t, 0.6)
            for j in range(16):
                m = voces[j % 3] + 12 * ((j // 3) % 2)
                P["acordes"].poner(c.nota("pluck", m + 12, 0.24), t + j * 0.25 * c.beat, 0.3)
            for b in range(bc * 2):
                P["bajo"].poner(c.nota("bajo", raiz + (12 if b % 2 else 0), 0.45), t + b * 0.5 * c.beat, 0.7)
        if k == 0 and not intro:
            P["perc"].poner(c.golpe("platillo", largo=1.2), t, 0.4)
    prev = None
    lead = ("pluck", "lead", "supersierra")[variante]
    for compas, ac, sec, k, vez in seq:
        if sec != prev and sec in mels and (sec == "B" or vez > 1):
            _poner_melodia(c, P["mel"], mels[sec], compas * bc * c.beat, lead, 0.45)
        prev = sec
    largo = len(seq) * bc * c.beat
    _gotas(P["voz"], gotas, (2 * bc * c.beat, largo * 0.6))
    ef = {"mel": lambda x: mu.retardo(x, c.beat * 0.75, 0.4, 0.35), "voz": lambda x: mu.retardo(x, c.beat * 0.5, 0.4, 0.4)}
    if variante == 2:
        ef["perc"] = lambda x: mu.reverb(x, 0.3, 0.9)
        ef["acordes"] = lambda x: mu.reverb(x, 0.3, 1.2)
    return mu.fundido(mu.masterizar(_mezclar(P, ef), 1.5), 0.02, 2.0)


# ================================================================== cortes (jingles + voz)

def cortinilla(estilo, semilla, segundos=2.2):
    """Jingle corto de la estación (golpe de acorde + percusión + arpegio)."""
    c = mu.Compositor(semilla, 120)
    p = mu.Pista(segundos)
    ton = 57
    if estilo == "banda":
        for k, m in enumerate((ton, ton + 4, ton + 7, ton + 12)):
            p.poner(c.nota("metal", m + 3, 0.3), k * 0.13, 0.6)
            p.poner(c.nota("clarinete", m + 15, 0.3), k * 0.13, 0.4)
        for m in (ton + 3, ton + 7, ton + 10, ton + 15):
            p.poner(c.nota("metal", m, 2.2), 0.55, 0.45)
        p.poner(c.golpe("platillo", largo=1.5), 0.55, 0.6)
        p.poner(c.golpe("bombo", tono=0.8, largo=0.4), 0.55, 0.9)
    elif estilo == "cumbia":
        for k in range(8):
            p.poner(c.golpe("guiro", largo=0.12 if k % 2 == 0 else 0.06), k * 0.125, 0.5)
        for k, m in enumerate((ton + 12, ton + 15, ton + 19, ton + 24)):
            p.poner(c.nota("lead", m, 0.4), 0.3 + k * 0.12, 0.6)
        for j, s in enumerate((0.0, 0.1, 0.2)):
            p.poner(c.golpe("timbal", tono=1.0 + 0.1 * j), 0.85 + s, 0.6)
    elif estilo == "gimnasio":
        p.poner(c.golpe("timpani", f=mu.mtof(38)), 0.0, 0.9)
        for m in (ton - 12, ton - 9, ton - 5, ton):
            p.poner(c.nota("metal", m, 3.0), 0.05, 0.5)
            p.poner(c.nota("cuerdas", m + 12, 3.0), 0.05, 0.5)
        p.poner(c.golpe("platillo", largo=1.8), 0.05, 0.6)
    elif estilo == "electro":
        for k in range(8):
            p.poner(c.nota("pluck", (ton + 12, ton + 15, ton + 19, ton + 22)[k % 4] + (12 if k > 3 else 0), 0.3), k * 0.125, 0.7)
        p.poner(c.golpe("bombo", tono=1.0, largo=0.4, clic=0.5), 1.0, 0.9)
        for m in (ton, ton + 3, ton + 7):
            p.poner(c.nota("supersierra", m + 12, 2.0), 1.0, 0.8)
    elif estilo == "noticias":
        for k in range(6):
            p.poner(c.nota("marimba", ton + 24 + (0, 7)[k % 2], 0.2), k * 0.15, 0.4)
        p.poner(c.golpe("timpani", f=mu.mtof(45)), 0.9, 0.8)
        for m in (ton, ton + 4, ton + 7, ton + 11):
            p.poner(c.nota("metal", m, 2.0), 0.9, 0.5)
    else:  # anuncio
        for k, m in enumerate((ton + 12, ton + 16, ton + 19, ton + 24, ton + 19, ton + 24)):
            p.poner(c.nota("marimba", m, 0.3), k * 0.16, 0.6)
    x = p.lista()
    if estilo in ("gimnasio", "noticias"):
        x = mu.reverb(x, 0.3, 1.0)
    return mu.fundido(x, 0.0, 0.4)


def cama(estilo, semilla, segundos):
    """Fondo bajito para que el locutor no hable en seco."""
    c = mu.Compositor(semilla, 100)
    p = mu.Pista(segundos)
    ton = 57
    acordes = [(0, "M"), (5, "M"), (7, "7"), (0, "M")]
    t = 0.0
    k = 0
    while t < segundos:
        ac = acordes[k % 4]
        if estilo == "noticias":
            for b in range(8):
                p.poner(c.nota("marimba", ton + 24 + (0, 12)[b % 2], 0.1), t + b * 0.3, 0.12)
            for m in mu.voz_acorde(ton, (ac[0], "m"), ton + 2):
                p.poner(c.nota("pad", m, 4.0), t, 0.35)
        elif estilo == "anuncio":
            for b, m in enumerate(mu.voz_acorde(ton, ac, ton + 7) * 2):
                p.poner(c.nota("marimba", m + (12 if b > 2 else 0), 0.4), t + b * 0.3, 0.35)
        else:
            for m in mu.voz_acorde(ton, ac, ton + 2):
                p.poner(c.nota("pad", m, 4.0), t, 0.45)
        t += 2.4
        k += 1
    return p.lista()


def corte(estilo, texto, perfil, semilla):
    """Cortinilla + locutor sobre una cama + cierre. Sin voz: solo la cortinilla
    (el texto va en pantalla de todos modos)."""
    j = cortinilla(estilo, semilla)
    v = voz(texto, perfil)
    if v is None:
        return mu.masterizar(j, 1.2)
    if estilo == "gimnasio":
        v = mu.reverb(v, 0.45, 1.3)
    inicio = len(j) * 0.55 / SR
    largo = inicio + len(v) / SR + 1.2
    p = mu.Pista(largo)
    p.poner(j, 0.0, 0.8)
    estilo_cama = estilo if estilo in ("noticias", "anuncio") else "pad"
    b = mu.fundido(cama(estilo_cama, semilla + 1, largo - inicio + 0.2), 0.5, 1.0)
    p.poner(b, inicio - 0.2, 0.3)
    p.poner(v, inicio, 1.0)
    return mu.fundido(mu.masterizar(p.lista(), 1.3), 0.0, 0.3)


def gota_sonidero(texto, perfil):
    """Saludo de sonidero que va metido en la canción (con eco al mezclar)."""
    v = voz(texto, perfil)
    return [0.8 * s for s in v] if v else None


# ================================================================== estaciones
# Todo inventado (nombres, canciones, negocios, programas). Nada de estaciones,
# marcas ni personas reales. "Real Mandil" es el club ficticio del juego.

ESTACIONES = [
    {
        "id": "ahogada", "nombre": "La Ahogada 104.9", "lema": "Puro banda y norteño, bien bañado en salsa",
        "color": (0.95, 0.45, 0.2), "genero": banda, "estilo": "banda", "voz": "grupero", "canciones_por_corte": 1,
        "canciones": [
            ("El Corrido del Bache de Vallarta", "Banda La Salsa Picosa"),
            ("Mi Troca No Arranca (Pero Te Quiero)", "Los Cuates del Periférico"),
            ("Vals de la Calandria Perdida", "Mariachi-Banda Los de Tonalá Nomás"),
        ],
        "gotas": [["¡Arre, arre, arre!"], [], []],
        "cortes": [
            ("Estás escuchando La Ahogada, ciento cuatro punto nueve. La que te moja el bolillo.", "grupero"),
            ("Tortas Ahogadas El Chorreado. Te ahogamos la torta, no los sueños. Pida su bolsita de salsa extra.", "anuncio"),
            ("Saludos a toda la raza que va atorada en López Mateos. Ánimo, compa, ya merito.", "grupero"),
            ("Llantera El Ponchado de Zapopan. Si el bache te ganó, nosotros te desquitamos. Abierto veinticuatro horas, casi.", "anuncio2"),
        ],
    },
    {
        "id": "minerva", "nombre": "Radio Minerva 88.8", "lema": "Cumbia sonidera, de la glorieta pa'l mundo",
        "color": (0.3, 0.85, 0.95), "genero": cumbia, "estilo": "cumbia", "voz": "sonidero", "canciones_por_corte": 1,
        "canciones": [
            ("Cumbia del Tren Ligero", "Sonido Galaxia Tapatía"),
            ("La Cumbia del Tejuino", "Los Acordeones de Oblatos"),
            ("Requinto en la Calzada", "Grupo Glorieta Eléctrica"),
        ],
        "gotas": [["¡Saludos hasta la colonia Santa Tere!", "¡Radio Minerva, pura cumbia sonidera!", "¡Ahí les va, pa' toda la raza!"],
                  ["¡Un saludo pa'l compa del tejuino!", "¡Esto es cumbia, señores!"],
                  ["¡Que suene ese requinto!", "¡Saludos al barrio de Analco!"]],
        "cortes": [
            ("Radio Minerva, ochenta y ocho punto ocho. Desde la glorieta, pa' todo Guadalajara y su área conurbada.", "sonidero"),
            ("Tejuino El Glaciar. Más frío que la mirada de tu ex. Con nieve de limón y su pizca de sal.", "anuncio"),
            ("Mandan saludos los muchachos del taller de Mezquitán, que dicen que su carro ya mero queda. Desde marzo.", "sonidero"),
            ("Sonido Galaxia Tapatía. Amenizamos tu quince años, tu boda y tu divorcio. Pregunte por el paquete completo.", "anuncio2"),
        ],
    },
    {
        "id": "fama", "nombre": "Fama Radio 100.0", "lema": "La fama",
        "color": (1.0, 0.82, 0.2), "genero": gimnasio, "estilo": "gimnasio", "voz": "coach", "canciones_por_corte": 1,
        "canciones": [
            ("Marcha de la Última Repetición", "Orquesta Etselente de Jalisco"),
            ("Pierna Todos los Días (Remix)", "DJ Proteína"),
            ("Pesas Pesadas", "Los Bíceps de Acero"),
        ],
        "gotas": [["Fama."], ["¡Una más! ¡Una más!"], ["¡Sin dolor no hay Fama!"]],
        "cortes": [
            ("Fama Radio, cien punto cero. Si no duele, no cuenta. Y si duele, también cuenta.", "coach"),
            ("Levántate a las cuatro de la mañana. Bueno, a las nueve. Lo importante es la actitud.", "coach"),
            ("Gimnasio El Mancuernas de Tlaquepaque. Inscripción gratis si nos traes un amigo, o si nos traes tacos.", "anuncio2"),
            ("Tu competencia no es el de al lado. Es el camión que te ganó el carril en Avenida Patria. Supéralo.", "coach"),
        ],
    },
    {
        "id": "chapu", "nombre": "Electro Chapu 107.7", "lema": "Desde Chapultepec, donde el after empieza el martes",
        "color": (0.85, 0.35, 1.0), "genero": electro, "estilo": "electro", "voz": "dj", "canciones_por_corte": 1,
        "canciones": [
            ("Glorieta en Loop", "Minerva Disco Club"),
            ("Ácido de Jamaica", "Tejuino Techno"),
            ("Atardecer en el Periférico", "Neón Tapatío"),
        ],
        "gotas": [["Electro Chapu."], [], ["Neón Tapatío."]],
        "cortes": [
            ("Electro Chapu, ciento siete punto siete. Música para manejar despacio por Chapultepec buscando dónde estacionarte.", "dj"),
            ("Café Tercera Ola. Nuestro café sabe a tierra, y eso es bueno. Pregúntale al barista, te va a explicar media hora.", "anuncio"),
            ("Son las tres de la mañana en Guadalajara. Si todavía vas manejando, saluda al de los hot dogs.", "dj"),
            ("Valet Parking El Ya Merito. Le cuidamos su carro, y a veces se lo regresamos.", "anuncio2"),
        ],
    },
    {
        "id": "chismografo", "nombre": "Chismógrafo 1460 AM", "lema": "Noticias, tráfico y lo que se dice en la tiendita",
        "color": (0.95, 0.95, 0.95), "genero": None, "estilo": "noticias", "voz": "noticias", "canciones_por_corte": 0,
        "canciones": [],
        "gotas": [],
        "cortes": [
            ("Chismógrafo, mil cuatrocientos sesenta, AM. La hora golden.", "noticias"),
            ("En noticias: el bache de Avenida Vallarta cumplió quince años. Vecinos le organizaron fiesta con mariachi.", "noticias"),
            ("Tráfico: el Periférico sigue en obras. Fuentes cercanas confirman que va a seguir en obras.", "noticias"),
            ("Insólito: el Tren Ligero llegó a tiempo. Las autoridades ya investigan qué salió mal.", "noticias"),
            ("Mueblería La Calzada. Salas, comedores y roperos que pesan más que tu deuda. Facilidades de pago hasta el dos mil cincuenta.", "anuncio"),
            ("Clima: en Guadalajara hace calor. En la noche, también. Lleve su suéter de todos modos, por si acaso.", "noticias"),
            ("Deportes: el Real Mandil perdió otra vez, pero jugó bonito. La afición pide paciencia. La directiva pide tortas.", "noticias"),
            ("Seguros Ya Valió. Cobertura contra baches, topes y el que se pasa el alto. Porque en esta ciudad, ya valió.", "anuncio2"),
            ("Exclusiva: una señora de Tlaquepaque asegura haber encontrado estacionamiento en el centro a la primera. La ciencia no lo explica.", "noticias"),
        ],
    },
]


# ================================================================== salida

def guardar(nombre, x):
    os.makedirs(SALIDA, exist_ok=True)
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
    print("%-26s %6.1f s  %6.1f KB" % (nombre, len(x) / SR, os.path.getsize(ogg) / 1024), flush=True)
    return nombre + ".ogg"


def _cadena(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'


def escribir_tres(e, canciones, cortes):
    ext = ['[ext_resource type="Script" path="res://scripts/sonido/estacion_radio.gd" id="1"]']
    ids_c, ids_k = [], []
    n = 2
    for archivo in canciones:
        ext.append('[ext_resource type="AudioStream" path="%s%s" id="%d"]' % (RES, archivo, n))
        ids_c.append('ExtResource("%d")' % n)
        n += 1
    for archivo in cortes:
        ext.append('[ext_resource type="AudioStream" path="%s%s" id="%d"]' % (RES, archivo, n))
        ids_k.append('ExtResource("%d")' % n)
        n += 1
    r, g, b = e["color"]
    lineas = ['[gd_resource type="Resource" script_class="EstacionRadio" format=3]', ""] + ext + ["", "[resource]",
        'script = ExtResource("1")',
        "nombre = %s" % _cadena(e["nombre"]),
        "lema = %s" % _cadena(e["lema"]),
        "color = Color(%.3f, %.3f, %.3f, 1)" % (r, g, b),
        "canciones = Array[AudioStream]([%s])" % ", ".join(ids_c),
        "titulos = PackedStringArray(%s)" % ", ".join(_cadena("«%s» — %s" % t) for t in e["canciones"]),
        "cortes = Array[AudioStream]([%s])" % ", ".join(ids_k),
        "textos_cortes = PackedStringArray(%s)" % ", ".join(_cadena(t) for t, _ in e["cortes"]),
        "canciones_por_corte = %d" % e["canciones_por_corte"],
        ""]
    ruta = os.path.join(SALIDA, "estacion_%s.tres" % e["id"])
    with open(ruta, "w", encoding="utf-8") as f:
        f.write("\n".join(lineas))


def estatica():
    azar = random.Random(7)
    x = mu.estatica(azar, int(0.45 * SR))
    return mu.fundido(mu.masterizar(x, 1.0, 0.6), 0.01, 0.2)


def main():
    filtro = sys.argv[1:]
    print("voz:", "espeak-ng" if ESPEAK else "SIN voz (solo jingles + subtítulos)")
    if not filtro or "estatica" in filtro:
        guardar("radio_estatica", estatica())
    for k, e in enumerate(ESTACIONES):
        if filtro and e["id"] not in filtro:
            continue
        canciones, cortes = [], []
        for v, _ in enumerate(e["canciones"]):
            textos = e["gotas"][v] if v < len(e["gotas"]) else []
            gotas = [gota_sonidero(t, e["voz"]) for t in textos]
            x = e["genero"](1000 * k + 17 * v + 3, v, gotas)
            canciones.append(guardar("%s_cancion_%d" % (e["id"], v + 1), x))
        for j, (texto, perfil) in enumerate(e["cortes"]):
            estilo = "anuncio" if perfil.startswith("anuncio") else e["estilo"]
            cortes.append(guardar("%s_corte_%d" % (e["id"], j + 1), corte(estilo, texto, perfil, 500 * k + j)))
        escribir_tres(e, canciones, cortes)
    total = sum(os.path.getsize(os.path.join(SALIDA, f)) for f in os.listdir(SALIDA) if f.endswith(".ogg"))
    print("total radio: %.2f MB" % (total / 1048576))


if __name__ == "__main__":
    main()
