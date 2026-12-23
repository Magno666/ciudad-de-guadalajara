extends CanvasLayer
## Pantalla de título (recursos/ui/titulo.png, arte propio): sale al abrir el
## juego, con el mundo ya cargado y en pausa detrás; cualquier tecla, clic o
## botón del control abre el MENÚ PARA COMENZAR (scripts/ui/menu_dlc.gd: los
## DLC Historias Tapatías / Modo libre). Si eliges el modo que
## ya está cargado se quita con un fundido; si no, Modo.elegir recarga el mundo
## con el otro (y ya no vuelve a salir el título).
## Sin menú si el DLC vino por la URL (?dlc=) o por --dlc=: la tecla solo quita el título.
## No sale en las pruebas (cuando hay argumentos después de `--`), salvo con:
##   --titulo                    mostrarla igual
##   --titulo-captura=/ruta.png  mostrarla, tomar foto y cerrar el juego
##   --menu-captura=/ruta.png    abrir el menú, tomar foto y cerrar el juego
##   --titulo --menu-elegir=historias  abrir el menú y elegir ese DLC (prueba del flujo)

@export var imagen: Texture2D = preload("res://recursos/ui/titulo.png")
@export var texto := "Presiona cualquier tecla"
@export var segundos_fundido := 0.6
@export var letra := 0.04   ## fracción del alto de la ventana
## Opacidad del arte del título detrás del menú de DLC (con 1.0 el letrero grande
## «GUADALAJARA» se encima con las tarjetas y no se leen).
@export_range(0.0, 1.0) var fondo_con_menu := 0.12

var _fondo: TextureRect
var _aviso: Label
var _pausamos := false
var _saliendo := false
var _menu: MenuDlc
var _t := 0.0


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args := OS.get_cmdline_user_args()
	var captura := ""
	var captura_menu := ""
	for a in args:
		if a.begins_with("--titulo-captura="):
			captura = a.trim_prefix("--titulo-captura=")
		elif a.begins_with("--menu-captura="):
			captura_menu = a.trim_prefix("--menu-captura=")
	var modo := get_node_or_null("/root/Modo")
	if modo and modo.comenzado:  # se recargó el mundo con el DLC elegido
		queue_free()
		return
	if not args.is_empty() and not args.has("--titulo") and captura.is_empty() and captura_menu.is_empty():
		queue_free()
		return
	var negro := ColorRect.new()
	negro.color = Color(0.15, 0.16, 0.22)
	negro.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(negro)
	_fondo = TextureRect.new()
	_fondo.texture = imagen
	_fondo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_fondo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_fondo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	negro.add_child(_fondo)
	_aviso = Label.new()
	_aviso.text = texto
	_aviso.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_aviso.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_aviso.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_aviso.add_theme_color_override("font_color", Color(0.99, 0.95, 0.85))
	_aviso.add_theme_color_override("font_outline_color", Color(0.1, 0.1, 0.14))
	negro.add_child(_aviso)
	get_viewport().size_changed.connect(_ajustar)
	_ajustar()
	if not get_tree().paused:
		get_tree().paused = true
		_pausamos = true
	for a in args:
		if a.begins_with("--menu-elegir="):
			await get_tree().create_timer(1.0, true, false, true).timeout
			_abrir_menu()
			await get_tree().create_timer(1.0, true, false, true).timeout
			print("titulo: menú elige %s → %s" % [a.trim_prefix("--menu-elegir="), _menu.elegir_id(modo.buscar(a.trim_prefix("--menu-elegir=")).id)])
	if not captura.is_empty() or not captura_menu.is_empty():
		await get_tree().create_timer(1.5, true, false, true).timeout
		if not captura_menu.is_empty():
			_abrir_menu()
			await get_tree().create_timer(2.5, true, false, true).timeout
		await RenderingServer.frame_post_draw
		var ruta := captura_menu if captura.is_empty() else captura
		DirAccess.make_dir_recursive_absolute(ruta.get_base_dir())  # p. ej. /tmp/salida/… en la web
		get_viewport().get_texture().get_image().save_png(ruta)
		print("titulo: captura en %s" % ruta)
		if OS.has_feature("web"):
			# el SubidorPruebas la sube cuando la ve igual en dos vueltas (cada 2 s)
			await get_tree().create_timer(5.0, true, false, true).timeout
		get_tree().quit()


func _ajustar() -> void:
	var alto := get_viewport().get_visible_rect().size.y
	var t := maxi(14, int(alto * letra))
	_aviso.add_theme_font_size_override("font_size", t)
	_aviso.add_theme_constant_override("outline_size", maxi(3, t / 5))
	_aviso.offset_bottom = -alto * 0.07


func _process(delta: float) -> void:
	_t += delta
	if _aviso and not _saliendo:
		_aviso.modulate.a = 0.55 + 0.45 * absf(sin(_t * 2.5))


func _input(evento: InputEvent) -> void:
	if _saliendo or _menu:
		return
	var vale: bool = (evento is InputEventKey and evento.pressed and not evento.echo) \
			or (evento is InputEventMouseButton and evento.pressed) \
			or (evento is InputEventJoypadButton and evento.pressed) \
			or (evento is InputEventScreenTouch and evento.pressed)
	if not vale:
		return
	get_viewport().set_input_as_handled()
	var modo := get_node_or_null("/root/Modo")
	if modo and not modo.elegido_fuera and modo.modos_menu().size() > 1:
		_abrir_menu()
	else:
		_quitar()


func _abrir_menu() -> void:
	if _menu:
		return
	_aviso.visible = false
	_menu = MenuDlc.new()
	_menu.name = "MenuDlc"
	_fondo.self_modulate.a = fondo_con_menu
	add_child(_menu)
	_menu.elegido.connect(_al_elegir)


func _al_elegir(m: ConfigModo) -> void:
	var modo := get_node_or_null("/root/Modo")
	if modo == null or _saliendo:
		return
	if m == modo.actual:
		modo.comenzado = true
		_quitar()
		return
	_saliendo = true
	modo.elegir(m.id)  # recarga el mundo con el otro DLC


func _quitar() -> void:
	_saliendo = true
	var modo := get_node_or_null("/root/Modo")
	if modo:
		modo.comenzado = true
	if _pausamos:
		get_tree().paused = false
	var tw := create_tween()
	for h in get_children():
		tw.parallel().tween_property(h, "modulate:a", 0.0, segundos_fundido)
	tw.tween_callback(queue_free)
