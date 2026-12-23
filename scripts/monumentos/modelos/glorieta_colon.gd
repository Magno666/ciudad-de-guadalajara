extends RefCounted
## Glorieta Colón (Av. de las Américas, López Mateos y Circunvalación Jorge
## Álvarez del Castillo, con los pasos a desnivel debajo). Monumento a
## Cristóbal Colón: estatua de bronce de pie, con la mano izquierda sobre un
## globo terráqueo, encima de un pedestal alto de cantera con placas, en medio
## de una fuente con chorros (foto pública de Wikimedia Commons, "Guadalajara
## Monumento a Colón.jpg"). Hoy es una réplica de la estatua original.
## OSM: nodo 8401060317 (el monumento) y el camellón alargado way 1343849560
## (~80 × 22 m, en "plazas_osm"). Local: la isla corre a lo largo de z;
## rot = -24 la alinea con el camellón. Medidas aproximadas (de la foto).

const PED := Color(0.84, 0.78, 0.64)
const BR := Color(0.25, 0.27, 0.23)
const BR_CLARO := Color(0.34, 0.35, 0.29)
const AGUA_CHORRO := Color(0.86, 0.93, 1.0)
const R_FUENTE := 9.5
const ALTO_PED := 6.2


func construir(k: KitMonumento) -> void:
	_fuente(k)
	_pedestal(k)
	k.con(Transform3D(Basis.IDENTITY, Vector3(0, ALTO_PED, 0)), func() -> void: _estatua(k))


func _fuente(k: KitMonumento) -> void:
	var n := k.lados(36)
	k.torno([Vector2(R_FUENTE + 0.4, -0.6), Vector2(R_FUENTE + 0.4, 0.55), Vector2(R_FUENTE + 0.25, 0.65),
		Vector2(R_FUENTE - 0.3, 0.65), Vector2(R_FUENTE - 0.3, 0.3)], n, "liso", PED.darkened(0.1), 2.0)
	k.torno([Vector2(R_FUENTE - 0.3, 0.3), Vector2(0.0, 0.3)], n, "agua", Color.WHITE, 5.0)
	k.col_cilindro(Vector3.ZERO, R_FUENTE + 0.4, 0.65)
	if k.lejos:
		return
	# chorros en círculo y otros más altos cerca del pedestal
	for i in 18:
		var a := TAU * i / 18.0
		var d := Vector3(cos(a), 0, sin(a))
		k.con(Transform3D(Basis.IDENTITY, d * (R_FUENTE - 1.3)), func() -> void:
			k.cilindro(Vector3.ZERO, 0.09, 0.03, 0.3, 3.0, 5, "liso", AGUA_CHORRO, 1.0, false)
		)
	for i in 8:
		var a := TAU * (i + 0.5) / 8.0
		var d := Vector3(cos(a), 0, sin(a))
		k.cilindro(d * 4.1, 0.13, 0.04, 0.3, 4.4, 5, "liso", AGUA_CHORRO, 1.0, false)


func _pedestal(k: KitMonumento) -> void:
	# plinto en el agua, dado alto y cornisa
	k.caja(Vector3(0, 0.15, 0), Vector3(3.6, 1.5, 3.6), "sillar", PED, 2.0)
	k.caja(Vector3(0, 1.1, 0), Vector3(3.0, 0.4, 3.0), "liso", PED.lightened(0.05), 2.0)
	k.caja(Vector3(0, 3.5, 0), Vector3(2.4, 4.4, 2.4), "sillar", PED, 1.5)
	k.caja(Vector3(0, 5.85, 0), Vector3(2.8, 0.5, 2.8), "liso", PED.lightened(0.05), 1.5)
	k.caja(Vector3(0, 6.1, 0), Vector3(2.5, 0.2, 2.5), "liso", PED, 1.5)
	k.col_caja(Vector3(0, ALTO_PED * 0.5, 0), Vector3(3.0, ALTO_PED, 3.0))
	if k.lejos:
		return
	for d: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
		# placa de bronce y letrero labrado
		k.vano(d * 1.2 + Vector3(0, 2.4, 0), d, 1.4, 0.8, "bronce", KitMonumento.BRONCE_OSCURO)
		k.vano(d * 1.2 + Vector3(0, 4.3, 0), d, 1.8, 1.2, "liso", PED.darkened(0.12))


## Colón de pie (~3.4 m), mirando a +z (al sur, hacia las Américas): manto
## largo y la mano izquierda sobre el globo (pose no confirmada por las
## fuentes; la estatua es de Juan José Méndez Hernández). Generador Estatua.
func _estatua(k: KitMonumento) -> void:
	if k.lejos:
		k.cilindro(Vector3.ZERO, 0.5, 0.3, 0.0, 3.3, 6, "bronce", BR, 1.0)
		return
	Estatua.figura(k, Vector3.ZERO, 0.0, {"alto": 3.4, "atuendo": "toga", "gesto": "globo", "pelo": "largo",
		"capa": true, "color": BR, "robusto": 0.3})
