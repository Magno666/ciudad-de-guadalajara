class_name MenuDlc
extends Control
## Menú para comenzar: después de la pantalla de título (scripts/ui/titulo.gd),
## una tarjeta por cada modo de ConfigMenuDlc.modos, con su prefijo:
##   Ciudad de Guadalajara: Historias Tapatías / Modo libre /
##   Guerrilla Urbana (próximamente) / Apocalipsis Zombie (próximamente)
## Teclado (flechas + Enter), control (cruceta + A), mouse y toque. Los que no
## se pueden jugar (próximamente, o privados en la versión pública con la
## feature "publico") salen grises con candado y no se pueden elegir. Al elegir emite `elegido(modo)`; quien lo abrió decide qué hacer.
## Parámetros: recursos/ui/config_menu_dlc.tres (ConfigMenuDlc).

signal elegido(modo: ConfigModo)

@export var config: ConfigMenuDlc = preload("res://recursos/ui/config_menu_dlc.tres")

var _titulo: Label
var _ayuda: Label
var _fila: GridContainer
var _tarjetas: Array[Button] = []
var _etiquetas := []  ## [Label, fracción de letra]
var _listo := false
var _boton_creditos: Button


## Candado dibujado (las fuentes del juego no traen emoji).
class Candado:
	extends Control
	var color := Color.WHITE

	func _draw() -> void:
		var s := size
		var cuerpo := Rect2(s.x * 0.18, s.y * 0.45, s.x * 0.64, s.y * 0.5)
		var r := s.x * 0.22
		draw_arc(Vector2(s.x * 0.5, s.y * 0.45), r, PI, TAU, 16, color, maxf(2.0, s.x * 0.1), true)
		draw_rect(cuerpo, color)
		draw_circle(Vector2(s.x * 0.5, s.y * 0.66), s.x * 0.07, Color(0, 0, 0, 0.6))


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var velo := ColorRect.new()
	velo.color = config.velo
	velo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	velo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(velo)
	var columna := VBoxContainer.new()
	columna.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	columna.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(columna)
	_titulo = _label(config.titulo, config.letra_titulo, config.color_encabezado)
	columna.add_child(_titulo)
	var centro := CenterContainer.new()
	columna.add_child(centro)
	_fila = GridContainer.new()
	_fila.columns = maxi(1, config.columnas)
	centro.add_child(_fila)
	var modo := get_node_or_null("/root/Modo")
	var primero: Button = null
	if modo:
		for id in config.modos:
			var m: ConfigModo = modo.buscar(id)
			if m == null:
				push_warning("MenuDlc: no hay modo «%s»" % id)
				continue
			var b := _tarjeta(m, modo)
			_fila.add_child(b)
			_tarjetas.append(b)
			if not b.disabled and (primero == null or m == modo.actual):
				primero = b
	_boton_creditos = _boton_chico(config.texto_creditos)
	_boton_creditos.pressed.connect(_abrir_creditos)
	var fila_creditos := CenterContainer.new()
	fila_creditos.add_child(_boton_creditos)
	columna.add_child(fila_creditos)
	_ayuda = _label(config.ayuda_tactil if PerfilCelular.tactil() else config.ayuda, config.letra_ayuda, config.color_texto)
	_ayuda.modulate.a = 0.8
	columna.add_child(_ayuda)
	get_viewport().size_changed.connect(_ajustar)
	_ajustar()
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, config.segundos_entrada)
	if primero:
		primero.grab_focus.call_deferred()
	# Que la tecla que abrió el menú no elija de una vez.
	await get_tree().create_timer(0.15, true, false, true).timeout
	_listo = true


func _tarjeta(m: ConfigModo, modo: Node) -> Button:
	var b := Button.new()
	b.name = "Tarjeta_" + m.id
	b.focus_mode = Control.FOCUS_ALL
	b.disabled = not modo.se_puede(m)
	b.tooltip_text = m.descripcion
	var caja := func(fondo: Color, borde: Color, ancho: int) -> StyleBoxFlat:
		var e := StyleBoxFlat.new()
		e.bg_color = fondo
		e.set_corner_radius_all(config.radio_esquinas)
		e.set_content_margin_all(18)
		e.border_color = borde
		e.set_border_width_all(ancho)
		return e
	var tenue := Color(m.color_menu, 0.35)
	b.add_theme_stylebox_override("normal", caja.call(config.color_tarjeta, tenue, 2))
	b.add_theme_stylebox_override("hover", caja.call(config.color_tarjeta_hover, m.color_menu, 3))
	b.add_theme_stylebox_override("pressed", caja.call(config.color_tarjeta_hover, m.color_menu, config.borde_foco))
	b.add_theme_stylebox_override("focus", caja.call(Color(0, 0, 0, 0), m.color_menu, config.borde_foco))
	b.add_theme_stylebox_override("disabled", caja.call(config.color_bloqueada, Color(0.3, 0.3, 0.32), 2))
	var dentro := VBoxContainer.new()
	dentro.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 20)
	dentro.alignment = BoxContainer.ALIGNMENT_CENTER
	dentro.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(dentro)
	var color := config.color_texto_bloqueado if b.disabled else m.color_menu
	if m.etiqueta_menu != "":
		dentro.add_child(_label(m.etiqueta_menu.to_upper(), config.letra_etiqueta, color))
	if config.prefijo != "":
		dentro.add_child(_label(config.prefijo.strip_edges(), config.letra_prefijo,
			config.color_texto_bloqueado if b.disabled else config.color_texto))
	var nombre := _label(m.nombre, config.letra_nombre, config.color_texto_bloqueado if b.disabled else config.color_titulo)
	dentro.add_child(nombre)
	var desc := _label(m.descripcion, config.letra_descripcion, config.color_texto_bloqueado if b.disabled else config.color_texto)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dentro.add_child(desc)
	if b.disabled:
		var fila := HBoxContainer.new()
		fila.alignment = BoxContainer.ALIGNMENT_CENTER
		fila.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var candado := Candado.new()
		candado.name = "Candado"
		candado.color = config.color_texto_bloqueado
		candado.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fila.add_child(candado)
		var ley: String = modo.leyenda(m)
		fila.add_child(_label(ley.to_upper() if config.leyenda_mayusculas else ley, config.letra_descripcion, config.color_texto_bloqueado))
		dentro.add_child(fila)
	elif m == modo.actual and config.modos.size() > 1:
		var ultimo := _label(config.texto_ultimo, config.letra_ayuda, config.color_texto)
		ultimo.modulate.a = 0.65
		dentro.add_child(ultimo)
	b.pressed.connect(func() -> void:
		if _listo:
			elegido.emit(m))
	return b


func _label(texto: String, letra: float, color: Color) -> Label:
	var l := Label.new()
	l.text = texto
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", config.color_contorno)
	_etiquetas.append([l, letra])
	return l


func _ajustar() -> void:
	var alto := get_viewport().get_visible_rect().size.y
	var ancho_ventana := get_viewport().get_visible_rect().size.x
	for par in _etiquetas:
		var l: Control = par[0]
		if not is_instance_valid(l):
			continue
		var t := maxi(config.letra_minima_px, int(alto * float(par[1])))
		l.add_theme_font_size_override("font_size", t)
		l.add_theme_constant_override("outline_size", maxi(2, t / 6))
	var sep := int(alto * config.separacion)
	_fila.add_theme_constant_override("h_separation", sep)
	_fila.add_theme_constant_override("v_separation", sep)
	# Que quepan las tarjetas a lo ancho (ventanas angostas / celular vertical).
	var n := clampi(_tarjetas.size(), 1, _fila.columns)
	var ancho := minf(alto * config.ancho_tarjeta, (ancho_ventana * 0.92 - sep * (n - 1)) / n)
	for b in _tarjetas:
		b.custom_minimum_size = Vector2(ancho, alto * config.alto_tarjeta)
		for hijo in b.find_children("Candado", "", true, false):
			(hijo as Control).custom_minimum_size = Vector2.ONE * maxf(14.0, alto * config.letra_descripcion * 1.1)
	(_titulo.get_parent() as VBoxContainer).add_theme_constant_override("separation", int(alto * 0.04))


func _boton_chico(texto: String) -> Button:
	var b := Button.new()
	b.text = texto
	b.focus_mode = Control.FOCUS_ALL
	var caja := func(fondo: Color, borde: Color) -> StyleBoxFlat:
		var e := StyleBoxFlat.new()
		e.bg_color = fondo
		e.set_corner_radius_all(8)
		e.content_margin_left = 22
		e.content_margin_right = 22
		e.content_margin_top = 6
		e.content_margin_bottom = 6
		e.border_color = borde
		e.set_border_width_all(2)
		return e
	b.add_theme_stylebox_override("normal", caja.call(config.color_tarjeta, Color(config.color_texto, 0.3)))
	b.add_theme_stylebox_override("hover", caja.call(config.color_tarjeta_hover, config.color_encabezado))
	b.add_theme_stylebox_override("pressed", caja.call(config.color_tarjeta_hover, config.color_encabezado))
	b.add_theme_stylebox_override("focus", caja.call(Color(0, 0, 0, 0), config.color_encabezado))
	b.add_theme_color_override("font_color", config.color_texto)
	_etiquetas.append([b, config.letra_ayuda * 1.15])
	return b


## La pestaña de Créditos (escenas/ui/Creditos.tscn, en Mundo) encima del menú.
func abrir_creditos() -> bool:
	for n in get_tree().get_nodes_in_group("menu_pausa"):
		if n.name == "Creditos" and n.has_method("abrir"):
			n.abrir()
			return true
	return false


func _abrir_creditos() -> void:
	if not _listo or not abrir_creditos():
		return
	var cred: Node = null
	for n in get_tree().get_nodes_in_group("menu_pausa"):
		if n.name == "Creditos":
			cred = n
	while cred and is_instance_valid(cred) and cred.esta_abierta():
		await get_tree().process_frame
	if is_instance_valid(_boton_creditos):
		_boton_creditos.grab_focus()


## Para pruebas: elige como si se hubiera picado la tarjeta.
func elegir_id(id: String) -> bool:
	for b in _tarjetas:
		if b.name == "Tarjeta_" + id and not b.disabled:
			_listo = true
			b.pressed.emit()
			return true
	return false
