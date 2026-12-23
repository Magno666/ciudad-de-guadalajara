extends RefCounted
## «Las Danzarinas» (Fuente «del Espejo», «Fuente Danzarina»; OSM way 89819887
## «Fuentes Danzantes»): franja de agua de ~77 × 10 m en el eje de la Plaza
## Tapatía, frente a la fachada del Hospicio Cabañas, que refleja su portada
## (en.wikipedia «Las Danzarinas»; Crónica Jalisco 2016). Hacia 2001 se le
## pusieron música, colores y ritmo a los chorros, de ahí lo de «danzarina».
## En 2026 el Gobierno de Jalisco la rehízo como espejo de agua accesible con
## fuentes interactivas (Excélsior, Jalisco TV). El número, la altura y el
## arreglo de los chorros NO están publicados: aquí, dos filas de chorros que
## salen del piso y «bailan» en secuencia (shader, recursos/fuente_danzante).
## Al poniente, la fuente cuadrada de OSM way 740129737.
## Local: x a lo largo de la fuente (oriente), z = sur.

const C := KitMonumento.CANTERA
const LARGO := 76.4
const ANCHO := 10.3
const FILAS := [-2.4, 2.4]
const POR_FILA := 20


func construir(k: KitMonumento) -> void:
	var pol := KitMonumento.rect(-LARGO * 0.5, -ANCHO * 0.5, LARGO * 0.5, ANCHO * 0.5)
	Fuente.espejo(k, pol, C)
	# filete de cantera alrededor
	k.caja(Vector3(0, 0.04, -ANCHO * 0.5 - 0.15), Vector3(LARGO + 0.6, 0.08, 0.3), "liso", C, 1.0)
	k.caja(Vector3(0, 0.04, ANCHO * 0.5 + 0.15), Vector3(LARGO + 0.6, 0.08, 0.3), "liso", C, 1.0)
	k.caja(Vector3(-LARGO * 0.5 - 0.15, 0.04, 0), Vector3(0.3, 0.08, ANCHO), "liso", C, 1.0)
	k.caja(Vector3(LARGO * 0.5 + 0.15, 0.04, 0), Vector3(0.3, 0.08, ANCHO), "liso", C, 1.0)
	# boquillas de los chorros (bronce, a ras del agua)
	if not k.lejos:
		for z: float in FILAS:
			for i in POR_FILA:
				k.cilindro(Vector3(_x(i), 0.06, z), 0.12, 0.1, 0.0, 0.05, 6, "metal", Color(0.4, 0.38, 0.3), 0.3)
	# fuente cuadrada al poniente
	var c := Vector3(-49.0, 0, -1.0)
	Fuente.vaso(k, KitMonumento.rect(c.x - 4.0, c.z - 4.2, c.x + 4.0, c.z + 4.2), 0.5, 0.35, C)
	if not k.lejos:
		k.barra(c + Vector3(0, 0.35, 0), c + Vector3(0, 2.2, 0), 0.07, 4, "agua", Color.WHITE)


func _x(i: int) -> float:
	return -LARGO * 0.5 + (i + 0.5) * LARGO / POR_FILA


## Los chorros van en una pieza aparte con el material animado.
func piezas() -> Array:
	return [{"nombre": "Chorros", "lod_m": 160, "sombra": false, "material": "res://recursos/fuente_danzante.tres",
		"xf": Transform3D(Basis.IDENTITY, Vector3(0, 0.08, 0)),
		"construir": func(k: KitMonumento) -> void:
			for z: float in FILAS:
				for i in POR_FILA:
					var alto := 2.6 if i % 2 == 0 else 1.8
					k.cilindro(Vector3(_x(i), 0, z), 0.07, 0.05, 0.0, alto, 5, "agua", Color.WHITE, 1.0, false)
	}]
