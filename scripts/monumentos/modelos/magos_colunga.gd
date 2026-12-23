extends RefCounted
## «La Sala de los Magos» (Alejandro Colunga, 1993; en.wikipedia, El Informador
## 2018) y «Los Magos Universales» (Colunga, 1999–2000), bronces frente al
## Hospicio Cabañas: magos convertidos en sillas y bancas para sentarse.
## OSM: Sala node 6424409666 (sur), Magos Universales node 11627219282 (norte).
## Siete piezas en la Sala (NTR). Formas tomadas de fotos de Commons (no hay
## ficha por pieza): silla-trono cuyo respaldo es el cuerpo del mago con
## túnica y cuello remachado, cabeza calva con goggles redondos, nariz larga y
## cuernitos, un brazo que cruza el respaldo con la mano abierta, el asiento como
## tela que cae, dos piernas humanas con zapatos al frente y tubos en el piso que
## acaban en campana de trompeta; cabeza con cuatro orejas en fila; cabeza con
## ojos de bola, nariz redonda y orejas grandes; cabeza erizada de tubos; piezas
## tipo columna con hileras de esferas. Bronce dorado pulido donde la gente
## toca (asiento, narices, orejas) y pátina café verdosa con zonas turquesa.
## La disposición exacta no está documentada: aquí, semicírculo abierto en cada
## conjunto. Los Magos Universales: número y forma de piezas no documentados;
## van tres piezas en el mismo lenguaje (aproximado).
## Local: ancla entre los dos conjuntos; +x = oriente (la fachada del Cabañas).

const PATINA := Color(0.33, 0.32, 0.22)
const TURQUESA := Color(0.27, 0.46, 0.4)
const DORADO := Color(0.78, 0.62, 0.3)
const PIEDRA := KitMonumento.CANTERA_GRIS
const SALA := Vector3(0, 0, 31.0)
const UNIVERSALES := Vector3(0, 0, -31.0)
## Sala: [tipo, ángulo en el semicírculo (grados, 0 = al poniente)]
const PIEZAS_SALA := ["trono", "cuatro_orejas", "ojos_bola", "erizado", "columna", "banca", "trompetas"]
const PIEZAS_UNIV := ["columna_alta", "orejas_banca", "trono_erizado"]


func construir(k: KitMonumento) -> void:
	_conjunto(k, SALA, PIEZAS_SALA, 8.5)
	_conjunto(k, UNIVERSALES, PIEZAS_UNIV, 6.0)


## Piezas en semicírculo abierto al poniente (hacia la plaza), cada una mirando
## al centro del semicírculo.
func _conjunto(k: KitMonumento, c: Vector3, piezas: Array, r: float) -> void:
	var n := piezas.size()
	for i in n:
		var a := deg_to_rad(-80.0 + 160.0 * i / max(n - 1, 1))
		var p := c + Vector3(cos(a) * r, 0, sin(a) * r)
		var giro := rad_to_deg(atan2(c.x - p.x, c.z - p.z))
		# base circular de piedra
		k.cilindro(p, 1.35, 1.35, 0.0, 0.14, 12, "liso", PIEDRA, 1.0)
		k.col_cilindro(p, 1.1, 1.4)
		if k.lejos:
			k.caja(p + Vector3(0, 1.0, 0), Vector3(0.8, 2.0, 0.8), "bronce", PATINA, 1.0)
			continue
		# a escala ~1.45: las piezas reales rebasan la estatura de una persona
		k.con(Transform3D(Basis(Vector3.UP, deg_to_rad(giro)).scaled(Vector3.ONE * 1.45), p + Vector3(0, 0.14, 0)), func() -> void: _mago(k, piezas[i]))


## Un mago-silla, mirando a +z (el que se sienta queda mirando a +z).
func _mago(k: KitMonumento, tipo: String) -> void:
	var cuerpo_alto := 1.45 if tipo != "columna_alta" else 2.1
	if tipo.begins_with("columna"):
		# columna con hileras de esferas y cabecita arriba; asiento al frente
		k.cilindro(Vector3(0, 0, -0.1), 0.3, 0.26, 0.0, cuerpo_alto, 10, "bronce", PATINA, 1.0)
		var filas := 5 if tipo == "columna" else 7
		for f in filas:
			for j in 8:
				var a := TAU * (j + 0.5 * (f % 2)) / 8.0
				k.esfera(Vector3(cos(a) * 0.3, 0.25 + f * cuerpo_alto / filas, -0.1 + sin(a) * 0.3), 0.07, 4, "bronce",
					DORADO if f % 2 == 0 else TURQUESA)
		_cabeza(k, Vector3(0, cuerpo_alto + 0.2, -0.1), "ojos_bola")
		k.caja(Vector3(0, 0.45, 0.35), Vector3(0.6, 0.1, 0.5), "bronce", DORADO, 0.5)
		k.cilindro(Vector3(0, 0, 0.35), 0.08, 0.1, 0.0, 0.42, 6, "bronce", PATINA, 0.5)
		return
	if tipo == "banca" or tipo == "orejas_banca":
		# banca larga: el mago acostado; respaldo = brazo largo con la mano abierta
		k.caja(Vector3(0, 0.45, 0), Vector3(1.9, 0.12, 0.6), "bronce", DORADO, 0.6)
		for sx: float in [-0.8, 0.8]:
			k.tubo([Vector3(sx, 0.4, 0.05), Vector3(sx * 1.05, 0.2, 0.12), Vector3(sx * 1.1, 0.0, 0.05)], [0.07, 0.06, 0.08], 6, "bronce", PATINA, 0.5)
		k.tubo([Vector3(-0.95, 0.55, -0.3), Vector3(-0.3, 0.95, -0.32), Vector3(0.5, 0.9, -0.3), Vector3(0.95, 1.05, -0.25)],
			[0.11, 0.1, 0.09, 0.08], 6, "bronce", TURQUESA, 0.8)
		_mano(k, Vector3(1.05, 1.1, -0.22), Vector3(0.3, 1.0, 0.2))
		_cabeza(k, Vector3(-1.05, 0.95, -0.1), "cuatro_orejas" if tipo == "orejas_banca" else "ojos_bola")
		return
	# silla-trono: asiento de tela que cae, respaldo = cuerpo del mago
	k.caja(Vector3(0, 0.5, 0.05), Vector3(0.85, 0.12, 0.7), "bronce", DORADO, 0.6)
	for sx: float in [-1.0, 1.0]:
		# la tela cae en pliegues por los lados
		k.con(Transform3D(Basis(Vector3.FORWARD, deg_to_rad(-12.0 * sx)), Vector3(0.43 * sx, 0.3, 0.05)), func() -> void:
			k.caja(Vector3.ZERO, Vector3(0.05, 0.45, 0.66), "bronce", PATINA, 0.5)
		)
	# los brazos del mago son los descansabrazos: del hombro bajan al frente y
	# acaban en manos abiertas (o, en "cuatro_orejas", en orejas)
	for sx: float in [-1.0, 1.0]:
		k.tubo([Vector3(0.36 * sx, 1.55, -0.3), Vector3(0.5 * sx, 1.0, -0.2), Vector3(0.48 * sx, 0.78, 0.1), Vector3(0.46 * sx, 0.8, 0.38)],
			[0.08, 0.07, 0.065, 0.06], 6, "bronce", TURQUESA if tipo == "erizado" else PATINA, 0.6)
		if tipo == "cuatro_orejas":
			k.con(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0.46 * sx, 0.86, 0.45)), func() -> void:
				k.cilindro(Vector3.ZERO, 0.14, 0.12, -0.03, 0.03, 8, "bronce", DORADO, 0.3)
			)
		else:
			_mano(k, Vector3(0.46 * sx, 0.82, 0.45), Vector3(0, 0, 1))
	# piernas humanas al frente, con zapatos de agujetas
	for sx: float in [-0.17, 0.17]:
		k.tubo([Vector3(sx, 0.48, 0.32), Vector3(sx, 0.25, 0.4), Vector3(sx, 0.07, 0.42)], [0.065, 0.055, 0.05], 6, "bronce", PATINA, 0.5)
		k.caja(Vector3(sx, 0.04, 0.5), Vector3(0.11, 0.08, 0.26), "bronce", DORADO.darkened(0.2), 0.4)
	# cuerpo-respaldo con túnica, raya al centro y cuello remachado
	k.cilindro(Vector3(0, 0.5, -0.32), 0.32, 0.27, 0.0, cuerpo_alto, 10, "bronce", PATINA, 1.0)
	k.caja(Vector3(0, 0.5 + cuerpo_alto * 0.5, -0.04), Vector3(0.04, cuerpo_alto * 0.9, 0.03), "bronce", TURQUESA, 0.5)
	var yc := 0.5 + cuerpo_alto
	k.cilindro(Vector3(0, yc - 0.05, -0.32), 0.34, 0.34, 0.0, 0.1, 10, "bronce", TURQUESA, 0.5)
	for j in 8:
		var a := TAU * j / 8.0
		k.esfera(Vector3(cos(a) * 0.34, yc, -0.32 + sin(a) * 0.34), 0.03, 3, "bronce", DORADO)
	# brazo delgado que cruza el respaldo con la mano abierta
	k.tubo([Vector3(-0.3, yc - 0.15, -0.3), Vector3(0.05, yc - 0.45, -0.05), Vector3(0.42, yc - 0.6, 0.0)], [0.05, 0.045, 0.04], 5, "bronce", PATINA, 0.5)
	_mano(k, Vector3(0.48, yc - 0.62, 0.02), Vector3(1, 0, 0.3))
	var cabeza_tipo := tipo
	if tipo == "trono" or tipo == "trompetas":
		cabeza_tipo = "goggles"
	elif tipo == "trono_erizado":
		cabeza_tipo = "erizado"
	_cabeza(k, Vector3(0, yc + 0.24, -0.32), cabeza_tipo)
	if tipo == "trono" or tipo == "trompetas":
		# tubos ondulantes en el piso que acaban en campana de trompeta
		for sx: float in [-1.0, 1.0]:
			var cam := [Vector3(0.3 * sx, 0.05, -0.4), Vector3(0.6 * sx, 0.12, -0.1), Vector3(0.75 * sx, 0.05, 0.3), Vector3(0.7 * sx, 0.12, 0.7)]
			k.tubo(cam, [0.045, 0.045, 0.045, 0.05], 5, "bronce", PATINA, 0.5)
			k.con(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.7 * sx, 0.12, 0.7)), func() -> void:
				k.cilindro(Vector3.ZERO, 0.05, 0.2 if tipo == "trompetas" else 0.14, 0.0, 0.22, 10, "bronce", DORADO, 0.4, false)
			)


## Cabeza calva con su rasgo: goggles, cuatro orejas, ojos de bola, erizada.
func _cabeza(k: KitMonumento, c: Vector3, tipo: String) -> void:
	k.esfera(c, 0.22, 8, "bronce", PATINA.lightened(0.05))
	match tipo:
		"goggles":
			for sx: float in [-0.08, 0.08]:
				k.con(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), c + Vector3(sx, 0.03, 0.19)), func() -> void:
					k.cilindro(Vector3.ZERO, 0.065, 0.065, 0.0, 0.07, 8, "bronce", DORADO, 0.3)
				)
			k.barra(c + Vector3(-0.2, 0.03, 0.12), c + Vector3(0.2, 0.03, 0.12), 0.015, 3, "bronce", PATINA)
			# nariz larga y cuernitos
			k.barra(c + Vector3(0, -0.04, 0.2), c + Vector3(0, -0.12, 0.42), 0.035, 4, "bronce", DORADO)
			for sx: float in [-1.0, 1.0]:
				k.barra(c + Vector3(0.1 * sx, 0.17, 0.0), c + Vector3(0.16 * sx, 0.32, -0.03), 0.025, 3, "bronce", TURQUESA)
		"cuatro_orejas":
			k.barra(c + Vector3(0, -0.03, 0.2), c + Vector3(0, -0.06, 0.3), 0.04, 4, "bronce", DORADO)
			for j in 4:
				# cuatro orejas en fila sobre un costado (el derecho)
				k.con(Transform3D(Basis(Vector3.UP, PI * 0.5), c + Vector3(-0.21, 0.12 - j * 0.09, 0.1 - j * 0.08)), func() -> void:
					k.cilindro(Vector3.ZERO, 0.07, 0.07, 0.0, 0.03, 7, "bronce", DORADO, 0.3)
				)
		"ojos_bola":
			for sx: float in [-0.08, 0.08]:
				k.esfera(c + Vector3(sx, 0.06, 0.18), 0.065, 6, "bronce", DORADO)
			k.esfera(c + Vector3(0, -0.05, 0.22), 0.06, 6, "bronce", DORADO)
			for sx: float in [-1.0, 1.0]:
				k.con(Transform3D(Basis(Vector3.UP, PI * 0.5), c + Vector3(0.24 * sx, 0.04, 0)), func() -> void:
					k.cilindro(Vector3.ZERO, 0.13, 0.11, -0.02, 0.02, 8, "bronce", DORADO, 0.3)
				)
		"erizado":
			for j in 14:
				var a := TAU * j / 7.0
				var lat := 0.3 + (0.5 if j >= 7 else 0.0)
				var d := Vector3(cos(a) * sin(lat * 2.0), cos(lat * 2.0) + 0.4, sin(a) * sin(lat * 2.0)).normalized()
				k.barra(c + d * 0.18, c + d * 0.42, 0.035, 4, "bronce", TURQUESA if j % 2 == 0 else PATINA)
			k.barra(c + Vector3(0, -0.04, 0.2), c + Vector3(0, -0.08, 0.33), 0.04, 4, "bronce", DORADO)


func _mano(k: KitMonumento, c: Vector3, dir: Vector3) -> void:
	k.caja(c, Vector3(0.16, 0.04, 0.12), "bronce", DORADO, 0.3)
	for j in 4:
		k.barra(c + Vector3(-0.06 + j * 0.04, 0, 0.05), c + Vector3(-0.07 + j * 0.05, 0.0, 0.16), 0.014, 3, "bronce", DORADO)

