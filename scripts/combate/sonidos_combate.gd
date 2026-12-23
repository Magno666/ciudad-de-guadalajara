class_name SonidosCombate
extends RefCounted
## Sonidos del combate sintetizados al arrancar (sin archivos, como los de
## scripts/sonido/generar_sonidos.py pero en memoria): golpe, aire (golpe que
## no pega), batazo, disparo, clic sin balas, recarga y el "trombón triste" de
## la muerte. Se tocan con el autoload Sonido: Sonido.efecto(stream, pos, db, tono).
## Generarlos todos cuesta ~10 ms una sola vez.

const HZ := 22050

var golpe: AudioStreamWAV
var aire: AudioStreamWAV
var batazo: AudioStreamWAV
var disparo: AudioStreamWAV
var clic: AudioStreamWAV
var recarga: AudioStreamWAV
var funado: AudioStreamWAV

var _azar := RandomNumberGenerator.new()
static var _comun: SonidosCombate = null


static func limpiar() -> void:
	_comun = null


## Una sola copia para todos (jugador y enemigos).
static func comun() -> SonidosCombate:
	if _comun == null:
		_comun = SonidosCombate.new()
	return _comun


func _init() -> void:
	_azar.seed = 7
	golpe = _golpe()
	aire = _aire()
	batazo = _batazo()
	disparo = _disparo()
	clic = _clic(0.0)
	recarga = _recarga()
	funado = _trombon()


func _wav(muestras: PackedFloat32Array) -> AudioStreamWAV:
	var datos := PackedByteArray()
	datos.resize(muestras.size() * 2)
	for i in muestras.size():
		datos.encode_s16(i * 2, int(clampf(muestras[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = HZ
	w.stereo = false
	w.data = datos
	return w


## Golpe al cuerpo: "tump" grave (seno que cae de 140 a 60 Hz) + ruido
## filtrado muy corto.
func _golpe() -> AudioStreamWAV:
	var n := int(HZ * 0.16)
	var m := PackedFloat32Array()
	m.resize(n)
	var fase := 0.0
	var lp := 0.0
	for i in n:
		var t := float(i) / HZ
		fase += TAU * lerpf(140.0, 60.0, minf(t / 0.12, 1.0)) / HZ
		lp = lerpf(lp, _azar.randf_range(-1.0, 1.0), 0.25)
		m[i] = sin(fase) * exp(-t * 28.0) * 0.9 + lp * exp(-t * 70.0) * 1.4
	return _wav(m)


## Aire: ruido que sube y baja (el puño que no pega).
func _aire() -> AudioStreamWAV:
	var n := int(HZ * 0.2)
	var m := PackedFloat32Array()
	m.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / n
		lp = lerpf(lp, _azar.randf_range(-1.0, 1.0), lerpf(0.05, 0.3, sin(t * PI)))
		m[i] = lp * sin(t * PI) * 0.8
	return _wav(m)


## Batazo: crujido de madera (resonancias de 520 y 900 Hz) + golpe grave.
func _batazo() -> AudioStreamWAV:
	var n := int(HZ * 0.3)
	var m := PackedFloat32Array()
	m.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / HZ
		lp = lerpf(lp, _azar.randf_range(-1.0, 1.0), 0.5)
		var madera := (sin(TAU * 520.0 * t) + 0.6 * sin(TAU * 905.0 * t)) * exp(-t * 22.0)
		m[i] = madera * 0.5 + lp * exp(-t * 60.0) + sin(TAU * 75.0 * t) * exp(-t * 18.0) * 0.6
	return _wav(m)


## Disparo: chasquido de ruido blanco + estampido grave + cola que se apaga
## (eco de calle).
func _disparo() -> AudioStreamWAV:
	var n := int(HZ * 0.55)
	var m := PackedFloat32Array()
	m.resize(n)
	var lp := 0.0
	var lp2 := 0.0
	var fase := 0.0
	for i in n:
		var t := float(i) / HZ
		var r := _azar.randf_range(-1.0, 1.0)
		lp = lerpf(lp, r, 0.35)
		lp2 = lerpf(lp2, r, 0.04)
		fase += TAU * lerpf(110.0, 45.0, minf(t / 0.2, 1.0)) / HZ
		var chasquido := r * exp(-t * 180.0) * 1.3
		var estampido := sin(fase) * exp(-t * 14.0) * 1.1
		var cola := lp2 * exp(-t * 7.0) * 2.2 + lp * exp(-t * 30.0) * 0.6
		m[i] = chasquido + estampido + cola
	return _wav(m)


## Clic metálico seco (sin balas); `extra` desplaza el tono.
func _clic(extra: float) -> AudioStreamWAV:
	var n := int(HZ * 0.05)
	var m := PackedFloat32Array()
	m.resize(n)
	for i in n:
		var t := float(i) / HZ
		m[i] = (sin(TAU * (2400.0 + extra) * t) * 0.5 + _azar.randf_range(-1.0, 1.0) * 0.5) * exp(-t * 160.0)
	return _wav(m)


## Recarga: dos clics (sacar y meter el cargador).
func _recarga() -> AudioStreamWAV:
	var a := int(HZ * 0.05)
	var n := int(HZ * 0.4)
	var m := PackedFloat32Array()
	m.resize(n)
	for i in a:
		var t := float(i) / HZ
		var v := _azar.randf_range(-1.0, 1.0) * exp(-t * 120.0)
		m[i] = v * 0.7 + sin(TAU * 1700.0 * t) * exp(-t * 90.0) * 0.4
		m[i + int(HZ * 0.3)] = v * 0.9 + sin(TAU * 2300.0 * t) * exp(-t * 110.0) * 0.5
	return _wav(m)


## "Wah wah wah waaah" (trombón triste) para TE FUNARON: cuatro notas que
## bajan, con armónicos y un vibrato en la última.
func _trombon() -> AudioStreamWAV:
	var notas := [[311.1, 0.42], [293.7, 0.42], [277.2, 0.42], [261.6, 1.3]]
	var total := 0.0
	for nt in notas:
		total += nt[1]
	var m := PackedFloat32Array()
	m.resize(int(HZ * total))
	var i := 0
	var fase := 0.0
	for j in notas.size():
		var f: float = notas[j][0]
		var dur: float = notas[j][1]
		var cuantas := int(HZ * dur)
		for q in cuantas:
			if i >= m.size():
				break
			var t := float(q) / HZ
			var vib := 1.0 + (0.025 * sin(TAU * 5.5 * t) if j == notas.size() - 1 and t > 0.25 else 0.0)
			var caida := 1.0 - 0.06 * minf(t / dur, 1.0)
			fase += TAU * f * vib * caida / HZ
			var env := minf(t / 0.04, 1.0) * (1.0 - smoothstep(dur - 0.08, dur, t))
			var v := sin(fase) + 0.55 * sin(2.0 * fase) + 0.35 * sin(3.0 * fase) + 0.2 * sin(4.0 * fase)
			m[i] = v * env * 0.33
			i += 1
	return _wav(m)
