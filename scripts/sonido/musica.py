"""Sintetizador y compositor mínimo para la radio de Karavun (Python puro).

Instrumentos hechos de osciladores (diente de sierra/cuadrada con polyBLEP,
senos), filtros (SVF de Zavalishin, biquad), cuerda pulsada Karplus-Strong y
ruido. Las notas se guardan en caché (misma nota, mismo largo = mismo arreglo),
así una canción de 80 s se arma en pocos segundos sumando notas ya hechas.

Lo usa scripts/sonido/generar_radio.py. Nada de samples de terceros.
"""
import math
import random
import zlib
from array import array

SR = 22050
TAU = 2.0 * math.pi


def mtof(m):
    return 440.0 * 2.0 ** ((m - 69) / 12.0)


# ------------------------------------------------------------------ osciladores

def _avance(f, n, vib):
    """Incrementos de fase por muestra (con vibrato opcional: (hz, cents, retraso_s))."""
    dt = f / SR
    if not vib:
        return None, dt
    hz, cents, retraso = vib
    prof = 2.0 ** (cents / 1200.0) - 1.0
    r0 = int(retraso * SR)
    w = TAU * hz / SR
    out = [dt] * n
    for i in range(r0, n):
        rampa = min(1.0, (i - r0) / (0.25 * SR))
        out[i] = dt * (1.0 + prof * rampa * math.sin(w * (i - r0)))
    return out, dt


def sierra(f, n, fase=0.0, vib=None):
    dts, dt = _avance(f, n, vib)
    p = fase % 1.0
    y = [0.0] * n
    for i in range(n):
        if dts is not None:
            dt = dts[i]
        v = 2.0 * p - 1.0
        if p < dt:
            t = p / dt
            v -= t + t - t * t - 1.0
        elif p > 1.0 - dt:
            t = (p - 1.0) / dt
            v -= t * t + t + t + 1.0
        y[i] = v
        p += dt
        if p >= 1.0:
            p -= 1.0
    return y


def cuadrada(f, n, ancho=0.5, fase=0.0, vib=None):
    a = sierra(f, n, fase, vib)
    b = sierra(f, n, fase + ancho, vib)
    return [x - z for x, z in zip(a, b)]


def seno(f, n, fase=0.0, vib=None):
    dts, dt = _avance(f, n, vib)
    p = fase
    y = [0.0] * n
    for i in range(n):
        y[i] = math.sin(TAU * p)
        p += dt if dts is None else dts[i]
    return y


def ruido(n, azar):
    return [azar.uniform(-1.0, 1.0) for _ in range(n)]


# ------------------------------------------------------------------ envolventes y filtros

def adsr(n, a=0.005, d=0.1, s=0.7, r=0.05, curva=1.0):
    """Ataque, decaimiento a `s`, sostenido y relajación al final (todo dentro de n)."""
    na, nd, nr = max(1, int(a * SR)), max(1, int(d * SR)), max(1, int(r * SR))
    y = [0.0] * n
    for i in range(n):
        if i < na:
            v = i / na
        elif i < na + nd:
            v = 1.0 - (1.0 - s) * ((i - na) / nd) ** curva
        else:
            v = s
        if i >= n - nr:
            v *= (n - i) / nr
        y[i] = v
    return y


def caida(n, tau, a=0.002):
    """Golpe: ataque corto y caída exponencial (tau en s)."""
    na = max(1, int(a * SR))
    k = math.exp(-1.0 / (tau * SR))
    y = [0.0] * n
    v = 1.0
    for i in range(n):
        y[i] = (i / na if i < na else 1.0) * v
        v *= k
    return y


def mult(x, e):
    return [a * b for a, b in zip(x, e)]


def svf(x, corte, q=0.707, modo="bajo", env=None, cantidad=0.0, bloque=16):
    """Filtro de estado variable (TPT). corte en Hz; si hay `env`, el corte es
    corte + cantidad*env[i] (recalculado cada `bloque` muestras)."""
    n = len(x)
    k = 1.0 / q
    ic1 = ic2 = 0.0
    y = [0.0] * n
    a1 = a2 = a3 = 0.0
    lim = SR * 0.45
    for i in range(n):
        if i % bloque == 0:
            fc = corte + (cantidad * env[i] if env is not None else 0.0)
            fc = min(max(fc, 20.0), lim)
            g = math.tan(math.pi * fc / SR)
            a1 = 1.0 / (1.0 + g * (g + k))
            a2 = g * a1
            a3 = g * a2
        v0 = x[i]
        v3 = v0 - ic2
        v1 = a1 * ic1 + a2 * v3
        v2 = ic2 + a2 * ic1 + a3 * v3
        ic1 = 2.0 * v1 - ic1
        ic2 = 2.0 * v2 - ic2
        if modo == "bajo":
            y[i] = v2
        elif modo == "banda":
            y[i] = v1
        else:
            y[i] = v0 - k * v1 - v2
    return y


def saturar(x, drive=2.0):
    t = math.tanh(drive)
    return [math.tanh(drive * v) / t for v in x]


def retardo(x, seg, realim=0.35, mezcla=0.35, tono=3500.0):
    """Eco con realimentación (con paso bajo en la vuelta, como cinta)."""
    d = max(1, int(seg * SR))
    n = len(x)
    linea = [0.0] * d
    a = math.exp(-TAU * tono / SR)
    s = 0.0
    y = [0.0] * n
    j = 0
    for i in range(n):
        eco = linea[j]
        s = (1.0 - a) * eco + a * s
        linea[j] = x[i] + realim * s
        y[i] = x[i] + mezcla * s
        j += 1
        if j == d:
            j = 0
    return y


def reverb(x, mezcla=0.25, largo=0.8):
    """Schroeder chiquito: 4 peines en paralelo + 2 pasa-todo."""
    n = len(x)
    peines = [int(SR * t) for t in (0.0297, 0.0371, 0.0411, 0.0437)]
    salida = [0.0] * n
    for d in peines:
        g = 0.001 ** (d / SR / largo)
        linea = [0.0] * d
        j = 0
        lp = 0.0
        for i in range(n):
            v = linea[j]
            lp = 0.7 * v + 0.3 * lp
            linea[j] = x[i] + g * lp
            salida[i] += v
            j += 1
            if j == d:
                j = 0
    for d, g in ((int(SR * 0.005), 0.7), (int(SR * 0.0017), 0.7)):
        linea = [0.0] * d
        j = 0
        for i in range(n):
            v = linea[j]
            u = salida[i] + g * v
            linea[j] = u
            salida[i] = v - g * u
            j += 1
            if j == d:
                j = 0
    return [a + mezcla * 0.25 * b for a, b in zip(x, salida)]


# ------------------------------------------------------------------ instrumentos (una nota)

def karplus(f, n, azar, brillo=0.5, decaimiento=0.996):
    p = max(2, int(SR / f))
    linea = [azar.uniform(-1, 1) for _ in range(p)]
    # brillo: suaviza la excitación
    for _ in range(int((1.0 - brillo) * 3)):
        linea = [(linea[i] + linea[i - 1]) * 0.5 for i in range(p)]
    y = [0.0] * n
    j = 0
    prev = 0.0
    for i in range(n):
        v = linea[j]
        y[i] = v
        nv = decaimiento * 0.5 * (v + prev)
        prev = v
        linea[j] = nv
        j += 1
        if j == p:
            j = 0
    return y


def inst_tuba(f, n, azar):
    x = [0.6 * a + 0.4 * b for a, b in zip(cuadrada(f, n), sierra(f, n))]
    e = adsr(n, 0.012, 0.12, 0.65, 0.04)
    return mult(svf(x, 220.0, 0.9, env=e, cantidad=500.0), e)


def inst_metal(f, n, azar):
    """Trompeta/trombón de banda: dos sierras, el filtro abre con el soplido."""
    v = (5.5, 18.0, 0.18)
    x = [a + b for a, b in zip(sierra(f, n, 0.0, v), sierra(f * 1.004, n, 0.3, v))]
    e = adsr(n, 0.03, 0.15, 0.75, 0.05)
    return mult(svf(x, 500.0, 1.1, env=e, cantidad=2600.0), [0.5 * a for a in e])


def inst_clarinete(f, n, azar):
    x = cuadrada(f, n, 0.5, 0.0, (5.0, 14.0, 0.2))
    e = adsr(n, 0.02, 0.1, 0.8, 0.05)
    return mult(svf(x, 2600.0, 0.8), [0.5 * a for a in e])


def inst_acordeon(f, n, azar):
    t = (5.8, 6.0, 0.0)
    x = [a + b + 0.5 * c for a, b, c in zip(sierra(f, n, 0.0), sierra(f * 1.006, n, 0.4),
                                             cuadrada(f * 0.5, n, 0.3, 0.0, t))]
    x = svf(svf(x, 3200.0, 0.9), 180.0, 0.7, "alto")
    e = adsr(n, 0.015, 0.06, 0.85, 0.04)
    trem = [1.0 + 0.12 * math.sin(TAU * 6.0 * i / SR) for i in range(n)]
    return [a * b * c * 0.33 for a, b, c in zip(x, e, trem)]


def inst_organo(f, n, azar):
    x = [0.6 * a + 0.3 * b + 0.18 * c + 0.1 * d for a, b, c, d in
         zip(seno(f, n), seno(2 * f, n), seno(3 * f, n), seno(4 * f, n))]
    return mult(x, adsr(n, 0.004, 0.05, 0.8, 0.02))


def inst_teclado(f, n, azar):
    """Teclado de cumbia: cuadrada estrecha, ataque seco (para acordes cortos)."""
    x = cuadrada(f, n, 0.3)
    e = caida(n, 0.18)
    return mult(svf(x, 900.0, 0.8, env=e, cantidad=2200.0), [0.4 * a for a in e])


def inst_lead(f, n, azar):
    """Lead de sonidero: cuadrada con vibrato y portamento corto."""
    x = [0.7 * a + 0.3 * b for a, b in zip(cuadrada(f, n, 0.5, 0.0, (5.5, 25.0, 0.12)),
                                           sierra(f * 2.0, n, 0.0, (5.5, 25.0, 0.12)))]
    e = adsr(n, 0.01, 0.1, 0.75, 0.05)
    return mult(svf(x, 2800.0, 1.2), [0.38 * a for a in e])


def inst_bajo(f, n, azar):
    x = [0.8 * a + 0.35 * b for a, b in zip(seno(f, n), sierra(f, n))]
    e = adsr(n, 0.006, 0.15, 0.6, 0.04)
    return mult(svf(x, 600.0, 0.8), e)


def inst_guitarra(f, n, azar):
    return [0.6 * v for v in karplus(f, n, azar, 0.7, 0.995)]


def inst_bajo_sexto(f, n, azar):
    return [0.5 * v for v in svf(karplus(f, n, azar, 0.4, 0.993), 2500.0)]


def inst_supersierra(f, n, azar):
    acum = [0.0] * n
    for d, fase in ((1.0, 0.0), (1.007, 0.21), (0.993, 0.53), (1.013, 0.77), (0.988, 0.37)):
        for i, v in enumerate(sierra(f * d, n, fase)):
            acum[i] += v
    e = adsr(n, 0.01, 0.2, 0.7, 0.08)
    return mult(svf(acum, 3200.0, 0.8), [0.16 * a for a in e])


def inst_cuerdas(f, n, azar):
    v = (5.0, 8.0, 0.1)
    acum = [a + b + c for a, b, c in zip(sierra(f, n, 0.0, v), sierra(f * 1.005, n, 0.4, v),
                                         sierra(f * 0.996, n, 0.7, v))]
    e = adsr(n, 0.25, 0.3, 0.85, 0.25)
    return mult(svf(acum, 2400.0, 0.7), [0.18 * a for a in e])


def inst_staccato(f, n, azar):
    """Cuerdas cortas (ostinato épico)."""
    acum = [a + b for a, b in zip(sierra(f, n), sierra(f * 1.005, n, 0.4))]
    e = adsr(n, 0.006, 0.08, 0.3, 0.03)
    return mult(svf(acum, 1800.0, 0.8, env=e, cantidad=1500.0), [0.3 * a for a in e])


def inst_acido(f, n, azar):
    x = sierra(f, n)
    e = caida(n, 0.12)
    return mult(svf(x, 300.0, 6.0, env=e, cantidad=azar.uniform(1200.0, 3200.0)), [0.45 * (0.3 + 0.7 * a) for a in e])


def inst_pluck(f, n, azar):
    x = [a + 0.5 * b for a, b in zip(cuadrada(f, n, 0.25), sierra(f * 2.0, n))]
    e = caida(n, 0.15)
    return mult(svf(x, 600.0, 2.5, env=e, cantidad=3500.0), [0.3 * a for a in e])


def inst_marimba(f, n, azar):
    e1 = caida(n, 0.35)
    e2 = caida(n, 0.06)
    return [0.6 * (a * b + 0.4 * c * d) for a, b, c, d in zip(seno(f, n), e1, seno(f * 3.98, n), e2)]


def inst_power(f, n, azar):
    """Guitarra de gimnasio: quinta saturada."""
    x = [a + 0.8 * b + 0.6 * c for a, b, c in zip(sierra(f, n), sierra(f * 1.498, n, 0.3), sierra(f * 0.5, n, 0.6))]
    x = saturar(svf(x, 2200.0, 0.8), 4.0)
    e = adsr(n, 0.005, 0.1, 0.8, 0.03)
    return mult(svf(x, 3000.0), [0.28 * a for a in e])


def inst_pad(f, n, azar):
    acum = [a + b for a, b in zip(sierra(f, n), sierra(f * 1.008, n, 0.5))]
    e = adsr(n, 0.4, 0.3, 0.8, 0.4)
    return mult(svf(acum, 1400.0, 0.7), [0.15 * a for a in e])


INSTRUMENTOS = {k[5:]: v for k, v in globals().items() if k.startswith("inst_")}


# ------------------------------------------------------------------ percusiones

def bombo(azar, tono=1.0, largo=0.35, clic=0.3):
    n = int(largo * SR)
    p = 0.0
    y = [0.0] * n
    for i in range(n):
        t = i / SR
        f = (45.0 + 110.0 * math.exp(-t * 28.0)) * tono
        p += f / SR
        y[i] = math.sin(TAU * p) * math.exp(-t * 7.0 / largo * 0.35)
    c = svf(ruido(int(0.01 * SR), azar), 3000.0, 0.7)
    for i, v in enumerate(c):
        y[i] += clic * v * (1 - i / len(c))
    return y


def caja(azar, tono=1.0, largo=0.22, cuerpo=0.5):
    n = int(largo * SR)
    r = svf(ruido(n, azar), 1800.0 * tono, 0.6, "alto")
    t = seno(190.0 * tono, n)
    e = caida(n, largo * 0.3)
    e2 = caida(n, 0.05)
    return [0.7 * (a * b + cuerpo * c * d) for a, b, c, d in zip(r, e, t, e2)]


def hat(azar, abierto=False):
    n = int((0.3 if abierto else 0.05) * SR)
    r = svf(ruido(n, azar), 7000.0, 0.8, "alto")
    return mult(r, [0.45 * v for v in caida(n, 0.12 if abierto else 0.018)])


def aplauso(azar):
    n = int(0.25 * SR)
    r = svf(ruido(n, azar), 1500.0, 1.2, "banda")
    e = [0.0] * n
    for k, o in enumerate((0, 0.011, 0.022)):
        oi = int(o * SR)
        for i in range(oi, n):
            e[i] = max(e[i], math.exp(-(i - oi) / SR / (0.006 if k < 2 else 0.06)))
    return [1.4 * a * b for a, b in zip(r, e)]


def guiro(azar, largo=0.12):
    """Raspada: ruido en banda modulado por las estrías (~45 Hz)."""
    n = int(largo * SR)
    r = svf(ruido(n, azar), 3800.0, 1.5, "banda")
    e = adsr(n, 0.02, 0.02, 0.9, 0.03)
    return [0.9 * a * b * (0.55 + 0.45 * math.sin(TAU * 48.0 * i / SR)) for i, (a, b) in enumerate(zip(r, e))]


def cencerro(azar):
    n = int(0.18 * SR)
    x = [a + b for a, b in zip(cuadrada(560, n), cuadrada(845, n))]
    return mult(svf(x, 900.0, 3.0, "banda"), [0.35 * v for v in caida(n, 0.06)])


def timbal(azar, tono=1.0):
    n = int(0.3 * SR)
    p = 0.0
    y = [0.0] * n
    for i in range(n):
        p += 420.0 * tono * (1 + 0.15 * math.exp(-i / SR * 40)) / SR
        y[i] = math.sin(TAU * p)
    r = svf(ruido(n, azar), 2500.0, 1.0, "banda")
    return [0.5 * (a + 0.5 * b) * c for a, b, c in zip(y, r, caida(n, 0.09))]


def platillo(azar, largo=0.6):
    n = int(largo * SR)
    r = svf(ruido(n, azar), 5000.0, 0.6, "alto")
    return mult(r, [0.35 * v for v in caida(n, largo * 0.35)])


def timpani(azar, f=55.0):
    n = int(1.2 * SR)
    x = [a + 0.5 * b + 0.25 * c for a, b, c in zip(seno(f, n), seno(f * 1.5, n), seno(f * 1.99, n))]
    r = svf(ruido(n, azar), 400.0, 0.7)
    return [0.9 * (a + 0.4 * b) * e for a, b, e in zip(x, r, caida(n, 0.4))]


def estatica(azar, n):
    r = ruido(n, azar)
    r = svf(r, 2500.0, 0.5, "banda")
    return [v * (0.6 + 0.4 * math.sin(TAU * 60.0 * i / SR)) for i, v in enumerate(r)]


# ------------------------------------------------------------------ armado

class Pista:
    """Buffer largo (array de doubles) donde se pegan notas y golpes."""

    def __init__(self, segundos):
        self.n = int(segundos * SR)
        self.buf = array("d", bytes(8 * self.n))

    def poner(self, x, t, g=1.0):
        i = int(t * SR)
        if i < 0:
            x = x[-i:]
            i = 0
        m = min(len(x), self.n - i)
        if m <= 0:
            return
        seg = self.buf[i:i + m]
        self.buf[i:i + m] = array("d", [a + g * b for a, b in zip(seg, x)])

    def lista(self):
        return list(self.buf)


class Compositor:
    """Ayudante con caché de notas y percusiones para una canción."""

    def __init__(self, semilla, bpm):
        self.azar = random.Random(semilla)
        self.bpm = bpm
        self.beat = 60.0 / bpm
        self._cache = {}

    def nota(self, inst, midi, beats):
        n = max(1, int(beats * self.beat * SR))
        clave = (inst, round(midi, 2), n)
        if clave not in self._cache:
            self._cache[clave] = INSTRUMENTOS[inst](mtof(midi), n, random.Random(zlib.crc32(repr(clave).encode())))
        return self._cache[clave]

    def golpe(self, nombre, variante=0, **kw):
        clave = (nombre, variante, tuple(sorted(kw.items())))
        if clave not in self._cache:
            fn = GOLPES[nombre]
            self._cache[clave] = fn(random.Random(zlib.crc32(repr(clave).encode())), **kw)
        return self._cache[clave]

    def humano(self, s=0.006):
        return self.azar.uniform(-s, s)


GOLPES = {"bombo": bombo, "caja": caja, "hat": hat, "aplauso": aplauso, "guiro": guiro,
          "cencerro": cencerro, "timbal": timbal, "platillo": platillo, "timpani": timpani}


# ------------------------------------------------------------------ armonía y melodía

ACORDES = {"M": (0, 4, 7), "m": (0, 3, 7), "7": (0, 4, 7, 10), "m7": (0, 3, 7, 10), "5": (0, 7, 12)}
MAYOR = (0, 2, 4, 5, 7, 9, 11)
MENOR = (0, 2, 3, 5, 7, 8, 10)
MENOR_ARM = (0, 2, 3, 5, 7, 8, 11)


def tonos_acorde(tonica, acorde):
    raiz, tipo = acorde
    return [tonica + raiz + i for i in ACORDES[tipo]]


def voz_acorde(tonica, acorde, centro):
    """Inversión cercana a `centro` (midi)."""
    notas = []
    for t in tonos_acorde(tonica, acorde)[:3]:
        while t < centro - 6:
            t += 12
        while t > centro + 6:
            t -= 12
        notas.append(t)
    return sorted(notas)


def _escala_cerca(tonica, escala, m):
    """Grados de la escala en todo el rango."""
    return [tonica + o * 12 + g for o in range(-4, 5) for g in escala]


def ritmo_motivo(azar, beats, celdas, silencio=0.15):
    """Motivo rítmico de `beats` tiempos armado por celdas de 1 tiempo."""
    r = []
    for b in range(beats):
        if b > 0 and azar.random() < silencio:
            continue
        for s, d in azar.choice(celdas):
            r.append((b + s, d))
    return r


CELDAS = [[(0, 1)], [(0, 0.5), (0.5, 0.5)], [(0, 0.75), (0.75, 0.25)], [(0, 0.5), (0.5, 0.25), (0.75, 0.25)],
          [(0.5, 0.5)], [(0, 0.25), (0.25, 0.25), (0.5, 0.5)]]
CELDAS_LENTAS = [[(0, 1)], [(0, 0.5), (0.5, 0.5)], [(0, 1.0)], [(0.5, 0.5)]]


def melodia(azar, tonica, escala, prog, beats_compas, rango, celdas=CELDAS, silencio=0.15):
    """Melodía por frases de 2 compases que repiten un motivo (A A' B A'') y
    cierran en la fundamental. prog: un acorde por compás. Devuelve
    [(inicio_beats, dur_beats, midi)]."""
    lo, hi = rango
    grados = [g for g in _escala_cerca(tonica, escala, 0) if lo <= g <= hi]
    largo = 2 * beats_compas
    motivo_a = ritmo_motivo(azar, largo, celdas, silencio)
    motivo_b = ritmo_motivo(azar, largo, celdas, silencio)
    contorno = [azar.choice((-2, -1, -1, 1, 1, 2, 0, 3, -3)) for _ in range(64)]
    notas = []
    actual = min(grados, key=lambda g: abs(g - (lo + hi) / 2))
    for frase in range(0, len(prog), 2):
        k = (frase // 2) % 4
        motivo = motivo_b if k == 2 else motivo_a
        ultima = k == 3 or frase + 2 >= len(prog)
        pasos = len(motivo)
        for j, (s, d) in enumerate(motivo):
            compas = frase + int(s // beats_compas)
            if compas >= len(prog):
                break
            acorde = prog[compas]
            idx = grados.index(actual) if actual in grados else 0
            mov = contorno[(j + (5 if k == 1 else 0)) % len(contorno)]
            idx = min(max(idx + mov, 0), len(grados) - 1)
            cand = grados[idx]
            fuerte = abs(s - round(s)) < 1e-6 and (round(s) % beats_compas in (0, beats_compas // 2))
            if fuerte or (ultima and j == pasos - 1):
                tonos = [t for t in grados if (t - tonica - acorde[0]) % 12 in [i % 12 for i in ACORDES[acorde[1]]]]
                if ultima and j == pasos - 1:
                    tonos = [t for t in grados if (t - tonica - acorde[0]) % 12 == 0] or tonos
                if tonos:
                    cand = min(tonos, key=lambda t: abs(t - cand))
            if ultima and j == pasos - 1:
                d = max(d, (frase + 2) * beats_compas - (frase * beats_compas + s))
            actual = cand
            notas.append((frase * beats_compas + s, d * 0.95, cand))
    return notas


def tercera_abajo(tonica, escala, m):
    """Segunda voz en terceras (diatónica), la marca de la banda y el norteño."""
    grados = _escala_cerca(tonica, escala, 0)
    if m in grados:
        return grados[grados.index(m) - 2]
    return m - 3


def masterizar(x, drive=1.6, pico=0.9, brillo=7500.0):
    """Paso bajo suave (sonido de radio, menos siseo) + saturación + normalizado."""
    x = svf(x, brillo, 0.6)
    m = max(1e-9, max(abs(v) for v in x))
    t = math.tanh(drive)
    y = [math.tanh(drive * v / m) / t for v in x]
    m2 = max(1e-9, max(abs(v) for v in y))
    return [v * pico / m2 for v in y]


def fundido(x, entrada_s=0.0, salida_s=0.0):
    n = len(x)
    ne, ns = int(entrada_s * SR), int(salida_s * SR)
    for i in range(min(ne, n)):
        x[i] *= i / ne
    for i in range(min(ns, n)):
        x[n - 1 - i] *= i / ns
    return x
