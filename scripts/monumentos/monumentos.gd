class_name Monumentos
extends Node3D
## Pone los monumentos de mapa/monumentos/monumentos.json en el mundo.
## - Versión lejana (escenas/monumentos/<id>_lejos.res, < ~2 mil triángulos):
##   siempre cargada, es la silueta del monumento a lo lejos (la Catedral y La
##   Minerva se ven desde kilómetros). Se esconde cuando está la escena completa.
## - Escena completa (<id>.scn: Detalle + Lejos con visibility_range y
##   colisión): se carga en segundo plano a menos de `radio_carga_m` y se libera
##   pasando `radio_descarga_m` (streaming, como los cuadros).
## - Cada monumento se asienta sobre el relieve (Relieve.altura) igual que los
##   edificios: altura mínima de su huella + 30 % del desnivel (tope 1.2 m).
##   En la web el relieve llega por HTTP: mientras no está, el monumento queda
##   "sin asentar" y se reacomoda en cuanto llegan sus cuadros de relieve (antes
##   se asentaba una sola vez al arrancar con altura 0 y La Minerva, 38 m más
##   alta que la Catedral, quedaba enterrada completa).
## - Respeta el recentrado del origen (Ciudad.origen_movido).
## Para el letrero de ubicación: `nombre_cerca(pos_real)` (grupo "monumentos").
## Los demás templos de OSM (sin modelo propio) los pone su hijo Templos.

@export var ciudad: Ciudad
@export var radio_carga_m := 650.0
@export var radio_descarga_m := 850.0
## Más lejos de esto ni la versión lejana se dibuja (la neblina ya la tapa).
@export var radio_lejos_m := 9000.0
@export var intervalo_s := 0.5
@export var ruta_datos := "res://mapa/monumentos/monumentos.json"
## Material de la versión lejana siempre cargada: neblina propia más ligera
## (recursos/monumento_lejos.gdshader) para que se lea la silueta a lo lejos.
@export var shader_lejos: Shader = preload("res://recursos/monumento_lejos.gdshader")
## Prioridad de FuenteMapa para el relieve de los monumentos (menor = antes; los
## cuadros del jugador van con 0.5): que no le gane al piso donde está parado.
@export var prioridad_relieve := 40.0

var _mons: Array[Dictionary] = []
var _lejanos := {}     # id -> MeshInstance3D
var _cargados := {}    # id -> Node3D
var _pendientes := {}  # id -> ruta
var _reloj := 0.0
var _primera := true
var _mat_lejos: ShaderMaterial
var _sin_asentar := 0  # monumentos cuyo relieve todavía no llega (web)
var _sin_desnivel := {}  # id -> true: cargados esperando relieve para DesnivelMonumento
var templos: Templos  # los demás templos de OSM (scripts/monumentos/templos.gd)
var placas: Placas    # placas legibles de monumentos y estatuas (scripts/placas/placas.gd)


func _ready() -> void:
	add_to_group("monumentos")
	if not FileAccess.file_exists(ruta_datos):
		push_warning("Monumentos: no hay %s" % ruta_datos)
		return
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(ruta_datos))
	if not d is Dictionary:
		push_warning("Monumentos: %s ilegible" % ruta_datos)
		return
	_mat_lejos = ShaderMaterial.new()
	_mat_lejos.shader = shader_lejos
	var base: ShaderMaterial = load("res://recursos/mat_monumentos.tres")
	for p in ["atlas", "casillas", "relleno"]:
		_mat_lejos.set_shader_parameter(p, base.get_shader_parameter(p))
	# color de la neblina: global karavun_color_niebla (lo pone el nodo Cielo por hora)
	for m: Dictionary in d.get("monumentos", []):
		var escena: String = m.get("escena", "")
		if escena.is_empty() or not ResourceLoader.exists(escena):
			continue
		var info := m.duplicate()
		var b := _base(m, prioridad_relieve)
		info["asentado"] = not is_nan(b)
		if is_nan(b):
			_sin_asentar += 1
		info["pos"] = Vector3(float(m["x"]), 0.0 if is_nan(b) else b, float(m["z"]))
		info["radio"] = _radio(m)
		var hs: Array[PackedVector2Array] = []
		for e in m.get("exclusion", []):
			var pol := PackedVector2Array()
			for q in e:
				pol.append(Vector2(float(q[0]), float(q[1])))
			hs.append(pol)
		info["huellas"] = hs
		_mons.append(info)
		var ruta_lejos := escena.get_basename() + "_lejos.res"
		if ResourceLoader.exists(ruta_lejos):
			var mi := MeshInstance3D.new()
			mi.name = "Lejos_" + str(m["id"])
			mi.mesh = load(ruta_lejos)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if m.get("hito", false):
				mi.material_override = _mat_lejos_de(m)  # atraviesa la neblina; los demás, neblina normal
			# "lejos_m" (JSON): estatuas y memoriales chicos no necesitan silueta a 9 km
			mi.visibility_range_end = minf(radio_lejos_m, float(m.get("lejos_m", radio_lejos_m)))
			add_child(mi)
			mi.transform = _xf(info)
			_lejanos[m["id"]] = mi
	if ciudad:
		ciudad.origen_movido.connect(_recorrer)
	# templos de OSM sin modelo propio (generador paramétrico)
	templos = Templos.new()
	templos.name = "Templos"
	templos.ciudad = ciudad
	add_child(templos)
	# placas legibles («E · Leer placa»): recursos/placas/placas.json
	placas = Placas.new()
	placas.name = "Placas"
	placas.ciudad = ciudad
	placas.monumentos = self
	add_child(placas)


func _process(delta: float) -> void:
	if ciudad == null or ciudad.objetivo == null or _mons.is_empty():
		return
	for id in _pendientes.keys():
		var estado := ResourceLoader.load_threaded_get_status(_pendientes[id])
		if estado == ResourceLoader.THREAD_LOAD_LOADED:
			_poner(id, ResourceLoader.load_threaded_get(_pendientes[id]))
			_pendientes.erase(id)
		elif estado != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			push_warning("Monumentos: no cargó %s" % _pendientes[id])
			_pendientes.erase(id)
	_reloj += delta
	if _reloj < intervalo_s and not _primera:
		return
	_reloj = 0.0
	if _sin_asentar > 0:
		_asentar_pendientes()
	for id: String in _sin_desnivel.keys():
		_desnivel(id)
	var yo := ciudad.a_real(ciudad.objetivo.global_position)
	for m in _mons:
		var id: String = m["id"]
		var d := _distancia(yo, m)
		if d < radio_carga_m and not _cargados.has(id) and not _pendientes.has(id):
			if _primera:
				_poner(id, load(m["escena"]))  # al arrancar, de golpe (como Ciudad.cargar_ya)
			else:
				_pendientes[id] = m["escena"]
				ResourceLoader.load_threaded_request(m["escena"])
		elif d > radio_descarga_m and _cargados.has(id):
			_cargados[id].queue_free()
			_cargados.erase(id)
			if _lejanos.has(id):
				_lejanos[id].visible = true
	_primera = false


## Reacomoda los monumentos cuyo relieve ya llegó (web).
func _asentar_pendientes() -> void:
	for m in _mons:
		if m["asentado"]:
			continue
		var b := _base(m, prioridad_relieve)
		if is_nan(b):
			continue
		m["asentado"] = true
		_sin_asentar -= 1
		var pos: Vector3 = m["pos"]
		pos.y = b
		m["pos"] = pos
		var id: String = m["id"]
		if _lejanos.has(id):
			_lejanos[id].transform = _xf(m)
		if _cargados.has(id):
			_cargados[id].transform = _xf(m)
			_desnivel(id)


## Lo bajo del monumento (piso de la plaza, jardines, rejas, bancas) sobre el
## relieve: scripts/fisica/desnivel_monumento.gd. Reintenta si falta relieve.
func _desnivel(id: String) -> void:
	_sin_desnivel.erase(id)
	if not _cargados.has(id):
		return
	for m in _mons:
		if m["id"] == id:
			if not m["asentado"] or not DesnivelMonumento.aplicar(_cargados[id], id, (m["pos"] as Vector3).y, ciudad):
				_sin_desnivel[id] = true
			return


## Transformación REAL (origen = Catedral, ya asentado sobre el relieve) del
## monumento `id`, o null si no existe o su relieve todavía no llega (web).
func xf_real(id: String) -> Variant:
	for m in _mons:
		if m["id"] == id:
			if not m["asentado"]:
				return null
			return Transform3D(Basis(Vector3.UP, deg_to_rad(float(m.get("rot", 0.0)))), m["pos"])
	return null


## ¿Todos los monumentos ya están sobre el relieve? (pruebas)
func asentados() -> bool:
	return _sin_asentar == 0


## Material lejano de un hito: el común, o uno propio si el monumento trae
## "lejos_escala_max" (La Minerva, chica y aislada en su glorieta, crece más).
func _mat_lejos_de(m: Dictionary) -> ShaderMaterial:
	if not m.has("lejos_escala_max"):
		return _mat_lejos
	var mat: ShaderMaterial = _mat_lejos.duplicate()
	mat.set_shader_parameter("escala_max", float(m["lejos_escala_max"]))
	if m.has("lejos_escala_desde"):
		mat.set_shader_parameter("escala_desde", float(m["lejos_escala_desde"]))
	return mat


## Carga ya (sin hilo) lo que esté cerca del objetivo; para pruebas.
func cargar_ya() -> void:
	_primera = true
	_reloj = intervalo_s


func _poner(id: String, escena: PackedScene) -> void:
	if escena == null or _cargados.has(id):
		return
	for m in _mons:
		if m["id"] == id:
			var nodo: Node3D = escena.instantiate()
			add_child(nodo)
			nodo.transform = _xf(m)
			_cargados[id] = nodo
			_desnivel(id)
			if _lejanos.has(id):
				_lejanos[id].visible = false
			return


func _xf(m: Dictionary) -> Transform3D:
	var o := ciudad.origen if ciudad else Vector3.ZERO
	return Transform3D(Basis(Vector3.UP, deg_to_rad(float(m.get("rot", 0.0)))), (m["pos"] as Vector3) - o)


func _recorrer(d: Vector3) -> void:
	for id in _lejanos:
		_lejanos[id].position -= d
	for id in _cargados:
		_cargados[id].position -= d


## Distancia (en planta) de la posición real p a la orilla del monumento.
func _distancia(p: Vector3, m: Dictionary) -> float:
	var c: Vector3 = m["pos"]
	return maxf(0.0, Vector2(p.x - c.x, p.z - c.z).length() - float(m["radio"]))


## Nombre real del monumento más cercano a la posición REAL p (a menos de su
## radio_nombre_m de la huella; sin huella, del ancla), o "" si no hay ninguno.
func nombre_cerca(p: Vector3) -> String:
	var mejor := ""
	var dmin := INF
	var q := Vector2(p.x, p.z)
	for m in _mons:
		var c: Vector3 = m["pos"]
		var d := Vector2(p.x - c.x, p.z - c.z).length()
		var hs: Array[PackedVector2Array] = m["huellas"]
		if not hs.is_empty() and d < float(m["radio"]) + 300.0:
			d = INF
			for pol in hs:
				if Geometry2D.is_point_in_polygon(q, pol):
					d = 0.0
					break
				for i in pol.size():
					d = minf(d, q.distance_to(Geometry2D.get_closest_point_to_segment(q, pol[i], pol[(i + 1) % pol.size()])))
		if d < float(m.get("radio_nombre_m", 35.0)) and d < dmin:
			dmin = d
			mejor = m["nombre"]
	if mejor.is_empty() and templos:
		mejor = templos.nombre_cerca(p)[0]
	return mejor


## Losas caminables con calle por debajo ("losa" en monumentos.json: la Plaza
## Tapatía sobre la Calzada Independencia). Para la posición REAL p:
## {"nombre": "Plaza Tapatía", "arriba": true} si vas sobre la losa (a menos de
## 1.5 m de su piso o más arriba), {"nombre", "arriba": false} si vas por
## debajo (en el túnel), o {} si no estás bajo/sobre ninguna (en planta).
func losa_en(p: Vector3) -> Dictionary:
	for m in _mons:
		var l: Dictionary = m.get("losa", {})
		if l.is_empty() or not m.get("asentado", false):
			continue
		var c: Vector3 = m["pos"]
		var giro := deg_to_rad(float(m.get("rot", 0.0)) + float(l.get("giro", 0.0)))
		var q := Basis(Vector3.UP, -giro) * Vector3(p.x - c.x, 0.0, p.z - c.z)
		if q.x < float(l["x0"]) or q.x > float(l["x1"]) or q.z < float(l["z0"]) or q.z > float(l["z1"]):
			continue
		return {"nombre": str(l.get("nombre", m["nombre"])), "arriba": p.y > c.y + float(l.get("alto_m", 0.0)) - 1.5}
	return {}


static var _despejes: Array = []  # [Vector2 centro, radio] de "despejar_arboles_m"
static var _despejes_pol: Array[PackedVector2Array] = []  # "despejar_arboles" (polígonos reales)
static var _despejes_listos := false


## ¿Se quita el árbol en la posición REAL p? Círculos "despejar_arboles_m" de
## monumentos.json alrededor del ancla (La Minerva: los árboles del camellón de
## la glorieta la tapaban). Solo árboles en tiempo de juego (ArbolesOsm); no
## toca la exclusión de los generadores (sus firmas de reuso no cambian).
static func sin_arbol(p: Vector2) -> bool:
	if not _despejes_listos:
		_despejes_listos = true
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://mapa/monumentos/monumentos.json"))
		if d is Dictionary:
			for m: Dictionary in d.get("monumentos", []):
				var r := float(m.get("despejar_arboles_m", 0.0))
				if r > 0.0:
					_despejes.append([Vector2(float(m["x"]), float(m["z"])), r])
				# polígonos en metros reales: los árboles de relleno que reemplazan
				# las jardineras con árbol de una plaza (jardineras_*.gd)
				for pol: Array in m.get("despejar_arboles", []):
					var pp := PackedVector2Array()
					for q: Array in pol:
						pp.append(Vector2(float(q[0]), float(q[1])))
					_despejes_pol.append(pp)
	for e in _despejes:
		if p.distance_to(e[0]) < float(e[1]):
			return true
	for pol in _despejes_pol:
		if Geometry2D.is_point_in_polygon(p, pol):
			return true
	return false


## Asientos de los monumentos cargados (KitMonumento.asiento_*, meta "asientos"
## de la escena) a menos de `margen` m (en planta) de `p`, en coordenadas de
## ESCENA, con la «y» del piso real en ese punto (el desnivel del shader de
## monumentos pega lo bajo al terreno). Lo usa Interacciones para sentarse en
## las orillas de las jardineras.
func asientos_cerca(p: Vector3, margen: float) -> Array:
	var r: Array = []
	for id in _cargados:
		var nodo: Node3D = _cargados[id]
		if not is_instance_valid(nodo) or not nodo.has_meta("asientos"):
			continue
		var xf := nodo.global_transform
		for a: Dictionary in nodo.get_meta("asientos"):
			var d := a.duplicate()
			if a["tipo"] == "aro":
				var c: Vector3 = xf * (a["c"] as Vector3)
				if Vector2(c.x - p.x, c.z - p.z).length() > float(a["r"]) + margen:
					continue
				d["c"] = _a_piso(c)
			else:
				var a0: Vector3 = xf * (a["a"] as Vector3)
				var b0: Vector3 = xf * (a["b"] as Vector3)
				var q := Geometry3D.get_closest_point_to_segment(Vector3(p.x, a0.y, p.z), a0, b0)
				if Vector2(q.x - p.x, q.z - p.z).length() > margen:
					continue
				d["a"] = _a_piso(a0)
				d["b"] = _a_piso(b0)
				d["frente"] = xf.basis * (a["frente"] as Vector3)
			r.append(d)
	return r


func _a_piso(e: Vector3) -> Vector3:
	if ciudad == null:
		return e
	return Vector3(e.x, ciudad.altura_escena(e), e.z)


## Cuántos monumentos hay y cuántos están completos (para pruebas/telemetría).
func estadisticas() -> Dictionary:
	var e := {"monumentos": _mons.size(), "completos": _cargados.size(), "cargando": _pendientes.size()}
	if templos:
		e.merge(templos.estadisticas())
	return e


func _radio(m: Dictionary) -> float:
	var r := 30.0
	var c := Vector2(float(m["x"]), float(m["z"]))
	for e in m.get("exclusion", []):
		for q in e:
			r = maxf(r, c.distance_to(Vector2(float(q[0]), float(q[1]))))
	return r


## Altura de asiento: mínimo del terreno en la huella + 30 % del desnivel (tope 1.2 m).
## NAN si algún cuadro de relieve todavía no llega (web; lo pide con `prioridad`).
## Con "base_en" ([[x, z] locales, …], p. ej. el pie de la escalinata
## principal): la altura más alta del terreno en esos puntos, para que las
## escalinatas no queden enterradas bajo la plaza (el zócalo tapa lo demás).
static func _base(m: Dictionary, prioridad := 0.5) -> float:
	var x := float(m["x"])
	var z := float(m["z"])
	if m.get("base_en") is Array and not (m["base_en"] as Array).is_empty():
		var giro := Basis(Vector3.UP, deg_to_rad(float(m.get("rot", 0.0))))
		var ws: Array[Vector3] = []
		var listo := true
		for q in m["base_en"]:
			var w := giro * Vector3(float(q[0]), 0.0, float(q[1]))
			ws.append(w)
			listo = Relieve.lista(x + w.x, z + w.z, prioridad) and listo
		if not listo:
			return NAN
		var h := -INF
		for w in ws:
			h = maxf(h, Relieve.altura(x + w.x, z + w.z))
		return h
	var puntos: Array[Vector2] = [Vector2(x, z)]
	for e in m.get("exclusion", []):
		var pol := PackedVector2Array()
		for q in e:
			pol.append(Vector2(float(q[0]), float(q[1])))
			puntos.append(pol[-1])
		var caja := Rect2(pol[0], Vector2.ZERO)
		for p in pol:
			caja = caja.expand(p)
		var paso := maxf(8.0, maxf(caja.size.x, caja.size.y) / 20.0)
		var px := caja.position.x
		while px <= caja.end.x:
			var pz := caja.position.y
			while pz <= caja.end.y:
				if Geometry2D.is_point_in_polygon(Vector2(px, pz), pol):
					puntos.append(Vector2(px, pz))
				pz += paso
			px += paso
	var listo := true
	for p in puntos:
		listo = Relieve.lista(p.x, p.y, prioridad) and listo
	if not listo:
		return NAN
	var hmin := INF
	var hmax := -INF
	for p in puntos:
		var h := Relieve.altura(p.x, p.y)
		hmin = minf(hmin, h)
		hmax = maxf(hmax, h)
	return hmin + minf((hmax - hmin) * 0.3, 1.2)
