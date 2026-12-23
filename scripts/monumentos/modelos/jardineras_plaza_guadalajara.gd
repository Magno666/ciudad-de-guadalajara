extends RefCounted
## Plaza Guadalajara (antes de los Laureles), al poniente de la Catedral: piso,
## jardineras-banca con un árbol y las dos cubiertas de vidrio de los accesos a
## la plaza comercial de abajo (OSM way 1250498173, rehabilitada 2020–2021).
## La fuente es otro monumento (fuente_plaza_guadalajara).
##
## Evidencia (revisada 2026-12-20; NO se copian fotos al juego):
##   - Piso: toda la plaza pavimentada de cantera gris clara (fotos 2021+ y
##     tomas con dron de Wikimedia Commons, Category:Plaza_Guadalajara: «Plaza
##     Guadalajara, GDL JAL.jpg», «Guadalajara, Jalisco, Mexico (2021) - 072.jpg»,
##     «Sobrevuelo nocturno con dron del Centro Histórico de Guadalajara 05/06»).
##     En el juego salía de pasto (OSM la tiene como leisure=park).
##   - Jardineras: maceta de concreto/cantera gris con su árbol (magnolias
##     jóvenes desde 2021: El Heraldo, 2021-02-24, «31 árboles, algunos Magnolia
##     pugana»; Informador 2020: «sustitución del arbolado», «restauración de
##     bancas y jardineras»), sobre un escalón ancho a altura de asiento donde la
##     gente se sienta. Unas redondas y otras cuadradas (fotos de 2021 y 2023).
##   - Acomodo: los 22 árboles de OSM (natural=tree, n11623890633…654) en
##     retícula de ~9 m alrededor de la fuente, + la hilera de árboles grandes a
##     lo largo del portal poniente (se ve en las tomas con dron; posiciones
##     aproximadas, ~7 m entre sí).
##   - Cubiertas: OSM ways 1250582124/1250582125 (building=roof, layer=1): en el
##     mapa salían como dos casas de 2 pisos con tiendas; son cubiertas de vidrio
##     de las escaleras de la plaza comercial subterránea (tomas con dron).
## Aproximado: diámetros (~3 m el asiento, ~1.9 m la maceta), qué jardineras son
## cuadradas (aquí las de la mitad norte), alto de los árboles.

const PISO := Color(0.68, 0.66, 0.62)
const GRIS := Color(0.74, 0.72, 0.68)
const VIDRIO := Color(0.75, 0.85, 0.9)
const METAL := Color(0.25, 0.27, 0.28)

## Ancla (-100, -9) real, rot 0: coordenadas locales = reales − ancla.
const PLAZA := [Vector2(-36.18, -40.96), Vector2(-33.69, 45.35), Vector2(37.04, 42.15), Vector2(36.94, 40.58),
	Vector2(32.33, -45.75), Vector2(29.46, -45.61), Vector2(17.38, -44.43), Vector2(13.95, -41.08),
	Vector2(-20.34, -39.25), Vector2(-22.37, -41.60), Vector2(-30.12, -41.45)]
## Árboles de OSM (natural=tree) en la plaza.
const ARBOLES_OSM := [Vector2(24.8, -34.5), Vector2(16.0, -34.1), Vector2(0.9, -33.4), Vector2(-7.0, -33.1),
	Vector2(-15.7, -32.7), Vector2(25.2, -25.4), Vector2(-6.5, -24.0), Vector2(-15.3, -23.6), Vector2(27.2, -7.5),
	Vector2(-6.1, -6.1), Vector2(27.6, 1.6), Vector2(18.9, 2.0), Vector2(3.1, 2.6), Vector2(-5.7, 3.0),
	Vector2(28.1, 10.7), Vector2(19.4, 11.1), Vector2(3.3, 11.4), Vector2(-5.4, 11.8), Vector2(28.5, 19.8),
	Vector2(19.8, 20.2), Vector2(3.8, 20.5), Vector2(-5.0, 20.9)]
## Hilera junto al portal poniente (aproximada, de las tomas con dron).
const HILERA_PONIENTE := [-29.0, -22.0, -15.0, -5.0, 6.0, 17.0, 28.0]
const X_HILERA := -28.0
const CUBIERTAS := [
	[Vector2(13.70, 26.66), Vector2(27.54, 26.36), Vector2(27.78, 37.38), Vector2(13.94, 37.68)],
	[Vector2(-7.86, 27.49), Vector2(4.74, 27.13), Vector2(5.05, 39.21), Vector2(-7.42, 39.33)]]


func construir(k: KitMonumento) -> void:
	# piso de cantera (losa delgada; zócalo por si el terreno baja)
	k.prisma(PackedVector2Array(PLAZA), -1.2, 0.08, "piso", PISO, 3.0)
	if not k.lejos:  # de lejos (> lod_m) no se distinguen: solo piso y cubiertas
		_jardineras(k, [])
	for c in CUBIERTAS:
		_cubierta(k, PackedVector2Array(c))


func piezas() -> Array:
	var arboles := []
	_jardineras(KitMonumento.new(false), arboles)
	return [Jardinera.pieza_arboles(arboles, 300.0)]


func _jardineras(k: KitMonumento, arboles: Array) -> void:
	for p: Vector2 in ARBOLES_OSM:
		var cuadrada := p.y < -20.0
		Jardinera.poner(k, Vector3(p.x, 0.08, p.y), {"r": 1.45 if cuadrada else 1.5, "lados": 4 if cuadrada else 0,
			"maceta_r": 0.95, "maceta_alto": 0.9, "alto": 0.45, "col": GRIS, "arbol_alto": 5.5, "copa": 0.55}, arboles)
	for z: float in HILERA_PONIENTE:
		Jardinera.poner(k, Vector3(X_HILERA, 0.08, z), {"r": 1.6, "lados": 0, "maceta_r": 1.05, "maceta_alto": 0.9,
			"alto": 0.45, "col": GRIS, "arbol_alto": 8.0, "copa": 0.8}, arboles)


## Cubierta de vidrio a dos aguas sobre la escalera de la plaza comercial:
## murete de cantera, marcos de metal y vidrio; colisión de caja.
func _cubierta(k: KitMonumento, pol: PackedVector2Array) -> void:
	var c := Vector2.ZERO
	for p in pol:
		c += p
	c /= pol.size()
	var eje := pol[1] - pol[0]
	var largo := eje.length()
	var ancho := pol[0].distance_to(pol[3])
	var giro := -rad_to_deg(atan2(eje.y, eje.x))
	k.con(KitMonumento.giro_y(giro, Vector3(c.x, 0.08, c.y)), func() -> void:
		k.caja(Vector3(0, 0.35, 0), Vector3(largo, 0.7, ancho), "sillar", GRIS, 1.5, false, "liso")
		var alto_muro := 2.4
		var cumbre := 4.0
		# vidrio de los lados largos y de los testeros (perfil a dos aguas)
		for s: float in [-1.0, 1.0]:
			k.panel(Vector3(-largo * 0.5, 0, s * ancho * 0.5), Vector3(largo * 0.5, 0, s * ancho * 0.5), 0.7, alto_muro,
				Vector3(0, 0, s), "vidrio", VIDRIO, 2.0)
			var perfil := PackedVector2Array([Vector2(-ancho * 0.5, 0.7), Vector2(ancho * 0.5, 0.7),
				Vector2(ancho * 0.5, alto_muro), Vector2(0, cumbre), Vector2(-ancho * 0.5, alto_muro)])
			k.extruir(perfil, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(s * largo * 0.5 - (0.03 if s > 0 else 0.0), 0, 0)),
				0.03, "vidrio", VIDRIO, 2.0)
		for s: float in [-1.0, 1.0]:
			var a := Vector3(-largo * 0.5, alto_muro, s * ancho * 0.5)
			var b := Vector3(largo * 0.5, alto_muro, s * ancho * 0.5)
			var cb := Vector3(largo * 0.5, cumbre, 0)
			var ca := Vector3(-largo * 0.5, cumbre, 0)
			var n := Vector3(0, ancho * 0.5, s * (cumbre - alto_muro)).normalized()
			k.quad(a, b, cb, ca, n, Vector2(0, 0), Vector2(largo / 2.0, 0), Vector2(largo / 2.0, 1), Vector2(0, 1),
				k.casilla("vidrio"), VIDRIO)
		# marcos de metal
		for i in int(largo / 2.0) + 1:
			var x := -largo * 0.5 + largo * i / int(largo / 2.0)
			for s: float in [-1.0, 1.0]:
				k.barra(Vector3(x, 0.7, s * ancho * 0.5), Vector3(x, alto_muro, s * ancho * 0.5), 0.05, 4, "metal", METAL)
				k.barra(Vector3(x, alto_muro, s * ancho * 0.5), Vector3(x, cumbre, 0), 0.05, 4, "metal", METAL)
		k.barra(Vector3(-largo * 0.5, cumbre, 0), Vector3(largo * 0.5, cumbre, 0), 0.07, 4, "metal", METAL)
		k.col_caja(Vector3(0, cumbre * 0.5, 0), Vector3(largo, cumbre, ancho))
	)
