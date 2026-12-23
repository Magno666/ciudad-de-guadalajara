extends Node
## Autoload «Radio»: la radio del carro. Ver docs/radio.md.
##
## - Al subirte a un carro arranca una estación al azar; R (o la cruceta del
##   control, o la rueda del mouse) cambia de estación, con «Radio apagada»
##   en la vuelta. Al bajarte se apaga.
## - Las estaciones siguen "al aire" aunque no las oigas: al sintonizar entras a
##   media canción (reloj del juego + un desfase por estación).
## - Letrero con el nombre arriba al centro y subtítulos del locutor abajo.
## - Bus propio «Radio» (slider en Opciones, se guarda en user://radio.cfg);
##   baja sola con una sirena cerca y en la cuenta 3-2-1 de las carreras.
## Se engancha desde fuera (no toca carro.gd): lee `Jugador.carro` como Sonido.
## Parámetros: recursos/sonido/config_radio.tres (ConfigRadio).

signal estacion_cambiada(indice: int)       ## -1 = apagada
signal volumen_cambiado(volumen: float)

const RUTA_CONFIG := "res://recursos/sonido/config_radio.tres"
const RUTA_GUARDADO := "user://radio.cfg"
const ACCION_SIGUIENTE := "radio_siguiente"
const ACCION_ANTERIOR := "radio_anterior"

var config: ConfigRadio
var volumen := 0.7
## Estación sintonizada (-1 = apagada). Se recuerda aunque te bajes.
var estacion := -1
## Lo que suena ahora (para pruebas): {"estacion", "item", "stream", "texto", "titulo"}.
var actual: Dictionary = {}

var _activo := true
var _programas: Array = []          ## por estación: Array[Dictionary] {stream, texto, titulo, inicio}
var _largos: PackedFloat64Array = []
var _desfases: PackedFloat64Array = []
var _item := -1
var _reproductor: AudioStreamPlayer
var _ruido: AudioStreamPlayer
var _en_carro := false
var _ganancia := 0.0                ## fundido 0..1
var _bajar_db := 0.0                ## sirena / cuenta (suavizado)
var _bajar_objetivo := 0.0
var _reloj := 0.0
var _vigilar := 0.0
var _azar := RandomNumberGenerator.new()
var _escena: Node = null
var _jugador: Node = null
var _busqueda: Node = null
var _carreras: Node = null

var _capa: CanvasLayer
var _letrero: VBoxContainer
var _logo: TextureRect
var _nombre: Label
var _lema: Label
var _subtitulo: Label
var _letrero_t := 999.0


func _ready() -> void:
	add_to_group("botones_tactiles")   # cambiar de estación con el dedo (en carro)
	config = _config_del_modo()
	var modo := get_node_or_null("/root/Modo")
	if modo:
		modo.modo_cambiado.connect(_al_cambiar_modo)
	_azar.randomize()
	_armar_bus()
	_cargar_volumen()
	var args := OS.get_cmdline_user_args()
	if "--sin-sonido" in args or (DisplayServer.get_name() == "headless" and not "--sonido" in args):
		_activo = false
		set_process(false)
		set_process_unhandled_input(false)
		return
	_registrar_acciones()
	_reproductor = AudioStreamPlayer.new()
	_reproductor.name = "Musica"
	_reproductor.bus = config.bus
	_reproductor.volume_db = -80.0
	_reproductor.finished.connect(_al_terminar)
	add_child(_reproductor)
	_ruido = AudioStreamPlayer.new()
	_ruido.name = "Estatica"
	_ruido.bus = config.bus
	_ruido.stream = config.estatica
	_ruido.volume_db = config.db_estatica
	add_child(_ruido)
	_armar_programas()
	_armar_ui()


## La config común más las estaciones propias del modo/DLC actual
## (ContenidoModo.radio_estaciones: la versión pública no trae las de los privados).
func _config_del_modo() -> ConfigRadio:
	var c: ConfigRadio = load(RUTA_CONFIG)
	var modo := get_node_or_null("/root/Modo")
	if modo:
		modo.iniciar()
	var cm: ContenidoModo = modo.actual.cargar_contenido() if modo and modo.actual else null
	if cm == null or cm.radio_estaciones.is_empty():
		return c
	c = c.duplicate()
	var estaciones: Array[EstacionRadio] = c.estaciones.duplicate()
	var logos: Array[Texture2D] = c.logos.duplicate()
	var pos := clampi(cm.radio_posicion, 0, estaciones.size())
	for i in cm.radio_estaciones.size():
		estaciones.insert(pos, cm.radio_estaciones[i])
		logos.insert(mini(pos, logos.size()), cm.radio_logos[i] if i < cm.radio_logos.size() else null)
		pos += 1
	c.estaciones = estaciones
	c.logos = logos
	return c


func _al_cambiar_modo(_m: ConfigModo) -> void:
	var antes := config
	config = _config_del_modo()
	if not _activo or config == antes:
		return
	sintonizar(-1, false)
	_armar_programas()


func _exit_tree() -> void:
	if _activo and _reproductor:
		_reproductor.stop()
		_ruido.stop()


# ---------------------------------------------------------------- volumen

func _armar_bus() -> void:
	if AudioServer.get_bus_index(config.bus) == -1:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, config.bus)
		AudioServer.set_bus_send(i, "Master")


func _cargar_volumen() -> void:
	volumen = config.volumen
	var cfg := ConfigFile.new()
	if cfg.load(RUTA_GUARDADO) == OK:
		volumen = float(cfg.get_value("volumen", "radio", volumen))
	_aplicar_volumen()


## Volumen de la radio 0..1 (el slider de Opciones). Se aplica y se guarda.
func poner_volumen(v: float) -> void:
	volumen = clampf(v, 0.0, 1.0)
	_aplicar_volumen()
	var cfg := ConfigFile.new()
	cfg.set_value("volumen", "radio", volumen)
	cfg.save(RUTA_GUARDADO)
	volumen_cambiado.emit(volumen)


func _aplicar_volumen() -> void:
	var b := AudioServer.get_bus_index(config.bus)
	AudioServer.set_bus_volume_db(b, linear_to_db(maxf(volumen, 0.0001)))
	AudioServer.set_bus_mute(b, volumen <= 0.001)


# ---------------------------------------------------------------- programación

## Cada estación es una lista que se repite: canción, corte, canción, corte…
## (o puros cortes si no tiene canciones). El orden de canciones se baraja.
func _armar_programas() -> void:
	_programas.clear()
	_largos.clear()
	_desfases.clear()
	for e in config.estaciones:
		var lista: Array[Dictionary] = []
		var orden := range(e.canciones.size())
		var k := 0
		if e.canciones.is_empty() or e.canciones_por_corte <= 0:
			for j in e.cortes.size():
				lista.append(_entrada(e.cortes[j], _texto(e.textos_cortes, j), ""))
		else:
			# vueltas de canciones hasta que hayan pasado todos los cortes
			var vueltas := maxi(1, ceili(float(e.cortes.size() * e.canciones_por_corte) / e.canciones.size()))
			var cuenta := 0
			for v in vueltas:
				var previo: int = orden[orden.size() - 1] if v > 0 else -1
				orden.shuffle()
				if orden[0] == previo and orden.size() > 1:
					orden.reverse()
				for i in orden:
					lista.append(_entrada(e.canciones[i], "", _texto(e.titulos, i)))
					cuenta += 1
					if not e.cortes.is_empty() and cuenta % e.canciones_por_corte == 0:
						lista.append(_entrada(e.cortes[k % e.cortes.size()], _texto(e.textos_cortes, k % e.cortes.size()), ""))
						k += 1
		var t := 0.0
		for d in lista:
			d.inicio = t
			t += d.stream.get_length()
		_programas.append(lista)
		_largos.append(maxf(t, 0.001))
		_desfases.append(_azar.randf() * t)


func _entrada(s: AudioStream, texto: String, titulo: String) -> Dictionary:
	return {"stream": s, "texto": texto, "titulo": titulo, "inicio": 0.0}


func _texto(lista: PackedStringArray, i: int) -> String:
	return lista[i] if i < lista.size() else ""


## Sintoniza la estación `i` (-1 = apagar). `letrero`: mostrar el nombre.
func sintonizar(i: int, letrero := true) -> void:
	if not _activo:
		return
	estacion = clampi(i, -1, config.estaciones.size() - 1)
	_reproductor.stop()
	_item = -1
	actual = {}
	_subtitulo.visible = false
	if estacion >= 0 and not _programas[estacion].is_empty():
		var prog: Array = _programas[estacion]
		var pos := fmod(_reloj + _desfases[estacion], _largos[estacion]) if config.tiempo_continuo else 0.0
		var j := 0
		while j < prog.size() - 1 and prog[j + 1].inicio <= pos:
			j += 1
		_tocar(j, pos - prog[j].inicio)
		_ganancia = 0.0
	if letrero:
		_mostrar_letrero()
	estacion_cambiada.emit(estacion)


func _tocar(j: int, desde: float) -> void:
	var prog: Array = _programas[estacion]
	_item = j
	var d: Dictionary = prog[j]
	_reproductor.stream = d.stream
	_reproductor.play(clampf(desde, 0.0, maxf(d.stream.get_length() - 0.1, 0.0)))
	actual = {"estacion": estacion, "item": j, "stream": d.stream, "texto": d.texto, "titulo": d.titulo}
	if config.subtitulos and not String(d.texto).is_empty():
		_subtitulo.text = d.texto
		_subtitulo.visible = true
	else:
		_subtitulo.visible = false


func _al_terminar() -> void:
	if estacion < 0 or _item < 0 or not _en_carro:
		return
	var prog: Array = _programas[estacion]
	_tocar((_item + 1) % prog.size(), 0.0)
	if config.mostrar_cancion and not String(actual.titulo).is_empty():
		_mostrar_letrero()


## Siguiente (+1) o anterior (-1) en la vuelta: estaciones… y «apagada».
func cambiar(paso: int) -> void:
	var n := config.estaciones.size() + 1        # la última posición es «apagada»
	var pos := estacion if estacion >= 0 else n - 1
	pos = posmod(pos + paso, n)
	sintonizar(pos if pos < n - 1 else -1)
	if _ruido.stream:
		_ruido.play()


# ---------------------------------------------------------------- entrada

func _registrar_acciones() -> void:
	for par in [[ACCION_SIGUIENTE, config.tecla_siguiente, config.boton_siguiente],
			[ACCION_ANTERIOR, config.tecla_anterior, config.boton_anterior]]:
		if InputMap.has_action(par[0]):
			continue
		InputMap.add_action(par[0])
		if par[1] != KEY_NONE:
			var tecla := InputEventKey.new()
			tecla.physical_keycode = par[1]
			InputMap.action_add_event(par[0], tecla)
		if par[2] != JOY_BUTTON_INVALID:
			var boton := InputEventJoypadButton.new()
			boton.button_index = par[2]
			InputMap.action_add_event(par[0], boton)


## Botón de contexto para el cel (ControlesTactiles): siguiente estación.
func botones_tactiles() -> Array:
	if not _en_carro or config == null or config.boton_tactil.is_empty():
		return []
	return [{"texto": config.boton_tactil, "accion": ACCION_SIGUIENTE}]


func _unhandled_input(evento: InputEvent) -> void:
	if not _en_carro or get_tree().paused:
		return
	if evento.is_action_pressed(ACCION_SIGUIENTE):
		cambiar(1)
	elif evento.is_action_pressed(ACCION_ANTERIOR):
		cambiar(-1)
	elif config.usar_rueda and evento is InputEventMouseButton and evento.pressed:
		if evento.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			cambiar(1)
		elif evento.button_index == MOUSE_BUTTON_WHEEL_UP:
			cambiar(-1)
	else:
		return
	get_viewport().set_input_as_handled()


# ---------------------------------------------------------------- cada cuadro

func _process(delta: float) -> void:
	if get_tree().paused:
		return
	_reloj += delta
	_vigilar -= delta
	if _vigilar <= 0.0 or _escena != get_tree().current_scene:
		_vigilar = 0.25
		_enlazar()
		_bajar_objetivo = _calcular_bajada()
	var desbloqueado := true
	var sonido := get_node_or_null("/root/Sonido")
	if sonido and sonido.has_method("desbloqueado"):
		desbloqueado = sonido.desbloqueado()
	var carro = _jugador.get("carro") if is_instance_valid(_jugador) and "carro" in _jugador else null
	var en_carro: bool = carro != null and desbloqueado
	if en_carro and not _en_carro:
		_subir()
	elif not en_carro and _en_carro:
		_bajar()
	# fundido y volumen
	var objetivo := 1.0 if _en_carro and estacion >= 0 else 0.0
	_ganancia = move_toward(_ganancia, objetivo, delta / maxf(config.fundido, 0.01))
	_bajar_db = move_toward(_bajar_db, _bajar_objetivo, delta * 30.0)
	if _reproductor.playing:
		_reproductor.volume_db = config.db_musica + _bajar_db + linear_to_db(maxf(_ganancia, 0.0001))
		if _ganancia <= 0.0 and not _en_carro:
			_reproductor.stop()
	_letrero_t += delta
	var a := 1.0
	if _letrero_t > config.letrero_visible:
		a = clampf(1.0 - (_letrero_t - config.letrero_visible) / maxf(config.letrero_desvanecer, 0.01), 0.0, 1.0)
	_letrero.modulate.a = a if _en_carro else 0.0
	_letrero.visible = _letrero.modulate.a > 0.0
	_subtitulo.modulate.a = 1.0 if _en_carro else 0.0


func _subir() -> void:
	_en_carro = true
	var i := estacion
	if config.estacion_al_azar or i < 0:
		i = _azar.randi_range(0, config.estaciones.size() - 1)
		if _azar.randf() < config.probabilidad_apagada:
			i = -1
	sintonizar(i)


func _bajar() -> void:
	_en_carro = false
	_subtitulo.visible = false
	_item = -1     # _al_terminar ya no encadena; el fundido lo detiene


## dB de más (negativos) por sirena cercana o cuenta regresiva de carrera.
func _calcular_bajada() -> float:
	var db := 0.0
	if not _en_carro:
		return db
	var carro = _jugador.get("carro")
	if is_instance_valid(_busqueda) and int(_busqueda.get("estrellas")) > 0 and carro is Node3D:
		var d2 := config.distancia_sirena * config.distancia_sirena
		for h in _busqueda.get_children():
			if h is Node3D and h != carro and h.visible and h.global_position.distance_squared_to(carro.global_position) < d2:
				db = minf(db, config.db_bajo_sirena)
				break
	if is_instance_valid(_carreras) and "estado" in _carreras:
		var cuenta: int = _carreras.get_script().get_script_constant_map().get("Estado", {}).get("CUENTA", 1)
		if int(_carreras.get("estado")) == cuenta:
			db = minf(db, config.db_bajo_cuenta)
	return db


func _enlazar() -> void:
	var escena := get_tree().current_scene
	if escena == null:
		return
	if escena != _escena:
		_escena = escena
		_jugador = null
		_busqueda = null
		_carreras = null
	if not is_instance_valid(_jugador):
		_jugador = escena.get_node_or_null("Jugador")
	if not is_instance_valid(_busqueda):
		_busqueda = escena.get_node_or_null("Busqueda")
	if not is_instance_valid(_carreras):
		_carreras = escena.get_node_or_null("Carreras")


# ---------------------------------------------------------------- letrero y subtítulos

func _armar_ui() -> void:
	_capa = CanvasLayer.new()
	_capa.name = "LetreroRadio"
	_capa.layer = 6
	add_child(_capa)
	_letrero = VBoxContainer.new()
	_letrero.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_letrero.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_letrero.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_letrero.alignment = BoxContainer.ALIGNMENT_CENTER
	_letrero.visible = false
	_capa.add_child(_letrero)
	_logo = TextureRect.new()
	_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_logo.visible = false
	_letrero.add_child(_logo)
	_nombre = _etiqueta(_letrero)
	_lema = _etiqueta(_letrero)
	_subtitulo = _etiqueta(_capa)
	_subtitulo.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_subtitulo.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_subtitulo.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_subtitulo.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_subtitulo.add_theme_color_override("font_color", config.color_subtitulo)
	_subtitulo.visible = false
	get_viewport().size_changed.connect(_ajustar_ui)
	_ajustar_ui()


func _etiqueta(padre: Node) -> Label:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_color_override("font_outline_color", config.color_contorno)
	padre.add_child(l)
	return l


func _ajustar_ui() -> void:
	var tam := get_viewport().get_visible_rect().size
	var px := func(f: float) -> int: return maxi(12, roundi(tam.y * f))
	_nombre.add_theme_font_size_override("font_size", px.call(config.letra_nombre))
	_nombre.add_theme_constant_override("outline_size", maxi(4, px.call(config.letra_nombre) / 5))
	_lema.add_theme_font_size_override("font_size", px.call(config.letra_lema))
	_lema.add_theme_constant_override("outline_size", maxi(3, px.call(config.letra_lema) / 4))
	_subtitulo.add_theme_font_size_override("font_size", px.call(config.letra_subtitulo))
	_subtitulo.add_theme_constant_override("outline_size", maxi(3, px.call(config.letra_subtitulo) / 4))
	_letrero.offset_top = tam.y * config.margen_arriba
	_logo.custom_minimum_size = Vector2.ONE * tam.y * config.tam_logo
	_subtitulo.custom_minimum_size.x = tam.x * 0.7
	_subtitulo.offset_left = -tam.x * 0.35
	_subtitulo.offset_right = tam.x * 0.35
	_subtitulo.offset_bottom = -tam.y * 0.16


func _mostrar_letrero() -> void:
	if estacion < 0:
		_nombre.text = config.texto_apagada
		_logo.visible = false
		_nombre.visible = true
		_nombre.add_theme_color_override("font_color", Color(0.75, 0.75, 0.75))
		_lema.text = ""
	else:
		var e: EstacionRadio = config.estaciones[estacion]
		_logo.texture = config.logos[estacion] if estacion < config.logos.size() else null
		_logo.visible = _logo.texture != null
		_nombre.visible = not _logo.visible  # el logo ya trae el nombre
		_nombre.text = e.nombre
		_nombre.add_theme_color_override("font_color", e.color)
		var titulo: String = actual.get("titulo", "")
		_lema.text = titulo if config.mostrar_cancion and not titulo.is_empty() else e.lema
		_lema.add_theme_color_override("font_color", e.color.lerp(Color.WHITE, 0.5))
	_letrero_t = 0.0


## Para pruebas y depuración.
func estadisticas() -> Dictionary:
	if not _activo:
		return {"activo": false}
	return {"en_carro": _en_carro, "estacion": estacion,
		"nombre": config.estaciones[estacion].nombre if estacion >= 0 else config.texto_apagada,
		"pista": actual.get("stream").resource_path.get_file() if actual.get("stream") else "",
		"posicion": _reproductor.get_playback_position() if _reproductor.playing else -1.0,
		"volumen_db": _reproductor.volume_db, "bajada_db": _bajar_db}
