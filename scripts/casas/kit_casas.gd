class_name KitCasas
extends RefCounted
## Mallas de los detalles de las casas (docs/casas.md). Se arman una vez al
## arrancar con SurfaceTool y se comparten en las MultiMesh de DetallesCasas.
##
## Convenciones de cada malla (espacio local de la instancia):
##  - Piezas de arista (pretil, cornisa, alero): X de 0 a 1 a lo largo del muro (la
##    instancia la escala al largo), Y arriba, +Z hacia afuera del muro.
##  - Piezas de ventana (marco, balcón, protección): X de -0.5 a 0.5 y, en marco y
##    protección, Y de 0 a 1 (la instancia escala al tamaño de la ventana); +Z afuera.
##  - Piezas de azotea (varilla, tendedero, antena, parabólica, calentador, cuarto):
##    metros, base en y = 0, giradas por la instancia.
## Material por vértice en UV2.x (ver recursos/casas/detalles_casas.gdshader):
## 0 = pintura (color del muro de la instancia), 1 = cantera, 2 = herrería,
## 3 = block sin enjarre, 4 = concreto, 5 = color liso (ropa, vidrio), 6 = teja.
## Color de vértice: tono base del material (se multiplica por la textura).

const PINTURA := 0
const CANTERA := 1
const HERRERIA := 2
const BLOCK := 3
const CONCRETO := 4
const LISO := 5
const TEJA := 6

const TIPOS := ["pretil", "cornisa", "canal", "alero", "marco", "balcon", "proteccion",
	"varilla", "tendedero", "antena", "parabolica", "calentador", "cuarto", "cable"]


static func malla(tipo: String) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	match tipo:
		"pretil": _pretil(st)
		"cornisa": _cornisa(st)
		"canal": _canal(st)
		"alero": _alero(st)
		"marco": _marco(st)
		"balcon": _balcon(st)
		"proteccion": _proteccion(st)
		"varilla": _varilla(st)
		"tendedero": _tendedero(st)
		"antena": _antena(st)
		"parabolica": _parabolica(st)
		"calentador": _calentador(st)
		"cuarto": _cuarto(st)
		"cable": _cable(st)
	return st.commit()


# ---------- primitivas ----------

static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3, col: Color, mat: int) -> void:
	# Godot toma como frontal el orden horario visto desde la normal.
	if (b - a).cross(c - a).dot(n) > 0.0:
		var t := b
		b = c
		c = t
	for p in [a, b, c]:
		st.set_color(col)
		st.set_normal(n)
		st.set_uv2(Vector2(mat, 0))
		st.add_vertex(p)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color, mat: int) -> void:
	_tri(st, a, b, c, n, col, mat)
	_tri(st, a, c, d, n, col, mat)


## Caja de `desde` a `hasta`; `sin` = caras que no se dibujan ("atras" = -Z, "abajo"…).
static func _caja(st: SurfaceTool, desde: Vector3, hasta: Vector3, col: Color, mat: int, sin := []) -> void:
	var x0 := desde.x
	var y0 := desde.y
	var z0 := desde.z
	var x1 := hasta.x
	var y1 := hasta.y
	var z1 := hasta.z
	if not "frente" in sin:
		_quad(st, Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x0, y1, z1), Vector3.BACK, col, mat)
	if not "atras" in sin:
		_quad(st, Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x0, y1, z0), Vector3.FORWARD, col, mat)
	if not "arriba" in sin:
		_quad(st, Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(x0, y1, z1), Vector3.UP, col, mat)
	if not "abajo" in sin:
		_quad(st, Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3(x1, y0, z1), Vector3(x0, y0, z1), Vector3.DOWN, col, mat)
	if not "izq" in sin:
		_quad(st, Vector3(x0, y0, z0), Vector3(x0, y1, z0), Vector3(x0, y1, z1), Vector3(x0, y0, z1), Vector3.LEFT, col, mat)
	if not "der" in sin:
		_quad(st, Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(x1, y0, z1), Vector3.RIGHT, col, mat)


## Barra delgada de a a b (sección cuadrada de lado g, 4 caras, sin tapas).
static func _barra(st: SurfaceTool, a: Vector3, b: Vector3, g: float, col: Color, mat: int) -> void:
	var d := (b - a).normalized()
	var u := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized() * g * 0.5
	var v := d.cross(u).normalized() * g * 0.5
	var lados := [u + v, -u + v, -u - v, u - v]
	for k in 4:
		var p: Vector3 = lados[k]
		var q: Vector3 = lados[(k + 1) % 4]
		_quad(st, a + p, a + q, b + q, b + p, (p + q).normalized(), col, mat)


## Cinta plana de dos caras (cables, ropa, varillas de reja): de a a b con ancho
## en la dirección `ancho`.
static func _cinta(st: SurfaceTool, a: Vector3, b: Vector3, ancho: Vector3, col: Color, mat: int) -> void:
	var n := (b - a).cross(ancho).normalized()
	_quad(st, a - ancho * 0.5, b - ancho * 0.5, b + ancho * 0.5, a + ancho * 0.5, n, col, mat)
	_quad(st, a - ancho * 0.5, b - ancho * 0.5, b + ancho * 0.5, a + ancho * 0.5, -n, col, mat)


## Cinta de una sola cara, mirando hacia `n` (herrería que solo se ve desde la calle).
static func _cinta1(st: SurfaceTool, a: Vector3, b: Vector3, ancho: Vector3, n: Vector3, col: Color, mat: int) -> void:
	_quad(st, a - ancho * 0.5, b - ancho * 0.5, b + ancho * 0.5, a + ancho * 0.5, n, col, mat)


static func _cilindro(st: SurfaceTool, centro: Vector3, r: float, alto: float, lados: int, col: Color, mat: int, eje := Vector3.UP) -> void:
	var b := Basis.IDENTITY
	if eje != Vector3.UP:
		b = Basis(Quaternion(Vector3.UP, eje.normalized()))
	var bajo := centro - b * Vector3.UP * alto * 0.5
	var arriba := centro + b * Vector3.UP * alto * 0.5
	for k in lados:
		var v0 := b * (Vector3(cos(TAU * k / lados), 0, sin(TAU * k / lados)) * r)
		var v1 := b * (Vector3(cos(TAU * (k + 1) / lados), 0, sin(TAU * (k + 1) / lados)) * r)
		_quad(st, bajo + v0, bajo + v1, arriba + v1, arriba + v0, (v0 + v1).normalized(), col, mat)
		_tri(st, arriba, arriba + v0, arriba + v1, b * Vector3.UP, col, mat)


# ---------- piezas de arista ----------

## Pretil: caja unitaria, por fuera en z = 0 (la instancia lo separa 2 cm del muro);
## remate de concreto encima.
static func _pretil(st: SurfaceTool) -> void:
	var blanco := Color(1, 1, 1)
	_caja(st, Vector3(0, 0, -1), Vector3(1, 1, 0), blanco, PINTURA, ["abajo", "arriba"])
	_quad(st, Vector3(0, 1, -1), Vector3(1, 1, -1), Vector3(1, 1, 0), Vector3(0, 1, 0), Vector3.UP, Color(0.78, 0.77, 0.74), CONCRETO)


## Cornisa moldurada de cantera (medidas en metros; X unitario). y = 0 es el
## remate del muro: la moldura cuelga hacia abajo.
static func _cornisa(st: SurfaceTool) -> void:
	var c := Color(1, 1, 1)
	_caja(st, Vector3(0, -0.46, 0), Vector3(1, -0.3, 0.09), c, CANTERA, ["atras"])
	# talud: de la banda baja a la ceja
	var a := Vector3(0, -0.3, 0.09)
	var b := Vector3(1, -0.3, 0.09)
	var d := Vector3(0, -0.14, 0.24)
	var e := Vector3(1, -0.14, 0.24)
	_quad(st, a, b, e, d, Vector3(0, -0.7, 0.7).normalized(), c, CANTERA)
	_caja(st, Vector3(0, -0.14, 0), Vector3(1, 0.02, 0.3), c, CANTERA, ["atras"])


## Canal (gárgola de cantera) para el agua de la azotea, como en el Centro.
static func _canal(st: SurfaceTool) -> void:
	var c := Color(0.95, 0.92, 0.9)
	_caja(st, Vector3(-0.08, -0.1, 0), Vector3(0.08, 0.06, 0.75), c, CANTERA, ["atras"])
	_caja(st, Vector3(-0.05, 0.06, 0.1), Vector3(0.05, 0.08, 0.75), Color(0.3, 0.29, 0.27), LISO, ["atras", "abajo"])


## Alero de teja sobre el frente (casas de Chapalita, Providencia): faldón
## inclinado que sale 0.8 m con sus tapas.
static func _alero(st: SurfaceTool) -> void:
	var t := Color(1, 1, 1)
	var a0 := Vector3(0, 0.55, -0.2)
	var a1 := Vector3(1, 0.55, -0.2)
	var b0 := Vector3(0, 0.0, 0.8)
	var b1 := Vector3(1, 0.0, 0.8)
	var n := (a1 - a0).cross(b0 - a0).normalized()
	if n.y < 0.0:
		n = -n
	_quad(st, a0, a1, b1, b0, n, t, TEJA)
	var bajo0 := Vector3(0, -0.1, 0.8)
	var bajo1 := Vector3(1, -0.1, 0.8)
	_quad(st, b0, b1, bajo1, bajo0, Vector3.BACK, Color(0.5, 0.3, 0.2), LISO)  # canto
	_quad(st, Vector3(0, -0.1, 0), Vector3(1, -0.1, 0), bajo1, bajo0, Vector3.DOWN, Color(0.62, 0.58, 0.52), LISO)
	for x in [0.0, 1.0]:
		_tri(st, Vector3(x, 0.55, -0.2), Vector3(x, -0.1, 0.0), Vector3(x, -0.1, 0.8), Vector3.LEFT if x == 0.0 else Vector3.RIGHT, Color(0.85, 0.82, 0.76), PINTURA)


# ---------- ventanas ----------

## Marco de cantera alrededor del hueco (x -0.5..0.5, y 0..1): jambas, dintel con
## ceja y repisa. Las medidas en x/y son relativas (la instancia escala).
static func _marco(st: SurfaceTool) -> void:
	var c := Color(1, 1, 1)
	_caja(st, Vector3(-0.6, -0.02, 0), Vector3(-0.5, 1.0, 0.07), c, CANTERA, ["atras", "abajo"])
	_caja(st, Vector3(0.5, -0.02, 0), Vector3(0.6, 1.0, 0.07), c, CANTERA, ["atras", "abajo"])
	_caja(st, Vector3(-0.66, 1.0, 0), Vector3(0.66, 1.09, 0.11), c, CANTERA, ["atras"])
	_caja(st, Vector3(-0.64, -0.05, 0), Vector3(0.64, 0.0, 0.13), c, CANTERA, ["atras"])


## Balcón de herrería con losa de cantera (x -0.5..0.5 relativo; y, z en metros).
static func _balcon(st: SurfaceTool) -> void:
	var losa := Color(0.95, 0.93, 0.9)
	var fierro := Color(0.16, 0.16, 0.16)
	_caja(st, Vector3(-0.5, -0.14, 0), Vector3(0.5, 0.0, 0.48), losa, CANTERA, ["atras"])
	var alto := 0.95
	var z := 0.44
	var afuera := Vector3.BACK
	_barra(st, Vector3(-0.5, alto, z), Vector3(0.5, alto, z), 0.045, fierro, HERRERIA)
	_cinta1(st, Vector3(-0.5, 0.12, z), Vector3(0.5, 0.12, z), Vector3(0, 0.03, 0), afuera, fierro, HERRERIA)
	for x in [-0.5, 0.5]:
		var lado := Vector3.LEFT if x < 0.0 else Vector3.RIGHT
		_cinta1(st, Vector3(x, alto, 0.0), Vector3(x, alto, z), Vector3(0, 0.04, 0), lado, fierro, HERRERIA)
		_cinta1(st, Vector3(x, alto, 0.0), Vector3(x, alto, z), Vector3(0.04, 0, 0), Vector3.UP, fierro, HERRERIA)
		for zz in [0.15, 0.3]:
			_cinta1(st, Vector3(x, 0.0, zz), Vector3(x, alto, zz), Vector3(0, 0, 0.018), lado, fierro, HERRERIA)
	for k in 9:
		var x := -0.5 + (k + 0.5) / 9.0
		_cinta1(st, Vector3(x, 0.0, z), Vector3(x, alto, z), Vector3(0.014, 0, 0), afuera, fierro, HERRERIA)


## Protección de herrería (reja de ventana) 5 cm afuera del muro.
static func _proteccion(st: SurfaceTool) -> void:
	var f := Color(0.14, 0.14, 0.14)
	var z := 0.06
	var afuera := Vector3.BACK
	for k in 6:
		var x := -0.5 + k / 5.0
		_cinta1(st, Vector3(x, -0.02, z), Vector3(x, 1.02, z), Vector3(0.022, 0, 0), afuera, f, HERRERIA)
	for y in [0.0, 0.5, 1.0]:
		_cinta1(st, Vector3(-0.52, y, z), Vector3(0.52, y, z), Vector3(0, 0.03, 0), afuera, f, HERRERIA)
	# copete (rombo de solera) arriba al centro
	_cinta1(st, Vector3(-0.2, 0.75, z), Vector3(0.0, 0.95, z), Vector3(0, 0.018, 0), afuera, f, HERRERIA)
	_cinta1(st, Vector3(0.0, 0.95, z), Vector3(0.2, 0.75, z), Vector3(0, 0.018, 0), afuera, f, HERRERIA)
	# canto de la reja (se ve de lado)
	for x in [-0.5, 0.5]:
		_cinta1(st, Vector3(x, -0.02, 0.0), Vector3(x, 1.02, 0.0), Vector3(0, 0, z * 2.0), Vector3.LEFT if x < 0.0 else Vector3.RIGHT, f, HERRERIA)


# ---------- azotea ----------

## Castillo sin terminar con varillas salidas (autoconstrucción).
static func _varilla(st: SurfaceTool) -> void:
	_caja(st, Vector3(-0.1, 0.0, -0.1), Vector3(0.1, 0.35, 0.1), Color(0.75, 0.74, 0.72), CONCRETO, ["abajo", "atras"])
	var oxido := Color(0.36, 0.2, 0.13)
	var puntas := [Vector3(-0.05, 0, -0.05), Vector3(0.05, 0, -0.05), Vector3(0.05, 0, 0.05), Vector3(-0.05, 0, 0.05)]
	for k in 4:
		var p: Vector3 = puntas[k]
		var arriba := p + Vector3(p.x * 1.6, 0.85 + 0.12 * k, p.z * 1.6)
		_cinta(st, p + Vector3(0, 0.35, 0), arriba, Vector3(0.02, 0, 0.02) if k % 2 == 0 else Vector3(0.02, 0, -0.02), oxido, HERRERIA)


## Tendedero: dos postes de tubo con travesaño, tres lazos y ropa colgada.
static func _tendedero(st: SurfaceTool) -> void:
	var tubo := Color(0.55, 0.56, 0.55)
	var lazo := Color(0.85, 0.85, 0.82)
	for x in [-1.6, 1.6]:
		_barra(st, Vector3(x, 0, 0), Vector3(x, 1.8, 0), 0.05, tubo, HERRERIA)
		_barra(st, Vector3(x, 1.8, -0.45), Vector3(x, 1.8, 0.45), 0.04, tubo, HERRERIA)
	var ropa := [Color(0.75, 0.2, 0.2), Color(0.2, 0.35, 0.7), Color(0.92, 0.92, 0.88), Color(0.85, 0.7, 0.2),
		Color(0.3, 0.55, 0.35), Color(0.9, 0.5, 0.65), Color(0.25, 0.25, 0.3)]
	var r := 0
	for z in [-0.4, 0.0, 0.4]:
		_cinta(st, Vector3(-1.6, 1.78, z), Vector3(1.6, 1.74, z), Vector3(0, 0.012, 0), lazo, LISO)
		var x := -1.35 + 0.3 * (r % 2)
		while x < 1.2:
			var ancho := 0.35 + 0.25 * float((r * 7) % 3) / 2.0
			var largo := 0.45 + 0.35 * float((r * 5) % 4) / 3.0
			_quad(st, Vector3(x, 1.76, z), Vector3(x + ancho, 1.76, z), Vector3(x + ancho, 1.76 - largo, z),
				Vector3(x, 1.76 - largo, z), Vector3.BACK, ropa[r % ropa.size()], LISO)
			_quad(st, Vector3(x, 1.76, z), Vector3(x + ancho, 1.76, z), Vector3(x + ancho, 1.76 - largo, z),
				Vector3(x, 1.76 - largo, z), Vector3.FORWARD, ropa[r % ropa.size()], LISO)
			x += ancho + 0.25 + 0.2 * float((r * 3) % 2)
			r += 1


## Antena de tele (mástil y tres travesaños).
static func _antena(st: SurfaceTool) -> void:
	var m := Color(0.62, 0.63, 0.62)
	_barra(st, Vector3(0, 0, 0), Vector3(0, 3.2, 0), 0.045, m, HERRERIA)
	for k in 3:
		var y := 2.4 + k * 0.32
		var w := 0.9 - k * 0.22
		_cinta(st, Vector3(-w, y, 0), Vector3(w, y, 0), Vector3(0, 0.03, 0), m, HERRERIA)
	_cinta(st, Vector3(0, 3.0, -0.6), Vector3(0, 3.0, 0.6), Vector3(0, 0.03, 0), m, HERRERIA)
	# vientos
	for p in [Vector3(-0.9, 0, -0.9), Vector3(0.9, 0, -0.9), Vector3(0, 0, 1.1)]:
		_cinta(st, Vector3(0, 2.2, 0), p, Vector3(0, 0.01, 0), Color(0.3, 0.3, 0.3), LISO)


## Antena parabólica chica sobre su soporte (el plato mira a +Z).
static func _parabolica(st: SurfaceTool) -> void:
	var blanco := Color(0.88, 0.88, 0.86)
	_barra(st, Vector3(0, 0, 0), Vector3(0, 0.9, 0), 0.05, Color(0.4, 0.4, 0.4), HERRERIA)
	var c := Vector3(0, 1.05, 0.05)
	var eje := Vector3(0, 0.45, 1).normalized()
	var u := eje.cross(Vector3.UP).normalized()
	var v := u.cross(eje).normalized()
	var n := 8
	var fondo := c - eje * 0.12
	for k in n:
		var p0: Vector3 = c + (u * cos(TAU * k / n) + v * sin(TAU * k / n)) * 0.32
		var p1: Vector3 = c + (u * cos(TAU * (k + 1) / n) + v * sin(TAU * (k + 1) / n)) * 0.32
		_tri(st, fondo, p0, p1, eje, blanco, LISO)
		_tri(st, fondo, p0, p1, -eje, blanco.darkened(0.2), LISO)
	_barra(st, c - eje * 0.05, c + eje * 0.35, 0.02, Color(0.35, 0.35, 0.35), HERRERIA)


## Calentador solar: tubos de vidrio oscuro inclinados, termotanque y patas.
static func _calentador(st: SurfaceTool) -> void:
	var metal := Color(0.75, 0.76, 0.77)
	var vidrio := Color(0.1, 0.12, 0.16)
	var a0 := Vector3(-0.9, 0.25, 0.6)
	var a1 := Vector3(0.9, 0.25, 0.6)
	var b0 := Vector3(-0.9, 1.15, -0.45)
	var b1 := Vector3(0.9, 1.15, -0.45)
	var n := (a1 - a0).cross(b0 - a0).normalized()
	if n.y < 0.0:
		n = -n
	_quad(st, a0, a1, b1, b0, n, vidrio, LISO)
	_quad(st, a0, a1, b1, b0, -n, metal.darkened(0.3), HERRERIA)
	for k in 7:
		var x := -0.8 + k * (1.6 / 6.0)
		_cinta1(st, Vector3(x, 0.26, 0.6) + n * 0.03, Vector3(x, 1.16, -0.45) + n * 0.03, Vector3(0.04, 0, 0), n, Color(0.22, 0.25, 0.3), LISO)
	_cilindro(st, Vector3(0, 1.3, -0.55), 0.24, 1.95, 6, metal, HERRERIA, Vector3.RIGHT)
	for x in [-0.85, 0.85]:
		_cinta(st, Vector3(x, 0, -0.55), Vector3(x, 1.1, -0.55), Vector3(0.05, 0, 0.05), metal, HERRERIA)


## Cuarto de azotea de block sin enjarre con su puerta de lámina y losa.
static func _cuarto(st: SurfaceTool) -> void:
	var blk := Color(1, 1, 1)
	_caja(st, Vector3(-1.3, 0, -1.3), Vector3(1.3, 2.4, 1.3), blk, BLOCK, ["abajo", "arriba"])
	_caja(st, Vector3(-1.38, 2.4, -1.38), Vector3(1.38, 2.55, 1.38), Color(0.72, 0.71, 0.69), CONCRETO)
	_quad(st, Vector3(-0.45, 0, 1.31), Vector3(0.45, 0, 1.31), Vector3(0.45, 2.0, 1.31), Vector3(-0.45, 2.0, 1.31),
		Vector3.BACK, Color(0.28, 0.3, 0.32), HERRERIA)


## Cable colgado: X de 0 a 1 a lo largo del claro (la instancia pone el desnivel),
## Y = caída (la instancia la escala; panza de parábola), Z = de lado. Dos cintas
## cruzadas de una cara: va con el material de cables (sin descarte de caras).
static func _cable(st: SurfaceTool) -> void:
	var negro := Color(0.06, 0.06, 0.06)
	var n := 6
	for k in n:
		var t0 := float(k) / n
		var t1 := float(k + 1) / n
		var a := Vector3(t0, -4.0 * t0 * (1.0 - t0), 0)
		var b := Vector3(t1, -4.0 * t1 * (1.0 - t1), 0)
		_cinta1(st, a, b, Vector3(0, 0, 0.022), Vector3.UP, negro, LISO)
		_cinta1(st, a, b, Vector3(0, 0.03, 0), Vector3.BACK, negro, LISO)
