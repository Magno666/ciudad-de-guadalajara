extends Node
## Prueba de la economía con el juego corriendo (la crea scripts/economia/economia.gd):
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##     --resolution 1280x720 res://escenas/Mundo.tscn -- --economia-prueba=/ruta/economia
## Abre Opciones (modos), compra un carro en la agencia, lo mejora y lo pinta en
## el taller, cambia la ropa, entrena, come, compra una guarida y soborna al
## Licenciado. Fotos: <base>_opciones.png, _agencia_aviso, _agencia_menu, …
## No deja rastro: regresa user://progreso.cfg, garaje.cfg, economia.cfg y modo.cfg
## como estaban (o los borra si no existían).
## Empieza de un estado conocido (progreso en 0, garaje, ropa y stats vacíos),
## sin importar lo que dejaron otras corridas en la carpeta de partidas
## compartida. No depende de los fps: antes de apretar E espera a que la
## economía vea la tienda al alcance, y después a que se abra el menú (con la
## máquina cargada, 1.5 s de espera fija a veces eran 1–2 cuadros y la E se
## apretaba antes de que _buscar_cercana viera la tienda nueva).

const ARCHIVOS := ["user://progreso.cfg", "user://garaje.cfg", "user://economia.cfg", "user://modo.cfg"]

var e: Economia
var _base := "/tmp/economia"
var _respaldo := {}
var _fallas: Array[String] = []
var _bien: Array[String] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	e = get_parent()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--economia-prueba="):
			_base = a.trim_prefix("--economia-prueba=")
	for r in ARCHIVOS:
		_respaldo[r] = FileAccess.get_file_as_bytes(r) if FileAccess.file_exists(r) else null
	# garaje vacío (en memoria; se escribe al comprar y se restaura al final)
	e.garaje.carros.clear()
	e.garaje.guaridas = PackedStringArray()
	e.garaje.guarida_activa = ""
	e.garaje.ropa.clear()
	e.garaje.stats.clear()
	for k in Progreso.valores.keys():
		Progreso.sumar(k, -Progreso.valor(k))
	_correr.call_deferred()


func _esperar(s: float) -> void:
	await get_tree().create_timer(s, true, false, true).timeout


func _foto(nombre: String) -> void:
	await RenderingServer.frame_post_draw
	var ruta := "%s_%s.png" % [_base, nombre]
	get_viewport().get_texture().get_image().save_png(ruta)
	print("PRUEBA foto ", ruta)


func _revisar(ok: bool, que: String) -> void:
	if ok:
		_bien.append(que)
		print("PRUEBA ok: ", que)
	else:
		_fallas.append(que)
		print("PRUEBA FALLA: ", que)


func _real(n: Node3D) -> Vector2:
	var p := e.ciudad.a_real(n.global_position)
	return Vector2(p.x, p.z)


func _apretar_e() -> void:
	# que la economía ya vea la tienda donde quedó el jugador (máx. 10 s)
	var limite := Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < limite:
		e._buscar_cercana()
		if e._al_alcance and not e.cercana.is_empty():
			break
		await get_tree().process_frame
	var ev := InputEventAction.new()
	ev.action = Economia.ACCION
	ev.pressed = true
	Input.parse_input_event(ev)
	await _esperar(0.1)
	var suelta := InputEventAction.new()
	suelta.action = Economia.ACCION
	suelta.pressed = false
	Input.parse_input_event(suelta)
	await _esperar(0.4)
	# y que el menú ya esté abierto (máx. 5 s)
	limite = Time.get_ticks_msec() + 5000
	while e.menu and not e.menu.esta_abierta() and Time.get_ticks_msec() < limite:
		await get_tree().process_frame


## Para al jugador (a pie) frente a la tienda, con la cámara mirándola.
func _ir_a(t: Dictionary, atras := 1.0, lado := 0.0) -> void:
	var n: Vector2 = t["normal"]
	var p: Vector2 = t["pos"] + n * atras + Vector2(n.y, -n.x) * lado
	var j := e.jugador
	j.velocity = Vector3.ZERO
	j.global_position = e.ciudad.a_escena(Vector3(p.x, Relieve.altura(p.x, p.y) + 0.6, p.y))
	e.ciudad.cargar_ya(j.global_position)
	var hacia: Vector2 = -(t["normal"] as Vector2)
	(j.get_node("PivoteCamara") as Node3D).rotation.y = atan2(-hacia.x, -hacia.y)
	(j.get_node("Modelo") as Node3D).rotation.y = atan2(-hacia.x, -hacia.y)
	await _esperar(1.5)
	e._buscar_cercana()  # el aviso de la foto ya es el de esta tienda


## Con el carro: lo deja en la calle frente a la tienda.
func _llevar_carro(c: Carro, t: Dictionary) -> void:
	var lugar: Array = e._lugar_estacionar(t["pos"], t["normal"], 0)
	var p: Vector2 = lugar[0]
	var adelante: Vector2 = lugar[1]
	var pos := e.ciudad.a_escena(Vector3(p.x, Relieve.altura(p.x, p.y) + 0.7, p.y))
	var xf := Transform3D(Basis.looking_at(Vector3(adelante.x, 0, adelante.y), Vector3.UP), pos)
	c.global_transform = xf
	# un carro que ya anda en el mundo a veces no se deja mover con solo el nodo (ver carreras.gd)
	PhysicsServer3D.body_set_state(c.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, xf)
	c.linear_velocity = Vector3.ZERO
	c.angular_velocity = Vector3.ZERO
	e.jugador.global_position = c.global_position
	e.ciudad.cargar_ya(c.global_position)
	await _esperar(2.0)


func _correr() -> void:
	await _esperar(3.0)
	# El primer frame (cargar Mundo y los 25 cuadros) puede tardar más de 3 s con
	# la máquina cargada: entonces el reloj se acababa en ese frame y solo había
	# 1 cuadro indexado (sin ropa ni gimnasio). Se espera a que la economía
	# termine de indexar los cuadros cargados (máx. 60 s).
	var limite := Time.get_ticks_msec() + 60000
	while (not e._cola.is_empty() or e.ciudad.cuadros_pendientes() > 0) and Time.get_ticks_msec() < limite:
		await _esperar(0.25)
	var antes := Progreso.valor("dinero")
	Progreso.sumar("dinero", 200000, "prueba de la economía")
	print("PRUEBA tiendas conocidas: ", _conteo())

	# --- Opciones: sección de modos
	var opciones := e.get_parent().get_node_or_null("Opciones")
	if opciones:
		opciones.abrir()
		await _esperar(0.5)
		await _foto("opciones")
		opciones.cerrar()
	_revisar(Modo.tiene("economia") and not Modo.tiene("zombies_hordas"), "Modo «Modo libre» prende economia")

	# --- Agencia: comprar un compacto rojo
	var ag := e.tienda_cercana("agencia", _real(e.jugador))
	_revisar(not ag.is_empty(), "hay agencia")
	await _ir_a(ag)
	await _foto("agencia_aviso")
	await _apretar_e()
	_revisar(e.menu.esta_abierta() and get_tree().paused, "E abre el menú de la agencia y pausa el mundo")
	await _foto("agencia_menu")
	e.menu.elegir(0)
	await _esperar(0.3)
	await _foto("agencia_color")
	e.menu.elegir(0)
	await _esperar(0.3)
	await _foto("agencia_comprado")
	_revisar(e.garaje.carros.size() == 1 and e.garaje.carros[0]["modelo"] == "compacto", "carro comprado en el garaje")
	e.menu.cerrar()
	var id: String = e.garaje.carros[0]["id"] if not e.garaje.carros.is_empty() else ""
	var c := e.carro_en_mundo(id)
	_revisar(c != null, "el carro comprado aparece afuera")
	if c:
		var cam := e.jugador.get_node("PivoteCamara") as Node3D
		var hacia := (c.global_position - e.jugador.global_position).slide(Vector3.UP).normalized()
		cam.rotation.y = atan2(-hacia.x, -hacia.z)
		await _esperar(1.0)
		await _foto("carro_comprado")

	# --- Taller: motor nivel 1 y pintura azul
	var base_acel: float = (load("res://recursos/vehiculos/config_compacto.tres") as ConfigCarro).aceleracion
	var ta := e.tienda_cercana("taller", _real(e.jugador))
	_revisar(not ta.is_empty(), "hay taller cerca (%s)" % ("%.0f m" % _real(e.jugador).distance_to(ta["pos"]) if not ta.is_empty() else "-"))
	if c and not ta.is_empty():
		c.subir(e.jugador)
		await _llevar_carro(c, ta)
		await _foto("taller_aviso")
		await _apretar_e()
		_revisar(e.menu.esta_abierta(), "E abre el taller (en carro)")
		await _foto("taller_menu")
		e.menu.elegir(1)  # motor
		await _esperar(0.3)
		_revisar(c.config.aceleracion > base_acel * 1.05, "motor mejorado: aceleración %.2f → %.2f" % [base_acel, c.config.aceleracion])
		_revisar(is_equal_approx((load("res://recursos/vehiculos/config_compacto.tres") as ConfigCarro).aceleracion, base_acel), "el .tres base no cambió")
		e.menu.elegir(3)  # suspensión
		await _esperar(0.2)
		e.menu.elegir(0)  # pintura
		await _esperar(0.3)
		await _foto("taller_pintura")
		e.menu.elegir(1)  # azul
		await _esperar(0.3)
		await _foto("taller_menu_despues")
		e.menu.cerrar()
		await _esperar(1.0)
		await _foto("taller_resultado")
		var car := e.garaje.carro(id)
		_revisar(int(car.get("motor", 0)) == 1 and int(car.get("suspension", 0)) == 1 and (car["color"] as Color).is_equal_approx(e.config.colores_pintura[1]), "garaje guarda motor/suspensión/pintura")
		c.bajar()
		await _esperar(0.5)

	# --- Ropa: playera amarilla, número morado
	var ro := e.tienda_cercana("ropa", _real(e.jugador))
	_revisar(not ro.is_empty(), "hay tienda de ropa cerca")
	if not ro.is_empty():
		await _ir_a(ro)
		await _foto("ropa_aviso")
		await _apretar_e()
		await _foto("ropa_menu")
		e.menu.elegir(0)
		await _esperar(0.2)
		e.menu.elegir(5)
		await _esperar(0.2)
		e.menu.elegir(3)
		await _esperar(0.2)
		e.menu.elegir(6)
		await _esperar(0.3)
		await _foto("ropa_menu_despues")
		e.menu.cerrar()
		var cuerpo := e.jugador.get_node("Modelo/Cuerpo")
		_revisar((cuerpo.get("camiseta") as Color).is_equal_approx(e.config.colores_ropa[5]), "ropa puesta en el muñeco")
		# cámara de frente al jugador
		var cam2 := e.jugador.get_node("PivoteCamara") as Node3D
		cam2.rotation.y = (e.jugador.get_node("Modelo") as Node3D).rotation.y + PI
		await _esperar(0.8)
		await _foto("ropa_resultado")

	# --- Gimnasio
	var gy := e.tienda_cercana("gimnasio", _real(e.jugador))
	_revisar(not gy.is_empty(), "hay gimnasio cerca")
	if not gy.is_empty():
		await _ir_a(gy)
		await _apretar_e()
		e.menu.elegir(0)
		e.menu.elegir(1)
		await _esperar(0.3)
		await _foto("gimnasio_menu")
		e.menu.cerrar()
		_revisar(e.stat("resistencia") == e.config.subida_por_sesion, "gimnasio sube resistencia")

	# --- Fonda
	var fo := e.tienda_cercana("fonda", _real(e.jugador))
	_revisar(not fo.is_empty(), "hay fonda cerca")
	if not fo.is_empty():
		var energia := [0]
		e.comio.connect(func(x: int) -> void: energia[0] = x)
		await _ir_a(fo)
		await _foto("fonda_aviso")
		await _apretar_e()
		e.menu.elegir(1)
		await _esperar(0.3)
		await _foto("fonda_menu")
		e.menu.cerrar()
		await _esperar(0.2)
		await _foto("fonda_energia")
		_revisar(energia[0] > 0, "la fonda da energía (hook Salud.curar si existe)")

	# --- Guarida en Analco
	var gu := {}
	for f in e.tiendas():
		if f["tipo"] == "guarida" and (f["lugar"] as LugarEconomia).id == "guarida_analco":
			gu = f
	# El carro quedó donde lo dejaste (taller/tiendas). Si eso está a menos de
	# radio_guardar_carros de la guarida, se queda ahí y no "te espera" en ella:
	# el jugador se aleja primero para que el carro regrese solo al garaje.
	var dejado := e.carro_en_mundo(id)
	if dejado and not gu.is_empty():
		var desde := _real(dejado)
		var dir := (desde - (gu["pos"] as Vector2)).normalized()
		var lejos := desde + (dir if dir != Vector2.ZERO else Vector2.RIGHT) * (e.config.radio_guardar_carros + 300.0)
		e.jugador.velocity = Vector3.ZERO
		e.jugador.global_position = e.ciudad.a_escena(Vector3(lejos.x, Relieve.altura(lejos.x, lejos.y) + 0.6, lejos.y))
		e.ciudad.cargar_ya(e.jugador.global_position)
		var hasta := Time.get_ticks_msec() + 15000
		while e.carro_en_mundo(id) != null and Time.get_ticks_msec() < hasta:
			await _esperar(0.5)
	await _ir_a(gu, 14.0)
	await _esperar(1.0)
	await _foto("guarida_venta")
	await _ir_a(gu, 0.5)
	await _apretar_e()
	await _foto("guarida_menu")
	e.menu.elegir(0)
	await _esperar(0.3)
	await _foto("guarida_comprada")
	_revisar(e.garaje.tiene_guarida("guarida_analco") and e.garaje.guarida_activa == "guarida_analco", "guarida comprada y activa")
	e.menu.cerrar()
	await _ir_a(gu, 14.0)
	await _esperar(1.5)  # aquí tus carros salen solos (radio_sacar_carros)
	var sale := Time.get_ticks_msec() + 15000  # con pocos fps tarda más
	while e.carro_en_mundo(id) == null and Time.get_ticks_msec() < sale:
		await _esperar(0.5)
	_revisar(e.carro_en_mundo(id) != null and _real(e.carro_en_mundo(id)).distance_to(gu["pos"]) < 30.0, "tu carro te espera en la guarida")
	await _foto("guarida_resultado")

	# --- Soborno
	var busq := e.busqueda
	var lic := e.tienda_cercana("soborno", _real(e.jugador))
	if busq and not lic.is_empty():
		await _ir_a(lic, 2.4, 1.0)
		busq.forzar_estrellas(3)
		await _esperar(0.5)
		await _foto("soborno_aviso")
		await _apretar_e()
		_revisar(e.menu.esta_abierta(), "E abre el menú del Licenciado")
		await _foto("soborno_menu")
		e.menu.elegir(0)
		await _esperar(0.3)
		await _foto("soborno_pagado")
		_revisar(int(busq.estrellas) == 2, "soborno: 3 → %d estrellas" % int(busq.estrellas))
		e.menu.cerrar()
		await _esperar(0.6)
		await _foto("soborno_resultado")
		busq.forzar_estrellas(0)
	else:
		_revisar(false, "hay Licenciado y Busqueda")

	# --- Archivo del garaje
	var cfg := ConfigFile.new()
	_revisar(cfg.load(e.config.archivo_garaje) == OK and cfg.has_section(id) and int(cfg.get_value(id, "motor", 0)) == 1, "user://garaje.cfg guarda el carro con mejoras")
	print("PRUEBA garaje.cfg:\n", FileAccess.get_file_as_string(e.config.archivo_garaje))
	print("PRUEBA economia.cfg:\n", FileAccess.get_file_as_string(e.config.archivo_jugador))
	print("PRUEBA dinero gastado: $%d" % (antes + 200000 - Progreso.valor("dinero")))
	_salir()


func _conteo() -> Dictionary:
	var n := {}
	for t in e.tiendas():
		n[t["tipo"]] = int(n.get(t["tipo"], 0)) + 1
	return n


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
	get_tree().quit(1 if _fallas.size() > 0 else 0)
