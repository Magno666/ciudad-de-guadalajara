class_name MenuTienda
extends CanvasLayer
## Menú de compra de las tiendas (agencia, taller, ropa, gimnasio, fonda,
## guarida, soborno). Lo arma Economia con una lista de opciones:
##     {texto, precio (-1 = sin precio), detalle, habilitado, color (muestra), accion: Callable}
## Mientras está abierto el mundo se pausa (o va en cámara lenta si
## config.escala_tiempo_menu > 0). Esc / B = volver (o cerrar). Entra al grupo
## "menu_pausa" como Opciones/Créditos: abrir uno cierra el otro.

signal cerrado

var config: ConfigEconomia

var _pantalla: Control
var _panel: PanelContainer
var _titulo: Label
var _dinero: Label
var _lista: VBoxContainer
var _scroll: ScrollContainer
var _detalle: Label
var _mensaje: Label
var _pista: Label
var _boton_esc: Button   ## solo en el cel: hace lo de Esc (volver / salir)
var _opciones: Array[Dictionary] = []
var _botones: Array[Button] = []
var _volver := Callable()
var _pausa_previa := false
var _escala_previa := 1.0
var _mouse_previo := Input.MOUSE_MODE_CAPTURED
var _abierta := false
var _mensaje_t := 0.0


func _ready() -> void:
	layer = 12
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("menu_pausa")
	_pantalla = Control.new()
	_pantalla.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_pantalla)
	var fondo := ColorRect.new()
	fondo.color = Color(0, 0, 0, 0.45)
	fondo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pantalla.add_child(fondo)
	var centro := CenterContainer.new()
	centro.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pantalla.add_child(centro)
	_panel = PanelContainer.new()
	var estilo := StyleBoxFlat.new()
	estilo.bg_color = config.color_panel
	estilo.set_corner_radius_all(10)
	estilo.set_content_margin_all(18)
	estilo.border_color = config.color_titulo
	estilo.border_width_top = 4
	_panel.add_theme_stylebox_override("panel", estilo)
	centro.add_child(_panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	_panel.add_child(col)
	_titulo = _etiqueta(col, config.color_titulo)
	_titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dinero = _etiqueta(col, config.color_precio)
	_dinero.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(HSeparator.new())
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	col.add_child(_scroll)
	_lista = VBoxContainer.new()
	_lista.add_theme_constant_override("separation", 6)
	_lista.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_lista)
	col.add_child(HSeparator.new())
	_detalle = _etiqueta(col, Color(0.78, 0.8, 0.85))
	_detalle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mensaje = _etiqueta(col, config.color_precio)
	_mensaje.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mensaje.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pista = _etiqueta(col, Color(0.6, 0.62, 0.66))
	_pista.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if PerfilCelular.tactil():
		_boton_esc = Button.new()
		_boton_esc.name = "VolverSalir"
		_boton_esc.focus_mode = Control.FOCUS_NONE
		_boton_esc.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_boton_esc.pressed.connect(atras)
		col.add_child(_boton_esc)
	_pantalla.visible = false
	Progreso.cambio.connect(func(_k: String, _v: int, _d: int, _m: String) -> void: _pintar_dinero())
	get_viewport().size_changed.connect(_ajustar)


func _etiqueta(padre: Node, color: Color) -> Label:
	var l := Label.new()
	l.add_theme_color_override("font_color", color)
	padre.add_child(l)
	return l


## Abre (o rearma, si ya está abierto) con estas opciones. `volver`: qué hace
## Esc (si no es válido, cierra).
func abrir(titulo: String, opciones: Array[Dictionary], volver := Callable(), detalle := "") -> void:
	if not _abierta:
		for otro in get_tree().get_nodes_in_group("menu_pausa"):
			if otro != self and otro.has_method("esta_abierta") and otro.esta_abierta():
				otro.cerrar()
		_pausa_previa = get_tree().paused
		_escala_previa = Engine.time_scale
		_mouse_previo = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if config.escala_tiempo_menu > 0.0:
			Engine.time_scale = config.escala_tiempo_menu
		else:
			get_tree().paused = true
		_abierta = true
		_pantalla.visible = true
	_titulo.text = titulo
	_volver = volver
	_opciones = opciones
	_detalle.text = detalle
	if _boton_esc:
		_pista.text = config.pista_menu_tactil
		_boton_esc.text = config.boton_volver_tactil if volver.is_valid() else config.boton_salir_tactil
	else:
		_pista.text = config.pista_menu % (config.texto_volver if volver.is_valid() else config.texto_salir)
	for b in _botones:
		b.queue_free()
	_botones.clear()
	for i in opciones.size():
		_botones.append(_boton(opciones[i], i))
	_pintar_dinero()
	_ajustar()
	if not _botones.is_empty():
		var primero := 0
		for i in _botones.size():
			if not _botones[i].disabled:
				primero = i
				break
		_botones[primero].grab_focus.call_deferred()


func _boton(o: Dictionary, i: int) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_ALL
	b.disabled = not bool(o.get("habilitado", true))
	b.custom_minimum_size.y = 10
	var fila := HBoxContainer.new()
	fila.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fila.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fila.offset_left = 10
	fila.offset_right = -10
	fila.add_theme_constant_override("separation", 10)
	b.add_child(fila)
	if o.has("color"):
		var muestra := ColorRect.new()
		muestra.color = o["color"]
		muestra.mouse_filter = Control.MOUSE_FILTER_IGNORE
		muestra.name = "Muestra"
		fila.add_child(muestra)
	var texto := Label.new()
	texto.text = str(o.get("texto", ""))
	texto.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texto.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	texto.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if b.disabled:
		texto.add_theme_color_override("font_color", Color(0.5, 0.52, 0.56))
	fila.add_child(texto)
	var precio := int(o.get("precio", -1))
	if precio >= 0:
		var p := Label.new()
		p.text = "$%d" % precio if precio > 0 else "gratis"
		p.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_theme_color_override("font_color", config.color_precio if precio <= Progreso.valor("dinero") else config.color_caro)
		fila.add_child(p)
	b.pressed.connect(elegir.bind(i))
	b.focus_entered.connect(func() -> void:
		if o.has("detalle"):
			_detalle.text = str(o["detalle"]))
	b.mouse_entered.connect(b.grab_focus)
	_lista.add_child(b)
	return b


## Elige la opción i (también la usan las pruebas).
func elegir(i: int) -> void:
	if not _abierta or i < 0 or i >= _opciones.size() or not bool(_opciones[i].get("habilitado", true)):
		return
	var accion: Variant = _opciones[i].get("accion")
	if accion is Callable and (accion as Callable).is_valid():
		(accion as Callable).call()


## Texto chico bajo la lista ("¡Listo!", "No te alcanza"…).
func mensaje(texto: String, bueno := true) -> void:
	_mensaje.text = texto
	_mensaje.add_theme_color_override("font_color", config.color_precio if bueno else config.color_caro)
	_mensaje_t = 4.0


func cerrar() -> void:
	if not _abierta:
		return
	_abierta = false
	_pantalla.visible = false
	_mensaje.text = ""
	get_tree().paused = _pausa_previa
	Engine.time_scale = _escala_previa
	Input.mouse_mode = _mouse_previo
	cerrado.emit()


func esta_abierta() -> bool:
	return _abierta


func opciones() -> Array[Dictionary]:
	return _opciones


func _process(delta: float) -> void:
	if _mensaje_t > 0.0:
		_mensaje_t -= delta
		if _mensaje_t <= 0.0:
			_mensaje.text = ""


func _input(evento: InputEvent) -> void:
	if not _abierta:
		return
	if evento.is_action_pressed("ui_cancel") or (evento is InputEventJoypadButton and evento.pressed and evento.button_index == JOY_BUTTON_B):
		get_viewport().set_input_as_handled()
		atras()


## Lo de Esc: vuelve al menú anterior o cierra (también el botón del cel).
func atras() -> void:
	if not _abierta:
		return
	if _volver.is_valid():
		_volver.call()
	else:
		cerrar()


func _pintar_dinero() -> void:
	if _dinero:
		_dinero.text = "Traes $%d" % Progreso.valor("dinero")


func _ajustar() -> void:
	var tam := get_viewport().get_visible_rect().size
	var t := maxi(14, int(tam.y * config.letra))
	_titulo.add_theme_font_size_override("font_size", int(t * 1.4))
	for l in [_dinero, _detalle, _mensaje]:
		l.add_theme_font_size_override("font_size", t)
	_pista.add_theme_font_size_override("font_size", int(t * 0.75))
	if _boton_esc:
		_boton_esc.add_theme_font_size_override("font_size", t)
		_boton_esc.custom_minimum_size = Vector2(tam.x * 0.16, t * 1.9)
	_panel.custom_minimum_size.x = tam.x * 0.42
	_detalle.custom_minimum_size.x = tam.x * 0.38
	_scroll.custom_minimum_size.y = minf(_botones.size() * (t * 1.9 + 6), tam.y * config.alto_lista)
	for b in _botones:
		b.custom_minimum_size.y = t * 1.9
		for n in b.get_child(0).get_children():
			if n is Label:
				(n as Label).add_theme_font_size_override("font_size", t)
			elif n is ColorRect:
				(n as ColorRect).custom_minimum_size = Vector2(t * 1.2, t * 1.2)
				(n as ColorRect).size_flags_vertical = Control.SIZE_SHRINK_CENTER
