extends RefCounted
## La Minerva (glorieta de Av. Vallarta y López Mateos, 1957). Estatua de bronce
## oscuro de la diosa (~8 m: peplo largo, égida, yelmo corintio con cimera alta,
## lanza en la mano derecha y escudo redondo apoyado en el piso a su izquierda)
## sobre un pedestal de cantera de ~14 m: basamento con arcadas en las cuatro
## caras, fuste con placas y remate. Todo en medio de la fuente circular
## (Ø ~51 m, huella OSM way 547123675) con chorros hacia el pedestal.
## Mira al oriente (+x), hacia el Centro. Proporciones de fotos públicas
## (Wikimedia Commons), sin copiar modelos ni texturas.

const PED := KitMonumento.CANTERA_GRIS
## Bronce oscuro verdoso (pátina) y un poco más claro en los brillos.
const BR := Color(0.27, 0.3, 0.24)
const BR_CLARO := Color(0.36, 0.38, 0.29)
## Alto del pedestal (donde pisa la estatua).
const ALTO_PED := 14.4


func construir(k: KitMonumento) -> void:
	_fuente(k)
	_pedestal(k)
	k.con(Transform3D(Basis.IDENTITY, Vector3(0, ALTO_PED, 0)), func() -> void: _estatua(k))


func _fuente(k: KitMonumento) -> void:
	var n := 48
	# brocal: sube por fuera, banca de 60 cm, baja por dentro hasta el agua
	k.torno([Vector2(25.7, -0.6), Vector2(25.7, 0.55), Vector2(25.55, 0.7), Vector2(24.95, 0.7), Vector2(24.95, 0.3)],
		k.lados(n), "liso", PED, 2.0, 0.0, true)
	# agua
	k.torno([Vector2(24.95, 0.3), Vector2(0.0, 0.3)], k.lados(n), "agua", Color.WHITE, 6.0)
	k.col_cilindro(Vector3.ZERO, 25.7, 0.7)
	if k.lejos:
		return
	# anillo interior (taza) alrededor del pedestal
	k.torno([Vector2(12.0, 0.2), Vector2(12.0, 0.75), Vector2(11.6, 0.75), Vector2(11.6, 0.45)], n, "liso", PED, 2.0)
	# chorros hacia el centro
	for i in 24:
		var a := TAU * i / 24.0
		var d := Vector3(cos(a), 0, sin(a))
		k.barra(d * 21.0 + Vector3(0, 0.3, 0), d * 16.5 + Vector3(0, 3.6, 0), 0.12, 5, "liso", Color(0.85, 0.93, 1.0), 1.0)
		k.barra(d * 16.5 + Vector3(0, 3.6, 0), d * 12.6 + Vector3(0, 0.4, 0), 0.1, 5, "liso", Color(0.85, 0.93, 1.0), 1.0)
	# segundo anillo de chorros verticales, más altos
	for i in 16:
		var a := TAU * (i + 0.5) / 16.0
		var d := Vector3(cos(a), 0, sin(a))
		k.barra(d * 10.2 + Vector3(0, 0.3, 0), d * 9.8 + Vector3(0, 6.5, 0), 0.16, 5, "liso", Color(0.88, 0.95, 1.0), 1.0)


func _pedestal(k: KitMonumento) -> void:
	var claro := PED.lightened(0.06)
	# plataforma escalonada en el agua
	k.caja(Vector3(0, 0.45, 0), Vector3(17, 0.9, 17), "sillar", PED, 2.0)
	k.caja(Vector3(0, 1.1, 0), Vector3(15, 0.4, 15), "liso", claro, 2.0)
	# basamento con arcadas: núcleo macizo + cuatro muros de tres arcos
	var y0 := 1.3
	var alto_arc := 5.0
	if k.lejos:
		# de lejos: el bloque con la textura de arcadas
		k.caja(Vector3(0, y0 + alto_arc * 0.5, 0), Vector3(12.0, alto_arc, 12.0), "sillar", PED, 2.0)
		for d: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
			k.vano(d * 6.0 + Vector3(0, y0 + alto_arc * 0.5, 0), d, 10.0, alto_arc, "arcada", PED)
	else:
		k.caja(Vector3(0, y0 + alto_arc * 0.5, 0), Vector3(7.6, alto_arc, 7.6), "sillar", PED.darkened(0.12), 2.0)
		var huecos := [[-3.7, 2.4, 3.0], [0.0, 2.8, 3.2], [3.7, 2.4, 3.0]]
		for giro: float in [0.0, 90.0, 180.0, 270.0]:
			var c: Vector3 = KitMonumento.giro_y(giro) * Vector3(0, y0, 5.6)
			k.muro_arcos(c, giro, 12.0, alto_arc, 0.8, huecos, "sillar", PED, 2.0)
		# pilastras en las esquinas
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				k.caja(Vector3(5.75 * sx, y0 + alto_arc * 0.5, 5.75 * sz), Vector3(1.1, alto_arc, 1.1), "sillar", claro, 2.0)
	# cornisa del basamento
	k.caja(Vector3(0, y0 + alto_arc + 0.35, 0), Vector3(12.8, 0.7, 12.8), "liso", claro, 2.0)
	# fuste con placas de bronce y remate
	k.caja(Vector3(0, 7.0 + 2.6, 0), Vector3(6.6, 5.2, 6.6), "sillar", PED, 2.0)
	k.caja(Vector3(0, 12.5, 0), Vector3(7.8, 0.6, 7.8), "liso", claro, 2.0)
	k.caja(Vector3(0, 13.4, 0), Vector3(5.2, 1.2, 5.2), "sillar", PED, 2.0)
	k.caja(Vector3(0, 14.15, 0), Vector3(5.9, 0.5, 5.9), "liso", claro, 2.0)
	k.col_caja(Vector3(0, 3.6, 0), Vector3(12.8, 7.2, 12.8))
	k.col_caja(Vector3(0, 10.7, 0), Vector3(6.6, 7.0, 6.6))
	if k.lejos:
		return
	for d: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
		k.vano(d * 3.3 + Vector3(0, 9.6, 0), d, 4.0, 2.4, "bronce", KitMonumento.BRONCE_OSCURO)
		k.vano(d * 2.6 + Vector3(0, 13.4, 0), d, 3.4, 0.8, "liso", PED.darkened(0.12))
	# remates en las esquinas de la cornisa
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			k.cilindro(Vector3(5.9 * sx, 7.0, 5.9 * sz), 0.45, 0.2, 0.0, 1.1, 8, "liso", claro, 1.0)
			k.esfera(Vector3(5.9 * sx, 8.3, 5.9 * sz), 0.28, 8, "liso", claro)


## Estatua de ~8 m de pie (y = 0 = plinto), de frente a +x. Su derecha es +z.
func _estatua(k: KitMonumento) -> void:
	var n := k.lados(14)
	# plinto de bronce
	k.caja(Vector3(0, 0.2, 0), Vector3(2.8, 0.4, 3.6), "bronce", BR, 1.0)
	# peplo (falda larga) un poco aplanado de frente
	var aplanado := Transform3D(Basis.from_scale(Vector3(0.82, 1.0, 1.0)), Vector3.ZERO)
	k.con(aplanado, func() -> void:
		k.torno([Vector2(1.3, 0.4), Vector2(1.22, 0.7), Vector2(1.05, 2.0), Vector2(0.86, 3.4), Vector2(0.7, 4.25),
			Vector2(0.66, 4.45), Vector2(0.78, 5.1), Vector2(0.86, 5.55), Vector2(0.8, 5.85), Vector2(0.45, 6.05),
			Vector2(0.0, 6.1)], n, "bronce", BR, 1.5)
		# cinturón
		k.torno([Vector2(0.72, 4.28), Vector2(0.76, 4.4), Vector2(0.7, 4.55)], n, "bronce", BR_CLARO, 1.0)
	)
	# pierna izquierda adelantada (la rodilla marca la tela)
	k.esfera(Vector3(0.5, 2.6, -0.35), 0.42, k.lados(8), "bronce", BR)
	# égida (pechera) y manto que cae por la espalda
	k.cilindro(Vector3(0.1, 0, 0), 0.8, 0.55, 5.0, 5.85, k.lados(10), "bronce", BR_CLARO, 1.0, false)
	k.con(Transform3D(Basis.from_scale(Vector3(0.55, 1.0, 1.0)), Vector3.ZERO), func() -> void:
		k.tubo([Vector3(-0.45, 5.75, 0), Vector3(-0.95, 4.0, 0), Vector3(-1.35, 1.6, 0), Vector3(-1.45, 0.45, 0)],
			[0.8, 0.95, 1.1, 1.2], k.lados(10), "bronce", BR, 1.5, 0.0)
	)
	# hombros
	k.barra(Vector3(0, 5.65, -0.95), Vector3(0, 5.65, 0.95), 0.3, 8, "bronce", BR)
	# cuello, cabeza y yelmo corintio echado atrás con cimera alta
	k.cilindro(Vector3(0, 5.9, 0), 0.2, 0.18, 0, 0.5, 8, "bronce", BR, 1.0, false)
	k.esfera(Vector3(0.05, 6.78, 0), 0.45, k.lados(12), "bronce", BR)
	k.cupula(Vector3(-0.05, 0, 0), 0.53, 0.55, 6.88, k.lados(12), 4, "bronce", BR_CLARO, 1.0)
	# visera levantada sobre la frente
	k.caja(Vector3(0.42, 7.1, 0), Vector3(0.18, 0.28, 0.7), "bronce", BR_CLARO, 1.0)
	# cimera: cresta curva de adelante hacia atrás y la cola de crin
	k.tubo([Vector3(0.35, 7.25, 0), Vector3(0.1, 7.75, 0), Vector3(-0.35, 7.85, 0), Vector3(-0.75, 7.45, 0), Vector3(-0.95, 6.7, 0)],
		[0.1, 0.18, 0.2, 0.17, 0.1], 4, "bronce", BR_CLARO, 1.0, 0.0)
	k.caja(Vector3(-0.15, 7.6, 0), Vector3(1.0, 0.5, 0.09), "bronce", BR_CLARO, 1.0)
	# brazo derecho (+z) doblado hacia arriba, sosteniendo la lanza vertical
	k.tubo([Vector3(0.0, 5.65, 0.92), Vector3(0.15, 4.95, 1.3), Vector3(0.32, 5.6, 1.55), Vector3(0.36, 6.45, 1.6)],
		[0.24, 0.2, 0.16, 0.13], 8, "bronce", BR, 1.0, 0.0)
	k.esfera(Vector3(0.36, 6.5, 1.6), 0.17, k.lados(6), "bronce", BR)
	# lanza
	k.barra(Vector3(0.36, 0.4, 1.62), Vector3(0.36, 9.9, 1.62), 0.075, 6, "bronce", BR.darkened(0.15))
	k.cilindro(Vector3(0.36, 9.9, 1.62), 0.17, 0.0, 0.0, 0.95, 4, "bronce", BR.darkened(0.15), 1.0, false)
	# brazo izquierdo (-z) bajando hasta el borde del escudo
	k.tubo([Vector3(0.0, 5.65, -0.92), Vector3(0.1, 4.75, -1.25), Vector3(0.45, 4.05, -1.45), Vector3(0.62, 3.75, -1.5)],
		[0.24, 0.2, 0.16, 0.13], 8, "bronce", BR, 1.0, 0.0)
	# escudo redondo de pie en el piso a su izquierda, de cara al oriente con algo de giro
	var t := Transform3D(Basis(Vector3(0, 0, 1), deg_to_rad(-90)).rotated(Vector3.UP, deg_to_rad(-25)), Vector3(0.85, 2.05, -1.7))
	k.con(t, func() -> void:
		k.torno([Vector2(0.0, -0.1), Vector2(1.6, -0.08), Vector2(1.65, 0.05), Vector2(1.45, 0.16),
			Vector2(0.45, 0.28), Vector2(0.3, 0.38), Vector2(0.0, 0.42)], k.lados(18), "bronce", BR_CLARO, 1.0)
	)
