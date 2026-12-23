extends RefCounted
## Arcos de Zapopan (arco de ingreso a Zapopan, remate del Andador 20 de
## Noviembre junto a Av. de las Américas). Cantera gris verdosa, ~20.4 m con
## el águila. Huella OSM way 1342998522 (~25 m de ancho).
## Lo que lo distingue (fotos públicas de Wikimedia Commons): DOS arcos de
## medio punto que se juntan en un PINJANTE colgado al centro (no hay columna
## en medio: el paso es libre), dos machones anchos con relieves, alas bajas a
## los lados con un nicho y su santo y una voluta que baja, macetones (urnas)
## en lo alto de machones y alas, y un remate mixtilíneo con nicho y estatua
## coronado por un águila.
## Local: el arco corre a lo largo de x, el paso a lo largo de z; centro en el
## origen. Proporciones aproximadas (de fotos).

const C := Color(0.56, 0.57, 0.51)
const C_CLARO := Color(0.63, 0.63, 0.57)
const C_OSC := Color(0.45, 0.46, 0.41)
## Medio claro del paso (dos arcos de 6 m) y arranque de los arcos.
const MEDIO := 6.0
const ARRANQUE := 7.6
const R_ARCO := 3.0
const MACHON := 3.3
const ALA := 3.2
const FONDO := 3.0
const ALTO := 13.2
const ALTO_ALA := 7.6


func construir(k: KitMonumento) -> void:
	var x_machon := MEDIO + MACHON          # orilla exterior del machón
	var ancho := (MEDIO + MACHON) * 2.0
	# zócalo enterrado (por si el terreno queda abajo del ancla)
	k.caja(Vector3(0, -1.0, 0), Vector3(ancho + ALA * 2.0 + 0.6, 2.0, FONDO + 0.8), "sillar", C_OSC, 2.0)
	# cuerpo central con el hueco de los dos arcos y el pinjante
	var p := PackedVector2Array()
	p.append(Vector2(-ancho * 0.5, 0))
	p.append(Vector2(-MEDIO, 0))
	var s := 4 if k.lejos else 10
	for lado: float in [-1.0, 1.0]:
		var cx := R_ARCO * lado
		for i in s + 1:
			var a := PI - PI * i / s
			p.append(Vector2(cx + cos(a) * R_ARCO, ARRANQUE + sin(a) * R_ARCO))
	p.append(Vector2(MEDIO, 0))
	p.append(Vector2(ancho * 0.5, 0))
	p.append(Vector2(ancho * 0.5, ALTO))
	p.append(Vector2(-ancho * 0.5, ALTO))
	k.extruir(p, Transform3D(Basis.IDENTITY, Vector3(0, 0, -FONDO * 0.5)), FONDO, "sillar", C, 2.0)
	# cornisa y friso
	k.caja(Vector3(0, ALTO + 0.3, 0), Vector3(ancho + 0.8, 0.6, FONDO + 0.7), "liso", C_CLARO, 2.0)
	k.caja(Vector3(0, ARRANQUE + R_ARCO + 0.9, 0), Vector3(MEDIO * 2.0, 0.35, FONDO + 0.3), "liso", C_CLARO, 2.0)
	# colisión: machones (el paso queda libre) y el cuerpo de arriba
	for lado: float in [-1.0, 1.0]:
		k.col_caja(Vector3((MEDIO + MACHON * 0.5) * lado, ALTO * 0.5, 0), Vector3(MACHON, ALTO, FONDO))
		k.col_caja(Vector3((x_machon + ALA * 0.5) * lado, ALTO_ALA * 0.5, 0), Vector3(ALA, ALTO_ALA, FONDO * 0.8))
	k.col_caja(Vector3(0, (ARRANQUE + ALTO) * 0.5 + 0.6, 0), Vector3(MEDIO * 2.0, ALTO - ARRANQUE - 1.2, FONDO))
	# pinjante: piedra colgada donde se juntan los dos arcos
	k.cilindro(Vector3(0, ARRANQUE - 1.4, 0), 0.08, 0.6, 0.0, 1.4, 6, "liso", C_CLARO, 1.0, false)
	k.caja(Vector3(0, ARRANQUE + 0.1, 0), Vector3(1.3, 0.3, FONDO + 0.2), "liso", C_CLARO, 1.0)
	# alas bajas con nicho y voluta
	for lado: float in [-1.0, 1.0]:
		var xa := (x_machon + ALA * 0.5) * lado
		k.caja(Vector3(xa, ALTO_ALA * 0.5, 0), Vector3(ALA, ALTO_ALA, FONDO * 0.8), "sillar", C, 2.0)
		k.caja(Vector3(xa, ALTO_ALA + 0.2, 0), Vector3(ALA + 0.4, 0.4, FONDO * 0.8 + 0.4), "liso", C_CLARO, 2.0)
		_voluta(k, lado, x_machon)
		_maceton(k, Vector3((x_machon + ALA - 0.5) * lado, ALTO_ALA + 0.4, 0), 0.9)
		_maceton(k, Vector3((MEDIO + MACHON * 0.5) * lado, ALTO + 0.6, 0), 1.2)
	_remate(k)
	if k.lejos:
		return
	for cara: float in [-1.0, 1.0]:
		var n := Vector3(0, 0, cara)
		var zc := (FONDO * 0.5 + 0.02) * cara
		for lado: float in [-1.0, 1.0]:
			# relieves de los machones (tableros labrados) y pilastras
			var xm := (MEDIO + MACHON * 0.5) * lado
			k.vano(Vector3(xm, 4.2, zc), n, MACHON * 0.62, 5.6, "liso", C_OSC)
			k.vano(Vector3(xm, 10.0, zc), n, MACHON * 0.62, 4.2, "liso", C_OSC)
			k.caja(Vector3(xm, 7.2, zc), Vector3(MACHON * 0.7, 0.3, 0.3), "liso", C_CLARO, 1.0)
			k.figura(Vector3(xm, 2.0, zc + 0.15 * cara), 2.0, 0.0 if cara > 0.0 else 180.0, "liso", C)
			# capiteles donde arrancan los arcos
			k.caja(Vector3(MEDIO * lado, ARRANQUE, 0), Vector3(0.7, 0.35, FONDO + 0.25), "liso", C_CLARO, 1.0)
			# nicho del ala con su santo
			var xa := (x_machon + ALA * 0.5) * lado
			var hueco := [[0.0, 1.5, 3.6]]
			k.muro_arcos(Vector3(xa, 0.6, zc + 0.12 * cara), 0.0 if cara > 0.0 else 180.0, ALA * 0.8, 5.2, 0.25, hueco, "liso", C_CLARO, 1.0)
			k.vano(Vector3(xa, 3.2, zc + 0.02 * cara), n, 1.5, 4.4, "liso", C_OSC.darkened(0.25))
			k.figura(Vector3(xa, 0.9, zc + 0.05 * cara), 2.3, 0.0 if cara > 0.0 else 180.0, "liso", C)
		# dovelas marcadas alrededor de los arcos
		for lado: float in [-1.0, 1.0]:
			var cam := []
			var rad := []
			for i in 11:
				var a := PI - PI * i / 10.0
				cam.append(Vector3(R_ARCO * lado + cos(a) * (R_ARCO + 0.25), ARRANQUE + sin(a) * (R_ARCO + 0.25), zc + 0.08 * cara))
				rad.append(0.2)
			k.tubo(cam, rad, 4, "liso", C_CLARO, 1.0)
			# clave
			k.caja(Vector3(R_ARCO * lado, ARRANQUE + R_ARCO + 0.25, zc), Vector3(0.6, 0.9, 0.5), "liso", C_CLARO, 1.0)


## Remate central mixtilíneo con nicho, estatua y águila.
func _remate(k: KitMonumento) -> void:
	var y0 := ALTO + 0.6
	var w := 8.6
	var perfil := PackedVector2Array([Vector2(-w * 0.5, 0), Vector2(w * 0.5, 0), Vector2(w * 0.5, 0.5),
		Vector2(w * 0.34, 1.0), Vector2(w * 0.3, 2.0), Vector2(w * 0.2, 2.6), Vector2(w * 0.2, 4.4),
		Vector2(w * 0.12, 4.9), Vector2(-w * 0.12, 4.9), Vector2(-w * 0.2, 4.4), Vector2(-w * 0.2, 2.6),
		Vector2(-w * 0.3, 2.0), Vector2(-w * 0.34, 1.0), Vector2(-w * 0.5, 0.5)])
	k.extruir(perfil, Transform3D(Basis.IDENTITY, Vector3(0, y0, -0.9)), 1.8, "sillar", C, 2.0)
	k.caja(Vector3(0, y0 + 5.05, 0), Vector3(2.4, 0.3, 2.0), "liso", C_CLARO, 1.0)
	# águila (de piedra) con las alas abiertas
	var ya := y0 + 5.2
	k.cilindro(Vector3(0, ya, 0), 0.45, 0.3, 0.0, 1.2, 6, "liso", C_OSC, 1.0)
	k.esfera(Vector3(0, ya + 1.45, 0.1), 0.25, 6, "liso", C_OSC)
	for lado: float in [-1.0, 1.0]:
		var pts := PackedVector2Array([Vector2(0, 0), Vector2(1.3, 0.7), Vector2(1.0, 1.6), Vector2(0.3, 0.9)])
		if lado < 0.0:
			pts = PackedVector2Array([Vector2(0, 0), Vector2(-0.3, 0.9), Vector2(-1.0, 1.6), Vector2(-1.3, 0.7)])
		k.extruir(pts, Transform3D(Basis.IDENTITY, Vector3(0.2 * lado, ya + 0.5, -0.12)), 0.24, "liso", C_OSC, 1.0)
	if k.lejos:
		return
	for cara: float in [-1.0, 1.0]:
		var zc := 0.92 * cara
		var n := Vector3(0, 0, cara)
		k.vano(Vector3(0, y0 + 2.4, zc), n, 1.3, 2.6, "liso", C_OSC.darkened(0.3))
		k.figura(Vector3(0, y0 + 1.1, zc + 0.05 * cara), 2.0, 0.0 if cara > 0.0 else 180.0, "liso", C)
	# remates chicos a los lados del frontón
	for lado: float in [-1.0, 1.0]:
		_maceton(k, Vector3(w * 0.42 * lado, y0 + 0.5, 0), 0.6)


## Voluta maciza que baja del machón al ala: cuarto de elipse convexo con el
## rollo (disco) al pie, sobre el ala.
func _voluta(k: KitMonumento, lado: float, x_machon: float) -> void:
	var rx := ALA - 0.5
	var ry := ALTO - ALTO_ALA - 1.4
	var y0 := ALTO_ALA + 0.4
	var p := PackedVector2Array([Vector2(0, 0)])
	var n := 3 if k.lejos else 8
	for i in n + 1:
		var a := PI * 0.5 * i / n
		p.append(Vector2(cos(a) * rx, sin(a) * ry))
	var t := Transform3D(Basis.from_scale(Vector3(lado, 1, 1)), Vector3(x_machon * lado, y0, -FONDO * 0.3))
	k.extruir(p, t, FONDO * 0.6, "sillar", C_CLARO, 1.5)
	if not k.lejos:
		k.con(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3((x_machon + rx - 0.45) * lado, y0 + 0.45, 0)), func() -> void:
			k.torno([Vector2(0.55, -FONDO * 0.33), Vector2(0.55, FONDO * 0.33), Vector2(0.0, FONDO * 0.33)], 8, "liso", C_CLARO, 1.0)
			k.torno([Vector2(0.0, -FONDO * 0.33), Vector2(0.55, -FONDO * 0.33)], 8, "liso", C_CLARO, 1.0)
		)


## Macetón / urna de cantera con su copete.
func _maceton(k: KitMonumento, c: Vector3, alto: float) -> void:
	k.con(Transform3D(Basis.IDENTITY, c), func() -> void:
		k.torno([Vector2(0.35 * alto, 0.0), Vector2(0.25 * alto, 0.2 * alto), Vector2(0.45 * alto, 0.55 * alto),
			Vector2(0.3 * alto, 0.85 * alto), Vector2(0.12 * alto, 0.95 * alto), Vector2(0.05 * alto, 1.3 * alto),
			Vector2(0.0, 1.35 * alto)], k.lados(8), "liso", C_CLARO, 1.0)
	)
