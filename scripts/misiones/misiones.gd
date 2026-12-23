class_name Misiones
extends Node3D
## Sistema de misiones basado en datos (ver docs/misiones.md).
## Cada misión es un recurso `Mision` (recursos/misiones/mision_*.tres) con
## pasos `PasoMision`: ir_a, llegar_en_carro, hablar, esperar_en_lugar,
## recoger, escapar (usa Busqueda) y carrera (usa Carreras). Se empieza con la
## tecla de acción (E) junto a la columna AMARILLA; premios solo por Progreso;
## las hechas se guardan en user://misiones.cfg.
## Todo en coordenadas REALES: lo del mundo cuelga de un nodo con
## position = -Ciudad.origen (el recentrado no lo toca).

signal mision_iniciada(m: Mision)
signal paso_cambiado(m: Mision, indice: int)
signal mision_cumplida(m: Mision)
signal mision_fallida(m: Mision, motivo: String)

const ACCION := "accion_mision"
const ACCION_2 := "accion_mision_2"
const SALTAR := "saltar_dialogo"
const ABANDONAR := "abandonar_mision"

@export var config: ConfigMisiones
@export var ciudad: Ciudad
@export var jugador: Jugador
@export var busqueda: Busqueda
@export var carreras: Carreras
@export var vecino: Node3D                  ## sus `frases` para {frase}

var activa: Mision = null
var paso: PasoMision = null
var paso_i := -1
var t_paso := 0.0
var conteo := 0.0                                ## esperar_en_lugar: segundos acumulados
var interrupciones := 0                          ## veces que un critico te reinició el conteo
var rebatidos := 0
var dialogo: DialogoMision

var _hechas := ConfigFile.new()
var _raiz: Node3D
const ALTO_PIE := 0.1  ## criticos: a qué altura sobre el terreno caminan
var _marcadores := {}                            ## Mision -> Node3D
var _cercana: Mision = null
var _al_alcance := false
var _reloj_busca := 0.0
var _reloj_panel := 0.0
var _objetivo: Node3D                            ## columna + aro del objetivo
var _flecha: MeshInstance3D
var _reliquia: Node3D
var _criticos: Array[Dictionary] = []              ## {nodo: Node3D, huye: float}
var _t_critico := 0.0
var _ruta_carrera: RutaCarrera = null
var _carrera_pedida := false
var _azar := RandomNumberGenerator.new()
var _mat_amarillo: StandardMaterial3D
var _mat_gris: StandardMaterial3D

# UI
var _caja: VBoxContainer
var _p_titulo: Label
var _p_objetivo: Label
var _p_extra: Label
var _grande: Label                               ## "MISIÓN CUMPLIDA" / "MISIÓN FALLIDA"
var _grande_sub: Label
var _grande_t := 0.0
var _titulo: Label                               ## nombre de la misión al empezar
var _titulo_t := 0.0
var _aviso: Label
var _aviso_t := 0.0


func _ready() -> void:
	if config == null or ciudad == null or jugador == null:
		push_error("Misiones: falta config, ciudad o jugador")
		set_process(false)
		return
	_azar.randomize()
	_registrar_acciones()
	add_to_group("botones_tactiles")   # seguir / saltar / abandonar con el dedo
	_hechas.load(config.archivo)
	_raiz = Node3D.new()
	_raiz.name = "EnCoordenadasReales"
	add_child(_raiz)
	_raiz.position = -ciudad.origen
	ciudad.origen_movido.connect(func(_d: Vector3) -> void: _raiz.position = -ciudad.origen)
	if config.rivales:
		# el nombre de cada rival en los diálogos, con su color (si el modo no trae otro)
		var colores := config.colores_hablantes.duplicate()
		for r in config.rivales.colores:
			if not colores.has(r):
				colores[r] = config.rivales.colores[r]
		config.colores_hablantes = colores
	_mat_amarillo = _material(config.marcador_color)
	_mat_gris = _material(config.marcador_color_bloqueado)
	for m in config.misiones:
		_marcadores[m] = _marcador(m)
	_objetivo = _armar_objetivo()
	_flecha = _armar_flecha()
	_armar_ui()
	dialogo = DialogoMision.new()
	dialogo.name = "Dialogo"
	dialogo.config = config
	add_child(dialogo)
	dialogo.terminado.connect(_al_terminar_dialogo)
	if carreras:
		carreras.carrera_terminada.connect(_al_terminar_carrera)
		carreras.carrera_cancelada.connect(_al_cancelar_carrera)
	if busqueda:
		busqueda.atrapado.connect(_al_ser_atrapado)
	Progreso.cambio.connect(func(k: String, _v: int, _d: int, _m: String) -> void:
		if k == "fama":
			_pintar_marcadores())
	_pintar_marcadores()
	if Array(OS.get_cmdline_user_args()).any(func(a: String) -> bool: return a.begins_with("--misiones-prueba=")):
		var prueba := Node.new()
		prueba.name = "PruebaMisiones"
		prueba.set_script(load("res://scripts/misiones/prueba_misiones.gd"))
		add_child(prueba)


func _registrar_acciones() -> void:
	var lista := [[ACCION, config.tecla_accion, config.boton_accion], [ACCION_2, config.tecla_accion_2, -1],
		[SALTAR, config.tecla_saltar, config.boton_saltar], [ABANDONAR, config.tecla_abandonar, -1]]
	for a in lista:
		if InputMap.has_action(a[0]):
			continue
		InputMap.add_action(a[0])
		var tecla := InputEventKey.new()
		tecla.physical_keycode = a[1]
		InputMap.action_add_event(a[0], tecla)
		if a[2] >= 0:
			var boton := InputEventJoypadButton.new()
			boton.button_index = a[2]
			InputMap.action_add_event(a[0], boton)


# ---------------------------------------------------------------- consulta

func hecha(m: Mision) -> bool:
	return bool(_hechas.get_value("hechas", m.id, false))


func desbloqueada(m: Mision) -> bool:
	return Progreso.valor("fama") >= m.fama_minima


func _foco() -> Node3D:
	return jugador.carro if jugador.carro else jugador


func posicion_real() -> Vector3:
	return ciudad.a_real(_foco().global_position)


## Posición REAL de los datos (x, z; su y = altura sobre el piso, casi siempre 0)
## puesta sobre el terreno (relieve, docs/relieve.md). _raiz está en coordenadas reales.
func _en_piso(real: Vector3) -> Vector3:
	return Vector3(real.x, Relieve.altura(real.x, real.z) + real.y, real.z)


func _distancia(real: Vector3) -> float:
	var p := posicion_real()
	return Vector2(p.x - real.x, p.z - real.z).length()


# ---------------------------------------------------------------- visuales

func _material(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = color
	m.disable_receive_shadows = true
	return m


func _cilindro(radio: float, alto: float, mat: Material, hasta: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = radio
	c.bottom_radius = radio
	c.height = alto
	c.cap_top = false
	c.cap_bottom = false
	c.radial_segments = 16
	c.rings = 1
	mi.mesh = c
	mi.position.y = alto * 0.5
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = hasta
	return mi


func _letrero(texto: String, alto: float, hasta: float, tam: int) -> Label3D:
	var l := Label3D.new()
	l.text = texto
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.font_size = tam
	l.pixel_size = config.letrero_escala / 10.0
	l.outline_size = 16
	l.modulate = config.color_texto
	l.position.y = alto
	l.visibility_range_end = hasta
	return l


## Columna amarilla + letrero con el nombre de la misión.
func _marcador(m: Mision) -> Node3D:
	var n := Node3D.new()
	n.name = "Mision_" + m.id.validate_node_name()
	n.position = _en_piso(m.inicio)
	n.add_child(_cilindro(config.marcador_radio, config.marcador_alto, _mat_amarillo, config.marcador_visible_hasta))
	var aro := MeshInstance3D.new()
	var toro := TorusMesh.new()
	toro.inner_radius = config.marcador_radio * 1.5
	toro.outer_radius = config.marcador_radio * 1.5 + 0.3
	toro.rings = 24
	toro.ring_segments = 4
	aro.mesh = toro
	aro.position.y = 0.2
	aro.scale = Vector3(1, 0.15, 1)
	aro.material_override = _material(Color(config.marcador_color, 0.9))
	aro.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	aro.visibility_range_end = config.letrero_visible_hasta * 2.0
	n.add_child(aro)
	n.add_child(_letrero(m.titulo, config.letrero_altura, config.letrero_visible_hasta, config.letrero_tamano))
	_raiz.add_child(n)
	return n


func _pintar_marcadores() -> void:
	for m: Mision in _marcadores:
		var n: Node3D = _marcadores[m]
		n.visible = activa == null and (m.repetible or not hecha(m))
		var ok := desbloqueada(m)
		(n.get_child(0) as MeshInstance3D).material_override = _mat_amarillo if ok else _mat_gris
		var l := n.get_child(2) as Label3D
		l.text = m.titulo if ok else "%s\n(Fama %d)" % [m.titulo, m.fama_minima]


## Objetivo: cilindro bajo tipo "checkpoint" + faro delgado que se ve de lejos.
func _armar_objetivo() -> Node3D:
	var n := Node3D.new()
	n.name = "Objetivo"
	var mat := _material(config.objetivo_color)
	n.add_child(_cilindro(1.0, config.objetivo_alto, mat, config.objetivo_visible_hasta))
	n.add_child(_cilindro(config.objetivo_faro_radio, config.objetivo_faro_alto, mat, config.objetivo_visible_hasta))
	n.add_child(_letrero("", config.objetivo_alto + 2.0, config.letrero_visible_hasta, config.letrero_tamano))
	n.visible = false
	_raiz.add_child(n)
	return n


## `alto` = alto del cilindro (bajito en zonas donde hay que quedarse: no tiñe la vista).
func _poner_objetivo(lugar: Vector3, radio: float, texto: String, alto: float) -> void:
	_objetivo.position = _en_piso(lugar)
	var mi := _objetivo.get_child(0) as MeshInstance3D
	var c := mi.mesh as CylinderMesh
	c.top_radius = radio
	c.bottom_radius = radio
	c.height = alto
	mi.position.y = alto * 0.5
	# en "recoger" el faro empieza arriba de la reliquia (si no, la tapa)
	var faro := _objetivo.get_child(1) as MeshInstance3D
	var base := config.objeto_altura + config.objeto_tamano + 1.0 if paso and paso.tipo == "recoger" else 0.0
	faro.position.y = config.objetivo_faro_alto * 0.5 + base
	(_objetivo.get_child(2) as Label3D).text = texto
	_objetivo.visible = true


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


func _mover_flecha(destino_real: Vector3) -> void:
	var f := _foco()
	var alto := config.flecha_altura_carro if jugador.carro else config.flecha_altura_pie
	_flecha.global_position = f.global_position + Vector3.UP * alto
	var real := ciudad.a_real(f.global_position)
	var d := Vector3(destino_real.x - real.x, 0, destino_real.z - real.z)
	if d.length_squared() < 0.01:
		return
	d = d.normalized()
	var a := deg_to_rad(config.flecha_inclinacion)
	var y := d * cos(a) + Vector3.UP * sin(a)
	var z := -(Vector3.UP * cos(a) - d * sin(a))
	_flecha.global_basis = Basis(y.cross(z), y, z)


func _armar_reliquia(lugar: Vector3, nombre: String) -> Node3D:
	var n := Node3D.new()
	n.name = "Reliquia"
	n.position = _en_piso(lugar) + Vector3.UP * config.objeto_altura
	var mi := MeshInstance3D.new()
	var prisma := PrismMesh.new()
	prisma.size = Vector3.ONE * config.objeto_tamano
	mi.mesh = prisma
	var mat := StandardMaterial3D.new()
	mat.albedo_color = config.objeto_color
	mat.emission_enabled = true
	mat.emission = config.objeto_color
	mat.emission_energy_multiplier = config.objeto_brillo
	mat.metallic = 0.6
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(mi)
	var abajo := mi.duplicate() as MeshInstance3D   # rombo: dos prismas
	abajo.rotation.x = PI
	abajo.position.y = -config.objeto_tamano
	n.add_child(abajo)
	n.add_child(_letrero(nombre, config.objeto_tamano + 0.6, config.objeto_letrero_hasta, config.objeto_letrero_tamano))
	_raiz.add_child(n)
	return n


# ---------------------------------------------------------------- criticos

func _nuevo_critico() -> void:
	var yo := posicion_real()
	var ang := _azar.randf() * TAU
	var n := Node3D.new()
	n.name = "Critico"
	n.position = _en_piso(Vector3(yo.x + cos(ang) * paso.criticos_radio_aparicion, ALTO_PIE, yo.z + sin(ang) * paso.criticos_radio_aparicion))
	var mi := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = config.critico_radio
	cap.height = config.critico_alto
	cap.radial_segments = 8
	cap.rings = 2
	mi.mesh = cap
	mi.position.y = config.critico_alto * 0.5
	var mat := StandardMaterial3D.new()
	mat.albedo_color = config.critico_color
	mi.material_override = mat
	n.add_child(mi)
	var l := Label3D.new()
	l.text = (config.critico_nombres[_azar.randi_range(0, config.critico_nombres.size() - 1)] if not config.critico_nombres.is_empty() else "CRÍTICO") + "\n" + (config.critico_frases[_azar.randi_range(0, config.critico_frases.size() - 1)] if not config.critico_frases.is_empty() else "")
	var rival := _rival_al_azar()
	if rival != "":
		# un rival con nombre parodia y una de sus frases (recursos/personajes/rivales.tres)
		l.text = rival + "\n" + config.rivales.frase(rival, 0, _azar)
		l.width = 1500.0
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.font_size = int(config.critico_letrero_tamano * 0.6)
		l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		mat.albedo_color = config.rivales.color(rival, config.critico_color).darkened(0.35)
		n.set_meta("rival", rival)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	if rival == "":
		l.font_size = config.critico_letrero_tamano
	l.pixel_size = config.letrero_escala / 10.0
	l.outline_size = 12
	l.modulate = Color(1.0, 0.55, 0.9)
	l.position.y = config.critico_alto + 0.55
	n.add_child(l)
	# CRÍTICO, MOLESTO o CRÍTICO MAYOR realista según el nombre del letrero
	# (docs/criticos.md); la cápsula se queda oculta para quien no tenga cuerpo
	var critico := CriticoNPC.crear(l.text.get_slice("\n", 0))
	if critico:
		mi.visible = false
		n.add_child(critico)
		l.position.y = critico.alto() + 0.35
	_raiz.add_child(n)
	_criticos.append({"nodo": n, "huye": -1.0})


## Un rival de paso.criticos_rivales que exista en ConfigMisiones.rivales ("" = ninguno).
func _rival_al_azar() -> String:
	if config.rivales == null or paso == null or paso.criticos_rivales.is_empty():
		return ""
	var lista := Array(paso.criticos_rivales).filter(func(r: String) -> bool: return config.rivales.tiene(r))
	return lista[_azar.randi_range(0, lista.size() - 1)] if not lista.is_empty() else ""


func _mover_criticos(delta: float) -> void:
	var yo := posicion_real()
	var vivos := 0
	for h in _criticos.duplicate():
		var n: Node3D = h["nodo"]
		var hacia := Vector3(yo.x - n.position.x, 0, yo.z - n.position.z)
		var d := hacia.length()
		if h["huye"] >= 0.0:
			h["huye"] -= delta
			if d > 0.01:
				n.position -= hacia / d * config.critico_velocidad_huir * delta
			if h["huye"] < 0.0:
				n.queue_free()
				_criticos.erase(h)
			continue
		vivos += 1
		if d > 0.01:
			n.position += hacia / d * minf(paso.criticos_velocidad * delta, d)
			n.rotation.y = atan2(hacia.x, hacia.z)
		n.position.y = lerpf(n.position.y, _en_piso(Vector3(n.position.x, ALTO_PIE, n.position.z)).y, minf(1.0, delta * 4.0))
		if d < paso.criticos_radio_tocar:
			_interrumpir(h)
	_t_critico -= delta
	if _t_critico <= 0.0 and vivos < paso.criticos_max:
		_nuevo_critico()
		_t_critico = paso.criticos_cada_s


func _huir(h: Dictionary) -> void:
	h["huye"] = config.critico_segundos_huir
	var n: Node3D = h["nodo"]
	(n.get_child(1) as Label3D).text = "¡...!"


func _interrumpir(h: Dictionary) -> void:
	interrupciones += 1
	conteo = 0.0
	_huir(h)
	_avisar("¡Una CRÍTICO te interrumpió la cátedra! El conteo vuelve a cero", config.color_fallida)


## Corre al critico más cercano (tecla de acción). Devuelve si había uno.
func rebatir() -> bool:
	var yo := posicion_real()
	var mejor: Dictionary = {}
	var mejor_d := paso.criticos_radio_rebatir
	for h in _criticos:
		if h["huye"] >= 0.0:
			continue
		var n: Node3D = h["nodo"]
		var d := Vector2(n.position.x - yo.x, n.position.z - yo.z).length()
		if d <= mejor_d:
			mejor_d = d
			mejor = h
	if mejor.is_empty():
		return false
	rebatidos += 1
	_huir(mejor)
	_avisar("«Jamás vas a encontrar a alguien que me pueda rebatir.»", config.color_titulo_panel)
	return true


func _quitar_criticos() -> void:
	for h in _criticos:
		(h["nodo"] as Node3D).queue_free()
	_criticos.clear()


# ---------------------------------------------------------------- entrada

func _unhandled_input(evento: InputEvent) -> void:
	if dialogo.abierto:
		if evento.is_action_pressed(ACCION) or evento.is_action_pressed(ACCION_2):
			get_viewport().set_input_as_handled()
			dialogo.avanzar()
		elif evento.is_action_pressed(SALTAR):
			get_viewport().set_input_as_handled()
			dialogo.saltar()
		return
	if activa:
		if evento.is_action_pressed(ACCION) and paso and paso.tipo == "esperar_en_lugar":
			if rebatir():
				get_viewport().set_input_as_handled()
		elif evento.is_action_pressed(ABANDONAR):
			get_viewport().set_input_as_handled()
			fallar("La abandonaste")
		return
	if evento.is_action_pressed(ACCION) and _cercana and _al_alcance and not _junto_a_carrera():
		get_viewport().set_input_as_handled()
		if desbloqueada(_cercana):
			iniciar(_cercana)
		else:
			_avisar("Necesitas %d de Fama (llevas %d)" % [_cercana.fama_minima, Progreso.valor("fama")], config.color_fallida)


## Botones de contexto para el celular (ControlesTactiles, grupo «botones_tactiles»):
## con el diálogo abierto, Seguir y Saltar; con una misión en curso, Abandonar
## (pide un segundo toque).
var _abandonar_hasta := 0


func botones_tactiles() -> Array:
	if dialogo == null:
		return []
	if dialogo.abierto:
		return [{"texto": config.tactil_seguir, "tecla": config.tecla_accion},
			{"texto": config.tactil_saltar, "tecla": config.tecla_saltar}]
	if activa:
		var confirmar := Time.get_ticks_msec() < _abandonar_hasta
		return [{"texto": config.tactil_abandonar_confirmar if confirmar else config.tactil_abandonar,
			"llamar": _tocar_abandonar}]
	return []


func _tocar_abandonar() -> void:
	if activa == null:
		return
	if Time.get_ticks_msec() < _abandonar_hasta:
		_abandonar_hasta = 0
		fallar("La abandonaste")
	else:
		_abandonar_hasta = Time.get_ticks_msec() + int(config.segundos_confirmar * 1000.0)


## En carro junto al marcador de una carrera, la E es de las carreras.
func _junto_a_carrera() -> bool:
	if carreras == null or jugador.carro == null or carreras.config == null:
		return false
	var p := posicion_real()
	for r in carreras.config.rutas:
		if r.trazo.size() > 0 and Vector2(p.x, p.z).distance_to(r.trazo[0]) <= carreras.config.radio_aviso:
			return true
	return false


# ---------------------------------------------------------------- flujo

func iniciar(m: Mision) -> void:
	if activa or m.pasos.is_empty():
		return
	if carreras and carreras.estado != Carreras.Estado.LIBRE:
		_avisar("Termina primero la carrera", config.color_fallida)
		return
	activa = m
	interrupciones = 0
	rebatidos = 0
	_pintar_marcadores()
	_mostrar_titulo(m.titulo)
	_caja.visible = true
	print("misiones: empieza «%s»" % m.titulo)
	mision_iniciada.emit(m)
	_entrar_paso(0)


func _entrar_paso(i: int) -> void:
	_limpiar_paso()
	if activa == null:
		return
	if i >= activa.pasos.size():
		_cumplir()
		return
	paso_i = i
	paso = activa.pasos[i]
	t_paso = 0.0
	conteo = 0.0
	_t_critico = 0.0
	if paso.dinero_al_entrar != 0:
		Progreso.sumar("dinero", paso.dinero_al_entrar, "Misión: " + activa.titulo)
	match paso.tipo:
		"hablar":
			dialogo.abrir(_lineas(paso.dialogo))
		"ir_a", "llegar_en_carro", "esperar_en_lugar":
			if paso.mostrar_marcador:
				var zona := paso.tipo == "esperar_en_lugar"
				_poner_objetivo(paso.lugar, paso.radio, paso.nombre_lugar, config.objetivo_alto_zona if zona else config.objetivo_alto)
		"recoger":
			_reliquia = _armar_reliquia(paso.lugar, paso.nombre_objeto)
			if paso.mostrar_marcador:
				_poner_objetivo(paso.lugar, paso.radio, "", config.objetivo_alto_zona)   # bajito: que se vea la reliquia
		"escapar":
			if busqueda:
				busqueda.forzar_estrellas(paso.estrellas)
		"carrera":
			_ruta_carrera = _armar_ruta(paso)
			_carrera_pedida = false
	print("misiones: «%s» paso %d (%s)" % [activa.titulo, i, paso.tipo])
	paso_cambiado.emit(activa, i)
	_pintar_panel()


func _limpiar_paso() -> void:
	_objetivo.visible = false
	_flecha.visible = false
	if _reliquia:
		_reliquia.queue_free()
		_reliquia = null
	_quitar_criticos()


func _siguiente_paso() -> void:
	_entrar_paso(paso_i + 1)


func _lineas(texto: PackedStringArray) -> Array:
	var r := []
	for linea in texto:
		var quien := ""
		var dice := linea
		var k := linea.find(": ")
		if k > 0 and k < 40:
			quien = linea.substr(0, k)
			dice = linea.substr(k + 2)
		if dice.contains("{rival") and config.rivales:
			dice = _frases_rival(quien, dice)
		if dice.contains("{frase}") and vecino:
			var frases: PackedStringArray = vecino.get("frases")
			if frases and not frases.is_empty():
				dice = dice.replace("{frase}", frases[_azar.randi_range(0, frases.size() - 1)])
		r.append([quien, dice])
	return r


## «{rival}» = frase al azar de quien habla; «{rival:N}» = su N-ésima frase
## (ConfigMisiones.rivales). Solo frases aprobadas: nada se inventa aquí.
func _frases_rival(quien: String, dice: String) -> String:
	var re := RegEx.create_from_string("\\{rival(?::(\\d+))?\\}")
	var r := dice
	for m in re.search_all(dice):
		var n := int(m.get_string(1)) if m.get_string(1) != "" else 0
		r = r.replace(m.get_string(), config.rivales.frase(quien, n, _azar))
	return r


## Recorta la ruta de carreras a `largo_carrera_m` (la meta queda ahí).
func _armar_ruta(p: PasoMision) -> RutaCarrera:
	var base := p.ruta
	var r := RutaCarrera.new()
	r.nombre = p.nombre_carrera if p.nombre_carrera != "" else base.nombre
	r.premio_dinero = p.premio_carrera_dinero
	r.premio_seguidores = p.premio_carrera_seguidores
	r.rivales = p.rivales_carrera
	r.nombres_rivales = p.nombres_rivales
	var largo := base.largo() if p.largo_carrera_m <= 0.0 else minf(p.largo_carrera_m, base.largo())
	var acum := base.acumulado()
	var trazo := PackedVector2Array()
	var anchos := PackedFloat32Array()
	for i in base.trazo.size():
		if acum[i] >= largo - 0.5:
			break
		trazo.append(base.trazo[i])
		anchos.append(base.anchos[i] if i < base.anchos.size() else base.ancho_en(acum[i]))
	trazo.append(base.punto_en(largo))
	anchos.append(base.ancho_en(largo))
	var controles := PackedFloat32Array()
	for c in base.controles:
		if c < largo - 40.0:
			controles.append(c)
	controles.append(largo)
	r.trazo = trazo
	r.anchos = anchos
	r.controles = controles
	return r


func _process(delta: float) -> void:
	_fundidos(delta)
	dialogo.en_carro = jugador.carro != null
	if activa == null:
		_reloj_busca -= delta
		if _reloj_busca <= 0.0:
			_reloj_busca = 0.2
			_buscar_marcador()
		return
	AvisoAccion.ocultar("misiones")
	_paso_activo(delta)
	_reloj_panel -= delta
	if _reloj_panel <= 0.0:
		_reloj_panel = 0.1
		_pintar_panel()


func _paso_activo(delta: float) -> void:
	if paso == null:
		return
	t_paso += delta
	if paso.limite_s > 0.0 and t_paso > paso.limite_s:
		fallar(paso.motivo_tiempo)
		return
	var d := _distancia(paso.lugar)
	if paso.radio_alejarse > 0.0 and d > paso.radio_alejarse:
		fallar(paso.motivo_alejarse)
		return
	var flecha := false
	match paso.tipo:
		"ir_a", "llegar_en_carro":
			flecha = d > paso.radio
			var carro_ok := jugador.carro != null or not (paso.en_carro or paso.tipo == "llegar_en_carro")
			if d <= paso.radio and carro_ok:
				_siguiente_paso()
				return
		"esperar_en_lugar":
			flecha = d > paso.radio
			if d <= paso.radio:
				conteo += delta
			if paso.criticos_max > 0:
				_mover_criticos(delta)
			if conteo >= paso.segundos:
				_siguiente_paso()
				return
		"recoger":
			flecha = true
			if _reliquia:
				_reliquia.rotation.y += config.objeto_giro * delta
			if d <= paso.radio:
				_avisar("Recogiste: %s" % paso.nombre_objeto, config.color_titulo_panel)
				_siguiente_paso()
				return
		"escapar":
			if busqueda == null or (busqueda.estrellas == 0 and t_paso > 0.3):
				_siguiente_paso()
				return
		"carrera":
			if not _carrera_pedida and jugador.carro and carreras and carreras.estado == Carreras.Estado.LIBRE:
				_carrera_pedida = true
				carreras.iniciar(_ruta_carrera)
				if carreras.estado == Carreras.Estado.LIBRE:
					_carrera_pedida = false
	_flecha.visible = flecha and not dialogo.abierto
	if _flecha.visible:
		_mover_flecha(paso.lugar)


func _al_terminar_dialogo() -> void:
	if activa and paso and paso.tipo == "hablar":
		_siguiente_paso()


func _al_terminar_carrera(r: RutaCarrera, lugar: int, _t: float) -> void:
	if activa == null or paso == null or paso.tipo != "carrera" or r != _ruta_carrera:
		return
	if lugar <= paso.lugar_maximo:
		_siguiente_paso()
	else:
		fallar("Quedaste en %d.º lugar" % lugar)


func _al_cancelar_carrera(r: RutaCarrera, motivo: String) -> void:
	if activa and paso and paso.tipo == "carrera" and r == _ruta_carrera:
		fallar("Carrera cancelada: " + motivo)


func _al_ser_atrapado(_multa: int) -> void:
	if activa and (activa.falla_si_te_agarran or (paso and paso.tipo == "escapar")):
		fallar("Te agarró la patrulla")


func _cumplir() -> void:
	var m := activa
	_terminar_mision()
	var premios := []
	if m.premio_fama != 0:
		Progreso.sumar("fama", m.premio_fama, "Misión: " + m.titulo)
		premios.append("+%d Fama" % m.premio_fama)
	if m.premio_seguidores != 0:
		Progreso.sumar("seguidores", m.premio_seguidores, "Misión: " + m.titulo)
		premios.append("+%d Seguidores" % m.premio_seguidores)
	if m.premio_dinero != 0:
		Progreso.sumar("dinero", m.premio_dinero, "Misión: " + m.titulo)
		premios.append("+$%d" % m.premio_dinero)
	_hechas.set_value("hechas", m.id, true)
	_hechas.set_value("veces", m.id, int(_hechas.get_value("veces", m.id, 0)) + 1)
	_guardar()
	_mostrar_grande("MISIÓN CUMPLIDA", "   ".join(premios) + (("\n" + m.frase_cumplida) if m.frase_cumplida else ""), config.color_cumplida)
	_pintar_marcadores()
	print("misiones: «%s» CUMPLIDA (%s)" % [m.titulo, ", ".join(premios)])
	mision_cumplida.emit(m)


## Termina la misión activa como fallida (tiempo, alejarse, patrulla, abandono…).
func fallar(motivo: String) -> void:
	if activa == null:
		return
	var m := activa
	if paso and paso.tipo == "carrera" and carreras and carreras.estado != Carreras.Estado.LIBRE and carreras.ruta == _ruta_carrera:
		_ruta_carrera = null   # que su señal de cancelada no vuelva a entrar aquí
		carreras.cancelar(motivo)
	_terminar_mision()
	_mostrar_grande("MISIÓN FALLIDA", motivo, config.color_fallida)
	_pintar_marcadores()
	print("misiones: «%s» FALLIDA (%s)" % [m.titulo, motivo])
	mision_fallida.emit(m, motivo)


func _terminar_mision() -> void:
	_limpiar_paso()
	if dialogo.abierto:
		dialogo.lineas = []
		dialogo.abierto = false
		dialogo.cerrar()
	activa = null
	paso = null
	paso_i = -1
	_ruta_carrera = null
	_caja.visible = false


func _guardar() -> void:
	var tmp := config.archivo + ".tmp"
	if _hechas.save(tmp) == OK:
		DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(config.archivo))


func _buscar_marcador() -> void:
	var antes := _cercana
	_cercana = null
	_al_alcance = false
	var dmin := config.radio_aviso
	for m in config.misiones:
		if hecha(m) and not m.repetible:
			continue
		var d := _distancia(m.inicio)
		if d < dmin:
			dmin = d
			_cercana = m
	if _cercana:
		_al_alcance = dmin <= (config.radio_activar_carro if jugador.carro else config.radio_activar)
	if activa == null and _cercana and _al_alcance:
		if desbloqueada(_cercana):
			AvisoAccion.mostrar("misiones", OS.get_keycode_string(config.tecla_accion), "Misión: " + _cercana.titulo, 3, "mision")
		else:
			AvisoAccion.mostrar("misiones", "", "Necesitas %d de Fama para «%s»" % [_cercana.fama_minima, _cercana.titulo], 1, "mision")
	else:
		AvisoAccion.ocultar("misiones")
	if _cercana or antes:
		_pintar_panel()


# ---------------------------------------------------------------- UI

func _armar_ui() -> void:
	var panel := get_tree().root.find_child("PanelMecanicas", true, false) as VBoxContainer
	if panel == null:
		var capa := CanvasLayer.new()
		capa.name = "CapaMecanicas"
		capa.layer = 4
		panel = VBoxContainer.new()
		panel.name = "PanelMecanicas"
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		capa.add_child(panel)
		add_child(capa)
		var alto := get_viewport().get_visible_rect().size.y
		panel.position = Vector2(alto * config.margen, alto * config.margen)
	_caja = VBoxContainer.new()
	_caja.name = "Mision"
	_caja.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(_caja)
	_p_titulo = _etiqueta(_caja)
	_p_titulo.add_theme_color_override("font_color", config.color_titulo_panel)
	_p_objetivo = _etiqueta(_caja)
	_p_objetivo.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_p_extra = _etiqueta(_caja)
	_caja.visible = false
	var capa_centro := CanvasLayer.new()
	capa_centro.layer = 5
	add_child(capa_centro)
	_grande = _etiqueta(capa_centro)
	_grande_sub = _etiqueta(capa_centro)
	_titulo = _etiqueta(capa_centro)
	_aviso = _etiqueta(capa_centro)
	for l in [_grande, _grande_sub, _titulo, _aviso]:
		l.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.grow_horizontal = Control.GROW_DIRECTION_BOTH
		l.visible = false
	_titulo.add_theme_color_override("font_color", config.color_titulo_panel)
	get_viewport().size_changed.connect(_ajustar_ui)
	_ajustar_ui()


func _etiqueta(padre: Node) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_color_override("font_color", config.color_texto)
	l.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.05))
	l.add_theme_constant_override("outline_size", 6)
	padre.add_child(l)
	return l


func _ajustar_ui() -> void:
	var alto := get_viewport().get_visible_rect().size.y
	var t := maxi(14, int(alto * config.tamano_letra))
	for l in [_p_titulo, _p_objetivo, _p_extra, _aviso]:
		l.add_theme_font_size_override("font_size", t)
	_p_objetivo.custom_minimum_size.x = alto * 0.62
	var g := maxi(28, int(alto * config.tamano_resultado))
	_grande.add_theme_font_size_override("font_size", g)
	_grande.add_theme_constant_override("outline_size", maxi(10, int(alto * 0.016)))
	_grande.offset_top = alto * 0.3
	_grande_sub.add_theme_font_size_override("font_size", maxi(16, int(alto * config.tamano_letra * 1.25)))
	_grande_sub.offset_top = alto * 0.3 + g * 1.35
	_titulo.add_theme_font_size_override("font_size", maxi(22, int(alto * config.tamano_titulo)))
	_titulo.add_theme_constant_override("outline_size", maxi(8, int(alto * 0.012)))
	_titulo.offset_top = alto * 0.22
	_aviso.offset_top = alto * 0.66


func _pintar_panel() -> void:
	if activa == null:
		if _cercana:
			_caja.visible = true
			_p_titulo.text = _cercana.titulo
			var tecla := OS.get_keycode_string(config.tecla_accion)
			if not desbloqueada(_cercana):
				_p_objetivo.text = "Necesitas %d de Fama para esta misión (llevas %d)" % [_cercana.fama_minima, Progreso.valor("fama")]
			elif _al_alcance:
				_p_objetivo.text = (config.texto_empezar_tactil if PerfilCelular.tactil() else "Aprieta %s para empezar") % tecla
			else:
				_p_objetivo.text = "Párate en la luz amarilla para empezar"
			_p_extra.text = ("Te la da: " + _cercana.quien_la_da) if _cercana.quien_la_da else ""
		else:
			_caja.visible = false
		return
	_caja.visible = true
	_p_titulo.text = activa.titulo
	_p_objetivo.text = texto_objetivo()
	var extra := ""
	if paso:
		match paso.tipo:
			"esperar_en_lugar":
				extra = "Cátedra: %d / %d s" % [int(conteo), int(paso.segundos)]
				if _distancia(paso.lugar) > paso.radio:
					extra += "   ¡Regresa al lugar!"
				if paso.criticos_max > 0:
					extra += "\n" + (config.texto_criticos_tactil if PerfilCelular.tactil() else config.texto_criticos_tecla) % OS.get_keycode_string(config.tecla_accion)
			"ir_a", "llegar_en_carro", "recoger":
				extra = "%d m" % int(_distancia(paso.lugar))
				if (paso.en_carro or paso.tipo == "llegar_en_carro") and jugador.carro == null:
					extra += "   (necesitas un carro)"
			"carrera":
				if jugador.carro == null:
					extra = "Súbete a un carro"
		if paso.limite_s > 0.0:
			extra += ("\n" if extra else "") + "Tiempo %s" % Carreras.formato(maxf(paso.limite_s - t_paso, 0.0))
	_p_extra.text = extra


func texto_objetivo() -> String:
	if paso == null:
		return ""
	if paso.objetivo != "":
		return paso.objetivo
	match paso.tipo:
		"hablar":
			return "Escucha"
		"escapar":
			return "Pierde a la patrulla"
		"carrera":
			return "Gana la carrera"
	return "Ve al marcador"


func _mostrar_grande(texto: String, sub: String, color: Color) -> void:
	_grande.text = texto
	_grande.add_theme_color_override("font_color", color)
	_grande_sub.text = sub
	_grande_t = config.segundos_resultado
	for l in [_grande, _grande_sub]:
		l.visible = true
		l.modulate.a = 1.0


func _mostrar_titulo(texto: String) -> void:
	_titulo.text = texto
	_titulo.visible = true
	_titulo.modulate.a = 1.0
	_titulo_t = config.segundos_titulo


func _avisar(texto: String, color: Color) -> void:
	_aviso.text = texto
	_aviso.add_theme_color_override("font_color", color)
	_aviso.visible = true
	_aviso.modulate.a = 1.0
	_aviso_t = config.segundos_aviso


func _fundidos(delta: float) -> void:
	if _grande_t > 0.0:
		_grande_t -= delta
		_grande.modulate.a = clampf(_grande_t, 0.0, 1.0)
		_grande_sub.modulate.a = _grande.modulate.a
		if _grande_t <= 0.0:
			_grande.visible = false
			_grande_sub.visible = false
	if _titulo_t > 0.0:
		_titulo_t -= delta
		_titulo.modulate.a = clampf(_titulo_t, 0.0, 1.0)
		if _titulo_t <= 0.0:
			_titulo.visible = false
	if _aviso_t > 0.0:
		_aviso_t -= delta
		_aviso.modulate.a = clampf(_aviso_t, 0.0, 1.0)
		if _aviso_t <= 0.0:
			_aviso.visible = false
