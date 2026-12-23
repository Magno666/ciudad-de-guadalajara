class_name Caos
extends Node3D
## El caos de la ciudad (nodo `Caos` de escenas/Mundo.tscn): que el mundo
## responda.
##
## - Carros con vida (ComponenteSalud "Salud", la misma que crea Combate):
##   balazos, golpes, choques fuertes (por el cambio de velocidad del impacto) y
##   explosiones les quitan vida; bajo `humo_desde` echan humo; en 0 se
##   **descomponen** (`Carro.descompuesto`: motor muerto), arden y unos segundos
##   después **explotan**: bola de fuego, flash, onda que empuja carros,
##   peatones y al jugador, daño en radio (encadena otros carros), cascarón
##   chamuscado que desaparece después, sacudida de cámara y estruendo.
##   Si el jugador va adentro: TE FUNARON.
## - Pánico: disparos (Combate, policías) y explosiones asustan a los peatones
##   (huyen, unos se tiran al piso, otros gritan); los testigos suben el calor;
##   el tránsito frena y algunos conductores abandonan el carro y salen corriendo.
## - Tanques de gas junto a la banqueta que explotan (TanqueGas).
## Todo en recursos/caos/config_caos.tres. Ver docs/caos.md.

signal exploto(pos: Vector3, potencia: float)
signal carro_descompuesto(c: Carro)

const TANQUE := preload("res://scripts/caos/tanque_gas.gd")

@export var config: ConfigCaos

var activo := true
var costo_us := 0.0                    ## promedio móvil de _physics_process
var stats := {"explosiones": 0, "descompuestos": 0, "choques": 0, "gritos": 0, "abandonados": 0,
	"tirados": 0, "max_simultaneas": 0, "esperas": 0, "panicos": 0, "testigos": 0,
	"explosion_us_max": 0, "explosion_us_suma": 0}

var _jugador: Jugador
var _ciudad: Ciudad
var _peatones: Node
var _transito: Node
var _busqueda: Node
var _snd: SonidosCaos
var _azar := RandomNumberGenerator.new()
var _tiempo := 0.0
var _cuadro := 0
var _fuegos: Array = []                ## [Carro, s que faltan, autor]
var _cascarones: Array = []            ## [Carro, s que faltan]
var _activas := PackedFloat32Array()   ## _tiempo de las explosiones recientes
var _vel_prev := {}                    ## id del carro -> [velocidad, posición, choque acumulado]
var ultimo_choque := {}                ## (pruebas) carro, dv total, daño
var _empujados := {}                   ## id del carro -> cuadro en que lo empujó una explosión
var _revisar_t := 0.0
var _ruido_t := -99.0
var _grito_t := -99.0
var _sacudida := 0.0
var _sacudida_max := 0.0
var _cam_sacudida: Camera3D
var _voces: Array[AudioStreamPlayer3D] = []
var _voz_i := 0
var tanques: Array[Node3D] = []


func _ready() -> void:
	_azar.randomize()
	var mundo := get_parent()
	_jugador = mundo.get_node_or_null("Jugador")
	_ciudad = mundo.get_node_or_null("Ciudad")
	_peatones = mundo.get_node_or_null("Peatones")
	_transito = mundo.get_node_or_null("Transito")
	_busqueda = mundo.get_node_or_null("Busqueda")
	var modo := get_node_or_null("/root/Modo")
	if modo and modo.has_method("tiene") and not modo.tiene(config.bandera_modo):
		activo = false
		set_physics_process(false)
		set_process(false)
		return
	_snd = SonidosCaos.comun()
	var combate := mundo.get_node_or_null("Combate")
	if combate and combate.has_signal("disparo_hecho"):
		combate.disparo_hecho.connect(func(pos: Vector3): ruido_disparo(pos, _jugador))
	if _ciudad:
		_ciudad.origen_movido.connect(_recorrer)
	if config.tanques > 0:
		get_tree().create_timer(2.0, false).timeout.connect(_poner_tanques)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--caos-prueba"):
			var prueba := Node.new()
			prueba.name = "PruebaCaos"
			prueba.set_script(load("res://scripts/caos/prueba_caos.gd"))
			add_child(prueba)


# ---------------------------------------------------------------- API

## Quita vida a un carro (le crea su Salud si no tiene). `autor` = quién (el
## jugador suma calor si lo termina explotando). Público: misiones, policías.
func danar_carro(c: Node, dano: float, autor: Node = null, origen := Vector3.INF) -> void:
	if not activo or c == null or not is_instance_valid(c) or int(c.get_meta("caos_estado", 0)) >= 2:
		return
	var s := ComponenteSalud.de_o_nueva(c, config.vida_carro)
	_vigilar(c, s)
	s.danar(dano, origen, autor)


## Una explosión en `pos` (global): efectos, onda, daño en radio y pánico.
## `potencia` multiplica radios, daño y empuje. `origen` = el carro/tanque que
## explotó (no se daña a sí mismo).
func explotar(pos: Vector3, potencia := 1.0, autor: Node = null, origen: Node = null) -> void:
	if not activo:
		return
	var t0 := Time.get_ticks_usec()
	stats.explosiones += 1
	_activas.append(_tiempo)
	stats.max_simultaneas = maxi(stats.max_simultaneas, _simultaneas())
	var padre := get_parent()
	EfectosCaos.explosion(padre, pos, config, potencia)
	_sonar(pos)
	_sacudir(pos, potencia)
	var r_dano := config.radio_dano * potencia
	var r_emp := config.radio_empuje * potencia
	var en_onda_antes := _en_onda
	_en_onda = true
	# carros: empujón (los que tienen física) y daño (cadena)
	for n in get_tree().get_nodes_in_group("vehiculos"):
		var c := n as Carro
		if c == null or c == origen or not c.visible:
			continue
		var centro := c.global_position + Vector3.UP * c.mitad.y * 0.5
		var d := maxf(c.distancia_a(pos), absf(centro.y - pos.y) - c.mitad.y)
		if d >= r_emp:
			continue
		var k := 1.0 - d / r_emp
		if c.process_mode != Node.PROCESS_MODE_DISABLED:
			var dir := (centro - pos)
			dir.y = 0.0
			dir = dir.normalized() if dir.length_squared() > 0.01 else Vector3.RIGHT.rotated(Vector3.UP, _azar.randf() * TAU)
			c.sleeping = false
			c.linear_velocity += dir * config.empuje_carros * potencia * k + Vector3.UP * config.empuje_arriba * potencia * k
			c.angular_velocity += Vector3(_azar.randf_range(-1, 1), _azar.randf_range(-1, 1), _azar.randf_range(-1, 1)) * config.giro_carros * k
			_empujados[c.get_instance_id()] = _cuadro
		if d < r_dano:
			danar_carro(c, config.dano_carros * potencia * (1.0 - d / r_dano), autor, pos)
	# tanques de gas y otros explosivos
	for n in get_tree().get_nodes_in_group("explosivos"):
		var e := n as Node3D
		if e == null or e == origen or not is_instance_valid(e):
			continue
		var d := e.global_position.distance_to(pos)
		if d >= r_emp:
			continue
		var k := 1.0 - d / r_emp
		if e is RigidBody3D:
			(e as RigidBody3D).sleeping = false
			(e as RigidBody3D).linear_velocity += (e.global_position - pos).normalized() * config.empuje_carros * k * 1.5
		var s := ComponenteSalud.de(e)
		if s and d < r_dano:
			s.danar(config.dano_carros * potencia * (1.0 - d / r_dano), pos, autor)
	# jugador a pie
	if _jugador and _jugador.carro == null and _jugador.visible:
		var dj := (_jugador.global_position + Vector3.UP).distance_to(pos)
		if dj < r_emp:
			var k := 1.0 - dj / r_emp
			var dir := (_jugador.global_position - pos).slide(Vector3.UP).normalized()
			_jugador.velocity += dir * config.empuje_personas * k + Vector3.UP * 4.0 * k
			var s := ComponenteSalud.de(_jugador)
			if s and dj < r_dano:
				s.danar(config.dano_personas * potencia * (1.0 - dj / r_dano), pos, autor)
	# enemigos / policías a pie
	for n in get_tree().get_nodes_in_group("combatientes"):
		var b := n as Node3D
		if b == null or b == _jugador:
			continue
		var d := b.global_position.distance_to(pos)
		if d >= r_emp:
			continue
		var dir := (b.global_position - pos).slide(Vector3.UP).normalized()
		var s := ComponenteSalud.de(b)
		if s and d < r_dano:
			s.danar(config.dano_personas * potencia * (1.0 - d / r_dano), pos, autor)
		if b.has_method("recibir_golpe"):
			b.recibir_golpe(dir * (1.0 + 2.0 * (1.0 - d / r_emp)), true, null)
	# peatones: tumbados por la onda
	if _peatones and "personas" in _peatones:
		for p: Dictionary in _peatones.personas:
			var pp: Vector3 = p.pos
			var d := pp.distance_to(pos)
			if d >= r_emp or p.has("control"):
				continue
			var k := 1.0 - d / r_emp
			var dir := (pp - pos).slide(Vector3.UP)
			var noqueado := d < r_dano * 0.6
			_peatones.golpear(p, dir, 0.0, true, 2.0 + config.empuje_personas * k, config.segundos_tirados * (2.0 if noqueado else 1.0), noqueado)
			stats.tirados += 1
	_en_onda = en_onda_antes
	_alarma(pos, config.radio_panico_explosion * potencia, true, autor)
	if autor == _jugador:
		_calor(config.calor_explosion, "explosion")
	var us := Time.get_ticks_usec() - t0
	stats.explosion_us_max = maxi(int(stats.explosion_us_max), us)
	stats.explosion_us_suma = int(stats.explosion_us_suma) + us
	exploto.emit(pos, potencia)


## Un disparo en `pos` (Combate o policías): pánico y tránsito que frena.
## Se agrupa: como mucho uno cada 0.35 s.
func ruido_disparo(pos: Vector3, autor: Node = null) -> void:
	if not activo or _tiempo - _ruido_t < 0.35:
		return
	_ruido_t = _tiempo
	_alarma(pos, config.radio_panico_disparo, false, autor)


## Carros ardiendo (para pruebas/HUD).
func ardiendo() -> int:
	return _fuegos.size()


# ---------------------------------------------------------------- carros

## Conecta la Salud del carro (la cree Caos o Combate) una sola vez.
func _vigilar(c: Node, s: ComponenteSalud) -> void:
	if not s.murio.is_connected(_al_morir_carro):
		s.murio.connect(_al_morir_carro.bind(c))
		s.cambio.connect(_al_cambiar_vida.bind(c, s))


func _al_cambiar_vida(_vida: float, _vida_max: float, c: Node, s: ComponenteSalud) -> void:
	if not is_instance_valid(c) or int(c.get_meta("caos_estado", 0)) >= 2:
		return
	var f := s.fraccion()
	if f < config.humo_desde:
		var mitad: Vector3 = c.get("mitad") if c.get("mitad") != null else Vector3(1, 0.7, 2.2)
		EfectosCombate.humo_carro(c, Vector3(0, mitad.y * 1.3, -mitad.z * 0.7), 1.0 - f / config.humo_desde, config.particulas_humo)


## Vida en 0: motor muerto, fuego, y a contar para la explosión.
func _al_morir_carro(autor: Node, c: Node) -> void:
	if not is_instance_valid(c) or int(c.get_meta("caos_estado", 0)) >= 1:
		return
	c.set_meta("caos_estado", 1)
	c.set_meta("descompuesto", true)
	if c.has_meta("motor") and bool(c.get_meta("motor")):
		c.set_meta("caos_motor", true)   # carreras/misiones: el cascarón no se borra
	c.set_meta("motor", false)           # sin voz de motor (Sonido)
	if c is Carro:
		(c as Carro).descompuesto = true
	stats.descompuestos += 1
	# deja de ser del tránsito / de la búsqueda (ya no lo manejan)
	var dueno := c.get_parent()
	if dueno and dueno.has_method("carro_descompuesto"):
		dueno.carro_descompuesto(c)
	var mitad: Vector3 = c.get("mitad") if c.get("mitad") != null else Vector3(1, 0.7, 2.2)
	EfectosCombate.humo_carro(c, Vector3(0, mitad.y * 1.3, -mitad.z * 0.7), 1.0, config.particulas_humo)
	EfectosCaos.fuego(c, Vector3(0, mitad.y * 1.1, -mitad.z * 0.6), config.particulas_fuego)
	# si lo descompuso una explosión (cadena), mecha corta
	var t := _azar.randf_range(config.segundos_cadena_min, config.segundos_cadena_max) if _en_onda \
		else _azar.randf_range(config.segundos_fuego_min, config.segundos_fuego_max)
	_fuegos.append([c, t, autor])
	if c is Carro:
		carro_descompuesto.emit(c)


var _en_onda := false


func _explotar_carro(c: Carro, autor: Node) -> void:
	c.set_meta("caos_estado", 2)
	var pos := c.global_position + Vector3.UP * c.mitad.y * 0.7
	var fuego := c.get_node_or_null("FuegoCaos") as CPUParticles3D
	if fuego:
		fuego.emitting = false
		get_tree().create_timer(1.0, false).timeout.connect(fuego.queue_free)
	# el que iba adentro: fuera y TE FUNARON
	if c.conductor:
		var quien := c.conductor
		c.bajar()
		var s := ComponenteSalud.de(quien)
		if s and not s.muerto:
			s.matar(self)
	c.descompuesto = true
	c.acelerador = 0.0
	c.volante = 0.0
	c.freno_mano = true
	EfectosCaos.chamuscar(c, config.color_cascaron)
	EfectosCombate.humo_carro(c, Vector3(0, c.mitad.y * 1.2, 0), 1.0, config.particulas_humo)
	if c.process_mode != Node.PROCESS_MODE_DISABLED:
		c.sleeping = false
		c.linear_velocity += Vector3.UP * config.salto_propio
		c.angular_velocity += Vector3(_azar.randf_range(-1, 1), _azar.randf_range(-0.5, 0.5), _azar.randf_range(-1, 1)) * 1.4
		_empujados[c.get_instance_id()] = _cuadro
	explotar(pos, 1.0, autor, c)
	_cascarones.append([c, config.segundos_cascaron])


func _simultaneas() -> int:
	var n := 0
	for t in _activas:
		if _tiempo - t < config.segundos_explosion:
			n += 1
	return n


# ---------------------------------------------------------------- cada cuadro

func _physics_process(delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	_tiempo += delta
	_cuadro += 1
	_choques(delta)
	_revisar_t -= delta
	if _revisar_t <= 0.0:
		_revisar_t = 0.25
		_revisar_salud()
	# fuegos → explosión (máx. `max_explosiones` a la vez: las demás esperan)
	if not _fuegos.is_empty():
		var hay := _simultaneas()
		for i in range(_fuegos.size() - 1, -1, -1):
			var f: Array = _fuegos[i]
			if not is_instance_valid(f[0]):
				_fuegos.remove_at(i)
				continue
			f[1] = float(f[1]) - delta
			if float(f[1]) > 0.0:
				continue
			if hay >= config.max_explosiones:
				stats.esperas += 1
				continue
			_fuegos.remove_at(i)
			hay += 1
			var c: Carro = f[0]
			var autor: Node = f[2] if is_instance_valid(f[2]) else null
			_explotar_carro(c, autor)
	# cascarones: se quitan cuando nadie los ve
	for i in range(_cascarones.size() - 1, -1, -1):
		var e: Array = _cascarones[i]
		if not is_instance_valid(e[0]):
			_cascarones.remove_at(i)
			continue
		var c: Carro = e[0]
		e[1] = float(e[1]) - delta
		if float(e[1]) > 0.0:
			continue
		if _a_la_vista(c.global_position) and c.global_position.distance_to(_jugador.global_position) < 120.0:
			e[1] = 3.0
			continue
		_cascarones.remove_at(i)
		_quitar_cascaron(c)
	while _activas.size() > 0 and _tiempo - _activas[0] > config.segundos_explosion * 2.0:
		_activas.remove_at(0)
	costo_us = lerpf(costo_us, float(Time.get_ticks_usec() - t0), 0.05)


## Choques: el cambio de velocidad horizontal de un cuadro a otro (como el
## sonido de choques) en los carros con física cerca del jugador. Un choque
## dura varios cuadros: se suma el cambio mientras pase de `dv_cuadro` y al
## terminar, si el total pasa de `dv_dano`, duele.
func _choques(delta: float) -> void:
	if _jugador == null:
		return
	var yo := _jugador.global_position
	var r2 := config.radio_choques * config.radio_choques
	var nuevos := {}
	for n in get_tree().get_nodes_in_group("vehiculos"):
		var c := n as Carro
		if c == null or not c.visible or c.process_mode == Node.PROCESS_MODE_DISABLED:
			continue
		var pos := c.global_position
		if pos.distance_squared_to(yo) > r2:
			continue
		var id := c.get_instance_id()
		var v := c.linear_velocity
		var antes: Variant = _vel_prev.get(id)
		var suma := 0.0
		nuevos[id] = [v, pos, 0.0]
		if antes == null or _cuadro - int(_empujados.get(id, -99)) <= 2:
			continue
		var v0: Vector3 = antes[0]
		var esperado: Vector3 = (antes[1] as Vector3) + v0 * delta
		if pos.distance_to(esperado) > config.salto_maximo:
			continue   # teletransporte (recentrado, aparecer, enderezar…)
		suma = float(antes[2])
		var dv := (v - v0).slide(Vector3.UP).length()
		if dv > config.dv_cuadro:
			nuevos[id][2] = suma + dv   # el choque sigue
			continue
		if suma <= config.dv_dano or int(c.get_meta("caos_estado", 0)) >= 2:
			continue
		var dano := (suma - config.dv_dano) * config.dano_por_dv
		if c.has_meta("motor") and bool(c.get_meta("motor")):
			dano *= config.factor_choque_motor
		if dano <= 0.0:
			continue
		stats.choques += 1
		ultimo_choque = {"carro": c.name, "dv": suma, "dano": dano}
		var autor: Node = null
		var jc := _jugador.carro
		if jc and (jc == c or jc.global_position.distance_to(pos) < c.mitad.z + jc.mitad.z + 2.0):
			autor = _jugador
		danar_carro(c, dano, autor, pos)
	_vel_prev = nuevos
	if _cuadro % 120 == 0:
		for k in _empujados.keys():
			if _cuadro - int(_empujados[k]) > 10:
				_empujados.erase(k)


## Carros a los que Combate (u otro) les quitó vida sin pasar por Caos.
func _revisar_salud() -> void:
	for n in get_tree().get_nodes_in_group("vehiculos"):
		var s := ComponenteSalud.de(n)
		if s == null:
			continue
		_vigilar(n, s)
		if s.muerto and int(n.get_meta("caos_estado", 0)) == 0:
			_al_morir_carro(s.ultimo_autor, n)


func _quitar_cascaron(c: Carro) -> void:
	var dueno := c.get_parent()
	if dueno and dueno.has_method("carro_destruido") and dueno.carro_destruido(c):
		return
	if c.has_meta("caos_motor"):
		return   # de una carrera/misión: lo quita quien lo creó
	if c.conductor:
		return
	c.queue_free()


func _process(delta: float) -> void:
	if _sacudida <= 0.0:
		return
	_sacudida -= delta
	var cam := get_viewport().get_camera_3d()
	if cam != _cam_sacudida and is_instance_valid(_cam_sacudida):
		_cam_sacudida.h_offset = 0.0
		_cam_sacudida.v_offset = 0.0
	_cam_sacudida = cam
	if cam == null:
		return
	if _sacudida <= 0.0:
		cam.h_offset = 0.0
		cam.v_offset = 0.0
		return
	var a := _sacudida_max * (_sacudida / config.sacudida_segundos)
	cam.h_offset = _azar.randf_range(-a, a)
	cam.v_offset = _azar.randf_range(-a, a) * 0.7


func _sacudir(pos: Vector3, potencia: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var d := cam.global_position.distance_to(pos)
	if d > config.sacudida_radio:
		return
	var a := config.sacudida * potencia * (1.0 - d / config.sacudida_radio)
	if a > _sacudida_max * (_sacudida / maxf(config.sacudida_segundos, 0.01)):
		_sacudida_max = a
		_sacudida = config.sacudida_segundos


# ---------------------------------------------------------------- pánico

## Explosión o disparo: peatones (huyen / al piso / gritan), testigos (calor)
## y tránsito (frena, abandona el carro).
func _alarma(pos: Vector3, radio: float, explosion: bool, autor: Node) -> void:
	stats.panicos += 1
	if _peatones and "personas" in _peatones:
		var gritos := 0
		var r2 := radio * radio
		for p: Dictionary in _peatones.personas:
			if p.has("control") or _peatones.tumbado(p):
				continue
			var pp: Vector3 = p.pos
			var d2 := pp.distance_squared_to(pos)
			if d2 > r2:
				continue
			if d2 < r2 * 0.4 and _azar.randf() < config.probabilidad_tirarse:
				# se tira al piso a cubrirse (y luego sale corriendo)
				_peatones.golpear(p, (pp - pos), 0.0, true, 1.0, config.segundos_tirado_panico)
				p.susto = config.segundos_panico
				p.susto_de = pos
				p.susto_vel = config.velocidad_panico
				p.susto_revisa = 0.0
				stats.tirados += 1
			elif gritos < config.max_gritos and _tiempo - _grito_t > 1.2 and _azar.randf() < config.probabilidad_gritar:
				gritos += 1
				stats.gritos += 1
				Sonido.efecto(_snd.grito if _azar.randf() < 0.5 else _snd.grito_2, pp + Vector3.UP * 1.6,
					config.db_grito, _azar.randf_range(0.9, 1.25))
		if gritos > 0:
			_grito_t = _tiempo
		_peatones.asustar(pos, radio, config.segundos_panico, config.velocidad_panico)
		# testigos: los que están cerca del jugador cuando él fue
		if autor == _jugador and _jugador:
			var t2 := config.radio_testigos * config.radio_testigos
			var n := 0
			for p: Dictionary in _peatones.personas:
				if (p.pos as Vector3).distance_squared_to(_jugador.global_position) < t2:
					n += 1
			if n > 0:
				stats.testigos += n
				_calor(minf(n * config.calor_por_testigo, config.calor_testigos_max), "testigos")
	if _transito and _transito.has_method("alarmar"):
		var r := config.radio_frenar_explosion if explosion else config.radio_frenar_disparo
		var prob := config.probabilidad_abandonar_explosion if explosion else config.probabilidad_abandonar_disparo
		var fuera: Array = _transito.alarmar(pos, r, config.segundos_frenar, prob, config.radio_abandonar)
		for c: Carro in fuera:
			stats.abandonados += 1
			# el conductor sale corriendo por la puerta (lejos del ruido)
			if _peatones and _peatones.has_method("agregar_huyendo"):
				var puerta := c.global_transform * Vector3(-(c.mitad.x + 0.5), 0.0, -0.3)
				_peatones.agregar_huyendo(puerta, pos, config.segundos_huir_conductor, config.velocidad_panico)


func _calor(n: float, motivo: String) -> void:
	if n > 0.0 and _busqueda and _busqueda.has_method("sumar_calor"):
		_busqueda.sumar_calor(n, motivo)


# ---------------------------------------------------------------- sonido

func _sonar(pos: Vector3) -> void:
	var s := get_node_or_null("/root/Sonido")
	if s == null or not bool(s.get("_activo")) or not bool(s.get("_desbloqueado")):
		return
	if _voces.is_empty():
		for i in 3:
			var p := AudioStreamPlayer3D.new()
			p.name = "Estruendo%d" % i
			p.unit_size = 28.0
			p.max_distance = 600.0
			p.attenuation_filter_cutoff_hz = 2500.0
			p.attenuation_filter_db = -12.0
			p.panning_strength = 0.6
			if AudioServer.get_bus_index("Efectos") >= 0:
				p.bus = &"Efectos"
			add_child(p)
			_voces.append(p)
	var cam := get_viewport().get_camera_3d()
	var lejos := cam != null and cam.global_position.distance_to(pos) > 120.0
	var v := _voces[_voz_i]
	_voz_i = (_voz_i + 1) % _voces.size()
	v.stream = _snd.estruendo_lejos if lejos else _snd.estruendo
	v.global_position = pos
	v.volume_db = config.db_explosion
	v.pitch_scale = _azar.randf_range(0.85, 1.08)
	v.play()


# ---------------------------------------------------------------- tanques de gas

## Pone `tanques` tanques de gas (en pilas) sobre banquetas cerca del jugador.
func _poner_tanques() -> void:
	if _ciudad == null or _jugador == null:
		return
	var yo := _jugador.global_position
	var tramos: Array = []
	var cuadros := _ciudad.cuadros_actuales()
	for k in cuadros:
		var nodo: Node3D = cuadros[k]
		var pts: PackedVector3Array = nodo.get_meta("banquetas", PackedVector3Array())
		for i in range(0, pts.size() - 1, 2):
			var a := nodo.to_global(pts[i])
			var b := nodo.to_global(pts[i + 1])
			var m := (a + b) * 0.5
			var dm := m.distance_to(yo)
			if dm < config.radio_tanques and dm > 12.0 and a.distance_to(b) > 6.0:
				tramos.append([a, b])
	if tramos.is_empty():
		get_tree().create_timer(3.0, false).timeout.connect(_poner_tanques)
		return
	var pilas := ceili(float(config.tanques) / maxi(config.tanques_por_pila, 1))
	var puestos := 0
	for _i in pilas * 6:
		if puestos >= config.tanques:
			break
		var t: Array = tramos[_azar.randi() % tramos.size()]
		var a: Vector3 = t[0]
		var b: Vector3 = t[1]
		var p := a.lerp(b, _azar.randf_range(0.3, 0.7))
		# banquetas encimadas con el asfalto de otra calle (Macrobús…): ahí no (docs/props_arroyo.md)
		var pr := _ciudad.a_real(p)
		if ArroyoCalles.en_arroyo(Vector2(pr.x, pr.z), -0.5):
			continue
		var lejos := true
		for x in tanques:
			if x.global_position.distance_to(p) < 15.0:
				lejos = false
		if not lejos:
			continue
		var lado := (b - a).normalized()
		for j in mini(config.tanques_por_pila, config.tanques - puestos):
			var q := p + lado * (j * 0.75)
			q.y = (_ciudad.altura_escena(q) if _ciudad.has_method("altura_escena") else q.y) + 0.26
			crear_tanque(q)
			puestos += 1


## Un tanque de gas en `pos` (pies, global). Público para misiones/pruebas.
func crear_tanque(pos: Vector3) -> Node3D:
	var t: RigidBody3D = TANQUE.new()
	t.caos = self
	add_child(t)
	t.global_position = pos + Vector3.UP * 0.62
	tanques.append(t)
	t.tree_exiting.connect(func(): tanques.erase(t))
	return t


func _recorrer(d: Vector3) -> void:
	for t in tanques:
		if is_instance_valid(t):
			t.global_position -= d


# ---------------------------------------------------------------- util

func _a_la_vista(pos: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d()
	return cam != null and cam.is_position_in_frustum(pos + Vector3.UP)


func _exit_tree() -> void:
	EfectosCaos.limpiar()
	SonidosCaos.limpiar()
