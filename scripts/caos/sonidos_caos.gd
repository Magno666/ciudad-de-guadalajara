class_name SonidosCaos
extends RefCounted
## Sonidos del caos sintetizados al arrancar (como SonidosCombate): estruendo
## de explosión (golpe grave + ruido filtrado que se apaga despacio, con
## crujidos), grito de pánico y chisporroteo de fuego. ~20 ms una sola vez.

const HZ := 22050

var estruendo: AudioStreamWAV
var estruendo_lejos: AudioStreamWAV
var grito: AudioStreamWAV
var grito_2: AudioStreamWAV

var _azar := RandomNumberGenerator.new()
static var _comun: SonidosCaos = null


static func comun() -> SonidosCaos:
	if _comun == null:
		_comun = SonidosCaos.new()
	return _comun


static func limpiar() -> void:
	_comun = null


func _init() -> void:
	_azar.seed = 11
	estruendo = _estruendo(1.0)
	estruendo_lejos = _estruendo(0.45)
	grito = _grito(820.0, 0.75)
	grito_2 = _grito(610.0, 0.9)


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


## `brillo` 1 = de cerca (con el chasquido y crujidos), menos = de lejos (solo el retumbo).
func _estruendo(brillo: float) -> AudioStreamWAV:
	var dur := 2.2
	var n := int(HZ * dur)
	var m := PackedFloat32Array()
	m.resize(n)
	var fase := 0.0
	var lp1 := 0.0
	var lp2 := 0.0
	var lp3 := 0.0
	var crujido := 0.0
	for i in n:
		var t := float(i) / HZ
		var r := _azar.randf_range(-1.0, 1.0)
		# ruido pasado por tres filtros pasa-bajas: retumbo que se oscurece
		var corte := lerpf(0.35 * brillo + 0.05, 0.02, minf(t / 1.2, 1.0))
		lp1 = lerpf(lp1, r, corte)
		lp2 = lerpf(lp2, lp1, corte)
		lp3 = lerpf(lp3, lp2, 0.08)
		# golpe grave: seno de 70 a 28 Hz
		fase += TAU * lerpf(70.0, 28.0, minf(t / 0.5, 1.0)) / HZ
		var golpe := sin(fase) * exp(-t * 3.5) * 0.9
		var ataque := minf(t / 0.006, 1.0)
		var cuerpo := (lp2 * 2.6 + lp3 * 5.0) * exp(-t * 2.1) * ataque
		var chasquido := r * exp(-t * 38.0) * 0.9 * brillo
		# crujidos sueltos (pedazos que caen) los primeros 0.9 s
		if brillo > 0.6 and t > 0.12 and t < 0.9 and _azar.randf() < 0.0009:
			crujido = 1.0
		crujido *= 0.993
		var cru := r * crujido * 0.35
		m[i] = clampf((golpe + cuerpo + chasquido + cru) * 0.95, -1.0, 1.0)
	return _wav(m)


## Grito: diente de sierra con vibrato que sube y cae, por dos "formantes"
## (resonadores de 2º orden) para que suene a voz y no a silbato.
func _grito(f0: float, dur: float) -> AudioStreamWAV:
	var n := int(HZ * dur)
	var m := PackedFloat32Array()
	m.resize(n)
	var fase := 0.0
	var f1 := _resonador(900.0, 120.0)
	var f2 := _resonador(1400.0, 160.0)
	var y1 := [0.0, 0.0]
	var y2 := [0.0, 0.0]
	for i in n:
		var t := float(i) / HZ
		var k := t / dur
		var f := f0 * (1.0 + 0.25 * sin(k * PI)) * (1.0 + 0.03 * sin(t * TAU * 6.5)) * lerpf(1.0, 0.8, k * k)
		fase = fmod(fase + f / HZ, 1.0)
		var sierra := fase * 2.0 - 1.0 + _azar.randf_range(-0.08, 0.08)
		var a := _filtrar(f1, y1, sierra)
		var b := _filtrar(f2, y2, sierra)
		var env := minf(t / 0.05, 1.0) * clampf((dur - t) / 0.18, 0.0, 1.0)
		m[i] = clampf((a * 0.5 + b * 0.35 + sierra * 0.08) * env * 0.9, -1.0, 1.0)
	return _wav(m)


func _resonador(f: float, ancho: float) -> Array:
	var r := exp(-PI * ancho / HZ)
	return [2.0 * r * cos(TAU * f / HZ), -r * r, 1.0 - r]


func _filtrar(c: Array, y: Array, x: float) -> float:
	var s: float = float(c[2]) * x + float(c[0]) * float(y[0]) + float(c[1]) * float(y[1])
	y[1] = y[0]
	y[0] = s
	return s
