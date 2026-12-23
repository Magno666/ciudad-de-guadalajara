extends RefCounted
## Panteón de Mezquitán (inaugurado el 2 de noviembre de 1896 para reemplazar
## al de Belén; ~25 ha partidas por la Av. Enrique Díaz de León desde 1963–64;
## Wikipedia). Acceso principal sobre la Calzada del Federalismo, a la altura de
## Av. de los Maestros: portada con REJA de hierro forjado con calaveritas y
## huesos cruzados y murales en los muros de la entrada; adentro mausoleos
## neoclásicos, la fuente de piedra en forma de estrella y el obelisco de la
## sección francesa. Huellas OSM: 0 = sección oriente (way 66210231, ~486 ×
## 376 m), 1 = sección poniente (way 66210232). Ancla en la plaza de acceso
## (oriente), rot = 0; "base_en" la asienta a la altura del acceso.
## Tumbas y árboles: generados, solo en los primeros ~110 m desde el acceso
## (rendimiento); más adentro, árboles sueltos. Capilla, fuente y obelisco:
## posiciones aproximadas.

const C := Color(0.8, 0.76, 0.68)
const BARDA := 4.0


func construir(k: KitMonumento) -> void:
	var hs: Array = k.datos.get("huellas_locales", [])
	for pol: PackedVector2Array in hs:
		for e in EdificioHistorico.bordes(pol):
			var largo: float = e["largo"]
			var acceso := absf((e["a"] as Vector2).x) < 40.0 and absf((e["b"] as Vector2).x) < 40.0 \
				and absf(((e["a"] as Vector2).y + (e["b"] as Vector2).y) * 0.5) < 30.0 and largo > 30.0
			k.con(e["xf"], func() -> void:
				var tramos := [[0.0, largo]]
				if acceso:
					tramos = [[0.0, largo * 0.5 - 4.0], [largo * 0.5 + 4.0, largo]]
				for t in tramos:
					var u0: float = t[0]
					var u1: float = t[1]
					if u1 - u0 < 0.5:
						continue
					k.caja(Vector3((u0 + u1) * 0.5, BARDA * 0.5 - 3.0, -0.35), Vector3(u1 - u0, BARDA + 6.0, 0.7), "liso", C, 3.0)
					k.col_caja(Vector3((u0 + u1) * 0.5, BARDA * 0.5 - 1.0, -0.35), Vector3(u1 - u0, BARDA + 2.0, 0.7))
					if not k.lejos:
						k.caja(Vector3((u0 + u1) * 0.5, BARDA + 0.1, -0.35), Vector3(u1 - u0, 0.2, 0.95), "liso", C.lightened(0.08), 2.0)
				if acceso:
					_portada(k, largo * 0.5)
			)
	_capilla(k, Vector3(-26.0, 0, 0))
	if k.lejos:
		return
	_tumbas(k, hs)
	# fuente de piedra en forma de estrella y obelisco (sección francesa)
	var f := Vector3(-70.0, 0, 0)
	var estrella := PackedVector2Array()
	for i in 10:
		estrella.append(Vector2.from_angle(TAU * i / 10.0) * (4.5 if i % 2 == 0 else 2.4))
	k.con(Transform3D(Basis.IDENTITY, f), func() -> void:
		k.prisma(estrella, -0.5, 0.6, "sillar", C, 1.5)
		k.tapa_plana(Geometry2D.offset_polygon(estrella, -0.4)[0], 0.5, "agua", Color(1, 1, 1), 2.0)
		k.cilindro(Vector3.ZERO, 0.5, 0.35, 0.6, 2.2, 8, "sillar", C, 1.0)
	)
	k.col_cilindro(f, 3.5, 0.7)
	var o := Vector3(-60.0, 0, -40.0)
	k.caja(o + Vector3(0, 0.8, 0), Vector3(3.0, 1.6, 3.0), "sillar", C, 1.5)
	k.cilindro(o + Vector3(0, 1.6, 0), 0.9, 0.5, 0.0, 9.0, 4, "liso", C.lightened(0.05), 2.0, false, 45.0)
	k.cilindro(o + Vector3(0, 10.6, 0), 0.5, 0.0, 0.0, 1.0, 4, "liso", C.lightened(0.05), 1.0, false, 45.0)
	k.col_caja(o + Vector3(0, 3.0, 0), Vector3(3.0, 6.0, 3.0))


## Portada de acceso en el marco del borde (mira a +z = afuera): pilares,
## arco, reja de hierro con calaveritas y huesos cruzados, murales a los lados.
func _portada(k: KitMonumento, u: float) -> void:
	for s: float in [-1.0, 1.0]:
		k.caja(Vector3(u + s * 5.0, 3.5, 0.0), Vector3(2.0, 7.0, 1.4), "sillar", C, 2.0)
		k.col_caja(Vector3(u + s * 5.0, 3.5, 0.0), Vector3(2.0, 7.0, 1.4))
		k.caja(Vector3(u + s * 5.0, 7.3, 0.0), Vector3(2.4, 0.6, 1.8), "liso", C.lightened(0.06), 1.0)
		if not k.lejos:
			# murales en los muros de la entrada
			k.caja(Vector3(u + s * 10.0, 2.2, 0.05), Vector3(7.0, 3.2, 0.1), "mosaico", Color(1, 1, 1), 3.5)
	var arco := k.perfil_arcos(8.0, 9.0, [[0.0, 7.4, 4.4]])
	k.extruir(arco, Transform3D(Basis.IDENTITY, Vector3(u, 0, -0.5)), 1.0, "sillar", C.lightened(0.03), 2.0)
	k.fronton(Vector3(u, 9.0, 0.0), 0.0, 9.0, 1.8, 1.2, "liso", C.lightened(0.06))
	TemploColonial.cruz(k, Vector3(u, 10.8, 0.0), 1.4)
	if k.lejos:
		return
	TemploColonial.reja(k, Vector3(u - 3.6, 0, 0.3), Vector3(u + 3.6, 0, 0.3), 0.0, 4.0, 0.22)
	# calaveritas y huesos cruzados en la reja
	for i in 3:
		var p := Vector3(u - 2.4 + 2.4 * i, 3.2, 0.35)
		k.esfera(p, 0.28, 6, "liso", Color(0.12, 0.12, 0.12))
		for s: float in [-1.0, 1.0]:
			k.barra(p + Vector3(-0.45, -0.75 * s - 0.1, 0), p + Vector3(0.45, 0.75 * s - 0.1, 0), 0.06, 3, "metal", Color(0.12, 0.12, 0.12))


## Capilla del panteón detrás del acceso: nave con fachada a +x y cupulín.
func _capilla(k: KitMonumento, c: Vector3) -> void:
	k.con(KitMonumento.giro_y(-90.0, c), func() -> void:
		TemploColonial.nave(k, 9.0, 20.0, 10.0, C, 0.0)
		k.caja(Vector3(0, 6.0, -10.4), Vector3(10.0, 12.0, 1.0), "sillar", C.lightened(0.03), 2.5)
		k.col_caja(Vector3(0, 6.0, -10.4), Vector3(10.0, 12.0, 1.0))
		k.fronton(Vector3(0, 12.0, -10.4), 180.0, 10.0, 2.4, 1.0, "liso", C.lightened(0.06))
		TemploColonial.cruz(k, Vector3(0, 14.4, -10.4), 1.4)
		TemploColonial.cupula(k, Vector3(0, 10.0, 5.0), 3.0, 2.0, "cupula", C)
		if not k.lejos:
			k.vano(Vector3(0, 2.6, -10.92), Vector3.FORWARD, 2.4, 4.6, "puerta", C)
			k.vano(Vector3(0, 8.6, -10.92), Vector3.FORWARD, 2.0, 2.4, "ventana_arco", C)
	)


func _tumbas(k: KitMonumento, hs: Array) -> void:
	var x := -150.0
	while x < -8.0:
		var z := -130.0
		while z < 130.0:
			var p := Vector2(x, z)
			z += 5.0
			var dentro := false
			for pol: PackedVector2Array in hs:
				if Geometry2D.is_point_in_polygon(p, pol):
					dentro = true
			if not dentro or absf(p.y) < 4.0 or p.distance_to(Vector2(-26, 0)) < 16.0 or p.distance_to(Vector2(-70, 0)) < 8.0 \
					or p.distance_to(Vector2(-60, -40)) < 5.0:
				continue
			var h := absi(hash(Vector2i(int(x), int(p.y)))) % 100
			var lejano := p.length() > 110.0
			if lejano and h > 10:
				continue
			if h < 12:
				k.cilindro(Vector3(p.x, 0, p.y), 0.4, 0.3, 0.0, 4.5, 5, "liso", Color(0.38, 0.3, 0.22), 1.0, false)
				k.esfera(Vector3(p.x, 6.4, p.y), 3.4, 7, "pasto", Color(0.42, 0.56, 0.32))
				k.col_cilindro(Vector3(p.x, 0, p.y), 0.45, 4.5)
			elif h < 20:
				# mausoleo neoclásico
				k.caja(Vector3(p.x, 1.6, p.y), Vector3(2.6, 3.2, 3.2), "sillar", C.lightened(0.04), 1.5)
				k.fronton(Vector3(p.x, 3.2, p.y + 1.5), 0.0, 2.8, 1.0, 0.3, "liso", C.lightened(0.1))
				for s: float in [-1.0, 1.0]:
					k.cilindro(Vector3(p.x + s * 1.0, 0, p.y + 1.75), 0.16, 0.16, 0.0, 3.2, 6, "liso", C.lightened(0.1), 1.0, false)
				k.vano(Vector3(p.x, 1.2, p.y + 1.62), Vector3.BACK, 1.0, 2.0, "puerta", C)
				k.col_caja(Vector3(p.x, 1.6, p.y), Vector3(2.6, 3.2, 3.2))
			elif h < 72:
				var tono := C.darkened(0.04 * (h % 5))
				k.caja(Vector3(p.x, 0.25, p.y), Vector3(1.0, 0.5, 2.1), "sillar", tono, 1.0)
				k.caja(Vector3(p.x, 0.8, p.y - 0.95), Vector3(0.9, 1.1, 0.18), "liso", tono.lightened(0.06), 1.0)
				if h % 3 == 0:
					TemploColonial.cruz(k, Vector3(p.x, 1.35, p.y - 0.95), 0.7)
				k.col_caja(Vector3(p.x, 0.4, p.y), Vector3(1.0, 0.8, 2.1))
		x += 4.5
