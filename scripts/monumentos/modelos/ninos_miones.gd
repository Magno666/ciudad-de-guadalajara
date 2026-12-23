extends RefCounted
## Fuente de los Niños Miones (oficialmente «de los Niños Traviesos»), Miguel
## Miramontes, 1982 (en.wikipedia; OSM way 547126071, Q108583763). Andador entre
## el Teatro Degollado y la Plaza Tapatía.
## Cuatro niños de bronce desnudos (~0.9 m), cada uno en su pedestal cúbico de
## piedra en una esquina de un vaso rectangular bajo cubierto por una rejilla, y
## cada uno echa su chorro en arco hacia el centro. Posturas (fotos de Commons):
## uno sentado en el borde con las piernas colgando, uno de pie de frente, uno
## en cuclillas con un brazo sobre la cabeza y uno de pie de espaldas.
## Medidas estimadas de fotos (no publicadas). Reja baja alrededor.

const PIEDRA := KitMonumento.CANTERA
const BR := Color(0.42, 0.33, 0.21)  # bronce oscuro (más claro que la foto para que se lea la figura)
const LX := 2.0  # medio largo del vaso (x)
const LZ := 1.5
const PED := 0.75  # alto del pedestal


func construir(k: KitMonumento) -> void:
	var pol := KitMonumento.rect(-LX, -LZ, LX, LZ)
	# vaso a ras de piso: agua y rejilla de cuadros concéntricos
	k.prisma(pol, -0.3, 0.12, "agua", Color.WHITE, 4.0)
	k.col_muros(pol, 0.0, 0.3, 0.2)
	for i in 3:
		var m := 0.35 + i * 0.45
		for r: PackedVector2Array in [KitMonumento.rect(-LX + m, -LZ + m, LX - m, LZ - m)]:
			for j in 4:
				var a := r[j]
				var b := r[(j + 1) % 4]
				k.barra(Vector3(a.x, 0.16 + i * 0.05, a.y), Vector3(b.x, 0.16 + i * 0.05, b.y), 0.025, 3, "metal", Color(0.15, 0.15, 0.15))
	# pedestales en las esquinas
	var esquinas := [Vector2(-LX, -LZ), Vector2(LX, -LZ), Vector2(LX, LZ), Vector2(-LX, LZ)]
	for e: Vector2 in esquinas:
		# pedestal de cantera labrada: zócalo, dado con tablero y cornisa
		k.caja(Vector3(e.x, 0.12, e.y), Vector3(0.8, 0.2, 0.8), "liso", PIEDRA.darkened(0.12), 1.0)
		k.caja(Vector3(e.x, 0.42, e.y), Vector3(0.62, 0.5, 0.62), "liso", PIEDRA.darkened(0.08), 1.0)
		k.caja(Vector3(e.x, 0.42, e.y), Vector3(0.68, 0.3, 0.68), "liso", PIEDRA.darkened(0.02), 0.6)
		k.caja(Vector3(e.x, PED - 0.06, e.y), Vector3(0.78, 0.1, 0.78), "liso", PIEDRA.darkened(0.05), 1.0)
		k.col_caja(Vector3(e.x, PED * 0.5, e.y), Vector3(0.8, PED, 0.8))
	# reja baja alrededor (a 1.2 m del vaso)
	var rj := KitMonumento.rect(-LX - 1.4, -LZ - 1.4, LX + 1.4, LZ + 1.4)
	for j in 4:
		var a := rj[j]
		var b := rj[(j + 1) % 4]
		k.barra(Vector3(a.x, 0.75, a.y), Vector3(b.x, 0.75, b.y), 0.03, 3, "metal", Color(0.08, 0.08, 0.08))
		k.barra(Vector3(a.x, 0.15, a.y), Vector3(b.x, 0.15, b.y), 0.03, 3, "metal", Color(0.08, 0.08, 0.08))
		if not k.lejos:
			var n := int(a.distance_to(b) / 0.5)
			for t in n + 1:
				var q := a.lerp(b, float(t) / n)
				k.barra(Vector3(q.x, 0.0, q.y), Vector3(q.x, 0.82, q.y), 0.014, 3, "metal", Color(0.08, 0.08, 0.08))
	k.col_muros(rj, 0.0, 0.8, 0.1)
	if k.lejos:
		for e: Vector2 in esquinas:
			k.caja(Vector3(e.x, PED + 0.4, e.y), Vector3(0.3, 0.8, 0.25), "bronce", BR, 0.5)
		return
	# los cuatro niños, cada uno con su pose, mirando al centro del vaso
	var poses := [
		{"pose": "sentado_borde", "gesto": "orina"},
		{"pose": "de_pie", "gesto": "orina"},
		{"pose": "cuclillas", "gesto": "mano_arriba"},
		{"pose": "de_pie", "gesto": "orina", "pelo": "rizado"},
	]
	for i in 4:
		var e: Vector2 = esquinas[i]
		var hacia := -Vector3(e.x, 0, e.y).normalized()
		var giro := rad_to_deg(atan2(hacia.x, hacia.z))
		var p: Dictionary = {"alto": 1.2, "cabeza": 1.5, "atuendo": "desnudo", "pelo": "rizado", "robusto": 1.0, "panza": true, "color": BR}
		p.merge(poses[i], true)
		var pie := Vector3(e.x, PED, e.y) - hacia * 0.1
		if i == 0:
			# sentado en el borde que da al agua: el asiento (cadera) a la altura del pedestal
			pie = Vector3(e.x, PED - 0.5 * 1.2 / 1.8, e.y) + hacia * 0.22
		Estatua.figura(k, pie, giro, p)
		# chorro en arco hacia el centro
		var s := 1.2 / 1.8
		var sale := pie + Vector3(0, (0.5 if i == 0 else (0.42 if i == 2 else 0.88)) * s, 0) + hacia * 0.12
		Fuente.chorro(k, sale, Vector3(e.x, 0.14, e.y) + hacia * 1.5, 0.028, 0.3)
