extends RefCounted
## Palacio de Gobierno de Jalisco (s. XVIII). Huella OSM relation 11634328.
## Dos niveles de cantera (~17 m) alrededor de patios con arcadas; fachada al
## poniente (Plaza de Armas) con portada central barroca rematada por el reloj
## y la campana. Local: x -37..37.4 (fachada en -37), z -36..36.

const C := KitMonumento.CANTERA
const ALTO := 17.0


func construir(k: KitMonumento) -> void:
	var x0 := -37.0
	var x1 := 37.3
	var z0 := -36.1
	var z1 := 36.2
	var cr := 13.0
	var alas := [[x0, z0, x1, z0 + cr], [x0, z1 - cr, x1, z1], [x0, z0 + cr, x0 + cr, z1 - cr], [x1 - cr, z0 + cr, x1, z1 - cr],
		[-2.0, z0 + cr, 6.0, z1 - cr]]
	for a in alas:
		var c := Vector3((a[0] + a[2]) * 0.5, 0, (a[1] + a[3]) * 0.5)
		var t := Vector3(a[2] - a[0], 0, a[3] - a[1])
		k.caja(c + Vector3(0, (ALTO - 3.0) * 0.5, 0), t + Vector3(0, ALTO + 3.0, 0), "sillar", C, 3.0, false, "liso")
		k.col_caja(c + Vector3(0, ALTO * 0.5, 0), t + Vector3(0, ALTO, 0))
		if not k.lejos:
			k.caja(c + Vector3(0, ALTO + 0.3, 0), t + Vector3(0.6, 0.6, 0.6), "liso", C.lightened(0.05))
	# portada central y remate barroco con reloj
	k.caja(Vector3(x0 - 0.8, 9.5, 0), Vector3(1.6, 19.0, 16.0), "sillar", C.lightened(0.03))
	var remate := PackedVector2Array([Vector2(-7, 0), Vector2(7, 0), Vector2(7, 1.2), Vector2(4.5, 2.2), Vector2(3.2, 4.5),
		Vector2(1.6, 5.2), Vector2(1.2, 6.6), Vector2(-1.2, 6.6), Vector2(-1.6, 5.2), Vector2(-3.2, 4.5), Vector2(-4.5, 2.2), Vector2(-7, 1.2)])
	k.extruir(remate, Transform3D(Basis(Vector3.UP, deg_to_rad(-90)), Vector3(x0 - 0.2, 17.5, 0)), 1.8, "sillar", C.lightened(0.03), 2.0)
	if k.lejos:
		return
	k.vano(Vector3(x0 - 1.65, 20.6, 0), Vector3.LEFT, 2.0, 2.0, "azulejo_azul")
	k.vano(Vector3(x0 - 1.65, 4.0, 0), Vector3.LEFT, 4.4, 8.0, "puerta", C)
	k.vano(Vector3(x0 - 1.65, 12.5, 0), Vector3.LEFT, 3.0, 5.0, "ventana_arco", C)
	k.barra(Vector3(x0 - 1.1, 24.1, 0), Vector3(x0 - 1.1, 25.8, 0), 0.08, 4, "metal", Color(0.3, 0.3, 0.3))
	for z: float in [-6.4, -4.4, 4.4, 6.4]:
		k.columna(Vector3(x0 - 2.0, 0, z), 8.6, 0.4, "liso", C.lightened(0.05))
		k.columna(Vector3(x0 - 2.0, 9.0, z), 7.6, 0.34, "liso", C.lightened(0.05))
	k.caja(Vector3(x0 - 1.8, 8.8, 0), Vector3(1.0, 0.6, 15.0), "liso", C.lightened(0.05))
	# ventanas (balcones) de los dos niveles en las fachadas
	var caras := [[Vector3(x0, 0, z0), Vector3(x0, 0, z1), Vector3.LEFT], [Vector3(x1, 0, z0), Vector3(x1, 0, z1), Vector3.RIGHT],
		[Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3.FORWARD], [Vector3(x0, 0, z1), Vector3(x1, 0, z1), Vector3.BACK]]
	for c in caras:
		k.fila_vanos(c[0], c[1], 4.2, c[2], 6.0, 2.0, 3.6, "ventana_arco", C)
		k.fila_vanos(c[0], c[1], 12.0, c[2], 6.0, 2.0, 4.0, "ventana_arco", C)
	# arcadas de los patios (dos niveles)
	var patios := [[Vector3(x0 + cr, 0, z0 + cr), Vector3(-2.0, 0, z0 + cr), Vector3.BACK],
		[Vector3(x0 + cr, 0, z1 - cr), Vector3(-2.0, 0, z1 - cr), Vector3.FORWARD],
		[Vector3(6.0, 0, z0 + cr), Vector3(x1 - cr, 0, z0 + cr), Vector3.BACK],
		[Vector3(6.0, 0, z1 - cr), Vector3(x1 - cr, 0, z1 - cr), Vector3.FORWARD]]
	for p in patios:
		k.fila_vanos(p[0], p[1], 4.2, p[2], 4.5, 4.4, 8.0, "arcada", C)
		k.fila_vanos(p[0], p[1], 12.6, p[2], 4.5, 4.4, 8.0, "arcada", C)
	k.tapa_plana(KitMonumento.rect(x0 + cr, z0 + cr, x1 - cr, z1 - cr), 0.12, "piso", KitMonumento.CANTERA_GRIS, 4.0)
