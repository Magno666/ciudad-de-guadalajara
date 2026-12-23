class_name VegetacionParque
extends RefCounted
## Árboles y plantas de los parques que NO son el árbol de foto
## (recursos/props/reales/arbol.res): pino, palma (tipo Washingtonia, la de
## las avenidas y parques tapatíos), jacaranda en flor y arbusto. Mallas
## procedurales con color por vértice (MallaTransporte), 1 m = 1 unidad, base en
## y = 0; cada parque las pone en MultiMesh con tinte por instancia
## (scripts/transporte/transporte_visible.gd). Arte propio (CREDITOS: procedural).

const PINO := 1
const PALMA := 2
const JACARANDA := 3
const ARBUSTO := 4

static var _mallas := {}


static func malla(tipo: int) -> ArrayMesh:
	if not _mallas.has(tipo):
		match tipo:
			PINO:
				_mallas[tipo] = _pino()
			PALMA:
				_mallas[tipo] = _palma()
			JACARANDA:
				_mallas[tipo] = _jacaranda()
			_:
				_mallas[tipo] = _arbusto()
	return _mallas[tipo]


static func _anillo(n: int, r: float, y: float, fase := 0.0) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for i in n:
		var a := TAU * (i + fase) / n
		out.append(Vector3(cos(a) * r, y, sin(a) * r))
	return out


## Tronco cónico de n lados entre y0 y y1.
static func _tronco(m: MallaTransporte, r0: float, r1: float, y0: float, y1: float, col: Color, n := 6, base := Vector3.ZERO) -> void:
	var a := _anillo(n, r0, y0)
	var b := _anillo(n, r1, y1)
	for i in n:
		var j := (i + 1) % n
		var sombra := col.darkened(0.12 * absf(sin(TAU * i / n)))
		m.quad(base + a[i], base + a[j], base + b[j], base + b[i], sombra)


## Cono (copa de pino) con la orilla un poco caída.
static func _cono(m: MallaTransporte, r: float, y0: float, y1: float, col: Color, n := 8, fase := 0.0) -> void:
	var a := _anillo(n, r, y0, fase)
	var punta := Vector3(0, y1, 0)
	var centro := Vector3(0, y0 + (y1 - y0) * 0.15, 0)
	for i in n:
		var j := (i + 1) % n
		var c1 := col.lightened(0.08) if i % 2 == 0 else col
		m.tri(a[i], a[j], punta, c1)
		m.tri(a[j], a[i], centro, col.darkened(0.35))


## Bola irregular (copa) de 2 anillos + polos.
static func _bola(m: MallaTransporte, c: Vector3, r: Vector3, col: Color, semilla: int) -> void:
	var n := 7
	var ar := []
	for k in 3:
		var y := -0.55 + k * 0.55
		var rad := sqrt(maxf(0.0, 1.0 - y * y)) * (1.0 + 0.12 * sin(semilla * 1.7 + k))
		var anillo: Array[Vector3] = []
		for i in n:
			var a := TAU * (i + k * 0.5) / n + semilla
			var bulto := 1.0 + 0.15 * sin(semilla * 3.1 + i * 2.3 + k)
			anillo.append(c + Vector3(cos(a) * rad * r.x * bulto, y * r.y, sin(a) * rad * r.z * bulto))
		ar.append(anillo)
	var arriba := c + Vector3(0, r.y, 0)
	var abajo := c - Vector3(0, r.y * 0.8, 0)
	for k in 2:
		var a0: Array[Vector3] = ar[k]
		var a1: Array[Vector3] = ar[k + 1]
		for i in n:
			var j := (i + 1) % n
			var tono := col.lightened(0.1 * k) if (i + k) % 3 else col.darkened(0.08)
			m.tri(a0[i], a0[j], a1[j], tono)
			m.tri(a0[i], a1[j], a1[i], tono.darkened(0.04))
	var a_top: Array[Vector3] = ar[2]
	var a_bot: Array[Vector3] = ar[0]
	for i in n:
		var j := (i + 1) % n
		m.tri(a_top[i], a_top[j], arriba, col.lightened(0.18))
		m.tri(a_bot[j], a_bot[i], abajo, col.darkened(0.25))


## Pino: ~13 m; tronco y cuatro conos.
static func _pino() -> ArrayMesh:
	var m := MallaTransporte.new()
	_tronco(m, 0.28, 0.12, 0.0, 9.0, Color(0.36, 0.26, 0.18))
	var verde := Color(0.16, 0.30, 0.17)
	_cono(m, 3.0, 2.6, 7.0, verde.darkened(0.08), 9)
	_cono(m, 2.5, 4.6, 9.2, verde, 9, 0.5)
	_cono(m, 1.9, 6.8, 11.3, verde.lightened(0.05), 8)
	_cono(m, 1.2, 9.2, 13.2, verde.lightened(0.1), 7, 0.5)
	return m.a_malla()


## Palma: tronco delgado de 11 m, "falda" de hojas secas y 12 pencas en abanico caídas.
static func _palma() -> ArrayMesh:
	var m := MallaTransporte.new()
	_tronco(m, 0.32, 0.22, 0.0, 10.4, Color(0.48, 0.40, 0.31), 6)
	# falda de hojas secas
	_tronco(m, 0.55, 0.85, 9.0, 10.6, Color(0.55, 0.45, 0.30), 7)
	var cima := Vector3(0, 10.8, 0)
	var verde := Color(0.24, 0.42, 0.18)
	for i in 12:
		var a := TAU * i / 12.0 + (0.2 if i % 2 else 0.0)
		var d := Vector3(cos(a), 0, sin(a))
		var lado := Vector3(-d.z, 0, d.x)
		var largo := 3.4 + 0.5 * float(i % 3)
		var caida := -0.8 - 0.6 * float(i % 2)
		var medio := cima + d * largo * 0.45 + Vector3(0, 0.55, 0)
		var punta := cima + d * largo + Vector3(0, caida, 0)
		var col := verde.lightened(0.06 * float(i % 3))
		# penca en abanico: dos triángulos anchos por tramo
		m.tri(cima, medio + lado * 0.9, medio - lado * 0.9, col)
		m.quad(medio - lado * 0.9, medio + lado * 0.9, punta + lado * 0.5, punta - lado * 0.5, col.darkened(0.06))
	# cogollo
	m.tri(cima + Vector3(-0.3, 0, 0), cima + Vector3(0.3, 0, 0), cima + Vector3(0, 1.6, 0), verde.lightened(0.15))
	m.tri(cima + Vector3(0, 0, -0.3), cima + Vector3(0, 0, 0.3), cima + Vector3(0, 1.6, 0), verde.lightened(0.1))
	return m.a_malla()


## Jacaranda en flor (marzo–abril en Guadalajara): tronco con ramas y copa
## ancha de bolas lila.
static func _jacaranda() -> ArrayMesh:
	var m := MallaTransporte.new()
	var cafe := Color(0.33, 0.27, 0.22)
	_tronco(m, 0.3, 0.2, 0.0, 3.4, cafe)
	for i in 3:
		var a := TAU * i / 3.0 + 0.4
		var d := Vector3(cos(a), 0, sin(a))
		_tronco(m, 0.16, 0.08, 0.0, 3.0, cafe, 5, Vector3(0, 3.2, 0))
		m.viga(Vector3(0, 3.2, 0), Vector3(0, 6.0, 0) + d * 2.4, 0.2, 0.2, cafe)
	var lila := Color(0.58, 0.48, 0.82)
	_bola(m, Vector3(0, 7.0, 0), Vector3(3.6, 1.9, 3.4), lila, 1)
	_bola(m, Vector3(2.4, 6.3, 0.8), Vector3(2.4, 1.5, 2.3), lila.darkened(0.05), 2)
	_bola(m, Vector3(-2.0, 6.5, -1.2), Vector3(2.5, 1.6, 2.4), lila.lightened(0.04), 3)
	_bola(m, Vector3(-0.6, 6.2, 2.3), Vector3(2.2, 1.4, 2.0), lila, 4)
	return m.a_malla()


static func _arbusto() -> ArrayMesh:
	var m := MallaTransporte.new()
	var verde := Color(0.20, 0.36, 0.16)
	_bola(m, Vector3(0, 0.7, 0), Vector3(1.1, 0.75, 1.0), verde, 5)
	_bola(m, Vector3(0.7, 0.5, 0.3), Vector3(0.7, 0.5, 0.7), verde.lightened(0.05), 6)
	return m.a_malla()
