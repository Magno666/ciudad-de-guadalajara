class_name Fuente
extends RefCounted
## Piezas de fuentes para monumentos (todo en la malla del monumento):
##   Fuente.vaso(k, poligono, alto_brocal, ancho_brocal)  vaso con agua y brocal
##   Fuente.pila(k, c, {"tazas": 2, "alto": 2.4, "r": 1.2})  pila de tazas
##   Fuente.chorro(k, desde, hasta, r)  chorro de agua (arco de tubo)
##   Fuente.espejo(k, poligono)  espejo de agua a ras de piso (sin brocal alto)
## Los chorros son tubos con la casilla "agua" (sin animación: GL Compatibility).

const CANTERA := KitMonumento.CANTERA
const AGUA := Color(1, 1, 1)


## Vaso: brocal de cantera siguiendo el polígono (local, en el plano XZ) y el
## agua un poco abajo del borde. Con colisión de muretes.
static func vaso(k: KitMonumento, pol: PackedVector2Array, alto := 0.5, ancho := 0.35, col := CANTERA) -> void:
	if pol.size() < 3:
		return
	k.prisma(pol, -0.3, alto - 0.12, "agua", AGUA, 4.0)
	var n := pol.size()
	for i in n:
		var a := pol[i]
		var b := pol[(i + 1) % n]
		var m := (a + b) * 0.5
		var largo := a.distance_to(b) + ancho
		var ang := atan2(b.y - a.y, b.x - a.x)
		k.con(Transform3D(Basis(Vector3.UP, -ang), Vector3(m.x, 0, m.y)), func() -> void:
			k.caja(Vector3(0, alto * 0.5, 0), Vector3(largo, alto, ancho), "sillar", col, 1.5)
		)
	k.col_muros(pol, 0.0, alto, ancho)


## Vaso circular (más barato y redondo de verdad).
static func vaso_redondo(k: KitMonumento, c: Vector3, r: float, alto := 0.5, ancho := 0.35, col := CANTERA, lados := 20) -> void:
	k.con(Transform3D(Basis(), c), func() -> void:
		k.torno([Vector2(r - ancho, alto - 0.12), Vector2(0.0, alto - 0.12)], lados, "agua", AGUA, 5.0)
		k.torno([Vector2(r - ancho, -0.1), Vector2(r - ancho, alto), Vector2(r, alto), Vector2(r, 0.0)],
			lados, "sillar", col, 1.5, 0.0, false)
	)
	k.col_cilindro(c, r, alto)


## Espejo de agua: lámina a ras del piso con un filete de piedra.
static func espejo(k: KitMonumento, pol: PackedVector2Array, col := CANTERA) -> void:
	if pol.size() < 3:
		return
	k.prisma(pol, -0.2, 0.08, "agua", AGUA, 6.0)
	k.col_muros(pol, 0.0, 0.25, 0.2)


## Pila central de tazas (de abajo arriba se achican), con remate.
static func pila(k: KitMonumento, c: Vector3, p: Dictionary = {}) -> void:
	var col: Color = p.get("color", CANTERA)
	var tazas := int(p.get("tazas", 2))
	var alto := float(p.get("alto", 2.4))
	var r := float(p.get("r", 1.2))
	k.con(Transform3D(Basis(), c), func() -> void:
		var y := 0.0
		var paso := alto / float(tazas + 0.5)
		for i in tazas:
			var rr := r * pow(0.6, i)
			# fuste
			k.torno([Vector2(rr * 0.22, y), Vector2(rr * 0.16, y + paso * 0.6), Vector2(rr * 0.2, y + paso * 0.8),
				Vector2(0.0, y + paso * 0.8)], 8, "liso", col, 1.0)
			# taza
			var yt := y + paso * 0.8
			k.torno([Vector2(rr * 0.15, yt - 0.25 * rr), Vector2(rr, yt), Vector2(rr, yt + 0.08), Vector2(rr * 0.9, yt + 0.08),
				Vector2(0.0, yt + 0.02)], 12, "liso", col, 1.0, 0.0, false)
			if not k.lejos:
				k.torno([Vector2(rr * 0.9, yt + 0.05), Vector2(0.0, yt + 0.05)], 12, "agua", AGUA, 2.0)
			y = yt
		# remate (piña)
		k.esfera(Vector3(0, y + 0.25, 0), 0.18 * r, 6, "liso", col)
	)
	k.col_cilindro(c, r * 0.25, alto)


## Chorro: arco de agua de `desde` a `hasta` que sube `flecha` m sobre la recta.
static func chorro(k: KitMonumento, desde: Vector3, hasta: Vector3, r := 0.04, flecha := 0.4) -> void:
	if k.lejos:
		return
	var cam: Array = []
	var rad: Array = []
	for i in 6:
		var t := i / 5.0
		cam.append(desde.lerp(hasta, t) + Vector3(0, flecha * 4.0 * t * (1.0 - t), 0))
		rad.append(r * (1.0 + t * 0.8))
	k.tubo(cam, rad, 4, "agua", AGUA, 1.0)
