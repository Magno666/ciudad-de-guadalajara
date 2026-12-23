extends RefCounted
## Glorieta Chapalita (Av. Guadalupe y Av. de las Rosas): parque redondo
## (Ø ~115 m, OSM way 298742281, en "plazas_osm") arbolado, sede del Jardín
## del Arte los domingos (pintores con sus caballetes). Lo que se modela:
##  - El kiosco (OSM way 1380923076, Ø ~8 m), ancla del monumento: basamento
##    octagonal con escalones, columnas blancas delgadas, barandal y techo
##    octagonal de teja con linternilla. Diseño APROXIMADO (no hallé fotos
##    públicas con licencia libre del kiosco).
##  - La fuente chica del lado oriente (OSM way 623855020, Ø ~7 m).
##  - Faroles blancos de varios globos y bancas de hierro blancas (foto pública
##    de Wikimedia Commons "Guadalajara México glorieta chapalita pinturas.jpg").
##  - Caballetes con cuadros junto al andador.
## Local: rot = 0 (x = este, z = sur); el centro de la glorieta está a 15 m al
## oriente del kiosco.

const BLANCO := Color(0.96, 0.96, 0.94)
const CANTERA := Color(0.82, 0.76, 0.64)
const MADERA := Color(0.62, 0.45, 0.28)
const CENTRO := Vector3(15.6, 0, -1.7)
const P_FUENTE := Vector3(62.9, 0, 0.6)
const CUADROS := [Color(0.85, 0.3, 0.15), Color(0.2, 0.35, 0.75), Color(0.95, 0.75, 0.2), Color(0.3, 0.6, 0.35),
	Color(0.7, 0.2, 0.45), Color(0.15, 0.6, 0.75)]


func construir(k: KitMonumento) -> void:
	_kiosco(k)
	k.con(Transform3D(Basis.IDENTITY, P_FUENTE), func() -> void: _fuente(k))
	if k.lejos:
		return
	# faroles de globos en dos anillos alrededor del centro de la glorieta
	for anillo: Array in [[24.0, 10], [48.0, 18]]:
		var r: float = anillo[0]
		var n: int = anillo[1]
		for i in n:
			var a := TAU * (i + 0.25) / n
			var p := CENTRO + Vector3(cos(a) * r, 0, sin(a) * r)
			if p.distance_to(P_FUENTE) < 7.0 or p.distance_to(Vector3.ZERO) < 8.0:
				continue
			_farol(k, p)
	# bancas de hierro blancas mirando al centro
	for i in 12:
		var a := TAU * (i + 0.5) / 12.0
		var p := CENTRO + Vector3(cos(a) * 30.0, 0, sin(a) * 30.0)
		_banca(k, p, rad_to_deg(-a) - 90.0)
	# caballetes con cuadros (Jardín del Arte) cerca del kiosco
	for i in 7:
		var a := deg_to_rad(110.0 + i * 22.0)
		var p := Vector3(cos(a) * 11.0, 0, sin(a) * 11.0)
		_caballete(k, p, rad_to_deg(-a) + 90.0, CUADROS[i % CUADROS.size()])


func _kiosco(k: KitMonumento) -> void:
	var r := 4.0
	var piso := 1.1
	# basamento octagonal
	k.torno([Vector2(r, -0.8), Vector2(r, piso - 0.1), Vector2(r + 0.2, piso - 0.05), Vector2(r + 0.2, piso), Vector2(0.0, piso)],
		k.lados(8), "sillar", CANTERA, 2.0, 22.5, false)
	k.col_cilindro(Vector3.ZERO, r, piso)
	# columnas y barandal
	for i in 8:
		var a := TAU * i / 8.0
		var p := Vector3(cos(a) * (r - 0.35), piso, sin(a) * (r - 0.35))
		k.cilindro(p, 0.13, 0.11, 0.0, 3.6, 6, "liso", BLANCO, 1.0, false)
		k.col_cilindro(p, 0.18, 3.6)
	# techo octagonal de teja con alero y linternilla
	var yt := piso + 3.6
	k.torno([Vector2(r + 0.4, yt), Vector2(r + 0.4, yt + 0.35), Vector2(0.0, yt + 0.35)], k.lados(8), "liso", BLANCO, 2.0, 0.0, false)
	k.torno([Vector2(r + 0.8, yt + 0.3), Vector2(1.0, yt + 2.4), Vector2(0.0, yt + 2.5)], k.lados(8), "teja", Color.WHITE, 1.5, 0.0, false)
	k.cilindro(Vector3(0, yt + 2.3, 0), 0.6, 0.6, 0.0, 0.8, 8, "liso", BLANCO, 1.0)
	k.cilindro(Vector3(0, yt + 3.1, 0), 0.8, 0.0, 0.0, 0.9, 8, "teja", Color.WHITE, 1.0, false)
	k.barra(Vector3(0, yt + 4.0, 0), Vector3(0, yt + 4.9, 0), 0.05, 4, "metal", Color(0.2, 0.2, 0.2))
	if k.lejos:
		return
	# barandal blanco entre columnas (abierto al oriente y al poniente: escalones)
	for i in 8:
		if i == 0 or i == 4:
			continue
		var a0 := TAU * i / 8.0
		var a1 := TAU * (i + 1) / 8.0
		var pa := Vector3(cos(a0), 0, sin(a0)) * (r - 0.35)
		var pb := Vector3(cos(a1), 0, sin(a1)) * (r - 0.35)
		k.barra(pa + Vector3(0, piso + 0.9, 0), pb + Vector3(0, piso + 0.9, 0), 0.05, 4, "metal", BLANCO)
		for j in 5:
			var q := pa.lerp(pb, (j + 0.5) / 5.0)
			k.barra(q + Vector3(0, piso, 0), q + Vector3(0, piso + 0.9, 0), 0.025, 3, "metal", BLANCO)
	# escalones (entradas oriente y poniente) con su rampa invisible
	for lado: float in [1.0, -1.0]:
		k.escalones(Vector3((r - 0.1) * lado, 0, 0), -90.0 * lado, 1.8, 0.32, piso / 4.0, 4, "piso", CANTERA)


func _fuente(k: KitMonumento) -> void:
	k.torno([Vector2(3.6, -0.5), Vector2(3.6, 0.5), Vector2(3.3, 0.55), Vector2(3.3, 0.3)], k.lados(20), "liso", CANTERA, 2.0)
	k.torno([Vector2(3.3, 0.3), Vector2(0.0, 0.3)], k.lados(20), "agua", Color.WHITE, 4.0)
	k.col_cilindro(Vector3.ZERO, 3.6, 0.55)
	if k.lejos:
		return
	# pila central de dos platos
	k.cilindro(Vector3.ZERO, 0.35, 0.25, 0.3, 1.4, 8, "liso", CANTERA, 1.0)
	k.torno([Vector2(0.3, 1.4), Vector2(1.3, 1.6), Vector2(1.3, 1.75), Vector2(0.0, 1.7)], 12, "liso", CANTERA, 1.0)
	k.cilindro(Vector3.ZERO, 0.18, 0.15, 1.7, 2.4, 8, "liso", CANTERA, 1.0)
	k.torno([Vector2(0.15, 2.4), Vector2(0.7, 2.55), Vector2(0.7, 2.65), Vector2(0.0, 2.6)], 10, "liso", CANTERA, 1.0)
	k.barra(Vector3(0, 2.6, 0), Vector3(0, 3.4, 0), 0.08, 5, "liso", Color(0.86, 0.93, 1.0))


## Farol de cinco globos blancos.
func _farol(k: KitMonumento, p: Vector3) -> void:
	k.cilindro(p, 0.14, 0.08, -0.3, 4.2, 6, "metal", BLANCO, 1.0, false)
	k.col_cilindro(p, 0.15, 4.0)
	k.esfera(p + Vector3(0, 4.45, 0), 0.25, 6, "liso", Color(1.0, 0.98, 0.9))
	for j in 4:
		var a := TAU * j / 4.0
		var d := Vector3(cos(a), 0, sin(a))
		k.barra(p + Vector3(0, 3.8, 0), p + d * 0.55 + Vector3(0, 3.95, 0), 0.03, 3, "metal", BLANCO)
		k.esfera(p + d * 0.55 + Vector3(0, 4.15, 0), 0.2, 6, "liso", Color(1.0, 0.98, 0.9))


## Banca de hierro blanca (respaldo hacia -z local girado `giro`).
func _banca(k: KitMonumento, p: Vector3, giro: float) -> void:
	k.con(KitMonumento.giro_y(giro, p), func() -> void:
		k.caja(Vector3(0, 0.45, 0), Vector3(1.6, 0.08, 0.5), "metal", BLANCO, 1.0)
		k.caja(Vector3(0, 0.8, -0.24), Vector3(1.6, 0.6, 0.06), "metal", BLANCO, 1.0)
		for s: float in [-0.7, 0.7]:
			k.caja(Vector3(s, 0.22, 0), Vector3(0.06, 0.45, 0.45), "metal", BLANCO, 1.0)
	)


## Caballete de madera con un cuadro de colores.
func _caballete(k: KitMonumento, p: Vector3, giro: float, col: Color) -> void:
	k.con(KitMonumento.giro_y(giro, p), func() -> void:
		k.barra(Vector3(-0.45, 0, 0.25), Vector3(-0.1, 1.9, 0), 0.03, 3, "metal", MADERA)
		k.barra(Vector3(0.45, 0, 0.25), Vector3(0.1, 1.9, 0), 0.03, 3, "metal", MADERA)
		k.barra(Vector3(0, 0, -0.5), Vector3(0, 1.7, 0), 0.03, 3, "metal", MADERA)
		k.con(Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-12.0)), Vector3(0, 1.25, 0.12)), func() -> void:
			k.caja(Vector3.ZERO, Vector3(0.9, 0.7, 0.04), "liso", col, 1.0)
		)
	)
