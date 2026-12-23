class_name TransporteVisible
extends Node3D
## Lo FÍSICO del transporte de Guadalajara y los parques con identidad
## (docs/transporte.md). Datos de OSM ya digeridos en
## mapa/transporte/transporte.json (mapa/transporte/extraer_transporte.py).
##
## - Tren Ligero: vías a nivel (balasto, durmientes, rieles, bardas con hueco
##   en los cruces, catenaria), rampas (terraplén / trinchera), VIADUCTO de la
##   L3/L4 (trabe cajón sobre columnas con cabezal en T), estaciones a nivel y
##   elevadas (andenes, techumbre, escaleras y elevador, nombre real), bocas de
##   las subterráneas (escalera, techito, tótem con el nombre) y ventilas.
## - Macrobús: carril confinado pintado con separadores y estaciones con su
##   nombre real.
## - Parques: arbolado denso, andadores, bancas, faroles, agua, juegos y
##   fuentes; nombre en pantalla al entrar.
## Se arma POR CUADRO (señales de Ciudad) en una sola malla con color por
## vértice (1 draw call por cuadro + árboles en MultiMesh + letreros), y su
## colisión va directa en PhysicsServer3D (capa 1). El viaducto lejano (sin
## columnas finas) es una malla aparte por tramo de ~1 km, siempre visible
## hasta config.lejos_hasta, metida "adentro" del detalle.
## Trenes y camiones circulando: VehiculosLinea (hijo).

const RUTA_INTERMEDIO := "res://mapa/intermedio/c_%d_%d.json"
const ARBOLES := "res://recursos/props/reales/config_arboles_osm.tres"
const CELDA_EXCLUSION := 4.0

@export var config: ConfigTransporte
@export var ciudad: Ciudad
@export var jugador: Node3D

## Datos (coordenadas REALES)
var ejes := {}               ## "L1" -> CurvaTransporte (eje de la doble vía)
var carriles := {}           ## "MC" -> Array[CurvaTransporte] (un carril por sentido)
var colores := {}            ## "L1" -> Color
var estaciones := {}         ## id -> {nombre, lineas, pos: Vector2, nivel, s: {linea: s}}
var estaciones_macro := {}   ## id -> {nombre, linea, pos: Vector2, rumbo}
var accesos: Array = []      ## {p: Vector2, nombre, lineas}
var parques: Array = []      ## {nombre, poly: PackedVector2Array, caja: Rect2, bosque, agua, caminos, ...}
var estadios: Array = []     ## EstadiosTransporte.desde_json(...) + caja
var plazas: Array = []       ## PlazasComerciales.desde_json(...)
var ferrocarril := {}        ## FerrocarrilVisible.desde_json(...)
var paradas := PackedVector2Array()  ## paradas de camión urbano (posición REAL de OSM)
var listo := false

## Medición (pruebas / telemetría)
var en_calle_por_tipo := {}   ## medición: lo de parques que caía en el arroyo, por tipo (_en_calle)
var en_calle_ejemplos := []   ## medición: [tipo, x, z] de los primeros
var stats := {"cuadros": 0, "triangulos": 0, "arboles": 0, "cajas": 0, "ms_armar": 0.0, "ms_max": 0.0, "en_calle": 0}

static var _exclusion := {}  ## Vector2i(celda de 4 m) -> true: sin árboles (vía a nivel, columnas, carriles)

var _tam := 250.0
var _indice := {}            ## Vector2i -> {"tramos": [[tipo, clave, s0, s1]], "est": [], "acc": [], "macro": [], "parques": [], "vent": []}
var _cola: Array[Vector2i] = []
var _armando := {}           ## cuadro que se está armando por partes (ver _siguiente)
var _nodos := {}             ## Vector2i -> Node3D del cuadro (esperando)
var _armados := {}           ## Vector2i -> Node3D nuestro (hijo del cuadro)
var _cuerpos := {}           ## Vector2i -> RID (cuerpo estático)
var _formas := {}            ## clave de tamaño -> RID (BoxShape compartida)
var _leyendo := {}           ## Vector2i -> id de tarea (intermedio)
var _leido := {}             ## Vector2i -> Dictionary (escrito en el hilo)
var _mutex := Mutex.new()
var _lejos: Node3D
var _cfg_arboles: Resource
var _letrero: Label
var _letrero_t := 0.0
var _parque_actual := ""
var _reloj := 0.0
var vehiculos: Node
var tren_carga: TrenCarga


func _ready() -> void:
	if config == null or ciudad == null:
		set_process(false)
		return
	var cfg: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://mapa/config_mapa.json"))
	if cfg is Dictionary:
		_tam = float(cfg.get("tamano_cuadro_m", 250.0))
	# pruebas: --transporte-con=macro,parques,estadios,paradas prende lo apagado en el .tres
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--transporte-con="):
			config = config.duplicate() as ConfigTransporte
			for f in arg.trim_prefix("--transporte-con=").split(","):
				if ("con_" + f) in config:
					config.set("con_" + f, true)
	if PerfilCelular.activo():
		config = config.duplicate() as ConfigTransporte
		config.max_trenes = config.cel_max_trenes
		config.max_camiones = config.cel_max_camiones
		config.radio_vehiculos = config.cel_radio_vehiculos
		config.paso_arboles_bosque *= config.cel_factor_paso_arboles
		config.paso_arboles_parque *= config.cel_factor_paso_arboles
		config.con_durmientes = config.cel_durmientes
		config.ms_por_frame = config.cel_ms_por_frame
	var t0 := Time.get_ticks_usec()
	if not _cargar():
		set_process(false)
		return
	_indexar()
	print("TransporteVisible: %d líneas de tren, %d carriles de Macrobús, %d estaciones, %d bocas, %d parques, %d cuadros con algo (%.0f ms)" % [
		ejes.size(), carriles.size(), estaciones.size() + estaciones_macro.size(), accesos.size(), parques.size(),
		_indice.size(), (Time.get_ticks_usec() - t0) / 1000.0])
	listo = true
	_cfg_arboles = load(ARBOLES) if ResourceLoader.exists(ARBOLES) else null
	add_to_group("preparar_cuadros_ajenos")
	add_to_group("transporte_visible")
	_lejos = Node3D.new()
	_lejos.name = "ViaductoLejos"
	add_child(_lejos)
	_lejos.position = -ciudad.origen
	ciudad.origen_movido.connect(_al_mover_origen)
	_armar_lejos()
	ciudad.cuadro_cargado.connect(_al_cargar)
	ciudad.cuadro_descargado.connect(_al_descargar)
	var actuales := ciudad.cuadros_actuales()
	for k: Vector2i in actuales:
		_al_cargar(k, actuales[k])
	_armar_letrero()
	if config.con_vehiculos:
		vehiculos = VehiculosLinea.new()
		vehiculos.name = "VehiculosLinea"
		vehiculos.set("transporte", self)
		add_child(vehiculos)
	if config.con_tren_carga and config.tren_carga and not ferrocarril.is_empty():
		tren_carga = TrenCarga.new()
		tren_carga.name = "TrenCarga"
		tren_carga.transporte = self
		tren_carga.config = config.tren_carga
		add_child(tren_carga)
	if Array(OS.get_cmdline_user_args()).any(func(a: String) -> bool: return a.begins_with("--transporte-prueba=")):
		var prueba := Node.new()
		prueba.name = "PruebaTransporte"
		prueba.set_script(load("res://scripts/transporte/prueba_transporte.gd"))
		add_child(prueba)


## Muestra u oculta todo lo armado (para medir con y sin).
func mostrar(si: bool) -> void:
	for k: Vector2i in _armados:
		var n: Variant = _armados[k]
		if n != null and is_instance_valid(n):
			(n as Node3D).visible = si
	_lejos.visible = si
	if vehiculos:
		(vehiculos as Node3D).visible = si
	if tren_carga:
		tren_carga.visible = si


func _exit_tree() -> void:
	for k: Vector2i in _leyendo:
		WorkerThreadPool.wait_for_task_completion(_leyendo[k])
	_leyendo.clear()
	if not _armando.is_empty():
		(_armando["raiz"] as Node3D).free()
		_armando = {}
	for k: Vector2i in _cuerpos:
		PhysicsServer3D.free_rid(_cuerpos[k])
	_cuerpos.clear()
	for f in _formas:
		PhysicsServer3D.free_rid(_formas[f])
	_formas.clear()


# ------------------------------------------------------------------ datos

func _cargar() -> bool:
	if not FileAccess.file_exists(config.datos):
		push_warning("TransporteVisible: no está %s (corre mapa/transporte/extraer_transporte.py)" % config.datos)
		return false
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(config.datos))
	if not d is Dictionary:
		push_warning("TransporteVisible: %s ilegible" % config.datos)
		return false
	var tren: Dictionary = d.get("tren", {})
	if config.con_tren:
		for lid: String in tren.get("ejes", {}):
			var e: Dictionary = tren["ejes"][lid]
			ejes[lid] = CurvaTransporte.desde(lid, e["p"], e.get("paradas", []))
		for lid: String in tren.get("colores", {}):
			colores[lid] = Color.from_string(str(tren["colores"][lid]), Color.GRAY)
		for e: Dictionary in tren.get("estaciones", []):
			var est := {"id": e["id"], "nombre": e["nombre"], "lineas": e["lineas"], "nivel": e["nivel"],
				"pos": Vector2(e["pos"][0], e["pos"][1]), "s": {}}
			estaciones[e["id"]] = est
		for lid: String in ejes:
			for p in ejes[lid].paradas:
				if estaciones.has(p[0]):
					estaciones[p[0]]["s"][lid] = float(p[1])
		for a: Dictionary in tren.get("accesos", []):
			if config.bocas_reales_solo and a.get("supuesta", false):
				continue
			accesos.append({"p": Vector2(a["p"][0], a["p"][1]), "nombre": a["nombre"], "lineas": a["lineas"],
				"estacion": a["estacion"]})
	var macro: Dictionary = d.get("macro", {})
	if config.con_macro:
		for mid: String in macro.get("rutas", {}):
			var lista: Array[CurvaTransporte] = []
			var i := 0
			for r: Dictionary in macro["rutas"][mid]:
				lista.append(CurvaTransporte.desde("%s_%d" % [mid, i], r["p"], r.get("paradas", [])))
				i += 1
			# los dos sentidos sobre la misma línea (MP en OSM): cada uno a su carril
			# con un camellón al centro donde caben las estaciones
			if lista.size() == 2:
				var mitad := lista[0].punto(lista[0].largo * 0.5)
				if lista[1].proyectar(mitad).y < 1.0:
					var off := config.ancho_carril * 0.5 + config.camellon_macro * 0.5
					lista = [lista[0].desplazada(off), lista[1].desplazada(off)]
			carriles[mid] = lista
		for e: Dictionary in macro.get("estaciones", []):
			estaciones_macro[e["id"]] = {"id": e["id"], "nombre": e["nombre"], "linea": e["linea"],
				"pos": Vector2(e["pos"][0], e["pos"][1]), "rumbo": float(e["rumbo"])}
	if config.con_parques:
		for p: Dictionary in d.get("parques", []):
			var poly := _poly(p["poly"])
			if poly.size() < 3:
				continue
			var cen_p: Array = p.get("centro", [])
			var par := {"nombre": p["nombre"], "poly": poly, "caja": _caja(poly),
				"centro": Vector2(cen_p[0], cen_p[1]) if cen_p.size() == 2 else _caja(poly).get_center(),
				"bosque": p.get("tipo", "") in ["wood", "forest"] or float(p.get("area", 0)) > 400000.0,
				"agua": [], "caminos": [], "canchas": [],
				"juegos": _puntos(p.get("juegos", [])), "bancas": _puntos(p.get("bancas", [])),
				"fuentes": _puntos(p.get("fuentes", [])), "deportes": p.get("deportes", []), "kioscos": p.get("kioscos", []),
				"reja": _con_reja(str(p["nombre"]), float(p.get("area", 0)))}
			for a in p.get("agua", []):
				var pa := _poly(a)
				if pa.size() >= 3:
					par["agua"].append(pa)
			for cm in p.get("caminos", []):
				par["caminos"].append(_poly(cm))
			for cn in p.get("canchas", []):
				var pc := _poly(cn)
				if pc.size() >= 3:
					par["canchas"].append(pc)
			parques.append(par)
	if config.con_estadios:
		for e: Dictionary in d.get("estadios", []):
			var est := EstadiosTransporte.desde_json(e)
			if (est["poly"] as PackedVector2Array).size() >= 3:
				est["caja"] = _caja(est["poly"])
				estadios.append(est)
	if config.con_plazas:
		for e: Dictionary in d.get("plazas", []):
			var pz := PlazasComerciales.desde_json(e)
			if (pz["poly"] as PackedVector2Array).size() >= 3:
				pz["caja"] = _caja(pz["poly"])
				plazas.append(pz)
	if config.con_ferrocarril and FileAccess.file_exists(config.datos_ferrocarril):
		var df: Variant = JSON.parse_string(FileAccess.get_file_as_string(config.datos_ferrocarril))
		if df is Dictionary:
			var ocupadas := TrenCarga.vias_ocupadas(config.tren_carga.datos) if config.con_tren_carga and config.tren_carga else {}
			ferrocarril = FerrocarrilVisible.desde_json(df, config.radio_ferrocarril, ocupadas)
	if config.con_paradas:
		for q in d.get("paradas", []):
			paradas.append(Vector2(float(q[0]), float(q[1])))
	return true


static func _poly(a: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for q in a:
		out.append(Vector2(float(q[0]), float(q[1])))
	return out


static func _puntos(a: Array) -> PackedVector2Array:
	return _poly(a)


static func _caja(p: PackedVector2Array) -> Rect2:
	var r := Rect2(p[0], Vector2.ZERO)
	for q in p:
		r = r.expand(q)
	return r


func _k(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / _tam), floori(p.y / _tam))


func _entrada(k: Vector2i) -> Dictionary:
	if not _indice.has(k):
		_indice[k] = {"tramos": [], "est": [], "acc": [], "macro": [], "parques": [], "vent": [], "estadios": [], "paradas": [], "plazas": [], "fc": [], "fc_cruces": [], "fc_letreros": []}
	return _indice[k]


## Reparte cada curva en rangos de s por cuadro (pasos de 5 m) y lo demás por
## su posición. También marca las celdas sin árboles (exclusión).
func _indexar() -> void:
	const PASO := 5.0
	var tramos := []  # [tipo, clave, curva]
	for lid: String in ejes:
		tramos.append(["tren", lid, ejes[lid]])
	for mid: String in carriles:
		var i := 0
		for c: CurvaTransporte in carriles[mid]:
			tramos.append(["macro", "%s|%d" % [mid, i], c])
			i += 1
	for t in tramos:
		var c: CurvaTransporte = t[2]
		var s := 0.0
		var k_act := Vector2i(1 << 30, 0)
		var s_ini := 0.0
		while true:
			var k := _k(c.punto(s))
			if k != k_act:
				if k_act.x != 1 << 30:
					_entrada(k_act)["tramos"].append([t[0], t[1], s_ini, s])
				k_act = k
				s_ini = s
			if t[0] == "tren":
				_excluir_tren(c, s)
			else:
				_excluir_disco(c.punto(s), config.ancho_carril * 0.5 + 0.8)
			if s >= c.largo:
				break
			s = minf(s + PASO, c.largo)
		_entrada(k_act)["tramos"].append([t[0], t[1], s_ini, c.largo])
		# ventilas: en lo subterráneo
		if t[0] == "tren":
			var sv := config.paso_ventilas * 0.5
			while sv < c.largo:
				if c.alto(sv) < -6.0:
					_entrada(_k(c.punto(sv)))["vent"].append([t[1], sv])
				sv += config.paso_ventilas
	for id: String in estaciones:
		var e: Dictionary = estaciones[id]
		for lid: String in e["s"]:
			var c: CurvaTransporte = ejes[lid]
			var s: float = e["s"][lid]
			_entrada(_k(c.punto(s)))["est"].append([id, lid, s])
	for a: Dictionary in accesos:
		_entrada(_k(a["p"]))["acc"].append(a)
	for id: String in estaciones_macro:
		var e: Dictionary = estaciones_macro[id]
		_entrada(_k(e["pos"]))["macro"].append(id)
		_excluir_disco(e["pos"], config.largo_anden_macro * 0.5)
	for i in parques.size():
		var r: Rect2 = parques[i]["caja"]
		for x in range(floori(r.position.x / _tam), floori(r.end.x / _tam) + 1):
			for z in range(floori(r.position.y / _tam), floori(r.end.y / _tam) + 1):
				_entrada(Vector2i(x, z))["parques"].append(i)
	for i in estadios.size():
		var est: Dictionary = estadios[i]
		_entrada(_k(est["centro"]))["estadios"].append(i)
		_excluir_poly(est["poly"], 6.0)
	for i in plazas.size():
		_entrada(_k(plazas[i]["centro"]))["plazas"].append(i)
	if not ferrocarril.is_empty():
		var idx := FerrocarrilVisible.indexar(ferrocarril["vias"], _tam)
		for k: Vector2i in idx:
			_entrada(k)["fc"].append_array(idx[k])
		for c: Dictionary in ferrocarril["cruces"]:
			_entrada(_k(c["pos"]))["fc_cruces"].append(c)
		for l: Dictionary in ferrocarril["letreros"]:
			_entrada(_k(l["pos"]))["fc_letreros"].append(l)
		for v: Dictionary in ferrocarril["vias"]:
			var pts: PackedVector2Array = v["pts"]
			for q in pts:
				_excluir_disco(q, 2.6)
	for q in paradas:
		_entrada(_k(q))["paradas"].append(q)


func _excluir_tren(c: CurvaTransporte, s: float) -> void:
	var h := c.alto(s)
	if h < -6.0:
		return
	var p := c.punto(s)
	if h < config.alto_min_columnas:
		_excluir_disco(p, config.separacion_barda + 0.6)
	elif fmod(s, config.paso_columnas) < 5.0:
		_excluir_disco(p, config.largo_cabezal * 0.5)


## Celdas dentro del polígono (más un margen): sin árboles.
func _excluir_poly(poly: PackedVector2Array, margen: float) -> void:
	var r := _caja(poly).grow(margen)
	var x := floorf(r.position.x / CELDA_EXCLUSION)
	while x * CELDA_EXCLUSION < r.end.x:
		var z := floorf(r.position.y / CELDA_EXCLUSION)
		while z * CELDA_EXCLUSION < r.end.y:
			var cc := Vector2((x + 0.5) * CELDA_EXCLUSION, (z + 0.5) * CELDA_EXCLUSION)
			if Geometry2D.is_point_in_polygon(cc, poly) or _cerca_poly(cc, poly, margen):
				_exclusion[Vector2i(int(x), int(z))] = true
			z += 1.0
		x += 1.0


func _excluir_disco(p: Vector2, r: float) -> void:
	var c0 := Vector2i(floori((p.x - r) / CELDA_EXCLUSION), floori((p.y - r) / CELDA_EXCLUSION))
	var c1 := Vector2i(floori((p.x + r) / CELDA_EXCLUSION), floori((p.y + r) / CELDA_EXCLUSION))
	for x in range(c0.x, c1.x + 1):
		for z in range(c0.y, c1.y + 1):
			var centro := Vector2((x + 0.5) * CELDA_EXCLUSION, (z + 0.5) * CELDA_EXCLUSION)
			if centro.distance_to(p) <= r + CELDA_EXCLUSION * 0.5:
				_exclusion[Vector2i(x, z)] = true


## ¿Hay vía a nivel, columna, carril confinado o andén aquí? (ArbolesOsm no
## pone árboles; posición REAL x, z).
static func excluido(real: Vector2) -> bool:
	if _exclusion.is_empty():
		return false
	return _exclusion.has(Vector2i(floori(real.x / CELDA_EXCLUSION), floori(real.y / CELDA_EXCLUSION)))


# ------------------------------------------------------------------ cuadros

func _al_cargar(k: Vector2i, nodo: Node3D) -> void:
	_al_descargar(k)
	if not _indice.has(k):
		return
	_nodos[k] = nodo
	var ruta := FuenteMapa.ruta(RUTA_INTERMEDIO % [k.x, k.y])
	if not _leyendo.has(k):
		if ruta.is_empty() or not FileAccess.file_exists(ruta):
			ruta = ""
		_leyendo[k] = WorkerThreadPool.add_task(_leer.bind(k, ruta, _vecinos_sin_calles(k)), false, "transporte_intermedio")
	if not _cola.has(k):
		_cola.append(k)


func _al_descargar(k: Vector2i) -> void:
	_nodos.erase(k)
	if not _armando.is_empty() and _armando["k"] == k:
		(_armando["raiz"] as Node3D).free()
		_armando = {}
	var i := _cola.find(k)
	if i >= 0:
		_cola.remove_at(i)
	var n: Variant = _armados.get(k)
	_armados.erase(k)
	if n != null and is_instance_valid(n):
		(n as Node).queue_free()
	if _cuerpos.has(k):
		PhysicsServer3D.free_rid(_cuerpos[k])
		_cuerpos.erase(k)
	stats["cuadros"] = _armados.size()


## En el hilo: calles (para los cruces) y edificios (para no meter árboles).
func _leer(k: Vector2i, ruta: String, vecinos: Array = []) -> void:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(ruta)) if not ruta.is_empty() else null
	# calles de los vecinos que nadie ha registrado (los tramos van en el cuadro de
	# su punto medio: un parque en la orilla puede tocar una calle del vecino)
	for par: Array in vecinos:
		if ArroyoCalles.tiene(par[0]):
			continue
		var dv: Variant = JSON.parse_string(FileAccess.get_file_as_string(par[1])) if not (par[1] as String).is_empty() else null
		ArroyoCalles.registrar(par[0], ArroyoCalles.preparar(dv.get("calles", []), dv.get("cruces", [])) if dv is Dictionary else {})
	var out := {"calles": [], "edificios": [], "arboles": {}}
	if d is Dictionary:
		out["calles"] = d.get("calles", [])
		out["edificios"] = d.get("edificios", [])
		# arroyo de las calles (para no poner bancas, faroles… de parque en la
		# calle, _en_calle); ArbolesOsm registra las mismas (y las de los vecinos)
		if not ArroyoCalles.tiene(k):
			ArroyoCalles.registrar(k, ArroyoCalles.preparar(out["calles"], d.get("cruces", [])))
	var ent: Dictionary = _indice.get(k, {})
	for i: int in ent.get("parques", []):
		out["arboles"][i] = _puntos_arboles(parques[i], k, out)
	_mutex.lock()
	_leido[k] = out
	_mutex.unlock()


## Vecinos de k (con parques en k) cuyas calles faltan en ArroyoCalles y ya están
## en disco: [[cuadro, ruta («» = no existe)], ...] (FuenteMapa en el hilo principal).
func _vecinos_sin_calles(k: Vector2i) -> Array:
	var out := []
	if ((_indice.get(k, {}) as Dictionary).get("parques", []) as Array).is_empty():
		return out
	for n in ArroyoCalles.faltantes(k):
		if n == k:
			continue
		var r := RUTA_INTERMEDIO % [n.x, n.y]
		match FuenteMapa.estado(r):
			FuenteMapa.LISTO:
				out.append([n, FuenteMapa.ruta(r)])
			FuenteMapa.FALTA:
				out.append([n, ""])
	return out


func _al_mover_origen(_d: Vector3) -> void:
	_lejos.position = -ciudad.origen
	for k: Vector2i in _cuerpos:
		var n: Variant = _armados.get(k)
		if n != null and is_instance_valid(n):
			PhysicsServer3D.body_set_state(_cuerpos[k], PhysicsServer3D.BODY_STATE_TRANSFORM,
				Transform3D(Basis.IDENTITY, (n as Node3D).global_position))


func _process(delta: float) -> void:
	_reloj += delta
	var t0 := Time.get_ticks_usec()
	var limite := config.ms_por_frame * 1000.0
	while Time.get_ticks_usec() - t0 < limite:
		if _armando.is_empty() and not _siguiente():
			break
		_trabajar(t0, limite)
	if _reloj > 0.4:
		_reloj = 0.0
		_revisar_parque()
	if _letrero_t > 0.0:
		_letrero_t -= delta
		_letrero.modulate.a = clampf(minf(_letrero_t, config.letrero_segundos - _letrero_t + 0.3) * 2.0, 0.0, 1.0)


## Toma el siguiente cuadro de la cola cuyo intermedio ya se leyó y arma su
## lista de trabajos (cada pieza es un trabajo: el armado se reparte entre
## cuadros de juego con un presupuesto de config.ms_por_frame).
func _siguiente() -> bool:
	var i := 0
	while i < _cola.size():
		var k := _cola[i]
		if not _relieve_listo(k):
			i += 1
			continue
		if _leyendo.has(k):
			if not WorkerThreadPool.is_task_completed(_leyendo[k]):
				i += 1
				continue
			WorkerThreadPool.wait_for_task_completion(_leyendo[k])
			_leyendo.erase(k)
		_cola.remove_at(i)
		_mutex.lock()
		var datos: Dictionary = _leido.get(k, {"calles": [], "edificios": []})
		_leido.erase(k)
		_mutex.unlock()
		var nodo: Variant = _nodos.get(k)
		_nodos.erase(k)
		if nodo == null or not is_instance_valid(nodo) or not (nodo as Node3D).is_inside_tree():
			continue
		_armando = _preparar(k, nodo, datos)
		return true
	return false


func _trabajar(t0: int, limite: float) -> void:
	var st := _armando
	var trabajos: Array = st["trabajos"]
	while int(st["i"]) < trabajos.size():
		var t1 := Time.get_ticks_usec()
		(trabajos[st["i"]] as Callable).call()
		st["i"] = int(st["i"]) + 1
		st["ms"] = float(st["ms"]) + (Time.get_ticks_usec() - t1) / 1000.0
		if Time.get_ticks_usec() - t0 >= limite:
			return
	_terminar(st)
	_armando = {}


## Cuadros de otro mundo (ventanita EN VIVO de Streaming): ahí no se arma
## nada (sería otra copia de todo); solo se cumple el contrato del grupo.
func preparar_ajeno(_k: Vector2i, _nodo: Node3D) -> void:
	pass


## En la web el relieve llega por HTTP y mientras Relieve.altura() da 0: no se
## arma nada de un cuadro (que puede asomarse a los vecinos) hasta tenerlo.
func _relieve_listo(k: Vector2i) -> bool:
	var listo_todo := true
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			if not Relieve.lista((k.x + dx + 0.5) * _tam, (k.y + dz + 0.5) * _tam, 0.5 if dx == 0 and dz == 0 else 1.0):
				listo_todo = false
	return listo_todo


## ¿Ya está armado lo del cuadro que contiene la posición REAL p (o no hay nada que armar)?
func armado_en(p: Vector2) -> bool:
	var k := _k(p)
	return not _indice.has(k) or _armados.has(k)


func pendientes() -> int:
	return _cola.size() + (0 if _armando.is_empty() else 1)


func _preparar(k: Vector2i, nodo: Node3D, datos: Dictionary) -> Dictionary:
	var ent: Dictionary = _indice[k]
	var origen := Vector3(k.x * _tam, 0.0, k.y * _tam)
	var m := MallaTransporte.new()
	var raiz := Node3D.new()
	raiz.name = "Transporte"
	var arboles := {}   ## tipo (0 = árbol de foto, VegetacionParque.*) -> [Array[Transform3D], PackedColorArray]
	var ma := MallaTransporte.new()   ## agua (otro material)
	var cruces := _cruces(datos.get("calles", []))
	var tr := []
	for t: Array in ent["tramos"]:
		if t[0] == "tren":
			tr.append(_armar_via.bind(m, ejes[t[1]], t[2], t[3], origen, cruces))
		else:
			var partes: PackedStringArray = (t[1] as String).split("|")
			var lista: Array = carriles[partes[0]]
			tr.append(_armar_carril.bind(m, lista[int(partes[1])], lista, t[2], t[3], origen, cruces))
	for e: Array in ent["est"]:
		tr.append(_armar_estacion.bind(m, raiz, e[0], e[1], e[2], origen))
	for a: Dictionary in ent["acc"]:
		tr.append(_armar_boca.bind(m, raiz, a, origen, datos))
	for v: Array in ent["vent"]:
		tr.append(_armar_ventila.bind(m, ejes[v[0]], v[1], origen))
	for id: String in ent["macro"]:
		tr.append(_armar_estacion_macro.bind(m, raiz, estaciones_macro[id], origen))
	for i: int in ent["parques"]:
		tr.append(_armar_parque.bind(m, ma, arboles, i, k, origen, datos))
	for i: int in ent["estadios"]:
		tr.append(EstadiosTransporte.armar.bind(m, raiz, estadios[i], origen, _letrero3d_lejos))
	for i: int in ent.get("plazas", []):
		tr.append(PlazasComerciales.armar.bind(m, raiz, plazas[i], origen, _letrero3d_lejos))
	# ferrocarril: un trabajo por tramo (el patio trae muchas vías y carros)
	for t: Array in ent.get("fc", []):
		tr.append(FerrocarrilVisible.armar.bind(m, raiz, ferrocarril, [t], [], [], origen, _letrero3d_lejos))
	if not (ent.get("fc_cruces", []) as Array).is_empty() or not (ent.get("fc_letreros", []) as Array).is_empty():
		tr.append(FerrocarrilVisible.armar.bind(m, raiz, ferrocarril, [], ent.get("fc_cruces", []), ent.get("fc_letreros", []), origen, _letrero3d_lejos))
	if not (ent["paradas"] as Array).is_empty():
		tr.append(_armar_paradas.bind(m, ent["paradas"], origen, datos))
	return {"k": k, "nodo": nodo, "m": m, "ma": ma, "raiz": raiz, "arboles": arboles, "trabajos": tr, "i": 0, "ms": 0.0}


func _terminar(st: Dictionary) -> void:
	var k: Vector2i = st["k"]
	var m: MallaTransporte = st["m"]
	var raiz: Node3D = st["raiz"]
	var arboles: Dictionary = st["arboles"]
	var ma: MallaTransporte = st["ma"]
	var nodo: Variant = st["nodo"]
	if nodo == null or not is_instance_valid(nodo) or not (nodo as Node3D).is_inside_tree():
		raiz.free()
		return
	var malla := m.a_malla()
	if malla and not ma.vacia():
		var mal_agua := ma.a_malla()
		malla.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, mal_agua.surface_get_arrays(0))
		malla.surface_set_material(1, _material_agua())
	elif malla == null and not ma.vacia():
		malla = ma.a_malla()
		malla.surface_set_material(0, _material_agua())
	if not m.vt.vacia():
		malla = m.vt.agregar_a(malla)
	if malla:
		var mi := MeshInstance3D.new()
		mi.name = "Malla"
		mi.mesh = malla
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		raiz.add_child(mi)
	var n_arboles := 0
	for tipo: int in arboles:
		var par_xf: Array = arboles[tipo]
		if (par_xf[0] as Array).is_empty() or (tipo == 0 and _cfg_arboles == null):
			continue
		raiz.add_child(_multimesh_arboles(tipo, par_xf[0], par_xf[1]))
		n_arboles += (par_xf[0] as Array).size()
	(nodo as Node3D).add_child(raiz)
	_armados[k] = raiz
	if not m.cajas.is_empty():
		_cuerpos[k] = _cuerpo(m.cajas, raiz.global_position)
	var ms: float = st["ms"]
	stats["cuadros"] = _armados.size()
	stats["triangulos"] += m.triangulos()
	stats["arboles"] += n_arboles
	stats["cajas"] += m.cajas.size()
	stats["ms_armar"] += ms
	stats["ms_max"] = maxf(stats["ms_max"], ms)


func _cuerpo(cajas: Array, pos: Vector3) -> RID:
	var b := PhysicsServer3D.body_create()
	PhysicsServer3D.body_set_mode(b, PhysicsServer3D.BODY_MODE_STATIC)
	PhysicsServer3D.body_set_space(b, get_world_3d().space)
	PhysicsServer3D.body_set_collision_layer(b, 1)
	PhysicsServer3D.body_set_collision_mask(b, 0)
	for c: Array in cajas:
		var tam: Vector3 = c[1]
		var clave := Vector3i(roundi(tam.x * 10.0), roundi(tam.y * 10.0), roundi(tam.z * 10.0))
		var f: RID = _formas.get(clave, RID())
		if not f.is_valid():
			f = PhysicsServer3D.box_shape_create()
			PhysicsServer3D.shape_set_data(f, Vector3(clave) / 20.0)
			_formas[clave] = f
		PhysicsServer3D.body_add_shape(b, f, c[0])
	PhysicsServer3D.body_set_state(b, PhysicsServer3D.BODY_STATE_TRANSFORM, Transform3D(Basis.IDENTITY, pos))
	return b


## Calles del cuadro como segmentos [a, b, ancho] (posición REAL).
func _cruces(calles: Array) -> Array:
	var out := []
	for c: Dictionary in calles:
		var s: Array = c.get("s", [])
		var w := float(c.get("w", 8.0))
		if str(c.get("t", "")) in ["footway", "path", "pedestrian", "service"] and w < 5.0:
			continue
		for i in range(0, s.size() - 3, 2):
			out.append([Vector2(s[i], s[i + 1]), Vector2(s[i + 2], s[i + 3]), w])
	return out


## Rangos de s [s0, s1] donde una calle cruza el tramo [sa, sb] de la curva.
func _huecos(c: CurvaTransporte, sa: float, sb: float, cruces: Array, lateral: float) -> Array:
	var out := []
	if cruces.is_empty():
		return out
	var a := c.punto(maxf(0.0, sa - 6.0))
	var b := c.punto(minf(c.largo, sb + 6.0))
	var dir := (b - a).normalized()
	var r := CurvaTransporte.derecha(dir)
	var min_seno := sin(deg_to_rad(config.angulo_min_cruce))
	for cr: Array in cruces:
		var p: Vector2 = cr[0]
		var q: Vector2 = cr[1]
		var d := q - p
		if d.length_squared() < 0.01:
			continue
		var seno := absf(dir.cross(d.normalized()))
		if seno < min_seno:
			continue
		for lado: float in [-1.0, 1.0]:
			var off := r * lateral * lado
			var x: Variant = Geometry2D.segment_intersects_segment(a + off, b + off, p, q)
			if x == null:
				continue
			var s := sa - 6.0 + (a + off).distance_to(x)
			var medio := (float(cr[2]) * 0.5 + config.hueco_cruce_extra) / seno
			out.append([s - medio, s + medio])
	return out


static func _en_hueco(s: float, huecos: Array) -> bool:
	for h: Array in huecos:
		if s >= h[0] and s <= h[1]:
			return true
	return false


# ------------------------------------------------------------------ tren

func _marco(c: CurvaTransporte, s: float, origen: Vector3, lateral := 0.0) -> Dictionary:
	var p := c.punto(s)
	var d := c.direccion(s)
	var r := CurvaTransporte.derecha(d)
	var pl := p + r * lateral
	var suelo := Relieve.altura(pl.x, pl.y)
	var h := c.alto(s)
	var y_via := Relieve.altura(p.x, p.y) + config.sobre_calle + h
	return {"p": Vector3(pl.x - origen.x, y_via, pl.y - origen.z), "r": Vector3(r.x, 0, r.y),
		"d": Vector3(d.x, 0, d.y), "h": h, "suelo": suelo - origen.y, "s": s}


static func _clase(h: float, cfg: ConfigTransporte) -> int:
	## 0 túnel, 1 trinchera, 2 a nivel, 3 terraplén, 4 viaducto
	if h <= -6.0:
		return 0
	if h < -0.35:
		return 1
	if h <= 0.35:
		return 2
	if h < cfg.alto_min_columnas:
		return 3
	return 4


func _armar_via(m: MallaTransporte, c: CurvaTransporte, s0: float, s1: float, origen: Vector3, cruces: Array) -> void:
	var paso := config.paso_muestreo
	var muestras: Array[Dictionary] = []
	var s := s0
	while true:
		muestras.append(_marco(c, s, origen))
		if s >= s1:
			break
		s = minf(s + paso, s1)
	# corridas por clase
	var i := 0
	while i < muestras.size():
		var cl := _clase(muestras[i]["h"], config)
		var j := i
		while j + 1 < muestras.size() and _clase(muestras[j + 1]["h"], config) == cl:
			j += 1
		var fin := mini(j + 1, muestras.size() - 1)   # la corrida llega hasta la siguiente muestra
		var corrida := muestras.slice(i, fin + 1)
		match cl:
			4:
				_viaducto(m, corrida, c, origen)
			3:
				_terraplen(m, corrida)
				_vias(m, corrida, true)
				_catenaria(m, c, corrida, origen)
			2:
				_vias(m, corrida, true)
				_bardas(m, c, corrida, cruces)
				_catenaria(m, c, corrida, origen)
			1:
				_trinchera(m, corrida)
		i = j + 1
	# portales: donde cambia de trinchera a túnel, un muro de cabeza
	for k in range(1, muestras.size()):
		var a := _clase(muestras[k - 1]["h"], config)
		var b := _clase(muestras[k]["h"], config)
		if (a == 1 and b == 0) or (a == 0 and b == 1):
			var mm: Dictionary = muestras[k] if b == 1 else muestras[k - 1]
			var base: Vector3 = mm["p"]
			base.y = mm["suelo"]
			m.caja(base + Vector3(0, 0.55, 0), Basis(mm["r"], Vector3.UP, mm["d"]),
				Vector3(config.separacion_barda * 2.0 + 0.6, 1.1, 0.5), config.color_concreto, false, true)


func _viaducto(m: MallaTransporte, corrida: Array, c: CurvaTransporte, origen: Vector3) -> void:
	var W := config.ancho_tablero
	var tablero := PackedVector2Array([Vector2(-W * 0.5, -0.25), Vector2(W * 0.5, -0.25), Vector2(W * 0.5, -0.65),
		Vector2(config.ancho_fondo_trabe * 0.5, -0.25 - config.peralte_trabe), Vector2(-config.ancho_fondo_trabe * 0.5, -0.25 - config.peralte_trabe),
		Vector2(-W * 0.5, -0.65)])
	var marcos := []
	for mu: Dictionary in corrida:
		marcos.append([mu["p"], mu["r"], Vector3.UP])
	m.extruir(marcos, tablero, config.color_concreto, true)
	for lado: float in [-1.0, 1.0]:
		var x0 := lado * (W * 0.5 - 0.25)
		var x1 := lado * W * 0.5
		var pretil := PackedVector2Array([Vector2(minf(x0, x1), -0.25), Vector2(maxf(x0, x1), -0.25),
			Vector2(maxf(x0, x1), config.alto_pretil - 0.25), Vector2(minf(x0, x1), config.alto_pretil - 0.25)])
		m.extruir(marcos, pretil, config.color_concreto.lightened(0.05), true)
	_vias(m, corrida, false)
	_catenaria(m, c, corrida, origen)
	# colisión del tablero (una caja por cada ~5 muestras)
	var k := 0
	while k < corrida.size() - 1:
		var k2 := mini(k + 5, corrida.size() - 1)
		var a: Vector3 = corrida[k]["p"]
		var b: Vector3 = corrida[k2]["p"]
		m.cajas.append(_caja_entre(a + Vector3(0, -0.25 - config.peralte_trabe * 0.5, 0), b + Vector3(0, -0.25 - config.peralte_trabe * 0.5, 0), W, config.peralte_trabe))
		for lado: float in [-1.0, 1.0]:
			var off: Vector3 = corrida[k]["r"] * lado * (W * 0.5 - 0.12)
			m.cajas.append(_caja_entre(a + off + Vector3(0, config.alto_pretil * 0.5 - 0.25, 0), b + off + Vector3(0, config.alto_pretil * 0.5 - 0.25, 0), 0.25, config.alto_pretil))
		k = k2
	# columnas con cabezal en T
	var s0: float = corrida[0]["s"]
	var s1: float = corrida[corrida.size() - 1]["s"]
	var sc := ceilf(s0 / config.paso_columnas) * config.paso_columnas
	while sc < s1:
		var mu := _marco(c, sc, origen)
		if mu["h"] >= config.alto_min_columnas:
			var top: Vector3 = mu["p"] + Vector3(0, -0.25 - config.peralte_trabe, 0)
			var base := Vector3(top.x, float(mu["suelo"]) - 0.3, top.z)
			var basis := Basis(mu["r"], Vector3.UP, mu["d"])
			var alto_col := top.y - config.alto_cabezal - base.y
			if alto_col > 0.5:
				m.caja(base + Vector3(0, alto_col * 0.5, 0), basis, Vector3(config.ancho_columna, alto_col, config.ancho_columna * 1.25),
					config.color_concreto_oscuro, false, true)
			m.caja(top - Vector3(0, config.alto_cabezal * 0.5, 0), basis, Vector3(config.largo_cabezal, config.alto_cabezal, 2.2),
				config.color_concreto_oscuro, true)
		sc += config.paso_columnas


func _caja_entre(a: Vector3, b: Vector3, ancho: float, alto: float) -> Array:
	var largo := maxf(0.1, a.distance_to(b))
	var z := (b - a) / largo if largo > 0.1 else Vector3.FORWARD
	var x := Vector3.UP.cross(z).normalized()
	if x.length_squared() < 0.5:
		x = Vector3.RIGHT
	var y := z.cross(x).normalized()
	return [Transform3D(Basis(x, y, z), (a + b) * 0.5), Vector3(ancho, alto, largo)]


func _terraplen(m: MallaTransporte, corrida: Array) -> void:
	var W := config.separacion_barda * 2.0 - 0.6
	for k in corrida.size() - 1:
		var a: Dictionary = corrida[k]
		var b: Dictionary = corrida[k + 1]
		for lado: float in [-1.0, 1.0]:
			var ra: Vector3 = a["r"] * lado * W * 0.5
			var rb: Vector3 = b["r"] * lado * W * 0.5
			var pa: Vector3 = a["p"] + ra
			var pb: Vector3 = b["p"] + rb
			m.quad(Vector3(pa.x, float(a["suelo"]) - 0.2, pa.z), Vector3(pb.x, float(b["suelo"]) - 0.2, pb.z),
				pb + Vector3(0, config.alto_pretil * 0.6, 0), pa + Vector3(0, config.alto_pretil * 0.6, 0), config.color_concreto)
		# relleno arriba (balasto general)
		m.quad(a["p"] - a["r"] * W * 0.5 - Vector3(0, 0.05, 0), a["p"] + a["r"] * W * 0.5 - Vector3(0, 0.05, 0),
			b["p"] + b["r"] * W * 0.5 - Vector3(0, 0.05, 0), b["p"] - b["r"] * W * 0.5 - Vector3(0, 0.05, 0), config.color_balasto.darkened(0.1))
		var mitad := (float(a["h"]) + float(b["h"])) * 0.5 + config.alto_pretil * 0.6
		m.cajas.append(_caja_entre(a["p"] + Vector3(0, -mitad * 0.5 + config.alto_pretil * 0.6, 0), b["p"] + Vector3(0, -mitad * 0.5 + config.alto_pretil * 0.6, 0), W, maxf(0.3, mitad)))


func _trinchera(m: MallaTransporte, corrida: Array) -> void:
	var W := config.separacion_barda * 2.0
	for k in corrida.size() - 1:
		var a: Dictionary = corrida[k]
		var b: Dictionary = corrida[k + 1]
		var ya := float(a["suelo"]) + 0.2
		var yb := float(b["suelo"]) + 0.2
		var pa: Vector3 = a["p"]
		var pb: Vector3 = b["p"]
		# hueco oscuro (más oscuro mientras más hondo)
		var hondo := clampf(-(float(a["h"]) + float(b["h"])) * 0.5 / 6.0, 0.0, 1.0)
		var col := config.color_balasto.lerp(config.color_hueco, 0.4 + 0.6 * hondo)
		m.quad(Vector3(pa.x, ya, pa.z) - a["r"] * (W * 0.5 - 0.2), Vector3(pa.x, ya, pa.z) + a["r"] * (W * 0.5 - 0.2),
			Vector3(pb.x, yb, pb.z) + b["r"] * (W * 0.5 - 0.2), Vector3(pb.x, yb, pb.z) - b["r"] * (W * 0.5 - 0.2), col)
		for lado: float in [-1.0, 1.0]:
			var qa: Vector3 = Vector3(pa.x, ya - 0.2, pa.z) + a["r"] * lado * W * 0.5
			var qb: Vector3 = Vector3(pb.x, yb - 0.2, pb.z) + b["r"] * lado * W * 0.5
			m.viga(qa + Vector3(0, 0.55, 0), qb + Vector3(0, 0.55, 0), 0.3, 1.1, config.color_concreto, true)


## Losa/balasto, durmientes y rieles de las dos vías.
func _vias(m: MallaTransporte, corrida: Array, con_durmientes: bool) -> void:
	var off := config.entre_vias * 0.5
	var marcos := []
	for mu: Dictionary in corrida:
		marcos.append([mu["p"], mu["r"], Vector3.UP])
	for lado: float in [-1.0, 1.0]:
		var o: float = lado * off
		var losa := PackedVector2Array([Vector2(o - config.ancho_balasto * 0.5, -0.32), Vector2(o - config.ancho_balasto * 0.5 + 0.3, -0.02),
			Vector2(o + config.ancho_balasto * 0.5 - 0.3, -0.02), Vector2(o + config.ancho_balasto * 0.5, -0.32)])
		m.extruir(marcos, losa, config.color_balasto)
		for riel: float in [-1.0, 1.0]:
			var x: float = o + riel * config.trocha * 0.5
			var sec := PackedVector2Array([Vector2(x - config.ancho_riel * 0.5, 0.0), Vector2(x - config.ancho_riel * 0.5, config.alto_riel),
				Vector2(x + config.ancho_riel * 0.5, config.alto_riel), Vector2(x + config.ancho_riel * 0.5, 0.0)])
			m.extruir(marcos, sec, config.color_riel)
	var pts := []
	var ders := []
	var ss := []
	for mu: Dictionary in corrida:
		pts.append(mu["p"])
		ders.append(mu["r"])
		ss.append(mu["s"])
	for lado: float in [-1.0, 1.0]:
		if con_durmientes:
			m.vt.franja(ViaTexturada.BALASTO, pts, ders, ss, config.ancho_balasto - 0.6, lado * off, -0.012)
		m.vt.franja(ViaTexturada.DURMIENTES, pts, ders, ss, 2.5, lado * off, 0.004)


func _bardas(m: MallaTransporte, c: CurvaTransporte, corrida: Array, cruces: Array) -> void:
	var s0: float = corrida[0]["s"]
	var s1: float = corrida[corrida.size() - 1]["s"]
	var huecos := _huecos(c, s0, s1, cruces, config.separacion_barda)
	for e: Dictionary in estaciones.values():
		for lid: String in e["s"]:
			if ejes.get(lid) == c:
				var se: float = e["s"][lid]
				huecos.append([se - config.largo_anden * 0.5 - 2.0, se + config.largo_anden * 0.5 + 2.0])
	for lado: float in [-1.0, 1.0]:
		var k := 0
		while k < corrida.size() - 1:
			var a: Dictionary = corrida[k]
			var b: Dictionary = corrida[k + 1]
			var sm := (float(a["s"]) + float(b["s"])) * 0.5
			k += 1
			if _en_hueco(sm, huecos):
				continue
			var pa: Vector3 = a["p"] + a["r"] * lado * config.separacion_barda
			var pb: Vector3 = b["p"] + b["r"] * lado * config.separacion_barda
			pa.y -= config.sobre_calle
			pb.y -= config.sobre_calle
			# murete de concreto + reja (cara plana)
			m.viga(pa + Vector3(0, 0.25, 0), pb + Vector3(0, 0.25, 0), 0.2, 0.5, config.color_barda, false, false)
			m.quad(pa + Vector3(0, 0.5, 0), pb + Vector3(0, 0.5, 0), pb + Vector3(0, config.alto_barda, 0), pa + Vector3(0, config.alto_barda, 0), config.color_metal)
			m.viga(pa + Vector3(0, config.alto_barda, 0), pb + Vector3(0, config.alto_barda, 0), 0.06, 0.06, config.color_metal, false)
			m.cajas.append(_caja_entre(pa + Vector3(0, config.alto_barda * 0.5, 0), pb + Vector3(0, config.alto_barda * 0.5, 0), 0.25, config.alto_barda))


func _catenaria(m: MallaTransporte, c: CurvaTransporte, corrida: Array, origen: Vector3) -> void:
	var s0: float = corrida[0]["s"]
	var s1: float = corrida[corrida.size() - 1]["s"]
	var off := config.entre_vias * 0.5
	var alto := config.alto_catenaria
	# cables: uno por vía, siguiendo la corrida
	for lado: float in [-1.0, 1.0]:
		var marcos := []
		for mu: Dictionary in corrida:
			marcos.append([mu["p"] + Vector3(0, alto - 0.6, 0), mu["r"], Vector3.UP])
		var o: float = lado * off
		m.extruir(marcos, PackedVector2Array([Vector2(o - 0.02, 0), Vector2(o, 0.04), Vector2(o + 0.02, 0)]), config.color_metal.darkened(0.3), true)
	# postes al centro con brazo
	var sp := ceilf(s0 / config.paso_catenaria) * config.paso_catenaria
	while sp < s1:
		var mu := _marco(c, sp, origen)
		var p: Vector3 = mu["p"]
		m.poste(p - Vector3(0, 0.3, 0), alto + 0.3, 0.28, config.color_metal, true)
		m.viga(p + Vector3(0, alto - 0.3, 0) - mu["r"] * (off + 0.6), p + Vector3(0, alto - 0.3, 0) + mu["r"] * (off + 0.6), 0.12, 0.18, config.color_metal)
		sp += config.paso_catenaria


func _armar_ventila(m: MallaTransporte, c: CurvaTransporte, s: float, origen: Vector3) -> void:
	var p := c.punto(s)
	var d := c.direccion(s)
	var r := CurvaTransporte.derecha(d)
	var y := Relieve.altura(p.x, p.y) + 0.26
	var base := Basis(Vector3(r.x, 0, r.y), Vector3.UP, Vector3(d.x, 0, d.y))
	var centro := Vector3(p.x - origen.x, y + 0.3, p.y - origen.z)
	m.caja(centro, base, Vector3(1.6, 0.6, 4.0), config.color_concreto_oscuro)
	for i in 6:
		var z := -1.6 + i * 0.64
		m.caja(centro + base.z * z + Vector3(0, 0.31, 0), base, Vector3(1.3, 0.02, 0.3), config.color_hueco)


# ------------------------------------------------------------------ estaciones del tren

func _letrero3d(raiz: Node3D, texto: String, pos: Vector3, mira: Vector3, tam: float, col := Color.WHITE, fondo := Color(0.1, 0.12, 0.16)) -> Label3D:
	var l := Label3D.new()
	l.text = texto
	l.pixel_size = config.pixel_letrero * tam
	l.font_size = 48
	l.outline_size = 0
	l.modulate = col
	l.double_sided = false
	l.visibility_range_end = config.distancia_letrero
	l.position = pos
	raiz.add_child(l)
	if (mira - pos).length_squared() > 0.001:
		l.look_at_from_position(pos, pos + (pos - mira), Vector3.UP)
	# placa de fondo
	var mas_larga := 0
	for renglon in texto.split("\n"):
		mas_larga = maxi(mas_larga, renglon.length())
	var ancho := mas_larga * 0.56 * 48.0 * l.pixel_size + 0.5
	var placa := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(ancho, (texto.count("\n") + 1) * 48.0 * l.pixel_size * 1.25 + 0.3)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = fondo
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	q.material = mat
	placa.mesh = q
	placa.position = Vector3(0, 0, -0.02)
	placa.visibility_range_end = config.distancia_letrero
	l.add_child(placa)
	return l


## Letrero grande (estadios): se ve desde más lejos.
func _letrero3d_lejos(raiz: Node3D, texto: String, pos: Vector3, mira: Vector3, tam: float) -> void:
	var l := _letrero3d(raiz, texto, pos, mira, tam, Color.WHITE, Color(0.12, 0.13, 0.16))
	l.visibility_range_end = config.distancia_letrero * 2.5
	for h in l.get_children():
		(h as GeometryInstance3D).visibility_range_end = l.visibility_range_end


func _lineas_texto(lineas: Array) -> String:
	var t := []
	for lid in lineas:
		t.append(str(lid).replace("L", ""))
	return "Línea " + " y ".join(t) if t.size() > 1 else "Línea %s" % t[0]


func _armar_estacion(m: MallaTransporte, raiz: Node3D, id: String, lid: String, s: float, origen: Vector3) -> void:
	var e: Dictionary = estaciones[id]
	var c: CurvaTransporte = ejes[lid]
	var mu := _marco(c, s, origen)
	var cl := _clase(mu["h"], config)
	if cl <= 1:
		return  # subterránea: la representan sus bocas
	var p: Vector3 = mu["p"]
	var r: Vector3 = mu["r"]
	var d: Vector3 = mu["d"]
	var base := Basis(r, Vector3.UP, d)
	var L := config.largo_anden
	var off_anden := config.entre_vias * 0.5 + 1.55 + config.ancho_anden * 0.5
	var elevada := cl == 4
	var col_linea: Color = colores.get(lid, Color.GRAY)
	if elevada:
		# tablero ensanchado bajo los andenes y vigas extra
		var W := config.ancho_tablero_estacion
		m.caja(p + Vector3(0, -0.55, 0), base, Vector3(W, 0.6, L + 6.0), config.color_concreto, true, true)
		m.caja(p + Vector3(0, -1.6, 0), base, Vector3(W - 3.0, 1.5, L), config.color_concreto_oscuro, true)
	for lado: float in [-1.0, 1.0]:
		var cen: Vector3 = p + r * lado * off_anden
		var y_anden := cen.y + config.alto_anden * 0.5 - (0.0 if elevada else 0.15)
		if not elevada:
			cen.y = float(mu["suelo"]) + 0.2
			y_anden = (cen.y + p.y + config.alto_anden) * 0.5
		var alto_anden := (p.y + config.alto_anden) - (cen.y if not elevada else p.y - 0.3)
		m.caja(Vector3(cen.x, y_anden if not elevada else p.y + config.alto_anden * 0.5 - 0.15, cen.z), base,
			Vector3(config.ancho_anden, alto_anden if not elevada else config.alto_anden + 0.3, L), config.color_concreto.lightened(0.08), false, true)
		var piso := p.y + config.alto_anden
		# franja amarilla de seguridad
		m.caja(Vector3(cen.x, piso + 0.01, cen.z) - r * lado * (config.ancho_anden * 0.5 - 0.25), base, Vector3(0.4, 0.02, L), Color(0.95, 0.8, 0.15))
		# techumbre: postes afuera y lámina
		var n_postes := int(L / 9.0)
		for i in n_postes + 1:
			var z := -L * 0.5 + 2.0 + i * (L - 4.0) / n_postes
			var pp: Vector3 = Vector3(cen.x, piso, cen.z) + r * lado * (config.ancho_anden * 0.5 - 0.3) + d * z
			m.poste(pp, config.alto_techo, 0.18, config.color_metal, true)
		var techo_c: Vector3 = Vector3(cen.x, piso + config.alto_techo + 0.08, cen.z) - r * lado * 0.4
		m.caja(techo_c, base, Vector3(config.ancho_anden + 1.6, 0.16, L - 2.0), config.color_techo, true)
		m.caja(techo_c + r * lado * (config.ancho_anden * 0.5 + 0.8) + Vector3(0, 0.15, 0), base, Vector3(0.12, 0.5, L - 2.0), col_linea)
		# barandal/vidrio del lado de afuera
		m.caja(Vector3(cen.x, piso + 0.55, cen.z) + r * lado * (config.ancho_anden * 0.5 - 0.05), base, Vector3(0.06, 1.1, L - 1.0), config.color_vidrio, false, true)
		# bancas
		for z: float in [-L * 0.25, 0.0, L * 0.25]:
			m.caja(Vector3(cen.x, piso + 0.23, cen.z) + r * lado * 0.6 + d * z, base, Vector3(0.45, 0.45, 2.0), config.color_banca)
		# letreros con el nombre (uno por andén, de cara a las vías)
		_letrero3d(raiz, "%s\nTren Ligero · %s" % [e["nombre"], _lineas_texto(e["lineas"])],
			Vector3(cen.x, piso + config.alto_techo - 0.5, cen.z) - r * lado * (config.ancho_anden * 0.5 - 0.4) + d * (L * 0.2), p + Vector3(0, config.alto_techo, 0), 1.0)
	if elevada:
		_escaleras(m, raiz, mu, e)
	else:
		# rampas a los andenes en los dos extremos
		for lado: float in [-1.0, 1.0]:
			for extremo: float in [-1.0, 1.0]:
				var cen: Vector3 = p + r * lado * off_anden + d * extremo * (L * 0.5)
				var abajo := Vector3(cen.x, float(mu["suelo"]) + 0.2, cen.z) + d * extremo * 8.0
				var arriba := Vector3(cen.x, p.y + config.alto_anden - 0.1, cen.z)
				m.viga(abajo, arriba, config.ancho_anden, 0.2, config.color_concreto.lightened(0.05))
		# letrero grande hacia la calle
		_letrero3d(raiz, "Estación %s" % e["nombre"], p + Vector3(0, config.alto_anden + config.alto_techo + 1.2, 0) + d * (L * 0.5 - 2.0),
			p + Vector3(0, config.alto_anden + config.alto_techo + 1.2, 0) + d * (L * 0.5 + 10.0), 1.6, Color.WHITE, col_linea.darkened(0.3))


## Torres de escaleras y elevador de una estación elevada (a cada lado, en un
## extremo), con un letrero a la calle.
func _escaleras(m: MallaTransporte, raiz: Node3D, mu: Dictionary, e: Dictionary) -> void:
	var p: Vector3 = mu["p"]
	var r: Vector3 = mu["r"]
	var d: Vector3 = mu["d"]
	var base := Basis(r, Vector3.UP, d)
	var suelo: float = mu["suelo"]
	var W := config.ancho_tablero_estacion
	var piso := p.y + config.alto_anden
	for lado: float in [-1.0, 1.0]:
		var torre: Vector3 = p + r * lado * (W * 0.5 + 2.2) + d * (config.largo_anden * 0.5 - 4.0)
		var alto := piso + 3.0 - suelo
		var t := Vector3(torre.x, suelo + alto * 0.5, torre.z)
		# cubo del elevador (vidrio) y torre de concreto
		m.caja(t, base, Vector3(2.6, alto, 2.6), config.color_vidrio, false, true)
		m.caja(Vector3(torre.x, suelo + alto + 0.1, torre.z), base, Vector3(3.2, 0.25, 3.2), config.color_techo)
		# escalera: rampa con escalones desde la banqueta hasta el andén
		var pie := Vector3(torre.x, suelo + 0.15, torre.z) - d * (alto * 1.7) + r * lado * 1.8
		var cima := Vector3(torre.x, piso, torre.z) + r * lado * 1.8
		m.viga(pie + Vector3(0, -0.2, 0), cima + Vector3(0, -0.2, 0), 2.2, 0.4, config.color_concreto_oscuro, true)
		var n := 12
		for i in n:
			var q := pie.lerp(cima, (i + 0.5) / n)
			m.caja(q + Vector3(0, 0.05, 0), base, Vector3(2.2, 0.12, 0.6), config.color_concreto.lightened(0.1))
		for b: float in [-1.0, 1.0]:
			m.viga(pie + r * b * 1.1 + Vector3(0, 1.0, 0), cima + r * b * 1.1 + Vector3(0, 1.0, 0), 0.06, 0.06, config.color_metal)
		# pasarela al andén
		m.caja(Vector3(torre.x, piso - 0.15, torre.z) - r * lado * 1.6, base, Vector3(3.4, 0.3, 2.6), config.color_concreto, true, true)
		# techumbre de la escalera
		m.viga(pie + Vector3(0, 2.8, 0) + r * lado * 0.0, cima + Vector3(0, 2.8, 0), 2.8, 0.12, config.color_techo)
		_letrero3d(raiz, "Tren Ligero\n%s · %s" % [e["nombre"], _lineas_texto(e["lineas"])], Vector3(torre.x, suelo + 3.4, torre.z) + r * lado * 1.35,
			Vector3(torre.x, suelo + 3.4, torre.z) + r * lado * 6.0, 1.0, Color.WHITE, Color(0.12, 0.14, 0.18))


## Boca de una estación subterránea: escalera que baja (hueco oscuro con
## escalones), muretes, techito y tótem con el nombre.
func _armar_boca(m: MallaTransporte, raiz: Node3D, a: Dictionary, origen: Vector3, datos: Dictionary) -> void:
	var p: Vector2 = a["p"]
	# el acceso de OSM a veces cae dentro de un edificio del mapa: se saca a la orilla
	for ed: Dictionary in datos.get("edificios", []):
		var pe := _poly(ed.get("p", []))
		if pe.size() < 3 or not _caja(pe).grow(4.0).has_point(p):
			continue
		if Geometry2D.is_point_in_polygon(p, pe) or _cerca_poly(p, pe, 3.5):
			var mejor := p
			var dmin := INF
			for i in pe.size():
				var q := Geometry2D.get_closest_point_to_segment(p, pe[i], pe[(i + 1) % pe.size()])
				if q.distance_to(p) < dmin:
					dmin = q.distance_to(p)
					mejor = q
			var cen := _caja(pe).get_center()
			p = mejor + (mejor - cen).normalized() * 4.0
	var est: Dictionary = estaciones.get(a["estacion"], {})
	var hacia: Vector2 = est.get("pos", p + Vector2(0, 1))
	var d2 := (hacia - p)
	d2 = d2.normalized() if d2.length() > 1.0 else Vector2(0, 1)
	var r2 := CurvaTransporte.derecha(d2)
	var y := Relieve.altura(p.x, p.y) + 0.27
	var d := Vector3(d2.x, 0, d2.y)
	var r := Vector3(r2.x, 0, r2.y)
	var base := Basis(r, Vector3.UP, d)
	var c := Vector3(p.x - origen.x, y, p.y - origen.z)
	var largo := 5.5
	var ancho := 2.4
	# escalones que "bajan": franjas cada vez más oscuras
	var n := 9
	for i in n:
		var t := float(i) / n
		var z := -largo * 0.5 + (i + 0.5) * largo / n
		var col := config.color_concreto.lerp(config.color_hueco, pow(t, 0.6))
		m.caja(c + d * z + Vector3(0, 0.02, 0), base, Vector3(ancho, 0.02, largo / n), col)
		m.caja(c + d * (z - largo / n * 0.5) + Vector3(0, 0.03, 0), base, Vector3(ancho, 0.02, 0.06), col.lightened(0.25))
	# muretes en U (colisión) y barandal
	for lado: float in [-1.0, 1.0]:
		m.caja(c + r * lado * (ancho * 0.5 + 0.12) + Vector3(0, 0.5, 0), base, Vector3(0.24, 1.0, largo), config.color_concreto, false, true)
	m.caja(c - d * (largo * 0.5 + 0.12) + Vector3(0, 0.5, 0), base, Vector3(ancho + 0.48, 1.0, 0.24), config.color_concreto, false, true)
	# techito
	for lado: float in [-1.0, 1.0]:
		for z: float in [-largo * 0.5 + 0.3, largo * 0.5 - 0.3]:
			m.poste(c + r * lado * (ancho * 0.5 + 0.12) + d * z + Vector3(0, 1.0, 0), 1.8, 0.1, config.color_metal)
	m.caja(c + Vector3(0, 2.85, 0), base, Vector3(ancho + 1.0, 0.12, largo + 0.6), config.color_vidrio, true)
	# tótem con el color de la(s) línea(s) y el nombre
	var tot := c - d * (largo * 0.5 + 0.8) + r * (ancho * 0.5 + 0.5)
	m.caja(tot + Vector3(0, 1.6, 0), base, Vector3(0.5, 3.2, 0.5), config.color_metal)
	var lineas: Array = a.get("lineas", [])
	for i in lineas.size():
		m.caja(tot + Vector3(0, 2.6 - i * 0.45, 0), base, Vector3(0.54, 0.35, 0.54), colores.get(lineas[i], Color.GRAY))
	_letrero3d(raiz, "Tren Ligero\n%s\n%s" % [a["nombre"], _lineas_texto(lineas)], tot + Vector3(0, 3.9, 0) - d * 0.3,
		tot + Vector3(0, 3.9, 0) - d * 5.0, 0.5)


# ------------------------------------------------------------------ Macrobús

func _armar_carril(m: MallaTransporte, c: CurvaTransporte, lista: Array, s0: float, s1: float, origen: Vector3, cruces: Array) -> void:
	var otro: CurvaTransporte = null
	for o: CurvaTransporte in lista:
		if o != c:
			otro = o
	var puntos := PackedVector3Array()
	var marcos := []
	var s := s0
	while true:
		var p := c.punto(s)
		var y := Relieve.altura(p.x, p.y) + 0.13
		puntos.append(Vector3(p.x - origen.x, y, p.y - origen.z))
		marcos.append(s)
		if s >= s1:
			break
		s = minf(s + config.paso_muestreo * 2.0, s1)
	m.cinta(puntos, config.ancho_carril, config.color_carril_macro)
	# letras "SOLO BUS" pintadas: franjas blancas en las orillas
	for lado: float in [-1.0, 1.0]:
		var orilla := PackedVector3Array()
		for i in puntos.size():
			var d := c.direccion(marcos[i])
			var r := CurvaTransporte.derecha(d)
			orilla.append(puntos[i] + Vector3(r.x, 0.005, r.y) * lado * (config.ancho_carril * 0.5 - 0.1))
		m.cinta(orilla, 0.15, Color(0.92, 0.92, 0.9))
	# separadores (bordillos confinados) del lado de afuera, con huecos en los cruces
	var huecos := _huecos(c, s0, s1, cruces, config.ancho_carril * 0.5 + 0.3)
	for id: String in estaciones_macro:
		var e: Dictionary = estaciones_macro[id]
		var pr := c.proyectar(e["pos"]) if (e["pos"] as Vector2).distance_to(c.punto((s0 + s1) * 0.5)) < 260.0 else Vector2(-1e9, 1e9)
		if pr.y < 15.0:
			huecos.append([pr.x - config.largo_anden_macro * 0.5 - 20.0, pr.x + config.largo_anden_macro * 0.5 + 20.0])
	for i in puntos.size() - 1:
		var sm := (float(marcos[i]) + float(marcos[i + 1])) * 0.5
		if _en_hueco(sm, huecos):
			continue
		var pm := c.punto(sm)
		var d := c.direccion(sm)
		var r := CurvaTransporte.derecha(d)
		var lados := [1.0, -1.0]
		if otro:
			var po := otro.proyectar(pm) if i % 4 == 0 else Vector2(0, 99.0)
			if po.y < config.ancho_carril * 1.6:
				# el otro sentido va pegado: solo del lado de afuera
				var hacia_otro := otro.punto(po.x) - pm
				lados = [-1.0 if hacia_otro.dot(r) > 0.0 else 1.0]
		for lado: float in lados:
			var off := Vector3(r.x, 0, r.y) * lado * (config.ancho_carril * 0.5 + 0.2)
			var a := puntos[i] + off + Vector3(0, config.alto_separador * 0.5 - 0.02, 0)
			var b := puntos[i + 1] + off + Vector3(0, config.alto_separador * 0.5 - 0.02, 0)
			m.viga(a, b, 0.3, config.alto_separador, Color(0.85, 0.82, 0.3), false, false)
			m.cajas.append(_caja_entre(a, b, 0.3, config.alto_separador))


func _armar_estacion_macro(m: MallaTransporte, raiz: Node3D, e: Dictionary, origen: Vector3) -> void:
	var p: Vector2 = e["pos"]
	var rumbo: float = e["rumbo"]
	var d2 := Vector2(sin(rumbo), cos(rumbo))
	var A := config.ancho_anden_macro
	var lista: Array = carriles.get(e["linea"], [])
	# estación central (Mi Macro): entre los dos carriles, del ancho que dejen
	var central := false
	var sep := 0.0
	if lista.size() == 2:
		var c0: CurvaTransporte = lista[0]
		var c1: CurvaTransporte = lista[1]
		var pr0 := c0.proyectar(p)
		var pr1 := c1.proyectar(p)
		var q0 := c0.punto(pr0.x)
		var q1 := c1.punto(pr1.x)
		sep = q0.distance_to(q1)
		if pr0.y < 14.0 and pr1.y < 14.0 and sep > config.ancho_carril + 2.4:
			central = true
			p = (q0 + q1) * 0.5
			d2 = c0.direccion(pr0.x)
			A = clampf(sep - config.ancho_carril - 0.5, 2.4, config.ancho_max_anden_macro)
	if not central:
		# que el andén no quede encima del carril: se recorre hacia afuera
		for c: CurvaTransporte in lista:
			var pr := c.proyectar(p)
			if pr.y < config.ancho_carril * 0.5 + A * 0.5 + 0.1:
				var q := c.punto(pr.x)
				var aleja := (p - q)
				if aleja.length() < 0.05:
					aleja = CurvaTransporte.derecha(d2)
				p = q + aleja.normalized() * (config.ancho_carril * 0.5 + A * 0.5 + 0.15)
	var r2 := CurvaTransporte.derecha(d2)
	var y := Relieve.altura(p.x, p.y) + 0.1
	var d := Vector3(d2.x, 0, d2.y)
	var r := Vector3(r2.x, 0, r2.y)
	var base := Basis(r, Vector3.UP, d)
	var c3 := Vector3(p.x - origen.x, y, p.y - origen.z)
	var L := config.largo_anden_macro
	var H := config.alto_anden_macro
	var HT := config.alto_techo_macro
	var metal := Color(0.78, 0.79, 0.8)
	var piso := c3 + Vector3(0, H, 0)
	# andén (nivel de piso del camión) con guarnición y franja táctil
	m.caja(c3 + Vector3(0, H * 0.5, 0), base, Vector3(A, H, L), config.color_concreto.lightened(0.05), false, true)
	m.caja(piso + Vector3(0, 0.005, 0), base, Vector3(A - 0.1, 0.01, L - 0.1), Color(0.6, 0.6, 0.62))
	for lado: float in [-1.0, 1.0]:
		m.caja(piso + Vector3(0, 0.012, 0) + r * lado * (A * 0.5 - 0.35), base, Vector3(0.4, 0.02, L - 0.2), Color(0.95, 0.8, 0.15))
		m.caja(c3 + r * lado * (A * 0.5 + 0.02) + Vector3(0, H - 0.08, 0), base, Vector3(0.05, 0.16, L), Color(0.95, 0.8, 0.15))
	# puertas: tres por lado (donde paran las del camión) con su marco; vidrio entre ellas
	var puertas: Array[float] = [-L * 0.5 + 6.0, -L * 0.5 + 12.5, -L * 0.5 + 19.5]
	var ancho_puerta := 2.2
	for lado: float in [-1.0, 1.0]:
		var muro := piso + r * lado * (A * 0.5 - 0.06)
		var z := -L * 0.5 + 0.3
		var cortes: Array[float] = []
		for pz in puertas:
			cortes.append(pz)
		cortes.append(L * 0.5 + 99.0)
		for pz in cortes:
			var z1 := minf(pz - ancho_puerta * 0.5, L * 0.5 - 0.3)
			if z1 - z > 0.2:
				var zc := (z + z1) * 0.5
				m.caja(muro + d * zc + Vector3(0, 1.15, 0), base, Vector3(0.04, 2.1, z1 - z), config.color_vidrio)
				m.caja(muro + d * zc + Vector3(0, 0.08, 0), base, Vector3(0.08, 0.16, z1 - z), metal)
				m.cajas.append([Transform3D(base, muro + d * zc + Vector3(0, 1.1, 0)), Vector3(0.1, 2.2, z1 - z)])
			if pz < L:
				# marco de la puerta y hojas corredizas entreabiertas
				for b: float in [-1.0, 1.0]:
					m.poste(muro + d * (pz + b * ancho_puerta * 0.5), 2.3, 0.1, metal)
				m.caja(muro + d * pz + Vector3(0, 2.35, 0), base, Vector3(0.12, 0.1, ancho_puerta + 0.1), metal)
				m.caja(muro + d * pz + Vector3(0, 2.6, 0), base, Vector3(0.06, 0.25, ancho_puerta), config.color_macro)
				for b: float in [-1.0, 1.0]:
					m.caja(muro + d * (pz + b * (ancho_puerta * 0.5 - 0.25)) + Vector3(0, 1.1, 0), base, Vector3(0.05, 2.1, 0.45), config.color_vidrio.darkened(0.2))
				z = pz + ancho_puerta * 0.5
	# columnas al centro en Y y techumbre curva (lámina) con faldón del color de la línea
	var n_col := int(L / 7.0)
	for i in n_col + 1:
		var z := -L * 0.5 + 1.5 + i * (L - 3.0) / n_col
		var pc := piso + d * z
		m.poste(pc, HT - 0.4, 0.22, metal, true)
		for b: float in [-1.0, 1.0]:
			m.viga(pc + Vector3(0, HT - 0.9, 0), pc + r * b * (A * 0.5 + 0.4) + Vector3(0, HT + 0.05, 0), 0.12, 0.14, metal)
		# bancas pegadas a las columnas
		if i % 2 == 1:
			m.caja(pc + Vector3(0, 0.45, 0) + d * 1.3, base, Vector3(0.45, 0.06, 1.8), metal.darkened(0.25))
	var arco := PackedVector2Array()
	var W := A + 1.4
	for k in 9:
		var t := float(k) / 8.0
		var x := -W * 0.5 + W * t
		arco.append(Vector2(x, HT + 0.55 * (1.0 - pow(2.0 * t - 1.0, 2.0))))
	var marcos := []
	for zz: float in [-L * 0.5 - 0.8, L * 0.5 + 0.8]:
		marcos.append([piso + d * zz, r, Vector3.UP])
	m.extruir(marcos, arco, config.color_techo)
	var abajo := PackedVector2Array()
	for q in arco:
		abajo.append(q - Vector2(0, 0.12))
	m.extruir(marcos, abajo, config.color_techo.darkened(0.25))
	for lado: float in [-1.0, 1.0]:
		m.caja(piso + r * lado * (W * 0.5) + Vector3(0, HT - 0.1, 0), base, Vector3(0.12, 0.45, L + 1.6), config.color_macro)
	# acceso: rampa + caseta de torniquetes en un extremo y cruce peatonal pintado
	var fin := piso + d * (L * 0.5)
	m.caja(fin + d * 1.5 + Vector3(0, 1.25, 0) + r * (A * 0.25), base, Vector3(A * 0.4, 2.5, 2.4), config.color_vidrio.darkened(0.1), false, true)
	m.caja(fin + d * 1.5 + Vector3(0, 2.55, 0), base, Vector3(A + 0.6, 0.15, 3.2), config.color_techo)
	for t in 3:
		m.caja(fin + d * 1.5 - r * (A * 0.1 + t * 0.55) + Vector3(0, 0.5, 0), base, Vector3(0.12, 1.0, 0.8), metal.darkened(0.2))
	var pie := c3 + d * (L * 0.5 + 3.0 + H / 0.08)
	m.viga(pie + Vector3(0, 0.02, 0), c3 + d * (L * 0.5 + 3.0) + Vector3(0, H - 0.08, 0), A * 0.9, 0.16, config.color_concreto)
	m.caja(c3 + d * (L * 0.5 + 1.5) + Vector3(0, H - 0.08, 0), base, Vector3(A, 0.16, 3.0), config.color_concreto, false, true)
	for b: float in [-1.0, 1.0]:
		m.viga(pie + r * b * (A * 0.45) + Vector3(0, 1.0, 0), c3 + d * (L * 0.5 + 3.0) + r * b * (A * 0.45) + Vector3(0, H + 1.0, 0), 0.06, 0.06, metal)
	var cruce := sep * 0.5 + config.ancho_carril + 3.5 if central else A * 0.5 + config.ancho_carril + 3.0
	var zc2 := L * 0.5 + 3.0 + H / 0.08 + 2.5
	for k in range(-int(cruce / 1.0), int(cruce / 1.0) + 1, 1):
		if k % 2 == 0:
			continue
		var q := c3 + d * zc2 + r * (k * 1.0) + Vector3(0, 0.06, 0)
		m.caja(q, base, Vector3(0.6, 0.02, 3.2), Color(0.92, 0.92, 0.9))
	_letrero3d(raiz, "Macrobús · %s" % e["nombre"], piso + Vector3(0, HT + 1.1, 0) + d * (L * 0.5 + 0.9),
		piso + Vector3(0, HT + 1.1, 0) + d * (L * 0.5 + 6.0), 1.2, Color.WHITE, config.color_macro.darkened(0.35))
	_letrero3d(raiz, e["nombre"], piso + Vector3(0, HT - 0.55, 0) + d * (-L * 0.25), piso + Vector3(0, HT - 0.55, 0) + d * (-L * 0.25) + r * 5.0, 0.6, Color.WHITE, config.color_macro.darkened(0.35))


# ------------------------------------------------------------------ parques

## ¿Lleva reja perimetral? Parques, bosques, jardines y unidades deportivas
## (los lineales y los muy grandes no).
static func _con_reja(nombre: String, area: float) -> bool:
	if area > 1200000.0 or nombre.contains("Lineal"):
		return false
	for pre in ["Parque", "Bosque", "Jardín", "Unidad Deportiva"]:
		if nombre.begins_with(pre):
			return true
	return false


## Ruido de valor (0..1) suave a escala `esc` m: manchas de pasto, claros,
## grupos de una especie. Determinista (mismo en todos los clientes).
static func _ruido(q: Vector2, esc: float, semilla: int) -> float:
	var p := q / esc
	var i := Vector2i(floori(p.x), floori(p.y))
	var f := p - Vector2(i)
	f = f * f * (Vector2(3, 3) - 2.0 * f)
	var a := _h01(i, semilla)
	var b := _h01(i + Vector2i(1, 0), semilla)
	var c := _h01(i + Vector2i(0, 1), semilla)
	var d := _h01(i + Vector2i(1, 1), semilla)
	return lerpf(lerpf(a, b, f.x), lerpf(c, d, f.x), f.y)


static func _h01(i: Vector2i, semilla: int) -> float:
	return float((hash(i) ^ semilla) & 65535) / 65535.0


func _armar_parque(m: MallaTransporte, ma: MallaTransporte, arboles: Dictionary, indice: int, k: Vector2i, origen: Vector3, datos: Dictionary) -> void:
	var par: Dictionary = parques[indice]
	var rect := Rect2(Vector2(k.x * _tam, k.y * _tam), Vector2(_tam, _tam))
	if not rect.intersects(par["caja"]):
		return
	var bosque: bool = par["bosque"]
	var semilla := hash(par["nombre"])
	_pasto(m, par, rect, origen, semilla)
	# andadores (los segmentos cuyo punto medio cae en el cuadro) con guarnición
	var andadores := _andadores_en(par, rect)
	var col_andador := Color(0.60, 0.50, 0.38) if bosque else config.color_andador
	for pl in andadores:
		m.cinta(_seguir_relieve(pl, origen, 0.075), config.ancho_andador + 0.45, col_andador.darkened(0.25) if bosque else Color(0.68, 0.66, 0.62))
		m.cinta(_seguir_relieve(pl, origen, 0.09), config.ancho_andador, col_andador)
	# bancas, faroles, botes y setos a lo largo de los andadores
	for pl in andadores:
		var acum := 0.0
		var sig_banca := config.paso_bancas * 0.5
		var sig_farol := config.paso_faroles * 0.3
		var sig_seto := 0.0
		var n_banca := 0
		for i in pl.size() - 1:
			var a := pl[i]
			var b := pl[i + 1]
			var largo := a.distance_to(b)
			if largo < 0.1:
				continue
			var dir := (b - a) / largo
			var der := CurvaTransporte.derecha(dir)
			while sig_banca < acum + largo:
				var q := a + dir * (sig_banca - acum) + der * (config.ancho_andador * 0.5 + 0.7)
				if not _en_calle(q, 0.3, "banca"):
					_banca(m, q, dir, origen)
				n_banca += 1
				if n_banca % 2 == 0 and not _en_calle(q + dir * 1.6, 0.1, "bote"):
					_bote(m, q + dir * 1.6, origen)
				sig_banca += config.paso_bancas
			while sig_farol < acum + largo:
				var q := a + dir * (sig_farol - acum) - der * (config.ancho_andador * 0.5 + 0.5)
				if not _en_calle(q, 0.0, "farol"):
					_farol(m, Vector3(q.x - origen.x, Relieve.altura(q.x, q.y), q.y - origen.z))
				sig_farol += config.paso_faroles
			if not bosque:
				while sig_seto < acum + largo:
					var q0 := a + dir * (sig_seto - acum)
					if _ruido(q0, 55.0, semilla ^ 77) > 0.62:
						for lado: float in [-1.0, 1.0]:
							var q := q0 + der * lado * (config.ancho_andador * 0.5 + 0.9)
							if not excluido(q) and not _en_calle(q, 0.0, "seto"):
								_poner(arboles, VegetacionParque.ARBUSTO, q, origen, 0.8 + 0.3 * _h01(Vector2i(roundi(q.x * 3.0), roundi(q.y * 3.0)), semilla), 0.0,
									Color(0.95, 1.0, 0.95).lerp(Color(0.8, 0.9, 0.75), _h01(Vector2i(roundi(q.x), roundi(q.y)), 3)))
					sig_seto += 2.2
			acum += largo
	for q in par["bancas"]:
		if rect.has_point(q) and not _en_calle(q, 0.3, "banca"):
			_banca(m, q, Vector2(1, 0), origen)
	_agua(m, ma, par, rect, origen)
	_canchas(m, par, rect, origen)
	for q in par["juegos"]:
		if rect.has_point(q) and not _en_calle(q, 3.0, "juegos"):
			_juegos(m, q, origen, semilla)
	for q in par["fuentes"]:
		if rect.has_point(q) and not _en_calle(q, 2.5, "fuente"):
			_fuente(m, q, origen)
	for kq: Array in par["kioscos"]:
		var q := Vector2(float(kq[0]), float(kq[1]))
		if rect.has_point(q) and not _en_calle(q, clampf(float(kq[2]), 3.5, 8.0) - 1.0, "kiosco"):
			_kiosco(m, q, float(kq[2]), origen)
	if par["reja"]:
		_reja(m, par, rect, origen, datos)
	# arbolado: los puntos salen del hilo (_puntos_arboles); aquí especie, tamaño y altura
	var pts: PackedVector2Array = (datos.get("arboles", {}) as Dictionary).get(indice, PackedVector2Array())
	for q in pts:
		if _en_calle(q, 0.0, "arbol"):
			continue  # (_puntos_arboles solo ve las calles de este cuadro; aquí, las de los vecinos)
		var hsh := hash(Vector2i(roundi(q.x * 10.0), roundi(q.y * 10.0))) ^ semilla
		var r := float(hsh & 1023) / 1023.0
		var grupo := _ruido(q, 48.0, semilla ^ 991)
		var tipo := 0
		if bosque:
			if grupo > 0.58:
				tipo = VegetacionParque.PINO if r < 0.75 else 0
			else:
				tipo = 0 if r < 0.86 else (VegetacionParque.PINO if r < 0.95 else VegetacionParque.JACARANDA)
		else:
			if grupo > 0.72:
				tipo = VegetacionParque.PALMA if r < 0.6 else 0
			else:
				tipo = 0 if r < 0.64 else (VegetacionParque.JACARANDA if r < 0.8 else (VegetacionParque.PALMA if r < 0.9 else VegetacionParque.PINO))
		var esc := 0.75 + 0.6 * float((hsh >> 10) & 255) / 255.0
		var tinte := Color.WHITE
		if tipo == 0:
			esc = (7.0 + float((hsh >> 16) & 255) / 255.0 * 6.0) / 6.0
			tinte = config.tinte_bosque if bosque else Color.WHITE
		elif tipo == VegetacionParque.PALMA:
			esc = 0.8 + 0.7 * float((hsh >> 10) & 255) / 255.0
		var v := float((hsh >> 20) & 255) / 255.0
		if tipo != 0:
			tinte = Color(0.88 + 0.24 * v, 0.88 + 0.24 * v, 0.88 + 0.2 * (1.0 - v))
		_poner(arboles, tipo, q, origen, esc, float(hsh & 1023) / 1023.0 * TAU, tinte)
		var y := Relieve.altura(q.x, q.y)
		m.cajas.append([Transform3D(Basis.IDENTITY, Vector3(q.x - origen.x, y + 1.5, q.y - origen.z)), Vector3(0.5, 3.0, 0.5)])


## ¿Lo de un parque en q (REAL) quedaría a menos de `holgura` m del asfalto de
## una calle (ArroyoCalles: las de este cuadro y las de los vecinos que ya
## estén)? Los polígonos de OSM de parques y sus andadores cruzan calles
## (camellones, glorietas, pasos peatonales). docs/props_arroyo.md.
func _en_calle(q: Vector2, holgura: float, que := "") -> bool:
	if float(ArroyoCalles.orilla(q, maxf(holgura, 0.0) + 0.5)[0]) < holgura:
		stats["en_calle"] += 1   # (con --props-en-calle se cuenta pero se pone igual)
		if not que.is_empty():
			en_calle_por_tipo[que] = int(en_calle_por_tipo.get(que, 0)) + 1
			if en_calle_ejemplos.size() < 30:
				en_calle_ejemplos.append([que, snappedf(q.x, 0.01), snappedf(q.y, 0.01)])
		return MobiliarioArroyo.activo
	return false


## Agrega una instancia de árbol/planta (tipo 0 = árbol de foto) en q.
func _poner(arboles: Dictionary, tipo: int, q: Vector2, origen: Vector3, esc: float, giro: float, tinte: Color) -> void:
	if not arboles.has(tipo):
		arboles[tipo] = [[], PackedColorArray()]
	var par_xf: Array = arboles[tipo]
	var ancho := esc
	if tipo == 0:
		ancho = esc * 0.75 * (0.85 + 0.3 * fposmod(giro * 7.3, 1.0))
	var basis := Basis(Vector3.UP, giro).scaled(Vector3(ancho, esc, ancho))
	(par_xf[0] as Array).append(Transform3D(basis, Vector3(q.x - origen.x, Relieve.altura(q.x, q.y), q.y - origen.z)))
	var cols: PackedColorArray = par_xf[1]
	cols.append(tinte)
	par_xf[1] = cols


func _andadores_en(par: Dictionary, rect: Rect2) -> Array[PackedVector2Array]:
	var andadores: Array[PackedVector2Array] = []
	for cm: PackedVector2Array in par["caminos"]:
		var actual := PackedVector2Array()
		for i in cm.size() - 1:
			var a := cm[i]
			var b := cm[i + 1]
			if rect.has_point((a + b) * 0.5):
				if actual.is_empty():
					actual.append(a)
				actual.append(b)
			elif not actual.is_empty():
				andadores.append(actual)
				actual = PackedVector2Array()
		if not actual.is_empty():
			andadores.append(actual)
	return andadores


## Polilínea sobre el relieve (cada 3 m) a `dy` del piso, en coordenadas del cuadro.
func _seguir_relieve(pl: PackedVector2Array, origen: Vector3, dy: float) -> PackedVector3Array:
	var tramo := PackedVector3Array()
	for i in pl.size() - 1:
		var a := pl[i]
		var b := pl[i + 1]
		var n := maxi(1, ceili(a.distance_to(b) / 3.0))
		for j in n:
			var q := a.lerp(b, float(j) / n)
			tramo.append(Vector3(q.x - origen.x, Relieve.altura(q.x, q.y) + dy, q.y - origen.z))
	var ult := pl[pl.size() - 1]
	tramo.append(Vector3(ult.x - origen.x, Relieve.altura(ult.x, ult.y) + dy, ult.y - origen.z))
	return tramo


## Pasto con variación: manchas irregulares (más claro, más oscuro, seco; en
## los bosques, hojarasca y tierra) encima del verde del cuadro.
func _pasto(m: MallaTransporte, par: Dictionary, rect: Rect2, origen: Vector3, semilla: int) -> void:
	var paso := 11.0
	var area := rect.intersection(par["caja"])
	var poly: PackedVector2Array = par["poly"]
	var bosque: bool = par["bosque"]
	var x := floorf(area.position.x / paso) * paso
	while x < area.end.x:
		var z := floorf(area.position.y / paso) * paso
		while z < area.end.y:
			var hsh := hash(Vector2i(roundi(x), roundi(z))) ^ semilla
			var q := Vector2(x + float(hsh & 255) / 255.0 * paso, z + float((hsh >> 8) & 255) / 255.0 * paso)
			z += paso
			if float((hsh >> 16) & 255) / 255.0 > 0.6:
				continue
			if not rect.has_point(q) or not Geometry2D.is_point_in_polygon(q, poly):
				continue
			var dentro_de_algo := false
			for agua: PackedVector2Array in par["agua"]:
				if Geometry2D.is_point_in_polygon(q, agua) or _cerca_poly(q, agua, 6.0):
					dentro_de_algo = true
			for cn: PackedVector2Array in par["canchas"]:
				if Geometry2D.is_point_in_polygon(q, cn):
					dentro_de_algo = true
			if dentro_de_algo or excluido(q):
				continue
			var n := _ruido(q, 40.0, semilla)
			var brillo := 0.92 + 0.16 * float((hsh >> 24) & 127) / 127.0
			var col: Color
			if bosque:
				col = Color(0.34, 0.30, 0.21).lerp(Color(0.22, 0.33, 0.15), n)
			elif n < 0.28:
				col = Color(0.54, 0.52, 0.32)
			elif n < 0.62:
				col = Color(0.33, 0.49, 0.21)
			else:
				col = Color(0.24, 0.40, 0.17)
			col = Color(col.r * brillo, col.g * brillo, col.b * brillo)
			var radio := 3.5 + 3.5 * float((hsh >> 4) & 255) / 255.0
			var lados := 7
			var cen := Vector3(q.x - origen.x, Relieve.altura(q.x, q.y) + 0.05, q.y - origen.z)
			var prev := Vector3.ZERO
			var primero := Vector3.ZERO
			for i in lados + 1:
				var a := TAU * (i % lados) / lados + float(hsh & 63) * 0.1
				var rr := radio * (0.7 + 0.45 * float((hsh >> (i % 7 * 3)) & 7) / 7.0)
				var w := q + Vector2(cos(a), sin(a)) * rr
				var pv := Vector3(w.x - origen.x, Relieve.altura(w.x, w.y) + 0.05, w.y - origen.z)
				if i == 0:
					primero = pv
				else:
					m.tri(cen, prev, pv if i < lados else primero, col)
				prev = pv
		x += paso


## Agua: el polígono recortado al cuadro y triangulado (superficie con
## material de agua, plana a la altura de su orilla), con orilla de piedra.
func _agua(m: MallaTransporte, ma: MallaTransporte, par: Dictionary, rect: Rect2, origen: Vector3) -> void:
	var caja_rect := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])
	for agua: PackedVector2Array in par["agua"]:
		if not _caja(agua).intersects(rect):
			continue
		# nivel: mediana de la orilla que ya tiene relieve
		var alturas: Array[float] = []
		for q in agua:
			if Relieve.lista(q.x, q.y, 2.0):
				alturas.append(Relieve.altura(q.x, q.y))
		if alturas.is_empty():
			var c := _caja(agua).get_center()
			alturas.append(Relieve.altura(c.x, c.y))
		alturas.sort()
		var nivel: float = alturas[alturas.size() / 2] + 0.1
		for parte: PackedVector2Array in Geometry2D.intersect_polygons(agua, caja_rect):
			if Geometry2D.is_polygon_clockwise(parte) != Geometry2D.is_polygon_clockwise(agua):
				continue  # hueco
			var tris := Geometry2D.triangulate_polygon(parte)
			for t in range(0, tris.size(), 3):
				var a := parte[tris[t]]
				var b := parte[tris[t + 1]]
				var c := parte[tris[t + 2]]
				ma.tri(Vector3(a.x - origen.x, nivel, a.y - origen.z), Vector3(b.x - origen.x, nivel, b.y - origen.z),
					Vector3(c.x - origen.x, nivel, c.y - origen.z), config.color_agua)
		# orilla de piedra
		for i in agua.size():
			var a := agua[i]
			var b := agua[(i + 1) % agua.size()]
			if rect.has_point((a + b) * 0.5):
				m.viga(Vector3(a.x - origen.x, maxf(nivel, Relieve.altura(a.x, a.y)) + 0.1, a.y - origen.z),
					Vector3(b.x - origen.x, maxf(nivel, Relieve.altura(b.x, b.y)) + 0.1, b.y - origen.z), 0.6, 0.4, Color(0.58, 0.55, 0.5))


## Canchas de OSM (leisure=pitch): superficie según el deporte, líneas,
## porterías / tableros / red y malla ciclónica (postes y tubos).
func _canchas(m: MallaTransporte, par: Dictionary, rect: Rect2, origen: Vector3) -> void:
	var lista: Array = par["canchas"]
	var deportes: Array = par["deportes"]
	for idx in lista.size():
		var cn: PackedVector2Array = lista[idx]
		var dep := str(deportes[idx]) if idx < deportes.size() else ""
		var cen := Vector2.ZERO
		for q in cn:
			cen += q
		cen /= cn.size()
		if not rect.has_point(cen):
			continue
		var col := Color(0.30, 0.47, 0.22)
		var linea := Color(0.92, 0.92, 0.9)
		match dep:
			"soccer":
				col = Color(0.20, 0.50, 0.22)
			"basketball":
				col = Color(0.62, 0.36, 0.26) if hash(cen) % 2 == 0 else Color(0.18, 0.42, 0.50)
			"tennis":
				col = Color(0.20, 0.45, 0.40)
			"baseball", "softball":
				col = Color(0.62, 0.48, 0.34)
			"volleyball", "beachvolleyball":
				col = Color(0.82, 0.72, 0.52)
			"skateboard", "fronton", "frontón", "frontenis", "fontennis", "pelota_vasca", "bmx":
				col = Color(0.62, 0.62, 0.6)
		var tris := Geometry2D.triangulate_polygon(cn)
		for t in range(0, tris.size(), 3):
			var pts: Array[Vector3] = []
			for u in 3:
				var q := cn[tris[t + u]]
				pts.append(Vector3(q.x - origen.x, Relieve.altura(q.x, q.y) + 0.1, q.y - origen.z))
			m.tri(pts[0], pts[1], pts[2], col)
		var ej := EstadiosTransporte._ejes({"cancha": cn, "poly": cn})
		var c2: Vector2 = ej["c"]
		var u2: Vector2 = ej["u"]
		var v2: Vector2 = ej["v"]
		var med: Vector2 = ej["med"]
		var y := Relieve.altura(c2.x, c2.y) + 0.12
		var c3 := Vector3(c2.x - origen.x, y, c2.y - origen.z)
		var U := Vector3(u2.x, 0, u2.y)
		var V := Vector3(v2.x, 0, v2.y)
		var lx := med.x - 1.0
		var ly := med.y - 1.0
		if lx < 3.0 or ly < 2.0:
			continue
		if dep in ["soccer", "basketball", "tennis", "volleyball", "american_football", "handball", ""]:
			for e: Array in [[Vector2(-lx, -ly), Vector2(lx, -ly)], [Vector2(-lx, ly), Vector2(lx, ly)], [Vector2(-lx, -ly), Vector2(-lx, ly)], [Vector2(lx, -ly), Vector2(lx, ly)], [Vector2(0, -ly), Vector2(0, ly)]]:
				var a: Vector2 = e[0]
				var b: Vector2 = e[1]
				m.viga(c3 + U * a.x + V * a.y, c3 + U * b.x + V * b.y, 0.1, 0.01, linea, false, false)
		match dep:
			"soccer", "american_football", "handball", "":
				var ancho := clampf(ly * 0.25, 1.5, 3.66)
				for lado: float in [-1.0, 1.0]:
					var pp := c3 + U * lado * lx
					for b: float in [-1.0, 1.0]:
						m.poste(pp + V * b * ancho, 2.2 if ancho > 2.5 else 2.0, 0.1, linea, true)
					m.viga(pp - V * ancho + Vector3(0, 2.1, 0), pp + V * ancho + Vector3(0, 2.1, 0), 0.1, 0.1, linea)
			"basketball":
				for lado: float in [-1.0, 1.0]:
					var pp := c3 + U * lado * (lx + 0.6)
					m.poste(pp, 3.4, 0.14, Color(0.25, 0.27, 0.3), true)
					var tab := pp - U * lado * 0.6 + Vector3(0, 3.35, 0)
					m.caja(tab, Basis(V, Vector3.UP, U), Vector3(1.8, 1.05, 0.06), Color(0.95, 0.95, 0.95))
					m.caja(tab - U * lado * 0.3 + Vector3(0, -0.35, 0), Basis.IDENTITY, Vector3(0.45, 0.03, 0.45), Color(0.9, 0.35, 0.1))
			"tennis", "volleyball", "beachvolleyball":
				for b: float in [-1.0, 1.0]:
					m.poste(c3 + V * b * (ly + 0.4), 1.1 if dep == "tennis" else 2.4, 0.08, Color(0.3, 0.3, 0.3))
				var alto := 0.95 if dep == "tennis" else 2.35
				m.quad(c3 - V * ly + Vector3(0, alto - 0.8, 0), c3 + V * ly + Vector3(0, alto - 0.8, 0), c3 + V * ly + Vector3(0, alto, 0), c3 - V * ly + Vector3(0, alto, 0), Color(0.18, 0.18, 0.2))
		# malla ciclónica alrededor de las canchas chicas (postes y tubos)
		if dep in ["basketball", "tennis", "soccer", "fronton", "frontón", "frontenis"] and med.x * med.y * 4.0 < 3500.0:
			var esq := [c3 + U * (lx + 2.5) + V * (ly + 2.0), c3 - U * (lx + 2.5) + V * (ly + 2.0), c3 - U * (lx + 2.5) - V * (ly + 2.0), c3 + U * (lx + 2.5) - V * (ly + 2.0)]
			for i in 4:
				var a: Vector3 = esq[i]
				var b: Vector3 = esq[(i + 1) % 4]
				var largo := a.distance_to(b)
				var n := maxi(1, int(largo / 3.0))
				for j in n + 1:
					m.poste(a.lerp(b, float(j) / n), 3.2, 0.07, Color(0.55, 0.56, 0.58))
				for h: float in [1.6, 3.15]:
					m.viga(a + Vector3(0, h, 0), b + Vector3(0, h, 0), 0.05, 0.05, Color(0.55, 0.56, 0.58))
				# la malla: cara gris muy clara entre tubos (se lee como alambre de lejos)
				m.quad(a + Vector3(0, 0.05, 0), b + Vector3(0, 0.05, 0), b + Vector3(0, 3.1, 0), a + Vector3(0, 3.1, 0), Color(0.66, 0.68, 0.68, 1.0))
				if i % 2 == 0:
					m.cajas.append(_caja_entre(a + Vector3(0, 1.6, 0), b + Vector3(0, 1.6, 0), 0.1, 3.2))


## Reja perimetral (murete de cantera, barrotes y pilares) adentro de la
## orilla del parque, con huecos donde entra un andador (portada con pilares)
## y donde pasa una calle.
func _reja(m: MallaTransporte, par: Dictionary, rect: Rect2, origen: Vector3, datos: Dictionary) -> void:
	var poly: PackedVector2Array = par["poly"]
	var calles: Array = []
	for c: Dictionary in datos.get("calles", []):
		if str(c.get("t", "")) in ["footway", "path", "pedestrian", "cycleway", "steps"]:
			continue
		calles.append(c)
	var caminos: Array[PackedVector2Array] = []
	for cm: PackedVector2Array in par["caminos"]:
		if _caja(cm).grow(6.0).intersects(rect):
			caminos.append(cm)
	var cantera := Color(0.80, 0.70, 0.56)
	var forja := Color(0.10, 0.12, 0.11)
	const PIEZA := 3.0
	for i in poly.size():
		var a0 := poly[i]
		var b0 := poly[(i + 1) % poly.size()]
		var largo := a0.distance_to(b0)
		if largo < 1.0 or not rect.has_point((a0 + b0) * 0.5):
			continue
		var dir := (b0 - a0) / largo
		var nor := CurvaTransporte.derecha(dir)
		if not Geometry2D.is_point_in_polygon((a0 + b0) * 0.5 + nor * 2.0, poly):
			nor = -nor
		var n := maxi(1, roundi(largo / PIEZA))
		for j in n:
			var a := a0.lerp(b0, float(j) / n) + nor * 1.2
			var b := a0.lerp(b0, float(j + 1) / n) + nor * 1.2
			var mid := (a + b) * 0.5
			if excluido(mid):
				continue
			# ¿pasa una calle?
			var en_calle := false
			for c: Dictionary in calles:
				var s: Array = c.get("s", [])
				var w := float(c.get("w", 8.0)) * 0.5 + 0.4
				for t in range(0, s.size() - 3, 2):
					if Geometry2D.get_closest_point_to_segment(mid, Vector2(s[t], s[t + 1]), Vector2(s[t + 2], s[t + 3])).distance_to(mid) < w:
						en_calle = true
						break
				if en_calle:
					break
			if en_calle:
				continue
			# ¿entra un andador?
			var entrada := false
			for cm in caminos:
				for t in cm.size() - 1:
					if Geometry2D.segment_intersects_segment(a - dir * 1.5 - nor * 3.0, b + dir * 1.5 - nor * 3.0, cm[t], cm[t + 1]) != null \
							or Geometry2D.segment_intersects_segment(a - dir * 1.5 + nor * 3.0, b + dir * 1.5 + nor * 3.0, cm[t], cm[t + 1]) != null:
						entrada = true
						break
				if entrada:
					break
			var ya := Relieve.altura(a.x, a.y)
			var yb := Relieve.altura(b.x, b.y)
			var pa := Vector3(a.x - origen.x, ya, a.y - origen.z)
			var pb := Vector3(b.x - origen.x, yb, b.y - origen.z)
			if entrada:
				for p in [pa, pb]:
					m.caja(p + Vector3(0, 1.3, 0), Basis.IDENTITY, Vector3(0.6, 2.6, 0.6), cantera, false, true)
					m.caja(p + Vector3(0, 2.7, 0), Basis.IDENTITY, Vector3(0.8, 0.2, 0.8), cantera.darkened(0.1))
				continue
			m.viga(pa + Vector3(0, 0.22, 0), pb + Vector3(0, 0.22, 0), 0.35, 0.5, cantera, false, false)
			m.caja(pa + Vector3(0, 1.05, 0), Basis.IDENTITY, Vector3(0.4, 2.1, 0.4), cantera, false, false)
			m.caja(pa + Vector3(0, 2.15, 0), Basis.IDENTITY, Vector3(0.5, 0.12, 0.5), cantera.darkened(0.1))
			m.viga(pa + Vector3(0, 1.95, 0), pb + Vector3(0, 1.95, 0), 0.05, 0.06, forja)
			m.viga(pa + Vector3(0, 0.55, 0), pb + Vector3(0, 0.55, 0), 0.05, 0.05, forja)
			var d3 := Vector3(dir.x, 0, dir.y)
			var barras := int(PIEZA / 0.22)
			for t in range(1, barras):
				var p := pa.lerp(pb, float(t) / barras)
				m.quad(p + Vector3(0, 0.45, 0) - d3 * 0.012, p + Vector3(0, 0.45, 0) + d3 * 0.012, p + Vector3(0, 2.05, 0) + d3 * 0.012, p + Vector3(0, 2.05, 0) - d3 * 0.012, forja)
			m.cajas.append(_caja_entre(pa + Vector3(0, 1.05, 0), pb + Vector3(0, 1.05, 0), 0.3, 2.1))


## En el hilo: puntos de los árboles del parque en el cuadro k (rejilla con
## jitter, con claros donde el ruido es bajo; sin caer en agua, andadores,
## canchas, calles ni edificios del intermedio, ni en la vía/carriles).
## Solo lee datos que no cambian.
func _puntos_arboles(par: Dictionary, k: Vector2i, datos: Dictionary) -> PackedVector2Array:
	var out := PackedVector2Array()
	var rect := Rect2(Vector2(k.x * _tam, k.y * _tam), Vector2(_tam, _tam))
	if not rect.intersects(par["caja"]):
		return out
	var poly: PackedVector2Array = par["poly"]
	var semilla := hash(par["nombre"])
	var paso := config.paso_arboles_bosque if par["bosque"] else config.paso_arboles_parque
	var claro := 0.12 if par["bosque"] else (0.5 if (par["nombre"] as String).begins_with("Unidad") else 0.32)
	var zona := rect.grow(10.0)
	var andadores: Array[PackedVector2Array] = []
	for cm: PackedVector2Array in par["caminos"]:
		if _caja(cm).intersects(zona):
			andadores.append(cm)
	var calles: Array = []
	for c: Dictionary in datos.get("calles", []):
		if str(c.get("t", "")) in ["footway", "path"]:
			continue
		calles.append(c)
	var edificios: Array = []
	for ed: Dictionary in datos.get("edificios", []):
		var pe := _poly(ed.get("p", []))
		if pe.size() >= 3 and _caja(pe).grow(3.0).intersects(par["caja"]):
			edificios.append([_caja(pe).grow(2.5), pe])
	var area := rect.intersection(par["caja"])
	var x := floorf(area.position.x / paso) * paso
	while x < area.end.x and out.size() < config.max_arboles_cuadro:
		var z := floorf(area.position.y / paso) * paso
		while z < area.end.y and out.size() < config.max_arboles_cuadro:
			var hsh := hash(Vector2i(roundi(x), roundi(z))) ^ semilla
			var q := Vector2(x + (float(hsh & 255) / 255.0) * paso * 0.9, z + (float((hsh >> 8) & 255) / 255.0) * paso * 0.9)
			z += paso
			if not rect.has_point(q) or not Geometry2D.is_point_in_polygon(q, poly):
				continue
			if _ruido(q, 38.0, semilla ^ 4242) < claro:
				continue
			if excluido(q) or _cerca_de_algo(q, par, andadores, calles, edificios):
				continue
			out.append(q)
		x += paso
	return out


func _cerca_de_algo(q: Vector2, par: Dictionary, andadores: Array[PackedVector2Array], calles: Array, edificios: Array) -> bool:
	for agua: PackedVector2Array in par["agua"]:
		if Geometry2D.is_point_in_polygon(q, agua) or _cerca_poly(q, agua, 2.5):
			return true
	for cn: PackedVector2Array in par["canchas"]:
		if Geometry2D.is_point_in_polygon(q, cn) or _cerca_poly(q, cn, 3.0):
			return true
	for kq: Array in par["kioscos"]:
		if q.distance_to(Vector2(float(kq[0]), float(kq[1]))) < float(kq[2]) + 4.0:
			return true
	for jq in par["juegos"]:
		if q.distance_to(jq) < 9.0:
			return true
	for fq in par["fuentes"]:
		if q.distance_to(fq) < 6.0:
			return true
	if par["reja"] and _cerca_poly(q, par["poly"], 3.0):
		return true
	for pl in andadores:
		for i in pl.size() - 1:
			if Geometry2D.get_closest_point_to_segment(q, pl[i], pl[i + 1]).distance_to(q) < config.ancho_andador * 0.5 + 1.6:
				return true
	for c: Dictionary in calles:
		var s: Array = c.get("s", [])
		var w := float(c.get("w", 8.0)) * 0.5 + 2.0
		for i in range(0, s.size() - 3, 2):
			var a := Vector2(s[i], s[i + 1])
			var b := Vector2(s[i + 2], s[i + 3])
			if Geometry2D.get_closest_point_to_segment(q, a, b).distance_to(q) < w:
				return true
	for ed: Array in edificios:
		if (ed[0] as Rect2).has_point(q) and (Geometry2D.is_point_in_polygon(q, ed[1]) or _cerca_poly(q, ed[1], 2.5)):
			return true
	return false


static func _cerca_poly(q: Vector2, p: PackedVector2Array, r: float) -> bool:
	for i in p.size():
		if Geometry2D.get_closest_point_to_segment(q, p[i], p[(i + 1) % p.size()]).distance_to(q) < r:
			return true
	return false


func _banca(m: MallaTransporte, q: Vector2, dir: Vector2, origen: Vector3) -> void:
	var y := Relieve.altura(q.x, q.y)
	var d := Vector3(dir.x, 0, dir.y)
	var r := Vector3(-dir.y, 0, dir.x)
	var base := Basis(r, Vector3.UP, d)
	var c := Vector3(q.x - origen.x, y, q.y - origen.z)
	var forja := Color(0.12, 0.14, 0.13)
	for k in 3:
		m.caja(c + Vector3(0, 0.45, 0) + r * (-0.16 + k * 0.16), base, Vector3(0.13, 0.05, 1.8), config.color_banca.lightened(0.05 * k))
	for k in 2:
		m.caja(c + Vector3(0, 0.66 + k * 0.17, 0) - r * 0.27, base, Vector3(0.04, 0.12, 1.8), config.color_banca)
	for z: float in [-0.75, 0.75]:
		m.caja(c + Vector3(0, 0.22, 0) + d * z, base, Vector3(0.48, 0.44, 0.06), forja)
		m.viga(c + Vector3(0, 0.44, 0) + d * z - r * 0.24, c + Vector3(0, 0.95, 0) + d * z - r * 0.3, 0.05, 0.05, forja)
	m.cajas.append([Transform3D(base, c + Vector3(0, 0.4, 0)), Vector3(0.6, 0.8, 1.9)])


## Farol de parque estilo colonial: base, poste, linterna y sombrero.
func _farol(m: MallaTransporte, base: Vector3) -> void:
	var negro := Color(0.10, 0.11, 0.11)
	m.caja(base + Vector3(0, 0.35, 0), Basis.IDENTITY, Vector3(0.32, 0.7, 0.32), negro)
	m.poste(base, 3.9, 0.11, negro, true)
	m.caja(base + Vector3(0, 3.92, 0), Basis.IDENTITY, Vector3(0.28, 0.08, 0.28), negro)
	m.caja(base + Vector3(0, 4.2, 0), Basis.IDENTITY, Vector3(0.34, 0.48, 0.34), Color(0.98, 0.94, 0.78))
	m.caja(base + Vector3(0, 4.5, 0), Basis.IDENTITY, Vector3(0.5, 0.1, 0.5), negro)
	m.caja(base + Vector3(0, 4.6, 0), Basis.IDENTITY, Vector3(0.12, 0.12, 0.12), negro)


func _bote(m: MallaTransporte, q: Vector2, origen: Vector3) -> void:
	var c := Vector3(q.x - origen.x, Relieve.altura(q.x, q.y), q.y - origen.z)
	m.caja(c + Vector3(0, 0.45, 0), Basis.IDENTITY, Vector3(0.45, 0.9, 0.45), Color(0.18, 0.36, 0.22), false, true)
	m.caja(c + Vector3(0, 0.92, 0), Basis.IDENTITY, Vector3(0.5, 0.06, 0.5), Color(0.12, 0.2, 0.14))


func _juegos(m: MallaTransporte, q: Vector2, origen: Vector3, semilla: int) -> void:
	var y := Relieve.altura(q.x, q.y)
	var c := Vector3(q.x - origen.x, y, q.y - origen.z)
	var giro := float(hash(q) & 1023) / 1023.0 * TAU
	var b := Basis(Vector3.UP, giro)
	var X := b.x
	var Z := b.z
	# piso de hule (colores) con bordillo
	m.caja(c + Vector3(0, 0.06, 0), b, Vector3(14, 0.12, 10), Color(0.70, 0.30, 0.22) if semilla % 2 == 0 else Color(0.22, 0.45, 0.55))
	m.caja(c + Vector3(0, 0.08, 0) + X * 3.5, b, Vector3(5, 0.12, 9), Color(0.25, 0.55, 0.3))
	# torre con resbamolesto y techito
	var t := c - X * 3.5
	for px: float in [-0.8, 0.8]:
		for pz: float in [-0.8, 0.8]:
			m.poste(t + X * px + Z * pz, 3.2, 0.12, Color(0.85, 0.2, 0.15))
	m.caja(t + Vector3(0, 1.5, 0), b, Vector3(1.8, 0.12, 1.8), Color(0.95, 0.75, 0.1))
	m.caja(t + Vector3(0, 3.25, 0), b, Vector3(2.1, 0.12, 2.1), Color(0.15, 0.45, 0.85))
	m.viga(t + Vector3(0, 3.3, 0) - X * 1.05, t + Vector3(0, 3.9, 0), 0.1, 0.1, Color(0.15, 0.45, 0.85))
	m.viga(t + Vector3(0, 3.3, 0) + X * 1.05, t + Vector3(0, 3.9, 0), 0.1, 0.1, Color(0.15, 0.45, 0.85))
	m.viga(t + X * 0.9 + Vector3(0, 1.5, 0), t + X * 4.0 + Vector3(0, 0.25, 0), 0.8, 0.08, Color(0.15, 0.65, 0.3))
	m.viga(t - Z * 0.9 + Vector3(0, 1.5, 0), t - Z * 3.2 + Vector3(0, 0.1, 0), 0.7, 0.1, Color(0.95, 0.75, 0.1))  # escalera
	# columpios
	var s := c + X * 3.0
	for pz: float in [-1.6, 1.6]:
		m.viga(s - X * 0.8 + Z * pz, s + Vector3(0, 2.4, 0) + Z * pz, 0.1, 0.1, Color(0.2, 0.4, 0.8))
		m.viga(s + X * 0.8 + Z * pz, s + Vector3(0, 2.4, 0) + Z * pz, 0.1, 0.1, Color(0.2, 0.4, 0.8))
	m.viga(s + Vector3(0, 2.4, 0) - Z * 1.6, s + Vector3(0, 2.4, 0) + Z * 1.6, 0.12, 0.12, Color(0.2, 0.4, 0.8))
	for pz: float in [-0.6, 0.6]:
		m.viga(s + Vector3(0, 2.4, 0) + Z * pz, s + Vector3(0, 0.55, 0) + Z * pz, 0.02, 0.02, Color(0.3, 0.3, 0.3))
		m.caja(s + Vector3(0, 0.5, 0) + Z * pz, b, Vector3(0.25, 0.05, 0.5), Color(0.1, 0.1, 0.1))
	# sube y baja
	var sb := c + Z * 3.6
	m.caja(sb + Vector3(0, 0.3, 0), b, Vector3(0.3, 0.6, 0.3), Color(0.85, 0.2, 0.15))
	m.viga(sb - X * 1.8 + Vector3(0, 0.25, 0), sb + X * 1.8 + Vector3(0, 0.75, 0), 0.25, 0.08, Color(0.95, 0.75, 0.1))
	m.cajas.append([Transform3D(b, t + Vector3(0, 1.6, 0)), Vector3(2.0, 3.2, 2.0)])
	m.cajas.append([Transform3D(b, s + Vector3(0, 1.2, 0)), Vector3(1.8, 2.4, 3.4)])


## Fuente de dos platos con su chorro.
func _fuente(m: MallaTransporte, q: Vector2, origen: Vector3) -> void:
	var y := Relieve.altura(q.x, q.y)
	var c := Vector3(q.x - origen.x, y, q.y - origen.z)
	var cantera := Color(0.78, 0.72, 0.62)
	var lados := 12
	var radio := 3.5
	for i in lados:
		var a0 := TAU * i / lados
		var a1 := TAU * (i + 1) / lados
		var p0 := c + Vector3(cos(a0), 0, sin(a0)) * radio
		var p1 := c + Vector3(cos(a1), 0, sin(a1)) * radio
		m.viga(p0 + Vector3(0, 0.3, 0), p1 + Vector3(0, 0.3, 0), 0.45, 0.6, cantera, false, false)
		m.tri(c + Vector3(0, 0.45, 0), p0 + Vector3(0, 0.45, 0) - (p0 - c).normalized() * 0.2, p1 + Vector3(0, 0.45, 0) - (p1 - c).normalized() * 0.2, config.color_agua.lightened(0.15))
		# plato de arriba
		var q0 := c + Vector3(cos(a0), 0, sin(a0)) * 1.3 + Vector3(0, 1.35, 0)
		var q1 := c + Vector3(cos(a1), 0, sin(a1)) * 1.3 + Vector3(0, 1.35, 0)
		m.tri(c + Vector3(0, 1.15, 0), q1, q0, cantera.darkened(0.15))
		m.tri(c + Vector3(0, 1.36, 0), q0 - (q0 - c - Vector3(0, 1.35, 0)) * 0.1, q1 - (q1 - c - Vector3(0, 1.35, 0)) * 0.1, config.color_agua.lightened(0.3))
	m.poste(c, 1.3, 0.35, cantera)
	m.poste(c + Vector3(0, 1.35, 0), 0.6, 0.18, cantera)
	# chorro: columna blanca azulada que se abre arriba
	var agua := Color(0.80, 0.88, 0.92)
	m.viga(c + Vector3(0, 1.9, 0), c + Vector3(0, 3.4, 0), 0.12, 0.12, agua)
	for i in 6:
		var a := TAU * i / 6.0
		m.viga(c + Vector3(0, 3.3, 0), c + Vector3(cos(a) * 0.9, 1.5, sin(a) * 0.9), 0.06, 0.06, agua)
	m.cajas.append([Transform3D(Basis.IDENTITY, c + Vector3(0, 0.3, 0)), Vector3(radio * 1.8, 0.6, radio * 1.8)])


## Kiosco de parque (OSM leisure=bandstand): plataforma octagonal de cantera,
## columnas de forja, barandal y cúpula con linternilla.
func _kiosco(m: MallaTransporte, q: Vector2, radio: float, origen: Vector3) -> void:
	var y := Relieve.altura(q.x, q.y)
	var c := Vector3(q.x - origen.x, y, q.y - origen.z)
	var r := clampf(radio, 3.5, 8.0)
	var cantera := Color(0.80, 0.71, 0.58)
	var forja := Color(0.12, 0.22, 0.16)
	var alto_base := 1.4
	var n := 8
	var anillo: Array[Vector3] = []
	for i in n:
		var a := TAU * (i + 0.5) / n
		anillo.append(Vector3(cos(a), 0, sin(a)))
	for i in n:
		var j := (i + 1) % n
		var a := c + anillo[i] * r
		var b := c + anillo[j] * r
		m.quad(a, b, b + Vector3(0, alto_base, 0), a + Vector3(0, alto_base, 0), cantera)
		m.tri(c + Vector3(0, alto_base, 0), a + Vector3(0, alto_base, 0), b + Vector3(0, alto_base, 0), cantera.lightened(0.1))
		# columna y barandal
		var col := c + anillo[i] * (r - 0.4) + Vector3(0, alto_base, 0)
		m.poste(col, 3.6, 0.18, forja)
		if i != 0:
			var col2 := c + anillo[j] * (r - 0.4) + Vector3(0, alto_base, 0)
			m.viga(col + Vector3(0, 0.95, 0), col2 + Vector3(0, 0.95, 0), 0.06, 0.08, forja)
			m.quad(col + Vector3(0, 0.1, 0), col2 + Vector3(0, 0.1, 0), col2 + Vector3(0, 0.9, 0), col + Vector3(0, 0.9, 0), forja.lightened(0.05))
		# cúpula
		var ta := c + anillo[i] * (r + 0.4) + Vector3(0, alto_base + 3.6, 0)
		var tb := c + anillo[j] * (r + 0.4) + Vector3(0, alto_base + 3.6, 0)
		var ma := c + anillo[i] * (r * 0.55) + Vector3(0, alto_base + 4.9, 0)
		var mb := c + anillo[j] * (r * 0.55) + Vector3(0, alto_base + 4.9, 0)
		m.quad(ta, tb, mb, ma, Color(0.55, 0.62, 0.58))
		m.tri(ma, mb, c + Vector3(0, alto_base + 5.8, 0), Color(0.5, 0.58, 0.54))
		m.quad(ta, tb, tb + Vector3(0, -0.35, 0), ta + Vector3(0, -0.35, 0), cantera.darkened(0.05))
	# escalera de acceso (por el lado 0, donde no hay barandal)
	var d := (anillo[0] + anillo[1]).normalized()
	for k in 5:
		m.caja(c + d * (r + 0.3 + (4 - k) * 0.35) + Vector3(0, (k + 1) * alto_base / 5.0 * 0.5, 0), Basis(Vector3.UP.cross(d).normalized(), Vector3.UP, d),
			Vector3(2.2, (k + 1) * alto_base / 5.0, 0.36), cantera.darkened(0.05))
	m.poste(c + Vector3(0, alto_base + 5.8, 0), 0.9, 0.2, forja)
	m.cajas.append([Transform3D(Basis.IDENTITY, c + Vector3(0, alto_base * 0.5, 0)), Vector3(r * 1.7, alto_base, r * 1.7)])


# ------------------------------------------------------------------ paradas de camión

## Paradas de camión urbano: techito genérico (sin marcas) en la banqueta de la
## calle más cercana, de cara a ella: mampara de vidrio, techo, banca, poste
## con placa azul. Colisión: mampara y postes.
func _armar_paradas(m: MallaTransporte, lista: Array, origen: Vector3, datos: Dictionary) -> void:
	var calles: Array = []
	for c: Dictionary in datos.get("calles", []):
		if str(c.get("t", "")) in ["footway", "path", "pedestrian", "service", "cycleway", "steps"]:
			continue
		# puentes y deprimidos: la parada iría flotando o enterrada; se pega a la calle a nivel
		if PasosDesnivel.es_desnivel(c):
			continue
		calles.append(c)
	for q: Vector2 in lista:
		var mejor := INF
		var pa := Vector2.ZERO
		var dir := Vector2.ZERO
		var ancho := 8.0
		for c: Dictionary in calles:
			var s: Array = c.get("s", [])
			for i in range(0, s.size() - 3, 2):
				var a := Vector2(s[i], s[i + 1])
				var b := Vector2(s[i + 2], s[i + 3])
				var cp := Geometry2D.get_closest_point_to_segment(q, a, b)
				var d := cp.distance_to(q)
				if d < mejor and a.distance_to(b) > 0.5:
					mejor = d
					pa = cp
					dir = (b - a).normalized()
					ancho = float(c.get("w", 8.0))
		if mejor > config.distancia_parada_calle:
			continue
		var r := CurvaTransporte.derecha(dir)
		var lado := 1.0 if (q - pa).dot(r) >= 0.0 else -1.0
		var afuera := r * lado   # de la calle hacia la banqueta
		var p := pa + afuera * (ancho * 0.5 + 1.9)
		if excluido(p):
			continue
		_parada(m, p, dir, afuera, origen)


func _parada(m: MallaTransporte, p: Vector2, dir: Vector2, afuera: Vector2, origen: Vector3) -> void:
	var y := Relieve.altura(p.x, p.y) + 0.15
	var d := Vector3(dir.x, 0, dir.y)
	var f := Vector3(afuera.x, 0, afuera.y)   # hacia atrás (la mampara)
	var base := Basis(f, Vector3.UP, d)
	var c := Vector3(p.x - origen.x, y, p.y - origen.z)
	var L := config.largo_parada
	var F := config.fondo_parada
	var H := config.alto_parada
	var metal := Color(0.62, 0.64, 0.66)
	# losa
	m.caja(c + Vector3(0, -0.05, 0), base, Vector3(F + 0.6, 0.12, L + 0.6), Color(0.62, 0.6, 0.57))
	# postes de atrás y mampara de vidrio con marco
	for z: float in [-L * 0.5 + 0.1, L * 0.5 - 0.1]:
		m.poste(c + f * (F * 0.5 - 0.1) + d * z, H, 0.1, metal, true)
	m.caja(c + f * (F * 0.5 - 0.1) + Vector3(0, 0.25 + (H - 0.6) * 0.5, 0), base, Vector3(0.04, H - 0.6, L - 0.3), config.color_vidrio)
	m.caja(c + f * (F * 0.5 - 0.1) + Vector3(0, 0.22, 0), base, Vector3(0.08, 0.06, L - 0.2), metal)
	m.cajas.append([Transform3D(base, c + f * (F * 0.5 - 0.1) + Vector3(0, H * 0.5, 0)), Vector3(0.15, H, L)])
	# panel lateral con mapa (genérico: azul con un recuadro claro)
	m.caja(c + d * (L * 0.5 - 0.1) + Vector3(0, 1.3, 0), base, Vector3(F - 0.3, 1.8, 0.06), config.color_parada)
	m.caja(c + d * (L * 0.5 - 0.06) + Vector3(0, 1.4, 0), base, Vector3(F - 0.7, 1.2, 0.02), Color(0.9, 0.9, 0.86))
	# techo un poco inclinado hacia atrás
	var t0 := c + f * (F * 0.5 + 0.1) + Vector3(0, H, 0)
	var t1 := c - f * (F * 0.5 + 0.2) + Vector3(0, H + 0.12, 0)
	m.viga(t0, t1, L + 0.3, 0.1, config.color_parada.lightened(0.1))
	m.viga(t1 + Vector3(0, -0.12, 0), t1 + Vector3(0, -0.12, 0) - f * 0.05, L + 0.3, 0.22, config.color_parada)
	# banca
	m.caja(c + f * (F * 0.5 - 0.45) + Vector3(0, 0.45, 0), base, Vector3(0.45, 0.06, L * 0.6), metal.darkened(0.15))
	for z: float in [-L * 0.25, L * 0.25]:
		m.caja(c + f * (F * 0.5 - 0.45) + Vector3(0, 0.22, 0) + d * z, base, Vector3(0.35, 0.44, 0.06), metal.darkened(0.3))
	# poste con placa (ícono genérico de camión: placa azul con franja blanca)
	var pp := c - f * (F * 0.5 + 0.3) - d * (L * 0.5 + 0.6)
	m.poste(pp, 2.7, 0.07, metal, true)
	m.caja(pp + Vector3(0, 2.45, 0), base, Vector3(0.04, 0.5, 0.5), config.color_parada)
	m.caja(pp + Vector3(0, 2.45, 0) + f * 0.03, base, Vector3(0.01, 0.12, 0.36), Color(0.95, 0.95, 0.92))


func _multimesh_arboles(tipo: int, xfs: Array, cols: PackedColorArray) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var foto := tipo == 0
	mm.use_custom_data = foto
	mm.use_colors = not foto
	mm.mesh = _cfg_arboles.get("malla") if foto else VegetacionParque.malla(tipo)
	mm.instance_count = xfs.size()
	var ta: Color = _cfg_arboles.get("tinte_a") if _cfg_arboles else Color.WHITE
	var tb: Color = _cfg_arboles.get("tinte_b") if _cfg_arboles else Color.WHITE
	for i in xfs.size():
		var xf: Transform3D = xfs[i]
		mm.set_instance_transform(i, xf)
		if foto:
			var t := ta.lerp(tb, fposmod(xf.origin.x * 0.37 + xf.origin.z * 0.11, 1.0)) * cols[i]
			mm.set_instance_custom_data(i, Color(t.r * 0.5, t.g * 0.5, t.b * 0.5, 1.0))
		else:
			mm.set_instance_color(i, cols[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "ArbolesParque_%d" % tipo
	mmi.multimesh = mm
	var lejos := float(_cfg_arboles.get("distancia_visible")) if _cfg_arboles else 350.0
	mmi.visibility_range_end = lejos * (0.5 if tipo == VegetacionParque.ARBUSTO else 1.0)
	var sombra: bool = _cfg_arboles.get("con_sombra") if _cfg_arboles else true
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if sombra and tipo != VegetacionParque.ARBUSTO \
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not foto:
		mmi.material_override = MallaTransporte.material()
	return mmi


static var _mat_agua: StandardMaterial3D


static func _material_agua() -> StandardMaterial3D:
	if _mat_agua == null:
		_mat_agua = StandardMaterial3D.new()
		_mat_agua.albedo_color = Color(0.13, 0.27, 0.31)
		_mat_agua.roughness = 0.06
		_mat_agua.metallic = 0.1
		_mat_agua.metallic_specular = 0.8
		_mat_agua.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _mat_agua


## Nombre del parque (o estadio) en la posición REAL (x, z) o "".
func parque_en(real: Vector2) -> String:
	var mejor := ""
	var area_mejor := INF
	for est: Dictionary in estadios:
		if (est["caja"] as Rect2).has_point(real) and Geometry2D.is_point_in_polygon(real, est["poly"]):
			return est["nombre"]
	for par: Dictionary in parques:
		var r: Rect2 = par["caja"]
		if r.has_point(real) and Geometry2D.is_point_in_polygon(real, par["poly"]):
			var a := r.get_area()
			if a < area_mejor:
				area_mejor = a
				mejor = par["nombre"]
	return mejor


func _armar_letrero() -> void:
	var capa := CanvasLayer.new()
	capa.name = "LetreroLugar"
	capa.layer = 5
	add_child(capa)
	_letrero = Label.new()
	_letrero.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_letrero.offset_top = 90
	_letrero.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_letrero.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_letrero.add_theme_font_size_override("font_size", 34)
	_letrero.add_theme_color_override("font_color", Color(0.85, 1.0, 0.8))
	_letrero.add_theme_color_override("font_outline_color", Color(0.05, 0.12, 0.05))
	_letrero.add_theme_constant_override("outline_size", 9)
	_letrero.modulate.a = 0.0
	capa.add_child(_letrero)


func _revisar_parque() -> void:
	if jugador == null or not is_instance_valid(jugador):
		return
	var real := ciudad.a_real(jugador.global_position)
	var nombre := parque_en(Vector2(real.x, real.z))
	if nombre != _parque_actual:
		_parque_actual = nombre
		if not nombre.is_empty():
			_letrero.text = nombre
			_letrero_t = config.letrero_segundos


## Nombre del parque donde está el jugador (para pruebas y otros sistemas).
func parque_actual() -> String:
	return _parque_actual


# ------------------------------------------------------------------ viaducto lejano

## Viaducto simplificado (trabe + columnas cada lejos_paso_columnas) de todos
## los tramos elevados, con la altura del terreno guardada en el JSON (no baja
## relieve). Va un poco "adentro" del de detalle: cuando el cuadro está
## cargado no se ve; de lejos da la silueta.
func _armar_lejos() -> void:
	var piezas := 0
	for lid: String in ejes:
		var c: CurvaTransporte = ejes[lid]
		var m := MallaTransporte.new()
		var marcos := []
		var s := 0.0
		var largo_pieza := 0.0
		var sc := 0.0
		while true:
			var h := c.alto(s)
			var p := c.punto(s)
			if h >= config.alto_min_columnas:
				var d := c.direccion(s)
				var r := CurvaTransporte.derecha(d)
				var y := c.terreno(s) + config.sobre_calle + h - 0.3
				marcos.append([Vector3(p.x, y, p.y), Vector3(r.x, 0, r.y), Vector3.UP])
				if s >= sc:
					var g := c.terreno(s)
					m.caja(Vector3(p.x, (g + y - config.peralte_trabe) * 0.5, p.y), Basis(Vector3(r.x, 0, r.y), Vector3.UP, Vector3(d.x, 0, d.y)),
						Vector3(config.ancho_columna - 0.2, maxf(0.5, y - config.peralte_trabe - g), config.ancho_columna), config.color_concreto_oscuro)
					sc = s + config.lejos_paso_columnas
				largo_pieza += config.lejos_paso
			if (h < config.alto_min_columnas or s >= c.largo or largo_pieza > 1000.0) and marcos.size() >= 2:
				var W := config.ancho_tablero - 0.3
				m.extruir(marcos, PackedVector2Array([Vector2(-W * 0.5, 0), Vector2(W * 0.5, 0), Vector2(config.ancho_fondo_trabe * 0.5 - 0.15, -config.peralte_trabe + 0.2),
					Vector2(-config.ancho_fondo_trabe * 0.5 + 0.15, -config.peralte_trabe + 0.2)]), config.color_concreto, true)
				marcos = [marcos[marcos.size() - 1]] if h >= config.alto_min_columnas else []
			if largo_pieza > 1000.0 or (s >= c.largo):
				if not m.vacia():
					var mi := MeshInstance3D.new()
					mi.mesh = m.a_malla()
					mi.name = "Lejos_%s_%d" % [lid, piezas]
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					mi.visibility_range_begin = config.lejos_desde
					mi.visibility_range_end = config.lejos_hasta
					_lejos.add_child(mi)
					piezas += 1
				m = MallaTransporte.new()
				largo_pieza = 0.0
			if s >= c.largo:
				break
			s = minf(s + config.lejos_paso, c.largo)
