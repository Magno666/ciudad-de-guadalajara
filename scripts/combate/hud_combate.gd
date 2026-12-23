class_name HudCombate
extends CanvasLayer
## Interfaz del combate:
## - Barra de vida arriba a la derecha, DEBAJO del marcador de Progreso, su
##   rango y la línea de avisos (+10 Fama…), sin moverlos.
## - Arma y balas bajo la barra (solo con armas).
## - Mira al centro con la pistola.
## - Viñeta roja al recibir daño.
## - Pantalla de muerte ("TE FUNARON") y fundido a negro.

const Mira := preload("res://scripts/combate/mira_combate.gd")

var config: ConfigCombate

var _barra_fondo: ColorRect
var _barra: ColorRect
var _barra_marco: ReferenceRect
var _arma: Label
var _mira: Mira
var _dano: ColorRect
var _muerte: Control
var _muerte_tinte: ColorRect
var _muerte_titulo: Label
var _muerte_imagen: TextureRect
var _icono_vida: TextureRect
var _muerte_frase: Label
var _negro: ColorRect
var _fraccion := 1.0
var _destello := 0.0
var _ancho := 200.0


func _init(c: ConfigCombate) -> void:
	config = c


func _ready() -> void:
	layer = 5
	name = "HudCombate"
	_barra_fondo = _rect(config.color_vida_fondo)
	_barra = _rect(config.color_vida)
	_barra_marco = ReferenceRect.new()
	_barra_marco.border_color = Color(0.05, 0.05, 0.05)
	_barra_marco.border_width = 2.0
	_barra_marco.editor_only = false
	_barra_marco.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_barra_marco)
	_icono_vida = TextureRect.new()
	_icono_vida.texture = config.icono_vida
	_icono_vida.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icono_vida.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icono_vida.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icono_vida.visible = config.icono_vida != null
	add_child(_icono_vida)
	_arma = Label.new()
	_arma.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_arma.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.05))
	_arma.add_theme_constant_override("outline_size", 5)
	_arma.add_theme_color_override("font_color", Color(0.95, 0.95, 0.9))
	_arma.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_arma)
	_mira = Mira.new()
	_mira.name = "Mira"
	_mira.visible = false
	add_child(_mira)
	_dano = _rect(Color(0.75, 0.0, 0.0, 0.0))
	_dano.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# pantalla de muerte (encima de todo)
	var capa := CanvasLayer.new()
	capa.layer = 9
	add_child(capa)
	_muerte = Control.new()
	_muerte.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_muerte.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_muerte.visible = false
	capa.add_child(_muerte)
	_muerte_tinte = ColorRect.new()
	_muerte_tinte.color = Color(0.25, 0.2, 0.2, 0.5)
	_muerte_tinte.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_muerte_tinte.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_muerte.add_child(_muerte_tinte)
	_muerte_titulo = _letrero(config.color_muerte, 12)
	_muerte_frase = _letrero(Color(0.95, 0.93, 0.85), 6)
	_muerte.add_child(_muerte_titulo)
	_muerte_imagen = TextureRect.new()
	_muerte_imagen.texture = config.imagen_muerte
	_muerte_imagen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_muerte_imagen.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_muerte_imagen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_muerte_imagen.visible = false
	_muerte.add_child(_muerte_imagen)
	_muerte.add_child(_muerte_frase)
	_negro = ColorRect.new()
	_negro.color = Color(0, 0, 0, 0)
	_negro.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_negro.mouse_filter = Control.MOUSE_FILTER_IGNORE
	capa.add_child(_negro)
	get_viewport().size_changed.connect(_ajustar)
	_ajustar()
	poner_vida(1.0)
	poner_arma("", false)


func _rect(c: Color) -> ColorRect:
	var r := ColorRect.new()
	r.color = c
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(r)
	return r


func _letrero(c: Color, contorno: int) -> Label:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_color", c)
	l.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.02))
	l.add_theme_constant_override("outline_size", contorno)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Debajo del marcador (misma cuenta que Progreso._ajustar): texto, rango y la
## línea de avisos de Progreso.
func _ajustar() -> void:
	var tam := get_viewport().get_visible_rect().size
	var alto := tam.y
	var t := maxi(14, int(alto * 0.03))
	var arriba := alto * 0.02 + t * 1.6
	var rango: Variant = Progreso.get("rango")
	if rango != null and is_instance_valid(rango):
		arriba += rango.alto_ocupado()
	arriba += t * 1.45  # línea de avisos de Progreso
	var derecha := alto * 0.03
	_ancho = alto * config.ancho_barra
	var grueso := maxf(8.0, alto * 0.016)
	for r: Control in [_barra_fondo, _barra_marco]:
		r.position = Vector2(tam.x - derecha - _ancho, arriba)
		r.size = Vector2(_ancho, grueso)
	_barra.position = _barra_fondo.position
	var lado_icono := grueso * 2.4
	_icono_vida.size = Vector2.ONE * lado_icono
	_icono_vida.position = Vector2(tam.x - derecha - _ancho - lado_icono - 4.0, arriba + grueso * 0.5 - lado_icono * 0.5)
	_barra.size = Vector2(_ancho * _fraccion, grueso)
	_arma.add_theme_font_size_override("font_size", maxi(12, int(t * 0.8)))
	_arma.position = Vector2(tam.x - derecha - _ancho * 2.0, arriba + grueso + 4.0)
	_arma.size = Vector2(_ancho * 2.0, t * 1.2)
	_mira.position = tam * 0.5 - Vector2(20, 20)
	_mira.size = Vector2(40, 40)
	_muerte_titulo.add_theme_font_size_override("font_size", maxi(40, int(alto * 0.13)))
	_muerte_frase.add_theme_font_size_override("font_size", maxi(16, int(alto * 0.035)))
	_muerte_titulo.position = Vector2(0, alto * 0.36)
	_muerte_titulo.size = Vector2(tam.x, alto * 0.16)
	_muerte_imagen.position = Vector2(0, alto * 0.30)
	_muerte_imagen.size = Vector2(tam.x, alto * 0.24)
	_muerte_frase.position = Vector2(0, alto * 0.53)
	_muerte_frase.size = Vector2(tam.x, alto * 0.06)


func poner_vida(fraccion: float) -> void:
	if fraccion < _fraccion - 0.001:
		_destello = 1.0
		_dano.color.a = clampf((_fraccion - fraccion) * 3.0, 0.15, 0.4)
	_fraccion = clampf(fraccion, 0.0, 1.0)
	_barra.size.x = _ancho * _fraccion


func poner_arma(texto: String, mira: bool) -> void:
	_arma.text = texto
	_arma.visible = texto != ""
	_mira.visible = mira


func abrir_mira() -> void:
	_mira.abierta = 14.0


func visible_todo(si: bool) -> void:
	for n: CanvasItem in [_barra_fondo, _barra, _barra_marco]:
		n.visible = si
	_icono_vida.visible = si and config.icono_vida != null
	if not si:
		_arma.visible = false
		_mira.visible = false


func _process(delta: float) -> void:
	if _destello > 0.0:
		_destello = maxf(_destello - delta * 3.0, 0.0)
		_barra.color = config.color_vida.lerp(Color.WHITE, _destello * 0.7)
	if _dano.color.a > 0.0:
		_dano.color.a = maxf(_dano.color.a - delta * 0.8, 0.0)
	# la barra parpadea con poca vida
	_barra.modulate.a = 1.0 if _fraccion > 0.25 else 0.55 + 0.45 * absf(sin(Time.get_ticks_msec() * 0.006))


## `imagen`: letrero dibujado que sustituye al título (null = solo texto).
func mostrar_muerte(titulo: String, frase: String, imagen: Texture2D = null, color := Color.WHITE) -> void:
	_muerte_titulo.text = titulo
	_muerte_titulo.add_theme_color_override("font_color", color)
	var con_imagen := imagen != null
	if con_imagen:
		_muerte_imagen.texture = imagen
	_muerte_imagen.visible = con_imagen
	_muerte_titulo.visible = not con_imagen
	_muerte_frase.text = frase
	_muerte.visible = true
	_muerte.modulate.a = 0.0
	var tw := create_tween().set_ignore_time_scale(true)
	tw.tween_property(_muerte, "modulate:a", 1.0, 0.6)
	_muerte_titulo.scale = Vector2.ONE


func ocultar_muerte() -> void:
	_muerte.visible = false


## Fundido a negro (true) o de regreso (false) en `seg` s reales.
func negro(si: bool, seg: float) -> void:
	var tw := create_tween().set_ignore_time_scale(true)
	tw.tween_property(_negro, "color:a", 1.0 if si else 0.0, seg)
