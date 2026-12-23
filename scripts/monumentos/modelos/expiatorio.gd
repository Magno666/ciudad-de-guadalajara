extends RefCounted
## Templo Expiatorio del Santísimo Sacramento (neogótico, 1897–1972), cantera gris.
## Huella OSM relation 11826712: el templo es la parte oriente de la manzana
## (x -18..18 locales, z -25..25.5) y al poniente queda el anexo con su claustro
## (patio interior). La fachada mira al sur, a la Plaza Expiatorio (Madero
## peatonal de por medio). Proporciones aproximadas de fotos públicas
## (Wikipedia / Wikimedia Commons); nada copiado.
##
## - Fachada inspirada en Orvieto: tres portadas ojivales con gablete y tímpano
##   de mosaico dorado, rosetón sobre la central, cuatro contrafuertes-torrecilla
##   con pináculo y santos de piedra en nichos.
## - Torre central con el balcón del carrusel de los 12 apóstoles (pieza móvil
##   "Apostoles", scripts/monumentos/carrusel_apostoles.gd: sale a la hora en
##   punto con el reloj del juego), carátulas del reloj en las cuatro caras,
##   campanario con ventanas ojivales, pináculos y aguja octagonal (~74 m).
## - Nave alta con claristorio, naves laterales, contrafuertes con pináculo y
##   arbotantes; ábside al norte.
## - Grupo escultórico de bronce en la explanada (junto a la fachada, al
##   poniente): un papa sentado en sillón de respaldo alto que bendice y un
##   obispo arrodillado de perfil frente a él, sobre pedestal de granito oscuro
##   en dos niveles. Sin nombres (el letrero dice solo "Templo Expiatorio…").

const C := KitMonumento.CANTERA_GRIS
const CLARO := Color(0.79, 0.77, 0.73)
const OSCURO := Color(0.6, 0.58, 0.55)
const BR := Color(0.25, 0.29, 0.22)
const BR_ORO := Color(0.6, 0.5, 0.25)
const GRANITO := Color(0.3, 0.3, 0.32)
## Techos de lámina/pizarra gris oscuro (no teja roja).
const TECHO := Color(0.42, 0.43, 0.45)

## Torre: centro (x, z) y caras.
const TORRE_Z := 21.5
const TORRE_MEDIO := 4.5
## Carrusel de apóstoles: centro del anillo (en la cara sur de la torre) y radio.
const CARRUSEL := Vector3(0.0, 30.6, 26.0)
const CARRUSEL_R := 2.0


func construir(k: KitMonumento) -> void:
	_nave(k)
	_fachada(k)
	_torre(k)
	_anexo(k)
	_escultura(k, Vector3(-13.5, 0.0, 33.5))  # explanada, a la izquierda de la escalinata


# ------------------------------------------------------------------ nave

func _nave(k: KitMonumento) -> void:
	# nave central alta y naves laterales
	k.caja(Vector3(0, 10.5, -1.0), Vector3(18, 21, 38), "sillar", C, 3.0)
	for s: float in [-1.0, 1.0]:
		k.caja(Vector3(13.25 * s, 5.75, -1.0), Vector3(8.5, 11.5, 38), "sillar", C, 3.0)
		# techo de un agua de la nave lateral
		var p := PackedVector2Array([Vector2(0, 0), Vector2(8.6, 0), Vector2(0, 3.2)]) if s > 0.0 \
			else PackedVector2Array([Vector2(-8.6, 0), Vector2(0, 0), Vector2(0, 3.2)])
		k.extruir(p, Transform3D(Basis.IDENTITY, Vector3(9.0 * s, 11.5, -20.0)), 38.0, "sillar", OSCURO, 3.0, "liso")
	_techo(k, Vector3(0, 21.0, -1.0), 18.6, 8.5, 38.0)
	# ábside al norte (medio óvalo, la otra mitad queda dentro de la nave)
	k.con(Transform3D(Basis.from_scale(Vector3(1.0, 1.0, 0.62)), Vector3(0, 0, -20.0)), func() -> void:
		k.torno([Vector2(9.0, -1.0), Vector2(9.0, 21.0), Vector2(8.4, 21.0), Vector2(0.0, 28.0)], k.lados(12), "sillar", C, 3.0, 0.0, false)
	)
	k.col_caja(Vector3(0, 10.0, -1.0), Vector3(35, 20, 38))
	k.col_cilindro(Vector3(0, 0, -21.0), 8.0, 20.0)
	# contrafuertes con pináculo y arbotantes
	for s: float in [-1.0, 1.0]:
		for z: float in [15.0, 8.5, 2.0, -4.5, -11.0, -17.5]:
			k.caja(Vector3(18.2 * s, 6.5, z), Vector3(1.4, 13.0, 1.6), "sillar", CLARO, 2.0)
			k.cilindro(Vector3(18.2 * s, 13.0, z), 0.8, 0.0, 0.0, 4.5, 4, "sillar", CLARO, 2.0, false, 45.0)
			k.tubo([Vector3(18.0 * s, 12.2, z), Vector3(14.8 * s, 16.2, z), Vector3(9.3 * s, 18.9, z)],
				[0.42, 0.36, 0.42], 4, "sillar", CLARO, 2.0, 45.0)
			k.col_caja(Vector3(18.2 * s, 6.5, z), Vector3(1.4, 13.0, 1.6))
		if not k.lejos:
			# ventanas ojivales: naves laterales y claristorio
			k.fila_vanos(Vector3(17.5 * s, 0, 18.0), Vector3(17.5 * s, 0, -20.0), 6.2, Vector3(s, 0, 0), 6.5, 2.6, 6.0, "ojival", C)
			k.fila_vanos(Vector3(9.0 * s, 0, 18.0), Vector3(9.0 * s, 0, -20.0), 16.3, Vector3(s, 0, 0), 6.5, 2.8, 6.4, "ojival", C)


func _techo(k: KitMonumento, c: Vector3, ancho: float, alto: float, largo: float) -> void:
	var p := PackedVector2Array([Vector2(-ancho * 0.5, 0), Vector2(ancho * 0.5, 0), Vector2(0, alto)])
	k.extruir(p, Transform3D(Basis.IDENTITY, c + Vector3(0, 0, -largo * 0.5)), largo, "sillar", TECHO, 3.0, "liso")


# ------------------------------------------------------------------ fachada

## Perfil (u, v) de un muro de ancho W y alto H con huecos de arco OJIVAL
## (apuntado equilátero) que llegan al piso: huecos = [[centro_u, ancho, arranque]].
func _perfil_ojival(k: KitMonumento, ancho: float, alto: float, huecos: Array) -> PackedVector2Array:
	var p := PackedVector2Array()
	var segs := 3 if k.lejos else 6
	p.append(Vector2(-ancho * 0.5, 0))
	for h in huecos:
		var cu: float = h[0]
		var w: float = h[1]
		var ar: float = h[2]
		p.append(Vector2(cu - w * 0.5, 0))
		for i in segs + 1:  # lado izquierdo: centro en el arranque derecho
			var a := PI - (PI / 3.0) * i / segs
			p.append(Vector2(cu + w * 0.5 + cos(a) * w, ar + sin(a) * w))
		for i in range(1, segs + 1):  # lado derecho: centro en el arranque izquierdo
			var a := PI / 3.0 - (PI / 3.0) * i / segs
			p.append(Vector2(cu - w * 0.5 + cos(a) * w, ar + sin(a) * w))
		p.append(Vector2(cu + w * 0.5, 0))
	p.append(Vector2(ancho * 0.5, 0))
	p.append(Vector2(ancho * 0.5, alto))
	p.append(Vector2(-ancho * 0.5, alto))
	return p


func _fachada(k: KitMonumento) -> void:
	var zf := 25.5  # cara de la fachada
	var alto := 27.0
	# cuerpo de la fachada (detrás de las portadas) y muro de enfrente con los huecos
	k.caja(Vector3(0, alto * 0.5, 21.0), Vector3(36, alto, 6.0), "sillar", C, 3.0)
	var portadas := [[-11.5, 4.4, 5.6], [0.0, 6.4, 7.0], [11.5, 4.4, 5.6]]
	k.extruir(_perfil_ojival(k, 36.0, alto, portadas), Transform3D(Basis.IDENTITY, Vector3(0, 0, 24.0)), zf - 24.0,
		"sillar", C, 3.0)
	k.col_caja(Vector3(0, alto * 0.5, 21.75), Vector3(36, alto, 7.5))
	# remate escalonado de la fachada a los lados de la torre
	for s: float in [-1.0, 1.0]:
		k.fronton(Vector3(11.3 * s, alto, 22.0), 0.0, 13.0, 4.0, 6.0, "sillar", C)
	# contrafuertes-torrecilla con pináculo
	for x: float in [-17.4, -6.0, 6.0, 17.4]:
		k.caja(Vector3(x, 15.5, 25.6), Vector3(1.8, 31.0, 2.2), "sillar", CLARO, 2.0)
		k.cilindro(Vector3(x, 31.0, 25.6), 1.05, 0.0, 0.0, 7.5, 8, "sillar", CLARO, 2.0, false, 22.5)
		k.col_caja(Vector3(x, 6.0, 25.6), Vector3(1.8, 12.0, 2.2))
	if k.lejos:
		k.vano(Vector3(0, 20.5, zf), Vector3.BACK, 7.0, 7.0, "roseton", C)
		return
	# fondo de las portadas: puertas y tímpano de mosaico
	for p in portadas:
		var cu: float = p[0]
		var w: float = p[1]
		var ar: float = p[2]
		k.vano(Vector3(cu, ar * 0.5, 23.95), Vector3.BACK, w, ar, "puerta", C)
		k.vano(Vector3(cu, ar + w * 0.45, 23.95), Vector3.BACK, w, w * 0.9, "mosaico", C)
		# gablete (wimperg) sobre la portada con su santo arriba
		var base := ar + w * 0.86 - 0.6
		var alto_g := w * 0.95
		k.fronton(Vector3(cu, base, zf + 0.35), 0.0, w + 1.8, alto_g, 0.7, "liso", CLARO)
		k.figura(Vector3(cu, base + alto_g - 0.1, zf + 0.35), 2.2 if cu == 0.0 else 1.6, 0.0, "liso", CLARO,
			"aureola" if cu == 0.0 else "")
	# rosetón con su moldura
	k.vano(Vector3(0, 20.5, zf), Vector3.BACK, 7.0, 7.0, "roseton", C)
	k.con(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 20.5, zf + 0.02)), func() -> void:
		k.torno([Vector2(3.8, 0.0), Vector2(3.8, 0.35), Vector2(3.45, 0.35), Vector2(3.45, 0.0)], 20, "liso", CLARO, 1.0)
	)
	# ventanas ojivales sobre las portadas laterales
	for s: float in [-1.0, 1.0]:
		k.vano(Vector3(11.5 * s, 17.5, zf), Vector3.BACK, 3.6, 8.0, "ojival", C)
	# santos de piedra en nichos al frente de las torrecillas
	for x: float in [-17.4, -6.0, 6.0, 17.4]:
		for y: float in [9.5, 17.0]:
			k.vano(Vector3(x, y + 1.3, 26.72), Vector3.BACK, 1.4, 3.0, "liso", OSCURO.darkened(0.25))
			k.caja(Vector3(x, y - 0.15, 26.9), Vector3(1.3, 0.3, 0.6), "liso", CLARO, 1.0)
			k.figura(Vector3(x, y, 26.95), 2.2, 0.0, "liso", CLARO, "mitra" if y > 10.0 else "aureola")
	# escalinata al frente de la portada central (3 escalones)
	k.escalones(Vector3(0, 0, zf), 180.0, 12.0, 0.4, 0.15, 3, "piso", CLARO)


# ------------------------------------------------------------------ torre

func _torre(k: KitMonumento) -> void:
	var c := Vector3(0, 0, TORRE_Z)
	var m := TORRE_MEDIO
	# cuerpo de la torre sobre la fachada
	k.caja(c + Vector3(0, 36.0, 0), Vector3(m * 2, 24.0, m * 2), "sillar", C, 3.0)
	# balcón y dosel del carrusel de apóstoles (el anillo es pieza móvil)
	k.cilindro(CARRUSEL + Vector3(0, -0.45, 0), 2.7, 2.7, 0.0, 0.4, 16, "liso", CLARO, 1.0)
	k.cupula(CARRUSEL + Vector3(0, 2.55, 0), 2.9, 1.3, 0.0, 16, 3, "sillar", CLARO, 1.0)
	# carátulas del reloj en las cuatro caras
	for d: Vector3 in [Vector3.BACK, Vector3.FORWARD, Vector3.RIGHT, Vector3.LEFT]:
		k.vano(c + d * m + Vector3(0, 36.6, 0), d, 4.6, 4.6, "reloj")
	# cornisa y pináculos de las esquinas
	k.caja(c + Vector3(0, 48.4, 0), Vector3(m * 2 + 1.0, 0.8, m * 2 + 1.0), "liso", CLARO, 2.0)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			k.cilindro(c + Vector3(m * sx, 48.8, m * sz), 0.9, 0.0, 0.0, 8.5, 8, "sillar", CLARO, 2.0, false, 22.5)
	# aguja octagonal y cruz
	k.con(Transform3D(Basis.IDENTITY, c), func() -> void:
		k.torno([Vector2(4.0, 48.8), Vector2(3.5, 51.0), Vector2(0.35, 73.0), Vector2(0.0, 73.4)], 8, "sillar", C, 3.0, 22.5, false)
	)
	k.barra(c + Vector3(0, 73.0, 0), c + Vector3(0, 75.4, 0), 0.12, 4, "metal", KitMonumento.BRONCE_OSCURO)
	k.barra(c + Vector3(-0.8, 74.6, 0), c + Vector3(0.8, 74.6, 0), 0.1, 4, "metal", KitMonumento.BRONCE_OSCURO)
	if k.lejos:
		return
	# puerta oscura por donde salen y entran los apóstoles
	k.vano(c + Vector3(0, CARRUSEL.y + 1.15, m), Vector3.BACK, 4.8, 2.5, "liso", Color(0.12, 0.11, 0.1))
	# columnillas del balcón
	for i in 7:
		var a := PI * (i + 0.5) / 7.0
		k.barra(CARRUSEL + Vector3(cos(a) * 2.6, -0.05, sin(a) * 2.6), CARRUSEL + Vector3(cos(a) * 2.6, 2.6, sin(a) * 2.6),
			0.09, 4, "liso", CLARO)
	# campanario: ventanas ojivales en las cuatro caras
	for d: Vector3 in [Vector3.BACK, Vector3.FORWARD, Vector3.RIGHT, Vector3.LEFT]:
		var lado := Vector3.UP.cross(d).normalized()
		for s: float in [-1.0, 1.0]:
			k.vano(c + d * m + lado * 1.9 * s + Vector3(0, 43.6, 0), d, 2.6, 6.4, "ventana_arco", OSCURO)
		# pináculo en medio de cada cara (gablete sobre las ventanas)
		k.cilindro(c + d * (m + 0.2) + Vector3(0, 47.8, 0), 0.6, 0.0, 0.0, 4.0, 4, "sillar", CLARO, 2.0, false, 45.0)


## Piezas móviles (las hornea hornear_monumentos.gd aparte): el carrusel.
func piezas() -> Array:
	return [{"nombre": "Apostoles", "xf": Transform3D(Basis.IDENTITY, CARRUSEL),
		"construir": _carrusel, "script": "res://scripts/monumentos/carrusel_apostoles.gd"}]


## 12 apóstoles de ~1.9 m en un anillo de radio CARRUSEL_R (centro = origen),
## mirando hacia afuera, sobre un plato de bronce.
func _carrusel(k: KitMonumento) -> void:
	k.torno([Vector2(CARRUSEL_R + 0.45, 0.0), Vector2(CARRUSEL_R + 0.45, 0.12), Vector2(0.0, 0.12)], 24, "bronce", BR, 1.0)
	for i in 12:
		var a := TAU * i / 12.0
		var pos := Vector3(cos(a), 0, sin(a)) * CARRUSEL_R + Vector3(0, 0.12, 0)
		# mirando hacia afuera: +z local girado hacia (cos a, sin a)
		var giro := rad_to_deg(atan2(cos(a), sin(a)))
		k.figura(pos, 1.9, giro, "bronce", BR_ORO if i % 2 == 0 else BR.lightened(0.25), "aureola")


# ------------------------------------------------------------------ anexo con claustro (poniente)

func _anexo(k: KitMonumento) -> void:
	var t := CLARO.darkened(0.04)
	# tres cuerpos alrededor del patio (x -34..-18, z -2.7..10.7)
	var cuerpos := [[Vector2(-45.8, -25.0), Vector2(-17.8, -2.7)], [Vector2(-45.8, 10.7), Vector2(-17.8, 18.0)],
		[Vector2(-45.8, -2.7), Vector2(-34.0, 10.7)]]
	for cu in cuerpos:
		var a: Vector2 = cu[0]
		var b: Vector2 = cu[1]
		var cen := Vector3((a.x + b.x) * 0.5, 4.5, (a.y + b.y) * 0.5)
		var tam := Vector3(b.x - a.x, 9.0, b.y - a.y)
		k.caja(cen, tam, "liso", t, 3.0, false, "concreto")
		k.col_caja(cen, tam)
	# capilla lateral al oriente
	k.caja(Vector3(19.2, 4.5, -14.0), Vector3(3.4, 9.0, 18.0), "sillar", C, 3.0)
	k.col_caja(Vector3(19.2, 4.5, -14.0), Vector3(3.4, 9.0, 18.0))
	if k.lejos:
		return
	# ventanas a la calle y arcadas del claustro
	k.fila_vanos(Vector3(-45.8, 0, 18.0), Vector3(-17.8, 0, 18.0), 5.5, Vector3.BACK, 4.0, 1.6, 2.8, "ventana_arco", t)
	k.fila_vanos(Vector3(-45.8, 0, -25.0), Vector3(-45.8, 0, 18.0), 5.5, Vector3.LEFT, 4.0, 1.6, 2.8, "ventana_arco", t)
	k.fila_vanos(Vector3(-34.0, 0, -2.7), Vector3(-18.0, 0, -2.7), 2.3, Vector3.BACK, 4.0, 4.0, 4.0, "arcada", t)
	k.fila_vanos(Vector3(-34.0, 0, 10.7), Vector3(-18.0, 0, 10.7), 2.3, Vector3.FORWARD, 4.0, 4.0, 4.0, "arcada", t)
	k.fila_vanos(Vector3(-34.0, 0, -2.7), Vector3(-34.0, 0, 10.7), 2.3, Vector3.RIGHT, 4.0, 4.0, 4.0, "arcada", t)


# ------------------------------------------------------------------ escultura de bronce de la explanada

## Grupo de bronce sobre pedestal de granito: papa sentado (poniente, nivel alto)
## bendiciendo hacia el oriente; obispo arrodillado (oriente) mirándolo. Escala
## ~1.4 natural. `c` = centro del pedestal en el piso.
func _escultura(k: KitMonumento, c: Vector3) -> void:
	# pedestal en dos niveles
	k.caja(c + Vector3(0, 0.25, 0), Vector3(6.6, 0.5, 3.4), "liso", GRANITO, 1.5)
	k.caja(c + Vector3(-1.8, 0.8, 0), Vector3(2.8, 0.6, 2.8), "liso", GRANITO.lightened(0.05), 1.5)
	k.col_caja(c + Vector3(0, 0.6, 0), Vector3(6.6, 1.2, 3.4))
	if k.lejos:
		return
	var s := 1.4
	k.con(Transform3D(Basis.from_scale(Vector3.ONE * s), c + Vector3(-1.9, 1.1, 0)), func() -> void: _papa(k))
	k.con(Transform3D(Basis.from_scale(Vector3.ONE * s), c + Vector3(1.35, 0.5, 0)), func() -> void: _obispo(k))
	k.col_caja(c + Vector3(-1.9, 2.4, 0), Vector3(1.4, 2.6, 1.4))
	k.col_caja(c + Vector3(1.35, 1.4, 0), Vector3(1.2, 1.8, 1.2))


## Papa sentado en sillón de respaldo alto, de frente a +x (su derecha es +z,
## del lado de la plaza), inclinado hacia adelante con la derecha extendida
## bendiciendo. Medidas naturales (se escala afuera).
func _papa(k: KitMonumento) -> void:
	# sillón: asiento, brazos, respaldo alto con remate tallado
	k.caja(Vector3(0, 0.25, 0), Vector3(0.65, 0.5, 0.8), "bronce", BR, 0.8)
	for z: float in [-0.42, 0.42]:
		k.caja(Vector3(0.0, 0.62, z), Vector3(0.62, 0.08, 0.09), "bronce", BR, 0.8)
		k.caja(Vector3(0.27, 0.42, z), Vector3(0.08, 0.42, 0.08), "bronce", BR, 0.8)
	k.caja(Vector3(-0.36, 1.25, 0), Vector3(0.12, 1.5, 0.86), "bronce", BR, 0.8)
	k.fronton(Vector3(-0.36, 2.0, 0), 90.0, 0.86, 0.32, 0.12, "bronce", BR_ORO)
	for z: float in [-0.45, 0.0, 0.45]:
		k.cilindro(Vector3(-0.36, 2.0 if z != 0.0 else 2.3, z), 0.05, 0.0, 0.0, 0.22, 4, "bronce", BR_ORO, 0.5, false)
	# piernas: muslos sobre el asiento y la sotana que cae al piso
	k.caja(Vector3(0.15, 0.62, 0), Vector3(0.55, 0.22, 0.48), "bronce", BR, 0.8)
	k.cilindro(Vector3(0.42, -0.0, 0), 0.34, 0.26, 0.0, 0.62, 8, "bronce", BR, 0.8, false)
	# torso inclinado hacia adelante con la capa (muceta) sobre los hombros
	var inclinado := Transform3D(Basis(Vector3(0, 0, 1), deg_to_rad(-14)), Vector3(-0.08, 0.68, 0))
	k.con(inclinado, func() -> void:
		k.torno([Vector2(0.27, 0.0), Vector2(0.24, 0.3), Vector2(0.27, 0.52), Vector2(0.18, 0.66), Vector2(0.0, 0.68)], 8, "bronce", BR, 0.8)
		k.torno([Vector2(0.4, 0.1), Vector2(0.36, 0.38), Vector2(0.26, 0.6), Vector2(0.0, 0.64)], 8, "bronce", BR_ORO.darkened(0.25), 0.8)
		k.cilindro(Vector3(0, 0.64, 0), 0.08, 0.07, 0.0, 0.1, 6, "bronce", BR, 0.5, false)
		k.esfera(Vector3(0.03, 0.85, 0), 0.13, 8, "bronce", BR)
		# solideo
		k.cupula(Vector3(-0.01, 0, 0), 0.12, 0.06, 0.9, 8, 2, "bronce", BR_ORO, 0.5)
	)
	# brazo derecho (+z, hacia la plaza) extendido hacia adelante y arriba, bendiciendo
	k.tubo([Vector3(0.02, 1.25, 0.24), Vector3(0.28, 1.1, 0.3), Vector3(0.6, 1.3, 0.26)], [0.09, 0.075, 0.06], 6, "bronce", BR, 0.5, 0.0)
	k.caja(Vector3(0.66, 1.4, 0.26), Vector3(0.05, 0.2, 0.08), "bronce", BR_ORO, 0.5)
	# brazo izquierdo (-z) apoyado en el brazo del sillón
	k.tubo([Vector3(0.0, 1.25, -0.24), Vector3(0.05, 0.92, -0.36), Vector3(0.28, 0.72, -0.42)], [0.09, 0.075, 0.06], 6, "bronce", BR, 0.5, 0.0)


## Obispo arrodillado de perfil mirando a -x (hacia el papa), con mitra y capa
## pluvial larga que cae en pliegues sobre el piso hacia atrás (+x).
func _obispo(k: KitMonumento) -> void:
	# capa: cono ancho que se arrastra atrás
	k.con(Transform3D(Basis.from_scale(Vector3(1.6, 1.0, 1.0)), Vector3(0.2, 0, 0)), func() -> void:
		k.torno([Vector2(0.5, 0.0), Vector2(0.46, 0.08), Vector2(0.33, 0.45), Vector2(0.24, 0.85), Vector2(0.19, 1.0), Vector2(0.0, 1.02)],
			10, "bronce", BR, 0.8)
	)
	# rodillas al frente
	k.caja(Vector3(-0.3, 0.12, 0), Vector3(0.36, 0.24, 0.42), "bronce", BR, 0.8)
	# torso apenas inclinado hacia el papa
	k.con(Transform3D(Basis(Vector3(0, 0, 1), deg_to_rad(8)), Vector3(0.0, 0.55, 0)), func() -> void:
		k.torno([Vector2(0.24, 0.0), Vector2(0.23, 0.3), Vector2(0.25, 0.5), Vector2(0.16, 0.62), Vector2(0.0, 0.64)], 8, "bronce", BR, 0.8)
		k.cilindro(Vector3(0, 0.6, 0), 0.07, 0.065, 0.0, 0.1, 6, "bronce", BR, 0.5, false)
		k.esfera(Vector3(-0.03, 0.8, 0), 0.12, 8, "bronce", BR)
		# mitra alta
		k.cilindro(Vector3(-0.02, 0.88, 0), 0.12, 0.03, 0.0, 0.36, 4, "bronce", BR_ORO, 0.5, false, 0.0)
		# manos juntas al frente
		k.tubo([Vector3(0.0, 0.5, -0.22), Vector3(-0.2, 0.32, -0.1), Vector3(-0.4, 0.42, 0.0)], [0.07, 0.06, 0.05], 5, "bronce", BR, 0.5, 0.0)
		k.tubo([Vector3(0.0, 0.5, 0.22), Vector3(-0.2, 0.32, 0.1), Vector3(-0.4, 0.42, 0.0)], [0.07, 0.06, 0.05], 5, "bronce", BR, 0.5, 0.0)
	)
	# orla dorada de la capa sobre el piso
	k.con(Transform3D(Basis.from_scale(Vector3(1.6, 1.0, 1.0)), Vector3(0.2, 0, 0)), func() -> void:
		k.torno([Vector2(0.52, 0.0), Vector2(0.52, 0.05), Vector2(0.48, 0.05)], 10, "bronce", BR_ORO, 0.5)
	)
