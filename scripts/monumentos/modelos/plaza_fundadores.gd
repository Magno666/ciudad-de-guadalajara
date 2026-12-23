extends RefCounted
## Plaza Fundadores, a espaldas del Teatro Degollado (es.wikipedia «Plaza
## Fundadores (Guadalajara)»).
##  - Friso de los Fundadores: alto relieve de bronce de Rafael Zamarripa
##    (1982), ~21 × 3 m, sobre un zócalo de cantera en el muro oriente del
##    teatro, mirando a la plaza (OSM way 1250555391). Al pie, una fuente larga
##    con una hilera de chorros verticales y franja de azulejo azul.
##    Escenas (vistas en fotos de Commons; NINGUNA fuente identifica figura por
##    figura, así que el orden es aproximado): figura sentada y mujer de pie;
##    soldados con lanzas y estandartes; un jinete con bandera; una mujer de
##    manto y un fraile arrodillado; al centro el tronco alto de un árbol que
##    sale por arriba del friso con estandartes; un cañón, un niño, perros y
##    otro jinete. Las figuras van en medio bulto (aplanadas contra el fondo).
##  - Estatuas de bronce de Beatriz Hernández y Miguel de Ibarra (lado sur) y
##    de Francisco Tenamaxtle (2021), en sus puntos de OSM. Sus posturas NO están
##    documentadas: van aproximadas (vestido largo; conquistador con morrión;
##    caxcán con lanza y penacho).
## Local: x = 0 es el paño del muro del teatro; +x = oriente (la plaza).

const BR := Color(0.44, 0.37, 0.25)
const BR_FONDO := Color(0.36, 0.3, 0.21)
const C := KitMonumento.CANTERA
const LARGO := 21.0
const ZOC := 1.5  # alto del zócalo
const ALTO := 3.0  # alto del relieve
const PLANO := 0.45  # cuánto bulto les queda a las figuras (0..1)
## Estatuas: [id de placa, posición local, giro, parámetros de Estatua]
const ESTATUAS := [
	["fundadores_beatriz_hernandez", Vector3(5.2, 0, 33.2), 180.0,
		{"atuendo": "vestido", "gesto": "brazo_extendido", "pelo": "chongo", "capa": true}],
	["fundadores_miguel_de_ibarra", Vector3(25.0, 0, 44.2), 180.0,
		{"atuendo": "tunica", "gesto": "espada", "pelo": "corto", "barba": "barba", "tocado": "morrion", "capa": true}],
	["fundadores_tenamaxtle", Vector3(45.9, 0, -4.4), -90.0,
		{"atuendo": "taparrabo", "gesto": "lanza", "pelo": "largo", "tocado": "penacho", "robusto": 0.5}],
]


func construir(k: KitMonumento) -> void:
	# zócalo de cantera y fondo de bronce del relieve
	k.caja(Vector3(0.45, ZOC * 0.5, 0), Vector3(0.9, ZOC, LARGO + 1.0), "sillar", C, 1.5)
	k.caja(Vector3(0.5, ZOC + 0.08, 0), Vector3(1.0, 0.16, LARGO + 1.2), "liso", C.lightened(0.05), 1.5)
	k.caja(Vector3(0.12, ZOC + ALTO * 0.5, 0), Vector3(0.24, ALTO, LARGO), "bronce", BR_FONDO, 1.5)
	# banda de bronce (nombres de los fundadores; el texto no se transcribe)
	k.caja(Vector3(0.93, ZOC - 0.35, 0), Vector3(0.04, 0.4, LARGO - 1.0), "bronce", BR, 1.0)
	# fuente larga al pie: pretil con azulejo azul y chorros verticales
	var pol := KitMonumento.rect(0.9, -LARGO * 0.5 - 1.5, 2.9, LARGO * 0.5 + 1.5)
	k.prisma(pol, -0.3, 0.38, "agua", Color.WHITE, 4.0)
	k.caja(Vector3(3.05, 0.3, 0), Vector3(0.3, 0.6, LARGO + 3.3), "sillar", C, 1.5)
	k.caja(Vector3(3.21, 0.3, 0), Vector3(0.02, 0.22, LARGO + 3.0), "azulejo_azul", Color.WHITE, 1.0)
	for sz: float in [-1.0, 1.0]:
		k.caja(Vector3(1.9, 0.3, sz * (LARGO * 0.5 + 1.65)), Vector3(2.6, 0.6, 0.3), "sillar", C, 1.5)
	k.col_caja(Vector3(1.6, 0.4, 0), Vector3(3.3, 0.8, LARGO + 3.6))
	k.col_caja(Vector3(0.45, (ZOC + ALTO) * 0.5, 0), Vector3(0.9, ZOC + ALTO, LARGO + 1.0))
	if not k.lejos:
		var n := 24
		for i in n:
			var z := -LARGO * 0.5 + (i + 0.5) * LARGO / n
			k.barra(Vector3(1.15, 0.35, z), Vector3(1.15, 1.35, z), 0.03, 3, "agua", Color.WHITE)
	# árbol central que sobresale del friso, con estandartes
	k.cilindro(Vector3(0.45, ZOC, 0), 0.28, 0.18, 0.0, ALTO + 2.2, 7, "bronce", BR, 1.0)
	for sz: float in [-1.0, 1.0]:
		k.barra(Vector3(0.5, ZOC + ALTO + 1.2, 0), Vector3(0.5, ZOC + ALTO + 2.0, 0.9 * sz), 0.03, 3, "bronce", BR)
		k.caja(Vector3(0.5, ZOC + ALTO + 1.6, 1.15 * sz), Vector3(0.04, 0.7, 0.55), "bronce", BR.lightened(0.08), 0.5)
	# estatuas de la plaza: pedestal (siempre) y figura (de cerca)
	for e: Array in ESTATUAS:
		var r := Estatua.pedestal(k, e[1], e[2], {"alto": 1.5, "ancho": 1.1})
		var p: Dictionary = {"alto": 2.2, "color": BR}
		p.merge(e[3], true)
		Estatua.figura(k, (e[1] as Vector3) + Vector3(0, r[0], 0), e[2], p)
	# placa del friso: estela al pie, lado norte de la fuente
	k.caja(Vector3(3.6, 0.55, -LARGO * 0.5 - 2.2), Vector3(0.5, 1.1, 0.9), "sillar", C, 1.0)
	k.caja(Vector3(3.86, 0.75, -LARGO * 0.5 - 2.2), Vector3(0.03, 0.42, 0.62), "bronce", Estatua.BRONCE_CLARO, 0.5)
	k.col_caja(Vector3(3.6, 0.55, -LARGO * 0.5 - 2.2), Vector3(0.5, 1.1, 0.9))
	if k.lejos:
		return
	_relieve(k)


## Figuras del friso, de sur (+z) a norte (-z), aplanadas contra el fondo.
func _relieve(k: KitMonumento) -> void:
	var y := ZOC + 0.16
	var aplana := Transform3D(Basis.from_scale(Vector3(PLANO, 1.0, 1.0)), Vector3(0.25, 0, 0))
	k.con(aplana, func() -> void:
		var f := func(z: float, giro: float, p: Dictionary, dx: float) -> void:
			var q := {"alto": 2.3, "color": BR}
			q.merge(p, true)
			Estatua.figura(k, Vector3(dx / PLANO, y, z), giro, q)
		# sur: figura sentada sobre una peña y mujer de pie detrás
		k.caja(Vector3(0.6 / PLANO, y + 0.25, 9.6), Vector3(0.8, 0.5, 0.9), "bronce", BR, 0.5)
		f.call(9.6, 60.0, {"pose": "sentado_borde", "atuendo": "vestido", "gesto": "manos_juntas", "pelo": "largo"}, 0.6)
		f.call(8.5, 90.0, {"atuendo": "vestido", "gesto": "brazo_extendido", "capa": true}, 0.6)
		# soldados con lanzas y estandarte
		f.call(7.1, 75.0, {"atuendo": "tunica", "gesto": "lanza", "tocado": "morrion", "barba": "barba"}, 0.6)
		f.call(6.2, 100.0, {"atuendo": "tunica", "gesto": "bandera", "tocado": "morrion"}, 0.4)
		f.call(5.3, 80.0, {"atuendo": "tunica", "gesto": "lanza", "tocado": "morrion", "capa": true}, 0.6)
		# jinete con bandera (de perfil, hacia el norte)
		Animal.caballo(k, Vector3(0.7 / PLANO, y, 3.3), 180.0, {"alto": 1.7, "color": BR, "paso": true})
		var silla := Animal.lomo(Vector3(0.7 / PLANO, y, 3.3), 180.0, 1.7)
		Estatua.figura(k, silla - Vector3(0, 0.5 * 2.2 / 1.8, 0), 180.0,
			{"alto": 2.2, "pose": "sentado_borde", "atuendo": "tunica", "gesto": "bandera", "tocado": "morrion", "capa": true, "color": BR})
		# mujer de manto y fraile arrodillado (junto al árbol)
		f.call(1.3, 70.0, {"atuendo": "vestido", "gesto": "manos_juntas", "capa": true, "pelo": "largo"}, 0.6)
		f.call(-1.2, 110.0, {"atuendo": "habito", "gesto": "manos_juntas", "pose": "cuclillas", "pelo": "calvo"}, 0.6)
		# cañón
		k.con(Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-80)), Vector3(0.7 / PLANO, y + 0.45, -3.0)), func() -> void:
			k.cilindro(Vector3.ZERO, 0.17, 0.12, -0.6, 0.9, 7, "bronce", BR.darkened(0.1), 0.5)
		)
		for sx: float in [-1.0, 1.0]:
			k.con(Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(0.7 / PLANO + 0.25 * sx, y + 0.3, -3.0)), func() -> void:
				k.cilindro(Vector3.ZERO, 0.3, 0.3, -0.04, 0.04, 8, "bronce", BR.darkened(0.1), 0.5)
			)
		# niño y soldado; perros
		f.call(-4.3, 95.0, {"alto": 1.3, "atuendo": "tunica", "pelo": "rizado", "cabeza": 1.2}, 0.6)
		f.call(-5.2, 80.0, {"atuendo": "tunica", "gesto": "espada", "tocado": "morrion", "capa": true}, 0.6)
		Animal.leon(k, Vector3(0.75 / PLANO, y, -4.8), 180.0, {"pose": "parado", "alto": 0.55, "melena": false, "color": BR})
		Animal.leon(k, Vector3(0.75 / PLANO, y, -6.4), 160.0, {"pose": "sentado", "alto": 0.6, "melena": false, "color": BR})
		f.call(-7.0, 90.0, {"atuendo": "vestido", "gesto": "nino_brazos", "pelo": "chongo"}, 0.6)
		# segundo jinete, al norte
		Animal.caballo(k, Vector3(0.7 / PLANO, y, -9.0), 180.0, {"alto": 1.7, "color": BR})
		var silla2 := Animal.lomo(Vector3(0.7 / PLANO, y, -9.0), 180.0, 1.7)
		Estatua.figura(k, silla2 - Vector3(0, 0.5 * 2.2 / 1.8, 0), 180.0,
			{"alto": 2.2, "pose": "sentado_borde", "atuendo": "tunica", "gesto": "brazo_extendido", "tocado": "morrion", "color": BR})
	)


func placas() -> Dictionary:
	var r := {"friso_fundadores": {"pos": Vector3(3.89, 0.75, -LARGO * 0.5 - 2.2), "normal": Vector3.RIGHT}}
	for e: Array in ESTATUAS:
		var b := Basis(Vector3.UP, deg_to_rad(e[2]))
		r[e[0]] = {"pos": (e[1] as Vector3) + b * Vector3(0, 1.5 * 0.55, 1.1 * 0.5 + 0.03), "normal": b * Vector3.BACK}
	return r
