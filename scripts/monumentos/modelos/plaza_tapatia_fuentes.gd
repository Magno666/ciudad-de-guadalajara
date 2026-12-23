extends RefCounted
## Fuentes del poniente de la Plaza Tapatía, entre el Escudo de Armas y la
## Inmolación de Quetzalcóatl (OSM: way 105867467 y nodes 11624020796..99), y la
## Cabeza de Quetzalcóatl de piedra (node 11624020787): cabeza colosal de
## serpiente que iba a coronar la columna de la Inmolación (Víctor Manuel
## Contreras, 1982) y quedó en el piso por su peso (El Ciudadano Jalisco).
## La forma de estas fuentes y de la cabeza NO está documentada: fuente central
## rectangular con chorros, cuatro fuentes redondas bajas con su chorro, y la
## cabeza como serpiente de piedra estilizada (aproximado).
## Ancla: centro de la fuente rectangular (OSM way 105867467).

const C := KitMonumento.CANTERA
const PIEDRA := Color(0.55, 0.52, 0.47)
const REDONDAS := [Vector3(-29.6, 0, -9.1), Vector3(-28.6, 0, 11.9), Vector3(5.4, 0, -11.1), Vector3(6.4, 0, 10.9)]
const CABEZA := Vector3(12.4, 0, 0.9)


func construir(k: KitMonumento) -> void:
	var pol := KitMonumento.rect(-3.0, -5.0, 3.0, 5.0)
	Fuente.vaso(k, pol, 0.5, 0.35, C)
	if not k.lejos:
		for i in 3:
			for j in 5:
				var p := Vector3(-1.6 + i * 1.6, 0.4, -3.6 + j * 1.8)
				k.barra(p, p + Vector3(0, 1.2 + 0.5 * float((i + j) % 2), 0), 0.04, 3, "agua", Color.WHITE)
	for c: Vector3 in REDONDAS:
		Fuente.vaso_redondo(k, c, 2.2, 0.45, 0.3, C, k.lados(16))
		if not k.lejos:
			k.barra(c + Vector3(0, 0.35, 0), c + Vector3(0, 2.0, 0), 0.06, 4, "agua", Color.WHITE)
	_cabeza(k, CABEZA)


## Cabeza de serpiente de piedra echada en el piso, mirando al oriente (+x),
## hacia la Inmolación: cráneo alargado, fauces abiertas, colmillos y ojos.
func _cabeza(k: KitMonumento, c: Vector3) -> void:
	k.col_caja(c + Vector3(0, 0.9, 0), Vector3(3.6, 1.8, 2.4))
	k.con(Transform3D(Basis.IDENTITY, c), func() -> void:
		# mandíbula inferior y cráneo (con la boca abierta)
		k.tubo([Vector3(-1.6, 0.35, 0), Vector3(0, 0.4, 0), Vector3(1.6, 0.3, 0)], [0.9, 1.0, 0.6], 8, "sillar", PIEDRA, 1.0)
		k.con(Transform3D(Basis(Vector3.BACK, deg_to_rad(14.0)), Vector3(-1.4, 0.8, 0)), func() -> void:
			k.tubo([Vector3(0, 0.3, 0), Vector3(1.4, 0.45, 0), Vector3(3.1, 0.3, 0)], [1.0, 1.05, 0.55], 8, "sillar", PIEDRA.lightened(0.04), 1.0)
		)
		if k.lejos:
			return
		# ojos, cejas y colmillos
		for sz: float in [-1.0, 1.0]:
			k.esfera(Vector3(0.2, 1.85, 0.72 * sz), 0.24, 6, "liso", PIEDRA.darkened(0.2))
			k.caja(Vector3(0.1, 2.1, 0.72 * sz), Vector3(0.7, 0.15, 0.35), "sillar", PIEDRA, 0.5)
			for j in 2:
				k.cilindro(Vector3(1.1 + j * 0.45, 1.25, 0.35 * sz), 0.1, 0.0, 0.0, -0.5, 4, "liso", Color(0.85, 0.82, 0.75), 0.3)
		# lengua bífida
		k.barra(Vector3(1.0, 0.75, 0), Vector3(2.0, 0.72, 0), 0.08, 4, "liso", Color(0.5, 0.3, 0.25))
		for sz: float in [-1.0, 1.0]:
			k.barra(Vector3(2.0, 0.72, 0), Vector3(2.35, 0.7, 0.18 * sz), 0.05, 3, "liso", Color(0.5, 0.3, 0.25))
	)
