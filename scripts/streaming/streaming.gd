class_name Streaming
extends Node
## Mecánica "¿Dónde está streameando?": escondidillas con Vecino.
## Vecino "abre directo" en un LUGAR PÚBLICO (recursos/streaming/
## lugares_streaming.tres); arriba a la izquierda sale la ventanita EN VIVO con
## una mini vista desde donde está, una pista y un termómetro frío/caliente.
## Al encontrarlo (< radio_encontrar_m) dice una frase, da seguidores y
## fama por Progreso y se va a otro lugar más lejos. Si tardas más de
## minutos_por_lugar, cambia de lugar solo.
##
## La mini vista es un SubViewport con mundo PROPIO: ahí se cargan solo los
## cuadros alrededor del lugar (aunque esté lejos del jugador) y una copia del
## modelo; se renderiza una vez cada vista_cada_s segundos.
## Todo se guarda en coordenadas REALES (Ciudad.a_real), así el recentrado del
## origen no le afecta; el NPC del mundo se recorre solo (vecino.gd).
##
## Prueba: godot res://escenas/Mundo.tscn -- --streaming-prueba=/ruta/base
## (ver scripts/streaming/prueba_streaming.gd).

signal estado_cambiado(estado: String)

@export var ciudad: Ciudad
@export var jugador: Node3D
@export var vecino: Node3D
@export var config: ConfigStreaming
@export var lugares: LugaresStreaming

const ACCION := "streaming_alternar"
const RUTA_CUADRO := "res://mapa/cuadros/c_%d_%d.scn"
const RUTA_INTERMEDIO := "res://mapa/intermedio/c_%d_%d.json"

## apagado | preparando | en_vivo | encontrado
var estado := "apagado"
var encontrados := 0
var objetivo_real := Vector3.ZERO     ## donde está parado (real)

var _lugar := -1
var _recientes: Array[int] = []
var _intentos := 0
var _t_lugar := 0.0
var _t_vista := 0.0
var _t_espera := 0.0
var _angulo_vista := 0.0
var _espectadores := 0
var _ref_inicial := Vector3.ZERO
var _radio_inicial := 35.0
var _rng := RandomNumberGenerator.new()

# mini mundo
var _vp: SubViewport
var _camara: Camera3D
var _modelo: Node3D
var _cuadros_vista := {}    ## Vector2i -> Node3D
var _pendientes_vista := {} ## Vector2i -> ruta res:// (web: primero se baja)
var _hilo_vista := {}       ## Vector2i -> ruta ya pedida a ResourceLoader en hilo

# UI
var _panel: PanelContainer
var _titulo: Label
var _imagen: TextureRect
var _pista: Label
var _barra_fondo: ColorRect
var _barra: ColorRect
var _termometro: Label
var _reloj: Label
var _boton_prender: Button   # visible con la mecánica apagada: la vuelve a prender


func _ready() -> void:
	if ciudad == null or jugador == null or vecino == null or config == null or lugares == null:
		push_warning("Streaming: falta ciudad/jugador/vecino/config/lugares")
		set_process(false)
		return
	_rng.randomize()
	_ref_inicial = vecino.get("referencia_mapa")
	_radio_inicial = vecino.get("radio_banqueta_m")
	_registrar_accion()
	_armar_mini_mundo()
	_armar_panel.call_deferred()
	if config.retardo_inicio_s > 0.0:
		get_tree().create_timer(config.retardo_inicio_s).timeout.connect(func():
			if estado == "apagado":
				activar())
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--streaming-prueba"):
			var prueba := Node.new()
			prueba.set_script(load("res://scripts/streaming/prueba_streaming.gd"))
			prueba.set("streaming", self)
			add_child(prueba)


func _registrar_accion() -> void:
	if not InputMap.has_action(ACCION):
		InputMap.add_action(ACCION)
		var ev := InputEventKey.new()
		ev.physical_keycode = config.tecla
		InputMap.action_add_event(ACCION, ev)
		if config.boton_mando >= 0:
			var b := InputEventJoypadButton.new()
			b.button_index = config.boton_mando
			InputMap.action_add_event(ACCION, b)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(ACCION):
		if estado == "apagado":
			activar()
		else:
			desactivar()
		get_viewport().set_input_as_handled()


func activar() -> void:
	if estado != "apagado":
		return
	encontrados = 0
	_recientes.clear()
	_elegir_lugar()


func desactivar() -> void:
	_cambiar_estado("apagado")
	_lugar = -1
	for k in _cuadros_vista.keys():
		_cuadros_vista[k].queue_free()
	_cuadros_vista.clear()
	_pendientes_vista.clear()
	_hilo_vista.clear()
	if _panel:
		_panel.hide()
	# termina el directo: regresa a la Catedral
	vecino.call("mover_a", _ref_inicial, _radio_inicial)


func _cambiar_estado(nuevo: String) -> void:
	estado = nuevo
	estado_cambiado.emit(nuevo)
	_mostrar_estado()


## Panel con la mecánica prendida; apagada, solo el botoncito «prender».
## Mientras baja los cuadros del lugar ya se ve el panel («buscando señal…»).
func _mostrar_estado() -> void:
	if _panel == null:
		return
	_boton_prender.visible = estado == "apagado"
	_imagen.visible = estado != "preparando"   # sin cuadro nuevo todavía: no se ve basura
	_boton_prender.text = config.texto_prender_tactil if PerfilCelular.tactil() \
		else config.texto_prender % OS.get_keycode_string(config.tecla)
	if estado == "apagado":
		_panel.hide()
	elif estado == "preparando":
		_titulo.text = config.texto_buscando
		_reloj.text = _texto_apagar()
		_panel.show()


## «[T] apagar» en la PC; en el cel (sin tecla) «toca para cerrar».
func _texto_apagar() -> String:
	if PerfilCelular.tactil():
		return config.texto_apagar_tactil
	return config.texto_apagar % OS.get_keycode_string(config.tecla)


## Con el dedo: tocar el panel lo apaga (en el cel no hay tecla T).
func _al_tocar_panel(evento: InputEvent) -> void:
	# solo el «mouse» que el navegador saca del dedo (el toque crudo también
	# llega: si se atendieran los dos, el botón «prender» que aparece en su
	# lugar podría prenderlo de nuevo con el mismo dedo)
	if evento is InputEventMouseButton and evento.pressed and evento.button_index == MOUSE_BUTTON_LEFT \
			and estado != "apagado":
		_panel.accept_event()
		desactivar()


# --- elegir lugar -----------------------------------------------------------

func _foco() -> Node3D:
	var carro = jugador.get("carro")
	return carro if carro else jugador


func _elegir_lugar() -> void:
	_intentos = 0
	_probar_otro_lugar()


func _probar_otro_lugar() -> void:
	_intentos += 1
	if _intentos > config.intentos_max:
		push_warning("Streaming: no encontré lugar con banqueta; se reintenta al rato")
		_intentos = 0
	var desde := ciudad.a_real(_foco().global_position)
	var dmin := minf(config.distancia_min_m + config.extra_por_encontrado_m * encontrados, config.distancia_min_tope_m)
	var dmax := dmin + config.ventana_distancia_m
	var opciones: Array[int] = []
	var mas_cercano := -1
	var mejor := INF
	for i in lugares.cantidad():
		if _recientes.has(i):
			continue
		var p := lugares.posiciones[i]
		var d := Vector2(p.x - desde.x, p.z - desde.z).length()
		if d >= dmin and d <= dmax:
			opciones.append(i)
		elif absf(d - dmin) < mejor:
			mejor = absf(d - dmin)
			mas_cercano = i
	if opciones.is_empty() and mas_cercano >= 0:
		opciones.append(mas_cercano)
	if opciones.is_empty():
		_recientes.clear()
		return
	_lugar = opciones[_rng.randi_range(0, opciones.size() - 1)]
	_recientes.append(_lugar)
	while _recientes.size() > config.recientes_sin_repetir:
		_recientes.pop_front()
	_cambiar_estado("preparando")
	_pedir_cuadros_vista(lugares.posiciones[_lugar])


func _pedir_cuadros_vista(p: Vector3) -> void:
	var tam := ciudad.tamano_cuadro()
	var r := config.vista_radio_cuadros_m
	var necesarios := {}
	for i in range(floori((p.x - r) / tam), floori((p.x + r) / tam) + 1):
		for j in range(floori((p.z - r) / tam), floori((p.z + r) / tam) + 1):
			var k := Vector2i(i, j)
			if ciudad.existe_cuadro(k):
				necesarios[k] = RUTA_CUADRO % [i, j]
	for k in _cuadros_vista.keys():
		if not necesarios.has(k):
			_cuadros_vista[k].queue_free()
			_cuadros_vista.erase(k)
	_pendientes_vista.clear()
	for k in necesarios:
		if not _cuadros_vista.has(k):
			_pendientes_vista[k] = necesarios[k]


func _revisar_carga_vista() -> void:
	for k in _pendientes_vista.keys():
		if not _hilo_vista.has(k):
			# FuenteMapa: local ya está; en la web se baja (escena + relieve + intermedio)
			if not FuenteMapa.resueltos(FuenteMapa.archivos_cuadro(k), 60.0):
				continue
			var lista := FuenteMapa.ruta(_pendientes_vista[k])
			if lista.is_empty():
				_pendientes_vista.erase(k)
				continue
			_hilo_vista[k] = lista
			ResourceLoader.load_threaded_request(lista)
			continue
		var ruta: String = _hilo_vista[k]
		var st := ResourceLoader.load_threaded_get_status(ruta)
		if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		_pendientes_vista.erase(k)
		_hilo_vista.erase(k)
		if st == ResourceLoader.THREAD_LOAD_LOADED:
			var escena := ResourceLoader.load_threaded_get(ruta) as PackedScene
			if escena:
				var nodo: Node3D = escena.instantiate()
				_vp.add_child(nodo)   # el archivo ya trae la posición real
				_cuadros_vista[k] = nodo
				# mobiliario y árboles realistas (si no, salen los rombos del generador)
				get_tree().call_group("preparar_cuadros_ajenos", "preparar_ajeno", k, nodo)
				return  # uno por cuadro de juego: instanciar varios de golpe daba tirones
	if _pendientes_vista.is_empty():
		_ubicar_en_lugar()


## Punto de banqueta más cercano al lugar, en coordenadas reales (mini mundo).
func _ubicar_en_lugar() -> void:
	var ref := lugares.posiciones[_lugar]
	var mejor := config.radio_banqueta_m * config.radio_banqueta_m
	var punto := Vector3.ZERO
	var hay := false
	for k in _cuadros_vista:
		var nodo: Node3D = _cuadros_vista[k]
		var pts: PackedVector3Array = nodo.get_meta("banquetas", PackedVector3Array())
		var ref_local := nodo.to_local(ref)
		for i in range(0, pts.size() - 1, 2):
			var a := pts[i]
			var tramo := pts[i + 1] - a
			var largo := tramo.length()
			if largo < 3.0:
				continue
			var eje := tramo / largo
			var q := a + eje * clampf((ref_local - a).dot(eje), 1.2, largo - 1.2)
			var d := Vector2(q.x - ref_local.x, q.z - ref_local.z).length_squared()
			if d < mejor:
				mejor = d
				punto = nodo.to_global(q)
				hay = true
	if not hay:
		_probar_otro_lugar()
		return
	punto.y = Relieve.altura(punto.x, punto.z) + 0.26  # (el mini mundo va en coordenadas reales)
	objetivo_real = punto
	_t_lugar = 0.0
	_t_vista = config.vista_cada_s   # render inmediato
	_angulo_vista = _rng.randf() * TAU
	_espectadores = _rng.randi_range(config.espectadores_min, config.espectadores_max)
	_modelo.position = punto
	vecino.call("mover_a", punto, config.radio_colocar_m)
	_cambiar_estado("en_vivo")
	_pintar_pista()
	if _panel:
		_panel.show()


# --- ciclo ------------------------------------------------------------------

func _process(delta: float) -> void:
	match estado:
		"preparando":
			_revisar_carga_vista()
		"en_vivo":
			_t_lugar += delta
			var d := distancia_al_objetivo()
			if d <= config.radio_encontrar_m:
				_encontrado(d)
			elif _t_lugar >= config.minutos_por_lugar * 60.0:
				_elegir_lugar()
				if _pista:
					_pista.text = "Se aburrió de esperarte y cambió de lugar…"
			_actualizar_vista(delta)
			_actualizar_panel(d)
		"encontrado":
			_t_espera += delta
			_titulo.text = "● ¡LO ENCONTRASTE!"
			var frase := str(vecino.get("ultima_frase"))
			if not frase.is_empty():
				_pista.text = "«%s»" % frase
			if _t_espera >= config.espera_al_encontrar_s:
				_elegir_lugar()


## Metros (en el plano) del jugador (o su carro) a Vecino.
func distancia_al_objetivo() -> float:
	var p := ciudad.a_escena(objetivo_real) - _foco().global_position
	return Vector2(p.x, p.z).length()


func _encontrado(_d: float) -> void:
	var lejos_km := objetivo_real.length() / 1000.0
	var seg := config.seguidores_base + config.seguidores_por_racha * encontrados + int(config.seguidores_por_km * lejos_km)
	encontrados += 1
	Progreso.sumar("fama", config.fama_por_encontrar, "Encontraste el directo")
	Progreso.sumar("seguidores", seg, "Encontraste el directo")
	_t_espera = 0.0
	_cambiar_estado("encontrado")
	_barra.size.x = _barra_fondo.size.x
	_barra.color = config.color_caliente
	_termometro.text = "Encontrados: %d" % encontrados
	_reloj.text = "Ahorita se cambia de lugar…"


func _actualizar_vista(delta: float) -> void:
	_t_vista += delta
	if _t_vista < config.vista_cada_s:
		return
	_t_vista = 0.0
	# gira la cámara; si quedaría dentro de una pared, prueba el siguiente ángulo
	var cabeza := objetivo_real + Vector3.UP * config.vista_mira_altura_m
	var espacio := _camara.get_world_3d().direct_space_state
	var dir := Vector3.FORWARD
	var pos := cabeza
	var mejor := -1.0
	for i in 8:
		_angulo_vista += deg_to_rad(config.vista_giro_grados)
		var d := Vector3(sin(_angulo_vista), 0.0, cos(_angulo_vista))
		var deseada := objetivo_real + d * config.vista_distancia_m + Vector3.UP * config.vista_altura_m
		var choque := espacio.intersect_ray(PhysicsRayQueryParameters3D.create(cabeza, deseada)) if espacio else {}
		var libre := 1.0 if choque.is_empty() else cabeza.distance_to(choque["position"]) / cabeza.distance_to(deseada)
		if libre > mejor:
			mejor = libre
			dir = d
			pos = cabeza.lerp(deseada, minf(1.0, libre * 0.9) if libre < 1.0 else 1.0)
		if libre >= 1.0:
			break
	_camara.position = pos
	_camara.look_at(cabeza)
	_modelo.rotation.y = atan2(dir.x, dir.z)   # mira a la cámara (selfie)
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_espectadores = maxi(config.espectadores_min, _espectadores + _rng.randi_range(-40, 60))


# --- mini mundo ---------------------------------------------------------------

func _armar_mini_mundo() -> void:
	_vp = SubViewport.new()
	_vp.name = "VistaEnVivo"
	_vp.own_world_3d = true
	_vp.size = config.vista_tamano
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_vp.msaa_3d = Viewport.MSAA_DISABLED
	_vp.positional_shadow_atlas_size = 0
	add_child(_vp)
	var mundo := get_parent()
	var amb := mundo.get_node_or_null("Ambiente") as WorldEnvironment
	var we := WorldEnvironment.new()
	if amb and amb.environment:
		we.environment = amb.environment.duplicate()
		we.environment.fog_depth_begin = config.vista_lejos_m * 0.5
		we.environment.fog_depth_end = config.vista_lejos_m
	else:
		we.environment = Environment.new()
	_vp.add_child(we)
	var sol_main := mundo.get_node_or_null("Sol") as DirectionalLight3D
	var sol := DirectionalLight3D.new()
	sol.shadow_enabled = false
	if sol_main:
		sol.transform = sol_main.transform
		sol.light_energy = sol_main.light_energy
	_vp.add_child(sol)
	var suelo := MeshInstance3D.new()
	var plano := PlaneMesh.new()
	plano.size = Vector2.ONE * config.vista_lejos_m * 2.0
	suelo.mesh = plano
	var mat := StandardMaterial3D.new()
	mat.albedo_color = config.vista_suelo
	mat.roughness = 1.0
	suelo.material_override = mat
	suelo.position.y = 0.02
	_vp.add_child(suelo)
	_camara = Camera3D.new()
	_camara.fov = config.vista_fov
	_camara.far = config.vista_lejos_m
	_camara.near = 0.1
	_camara.current = true
	_vp.add_child(_camara)
	# copia del modelo (la escena sin ciudad no hace nada por sí sola)
	var escena := load(vecino.scene_file_path) as PackedScene
	_modelo = escena.instantiate() if escena else Node3D.new()
	_vp.add_child(_modelo)
	# el suelo sigue al lugar
	estado_cambiado.connect(func(e):
		if e == "en_vivo":
			# con relieve: un poco abajo del piso del lugar para no tapar la calle
			suelo.position = Vector3(objetivo_real.x, objetivo_real.y - 0.26 - (2.0 if Relieve.activo() else -0.02), objetivo_real.z))


# --- panel EN VIVO ---------------------------------------------------------------

func _contenedor_mecanicas() -> Control:
	var existente := get_tree().root.find_child("PanelMecanicas", true, false)
	if existente is Control:
		return existente
	var capa := CanvasLayer.new()
	capa.name = "CapaMecanicas"
	capa.layer = 4
	var caja := VBoxContainer.new()
	caja.name = "PanelMecanicas"
	caja.add_to_group("panel_mecanicas")
	caja.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	caja.add_theme_constant_override("separation", 8)
	capa.add_child(caja)
	get_parent().add_child(capa)
	return caja


func _armar_panel() -> void:
	var caja := _contenedor_mecanicas()
	_panel = PanelContainer.new()
	_panel.name = "Streaming"
	var estilo := StyleBoxFlat.new()
	estilo.bg_color = config.color_fondo
	estilo.set_corner_radius_all(6)
	estilo.set_content_margin_all(8)
	_panel.add_theme_stylebox_override("panel", estilo)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	_panel.add_child(v)
	_titulo = Label.new()
	_titulo.add_theme_color_override("font_color", config.color_vivo)
	v.add_child(_titulo)
	_imagen = TextureRect.new()
	_imagen.texture = _vp.get_texture()
	_imagen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_imagen.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_imagen.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	v.add_child(_imagen)
	_pista = Label.new()
	_pista.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_pista)
	_barra_fondo = ColorRect.new()
	_barra_fondo.color = Color(0.15, 0.15, 0.2, 0.9)
	_barra = ColorRect.new()
	_barra_fondo.add_child(_barra)
	v.add_child(_barra_fondo)
	_termometro = Label.new()
	v.add_child(_termometro)
	_reloj = Label.new()
	_reloj.add_theme_color_override("font_color", Color(0.75, 0.75, 0.8))
	v.add_child(_reloj)
	for l: Label in [_titulo, _pista, _termometro, _reloj]:
		l.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.03))
		l.add_theme_constant_override("outline_size", 4)
	caja.add_child(_panel)
	if PerfilCelular.tactil():
		# tocar el panel lo cierra: los controles táctiles lo dejan pasar
		_panel.mouse_filter = Control.MOUSE_FILTER_STOP
		_panel.add_to_group("tactil_libre")
		for n in _panel.find_children("*", "Control", true, false):
			(n as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		_panel.gui_input.connect(_al_tocar_panel)
	_boton_prender = Button.new()
	_boton_prender.name = "PrenderEnVivo"
	_boton_prender.focus_mode = Control.FOCUS_NONE
	_boton_prender.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var estilo_b := estilo.duplicate() as StyleBoxFlat
	_boton_prender.add_theme_stylebox_override("normal", estilo_b)
	_boton_prender.add_theme_stylebox_override("hover", estilo_b)
	_boton_prender.add_theme_stylebox_override("pressed", estilo_b)
	_boton_prender.add_theme_color_override("font_color", config.color_vivo)
	_boton_prender.add_theme_color_override("font_hover_color", config.color_vivo.lightened(0.3))
	_boton_prender.add_to_group("tactil_libre")   # los controles táctiles lo dejan pasar
	_boton_prender.pressed.connect(func() -> void:
		if estado == "apagado":
			activar())
	caja.add_child(_boton_prender)
	_panel.visible = estado != "apagado"
	_mostrar_estado()
	get_viewport().size_changed.connect(_ajustar_panel)
	_ajustar_panel()
	if estado == "en_vivo":
		_pintar_pista()


func _ajustar_panel() -> void:
	if _panel == null:
		return
	var tam := get_viewport().get_visible_rect().size
	var ancho := tam.x * config.ancho_panel_frac
	var letra := maxi(12, int(tam.y * config.letra_frac))
	var caja := _panel.get_parent() as Control
	if caja and caja.name == "PanelMecanicas" and caja.get_parent() is CanvasLayer:
		caja.position = Vector2.ONE * tam.y * config.margen_frac
	_panel.custom_minimum_size.x = ancho
	_imagen.custom_minimum_size = Vector2(ancho - 16, (ancho - 16) * config.vista_tamano.y / float(config.vista_tamano.x))
	_barra_fondo.custom_minimum_size = Vector2(ancho - 16, maxf(8.0, letra * 0.6))
	_barra.size.y = _barra_fondo.custom_minimum_size.y
	for l: Label in [_titulo, _pista, _termometro, _reloj]:
		l.add_theme_font_size_override("font_size", letra)
		l.custom_minimum_size.x = ancho - 16
	_reloj.add_theme_font_size_override("font_size", int(letra * 0.85))
	_boton_prender.add_theme_font_size_override("font_size", int(letra * 0.85))


func _pintar_pista() -> void:
	if _pista == null or _lugar < 0:
		return
	var texto := lugares.pistas[_lugar]
	var calle := lugares.calles[_lugar] if _lugar < lugares.calles.size() else ""
	if calle.is_empty():
		calle = _calle_cercana(objetivo_real)
	if not calle.is_empty():
		texto += " Sobre %s." % calle
	_pista.text = texto


## Nombre de calle ("n" del importador) más cercano, si el mapa ya lo trae.
func _calle_cercana(p: Vector3) -> String:
	var tam := ciudad.tamano_cuadro()
	var ruta := FuenteMapa.ruta(RUTA_INTERMEDIO % [floori(p.x / tam), floori(p.z / tam)])
	if ruta.is_empty() or not FileAccess.file_exists(ruta):
		return ""
	var datos = JSON.parse_string(FileAccess.get_file_as_string(ruta))
	if not datos is Dictionary:
		return ""
	var mejor := ""
	var dmin := 30.0
	var q := Vector2(p.x, p.z)
	for c in datos.get("calles", []):
		if not c.has("n") or str(c["n"]).is_empty():
			continue
		var s: Array = c["s"]
		var cerca := Geometry2D.get_closest_point_to_segment(q, Vector2(s[0], s[1]), Vector2(s[2], s[3]))
		if cerca.distance_to(q) < dmin:
			dmin = cerca.distance_to(q)
			mejor = c["n"]
	return mejor


func _actualizar_panel(d: float) -> void:
	if _panel == null:
		return
	_titulo.text = "● EN VIVO  ·  %s mirando" % _formato_miles(_espectadores)
	var nivel := 0
	for u in config.umbrales_m:
		if d <= u:
			nivel += 1
	var calor := clampf(1.0 - d / config.distancia_escala_m, 0.03, 1.0)
	_barra.size.x = _barra_fondo.size.x * calor
	_barra.color = config.color_frio.lerp(config.color_caliente, calor)
	_termometro.text = "Termómetro: %s" % config.etiquetas[mini(nivel, config.etiquetas.size() - 1)]
	_termometro.add_theme_color_override("font_color", _barra.color.lightened(0.35))
	var resta := maxf(0.0, config.minutos_por_lugar * 60.0 - _t_lugar)
	_reloj.text = "Cambia de lugar en %d:%02d  ·  %s" % [int(resta) / 60, int(resta) % 60,
		_texto_apagar()]


func _formato_miles(n: int) -> String:
	return ("%.1fk" % (n / 1000.0)) if n >= 1000 else str(n)
