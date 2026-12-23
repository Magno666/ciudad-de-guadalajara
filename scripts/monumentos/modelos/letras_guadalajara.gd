extends RefCounted
## Letras monumentales «GUADALAJARA» de la Plaza de la Liberación (mobiliario
## público, la foto turística frente a la Catedral). Marca de ciudad
## «Guadalajara Guadalajara» (2016) (Informador, 2018).
## OSM node 13238213337 (tourism=artwork, inscription=Guadalajara), en la mitad
## norte de la plaza junto al monumento a Hidalgo. El modelo pone la fila de
## letras de bulto en x (de poniente a oriente), leyéndose desde el sur (+z
## local); rot = 1.7 como la plaza. Alto de letra, grosor, base y colores:
## aproximados (no hay medidas publicadas); cada letra de un color vivo para
## que se lea de lejos y sea la foto de recuerdo.
##
## Letras de BULTO: cada letra es la unión de unos pocos trazos (barras,
## diagonales y arcos elípticos) dibujados en una rejilla de 10 × 14 unidades
## y extruidos `GROSOR` hacia el frente (KitMonumento.extruir). Sin huecos ni
## rendijas entre celdas: la letra es un sólido de un color.

const ALTO := 2.4
const GROSOR := 0.75
const ESPACIO := 0.32
const BASE := 0.35
const TEXTO := "GUADALAJARA"
const BASE_COL := Color(0.93, 0.92, 0.9)
const COLORES := [
	Color(0.92, 0.16, 0.52),  # G magenta
	Color(0.98, 0.5, 0.08),   # U naranja
	Color(0.98, 0.8, 0.08),   # A amarillo
	Color(0.2, 0.68, 0.3),    # D verde
	Color(0.08, 0.66, 0.72),  # A turquesa
	Color(0.15, 0.38, 0.85),  # L azul
	Color(0.55, 0.24, 0.75),  # A morado
	Color(0.88, 0.14, 0.16),  # J rojo
	Color(0.96, 0.42, 0.64),  # A rosa
	Color(0.55, 0.78, 0.15),  # R verde lima
	Color(0.25, 0.62, 0.95),  # A azul cielo
]
## Grosor del trazo en unidades de la rejilla (10 de ancho × 14 de alto).
const T := 2.6


func construir(k: KitMonumento) -> void:
	var s := ALTO / 14.0
	var anchos: Array[float] = []
	var total := 0.0
	for ch in TEXTO:
		var w := _ancho(ch) * s
		anchos.append(w)
		total += w
	total += (TEXTO.length() - 1) * ESPACIO
	# basamento corrido de concreto blanco (entra al piso por el relieve)
	k.caja(Vector3(0, BASE * 0.5 - 0.4, 0), Vector3(total + 1.4, BASE + 0.8, GROSOR + 1.2), "liso", BASE_COL, 2.0)
	k.col_caja(Vector3(0, BASE * 0.5, 0), Vector3(total + 1.4, BASE, GROSOR + 1.2), 0.0, true)
	var x := -total * 0.5
	for i in TEXTO.length():
		var col: Color = COLORES[i % COLORES.size()]
		var plano := Transform3D(Basis.from_scale(Vector3(s, s, 1.0)), Vector3(x, BASE, -GROSOR * 0.5))
		for pol: PackedVector2Array in _trazos(TEXTO[i], k.lejos):
			k.extruir(pol, plano, GROSOR, "liso", col, 2.0)
		# colisión: una caja por letra (se rodean o se escalan, no se atraviesan)
		k.col_caja(Vector3(x + anchos[i] * 0.5, BASE + ALTO * 0.5, 0), Vector3(anchos[i], ALTO, GROSOR))
		x += anchos[i] + ESPACIO


func _ancho(ch: String) -> float:
	return 9.0 if ch == "L" else 10.0


static func _rect(x0: float, y0: float, x1: float, y1: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1)])


## Banda de arco elíptico (centro c, radios exteriores r, grosor T) de a0 a a1
## grados (0 = derecha, 90 = arriba, sentido antihorario).
static func _arco(c: Vector2, r: Vector2, a0: float, a1: float, segs: int) -> PackedVector2Array:
	var ri := r - Vector2(T, T)
	var p := PackedVector2Array()
	for j in segs + 1:
		var a := deg_to_rad(lerpf(a0, a1, float(j) / segs))
		p.append(c + Vector2(cos(a) * r.x, sin(a) * r.y))
	for j in range(segs, -1, -1):
		var a := deg_to_rad(lerpf(a0, a1, float(j) / segs))
		p.append(c + Vector2(cos(a) * ri.x, sin(a) * ri.y))
	return p


## Trazos de cada letra (polígonos simples que se enciman; unidades 10 × 14).
static func _trazos(ch: String, lejos: bool) -> Array:
	var n := 7 if lejos else 18
	match ch:
		"G":
			return [_arco(Vector2(5, 7), Vector2(5, 7), 38.0, 360.0, n * 2), _rect(5.0, 4.6, 10.0, 7.0)]
		"U":
			return [_rect(0, 5, T, 14), _rect(10 - T, 5, 10, 14), _arco(Vector2(5, 5), Vector2(5, 5), 180.0, 360.0, n)]
		"A":
			return [PackedVector2Array([Vector2(0, 0), Vector2(T + 0.3, 0), Vector2(6.0, 14), Vector2(3.6, 14)]),
				PackedVector2Array([Vector2(10 - T - 0.3, 0), Vector2(10, 0), Vector2(6.4, 14), Vector2(4.0, 14)]),
				_rect(2.0, 3.4, 8.0, 5.6)]
		"D":
			return [_rect(0, 0, T, 14), _rect(0, 0, 4.2, T), _rect(0, 14 - T, 4.2, 14),
				_arco(Vector2(4, 7), Vector2(6, 7), -90.0, 90.0, n)]
		"L":
			return [_rect(0, 0, T, 14), _rect(0, 0, 9, T)]
		"J":
			return [_rect(10 - T, 5, 10, 14), _rect(3.5, 14 - T, 10, 14), _arco(Vector2(5, 5), Vector2(5, 5), 180.0, 360.0, n)]
		"R":
			return [_rect(0, 0, T, 14), _rect(0, 14 - T, 5, 14), _rect(0, 5.6, 5, 5.6 + T),
				_arco(Vector2(5, 9.8), Vector2(5, 4.2), -90.0, 90.0, n),
				PackedVector2Array([Vector2(10 - T - 0.4, 0), Vector2(10, 0), Vector2(6.2, 6.4), Vector2(3.4, 6.4)])]
	return [_rect(0, 0, 10, 14)]
