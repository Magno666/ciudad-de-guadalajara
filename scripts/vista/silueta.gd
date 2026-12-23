class_name Silueta
extends Node3D
## Silueta lejana de la ciudad (estilo LOD lejano): carga los bloques de
## mapa/silueta/ (los genera scripts/herramientas/generar_silueta.gd) a menos de
## `radio_m` del jugador y los dibuja más allá de los cuadros reales.
## Dos niveles:
## - Detalle: bloques de 1 km (b_X_Z.res) a menos de `detalle_m`.
## - Lejano: superbloques de 4 km (s_X_Z.res), uno por draw call, en todo el
##   radio. Donde se dibuja un bloque de detalle, el superbloque se esconde.
## Para que nada se encime, el shader colapsa los triángulos según una máscara
## con un texel por cuadro de 250 m: canal R = cuadro real cargado (lo esconden
## los dos niveles), canal G = cubierto por un bloque de detalle (solo lo
## esconde el lejano).
## - Un bloque de detalle cuyos cuadros están todos cargados ni se dibuja.
## - Respeta el recentrado del origen (Ciudad.origen_movido).
## - Sin colisión ni sombras. La neblina del ambiente la difumina.
## La activa/desactiva y le da el radio la calidad de vista (scripts/vista/vista.gd).
## Los bloques salen de FuenteMapa (en la web se bajan por HTTP, después de los
## cuadros: prioridad 100 + km de distancia).

@export var ciudad: Ciudad
@export var config: ConfigSilueta = preload("res://recursos/config_silueta.tres")

var activa := false
var radio_m := 4000.0
var detalle_m := 2500.0

var _bloque_m := 1000.0
var _super_m := 4000.0
var _por_bloque := 4      # cuadros por lado de un bloque de detalle
var _bloques := {}       # Vector2i -> {"ruta": String, "cuadros": Array[Vector2i], "tris": int}
var _supers := {}        # Vector2i -> {"ruta": String, "tris": int}
var _nodos := {}         # Vector2i (bloque) -> MeshInstance3D de detalle
var _snodos := {}        # Vector2i (superbloque) -> MeshInstance3D lejano
var _pend_b := {}        # Vector2i -> ruta en carga (detalle)
var _pend_s := {}        # Vector2i -> ruta en carga (lejano)
var _cuenta_cargados := {}  # Vector2i (bloque) -> cuántos de sus cuadros reales están cargados
var _bloque_de := {}     # Vector2i (cuadro) -> Vector2i (bloque)
var _mascara: Image
var _textura: ImageTexture
var _inicio := Vector2i.ZERO
var _mascara_sucia := false
var _reloj := 0.0
var _hay_datos := false
var _hay_supers := false
var _material: ShaderMaterial
var _material_lejano: ShaderMaterial


func _ready() -> void:
	var ruta := config.carpeta_salida.path_join("indice.json")
	if not FileAccess.file_exists(ruta):
		push_warning("Silueta: no hay %s (corre scripts/herramientas/generar_silueta.gd)" % ruta)
		return
	var ind: Variant = JSON.parse_string(FileAccess.get_file_as_string(ruta))
	if not ind is Dictionary:
		push_warning("Silueta: índice ilegible")
		return
	_bloque_m = float(ind["bloque_m"])
	_por_bloque = int(round(_bloque_m / float(ind["tamano_cuadro_m"])))
	for b in ind["bloques"]:
		var k := Vector2i(int(b["b"][0]), int(b["b"][1]))
		var cuadros: Array[Vector2i] = []
		for c in b["cuadros"]:
			var kc := Vector2i(int(c[0]), int(c[1]))
			cuadros.append(kc)
			_bloque_de[kc] = k
		_bloques[k] = {"cuadros": cuadros, "ruta": config.carpeta_salida.path_join(b["archivo"]),
			"tris": int(b["triangulos"])}
		_cuenta_cargados[k] = 0
	_hay_supers = ind.has("superbloques")
	if _hay_supers:
		_super_m = float(ind["superbloque_m"])
		for s in ind["superbloques"]:
			_supers[Vector2i(int(s["s"][0]), int(s["s"][1]))] = {
				"ruta": config.carpeta_salida.path_join(s["archivo"]), "tris": int(s["triangulos"])}
	else:
		push_warning("Silueta: índice viejo sin superbloques; solo se usa el detalle (regenera la silueta)")
	# La máscara cubre superbloques enteros: el suelo del lejano trae (i, j)
	# también donde no hay cuadro, y ahí lo tiene que poder esconder el detalle.
	var por_super := int(round(_super_m / float(ind["tamano_cuadro_m"]))) if _hay_supers else 1
	var kmin := Vector2i(int(ind["cuadros_min"][0]), int(ind["cuadros_min"][1]))
	var kmax := Vector2i(int(ind["cuadros_max"][0]), int(ind["cuadros_max"][1]))
	_inicio = Vector2i(floori(float(kmin.x) / por_super), floori(float(kmin.y) / por_super)) * por_super
	var fin := (Vector2i(floori(float(kmax.x) / por_super), floori(float(kmax.y) / por_super)) + Vector2i.ONE) * por_super
	_mascara = Image.create(fin.x - _inicio.x, fin.y - _inicio.y, false, Image.FORMAT_RG8)
	_textura = ImageTexture.create_from_image(_mascara)
	_material = config.material.duplicate() as ShaderMaterial
	_material.set_shader_parameter("cargados", _textura)
	_material.set_shader_parameter("mascara_inicio", _inicio)
	_material_lejano = _material.duplicate() as ShaderMaterial
	_material_lejano.set_shader_parameter("ocultar_detalle", true)
	_hay_datos = true
	ciudad.cuadro_cargado.connect(func(k: Vector2i, _n: Node3D) -> void: _marcar(k, true))
	ciudad.cuadro_descargado.connect(func(k: Vector2i) -> void: _marcar(k, false))
	ciudad.origen_movido.connect(_recorrer)
	for k in ciudad.cuadros_actuales():
		_marcar(k, true)


## La llama la calidad de vista. radio = 0 o activar = false la apagan.
## Hasta `detalle` va la versión con detalle; de ahí a `radio`, la lejana.
func configurar(activar: bool, radio: float, detalle: float) -> void:
	activa = activar and _hay_datos and radio > 0.0
	radio_m = radio
	detalle_m = detalle
	# Con silueta, su suelo cubre lo lejano; el suelo plano de la ciudad
	# (que sigue al jugador) se pelearía con él a la distancia.
	var suelo := ciudad.get_node_or_null("SueloLejano") as Node3D
	if suelo:
		suelo.visible = not activa
	if not activa:
		for k in _nodos.keys():
			_quitar_bloque(k)
		for s in _snodos.keys():
			_quitar_super(s)
	_reloj = config.intervalo_s


func _process(delta: float) -> void:
	if not activa:
		return
	for k in _pend_s.keys():
		var estado := ResourceLoader.load_threaded_get_status(_pend_s[k])
		if estado == ResourceLoader.THREAD_LOAD_LOADED:
			_poner_super(k, ResourceLoader.load_threaded_get(_pend_s[k]))
			_pend_s.erase(k)
		elif estado != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			push_warning("Silueta: no cargó %s" % _pend_s[k])
			_pend_s.erase(k)
	for k in _pend_b.keys():
		var estado := ResourceLoader.load_threaded_get_status(_pend_b[k])
		if estado == ResourceLoader.THREAD_LOAD_LOADED:
			_poner_bloque(k, ResourceLoader.load_threaded_get(_pend_b[k]))
			_pend_b.erase(k)
		elif estado != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			push_warning("Silueta: no cargó %s" % _pend_b[k])
			_pend_b.erase(k)
	if _mascara_sucia:
		_mascara_sucia = false
		_textura.update(_mascara)
	_reloj += delta
	if _reloj < config.intervalo_s or ciudad.objetivo == null:
		return
	_reloj = 0.0
	var yo := _yo()
	for s in _supers:
		var quiere := _distancia(yo, s, _super_m) <= radio_m
		if quiere and not _snodos.has(s) and not _pend_s.has(s):
			var r := FuenteMapa.ruta(_supers[s]["ruta"], 100.0 + _distancia(yo, s, _super_m) / 1000.0)
			if not r.is_empty():
				_pend_s[s] = r
				ResourceLoader.load_threaded_request(r)
		elif not quiere and _snodos.has(s):
			_quitar_super(s)
	for k in _bloques:
		var quiere := _quiere_detalle(yo, k)
		if quiere and not _nodos.has(k) and not _pend_b.has(k):
			var r := FuenteMapa.ruta(_bloques[k]["ruta"], 100.0 + _distancia(yo, k, _bloque_m) / 1000.0)
			if not r.is_empty():
				_pend_b[k] = r
				ResourceLoader.load_threaded_request(r)
		elif not quiere and _nodos.has(k) and not _pend_s.has(_super_de(k)):
			# se quita cuando ya está el lejano debajo (sin hoyos)
			_quitar_bloque(k)


## Carga de golpe (sin hilo) lo que entra en el radio; para pruebas/arranque.
func cargar_ya() -> void:
	if not activa:
		return
	var yo := _yo()
	for s in _supers:
		if _distancia(yo, s, _super_m) <= radio_m and not _snodos.has(s):
			_poner_super(s, _cargar_si_esta(_supers[s]["ruta"]))
	for k in _bloques:
		if _quiere_detalle(yo, k) and not _nodos.has(k):
			_poner_bloque(k, _cargar_si_esta(_bloques[k]["ruta"]))


## Local: load() de siempre. Remoto: solo si ya se bajó (si no, lo pide y da null).
func _cargar_si_esta(ruta: String) -> Mesh:
	var r := FuenteMapa.ruta(ruta, 100.0)
	return load(r) as Mesh if not r.is_empty() else null


func _yo() -> Vector2:
	var p := ciudad.a_real(ciudad.objetivo.global_position)
	return Vector2(p.x, p.z)


func _distancia(yo: Vector2, k: Vector2i, lado: float) -> float:
	var r := Rect2(Vector2(k) * lado, Vector2(lado, lado))
	return (yo.clamp(r.position, r.end) - yo).length()


func _quiere_detalle(yo: Vector2, k: Vector2i) -> bool:
	var d := _distancia(yo, k, _bloque_m)
	return d <= minf(detalle_m, radio_m) if _hay_supers else d <= radio_m


func _super_de(k: Vector2i) -> Vector2i:
	var n := int(round(_super_m / _bloque_m))
	return Vector2i(floori(float(k.x) / n), floori(float(k.y) / n))


func _nueva_instancia(nombre: String, malla: Mesh, mat: Material, esquina: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nombre
	mi.mesh = malla
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mi.position = esquina - ciudad.origen
	add_child(mi)
	return mi


func _poner_super(s: Vector2i, malla: Mesh) -> void:
	if malla == null or not activa:
		return
	if _snodos.has(s):
		_quitar_super(s)
	_snodos[s] = _nueva_instancia("Super_%d_%d" % [s.x, s.y], malla, _material_lejano,
		Vector3(s.x * _super_m, 0.0, s.y * _super_m))


func _poner_bloque(k: Vector2i, malla: Mesh) -> void:
	if malla == null or not activa:
		return
	if _nodos.has(k):
		_quitar_bloque(k)
	_nodos[k] = _nueva_instancia("Bloque_%d_%d" % [k.x, k.y], malla, _material,
		Vector3(k.x * _bloque_m, 0.0, k.y * _bloque_m))
	_cubrir(k, true)
	_actualizar_bloque(k)


func _quitar_super(s: Vector2i) -> void:
	_snodos[s].queue_free()
	_snodos.erase(s)


func _quitar_bloque(k: Vector2i) -> void:
	_cubrir(k, false)
	_nodos[k].queue_free()
	_nodos.erase(k)


## Canal G de la máscara: el bloque de detalle `k` tapa al lejano en sus cuadros.
## Se sube al momento para que el cambio de nivel no deje hoyos ni se encime.
func _cubrir(k: Vector2i, si: bool) -> void:
	for i in _por_bloque:
		for j in _por_bloque:
			var t := k * _por_bloque + Vector2i(i, j) - _inicio
			if t.x >= 0 and t.y >= 0 and t.x < _mascara.get_width() and t.y < _mascara.get_height():
				var c := _mascara.get_pixelv(t)
				_mascara.set_pixelv(t, Color(c.r, 1.0 if si else 0.0, 0.0))
	_textura.update(_mascara)
	_mascara_sucia = false


func _marcar(k: Vector2i, cargado: bool) -> void:
	if not _hay_datos:
		return
	var t := k - _inicio
	if t.x >= 0 and t.y >= 0 and t.x < _mascara.get_width() and t.y < _mascara.get_height():
		var c := _mascara.get_pixelv(t)
		_mascara.set_pixelv(t, Color(1.0 if cargado else 0.0, c.g, 0.0))
		_mascara_sucia = true
	if _bloque_de.has(k):
		var b: Vector2i = _bloque_de[k]
		_cuenta_cargados[b] += 1 if cargado else -1
		_actualizar_bloque(b)


## Si todos los cuadros reales del bloque están cargados, el bloque ni se dibuja.
## Entonces tampoco tapa al lejano (canal G): el suelo de los cuadros vacíos del
## bloque (barrancas, cerros sin calles) lo pone el lejano; si no, quedaba un hoyo.
func _actualizar_bloque(b: Vector2i) -> void:
	if _nodos.has(b):
		var ver: bool = _cuenta_cargados[b] < _bloques[b]["cuadros"].size()
		if _nodos[b].visible != ver:
			_nodos[b].visible = ver
			_cubrir(b, ver)


func _recorrer(d: Vector3) -> void:
	for k in _nodos:
		_nodos[k].position -= d
	for s in _snodos:
		_snodos[s].position -= d


func pendientes() -> int:
	return _pend_b.size() + _pend_s.size()


## Medición: bloques dibujables y sus triángulos (antes de esconder lo cubierto).
func estadisticas() -> Dictionary:
	var tris := 0
	var visibles := 0
	for k in _nodos:
		if _nodos[k].visible:
			visibles += 1
			tris += _bloques[k]["tris"]
	for s in _snodos:
		visibles += 1
		tris += _supers[s]["tris"]
	var total := 0
	var total_lejano := 0
	for k in _bloques:
		total += _bloques[k]["tris"]
	for s in _supers:
		total_lejano += _supers[s]["tris"]
	return {"bloques_cargados": _nodos.size() + _snodos.size(), "bloques_detalle": _nodos.size(),
		"superbloques": _snodos.size(), "bloques_visibles": visibles,
		"triangulos_cargados": tris, "triangulos_total": total, "triangulos_total_lejano": total_lejano,
		"bloques_total": _bloques.size() + _supers.size()}
