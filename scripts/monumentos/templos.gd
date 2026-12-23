class_name Templos
extends Node3D
## Templos de OSM sin modelo propio, armados en tiempo de juego con
## TemploGenerico a partir de mapa/monumentos/templos.json (lo genera
## mapa/monumentos/templos_osm.py; correcciones a mano en templos_manual.json).
## Lo crea el nodo Monumentos (hijo suyo, mismo `ciudad`).
## - De cerca (< radio_cerca_m): malla de detalle por templo, armada en un
##   hilo (WorkerThreadPool) de a una, liberada pasando radio_suelta_m.
## - De lejos: una sola malla por celda de `celda_m` con la versión lejana de
##   todos sus templos (torres y cúpulas en el horizonte con pocas draw calls),
##   hasta radio_lejos_m.
## - Colisión: la de la caja del edificio que ya está en los cuadros (misma
##   huella); el templo se dibuja encima, un poco más grande.
## - Se asienta sobre el relieve como los edificios (en la web espera a que
##   llegue su cuadro de relieve).

@export var ruta_datos := "res://mapa/monumentos/templos.json"
@export var radio_cerca_m := 320.0
@export var radio_suelta_m := 420.0
@export var radio_lejos_m := 2000.0
@export var celda_m := 2000.0
@export var intervalo_s := 0.25
@export var prioridad_relieve := 45.0

var ciudad: Ciudad
var _t: Array[Dictionary] = []
var _celdas := {}        # Vector2i -> Array[int] (índices de _t)
var _cerca := {}         # índice -> MeshInstance3D
var _lejos := {}         # Vector2i -> MeshInstance3D
var _mat: Material
var _reloj := 0.0
var _tarea_id := -1      # WorkerThreadPool (las mallas se arman en un hilo)
var _tarea := {}


func _ready() -> void:
	if not FileAccess.file_exists(ruta_datos):
		return
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(ruta_datos))
	if not d is Dictionary:
		push_warning("Templos: %s ilegible" % ruta_datos)
		return
	_mat = load("res://recursos/mat_monumentos.tres")
	for t: Dictionary in d.get("templos", []):
		t["base"] = NAN
		var hs := PackedVector2Array()
		var giro := Basis(Vector3.UP, deg_to_rad(float(t["rot"])))
		for q in t["huella"]:
			var w := giro * Vector3(float(q[0]), 0, float(q[1]))
			hs.append(Vector2(float(t["x"]) + w.x, float(t["z"]) + w.z))
		t["huella_real"] = hs
		var i := _t.size()
		_t.append(t)
		var c := _celda(float(t["x"]), float(t["z"]))
		if not _celdas.has(c):
			_celdas[c] = []
		_celdas[c].append(i)
	if ciudad:
		ciudad.origen_movido.connect(_recorrer)


func cuantos() -> int:
	return _t.size()


func _process(delta: float) -> void:
	if ciudad == null or ciudad.objetivo == null or _t.is_empty():
		return
	_reloj += delta
	if _reloj < intervalo_s:
		return
	_reloj = 0.0
	var yo := ciudad.a_real(ciudad.objetivo.global_position)
	# soltar lo que quedó lejos
	for i in _cerca.keys():
		if _dist(yo, _t[i]) > radio_suelta_m:
			_cerca[i].queue_free()
			_cerca.erase(i)
	for c in _lejos.keys():
		if _dist_celda(yo, c) > radio_lejos_m + celda_m:
			_lejos[c].queue_free()
			_lejos.erase(c)
	# armar mallas en un hilo, de a una (una de cerca tarda ~10-40 ms)
	if _tarea_id >= 0:
		if not WorkerThreadPool.is_task_completed(_tarea_id):
			return
		WorkerThreadPool.wait_for_task_completion(_tarea_id)
		_tarea_id = -1
		_terminar_tarea(yo)
	# de cerca: el más cercano que falte
	var yo_c := _celda(yo.x, yo.z)
	var mejor := -1
	var dmejor := radio_cerca_m
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for i in _celdas.get(yo_c + Vector2i(dx, dz), []):
				var d := _dist(yo, _t[i])
				if not _cerca.has(i) and d < dmejor and _asentar(_t[i]):
					mejor = i
					dmejor = d
	if mejor >= 0:
		_lanzar({"tipo": "cerca", "clave": mejor, "idx": [mejor]})
		return
	# de lejos: una celda a la vez
	var n := int(ceil(radio_lejos_m / celda_m))
	for dx in range(-n, n + 1):
		for dz in range(-n, n + 1):
			var c := yo_c + Vector2i(dx, dz)
			if _lejos.has(c) or not _celdas.has(c) or _dist_celda(yo, c) > radio_lejos_m:
				continue
			var listos := true
			for i in _celdas[c]:
				listos = _asentar(_t[i]) and listos
			if listos:
				_lanzar({"tipo": "lejos", "clave": c, "idx": _celdas[c]})
				return


func _lanzar(tarea: Dictionary) -> void:
	_tarea = tarea
	var lejos: bool = tarea["tipo"] == "lejos"
	_tarea_id = WorkerThreadPool.add_task(func() -> void: tarea["malla"] = _malla(tarea["idx"], lejos), false, "templo")


func _terminar_tarea(yo: Vector3) -> void:
	var m: ArrayMesh = _tarea.get("malla")
	if m == null:
		return
	if _tarea["tipo"] == "cerca":
		var i: int = _tarea["clave"]
		if not _cerca.has(i) and _dist(yo, _t[i]) < radio_suelta_m:
			_cerca[i] = _instancia(m, _t[i])
	else:
		var c: Vector2i = _tarea["clave"]
		if _lejos.has(c):
			return
		var mi := MeshInstance3D.new()
		mi.name = "TemplosLejos_%d_%d" % [c.x, c.y]
		mi.mesh = m
		mi.material_override = _mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = radio_lejos_m + celda_m
		add_child(mi)
		mi.position = -_origen()
		_lejos[c] = mi
	_tarea = {}


func _exit_tree() -> void:
	if _tarea_id >= 0:
		WorkerThreadPool.wait_for_task_completion(_tarea_id)
		_tarea_id = -1


## Malla de uno o varios templos; la lejana va en coordenadas reales (la celda
## entera en una malla), la de cerca en el marco del templo.
func _malla(idx: Array, lejos: bool) -> ArrayMesh:
	var k := KitMonumento.new(lejos)
	for i in idx:
		var t: Dictionary = _t[i]
		var xf := Transform3D.IDENTITY
		if lejos:
			xf = Transform3D(Basis(Vector3.UP, deg_to_rad(float(t["rot"]))), Vector3(float(t["x"]), float(t["base"]), float(t["z"])))
		k.con(xf, func() -> void: TemploGenerico.construir(k, t))
	return k.terminar()


func _instancia(m: ArrayMesh, t: Dictionary) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "Templo"
	mi.mesh = m
	mi.material_override = _mat
	mi.visibility_range_end = radio_suelta_m + 100.0
	add_child(mi)
	mi.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(float(t["rot"]))),
		Vector3(float(t["x"]), float(t["base"]), float(t["z"])) - _origen())
	return mi


## Base sobre el relieve como la de los edificios de los cuadros: mínimo de la
## huella + 30 % del desnivel (tope 1.2 m). false si el relieve no ha llegado.
func _asentar(t: Dictionary) -> bool:
	if not is_nan(float(t["base"])):
		return true
	var hs: PackedVector2Array = t["huella_real"]
	var listo := true
	for p in hs:
		listo = Relieve.lista(p.x, p.y, prioridad_relieve) and listo
	if not listo:
		return false
	var lo := INF
	var hi := -INF
	for p in hs:
		var h := Relieve.altura(p.x, p.y)
		lo = minf(lo, h)
		hi = maxf(hi, h)
	t["base"] = lo + minf((hi - lo) * 0.3, 1.2)
	return true


## Nombre del templo cuya huella está a menos de `radio` m de p (real), o "".
func nombre_cerca(p: Vector3, radio := 25.0) -> Array:
	var q := Vector2(p.x, p.z)
	var mejor := ""
	var dmin := INF
	var c := _celda(p.x, p.z)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for i in _celdas.get(c + Vector2i(dx, dz), []):
				var t: Dictionary = _t[i]
				if Vector2(float(t["x"]) - q.x, float(t["z"]) - q.y).length() > float(t["largo"]) + radio:
					continue
				var pol: PackedVector2Array = t["huella_real"]
				var d := 0.0
				if not Geometry2D.is_point_in_polygon(q, pol):
					d = INF
					for j in pol.size():
						d = minf(d, q.distance_to(Geometry2D.get_closest_point_to_segment(q, pol[j], pol[(j + 1) % pol.size()])))
				if d < radio and d < dmin:
					dmin = d
					mejor = t["nombre"]
	return [mejor, dmin]


func estadisticas() -> Dictionary:
	return {"templos": _t.size(), "cerca": _cerca.size(), "celdas_lejos": _lejos.size()}


func _celda(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / celda_m), floori(z / celda_m))


func _dist(p: Vector3, t: Dictionary) -> float:
	return Vector2(p.x - float(t["x"]), p.z - float(t["z"])).length()


func _dist_celda(p: Vector3, c: Vector2i) -> float:
	var centro := (Vector2(c) + Vector2(0.5, 0.5)) * celda_m
	return maxf(0.0, Vector2(p.x, p.z).distance_to(centro) - celda_m * 0.7)


func _origen() -> Vector3:
	return ciudad.origen if ciudad else Vector3.ZERO


func _recorrer(d: Vector3) -> void:
	for n in get_children():
		(n as Node3D).position -= d
