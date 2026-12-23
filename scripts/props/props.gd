class_name Props
extends RefCounted
## Geometría local, base en y=0 y frente hacia -Z. Cada pieza comparte el atlas.

static func _tri(st: SurfaceTool, xf: Transform3D, cas: Vector2, a: Vector3, b: Vector3, c: Vector3, n: Vector3, color: Color) -> void:
	# Godot considera frontal el orden horario. La normal usa la inversa transpuesta.
	if (b - a).cross(c - a).dot(n) > 0.0:
		var tmp := b
		b = c
		c = tmp
	var normal := (xf.basis.inverse().transposed() * n).normalized()
	# Una reflexión invierte el orden de las caras.
	if xf.basis.determinant() < 0.0:
		var tmp := b
		b = c
		c = tmp
	for p in [a, b, c]:
		st.set_color(color)
		st.set_normal(normal)
		st.set_uv(Vector2.ZERO)
		st.set_uv2(cas)
		st.add_vertex(xf * p)

static func _quad(st: SurfaceTool, xf: Transform3D, cas: Vector2, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, color: Color) -> void:
	_tri(st, xf, cas, a, b, c, n, color)
	_tri(st, xf, cas, a, c, d, n, color)

static func _caja(st: SurfaceTool, xf: Transform3D, cas: Vector2, centro: Vector3, tam: Vector3, color: Color) -> void:
	var h := tam * 0.5
	var a := centro + Vector3(-h.x, -h.y, -h.z)
	var b := centro + Vector3(h.x, -h.y, -h.z)
	var c := centro + Vector3(h.x, h.y, -h.z)
	var d := centro + Vector3(-h.x, h.y, -h.z)
	var e := centro + Vector3(-h.x, -h.y, h.z)
	var f := centro + Vector3(h.x, -h.y, h.z)
	var g := centro + Vector3(h.x, h.y, h.z)
	var i := centro + Vector3(-h.x, h.y, h.z)
	_quad(st, xf, cas, a, b, c, d, Vector3.FORWARD, color)
	_quad(st, xf, cas, f, e, i, g, Vector3.BACK, color)
	_quad(st, xf, cas, e, a, d, i, Vector3.LEFT, color)
	_quad(st, xf, cas, b, f, g, c, Vector3.RIGHT, color)
	_quad(st, xf, cas, d, c, g, i, Vector3.UP, color)
	_quad(st, xf, cas, e, f, b, a, Vector3.DOWN, color)

static func _cilindro(st: SurfaceTool, xf: Transform3D, cas: Vector2, centro: Vector3, radio: float, alto: float, lados: int, color: Color) -> void:
	var bajo := centro - Vector3.UP * alto * 0.5
	var arriba := centro + Vector3.UP * alto * 0.5
	for k in lados:
		var ang0 := TAU * k / lados
		var ang1 := TAU * (k + 1) / lados
		var v0 := Vector3(cos(ang0), 0, sin(ang0)) * radio
		var v1 := Vector3(cos(ang1), 0, sin(ang1)) * radio
		var n := (v0 + v1).normalized()
		_quad(st, xf, cas, bajo + v0, bajo + v1, arriba + v1, arriba + v0, n, color)
		_tri(st, xf, cas, arriba, arriba + v0, arriba + v1, Vector3.UP, color)
		_tri(st, xf, cas, bajo, bajo + v1, bajo + v0, Vector3.DOWN, color)

static func poste_luz(st: SurfaceTool, xf: Transform3D, casilla: Vector2) -> void:
	var gris := Color('858882')
	_cilindro(st, xf, casilla, Vector3(0, 3.8, 0), 0.12, 7.6, 6, gris)
	_caja(st, xf, casilla, Vector3(0, 7.5, -0.7), Vector3(0.13, 0.13, 1.4), gris)
	_caja(st, xf, casilla, Vector3(0, 7.45, -1.35), Vector3(0.38, 0.16, 0.55), Color('b5b5a6'))

static func semaforo(st: SurfaceTool, xf: Transform3D, casilla: Vector2) -> void:
	var metal := Color('777b75')
	_caja(st, xf, casilla, Vector3(0, 2.8, 0), Vector3(0.16, 5.6, 0.16), metal)
	_caja(st, xf, casilla, Vector3(0, 5.5, -0.75), Vector3(0.13, 0.13, 1.5), metal)
	_caja(st, xf, casilla, Vector3(0, 5.0, -1.4), Vector3(0.38, 1.05, 0.25), Color('292e2b'))
	for luz in [[5.34, Color('c73528')], [5.0, Color('d4a529')], [4.66, Color('39824a')]]:
		_caja(st, xf, casilla, Vector3(0, luz[0], -1.535), Vector3(0.22, 0.22, 0.025), luz[1])

static func banca(st: SurfaceTool, xf: Transform3D, casilla: Vector2) -> void:
	var hierro := Color('304d39')
	var madera := Color('926a46')
	for x in [-0.7, 0.7]:
		_caja(st, xf, casilla, Vector3(x, 0.25, 0), Vector3(0.09, 0.5, 0.55), hierro)
		_caja(st, xf, casilla, Vector3(x, 0.75, 0.22), Vector3(0.08, 0.7, 0.08), hierro)
	_caja(st, xf, casilla, Vector3(0, 0.51, 0), Vector3(1.75, 0.09, 0.5), madera)
	_caja(st, xf, casilla, Vector3(0, 0.87, 0.22), Vector3(1.75, 0.32, 0.08), madera)

static func tinaco(st: SurfaceTool, xf: Transform3D, casilla: Vector2) -> void:
	_caja(st, xf, casilla, Vector3(0, 0.1, 0), Vector3(1.2, 0.2, 1.2), Color('85827d'))
	_cilindro(st, xf, casilla, Vector3(0, 0.9, 0), 0.55, 1.4, 8, Color('242724'))

static func puesto_tacos(st: SurfaceTool, xf: Transform3D, casilla: Vector2) -> void:
	var metal := Color('a3a6a1')
	_caja(st, xf, casilla, Vector3(0, 0.58, 0), Vector3(1.6, 0.85, 0.75), metal)
	_caja(st, xf, casilla, Vector3(0, 1.05, 0), Vector3(1.8, 0.1, 0.9), Color('dad8c7'))
	for x in [-0.72, 0.72]:
		_caja(st, xf, casilla, Vector3(x, 1.65, 0.28), Vector3(0.06, 1.2, 0.06), metal)
	_caja(st, xf, casilla, Vector3(0, 2.28, 0), Vector3(2.0, 0.12, 1.2), Color('bd5141'))
	_caja(st, xf, casilla, Vector3(0, 2.17, -0.55), Vector3(2.0, 0.22, 0.06), Color('e4d4ae'))

static func bote_basura(st: SurfaceTool, xf: Transform3D, casilla: Vector2) -> void:
	_cilindro(st, xf, casilla, Vector3(0, 0.43, 0), 0.3, 0.86, 8, Color('48664e'))
	_cilindro(st, xf, casilla, Vector3(0, 0.88, 0), 0.33, 0.08, 8, Color('344b39'))

static func arbol_banqueta(st: SurfaceTool, xf: Transform3D, casilla: Vector2) -> void:
	_cilindro(st, xf, casilla, Vector3(0, 1.05, 0), 0.1, 2.1, 4, Color('705b45'))
	var centro := Vector3(0, 2.65, 0)
	for k in 4:
		var a := centro + Vector3(cos(k * TAU / 4.0), 0, sin(k * TAU / 4.0)) * 0.85
		var b := centro + Vector3(cos((k + 1) * TAU / 4.0), 0, sin((k + 1) * TAU / 4.0)) * 0.85
		for punta in [Vector3(0, 3.7, 0), Vector3(0, 1.85, 0)]:
			var n := (b - a).cross(punta - a).normalized()
			if n.dot(a + b - 2.0 * centro) < 0.0:
				n = -n
			_tri(st, xf, casilla, a, b, punta, n, Color('527344') if punta.y > centro.y else Color('3d5c35'))
