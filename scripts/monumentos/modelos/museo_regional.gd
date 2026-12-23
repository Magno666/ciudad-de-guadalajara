extends RefCounted
## Museo Regional de Guadalajara (antiguo Seminario Conciliar de San José,
## 1742–1758, barroco novohispano). Ocupa la manzana completa al noreste de la
## Catedral (Hidalgo, Pino Suárez, Liceo e Independencia). Huella OSM relation
## 2607681 (~70 × 71 m, rot = 1.7). Dos pisos de cantera alrededor de varios
## patios (cinco en el real); el principal con claustro de columnas toscanas en
## dos niveles (jardín OSM en x -23..-1, z 1..23 local). Portada barroca sobre
## la calle Liceo (poniente, -x local): pilastras salomónicas (fustes con
## guías de vid), nicho con San José y el Niño, y el águila nacional en el remate.
## En el segundo patio, la capilla de una nave con cúpula y linternilla.
## El zaguán de la portada se camina hasta el patio principal.
## Medidas, número de patios y posición de la capilla: aproximadas.

const C := Color(0.8, 0.74, 0.64)
const C_PORTADA := Color(0.76, 0.68, 0.58)
const ALTO := 13.0
const X0 := -35.0
const X1 := 35.0
const Z0 := -35.5
const Z1 := 35.5
## Patio principal y zaguán
const P1 := [-25.0, 1.0, -1.0, 25.5]
const ZP := 13.0          # eje de la portada / zaguán
const ZAGUAN := 4.0       # ancho
const ALTO_ZAGUAN := 5.6


func construir(k: KitMonumento) -> void:
	# crujías exteriores (la poniente partida por el zaguán)
	_ala(k, Vector2(X0, Z0), Vector2(X1, Z0 + 10.0))
	_ala(k, Vector2(X0, Z1 - 10.0), Vector2(X1, Z1))
	_ala(k, Vector2(X0, Z0 + 10.0), Vector2(X0 + 10.0, ZP - ZAGUAN * 0.5))
	_ala(k, Vector2(X0, ZP + ZAGUAN * 0.5), Vector2(X0 + 10.0, Z1 - 10.0))
	_ala(k, Vector2(X1 - 10.0, Z0 + 10.0), Vector2(X1, Z1 - 10.0))
	# techo del zaguán (pasa abajo)
	var zc := Vector3(X0 + 5.0, 0, ZP)
	k.caja(zc + Vector3(0, (ALTO_ZAGUAN + ALTO) * 0.5, 0), Vector3(10.0, ALTO - ALTO_ZAGUAN, ZAGUAN), "sillar", C, 3.0, false, "liso")
	k.col_caja(zc + Vector3(0, (ALTO_ZAGUAN + ALTO) * 0.5, 0), Vector3(10.0, ALTO - ALTO_ZAGUAN, ZAGUAN))
	if not k.lejos:
		k.caja(zc + Vector3(0, ALTO_ZAGUAN - 0.1, 0), Vector3(10.0, 0.2, ZAGUAN), "liso", C.darkened(0.25), 2.0, true)
		k.tapa_plana(KitMonumento.rect(X0, ZP - ZAGUAN * 0.5, X0 + 10.0, ZP + ZAGUAN * 0.5), 0.1, "piso", KitMonumento.CANTERA_GRIS, 2.0)
	# crujías interiores entre patios
	_ala(k, Vector2(-25.0, -9.0), Vector2(-1.0, 1.0))      # entre patio principal y patio norte
	_ala(k, Vector2(-1.0, Z0 + 10.0), Vector2(9.0, Z1 - 10.0))  # crujía central norte-sur
	_ala(k, Vector2(9.0, 5.0), Vector2(25.0, 9.0))         # entre capilla y patio sureste
	_ala(k, Vector2(9.0, -13.0), Vector2(25.0, -9.0))      # entre capilla y patio noreste
	_capilla(k)
	_claustro(k)
	_portada(k)
	if not k.lejos:
		# pisos de los patios
		for r in [P1, [-25.0, -25.5, -1.0, -9.0], [9.0, 9.0, 25.0, 25.5], [9.0, -25.5, 25.0, -13.0]]:
			k.tapa_plana(KitMonumento.rect(r[0], r[1], r[2], r[3]), 0.1, "piso", KitMonumento.CANTERA_GRIS, 3.0)
		# fuente del patio principal
		var f := Vector3((P1[0] + P1[2]) * 0.5, 0.1, (P1[1] + P1[3]) * 0.5)
		k.con(Transform3D(Basis.IDENTITY, f), func() -> void:
			k.torno([Vector2(2.2, 0.0), Vector2(2.2, 0.55), Vector2(1.9, 0.55), Vector2(1.9, 0.4)], 12, "sillar", C, 1.5)
			k.torno([Vector2(1.9, 0.4), Vector2(0.0, 0.4)], 12, "agua", Color(0.55, 0.75, 0.85), 2.0)
			k.torno([Vector2(0.3, 0.4), Vector2(0.22, 1.3), Vector2(0.7, 1.5), Vector2(0.0, 1.6)], 8, "sillar", C, 1.0)
		)
		k.col_cilindro(f, 2.2, 0.6)
		_ventanas(k)


## Crujía de dos pisos: caja de cantera con cornisa.
func _ala(k: KitMonumento, a: Vector2, b: Vector2) -> void:
	var c := (a + b) * 0.5
	var t := b - a
	k.caja(Vector3(c.x, (ALTO - 3.0) * 0.5, c.y), Vector3(t.x, ALTO + 3.0, t.y), "sillar", C, 3.0, false, "liso")
	k.col_caja(Vector3(c.x, ALTO * 0.5, c.y), Vector3(t.x, ALTO, t.y))
	if k.lejos:
		return
	k.caja(Vector3(c.x, ALTO + 0.2, c.y), Vector3(t.x + 0.5, 0.4, t.y + 0.5), "liso", C.lightened(0.06), 2.0)
	k.caja(Vector3(c.x, 6.6, c.y), Vector3(t.x + 0.3, 0.3, t.y + 0.3), "liso", C.lightened(0.04), 2.0)


## Capilla del segundo patio: nave oriente–poniente, cúpula con tambor y linternilla.
func _capilla(k: KitMonumento) -> void:
	var tono := C.lightened(0.03)
	k.caja(Vector3(17.0, 6.5, -2.0), Vector3(16.0, 19.0, 14.0), "sillar", tono, 3.0, false, "liso")
	k.col_caja(Vector3(17.0, 8.0, -2.0), Vector3(16.0, 16.0, 14.0))
	var cc := Vector3(19.0, 16.0, -2.0)
	k.con(Transform3D(Basis.IDENTITY, cc), func() -> void:
		k.torno([Vector2(4.6, 0.0), Vector2(4.6, 3.0), Vector2(5.0, 3.2), Vector2(5.0, 3.6), Vector2(4.5, 3.7)], k.lados(16), "sillar", tono, 2.0)
		var perfil := []
		var n := 3 if k.lejos else 7
		for i in n + 1:
			var a := PI * 0.5 * i / n
			perfil.append(Vector2(4.5 * cos(a) if i < n else 0.9, 3.7 + 4.6 * sin(a)))
		k.torno(perfil, k.lados(16), "azulejo_amarillo", Color(1, 1, 1), 1.5)
		k.torno([Vector2(0.9, 8.3), Vector2(0.9, 10.2), Vector2(1.1, 10.3), Vector2(0.0, 11.4)], k.lados(8), "sillar", tono, 1.0)
	)
	if k.lejos:
		return
	k.barra(cc + Vector3(0, 11.3, 0), cc + Vector3(0, 12.6, 0), 0.06, 4, "metal", Color(0.3, 0.3, 0.3))
	k.barra(cc + Vector3(-0.4, 12.2, 0), cc + Vector3(0.4, 12.2, 0), 0.05, 4, "metal", Color(0.3, 0.3, 0.3))
	for i in 8:
		var a := TAU * i / 8.0
		var d := Vector3(cos(a), 0, sin(a))
		k.vano(cc + d * 4.62 + Vector3(0, 1.6, 0), d, 1.2, 2.2, "ventana_arco", tono)


## Claustro del patio principal: arcadas de dos niveles sobre columnas toscanas.
func _claustro(k: KitMonumento) -> void:
	if k.lejos:
		return
	var g := 3.6   # ancho de la galería
	var x0: float = P1[0] + g
	var x1: float = P1[2] - g
	var z0: float = P1[1] + g
	var z1: float = P1[3] - g
	var lados := [[Vector3((x0 + x1) * 0.5, 0, z0), 0.0, x1 - x0], [Vector3((x0 + x1) * 0.5, 0, z1), 180.0, x1 - x0],
		[Vector3(x0, 0, (z0 + z1) * 0.5), -90.0, z1 - z0], [Vector3(x1, 0, (z0 + z1) * 0.5), 90.0, z1 - z0]]
	for l in lados:
		var c: Vector3 = l[0]
		var giro: float = l[1]
		var ancho: float = l[2] + 0.8
		var n := 5
		var paso := ancho / n
		var huecos_b := []
		var huecos_a := []
		for i in n:
			var u := -ancho * 0.5 + paso * (i + 0.5)
			huecos_b.append([u, paso - 0.8, 3.6])
			huecos_a.append([u, paso - 1.0, 3.0])
		k.muro_arcos(c, giro, ancho, 6.6, 0.7, huecos_b, "sillar", C.lightened(0.05), 2.0)
		k.muro_arcos(c + Vector3(0, 6.6, 0), giro, ancho, 6.4, 0.6, huecos_a, "sillar", C.lightened(0.05), 2.0)
		# columnas toscanas adosadas y su colisión
		for i in n + 1:
			var u := -ancho * 0.5 + paso * i
			var p := c + KitMonumento.giro_y(giro).basis * Vector3(u, 0, 0.45)
			if not k.lejos and i > 0 and i < n:
				k.columna(p, 3.6, 0.32, "liso", C.lightened(0.08))
			k.col_caja(c + KitMonumento.giro_y(giro).basis * Vector3(u, 3.3, 0), Vector3(0.8, 6.6, 0.8), giro)
	# techos de las galerías (entre arcada y crujías)
	if not k.lejos:
		for y: float in [6.5, 12.9]:
			k.caja(Vector3((P1[0] + P1[2]) * 0.5, y, P1[1] + g * 0.5), Vector3(P1[2] - P1[0], 0.3, g), "liso", C, 2.0, true)
			k.caja(Vector3((P1[0] + P1[2]) * 0.5, y, P1[3] - g * 0.5), Vector3(P1[2] - P1[0], 0.3, g), "liso", C, 2.0, true)
			k.caja(Vector3(P1[0] + g * 0.5, y, (P1[1] + P1[3]) * 0.5), Vector3(g, 0.3, P1[3] - P1[1] - 2.0 * g), "liso", C, 2.0, true)
			k.caja(Vector3(P1[2] - g * 0.5, y, (P1[1] + P1[3]) * 0.5), Vector3(g, 0.3, P1[3] - P1[1] - 2.0 * g), "liso", C, 2.0, true)


## Portada barroca sobre la calle Liceo (-x local).
func _portada(k: KitMonumento) -> void:
	var tono := C_PORTADA
	var x := X0 - 0.6
	# cuerpo bajo con el arco del zaguán
	k.muro_arcos(Vector3(x, 0, ZP), -90.0, 11.0, 7.2, 1.2, [[0.0, ZAGUAN - 0.4, ALTO_ZAGUAN - (ZAGUAN - 0.4) * 0.5]], "sillar", tono, 2.0)
	for s: float in [-1.0, 1.0]:
		k.col_caja(Vector3(x, 3.6, ZP + s * 3.7), Vector3(1.2, 7.2, 3.6))
	# cuerpo alto con nicho, y remate mixtilíneo que sobresale del pretil
	k.caja(Vector3(x, (7.2 + ALTO) * 0.5, ZP), Vector3(1.2, ALTO - 7.2, 9.0), "sillar", tono, 2.0)
	var remate := PackedVector2Array([Vector2(-4.5, 0), Vector2(4.5, 0), Vector2(4.5, 0.8), Vector2(3.2, 1.2), Vector2(2.6, 2.4),
		Vector2(1.4, 3.0), Vector2(1.0, 4.2), Vector2(0.0, 4.8), Vector2(-1.0, 4.2), Vector2(-1.4, 3.0), Vector2(-2.6, 2.4),
		Vector2(-3.2, 1.2), Vector2(-4.5, 0.8)])
	k.extruir(remate, Transform3D(Basis(Vector3.UP, deg_to_rad(-90.0)), Vector3(x + 0.6, ALTO, ZP)), 1.0, "sillar", tono, 2.0)
	if k.lejos:
		return
	# cornisas que dividen los cuerpos
	k.caja(Vector3(x - 0.15, 7.3, ZP), Vector3(1.6, 0.4, 11.6), "liso", tono.lightened(0.06), 1.5)
	k.caja(Vector3(x - 0.15, ALTO + 0.1, ZP), Vector3(1.6, 0.4, 10.0), "liso", tono.lightened(0.06), 1.5)
	# pilastras salomónicas: dos pares abajo, un par arriba
	for s: float in [-1.0, 1.0]:
		for dz: float in [3.0, 4.6]:
			_salomonica(k, Vector3(x - 0.8, 0.0, ZP + s * dz), 7.0, 0.32, tono)
		_salomonica(k, Vector3(x - 0.8, 7.5, ZP + s * 2.4), 5.2, 0.26, tono)
	# nicho con San José y el Niño
	k.vano(Vector3(x - 0.62, 10.2, ZP), Vector3.LEFT, 2.0, 3.6, "ventana_arco", tono.darkened(0.4))
	k.figura(Vector3(x - 0.9, 8.6, ZP), 2.3, -90.0, "sillar", tono.lightened(0.05), "aureola")
	k.esfera(Vector3(x - 1.3, 10.0, ZP + 0.25), 0.22, 6, "sillar", tono.lightened(0.05))
	# águila nacional en el remate
	var ag := Vector3(x - 0.2, ALTO + 2.9, ZP)
	k.esfera(ag, 0.55, 6, "sillar", tono.lightened(0.04))
	for s: float in [-1.0, 1.0]:
		k.con(Transform3D(Basis.IDENTITY, ag), func() -> void:
			var ala := PackedVector2Array([Vector2(0, -0.2), Vector2(1.7 * s, 0.6), Vector2(1.5 * s, 1.0), Vector2(0, 0.4)])
			k.extruir(ala, Transform3D(Basis(Vector3.UP, deg_to_rad(-90.0)), Vector3(0.1, 0, 0)), 0.2, "sillar", tono.lightened(0.04), 1.0)
		)
	k.esfera(ag + Vector3(-0.3, 0.7, 0), 0.25, 6, "sillar", tono.lightened(0.04))


## Fuste salomónico: núcleo y espiral (guía de vid) en 3 vueltas, con basa y capitel.
func _salomonica(k: KitMonumento, b: Vector3, alto: float, r: float, tono: Color) -> void:
	k.cilindro(b, r * 1.5, r * 1.5, 0.0, alto * 0.08, 6, "liso", tono, 1.0)
	k.cilindro(b, r * 0.8, r * 0.8, alto * 0.08, alto * 0.9, 6, "sillar", tono, 1.0, false)
	var camino := []
	var radios := []
	var pasos := 24
	for i in pasos + 1:
		var t := float(i) / pasos
		var a := TAU * 3.0 * t
		camino.append(b + Vector3(cos(a) * r * 0.55, lerpf(alto * 0.08, alto * 0.9, t), sin(a) * r * 0.55))
		radios.append(r * 0.45)
	k.tubo(camino, radios, 5, "sillar", tono, 1.0)
	k.cilindro(b, r * 1.1, r * 1.6, alto * 0.9, alto, 6, "liso", tono, 1.0)


## Ventanas de las fachadas exteriores: rejas abajo, balcones arriba.
func _ventanas(k: KitMonumento) -> void:
	var caras := [[Vector3(X0, 0, Z0), Vector3(X1, 0, Z0), Vector3.FORWARD], [Vector3(X0, 0, Z1), Vector3(X1, 0, Z1), Vector3.BACK],
		[Vector3(X1, 0, Z0), Vector3(X1, 0, Z1), Vector3.RIGHT],
		[Vector3(X0, 0, Z0), Vector3(X0, 0, ZP - 6.0), Vector3.LEFT], [Vector3(X0, 0, ZP + 6.0), Vector3(X0, 0, Z1), Vector3.LEFT]]
	for c in caras:
		k.fila_vanos(c[0], c[1], 3.2, c[2], 5.5, 1.6, 2.8, "ventana_arco", C)
		k.fila_vanos(c[0], c[1], 9.6, c[2], 5.5, 1.6, 3.2, "ventana_arco", C)
	# arcos ciegos hacia los otros patios
	var pat := [[Vector3(-25, 0, -9), Vector3(-1, 0, -9), Vector3.FORWARD], [Vector3(9, 0, 9), Vector3(25, 0, 9), Vector3.BACK],
		[Vector3(9, 0, -13), Vector3(25, 0, -13), Vector3.FORWARD]]
	for c in pat:
		k.fila_vanos(c[0], c[1], 3.0, c[2], 4.0, 3.0, 5.0, "arcada", C)
		k.fila_vanos(c[0], c[1], 9.4, c[2], 4.0, 1.4, 2.6, "ventana_arco", C)
