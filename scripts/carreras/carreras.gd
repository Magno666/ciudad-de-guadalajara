class_name Carreras
extends Node3D
## Carreras clandestinas.
## - Un marcador (columna de luz + letrero) al inicio de cada RutaCarrera.
## - Llegas en carro, aprietas `iniciar_carrera` (E / botón X): parrilla con
##   1-3 rivales, cuenta 3-2-1 y a correr por los puntos de control (arcos),
##   con flecha sobre el carro hacia el siguiente, cronómetro y posición.
## - Ganar da Progreso.sumar("dinero"/"seguidores"); el mejor tiempo se guarda
##   en user://carreras.cfg. Se cancela si te bajas o te alejas de la ruta.
## Parámetros en recursos/carreras/config_carreras.tres; rutas en
## recursos/carreras/ruta_*.tres (scripts/carreras/generar_rutas.py).
## Prueba: godot res://escenas/Mundo.tscn -- --carrera-prueba=/ruta/foto.png [--carrera=0]

signal carrera_iniciada(ruta: RutaCarrera)
signal carrera_terminada(ruta: RutaCarrera, lugar: int, tiempo: float)
signal carrera_cancelada(ruta: RutaCarrera, motivo: String)

enum Estado { LIBRE, CUENTA, CORRIENDO }

const CARRO := preload("res://escenas/vehiculos/Carro.tscn")
const ACCION := "iniciar_carrera"

@export var config: ConfigCarreras
@export var ciudad: Ciudad
@export var jugador: Jugador

var estado := Estado.LIBRE
var ruta: RutaCarrera = null          ## la que se corre ahora
var tiempo := 0.0
var lugar := 1
var control := 0                      ## índice del siguiente punto de control
var s_jugador := 0.0
var pilotos: Array[PilotoCarrera] = []

var _raiz: Node3D                     ## en coordenadas reales: position = -origen
var _marcadores: Array[Node3D] = []
var _arco_actual: MeshInstance3D
var _arco_siguiente: MeshInstance3D
var _mat_control: StandardMaterial3D
var _mat_siguiente: StandardMaterial3D
var _mat_meta: StandardMaterial3D
var _flecha: MeshInstance3D
var _carro_jugador: Carro
var _cuenta := 0.0
var _i_jugador := 0
var _records := ConfigFile.new()
var _cercana: RutaCarrera = null      ## ruta cuyo marcador está cerca
var _al_alcance := false              ## … y tan cerca que ya se puede empezar
var _reloj_aviso := 0.0
var _limpiar: Array[Carro] = []
var _salida := {}                     ## Carro -> casilla de la parrilla (Vector3: lado, 0, s)
var _limpiar_t := 0.0

# UI
var _panel: VBoxContainer
var _titulo: Label
var _info: Label
var _centro: Label
var _resultado: Label
var _resultado_t := 0.0


func _ready() -> void:
	if config == null or ciudad == null or jugador == null:
		push_error("Carreras: falta config, ciudad o jugador")
		set_process(false)
		set_physics_process(false)
		return
	_registrar_accion()
	_records.load(config.archivo_records)
	_raiz = Node3D.new()
	_raiz.name = "EnCoordenadasReales"
	add_child(_raiz)
	_raiz.position = -ciudad.origen
	ciudad.origen_movido.connect(func(_d: Vector3) -> void: _raiz.position = -ciudad.origen)
	_armar_materiales()
	for r in config.rutas:
		_marcadores.append(_marcador(r))
	_arco_actual = _arco(_mat_control)
	_arco_siguiente = _arco(_mat_siguiente)
	_flecha = _armar_flecha()
	_armar_ui()
	if Array(OS.get_cmdline_user_args()).any(func(a: String) -> bool: return a.begins_with("--carrera-prueba=")):
		var prueba := Node.new()
		prueba.name = "PruebaCarreras"
		prueba.set_script(load("res://scripts/carreras/prueba_carreras.gd"))
		add_child(prueba)


func _registrar_accion() -> void:
	if InputMap.has_action(ACCION):
		return
	InputMap.add_action(ACCION)
	var tecla := InputEventKey.new()
	tecla.physical_keycode = config.tecla_iniciar
	InputMap.action_add_event(ACCION, tecla)
	var boton := InputEventJoypadButton.new()
	boton.button_index = config.boton_iniciar
	InputMap.action_add_event(ACCION, boton)


# ---------------------------------------------------------------- visuales

func _material(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = color
	m.disable_receive_shadows = true
	return m


func _armar_materiales() -> void:
	_mat_control = _material(config.color_control)
	_mat_siguiente = _material(config.color_siguiente)
	_mat_meta = _material(config.color_meta)


## Columna de luz + aro en el piso + letrero con el nombre.
func _marcador(r: RutaCarrera) -> Node3D:
	var n := Node3D.new()
	n.name = "Marcador_" + r.nombre.validate_node_name()
	var p := r.trazo[0]
	n.position = Vector3(p.x, Relieve.altura(p.x, p.y), p.y)  # (_raiz está en coordenadas reales)
	var col := MeshInstance3D.new()
	var cil := CylinderMesh.new()
	cil.top_radius = config.marcador_radio
	cil.bottom_radius = config.marcador_radio
	cil.height = config.marcador_alto
	cil.cap_top = false
	cil.cap_bottom = false
	cil.radial_segments = 16
	cil.rings = 1
	col.mesh = cil
	col.position.y = config.marcador_alto * 0.5
	col.material_override = _material(config.marcador_color)
	col.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	col.visibility_range_end = config.marcador_visible_hasta
	n.add_child(col)
	var aro := MeshInstance3D.new()
	var toro := TorusMesh.new()
	toro.inner_radius = config.marcador_radio * 1.6
	toro.outer_radius = config.marcador_radio * 1.6 + 0.4
	toro.rings = 24
	toro.ring_segments = 4
	aro.mesh = toro
	aro.position.y = 0.15
	aro.scale = Vector3(1, 0.15, 1)
	aro.material_override = _material(Color(config.marcador_color, 0.9))
	aro.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	aro.visibility_range_end = config.letrero_visible_hasta * 2.0
	n.add_child(aro)
	var letrero := Label3D.new()
	letrero.text = r.nombre
	letrero.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	letrero.font_size = config.letrero_tamano
	letrero.pixel_size = config.letrero_escala / 10.0
	letrero.outline_size = 16
	letrero.modulate = config.color_texto
	letrero.position.y = config.letrero_altura
	letrero.no_depth_test = false
	letrero.visibility_range_end = config.letrero_visible_hasta
	n.add_child(letrero)
	_raiz.add_child(n)
	return n


func _arco(mat: StandardMaterial3D) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var toro := TorusMesh.new()
	toro.rings = config.segmentos_arco
	toro.ring_segments = 6
	m.mesh = toro
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.visible = false
	_raiz.add_child(m)
	return m


## Coloca un arco en el punto de control `i` de la ruta actual.
func _poner_arco(arco: MeshInstance3D, i: int) -> void:
	if i >= ruta.controles.size():
		arco.visible = false
		return
	var s := ruta.controles[i]
	var r := radio_control(i)
	var toro := arco.mesh as TorusMesh
	toro.outer_radius = r
	toro.inner_radius = r - config.grosor_arco
	var p := ruta.punto_en(s)
	var d := ruta.direccion_en(s)
	var eje_y := Vector3(d.x, 0, d.y)            # el agujero del toro mira hacia la ruta
	var b := Basis(Vector3.UP, eje_y, Vector3.UP.cross(eje_y))
	arco.transform = Transform3D(b, Vector3(p.x, Relieve.altura(p.x, p.y) + r * config.altura_centro, p.y))
	arco.visible = true


func radio_control(i: int) -> float:
	var s := ruta.controles[i]
	return clampf(ruta.ancho_en(s) * 0.5 + config.margen_radio, config.radio_min, config.radio_max)


## Flecha (prisma de base triangular) que flota sobre el carro.
func _armar_flecha() -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var prisma := PrismMesh.new()
	prisma.size = Vector3(config.flecha_ancho * 2.0, config.flecha_largo, config.flecha_ancho * 0.5)
	m.mesh = prisma
	m.material_override = _material(config.flecha_color)
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.visible = false
	add_child(m)
	m.top_level = true
	return m


func _armar_ui() -> void:
	_panel = get_tree().root.find_child("PanelMecanicas", true, false) as VBoxContainer
	if _panel == null:
		var capa := CanvasLayer.new()
		capa.name = "CapaMecanicas"
		capa.layer = 4
		_panel = VBoxContainer.new()
		_panel.name = "PanelMecanicas"
		_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		capa.add_child(_panel)
		add_child(capa)
	var caja := VBoxContainer.new()
	caja.name = "Carrera"
	_panel.add_child(caja)
	_titulo = _etiqueta(caja)
	_info = _etiqueta(caja)
	var capa_centro := CanvasLayer.new()
	capa_centro.layer = 4
	add_child(capa_centro)
	_centro = _etiqueta(capa_centro)
	_centro.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_centro.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_centro.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_centro.add_theme_color_override("font_color", config.color_cuenta)
	_resultado = _etiqueta(capa_centro)
	_resultado.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_resultado.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_resultado.grow_horizontal = Control.GROW_DIRECTION_BOTH
	get_viewport().size_changed.connect(_ajustar_ui)
	_ajustar_ui()
	_pintar_ui()


func _etiqueta(padre: Node) -> Label:
	var l := Label.new()
	l.add_theme_color_override("font_color", config.color_texto)
	l.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.05))
	l.add_theme_constant_override("outline_size", 6)
	padre.add_child(l)
	return l


func _ajustar_ui() -> void:
	var alto := get_viewport().get_visible_rect().size.y
	var t := maxi(14, int(alto * config.tamano_letra))
	_titulo.add_theme_font_size_override("font_size", t)
	_info.add_theme_font_size_override("font_size", t)
	_centro.add_theme_font_size_override("font_size", maxi(32, int(alto * config.tamano_cuenta)))
	_centro.add_theme_constant_override("outline_size", maxi(8, int(alto * 0.012)))
	_resultado.add_theme_font_size_override("font_size", maxi(20, int(alto * config.tamano_resultado)))
	_resultado.offset_top = alto * 0.16
	if _panel.get_parent() is CanvasLayer and _panel.get_parent().name == "CapaMecanicas":
		_panel.offset_left = alto * 0.03
		_panel.offset_top = alto * 0.02


# ---------------------------------------------------------------- entrada

func _unhandled_input(evento: InputEvent) -> void:
	if not evento.is_action_pressed(ACCION) or estado != Estado.LIBRE:
		return
	if _cercana and _al_alcance and jugador.carro != null:
		get_viewport().set_input_as_handled()
		iniciar(_cercana)


## Arranca la carrera `r` con el carro que maneja el jugador.
func iniciar(r: RutaCarrera) -> void:
	if estado != Estado.LIBRE or jugador.carro == null:
		return
	_quitar_rivales_ya()
	ruta = r
	_carro_jugador = jugador.carro
	_carro_jugador.conductor_bajo.connect(_al_bajarse, CONNECT_ONE_SHOT)
	var org := _org()
	# parrilla: jugador en la primera fila a la derecha; rivales en las demás casillas
	var casillas := _parrilla()
	_salida.clear()
	_colocar_en(_carro_jugador, casillas[0], org)
	pilotos.clear()
	var cuantos := config.rivales
	if r.rivales >= 0:
		cuantos = r.rivales
	elif not r.nombres_rivales.is_empty():
		cuantos = r.nombres_rivales.size()
	var n := clampi(cuantos, 0, mini(3, casillas.size() - 1))
	for k in n:
		var c: Carro = CARRO.instantiate()
		if not config.modelos_rivales.is_empty():
			c.modelo = config.modelos_rivales[k % config.modelos_rivales.size()]
		if k < config.colores_rivales.size():
			c.pintura = config.colores_rivales[k]
		c.name = "Rival%d" % (k + 1)
		c.set_meta("motor", true)  # que el autoload Sonido le dé voz de motor
		_raiz.get_parent().add_child(c)
		if k < r.nombres_rivales.size() and r.nombres_rivales[k] != "":
			c.add_child(_letrero_rival(r.nombres_rivales[k], c.pintura if c.pintura.a > 0.0 else Color.WHITE))
		var cas: Vector3 = casillas[k + 1]
		_colocar_en(c, cas, org)
		var hab := randf_range(config.habilidad_min, config.habilidad_max)
		var carril := config.carriles[k % config.carriles.size()] if not config.carriles.is_empty() else 0.1
		var p := PilotoCarrera.new(c, r, config, cas.z, carril, hab)
		p.nombre = c.name
		pilotos.append(p)
	for m in _marcadores:
		m.visible = false
	tiempo = 0.0
	control = 0
	s_jugador = casillas[0].z
	_i_jugador = r.tramo_en(s_jugador)
	_cuenta = config.cuenta_regresiva * config.segundos_por_numero
	estado = Estado.CUENTA
	_poner_arco(_arco_actual, 0)
	_poner_arco(_arco_siguiente, 1)
	_flecha.visible = true
	_pintar_ui()
	carrera_iniciada.emit(r)


## Nombre flotando sobre un rival (misiones con rivales con nombre).
func _letrero_rival(texto: String, color: Color) -> Label3D:
	var l := Label3D.new()
	l.name = "Nombre"
	l.text = texto
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = true
	l.pixel_size = config.letrero_rival_tamano
	l.font_size = 48
	l.outline_size = 12
	l.modulate = Color(color.lightened(0.35), 1.0)
	l.position.y = config.letrero_rival_altura
	return l


## Casillas de salida: Vector3(desvío lateral, 0, s sobre el trazo).
func _parrilla() -> Array[Vector3]:
	var lista: Array[Vector3] = []
	for k in 4:
		var fila := k / 2
		var s := maxf(config.distancia_parrilla - fila * config.separacion_filas, 2.0)
		# dos columnas con espacio para abrir la puerta y bajarse
		var col := clampf(ruta.ancho_en(s) * config.columna_fraccion, config.columna_min, config.columna_max)
		lista.append(Vector3(col if k % 2 == 0 else -col, 0.0, s))
	return lista


func _colocar_en(c: Carro, casilla: Vector3, org: Vector2) -> void:
	_salida[c] = casilla
	var dir := ruta.direccion_en(casilla.z)
	var p := ruta.punto_en(casilla.z) + Vector2(-dir.y, dir.x) * casilla.x
	var t := RutaCarrera.sobre_piso(p, dir, config.altura_riel + 0.05, org)
	c.global_transform = t
	# un carro que ya anda en el mundo a veces no se deja mover con solo el nodo
	PhysicsServer3D.body_set_state(c.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, t)
	c.linear_velocity = Vector3.ZERO
	c.angular_velocity = Vector3.ZERO


## En la cuenta: si algún carro se movió de su casilla, de regreso.
func _sostener_en_parrilla(org: Vector2) -> void:
	for c in _todos_los_carros():
		if not _salida.has(c):
			continue
		var casilla: Vector3 = _salida[c]
		var dir := ruta.direccion_en(casilla.z)
		var p := ruta.punto_en(casilla.z) + Vector2(-dir.y, dir.x) * casilla.x
		var real := c.global_position + Vector3(org.x, 0, org.y)
		if Vector2(real.x, real.z).distance_to(p) > 0.5:
			_colocar_en(c, casilla, org)
		else:
			c.linear_velocity = Vector3(0.0, c.linear_velocity.y, 0.0)
			c.angular_velocity = Vector3.ZERO


func _todos_los_carros() -> Array[Carro]:
	var l: Array[Carro] = []
	if is_instance_valid(_carro_jugador):
		l.append(_carro_jugador)
	for p in pilotos:
		if is_instance_valid(p.carro):
			l.append(p.carro)
	return l


func _org() -> Vector2:
	return Vector2(ciudad.origen.x, ciudad.origen.z)


# ---------------------------------------------------------------- cada cuadro

func _physics_process(delta: float) -> void:
	_limpiar_rivales(delta)
	match estado:
		Estado.LIBRE:
			_reloj_aviso += delta
			if _reloj_aviso > 0.25:
				_reloj_aviso = 0.0
				_buscar_marcador()
		Estado.CUENTA:
			AvisoAccion.ocultar("carreras")
			_paso_cuenta(delta)
		Estado.CORRIENDO:
			_paso_carrera(delta)


func _process(delta: float) -> void:
	if _resultado_t > 0.0:
		_resultado_t -= delta
		_resultado.modulate.a = clampf(_resultado_t, 0.0, 1.0)
	if estado != Estado.LIBRE and is_instance_valid(_carro_jugador):
		_mover_flecha()


func _buscar_marcador() -> void:
	_cercana = null
	_al_alcance = false
	var foco: Node3D = jugador.carro if jugador.carro else jugador
	var p := ciudad.a_real(foco.global_position)
	var dmin := config.radio_aviso
	for r in config.rutas:
		var d := Vector2(p.x, p.z).distance_to(r.trazo[0])
		if d < dmin:
			dmin = d
			_cercana = r
	_al_alcance = _cercana != null and dmin <= config.radio_activar
	if estado == Estado.LIBRE and _al_alcance:
		if jugador.carro:
			AvisoAccion.mostrar("carreras", OS.get_keycode_string(config.tecla_iniciar), "Correr: " + _cercana.nombre, 2, "carrera")
		else:
			AvisoAccion.mostrar("carreras", "", "Súbete a un carro para correr " + _cercana.nombre, 1, "carrera")
	else:
		AvisoAccion.ocultar("carreras")
	_pintar_ui()


func _paso_cuenta(delta: float) -> void:
	_cuenta -= delta
	if not _sigue_en_su_carro():
		return
	# nadie se mueve en la cuenta (freeze no sirve: VehicleBody3D congelado da NaN)
	_sostener_en_parrilla(_org())
	if _cuenta > 0.0:
		_centro.text = str(ceili(_cuenta / config.segundos_por_numero))
		return
	_centro.text = "¡ARRANCA!"
	for c in _todos_los_carros():
		c.sleeping = false
	estado = Estado.CORRIENDO
	_pintar_ui()


func _paso_carrera(delta: float) -> void:
	tiempo += delta
	if _cuenta > -config.segundos_arranca:
		_cuenta -= delta
		if _cuenta <= -config.segundos_arranca:
			_centro.text = ""
	if not _sigue_en_su_carro():
		return
	var org := _org()
	var pos := _carro_jugador.global_position
	var p := Vector2(pos.x, pos.z) + org
	# avance del jugador (no puede brincarse el siguiente punto de control)
	var pr := ruta.proyectar(p, maxi(_i_jugador - 2, 0), config.ventana_proyeccion)
	var tope := ruta.controles[control] + 5.0
	if pr.y < config.distancia_cancelar:
		s_jugador = minf(pr.x, tope)
		_i_jugador = ruta.tramo_en(s_jugador)
	var lejos := _distancia_a_ruta(p)
	if lejos > config.distancia_cancelar:
		cancelar("Te saliste de la ruta")
		return
	# rivales
	for pil in pilotos:
		var ya := pil.terminado
		pil.paso(delta, org, s_jugador, pos, true)
		if pil.terminado and not ya:
			pil.tiempo = tiempo
	# punto de control
	var cp := ruta.punto_en(ruta.controles[control])
	if p.distance_to(cp) < radio_control(control) + 1.0:
		control += 1
		if control >= ruta.controles.size():
			_terminar()
			return
		_poner_arco(_arco_actual, control)
		_poner_arco(_arco_siguiente, control + 1)
		_arco_actual.material_override = _mat_meta if control == ruta.controles.size() - 1 else _mat_control
	# posición
	lugar = 1
	for pil in pilotos:
		if pil.terminado or pil.s > s_jugador:
			lugar += 1
	# el texto se rehace ~10 veces por segundo, no cada cuadro
	_reloj_aviso += delta
	if _reloj_aviso > 0.1:
		_reloj_aviso = 0.0
		_pintar_ui(lejos > config.distancia_aviso)


## Distancia (m) de `p` real al trazo, buscando cerca del avance del jugador.
func _distancia_a_ruta(p: Vector2) -> float:
	return ruta.proyectar(p, maxi(_i_jugador - config.ventana_proyeccion, 0), config.ventana_proyeccion * 2).y


func _sigue_en_su_carro() -> bool:
	if not is_instance_valid(_carro_jugador) or jugador.carro != _carro_jugador:
		cancelar("Te bajaste del carro")
		return false
	return true


func _al_bajarse(_quien: Node3D) -> void:
	if estado != Estado.LIBRE:
		cancelar("Te bajaste del carro")


func _mover_flecha() -> void:
	var c := _carro_jugador
	_flecha.global_position = c.global_position + Vector3.UP * config.flecha_altura
	if ruta == null or control >= ruta.controles.size():
		return
	var cp := ruta.punto_en(ruta.controles[control])
	var real := ciudad.a_real(c.global_position)
	var d := Vector3(cp.x - real.x, 0, cp.y - real.z)
	if d.length_squared() < 0.01:
		return
	d = d.normalized()
	# el prisma apunta a +Y: se acuesta hacia el punto de control y se inclina
	# hacia la cámara (detrás y más abajo) para que se lea como flecha
	var a := deg_to_rad(config.flecha_inclinacion)
	var y := d * cos(a) + Vector3.UP * sin(a)
	var z := -(Vector3.UP * cos(a) - d * sin(a))
	_flecha.global_basis = Basis(y.cross(z), y, z)


func _terminar() -> void:
	var t := tiempo
	var r := ruta
	var nombre := r.nombre
	var lugar_final := 1
	for pil in pilotos:
		if pil.terminado:
			lugar_final += 1
	var clave := r.resource_path.get_file().get_basename() if r.resource_path else nombre
	var anterior := float(_records.get_value("mejores", clave, 0.0))
	var record := anterior <= 0.0 or t < anterior
	if record:
		_records.set_value("mejores", clave, t)
		_records.save(config.archivo_records)
	var txt := "%s° lugar · %s" % [lugar_final, formato(t)]
	if record:
		txt += "  ¡Récord!"
	if lugar_final == 1:
		_mostrar_resultado("¡GANASTE!\n" + txt, Color(0.5, 1.0, 0.45))
		Progreso.sumar("dinero", r.premio_dinero, "Ganaste la carrera")
		Progreso.sumar("seguidores", r.premio_seguidores, "Ganaste: " + nombre)
	else:
		_mostrar_resultado("Llegaste\n" + txt, config.color_texto)
		if config.premio_participar_seguidores > 0:
			Progreso.sumar("seguidores", config.premio_participar_seguidores, "Corriste: " + nombre)
	print("carrera: %s terminada, lugar %d, %.2f s (récord=%s)" % [nombre, lugar_final, t, record])
	lugar = lugar_final
	_fin()
	carrera_terminada.emit(r, lugar_final, t)


func cancelar(motivo: String) -> void:
	if estado == Estado.LIBRE:
		return
	var r := ruta
	_mostrar_resultado("Carrera cancelada\n" + motivo, Color(1.0, 0.5, 0.4))
	print("carrera: cancelada (%s)" % motivo)
	_fin()
	carrera_cancelada.emit(r, motivo)


func _fin() -> void:
	estado = Estado.LIBRE
	_centro.text = ""
	_arco_actual.visible = false
	_arco_siguiente.visible = false
	_arco_actual.material_override = _mat_control
	_flecha.visible = false
	if is_instance_valid(_carro_jugador) and _carro_jugador.conductor_bajo.is_connected(_al_bajarse):
		_carro_jugador.conductor_bajo.disconnect(_al_bajarse)
	_carro_jugador = null
	_salida.clear()
	for pil in pilotos:
		if is_instance_valid(pil.carro):
			if not pil.fisica:
				pil.carro.process_mode = Node.PROCESS_MODE_INHERIT
			pil.carro.acelerador = 0.0
			pil.carro.freno_mano = true
			_limpiar.append(pil.carro)
	pilotos.clear()
	_limpiar_t = config.segundos_limpiar
	for m in _marcadores:
		m.visible = true
	ruta = null
	_pintar_ui()


func _limpiar_rivales(delta: float) -> void:
	if _limpiar.is_empty():
		return
	_limpiar_t -= delta
	if _limpiar_t <= 0.0:
		_quitar_rivales_ya()


func _quitar_rivales_ya() -> void:
	for c in _limpiar:
		if is_instance_valid(c) and c.conductor == null:
			c.queue_free()
	_limpiar.clear()


func _mostrar_resultado(texto: String, color: Color) -> void:
	_resultado.text = texto
	_resultado.add_theme_color_override("font_color", color)
	_resultado_t = config.segundos_resultado
	_resultado.modulate.a = 1.0


func _pintar_ui(saliendo := false) -> void:
	if estado == Estado.LIBRE:
		if _cercana:
			_titulo.text = _cercana.nombre
			var rec := mejor_tiempo(_cercana)
			var linea := "Súbete a un carro para correr"
			if jugador.carro:
				linea = ((config.texto_iniciar_tactil if PerfilCelular.tactil() else "Aprieta %s para correr") % OS.get_keycode_string(config.tecla_iniciar)) if _al_alcance \
					else "Acércate a la luz para correr"
			_info.text = linea + ("\nRécord " + formato(rec) if rec > 0.0 else "")
		else:
			_titulo.text = ""
			_info.text = ""
		_panel.get_node("Carrera").visible = _cercana != null
		return
	_panel.get_node("Carrera").visible = true
	_titulo.text = ruta.nombre
	var rec := mejor_tiempo(ruta)
	_info.text = "Tiempo %s\nLugar %d/%d   ·   Control %d/%d%s%s" % [formato(tiempo), lugar, pilotos.size() + 1,
		mini(control + 1, ruta.controles.size()), ruta.controles.size(),
		("\nRécord " + formato(rec)) if rec > 0.0 else "",
		"\n¡Regresa a la ruta!" if saliendo else ""]


func mejor_tiempo(r: RutaCarrera) -> float:
	var clave := r.resource_path.get_file().get_basename() if r.resource_path else r.nombre
	return float(_records.get_value("mejores", clave, 0.0))


static func formato(t: float) -> String:
	var m := int(t) / 60
	return "%d:%05.2f" % [m, t - m * 60]
