class_name RedPersecucion
extends RefCounted
## Red de calles para las patrullas: una RedCalles propia (con más tipos que
## el tránsito: andadores y calles de servicio, porque el jugador se mete por
## ahí) solo de los cuadros alrededor del jugador, y un AStar2D que se
## actualiza por cuadro (sin rehacerlo todo). Coordenadas REALES.

var red: RedCalles
var astar := AStar2D.new()
var costo_us := 0                      ## última carga/descarga de un cuadro
var _tam := 250.0
var _aparicion := {}                   ## tipos donde pueden aparecer patrullas
var _id_de := {}                       ## clave de nodo (Vector2i) -> id del AStar
var _sig_id := 0
var _aristas_de := {}                  ## cuadro -> Array[int] de aristas
var _intentados := {}                  ## cuadro -> true (con o sin JSON)


func _init(tipos: PackedStringArray, tipos_aparicion: PackedStringArray, tam_cuadro: float) -> void:
	red = RedCalles.new(tipos, 0.0)
	_tam = tam_cuadro
	for t in tipos_aparicion:
		_aparicion[t] = true


func cuadro_de(real: Vector2) -> Vector2i:
	return Vector2i(floori(real.x / _tam), floori(real.y / _tam))


## Carga (a lo más `por_vez` cuadros) los que faltan a `radio` cuadros del
## centro y quita los que quedaron a más de `radio + 1`. Solo carga cuadros que
## `cargados` (los de Ciudad) ya tengan, para que haya colisión.
func actualizar(centro_real: Vector2, radio: int, por_vez: int, cargados: Dictionary) -> void:
	var c := cuadro_de(centro_real)
	for k: Vector2i in _intentados.keys():
		if maxi(absi(k.x - c.x), absi(k.y - c.y)) > radio + 1 or not cargados.has(k):
			_quitar(k)
	var n := 0
	for dx in range(-radio, radio + 1):
		for dz in range(-radio, radio + 1):
			var k := c + Vector2i(dx, dz)
			if _intentados.has(k) or not cargados.has(k):
				continue
			_agregar(k)
			n += 1
			if n >= por_vez:
				return


func _agregar(k: Vector2i) -> void:
	var t0 := Time.get_ticks_usec()
	_intentados[k] = true
	var antes := red._siguiente_id
	if not red.agregar_cuadro(k):
		_intentados.erase(k)   # sin JSON todavía: se reintenta en otra llamada
		return
	var ids: Array[int] = []
	for id in range(antes, red._siguiente_id):
		if not red.aristas.has(id):
			continue
		ids.append(id)
		var e: Dictionary = red.aristas[id]
		var a := _punto(e.a)
		var b := _punto(e.b)
		if a != b:
			astar.connect_points(a, b)
	_aristas_de[k] = ids
	costo_us = Time.get_ticks_usec() - t0


func _punto(clave: Vector2i) -> int:
	if _id_de.has(clave):
		return _id_de[clave]
	var id := _sig_id
	_sig_id += 1
	_id_de[clave] = id
	astar.add_point(id, red.pos(clave))
	return id


func _quitar(k: Vector2i) -> void:
	_intentados.erase(k)
	var ids: Array = _aristas_de.get(k, [])
	_aristas_de.erase(k)
	var tocados := {}
	for id: int in ids:
		var e: Dictionary = red.aristas.get(id, {})
		if e.is_empty():
			continue
		tocados[e.a] = true
		tocados[e.b] = true
		if _id_de.has(e.a) and _id_de.has(e.b):
			astar.disconnect_points(_id_de[e.a], _id_de[e.b])
	red.quitar_cuadro(k)
	for clave: Vector2i in tocados:
		if not red.nodos.has(clave) and _id_de.has(clave):
			astar.remove_point(_id_de[clave])
			_id_de.erase(clave)


## Ruta de `desde` a `hasta` por las calles: sale por una punta de la calle
## donde va (no por el cruce más cercano en línea recta, que puede estar tras
## una manzana) y llega al punto de la calle más cercano a `hasta`. Vacía si
## van por la misma calle (ir derecho) o si no hay red.
func camino(desde: Vector2, hasta: Vector2) -> PackedVector2Array:
	var vacio := PackedVector2Array()
	if astar.get_point_count() == 0:
		return vacio
	var ed := red.arista_cercana(desde, _tam)
	var eh := red.arista_cercana(hasta, _tam)
	if ed[0] < 0 or eh[0] < 0:
		return vacio
	if ed[0] == eh[0]:
		return vacio
	var e1: Dictionary = red.aristas[ed[0]]
	var e2: Dictionary = red.aristas[eh[0]]
	var llegada := red.pos(e2.a).lerp(red.pos(e2.b), float(eh[1]))
	var mejor := vacio
	var mejor_l := INF
	for x: Vector2i in [e1.a, e1.b]:
		for y: Vector2i in [e2.a, e2.b]:
			if not _id_de.has(x) or not _id_de.has(y):
				continue
			var ruta := astar.get_point_path(_id_de[x], _id_de[y])
			if ruta.is_empty():
				continue
			var l := desde.distance_to(ruta[0]) + ruta[ruta.size() - 1].distance_to(llegada)
			for k in range(1, ruta.size()):
				l += ruta[k - 1].distance_to(ruta[k])
			if l < mejor_l:
				mejor_l = l
				mejor = ruta
	if not mejor.is_empty():
		mejor.append(llegada)
	return mejor


## Un lugar al azar sobre una calle de carros entre `r_min` y `r_max` de
## `centro`: [posición real, dirección real] o [] si no salió en este intento.
func lugar_al_azar(centro: Vector2, r_min: float, r_max: float, azar: RandomNumberGenerator) -> Array:
	if _aristas_de.is_empty():
		return []
	var cuadros := _aristas_de.keys()
	var lista: Array = _aristas_de[cuadros[azar.randi() % cuadros.size()]]
	if lista.is_empty():
		return []
	var e: Dictionary = red.aristas.get(lista[azar.randi() % lista.size()], {})
	if e.is_empty() or not _aparicion.has(e.t):
		return []
	var a := red.pos(e.a)
	var b := red.pos(e.b)
	var q := a.lerp(b, azar.randf_range(0.15, 0.85))
	var d := q.distance_to(centro)
	if d < r_min or d > r_max:
		return []
	return [q, (b - a).normalized()]


func cantidad_nodos() -> int:
	return astar.get_point_count()
