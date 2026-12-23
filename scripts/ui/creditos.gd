extends CanvasLayer
## Pestaña de Créditos: SOLO los créditos obligatorios por licencia
## (recursos/CREDITOS_JUEGO.md, leído al correr). En pantalla no hay aviso de
## fuentes de datos (decisión del autor): solo el botón «Créditos» abajo (para
## el celular), el botón del menú para comenzar y el de Opciones.
##   Se abre/cierra con la acción «creditos» (F1 / Select del control) o el botón;
##   también cierra con Esc (ui_cancel). Mientras está abierta el árbol se pausa
##   (este nodo procesa siempre) y el mouse queda libre.
## Prueba: godot res://escenas/Mundo.tscn -- --creditos  (abre la pantalla al iniciar)

@export var config: ConfigCreditos = preload("res://recursos/config_creditos.tres")

@onready var _aviso: HBoxContainer = $Aviso
@onready var _texto_aviso: Label = $Aviso/Texto
@onready var _boton: Button = $Aviso/Boton
@onready var _pantalla: Control = $Pantalla
@onready var _fondo: ColorRect = $Pantalla/Fondo
@onready var _panel: PanelContainer = $Pantalla/Panel
@onready var _titulo: Label = $Pantalla/Panel/Margen/Columna/Titulo
@onready var _texto: RichTextLabel = $Pantalla/Panel/Margen/Columna/Texto
@onready var _cerrar: Button = $Pantalla/Panel/Margen/Columna/Cerrar

var _mouse_previo := Input.MOUSE_MODE_VISIBLE
var _pausa_previa := false
var _capa_previa := 10
## Capa mientras está abierta: encima del título y del menú para comenzar.
const CAPA_ABIERTA := 30


func _ready() -> void:
	add_to_group("menu_pausa")
	process_mode = Node.PROCESS_MODE_ALWAYS
	_texto_aviso.text = config.texto_aviso
	_texto_aviso.visible = config.texto_aviso != ""
	_boton.text = config.texto_boton
	_titulo.text = config.titulo
	_cerrar.text = config.texto_cerrar
	_fondo.color = config.color_fondo
	var estilo := StyleBoxFlat.new()
	estilo.bg_color = config.color_panel
	estilo.set_corner_radius_all(8)
	_panel.add_theme_stylebox_override("panel", estilo)
	_texto_aviso.add_theme_color_override("font_color", config.color_aviso)
	_texto_aviso.add_theme_color_override("font_outline_color", config.color_contorno_aviso)
	_texto_aviso.add_theme_constant_override("outline_size", config.contorno_aviso_px)
	_texto.text = markdown_a_bbcode(_leer_creditos())
	_texto.meta_clicked.connect(func(meta: Variant) -> void: OS.shell_open(str(meta)))
	_boton.pressed.connect(abrir)
	_cerrar.pressed.connect(cerrar)
	_pantalla.visible = false
	get_viewport().size_changed.connect(_ajustar_tamanos)
	_ajustar_tamanos()
	_boton_en_opciones.call_deferred()
	if OS.get_cmdline_user_args().has("--creditos"):
		abrir.call_deferred()


## Botón «Créditos» en Opciones (menú de pausa).
func _boton_en_opciones() -> void:
	var opciones := get_parent().get_node_or_null("Opciones") if get_parent() else null
	if opciones and opciones.has_method("agregar_boton"):
		opciones.agregar_boton(config.texto_boton, func() -> void:
			opciones.cerrar()
			abrir())


func _input(evento: InputEvent) -> void:
	if evento.is_action_pressed("creditos"):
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
	_capa_previa = layer
	layer = CAPA_ABIERTA
	_pantalla.visible = true
	_aviso.visible = false
	_texto.scroll_to_line(0)
	_cerrar.grab_focus()


func cerrar() -> void:
	if not _pantalla.visible:
		return
	_pantalla.visible = false
	_aviso.visible = true
	layer = _capa_previa
	get_tree().paused = _pausa_previa
	Input.mouse_mode = _mouse_previo


func esta_abierta() -> bool:
	return _pantalla.visible


func _ajustar_tamanos() -> void:
	var alto := get_viewport().get_visible_rect().size.y
	var px := func(fraccion: float) -> int: return maxi(config.letra_minima_px, roundi(alto * fraccion))
	var letra_aviso: int = px.call(config.letra_aviso)
	_texto_aviso.add_theme_font_size_override("font_size", letra_aviso)
	_boton.add_theme_font_size_override("font_size", letra_aviso)
	var m := roundi(alto * config.margen_aviso)
	_aviso.offset_left = m
	_aviso.offset_bottom = -m
	var letra: int = px.call(config.letra_pantalla)
	_texto.add_theme_font_size_override("normal_font_size", letra)
	_texto.add_theme_font_size_override("bold_font_size", letra)
	_texto.add_theme_font_size_override("mono_font_size", letra)
	_cerrar.add_theme_font_size_override("font_size", letra)
	_titulo.add_theme_font_size_override("font_size", px.call(config.letra_titulo))
	var mp := roundi(alto * config.margen_pantalla)
	_panel.offset_left = mp
	_panel.offset_top = mp
	_panel.offset_right = -mp
	_panel.offset_bottom = -mp
	var margen := $Pantalla/Panel/Margen as MarginContainer
	for lado in ["left", "top", "right", "bottom"]:
		margen.add_theme_constant_override("margin_" + lado, roundi(mp * 0.5))


func _leer_creditos() -> String:
	var archivo := FileAccess.open(config.ruta_creditos, FileAccess.READ)
	if archivo == null:
		push_warning("Créditos: no se pudo leer %s (¿falta en el filtro de exportación?)" % config.ruta_creditos)
		return config.texto_respaldo
	return archivo.get_as_text()


## Convierte el Markdown sencillo de CREDITOS.md a BBCode de RichTextLabel:
## encabezados, tablas (una entrada por fila), enlaces, **negritas** y `código`.
static func markdown_a_bbcode(md: String) -> String:
	var enlace := RegEx.create_from_string("\\[([^\\]]+)\\]\\(([^)]+)\\)")
	var negrita := RegEx.create_from_string("\\*\\*(.+?)\\*\\*")
	var codigo := RegEx.create_from_string("`([^`]+)`")
	var url_suelta := RegEx.create_from_string("(?<![=\\]])(https?://[^\\s)\\[]+)")
	var salida := PackedStringArray()
	var encabezado_tabla := true
	for linea_cruda in md.split("\n"):
		var linea := linea_cruda.strip_edges()
		# Enlaces: se deja el texto; si apunta a internet queda clicable.
		var partes := ""
		var desde := 0
		for e in enlace.search_all(linea):
			partes += _escapar(linea.substr(desde, e.get_start() - desde))
			var destino := e.get_string(2)
			if destino.begins_with("http"):
				partes += "[url=%s]%s[/url]" % [destino, _escapar(e.get_string(1))]
			else:
				partes += _escapar(e.get_string(1))
			desde = e.get_end()
		linea = partes + _escapar(linea.substr(desde))
		linea = url_suelta.sub(linea, "[url]$1[/url]", true)
		linea = negrita.sub(linea, "[b]$1[/b]", true)
		linea = codigo.sub(linea, "[code]$1[/code]", true)
		if linea.begins_with("|"):
			var celdas := PackedStringArray()
			for c in linea.trim_prefix("|").trim_suffix("|").split("|"):
				celdas.append(c.strip_edges())
			if celdas.size() > 0 and celdas[0].replace("-", "").replace(":", "") == "":
				continue  # renglón separador |---|---|
			if encabezado_tabla:
				encabezado_tabla = false
				continue  # «Asset | Fuente | Licencia» no aporta en la lista
			var resto := PackedStringArray()
			for c in celdas.slice(1):
				if c != "" and c != "—":
					resto.append(c)
			salida.append("• [b]%s[/b]" % celdas[0])
			if not resto.is_empty():
				salida.append("    [color=#b8c0cc]%s[/color]" % " · ".join(resto))
			continue
		encabezado_tabla = true
		if linea.begins_with("#"):
			var titulo := linea.lstrip("#").strip_edges()
			salida.append("[b]%s[/b]" % titulo)
		else:
			salida.append(linea)
	# El título principal ya lo pone la pantalla.
	if not salida.is_empty() and salida[0].begins_with("[b]"):
		salida.remove_at(0)
	return "\n".join(salida).strip_edges()


static func _escapar(texto: String) -> String:
	return texto.replace("[", "[lb]")
