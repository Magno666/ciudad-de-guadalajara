extends RefCounted
## Estadio Jalisco (1960). Huella OSM relation 9093295: óvalo de ~225 × 195 m.
## Tazón de concreto con gradas, muro exterior con arcos, cancha y cuatro torres
## de luz. Local: eje mayor en x (semiejes 112 × 97 m).

const CO := KitMonumento.CONCRETO
const A := 112.0
const B := 97.0


func construir(k: KitMonumento) -> void:
	var esc := Transform3D(Basis.from_scale(Vector3(A / 100.0, 1.0, B / 100.0)), Vector3.ZERO)
	var nl := k.lados(48)
	k.con(esc, func() -> void:
		# muro exterior con arcos
		k.torno([Vector2(100.0, -3.0), Vector2(100.0, 26.0)], nl, "arcada", CO, 13.0, 0.0, true)
		# remate y gradas (bajan hacia la cancha)
		k.torno([Vector2(100.0, 26.0), Vector2(100.8, 26.6), Vector2(100.8, 27.4), Vector2(97.0, 27.4)], nl, "liso", CO.lightened(0.05), 4.0, 0.0, true)
		k.torno([Vector2(97.0, 27.4), Vector2(78.0, 13.0), Vector2(76.0, 12.0), Vector2(62.0, 2.0), Vector2(61.0, 1.0)],
			nl, "concreto", Color(0.62, 0.62, 0.66), 2.0, 0.0, true)
		# cancha
		k.torno([Vector2(61.0, 1.0), Vector2(61.0, 0.3)], nl, "liso", CO.darkened(0.2), 2.0)
		k.torno([Vector2(61.0, 0.3), Vector2(0.0, 0.3)], nl, "pasto", Color.WHITE, 8.0)
	)
	# colisión: muro exterior en tramos
	var n := 28
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var p0 := Vector2(cos(a0) * A, sin(a0) * B)
		var p1 := Vector2(cos(a1) * A, sin(a1) * B)
		var d := p1 - p0
		var c := (p0 + p1) * 0.5
		k.col_caja(Vector3(c.x, 13.0, c.y), Vector3(d.length() + 0.5, 26.0, 2.0), -rad_to_deg(atan2(d.y, d.x)))
	# torres de luz
	for i in 4:
		var a := TAU * i / 4.0 + PI * 0.25
		var p := Vector3(cos(a) * (A + 4.0), 0, sin(a) * (B + 4.0))
		k.barra(p, p + Vector3(0, 52.0, 0), 1.0, 6, "metal", Color(0.7, 0.7, 0.72), 4.0)
		k.caja(p + Vector3(0, 53.0, 0), Vector3(7.0, 4.0, 1.2), "vidrio", Color.WHITE, 2.0)
		k.col_cilindro(p, 1.1, 52.0)
	if k.lejos:
		return
	# líneas de la cancha (tiras blancas)
	k.caja(Vector3(0, 0.33, 0), Vector3(0.15, 0.05, 68.0), "liso", Color.WHITE)
	for s: float in [-1.0, 1.0]:
		k.caja(Vector3(52.5 * s, 0.33, 0), Vector3(0.15, 0.05, 68.0), "liso", Color.WHITE)
		k.caja(Vector3(0, 0.33, 34.0 * s), Vector3(105.0, 0.05, 0.15), "liso", Color.WHITE)
		# porterías
		k.caja(Vector3(53.0 * s, 1.2, 0), Vector3(0.2, 2.4, 7.3), "metal", Color.WHITE)
