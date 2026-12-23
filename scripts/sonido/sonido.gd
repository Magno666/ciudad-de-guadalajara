extends Node
## Autoload «Sonido»: todo el audio del juego, enganchado desde fuera (no toca
## carro.gd, transito.gd ni busqueda.gd). Ver docs/sonido.md.
##
## - Motor: un grupo fijo de voces (dos capas cada una: sin carga / acelerando)
##   que se reparten entre los carros con motor encendido más cercanos a la
##   cámara; el tono sigue unas rpm de caja de velocidades falsa.
## - Claxon (acción «claxon», H), choques (cambio brusco de velocidad en un cuadro
##   de física), atropellos (señal Peatones.atropellado), sirena en las
##   patrullas con estrellas (señal Busqueda.estrellas_cambiaron), pasos y
##   ambiente de ciudad.
## - Buses: Master (volumen general) y «Efectos» (todo lo demás); se guardan en
##   user://sonido.cfg. En la web nada arranca hasta el primer clic o tecla.
## Parámetros: recursos/sonido/config_sonido.tres (ConfigSonido).

signal volumen_cambiado(general: float, efectos: float)

const RUTA_CONFIG := "res://recursos/sonido/config_sonido.tres"
const RUTA_GUARDADO := "user://sonido.cfg"

var config: ConfigSonido
var volumen_general := 0.8
var volumen_efectos := 1.0
## Eventos para pruebas: {"t", "tipo", "fuerza", "pos"} (choque, atropello).
var registro: Array[Dictionary] = []
## µs promedio del _process + _physics_process (para vigilar el costo).
var costo_us := 0.0

class Voz:
	var bajo: AudioStreamPlayer3D
	var carga: AudioStreamPlayer3D
	var carro: Carro = null
	var ganancia := 0.0
	var soltar := false              ## se le quitó el carro: baja y se libera
	var rpm := 0.0
	var marcha := 0
	var pos_prev := Vector3.ZERO
	var v := 0.0                     ## m/s
	var acel := 0.0

var _desbloqueado := true
var _activo := true
var _voces: Array[Voz] = []
var _choques: Array[AudioStreamPlayer3D] = []
var _choque_i := 0
var _claxon: AudioStreamPlayer3D
var _claxon_g := 0.0
var _pasos: AudioStreamPlayer
var _ambiente: AudioStreamPlayer
var _amb_db := -80.0
var _reloj := 0.0
var _escena: Node = null
var _jugador: Node3D = null
var _transito: Node = null
var _busqueda: Node = null
var _v_prev := {}                    ## id de carro -> [Vector3 velocidad, cuadro]
var _ultimo_golpe := {}              ## id de carro -> tiempo
var _golpe_pos := Vector3.INF
var _golpe_t := -10.0
var _cuadro := 0
var _tiempo := 0.0
var _zancada := 0.0
var _azar := RandomNumberGenerator.new()
var _registro_cada := 0.0            ## --sonido-registro: imprime estadísticas cada 2 s
var _registro_reloj := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS     # para escuchar el primer input en pausa
	if "--sonido-registro" in OS.get_cmdline_user_args():
		_registro_cada = 2.0
	config = load(RUTA_CONFIG)
	_desbloqueado = not (config.esperar_input_web and OS.has_feature("web"))
	_armar_buses()
	_cargar_volumen()
	# Sin pantalla (pruebas de física con --headless) no se oye nada: no se arma,
	# salvo con --sonido (la prueba que graba a WAV). --sin-sonido lo apaga siempre.
	var args := OS.get_cmdline_user_args()
	if "--sin-sonido" in args or (DisplayServer.get_name() == "headless" and not "--sonido" in args):
		_activo = false
		set_process(false)
		set_physics_process(false)
		set_process_input(false)
		return
	for i in config.voces_motor:
		var v := Voz.new()
		v.bajo = _reproductor3d("MotorBajo%d" % i, config.motor_bajo, config.unidad_motor, config.radio_motor)
		v.carga = _reproductor3d("MotorCarga%d" % i, config.motor_carga, config.unidad_motor, config.radio_motor)
		_voces.append(v)
	for i in config.voces_choque:
		_choques.append(_reproductor3d("Choque%d" % i, null, config.unidad_choque, config.radio_choques * 2.0))
	_claxon = _reproductor3d("Claxon", config.claxon, config.unidad_claxon, config.distancia_claxon)
	_pasos = AudioStreamPlayer.new()
	_pasos.name = "Pasos"
	_pasos.bus = config.bus_efectos
	_pasos.process_mode = Node.PROCESS_MODE_PAUSABLE
	_pasos.max_polyphony = 2
	add_child(_pasos)
	_ambiente = AudioStreamPlayer.new()
	_ambiente.name = "Ambiente"
	_ambiente.stream = config.ambiente
	_ambiente.bus = config.bus_efectos
	_ambiente.volume_db = -80.0
	_ambiente.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_ambiente)


## Al salir se detiene todo: si no, el AudioServer se queda con las reproducciones
## Ogg vivas y Godot avisa de recursos "leaked" al cerrar.
func _exit_tree() -> void:
	silenciar()


## Detiene todo lo que suena (motores, claxon, choques, pasos, ambiente).
func silenciar() -> void:
	if not _activo:
		return
	for v in _voces:
		v.carro = null
		v.soltar = false
		v.ganancia = 0.0
	for h in get_children():
		if h is AudioStreamPlayer3D or h is AudioStreamPlayer:
			h.stop()


func _reproductor3d(nombre: String, stream: AudioStream, unidad: float, distancia: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.name = nombre
	p.stream = stream
	p.bus = config.bus_efectos
	p.unit_size = unidad
	p.max_distance = distancia
	p.process_mode = Node.PROCESS_MODE_PAUSABLE
	p.volume_db = -80.0
	add_child(p)
	return p


# ---------------------------------------------------------------- volumen

func _armar_buses() -> void:
	if AudioServer.get_bus_index(config.bus_efectos) == -1:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, config.bus_efectos)
		AudioServer.set_bus_send(i, "Master")
	var m := AudioServer.get_bus_index("Master")
	if config.limitador and not OS.has_feature("web"):
		for j in AudioServer.get_bus_effect_count(m):
			if AudioServer.get_bus_effect(m, j) is AudioEffectHardLimiter:
				return
		var lim := AudioEffectHardLimiter.new()
		lim.ceiling_db = config.limitador_techo_db
		AudioServer.add_bus_effect(m, lim)


func _cargar_volumen() -> void:
	var cfg := ConfigFile.new()
	volumen_general = config.volumen_general
	volumen_efectos = config.volumen_efectos
	if cfg.load(RUTA_GUARDADO) == OK:
		volumen_general = float(cfg.get_value("volumen", "general", volumen_general))
		volumen_efectos = float(cfg.get_value("volumen", "efectos", volumen_efectos))
	_aplicar_volumen()


## Volúmenes 0..1 (los sliders de Opciones). Se aplican y se guardan.
func poner_volumen(general: float, efectos: float) -> void:
	volumen_general = clampf(general, 0.0, 1.0)
	volumen_efectos = clampf(efectos, 0.0, 1.0)
	_aplicar_volumen()
	var cfg := ConfigFile.new()
	cfg.set_value("volumen", "general", volumen_general)
	cfg.set_value("volumen", "efectos", volumen_efectos)
	cfg.save(RUTA_GUARDADO)
	volumen_cambiado.emit(volumen_general, volumen_efectos)


func _aplicar_volumen() -> void:
	var m := AudioServer.get_bus_index("Master")
	AudioServer.set_bus_volume_db(m, linear_to_db(maxf(volumen_general, 0.0001)))
	AudioServer.set_bus_mute(m, volumen_general <= 0.001)
	var e := AudioServer.get_bus_index(config.bus_efectos)
	AudioServer.set_bus_volume_db(e, linear_to_db(maxf(volumen_efectos, 0.0001)))
	AudioServer.set_bus_mute(e, volumen_efectos <= 0.001)


# ---------------------------------------------------------------- web: primer input

func _input(evento: InputEvent) -> void:
	if _desbloqueado:
		return
	if (evento is InputEventKey or evento is InputEventMouseButton or evento is InputEventScreenTouch
			or evento is InputEventJoypadButton) and evento.is_pressed():
		_desbloqueado = true


func desbloqueado() -> bool:
	return _desbloqueado


# ---------------------------------------------------------------- enlaces con la escena

## Busca (cada segundo o al cambiar de escena) al jugador, Transito, Busqueda y
## Peatones por nombre en la escena actual. Nada es obligatorio.
func _enlazar() -> void:
	var escena := get_tree().current_scene
	if escena == null:
		return
	if escena != _escena:
		_escena = escena
		_jugador = null
		_transito = null
		_busqueda = null
		_v_prev.clear()
		var peatones := escena.get_node_or_null("Peatones")
		if peatones and peatones.has_signal("atropellado"):
			peatones.connect("atropellado", _al_atropellar)
	if not is_instance_valid(_jugador):
		_jugador = escena.get_node_or_null("Jugador") as Node3D
	if not is_instance_valid(_transito):
		var t := escena.get_node_or_null("Transito")
		_transito = t if t and t.has_method("activos") else null
	if not is_instance_valid(_busqueda):
		var b := escena.get_node_or_null("Busqueda")
		if b and "estrellas" in b:
			_busqueda = b
			if b.has_signal("estrellas_cambiaron"):
				b.connect("estrellas_cambiaron", func(_n: int) -> void: _reloj = config.intervalo_asignar)


func _carro_jugador() -> Carro:
	if is_instance_valid(_jugador) and "carro" in _jugador:
		return _jugador.get("carro") as Carro
	return null


func _oyente() -> Vector3:
	var cam := get_viewport().get_camera_3d()
	if cam:
		return cam.global_position
	return _jugador.global_position if is_instance_valid(_jugador) else Vector3.ZERO


## ¿Lleva el motor prendido? Meta "motor" (bool) manda si existe (para misiones
## o carreras); si no: con conductor, del tránsito activo, o patrulla en servicio.
func motor_encendido(c: Carro, transito: Dictionary = {}) -> bool:
	if not c.visible or not c.is_inside_tree() or not c.is_in_group("vehiculos"):
		return false
	if c.has_meta("motor"):
		return bool(c.get_meta("motor"))
	if c.conductor != null:
		return true
	if transito.has(c):
		return true
	return _busqueda != null and c.get_parent() == _busqueda


# ---------------------------------------------------------------- cada cuadro

func _process(delta: float) -> void:
	if get_tree().paused:
		return
	var t0 := Time.get_ticks_usec()
	_tiempo += delta
	_reloj += delta
	if _reloj >= config.intervalo_asignar or _escena != get_tree().current_scene:
		_reloj = 0.0
		_enlazar()
		if _desbloqueado:
			_asignar_motores()
			_sirenas()
	if _desbloqueado:
		_motores(delta)
		_tocar_claxon(delta)
		_ambiente_ciudad(delta)
		_pasos_jugador(delta)
	costo_us = lerpf(costo_us, float(Time.get_ticks_usec() - t0), 0.05)
	if _registro_cada > 0.0:
		_registro_reloj += delta
		if _registro_reloj >= _registro_cada:
			_registro_reloj = 0.0
			print("SONIDO %s" % str(estadisticas()))


func _asignar_motores() -> void:
	var oye := _oyente()
	var transito := {}
	if _transito:
		for ia in _transito.activos():
			transito[ia.carro] = true
	var mio := _carro_jugador()
	var lista: Array = []
	var r2 := config.radio_motor * config.radio_motor
	for n in get_tree().get_nodes_in_group("vehiculos"):
		var c := n as Carro
		if c == null or not motor_encendido(c, transito):
			continue
		var d := c.global_position.distance_squared_to(oye)
		if c == mio:
			d = -1.0
		elif d > r2:
			continue
		lista.append([d, c])
	lista.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var quiero := {}
	for i in mini(lista.size(), _voces.size()):
		quiero[lista[i][1]] = true
	for v in _voces:
		if v.carro != null and (not is_instance_valid(v.carro) or not quiero.has(v.carro)):
			v.soltar = true
		elif v.carro != null:
			v.soltar = false
			quiero.erase(v.carro)
	for c: Carro in quiero.keys():
		for v in _voces:
			if v.carro == null:
				v.carro = c
				v.soltar = false
				v.ganancia = 0.0
				v.pos_prev = c.global_position
				v.v = absf(c.velocidad_kmh) / 3.6
				v.rpm = config.rpm_ralenti
				v.marcha = 0
				var desfase := _azar.randf() * 1.4
				v.bajo.play(desfase)
				v.carga.play(desfase)
				break


func _motores(delta: float) -> void:
	var mio := _carro_jugador()
	for v in _voces:
		if v.carro == null:
			continue
		if not is_instance_valid(v.carro):
			v.soltar = true
			v.ganancia = 0.0
		var objetivo := 0.0 if v.soltar else 1.0
		v.ganancia = move_toward(v.ganancia, objetivo, delta / maxf(config.fundido_voz, 0.01))
		if v.soltar and v.ganancia <= 0.0:
			v.bajo.stop()
			v.carga.stop()
			v.carro = null
			v.soltar = false
			continue
		var c := v.carro
		var pos := c.global_position
		var vel: float
		var acel: float
		if c.can_process():
			vel = absf(c.velocidad_kmh) / 3.6
			acel = clampf(absf(c.acelerador), 0.0, 1.0)
			if c.freno_mano or (c.acelerador * c.velocidad_kmh < -1.0):
				acel *= 0.3          # frenando: el motor no va en carga
		else:
			# en riel (tránsito lejano, sin física): velocidad por desplazamiento
			var medida := pos.distance_to(v.pos_prev) / maxf(delta, 0.0001)
			vel = v.v if medida > 70.0 else lerpf(v.v, medida, 0.2)   # > 70 m/s = recentrado
			acel = 0.6 if vel > v.v + 0.02 else 0.15
		v.acel = lerpf(v.acel, acel, 1.0 - exp(-8.0 * delta))
		v.pos_prev = pos
		v.v = vel
		var vmax := 50.0
		if c.config:
			vmax = maxf(c.config.velocidad_max_kmh / 3.6, 5.0)
		var rpm_obj := _rpm(v, vel / vmax)
		v.rpm = lerpf(v.rpm, rpm_obj, 1.0 - exp(-config.suavizado_rpm * delta))
		var tono := clampf(v.rpm / config.rpm_muestra, config.tono_min, config.tono_max)
		var base := config.db_motor_jugador if c == mio else config.db_motor
		var unidad := config.unidad_motor_jugador if c == mio else config.unidad_motor
		v.bajo.unit_size = unidad
		v.carga.unit_size = unidad
		var revol := clampf(inverse_lerp(config.rpm_ralenti, config.rpm_max, v.rpm), 0.0, 1.0)
		var g := maxf(v.ganancia * lerpf(config.volumen_en_ralenti, 1.0, revol), 0.0001)
		var lin_bajo := 1.0 - 0.55 * v.acel
		var lin_carga := 0.15 + 0.85 * v.acel
		v.bajo.global_position = pos
		v.carga.global_position = pos
		v.bajo.pitch_scale = tono
		v.carga.pitch_scale = tono
		v.bajo.volume_db = base + config.db_capa_bajo + linear_to_db(g * lin_bajo)
		v.carga.volume_db = base + config.db_capa_carga + linear_to_db(g * lin_carga)


## rpm de una caja de cambios falsa: sube dentro de cada marcha y cae al cambiar.
func _rpm(v: Voz, f: float) -> float:
	var marchas := config.marchas
	var m := 0
	while m < marchas.size() - 1 and f > marchas[m]:
		m += 1
	v.marcha = m
	var lo := 0.0 if m == 0 else marchas[m - 1]
	var hi := marchas[m]
	var r := clampf((f - lo) / maxf(hi - lo, 0.001), 0.0, 1.0)
	var arranque := config.rpm_ralenti if m == 0 else config.rpm_max * config.rpm_tras_cambio
	var rpm := lerpf(arranque, config.rpm_max * 0.95, r)
	if m == 0:
		rpm = maxf(rpm, config.rpm_ralenti + v.acel * config.acelerada_en_primera * (config.rpm_max - config.rpm_ralenti))
	return rpm * lerpf(0.9, 1.0, v.acel)


# ---------------------------------------------------------------- claxon

func _tocar_claxon(delta: float) -> void:
	var c := _carro_jugador()
	var quiere := c != null and InputMap.has_action("claxon") and Input.is_action_pressed("claxon")
	if quiere and not _claxon.playing:
		_claxon.play()
	_claxon_g = move_toward(_claxon_g, 1.0 if quiere else 0.0, delta / 0.03)
	if _claxon.playing:
		if c:
			_claxon.global_position = c.global_position
		_claxon.volume_db = config.db_claxon + linear_to_db(maxf(_claxon_g, 0.0001))
		if _claxon_g <= 0.0:
			_claxon.stop()


## Toca el claxon de cualquier carro (para IA o misiones). Usa un reproductor
## hijo del carro que se borra solo.
func tocar_claxon(c: Node3D, segundos: float = 0.4) -> void:
	if not _activo or not _desbloqueado or c == null or not c.is_inside_tree():
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = config.claxon
	p.bus = config.bus_efectos
	p.unit_size = config.unidad_claxon
	p.max_distance = config.distancia_claxon
	p.volume_db = config.db_claxon
	c.add_child(p)
	p.play()
	get_tree().create_timer(segundos, false).timeout.connect(p.queue_free)


# ---------------------------------------------------------------- choques

func _physics_process(_delta: float) -> void:
	if get_tree().paused or not _desbloqueado:
		return
	var t0 := Time.get_ticks_usec()
	_cuadro += 1
	var oye := _oyente()
	var r2 := config.radio_choques * config.radio_choques
	var nuevo := {}
	for n in get_tree().get_nodes_in_group("vehiculos"):
		var c := n as Carro
		if c == null or not c.visible or not c.can_process():
			continue
		if c.global_position.distance_squared_to(oye) > r2:
			continue
		var id := c.get_instance_id()
		var lv := c.linear_velocity
		var prev: Array = _v_prev.get(id, [])
		nuevo[id] = [lv, _cuadro]
		if prev.is_empty() or prev[1] != _cuadro - 1:
			continue
		var dv := (lv - (prev[0] as Vector3)).length()
		if dv >= config.dv_minimo and _tiempo - float(_ultimo_golpe.get(id, -10.0)) > config.enfriamiento_choque:
			_ultimo_golpe[id] = _tiempo
			reproducir_choque(c.global_position, dv)
	_v_prev = nuevo
	costo_us = lerpf(costo_us, float(Time.get_ticks_usec() - t0), 0.05)


## Un golpe en `pos` con `dv` m/s de cambio de velocidad (volumen y variante
## salen de ahí). Público: lo pueden usar misiones o carreras.
func reproducir_choque(pos: Vector3, dv: float) -> void:
	if not _activo or not _desbloqueado or config.choques.is_empty():
		return
	# los dos carros de un mismo choque disparan casi a la vez: uno solo suena
	if pos.distance_to(_golpe_pos) < 4.0 and _tiempo - _golpe_t < 0.2:
		return
	_golpe_pos = pos
	_golpe_t = _tiempo
	var t := clampf(inverse_lerp(config.dv_minimo, config.dv_fuerte, dv), 0.0, 1.0)
	var fuerte := dv >= config.dv_fuerte and config.choques.size() > 1
	var p := _choques[_choque_i]
	_choque_i = (_choque_i + 1) % _choques.size()
	p.stream = config.choques[config.choques.size() - 1 if fuerte else 0]
	p.global_position = pos
	p.volume_db = lerpf(config.db_choque_min, config.db_choque_max, t)
	p.pitch_scale = _azar.randf_range(0.88, 1.1)
	p.play()
	registro.append({"t": _tiempo, "tipo": "choque", "fuerza": dv, "pos": pos})
	if _registro_cada > 0.0:
		print("SONIDO choque dv=%.1f m/s en %s" % [dv, pos])


## Efecto suelto en `pos` (golpes, disparos del combate; ver
## scripts/combate/sonidos_combate.gd). Voces propias (no le quita las de los
## choques); si están todas ocupadas, corta la más vieja.
const VOCES_EFECTO := 6
var _efectos: Array[AudioStreamPlayer3D] = []
var _efecto_i := 0

func efecto(stream: AudioStream, pos: Vector3, db := 0.0, tono := 1.0) -> void:
	if not _activo or not _desbloqueado or stream == null:
		return
	if _efectos.is_empty():
		for i in VOCES_EFECTO:
			_efectos.append(_reproductor3d("Efecto%d" % i, null, config.unidad_choque, config.radio_choques))
	var p := _efectos[_efecto_i]
	_efecto_i = (_efecto_i + 1) % _efectos.size()
	p.stream = stream
	p.global_position = pos
	p.volume_db = db
	p.pitch_scale = tono
	p.play()
	registro.append({"t": _tiempo, "tipo": "efecto", "fuerza": db, "pos": pos})


func _al_atropellar(pos: Vector3, velocidad: Vector3, _carro: Carro) -> void:
	if not _desbloqueado or config.golpe_suave == null:
		return
	var p := _choques[_choque_i]
	_choque_i = (_choque_i + 1) % _choques.size()
	p.stream = config.golpe_suave
	p.global_position = pos
	p.volume_db = config.db_atropello + linear_to_db(clampf(velocidad.length() / 12.0, 0.3, 1.0))
	p.pitch_scale = _azar.randf_range(0.9, 1.1)
	p.play()
	registro.append({"t": _tiempo, "tipo": "atropello", "fuerza": velocidad.length(), "pos": pos})


# ---------------------------------------------------------------- sirenas

func _sirenas() -> void:
	if _busqueda == null or config.sirena == null:
		return
	var activas := int(_busqueda.get("estrellas")) > 0
	var oye := _oyente()
	var lista: Array = []
	for h in _busqueda.get_children():
		var c := h as Carro
		if c == null:
			continue
		var en_servicio := activas and c.visible and c.is_in_group("vehiculos") and c.conductor == null
		if en_servicio:
			lista.append([c.global_position.distance_squared_to(oye), c])
		else:
			_sirena_de(c, false)
	lista.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i in lista.size():
		_sirena_de(lista[i][1], i < config.sirenas_max)


func _sirena_de(c: Carro, prender: bool) -> void:
	var p := c.get_node_or_null("SonidoSirena") as AudioStreamPlayer3D
	if p == null:
		if not prender:
			return
		p = AudioStreamPlayer3D.new()
		p.name = "SonidoSirena"
		p.stream = config.sirena
		p.bus = config.bus_efectos
		p.unit_size = config.unidad_sirena
		p.max_distance = config.distancia_sirena
		p.volume_db = config.db_sirena
		p.position = Vector3.UP * 1.6
		c.add_child(p)
	if prender and not p.playing:
		p.play(_azar.randf() * 3.5)    # desfasadas para que no suenen en coro
	elif not prender and p.playing:
		p.stop()


# ---------------------------------------------------------------- pasos y ambiente

func _pasos_jugador(delta: float) -> void:
	if not is_instance_valid(_jugador) or config.pasos.is_empty():
		return
	var cuerpo := _jugador as CharacterBody3D
	if cuerpo == null or _carro_jugador() != null or not cuerpo.visible or not cuerpo.is_on_floor():
		_zancada = 0.0
		return
	var h := Vector2(cuerpo.velocity.x, cuerpo.velocity.z).length()
	if h < 0.5:
		_zancada = minf(_zancada, 0.3)
		return
	var corriendo := h > config.umbral_correr
	_zancada += h * delta
	if _zancada >= (config.zancada_correr if corriendo else config.zancada_caminar):
		_zancada = 0.0
		_pasos.stream = config.pasos[_azar.randi() % config.pasos.size()]
		_pasos.pitch_scale = 1.0 + _azar.randf_range(-config.variacion_tono_pasos, config.variacion_tono_pasos)
		_pasos.volume_db = (config.db_pasos_correr if corriendo else config.db_pasos) + _azar.randf_range(-2.0, 0.0)
		_pasos.play()


func _ambiente_ciudad(delta: float) -> void:
	if config.ambiente == null:
		return
	if not _ambiente.playing:
		_ambiente.play(_azar.randf() * 10.0)
	var objetivo := config.db_ambiente_en_carro if _carro_jugador() != null else config.db_ambiente
	if _amb_db < -60.0:
		_amb_db = -60.0
	_amb_db = move_toward(_amb_db, objetivo, delta * 40.0 / maxf(config.fundido_ambiente, 0.1))
	_ambiente.volume_db = _amb_db


## Para pruebas: cuántas voces de motor suenan y a qué carros.
func estadisticas() -> Dictionary:
	if not _activo:
		return {"activo": false}
	var motores := 0
	var tonos: Array[float] = []
	for v in _voces:
		if v.carro != null and not v.soltar:
			motores += 1
			tonos.append(snappedf(v.bajo.pitch_scale, 0.01))
	var sirenas := 0
	if is_instance_valid(_busqueda):
		for h in _busqueda.get_children():
			var p := h.get_node_or_null("SonidoSirena") as AudioStreamPlayer3D
			if p and p.playing:
				sirenas += 1
	return {"motores": motores, "tonos": tonos, "claxon": _claxon.playing, "sirenas": sirenas,
		"costo_us": costo_us, "choques": registro.size()}
