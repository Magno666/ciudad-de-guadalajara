extends CanvasLayer
## Autoload "AvisoAccion": letrero grande abajo al centro con la tecla a apretar,
## estilo GTA ("[E] Correr: Arrancón de la Avenida"). Varias fuentes pueden
## pedirlo a la vez; gana la de mayor prioridad.
##     AvisoAccion.mostrar("carreras", "E", "Correr: Arrancón", 2)
##     AvisoAccion.ocultar("carreras")
## Con ícono (recursos/ui/iconos/<icono>.png, arte propio):
##     AvisoAccion.mostrar("carreras", "E", "Correr: Arrancón", 2, "carrera")

const DIR_ICONOS := "res://recursos/ui/iconos/"

var _pedidos := {}   ## dueño -> [prioridad, tecla, texto, icono]
var _caja: PanelContainer
var _icono: TextureRect
var _texturas := {}  ## nombre -> Texture2D (o null si no existe)
var _tecla: Label
var _texto: Label


func _ready() -> void:
	layer = 7
	process_mode = Node.PROCESS_MODE_ALWAYS
	_caja = PanelContainer.new()
	var estilo := StyleBoxFlat.new()
	estilo.bg_color = Color(0, 0, 0, 0.6)
	estilo.set_corner_radius_all(8)
	estilo.content_margin_left = 14
	estilo.content_margin_right = 14
	estilo.content_margin_top = 6
	estilo.content_margin_bottom = 6
	_caja.add_theme_stylebox_override("panel", estilo)
	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 12)
	_tecla = Label.new()
	var est_tecla := StyleBoxFlat.new()
	est_tecla.bg_color = Color(0.95, 0.85, 0.45)
	est_tecla.set_corner_radius_all(6)
	est_tecla.content_margin_left = 10
	est_tecla.content_margin_right = 10
	_tecla.add_theme_stylebox_override("normal", est_tecla)
	_tecla.add_theme_color_override("font_color", Color(0.08, 0.08, 0.08))
	_texto = Label.new()
	_texto.add_theme_color_override("font_color", Color(1, 1, 1))
	_icono = TextureRect.new()
	_icono.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icono.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icono.visible = false
	fila.add_child(_icono)
	fila.add_child(_tecla)
	fila.add_child(_texto)
	_caja.add_child(fila)
	_caja.visible = false
	add_child(_caja)
	get_viewport().size_changed.connect(_ajustar)
	_ajustar()


func mostrar(dueno: String, tecla: String, texto: String, prioridad := 0, icono := "") -> void:
	var nuevo := [prioridad, tecla, texto, icono]
	if _pedidos.get(dueno) == nuevo:
		return
	_pedidos[dueno] = nuevo
	_pintar()


func ocultar(dueno: String) -> void:
	if _pedidos.erase(dueno):
		_pintar()


## ¿El aviso de `dueno` es el que se ve ahora? (nadie con más prioridad lo
## tapa). Para que la tecla compartida (E) la atienda solo quien se ve.
func gana(dueno: String) -> bool:
	if not _pedidos.has(dueno):
		return false
	var mia := int(_pedidos[dueno][0])
	for d in _pedidos:
		if d != dueno and int(_pedidos[d][0]) > mia:
			return false
	return true


## Texto de la primera tecla asignada a una acción del InputMap ("F", "E"…).
static func tecla_de(accion: String) -> String:
	for e in InputMap.action_get_events(accion):
		if e is InputEventKey:
			var k := e as InputEventKey
			var codigo := k.physical_keycode if k.keycode == KEY_NONE else k.keycode
			return OS.get_keycode_string(codigo)
	return "?"


func _pintar() -> void:
	var mejor: Array = []
	for d in _pedidos:
		var p: Array = _pedidos[d]
		if mejor.is_empty() or int(p[0]) > int(mejor[0]):
			mejor = p
	_caja.visible = not mejor.is_empty()
	if mejor.is_empty():
		return
	_tecla.text = mejor[1]
	_tecla.visible = not String(mejor[1]).is_empty()
	_texto.text = mejor[2]
	var tex := icono(String(mejor[3]))
	_icono.texture = tex
	_icono.visible = tex != null
	_ajustar()


## Textura de un ícono de recursos/ui/iconos/ (null si no hay). También para
## el minimapa y otros letreros.
func icono(nombre: String) -> Texture2D:
	if nombre.is_empty():
		return null
	if not _texturas.has(nombre):
		var ruta := DIR_ICONOS + nombre + ".png"
		_texturas[nombre] = load(ruta) if ResourceLoader.exists(ruta) else null
	return _texturas[nombre]


func _ajustar() -> void:
	var tam := get_viewport().get_visible_rect().size
	var t := maxi(16, int(tam.y * 0.032))
	_tecla.add_theme_font_size_override("font_size", t)
	_texto.add_theme_font_size_override("font_size", t)
	_icono.custom_minimum_size = Vector2.ONE * t * 1.5
	_caja.reset_size()
	_caja.position = Vector2((tam.x - _caja.size.x) * 0.5, tam.y * 0.80 - _caja.size.y)
