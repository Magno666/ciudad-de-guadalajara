class_name BanquetasDentro
extends RefCounted
## Qué tramos de banqueta de un cuadro pasan por ADENTRO de un edificio (huellas
## ML o del relleno encimadas en la banqueta). El rayo de Peatones._libre no los
## ve: la colisión de los edificios es solo de muros, y un tramo que va todo por
## dentro no cruza ninguno. Se revisa con los polígonos del intermedio
## (mapa/intermedio/c_I_J.json, "edificios"), en un hilo: solo lee archivo y
## hace cuentas (nada de nodos ni del servidor de física).


## `tramos` = pares (a, b) en coordenadas REALES (x, z). Devuelve los índices de
## par (0, 1, 2…) que tienen algún punto (cada `paso` m) a más de `margen` m
## dentro de un edificio.
static func calcular(ruta_json: String, tramos: PackedVector2Array, margen: float, paso: float) -> PackedInt32Array:
	var dentro := PackedInt32Array()
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(ruta_json))
	if not d is Dictionary:
		return dentro
	const CELDA := 25.0
	var polis: Array[PackedVector2Array] = []
	var rejilla := {}  # Vector2i -> PackedInt32Array de polígonos
	for e: Dictionary in d.get("edificios", []):
		var pol := PackedVector2Array()
		for q in e.get("p", []):
			pol.append(Vector2(float(q[0]), float(q[1])))
		if pol.size() < 3:
			continue
		var minimo := pol[0]
		var maximo := pol[0]
		for q in pol:
			minimo = minimo.min(q)
			maximo = maximo.max(q)
		var idx := polis.size()
		polis.append(pol)
		for cx in range(floori(minimo.x / CELDA), floori(maximo.x / CELDA) + 1):
			for cz in range(floori(minimo.y / CELDA), floori(maximo.y / CELDA) + 1):
				var c := Vector2i(cx, cz)
				var lista: PackedInt32Array = rejilla.get(c, PackedInt32Array())
				lista.append(idx)
				rejilla[c] = lista
	for t in range(0, tramos.size() - 1, 2):
		var a := tramos[t]
		var b := tramos[t + 1]
		var n := maxi(1, ceili(a.distance_to(b) / paso))
		for i in n + 1:
			var p := a.lerp(b, float(i) / n)
			var c := Vector2i(floori(p.x / CELDA), floori(p.y / CELDA))
			var hay := false
			for k in rejilla.get(c, PackedInt32Array()):
				if _profundidad(p, polis[k]) > margen:
					hay = true
					break
			if hay:
				dentro.append(t / 2)
				break
	return dentro


## Metros que `p` queda adentro del polígono (0 si está afuera).
static func _profundidad(p: Vector2, pol: PackedVector2Array) -> float:
	var adentro := false
	var n := pol.size()
	var j := n - 1
	for i in n:
		var a := pol[i]
		var b := pol[j]
		if (a.y > p.y) != (b.y > p.y) and p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x:
			adentro = not adentro
		j = i
	if not adentro:
		return 0.0
	var dmin := INF
	for i in n:
		var a := pol[i]
		var ab := pol[(i + 1) % n] - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.000001), 0.0, 1.0)
		dmin = minf(dmin, p.distance_to(a + ab * t))
	return dmin
