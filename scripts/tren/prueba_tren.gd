extends Node
## Prueba del Tren Ligero con el juego corriendo (la crea scripts/tren/tren_ligero.gd):
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##     --resolution 1280x720 res://escenas/Mundo.tscn -- --tren-prueba=/carpeta
## 1. Camina los últimos metros hasta el acceso de Plaza Universidad (L2/L3),
##    foto del letrero y del aviso E, abre el menú, elige Línea 1 → Periférico Sur
##    (transbordo en Juárez), fotos del viaje, revisa llegada: posición, sobre
##    el piso (no se cae), cobro de $pasaje y draw calls.
## 2. Ahí se sube a un carro, aborda (se baja solo) y viaja a Periférico Belenes
##    (L1 → transbordo en Ávila Camacho → L3).
## 3. Con estrellas altas no lo dejan abordar.
## No deja rastro: regresa user://progreso.cfg como estaba.
## Fotos: /carpeta/tren_<nombre>.png · Sale con código 1 si algo falla.

const ARCHIVOS := ["user://progreso.cfg"]
const CARRO := preload("res://escenas/vehiculos/Carro.tscn")

var t: TrenLigero
var _dir := "/tmp/tren"
var _respaldo := {}
var _fallas: Array[String] = []
var _bien: Array[String] = []
var _dc_viaje := 0
var _dc_calle := 0
var _motivos := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	t = get_parent()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tren-prueba="):
			_dir = a.trim_prefix("--tren-prueba=")
	DirAccess.make_dir_recursive_absolute(_dir)
	for r in ARCHIVOS:
		_respaldo[r] = FileAccess.get_file_as_bytes(r) if FileAccess.file_exists(r) else null
	_correr.call_deferred()


func _esperar(s: float) -> void:
	await get_tree().create_timer(s, true, false, true).timeout


func _foto(nombre: String) -> void:
	await RenderingServer.frame_post_draw
	var ruta := "%s/tren_%s.png" % [_dir, nombre]
	get_viewport().get_texture().get_image().save_png(ruta)
	print("PRUEBA foto ", ruta, "  draw_calls=", _dc())


func _dc() -> int:
	return int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))


## Draw calls del último cuadro de cada viewport (raíz y SubViewports).
func _dc_por_viewport() -> Dictionary:
	var res := {"raiz": RenderingServer.viewport_get_render_info(get_viewport().get_viewport_rid(),
		RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)}
	for vp in get_tree().root.find_children("*", "SubViewport", true, false):
		res[str(vp.get_path()).replace("/root/Mundo/", "")] = RenderingServer.viewport_get_render_info((vp as SubViewport).get_viewport_rid(),
			RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	return res


func _revisar(ok: bool, que: String) -> void:
	if ok:
		_bien.append(que)
		print("PRUEBA ok: ", que)
	else:
		_fallas.append(que)
		print("PRUEBA FALLA: ", que)


func _id(nombre: String) -> String:
	for e: Dictionary in t.red.estaciones.values():
		if e["nombre"] == nombre or (e["nombre"] as String).begins_with(nombre + " /"):
			return e["id"]
	return ""


func _real2(n: Node3D) -> Vector2:
	var p := t.ciudad.a_real(n.global_position)
	return Vector2(p.x, p.z)


func _apretar_e() -> void:
	var ev := InputEventAction.new()
	ev.action = TrenLigero.ACCION
	ev.pressed = true
	Input.parse_input_event(ev)
	await _esperar(0.1)
	var suelta := InputEventAction.new()
	suelta.action = TrenLigero.ACCION
	suelta.pressed = false
	Input.parse_input_event(suelta)
	await _esperar(0.4)


## Pone al jugador en la banqueta a unos `metros` del punto de abordar, con el
## camino libre (rayo sin choques), y lo hace caminar hasta que salga el aviso.
func _caminar_a(e: Dictionary, metros: float) -> bool:
	var j := t.jugador
	var acceso: Vector2 = e["acceso"]
	j.global_position = t.ciudad.a_escena(Vector3(acceso.x, t.ciudad.altura_en(Vector3(acceso.x, 0, acceso.y)) + 30.0, acceso.y))
	t.ciudad.cargar_ya(j.global_position)
	await _esperar(0.5)
	var meta := t.punto_abordar(e)
	var y_meta := t.ciudad.altura_en(Vector3(meta.x, 0, meta.y)) + 1.2
	var espacio := t.get_world_3d().direct_space_state
	var salida := Vector3(NAN, NAN, NAN)
	for dist in [metros, metros * 0.7, metros * 0.45]:
		for i in 16:
			var ang := TAU * i / 16.0
			var p: Vector2 = meta + Vector2(cos(ang), sin(ang)) * float(dist)
			# en el piso (no en una azotea): el rayo de arriba pega a la altura del relieve
			var b := t.ciudad.a_escena(Vector3(p.x, 0, p.y))
			var suelo := t.ciudad.altura_escena(b)
			var abajo := PhysicsRayQueryParameters3D.create(Vector3(b.x, suelo + 40.0, b.z), Vector3(b.x, suelo - 2.0, b.z))
			var pega := espacio.intersect_ray(abajo)
			if pega.is_empty() or (pega["position"] as Vector3).y > suelo + 0.6:
				_motivos["techo"] = int(_motivos.get("techo", 0)) + 1
				continue
			b.y = (pega["position"] as Vector3).y
			var desde := b + Vector3.UP * 1.2
			var hasta := t.ciudad.a_escena(Vector3(meta.x, y_meta, meta.y))
			var q := PhysicsRayQueryParameters3D.create(desde, hasta)
			q.exclude = [j.get_rid()]
			var golpe := espacio.intersect_ray(q)
			if golpe.is_empty():
				salida = b
				break
			_motivos["choca:" + str(golpe["collider"].name)] = int(_motivos.get("choca:" + str(golpe["collider"].name), 0)) + 1
		if not is_nan(salida.x):
			break
	if is_nan(salida.x):
		print("PRUEBA no hubo camino libre; arranca junto al punto ", _motivos)
		salida = t.ciudad.a_escena(Vector3(meta.x + metros * 0.3, 0, meta.y))
	salida.y = t.ciudad.altura_escena(salida) + 1.0
	j.global_position = salida
	j.velocity = Vector3.ZERO
	await _esperar(1.5)
	var inicio := _real2(j)
	var piv := j.get_node("PivoteCamara") as Node3D
	Input.action_press("mover_adelante")
	var tiempo := 0.0
	while tiempo < 25.0 and t.cercana.is_empty():
		var hacia := meta - _real2(j)
		piv.rotation.y = atan2(-hacia.x, -hacia.y)
		await _esperar(0.2)
		tiempo += 0.2
	Input.action_release("mover_adelante")
	await _esperar(0.6)
	print("PRUEBA caminó %.1f m en %.1f s hasta %s (punto de abordar a %.1f m del acceso OSM)" % [
		inicio.distance_to(_real2(j)), tiempo, e["nombre"], meta.distance_to(acceso)])
	return not t.cercana.is_empty()


## Cámara mirando el letrero desde atrás del jugador.
func _mirar(e: Dictionary) -> void:
	var piv := t.jugador.get_node("PivoteCamara") as Node3D
	var hacia: Vector2 = t.punto_abordar(e) - _real2(t.jugador)
	if hacia.length() < 3.0:
		hacia = Vector2(cos(float(e["rumbo"])), sin(float(e["rumbo"])))
	piv.rotation.y = atan2(-hacia.x, -hacia.y)
	var inc := t.jugador.get_node("PivoteCamara/Inclinacion") as Node3D
	inc.rotation.x = deg_to_rad(-4)


func _viajar_por_menu(linea: String, destino: String) -> void:
	# el menú: líneas → estaciones de esa línea
	var ops := t.menu.opciones()
	var i_linea := -1
	for i in ops.size():
		if str(ops[i]["texto"]).begins_with(t.red.linea(linea)["nombre"]):
			i_linea = i
	t.menu.elegir(i_linea)
	await _esperar(0.3)
	await _foto("menu_estaciones_" + linea)
	ops = t.menu.opciones()
	var i_dest := -1
	for i in ops.size():
		if str(ops[i]["texto"]) == t.red.estaciones[destino]["nombre"]:
			i_dest = i
	_revisar(i_dest >= 0, "el destino está en el menú de la %s" % linea)
	print("PRUEBA ruta: ", ops[i_dest]["detalle"] if i_dest >= 0 else "?")
	t.menu.elegir(i_dest)


## Espera a que termine el viaje tomando fotos de la "película".
func _durante_viaje(nombre: String) -> void:
	var t0 := Time.get_ticks_msec()
	await _esperar(1.0)
	while t.viajando and not t.viaje.activo() and Time.get_ticks_msec() - t0 < 10000:
		await _esperar(0.1)
	await _esperar(1.0)
	_revisar(t.viajando and t.viaje.activo(), "%s: está viajando (escena del tren)" % nombre)
	await _foto(nombre + "_viaje1")
	_dc_viaje = maxi(_dc_viaje, _dc())
	print("PRUEBA draw calls por viewport durante el viaje: ", _dc_por_viewport())
	await _esperar(3.4)
	await _foto(nombre + "_viaje2")
	_dc_viaje = maxi(_dc_viaje, _dc())
	var tope := 60000 + (int(t.config.espera_carga_max_web * 1000.0) if OS.has_feature("web") else 0)
	while t.viajando and Time.get_ticks_msec() - t0 < tope:
		await _esperar(0.2)
	_revisar(not t.viajando, "%s: el viaje terminó" % nombre)


## Llegó: cerca del acceso, sobre el piso y que no se cae.
func _revisar_llegada(nombre: String, destino: String) -> void:
	var e: Dictionary = t.red.estaciones[destino]
	var j := t.jugador
	var d := (e["acceso"] as Vector2).distance_to(_real2(j))
	print("PRUEBA %s: punto de abordar a %.1f m del jugador" % [nombre, t.punto_abordar(e).distance_to(_real2(j))])
	_revisar(d < t.config.radio_banqueta + 10.0, "%s: aparece junto a la estación (%.1f m del acceso)" % [nombre, d])
	var y0 := j.global_position.y
	var suelo := t.ciudad.altura_escena(j.global_position)
	await _esperar(2.0)
	var y1 := j.global_position.y
	print("PRUEBA %s llegada: real=%s y0=%.2f y1=%.2f relieve=%.2f piso_rayo=%.2f en_piso=%s espera_carga=%.1fs viaje=%.1fs" % [
		nombre, t.ciudad.a_real(j.global_position), y0, y1, suelo, float(t.ultimo_viaje.get("piso", NAN)), j.is_on_floor(),
		float(t.ultimo_viaje.get("espera_carga", 0)), float(t.ultimo_viaje.get("segundos", 0))])
	_revisar(j.is_on_floor(), "%s: está parado en el piso" % nombre)
	_revisar(y1 > suelo - 0.3 and absf(y1 - y0) < 1.0, "%s: no se cae bajo el suelo (y %.2f, relieve %.2f)" % [nombre, y1, suelo])
	_revisar(t.ciudad.cuadros_actuales().size() > 4, "%s: la ciudad cargó alrededor (%d cuadros)" % [nombre, t.ciudad.cuadros_actuales().size()])
	_mirar(e)
	await _esperar(0.5)
	_dc_calle = maxi(_dc_calle, _dc())
	await _foto(nombre + "_llegada")


## Ningún rótulo «Línea X · dirección Y» puede decir una terminal que no sea
## de ESA línea, ni la del otro sentido: todas las parejas de estaciones.
func _revisar_rotulos() -> void:
	var malos := []
	var n := 0
	for desde: String in t.red.estaciones:
		for hacia: String in t.red.estaciones:
			if desde == hacia:
				continue
			var r: Array = t.red.ruta(desde, hacia)
			if r.is_empty() or r[0]["linea"] == "":
				continue
			var lid: String = r[0]["linea"]
			var lst: PackedStringArray = t.red.linea(lid)["estaciones"]
			var i0 := lst.find(r[0]["desde"])
			var i1 := lst.find(r[0]["hasta"])
			var bueno := t._nombre(lst[lst.size() - 1] if i1 >= i0 else lst[0])
			var dice := t.terminal_hacia(r, lid, desde)
			n += 1
			if dice != bueno or not (dice == t._nombre(lst[0]) or dice == t._nombre(lst[lst.size() - 1])):
				if malos.size() < 5:
					malos.append("%s→%s: «%s dirección %s» (debe %s)" % [desde, hacia, lid, dice, bueno])
	print("PRUEBA rótulos: %d viajes revisados, %d malos %s" % [n, malos.size(), malos])
	_revisar(n > 100 and malos.is_empty(), "rótulos «dirección»: siempre la terminal de su línea y sentido (%d viajes)" % n)


func _correr() -> void:
	await _esperar(3.0)
	print("PRUEBA red: %d líneas, %d estaciones" % [t.red.lineas.size(), t.red.estaciones.size()])
	_revisar(t.red.lineas.size() >= 3 and t.red.estaciones.size() > 40, "datos del Tren Ligero cargados")
	_revisar_rotulos()
	if Progreso.valor("dinero") < 100:
		Progreso.sumar("dinero", 100 - Progreso.valor("dinero"), "prueba del tren")
	if t.busqueda:
		t.busqueda.forzar_estrellas(0)

	# --- 1. a pie: Plaza Universidad → Periférico Sur (L2/L3 → L1)
	var origen := _id("Plaza Universidad")
	var destino := _id("Periférico Sur")
	var e0: Dictionary = t.red.estaciones[origen]
	_revisar(await _caminar_a(e0, 28.0), "caminando llega al acceso de %s y sale el aviso" % e0["nombre"])
	_mirar(e0)
	await _esperar(0.6)
	_revisar(t.letreros_armados() > 0, "hay letreros de estación armados (%d)" % t.letreros_armados())
	_dc_calle = _dc()
	await _foto("1_aviso_letrero")
	print("PRUEBA draw calls por viewport en la calle: ", _dc_por_viewport())
	var dinero0 := Progreso.valor("dinero")
	await _apretar_e()
	_revisar(t.menu.esta_abierta(), "E abre el menú del tren")
	await _foto("1_menu_lineas")
	await _viajar_por_menu("L1", destino)
	await _durante_viaje("1")
	_revisar(Progreso.valor("dinero") == dinero0 - t.config.pasaje, "cobró el pasaje ($%d → $%d)" % [dinero0, Progreso.valor("dinero")])
	await _revisar_llegada("1", destino)
	var r1: Array = t.ultimo_viaje.get("ruta", [])
	_revisar(r1.size() == 2, "la ruta tiene un transbordo (%d tramos)" % r1.size())
	var tiempo1 := float(t.ultimo_viaje.get("segundos", 0))

	# --- 2. en carro: Periférico Sur → Periférico Belenes (L1 → L3)
	var e1: Dictionary = t.red.estaciones[destino]
	var c: Carro = CARRO.instantiate()
	c.modelo = load("res://escenas/vehiculos/modelos/reales/sedan.tscn")
	var pj := t.jugador.global_position
	var lado := pj + Vector3(3.0, 0.0, 0.0)
	lado.y = t.ciudad.altura_escena(lado) + 0.8
	t.get_parent().get_node("Vehiculos").add_child(c)
	c.global_position = lado
	await _esperar(0.8)
	c.subir(t.jugador)
	await _esperar(0.8)
	_revisar(t.jugador.carro == c, "se subió al carro junto a la estación")
	t._reloj = 0.0
	await _esperar(0.5)
	await _foto("2_aviso_en_carro")
	_revisar(not t.cercana.is_empty(), "en carro también sale el aviso de la estación")
	t.abordar(t.cercana if not t.cercana.is_empty() else e1)
	await _esperar(0.3)
	_revisar(t.jugador.carro == null and t.menu.esta_abierta(), "al abordar se baja del carro y abre el menú")
	var destino2 := _id("Periférico Belenes")
	await _viajar_por_menu("L3", destino2)
	await _durante_viaje("2")
	await _revisar_llegada("2", destino2)
	var tiempo2 := float(t.ultimo_viaje.get("segundos", 0))

	# --- 3. con estrellas no se puede
	if t.busqueda:
		t.busqueda.forzar_estrellas(t.config.estrellas_bloqueo + 1)
		t._reloj = 0.0
		await _esperar(0.5)
		_revisar(t.bloqueado(), "con %d estrellas está bloqueado" % (t.config.estrellas_bloqueo + 1))
		await _foto("3_bloqueado")
		var antes := Progreso.valor("dinero")
		t.viajar(destino2, origen)
		await _esperar(0.3)
		_revisar(not t.viajando and Progreso.valor("dinero") == antes, "con estrellas no viaja ni cobra")
		t.busqueda.forzar_estrellas(0)

	# --- 4. viaducto (sale de una estación elevada) y calle (de una a nivel), y el tren pasando
	var sf := _id("Santa Filomena")
	t.viajar(destino2, sf)
	await _durante_viaje("4_viaducto")
	await _revisar_llegada("4", sf)
	t.config.tren_pasando = true  # apagado por defecto (ver docs/tren_ligero.md)
	await _esperar(2.5)
	print("PRUEBA tren pasando: ", "sí, tramo libre de %d puntos" % t._tramo.size() if t._pasando else "no (sin tramo libre cerca)")
	if t._pasando:
		var pt := t._pasando.global_position
		var piv := t.jugador.get_node("PivoteCamara") as Node3D
		var hacia := Vector2(pt.x - t.jugador.global_position.x, pt.z - t.jugador.global_position.z)
		piv.rotation.y = atan2(-hacia.x, -hacia.y)
		print("PRUEBA tren pasando a %.0f m" % hacia.length())
		await _esperar(0.4)
		await _foto("4_tren_pasando")
		# de cerca, con una cámara aparte que lo sigue
		var cam := Camera3D.new()
		cam.far = 800
		t.get_parent().add_child(cam)
		var anterior := get_viewport().get_camera_3d()
		cam.current = true
		for i in 12:
			var p := t._pasando.global_position
			cam.global_position = p + t._pasando.global_basis.z * 26.0 + Vector3(0, 9.0, 0)
			cam.look_at(p + Vector3.UP * 1.5)
			await _esperar(0.1)
		await _foto("4_tren_pasando_cerca")
		var pa := t._pasando.global_position
		cam.global_position = pa + Vector3(0, 90, 30)
		cam.look_at(pa)
		await _esperar(0.3)
		await _foto("4_tren_pasando_arriba")
		for h in t._pasando.get_children():
			if h is VisualInstance3D:
				print("PRUEBA   hijo ", h.name, " visible=", (h as Node3D).is_visible_in_tree(), " pos=", (h as Node3D).global_position, " cam_d=", cam.global_position.distance_to((h as Node3D).global_position))
		print("PRUEBA   vias ", t._vias, " aabb ", t._vias.get_aabb() if t._vias else null, " raiz ", t._raiz.global_position, " tramo ", t._tramo.size())
		print("PRUEBA tren pasando en real ", t.ciudad.a_real(t._pasando.global_position), " relieve ", t.ciudad.altura_en(t.ciudad.a_real(t._pasando.global_position)))
		cam.queue_free()
		if anterior:
			anterior.current = true
		print("PRUEBA draw calls por viewport con el tren pasando: ", _dc_por_viewport())
	t.viajar(sf, _id("Unidad Deportiva"))
	await _durante_viaje("5_calle")
	await _revisar_llegada("5", _id("Unidad Deportiva"))

	print("PRUEBA números: estaciones=%d lineas=%d viaje1=%.1fs viaje2=%.1fs dc_viaje=%d dc_calle=%d" % [
		t.red.estaciones.size(), t.red.lineas.size(), tiempo1, tiempo2, _dc_viaje, _dc_calle])
	_salir()


func _salir() -> void:
	for r in ARCHIVOS:
		var b: Variant = _respaldo[r]
		if b == null:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(r))
		else:
			var f := FileAccess.open(r, FileAccess.WRITE)
			f.store_buffer(b)
			f.close()
	print("PRUEBA RESUMEN: %d bien, %d fallas %s" % [_bien.size(), _fallas.size(), _fallas])
	# web (lap): quit() no siempre pone FIN.txt y la fila compartida esperaba al tope
	if OS.has_feature("web"):
		await get_tree().create_timer(14.0).timeout
		JavaScriptBridge.eval("window.__kvFin && window.__kvFin('el juego terminó (prueba_tren)', %d)" % (1 if _fallas.size() > 0 else 0))
		await get_tree().create_timer(4.0).timeout
	get_tree().quit(1 if _fallas.size() > 0 else 0)
