extends CanvasLayer
## Menú chico de opciones: calidad / distancia de vista (Baja, Media, Alta).
## Se abre/cierra con la acción «opciones» (tecla O / Start del control) o con el
## botón «Opciones» que se pone junto al de Créditos; Esc también cierra.
## Mientras está abierto el juego se pausa (como la pantalla de créditos).
## Elegir una calidad la aplica al instante y la guarda (scripts/vista/vista.gd).
## Volumen general, de efectos y de la radio: sliders que mueven los autoloads
## Sonido y Radio (cada uno guarda lo suyo).
## «Modo de juego»: los modos del autoload Modo (recursos/modos/); los que no
## están listos salen deshabilitados con su leyenda («Próximamente»).

@export var config: ConfigOpciones = preload("res://recursos/config_opciones.tres")
## Contenedor del aviso de créditos: ahí se agrega el botón «Opciones».
@export var ruta_aviso: NodePath
@export var ruta_vista: NodePath

@onready var _pantalla: Control = $Pantalla
@onready var _fondo: ColorRect = $Pantalla/Fondo
@onready var _panel: PanelContainer = $Pantalla/Centro/Panel
@onready var _margen: MarginContainer = $Pantalla/Centro/Panel/Margen
@onready var _titulo: Label = $Pantalla/Centro/Panel/Margen/Columna/Titulo
@onready var _calidad: Label = $Pantalla/Centro/Panel/Margen/Columna/Calidad
@onready var _fila: HBoxContainer = $Pantalla/Centro/Panel/Margen/Columna/Presets
@onready var _detalle: Label = $Pantalla/Centro/Panel/Margen/Columna/Detalle
@onready var _cerrar: Button = $Pantalla/Centro/Panel/Margen/Columna/Cerrar

var _vista: Vista
var _boton: Button
var _botones := {}   # nombre del preset -> Button
var _mouse_previo := Input.MOUSE_MODE_VISIBLE
var _pausa_previa := false
var _etiquetas_volumen: Array[Label] = []
var _sliders := {}   # "general" / "efectos" / "radio" -> HSlider
var _botones_modo: Array[Button] = []
var _scroll: ScrollContainer   # envuelve el contenido: en el cel no cabe a lo alto


func _ready() -> void:
	add_to_group("menu_pausa")
	process_mode = Node.PROCESS_MODE_ALWAYS
	_vista = get_node_or_null(ruta_vista) as Vista
	_titulo.text = config.titulo
	_calidad.text = config.texto_calidad
	_cerrar.text = config.texto_cerrar
	_fondo.color = config.color_fondo
	var estilo := StyleBoxFlat.new()
	estilo.bg_color = config.color_panel
	estilo.set_corner_radius_all(8)
	_panel.add_theme_stylebox_override("panel", estilo)
	_detalle.add_theme_color_override("font_color", config.color_detalle)
	_cerrar.pressed.connect(cerrar)
	_scroll = ScrollContainer.new()
	_scroll.name = "Recorrer"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	_margen.reparent(_scroll, false)
	_panel.add_child(_scroll)

	# Botón chico siempre visible, junto al de Créditos (para el celular).
	_boton = Button.new()
	_boton.name = "BotonOpciones"
	_boton.text = config.texto_boton
	_boton.focus_mode = Control.FOCUS_NONE
	_boton.pressed.connect(abrir)
	var aviso := get_node_or_null(ruta_aviso)
	if aviso:
		aviso.add_child.call_deferred(_boton)
	else:
		_pantalla.get_parent().add_child.call_deferred(_boton)

	var grupo := ButtonGroup.new()
	if _vista:
		for p in _vista.presets:
			var b := Button.new()
			b.text = p.etiqueta
			b.toggle_mode = true
			_estilos(b)
			b.button_group = grupo
			b.pressed.connect(_elegir.bind(p.nombre))
			_fila.add_child(b)
			_botones[p.nombre] = b
		_vista.preset_cambiado.connect(_mostrar)
		if _vista.actual:
			_mostrar(_vista.actual)
	_armar_modos()
	_armar_volumen()
	_pantalla.visible = false
	get_viewport().size_changed.connect(_ajustar_tamanos)
	_ajustar_tamanos()


func _input(evento: InputEvent) -> void:
	if evento.is_action_pressed("opciones"):
		if _pantalla.visible:
			cerrar()
		else:
			abrir()
		get_viewport().set_input_as_handled()
	elif _pantalla.visible and evento.is_action_pressed("ui_cancel"):
		cerrar()
		get_viewport().set_input_as_handled()


func abrir() -> void:
	if _pantalla.visible:
		return
	# Solo un menú de pausa a la vez: cerrar el otro primero (si no, cada uno
	# guardaba la pausa del otro y el juego quedaba pausado sin menú).
	for otro in get_tree().get_nodes_in_group("menu_pausa"):
		if otro != self and otro.esta_abierta():
			otro.cerrar()
	_mouse_previo = Input.mouse_mode
	_pausa_previa = get_tree().paused
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true
	_pantalla.visible = true
	_boton.visible = false
	_scroll.scroll_vertical = 0
	_ajustar_alto.call_deferred()
	if _vista and _vista.actual and _botones.has(_vista.actual.nombre):
		(_botones[_vista.actual.nombre] as Button).grab_focus()
	else:
		_cerrar.grab_focus()


func cerrar() -> void:
	if not _pantalla.visible:
		return
	_pantalla.visible = false
	_boton.visible = true
	get_tree().paused = _pausa_previa
	Input.mouse_mode = _mouse_previo


func esta_abierta() -> bool:
	return _pantalla.visible


func _elegir(nombre: String) -> void:
	_vista.aplicar_preset(nombre)


func _mostrar(p: ConfigVista) -> void:
	if _botones.has(p.nombre):
		(_botones[p.nombre] as Button).set_pressed_no_signal(true)
	var lado := p.radio_carga_cuadros * 2 + 1
	var sil := config.texto_sin_silueta
	if p.silueta:
		sil = "%s km" % String.num(p.silueta_radio_m / 1000.0, 1)
	_detalle.text = config.formato_detalle % [lado, lado, int(p.niebla_inicio_m),
		config.texto_si if p.sombras else config.texto_no, sil]


## Sección de volumen (antes de «Cerrar»), solo si existe el autoload Sonido.
func _armar_volumen() -> void:
	var sonido := get_node_or_null("/root/Sonido")
	if sonido == null:
		return
	var columna := _cerrar.get_parent()
	var titulo := Label.new()
	titulo.text = config.texto_volumen
	columna.add_child(titulo)
	columna.move_child(titulo, _cerrar.get_index())
	_etiquetas_volumen.append(titulo)
	var radio := get_node_or_null("/root/Radio")
	var claves := ["general", "efectos"]
	if radio:
		claves.append("radio")
	var textos := {"general": config.texto_volumen_general, "efectos": config.texto_volumen_efectos,
		"radio": config.texto_volumen_radio}
	for clave in claves:
		var fila := HBoxContainer.new()
		var nombre := Label.new()
		nombre.text = textos[clave]
		nombre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nombre.size_flags_stretch_ratio = 0.35
		var slider := HSlider.new()
		slider.min_value = 0.0
		slider.max_value = 1.0
		slider.step = 0.05
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if clave == "radio":
			slider.value = radio.volumen
			slider.value_changed.connect(radio.poner_volumen)
		else:
			slider.value = sonido.volumen_general if clave == "general" else sonido.volumen_efectos
			slider.value_changed.connect(_cambiar_volumen.unbind(1))
		fila.add_child(nombre)
		fila.add_child(slider)
		columna.add_child(fila)
		columna.move_child(fila, _cerrar.get_index())
		_etiquetas_volumen.append(nombre)
		_sliders[clave] = slider


## Sección «Modo de juego» (antes del volumen), solo si existe el autoload Modo.
func _armar_modos() -> void:
	var modo := get_node_or_null("/root/Modo")
	if modo == null:
		return
	var columna := _cerrar.get_parent()
	var titulo := Label.new()
	titulo.name = "TituloModo"
	titulo.text = config.texto_modo
	columna.add_child(titulo)
	columna.move_child(titulo, _cerrar.get_index())
	_etiquetas_volumen.append(titulo)
	var fila := HBoxContainer.new()
	fila.name = "Modos"
	fila.alignment = BoxContainer.ALIGNMENT_CENTER
	fila.add_theme_constant_override("separation", 10)
	columna.add_child(fila)
	columna.move_child(fila, _cerrar.get_index())
	var grupo := ButtonGroup.new()
	for m: ConfigModo in modo.modos():
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = grupo
		_estilos(b)
		if modo.se_puede(m):
			b.text = m.nombre
			b.set_pressed_no_signal(m == modo.actual)
			b.pressed.connect(func() -> void: modo.elegir(m.id))
		else:
			b.text = config.formato_modo_no_disponible % [m.nombre, modo.leyenda(m)]
			b.disabled = true
			var caja := StyleBoxFlat.new()
			caja.bg_color = config.color_boton_deshabilitado
			caja.set_corner_radius_all(6)
			caja.set_content_margin_all(8)
			b.add_theme_stylebox_override("disabled", caja)
			b.add_theme_color_override("font_disabled_color", config.color_texto_deshabilitado)
		b.tooltip_text = m.descripcion
		fila.add_child(b)
		_botones_modo.append(b)


## Agrega un botón arriba de «Cerrar» (lo usa el modo dios de la versión
## privada; en la pública no existe y no se agrega nada).
func agregar_boton(texto: String, accion: Callable) -> Button:
	var b := Button.new()
	b.text = texto
	_estilos(b)
	b.pressed.connect(accion)
	var columna := _cerrar.get_parent()
	columna.add_child(b)
	columna.move_child(b, _cerrar.get_index())
	b.add_theme_font_size_override("font_size", _cerrar.get_theme_font_size("font_size"))
	_ajustar_alto.call_deferred()
	return b


func _cambiar_volumen() -> void:
	var sonido := get_node_or_null("/root/Sonido")
	if sonido:
		sonido.poner_volumen((_sliders["general"] as HSlider).value, (_sliders["efectos"] as HSlider).value)


func _estilos(b: Button) -> void:
	var caja := func(color: Color, borde: Color) -> StyleBoxFlat:
		var e := StyleBoxFlat.new()
		e.bg_color = color
		e.set_corner_radius_all(6)
		e.set_content_margin_all(8)
		if borde.a > 0.0:
			e.draw_center = false
			e.border_color = borde
			e.set_border_width_all(3)
		return e
	b.add_theme_stylebox_override("normal", caja.call(config.color_boton, Color(0, 0, 0, 0)))
	b.add_theme_stylebox_override("hover", caja.call(config.color_boton_hover, Color(0, 0, 0, 0)))
	b.add_theme_stylebox_override("pressed", caja.call(config.color_seleccion, Color(0, 0, 0, 0)))
	b.add_theme_stylebox_override("hover_pressed", caja.call(config.color_seleccion, Color(0, 0, 0, 0)))
	b.add_theme_stylebox_override("focus", caja.call(Color(0, 0, 0, 0), config.color_foco))


func _ajustar_tamanos() -> void:
	var tam := get_viewport().get_visible_rect().size
	var px := func(fraccion: float) -> int: return maxi(config.letra_minima_px, roundi(tam.y * fraccion))
	var letra: int = px.call(config.letra)
	_titulo.add_theme_font_size_override("font_size", px.call(config.letra_titulo))
	_calidad.add_theme_font_size_override("font_size", letra)
	_cerrar.add_theme_font_size_override("font_size", letra)
	_detalle.add_theme_font_size_override("font_size", px.call(config.letra_detalle))
	for e in _etiquetas_volumen:
		e.add_theme_font_size_override("font_size", letra)
	for sl in _sliders.values():
		(sl as HSlider).custom_minimum_size.y = letra
	for b in _botones_modo:
		b.add_theme_font_size_override("font_size", px.call(config.letra_detalle))
		b.custom_minimum_size = Vector2(0, letra * 2)
	for b in _botones.values():
		(b as Button).add_theme_font_size_override("font_size", letra)
		(b as Button).custom_minimum_size = Vector2(letra * 5, letra * 2)
	_panel.custom_minimum_size.x = tam.x * config.ancho_panel
	var m := roundi(tam.y * config.margen)
	for lado in ["left", "top", "right", "bottom"]:
		_margen.add_theme_constant_override("margin_" + lado, m)
	_boton.add_theme_font_size_override("font_size", px.call(config.letra_detalle))
	_igualar_boton.call_deferred()
	_ajustar_alto.call_deferred()


## El panel crece con su contenido hasta `alto_max_panel`; lo demás se recorre.
func _ajustar_alto() -> void:
	var tam := get_viewport().get_visible_rect().size
	var alto := _margen.get_combined_minimum_size().y
	_scroll.custom_minimum_size.y = minf(alto, tam.y * config.alto_max_panel)


## El botón chico usa la misma letra que el de Créditos (la ajusta creditos.gd).
func _igualar_boton() -> void:
	var padre := _boton.get_parent()
	var otro := padre.get_node_or_null("Boton") as Button if padre else null
	if otro:
		_boton.add_theme_font_size_override("font_size", otro.get_theme_font_size("font_size"))
