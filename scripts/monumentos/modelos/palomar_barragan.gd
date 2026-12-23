extends RefCounted
## «El Palomar» de Luis Barragán, en la Plaza Luis Barragán (Paseo Alcalde sur,
## 16 de Septiembre con Leandro Valle y Colegiales), inaugurado en marzo de 2023
## con los planos que Barragán dejó para la entrada del fraccionamiento El
## Palomar (Tlajomulco), que nunca se construyó ahí. OSM way 1572303169
## (man_made=tower, artwork_type=sculpture, year_of_construction=2023).
## - Alto: 45 m (Expansión Obras, Arquine, El Ciudadano; Publimetro 2022 decía 40).
## - Planta (Arquine + huella OSM, que aquí se usa tal cual): dos muros paralelos
##   (norte ~11.1 × 1.6 m, sur ~11.6 × 1.25 m) unidos por un tercer muro
##   perpendicular (~1.5 × 4.5 m); el de enfrente con una abertura vertical y el
##   de en medio también con su abertura.
## - Color terracota/naranja (Expansión, Arquine); en la fachada de enfrente, del
##   lado derecho, una retícula de cuadros de apenas 3 cm de fondo con el
##   interior pintado más oscuro (Arquine: los nidos hondos del proyecto no se
##   hicieron). Vista desde la plaza (norte) la retícula queda a la derecha, al
##   poniente.
## - Al pie, una fuente alargada «como los bebederos para caballos» (Arquine) y el
##   espejo de agua de la plaza (Expansión). Las medidas de la fuente, del espejo
##   y de las aberturas son estimadas de fotos de Commons («Plaza Luis Barragán y
##   monumento "El Palomar"», 2023), no publicadas.
## Coordenadas locales: giro 1.3° (el de la huella); la fachada de enfrente mira
## al norte (-z), hacia la plaza y el Paseo Alcalde.

## Color (2026-12-20, monumentos-faltantes): naranja terracota tostado y
## saturado, mate y LISO (piezas prefabricadas de concreto, Arquine), sin juntas
## de ladrillo; albedo estimado de las fotos de Commons «Plaza Luis Barragán» y
## «Plaza Luis Barragán y monumento "El Palomar"» (2023): cara al sol ≈ (0.92,
## 0.63, 0.39), en sombra ≈ (0.53, 0.29, 0.20) → albedo ≈ (0.80, 0.45, 0.28). La
## versión anterior usaba la casilla «sillar» (juntas de ladrillo) y salía café.
const TERRACOTA := Color(0.84, 0.47, 0.28)
const TERRACOTA_SOMBRA := Color(0.74, 0.4, 0.24)
const CUADRO := Color(0.68, 0.37, 0.22)
## casilla del recubrimiento: «liso» (concreto pigmentado), uvm grande = juntas de paneles apenas
const CASILLA := "liso"
const UVM := 6.0
const ALTO := 45.0
const PIEDRA := KitMonumento.CANTERA_GRIS
## muros (x0, z0, x1, z1) locales, de la huella OSM girada 1.3°
const NORTE := [-5.88, -3.78, 5.2, -2.2]
const MEDIO := [-0.27, -2.2, 1.21, 2.32]
const SUR := [-5.94, 2.32, 5.68, 3.56]
const RANURA_X := [0.05, 0.55]  # abertura vertical del muro norte (casi al centro)
const RANURA_Y := [2.6, 41.5]
const HUECO_Z := [-0.75, 0.75]  # abertura del muro de en medio
const HUECO_Y := [3.5, 40.0]


func construir(k: KitMonumento) -> void:
	# muro norte con su ranura vertical: dos hojas, el pie y el dintel
	_muro(k, [NORTE[0], NORTE[1], RANURA_X[0], NORTE[3]], 0.0, ALTO)
	_muro(k, [RANURA_X[1], NORTE[1], NORTE[2], NORTE[3]], 0.0, ALTO)
	_muro(k, [RANURA_X[0], NORTE[1] + 0.35, RANURA_X[1], NORTE[3]], 0.0, RANURA_Y[0], TERRACOTA_SOMBRA)
	_muro(k, [RANURA_X[0], NORTE[1] + 0.35, RANURA_X[1], NORTE[3]], RANURA_Y[1], ALTO, TERRACOTA_SOMBRA)
	# muro de en medio con su hueco
	_muro(k, [MEDIO[0], MEDIO[1], MEDIO[2], HUECO_Z[0]], 0.0, ALTO)
	_muro(k, [MEDIO[0], HUECO_Z[1], MEDIO[2], MEDIO[3]], 0.0, ALTO)
	_muro(k, [MEDIO[0], HUECO_Z[0], MEDIO[2], HUECO_Z[1]], 0.0, HUECO_Y[0], TERRACOTA_SOMBRA)
	_muro(k, [MEDIO[0], HUECO_Z[0], MEDIO[2], HUECO_Z[1]], HUECO_Y[1], ALTO, TERRACOTA_SOMBRA)
	# muro sur
	_muro(k, SUR, 0.0, ALTO)
	# zócalo bajo el piso (el relieve no es plano)
	for m: Array in [NORTE, MEDIO, SUR]:
		k.caja(Vector3((m[0] + m[2]) * 0.5, -1.5, (m[1] + m[3]) * 0.5), Vector3(m[2] - m[0], 3.0, m[3] - m[1]), CASILLA, TERRACOTA_SOMBRA, 3.0)
	_reticula(k)
	_fuente(k)


func _muro(k: KitMonumento, r: Array, y0: float, y1: float, col := TERRACOTA) -> void:
	var c := Vector3((r[0] + r[2]) * 0.5, (y0 + y1) * 0.5, (r[1] + r[3]) * 0.5)
	var t := Vector3(r[2] - r[0], y1 - y0, r[3] - r[1])
	k.caja(c, t, CASILLA, col, UVM)
	k.col_caja(c, t)


## Retícula de cuadros en el lado derecho de la fachada norte visto desde la
## plaza, o sea el PONIENTE (-x): foto de Commons tomada desde la plaza, al norte.
func _reticula(k: KitMonumento) -> void:
	var x0: float = NORTE[0] + 0.45
	var x1 := RANURA_X[0] - 0.45
	var z: float = NORTE[1] - 0.012
	var y0 := 4.0
	var y1 := ALTO - 2.2
	if k.lejos:
		k.quad(Vector3(x0, y0, z), Vector3(x1, y0, z), Vector3(x1, y1, z), Vector3(x0, y1, z), Vector3.FORWARD,
			Vector2.ZERO, Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), k.casilla("liso"), CUADRO.lightened(0.25))
		return
	var paso := 0.5
	var lado := 0.34
	var nx := int((x1 - x0) / paso)
	var ny := int((y1 - y0) / paso)
	var cas := k.casilla("liso")
	for i in nx:
		for j in ny:
			var cx := x0 + (i + 0.5) * paso
			var cy := y0 + (j + 0.5) * paso
			var a := Vector3(cx - lado * 0.5, cy - lado * 0.5, z)
			var b := Vector3(cx + lado * 0.5, cy - lado * 0.5, z)
			var c := Vector3(cx + lado * 0.5, cy + lado * 0.5, z)
			var d := Vector3(cx - lado * 0.5, cy + lado * 0.5, z)
			k.quad(a, b, c, d, Vector3.FORWARD, Vector2.ZERO, Vector2(0.2, 0), Vector2(0.2, 0.2), Vector2(0, 0.2), cas, CUADRO)


## Fuente alargada (bebedero) al pie de la fachada norte. El espejo de agua de
## la plaza no se pone: ninguna fuente dice dónde va ni su tamaño.
func _fuente(k: KitMonumento) -> void:
	# bebedero: 1.1 m de ancho, 0.6 de alto, 9 m hacia la plaza
	var pol := KitMonumento.rect(-3.6, -13.2, -2.5, NORTE[1])
	Fuente.vaso(k, pol, 0.6, 0.14, PIEDRA)
