class_name ModoDios
extends Node
## MODO DIOS — SOLO EN LA VERSIÓN PRIVADA. Mundo lo crea únicamente si NO hay
## feature "publico" (ni --simular-publico), y el preset «Web publico» no mete
## scripts/modo_dios/ ni recursos/modo_dios/ al .pck: en la pública no existe
## ni se puede prender por URL o argumentos.
##
## F9 (config: recursos/modo_dios/config_modo_dios.tres) o el botón «Modo dios»
## de Opciones abre el panel:
##   - Prender/apagar: invencible (ComponenteSalud.resistencia = 0), la policía
##     no lo persigue (se borra la búsqueda), aviso «MODO DIOS» en el HUD y las
##     teclas de hora y clima (F7/F8 de config_cielo.tres).
##   - +$100,000 · teletransporte a un lugar de la lista o a un punto del
##     minimapa (clic) · pedir cualquier carro · hora +1 · clima siguiente.
## Prueba: -- --modo-dios-prueba=/carpeta (scripts/modo_dios/prueba_modo_dios.gd).

signal cambiado(activo: bool)

const CONFIG := "res://recursos/modo_dios/config_modo_dios.tres"

var config: ConfigModoDios
var ciudad: Ciudad
var jugador: Jugador
var activo := false
var menu: MenuTienda
## Esperando el clic en el minimapa para teletransportarse.
var esperando_clic := false

var _hud: Label
var _reloj := 0.0
var _resistencia_antes := 1.0
var _teletransportando := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("modo_dios")
	add_to_group("tactil_captura")   # esperando el toque en el minimapa, los dedos son míos
	if config == null:
		config = load(CONFIG)
	var mundo := get_parent()
	if ciudad == null:
		ciudad = mundo.get_node_or_null("Ciudad")
	if jugador == null:
		jugador = mundo.get_node_or_null("Jugador")
	menu = MenuTienda.new()
	menu.name = "MenuModoDios"
	var eco := mundo.get_node_or_null("Economia")
	menu.config = eco.config if eco and eco.get("config") is ConfigEconomia else ConfigEconomia.new()
	add_child(menu)
	var capa := CanvasLayer.new()
	capa.layer = 7
	add_child(capa)
	_hud = Label.new()
	_hud.text = config.texto_hud
	_hud.visible = false
	_hud.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_hud.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hud.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hud.add_theme_color_override("font_color", config.color_hud)
	_hud.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.05))
	capa.add_child(_hud)
	get_viewport().size_changed.connect(_ajustar)
	_ajustar()
	var busqueda := mundo.get_node_or_null("Busqueda")
	if busqueda and busqueda.has_signal("estrellas_cambiaron"):
		busqueda.estrellas_cambiaron.connect(func(n: int) -> void:
			if activo and n > 0:
				busqueda.forzar_estrellas.call_deferred(0))
	var opciones := mundo.get_node_or_null("Opciones")
	if opciones and opciones.has_method("agregar_boton"):
		opciones.agregar_boton(config.texto_boton, func() -> void:
			opciones.cerrar()
			abrir_menu())
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--modo-dios-prueba="):
			var prueba := Node.new()
			prueba.name = "PruebaModoDios"
			prueba.set_script(load("res://scripts/modo_dios/prueba_modo_dios.gd"))
			add_child(prueba)


func _ajustar() -> void:
	var alto := get_viewport().get_visible_rect().size.y
	var t := maxi(14, int(alto * config.letra_hud))
	_hud.add_theme_font_size_override("font_size", t)
	_hud.add_theme_constant_override("outline_size", maxi(3, t / 5))
	_hud.offset_top = alto * 0.015


# ---------------------------------------------------------------- poderes

func prender(si: bool) -> void:
	if si == activo:
		return
	activo = si
	_hud.visible = si
	var s := _salud()
	if s:
		if si:
			_resistencia_antes = s.resistencia
			s.resistencia = config.resistencia
		else:
			s.resistencia = _resistencia_antes
	_reloj = 0.0
	cambiado.emit(si)
	print("modo dios: %s" % ("PRENDIDO" if si else "apagado"))


func dar_dinero() -> void:
	Progreso.sumar("dinero", config.dinero, "Modo dios")


func hora_mas() -> void:
	var cielo := _cielo()
	if cielo:
		cielo.fijar_hora(fposmod(cielo.hora + 1.0, 24.0))


func clima_siguiente() -> void:
	var cielo := _cielo()
	if cielo:
		var climas: Array = cielo.CLIMAS
		cielo.fijar_clima(climas[(climas.find(cielo.clima) + 1) % climas.size()])


## Pone un carro del modelo `i` (los de «Vehiculos») frente al jugador.
func pedir_carro(i: int) -> Carro:
	var veh := get_parent().get_node_or_null("Vehiculos")
	if veh == null or jugador == null:
		return null
	var modelos: Array = veh.get("modelos")
	if i < 0 or i >= modelos.size():
		return null
	var c: Carro = (veh.get("escena_carro") as PackedScene).instantiate()
	c.modelo = modelos[i]
	veh.add_child(c)
	var base: Node3D = jugador.carro if jugador.carro else jugador
	var adelante := -base.global_basis.z
	if base == jugador:
		adelante = -(jugador.get_node("Modelo") as Node3D).global_basis.z
	adelante.y = 0.0
	adelante = adelante.normalized() if adelante.length() > 0.01 else Vector3.FORWARD
	var lado := adelante.cross(Vector3.UP)
	var pos := base.global_position + adelante * (c.mitad.z + config.distancia_carro) + lado * 1.0
	pos.y = ciudad.altura_escena(pos) + 0.6
	c.global_transform = Transform3D(Basis.looking_at(lado, Vector3.UP), pos)
	print("modo dios: carro %s" % (modelos[i] as PackedScene).resource_path.get_file())
	return c


## Teletransporta a un punto real (x, z): espera a que cargue la ciudad allá y
## lo pone en la banqueta más cercana.
func teletransportar(xz: Vector2) -> void:
	if _teletransportando or jugador == null or ciudad == null:
		return
	_teletransportando = true
	if jugador.carro:
		jugador.carro.bajar()
	var y := ciudad.altura_en(Vector3(xz.x, 0, xz.y)) + 30.0
	jugador.global_position = ciudad.a_escena(Vector3(xz.x, y, xz.y))
	jugador.velocity = Vector3.ZERO
	jugador.process_mode = Node.PROCESS_MODE_DISABLED
	ciudad.cargar_ya(jugador.global_position)
	var tam := ciudad.tamano_cuadro()
	var k := Vector2i(floori(xz.x / tam), floori(xz.y / tam))
	var t := 0.0
	while t < config.espera_carga:
		await get_tree().process_frame
		t += get_process_delta_time()
		if ciudad.cuadros_actuales().has(k) and ciudad.cuadros_pendientes() == 0:
			break
	await get_tree().physics_frame
	await get_tree().physics_frame
	var p := ciudad.a_escena(Vector3(xz.x, 0, xz.y))
	var b := _banqueta_cercana(p)
	if not is_nan(b.x):
		p = b
	var suelo := ciudad.altura_escena(p)
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, suelo + 3.0, p.z), Vector3(p.x, suelo - 6.0, p.z))
	q.exclude = [jugador.get_rid()]
	var golpe := jugador.get_world_3d().direct_space_state.intersect_ray(q)
	var piso: float = (golpe["position"] as Vector3).y if not golpe.is_empty() else suelo
	jugador.global_position = Vector3(p.x, piso + 1.0, p.z)
	jugador.velocity = Vector3.ZERO
	jugador.process_mode = Node.PROCESS_MODE_INHERIT
	_teletransportando = false
	print("modo dios: teletransporte a %s (real %s)" % [xz, ciudad.a_real(jugador.global_position)])


func teletransportando() -> bool:
	return _teletransportando


func _banqueta_cercana(p: Vector3) -> Vector3:
	var mejor := INF
	var punto := Vector3(NAN, NAN, NAN)
	var cuadros := ciudad.cuadros_actuales()
	for clave in cuadros:
		var nodo: Node3D = cuadros[clave]
		var pts: PackedVector3Array = nodo.get_meta("banquetas", PackedVector3Array())
		var local := nodo.to_local(p)
		for i in range(0, pts.size() - 1, 2):
			var a := pts[i]
			var ab := pts[i + 1] - a
			var largo2 := ab.length_squared()
			if largo2 < 0.01:
				continue
			var u := clampf((local - a).dot(ab) / largo2, 0.0, 1.0)
			var c := a + ab * u
			var d := Vector2(c.x - local.x, c.z - local.z).length_squared()
			if d < mejor:
				mejor = d
				punto = nodo.to_global(c)
	if mejor > config.radio_banqueta * config.radio_banqueta:
		return Vector3(NAN, NAN, NAN)
	return punto


# ---------------------------------------------------------------- cada rato

func _process(delta: float) -> void:
	if not activo:
		return
	_reloj -= delta
	if _reloj > 0.0:
		return
	_reloj = config.cada
	var busqueda := get_parent().get_node_or_null("Busqueda")
	if busqueda and int(busqueda.get("estrellas")) > 0:
		busqueda.forzar_estrellas(0)
	var s := _salud()
	if s:
		s.resistencia = config.resistencia
		if s.vida < s.vida_max and not s.muerto:
			s.sanar(s.vida_max)


func _salud() -> ComponenteSalud:
	var s: ComponenteSalud = Salud.del_jugador()
	if s == null and jugador:
		s = ComponenteSalud.de(jugador)
	return s


func _cielo() -> Node:
	return get_parent().get_node_or_null("Cielo")


# ---------------------------------------------------------------- teclas y panel

func _unhandled_input(e: InputEvent) -> void:
	if not e is InputEventKey or not e.pressed or e.echo:
		return
	var k := (e as InputEventKey).keycode
	if k == config.tecla_menu and k != KEY_NONE:
		if menu.esta_abierta():
			menu.cerrar()
		else:
			abrir_menu()
		get_viewport().set_input_as_handled()
		return
	var cielo := _cielo()
	if not activo or cielo == null:
		return
	var cc: Variant = cielo.get("config")
	if cc == null:
		return
	if k == cc.tecla_hora and k != KEY_NONE:
		hora_mas()
		get_viewport().set_input_as_handled()
	elif k == cc.tecla_clima and k != KEY_NONE:
		clima_siguiente()
		get_viewport().set_input_as_handled()


func _input(e: InputEvent) -> void:
	if not esperando_clic:
		return
	if e is InputEventKey and e.pressed and (e as InputEventKey).keycode == KEY_ESCAPE:
		_fin_clic()
		get_viewport().set_input_as_handled()
	elif e is InputEventMouseButton and e.pressed and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var real: Variant = real_en_minimapa((e as InputEventMouseButton).position)
		get_viewport().set_input_as_handled()
		if real is Vector2:
			_fin_clic()
			teletransportar(real)
		elif PerfilCelular.tactil():
			_fin_clic()   # en el cel no hay Esc: tocar fuera cancela


## ControlesTactiles: mientras espera el toque en el minimapa, no hay joystick.
func captura_toques() -> bool:
	return esperando_clic


## Punto real bajo un punto de la pantalla en el minimapa (null si no cae ahí).
func real_en_minimapa(p: Vector2) -> Variant:
	var mm := get_parent().get_node_or_null("Minimapa")
	return mm.real_en_pantalla(p) if mm and mm.has_method("real_en_pantalla") else null


func esperar_clic_minimapa() -> void:
	menu.cerrar()
	esperando_clic = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_hud.text = (config.texto_clic_tactil if PerfilCelular.tactil() else config.texto_clic) % config.texto_hud
	_hud.visible = true


func _fin_clic() -> void:
	esperando_clic = false
	if not PerfilCelular.tactil():   # con dedos el mouse no se captura
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_hud.text = config.texto_hud
	_hud.visible = activo


func abrir_menu() -> void:
	var cielo := _cielo()
	var ops: Array[Dictionary] = [
		{"texto": ("Apagar el modo dios" if activo else "Prender el modo dios"), "precio": -1,
			"detalle": "Invencible, sin policía, teclas de hora y clima", "accion": func() -> void:
				prender(not activo)
				abrir_menu()},
		{"texto": "+$%s" % _miles(config.dinero), "precio": -1, "accion": func() -> void:
			dar_dinero()
			menu.mensaje("¡Listo!")},
		{"texto": "Teletransporte a un lugar…", "precio": -1, "accion": _menu_lugares},
		{"texto": "Teletransporte: %s en el minimapa" % ("toque" if PerfilCelular.tactil() else "clic"), "precio": -1, "accion": esperar_clic_minimapa},
		{"texto": "Pedir un carro…", "precio": -1, "accion": _menu_carros},
		{"texto": ("Hora +1 · ahora %s" if PerfilCelular.tactil() else "Hora +1 (F7) · ahora %s") % (("%02d:00" % int(cielo.hora)) if cielo else "—"), "precio": -1,
			"habilitado": cielo != null, "accion": func() -> void:
				hora_mas()
				abrir_menu()},
		{"texto": ("Clima siguiente · ahora %s" if PerfilCelular.tactil() else "Clima siguiente (F8) · ahora %s") % (str(cielo.clima) if cielo else "—"), "precio": -1,
			"habilitado": cielo != null, "accion": func() -> void:
				clima_siguiente()
				abrir_menu()},
	]
	menu.abrir(config.titulo, ops)


func _menu_lugares() -> void:
	var ops: Array[Dictionary] = []
	for i in mini(config.lugares_nombres.size(), config.lugares_xz.size()):
		var xz := config.lugares_xz[i]
		ops.append({"texto": config.lugares_nombres[i], "precio": -1, "accion": func() -> void:
			menu.cerrar()
			teletransportar(xz)})
	menu.abrir("%s · Teletransporte" % config.titulo, ops, abrir_menu)


func _menu_carros() -> void:
	var veh := get_parent().get_node_or_null("Vehiculos")
	var ops: Array[Dictionary] = []
	if veh:
		var modelos: Array = veh.get("modelos")
		for i in modelos.size():
			var nombre := (modelos[i] as PackedScene).resource_path.get_file().get_basename().replace("_", " ").capitalize()
			ops.append({"texto": nombre, "precio": -1, "accion": func() -> void:
				menu.cerrar()
				pedir_carro(i)})
	menu.abrir("%s · Pedir carro" % config.titulo, ops, abrir_menu)


static func _miles(n: int) -> String:
	var s := str(n)
	var r := ""
	while s.length() > 3:
		r = "," + s.substr(s.length() - 3) + r
		s = s.substr(0, s.length() - 3)
	return s + r
