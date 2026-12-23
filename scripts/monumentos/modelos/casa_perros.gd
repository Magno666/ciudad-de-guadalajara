extends RefCounted
## Casa de los Perros (hoy Museo del Periodismo y las Artes Gráficas, MUPAG),
## Av. Fray Antonio Alcalde 225, lado poniente del Paseo Alcalde, entre San
## Felipe y Reforma. Casona de dos niveles con fachada de cantera; en 1896 doña
## María Ana González-Rubio mandó poner en la cornisa/pretil los dos perros
## (San Bernardo, fundidos en zinc con alma de hierro) que le dan el nombre.
## OSM no tiene la huella (solo el punto del museo): huella manual de ~22 × 30 m
## con la fachada en -z local; rot = -92.7 la pone de frente al oriente (Alcalde).
## Aproximado: ancho y fondo, número de vanos (5 ejes), el remate central y la
## posición exacta de los perros sobre el pretil.

const C := Color(0.86, 0.76, 0.66)
const C_MARCO := Color(0.78, 0.68, 0.56)
const PERRO := Color(0.46, 0.44, 0.4)
const ANCHO := 22.0
const FONDO := 30.0
const Y1 := 5.6
const Y2 := 10.8
const ZF := -15.0   # fachada


func construir(k: KitMonumento) -> void:
	k.caja(Vector3(0, (Y2 - 3.0) * 0.5, 0), Vector3(ANCHO, Y2 + 3.0, FONDO), "sillar", C, 3.0, false, "liso")
	k.col_caja(Vector3(0, Y2 * 0.5, 0), Vector3(ANCHO, Y2, FONDO))
	# cornisa y pretil con balaustrada
	k.caja(Vector3(0, Y2 + 0.3, ZF + 0.1), Vector3(ANCHO + 0.4, 0.6, 1.0), "liso", C_MARCO, 2.0)
	k.caja(Vector3(0, Y2 + 0.75, 0), Vector3(ANCHO, 0.3, FONDO), "liso", C, 2.0)
	# remate central con frontón curvo
	var rem := PackedVector2Array([Vector2(-3.2, 0), Vector2(3.2, 0), Vector2(3.2, 1.2), Vector2(2.2, 1.6), Vector2(1.2, 2.3),
		Vector2(0.0, 2.6), Vector2(-1.2, 2.3), Vector2(-2.2, 1.6), Vector2(-3.2, 1.2)])
	k.extruir(rem, Transform3D(Basis.IDENTITY, Vector3(0, Y2 + 0.6, ZF - 0.1)), 0.7, "sillar", C_MARCO, 2.0)
	# los dos perros en el pretil, a los lados del remate, viendo a la calle
	for s: float in [-1.0, 1.0]:
		var p := Vector3(s * 5.2, Y2 + 0.6, ZF + 0.3)
		k.caja(p + Vector3(0, 0.35, 0), Vector3(1.1, 0.7, 1.1), "liso", C_MARCO, 1.0)
		_perro(k, p + Vector3(0, 0.7, 0), 180.0 + s * 12.0)
	if k.lejos:
		return
	_balaustrada(k)
	_fachada(k)
	# ventanas de los costados y atrás (casas vecinas los tapan casi siempre)
	for c in [[Vector3(-ANCHO * 0.5, 0, ZF), Vector3(-ANCHO * 0.5, 0, -ZF), Vector3.LEFT],
			[Vector3(ANCHO * 0.5, 0, ZF), Vector3(ANCHO * 0.5, 0, -ZF), Vector3.RIGHT]]:
		k.fila_vanos(c[0], c[1], 8.2, c[2], 6.0, 1.4, 2.6, "ventana_arco", C)


## Perro San Bernardo sentado (~1.4 m), de frente hacia +z local girado `giro`.
func _perro(k: KitMonumento, b: Vector3, giro: float) -> void:
	# un poco más grandes que en la realidad (~1.2 m) para que se lean desde la calle
	var t := KitMonumento.giro_y(giro, b) * Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 1.3), Vector3.ZERO)
	k.con(t, func() -> void:
		# torso erguido (sentado), un poco inclinado hacia adelante
		k.con(Transform3D(Basis(Vector3.RIGHT, deg_to_rad(18.0)), Vector3(0, 0, -0.1)), func() -> void:
			k.torno([Vector2(0.0, 0.0), Vector2(0.34, 0.05), Vector2(0.37, 0.3), Vector2(0.3, 0.65), Vector2(0.22, 0.88), Vector2(0.0, 0.95)],
				k.lados(8), "bronce", PERRO, 1.0)
		)
		# ancas
		for s: float in [-1.0, 1.0]:
			k.esfera(Vector3(s * 0.22, 0.2, -0.22), 0.24, 6, "bronce", PERRO)
		if k.lejos:
			k.caja(Vector3(0, 1.05, 0.18), Vector3(0.36, 0.34, 0.5), "bronce", PERRO, 1.0)
			return
		# cabeza, hocico, orejas caídas
		k.esfera(Vector3(0, 1.1, 0.12), 0.21, 8, "bronce", PERRO)
		k.caja(Vector3(0, 1.03, 0.36), Vector3(0.22, 0.18, 0.26), "bronce", PERRO, 1.0)
		k.esfera(Vector3(0, 1.08, 0.49), 0.05, 4, "bronce", PERRO.darkened(0.3))
		for s: float in [-1.0, 1.0]:
			k.caja(Vector3(s * 0.2, 1.02, 0.1), Vector3(0.06, 0.26, 0.16), "bronce", PERRO, 1.0)
			# patas delanteras rectas
			k.barra(Vector3(s * 0.13, 0.62, 0.2), Vector3(s * 0.13, 0.03, 0.3), 0.065, 5, "bronce", PERRO)
			k.caja(Vector3(s * 0.13, 0.04, 0.35), Vector3(0.13, 0.08, 0.18), "bronce", PERRO, 1.0)
		# cola en el piso
		k.barra(Vector3(0, 0.06, -0.42), Vector3(0.3, 0.05, -0.1), 0.05, 4, "bronce", PERRO)
	)


func _balaustrada(k: KitMonumento) -> void:
	var y := Y2 + 0.6
	for tramo in [[-ANCHO * 0.5 + 0.3, -6.0], [-4.4, -3.3], [3.3, 4.4], [6.0, ANCHO * 0.5 - 0.3]]:
		var x0: float = tramo[0]
		var x1: float = tramo[1]
		if x1 - x0 < 0.5:
			continue
		var cx := (x0 + x1) * 0.5
		k.caja(Vector3(cx, y + 1.0, ZF + 0.25), Vector3(x1 - x0, 0.16, 0.5), "liso", C_MARCO, 1.0)
		var x := x0 + 0.25
		while x < x1 - 0.1:
			k.cilindro(Vector3(x, y, ZF + 0.25), 0.1, 0.07, 0.0, 0.92, 5, "liso", C_MARCO, 1.0, false)
			x += 0.36


## Fachada de cinco ejes: portón central, ventanas con reja abajo y balcones arriba.
func _fachada(k: KitMonumento) -> void:
	var n := Vector3.FORWARD
	var z := ZF
	# zócalo, impostas y pilastras entre ejes
	k.caja(Vector3(0, 0.45, z - 0.08), Vector3(ANCHO, 0.9, 0.3), "sillar", C_MARCO, 1.5)
	k.caja(Vector3(0, Y1, z - 0.12), Vector3(ANCHO + 0.2, 0.35, 0.4), "liso", C_MARCO, 1.5)
	for i in 6:
		var x := -ANCHO * 0.5 + 0.5 + (ANCHO - 1.0) * i / 5.0
		k.caja(Vector3(x, Y2 * 0.5, z - 0.12), Vector3(0.7, Y2, 0.3), "liso", C_MARCO, 1.5)
	var ejes := []
	for i in 5:
		ejes.append(-ANCHO * 0.5 + 0.5 + (ANCHO - 1.0) * (i + 0.5) / 5.0)
	for i in 5:
		var x: float = ejes[i]
		if i == 2:
			# portón con marco de cantera
			k.caja(Vector3(x, 2.4, z - 0.15), Vector3(2.9, 4.8, 0.3), "liso", C_MARCO, 1.0)
			k.vano(Vector3(x, 2.15, z - 0.3), n, 2.2, 4.3, "puerta", Color(0.75, 0.6, 0.45))
		else:
			k.caja(Vector3(x, 2.9, z - 0.12), Vector3(2.0, 3.4, 0.25), "liso", C_MARCO, 1.0)
			k.vano(Vector3(x, 2.9, z - 0.25), n, 1.5, 2.9, "ventana_arco", C)
			TemploColonial.reja(k, Vector3(x - 0.8, 0, z - 0.45), Vector3(x + 0.8, 0, z - 0.45), 1.4, 3.0, 0.25)
		# planta alta: balcón con puerta-ventana y vitral
		var w := 2.0 if i == 2 else 1.6
		k.caja(Vector3(x, Y1 + 2.6, z - 0.12), Vector3(w + 0.5, 3.8, 0.25), "liso", C_MARCO, 1.0)
		k.vano(Vector3(x, Y1 + 2.5, z - 0.25), n, w, 3.4, "ventana_arco", Color(0.95, 0.9, 0.85))
		k.caja(Vector3(x, Y1 + 0.45, z - 0.55), Vector3(w + 1.0, 0.15, 0.9), "liso", C_MARCO, 1.0)
		TemploColonial.reja(k, Vector3(x - (w + 0.9) * 0.5, 0, z - 0.95), Vector3(x + (w + 0.9) * 0.5, 0, z - 0.95), Y1 + 0.5, 1.0, 0.2)
		# copete sobre cada balcón
		k.caja(Vector3(x, Y1 + 4.7, z - 0.2), Vector3(w + 0.9, 0.3, 0.4), "liso", C_MARCO, 1.0)
	# placa del museo (sin logos)
	k.vano(Vector3(ejes[2], 5.0, z - 0.32), n, 2.4, 0.5, "bronce", KitMonumento.BRONCE)
