extends RefCounted
## Monumento al Juicio de Amparo en Av. Chapultepec y Av. Vallarta
## (guadalajara.cc): dos LIBROS ABIERTOS de bronce con letras sobrepuestas, cada
## uno en su base de mármol, a los lados de la avenida; dedicados a Ignacio L.
## Vallarta y Mariano Otero. El texto de los libros no se transcribe; lado
## exacto, medidas y posición: aproximados (no está en OSM).

const MARMOL := Color(0.85, 0.83, 0.78)
const BR := Color(0.33, 0.28, 0.18)
const LIBROS := [Vector3(-15.0, 0, -14.0), Vector3(15.0, 0, -14.0)]


func construir(k: KitMonumento) -> void:
	for c: Vector3 in LIBROS:
		var giro := 90.0 if c.x < 0.0 else -90.0  # miran a la avenida
		k.con(Transform3D(Basis(Vector3.UP, deg_to_rad(giro)), c), func() -> void:
			k.caja(Vector3(0, 0.6, 0), Vector3(1.8, 1.2, 1.0), "liso", MARMOL, 1.5)
			k.caja(Vector3(0, 1.25, 0), Vector3(2.0, 0.1, 1.2), "liso", MARMOL, 1.5)
			# libro abierto inclinado hacia el que lo lee (+z)
			k.con(Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-30)), Vector3(0, 1.75, 0.05)), func() -> void:
				for sx: float in [-1.0, 1.0]:
					k.con(Transform3D(Basis(Vector3.BACK, deg_to_rad(8.0 * sx)), Vector3(0.42 * sx, 0, 0)), func() -> void:
						k.caja(Vector3.ZERO, Vector3(0.8, 1.0, 0.12), "bronce", BR, 0.5)
						if not k.lejos:
							for j in 6:
								k.caja(Vector3(0, 0.35 - j * 0.13, 0.065), Vector3(0.6, 0.04, 0.01), "bronce", BR.lightened(0.25), 0.3)
					)
				k.cilindro(Vector3(0, -0.5, 0), 0.06, 0.06, 0.0, 1.0, 5, "bronce", BR, 0.3)
			)
		)
		k.col_caja(c + Vector3(0, 0.7, 0), Vector3(1.8, 1.4, 1.8))
