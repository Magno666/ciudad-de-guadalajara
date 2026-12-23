class_name Combate
extends Node3D
## Módulo de combate (nodo `Combate` de escenas/Mundo.tscn). Base para los
## modos "Guerra de pandillas" y "Zombies"; en el mundo Protagonista de hoy solo
## están prendidos los puños (ver ConfigCombate "Cuándo está activo").
##
## - Vida del jugador (componente Salud, `Salud.curar(n)` para la fonda),
##   barra arriba a la derecha bajo el marcador de Progreso.
## - Puños y patadas: combo jab–jab–patada, apunta al más cercano al frente,
##   empuja y tumba peatones (hooks en peatones.gd), suma calor de búsqueda.
## - Armas (apagadas en el modo actual): bate y pistola (hitscan desde la
##   cámara, mira al centro, clic derecho apunta), teclas 1–3 o rueda, balas.
## - Muerte: "TE FUNARON", reaparece en el hospital (o guarida) más cercano,
##   pierde dinero (Progreso.sumar) y se le quitan las estrellas.
## - Peatones: los cercanos huyen; algunos se ponen al tiro y te pegan.
## Todo en recursos/combate/config_combate.tres y recursos/combate/armas/*.tres.
## Ver docs/combate.md.

signal jugador_murio
signal jugador_reaparecio(lugar: String)
## Le pegó a algo: blanco = Dictionary (peatón) o Node (enemigo/carro).
signal golpe_dado(blanco: Variant, dano: float)
## El jugador disparó (boca del cañón). Lo escucha Caos (pánico, tránsito).
signal disparo_hecho(pos: Vector3)

@export var config: ConfigCombate

## Puños, vida y muerte.
var activo := false
## Bate, pistola…
var armas_activas := false
var salud: ComponenteSalud
var arma: ConfigArma
var muerto := false
var costo_us := 0.0                  ## promedio móvil de _physics_process
var stats := {"golpes": 0, "aciertos": 0, "peatones": 0, "noqueados": 0, "tiros": 0,
	"tiros_acertados": 0, "peleoneros": 0, "muertes": 0, "danio_recibido": 0.0}

var _jugador: Jugador
var _ciudad: Ciudad
var _peatones: Node
var _busqueda: Node
var _cuerpo: Node3D
var _modelo: Node3D
var _pivote: Node3D
var _inclinacion: Node3D
var _brazo: SpringArm3D
var _camara: Camera3D
var _hud: HudCombate
var _snd: SonidosCombate
var _azar := RandomNumberGenerator.new()
var _dist_camara := 4.0
var _hombro := 0.5
var _fov := 75.0
var _camara_movida := false          ## la cámara no está en su lugar normal (apuntando o regresando)

var _inventario: Array[ConfigArma] = []
var _cargador := {}                  ## id -> balas en el cargador
var _reserva := {}                   ## id -> balas de reserva

var _golpe_t := -1.0                 ## s desde que empezó el golpe (-1 = ninguno)
var _golpe_i := 0                    ## golpe del combo
var _golpe_pego := false
var _combo_pedido := false
var _desde_golpe := 99.0
var _blanco: Variant = null          ## Dictionary (peatón) o Node3D
var _guardia_t := 0.0
var _apuntando := false
var _apunta := 0.0
var _cadencia_t := 0.0
var _recargando := 0.0
var _desde_tiro := 99.0
var _retroceso := 0.0                ## rad de cámara que falta regresar tras los tiros
var _peleoneros: Array[Dictionary] = []


func _ready() -> void:
	add_to_group("botones_tactiles")   # cambiar de arma con el dedo
	_azar.randomize()
	var mundo := get_parent()
	_jugador = mundo.get_node("Jugador")
	_ciudad = mundo.get_node_or_null("Ciudad")
	_peatones = mundo.get_node_or_null("Peatones")
	_busqueda = mundo.get_node_or_null("Busqueda")
	_modelo = _jugador.get_node("Modelo")
	_cuerpo = _jugador.get_node("Modelo/Cuerpo")
	_pivote = _jugador.get_node("PivoteCamara")
	_inclinacion = _jugador.get_node("PivoteCamara/Inclinacion")
	_brazo = _jugador.get_node("PivoteCamara/Inclinacion/Brazo")
	_camara = _jugador.get_node("PivoteCamara/Inclinacion/Brazo/Camara")
	_dist_camara = _brazo.spring_length
	_hombro = _brazo.position.x
	_fov = _camara.fov
	_snd = SonidosCombate.comun()
	_armar_acciones()
	_hud = HudCombate.new(config)
	add_child(_hud)
	if _busqueda and _busqueda.has_signal("atrapado"):
		_busqueda.atrapado.connect(_al_ser_atrapado)
	var args := OS.get_cmdline_user_args()
	revisar_modo("--combate-armas" in args)


## Lee el autoload Modo (si existe) y prende/apaga según la config.
## `forzar_armas`: todo prendido (escena de prueba, --combate-armas).
func revisar_modo(forzar_armas := false) -> void:
	var modo := get_node_or_null("/root/Modo")
	var todo := forzar_armas
	if modo and modo.has_method("tiene"):
		todo = todo or bool(modo.tiene(config.bandera_modo))
	activar(todo or config.punos_en_mundo, todo or config.armas_en_mundo)


## Prende/apaga el combate. Sin `punos` no hay vida ni muerte (Salud.curar no hace nada).
func activar(punos: bool, armas: bool) -> void:
	activo = punos or armas
	armas_activas = armas
	if activo and salud == null:
		salud = ComponenteSalud.de_o_nueva(_jugador, config.vida_jugador)
		salud.vida_max = config.vida_jugador
		salud.cambio.connect(_al_cambiar_vida)
		salud.dano_recibido.connect(_al_recibir_dano)
		salud.murio.connect(_al_morir)
	if salud:
		Salud.registrar_jugador(salud if activo else null)
	_inventario.clear()
	for a in config.armas:
		if a.tipo == ConfigArma.Tipo.PUNOS or armas:
			_inventario.append(a)
			if a.tipo == ConfigArma.Tipo.DISPARO and not _cargador.has(a.id):
				_cargador[a.id] = a.cargador
				_reserva[a.id] = int(config.municion_inicial.get(a.id, 0))
	_inventario.sort_custom(func(x: ConfigArma, y: ConfigArma) -> bool: return x.ranura < y.ranura)
	arma = _inventario[0] if not _inventario.is_empty() else null
	_hud.visible_todo(activo)
	set_physics_process(activo)
	set_process_unhandled_input(activo)
	_soltar_todos()
	_actualizar_hud()
	if salud:
		_al_cambiar_vida(salud.vida, salud.vida_max)


## Para la economía/misiones: da un arma (por id de config.armas) y balas.
func dar_arma(id: String, balas := 0) -> bool:
	for a in config.armas:
		if a.id == id:
			if not _inventario.has(a):
				_inventario.append(a)
				_inventario.sort_custom(func(x: ConfigArma, y: ConfigArma) -> bool: return x.ranura < y.ranura)
				_cargador[a.id] = int(_cargador.get(a.id, a.cargador))
			_reserva[a.id] = int(_reserva.get(a.id, 0)) + balas
			_actualizar_hud()
			return true
	return false


func balas(id: String) -> Vector2i:
	return Vector2i(int(_cargador.get(id, 0)), int(_reserva.get(id, 0)))


# ---------------------------------------------------------------- controles

func _armar_acciones() -> void:
	var izq := InputEventMouseButton.new()
	izq.button_index = MOUSE_BUTTON_LEFT
	var der := InputEventMouseButton.new()
	der.button_index = MOUSE_BUTTON_RIGHT
	var gatillo := InputEventJoypadMotion.new()
	gatillo.axis = JOY_AXIS_TRIGGER_LEFT
	gatillo.axis_value = 1.0
	_accion("atacar", [izq, _tecla(config.tecla_atacar), _boton(config.boton_atacar)])
	_accion("apuntar", [der, gatillo])
	_accion("recargar", [_tecla(config.tecla_recargar)])
	_accion("arma_siguiente", [_boton(config.boton_siguiente_arma)])
	for i in 3:
		_accion("arma_%d" % (i + 1), [_tecla(KEY_1 + i)])


func _tecla(k: Key) -> InputEvent:
	if k == KEY_NONE:
		return null
	var e := InputEventKey.new()
	e.physical_keycode = k
	return e


func _boton(b: JoyButton) -> InputEvent:
	if b == JOY_BUTTON_INVALID:
		return null
	var e := InputEventJoypadButton.new()
	e.button_index = b
	return e


func _accion(nombre: String, eventos: Array) -> void:
	if InputMap.has_action(nombre):
		return
	InputMap.add_action(nombre, 0.3)
	for e in eventos:
		if e != null:
			InputMap.action_add_event(nombre, e)


func _unhandled_input(evento: InputEvent) -> void:
	if muerto or _jugador.carro != null or get_tree().paused:
		_apuntando = false
		return
	# con el mouse suelto (menús), el primer clic solo lo captura (jugador.gd)
	if evento is InputEventMouseButton and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if evento.is_action_pressed("atacar"):
		atacar()
	elif evento.is_action("apuntar"):
		apuntar(evento.is_pressed())
	elif evento.is_action_pressed("recargar"):
		recargar()
	elif evento.is_action_pressed("arma_siguiente"):
		cambiar_arma(1)
	elif config.usar_rueda and evento is InputEventMouseButton and evento.pressed \
			and evento.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		cambiar_arma(1 if evento.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1)
	else:
		for i in 3:
			if evento.is_action_pressed("arma_%d" % (i + 1)):
				elegir_ranura(i + 1)
				break


## Botón de contexto para el cel (ControlesTactiles): a pie y con 2+ armas.
func botones_tactiles() -> Array:
	if muerto or _jugador == null or _jugador.carro != null or _inventario.size() < 2 or config.boton_tactil_arma.is_empty():
		return []
	return [{"texto": config.boton_tactil_arma, "accion": "arma_siguiente"}]


func cambiar_arma(paso: int) -> void:
	if _inventario.size() < 2 or _golpe_t >= 0.0:
		return
	var i := _inventario.find(arma)
	arma = _inventario[wrapi(i + paso, 0, _inventario.size())]
	_al_cambiar_arma()


func elegir_ranura(n: int) -> void:
	for a in _inventario:
		if a.ranura == n and _golpe_t < 0.0:
			arma = a
			_al_cambiar_arma()
			return


func _al_cambiar_arma() -> void:
	_recargando = 0.0
	_combo_pedido = false
	if arma.tipo != ConfigArma.Tipo.DISPARO:
		_apuntando = false
	_actualizar_hud()


func apuntar(si: bool) -> void:
	_apuntando = si and arma != null and arma.tipo == ConfigArma.Tipo.DISPARO


func atacar() -> void:
	if not activo or muerto or arma == null or _jugador.carro != null:
		return
	if arma.tipo == ConfigArma.Tipo.DISPARO:
		_disparar()
	elif _golpe_t < 0.0:
		_empezar_golpe()
	elif _golpe_t > arma.duracion * 0.35:
		_combo_pedido = true


# ---------------------------------------------------------------- cada cuadro

func _physics_process(delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	_cadencia_t -= delta
	_desde_tiro += delta
	_guardia_t -= delta
	if _recargando > 0.0:
		_recargando -= delta
		if _recargando <= 0.0:
			_terminar_recarga()
	var a_pie := _jugador.carro == null and not muerto
	if not a_pie:
		_apuntando = false
		_golpe_t = -1.0
	# --- golpe en curso
	if _golpe_t >= 0.0 and arma:
		_golpe_t += delta
		if not _golpe_pego and _golpe_t >= arma.duracion * arma.momento_impacto:
			_impacto()
		if _golpe_t >= arma.duracion:
			_golpe_t = -1.0
			_desde_golpe = 0.0
			_golpe_i = (_golpe_i + 1) % maxi(arma.danos.size(), 1)
			if _combo_pedido:
				_combo_pedido = false
				_empezar_golpe()
	else:
		_desde_golpe += delta
		if arma and _desde_golpe > arma.ventana_combo:
			_golpe_i = 0
	# --- hacia dónde mira el cuerpo y qué tan rápido camina
	var con_pistola := arma != null and arma.tipo == ConfigArma.Tipo.DISPARO
	if muerto:
		_jugador.orientacion_forzada = NAN
	elif _golpe_t >= 0.0 and _blanco_valido():
		var d := _pos_blanco(_blanco) - _jugador.global_position
		_jugador.orientacion_forzada = atan2(-d.x, -d.z)
	elif _apuntando or (con_pistola and _desde_tiro < 0.6):
		_jugador.orientacion_forzada = _pivote.rotation.y
	else:
		_jugador.orientacion_forzada = NAN
	var factor := 1.0
	if _golpe_t >= 0.0:
		factor = config.velocidad_golpeando
	elif _apuntando:
		factor = config.velocidad_apuntando
	_jugador.factor_velocidad = factor
	# --- poses
	_apunta = move_toward(_apunta, 1.0 if (_apuntando or (con_pistola and _desde_tiro < 0.6)) and a_pie else 0.0, delta * 8.0)
	_cuerpo.guardia_objetivo = 1.0 if (arma and arma.tipo == ConfigArma.Tipo.PUNOS and _guardia_t > 0.0 and a_pie) else 0.0
	_cuerpo.arma = _arma_visual()
	_cuerpo.apunta = _apunta if con_pistola else 0.0
	_cuerpo.alza = _inclinacion.rotation.x + 0.1
	# --- la cámara regresa sola del retroceso
	if _retroceso > 0.0:
		var baja := minf(_retroceso, config.recuperar_retroceso * delta)
		_retroceso -= baja
		_inclinacion.rotation.x -= baja
	# --- cámara al apuntar
	var k := 1.0 - exp(-config.rapidez_camara * delta)
	# (solo se toca mientras apunta o regresa: no pelea con otras mecánicas)
	var apunta_cam := _apuntando and a_pie
	if apunta_cam or _camara_movida:
		_camara_movida = apunta_cam or absf(_brazo.spring_length - _dist_camara) > 0.01 or absf(_camara.fov - _fov) > 0.05
		_brazo.spring_length = lerpf(_brazo.spring_length, config.distancia_apuntar if apunta_cam else _dist_camara, k)
		_brazo.position.x = lerpf(_brazo.position.x, config.hombro_apuntar if apunta_cam else _hombro, k)
		_camara.fov = lerpf(_camara.fov, config.fov_apuntar if apunta_cam else _fov, k)
		if not _camara_movida:
			_brazo.spring_length = _dist_camara
			_brazo.position.x = _hombro
			_camara.fov = _fov
	_hud.poner_arma(_texto_arma(), con_pistola and a_pie)
	_peleas(delta)
	costo_us = lerpf(costo_us, float(Time.get_ticks_usec() - t0), 0.05)


func _arma_visual() -> int:
	if arma == null:
		return Andar.Arma.NADA
	match arma.id:
		"bate":
			return Andar.Arma.BATE
		"pistola":
			return Andar.Arma.PISTOLA
	return Andar.Arma.NADA


func _texto_arma() -> String:
	if not armas_activas or arma == null:
		return ""
	if arma.tipo == ConfigArma.Tipo.DISPARO:
		var b := balas(arma.id)
		return "%s  %d / %d%s" % [arma.nombre, b.x, b.y, "  (recargando)" if _recargando > 0.0 else ""]
	return arma.nombre


func _actualizar_hud() -> void:
	if _hud:
		_hud.poner_arma(_texto_arma(), arma != null and arma.tipo == ConfigArma.Tipo.DISPARO)


# ---------------------------------------------------------------- golpes

func _empezar_golpe() -> void:
	if _desde_golpe > arma.ventana_combo:
		_golpe_i = 0
	_golpe_i = _golpe_i % maxi(arma.danos.size(), 1)
	var tipo := Andar.Golpe.BATAZO
	if arma.tipo == ConfigArma.Tipo.PUNOS:
		tipo = [Andar.Golpe.JAB_DER, Andar.Golpe.JAB_IZQ, Andar.Golpe.PATADA][_golpe_i % 3]
	_blanco = _buscar_blanco()
	if _blanco_valido():
		var d := (_pos_blanco(_blanco) - _jugador.global_position).slide(Vector3.UP)
		if d.length() > arma.alcance * 0.8:
			var dir := d.normalized()
			_jugador.velocity.x += dir.x * arma.embestida
			_jugador.velocity.z += dir.z * arma.embestida
	_cuerpo.golpear(tipo, arma.duracion)
	_golpe_t = 0.0
	_golpe_pego = false
	_guardia_t = config.segundos_guardia
	stats.golpes += 1


## Lo más cercano al frente (cono de `arma.cono`) a menos de `arma.busqueda` m:
## peatones de pie y nodos del grupo "combatientes" vivos.
func _buscar_blanco() -> Variant:
	var yo := _jugador.global_position
	var frente := (-_modelo.global_basis.z).slide(Vector3.UP).normalized()
	var limite := cos(deg_to_rad(arma.cono))
	var mejor: Variant = null
	var mejor_p := INF
	if _peatones:
		for p: Dictionary in _peatones.personas:
			if _peatones.tumbado(p):
				continue
			var pp := _puntaje((p.pos as Vector3) - yo, frente, limite)
			if pp < mejor_p:
				mejor_p = pp
				mejor = p
	for n in get_tree().get_nodes_in_group("combatientes"):
		var s := ComponenteSalud.de(n)
		if n == _jugador or s == null or s.muerto:
			continue
		var pn := _puntaje((n as Node3D).global_position - yo, frente, limite)
		if pn < mejor_p:
			mejor_p = pn
			mejor = n
	return mejor


func _puntaje(d: Vector3, frente: Vector3, limite: float) -> float:
	d = d.slide(Vector3.UP)
	var dist := d.length()
	if dist > arma.busqueda or dist < 0.01:
		return INF if dist >= 0.01 else 0.0
	var c := d.dot(frente) / dist
	if c < limite:
		return INF
	return dist * (2.0 - c)


func _blanco_valido() -> bool:
	if _blanco is Dictionary:
		return _peatones != null and not _peatones.tumbado(_blanco) and _peatones.personas.has(_blanco)
	return _blanco is Node3D and is_instance_valid(_blanco)


func _pos_blanco(b: Variant) -> Vector3:
	return b.pos if b is Dictionary else (b as Node3D).global_position


func _impacto() -> void:
	_golpe_pego = true
	var i := _golpe_i % maxi(arma.danos.size(), 1)
	var dano: float = arma.danos[i] if i < arma.danos.size() else 10.0
	# el gimnasio de la economía (Genética alemana 0–100) pega hasta +50 %
	var eco := get_parent().get_node_or_null("Economia")
	if eco and eco.has_method("stat"):
		dano *= 1.0 + clampf(float(eco.stat("genetica_alemana")), 0.0, 100.0) / 200.0
	var tumbar: bool = arma.tumba[i] if i < arma.tumba.size() else false
	var yo := _jugador.global_position
	var pecho := yo + Vector3.UP * 1.3
	if _blanco_valido() and (_pos_blanco(_blanco) - yo).slide(Vector3.UP).length() <= arma.alcance + 0.45:
		var dir := (_pos_blanco(_blanco) - yo).slide(Vector3.UP).normalized()
		_pegar(_blanco, dano, dir, tumbar, arma, false)
		Sonido.efecto(_snd.batazo if arma.tipo == ConfigArma.Tipo.CUERPO else _snd.golpe, pecho + dir * 0.6, 0.0, _azar.randf_range(0.9, 1.12))
		return
	# ¿un carro enfrente? (bate o patada a la lámina)
	var frente := (-_modelo.global_basis.z).slide(Vector3.UP).normalized()
	var q := PhysicsRayQueryParameters3D.create(pecho - Vector3.UP * 0.4, pecho - Vector3.UP * 0.4 + frente * (arma.alcance + 0.3))
	q.exclude = [_jugador.get_rid()]
	var r := get_world_3d().direct_space_state.intersect_ray(q)
	if not r.is_empty() and r.collider is Carro:
		danar_carro(r.collider, dano * 0.5)
		Sonido.efecto(_snd.batazo, r.position, -3.0, _azar.randf_range(0.7, 0.85))
		return
	Sonido.efecto(_snd.aire, pecho + frente * 0.5, -6.0, _azar.randf_range(0.9, 1.25))


## Aplica un golpe/tiro a un blanco (peatón = Dictionary, o nodo con Salud).
func _pegar(b: Variant, dano: float, dir: Vector3, tumbar: bool, a: ConfigArma, tiro: bool) -> void:
	stats.aciertos += 1
	if b is Dictionary:
		danar_peaton(b, dano, dir, tumbar, a, tiro)
	else:
		var n := b as Node
		var s := ComponenteSalud.de(n)
		if s:
			s.danar(dano, _jugador.global_position, _jugador)
		if n.has_method("recibir_golpe"):
			n.recibir_golpe(dir, tumbar or (s != null and s.muerto), a)
		elif n is Carro:
			danar_carro(n, dano)
	golpe_dado.emit(b, dano)


## Daño a un peatón (vida = clave "vida" de su Dictionary en peatones.gd).
## Sin vida: noqueado (tirado más tiempo y al levantarse se va). Suma calor.
func danar_peaton(p: Dictionary, dano: float, dir: Vector3, tumbar: bool, a: ConfigArma, tiro := false) -> void:
	if _peatones == null:
		return
	var vida: float = float(p.get("vida", config.vida_peaton)) - dano
	p.vida = vida
	stats.peatones += 1
	var pos: Vector3 = p.pos
	if vida <= 0.0:
		_soltar(p, false)
		_peatones.golpear(p, dir, 0.0, true, a.empuje_tumbar if not tiro else a.empuje_disparo, config.segundos_noqueado, true)
		p.erase("susto")
		stats.noqueados += 1
		_calor(a.calor_por_noqueo, "noqueo")
	else:
		_peatones.golpear(p, dir, a.empuje, tumbar, a.empuje_tumbar if not tiro else a.empuje_disparo)
		_calor(a.calor_por_golpe, "golpe_peaton")
		if not p.has("control"):
			if not tiro and _peleoneros.size() < config.max_peleoneros and _azar.randf() < config.probabilidad_responder:
				_hacer_peleonero(p)
			else:
				_asustar_uno(p)
	_peatones.asustar(pos, config.radio_susto * (1.6 if tiro else 1.0), config.segundos_susto, config.velocidad_huir)


## Este peatón sale corriendo lejos del jugador (al levantarse, si está tirado).
func _asustar_uno(p: Dictionary) -> void:
	p.susto = config.segundos_susto
	p.susto_de = _jugador.global_position
	p.susto_vel = config.velocidad_huir
	p.susto_revisa = 0.0
	p.erase("susto_dir")


func _calor(n: float, motivo: String) -> void:
	if n > 0.0 and _busqueda and _busqueda.has_method("sumar_calor"):
		_busqueda.sumar_calor(n, motivo)


## Daño a un carro (Salud creada al vuelo) y humo desde `humo_desde`.
func danar_carro(c: Node3D, dano: float) -> void:
	var s := ComponenteSalud.de_o_nueva(c, config.vida_carro)
	if not s.murio.is_connected(_carro_muerto):
		s.murio.connect(_carro_muerto.bind(c))
	s.danar(dano, _jugador.global_position, _jugador)
	var f := s.fraccion()
	if f < config.humo_desde:
		var mitad: Vector3 = c.get("mitad") if c.get("mitad") != null else Vector3(1, 0.7, 2.2)
		EfectosCombate.humo_carro(c, Vector3(0, mitad.y * 1.3, -mitad.z * 0.7), 1.0 - f / config.humo_desde, config.particulas_humo)


func _carro_muerto(_autor: Node, c: Node3D) -> void:
	if is_instance_valid(c):
		c.set_meta("descompuesto", true)
		var mitad: Vector3 = c.get("mitad") if c.get("mitad") != null else Vector3(1, 0.7, 2.2)
		EfectosCombate.humo_carro(c, Vector3(0, mitad.y * 1.3, -mitad.z * 0.7), 1.0, config.particulas_humo * 2)


# ---------------------------------------------------------------- disparos

func _disparar() -> void:
	if _recargando > 0.0 or _cadencia_t > 0.0:
		return
	var id := arma.id
	if int(_cargador.get(id, 0)) <= 0:
		if int(_reserva.get(id, 0)) > 0:
			recargar()
		else:
			Sonido.efecto(_snd.clic, _jugador.global_position + Vector3.UP * 1.3, -6.0)
			_cadencia_t = arma.cadencia
		return
	_cargador[id] = int(_cargador[id]) - 1
	_cadencia_t = arma.cadencia
	_desde_tiro = 0.0
	stats.tiros += 1
	# rayo desde la cámara por el centro de la pantalla (con dispersión)
	var origen := _camara.global_position
	var disp := deg_to_rad(arma.dispersion * (0.5 if _apuntando else 1.0))
	var dir := -_camara.global_basis.z
	dir = dir.rotated(_camara.global_basis.x, _azar.randf_range(-disp, disp)).rotated(Vector3.UP, _azar.randf_range(-disp, disp))
	var pecho := _jugador.global_position + Vector3.UP * 1.3
	var desde := origen + dir * maxf((pecho - origen).dot(dir), 0.0)  # no pegarle a lo que está entre la cámara y el jugador
	var hasta := desde + dir * arma.alcance_disparo
	var q := PhysicsRayQueryParameters3D.create(desde, hasta)
	var excluir: Array[RID] = [_jugador.get_rid()]
	q.exclude = excluir
	var r := get_world_3d().direct_space_state.intersect_ray(q)
	var punto := hasta
	var dist_fis := arma.alcance_disparo
	if not r.is_empty():
		punto = r.position
		dist_fis = desde.distance_to(punto)
	# peatones: sin colisión, se prueba el rayo contra su "cápsula"
	var peaton: Variant = null
	if _peatones:
		var mejor := dist_fis
		for p: Dictionary in _peatones.personas:
			var pos: Vector3 = p.pos
			if _peatones.tumbado(p) or (pos - desde).dot(dir) < 0.0:
				continue
			var par := Geometry3D.get_closest_points_between_segments(desde, hasta, pos + Vector3.UP * 0.15, pos + Vector3.UP * 1.7)
			if par[0].distance_to(par[1]) < 0.32:
				var dd := desde.distance_to(par[0])
				if dd < mejor:
					mejor = dd
					peaton = p
					punto = par[0]
	if peaton != null:
		stats.tiros_acertados += 1
		_pegar(peaton, arma.dano_disparo, dir, true, arma, true)
	elif not r.is_empty():
		var col: Object = r.collider
		if ComponenteSalud.de(col as Node) != null and col != _jugador and not col is Carro:
			stats.tiros_acertados += 1
			_pegar(col, arma.dano_disparo, dir, false, arma, true)
		elif col is Carro:
			stats.tiros_acertados += 1
			danar_carro(col, arma.dano_disparo)
	# efectos
	var boca: Vector3 = _cuerpo.boca_pistola()
	EfectosCombate.fogonazo(get_parent(), boca)
	EfectosCombate.trazador(get_parent(), boca, punto)
	if punto != hasta:
		EfectosCombate.impacto(get_parent(), punto)
	Sonido.efecto(_snd.disparo, boca, 0.0, _azar.randf_range(0.95, 1.06))
	disparo_hecho.emit(boca)
	_cuerpo.golpear(Andar.Golpe.DISPARO, 0.22)
	var antes := _inclinacion.rotation.x
	_inclinacion.rotation.x = clampf(antes + arma.retroceso, deg_to_rad(_jugador.config.inclinacion_min), deg_to_rad(_jugador.config.inclinacion_max))
	_retroceso += _inclinacion.rotation.x - antes
	_pivote.rotation.y += _azar.randf_range(-0.4, 0.4) * arma.retroceso
	_hud.abrir_mira()
	_calor(arma.calor_por_tiro, "disparo")
	if _peatones:
		_peatones.asustar(_jugador.global_position, config.radio_susto * 2.0, config.segundos_susto, config.velocidad_huir)
	if int(_cargador[id]) <= 0 and int(_reserva.get(id, 0)) > 0:
		recargar()
	_actualizar_hud()


func recargar() -> void:
	if arma == null or arma.tipo != ConfigArma.Tipo.DISPARO or _recargando > 0.0:
		return
	if int(_cargador.get(arma.id, 0)) >= arma.cargador or int(_reserva.get(arma.id, 0)) <= 0:
		return
	_recargando = arma.segundos_recarga
	Sonido.efecto(_snd.recarga, _jugador.global_position + Vector3.UP * 1.2, -4.0)


func _terminar_recarga() -> void:
	var id := arma.id
	var falta := arma.cargador - int(_cargador.get(id, 0))
	var pasa := mini(falta, int(_reserva.get(id, 0)))
	_cargador[id] = int(_cargador.get(id, 0)) + pasa
	_reserva[id] = int(_reserva.get(id, 0)) - pasa
	_actualizar_hud()


# ---------------------------------------------------------------- peatones al tiro

func _hacer_peleonero(p: Dictionary) -> void:
	p.control = 0.0
	p.pelea = Vector3(1.0, -1.0, 0.0)
	p.pelea_espera = _azar.randf_range(0.3, 0.7)
	p.pelea_t = -1.0
	p.pelea_lado = 0
	p.pelea_vida = config.segundos_pelea
	p.erase("susto")
	_peleoneros.append(p)
	stats.peleoneros += 1


func _soltar(p: Dictionary, huir := true) -> void:
	var i := _peleoneros.find(p)
	if i >= 0:
		_peleoneros.remove_at(i)
	p.erase("control")
	p.erase("pelea")
	p.erase("giro_huida")
	p.inicio = p.pos
	if huir:
		_asustar_uno(p)


func _soltar_todos() -> void:
	for p in _peleoneros.duplicate():
		_soltar(p)


## Mueve y anima a los peatones que se pusieron al tiro (pocos: max_peleoneros).
func _peleas(delta: float) -> void:
	if _peleoneros.is_empty():
		return
	var yo := _jugador.global_position
	for p in _peleoneros.duplicate():
		if not _peatones.personas.has(p):
			_peleoneros.erase(p)
			continue
		if _peatones.tumbado(p):
			p.pelea_t = -1.0
			continue
		p.pelea_vida -= delta
		var d := (yo - (p.pos as Vector3)).slide(Vector3.UP)
		var dist := d.length()
		if p.pelea_vida <= 0.0 or muerto or _jugador.carro != null or dist > 25.0:
			_soltar(p)
			continue
		var dir := d / maxf(dist, 0.01)
		p.giro_huida = atan2(dir.x, dir.z)
		var avanza := 0.0
		if dist > config.alcance_peaton * 0.85:
			avanza = minf(config.velocidad_peleonero * delta, dist - config.alcance_peaton * 0.8)
			p.pos = (p.pos as Vector3) + dir * avanza
		p.control = avanza / delta if delta > 0.0 else 0.0
		p.pelea_espera -= delta
		var golpe := -1
		var k := 0.0
		if p.pelea_t < 0.0 and p.pelea_espera <= 0.0 and dist <= config.alcance_peaton + 0.3:
			p.pelea_t = 0.0
			p.pelea_pego = false
			p.pelea_lado = 1 - int(p.pelea_lado)
			p.pelea_espera = config.cadencia_peaton * _azar.randf_range(0.8, 1.3)
		if p.pelea_t >= 0.0:
			p.pelea_t += delta
			k = p.pelea_t / 0.42
			golpe = Andar.Golpe.JAB_DER if int(p.pelea_lado) == 0 else Andar.Golpe.JAB_IZQ
			if not p.pelea_pego and k >= 0.42:
				p.pelea_pego = true
				if dist <= config.alcance_peaton + 0.45 and salud:
					salud.danar(config.dano_peaton, p.pos, null)
					_jugador.velocity += dir * config.empuje_recibido
					Sonido.efecto(_snd.golpe, yo + Vector3.UP * 1.3, -2.0, _azar.randf_range(0.85, 1.05))
			if k >= 1.0:
				p.pelea_t = -1.0
				golpe = -1
				k = 0.0
		p.pelea = Vector3(1.0, golpe, k)


# ---------------------------------------------------------------- vida y muerte

func _al_cambiar_vida(vida: float, vida_max: float) -> void:
	_hud.poner_vida(vida / vida_max if vida_max > 0.0 else 0.0)


func _al_recibir_dano(cantidad: float, origen: Vector3, _autor: Node) -> void:
	stats.danio_recibido += cantidad
	if origen != Vector3.INF:
		var d := (_jugador.global_position - origen).slide(Vector3.UP)
		if d.length_squared() > 0.0001:
			_jugador.velocity += d.normalized() * config.empuje_recibido * 0.5


func _al_morir(_autor: Node) -> void:
	if muerto:
		return
	muerto = true
	stats.muertes += 1
	_golpe_t = -1.0
	_apuntando = false
	_soltar_todos()
	_jugador.controles_activos = false
	_jugador.orientacion_forzada = NAN
	if _busqueda and _busqueda.has_method("forzar_estrellas"):
		_busqueda.forzar_estrellas(0)
	jugador_murio.emit()
	var frase := config.frases_muerte[_azar.randi_range(0, config.frases_muerte.size() - 1)] if not config.frases_muerte.is_empty() else ""
	_hud.mostrar_muerte(config.texto_muerte, frase, config.imagen_muerte, config.color_muerte)
	Sonido.efecto(_snd.funado, _jugador.global_position + Vector3.UP, -2.0)
	Engine.time_scale = config.camara_lenta
	var tw := create_tween().set_ignore_time_scale(true)
	tw.tween_property(_cuerpo, "tumbado", 1.0, 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await get_tree().create_timer(config.segundos_pantalla, true, false, true).timeout
	_hud.negro(true, config.segundos_negro)
	await get_tree().create_timer(config.segundos_negro, true, false, true).timeout
	Engine.time_scale = 1.0
	var lugar := lugar_reaparicion()
	await _reaparecer(lugar[0], lugar[1])
	_hud.ocultar_muerte()
	_hud.negro(false, config.segundos_negro)


## Te agarró la patrulla (Busqueda.atrapado): el letrero de arresto
## (texto_arresto / imagen_arresto, NO el de muerte) con la multa, unos segundos (Busqueda ya te bajó del carro y te cobró).
func _al_ser_atrapado(multa: int) -> void:
	if muerto:
		return
	var frase := config.frase_arresto % multa if "%d" in config.frase_arresto else config.frase_arresto
	_hud.mostrar_muerte(config.texto_arresto, frase, config.imagen_arresto, config.color_arresto)
	await get_tree().create_timer(config.segundos_arresto, true, false, true).timeout
	if not muerto:
		_hud.ocultar_muerte()


## [posición en escena, nombre]: la guarida activa de la economía si compraste
## una (o un nodo del grupo "guarida"), si no el hospital más cercano.
func lugar_reaparicion() -> Array:
	var eco := get_parent().get_node_or_null("Economia")
	if eco and _ciudad:
		# economia.gd no tiene un getter público de la guarida activa todavía
		var metodo := "guarida_activa" if eco.has_method("guarida_activa") else "_guarida_activa"
		if eco.has_method(metodo):
			var g: Dictionary = eco.call(metodo)
			if not g.is_empty() and g.get("pos") is Vector2:
				var p: Vector2 = g["pos"]
				var lugar: Variant = g.get("lugar")
				var nombre_l: String = lugar.nombre if lugar is Object and lugar.get("nombre") else "tu guarida"
				return [_ciudad.a_escena(Vector3(p.x, 0.0, p.y)), nombre_l]
	var guarida := get_tree().get_first_node_in_group("guarida") as Node3D
	if guarida:
		var nombre_g: Variant = guarida.get("nombre")
		return [guarida.global_position, str(nombre_g) if nombre_g != null else "la guarida"]
	if _ciudad == null or config.hospitales_pos.is_empty():
		return [_jugador.global_position, "aquí mero"]
	var real := _ciudad.a_real(_jugador.global_position)
	var mejor := 0
	for i in config.hospitales_pos.size():
		if Vector2(config.hospitales_pos[i].x - real.x, config.hospitales_pos[i].z - real.z).length() \
				< Vector2(config.hospitales_pos[mejor].x - real.x, config.hospitales_pos[mejor].z - real.z).length():
			mejor = i
	var nombre := config.hospitales_nombres[mejor] if mejor < config.hospitales_nombres.size() else "el hospital"
	return [_ciudad.a_escena(config.hospitales_pos[mejor]), nombre]


func _reaparecer(pos: Vector3, nombre: String) -> void:
	# AparicionSegura (scripts/fisica/) espera a que llegue el cuadro con su
	# colisión (en la web viene por HTTP) y busca banqueta libre de verdad: antes
	# se quedaba donde caía el hospital, dentro de un edificio si el cuadro aún
	# no llegaba o si la banqueta más cercana pasaba por adentro de una huella.
	var segura := get_parent().get_node_or_null("AparicionSegura") if get_parent() else null
	if segura and segura.has_method("colocar"):
		await segura.colocar(pos, "reaparecer")
	elif _ciudad:
		_ciudad.cargar_ya(pos)
		var b := _banqueta_cercana(pos)
		if not is_nan(b.x):
			pos = b
		if _ciudad.has_method("altura_escena"):
			pos.y = _ciudad.altura_escena(pos) + 0.3  # relieve (docs/relieve.md) + banqueta
		_jugador.global_position = pos + Vector3.UP * 0.6
	_jugador.velocity = Vector3.ZERO
	_cuerpo.tumbado = 0.0
	salud.revivir(config.vida_al_reaparecer)
	var dinero := Progreso.valor("dinero")
	var perdida := mini(config.perdida_fija + int(maxi(dinero, 0) * config.perdida_fraccion), maxi(dinero, 0))
	if perdida > 0:
		Progreso.sumar("dinero", -perdida, "Gastos médicos en " + nombre)
	if _busqueda and _busqueda.has_method("forzar_estrellas"):
		_busqueda.forzar_estrellas(0)
	_jugador.controles_activos = true
	muerto = false
	jugador_reaparecio.emit(nombre)


func _banqueta_cercana(p: Vector3) -> Vector3:
	var mejor := Vector3(NAN, NAN, NAN)
	var mejor_d := config.radio_banqueta * config.radio_banqueta
	var cuadros := _ciudad.cuadros_actuales()
	for k in cuadros:
		var nodo: Node3D = cuadros[k]
		var pts: PackedVector3Array = nodo.get_meta("banquetas", PackedVector3Array())
		var local := nodo.to_local(p)
		for i in range(0, pts.size() - 1, 2):
			var q := Geometry3D.get_closest_point_to_segment(local, pts[i], pts[i + 1])
			var dd := Vector2(q.x - local.x, q.z - local.z).length_squared()
			if dd < mejor_d:
				mejor_d = dd
				mejor = nodo.to_global(q)
	return mejor


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	if Salud.del_jugador() == salud:
		Salud.registrar_jugador(null)
	EfectosCombate.limpiar()
	SonidosCombate.limpiar()
