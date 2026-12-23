extends RefCounted
## Parroquia de San Pedro Apóstol, Tlaquepaque (frente al Jardín Hidalgo).
## Versión sencilla: nave con cúpula, una torre campanario junto a la fachada.
## Huella OSM way 1491325754 (~50 × 24 m).

const C := Color(0.86, 0.74, 0.6)


func construir(k: KitMonumento) -> void:
	k.caja(Vector3(0, 5.5, 0), Vector3(46, 17, 16), "sillar", C, 3.0, false, "liso")
	k.col_caja(Vector3(0, 7.0, 0), Vector3(46, 14, 16))
	k.caja(Vector3(8, 3.0, 0), Vector3(30, 12, 24), "liso", C.lightened(0.05), 3.0)
	k.col_caja(Vector3(8, 4.5, 0), Vector3(30, 9, 24))
	k.con(Transform3D(Basis.IDENTITY, Vector3(12, 0, 0)), func() -> void:
		k.torno([Vector2(5.5, 14.0), Vector2(5.5, 18.0), Vector2(6.0, 18.3), Vector2(5.4, 18.5)], k.lados(8), "sillar", C, 3.0, 22.5, false)
		k.torno([Vector2(5.4, 18.5), Vector2(4.7, 21.2), Vector2(3.0, 23.4), Vector2(1.1, 24.3), Vector2(1.1, 26.0), Vector2(0.0, 27.2)],
			k.lados(16), "azulejo_amarillo", Color.WHITE, 2.5)
	)
	# torre en la esquina sur de la fachada (poniente)
	var b := Vector3(-20.0, 0, 9.5)
	k.caja(b + Vector3(0, 8.5, 0), Vector3(6, 23, 6), "sillar", C)
	k.col_caja(b + Vector3(0, 10.0, 0), Vector3(6, 20, 6))
	k.caja(b + Vector3(0, 23.0, 0), Vector3(4.8, 6, 4.8), "sillar", C)
	k.caja(b + Vector3(0, 26.3, 0), Vector3(5.6, 0.6, 5.6), "liso", C.lightened(0.05))
	k.cupula(b, 2.2, 3.2, 26.6, 8, 4, "azulejo_amarillo", Color.WHITE, 1.5)
	# fachada
	k.caja(Vector3(-23.6, 8.0, -1.5), Vector3(1.2, 16, 14), "sillar", C.lightened(0.03))
	k.fronton(Vector3(-23.6, 16.0, -1.5), -90, 10.0, 3.0, 1.2, "sillar", C.lightened(0.03))
	if k.lejos:
		return
	k.vano(Vector3(-24.25, 3.5, -1.5), Vector3.LEFT, 3.6, 7.0, "puerta", C)
	k.vano(Vector3(-24.25, 11.0, -1.5), Vector3.LEFT, 2.4, 3.6, "ventana_arco", C)
	for d: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
		k.vano(b + d * 2.4 + Vector3(0, 23.0, 0), d, 2.6, 4.4, "arcada", C)
	k.barra(b + Vector3(0, 29.6, 0), b + Vector3(0, 31.4, 0), 0.07, 4, "metal", Color(0.3, 0.3, 0.3))
