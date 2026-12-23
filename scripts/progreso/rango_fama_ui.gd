class_name RangoFamaUI
extends Control
## Rango de Fama bajo el marcador de Progreso (arriba a la derecha):
## nombre del rango, cuánto llevas y una barrita hacia el siguiente. Al subir
## de rango sale un aviso grande al centro. Lo crea el autoload Progreso.

signal rango_subio(indice: int, nombre: String)

var rangos: RangosFama
var indice := 0

var _texto: Label
var _fondo: ColorRect
var _barra: ColorRect
var _aviso: Label
var _aviso_t := 0.0
var _t := 16


func _ready() -> void:
	name = "RangoFama"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_texto = Label.new()
	_texto.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_texto.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_texto.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_contorno(_texto)
	_texto.add_theme_color_override("font_color", rangos.color_nombre)
	add_child(_texto)
	_fondo = ColorRect.new()
	_fondo.color = rangos.color_fondo_barra
	_barra = ColorRect.new()
	_barra.color = rangos.color_barra
	for r in [_fondo, _barra]:
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(r)
	# aviso grande: en su propia capa para quedar centrado en la pantalla
	var capa := CanvasLayer.new()
	capa.layer = 7
	add_child(capa)
	_aviso = Label.new()
	_aviso.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_aviso.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_aviso.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_contorno(_aviso)
	_aviso.add_theme_color_override("font_color", rangos.color_nombre)
	_aviso.visible = false
	capa.add_child(_aviso)
	indice = rangos.indice(Progreso.valor("fama"))
	Progreso.cambio.connect(_al_cambiar)
	get_viewport().size_changed.connect(ajustar)
	ajustar()
	_pintar()


func _contorno(l: Label) -> void:
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.05))
	l.add_theme_constant_override("outline_size", 6)


## `arriba` = px desde arriba; `t` = tamaño de letra del marcador; `derecha` = margen.
func colocar(arriba: float, t: int, derecha: float) -> void:
	_t = t
	offset_top = arriba
	offset_right = -derecha
	_texto.add_theme_font_size_override("font_size", maxi(12, int(t * 0.85)))
	_pintar()


## Alto que ocupa (texto + barra), para acomodar lo que va debajo.
func alto_ocupado() -> float:
	return _t * (1.25 + rangos.alto_barra + 0.3)


func ajustar() -> void:
	var alto := get_viewport().get_visible_rect().size.y
	_aviso.add_theme_font_size_override("font_size", maxi(24, int(alto * rangos.tamano_aviso)))
	_aviso.add_theme_constant_override("outline_size", maxi(8, int(alto * 0.012)))
	_aviso.offset_top = alto * rangos.altura_aviso


func _al_cambiar(clave: String, valor: int, _delta: int, _motivo: String) -> void:
	if clave != "fama":
		return
	var nuevo := rangos.indice(valor)
	if nuevo > indice:
		indice = nuevo
		_aviso.text = "%s\n%s" % [rangos.texto_aviso, rangos.nombre(nuevo)]
		_aviso.visible = true
		_aviso.modulate.a = 1.0
		_aviso_t = rangos.segundos_aviso
		rango_subio.emit(nuevo, rangos.nombre(nuevo))
	indice = nuevo
	_pintar()


func _process(delta: float) -> void:
	if _aviso_t > 0.0:
		_aviso_t -= delta
		_aviso.modulate.a = clampf(_aviso_t, 0.0, 1.0)
		if _aviso_t <= 0.0:
			_aviso.visible = false


func _pintar() -> void:
	if _texto == null:
		return
	var v := Progreso.valor("fama")
	var sig := rangos.siguiente(indice)
	var base := rangos.minimos[indice] if indice < rangos.minimos.size() else 0
	_texto.text = "%s   %d/%d" % [rangos.nombre(indice), v, sig] if sig > 0 else "%s   %d" % [rangos.nombre(indice), v]
	var frac := 1.0 if sig <= 0 else clampf(float(v - base) / float(sig - base), 0.0, 1.0)
	var ancho := _t * rangos.ancho_barra
	var y := _t * 1.25
	var h := maxf(3.0, _t * rangos.alto_barra)
	_fondo.position = Vector2(-ancho, y)
	_fondo.size = Vector2(ancho, h)
	_barra.position = Vector2(-ancho, y)
	_barra.size = Vector2(ancho * frac, h)
