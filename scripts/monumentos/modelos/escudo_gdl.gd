extends RefCounted
## Escudo de Armas de la Ciudad de Guadalajara, versión en bronce de Rafael
## Zamarripa, al inicio de la Plaza Tapatía (Paseo Hospicio); OSM node
## 11624027082. El escudo en 3D: dos leones rampantes enfrentados que apoyan las
## garras en el tronco de un árbol (pino según la heráldica), con la corona
## arriba, sobre un pedestal de piedra; ~3 m de bronce. A un lado, las dos
## estelas de ~6 m con la cédula del nombramiento de ciudad y la descripción del
## escudo (OSM ways 1250512890 y 1250512891). El texto de las estelas no se
## transcribe (no se consiguió literal): tablero labrado con renglones en relieve.
## Mira al poniente (-x), hacia el Degollado.

const BR := Color(0.5, 0.4, 0.24)  # bronce claro para que se lean las siluetas
const PIEDRA := KitMonumento.CANTERA_GRIS


func construir(k: KitMonumento) -> void:
	# pedestal
	k.caja(Vector3(0, 0.15, 0), Vector3(3.0, 0.3, 4.4), "sillar", PIEDRA, 1.5)
	k.caja(Vector3(0, 0.85, 0), Vector3(2.4, 1.1, 3.8), "liso", PIEDRA.lightened(0.05), 1.5)
	k.caja(Vector3(0, 1.48, 0), Vector3(2.6, 0.16, 4.0), "liso", PIEDRA, 1.5)
	k.col_caja(Vector3(0, 0.78, 0), Vector3(3.0, 1.56, 4.4))
	# estelas (en metros locales, de OSM)
	for e: Array in [[Vector3(-0.7, 0, 8.9)], [Vector3(1.5, 0, 12.5)]]:
		var c: Vector3 = e[0]
		k.caja(c + Vector3(0, 0.2, 0), Vector3(1.0, 0.4, 4.8), "sillar", PIEDRA, 1.5)
		k.caja(c + Vector3(0, 3.2, 0), Vector3(0.7, 5.6, 4.4), "liso", PIEDRA.lightened(0.06), 2.0)
		k.col_caja(c + Vector3(0, 3.0, 0), Vector3(1.0, 6.0, 4.8))
		for sx: float in [-1.0, 1.0]:
			# tablero labrado: marco, cabecera con el escudo y renglones en relieve
			# (el texto de la cédula no se transcribe)
			var f := c + Vector3(0.36 * sx, 0, 0)
			k.caja(f + Vector3(0.03 * sx, 3.4, 0), Vector3(0.06, 4.0, 3.8), "liso", PIEDRA.lightened(0.12), 1.0)
			k.caja(f + Vector3(0.07 * sx, 3.4, 0), Vector3(0.04, 3.6, 3.4), "liso", PIEDRA.lightened(0.02), 1.0)
			if not k.lejos:
				k.con(Transform3D(Basis(Vector3.FORWARD, PI * 0.5 * sx), f + Vector3(0.09 * sx, 4.75, 0)), func() -> void:
					k.cilindro(Vector3.ZERO, 0.5, 0.5, 0.0, 0.06, 10, "liso", PIEDRA.lightened(0.15), 0.5)
				)
				for j in 9:
					var w := 3.0 if j % 4 != 3 else 2.0
					k.caja(f + Vector3(0.1 * sx, 4.05 - j * 0.33, -(3.0 - w) * 0.5), Vector3(0.03, 0.1, w), "liso", PIEDRA.lightened(0.18), 0.3)
	if k.lejos:
		k.caja(Vector3(0, 3.0, 0), Vector3(1.0, 3.0, 2.6), "bronce", BR, 1.0)
		return
	var y0 := 1.56
	# árbol (pino): tronco alto y visible con raíces; copa angosta arriba
	k.cilindro(Vector3(0, y0, 0), 0.34, 0.2, 0.0, 3.0, 8, "bronce", BR.darkened(0.15), 1.0)
	for r in 5:
		var a := TAU * r / 5.0 + 0.4
		k.barra(Vector3(0, y0 + 0.3, 0), Vector3(cos(a) * 0.7, y0, sin(a) * 0.7), 0.1, 4, "bronce", BR.darkened(0.15))
	for i in 3:
		var y := y0 + 2.6 + i * 0.45
		var r := 0.85 - i * 0.22
		k.cilindro(Vector3(0, y, 0), r, 0.06, 0.0, 0.7, 9, "bronce", Color(0.3, 0.36, 0.22), 1.0)
	# corona real arriba del pino
	var yc := y0 + 4.1
	k.cilindro(Vector3(0, yc, 0), 0.3, 0.36, 0.0, 0.24, 10, "bronce", Color(0.8, 0.65, 0.3), 0.5)
	for i in 5:
		var a := TAU * i / 5.0
		k.esfera(Vector3(cos(a) * 0.33, yc + 0.34, sin(a) * 0.33), 0.07, 4, "bronce", Color(0.8, 0.65, 0.3))
	k.esfera(Vector3(0, yc + 0.46, 0), 0.09, 4, "bronce", Color(0.8, 0.65, 0.3))
	# los dos leones rampantes enfrentados, uno a cada lado del tronco, con las
	# garras en él: de frente (desde el poniente) se ven de perfil, bien separados
	for sz: float in [-1.0, 1.0]:
		Animal.leon(k, Vector3(0, y0, 1.35 * sz), 180.0 if sz > 0.0 else 0.0, {"pose": "rampante", "alto": 2.7, "color": BR})
