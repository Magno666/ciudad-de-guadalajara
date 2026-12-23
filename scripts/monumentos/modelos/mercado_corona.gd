extends RefCounted
## Mercado Corona (Centro Histórico; el de 1963 se quemó en 2014 y el actual,
## del concurso que ganó Fernández Arquitectos / Leopoldo Fernández Font, se
## reinauguró el 6 de marzo de 2016). Huella OSM relation 17218459 (~70 × 55 m,
## rot = 1.8). Edificio moderno de tres niveles con patio central, terrazas,
## paneles solares y conexión a la Plaza Guadalajara; fachada a la Av. Hidalgo
## (sur, +z local).
## Aproximado (no hallé planos ni descripción de la fachada): planta baja con
## portal de arcos de medio punto (recuerdo del mercado de 1963), niveles altos
## con celosía de parteluces verticales delante del vidrio, tercer nivel
## remetido al sur con terraza, patio central con cubierta ligera de vidrio y
## paneles solares en la azotea.

const C := Color(0.84, 0.8, 0.72)
const C_OSC := Color(0.55, 0.52, 0.48)
const METAL := Color(0.3, 0.31, 0.32)
const X0 := -35.0
const X1 := 35.0
const Z0 := -27.0
const Z1 := 27.0
const Y1 := 5.5
const Y2 := 10.0
const Y3 := 14.5
## patio central
const PX := 11.0
const PZ := 8.0
## remetimiento del tercer nivel al sur (terraza)
const TERRAZA := 7.0


func construir(k: KitMonumento) -> void:
	# niveles 1 y 2: anillo alrededor del patio central (4 cajas)
	_anillo(k, X0, Z0, X1, Z1, -3.0, Y2)
	# nivel 3: remetido al sur
	_anillo(k, X0, Z0, X1, Z1 - TERRAZA, Y2, Y3)
	k.col_caja(Vector3(0, Y2 * 0.5, 0), Vector3(X1 - X0, Y2, Z1 - Z0))
	k.col_caja(Vector3(0, (Y2 + Y3) * 0.5, (Z0 + Z1 - TERRAZA) * 0.5), Vector3(X1 - X0, Y3 - Y2, Z1 - TERRAZA - Z0))
	# losas salientes (cantos)
	k.caja(Vector3(0, Y1, 0), Vector3(X1 - X0 + 1.2, 0.5, Z1 - Z0 + 1.2), "concreto", C, 2.0, true)
	k.caja(Vector3(0, Y2, 0), Vector3(X1 - X0 + 1.2, 0.5, Z1 - Z0 + 1.2), "concreto", C, 2.0, true, "piso")
	k.caja(Vector3(0, Y3, (Z0 + Z1 - TERRAZA) * 0.5), Vector3(X1 - X0 + 1.2, 0.5, Z1 - Z0 - TERRAZA + 1.2), "concreto", C, 2.0, true)
	# cubierta del patio: vidrio a dos aguas sobre armadura
	_cubierta_patio(k)
	_portal(k)
	if k.lejos:
		return
	_celosia(k)
	_solares(k)
	# barandal de la terraza
	k.caja(Vector3(0, Y2 + 0.55, Z1 + 0.4), Vector3(X1 - X0, 1.1, 0.12), "vidrio", Color(0.7, 0.8, 0.82), 2.0)
	k.caja(Vector3(0, Y2 + 1.1, Z1 + 0.4), Vector3(X1 - X0, 0.08, 0.15), "metal", METAL, 1.0)


## Cuatro cajas alrededor del patio central (de y0 a y1).
func _anillo(k: KitMonumento, x0: float, z0: float, x1: float, z1: float, y0: float, y1: float) -> void:
	var bloques := [[x0, z0, x1, -PZ], [x0, PZ, x1, z1], [x0, -PZ, -PX, PZ], [PX, -PZ, x1, PZ]]
	for b in bloques:
		if b[3] <= b[1]:
			continue
		var c := Vector3((b[0] + b[2]) * 0.5, (y0 + y1) * 0.5, (b[1] + b[3]) * 0.5)
		k.caja(c, Vector3(b[2] - b[0], y1 - y0, b[3] - b[1]), "concreto", C, 3.0, false, "piso")


func _cubierta_patio(k: KitMonumento) -> void:
	var y := Y3 + 0.3
	var cumbre := 3.0
	# dos faldones de vidrio (a lo largo de x)
	var cas := k.casilla("vidrio")
	var col := Color(0.62, 0.74, 0.78)
	var a := Vector3(-PX, y, -PZ)
	var b := Vector3(PX, y, -PZ)
	var c := Vector3(PX, y + cumbre, 0)
	var d := Vector3(-PX, y + cumbre, 0)
	k.quad(a, b, c, d, Vector3(0, 0.94, -0.35), Vector2(0, 0), Vector2(5, 0), Vector2(5, 2), Vector2(0, 2), cas, col)
	a = Vector3(-PX, y, PZ)
	b = Vector3(PX, y, PZ)
	k.quad(a, b, c, d, Vector3(0, 0.94, 0.35), Vector2(0, 0), Vector2(5, 0), Vector2(5, 2), Vector2(0, 2), cas, col)
	# hastiales
	for s: float in [-1.0, 1.0]:
		var n := Vector3(s, 0, 0)
		k.tri([Vector3(s * PX, y, -PZ), Vector3(s * PX, y, PZ), Vector3(s * PX, y + cumbre, 0)], [n, n, n],
			[Vector2(0, 1), Vector2(2, 1), Vector2(1, 0)], cas, col)
	if k.lejos:
		return
	# armadura: arcos metálicos cada 3 m
	for i in 9:
		var x := -PX + 2.0 * PX * i / 8.0
		k.barra(Vector3(x, y, -PZ), Vector3(x, y + cumbre + 0.05, 0), 0.1, 4, "metal", METAL)
		k.barra(Vector3(x, y, PZ), Vector3(x, y + cumbre + 0.05, 0), 0.1, 4, "metal", METAL)
	k.barra(Vector3(-PX, y + cumbre + 0.05, 0), Vector3(PX, y + cumbre + 0.05, 0), 0.12, 4, "metal", METAL)
	# muro del patio que sobresale de la azotea (sostiene la cubierta)
	k.caja(Vector3(0, Y3 + 0.15, -PZ), Vector3(2 * PX + 0.6, 0.3, 0.6), "concreto", C_OSC, 2.0)
	k.caja(Vector3(0, Y3 + 0.15, PZ), Vector3(2 * PX + 0.6, 0.3, 0.6), "concreto", C_OSC, 2.0)


## Portal de arcos de medio punto en planta baja (sur, y los dos costados al frente).
func _portal(k: KitMonumento) -> void:
	if k.lejos:
		return
	var n := 11
	var ancho := X1 - X0
	var paso := ancho / n
	var huecos := []
	for i in n:
		huecos.append([-ancho * 0.5 + paso * (i + 0.5), paso - 1.4, Y1 - 0.4 - (paso - 1.4) * 0.5])
	k.muro_arcos(Vector3(0, 0, Z1 + 0.35), 0.0, ancho + 0.6, Y1 - 0.2, 0.7, huecos, "sillar", C, 2.0)
	for i in n + 1:
		k.col_caja(Vector3(-ancho * 0.5 + paso * i, (Y1 - 0.2) * 0.5, Z1 + 0.35), Vector3(1.4, Y1 - 0.2, 0.7))
	# costados oriente y poniente: arcos también
	var nl := 9
	var largo := Z1 - Z0
	var pl := largo / nl
	var hl := []
	for i in nl:
		hl.append([-largo * 0.5 + pl * (i + 0.5), pl - 1.4, Y1 - 0.4 - (pl - 1.4) * 0.5])
	for s: float in [-1.0, 1.0]:
		k.muro_arcos(Vector3(s * (X1 + 0.35), 0, 0), 90.0 * s, largo, Y1 - 0.2, 0.7, hl, "sillar", C, 2.0)
	if k.lejos:
		return
	# fondo oscuro de locales detrás de los arcos
	k.panel(Vector3(X0, 0, Z1 + 0.02), Vector3(X1, 0, Z1 + 0.02), 0.0, Y1 - 0.4, Vector3.BACK, "vidrio", Color(0.5, 0.55, 0.55), 3.0)
	k.panel(Vector3(X1 + 0.02, 0, Z0), Vector3(X1 + 0.02, 0, Z1), 0.0, Y1 - 0.4, Vector3.RIGHT, "vidrio", Color(0.5, 0.55, 0.55), 3.0)
	k.panel(Vector3(X0 - 0.02, 0, Z0), Vector3(X0 - 0.02, 0, Z1), 0.0, Y1 - 0.4, Vector3.LEFT, "vidrio", Color(0.5, 0.55, 0.55), 3.0)
	k.fila_vanos(Vector3(X0, 0, Z0), Vector3(X1, 0, Z0), 2.0, Vector3.FORWARD, 8.0, 4.0, 3.6, "puerta", C_OSC)


## Celosía de parteluces verticales delante del vidrio en los niveles 2 y 3.
func _celosia(k: KitMonumento) -> void:
	var caras := [[Vector3(X0, 0, Z0), Vector3(X1, 0, Z0), Vector3.FORWARD, Y1 + 0.3, Y3],
		[Vector3(X0, 0, Z1), Vector3(X1, 0, Z1), Vector3.BACK, Y1 + 0.3, Y2],
		[Vector3(X0, 0, Z1 - TERRAZA), Vector3(X1, 0, Z1 - TERRAZA), Vector3.BACK, Y2 + 0.3, Y3],
		[Vector3(X0, 0, Z0), Vector3(X0, 0, Z1), Vector3.LEFT, Y1 + 0.3, Y2],
		[Vector3(X1, 0, Z0), Vector3(X1, 0, Z1), Vector3.RIGHT, Y1 + 0.3, Y2],
		[Vector3(X0, 0, Z0), Vector3(X0, 0, Z1 - TERRAZA), Vector3.LEFT, Y2 + 0.3, Y3],
		[Vector3(X1, 0, Z0), Vector3(X1, 0, Z1 - TERRAZA), Vector3.RIGHT, Y2 + 0.3, Y3]]
	for c in caras:
		var a: Vector3 = c[0]
		var b: Vector3 = c[1]
		var n: Vector3 = c[2]
		var y0: float = c[3]
		var y1: float = c[4]
		k.panel(a + n * 0.04, b + n * 0.04, y0, y1 - 0.3, n, "vidrio", Color(0.6, 0.7, 0.74), 2.5)
		var largo := (b - a).length()
		var d := (b - a) / largo
		var s := 0.6
		while s < largo - 0.3:
			var p := a + d * s + n * 0.5
			k.caja(Vector3(p.x, (y0 + y1) * 0.5 - 0.15, p.z), Vector3(absf(d.x) * 0.18 + absf(n.x) * 0.6, y1 - y0 - 0.3, absf(d.z) * 0.18 + absf(n.z) * 0.6),
				"concreto", C.lightened(0.05), 2.0)
			s += 1.2
		# travesaño a media altura (celosía)
		var m := (a + b) * 0.5 + n * 0.5
		k.caja(Vector3(m.x, (y0 + y1) * 0.5, m.z), Vector3(absf(d.x) * largo + absf(n.x) * 0.7, 0.2, absf(d.z) * largo + absf(n.z) * 0.7),
			"concreto", C.lightened(0.05), 2.0)


## Paneles solares inclinados en la azotea (alrededor del patio).
func _solares(k: KitMonumento) -> void:
	var cas := k.casilla("vidrio")
	var col := Color(0.2, 0.25, 0.4)
	var z := Z0 + 2.0
	while z < Z1 - TERRAZA - 2.0:
		var x := X0 + 2.0
		while x < X1 - 4.0:
			var dentro := absf(x + 2.0) < PX + 1.5 and absf(z + 0.8) < PZ + 1.5
			if not dentro:
				var y := Y3 + 0.4
				k.quad(Vector3(x, y, z + 1.6), Vector3(x + 4.0, y, z + 1.6), Vector3(x + 4.0, y + 0.8, z), Vector3(x, y + 0.8, z),
					Vector3(0, 0.9, 0.44), Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0), cas, col)
			x += 4.6
		z += 3.2
