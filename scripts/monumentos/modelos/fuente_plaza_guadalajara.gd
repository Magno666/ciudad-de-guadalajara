extends RefCounted
## Fuente de la Plaza Guadalajara (antes Plaza de los Laureles), al poniente de
## la Catedral (OSM way 1442726829). Mediados del s. XX, atribuida al arq.
## Ignacio Díaz Morales. Según el informe de restauración del Ayuntamiento
## (2021): fosa circular; vaso cilíndrico central forrado de mármol marfil y café
## claro con cuatro conchas que vierten a la fosa; del vaso sube un fuste de
## hierro que se adelgaza y lleva el EMBLEMA de bronce (4.6 m): encamisado de
## cobre, la «perla» (esfera de aluminio gris), raíces, cuatro leones rampantes
## alrededor del árbol (agarrados al tronco por las patas delanteras), tronco,
## fronda de 16 gajos y banderín de lámina con las cruces del escudo, rojo.
## Alto total ~8 m (estimado del andamio de la restauración).

const MARMOL := Color(0.86, 0.8, 0.68)
const MARMOL_CAFE := Color(0.7, 0.58, 0.44)
const BR := Color(0.3, 0.24, 0.16)
const COBRE := Color(0.55, 0.34, 0.2)
const ALUMINIO := Color(0.72, 0.72, 0.74)
const R := 8.0


func construir(k: KitMonumento) -> void:
	Fuente.vaso_redondo(k, Vector3.ZERO, R, 0.55, 0.45, KitMonumento.CANTERA, k.lados(28))
	# vaso central de mármol con franja café
	k.cilindro(Vector3.ZERO, 1.7, 1.7, 0.0, 1.0, k.lados(18), "liso", MARMOL, 2.0)
	k.cilindro(Vector3.ZERO, 1.75, 1.75, 0.45, 0.6, k.lados(18), "liso", MARMOL_CAFE, 2.0, false)
	k.cilindro(Vector3.ZERO, 1.8, 1.8, 1.0, 1.15, k.lados(18), "liso", MARMOL, 2.0)
	k.torno([Vector2(1.6, 1.05), Vector2(0.0, 1.05)], k.lados(18), "agua", Color.WHITE, 2.0)
	k.col_cilindro(Vector3.ZERO, 1.8, 1.15)
	# fuste de hierro que se adelgaza
	k.cilindro(Vector3(0, 1.1, 0), 0.24, 0.12, 0.0, 2.4, 8, "metal", Color(0.18, 0.18, 0.17), 1.0)
	if k.lejos:
		k.cilindro(Vector3(0, 3.5, 0), 0.9, 0.9, 0.0, 4.4, 6, "bronce", BR, 1.0)
		return
	# cuatro conchas que vierten a la fosa
	for i in 4:
		var a := TAU * i / 4.0 + PI * 0.25
		var d := Vector3(cos(a), 0, sin(a))
		k.con(Transform3D(Basis(Vector3.UP, -a + PI * 0.5), d * 1.85 + Vector3(0, 0.55, 0)), func() -> void:
			k.cilindro(Vector3.ZERO, 0.45, 0.1, 0.0, 0.25, 7, "liso", MARMOL, 0.6)
		)
		Fuente.chorro(k, d * 2.2 + Vector3(0, 0.7, 0), d * 3.3 + Vector3(0, 0.4, 0), 0.06, 0.1)
	var y := 3.5
	# encamisado de cobre y la perla de aluminio
	k.cilindro(Vector3(0, y, 0), 0.2, 0.26, 0.0, 0.5, 8, "metal", COBRE, 0.6)
	k.esfera(Vector3(0, y + 0.85, 0), 0.45, 10, "metal", ALUMINIO)
	# raíces y tronco
	var yt := y + 1.2
	for r in 6:
		var a := TAU * r / 6.0
		k.barra(Vector3(0, yt + 0.35, 0), Vector3(cos(a) * 0.4, yt, sin(a) * 0.4), 0.05, 4, "bronce", BR)
	k.cilindro(Vector3(0, yt, 0), 0.16, 0.11, 0.0, 2.3, 8, "bronce", BR, 0.8)
	# cuatro leones rampantes alrededor del tronco, mirándolo
	for i in 4:
		var a := TAU * i / 4.0
		var d := Vector3(cos(a), 0, sin(a))
		Animal.leon(k, Vector3(0, yt - 0.05, 0) + d * 0.78, rad_to_deg(atan2(-d.x, -d.z)),
			{"pose": "rampante", "alto": 1.45, "color": BR})
	# fronda de 16 gajos
	var yf := yt + 2.5
	for i in 16:
		var a := TAU * i / 16.0
		var d := Vector3(cos(a), 0, sin(a))
		k.barra(Vector3(0, yf - 0.25, 0) + d * 0.15, Vector3(0, yf + 0.35, 0) + d * 0.75, 0.13, 4, "bronce", BR.lightened(0.08))
	k.esfera(Vector3(0, yf + 0.15, 0), 0.6, 8, "bronce", BR.lightened(0.05))
	# banderín rojo con las cruces caladas (mástil corto)
	k.barra(Vector3(0, yf + 0.6, 0), Vector3(0, yf + 1.6, 0), 0.025, 4, "metal", Color(0.2, 0.2, 0.2))
	k.caja(Vector3(0, yf + 1.35, 0.32), Vector3(0.03, 0.42, 0.6), "liso", Color(0.62, 0.12, 0.1), 0.5)
	for j in 3:
		k.caja(Vector3(0.02, yf + 1.35, 0.15 + j * 0.17), Vector3(0.02, 0.12, 0.03), "liso", Color(0.85, 0.7, 0.3), 0.3)
		k.caja(Vector3(0.02, yf + 1.35, 0.15 + j * 0.17), Vector3(0.02, 0.03, 0.12), "liso", Color(0.85, 0.7, 0.3), 0.3)
