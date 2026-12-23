extends RefCounted
## Catedral de Guadalajara (Catedral de la Asunción de María Santísima).
## Referencias de forma: huella de OSM (way 89819878) y fotos públicas (solo
## para proporciones). Fachada al poniente (-x local) hacia Plaza Guadalajara;
## dos torres de ~65 m con agujas de azulejo amarillo (1854), nave de ~18 m,
## cúpula de azulejo sobre el crucero y bloque de sacristía al oriente.
## Local: nave x -32..32, z -15.5..15.5 (ancla = centro de la nave).

const ALTO_NAVE := 18.0
const C := KitMonumento.CANTERA


func construir(k: KitMonumento) -> void:
	_nave(k)
	for lado: float in [-1.0, 1.0]:
		_torre(k, Vector3(-27.5, 0, 11.0 * lado))
	_fachada(k)
	_cupula(k)


func _nave(k: KitMonumento) -> void:
	# cuerpo de la nave (con zócalo hasta 3 m abajo por si el terreno baja)
	k.caja(Vector3(1, (ALTO_NAVE - 3) * 0.5, 0), Vector3(62, ALTO_NAVE + 3, 31), "sillar", C, 3.0, false, "liso")
	k.col_caja(Vector3(1, ALTO_NAVE * 0.5, 0), Vector3(62, ALTO_NAVE, 31))
	# cornisa
	k.caja(Vector3(1, ALTO_NAVE + 0.4, 0), Vector3(63, 0.8, 32), "liso", C.lightened(0.05))
	# bloque oriente (sacristía, ábside): x 32..46
	k.caja(Vector3(39, 6.5, 3.2), Vector3(14, 19, 41.5), "sillar", C, 3.0, false, "liso")
	k.col_caja(Vector3(39, 8, 3.2), Vector3(14, 16, 41.5))
	k.caja(Vector3(39, 16.3, 3.2), Vector3(14.6, 0.6, 42), "liso", C.lightened(0.05))
	# bóveda de cañón sobre la nave (perfil de arco extruido a lo largo de x)
	var arco := PackedVector2Array()
	var segs := 3 if k.lejos else 10
	for i in segs + 1:
		var a := PI * i / segs
		arco.append(Vector2(cos(a) * 11.0, sin(a) * 3.6))
	var plano := Transform3D(Basis(Vector3(0, 0, 1), Vector3.UP, Vector3(-1, 0, 0)), Vector3(30, ALTO_NAVE + 0.8, 0))
	k.extruir(arco, plano, 52.0, "liso", C.lightened(0.08), 4.0)
	if k.lejos:
		return
	# contrafuertes y ventanas en los costados
	for lado: float in [-1.0, 1.0]:
		var z := 15.5 * lado
		var n := Vector3(0, 0, lado)
		for i in 8:
			var x := -22.0 + i * 7.6
			k.caja(Vector3(x, (ALTO_NAVE - 1) * 0.5, z + 0.5 * lado), Vector3(1.4, ALTO_NAVE + 1, 1.0), "sillar", C.darkened(0.04))
			if i < 7:
				k.vano(Vector3(x + 3.8, 11.5, z), n, 2.4, 4.6, "ventana_arco", C)
				k.vano(Vector3(x + 3.8, 3.2, z), n, 2.0, 3.6, "ventana_arco", C)
		# remates (pináculos) sobre la cornisa
		for i in 8:
			k.cilindro(Vector3(-22.0 + i * 7.6, ALTO_NAVE + 0.8, z), 0.45, 0.0, 0.0, 1.8, 4, "liso", C, 2.0, false, 45)
		# portada lateral (la norte da a la plaza de la Rotonda): sencilla, con
		# pilastras toscanas, entablamento y frontón triangular (Cornejo Franco)
		var zp := z + 1.0 * lado
		k.caja(Vector3(-3.0, 3.6, zp + 0.05 * lado), Vector3(5.0, 7.2, 0.1), "sillar", C.darkened(0.03), 1.0)
		k.vano(Vector3(-3.0, 3.3, zp + 0.1 * lado), n, 4.0, 5.6, "puerta", C)
		for dx: float in [-2.25, 2.25]:
			k.caja(Vector3(-3.0 + dx, 3.6, zp + 0.25 * lado), Vector3(0.6, 7.2, 0.35), "liso", C.lightened(0.05), 1.5)
		k.caja(Vector3(-3.0, 7.5, zp + 0.25 * lado), Vector3(5.4, 0.6, 0.45), "liso", C.lightened(0.06), 1.5)
		k.fronton(Vector3(-3.0, 7.8, zp + 0.25 * lado), 0.0 if lado > 0.0 else 180.0, 5.4, 1.4, 0.4, "liso", C.lightened(0.04))
	# ventanas del bloque oriente
	k.fila_vanos(Vector3(46, 0, -17.5), Vector3(46, 0, 24), 9.0, Vector3.RIGHT, 6.0, 2.2, 4.0, "ventana_arco", C)


func _torre(k: KitMonumento, b: Vector3) -> void:
	var tono := C.darkened(0.02)
	# cuerpo bajo (cuadrado, hasta arriba de la fachada)
	k.caja(b + Vector3(0, 10.5, 0), Vector3(9, 27, 9), "sillar", tono)
	k.col_caja(b + Vector3(0, 12, 0), Vector3(9, 24, 9))
	k.caja(b + Vector3(0, 24.5, 0), Vector3(10.2, 1.0, 10.2), "liso", C.lightened(0.06))
	# primer campanario: núcleo con arcos y columnas en las esquinas
	k.caja(b + Vector3(0, 29, 0), Vector3(7.2, 8, 7.2), "sillar", tono)
	k.caja(b + Vector3(0, 33.4, 0), Vector3(8.6, 0.8, 8.6), "liso", C.lightened(0.06))
	# segundo campanario (octagonal)
	k.con(Transform3D(Basis.IDENTITY, b), func() -> void:
		k.torno([Vector2(3.9, 33.8), Vector2(3.9, 39.6), Vector2(4.4, 39.8), Vector2(4.4, 40.6), Vector2(3.6, 41.0)],
			k.lados(8), "sillar", tono, 2.5, 22.5, false)
		# aguja de azulejo amarillo (perfil un poco cóncavo, como las de 1854)
		var aguja := [Vector2(3.6, 41.0), Vector2(3.2, 44.0), Vector2(2.55, 49.0), Vector2(1.8, 54.0),
			Vector2(1.05, 58.5), Vector2(0.45, 62.0), Vector2(0.0, 64.2)]
		if k.lejos:
			aguja = [Vector2(3.6, 41.0), Vector2(2.4, 49.5), Vector2(1.0, 58.5), Vector2(0.0, 64.2)]
		k.torno(aguja, k.lados(8), "azulejo_amarillo", Color.WHITE, 2.2, 22.5, false)
	)
	if k.lejos:
		return
	k.barra(b + Vector3(0, 64.0, 0), b + Vector3(0, 66.2, 0), 0.08, 4, "metal", Color(0.3, 0.3, 0.3))
	k.barra(b + Vector3(0, 65.4, -0.55), b + Vector3(0, 65.4, 0.55), 0.07, 4, "metal", Color(0.3, 0.3, 0.3))
	k.esfera(b + Vector3(0, 64.2, 0), 0.3, 8, "bronce", KitMonumento.AMARILLO)
	for d: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
		# arcos del campanario y ventanas del cuerpo bajo
		k.vano(b + d * 3.6 + Vector3(0, 29, 0), d, 3.6, 6.2, "arcada", tono)
		k.vano(b + d * 4.5 + Vector3(0, 19, 0), d, 2.0, 3.8, "ventana_arco", tono)
		k.vano(b + d * 4.5 + Vector3(0, 10, 0), d, 1.6, 3.0, "ventana_arco", tono)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var esq := b + Vector3(3.9 * sx, 25, 3.9 * sz)
			k.columna(esq, 8.0, 0.38, "liso", C.lightened(0.04))
			# pináculos sobre el primer campanario
			k.cilindro(b + Vector3(3.8 * sx, 33.8, 3.8 * sz), 0.6, 0.0, 0.0, 2.8, 4, "azulejo_amarillo", Color.WHITE, 1.5, false, 45)
	# ventanas del segundo campanario (8 caras)
	for i in 8:
		var a := TAU * i / 8.0
		var d := Vector3(cos(a), 0, sin(a))
		k.vano(b + d * 3.62 + Vector3(0, 36.8, 0), d, 1.5, 4.0, "arcada", tono)


## Fachada poniente entre las torres: TRES portadas (José Cornejo Franco,
## «Reseña de la Catedral de Guadalajara», 1960; en.wikipedia): la central, más
## alta, de dos cuerpos con columnas pareadas, y dos laterales más bajas; las
## tres con arco de medio punto y puerta de madera CERRADA (nada de hueco
## negro; no se atraviesa). En el entablamento, entre las dos cornisas, el
## Salmo 126 en latín (Cornejo Franco: «NISI DOMINVS AEDIFICAVERIT DOMVM IN
## VANVM LABORAVERVNT QVI AEDIFICANT EAM»).
const PUERTA_C := [0.0, 3.6, 5.3]      ## [z centro, ancho, arranque del arco]
const PUERTA_L := [4.9, 2.0, 3.7]
const MADERA := Color(0.36, 0.22, 0.12)


func _fachada(k: KitMonumento) -> void:
	# portada central entre las torres (muro de x = -32.25 a -29.75)
	var x := -31.0
	var huecos := [PUERTA_C, [-PUERTA_L[0], PUERTA_L[1], PUERTA_L[2]], PUERTA_L]
	if k.lejos:
		huecos = []
	k.muro_arcos(Vector3(x, 0, 0), -90, 13.0, 20.0, 2.5, huecos, "sillar", C)
	# muros sólidos entre las puertas y arriba de ellas (los vanos se cierran con la puerta)
	var a2: float = PUERTA_C[1] * 0.5
	k.col_caja(Vector3(x, 10, a2 + (6.5 - a2) * 0.5), Vector3(2.5, 20, 6.5 - a2))
	k.col_caja(Vector3(x, 10, -a2 - (6.5 - a2) * 0.5), Vector3(2.5, 20, 6.5 - a2))
	k.col_caja(Vector3(x, 14.5, 0), Vector3(2.5, 11, PUERTA_C[1] + 0.2))
	# remate: cuerpo alto y frontón
	k.caja(Vector3(x, 20.6, 0), Vector3(2.8, 1.2, 14), "liso", C.lightened(0.06))
	k.fronton(Vector3(x, 21.2, 0), -90, 9.0, 4.2, 2.0, "sillar", C)
	if k.lejos:
		return
	# puertas de madera, metidas 1.85 m en el vano (el descanso de la portada se pisa)
	for h: Array in huecos:
		_puerta(k, -30.4, h[0], h[1], h[2])
	k.col_caja(Vector3(-30.05, 4.0, 0), Vector3(0.7, 8.0, PUERTA_C[1] + 0.2))
	# columnas pareadas a los lados de la puerta central, en dos cuerpos
	for z: float in [-3.0, -2.35, 2.35, 3.0]:
		k.columna(Vector3(x - 1.8, 0, z), 9.0, 0.34, "liso", C.lightened(0.04))
		k.columna(Vector3(x - 1.8, 10.2, z), 8.0, 0.3, "liso", C.lightened(0.04))
	# laterales: pilastras dóricas, entablamento, frontón triangular y óculo encima
	for s: float in [-1.0, 1.0]:
		var zl: float = PUERTA_L[0] * s
		for dz: float in [-1.25, 1.25]:
			k.caja(Vector3(x - 1.4, 2.9, zl + dz), Vector3(0.3, 5.8, 0.45), "liso", C.lightened(0.04), 1.5)
		k.caja(Vector3(x - 1.45, 6.05, zl), Vector3(0.4, 0.5, 3.3), "liso", C.lightened(0.06), 1.5)
		k.fronton(Vector3(x - 1.45, 6.3, zl), -90, 3.3, 1.0, 0.4, "liso", C.lightened(0.04))
		k.esfera(Vector3(x - 1.45, 7.6, zl), 0.25, 8, "liso", C.lightened(0.04))
		k.con(Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(x - 1.27, 11.0, zl)), func() -> void:
			k.torno([Vector2(0.95, 0.0), Vector2(0.95, 0.06), Vector2(0.7, 0.06), Vector2(0.7, 0.0)], 14, "liso", C.lightened(0.06), 1.0)
		)
		k.vano(Vector3(x - 1.27, 11.0, zl), Vector3.LEFT, 1.4, 1.4, "vidrio", C)
	k.caja(Vector3(x - 1.6, 9.6, 0), Vector3(1.6, 1.2, 7.6), "liso", C.lightened(0.06))
	k.caja(Vector3(x - 1.6, 18.6, 0), Vector3(1.6, 0.9, 13.0), "liso", C.lightened(0.06))
	# segundo cuerpo: tres nichos con esculturas (la Asunción al centro, San Pedro y San Pablo)
	k.vano(Vector3(x - 1.25, 14.2, 0), Vector3.LEFT, 2.4, 4.2, "arcada", C.darkened(0.25))
	k.figura(Vector3(x - 1.55, 12.3, 0), 2.6, -90.0, "liso", C.lightened(0.08), "aureola")
	for z: float in [-2.85, 2.85]:
		k.vano(Vector3(x - 1.25, 13.9, z), Vector3.LEFT, 1.2, 2.8, "arcada", C.darkened(0.25))
		k.figura(Vector3(x - 1.5, 12.6, z), 1.9, -90.0, "liso", C.lightened(0.08))
	# entablamento entre las dos cornisas con la inscripción del Salmo 126
	k.caja(Vector3(x - 1.33, 19.55, 0), Vector3(0.2, 1.0, 13.0), "liso", C.lightened(0.1), 1.5)
	# en un solo renglón: desde la plaza la cornisa de abajo tapaba el segundo
	k.texto(Vector3(x - 1.43, 19.62, 0), Vector3.LEFT,
		"NISI DOMINVS AEDIFICAVERIT DOMVM IN VANVM LABORAVERVNT QVI AEDIFICANT EAM", 0.2, Color(0.3, 0.25, 0.18))
	# reloj del frontón
	k.vano(Vector3(x - 1.06, 22.4, 0), Vector3.LEFT, 1.8, 1.8, "reloj", C)
	# cruz del frontón
	k.barra(Vector3(x, 25.3, 0), Vector3(x, 27.0, 0), 0.1, 4, "metal", Color(0.3, 0.3, 0.3))
	k.barra(Vector3(x, 26.4, -0.5), Vector3(x, 26.4, 0.5), 0.08, 4, "metal", Color(0.3, 0.3, 0.3))
	# escalinata
	k.escalones(Vector3(-32.3, 0, 0), 90, 22.0, 0.45, 0.17, 3, "piso", KitMonumento.CANTERA_GRIS)
	# piso de la portada, al nivel de la escalinata (se sube hasta la puerta)
	k.caja(Vector3(-31.0, 0.25, 0), Vector3(2.6, 0.52, 5.8), "piso", KitMonumento.CANTERA_GRIS, 2.0)
	k.col_caja(Vector3(-31.0, -0.05, 0), Vector3(2.7, 1.12, 5.8), 0.0, true)
	for s: float in [-1.0, 1.0]:
		k.caja(Vector3(-31.0, 0.25, PUERTA_L[0] * s), Vector3(2.6, 0.52, 2.4), "piso", KitMonumento.CANTERA_GRIS, 2.0)


## Puerta de madera de dos hojas que llena el arco (z centro `zc`, ancho `w`,
## arranque `arr`), en el plano x = `xp`, de frente al poniente (-x).
func _puerta(k: KitMonumento, xp: float, zc: float, w: float, arr: float) -> void:
	var y0 := 0.5
	var pol := PackedVector2Array([Vector2(-w * 0.5, y0), Vector2(w * 0.5, y0)])
	for i in 13:
		var a := PI * i / 12.0
		pol.append(Vector2(cos(a) * w * 0.5, arr + sin(a) * w * 0.5))
	# plano: u = z, v = y, grosor hacia +x (adentro)
	var plano := Transform3D(Basis(Vector3(0, 0, 1), Vector3.UP, Vector3(1, 0, 0)), Vector3(xp, 0, zc))
	k.extruir(pol, plano, 0.25, "liso", MADERA, 1.0)
	# junta entre las dos hojas, tableros, chapetones y el marco del arco
	var f := xp - 0.04
	k.caja(Vector3(f, (y0 + arr + w * 0.5) * 0.5, zc), Vector3(0.06, arr + w * 0.5 - y0, 0.06), "liso", MADERA.darkened(0.45), 1.0)
	for yy: float in [y0 + 0.6, (y0 + arr) * 0.5 + 0.3, arr - 0.1]:
		k.caja(Vector3(f, yy, zc), Vector3(0.08, 0.12, w * 0.9), "liso", MADERA.darkened(0.3), 1.0)
	for lado: float in [-1.0, 1.0]:
		k.esfera(Vector3(f - 0.04, (y0 + arr) * 0.5, zc + 0.22 * lado), 0.07, 6, "bronce", Estatua.BRONCE_CLARO)
		k.caja(Vector3(f, (y0 + arr) * 0.5 + 0.3, zc + w * 0.25 * lado), Vector3(0.05, arr - y0 - 1.5, w * 0.36), "liso", MADERA.lightened(0.08), 1.0)
	var arco: Array = []
	var radios: Array = []
	for i in 13:
		var a := PI * i / 12.0
		arco.append(Vector3(xp - 1.85, arr + sin(a) * (w * 0.5 + 0.12), zc + cos(a) * (w * 0.5 + 0.12)))
		radios.append(0.12)
	k.tubo(arco, radios, 4, "liso", C.lightened(0.08), 1.0)


func _cupula(k: KitMonumento) -> void:
	var c := Vector3(16, 0, 0)
	k.con(Transform3D(Basis.IDENTITY, c), func() -> void:
		# tambor octagonal
		k.torno([Vector2(7.6, ALTO_NAVE + 2.0), Vector2(7.6, 26.0), Vector2(8.2, 26.2), Vector2(8.2, 27.0), Vector2(7.4, 27.2)],
			k.lados(8), "sillar", C, 3.0, 22.5, false)
		# cúpula de azulejo (gajos amarillos y azules)
		var perfil := []
		var n := 4 if k.lejos else 9
		for i in n + 1:
			var a := PI * 0.5 * i / n
			perfil.append(Vector2(7.4 * cos(a), 27.2 + 8.0 * sin(a)))
		perfil[n] = Vector2(1.7, 27.2 + 8.0 * sin(PI * 0.5 * (n - 0.35) / n))
		k.torno(perfil, k.lados(16), "cupula", Color.WHITE, 3.6, 0.0, true)
		# linternilla
		k.torno([Vector2(1.7, 34.9), Vector2(1.7, 38.0), Vector2(2.0, 38.2), Vector2(0.0, 40.2)], k.lados(8), "liso", C, 1.5, 22.5, false)
	)
	if k.lejos:
		return
	for i in 8:
		var a := TAU * i / 8.0
		var d := Vector3(cos(a), 0, sin(a))
		k.vano(c + d * 7.05 + Vector3(0, 23.0, 0), d, 2.2, 4.0, "ventana_arco", C)
	k.barra(c + Vector3(0, 40.0, 0), c + Vector3(0, 42.0, 0), 0.08, 4, "metal", Color(0.3, 0.3, 0.3))
