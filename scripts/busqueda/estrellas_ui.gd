class_name EstrellasUI
extends Control
## Las estrellas de búsqueda (arriba a la izquierda, dentro de PanelMecanicas).
## Se dibujan con polígonos (sin texturas); solo se redibuja cuando cambian.

var config: ConfigBusqueda
var estrellas := 0
var maximo := 5
var parpadeo := false      ## las llenas parpadean (estás escapando)
var aviso := ""            ## texto bajo las estrellas ("¡Te están agarrando!")
var _encendidas := true
var _punta := PackedVector2Array()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	get_viewport().size_changed.connect(_ajustar)
	_ajustar()


func _ajustar() -> void:
	var alto := get_viewport().get_visible_rect().size.y
	var t := alto * config.tamano_estrella
	custom_minimum_size = Vector2(t * 1.15 * maximo, t * 2.0)
	_punta.clear()
	for k in 10:
		var r := t * (0.5 if k % 2 == 0 else 0.21)
		var a := -PI * 0.5 + k * PI / 5.0
		_punta.append(Vector2(cos(a), sin(a)) * r)
	queue_redraw()


## Llamar cada cuadro: solo redibuja si algo cambió.
func poner(n: int, parpadea: bool, encendidas: bool, texto: String) -> void:
	var enc := encendidas or not parpadea
	if n == estrellas and parpadea == parpadeo and enc == _encendidas and texto == aviso:
		return
	estrellas = n
	parpadeo = parpadea
	_encendidas = enc
	aviso = texto
	visible = n > 0 or texto != ""
	queue_redraw()


func _draw() -> void:
	var t := get_viewport().get_visible_rect().size.y * config.tamano_estrella
	for i in maximo:
		var centro := Vector2(t * 0.55 + i * t * 1.15, t * 0.55)
		var pts := PackedVector2Array()
		for p in _punta:
			pts.append(p + centro)
		var llena := i < estrellas and _encendidas
		draw_colored_polygon(pts, config.color_estrella if llena else config.color_vacia)
		pts.append(pts[0])
		draw_polyline(pts, config.color_borde, maxf(1.5, t * 0.06), true)
	if aviso != "":
		var fuente := get_theme_default_font()
		var tam := int(t * 0.62)
		var pos := Vector2(0, t * 1.05 + tam)
		draw_string_outline(fuente, pos, aviso, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, int(maxf(3.0, t * 0.1)), config.color_borde)
		draw_string(fuente, pos, aviso, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, Color(1.0, 0.45, 0.4))
