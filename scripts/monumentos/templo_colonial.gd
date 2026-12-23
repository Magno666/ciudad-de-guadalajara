class_name TemploColonial
extends RefCounted
## Piezas comunes de los templos coloniales/barrocos de Guadalajara (San
## Francisco, Aránzazu, Santa Mónica, Santuario de Guadalupe…), para los
## modelos de scripts/monumentos/modelos/. Convención: la nave va a lo largo de
## z, centrada en x = 0, con la FACHADA en z = -largo/2 mirando a -z.
## Todo con KitMonumento (una malla, un material).


## Nave con techo de bóveda (cañón aplanado) de ancho × largo × alto, pretil y
## contrafuertes en los costados cada `paso_contrafuerte` m (0 = sin).
static func nave(k: KitMonumento, ancho: float, largo: float, alto: float, col: Color, paso_contrafuerte := 7.0) -> void:
	k.caja(Vector3(0, alto * 0.5 - 1.5, 0), Vector3(ancho, alto + 3.0, largo), "sillar", col, 3.0, false, "liso")
	k.col_caja(Vector3(0, alto * 0.5, 0), Vector3(ancho, alto, largo))
	# bóveda: medio cilindro aplanado sobre la nave
	var perfil := PackedVector2Array()
	var n := 3 if k.lejos else 6
	for i in n + 1:
		var a := PI * i / n
		perfil.append(Vector2(cos(a) * ancho * 0.42, sin(a) * ancho * 0.16))
	k.extruir(perfil, Transform3D(Basis.IDENTITY, Vector3(0, alto, -largo * 0.5 + 1.0)), largo - 2.0, "liso", col.darkened(0.05), 3.0)
	if paso_contrafuerte <= 0.0:
		return
	var cuantos := int(floor((largo - 6.0) / paso_contrafuerte))
	for s: float in [-1.0, 1.0]:
		for i in cuantos + 1:
			var z := -largo * 0.5 + 3.0 + i * (largo - 6.0) / maxf(1.0, cuantos)
			k.cilindro(Vector3((ancho * 0.5 + 0.6) * s, 0, z), 0.9, 0.6, -1.0, alto * 0.85, 4, "sillar", col.darkened(0.04), 2.0, true, 45.0)
			k.col_caja(Vector3((ancho * 0.5 + 0.6) * s, alto * 0.4, z), Vector3(1.3, alto * 0.8, 1.3))
		if not k.lejos:
			k.fila_vanos(Vector3(ancho * 0.5 * s, 0, -largo * 0.5 + 6.0), Vector3(ancho * 0.5 * s, 0, largo * 0.5 - 4.0), alto * 0.7,
				Vector3(s, 0, 0), paso_contrafuerte, 1.6, 3.0, "ventana_arco", col)


## Cúpula sobre tambor octagonal con linternilla, centrada en c (piso del tambor).
static func cupula(k: KitMonumento, c: Vector3, r: float, alto_tambor: float, casilla: String, col: Color, tinte := Color.WHITE) -> void:
	k.con(Transform3D(Basis.IDENTITY, c), func() -> void:
		k.torno([Vector2(r, 0.0), Vector2(r, alto_tambor), Vector2(r + 0.35, alto_tambor + 0.2), Vector2(r, alto_tambor + 0.5)],
			k.lados(8), "sillar", col, 2.0, 22.5, false)
		k.torno([Vector2(r, alto_tambor + 0.5), Vector2(r * 0.92, alto_tambor + r * 0.45), Vector2(r * 0.7, alto_tambor + r * 0.78),
			Vector2(r * 0.32, alto_tambor + r * 0.97), Vector2(r * 0.22, alto_tambor + r)], k.lados(16), casilla, tinte, 2.0)
		k.cilindro(Vector3(0, alto_tambor + r, 0), r * 0.22, r * 0.2, 0.0, r * 0.35, 8, "liso", col, 1.0)
		k.cupula(Vector3.ZERO, r * 0.22, r * 0.2, alto_tambor + r * 1.35, 8, 3, casilla, tinte, 1.0)
		k.barra(Vector3(0, alto_tambor + r * 1.55, 0), Vector3(0, alto_tambor + r * 1.55 + 1.6, 0), 0.07, 4, "metal", Color(0.3, 0.3, 0.3))
		k.barra(Vector3(-0.5, alto_tambor + r * 1.55 + 1.2, 0), Vector3(0.5, alto_tambor + r * 1.55 + 1.2, 0), 0.06, 4, "metal", Color(0.3, 0.3, 0.3))
		if not k.lejos:
			for i in 8:
				var a := TAU * (i + 0.5) / 8.0 + PI / 8.0
				var d := Vector3(cos(a), 0, sin(a))
				k.vano(d * r * 0.93 + Vector3(0, alto_tambor * 0.5, 0), d, r * 0.45, alto_tambor * 0.6, "ventana_arco", col)
	)


## Torre campanario de base cuadrada `lado`: cubo hasta `alto_cubo`, uno o dos
## cuerpos de campanas con vanos de arco y remate (cupulín o pirámide).
static func torre(k: KitMonumento, c: Vector3, lado: float, alto_cubo: float, cuerpos: int, col: Color, remate := "cupulin",
		casilla_remate := "liso", tinte_remate := Color.WHITE) -> void:
	k.caja(c + Vector3(0, alto_cubo * 0.5 - 1.0, 0), Vector3(lado, alto_cubo + 2.0, lado), "sillar", col, 3.0)
	k.col_caja(c + Vector3(0, alto_cubo * 0.5, 0), Vector3(lado, alto_cubo, lado))
	var y := alto_cubo
	var l := lado
	for i in cuerpos:
		var h := l * 0.95
		k.caja(c + Vector3(0, y + 0.25, 0), Vector3(l + 0.6, 0.5, l + 0.6), "liso", col.lightened(0.05), 2.0)
		k.caja(c + Vector3(0, y + 0.5 + h * 0.5, 0), Vector3(l * 0.86, h, l * 0.86), "sillar", col, 2.0)
		if not k.lejos:
			for d: Vector3 in [Vector3.BACK, Vector3.FORWARD, Vector3.RIGHT, Vector3.LEFT]:
				k.vano(c + d * l * 0.43 + Vector3(0, y + 0.5 + h * 0.5, 0), d, l * 0.55, h * 0.8, "arcada", col)
				# pilastras/columnas en las esquinas del cuerpo
			for sx: float in [-1.0, 1.0]:
				for sz: float in [-1.0, 1.0]:
					k.columna(c + Vector3(l * 0.45 * sx, y + 0.5, l * 0.45 * sz), h, l * 0.06, "liso", col.lightened(0.06))
		y += 0.5 + h
		l *= 0.8
	k.caja(c + Vector3(0, y + 0.25, 0), Vector3(l + 0.8, 0.5, l + 0.8), "liso", col.lightened(0.05), 2.0)
	y += 0.5
	if remate == "piramide":
		k.cilindro(c + Vector3(0, y, 0), l * 0.62, 0.0, 0.0, l * 1.6, 4, casilla_remate, tinte_remate, 2.0, false, 45.0)
		y += l * 1.6
	else:
		k.cupula(c, l * 0.45, l * 0.6, y, 8, 3, casilla_remate, tinte_remate, 1.5)
		y += l * 0.6
	k.barra(c + Vector3(0, y, 0), c + Vector3(0, y + 1.8, 0), 0.07, 4, "metal", Color(0.3, 0.3, 0.3))
	k.barra(c + Vector3(-0.5, y + 1.3, 0), c + Vector3(0.5, y + 1.3, 0), 0.06, 4, "metal", Color(0.3, 0.3, 0.3))
	if not k.lejos:
		# pináculos (perillones) en las esquinas del cubo
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				k.esfera(c + Vector3(lado * 0.5 * sx, alto_cubo + 0.9, lado * 0.5 * sz), 0.35, 6, "liso", col.lightened(0.06))


## Portada barroca en un muro con cara en z = z_cara (mirando a `n`, -z o ±x
## según `giro` en grados: 0 = mirando a -z). Dos cuerpos con columnas
## (salomónicas sugeridas con espiral), puerta, ventana del coro y remate mixtilíneo.
static func portada(k: KitMonumento, c: Vector3, giro: float, ancho: float, alto: float, col: Color, salomonicas := true) -> void:
	k.con(KitMonumento.giro_y(giro, c), func() -> void:
		# en este marco la portada mira a -z y su cara está en z = 0
		var claro := col.lightened(0.06)
		k.caja(Vector3(0, alto * 0.5, -0.35), Vector3(ancho, alto, 0.7), "sillar", claro, 2.0)
		k.col_caja(Vector3(0, alto * 0.5, -0.65), Vector3(ancho, alto, 1.3))
		var remate := PackedVector2Array([Vector2(-ancho * 0.5, 0), Vector2(ancho * 0.5, 0), Vector2(ancho * 0.5, 0.6),
			Vector2(ancho * 0.3, 1.6), Vector2(ancho * 0.18, 2.8), Vector2(ancho * 0.08, 3.2), Vector2(-ancho * 0.08, 3.2),
			Vector2(-ancho * 0.18, 2.8), Vector2(-ancho * 0.3, 1.6), Vector2(-ancho * 0.5, 0.6)])
		k.extruir(remate, Transform3D(Basis.IDENTITY, Vector3(0, alto, -0.7)), 0.7, "sillar", claro, 2.0)
		if k.lejos:
			k.vano(Vector3(0, alto * 0.28, -0.7), Vector3.FORWARD, ancho * 0.35, alto * 0.5, "puerta", col)
			return
		k.vano(Vector3(0, alto * 0.25, -0.72), Vector3.FORWARD, ancho * 0.32, alto * 0.5, "puerta", col)
		k.vano(Vector3(0, alto * 0.72, -0.72), Vector3.FORWARD, ancho * 0.24, alto * 0.3, "ventana_arco", col)
		k.caja(Vector3(0, alto * 0.53, -0.9), Vector3(ancho, 0.4, 0.5), "liso", claro, 1.0)
		k.caja(Vector3(0, alto - 0.2, -0.9), Vector3(ancho + 0.4, 0.4, 0.5), "liso", claro, 1.0)
		for s: float in [-1.0, 1.0]:
			for x: float in [ancho * 0.28, ancho * 0.42]:
				for piso in 2:
					var y0 := 0.0 if piso == 0 else alto * 0.55
					var h := alto * 0.52 if piso == 0 else alto * 0.43
					var pc := Vector3(x * s, y0, -1.0)
					if salomonicas:
						var camino := []
						var radios := []
						for i in 13:
							var t := float(i) / 12.0
							camino.append(pc + Vector3(cos(t * TAU * 3.0) * 0.1, t * h, sin(t * TAU * 3.0) * 0.1))
							radios.append(0.2)
						k.tubo(camino, radios, 6, "liso", claro, 1.0, 0.0)
					else:
						k.columna(pc, h, 0.22, "liso", claro)
			# santo en nicho entre las columnas del segundo cuerpo
			k.vano(Vector3(ancho * 0.35 * s, alto * 0.75, -0.72), Vector3.FORWARD, 0.9, 1.8, "liso", col.darkened(0.25))
			k.figura(Vector3(ancho * 0.35 * s, alto * 0.62, -0.85), 1.5, 180.0, "liso", claro)
	)


## Cruz de metal.
static func cruz(k: KitMonumento, c: Vector3, alto := 1.8) -> void:
	k.barra(c, c + Vector3(0, alto, 0), 0.07, 4, "metal", Color(0.3, 0.3, 0.3))
	k.barra(c + Vector3(-alto * 0.28, alto * 0.72, 0), c + Vector3(alto * 0.28, alto * 0.72, 0), 0.06, 4, "metal", Color(0.3, 0.3, 0.3))


## Reja de barrotes de a → b (pies), de y0 a y0 + alto, un barrote cada `paso` m,
## con pasamanos arriba y abajo. De lejos no se dibuja.
static func reja(k: KitMonumento, a: Vector3, b: Vector3, y0: float, alto: float, paso := 0.35) -> void:
	if k.lejos:
		return
	var negro := Color(0.12, 0.12, 0.12)
	var largo := a.distance_to(b)
	var n := maxi(1, int(largo / paso))
	for i in n + 1:
		var p := a.lerp(b, float(i) / n)
		k.barra(p + Vector3(0, y0, 0), p + Vector3(0, y0 + alto, 0), 0.025, 3, "metal", negro)
	for y: float in [y0 + 0.05, y0 + alto]:
		k.barra(a + Vector3(0, y, 0), b + Vector3(0, y, 0), 0.04, 4, "metal", negro)


## Remate mixtilíneo (silueta barroca) sobre el muro de una fachada que mira a
## -z, con base en c (centro, arriba del muro).
static func remate_fachada(k: KitMonumento, c: Vector3, ancho: float, alto: float, grosor: float, col: Color) -> void:
	var p := PackedVector2Array([Vector2(-ancho * 0.5, 0), Vector2(ancho * 0.5, 0), Vector2(ancho * 0.5, alto * 0.25),
		Vector2(ancho * 0.32, alto * 0.45), Vector2(ancho * 0.22, alto * 0.8), Vector2(ancho * 0.1, alto),
		Vector2(-ancho * 0.1, alto), Vector2(-ancho * 0.22, alto * 0.8), Vector2(-ancho * 0.32, alto * 0.45), Vector2(-ancho * 0.5, alto * 0.25)])
	k.extruir(p, Transform3D(Basis.IDENTITY, c + Vector3(0, 0, -grosor * 0.5)), grosor, "sillar", col, 2.0)
