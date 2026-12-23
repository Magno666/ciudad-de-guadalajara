extends RefCounted
## Plaza de la Liberación ("Plaza de las Dos Copas", 1952; Ignacio Díaz
## Morales), entre la Catedral (poniente) y el Teatro Degollado (oriente).
## Plaza OSM relation 19722620: en coordenadas locales (rot = 1.7) el cuerpo
## principal va de x -61.5 a 61.5 y z -21 a 21 (~123 × 42 m), con una
## prolongación hacia el Degollado (x 61.5..85, z -10..10).
## Es una PLAZA: sin edificio. Lo que se modela:
##   - piso de cantera (losa delgada) en la huella de la plaza;
##   - las dos fuentes en forma de copa sobre el eje oriente–poniente (tazón
##     ancho y bajo con chorros, dentro de un estanque de borde bajo);
##   - el monumento a Hidalgo (bronce, ~4 m, rompiendo las cadenas) al norte;
##   - el asta bandera, jardineras con tabachines y bancas.
## Posición de las fuentes, medidas del estanque y de las jardineras: aproximadas.

const PISO := Color(0.8, 0.74, 0.64)
const C := KitMonumento.CANTERA
const AGUA := Color(0.45, 0.62, 0.72)
const VERDE := Color(0.32, 0.5, 0.25)
const TABACHIN := Color(0.85, 0.3, 0.15)
const FUENTES_X := [-31.0, 31.0]


func construir(k: KitMonumento) -> void:
	# piso de la plaza (losa de cantera; zócalo por si el terreno baja)
	var pol := PackedVector2Array([Vector2(-61.5, -21.0), Vector2(61.5, -21.0), Vector2(61.5, -10.0), Vector2(85.0, -10.0),
		Vector2(85.0, 10.0), Vector2(61.5, 10.0), Vector2(61.5, 21.5), Vector2(-61.5, 21.5)])
	k.prisma(pol, -1.2, 0.06, "piso", PISO, 4.0)
	for x: float in FUENTES_X:
		_fuente(k, Vector3(x, 0.06, 0.0))
	_hidalgo(k, Vector3(0.0, 0.06, -14.0))
	_asta(k, Vector3(74.0, 0.06, 0.0))
	if k.lejos:
		return
	# franja central de cantera más oscura que une las fuentes (eje)
	k.tapa_plana(KitMonumento.rect(-58.0, -2.5, 58.0, 2.5), 0.08, "piso", PISO.darkened(0.12), 3.0)
	# jardineras con tabachines a lo largo de los lados norte y sur
	for z: float in [-17.5, 17.5]:
		for x: float in [-50.0, -12.0, 12.0, 50.0]:
			if z < 0.0 and absf(x) < 13.0:
				continue  # deja libre el frente del monumento a Hidalgo
			_jardinera(k, Vector3(x, 0.06, z), 16.0, 4.0)
	# bancas de metal frente a las jardineras
	for z: float in [-14.6, 14.6]:
		for x: float in [-56.0, -44.0, -18.0, -6.0, 6.0, 18.0, 44.0, 56.0]:
			if z < 0.0 and absf(x) < 13.0:
				continue
			_banca(k, Vector3(x, 0.06, z), 0.0 if z > 0.0 else 180.0)


## Fuente "copa": estanque redondo de borde bajo, fuste y tazón ancho con
## chorro al centro y chorritos alrededor.
func _fuente(k: KitMonumento, c: Vector3) -> void:
	var r := 9.0
	k.con(Transform3D(Basis.IDENTITY, c), func() -> void:
		# borde del estanque (anillo) y agua
		k.torno([Vector2(r, 0.0), Vector2(r, 0.6), Vector2(r - 0.7, 0.6), Vector2(r - 0.7, 0.35)], k.lados(28), "sillar", C, 2.0)
		k.torno([Vector2(r - 0.7, 0.35), Vector2(0.0, 0.35)], k.lados(28), "agua", AGUA, 4.0)
		# fuste y tazón
		k.torno([Vector2(1.4, 0.35), Vector2(1.1, 0.8), Vector2(0.6, 1.2), Vector2(0.55, 2.4), Vector2(0.9, 2.7)], k.lados(12), "sillar", C, 2.0)
		k.torno([Vector2(0.9, 2.7), Vector2(2.6, 3.1), Vector2(4.2, 3.7), Vector2(4.5, 4.0), Vector2(4.2, 4.05)], k.lados(24), "sillar", C.lightened(0.04), 2.0)
		k.torno([Vector2(4.2, 3.9), Vector2(0.0, 3.9)], k.lados(24), "agua", AGUA, 4.0)
		# chorro central
		k.torno([Vector2(0.35, 3.9), Vector2(0.18, 6.5), Vector2(0.0, 7.4)], k.lados(8), "agua", AGUA.lightened(0.3), 2.0)
	)
	k.col_cilindro(c, r, 0.6)
	k.col_cilindro(c, 1.4, 4.0)
	if k.lejos:
		return
	# chorritos alrededor del estanque: conos bajos de espuma (antes eran barras
	# inclinadas de 2 m hasta el tazón y de cerca parecían postes azules)
	for i in 12:
		var a := TAU * i / 12.0
		var p := c + Vector3(cos(a) * (r - 1.8), 0.35, sin(a) * (r - 1.8))
		k.cilindro(p, 0.12, 0.03, 0.0, 0.9, 5, "liso", Color(0.9, 0.95, 1.0), 1.0, false)


## Monumento a Miguel Hidalgo: pedestal de cantera y figura de bronce con los
## brazos abiertos rompiendo las cadenas, de frente al sur (hacia la plaza).
func _hidalgo(k: KitMonumento, c: Vector3) -> void:
	k.caja(c + Vector3(0, 0.3, 0), Vector3(6.0, 0.6, 6.0), "sillar", C, 2.0)
	k.caja(c + Vector3(0, 0.9, 0), Vector3(4.6, 0.6, 4.6), "sillar", C, 2.0)
	k.caja(c + Vector3(0, 2.6, 0), Vector3(2.8, 2.8, 2.8), "liso", C.lightened(0.05), 2.0)
	k.caja(c + Vector3(0, 4.15, 0), Vector3(3.3, 0.3, 3.3), "liso", C.lightened(0.05), 2.0)
	k.col_caja(c + Vector3(0, 2.15, 0), Vector3(4.6, 4.3, 4.6))
	if k.lejos:
		k.caja(c + Vector3(0, 6.3, 0), Vector3(1.2, 4.0, 0.8), "bronce", KitMonumento.BRONCE_OSCURO, 2.0)
		return
	var base := c + Vector3(0, 4.3, 0)
	# Hidalgo de 4 m (en.wikipedia), sotana y brazos en alto rompiendo las cadenas
	Estatua.figura(k, base, 0.0, {"alto": 4.0, "atuendo": "sotana", "gesto": "brazos_abiertos", "pelo": "calvo",
		"capa": true, "color": KitMonumento.BRONCE_OSCURO, "robusto": 0.4})
	var s := 4.0 / 1.8
	for lado: float in [-1.0, 1.0]:
		var eslabon := base + Vector3(0.72 * lado, 1.8, 0.18) * s
		for j in 4:
			var sig := eslabon + Vector3(0.1 * lado, -0.22, 0.05)
			k.barra(eslabon, sig, 0.04, 4, "metal", Color(0.22, 0.22, 0.22))
			eslabon = sig
	# placa
	k.vano(c + Vector3(0, 2.6, 1.4), Vector3.BACK, 1.6, 1.0, "bronce", KitMonumento.BRONCE)


## Asta bandera monumental con su base.
func _asta(k: KitMonumento, c: Vector3) -> void:
	k.cilindro(c, 2.2, 2.0, 0.0, 0.8, 8, "sillar", C, 2.0)
	k.cilindro(c + Vector3(0, 0.8, 0), 0.35, 0.18, 0.0, 30.0, 8, "metal", Color(0.75, 0.75, 0.75), 4.0, true)
	k.col_cilindro(c, 2.2, 0.8)
	k.col_cilindro(c, 0.4, 30.0)


func _jardinera(k: KitMonumento, c: Vector3, largo: float, ancho: float) -> void:
	k.caja(c + Vector3(0, 0.25, 0), Vector3(largo, 0.5, ancho), "sillar", C, 2.0)
	k.tapa_plana(KitMonumento.rect(c.x - largo * 0.5 + 0.3, c.z - ancho * 0.5 + 0.3, c.x + largo * 0.5 - 0.3, c.z + ancho * 0.5 - 0.3),
		0.52, "pasto", VERDE, 2.0)
	k.col_caja(c + Vector3(0, 0.25, 0), Vector3(largo, 0.5, ancho))
	# tabachines (copa rojo-naranja) y setos
	for i in 2:
		var p := c + Vector3((i - 0.5) * largo * 0.5, 0.5, 0)
		k.cilindro(p, 0.18, 0.14, 0.0, 2.6, 5, "liso", Color(0.4, 0.32, 0.24), 1.0, false)
		k.con(Transform3D(Basis.IDENTITY, p + Vector3(0, 2.4, 0)), func() -> void:
			k.torno([Vector2(0.3, 0.0), Vector2(2.6, 0.5), Vector2(2.9, 1.2), Vector2(2.0, 1.9), Vector2(0.0, 2.2)], 7, "liso",
				TABACHIN if i == 0 else VERDE.lightened(0.1), 2.0, 0.0, false)
		)
		k.col_cilindro(p, 0.25, 2.6)


func _banca(k: KitMonumento, c: Vector3, giro: float) -> void:
	k.con(KitMonumento.giro_y(giro, c), func() -> void:
		var m := Color(0.22, 0.24, 0.22)
		k.caja(Vector3(0, 0.45, 0), Vector3(2.2, 0.08, 0.5), "metal", m, 1.0)
		k.caja(Vector3(0, 0.75, 0.24), Vector3(2.2, 0.5, 0.06), "metal", m, 1.0)
		for x: float in [-0.95, 0.95]:
			k.caja(Vector3(x, 0.22, 0), Vector3(0.08, 0.44, 0.5), "metal", m, 1.0)
	)
