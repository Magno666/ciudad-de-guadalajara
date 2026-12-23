extends RefCounted
## Los Arcos (Arcos de Guadalajara / de Vallarta), sobre Av. Vallarta a una
## cuadra de La Minerva. Proyecto del ing. y arq. Aurelio Aceves (1939),
## inaugurados en 1942 por los 400 años de la ciudad (es.wikipedia, México
## Desconocido). Dos arcos de medio punto de 8 × 14 m (uno por sentido de la
## avenida), 21 m en total. Machón central angosto con el escudo de la ciudad
## arriba y una lápida; machones laterales con nicho-fuente de azulejo amarillo
## y, encima, tablero de azulejo azul con farol; banda de azulejo ocre en las
## enjutas; arriba la antigua Sala de Banderas (mirador 1959–1981) con 7
## ventanas de medio punto y columnas pareadas en las esquinas, terrazas con
## balaustrada a los lados. Leyendas (es.wikipedia y México Desconocido): cara
## poniente «Guadalajara, ciudad hospitalaria»; cara oriente «Una estancia
## agradable es garantía de regreso» (en fotos el ático se lee «GUADALAJARA ·
## HOSPITALARIA»: la redacción exacta varía). El texto de la lápida central no
## se transcribe. Huella OSM way 179153726 (8.5 m de fondo en x, 34 m en z).

const CR := KitMonumento.CANTERA_ROSA
const ANCHO := 34.0
const FONDO := 8.5
const ALTO := 15.0


func construir(k: KitMonumento) -> void:
	var plano := Transform3D(Basis(Vector3(0, 0, 1), Vector3.UP, Vector3(-1, 0, 0)), Vector3(FONDO * 0.5, -1.0, 0))
	var huecos := [[-5.5, 8.0, 13.0], [5.5, 8.0, 13.0]]
	k.extruir(k.perfil_arcos(ANCHO, ALTO + 1.0, huecos, 12), plano, FONDO, "sillar", CR, 2.5)
	# cornisa general
	k.caja(Vector3(0, ALTO + 0.3, 0), Vector3(FONDO + 1.0, 0.6, ANCHO + 1.0), "liso", CR.lightened(0.06), 2.0)
	# Sala de Banderas
	k.caja(Vector3(0, ALTO + 2.9, 0), Vector3(7.0, 4.6, 16.0), "sillar", CR, 2.5)
	k.caja(Vector3(0, ALTO + 5.5, 0), Vector3(7.8, 0.6, 16.8), "liso", CR.lightened(0.06), 2.0)
	k.fronton(Vector3(0, ALTO + 5.8, 0), 90, 16.0, 1.6, 7.0, "liso", CR)
	# colisión: pilares (los arcos quedan libres para pasar)
	k.col_caja(Vector3(0, 7.5, 0), Vector3(FONDO, 15, 3.0))
	k.col_caja(Vector3(0, 7.5, 13.25), Vector3(FONDO, 15, 7.5))
	k.col_caja(Vector3(0, 7.5, -13.25), Vector3(FONDO, 15, 7.5))
	k.col_caja(Vector3(0, ALTO + 0.5, 0), Vector3(FONDO, 7.0, ANCHO))
	if k.lejos:
		return
	for s: float in [-1.0, 1.0]:
		var n := Vector3(s, 0, 0)
		var x := FONDO * 0.5 * s
		# banda de azulejo ocre en las enjutas, de lado a lado
		k.vano(Vector3(x, 14.25, 0), n, ANCHO - 1.0, 1.1, "azulejo_amarillo", Color(0.85, 0.62, 0.3))
		# machón central: escudo de la ciudad en relieve sobre los arcos y la lápida
		k.vano(Vector3(x, 12.6, 0), n, 2.4, 2.6, "liso", CR.lightened(0.1))
		_escudo(k, Vector3(x + 0.06 * s, 12.6, 0), s)
		k.vano(Vector3(x, 7.5, 0), n, 1.8, 1.4, "liso", CR.lightened(0.14))
		# nichos-fuente de azulejo amarillo en los machones laterales, con su pila
		for z: float in [-13.25, 13.25]:
			k.vano(Vector3(x, 3.3, z), n, 3.0, 4.6, "azulejo_amarillo", Color(0.95, 0.8, 0.35))
			k.vano(Vector3(x + 0.01 * s, 3.3, z), n, 3.4, 5.0, "azulejo_azul", Color.WHITE)
			k.caja(Vector3(x + 0.5 * s, 0.4, z), Vector3(1.0, 0.8, 2.6), "liso", CR.lightened(0.05), 1.0)
			k.caja(Vector3(x + 0.5 * s, 0.75, z), Vector3(0.8, 0.06, 2.3), "agua", Color.WHITE, 1.0)
			k.vano(Vector3(x, 9.6, z), n, 3.2, 2.2, "azulejo_azul", Color.WHITE)
			# farol de hierro
			k.barra(Vector3(x, 9.6, z), Vector3(x + 0.5 * s, 9.6, z), 0.03, 3, "metal", Color(0.1, 0.1, 0.1))
			k.caja(Vector3(x + 0.55 * s, 9.35, z), Vector3(0.28, 0.45, 0.28), "vidrio", Color(1.0, 0.9, 0.6), 0.3)
		# pilastras
		for z: float in [-16.6, -9.8, -1.2, 1.2, 9.8, 16.6]:
			k.caja(Vector3(x + 0.25 * s, ALTO * 0.5 - 0.5, z), Vector3(0.5, ALTO + 1.0, 0.8), "liso", CR.lightened(0.04), 2.0)
		# ventanas de la Sala de Banderas (7) y columnas pareadas en las esquinas
		k.fila_vanos(Vector3(3.5 * s, ALTO + 0.6, -6.9), Vector3(3.5 * s, ALTO + 0.6, 6.9), 2.3, n, 3.2, 1.8, 3.0, "ventana_arco", CR)
		for z: float in [-7.6, -7.1, 7.1, 7.6]:
			k.cilindro(Vector3(3.6 * s, ALTO + 0.6, z), 0.18, 0.16, 0.0, 4.4, 8, "liso", CR.lightened(0.08), 1.0)
		# la leyenda en el friso de la Sala de Banderas
		var leyenda := "GUADALAJARA, CIUDAD HOSPITALARIA" if s < 0.0 else "UNA ESTANCIA AGRADABLE ES GARANTÍA DE REGRESO"
		k.texto(Vector3(3.5 * s, ALTO + 4.7, 0), n, leyenda, 0.38 if s < 0.0 else 0.3, Color(0.35, 0.22, 0.15))
	# balaustrada y remates de los cuerpos laterales
	for z: float in [-13.25, 13.25]:
		k.caja(Vector3(0, ALTO + 1.0, z), Vector3(FONDO, 0.9, 7.5), "arcada", CR.lightened(0.05), 1.0)
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				k.cilindro(Vector3(3.9 * sx, ALTO + 1.4, z + 3.4 * sz), 0.35, 0.05, 0.0, 1.6, 6, "liso", CR, 1.0, false)
	# asta de bandera
	k.barra(Vector3(0, ALTO + 7.2, 0), Vector3(0, ALTO + 11.0, 0), 0.06, 4, "metal", Color(0.8, 0.8, 0.8))


## Escudo de Guadalajara en relieve: cartela con el árbol y los dos leones
## rampantes enfrentados.
func _escudo(k: KitMonumento, c: Vector3, s: float) -> void:
	var n := Vector3(s, 0, 0)
	k.vano(c, n, 1.6, 2.0, "azulejo_azul", Color(0.55, 0.65, 0.9))
	if k.lejos:
		return
	var b := Basis(Vector3.UP, PI * 0.5 * s)  # +z local → mira afuera (±x)
	k.con(Transform3D(b.scaled(Vector3(1.0, 1.0, 0.3)), c + n * 0.05 + Vector3(0, -0.9, 0)), func() -> void:
		k.cilindro(Vector3.ZERO, 0.08, 0.06, 0.0, 1.2, 5, "liso", Color(0.35, 0.5, 0.3), 0.3)
		k.cilindro(Vector3(0, 1.0, 0), 0.45, 0.05, 0.0, 0.7, 6, "liso", Color(0.3, 0.5, 0.3), 0.3)
		for sx: float in [-1.0, 1.0]:
			Animal.leon(k, Vector3(0.42 * sx, 0.0, 0), -90.0 * sx, {"pose": "rampante", "alto": 1.2,
				"color": Color(0.85, 0.7, 0.3), "casilla": "liso"})
	)
