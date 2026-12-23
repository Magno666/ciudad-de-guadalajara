class_name PilotoCarrera
extends RefCounted
## Un rival de carrera: maneja un Carro por el trazo de la RutaCarrera con los
## mandos del carro (acelerador/volante, "pure pursuit" como el tránsito) cuando
## está cerca del jugador, y "en riel" (sin física, process apagado) cuando está
## lejos. Si se atora o se sale del trazo, reaparece sobre él.
## La prueba (prueba_carreras.gd) usa el mismo piloto con `por_input = true`
## para manejar el carro del jugador apretando las acciones del Input.

var carro: Carro
var ruta: RutaCarrera
var cfg: ConfigCarreras
var perfil := PackedFloat32Array()
var s := 0.0                 ## avance sobre el trazo (m)
var carril := 0.0            ## fracción del ancho a la derecha del eje
var habilidad := 1.0
var fisica := true
var terminado := false
var tiempo := 0.0            ## segundos con que terminó
var por_input := false
var nombre := ""

var _v := 0.0                ## m/s (en riel)
var _atorado := 0.0
var _reversa := 0.0          ## s que le quedan de reversa (solo el de la prueba)
var _reversas := 0
var rescates := 0            ## veces que la prueba tuvo que reaparecer al carro del jugador
var _esquive := 0.0          ## m extra a la derecha para librar un carro de enfrente
var _esquive_obj := 0.0
var _cuadro := 0
var _i := 0                  ## tramo actual (para proyectar solo cerca)


func _init(c: Carro, r: RutaCarrera, config: ConfigCarreras, s0: float, carril_frac: float, hab: float) -> void:
	carro = c
	ruta = r
	cfg = config
	s = s0
	carril = carril_frac
	habilidad = hab
	perfil = r.perfil_velocidad(cfg.velocidad_max / 3.6, cfg.velocidad_vuelta / 3.6, cfg.desaceleracion, cfg.ventana_vuelta)
	_i = r.tramo_en(s0)


## Punto (real) sobre el carril del piloto a la distancia `d` del trazo.
func punto_carril(d: float) -> Vector2:
	var dir := ruta.direccion_en(d)
	var der := Vector2(-dir.y, dir.x)
	return ruta.punto_en(d) + der * (_desvio(d) + _esquive)


## Metros a la derecha del eje: su carril, pero cerca de una vuelta se abre
## hacia afuera (si no, al recortar la esquina se come la banqueta y los postes).
func _desvio(d: float) -> float:
	var w := ruta.ancho_en(d)
	var desvio := minf(w * carril, cfg.carril_max)
	var a := ruta.acumulado()
	var i := ruta.tramo_en(d)
	for j in [i, i + 1]:
		if j <= 0 or j >= ruta.trazo.size() - 1:
			continue
		var lejos := absf(d - a[j])
		if lejos > cfg.zona_vuelta:
			continue
		var ang := ruta.angulo_efectivo(j, cfg.ventana_vuelta)
		if absf(ang) < deg_to_rad(cfg.angulo_vuelta_min):
			continue
		var afuera := -signf(ang) * minf(w * cfg.carril_exterior, cfg.carril_max)
		var f := (1.0 - lejos / cfg.zona_vuelta) * clampf(absf(ang) / (PI * 0.5), 0.0, 1.0)
		desvio = lerpf(desvio, afuera, f)
	return desvio


## Un paso. `org` = Ciudad.origen (x, z); `s_jugador` = avance del jugador.
func paso(delta: float, org: Vector2, s_jugador: float, pos_jugador: Vector3, corriendo: bool) -> void:
	if not is_instance_valid(carro):
		return
	var total := ruta.largo()
	if fisica:
		var pos := carro.global_position
		var p := Vector2(pos.x, pos.z) + org
		var pr := ruta.proyectar(p, maxi(_i - 2, 0), cfg.ventana_proyeccion)
		if pr.x >= s - 5.0:
			s = pr.x
		_i = ruta.tramo_en(s)
		if corriendo and not terminado and por_input:
			# el de la prueba no puede reaparecer: se echa en reversa
			if absf(carro.velocidad_kmh) < 3.0 and _reversa <= 0.0:
				_atorado += delta
				if _atorado > cfg.segundos_atorado * 0.5:
					_atorado = 0.0
					_reversas += 1
					if _reversas > 2:
						# tres reversas y nada: "rescate" (solo la prueba; se cuenta)
						_reversas = 0
						rescates += 1
						reaparecer(org)
						return
					_reversa = cfg.segundos_atorado * 0.5
			else:
				_atorado = 0.0
				if absf(carro.velocidad_kmh) > 20.0:
					_reversas = 0
		if corriendo and not terminado and not por_input:
			if pr.y > cfg.desvio_reaparecer:
				reaparecer(org)
				return
			if absf(carro.velocidad_kmh) < 5.0:
				_atorado += delta
				if _atorado > cfg.segundos_atorado:
					reaparecer(org)
					return
			else:
				_atorado = 0.0
	if corriendo and not terminado and s >= total - 0.5:
		terminado = true
	var v_obj := 0.0
	if corriendo and not terminado:
		v_obj = minf(cfg.velocidad_max / 3.6, ruta.velocidad_en(perfil, s, cfg.desaceleracion)) * habilidad
		if not por_input:
			# "ligazo": ni se escapan ni se quedan atrás sin remedio
			# (sobre lo que da su carro: si no, en recta no se notaría)
			v_obj = minf(v_obj, carro.config.velocidad_max_kmh / 3.6 * habilidad)
			if s - s_jugador > cfg.ventaja_ligazo:
				v_obj *= cfg.factor_aflojar
			elif s_jugador - s > cfg.ventaja_ligazo:
				v_obj *= cfg.factor_alcanzar
		# ni en riel más rápido de lo que da su carro
		v_obj = minf(v_obj, carro.config.velocidad_max_kmh / 3.6)
	if por_input:
		_manejar(v_obj, org)
		return
	# física solo cerca del jugador
	var dist := carro.global_position.distance_to(pos_jugador)
	if fisica and dist > cfg.radio_fisica + cfg.histeresis_fisica and corriendo:
		_a_riel()
	elif not fisica and dist < cfg.radio_fisica:
		_a_fisica(org)
	if fisica:
		_manejar(v_obj, org)
	else:
		_riel(delta, v_obj, org)


## Si hay un carro (tránsito, otro rival, el jugador) enfrente en su camino, se
## hace a un lado, dentro de la calle. Cada `cada_cuadros_esquivar` cuadros.
func _buscar_estorbo(v: float) -> void:
	var c := carro
	var adelante := (-c.global_basis.z).slide(Vector3.UP).normalized()
	var der := Vector3(-adelante.z, 0.0, adelante.x)
	var alcance := cfg.esquivar_base + cfg.esquivar_por_velocidad * absf(v)
	var estorbo := INF
	var lado := 0.0
	for otro: Node3D in c.get_tree().get_nodes_in_group("vehiculos"):
		if otro == c:
			continue
		var rel := otro.global_position - c.global_position
		var frente := rel.dot(adelante)
		if frente < 1.0 or frente > alcance:
			continue
		var lat := rel.dot(der)
		if absf(lat) < cfg.esquivar_ancho and frente < estorbo:
			estorbo = frente
			lado = lat
	var w := ruta.ancho_en(s)
	var base := _desvio(s)
	if estorbo == INF:
		_esquive_obj = 0.0
		return
	# rebasa por la izquierda (hacia el centro: a la derecha están la banqueta y
	# los postes), salvo que el estorbo esté claramente a su izquierda
	var dir := 1.0 if lado < -cfg.esquivar_ancho * 0.4 else -1.0
	var limite := w * 0.5 - cfg.esquivar_margen
	var meta := base + _esquive + dir * cfg.esquivar_ancho
	if absf(meta) > limite:
		meta = base + _esquive - dir * cfg.esquivar_ancho
	_esquive_obj = clampf(meta, -limite, limite) - base


func _manejar(v_obj: float, org: Vector2) -> void:
	var c := carro
	var v := c.velocidad_kmh / 3.6
	_cuadro += 1
	if _cuadro % cfg.cada_cuadros_esquivar == 0:
		_buscar_estorbo(v)
	_esquive = move_toward(_esquive, _esquive_obj, cfg.rapidez_esquivar * c.get_physics_process_delta_time())
	var mira := cfg.mirada_base + cfg.mirada_por_velocidad * absf(v)
	var obj := punto_carril(s + mira)
	if s + mira > ruta.largo():
		# después de la meta: sigue derecho
		obj = punto_carril(ruta.largo()) + ruta.direccion_en(ruta.largo()) * (s + mira - ruta.largo())
	var pos := c.global_position
	var obj3 := Vector3(obj.x - org.x, pos.y, obj.y - org.y)
	var local := c.global_transform.affine_inverse() * obj3
	var alfa := atan2(local.x, -local.z)
	var curva := 2.0 * sin(alfa) / maxf(Vector2(local.x, local.z).length(), 1.0)
	var rueda := atan(c._entre_ejes * curva)
	var cc := c.config
	var tope := deg_to_rad(cc.giro_max_bajo)
	if absf(v) > 1.0:
		tope = clampf(atan(c._entre_ejes * cc.aceleracion_lateral_max / (v * v)), deg_to_rad(cc.giro_min), tope)
	var volante := clampf(rueda / tope, -1.0, 1.0)
	var dif := v_obj - v
	var acel := clampf(dif * (cfg.ganancia_acelerador if dif > 0.0 else cfg.ganancia_freno), -1.0, 1.0)
	var freno := false
	if _reversa > 0.0:
		_reversa -= c.get_physics_process_delta_time()
		acel = -0.7
		volante = -volante
	elif v_obj < 0.3 and v < 1.0:
		acel = 0.0
		freno = true
	elif v < 0.5 and acel < 0.0:
		acel = 0.0
	if por_input:
		_input("mover_adelante", maxf(acel, 0.0))
		_input("mover_atras", maxf(-acel, 0.0))
		_input("mover_der", maxf(volante, 0.0))
		_input("mover_izq", maxf(-volante, 0.0))
		_input("saltar", 1.0 if freno else 0.0)
	else:
		c.acelerador = acel
		c.volante = volante
		c.freno_mano = freno


func _input(accion: String, fuerza: float) -> void:
	if fuerza > 0.01:
		Input.action_press(accion, fuerza)
	else:
		Input.action_release(accion)


func soltar_input() -> void:
	for a in ["mover_adelante", "mover_atras", "mover_der", "mover_izq", "saltar"]:
		Input.action_release(a)


func _riel(delta: float, v_obj: float, org: Vector2) -> void:
	var a := cfg.aceleracion_riel if v_obj > _v else cfg.desaceleracion
	_v = move_toward(_v, v_obj, a * delta)
	s = minf(s + _v * delta, ruta.largo())
	_i = ruta.tramo_en(s)
	_colocar(org)


func _colocar(org: Vector2) -> void:
	var p := punto_carril(s)
	var dir := ruta.direccion_en(s)
	carro.global_transform = RutaCarrera.sobre_piso(p, dir, cfg.altura_riel, org)


func _a_riel() -> void:
	fisica = false
	_v = maxf(carro.velocidad_kmh / 3.6, 0.0)
	carro.process_mode = Node.PROCESS_MODE_DISABLED


func _a_fisica(org: Vector2) -> void:
	fisica = true
	carro.process_mode = Node.PROCESS_MODE_INHERIT
	_colocar(org)
	var dir := ruta.direccion_en(s)
	carro.linear_velocity = Vector3(dir.x, 0, dir.y) * _v
	carro.angular_velocity = Vector3.ZERO


## Lo pone de vuelta sobre su carril, unos metros adelante de donde iba.
func reaparecer(org: Vector2) -> void:
	_atorado = 0.0
	s = minf(s + 5.0, ruta.largo())
	_i = ruta.tramo_en(s)
	_colocar(org)
	carro.linear_velocity = Vector3.ZERO
	carro.angular_velocity = Vector3.ZERO
	_v = 0.0
