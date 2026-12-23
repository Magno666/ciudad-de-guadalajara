extends RefCounted
## Basílica de Nuestra Señora de Zapopan (1689–1730, barroco con portada
## plateresca de cantera). Huella OSM relation 11855622 (templo + convento
## franciscano, ~117 × 110 m) y su atrio (way 1342998561, place=square) al
## oriente, hacia la Plaza de las Américas.
## Lo que la hace reconocible (fotos públicas de Wikimedia Commons): fachada de
## cantera dorada entre DOS torres altas de tres cuerpos de campanas, cada una
## con su cupulín de piedra, linternilla y cruz; portada de dos cuerpos con
## columnas, nichos con santos y relieve central; remate mixtilíneo con RELOJ
## entre las torres; óculos en las bases de las torres; a los lados, las alas
## del convento de dos pisos, blancas con pilastras rojizas y perillones; y el
## gran atrio enlosado con barda baja, reja y pilares con macetones.
## Local: la fachada mira a +x (al oriente) en x = 35; el atrio va de x = 35 a
## 69 y de z = -51 a 46. rot = -10.3 en monumentos.json.
## Proporciones aproximadas: torres ~44 m a la cruz, fachada ~18 m a la cornisa,
## cúpula del crucero ~33 m.

const C := Color(0.86, 0.76, 0.6)
const C_CLARO := Color(0.9, 0.82, 0.68)
const C_OSC := Color(0.7, 0.6, 0.48)
const BLANCO_CONV := Color(0.96, 0.94, 0.88)
const ROJIZO := Color(0.66, 0.42, 0.32)
const CUPULA := Color(0.95, 0.92, 0.84)

const X_FACHADA := 35.0
const ALTO_FACHADA := 18.0
const Z_TORRE := 8.6
const LADO_TORRE := 7.2
## Atrio
const AX0 := 35.2
const AX1 := 69.0
const AZ0 := -51.0
const AZ1 := 45.5


func construir(k: KitMonumento) -> void:
	_templo(k)
	_convento(k)
	_fachada(k)
	for s: float in [-1.0, 1.0]:
		_torre(k, Vector3(X_FACHADA - LADO_TORRE * 0.5, 0, Z_TORRE * s))
	_atrio(k)


func _templo(k: KitMonumento) -> void:
	# nave
	k.caja(Vector3(-0.5, 7.0, 0), Vector3(63, 17, 18), "sillar", C, 3.0, false, "liso")
	k.col_caja(Vector3(-0.5, 8.0, 0), Vector3(63, 16, 18))
	# crucero
	k.caja(Vector3(-15.0, 7.0, 0), Vector3(14, 17, 32), "sillar", C, 3.0, false, "liso")
	k.col_caja(Vector3(-15.0, 8.0, 0), Vector3(14, 16, 32))
	# ábside
	k.caja(Vector3(-34.5, 6.0, 0), Vector3(6, 15, 14), "sillar", C, 3.0, false, "liso")
	# bóveda de la nave (cañón aplanado)
	var perfil := PackedVector2Array()
	var n := 3 if k.lejos else 6
	for i in n + 1:
		var a := PI * i / n
		perfil.append(Vector2(cos(a) * 8.0, sin(a) * 2.6))
	k.extruir(perfil, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-31.0, 15.5, 0)), 59.0, "liso", C.darkened(0.05), 3.0)
	# cúpula del crucero sobre tambor octagonal
	k.con(Transform3D(Basis.IDENTITY, Vector3(-15.0, 15.5, 0)), func() -> void:
		k.torno([Vector2(7.0, 0.0), Vector2(7.0, 4.2), Vector2(7.5, 4.5), Vector2(7.5, 4.9), Vector2(6.9, 5.0)],
			k.lados(8), "sillar", C, 2.0, 22.5, false)
		k.torno([Vector2(6.9, 5.0), Vector2(6.5, 7.6), Vector2(5.3, 9.9), Vector2(3.4, 11.4), Vector2(1.3, 12.1)],
			k.lados(16), "liso", CUPULA, 2.0)
		k.cilindro(Vector3(0, 12.0, 0), 1.3, 1.1, 0.0, 2.0, 8, "sillar", C_CLARO, 1.0)
		k.cupula(Vector3.ZERO, 1.25, 1.0, 14.0, 8, 3, "liso", CUPULA, 1.0)
		k.barra(Vector3(0, 15.0, 0), Vector3(0, 17.0, 0), 0.08, 4, "metal", Color(0.3, 0.3, 0.3))
		k.barra(Vector3(-0.5, 16.4, 0), Vector3(0.5, 16.4, 0), 0.07, 4, "metal", Color(0.3, 0.3, 0.3))
		if not k.lejos:
			for i in 8:
				var a := TAU * (i + 0.5) / 8.0 + PI / 8.0
				var d := Vector3(cos(a), 0, sin(a))
				k.vano(d * 6.5 + Vector3(0, 2.3, 0), d, 2.4, 3.0, "ventana_arco", C)
			# costillas de la cúpula
			for i in 8:
				var a := TAU * i / 8.0
				var d := Vector3(cos(a), 0, sin(a))
				var cam := []
				var rad := []
				for j in 6:
					var t := float(j) / 5.0
					var ang := t * PI * 0.5 * 0.92
					cam.append(d * (6.95 * cos(ang)) + Vector3(0, 5.0 + 7.1 * sin(ang), 0))
					rad.append(0.22)
				k.tubo(cam, rad, 4, "sillar", C_CLARO, 1.0)
	)
	if k.lejos:
		return
	for s: float in [-1.0, 1.0]:
		k.vano(Vector3(-15.0, 12.5, 16.05 * s), Vector3(0, 0, s), 3.0, 4.0, "roseton", C)


## Convento: alas de dos pisos alrededor de dos claustros (al norte y al sur
## del templo) y la crujía del frente, que da al atrio.
func _convento(k: KitMonumento) -> void:
	var alto := 11.5
	for s: float in [-1.0, 1.0]:
		var z_in := (Z_TORRE + LADO_TORRE * 0.5) * s
		var z_out := (46.0 if s > 0.0 else 51.5) * s
		var zz0 := minf(z_in, z_out)
		var zz1 := maxf(z_in, z_out)
		# crujía del frente (al atrio), de la torre a la esquina del atrio
		_crujia(k, Rect2(Vector2(27.0, zz0), Vector2(8.0, zz1 - zz0)), alto, true, s)
		# crujías del claustro
		var zi0 := minf(10.0 * s, z_out)
		var zi1 := maxf(10.0 * s, z_out)
		_crujia(k, Rect2(Vector2(-38.0, zi0), Vector2(8.0, zi1 - zi0)), alto, false, s)
		var z_ext := z_out - 8.0 * s
		_crujia(k, Rect2(Vector2(-30.0, minf(z_ext, z_out)), Vector2(57.0, 8.0)), alto, false, s)
		# crujía junto al templo (más baja: deja ver la nave)
		k.caja(Vector3(5.0, 3.5, 13.0 * s), Vector3(30.0, 9.0, 6.0), "liso", BLANCO_CONV, 3.0, false, "teja")
	# anexos al poniente (huella OSM)
	k.caja(Vector3(-66.0, 3.0, 16.0), Vector3(27.0, 8.0, 8.0), "liso", BLANCO_CONV, 3.0, false, "teja")
	k.caja(Vector3(-46.5, 3.0, 32.0), Vector3(14.0, 8.0, 40.0), "liso", BLANCO_CONV, 3.0, false, "teja")
	k.col_caja(Vector3(-66.0, 3.5, 16.0), Vector3(27.0, 7.0, 8.0))
	k.col_caja(Vector3(-46.5, 3.5, 32.0), Vector3(14.0, 7.0, 40.0))


## Una crujía (caja) de convento: blanca, con techo de teja; la del frente lleva
## zócalo, pilastras rojizas, ventanas, cornisa y perillones.
func _crujia(k: KitMonumento, r: Rect2, alto: float, frente: bool, s: float) -> void:
	var c := Vector3(r.position.x + r.size.x * 0.5, 0, r.position.y + r.size.y * 0.5)
	var t := Vector3(r.size.x, 0, r.size.y)
	k.caja(c + Vector3(0, (alto - 3.0) * 0.5, 0), t + Vector3(0, alto + 3.0, 0), "liso", BLANCO_CONV, 3.0, false, "teja")
	k.col_caja(c + Vector3(0, alto * 0.5, 0), t + Vector3(0, alto, 0))
	if not frente:
		return
	var x := r.position.x + r.size.x
	k.caja(Vector3(x - 0.1, alto + 0.25, c.z), Vector3(0.6, 0.5, r.size.y), "liso", C_OSC, 1.0)
	k.caja(Vector3(x + 0.05, 0.4, c.z), Vector3(0.3, 2.0, r.size.y), "sillar", C_OSC, 1.0)
	if k.lejos:
		return
	var z0 := r.position.y
	var z1 := r.position.y + r.size.y
	var paso := 4.6
	var cuantos := int(floor((z1 - z0) / paso))
	for i in cuantos + 1:
		var z := z0 + 0.6 + i * (z1 - z0 - 1.2) / cuantos
		k.caja(Vector3(x + 0.12, alto * 0.5, z), Vector3(0.35, alto, 0.7), "liso", ROJIZO, 1.0)
		k.cilindro(Vector3(x - 0.1, alto + 0.5, z), 0.28, 0.1, 0.0, 0.9, 6, "liso", ROJIZO, 1.0)
		k.esfera(Vector3(x - 0.1, alto + 1.55, z), 0.22, 6, "liso", ROJIZO)
	k.fila_vanos(Vector3(x, 0, z0), Vector3(x, 0, z1), 2.6, Vector3.RIGHT, paso, 1.6, 2.6, "ventana_arco", ROJIZO)
	k.fila_vanos(Vector3(x, 0, z0), Vector3(x, 0, z1), 8.0, Vector3.RIGHT, paso, 1.5, 2.4, "ventana_arco", ROJIZO)
	# portal de arcos del convento junto a la torre
	var zp := (Z_TORRE + LADO_TORRE * 0.5 + 6.0) * s
	k.vano(Vector3(x + 0.03, 2.4, zp), Vector3.RIGHT, 7.0, 4.6, "arcada", C)


func _fachada(k: KitMonumento) -> void:
	var z_in := Z_TORRE - LADO_TORRE * 0.5
	# muro de la portada entre las torres
	k.caja(Vector3(X_FACHADA - 1.2, ALTO_FACHADA * 0.5 - 1.0, 0), Vector3(2.4, ALTO_FACHADA + 2.0, z_in * 2.0), "sillar", C, 2.0)
	k.col_caja(Vector3(X_FACHADA - 1.2, ALTO_FACHADA * 0.5, 0), Vector3(2.4, ALTO_FACHADA, z_in * 2.0))
	# cornisas que corren de torre a torre
	for y: float in [8.8, ALTO_FACHADA]:
		k.caja(Vector3(X_FACHADA - 0.6, y, 0), Vector3(1.6, 0.55, Z_TORRE * 2.0 + LADO_TORRE + 0.6), "liso", C_CLARO, 1.0)
	# remate mixtilíneo con el reloj
	var w := 8.4
	var perfil := PackedVector2Array([Vector2(-w * 0.5, 0), Vector2(w * 0.5, 0), Vector2(w * 0.5, 1.4),
		Vector2(w * 0.36, 2.2), Vector2(w * 0.3, 4.2), Vector2(w * 0.36, 4.8), Vector2(w * 0.3, 5.8),
		Vector2(w * 0.17, 7.6), Vector2(w * 0.06, 9.0), Vector2(-w * 0.06, 9.0), Vector2(-w * 0.17, 7.6),
		Vector2(-w * 0.3, 5.8), Vector2(-w * 0.36, 4.8), Vector2(-w * 0.3, 4.2), Vector2(-w * 0.36, 2.2), Vector2(-w * 0.5, 1.4)])
	k.extruir(perfil, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(X_FACHADA - 1.6, ALTO_FACHADA + 0.25, 0)), 1.6, "sillar", C, 2.0)
	k.vano(Vector3(X_FACHADA + 0.02, ALTO_FACHADA + 6.4, 0), Vector3.RIGHT, 1.7, 1.7, "reloj", C)
	k.esfera(Vector3(X_FACHADA - 0.8, ALTO_FACHADA + 9.6, 0), 0.5, 8, "bronce", Color(0.75, 0.62, 0.3))
	TemploColonial.cruz(k, Vector3(X_FACHADA - 0.8, ALTO_FACHADA + 10.0, 0), 1.4)
	if k.lejos:
		k.vano(Vector3(X_FACHADA + 0.02, 3.6, 0), Vector3.RIGHT, 3.0, 6.0, "puerta", C)
		return
	var xf := X_FACHADA + 0.02
	var n := Vector3.RIGHT
	# primer cuerpo: puerta de arco entre pares de columnas con nichos
	k.vano(Vector3(xf, 3.4, 0), n, 3.0, 6.4, "puerta", C)
	# segundo cuerpo: relieve central (la imagen de la Virgen) y nichos
	k.caja(Vector3(X_FACHADA + 0.15, 12.9, 0), Vector3(0.3, 6.2, 3.4), "liso", C_CLARO, 1.0)
	k.vano(Vector3(xf + 0.3, 12.9, 0), n, 2.4, 4.4, "vidrio", Color(0.55, 0.7, 1.0))
	# nicho y santo en el remate
	k.vano(Vector3(xf + 0.02, ALTO_FACHADA + 2.7, 0), n, 1.2, 2.4, "liso", C_OSC.darkened(0.3))
	k.figura(Vector3(xf + 0.2, ALTO_FACHADA + 1.5, 0), 1.9, 90.0, "liso", C_CLARO)
	for s: float in [-1.0, 1.0]:
		for piso in 2:
			var y0 := 0.4 if piso == 0 else 9.1
			var h := 8.1 if piso == 0 else 8.4
			for zc: float in [2.0, 4.0]:
				k.columna(Vector3(X_FACHADA + 0.4, y0, zc * s), h, 0.26, "liso", C_CLARO)
			# nicho con santo entre las columnas
			k.vano(Vector3(xf, y0 + h * 0.5, 3.0 * s), n, 0.9, 2.4, "liso", C_OSC.darkened(0.25))
			k.figura(Vector3(X_FACHADA + 0.3, y0 + h * 0.5 - 1.1, 3.0 * s), 1.8, 90.0, "liso", C_CLARO)
		# perillones sobre la cornisa
		k.cilindro(Vector3(X_FACHADA - 0.2, ALTO_FACHADA + 0.25, 4.4 * s), 0.35, 0.15, 0.0, 1.0, 6, "liso", C_CLARO, 1.0)
		k.esfera(Vector3(X_FACHADA - 0.2, ALTO_FACHADA + 1.5, 4.4 * s), 0.3, 6, "liso", C_CLARO)


## Torre: base cuadrada (parte de la fachada), tres cuerpos de campanas
## ochavados que se van angostando, cupulín de piedra, linternilla y cruz.
func _torre(k: KitMonumento, c: Vector3) -> void:
	var l := LADO_TORRE
	var s := signf(c.z)
	k.caja(c + Vector3(0, ALTO_FACHADA * 0.5 - 1.5, 0), Vector3(l, ALTO_FACHADA + 3.0, l), "sillar", C, 2.5)
	k.col_caja(c + Vector3(0, ALTO_FACHADA * 0.5, 0), Vector3(l, ALTO_FACHADA, l))
	var cuerpos := [[ALTO_FACHADA + 0.5, 7.0, l * 0.92], [ALTO_FACHADA + 8.1, 5.8, l * 0.8], [ALTO_FACHADA + 14.5, 4.8, l * 0.68]]
	k.con(Transform3D(Basis.IDENTITY, c), func() -> void:
		for cu: Array in cuerpos:
			var y: float = cu[0]
			var h: float = cu[1]
			var a: float = cu[2]
			k.caja(Vector3(0, y - 0.25, 0), Vector3(a + 0.5, 0.45, a + 0.5), "liso", C_CLARO, 1.0)
			# octágono con caras planas hacia los cuatro lados (apotema a/2)
			k.torno([Vector2(a * 0.541, y), Vector2(a * 0.541, y + h), Vector2(0.0, y + h)], k.lados(8), "sillar", C, 2.0, 22.5, false)
			if k.lejos:
				continue
			for d: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
				k.vano(d * a * 0.5 + Vector3(0, y + h * 0.5, 0), d, a * 0.45, h * 0.72, "arcada", C)
			for j in 4:
				var ang := TAU * j / 4.0 + PI * 0.25
				var dd := Vector3(cos(ang), 0, sin(ang))
				k.cilindro(dd * a * 0.5 + Vector3(0, y, 0), 0.22, 0.2, 0.0, h - 0.3, 5, "liso", C_CLARO, 1.0, false)
	)
	# cupulín de piedra, linternilla y cruz
	var yt := ALTO_FACHADA + 19.5
	k.caja(c + Vector3(0, yt - 0.2, 0), Vector3(l * 0.74, 0.4, l * 0.74), "liso", C_CLARO, 1.0)
	k.cupula(c, l * 0.36, 2.8, yt, 8, 4, "sillar", C_CLARO, 1.5)
	k.cilindro(c + Vector3(0, yt + 2.7, 0), 0.5, 0.45, 0.0, 1.3, 6, "sillar", C, 1.0)
	k.cupula(c, 0.5, 0.4, yt + 4.0, 6, 2, "sillar", C_CLARO, 1.0)
	TemploColonial.cruz(k, c + Vector3(0, yt + 4.4, 0), 2.0)
	if k.lejos:
		return
	# balcón de hierro del primer cuerpo y óculo en la base, al frente
	k.caja(c + Vector3(l * 0.5 + 0.35, ALTO_FACHADA + 0.4, 0), Vector3(0.8, 0.25, l * 0.8), "liso", C_CLARO, 1.0)
	TemploColonial.reja(k, c + Vector3(l * 0.5 + 0.7, 0, -l * 0.38), c + Vector3(l * 0.5 + 0.7, 0, l * 0.38), ALTO_FACHADA + 0.5, 0.9, 0.4)
	k.vano(c + Vector3(l * 0.5 + 0.02, 6.4, -0.3 * s), Vector3.RIGHT, 1.6, 1.6, "roseton", C)
	k.vano(c + Vector3(l * 0.5 + 0.02, 13.4, -0.3 * s), Vector3.RIGHT, 1.4, 2.4, "ventana_arco", C)
	for zz: float in [-l * 0.5, l * 0.5]:
		k.caja(c + Vector3(l * 0.5 + 0.1, ALTO_FACHADA * 0.5, zz), Vector3(0.4, ALTO_FACHADA, 0.6), "liso", C_CLARO, 1.0)
	# perillones en las esquinas del primer cuerpo
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			k.esfera(c + Vector3(l * 0.47 * sx, ALTO_FACHADA + 0.6, l * 0.47 * sz), 0.32, 6, "liso", C_CLARO)


## Atrio enlosado con barda baja, reja, pilares con macetones, entradas al
## frente y a los lados, y las dos estatuas de bronce.
func _atrio(k: KitMonumento) -> void:
	var cx := (AX0 + AX1) * 0.5
	var cz := (AZ0 + AZ1) * 0.5
	k.caja(Vector3(cx, -0.45, cz), Vector3(AX1 - AX0, 1.0, AZ1 - AZ0), "piso", Color(0.74, 0.69, 0.6), 4.0)
	# tramos de barda: [a, b] en (x, z); entradas al centro del frente y en los costados
	var tramos := [
		[Vector2(AX1, AZ0), Vector2(AX1, -5.0)], [Vector2(AX1, 5.0), Vector2(AX1, AZ1)],
		[Vector2(AX0, AZ0), Vector2(48.5, AZ0)], [Vector2(55.5, AZ0), Vector2(AX1, AZ0)],
		[Vector2(AX0, AZ1), Vector2(48.5, AZ1)], [Vector2(55.5, AZ1), Vector2(AX1, AZ1)],
	]
	for t: Array in tramos:
		var a: Vector2 = t[0]
		var b: Vector2 = t[1]
		var m := (a + b) * 0.5
		var d := b - a
		var tam := Vector3(maxf(absf(d.x), 0.6), 1.3, maxf(absf(d.y), 0.6))
		k.caja(Vector3(m.x, 0.25, m.y), tam, "sillar", C, 2.0)
		k.col_caja(Vector3(m.x, 1.0, m.y), Vector3(tam.x, 2.0, tam.z))
		var pilares := maxi(1, int(d.length() / 6.0))
		for i in (0 if k.lejos else pilares + 1):
			var p := a.lerp(b, float(i) / pilares)
			k.caja(Vector3(p.x, 1.2, p.y), Vector3(0.9, 2.4, 0.9), "sillar", C_CLARO, 1.0)
			k.cilindro(Vector3(p.x, 2.4, p.y), 0.35, 0.18, 0.0, 0.5, 6, "liso", C_CLARO, 1.0)
			k.esfera(Vector3(p.x, 3.05, p.y), 0.33, 6, "liso", C_CLARO)
		if not k.lejos:
			TemploColonial.reja(k, Vector3(a.x, 0, a.y), Vector3(b.x, 0, b.y), 0.9, 1.3, 0.55)
	if k.lejos:
		return
	# pilares de las entradas (más altos, con macetón)
	for p: Vector2 in [Vector2(AX1, -5.0), Vector2(AX1, 5.0), Vector2(48.5, AZ0), Vector2(55.5, AZ0), Vector2(48.5, AZ1), Vector2(55.5, AZ1)]:
		k.caja(Vector3(p.x, 1.8, p.y), Vector3(1.3, 3.6, 1.3), "sillar", C_CLARO, 1.0)
		k.cilindro(Vector3(p.x, 3.6, p.y), 0.5, 0.25, 0.0, 0.8, 6, "liso", C_CLARO, 1.0)
		k.esfera(Vector3(p.x, 4.6, p.y), 0.45, 6, "liso", C_CLARO)
		k.col_caja(Vector3(p.x, 1.8, p.y), Vector3(1.3, 3.6, 1.3))
	# Fray Antonio de Segovia y Juan Pablo II (bronce, sobre pedestal)
	for s: float in [-1.0, 1.0]:
		var p := Vector3(56.0, 0, 18.0 * s)
		k.caja(p + Vector3(0, 0.9, 0), Vector3(1.6, 1.8, 1.6), "sillar", C_OSC, 1.0)
		k.col_caja(p + Vector3(0, 0.9, 0), Vector3(1.6, 1.8, 1.6))
		k.figura(p + Vector3(0, 1.8, 0), 2.4, 90.0, "bronce", KitMonumento.BRONCE_OSCURO)
	# estrella clara en el enlosado
	for i in 4:
		var a := PI * 0.25 * i
		k.con(Transform3D(Basis(Vector3.UP, a), Vector3(54.0, 0.06, -2.5)), func() -> void:
			k.quad(Vector3(-12, 0, 0), Vector3(0, 0, -0.9), Vector3(12, 0, 0), Vector3(0, 0, 0.9), Vector3.UP,
				Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), k.casilla("liso"), Color(0.98, 0.97, 0.94))
		)
