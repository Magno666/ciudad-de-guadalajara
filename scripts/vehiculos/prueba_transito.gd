extends Node
## Prueba del tránsito con el juego corriendo:
##   godot res://escenas/Mundo.tscn -- --transito-prueba --captura=/ruta/t.png [--seg=20]
##       [--todo-fisica] [--sin-transito] [--cantidad=N] [--peatones-prueba]
## Imprime cada segundo: carros activos (con física / en riel), velocidades,
## parados, choques, costo del script (µs) y tiempo de física del cuadro (ms).
## Fotos: *_aerea.png (vista aérea baja sobre el jugador), *_sigue_N.png
## (cámara detrás y arriba de un carro de tránsito con física, para ver que
## vaya por su carril y dé vuelta) y *_final.png.
## --todo-fisica: radio_fisica enorme (para comparar costo); --sin-transito: apaga el tránsito.
## --choque-prueba: el jugador a pie se para frente a un carro de tránsito (debe
## frenar), se sube a él (se lo roba) y con él choca por detrás a otro (que debe
## quedarse parado unos segundos y seguir). Fotos *_frena.png, *_choque.png.
## --peatones-prueba: maneja un carro hacia peatones (uno lejos → se aparta;
## otro puesto encima → se cae) y toma fotos *_esquiva.png / *_cae.png.

var _ruta := "/tmp/transito.png"
var _seg := 20.0
var _transito: Transito
var _jugador: Jugador
var _ciudad: Ciudad
var _orto := 90.0
var _recentrar := false
var _orto_dx := 0.0
var _orto_dz := 0.0


func _ready() -> void:
	_transito = get_parent().get_node("Transito")
	_jugador = get_parent().get_node("Jugador")
	_ciudad = get_parent().get_node("Ciudad")
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--captura="):
			_ruta = a.trim_prefix("--captura=")
		elif a.begins_with("--seg="):
			_seg = float(a.trim_prefix("--seg="))
		elif a.begins_with("--orto="):
			var partes := a.trim_prefix("--orto=").split(",")
			_orto = float(partes[0])
			if partes.size() >= 3:
				_orto_dx = float(partes[1])
				_orto_dz = float(partes[2])
		elif a.begins_with("--cantidad="):
			_transito.config.cantidad = int(a.trim_prefix("--cantidad="))
	_recentrar = args.has("--recentrar-prueba")
	if args.has("--todo-fisica"):
		_transito.config.radio_fisica = 100000.0
	if args.has("--sin-transito"):
		_transito.process_mode = Node.PROCESS_MODE_DISABLED
	if args.has("--peatones-prueba"):
		_peatones.call_deferred()
	elif args.has("--choque-prueba"):
		_choque.call_deferred()
	else:
		_correr.call_deferred()


func _foto(sufijo: String) -> void:
	await RenderingServer.frame_post_draw
	var r := _ruta.get_basename() + "_" + sufijo + ".png"
	get_viewport().get_texture().get_image().save_png(r)
	print("foto: ", r)


func _esperar(seg: float) -> void:
	await get_tree().create_timer(seg).timeout


var _fis_ms := 0.0
var _fis_n := 0
var _fis_max := 0.0


func _physics_process(_d: float) -> void:
	var ms := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	_fis_ms += ms
	_fis_n += 1
	_fis_max = maxf(_fis_max, ms)


func _informe(t: float) -> void:
	var e := _transito.estadisticas()
	print("t=%.0f activos=%d fisica=%d riel=%d creados=%d v_media=%.0f v_max=%.0f km/h parados=%d golpes=%d aristas=%d | transito=%.0f µs fisica_cuadro=%.2f ms (max %.2f)" % [
		t, e.activos, e.fisica, e.riel, e.creados, e.v_media_kmh, e.v_max_kmh, e.parados, e.golpes, e.aristas,
		e.costo_us, _fis_ms / maxf(_fis_n, 1), _fis_max])
	if t > 10.0:
		_res_fis += _fis_ms / maxf(_fis_n, 1)
		_res_tr += e.costo_us
		_res_act += e.activos
		_res_fisn += e.fisica
		_res_n += 1
	_fis_ms = 0.0
	_fis_n = 0
	_fis_max = 0.0


var _res_fis := 0.0
var _res_tr := 0.0
var _res_act := 0.0
var _res_fisn := 0.0
var _res_n := 0


func _resumen() -> void:
	var n := maxf(_res_n, 1)
	print("RESUMEN (t>10 s): activos=%.1f con_fisica=%.1f | fisica_cuadro=%.2f ms | transito=%.0f µs" % [
		_res_act / n, _res_fisn / n, _res_fis / n, _res_tr / n])


func _correr() -> void:
	var cam := Camera3D.new()
	cam.far = 1500
	add_child(cam)
	(get_parent().get_node("Ambiente") as WorldEnvironment).environment.fog_enabled = false
	var t := 0.0
	var fotos := 0
	var seguido: Transito.IA = null
	var giro_acum := 0.0
	var rumbo_prev := 0.0
	var desvio_max := 0.0
	while t < _seg:
		await _esperar(1.0)
		t += 1.0
		_informe(t)
		if _recentrar and (t == 12.0 or t == 13.0 or t == 15.0):
			if t == 12.0:
				print("recentrado: antes desvio_max=%.2f m" % _desvio_todos())
				# lo mismo que Ciudad._recentrar_si_hace_falta, forzado 250 m
				var d := Vector3(250, 0, -250)
				_ciudad.origen += d
				_jugador.global_position -= d
				for k in _ciudad.cuadros_actuales():
					_ciudad.cuadros_actuales()[k].position -= d
				_ciudad.origen_movido.emit(d)
				print("recentrado: d=%s" % d)
			else:
				print("recentrado: después (t=%.0f) desvio_max=%.2f m" % [t, _desvio_todos()])
		for ia in _transito.activos():
			if ia.fisica and absf(ia.carro.velocidad_kmh) < 2.0:
				var choca := []
				for b in ia.carro.get_colliding_bodies():
					choca.append(b.name)
				print("   parado %s: acel=%.2f fm=%s bloq=%s golpe=%.1f sin_salida=%s atorado=%.1f impac=%.1f choca=%s d_jug=%.0f estorbo=%s pos=%s ancho=%.1f" % [
					ia.carro.name, ia.carro.acelerador, ia.carro.freno_mano, ia.bloqueado, ia.golpe, ia.sin_salida,
					ia.atorado, ia.impaciente, choca, ia.carro.global_position.distance_to(_jugador.global_position), ia.estorbo,
					ia.carro.global_position, float(_transito.red.aristas[ia.arista].w) if _transito.red.aristas.has(ia.arista) else -1.0])
		if int(t) % 10 == 6:
			# vista cenital (ortográfica, 90 m) para ver carriles
			var yo := _jugador.global_position
			var orto := Camera3D.new()
			orto.projection = Camera3D.PROJECTION_ORTHOGONAL
			orto.size = _orto
			orto.far = 400
			add_child(orto)
			orto.global_position = yo + Vector3(_orto_dx, 150, _orto_dz)
			orto.look_at(yo + Vector3(_orto_dx, 0, _orto_dz), Vector3.FORWARD)
			var antes := get_viewport().get_camera_3d()
			orto.make_current()
			await _esperar(0.05)
			await _foto("cenital_%d" % int(t))
			orto.queue_free()
			if antes:
				antes.make_current()
		if t >= 8.0 and (seguido == null or not seguido in _transito.activos()):
			seguido = null
			# el carro con física más cercano
			var mejor := INF
			for ia in _transito.activos():
				var d := ia.carro.global_position.distance_to(_jugador.global_position)
				if ia.fisica and d < mejor:
					mejor = d
					seguido = ia
			if seguido:
				print("sigue a %s (%s)" % [seguido.carro.name, seguido.carro._modelo.get_meta("tipo", "?")])
				rumbo_prev = seguido.carro.global_rotation.y
				cam.make_current()
				_seguir(cam, seguido)
		if seguido and seguido in _transito.activos():
			var r := seguido.carro.global_rotation.y
			giro_acum += absf(wrapf(r - rumbo_prev, -PI, PI))
			rumbo_prev = r
			var org := Vector2(_ciudad.origen.x, _ciudad.origen.z)
			var p := Vector2(seguido.carro.global_position.x, seguido.carro.global_position.z) + org
			var dv := Geometry2D.get_closest_point_to_segment(p, seguido.ruta[seguido.i], seguido.ruta[seguido.i + 1]).distance_to(p)
			desvio_max = maxf(desvio_max, dv)
			print("   seguido: v=%.0f km/h desvio=%.2f m giro_acum=%.0f° golpe=%.1f bloqueado=%s acel=%.2f vol=%.2f fm=%s dorm=%s llantas=%d i=%d/%d sin_salida=%s" % [
				seguido.carro.velocidad_kmh, dv, rad_to_deg(giro_acum), seguido.golpe, seguido.bloqueado,
				seguido.carro.acelerador, seguido.carro.volante, seguido.carro.freno_mano, seguido.carro.sleeping,
				seguido.carro.llantas_en_piso(), seguido.i, seguido.ruta.size(), seguido.sin_salida])
			if int(t) % 2 == 0 and fotos < 8:
				fotos += 1
				await _foto("sigue_%d" % fotos)
	print("seguido: desvio_max=%.2f m, giro total=%.0f°" % [desvio_max, rad_to_deg(giro_acum)])
	_resumen()
	var yo2 := _jugador.global_position
	cam.global_position = yo2 + Vector3(0, 70, 60)
	cam.look_at(yo2)
	cam.make_current()
	await _esperar(0.1)
	await _foto("final")
	get_tree().quit()


## Mayor distancia de un carro de tránsito a su ruta (m), en coordenadas reales.
func _desvio_todos() -> float:
	var org := Vector2(_ciudad.origen.x, _ciudad.origen.z)
	var m := 0.0
	for ia in _transito.activos():
		var p := Vector2(ia.carro.global_position.x, ia.carro.global_position.z) + org
		var mejor := INF
		for j in ia.ruta.size() - 1:
			mejor = minf(mejor, Geometry2D.get_closest_point_to_segment(p, ia.ruta[j], ia.ruta[j + 1]).distance_to(p))
		m = maxf(m, mejor)
	return m


func _seguir(cam: Camera3D, ia: Transito.IA) -> void:
	while is_instance_valid(cam) and ia in _transito.activos():
		await get_tree().process_frame
		var c := ia.carro
		var atras := c.global_basis.z.slide(Vector3.UP).normalized()
		var deseada := c.global_position + atras * 14.0 + Vector3.UP * 16.0
		cam.global_position = cam.global_position.lerp(deseada, 0.1)
		cam.look_at(c.global_position - atras * 6.0)


# ---------------------------------------------------------------- peatones

func _peatones() -> void:
	_transito.process_mode = Node.PROCESS_MODE_DISABLED
	var peat: Node = get_parent().get_node("Peatones")
	await _esperar(1.5)
	# carro estacionado con la calle libre enfrente (como prueba_manejo)
	var carro: Carro = null
	var lista := get_tree().get_nodes_in_group("vehiculos")
	lista.sort_custom(func(a, b): return a.global_position.distance_to(_jugador.global_position) < b.global_position.distance_to(_jugador.global_position))
	for c: Carro in lista:
		if not c.visible:
			continue
		var ini := c.global_position + Vector3.UP * 0.7
		var rayo := PhysicsRayQueryParameters3D.create(ini, ini - c.global_basis.z * 45.0)
		rayo.exclude = [c.get_rid()]
		if c.get_world_3d().direct_space_state.intersect_ray(rayo).is_empty():
			carro = c
			break
	if carro == null:
		print("peatones: no hay carro con calle libre")
		get_tree().quit(1)
		return
	carro.subir(_jugador)
	var fwd := (-carro.global_basis.z).slide(Vector3.UP).normalized()
	var cuadro: Vector2i = _ciudad.cuadros_actuales().keys()[0]
	var base := carro.global_position
	var a := _persona(base + fwd * 32.0 + carro.global_basis.x * 0.3, -fwd, cuadro)
	peat.personas.append(a)
	Input.action_press("mover_adelante")
	var cam := Camera3D.new()
	add_child(cam)
	var t := 0.0
	var foto_esq := false
	var foto_cae := false
	var b: Dictionary = {}
	var min_a := INF
	var a_esquivo := false
	var foto_cae1 := false
	while t < 9.0:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		if not foto_cae:
			if carro.velocidad_kmh > 34.0:
				Input.action_release("mover_adelante")
			elif carro.velocidad_kmh < 28.0:
				Input.action_press("mover_adelante")
		var fwd2 := (-carro.global_basis.z).slide(Vector3.UP).normalized()
		if a in peat.personas:
			min_a = minf(min_a, carro.distancia_a(a.pos))
		if a.has("esquiva"):
			a_esquivo = true
		if not foto_esq and a_esquivo and carro.distancia_a(a.pos) < 3.0:
			foto_esq = true
			_camara_lado(cam, a.pos, fwd2)
			await _foto("esquiva")
			carro.camara().make_current()
			print("peatones: A esquiva a %.1f m del carro, v=%.0f km/h" % [carro.distancia_a(a.pos), carro.velocidad_kmh])
		if foto_esq and b.is_empty() and carro.distancia_a(a.pos) > 6.0 and carro.velocidad_kmh > 25.0:
			# B aparece justo enfrente: no alcanza a quitarse
			b = _persona(carro.global_position + fwd2 * (carro.mitad.z + 2.0), -fwd2, cuadro)
			peat.personas.append(b)
			print("peatones: B puesto enfrente a %.0f km/h" % carro.velocidad_kmh)
			# cámara fija adelante y a un lado, viendo hacia B
			cam.global_position = b.pos + fwd2 * 9.0 + fwd2.cross(Vector3.UP) * 3.5 + Vector3.UP * 3.0
			cam.look_at(b.pos + fwd2 * 1.5 + Vector3.UP * 0.4)
			cam.make_current()
		if not b.is_empty() and not foto_cae1 and b.get("caido", -1.0) > 0.2:
			foto_cae1 = true
			await _foto("cayendo")
		if not b.is_empty() and not foto_cae and b.get("caido", -1.0) > 1.4:
			foto_cae = true
			Input.action_release("mover_adelante")
			await _foto("cae")
			print("peatones: B se cayó (caido=%.1f s) en %s" % [b.caido, b.pos])
		if foto_cae and carro.velocidad_kmh < 1.0:
			Input.action_release("mover_atras")
	Input.action_release("mover_atras")
	if not b.is_empty() and b in peat.personas:
		print("peatones: B al final caido=%.1f (−1 = ya de pie) irse=%s" % [b.get("caido", -1.0), b.get("irse", false)])
	print("peatones: A dist. mínima al carro=%.2f m, esquivadas=%d caidas=%d" % [min_a, peat.esquivadas, peat.caidas])
	get_tree().quit()


func _persona(pos: Vector3, hacia: Vector3, cuadro: Vector2i) -> Dictionary:
	pos.y = 0.15
	# mismas claves que Peatones._reponer (si falta "ritmo" o "vel", _process truena)
	var p := {"cuadro": cuadro, "pos": pos, "fin": pos + hacia * 40.0, "inicio": pos, "fase": 0.0,
		"ritmo": 1.0, "vel": 0.0, "objetivo": 0.0, "respira": 0.0}
	var peat := get_tree().current_scene.get_node("Peatones")
	if peat.vestuario:
		peat.vestuario.vestir(p, peat.azar)
	return p


func _camara_lado(cam: Camera3D, p: Vector3, fwd: Vector3) -> void:
	var lado := fwd.cross(Vector3.UP)
	cam.global_position = p + lado * 3.0 - fwd * 4.0 + Vector3.UP * 9.0
	cam.look_at(p + Vector3.UP * 0.6)
	cam.make_current()


# ---------------------------------------------------------------- choque

func _ia_cerca(excepto: Carro = null, v_min := 15.0) -> Transito.IA:
	var mejor: Transito.IA = null
	var md := INF
	for ia in _transito.activos():
		var d := ia.carro.global_position.distance_to(_jugador.global_position)
		if ia.fisica and ia.carro != excepto and ia.carro.velocidad_kmh > v_min and ia.u_ini < 0 and d < md:
			md = d
			mejor = ia
	return mejor


func _choque() -> void:
	var cam := Camera3D.new()
	add_child(cam)
	await _esperar(8.0)
	var ia: Transito.IA = null
	for _i in 20:
		ia = _ia_cerca()
		if ia:
			break
		await _esperar(0.5)
	if ia == null:
		print("choque: no hay carro de tránsito andando cerca")
		get_tree().quit(1)
		return
	var c := ia.carro
	# el jugador a pie, en el carril, 28 m adelante del carro
	var org := Vector2(_ciudad.origen.x, _ciudad.origen.z)
	var p := _transito._punto_adelante(ia, 28.0)
	_jugador.global_position = Vector3(p.x - org.x, 0.3, p.y - org.y)
	print("choque: jugador a pie frente a %s que va a %.0f km/h" % [c.name, c.velocidad_kmh])
	var t := 0.0
	var min_d := INF
	var frenó := false
	while t < 8.0:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		cam.global_position = _jugador.global_position + Vector3.UP * 7.0 + (c.global_position - _jugador.global_position).normalized() * -6.0
		cam.look_at(c.global_position.lerp(_jugador.global_position, 0.5))
		cam.make_current()
		min_d = minf(min_d, c.distancia_a(_jugador.global_position))
		if not frenó and t > 1.0 and absf(c.velocidad_kmh) < 1.0:
			frenó = true
			print("choque: se paró a %.1f m del jugador (t=%.1f s, estorbo=%s)" % [c.distancia_a(_jugador.global_position), t, ia.estorbo])
			await _foto("frena")
			break
	print("choque: distancia mínima carro-jugador=%.2f m frenó=%s" % [min_d, frenó])
	# subirse: junto a la puerta y F
	_jugador.global_position = c.lugar_para_bajar(_jugador)
	await get_tree().physics_frame
	var antes := _transito.robados
	var ev := InputEventAction.new()
	ev.action = "subir_carro"
	ev.pressed = true
	Input.parse_input_event(ev)
	await get_tree().process_frame
	ev = InputEventAction.new()
	ev.action = "subir_carro"
	ev.pressed = false
	Input.parse_input_event(ev)
	await _esperar(0.3)
	print("choque: subió=%s al de tránsito=%s robados %d→%d sigue_en_activos=%s" % [_jugador.carro == c, _jugador.carro != null,
		antes, _transito.robados, ia in _transito.activos()])
	# chocar por detrás a otro carro de tránsito
	var otro: Transito.IA = null
	for _i in 30:
		otro = _ia_cerca(c, 8.0)
		if otro:
			break
		await _esperar(0.3)
	if otro == null:
		print("choque: no hay otro carro para chocar")
		get_tree().quit()
		return
	var oc := otro.carro
	var fwd := (-oc.global_basis.z).slide(Vector3.UP).normalized()
	c.global_transform = Transform3D(oc.global_basis, oc.global_position - fwd * (oc.mitad.z + c.mitad.z + 4.0) + Vector3.UP * 0.05)
	c.linear_velocity = fwd * (oc.velocidad_kmh / 3.6 + 7.0)
	c.angular_velocity = Vector3.ZERO
	var golpes0 := _transito.golpes
	print("choque: %s va a chocar a %s (%.0f km/h)" % [c.name, oc.name, oc.velocidad_kmh])
	t = 0.0
	var foto := false
	while t < 7.0:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		if not foto and _transito.golpes > golpes0:
			foto = true
			print("choque: ¡golpe! t=%.2f s; el chocado frena" % t)
			cam.global_position = oc.global_position + Vector3.UP * 9.0 + oc.global_basis.x * 6.0
			cam.look_at(oc.global_position)
			cam.make_current()
			await _esperar(0.4)
			await _foto("choque")
		if fmod(t, 0.5) < get_physics_process_delta_time():
			print("   t=%.1f chocado v=%.0f km/h golpe=%.1f" % [t, oc.velocidad_kmh, otro.golpe])
	print("choque: golpes=%d" % _transito.golpes)
	get_tree().quit()
