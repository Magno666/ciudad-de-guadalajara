extends CanvasLayer
## Autoload "Progreso": lo que el jugador va ganando (Fama, seguidores,
## dinero) y su marcador arriba a la derecha. Todas las mecánicas (misiones,
## carreras, escondidillas, búsqueda…) dan premios SOLO por aquí:
##     Progreso.sumar("fama", 10, "Encontraste a Vecino")
## Se guarda en user://progreso.cfg.

signal cambio(clave: String, valor: int, delta: int, motivo: String)

const RUTA := "user://progreso.cfg"
const CLAVES := {"fama": "Fama", "seguidores": "Seguidores", "dinero": "$"}
## Marcador y rangos si no hay modo (escenas de prueba). Con modo, salen de
## su ContenidoModo (marcador / rangos; cada DLC el suyo).
const MARCADOR := "Fama {fama}   ·   Seguidores {seguidores}   ·   ${dinero}"
const RUTA_RANGOS := "res://recursos/progreso/rangos_fama.tres"

var valores := {"fama": 0, "seguidores": 0, "dinero": 0}
var _etiqueta: Label
var _aviso: Label
var _aviso_t := 0.0
## Rango de Fama (nombre + barrita) bajo el marcador; ver rango_fama_ui.gd.
var rango: RangoFamaUI


func _ready() -> void:
	layer = 6
	process_mode = Node.PROCESS_MODE_ALWAYS
	_cargar()
	_etiqueta = Label.new()
	_etiqueta.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_etiqueta.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_etiqueta.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_aviso = Label.new()
	_aviso.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_aviso.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_aviso.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	for l in [_etiqueta, _aviso]:
		l.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.05))
		l.add_theme_constant_override("outline_size", 6)
		add_child(l)
	_etiqueta.add_theme_color_override("font_color", Color(0.95, 0.95, 0.9))
	_aviso.add_theme_color_override("font_color", Color(0.55, 0.95, 0.45))
	_poner_rangos()
	var modo := get_node_or_null("/root/Modo")
	if modo:
		modo.modo_cambiado.connect(func(_m: ConfigModo) -> void:
			_poner_rangos()
			_ajustar()
			_pintar())
	get_viewport().size_changed.connect(_ajustar)
	_ajustar()
	_pintar()


## Rangos del modo actual (o ninguno: Historias Tapatías no trae).
func _poner_rangos() -> void:
	var c := _contenido()
	var rangos: RangosFama = null
	if c:
		rangos = c.rangos
	elif _sin_modo() and ResourceLoader.exists(RUTA_RANGOS):
		rangos = load(RUTA_RANGOS)
	if rango:
		rango.queue_free()
		rango = null
	if rangos:
		rango = RangoFamaUI.new()
		rango.rangos = rangos
		add_child(rango)


func _contenido() -> ContenidoModo:
	var modo := get_node_or_null("/root/Modo")
	if modo == null:
		return null
	modo.iniciar()
	return modo.actual.cargar_contenido() if modo.actual else null


func _sin_modo() -> bool:
	return get_node_or_null("/root/Modo") == null


func valor(clave: String) -> int:
	return int(valores.get(clave, 0))


func sumar(clave: String, cantidad: int, motivo := "") -> void:
	valores[clave] = valor(clave) + cantidad
	cambio.emit(clave, valores[clave], cantidad, motivo)
	_pintar()
	var signo := "+" if cantidad >= 0 else ""
	_aviso.text = "%s%d %s%s" % [signo, cantidad, CLAVES.get(clave, clave), ("  · " + motivo) if motivo else ""]
	_aviso.add_theme_color_override("font_color", Color(0.55, 0.95, 0.45) if cantidad >= 0 else Color(1.0, 0.45, 0.4))
	_aviso_t = 3.0
	_guardar()


func _process(delta: float) -> void:
	if _aviso_t > 0.0:
		_aviso_t -= delta
		_aviso.modulate.a = clampf(_aviso_t, 0.0, 1.0)


func _pintar() -> void:
	var c := _contenido()
	var formato: String = c.marcador if c else MARCADOR
	_etiqueta.text = formato.format(valores)


func _ajustar() -> void:
	var alto := get_viewport().get_visible_rect().size.y
	var t := maxi(14, int(alto * 0.03))
	_etiqueta.add_theme_font_size_override("font_size", t)
	_aviso.add_theme_font_size_override("font_size", t)
	for l in [_etiqueta, _aviso]:
		l.offset_right = -alto * 0.03
	_etiqueta.offset_top = alto * 0.02
	_aviso.offset_top = alto * 0.02 + t * 1.6
	if rango:
		rango.colocar(alto * 0.02 + t * 1.5, t, alto * 0.03)
		_aviso.offset_top += rango.alto_ocupado()


func _cargar() -> void:
	var c := ConfigFile.new()
	var err := c.load(RUTA)
	if err == ERR_FILE_NOT_FOUND:
		return
	var raro := err != OK
	if not raro:
		for k in valores:
			var v: Variant = c.get_value("progreso", k, 0)
			if v is int or v is float:
				valores[k] = int(v)
			else:
				raro = true
	if raro:
		# No sobrescribir a ciegas: guardar copia del archivo dañado.
		push_warning("Progreso: archivo dañado, se respalda en %s.danado" % RUTA)
		DirAccess.copy_absolute(ProjectSettings.globalize_path(RUTA), ProjectSettings.globalize_path(RUTA + ".danado"))


func _guardar() -> void:
	# Atómico: se escribe aparte y se renombra (un cierre a medias no deja el archivo roto).
	var c := ConfigFile.new()
	for k in valores:
		c.set_value("progreso", k, valores[k])
	var tmp := RUTA + ".tmp"
	if c.save(tmp) == OK:
		DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(RUTA))
