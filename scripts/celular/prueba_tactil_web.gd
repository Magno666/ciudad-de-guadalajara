extends Node
## Prueba de los controles táctiles en la web (Chromium emulando un celular con
## toques reales por CDP). Solo arranca con el argumento `--tactil-prueba` (en
## la web: `args` del GODOT_CONFIG del index.html de la prueba local; la página
## publicada nunca lo pasa). El guion de la prueba (Python + CDP) manda
## órdenes por `window.__pt` y lee el estado de `window.__pt_estado` (JSON):
##   ir X Z      pone al jugador en el punto real (X, Z) tal cual (sin banqueta)
##   bici        pide la bici del modo dios y se sube
##   bajar       se baja del vehículo
##   ir_carrera N  al arranque de la carrera cuyo nombre contiene N
##   carro / patrulla  un carro / una patrulla vacíos, con el jugador junto a la puerta
## Los toques (botón E, EN VIVO…) los da el guion: aquí no se aprieta nada.

var mundo: Node


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	print("prueba_tactil_web: lista")
	if OS.get_cmdline_user_args().has("--tactil-auto"):
		_auto.call_deferred()


## En escritorio (sin navegador, también --headless): toque sintético al botón E
## junto a la misión «Cátedra en la plaza»; sale con código 0 si arrancó.
##   godot --headless res://escenas/Mundo.tscn -- --celular --tactil --tactil-prueba --tactil-auto
func _auto() -> void:
	await get_tree().create_timer(8.0).timeout
	await _ejecutar("ir -100 -28")
	await get_tree().create_timer(3.0).timeout
	print("auto: aviso «%s»" % _estado().get("aviso"))
	var ct := mundo.get_node_or_null("ControlesTactiles")
	var pos := Vector2.ZERO
	for b in ct.call("_botones"):
		if b.id == "accion":
			pos = ct.call("_centro_boton", b)
	var t := InputEventScreenTouch.new()
	t.index = 0
	t.position = pos
	t.pressed = true
	Input.parse_input_event(t)
	await get_tree().create_timer(0.2).timeout
	var t2 := t.duplicate() as InputEventScreenTouch
	t2.pressed = false
	Input.parse_input_event(t2)
	await get_tree().create_timer(2.0).timeout
	var ok: bool = _estado().get("mision") != ""
	print("auto: tras tocar E mision=«%s» dialogo=%s → %s" % [_estado().get("mision"), _estado().get("dialogo"), "OK" if ok else "FALLA"])
	get_tree().quit(0 if ok else 1)


func _process(_delta: float) -> void:
	if not OS.has_feature("web"):
		return
	var orden: Variant = JavaScriptBridge.eval("(function(){var o=window.__pt||'';window.__pt='';return o;})()", true)
	if orden is String and not (orden as String).is_empty():
		_ejecutar(orden as String)
	if Engine.get_process_frames() % 10 == 0:
		JavaScriptBridge.eval("window.__pt_estado = %s;" % JSON.stringify(JSON.stringify(_estado())), true)


func _ejecutar(orden: String) -> void:
	print("prueba_tactil_web: orden «%s»" % orden)
	var p := orden.split(" ", false)
	var jugador := mundo.get_node_or_null("Jugador") as Jugador
	var ciudad := mundo.get_node_or_null("Ciudad") as Ciudad
	match p[0]:
		"ir":
			if jugador.carro:
				jugador.carro.bajar()
			var real := Vector3(float(p[1]), 0.0, float(p[2]))
			ciudad.cargar_ya(ciudad.a_escena(real))
			await get_tree().create_timer(3.0).timeout
			real.y = ciudad.altura_en(real) + 1.0
			jugador.global_position = ciudad.a_escena(real)
			jugador.velocity = Vector3.ZERO
		"bici":
			var md := mundo.get_node_or_null("ModoDios")
			if md == null:
				return
			var veh := mundo.get_node_or_null("Vehiculos")
			var modelos: Array = veh.get("modelos")
			var i := 0
			for k in modelos.size():
				if (modelos[k] as PackedScene).resource_path.contains("bici"):
					i = k
			var c: Carro = md.pedir_carro(i)
			await get_tree().physics_frame
			await get_tree().physics_frame
			if c:
				c.subir(jugador)
		"bajar":
			if jugador.carro:
				jugador.carro.bajar()
		"ir_carrera":   # al arranque de la carrera cuyo nombre contenga p[1]
			var car := mundo.get_node_or_null("Carreras")
			for r in car.config.rutas:
				if r.nombre.contains(p[1]) and r.trazo.size() > 0:
					_ejecutar("ir %f %f" % [r.trazo[0].x, r.trazo[0].y])
		"carro":       # carro vacío del modo dios, con el jugador junto a la puerta
			var md2 := mundo.get_node_or_null("ModoDios")
			if md2:
				_junto_a(md2.pedir_carro(0), jugador)
		"patrulla":    # patrulla vacía enfrente (como una abandonada de la policía)
			var bus := mundo.get_node_or_null("Busqueda")
			var md3 := mundo.get_node_or_null("ModoDios")
			var c2: Carro = md3.pedir_carro(0) if md3 else null
			if c2 and bus and bus.config.modelo:
				var t := c2.global_transform
				var pat: Carro = (mundo.get_node("Vehiculos").get("escena_carro") as PackedScene).instantiate()
				pat.modelo = bus.config.modelo
				if bus.config.config_carro:
					pat.config = bus.config.config_carro
				c2.queue_free()
				mundo.get_node("Vehiculos").add_child(pat)
				pat.global_transform = t
				_junto_a(pat, jugador)


## Pone al jugador junto a la puerta del carro (a su lado, a 0.7 m).
func _junto_a(c: Carro, jugador: Jugador) -> void:
	if c == null:
		return
	await get_tree().physics_frame
	var p := c.global_position + c.global_basis.x.normalized() * (c.mitad.x + 0.7)
	p.y = jugador.global_position.y
	jugador.global_position = p
	jugador.velocity = Vector3.ZERO


func _estado() -> Dictionary:
	var e := {}
	var jugador := mundo.get_node_or_null("Jugador") as Jugador
	var ciudad := mundo.get_node_or_null("Ciudad") as Ciudad
	if jugador and ciudad:
		var r := ciudad.a_real(jugador.global_position)
		e["pos"] = [snappedf(r.x, 0.1), snappedf(r.z, 0.1)]
		e["carro"] = jugador.carro != null
	var m := mundo.get_node_or_null("Misiones") as Misiones
	if m:
		e["mision"] = m.activa.titulo if m.activa else ""
		e["dialogo"] = m.dialogo.abierto if m.dialogo else false
	for n in mundo.get_children():
		if n is Streaming:
			e["envivo"] = (n as Streaming).estado
	var av := get_node_or_null("/root/AvisoAccion")
	if av:
		var mejor: Array = []
		var pedidos: Dictionary = av.get("_pedidos")
		for d in pedidos:
			if mejor.is_empty() or int(pedidos[d][0]) > int(mejor[0]):
				mejor = pedidos[d]
		e["aviso"] = ("%s %s" % [mejor[1], mejor[2]]) if not mejor.is_empty() else ""
	var menus := []
	for n in get_tree().get_nodes_in_group("menu_pausa"):
		if n.has_method("esta_abierta") and n.esta_abierta():
			menus.append(str(n.name))
	e["menus"] = menus
	e["pausa"] = get_tree().paused
	# dónde tocar: botones táctiles, píldoras de contexto y botones de la GUI visibles
	var ct := mundo.get_node_or_null("ControlesTactiles")
	if ct:
		var bs := []
		for b in ct.call("_botones"):
			var c: Vector2 = ct.call("_centro_boton", b)
			bs.append([b.id, int(c.x), int(c.y)])
		e["botones"] = bs
		var ps := []
		for pd in ct.get("_pildoras"):
			var r: Rect2 = pd["rect"]
			ps.append([pd["texto"], int(r.get_center().x), int(r.get_center().y)])
		e["pildoras"] = ps
	var gui := []
	for b in get_tree().root.find_children("*", "Button", true, false):
		var bt := b as Button
		if bt.is_visible_in_tree() and not bt.text.is_empty():
			var r := bt.get_global_rect()
			gui.append([bt.text, int(r.get_center().x), int(r.get_center().y)])
	e["gui"] = gui
	for n in mundo.get_children():
		if n is Streaming:
			var pan: Control = n.get("_panel")
			if pan and pan.is_visible_in_tree():
				var r := pan.get_global_rect()
				e["panel_envivo"] = [int(r.get_center().x), int(r.get_center().y)]
	e["dinero"] = Progreso.valor("dinero")
	e["fama"] = Progreso.valor("fama")
	return e
