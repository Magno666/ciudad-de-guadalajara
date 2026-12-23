class_name TrenLigero
extends Node3D
## El Tren Ligero de Guadalajara como VIAJE RÁPIDO (docs/tren_ligero.md).
## - Líneas y estaciones reales de OSM (mapa/tren_ligero/tren_ligero.json, RedTren).
## - En el acceso de cada estación cercana: poste con el ícono del tren y el
##   nombre; al acercarte sale «E · Tren Ligero: Estación X» (AvisoAccion).
## - E abre el menú (MenuTienda con el look de la economía): eliges línea y
##   estación; te dice la ruta con transbordos y cobra el pasaje (si el modo
##   trae economía). Si vas en carro, primero te bajas.
## - El viaje (ViajeTren) tapa la pantalla con el tren corriendo mientras la
##   ciudad del destino carga (Ciudad, API pública); apareces en la banqueta
##   junto al acceso de la estación destino, sobre el piso.
## - Con estrellas de búsqueda altas (config.estrellas_bloqueo) no te dejan subir.
## - Estaciones en el minimapa: grupo "lugares_minimapa" → lugares_cerca().
## - Opcional: un tren que pasa por el tramo a nivel de calle más cercano.
## Coordenadas REALES (origen = Catedral); lo del mundo cuelga de un nodo con
## position = -Ciudad.origen (como la economía).
## Solo se prende si el modo trae config.bandera_modo (Modo.tiene).

signal viaje_empezo(desde: String, hacia: String)
signal llego(estacion: String)

const ACCION := "accion_tren"
const DUENO_AVISO := "tren"

@export var config: ConfigTren
@export var ciudad: Ciudad
@export var jugador: Jugador
## Busqueda (opcional): solo se lee `estrellas`.
@export var busqueda: Node

var red := RedTren.new()
var menu: MenuTienda
var viaje: ViajeTren
var cercana: Dictionary = {}          ## estación al alcance (o vacío)
var viajando := false
## Datos del último viaje (para pruebas): {desde, hacia, cobro, segundos, espera_carga, pos_real, piso}
var ultimo_viaje := {}

var _raiz: Node3D
var _letreros := {}                   ## id estación -> Node3D
var _abordar := {}                    ## id estación -> Vector2 real (banqueta junto al acceso)
var _banqueta_dir := Vector3.ZERO     ## dirección de la última banqueta encontrada
var _reloj := 0.0
var _bloqueado := false
var _tex_icono: Texture2D
var _malla_poste: CylinderMesh
var _mat_poste: StandardMaterial3D
var _pasando: Node3D                  ## tren que pasa (opcional)
var _vias: MeshInstance3D
var _tramo := PackedVector2Array()
var _tramo_acum := PackedFloat32Array()
var _tramo_s := 0.0
var _tramo_dir := 1.0
var _reloj_tramo := 0.0
var _fuente_tramo := PackedVector2Array()
var _t_tramo := 0
var _consulta: PhysicsShapeQueryParameters3D


func _ready() -> void:
	var modo := get_node_or_null("/root/Modo")
	if config == null or (modo and not modo.tiene(config.bandera_modo)):
		set_process(false)
		set_process_unhandled_input(false)
		return
	if ciudad == null or jugador == null:
		push_error("TrenLigero: falta ciudad o jugador")
		set_process(false)
		return
	if not red.cargar(config.datos):
		set_process(false)
		return
	add_to_group("lugares_minimapa")
	_registrar_accion()
	_raiz = Node3D.new()
	_raiz.name = "EnCoordenadasReales"
	add_child(_raiz)
	_raiz.position = -ciudad.origen
	ciudad.origen_movido.connect(func(_d: Vector3) -> void: _raiz.position = -ciudad.origen)
	_tex_icono = AvisoAccion.icono(config.icono)
	_malla_poste = CylinderMesh.new()
	_malla_poste.top_radius = 0.07
	_malla_poste.bottom_radius = 0.09
	_malla_poste.height = config.alto_poste
	_malla_poste.radial_segments = 8
	_malla_poste.rings = 1
	_mat_poste = StandardMaterial3D.new()
	_mat_poste.albedo_color = config.color_poste
	menu = MenuTienda.new()
	menu.name = "MenuTren"
	menu.config = config.config_menu if config.config_menu else ConfigEconomia.new()
	add_child(menu)
	viaje = ViajeTren.new()
	viaje.name = "ViajeTren"
	viaje.config = config
	add_child(viaje)
	var args := OS.get_cmdline_user_args()
	if Array(args).any(func(a: String) -> bool: return a.begins_with("--tren-prueba=")):
		var prueba := Node.new()
		prueba.name = "PruebaTren"
		prueba.set_script(load("res://scripts/tren/prueba_tren.gd"))
		add_child(prueba)


func _registrar_accion() -> void:
	if InputMap.has_action(ACCION):
		return
	InputMap.add_action(ACCION)
	var tecla := InputEventKey.new()
	tecla.physical_keycode = config.tecla
	InputMap.action_add_event(ACCION, tecla)
	var boton := InputEventJoypadButton.new()
	boton.button_index = config.boton_control
	InputMap.action_add_event(ACCION, boton)


# ---------------------------------------------------------------- consulta

## Lugares para el minimapa (grupo "lugares_minimapa"): estaciones a menos de
## `radio` m de un punto real (x, z) → [{tipo: "tren", nombre, pos: Vector2}].
func lugares_cerca(real: Vector2, radio: float) -> Array[Dictionary]:
	var lista: Array[Dictionary] = []
	for e: Dictionary in red.estaciones.values():
		if (e["acceso"] as Vector2).distance_to(real) < radio:
			lista.append({"tipo": config.icono, "nombre": "Estación " + str(e["nombre"]), "pos": punto_abordar(e)})
	return lista


## Dónde se aborda: la banqueta más cercana al acceso de OSM (que a veces cae
## dentro de una plaza o un edificio), en cuanto su cuadro está cargado.
func punto_abordar(e: Dictionary) -> Vector2:
	var id: String = e["id"]
	if _abordar.has(id):
		return _abordar[id]
	var acceso: Vector2 = e["acceso"]
	var tam := ciudad.tamano_cuadro()
	if not ciudad.cuadros_actuales().has(Vector2i(floori(acceso.x / tam), floori(acceso.y / tam))):
		return acceso
	var b := _banqueta_cercana(ciudad.a_escena(Vector3(acceso.x, 0.0, acceso.y)))
	var punto := acceso
	if not is_nan(b.x):
		var r := ciudad.a_real(b)
		punto = Vector2(r.x, r.z)
	_abordar[id] = punto
	return punto


func _estacion_al_alcance(real: Vector2) -> Dictionary:
	var mejor := {}
	var mejor_d := config.radio_abordar
	for e: Dictionary in red.estaciones.values():
		if (e["acceso"] as Vector2).distance_to(real) > config.radio_abordar + config.radio_banqueta:
			continue
		var d := minf(real.distance_to(e["acceso"]), real.distance_to(punto_abordar(e)))
		if d < mejor_d:
			mejor_d = d
			mejor = e
	return mejor


func _foco() -> Node3D:
	return jugador.carro if jugador.carro != null else jugador


func _real(n: Node3D) -> Vector2:
	var p := ciudad.a_real(n.global_position)
	return Vector2(p.x, p.z)


func _estrellas() -> int:
	if busqueda and busqueda.get("estrellas") != null:
		return int(busqueda.get("estrellas"))
	return 0


## ¿Te dejan abordar ahorita? (estrellas)
func bloqueado() -> bool:
	return config.estrellas_bloqueo > 0 and _estrellas() >= config.estrellas_bloqueo


func cobra_pasaje() -> bool:
	return Modo.tiene(config.bandera_economia) and config.pasaje > 0


# ---------------------------------------------------------------- cada cuadro

func _process(delta: float) -> void:
	if viajando:
		return
	_reloj -= delta
	if _reloj <= 0.0:
		_reloj = 0.2
		_revisar_cercana()
		_actualizar_letreros()
	if config.tren_pasando:
		_mover_tren_pasando(delta)


func _revisar_cercana() -> void:
	if menu.esta_abierta() or not jugador.controles_activos:
		AvisoAccion.ocultar(DUENO_AVISO)
		cercana = {}
		return
	cercana = _estacion_al_alcance(_real(_foco()))
	if cercana.is_empty():
		AvisoAccion.ocultar(DUENO_AVISO)
		return
	_bloqueado = bloqueado()
	var nombre := "Estación %s" % cercana["nombre"]
	if _bloqueado:
		AvisoAccion.mostrar(DUENO_AVISO, "", "%s · %s" % [nombre, config.texto_bloqueo], config.prioridad_aviso, config.icono)
	elif jugador.carro != null:
		AvisoAccion.mostrar(DUENO_AVISO, AvisoAccion.tecla_de(ACCION), "Bajarte y tomar el Tren Ligero · %s" % nombre, config.prioridad_aviso, config.icono)
	else:
		AvisoAccion.mostrar(DUENO_AVISO, AvisoAccion.tecla_de(ACCION), "Tren Ligero: %s" % nombre, config.prioridad_aviso, config.icono)


func _unhandled_input(evento: InputEvent) -> void:
	if viajando or menu.esta_abierta():
		return
	if evento.is_action_pressed(ACCION) and not cercana.is_empty() and not _bloqueado:
		get_viewport().set_input_as_handled()
		abordar(cercana)


# ---------------------------------------------------------------- menú

## Abre el menú de la estación `e` (si vas en carro, primero te bajas).
func abordar(e: Dictionary) -> void:
	if bloqueado():
		return
	if jugador.carro != null:
		jugador.carro.bajar()
	AvisoAccion.ocultar(DUENO_AVISO)
	_menu_lineas(e)


func _menu_lineas(e: Dictionary) -> void:
	var ops: Array[Dictionary] = []
	for l in red.lineas:
		var lid: String = l["id"]
		ops.append({"texto": "%s  (%s – %s)" % [l["nombre"], _nombre(l["estaciones"][0]), _nombre(l["estaciones"][-1])],
			"color": l["color"], "precio": -1,
			"detalle": "%d estaciones · %.1f km%s" % [l["estaciones"].size(), l["largo_m"] / 1000.0,
				"  · pasas aquí" if (e["lineas"] as Array).has(lid) else ""],
			"accion": func() -> void: _menu_estaciones(e, lid)})
	ops.append({"texto": "Salir", "accion": menu.cerrar})
	var lineas_aqui := ", ".join(PackedStringArray(e["lineas"]))
	menu.abrir("Estación %s" % e["nombre"], ops, Callable(),
		"Tren Ligero (%s). ¿A qué línea? Pasaje: %s" % [lineas_aqui, ("$%d" % config.pasaje) if cobra_pasaje() else "gratis"])


func _menu_estaciones(e: Dictionary, lid: String) -> void:
	var l := red.linea(lid)
	var ops: Array[Dictionary] = []
	var precio := config.pasaje if cobra_pasaje() else -1
	for eid: String in l["estaciones"]:
		var aqui: bool = eid == e["id"]
		var r := red.ruta(e["id"], eid)
		var fuera := not estacion_permitida(eid)
		ops.append({"texto": _nombre(eid) + ("  (aquí estás)" if aqui else ""), "precio": precio,
			"habilitado": not aqui and not fuera,
			"detalle": _limite().config.detalle_tren if fuera else ("" if aqui else describir_ruta(r)),
			"accion": func() -> void: _elegir_destino(e, eid)})
	ops.append({"texto": "Volver", "accion": func() -> void: _menu_lineas(e)})
	menu.abrir("%s · desde %s" % [l["nombre"], e["nombre"]], ops, func() -> void: _menu_lineas(e),
		"Elige a dónde vas.")


func _nombre(eid: String) -> String:
	return str(red.estaciones[eid]["nombre"]) if red.estaciones.has(eid) else eid


## "Línea 1 hasta Juárez (5 paradas) → transbordo a Línea 2 … · ~22 min"
func describir_ruta(r: Array[Dictionary]) -> String:
	if r.is_empty():
		return ""
	var partes: PackedStringArray = []
	for i in r.size():
		var t := r[i]
		if t["linea"] == "":
			partes.append("Sin vía directa: conexión en camión a %s" % _nombre(t["hasta"]))
			continue
		var l := red.linea(t["linea"])
		var txt := "%s hasta %s (%d parada%s)" % [l["nombre"], _nombre(t["hasta"]), t["paradas"], "" if t["paradas"] == 1 else "s"]
		if i > 0:
			txt = "transbordo a " + txt
		partes.append(txt)
	var minutos := RedTren.metros(r) / 1000.0 / maxf(config.km_h_real, 1.0) * 60.0 + config.minutos_transbordo * maxi(0, r.size() - 1)
	return "%s · ~%d min de viaje real" % [" → ".join(partes), roundi(minutos)]


## Versión pública: el límite del mapa (grupo "limite_mapa") o null.
func _limite() -> Node:
	return get_tree().get_first_node_in_group("limite_mapa")


## ¿Se puede ir a esa estación? (en la pública, solo las de dentro del límite).
func estacion_permitida(eid: String) -> bool:
	var lim := _limite()
	if lim == null or not red.estaciones.has(eid):
		return true
	return lim.dentro(red.estaciones[eid]["pos"])


func _elegir_destino(e: Dictionary, destino: String) -> void:
	if cobra_pasaje():
		var falta := config.pasaje - Progreso.valor("dinero")
		if falta > 0:
			menu.mensaje("No te alcanza para el pasaje: te faltan $%d." % falta, false)
			return
	menu.cerrar()
	viajar(e["id"], destino)


# ---------------------------------------------------------------- viaje

## Viaja de una estación a otra (ids de RedTren). También lo usan las pruebas.
func viajar(desde: String, hacia: String) -> void:
	if viajando or not red.estaciones.has(desde) or not red.estaciones.has(hacia) or desde == hacia \
			or not estacion_permitida(hacia):
		return
	if bloqueado():
		return
	if jugador.carro != null:
		jugador.carro.bajar()
	var cobro := 0
	if cobra_pasaje():
		if Progreso.valor("dinero") < config.pasaje:
			return
		cobro = config.pasaje
		Progreso.sumar("dinero", -cobro, "Pasaje del Tren Ligero")
	viajando = true
	AvisoAccion.ocultar(DUENO_AVISO)
	_borrar_letreros()
	var e_desde: Dictionary = red.estaciones[desde]
	var e_hacia: Dictionary = red.estaciones[hacia]
	var r := red.ruta(desde, hacia)
	var t0 := Time.get_ticks_msec()
	viaje_empezo.emit(desde, hacia)
	jugador.controles_activos = false
	jugador.velocity = Vector3.ZERO
	await viaje.fundir(1.0, config.fundido)
	# la película: la línea del primer tramo, sus paradas hasta el destino
	var paradas := PackedStringArray()
	paradas.append(e_desde["nombre"])
	for t in r:
		if t["linea"] == "":
			continue
		var lst: PackedStringArray = red.linea(t["linea"])["estaciones"]
		var i0 := lst.find(t["desde"])
		var i1 := lst.find(t["hasta"])
		var paso := 1 if i1 >= i0 else -1
		for i in range(i0 + paso, i1 + paso, paso):
			paradas.append(_nombre(lst[i]))
	if paradas.size() < 2:
		paradas.append(e_hacia["nombre"])
	var lid: String = r[0]["linea"] if not r.is_empty() and r[0]["linea"] != "" else (e_desde["lineas"][0] as String)
	var l := red.linea(lid)
	var tipo := "tunel"
	match str(e_desde["nivel"]):
		"elevada":
			tipo = "viaducto"
		"superficie":
			tipo = "calle"
	viaje.empezar({"linea": l["nombre"], "color": l["color"], "direccion": terminal_hacia(r, lid, desde),
		"paradas": paradas, "tipo": tipo})
	# el jugador "va en el tren": se esconde, se congela y se manda al destino
	# para que la ciudad cargue alrededor de él.
	jugador.visible = false
	jugador.process_mode = Node.PROCESS_MODE_DISABLED
	var acceso: Vector2 = e_hacia["acceso"]
	var real := Vector3(acceso.x, ciudad.altura_en(Vector3(acceso.x, 0, acceso.y)) + 1.0, acceso.y)
	jugador.global_position = ciudad.a_escena(real)
	await viaje.fundir(0.0, config.fundido)
	var km := RedTren.metros(r) / 1000.0
	var dur := minf(config.segundos_base + config.segundos_por_km * km, config.segundos_max)
	var t := 0.0
	var espera := 0.0
	var tam := ciudad.tamano_cuadro()
	var k_dest := Vector2i(floori(acceso.x / tam), floori(acceso.y / tam))
	while true:
		await get_tree().process_frame
		var dt := get_process_delta_time()
		t += dt
		var listo := ciudad.cuadros_actuales().has(k_dest) and ciudad.cuadros_pendientes() == 0 and Relieve.lista(acceso.x, acceso.y, 0.1)
		if t >= dur and not listo:
			espera += dt
		viaje.avance(minf(t / dur, 1.0) * (1.0 if listo else 0.97))
		viaje.estado_carga("Cargando la ciudad… %d cuadros" % ciudad.cuadros_pendientes() if not listo else "Ciudad lista")
		if t >= dur and (listo or espera >= (config.espera_carga_max_web if OS.has_feature("web") else config.espera_carga_max)):
			break
	await viaje.fundir(1.0, config.fundido)
	viaje.terminar()
	var piso := _poner_en_estacion(e_hacia)
	jugador.process_mode = Node.PROCESS_MODE_INHERIT
	jugador.visible = true
	jugador.controles_activos = true
	ultimo_viaje = {"desde": desde, "hacia": hacia, "cobro": cobro, "segundos": (Time.get_ticks_msec() - t0) / 1000.0,
		"espera_carga": espera, "pos_real": ciudad.a_real(jugador.global_position), "piso": piso, "ruta": r}
	viaje.letrero_llegada("Estación %s" % e_hacia["nombre"])
	await viaje.fundir(0.0, config.fundido)
	viajando = false
	_reloj = 0.0
	llego.emit(hacia)


## Pone al jugador en la banqueta más cercana al acceso de la estación, sobre
## el piso (rayo hacia abajo contra la colisión de la ciudad; si no pega, el
## relieve). Devuelve la Y (escena) del piso encontrado.
func _poner_en_estacion(e: Dictionary) -> float:
	_abordar.erase(e["id"])
	var acceso := punto_abordar(e)
	var p := ciudad.a_escena(Vector3(acceso.x, 0.0, acceso.y))
	_banqueta_dir = Vector3.ZERO
	var b := _banqueta_cercana(p)
	if not is_nan(b.x):
		p = b
		# a un lado del poste del letrero, sobre la misma banqueta
		var b2 := _banqueta_cercana(p + _banqueta_dir * config.separacion_letrero)
		if not is_nan(b2.x):
			p = b2
	var suelo := ciudad.altura_escena(p)
	var piso := suelo + 0.26
	var espacio := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, suelo + 4.0, p.z), Vector3(p.x, suelo - 6.0, p.z))
	q.exclude = [jugador.get_rid()]
	var golpe := espacio.intersect_ray(q)
	if not golpe.is_empty():
		piso = (golpe["position"] as Vector3).y
	jugador.global_position = Vector3(p.x, piso + config.alto_aparicion, p.z)
	jugador.velocity = Vector3.ZERO
	# de espaldas a la vía: viendo hacia afuera de la estación
	var via := ciudad.a_escena(Vector3(e["pos"].x, 0.0, e["pos"].y))
	var hacia := Vector2(p.x - via.x, p.z - via.z)
	if hacia.length() > 1.0:
		var piv := jugador.get_node_or_null("PivoteCamara") as Node3D
		if piv:
			piv.rotation.y = atan2(-hacia.x, -hacia.y)
	return piso


func _banqueta_cercana(p: Vector3) -> Vector3:
	var mejor := Vector3(NAN, NAN, NAN)
	var mejor_d := config.radio_banqueta * config.radio_banqueta
	var cuadros := ciudad.cuadros_actuales()
	for k in cuadros:
		var nodo: Node3D = cuadros[k]
		var pts: PackedVector3Array = nodo.get_meta("banquetas", PackedVector3Array())
		var local := nodo.to_local(p)
		for i in range(0, pts.size() - 1, 2):
			var q := Geometry3D.get_closest_point_to_segment(local, pts[i], pts[i + 1])
			var dd := Vector2(q.x - local.x, q.z - local.z).length_squared()
			if dd < mejor_d:
				mejor_d = dd
				mejor = nodo.to_global(q)
				_banqueta_dir = (nodo.global_basis * (pts[i + 1] - pts[i])).slide(Vector3.UP).normalized()
	return mejor


# ---------------------------------------------------------------- letreros

func _actualizar_letreros() -> void:
	var yo := _real(_foco())
	var cerca: Array = []
	for e: Dictionary in red.estaciones.values():
		var d := (e["acceso"] as Vector2).distance_to(yo)
		if d < config.radio_letreros:
			cerca.append([d, e])
	cerca.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var quedan := {}
	for par in cerca.slice(0, config.max_letreros):
		var e: Dictionary = par[1]
		quedan[e["id"]] = true
		if not _letreros.has(e["id"]):
			_letreros[e["id"]] = _letrero(e)
	for id in _letreros.keys():
		if not quedan.has(id):
			_letreros[id].queue_free()
			_letreros.erase(id)


func _borrar_letreros() -> void:
	for id in _letreros:
		_letreros[id].queue_free()
	_letreros.clear()


func _letrero(e: Dictionary) -> Node3D:
	var acceso := punto_abordar(e)
	var n := Node3D.new()
	n.name = "Estacion_" + str(e["id"])
	n.position = Vector3(acceso.x, ciudad.altura_en(Vector3(acceso.x, 0, acceso.y)) + 0.26, acceso.y)
	var poste := MeshInstance3D.new()
	poste.mesh = _malla_poste
	poste.material_override = _mat_poste
	poste.position.y = config.alto_poste * 0.5
	poste.visibility_range_end = config.distancia_vista_letrero
	n.add_child(poste)
	if _tex_icono:
		var ic := Sprite3D.new()
		ic.texture = _tex_icono
		ic.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		ic.pixel_size = config.tamano_icono_letrero / maxf(1.0, float(_tex_icono.get_width()))
		ic.position.y = config.alto_poste + config.tamano_icono_letrero * 0.5
		ic.shaded = false
		ic.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		ic.visibility_range_end = config.distancia_vista_letrero
		n.add_child(ic)
	var nombre := Label3D.new()
	var lineas: PackedStringArray = []
	for lid: String in e["lineas"]:
		lineas.append(red.linea(lid)["nombre"])
	nombre.text = "Estación %s\nTren Ligero · %s" % [e["nombre"], " · ".join(lineas)]
	nombre.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	nombre.pixel_size = config.pixel_letrero
	nombre.font_size = 36
	nombre.outline_size = 10
	nombre.modulate = config.color_letrero
	nombre.position.y = config.alto_poste - 0.6
	nombre.no_depth_test = false
	nombre.visibility_range_end = config.distancia_vista_letrero
	n.add_child(nombre)
	_raiz.add_child(n)
	return n


## Para pruebas / telemetría: cuántos letreros hay armados.
func letreros_armados() -> int:
	return _letreros.size()


# ---------------------------------------------------------------- tren pasando

## Busca (cada 2 s) el tramo de vía a nivel de calle más cercano; si hay uno a
## menos de radio_tren_pasando, un tren va y viene por él. Sin física: es de vista.
func _mover_tren_pasando(delta: float) -> void:
	_reloj_tramo -= delta
	if _reloj_tramo <= 0.0:
		_reloj_tramo = 2.0
		_elegir_tramo()
	if _pasando == null or _tramo.size() < 2:
		return
	var largo := _tramo_acum[_tramo_acum.size() - 1]
	_tramo_s += _tramo_dir * config.velocidad_tren_pasando * delta
	if _tramo_s > largo - 10.0 or _tramo_s < 10.0:
		_tramo_dir = -_tramo_dir
		_tramo_s = clampf(_tramo_s, 10.0, largo - 10.0)
	var i := 1
	while i < _tramo.size() - 1 and _tramo_acum[i] < _tramo_s:
		i += 1
	var a := _tramo[i - 1]
	var b := _tramo[i]
	var k := clampf((_tramo_s - _tramo_acum[i - 1]) / maxf(_tramo_acum[i] - _tramo_acum[i - 1], 0.01), 0.0, 1.0)
	var p := a.lerp(b, k)
	var dir := (b - a).normalized() * _tramo_dir
	var real := Vector3(p.x, ciudad.altura_en(Vector3(p.x, 0, p.y)) + config.alto_vias + 0.08, p.y)
	_pasando.position = real
	if dir.length_squared() > 0.0:
		_pasando.basis = Basis.looking_at(Vector3(dir.x, 0, dir.y), Vector3.UP)


func _elegir_tramo() -> void:
	var yo := _real(_foco())
	var mejor := PackedVector2Array()
	var mejor_d := config.radio_tren_pasando
	for l in red.lineas:
		if not config.lineas_tren_pasando.has(l["id"]):
			continue
		for tr in red.tramos_superficie(l):
			var largo := 0.0
			for i in range(1, tr.size()):
				largo += tr[i - 1].distance_to(tr[i])
			if largo < config.largo_min_tramo:
				continue
			for i in range(1, tr.size()):
				var q := Geometry2D.get_closest_point_to_segment(yo, tr[i - 1], tr[i])
				var d := q.distance_to(yo)
				if d < mejor_d:
					mejor_d = d
					mejor = tr
	# solo la parte libre: donde el trazo de OSM y el mapa generado no cuadran
	# (un edificio encima de la vía), el tren no pasa
	if not mejor.is_empty():
		if mejor == _fuente_tramo and Time.get_ticks_msec() - _t_tramo < 10000:
			return
		_fuente_tramo = mejor
		_t_tramo = Time.get_ticks_msec()
		mejor = _parte_libre(mejor, yo)
	else:
		_fuente_tramo = mejor
	if mejor == _tramo:
		return
	_tramo = mejor
	if _tramo.size() < 2:
		_tramo = PackedVector2Array()
		if _pasando:
			_pasando.queue_free()
			_pasando = null
		if _vias:
			_vias.queue_free()
			_vias = null
		return
	_tramo_acum = PackedFloat32Array([0.0])
	for i in range(1, _tramo.size()):
		_tramo_acum.append(_tramo_acum[i - 1] + _tramo[i - 1].distance_to(_tramo[i]))
	# empieza en el punto del tramo más cercano al jugador
	var mejor_s := 0.0
	var dmin := INF
	for i in range(1, _tramo.size()):
		var q := Geometry2D.get_closest_point_to_segment(yo, _tramo[i - 1], _tramo[i])
		if q.distance_to(yo) < dmin:
			dmin = q.distance_to(yo)
			mejor_s = _tramo_acum[i - 1] + _tramo[i - 1].distance_to(q)
	_tramo_s = clampf(mejor_s - 150.0, 10.0, maxf(_tramo_acum[_tramo_acum.size() - 1] - 10.0, 10.0))
	_tramo_dir = 1.0
	if _pasando == null and config.escena_tren:
		_pasando = config.escena_tren.instantiate()
		_pasando.name = "TrenPasando"
		_raiz.add_child(_pasando)
	if _vias:
		_vias.queue_free()
	_vias = _malla_vias(_tramo)
	_raiz.add_child(_vias)


## De un tramo de superficie, la parte continua alrededor del jugador (a menos
## de radio_tren_pasando) sin edificios encima: cada 8 m una caja del tamaño
## del tren contra la colisión de la ciudad (solo en cuadros cargados).
func _parte_libre(tr: PackedVector2Array, yo: Vector2) -> PackedVector2Array:
	var puntos := PackedVector2Array()
	for i in range(1, tr.size()):
		var n := maxi(1, ceili(tr[i - 1].distance_to(tr[i]) / 8.0))
		for j in n:
			puntos.append(tr[i - 1].lerp(tr[i], float(j) / n))
	puntos.append(tr[tr.size() - 1])
	var espacio := get_world_3d().direct_space_state
	var tam := ciudad.tamano_cuadro()
	var cuadros := ciudad.cuadros_actuales()
	if _consulta == null:
		var caja := BoxShape3D.new()
		caja.size = Vector3(config.holgura_tren_pasando * 2.0, 3.0, 8.0)
		_consulta = PhysicsShapeQueryParameters3D.new()
		_consulta.shape = caja
		_consulta.collide_with_areas = false
	var corridas: Array[PackedVector2Array] = []
	var actual := PackedVector2Array()
	for p in puntos:
		var libre := p.distance_to(yo) < config.radio_tren_pasando \
			and cuadros.has(Vector2i(floori(p.x / tam), floori(p.y / tam)))
		if libre:
			# ¿cabe el tren? una caja de su tamaño (sin tocar el piso) contra las
			# paredes de la ciudad: la colisión de los edificios son sus muros,
			# un rayo vertical al centro de una casa no pega en nada.
			var i_p := puntos.find(p)
			var d := puntos[mini(i_p + 1, puntos.size() - 1)] - puntos[maxi(i_p - 1, 0)]
			var suelo := ciudad.altura_en(Vector3(p.x, 0, p.y))
			var centro := ciudad.a_escena(Vector3(p.x, suelo + 2.2, p.y))
			_consulta.transform = Transform3D(Basis.looking_at(Vector3(d.x, 0, d.y).normalized() if d.length() > 0.01 else Vector3.FORWARD, Vector3.UP), centro)
			libre = espacio.intersect_shape(_consulta, 1).is_empty()
		if libre:
			actual.append(p)
		elif actual.size() > 0:
			corridas.append(actual)
			actual = PackedVector2Array()
	if actual.size() > 0:
		corridas.append(actual)
	var mejor := PackedVector2Array()
	for c in corridas:
		if c.size() * 8.0 >= config.largo_min_tramo and c.size() > mejor.size():
			mejor = c
	return mejor


## Dos rieles y la losa siguiendo el tramo y el relieve (una malla, 1 draw call).
func _malla_vias(tr: PackedVector2Array) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var puntos: Array[Vector2] = []
	for i in range(1, tr.size()):
		var n := maxi(1, ceili(tr[i - 1].distance_to(tr[i]) / 8.0))
		for j in n:
			puntos.append(tr[i - 1].lerp(tr[i], float(j) / n))
	puntos.append(tr[tr.size() - 1])
	for franja: Array in [[-1.5, 1.5, config.alto_vias, Color(0.32, 0.3, 0.28)], [-0.76, -0.68, config.alto_vias + 0.08, Color(0.66, 0.66, 0.68)], [0.68, 0.76, config.alto_vias + 0.08, Color(0.66, 0.66, 0.68)]]:
		st.set_color(franja[3])
		for i in range(1, puntos.size()):
			var a := puntos[i - 1]
			var b := puntos[i]
			var d := (b - a).normalized()
			var nrm := Vector2(-d.y, d.x)
			var ya := ciudad.altura_en(Vector3(a.x, 0, a.y)) + float(franja[2])
			var yb := ciudad.altura_en(Vector3(b.x, 0, b.y)) + float(franja[2])
			var a0 := Vector3(a.x + nrm.x * franja[0], ya, a.y + nrm.y * franja[0])
			var a1 := Vector3(a.x + nrm.x * franja[1], ya, a.y + nrm.y * franja[1])
			var b0 := Vector3(b.x + nrm.x * franja[0], yb, b.y + nrm.y * franja[0])
			var b1 := Vector3(b.x + nrm.x * franja[1], yb, b.y + nrm.y * franja[1])
			st.set_normal(Vector3.UP)
			for v in [a0, b0, b1, a0, b1, a1]:
				st.add_vertex(v)
	var mi := MeshInstance3D.new()
	mi.name = "Vias"
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Terminal de la línea `lid` en el sentido del primer tramo de la ruta `r`
## (el rótulo «Línea X · dirección Y» va con la terminal real de ESA línea,
## no con el destino del viaje: la L1 nunca dice «dirección Periférico Belenes»).
func terminal_hacia(r: Array, lid: String, desde: String) -> String:
	var lst: PackedStringArray = red.linea(lid)["estaciones"]
	if lst.is_empty():
		return ""
	var i0 := lst.find(desde)
	var i1 := -1
	if not r.is_empty() and r[0]["linea"] == lid:
		i0 = lst.find(r[0]["desde"])
		i1 = lst.find(r[0]["hasta"])
	if i0 < 0:
		i0 = 0
	if i1 < 0:
		i1 = lst.size() - 1 if i0 == 0 else 0
	return _nombre(lst[lst.size() - 1] if i1 >= i0 else lst[0])
