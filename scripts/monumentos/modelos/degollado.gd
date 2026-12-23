extends RefCounted
## Teatro Degollado (1866). Huella OSM way 89819880. Pórtico neoclásico al
## poniente (hacia la Catedral, Plaza de la Liberación) con 16 columnas
## corintias y frontón con el relieve de Apolo y las musas; detrás, el cuerpo de
## la sala y la caja escénica más alta al oriente.
## Local: cuerpo x -36.6..43.4, z -19.2..19.6; pórtico x -43.9..-36.6, z -12.6..13.7.

const C := KitMonumento.CANTERA


func construir(k: KitMonumento) -> void:
	var zc := 0.5
	# sala y caja escénica
	k.caja(Vector3(3.0, 7.5, zc), Vector3(80.0, 21.0, 38.8), "sillar", C, 3.0, false, "liso")
	k.caja(Vector3(3.0, 18.3, zc), Vector3(80.6, 0.6, 39.4), "liso", C.lightened(0.05))
	k.caja(Vector3(30.0, 21.5, zc), Vector3(24.0, 6.0, 30.0), "liso", C.darkened(0.05))
	k.col_caja(Vector3(3.0, 9.0, zc), Vector3(80.0, 18.0, 38.8))
	# ático detrás del frontón
	k.caja(Vector3(-30.0, 19.9, zc), Vector3(12.0, 3.2, 26.0), "sillar", C)
	# pórtico: basamento, columnas, entablamento y frontón
	var xp := -40.3
	k.caja(Vector3(xp, 0.4, zc), Vector3(7.4, 2.2, 26.3), "sillar", KitMonumento.CANTERA_GRIS)
	k.col_caja(Vector3(xp, 0.4, zc), Vector3(7.4, 2.2, 26.3))
	k.caja(Vector3(xp, 15.0, zc), Vector3(7.6, 2.0, 26.3), "liso", C.lightened(0.05))
	k.fronton(Vector3(xp, 16.0, zc), -90, 26.3, 5.2, 7.6, "liso", C.lightened(0.03))
	if not k.lejos:
		for i in 8:
			var z := zc - 11.2 + i * 3.2
			k.columna(Vector3(xp - 2.6, 1.5, z), 12.5, 0.55, "liso", C.lightened(0.04))
			k.columna(Vector3(xp + 1.4, 1.5, z), 12.5, 0.55, "liso", C.lightened(0.04))
			k.col_cilindro(Vector3(xp - 2.6, 1.5, z), 0.6, 12.5)
		# leyenda en el entablamento, bajo el frontón de Apolo y las Musas (verso
		# del Breviario Romano; es.wikipedia, Google Arts & Culture, INAH). Las
		# fuentes la escriben en minúsculas; aquí en versales, como letras labradas.
		k.texto(Vector3(xp - 3.8, 15.0, zc), Vector3.LEFT, "QUE NUNCA LLEGUE EL RUMOR DE LA DISCORDIA", 0.55,
			Color(0.5, 0.4, 0.2))
		# relieve del tímpano y puertas
		k.vano(Vector3(xp - 3.45, 17.8, zc), Vector3.LEFT, 14.0, 2.6, "bronce", C.darkened(0.15))
		for z: float in [-6.0, 0.0, 6.0]:
			k.vano(Vector3(-36.6, 5.5, zc + z), Vector3.LEFT, 3.0, 6.0, "puerta", C)
			k.vano(Vector3(-36.6, 11.5, zc + z), Vector3.LEFT, 2.4, 3.6, "ventana_arco", C)
		k.escalones(Vector3(xp - 3.7, 0, zc), 90, 26.0, 0.4, 0.25, 6, "piso", KitMonumento.CANTERA_GRIS)
		# costados: pilastras y ventanas
		for s: float in [-1.0, 1.0]:
			var z := zc + 19.4 * s
			k.fila_vanos(Vector3(-36, 0, z), Vector3(42, 0, z), 6.5, Vector3(0, 0, s), 6.5, 2.2, 3.6, "ventana_arco", C)
			k.fila_vanos(Vector3(-36, 0, z), Vector3(42, 0, z), 13.0, Vector3(0, 0, s), 6.5, 1.8, 3.0, "ventana_arco", C)
			for i in 13:
				k.caja(Vector3(-36.0 + i * 6.5 - 3.25 + 3.25, 8.5, z + 0.3 * s), Vector3(0.8, 18.0, 0.6), "liso", C.lightened(0.03))
		# remates sobre el frontón (grupo escultórico estilizado)
		k.cilindro(Vector3(xp - 3.0, 21.2, zc), 0.6, 0.3, 0.0, 2.2, 6, "bronce", KitMonumento.BRONCE)
