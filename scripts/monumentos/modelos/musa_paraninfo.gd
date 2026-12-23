extends RefCounted
## Museo de las Artes de la Universidad de Guadalajara (MUSA) y su Paraninfo
## (Av. Juárez y Enrique Díaz de León, 1914–1925, neoclásico afrancesado), atrás
## del Templo Expiatorio. Huella OSM way 158453867 (~68 × 60 m). Fachada al
## norte (-z), hacia Av. Juárez: dos pisos de cantera con pórtico central de
## columnas jónicas y frontón; cúpula del Paraninfo atrás del pórtico; patio
## central. Proporciones aproximadas.

const C := Color(0.8, 0.76, 0.68)
const ALTO := 14.0


func construir(k: KitMonumento) -> void:
	var x0 := -33.0
	var x1 := 33.0
	var z0 := -29.0
	var z1 := 29.0
	var ala := 13.0
	var alas := [[x0, z0, x1, z0 + ala], [x0, z1 - ala, x1, z1], [x0, z0 + ala, x0 + ala, z1 - ala], [x1 - ala, z0 + ala, x1, z1 - ala]]
	for a in alas:
		var c := Vector3((a[0] + a[2]) * 0.5, 0, (a[1] + a[3]) * 0.5)
		var t := Vector3(a[2] - a[0], 0, a[3] - a[1])
		k.caja(c + Vector3(0, (ALTO - 3.0) * 0.5, 0), t + Vector3(0, ALTO + 3.0, 0), "sillar", C, 3.0, false, "liso")
		k.col_caja(c + Vector3(0, ALTO * 0.5, 0), t + Vector3(0, ALTO, 0))
		k.caja(c + Vector3(0, ALTO + 0.4, 0), t + Vector3(0.8, 0.8, 0.8), "liso", C.lightened(0.06), 2.0)
	# cuerpo central adelantado con pórtico, frontón y escalinata
	k.caja(Vector3(0, ALTO * 0.5 + 1.0, z0 - 1.0), Vector3(22.0, ALTO + 2.0, 2.0), "sillar", C, 3.0)
	k.fronton(Vector3(0, ALTO + 2.0, z0 - 4.6), 0.0, 22.0, 4.2, 1.4, "liso", C.lightened(0.06))
	k.caja(Vector3(0, ALTO + 1.6, z0 - 3.6), Vector3(22.4, 0.9, 5.6), "liso", C.lightened(0.06), 2.0)
	k.caja(Vector3(0, 0.75, z0 - 3.6), Vector3(22.0, 1.5, 5.6), "piso", C.lightened(0.08), 2.0)
	k.col_caja(Vector3(0, 0.75, z0 - 3.6), Vector3(22.0, 1.5, 5.6), 0.0, true)
	for i in 6:
		k.columna(Vector3(-9.0 + i * 3.6, 1.5, z0 - 5.4), ALTO - 0.5, 0.55, "liso", C.lightened(0.08))
		k.col_cilindro(Vector3(-9.0 + i * 3.6, 1.5, z0 - 5.4), 0.6, ALTO - 0.5)
	k.escalones(Vector3(0, 0, z0 - 6.4), 180.0, 18.0, 0.4, 0.3, 5, "piso", C.lightened(0.08))
	# cúpula del Paraninfo
	k.con(Transform3D(Basis.IDENTITY, Vector3(0, ALTO, z0 + 9.0)), func() -> void:
		k.torno([Vector2(7.0, 0.0), Vector2(7.0, 3.0), Vector2(7.4, 3.3), Vector2(6.8, 3.6)], k.lados(16), "sillar", C, 2.0)
		k.torno([Vector2(6.8, 3.6), Vector2(6.3, 6.0), Vector2(4.8, 8.2), Vector2(2.6, 9.4), Vector2(1.2, 9.7)], k.lados(20), "metal", Color(0.45, 0.55, 0.5), 2.0)
		k.cilindro(Vector3(0, 9.6, 0), 1.2, 1.1, 0.0, 1.6, 8, "liso", C.lightened(0.06), 1.0)
		k.cupula(Vector3.ZERO, 1.2, 1.0, 11.2, 8, 3, "metal", Color(0.45, 0.55, 0.5), 1.0)
	)
	if k.lejos:
		return
	k.vano(Vector3(0, 4.5, z0 - 2.06), Vector3.FORWARD, 3.6, 6.0, "puerta", C)
	k.vano(Vector3(0, 10.5, z0 - 2.06), Vector3.FORWARD, 3.0, 4.0, "ventana_arco", C)
	for x: float in [-6.5, 6.5]:
		k.vano(Vector3(x, 4.0, z0 - 2.06), Vector3.FORWARD, 2.2, 4.6, "ventana_arco", C)
		k.vano(Vector3(x, 10.5, z0 - 2.06), Vector3.FORWARD, 2.2, 4.0, "ventana_arco", C)
	var caras := [[Vector3(x0, 0, z0), Vector3(-11.5, 0, z0), Vector3.FORWARD], [Vector3(11.5, 0, z0), Vector3(x1, 0, z0), Vector3.FORWARD],
		[Vector3(x0, 0, z1), Vector3(x1, 0, z1), Vector3.BACK], [Vector3(x0, 0, z0), Vector3(x0, 0, z1), Vector3.LEFT],
		[Vector3(x1, 0, z0), Vector3(x1, 0, z1), Vector3.RIGHT]]
	for c in caras:
		k.fila_vanos(c[0], c[1], 3.6, c[2], 4.5, 1.8, 3.6, "ventana_arco", C)
		k.fila_vanos(c[0], c[1], 10.2, c[2], 4.5, 1.8, 3.6, "ventana_arco", C)
