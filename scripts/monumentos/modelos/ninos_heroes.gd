extends RefCounted
## Monumento a los Niños Héroes (glorieta de Av. Chapultepec y Niños Héroes).
## 1951, arq. Vicente Mendiola, escultor Juan Fernando Olaguíbel (en.wikipedia
## «Monumento a los Niños Héroes (Guadalajara)»): columna de cantera (la fuente
## dice 50 m; aquí ~44 m más la figura) rematada por La Patria, figura femenina
## de cantera rosa con túnica larga y una guirnalda en las manos, con el escudo
## nacional a sus pies; al pie, el grupo de bronce de los seis cadetes con la
## leyenda «Murieron por la patria». Las poses de cada cadete no están
## descritas en las fuentes: van variadas (deducido). Huella OSM way 284667654.

const C := KitMonumento.CANTERA_GRIS
const ROSA := Color(0.86, 0.66, 0.6)


func construir(k: KitMonumento) -> void:
	k.torno([Vector2(9.0, -0.5), Vector2(9.0, 0.6), Vector2(7.0, 0.6), Vector2(7.0, 1.4), Vector2(5.2, 1.4),
		Vector2(5.2, 2.2), Vector2(0.0, 2.2)], k.lados(24), "sillar", C, 2.0, 0.0, false)
	k.caja(Vector3(0, 4.4, 0), Vector3(6.0, 4.4, 6.0), "sillar", C, 2.0)
	k.caja(Vector3(0, 6.9, 0), Vector3(6.8, 0.6, 6.8), "liso", C.lightened(0.05), 2.0)
	k.col_caja(Vector3(0, 3.6, 0), Vector3(6.0, 7.2, 6.0))
	k.col_cilindro(Vector3.ZERO, 7.0, 1.4)
	# columna con éntasis y capitel
	k.torno([Vector2(1.9, 7.2), Vector2(1.6, 8.0), Vector2(1.5, 24.0), Vector2(1.3, 43.0), Vector2(1.9, 43.6),
		Vector2(1.9, 44.4), Vector2(0.0, 44.4)], k.lados(16), "liso", C.lightened(0.05), 3.0, 0.0, true)
	# escudo nacional al pie de La Patria (águila sobre el nopal, estilizado)
	k.caja(Vector3(0, 44.9, 0.9), Vector3(1.4, 1.0, 0.3), "liso", ROSA.darkened(0.08), 1.0)
	# La Patria (cantera rosa), mirando al sur, con la guirnalda al frente
	if k.lejos:
		k.cilindro(Vector3(0, 44.4, 0), 0.9, 0.4, 0.0, 5.2, 6, "liso", ROSA, 2.0)
		return
	Estatua.figura(k, Vector3(0, 44.4, 0), 0.0, {"alto": 5.4, "atuendo": "vestido", "gesto": "dirige", "pelo": "largo",
		"casilla": "liso", "color": ROSA, "capa": true})
	var s := 5.4 / 1.8
	var guirnalda: Array = []
	var radios: Array = []
	for i in 17:
		var a := TAU * i / 16.0
		guirnalda.append(Vector3(cos(a) * 0.5 * s, 44.4 + 1.32 * s + sin(a) * 0.16 * s, 0.48 * s + sin(a) * 0.1 * s))
		radios.append(0.06 * s)
	k.tubo(guirnalda, radios, 5, "liso", ROSA.darkened(0.1), 1.0)
	# los seis cadetes de bronce alrededor del dado, mirando hacia afuera
	var gestos := ["bandera", "espada", "brazo_extendido", "mano_pecho", "espada", ""]
	for i in 6:
		var a := TAU * i / 6.0
		var p := Vector3(cos(a) * 4.5, 2.2, sin(a) * 4.5)
		Estatua.figura(k, p, rad_to_deg(atan2(cos(a), sin(a))), {"alto": 2.3, "atuendo": "uniforme_militar",
			"gesto": gestos[i], "tocado": "kepi", "pelo": "corto", "robusto": 0.0, "color": KitMonumento.BRONCE_OSCURO})
	for d: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
		k.vano(d * 3.0 + Vector3(0, 4.4, 0), d, 3.6, 2.0, "bronce", KitMonumento.BRONCE_OSCURO)
	k.texto(Vector3(0, 5.85, 3.0), Vector3.BACK, "MURIERON POR LA PATRIA", 0.26, Color(0.75, 0.62, 0.3))
