class_name RedCalles
extends RefCounted
## Red de calles para el tránsito, armada en tiempo de ejecución con los tramos
## de `mapa/intermedio/c_I_J.json` ("calles": t=tipo, w=ancho, s=[x0,z0,x1,z1])
## de los cuadros cargados. Todo en coordenadas REALES del mapa (Vector2 x,z;
## origen = Catedral), así el recentrado del origen no la toca.
##
## Nodos: puntas de tramo (las comparten los tramos de una misma vía y los de
## vías que se cruzan, porque son el mismo nodo de OSM). Sin datos de sentido
## (oneway): todas las calles se toman de doble sentido.

const RUTA := "res://mapa/intermedio/c_%d_%d.json"

## clave (Vector2i en decímetros) -> {"p": Vector2, "ar": Array[int]}
var nodos := {}
## id -> {"a": clave, "b": clave, "w": ancho, "t": tipo, "largo": m, "k": cuadro}
var aristas := {}
var _por_cuadro := {}   # Vector2i -> Array[int] de aristas
var _desnivel := {}     # Vector2i -> Array[int] de aristas a desnivel (puente, rampa, deprimido)
var _siguiente_id := 0
var _permitidos := {}


var _ancho_min := 0.0


func _init(tipos_permitidos: PackedStringArray, ancho_minimo := 0.0) -> void:
	_ancho_min = ancho_minimo
	for t in tipos_permitidos:
		_permitidos[t] = true


static func clave(p: Vector2) -> Vector2i:
	return Vector2i(roundi(p.x * 10.0), roundi(p.y * 10.0))


func tiene_cuadro(k: Vector2i) -> bool:
	return _por_cuadro.has(k)


## Lee el JSON del cuadro y agrega sus tramos. false si el archivo no está
## (p. ej. otro proceso regenerando el mapa): se puede reintentar después.
func agregar_cuadro(k: Vector2i) -> bool:
	if _por_cuadro.has(k):
		return true
	var ruta := FuenteMapa.ruta(RUTA % [k.x, k.y])  # web: "" mientras se baja
	if ruta.is_empty() or not FileAccess.file_exists(ruta):
		return false
	var texto := FileAccess.get_file_as_string(ruta)
	if texto.is_empty():
		return false
	var datos = JSON.parse_string(texto)
	if not datos is Dictionary:
		return false
	var ids: Array[int] = []
	for c: Dictionary in datos.get("calles", []):
		if not _permitidos.has(c.get("t", "")) or float(c.get("w", 0.0)) < _ancho_min:
			continue
		var s: Array = c["s"]
		var a := Vector2(s[0], s[1])
		var b := Vector2(s[2], s[3])
		var largo := a.distance_to(b)
		if largo < 0.3:
			continue
		var ka := clave(a)
		var kb := clave(b)
		if ka == kb:
			continue
		var id := _siguiente_id
		_siguiente_id += 1
		aristas[id] = {"a": ka, "b": kb, "w": float(c["w"]), "t": str(c["t"]), "largo": largo, "k": k}
		if c.has("y"):  # paso a desnivel: [dy en a, dy en b] sobre el terreno (docs/pasos_desnivel.md)
			var y: Array = c["y"]
			if absf(float(y[0])) > 0.05 or absf(float(y[1])) > 0.05:
				aristas[id]["y"] = Vector2(float(y[0]), float(y[1]))
				if not _desnivel.has(k):
					_desnivel[k] = []
				_desnivel[k].append(id)
		_nodo(ka, a).ar.append(id)
		_nodo(kb, b).ar.append(id)
		ids.append(id)
	_por_cuadro[k] = ids
	return true


func quitar_cuadro(k: Vector2i) -> void:
	if not _por_cuadro.has(k):
		return
	for id: int in _por_cuadro[k]:
		var e: Dictionary = aristas[id]
		for kn: Vector2i in [e.a, e.b]:
			var n: Dictionary = nodos.get(kn, {})
			if n.is_empty():
				continue
			n.ar.erase(id)
			if n.ar.is_empty():
				nodos.erase(kn)
		aristas.erase(id)
	_por_cuadro.erase(k)
	_desnivel.erase(k)


func _nodo(k: Vector2i, p: Vector2) -> Dictionary:
	if not nodos.has(k):
		nodos[k] = {"p": p, "ar": []}
	return nodos[k]


func pos(k: Vector2i) -> Vector2:
	return nodos[k].p


func grado(k: Vector2i) -> int:
	return (nodos[k].ar as Array).size() if nodos.has(k) else 0


## La otra punta de la arista `id` vista desde el nodo `k`.
func otra_punta(id: int, k: Vector2i) -> Vector2i:
	var e: Dictionary = aristas[id]
	return e.b if e.a == k else e.a


## Media anchura más grande de las calles que llegan al nodo (para saber dónde
## empieza el cruce).
func media_anchura(k: Vector2i) -> float:
	var m := 0.0
	if nodos.has(k):
		for id: int in nodos[k].ar:
			m = maxf(m, float(aristas[id].w) * 0.5)
	return m


func cantidad_aristas() -> int:
	return aristas.size()


## Una arista al azar (o -1). Para elegir dónde aparece un carro: se prueban
## varias y quien llama filtra por distancia/vista.
func arista_al_azar(azar: RandomNumberGenerator) -> int:
	if aristas.is_empty():
		return -1
	# las claves de un Dictionary no son indexables sin copiar: se elige un
	# cuadro al azar y luego una de sus aristas
	var cuadros := _por_cuadro.keys()
	for _i in 4:
		var lista: Array = _por_cuadro[cuadros[azar.randi() % cuadros.size()]]
		if not lista.is_empty():
			return lista[azar.randi() % lista.size()]
	return -1


## La arista más cercana a `p` (real) entre las de los cuadros alrededor; [id, t 0..1] o [-1, 0].
func arista_cercana(p: Vector2, tam_cuadro: float) -> Array:
	var mejor := -1
	var mejor_t := 0.0
	var mejor_d := INF
	var kc := Vector2i(floori(p.x / tam_cuadro), floori(p.y / tam_cuadro))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for id: int in _por_cuadro.get(kc + Vector2i(dx, dz), []):
				var e: Dictionary = aristas[id]
				var a: Vector2 = nodos[e.a].p
				var b: Vector2 = nodos[e.b].p
				var ab := b - a
				var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
				var d := p.distance_to(a + ab * t)
				if d < mejor_d:
					mejor_d = d
					mejor = id
					mejor_t = t
	return [mejor, mejor_t]


## ¿La arista va a desnivel (puente, rampa o deprimido)?
func a_desnivel(id: int) -> bool:
	return aristas.has(id) and aristas[id].has("y")


## dy (m sobre/bajo el terreno) de la arista `id` a la altura del punto real p.
func dy_arista(id: int, p: Vector2) -> float:
	if not aristas.has(id) or not aristas[id].has("y"):
		return 0.0
	var e: Dictionary = aristas[id]
	var a: Vector2 = nodos[e.a].p
	var b: Vector2 = nodos[e.b].p
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
	var y: Vector2 = e.y
	return lerpf(y.x, y.y, t)


## En qué paso a desnivel va un carro en el punto real p con rumbo `dir`: la
## arista a desnivel que lo contiene (con su ancho), va en su mismo sentido
## (±30°) y queda a menos de 1.5 m de su altura anterior `previo` (así el de
## abajo no se sube al puente que cruza encima). [id, dy] o [-1, 0].
func desnivel_en(p: Vector2, dir: Vector2, previo: float, tam_cuadro: float) -> Array:
	var kc := Vector2i(floori(p.x / tam_cuadro), floori(p.y / tam_cuadro))
	var mejor := -1
	var mejor_dy := 0.0
	var mejor_d := INF
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for id: int in _desnivel.get(kc + Vector2i(dx, dz), []):
				var e: Dictionary = aristas[id]
				var a: Vector2 = nodos[e.a].p
				var b: Vector2 = nodos[e.b].p
				var ab := b - a
				var l2 := ab.length_squared()
				if l2 < 0.01 or absf(ab.normalized().dot(dir)) < 0.86:
					continue
				var t := clampf((p - a).dot(ab) / l2, 0.0, 1.0)
				if p.distance_to(a + ab * t) > float(e.w) * 0.5 + 1.0:
					continue
				var y: Vector2 = e.y
				var dy := lerpf(y.x, y.y, t)
				var d := absf(dy - previo)
				if d < 1.5 and d < mejor_d:
					mejor_d = d
					mejor = id
					mejor_dy = dy
	return [mejor, mejor_dy]
