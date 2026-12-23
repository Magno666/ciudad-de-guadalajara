class_name DialogoMision
extends CanvasLayer
## Cuadro de diálogo abajo al centro: nombre de quien habla y el texto, que va
## saliendo letra por letra. avanzar(): completa la línea o pasa a la que
## sigue; saltar(): termina todo. Señal `terminado` al acabar.

signal terminado
signal linea_mostrada(quien: String, texto: String)

var config: ConfigMisiones
var lineas: Array = []              ## [[quien, texto], ...]
var i := -1
var abierto := false
## En carro, abajo al centro van los subtítulos de la radio: el cuadro se sube.
var en_carro := false:
	set(v):
		if v != en_carro:
			en_carro = v
			if _caja:
				_colocar()

var _caja: PanelContainer
var _nombre: Label
var _texto: Label
var _pista: Label
var _letras := 0.0


func _ready() -> void:
	layer = 5
	_caja = PanelContainer.new()
	_caja.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var estilo := StyleBoxFlat.new()
	estilo.bg_color = Color(0.03, 0.03, 0.05, 0.78)
	estilo.border_color = Color(config.color_titulo_panel, 0.85)
	estilo.border_width_top = 3
	estilo.corner_radius_top_left = 6
	estilo.corner_radius_top_right = 6
	estilo.corner_radius_bottom_left = 6
	estilo.corner_radius_bottom_right = 6
	estilo.content_margin_left = 18
	estilo.content_margin_right = 18
	estilo.content_margin_top = 10
	estilo.content_margin_bottom = 10
	_caja.add_theme_stylebox_override("panel", estilo)
	add_child(_caja)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caja.add_child(v)
	_nombre = _etiqueta(v)
	_texto = _etiqueta(v)
	_texto.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_pista = _etiqueta(v)
	_pista.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_pista.add_theme_color_override("font_color", Color(0.75, 0.75, 0.7))
	if PerfilCelular.tactil():
		_pista.text = config.pista_dialogo_tactil
	else:
		_pista.text = "%s: seguir   ·   %s: saltar" % [OS.get_keycode_string(config.tecla_accion), OS.get_keycode_string(config.tecla_saltar)]
	_caja.visible = false
	get_viewport().size_changed.connect(_ajustar)
	_ajustar()


func _etiqueta(padre: Node) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_color_override("font_color", config.color_texto)
	l.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.02))
	l.add_theme_constant_override("outline_size", 4)
	padre.add_child(l)
	return l


func _ajustar() -> void:
	var tam := get_viewport().get_visible_rect().size
	var t := maxi(14, int(tam.y * config.tamano_dialogo))
	_nombre.add_theme_font_size_override("font_size", t)
	_texto.add_theme_font_size_override("font_size", t)
	_pista.add_theme_font_size_override("font_size", maxi(11, int(t * 0.6)))
	var ancho := tam.x * config.dialogo_ancho
	_texto.custom_minimum_size = Vector2(ancho - 36.0, t * 2.6)
	_caja.custom_minimum_size = Vector2(ancho, 0)
	_caja.size = Vector2(ancho, 0)
	_caja.reset_size()
	_colocar()


func _colocar() -> void:
	var tam := get_viewport().get_visible_rect().size
	var s := _caja.get_combined_minimum_size()
	var margen := config.dialogo_margen_abajo_carro if en_carro else config.dialogo_margen_abajo
	_caja.position = Vector2((tam.x - s.x) * 0.5, tam.y * (1.0 - margen) - s.y)


## Abre el diálogo con `lineas` = [[quien, texto], ...].
func abrir(nuevas: Array) -> void:
	lineas = nuevas
	i = -1
	abierto = true
	_caja.visible = true
	_siguiente()


func _siguiente() -> void:
	i += 1
	if i >= lineas.size():
		cerrar()
		return
	var quien: String = lineas[i][0]
	_nombre.text = quien
	_nombre.add_theme_color_override("font_color", config.colores_hablantes.get(quien, config.color_hablante))
	_nombre.visible = quien != ""
	_texto.text = lineas[i][1]
	_texto.visible_characters = 0
	_letras = 0.0
	_caja.reset_size()
	_colocar()
	linea_mostrada.emit(quien, _texto.text)


func avanzar() -> void:
	if not abierto:
		return
	if _texto.visible_characters >= 0 and _texto.visible_characters < _texto.get_total_character_count():
		_texto.visible_characters = -1
	else:
		_siguiente()


func saltar() -> void:
	if abierto:
		cerrar()


func cerrar() -> void:
	var estaba := abierto
	abierto = false
	_caja.visible = false
	lineas = []
	if estaba:
		terminado.emit()


func linea_completa() -> bool:
	return _texto.visible_characters < 0 or _texto.visible_characters >= _texto.get_total_character_count()


func _process(delta: float) -> void:
	if not abierto or _texto.visible_characters < 0:
		return
	_letras += delta * config.letras_por_segundo
	_texto.visible_characters = int(_letras)
	if _texto.visible_characters >= _texto.get_total_character_count():
		_texto.visible_characters = -1
