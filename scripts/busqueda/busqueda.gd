class_name Busqueda
extends Node3D
## Nivel de búsqueda (estrellas) y persecución de patrullas, estilo GTA.
##
## - "Calor": sube al atropellar peatones (señal Peatones.atropellado), al chocar
##   fuerte un carro del tránsito y al chocar/empujar/robar una patrulla. Las
##   estrellas salen de `config.umbrales`.
## - Escapar: si ninguna patrulla te ve (rayo de vista) `segundos_escape`, las
##   estrellas parpadean y baja una cada `segundos_por_estrella`.
## - Patrullas (Carro con el modelo patrulla, siempre con física): aparecen fuera
##   de la vista a 80–150 m; lejos o sin verte van por la red de calles
##   (RedPersecucion: AStar2D por cuadros, con andadores), cerca y viéndote van
##   directo, apuntando adelante de ti para cerrarte el paso o embestirte.
## - Te agarran: a pie o parado junto a una patrulla `segundos_atrapar` →
##   multa con Progreso, sin estrellas y a la banqueta más cercana.
## - UI: estrellas arriba a la izquierda (PanelMecanicas, docs/mecanicas.md).
## Parámetros: ConfigBusqueda (recursos/busqueda/config_busqueda.tres).
## Prueba con pantalla: ver scripts/busqueda/prueba_busqueda.gd.

signal estrellas_cambiaron(estrellas: int)
signal atrapado(multa: int)

const ESCENA_CARRO := preload("res://escenas/vehiculos/Carro.tscn")
const LEJOS := Vector3(0, -5000, 0)  # (la Barranca baja ~560 m: bien abajo de todo)

@export var config: ConfigBusqueda

class Patrulla:
	var carro: Carro
	var ruta := PackedVector2Array()   ## puntos reales (cruces) hasta el jugador
	var i := 0
	var replan := 0.0
	var ve := false                    ## te tiene en línea de vista
	var fase := 0                      ## reparte rayos entre cuadros
	var atorado := 0.0
	var reversa := 0.0
	var volante_reversa := 0.0
	var reversas := 0
	var mejor_d := INF                 ## lo más cerca que ha llegado (para ver si avanza)
	var sin_avance := 0.0
	var retirada := -1.0               ## >= 0: ya no persigue (s desde que se fue)
	var sirena := -1                   ## 0 = roja, 1 = azul, -1 = apagada
	var v_obj := 0.0                   ## m/s que quiere (depuración)
	var alfa := 0.0                    ## rad hacia el punto que sigue (depuración)
	var directo := false
	var esquive := Vector3.ZERO        ## punto para librar un carro de enfrente (ZERO = nada)
	var roja: MeshInstance3D
	var azul: MeshInstance3D
	var luz: OmniLight3D
	var a_pie := false                 ## sus policías se bajaron (la patrulla se queda parada)
	var tropa := false                 ## camioneta de la Tropa (5 estrellas)

var calor := 0.0
var estrellas := 0
var costo_us := 0.0                    ## promedio móvil del _physics_process (µs)
var eventos := {}                      ## motivo -> veces (pruebas)

var _patrullas: Array[Patrulla] = []
var _libres: Array[Patrulla] = []
var _de := {}                          ## Carro -> Patrulla
var _robadas: Array[Carro] = []
var _sin_ver := 0.0
var _bajando := 0.0
var _atrapando := 0.0
var _reloj_aparicion := 0.0
var _cuadro := 0
var _tiempo := 0.0
var _creadas := 0
var _azar := RandomNumberGenerator.new()
var _red: RedPersecucion
var _carro_jugador: Carro = null
var _monitor_previo := false
var _v_jugador_prev := Vector3.ZERO
var _ui: EstrellasUI
var _policias: PoliciasAPie
var _mat: Array[StandardMaterial3D] = []   ## roja on/off, azul on/off
var _caja: BoxMesh

@onready var _ciudad: Ciudad = get_parent().get_node("Ciudad")
@onready var _jugador: Jugador = get_parent().get_node("Jugador")
@onready var _transito: Node = get_parent().get_node_or_null("Transito")
@onready var _peatones: Node = get_parent().get_node_or_null("Peatones")


func _ready() -> void:
	_azar.randomize()
	_armar_materiales()
	_armar_ui()
	if _peatones and _peatones.has_signal("atropellado"):
		_peatones.atropellado.connect(_al_atropellar)
	_red = RedPersecucion.new(config.tipos_calles, config.tipos_aparicion, _ciudad.tamano_cuadro())
	_policias = PoliciasAPie.new()
	_policias.name = "PoliciasAPie"
	_policias.busqueda = self
	add_child(_policias)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--busqueda-prueba"):
			var prueba := Node.new()
			prueba.name = "PruebaBusqueda"
			prueba.set_script(load("res://scripts/busqueda/prueba_busqueda.gd"))
			add_child(prueba)


# ---------------------------------------------------------------- calor

## Suma calor (y reinicia la cuenta para escapar). Público: misiones/pruebas.
func sumar_calor(n: float, motivo: String) -> void:
	calor = minf(calor + n, config.calor_max)
	_sin_ver = 0.0
	_bajando = 0.0
	eventos[motivo] = int(eventos.get(motivo, 0)) + 1
	_actualizar_estrellas()


## Pone exactamente `n` estrellas (pruebas / misiones).
func forzar_estrellas(n: int) -> void:
	n = clampi(n, 0, config.umbrales.size())
	calor = config.umbrales[n - 1] if n > 0 else 0.0
	_sin_ver = 0.0
	_bajando = 0.0
	_actualizar_estrellas()


func _actualizar_estrellas() -> void:
	var n := 0
	for u in config.umbrales:
		if calor >= u:
			n += 1
	if n == estrellas:
		return
	estrellas = n
	if n == 0:
		for p in _patrullas:
			p.retirada = maxf(p.retirada, 0.0)
	estrellas_cambiaron.emit(n)


func _al_atropellar(_pos: Vector3, _v: Vector3, carro: Carro) -> void:
	if carro != null and carro == _jugador.carro:
		sumar_calor(config.calor_atropello, "atropello")


## Choque del carro del jugador (body_entered). Cuenta solo si el jugador iba
## hacia el otro (si la patrulla te embiste a ti, no es tu culpa).
func _al_chocar(cuerpo: Node) -> void:
	var c := _carro_jugador
	if c == null or not is_instance_valid(c) or not cuerpo is Carro:
		return
	var otro := cuerpo as Carro
	var dir := (otro.global_position - c.global_position).slide(Vector3.UP).normalized()
	var cierre := _v_jugador_prev.dot(dir) * 3.6   # solo lo que el jugador iba hacia el otro
	if _de.has(otro):
		if cierre >= config.velocidad_choque_patrulla:
			sumar_calor(config.calor_choque_patrulla, "choque_patrulla")
	elif _transito and otro.get_parent() == _transito and otro.conductor == null:
		if cierre >= config.velocidad_choque_transito:
			sumar_calor(config.calor_choque_transito, "choque_transito")


## El carro del jugador: le prende el aviso de contactos (y se lo regresa al bajarse).
func _seguir_carro_jugador() -> void:
	var c := _jugador.carro
	if c == _carro_jugador:
		return
	if _carro_jugador and is_instance_valid(_carro_jugador):
		_carro_jugador.body_entered.disconnect(_al_chocar)
		_carro_jugador.contact_monitor = _monitor_previo
	_carro_jugador = c
	if c:
		_monitor_previo = c.contact_monitor
		c.contact_monitor = true
		c.max_contacts_reported = maxi(c.max_contacts_reported, 4)
		c.body_entered.connect(_al_chocar)
		_v_jugador_prev = c.linear_velocity


## Empujar una patrulla (contacto sostenido acelerando hacia ella).
func _revisar_empuje(delta: float) -> void:
	var c := _carro_jugador
	if c == null or c.acelerador < config.acelerador_empuje:
		return
	for b in c.get_colliding_bodies():
		if _de.has(b):
			var dir := ((b as Node3D).global_position - c.global_position).slide(Vector3.UP).normalized()
			if (-c.global_basis.z).dot(dir) > 0.3:
				calor = minf(calor + config.calor_empuje_patrulla * delta, config.calor_max)
				_sin_ver = 0.0
				_bajando = 0.0
				eventos["empuje"] = int(eventos.get("empuje", 0)) + 1
				_actualizar_estrellas()
				return


# ---------------------------------------------------------------- ciclo

func _physics_process(delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	_cuadro += 1
	_tiempo += delta
	_seguir_carro_jugador()
	_revisar_empuje(delta)

	var yo := _objetivo()
	var vj := _velocidad_jugador()
	var org := Vector2(_ciudad.origen.x, _ciudad.origen.z)
	var yo_real := Vector2(yo.x, yo.z) + org

	if estrellas > 0 or not _patrullas.is_empty():
		_red.actualizar(yo_real, config.radio_red_cuadros, config.cuadros_red_por_vez, _ciudad.cuadros_actuales())

	var alguien_ve := false
	for k in range(_patrullas.size() - 1, -1, -1):
		var p := _patrullas[k]
		if p.retirada >= 0.0:
			p.retirada += delta
			_detener(p)
			if p.retirada > config.segundos_retirada or not _a_la_vista(p.carro.global_position):
				_liberar(p)
			continue
		if (_cuadro + p.fase) % maxi(config.cada_cuadros_vista, 1) == 0:
			p.ve = _te_ve(p, yo)
		alguien_ve = alguien_ve or p.ve
		if p.a_pie:
			_detener(p)   # sus policías andan a pie
			continue
		_manejar(p, delta, yo, vj, org, yo_real)
	_sirenas()
	alguien_ve = alguien_ve or _policias.te_ven(yo)

	# escapar / bajar estrellas
	if estrellas > 0:
		if alguien_ve:
			_sin_ver = 0.0
			_bajando = 0.0
		else:
			_sin_ver += delta
		if _sin_ver >= config.segundos_escape:
			_bajando += delta
			if _bajando >= config.segundos_por_estrella:
				_bajando = 0.0
				calor = config.umbrales[estrellas - 2] if estrellas >= 2 else 0.0
				_actualizar_estrellas()
	elif calor > 0.0:
		calor = maxf(calor - config.calor_baja_seg * delta, 0.0)

	_reloj_aparicion += delta
	if _reloj_aparicion >= config.intervalo_aparicion:
		_reloj_aparicion = 0.0
		_mantener(yo)

	_revisar_atrapado(delta, yo)
	var escapando := estrellas > 0 and _sin_ver >= config.segundos_escape
	var encendidas := fmod(_tiempo * config.parpadeo_hz, 1.0) < 0.5
	_ui.poner(estrellas, escapando, encendidas, "¡Te están agarrando!" if _atrapando > 0.4 else "")
	if _carro_jugador:
		_v_jugador_prev = _carro_jugador.linear_velocity
	costo_us = lerpf(costo_us, float(Time.get_ticks_usec() - t0), 0.05)


func _objetivo() -> Vector3:
	return _jugador.carro.global_position if _jugador.carro else _jugador.global_position


func _velocidad_jugador() -> Vector3:
	return _jugador.carro.linear_velocity if _jugador.carro else _jugador.velocity


func _cuantas() -> int:
	if estrellas <= 0:
		return 0
	var tabla := config.patrullas_por_estrella
	return mini(tabla[mini(estrellas, tabla.size()) - 1], config.max_patrullas)


## Cada `intervalo_aparicion`: recicla las que quedaron lejos/atoradas, pone las
## que falten, manda a casa las que sobren y borra las patrullas robadas lejanas.
func _mantener(yo: Vector3) -> void:
	# Por índice: erase() de un objeto ya liberado en un Array tipado truena en
	# release (ver transito.gd _mantener).
	for i in range(_robadas.size() - 1, -1, -1):
		var c: Variant = _robadas[i]
		if not is_instance_valid(c):
			_robadas.remove_at(i)
		elif (c as Carro).conductor == null and (c as Carro).global_position.distance_to(yo) > config.radio_reciclar:
			_robadas.remove_at(i)
			(c as Carro).queue_free()
	var activas: Array[Patrulla] = []
	for p in _patrullas:
		if p.retirada >= 0.0:
			continue
		var d := p.carro.global_position.distance_to(yo)
		var atorada := p.sin_avance > config.segundos_sin_avance
		if (d > config.radio_reciclar or atorada) and not _a_la_vista(p.carro.global_position):
			_liberar(p)
			continue
		activas.append(p)
	var quiero := _cuantas()
	# sobran: se van las más lejanas
	activas.sort_custom(func(a: Patrulla, b: Patrulla): return a.carro.global_position.distance_squared_to(yo) < b.carro.global_position.distance_squared_to(yo))
	for k in range(quiero, activas.size()):
		activas[k].retirada = 0.0
	# faltan: primero regresan las que se estaban yendo
	var n := mini(activas.size(), quiero)
	for p in _patrullas:
		if n >= quiero:
			break
		if p.retirada >= 0.0:
			p.retirada = -1.0
			p.replan = 0.0
			n += 1
	if n < quiero:
		_aparecer(yo)


# ---------------------------------------------------------------- ruta

func _planear(p: Patrulla, real: Vector2, yo_real: Vector2) -> void:
	p.i = 0
	var camino := _red.camino(real, yo_real)
	camino.insert(0, real)
	camino.append(yo_real)
	p.ruta = camino


# ---------------------------------------------------------------- patrullas

func _nueva(tropa := false) -> Patrulla:
	var p := Patrulla.new()
	var c: Carro = ESCENA_CARRO.instantiate()
	c.modelo = config.modelo
	c.config = config.config_carro
	c.name = "Patrulla%d" % _creadas
	if tropa and config.modelo_tropa:
		c.modelo = config.modelo_tropa
		c.config = config.config_carro_tropa if config.config_carro_tropa else config.config_carro
		c.pintura = config.color_tropa
		c.name = "Tropa%d" % _creadas
	add_child(c)
	c.conductor_subio.connect(_al_robar.bind(c))
	p.tropa = tropa
	var alto := c.mitad.y * 2.0 + config.torreta_tamano.y * 0.5 if tropa else config.torreta_altura
	p.roja = _torreta(c, config.torreta_separacion, alto)
	p.azul = _torreta(c, -config.torreta_separacion, alto)
	if config.luz_omni:
		p.luz = OmniLight3D.new()
		p.luz.position = Vector3(0, alto + 0.4, 0)
		p.luz.omni_range = config.luz_rango
		p.luz.light_energy = config.luz_energia
		p.luz.shadow_enabled = false
		c.add_child(p.luz)
	p.carro = c
	p.fase = _creadas * 7
	_de[c] = p
	_creadas += 1
	return p


func _torreta(c: Node3D, x: float, alto := -1.0) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = _caja
	m.position = Vector3(x, config.torreta_altura if alto < 0.0 else alto, 0)
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	c.add_child(m)
	return m


func _aparecer(yo: Vector3) -> void:
	var org := Vector2(_ciudad.origen.x, _ciudad.origen.z)
	var yo_real := Vector2(yo.x, yo.z) + org
	for _intento in config.intentos_aparicion:
		var lugar := _red.lugar_al_azar(yo_real, config.radio_aparicion_min, config.radio_aparicion_max, _azar)
		if lugar.is_empty():
			continue
		var q: Vector2 = lugar[0]
		var dir: Vector2 = lugar[1]
		var p3 := Vector3(q.x - org.x, Relieve.altura(q.x, q.y) + config.altura_aparicion, q.y - org.y)
		if _a_la_vista(p3) and _sin_tapar(p3):
			continue
		if not _lugar_libre(p3):
			continue
		if dir.dot(yo_real - q) < 0.0:
			dir = -dir
		var tropa := estrellas >= config.estrellas_tropa and config.modelo_tropa != null and _cuantas_tropa() < config.max_tropa
		var p: Patrulla = _sacar_libre(tropa)
		if p == null:
			p = _nueva(tropa)
		var c := p.carro
		c.add_to_group("vehiculos")
		c.visible = true
		c.process_mode = Node.PROCESS_MODE_INHERIT
		c.global_transform = RutaCarrera.sobre_piso(q, dir, config.altura_aparicion, org)
		c.linear_velocity = Vector3.ZERO
		c.angular_velocity = Vector3.ZERO
		c.acelerador = 0.0
		c.volante = 0.0
		c.freno_mano = false
		c.sleeping = false
		p.ruta = PackedVector2Array()
		p.i = 0
		p.replan = 0.0
		p.ve = false
		p.atorado = 0.0
		p.reversa = 0.0
		p.reversas = 0
		p.mejor_d = INF
		p.sin_avance = 0.0
		p.retirada = -1.0
		p.sirena = -1
		p.a_pie = false
		if p.luz:
			p.luz.visible = true
		_patrullas.append(p)
		return


func _sacar_libre(tropa: bool) -> Patrulla:
	for k in range(_libres.size() - 1, -1, -1):
		if _libres[k].tropa == tropa:
			var p := _libres[k]
			_libres.remove_at(k)
			return p
	return null


func _cuantas_tropa() -> int:
	var n := 0
	for p in _patrullas:
		if p.tropa and p.retirada < 0.0:
			n += 1
	return n


func _liberar(p: Patrulla) -> void:
	_patrullas.erase(p)
	if p.a_pie:
		_policias.quitar_de(p.carro)
		p.a_pie = false
	var c := p.carro
	c.process_mode = Node.PROCESS_MODE_DISABLED
	c.visible = false
	c.remove_from_group("vehiculos")
	c.global_position = LEJOS
	_libres.append(p)


## El jugador se subió a una patrulla: ya es suya (y eso calienta).
func _al_robar(_quien: Node3D, c: Carro) -> void:
	var p: Patrulla = _de.get(c)
	if p == null:
		return
	_patrullas.erase(p)
	_libres.erase(p)
	_de.erase(c)
	_robadas.append(c)
	c.process_mode = Node.PROCESS_MODE_INHERIT
	p.roja.material_override = _mat[1]
	p.azul.material_override = _mat[3]
	if p.luz:
		p.luz.visible = false
	sumar_calor(config.calor_robar_patrulla, "robar_patrulla")


func _a_la_vista(pos: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d()
	return cam != null and cam.is_position_in_frustum(pos + Vector3.UP)


## ¿Nada tapa la vista de la cámara a `pos`? (para no aparecer frente al jugador).
func _sin_tapar(pos: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return true
	var rayo := PhysicsRayQueryParameters3D.create(cam.global_position, pos + Vector3.UP * 1.2)
	rayo.collision_mask = 1
	return get_world_3d().direct_space_state.intersect_ray(rayo).is_empty()


func _lugar_libre(p: Vector3) -> bool:
	var s2 := config.separacion_aparicion * config.separacion_aparicion
	for v in get_tree().get_nodes_in_group("vehiculos"):
		if (v as Node3D).global_position.distance_squared_to(p) < s2:
			return false
	return true


## Rayo de la patrulla al jugador (solo contra el mapa y carros, capa 1).
func _te_ve(p: Patrulla, yo: Vector3) -> bool:
	var c := p.carro
	if c.global_position.distance_squared_to(yo) > config.radio_vision * config.radio_vision:
		return false
	var rayo := PhysicsRayQueryParameters3D.create(c.global_position + Vector3.UP * 1.3, yo + Vector3.UP * 1.0)
	rayo.collision_mask = 1
	var fuera: Array[RID] = [c.get_rid(), _jugador.get_rid()]
	if _jugador.carro:
		fuera.append(_jugador.carro.get_rid())
	rayo.exclude = fuera
	return get_world_3d().direct_space_state.intersect_ray(rayo).is_empty()


# ---------------------------------------------------------------- manejar

func _detener(p: Patrulla) -> void:
	var c := p.carro
	c.volante = 0.0
	c.acelerador = 0.0
	c.freno_mano = absf(c.velocidad_kmh) < 8.0


## IA: por calles (A*) lejos o sin verte; directo (adelante de ti) cerca.
func _manejar(p: Patrulla, delta: float, yo: Vector3, vj: Vector3, org: Vector2, yo_real: Vector2) -> void:
	var c := p.carro
	var pos := c.global_position
	var real := Vector2(pos.x, pos.z) + org
	var d := Vector2(yo.x - pos.x, yo.z - pos.z).length()
	var v := c.velocidad_kmh / 3.6
	if d < p.mejor_d - config.avance_min:
		p.mejor_d = d
		p.sin_avance = 0.0
	else:
		p.sin_avance += delta
	if p.reversa > 0.0:
		p.reversa -= delta
		c.acelerador = -0.7
		c.volante = p.volante_reversa
		c.freno_mano = false
		return
	var vmax := config.velocidad_max / 3.6
	var v_vuelta := config.velocidad_vuelta / 3.6
	var dec2 := 2.0 * config.desaceleracion
	var v_obj := vmax
	var obj := yo
	var directo := (p.ve and d < config.distancia_directo) or d < config.distancia_embestir
	if not directo:
		p.replan -= delta
		if p.replan <= 0.0 or p.ruta.is_empty():
			_planear(p, real, yo_real)
			p.replan = config.replanear_seg
		if p.ruta.size() >= 2:
			# "pure pursuit" sobre la ruta: un punto `mirada` m adelante de donde va
			var t := _avanzar_tramo(p, real)
			var mira := config.mirada_min + config.mirada_por_velocidad * absf(v)
			var w := _punto_ruta(p, t + mira)
			obj = Vector3(w.x - org.x, pos.y, w.y - org.y)
			if p.i + 2 < p.ruta.size():
				# frena antes de la esquina según lo cerrada que esté
				var a := p.ruta[p.i]
				var b := p.ruta[p.i + 1]
				var ang := absf((b - a).angle_to(p.ruta[p.i + 2] - b))
				var v_esq := lerpf(vmax, v_vuelta, clampf(ang / (PI * 0.5), 0.0, 1.0))
				v_obj = minf(v_obj, sqrt(v_esq * v_esq + dec2 * maxf(a.distance_to(b) - t, 0.0)))
		else:
			directo = true
	if directo:
		# adelante de ti: te cierra el paso; muy cerca, derecho a embestirte
		var adelanto := config.anticipacion_seg * clampf(d / maxf(absf(v), 5.0), 0.0, 1.0)
		if d < config.distancia_embestir:
			adelanto *= 0.3
		obj = yo + vj.slide(Vector3.UP) * adelanto
	# carro de enfrente (tránsito, otra patrulla): lo rebasa por un lado
	if (_cuadro + p.fase) % maxi(config.cada_cuadros_esquive, 1) == 0:
		p.esquive = _esquive(c, v)
	if p.esquive != Vector3.ZERO:
		obj = p.esquive
		v_obj = minf(v_obj, config.velocidad_esquive / 3.6)
	# "pure pursuit" (como el tránsito)
	var local := c.global_transform.affine_inverse() * obj
	var alfa := atan2(local.x, -local.z)
	var curva := 2.0 * sin(alfa) / maxf(Vector2(local.x, local.z).length(), config.mirada_min)
	var rueda := atan(c._entre_ejes * curva)
	if absf(alfa) > PI * 0.5:
		rueda = signf(alfa) * PI * 0.5   # atrás: volante a tope (pure pursuit no gira con el objetivo justo detrás)
	var cc := c.config
	var tope := deg_to_rad(cc.giro_max_bajo)
	if absf(v) > 1.0:
		tope = clampf(atan(c._entre_ejes * cc.aceleracion_lateral_max / (v * v)), deg_to_rad(cc.giro_min), tope)
	c.volante = clampf(rueda / tope, -1.0, 1.0)
	if absf(alfa) > deg_to_rad(70.0):
		v_obj = minf(v_obj, config.velocidad_giro_cerrado / 3.6)
	# lo que sigue quedó atrás y cerca: vuelta en tres tiempos (reversa con el volante al revés)
	var d_obj := Vector2(local.x, local.z).length()
	if absf(alfa) > deg_to_rad(config.angulo_reversa) and d_obj < config.distancia_reversa and absf(v) < 3.0:
		p.reversa = config.segundos_reversa
		p.volante_reversa = -signf(alfa)
	p.alfa = alfa
	p.directo = directo
	if _jugador.carro == null:
		# a pie: no te atropella, se para junto a ti
		v_obj = minf(v_obj, sqrt(dec2 * maxf(d - config.distancia_parar, 0.0)))
	p.v_obj = v_obj
	if v_obj < 0.3 and v < 1.0:
		c.acelerador = 0.0
		c.freno_mano = true
	else:
		c.freno_mano = false
		var acel := clampf(config.ganancia_acelerador * (v_obj - v), -1.0, 1.0)
		if v < 0.5 and acel < 0.0:
			acel = 0.0
		c.acelerador = acel
	# atorado (empuja y no avanza): reversa con el volante al revés
	if c.acelerador > 0.3 and absf(v) < 1.0:
		p.atorado += delta
	else:
		p.atorado = 0.0
		if absf(v) > 4.0:
			p.reversas = 0
	if p.atorado > config.segundos_atorado:
		p.atorado = 0.0
		p.reversa = config.segundos_reversa
		p.volante_reversa = -c.volante if absf(c.volante) > 0.2 else (1.0 if _azar.randf() < 0.5 else -1.0)
		p.reversas += 1
		p.replan = 0.0


## Pasa al tramo de la ruta que toca y devuelve los m recorridos dentro de él.
func _avanzar_tramo(p: Patrulla, real: Vector2) -> float:
	while p.i < p.ruta.size() - 2:
		var a := p.ruta[p.i]
		var ab := p.ruta[p.i + 1] - a
		var l := ab.length()
		if l < 0.01 or (real - a).dot(ab) / l >= l - config.radio_punto * 0.25:
			p.i += 1
		else:
			break
	var a2 := p.ruta[p.i]
	var ab2 := p.ruta[p.i + 1] - a2
	var l2 := ab2.length()
	return clampf((real - a2).dot(ab2) / l2, 0.0, l2) if l2 > 0.01 else 0.0


## Punto de la ruta a `dist` m del inicio del tramo actual.
func _punto_ruta(p: Patrulla, dist: float) -> Vector2:
	for j in range(p.i, p.ruta.size() - 1):
		var l := p.ruta[j].distance_to(p.ruta[j + 1])
		if dist <= l and l > 0.01:
			return p.ruta[j].lerp(p.ruta[j + 1], dist / l)
		dist -= l
	return p.ruta[p.ruta.size() - 1]


## Si hay un carro enfrente (que no sea el del jugador: a ese lo embiste),
## el punto junto a él por donde pasar; si no, ZERO. Prefiere la izquierda.
func _esquive(c: Carro, v: float) -> Vector3:
	var pos := c.global_position
	var f := (-c.global_basis.z).slide(Vector3.UP).normalized()
	var der := f.cross(Vector3.UP)
	var alcance := config.esquive_min + absf(v) * config.esquive_seg
	var mejor := INF
	var punto := Vector3.ZERO
	for n in get_tree().get_nodes_in_group("vehiculos"):
		var o := n as Carro
		if o == null or o == c or o == _jugador.carro or not o.visible:
			continue
		var rel := o.global_position - pos
		var adel := rel.x * f.x + rel.z * f.z
		if adel <= 0.0 or adel > alcance + c.mitad.z or adel >= mejor:
			continue
		var lat := rel.x * der.x + rel.z * der.z
		var libre := c.mitad.x + o.mitad.x + config.esquive_margen
		if absf(lat) > libre:
			continue
		mejor = adel
		var lado := lat - libre if lat > -libre * 0.3 else lat + libre
		punto = pos + f * (adel + o.mitad.z) + der * lado
	return punto


## Torretas rojo/azul (y la luz) alternando; solo cambia materiales al cambiar.
func _sirenas() -> void:
	for p in _patrullas:
		var s := -1
		if p.retirada < 0.0:
			s = int(_tiempo * config.sirena_hz + p.fase * 0.37) % 2
		if s == p.sirena:
			continue
		p.sirena = s
		p.roja.material_override = _mat[0] if s == 0 else _mat[1]
		p.azul.material_override = _mat[2] if s == 1 else _mat[3]
		if p.luz:
			p.luz.visible = s >= 0
			p.luz.light_color = Color(1.0, 0.15, 0.1) if s == 0 else Color(0.15, 0.3, 1.0)


func _armar_materiales() -> void:
	_caja = BoxMesh.new()
	_caja.size = config.torreta_tamano
	for color: Color in [Color(1.0, 0.12, 0.1), Color(0.1, 0.25, 1.0)]:
		var on := StandardMaterial3D.new()
		on.albedo_color = color
		on.emission_enabled = true
		on.emission = color
		on.emission_energy_multiplier = config.sirena_emision
		on.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var off := StandardMaterial3D.new()
		off.albedo_color = color.darkened(0.6)
		_mat.append(on)
		_mat.append(off)


# ---------------------------------------------------------------- te agarran

func _revisar_atrapado(delta: float, yo: Vector3) -> void:
	var cerca := false
	if estrellas > 0:
		var parado := _jugador.carro == null or absf(_jugador.carro.velocidad_kmh) < config.velocidad_parado
		if parado:
			for p in _patrullas:
				if p.retirada < 0.0 and p.carro.distancia_a(yo) < config.distancia_atrapar:
					cerca = true
					break
			cerca = cerca or _policias.cerca(yo, config.distancia_atrapar)
	if cerca:
		_atrapando += delta
		if _atrapando >= config.segundos_atrapar:
			_te_agarraron()
	else:
		_atrapando = maxf(_atrapando - delta, 0.0)


## Te arrestan ya (los policías a pie te sometieron a golpes; misiones).
func arrestar() -> void:
	if estrellas > 0:
		_te_agarraron()


## Caos (scripts/caos/caos.gd): la patrulla se descompuso (va a explotar).
## Deja de perseguir y sale del pool; el cascarón lo borra Caos.
func carro_descompuesto(c: Carro) -> void:
	var p: Patrulla = _de.get(c)
	_robadas.erase(c)
	if p == null:
		return
	_patrullas.erase(p)
	_libres.erase(p)
	_de.erase(c)
	if p.luz:
		p.luz.visible = false
	p.roja.material_override = _mat[1]
	p.azul.material_override = _mat[3]


func _te_agarraron() -> void:
	var multa := config.multa_base + config.multa_por_estrella * estrellas
	if _jugador.carro:
		_jugador.carro.bajar()
	var banqueta := _banqueta_cercana(_jugador.global_position)
	if not is_nan(banqueta.x):
		_jugador.global_position = banqueta + Vector3.UP * 0.1
	_jugador.velocity = Vector3.ZERO
	calor = 0.0
	_atrapando = 0.0
	_actualizar_estrellas()
	eventos["atrapado"] = int(eventos.get("atrapado", 0)) + 1
	multa = mini(multa, maxi(Progreso.valor("dinero"), 0))  # no dejar en negativo
	if multa > 0:
		Progreso.sumar("dinero", -multa, "Te agarró la patrulla")
	atrapado.emit(multa)


## Punto más cercano de la línea de las banquetas (meta "banquetas" de los cuadros).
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
	if not is_nan(mejor.x):  # la línea es recta entre puntas: la altura, del relieve
		mejor.y = _ciudad.altura_escena(mejor) + 0.26
	return mejor


# ---------------------------------------------------------------- interfaz

func _armar_ui() -> void:
	var panel := get_tree().root.find_child("PanelMecanicas", true, false) as Control
	if panel == null:
		var capa := CanvasLayer.new()
		capa.name = "CapaMecanicas"
		capa.layer = 4
		add_child(capa)
		panel = VBoxContainer.new()
		panel.name = "PanelMecanicas"
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		capa.add_child(panel)
		var alto := get_viewport().get_visible_rect().size.y
		panel.position = Vector2(alto * config.margen, alto * config.margen)
	_ui = EstrellasUI.new()
	_ui.name = "Estrellas"
	_ui.config = config
	_ui.maximo = config.umbrales.size()
	panel.add_child(_ui)
	_ui.visible = false


# ---------------------------------------------------------------- consulta

func patrullas() -> Array[Patrulla]:
	return _patrullas


func estadisticas() -> Dictionary:
	var ven := 0
	for p in _patrullas:
		if p.ve:
			ven += 1
	return {"estrellas": estrellas, "calor": calor, "patrullas": _patrullas.size(), "ven": ven,
		"a_pie": _policias.cantidad(), "retenes": _policias.retenes(), "tropa": _cuantas_tropa(),
		"sin_ver": _sin_ver, "atrapando": _atrapando, "costo_us": costo_us, "grafo_us": _red.costo_us,
		"nodos": _red.cantidad_nodos()}
