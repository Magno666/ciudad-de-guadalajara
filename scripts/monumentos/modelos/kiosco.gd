extends RefCounted
## Kiosco de la Plaza de Armas (de hierro forjado, traído de París, 1910).
## Estilizado: basamento octagonal de cantera, ocho columnas esbeltas
## (cariátides en el original), barandal y techo en forma de cúpula con remate.
## Huella OSM way 388589800 (Ø ~10 m).
## Se sube: dos escalinatas (oriente y poniente) con rampa invisible (capa
## peatonal) y el piso del basamento caminable; barandal con colisión salvo en
## las entradas.

const HIERRO := Color(0.2, 0.24, 0.22)
const ALTO_PISO := 1.9
const R_BARANDAL := 5.5
## Caras del octágono (centro a 45°·(m + 1)) donde llegan las escalinatas: 0° y 180°.
const ENTRADAS := [7, 3]


func construir(k: KitMonumento) -> void:
	k.torno([Vector2(5.6, -0.6), Vector2(5.6, 1.6), Vector2(5.9, 1.7), Vector2(5.9, 1.9), Vector2(0.0, 1.9)],
		k.lados(8), "sillar", KitMonumento.CANTERA_GRIS, 2.0, 22.5, false)
	k.col_cilindro(Vector3.ZERO, 5.6, 1.9)
	for i in 8:
		var a := TAU * (i + 0.5) / 8.0
		var p := Vector3(cos(a) * 4.9, 1.9, sin(a) * 4.9)
		k.cilindro(p, 0.14, 0.12, 0.0, 4.6, 6, "metal", HIERRO, 1.0, false)
		k.col_cilindro(p, 0.2, 4.6)
		if not k.lejos:
			# cariátide estilizada a media columna
			_cariatide(k, p + Vector3(0, 0.9, 0))
	# techo: cornisa, cúpula acampanada y remate
	k.torno([Vector2(5.4, 6.5), Vector2(5.8, 6.7), Vector2(5.8, 7.0), Vector2(5.0, 7.1), Vector2(3.6, 8.2),
		Vector2(2.2, 9.6), Vector2(1.0, 10.4), Vector2(0.35, 10.8), Vector2(0.0, 11.6)], k.lados(16), "metal", HIERRO, 2.0)
	k.torno([Vector2(5.4, 6.5), Vector2(0.0, 6.5)], k.lados(8), "liso", Color(0.85, 0.82, 0.7), 2.0, 22.5)
	# escalinatas: 10 escalones de 19 cm desde la orilla del basamento (apotema
	# del octágono de 5.9 m) hacia afuera
	var apotema := 5.9 * cos(PI / 8.0)
	for lado: float in ([] if k.lejos else [1.0, -1.0]):
		k.escalones(Vector3(apotema * lado, 0, 0), -90.0 * lado, 2.6, 0.32, ALTO_PISO / 10.0, 10, "piso",
			KitMonumento.CANTERA_GRIS)
	# barandal (cara por cara, abierto en las entradas)
	for m in 8:
		if m in ENTRADAS:
			continue
		var a0 := deg_to_rad(22.5 + 45.0 * m)
		var a1 := deg_to_rad(22.5 + 45.0 * (m + 1))
		var pa := Vector3(cos(a0), 0, sin(a0)) * R_BARANDAL
		var pb := Vector3(cos(a1), 0, sin(a1)) * R_BARANDAL
		var n := Vector3(cos((a0 + a1) * 0.5), 0, sin((a0 + a1) * 0.5))
		if not k.lejos:
			k.panel(pa, pb, ALTO_PISO, ALTO_PISO + 1.0, n, "arcada", HIERRO, 1.2)
			k.panel(pb, pa, ALTO_PISO, ALTO_PISO + 1.0, -n, "arcada", HIERRO, 1.2)
			k.barra(pa + Vector3(0, ALTO_PISO + 1.0, 0), pb + Vector3(0, ALTO_PISO + 1.0, 0), 0.04, 4, "metal", HIERRO)
		var d := pb - pa
		k.col_caja((pa + pb) * 0.5 + Vector3(0, ALTO_PISO + 0.55, 0), Vector3(d.length(), 1.1, 0.12),
			-rad_to_deg(atan2(d.z, d.x)), true)


func _cariatide(k: KitMonumento, p: Vector3) -> void:
	k.con(Transform3D(Basis.IDENTITY, p), func() -> void:
		k.torno([Vector2(0.28, 0.0), Vector2(0.22, 1.1), Vector2(0.26, 1.4), Vector2(0.12, 1.55), Vector2(0.15, 1.75), Vector2(0.0, 1.85)],
			6, "bronce", KitMonumento.BRONCE_OSCURO, 1.0)
	)
