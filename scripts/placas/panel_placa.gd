class_name PanelPlaca
extends CanvasLayer
## Panel con el texto de una placa (lo abre Placas). Estilo de placa de
## bronce: fondo oscuro, marco dorado, título en mayúsculas. Se cierra con E
## (o el botón de acción del cel), tocándolo, o alejándose.

signal cerrar_pedido

var config: ConfigPlacas

var _caja: PanelContainer
var _titulo: Label
var _subtitulo: Label
var _texto: Label
var _pie: Label


func _ready() -> void:
	layer = 8
	_caja = PanelContainer.new()
	var estilo := StyleBoxFlat.new()
	estilo.bg_color = config.color_fondo
	estilo.border_color = config.color_borde
	estilo.set_border_width_all(4)
	estilo.set_corner_radius_all(6)
	estilo.content_margin_left = 26
	estilo.content_margin_right = 26
	estilo.content_margin_top = 18
	estilo.content_margin_bottom = 16
	estilo.shadow_color = Color(0, 0, 0, 0.5)
	estilo.shadow_size = 8
	_caja.add_theme_stylebox_override("panel", estilo)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	_titulo = _label(config.color_titulo, HORIZONTAL_ALIGNMENT_CENTER)
	_subtitulo = _label(config.color_titulo.darkened(0.15), HORIZONTAL_ALIGNMENT_CENTER)
	var raya := ColorRect.new()
	raya.color = config.color_borde
	raya.custom_minimum_size = Vector2(0, 2)
	_texto = _label(config.color_texto, HORIZONTAL_ALIGNMENT_LEFT)
	_pie = _label(config.color_borde, HORIZONTAL_ALIGNMENT_RIGHT)
	for n: Control in [_titulo, _subtitulo, raya, _texto, _pie]:
		col.add_child(n)
	_caja.add_child(col)
	_caja.mouse_filter = Control.MOUSE_FILTER_STOP
	_caja.gui_input.connect(func(e: InputEvent) -> void:
		if (e is InputEventMouseButton and e.pressed) or (e is InputEventScreenTouch and e.pressed):
			cerrar_pedido.emit()
	)
	add_child(_caja)
	visible = false
	get_viewport().size_changed.connect(_ajustar)


func _label(color: Color, al: HorizontalAlignment) -> Label:
	var l := Label.new()
	l.add_theme_color_override("font_color", color)
	l.horizontal_alignment = al
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func mostrar(datos: Dictionary) -> void:
	_titulo.text = str(datos.get("titulo", "")).to_upper()
	_subtitulo.text = str(datos.get("subtitulo", ""))
	_subtitulo.visible = not _subtitulo.text.is_empty()
	_texto.text = str(datos.get("texto", ""))
	_pie.text = "%s · cerrar" % AvisoAccion.tecla_de(Placas.ACCION)
	visible = true
	_ajustar()
	_ajustar.call_deferred()  # el alto de los textos con salto de línea sale al siguiente cuadro


func ocultar() -> void:
	visible = false


## Texto que se ve (para pruebas).
func texto_visible() -> String:
	return "%s | %s | %s" % [_titulo.text, _subtitulo.text, _texto.text] if visible else ""


func _ajustar() -> void:
	if not visible:
		return
	var tam := get_viewport().get_visible_rect().size
	var base := maxi(15, int(tam.y * 0.026))
	_titulo.add_theme_font_size_override("font_size", int(base * 1.35))
	_subtitulo.add_theme_font_size_override("font_size", base)
	_texto.add_theme_font_size_override("font_size", base)
	_pie.add_theme_font_size_override("font_size", int(base * 0.8))
	var ancho := minf(tam.x * config.ancho_frac, config.ancho_max_px)
	ancho = maxf(ancho, minf(tam.x - 24.0, 320.0))
	for l: Label in [_titulo, _subtitulo, _texto, _pie]:
		l.custom_minimum_size.x = ancho - 52.0
	_caja.custom_minimum_size = Vector2(ancho, 0)
	_caja.reset_size()
	_caja.position = Vector2((tam.x - _caja.size.x) * 0.5, maxf(12.0, tam.y * 0.42 - _caja.size.y * 0.5))
