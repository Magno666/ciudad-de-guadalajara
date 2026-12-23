extends Node
## Prueba de manejo en la ciudad, con el juego corriendo:
##   godot res://escenas/Mundo.tscn -- --manejar --captura=/ruta/foto.png [--giro=mover_der] [--giro_t=3] [--giro_dur=1.2] [--seg=6] [--recentrar=100]
## Pone al jugador junto al carro estacionado más cercano (foto *_a_pie.png),
## presiona F para subirse, acelera (foto *_manejando.png), gira, sigue hasta
## chocar o cumplir el tiempo, frena, se baja (foto *_bajando.png) e imprime
## velocidad, posición, inclinación y altura.

var _ruta := "/tmp/manejo.png"
var _giro := "mover_der"
var _seg := 6.0
var _giro_t := 3.0     ## segundo en que gira (antes frena 0.8 s)
var _giro_dur := 1.2


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--captura="):
			_ruta = a.trim_prefix("--captura=")
		elif a.begins_with("--giro="):
			_giro = a.trim_prefix("--giro=")
		elif a.begins_with("--giro_t="):
			_giro_t = float(a.trim_prefix("--giro_t="))
		elif a.begins_with("--giro_dur="):
			_giro_dur = float(a.trim_prefix("--giro_dur="))
		elif a.begins_with("--recentrar="):
			# recentrar el origen mucho antes (prueba de origen_movido con el carro)
			var ciudad := get_parent().get_node("Ciudad")
			ciudad._recentrar_a = float(a.trim_prefix("--recentrar="))
			ciudad.origen_movido.connect(func(d): print("  recentrado: d=%s" % d))
		elif a.begins_with("--seg="):
			_seg = float(a.trim_prefix("--seg="))
	_correr.call_deferred()


func _foto(sufijo: String) -> void:
	await RenderingServer.frame_post_draw
	var r := _ruta.get_basename() + "_" + sufijo + ".png"
	get_viewport().get_texture().get_image().save_png(r)
	print("foto: ", r)


func _accion(nombre: String, presionada: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = nombre
	ev.pressed = presionada
	Input.parse_input_event(ev)


func _esperar(seg: float) -> void:
	await get_tree().create_timer(seg).timeout


func _correr() -> void:
	var jugador: Jugador = get_parent().get_node("Jugador")
	await _esperar(1.0)
	var carros := get_tree().get_nodes_in_group("vehiculos")
	if carros.is_empty():
		print("manejo: NO hay carros")
		get_tree().quit(1)
		return
	carros.sort_custom(func(a, b): return a.global_position.distance_to(jugador.global_position) < b.global_position.distance_to(jugador.global_position))
	# el más cercano que tenga la calle libre enfrente (25 m)
	var carro: Carro = carros[0]
	for c: Carro in carros:
		var ini := c.global_position + Vector3.UP * 0.7
		var rayo := PhysicsRayQueryParameters3D.create(ini, ini - c.global_basis.z * 25.0)
		rayo.exclude = [c.get_rid()]
		if c.get_world_3d().direct_space_state.intersect_ray(rayo).is_empty():
			carro = c
			break
	print("manejo: carro %s (%s) en %s, jugador en %s" % [carro.name, carro._modelo.get_meta("tipo", "?"), carro.global_position, jugador.global_position])
	# foto de los estacionados desde arriba (para ver modelos y pintura)
	var cam := Camera3D.new()
	add_child(cam)
	var c0: Vector3 = carros[0].global_position
	var c1: Vector3 = carros[mini(1, carros.size() - 1)].global_position
	cam.global_position = c0 + Vector3(-9, 14, -4)
	cam.look_at(c0 + Vector3(0, 0, -14))
	cam.make_current()
	for c in carros:
		print("  estacionado: %s %s en %s pintura_aleatoria=%s" % [c._modelo.get_meta("tipo", "?"), c.get_node("Colision").shape.size, c.global_position, c.config.pintura_aleatoria])
	await _esperar(0.3)
	await _foto("estacionados")
	cam.queue_free()
	jugador.get_node("PivoteCamara/Inclinacion/Brazo/Camara").make_current()
	# a pie junto al carro, viendo hacia él
	jugador.global_position = carro.lugar_para_bajar(jugador)
	var hacia := (carro.global_position - jugador.global_position).slide(Vector3.UP).normalized()
	jugador.get_node("PivoteCamara").rotation.y = atan2(-hacia.x, -hacia.z) + 0.35
	await _esperar(1.0)
	await _foto("a_pie")
	print("manejo: a %.2f m del carro, puede_subir=%s" % [carro.distancia_a(jugador.global_position), carro.puede_subir(jugador)])
	_accion("subir_carro", true)
	await get_tree().process_frame
	_accion("subir_carro", false)
	await _esperar(0.3)
	print("manejo: subió=%s carro=%s" % [jugador.carro != null, jugador.carro])
	if jugador.carro == null:
		get_tree().quit(1)
		return

	var max_incl := 0.0
	var y0 := carro.global_position.y
	var max_y := y0
	var max_v := 0.0
	Input.action_press("mover_adelante")
	var t := 0.0
	var foto_tomada := false
	var giro_hecho := false
	var v_prev := 0.0
	while t < _seg + 4.0:
		await get_tree().physics_frame
		var dt := get_physics_process_delta_time()
		t += dt
		max_incl = maxf(max_incl, rad_to_deg(carro.global_basis.y.angle_to(Vector3.UP)))
		max_y = maxf(max_y, carro.global_position.y)
		max_v = maxf(max_v, carro.velocidad_kmh)
		if fmod(t, 0.5) < dt:
			print("  t=%.1f v=%.1f km/h pos=(%.1f, %.2f, %.1f) llantas=%d" % [t, carro.velocidad_kmh,
				carro.global_position.x, carro.global_position.y, carro.global_position.z, carro.llantas_en_piso()])
		if not foto_tomada and t > 2.5:
			foto_tomada = true
			await _foto("manejando")
		if not giro_hecho and t > _giro_t - 0.8 and t < _giro_t:
			Input.action_release("mover_adelante")
			Input.action_press("mover_atras")
		if not giro_hecho and t >= _giro_t:
			giro_hecho = true
			Input.action_release("mover_atras")
			Input.action_press("mover_adelante")
			Input.action_press(_giro)
			print("  gira (%s) a %.0f km/h" % [_giro, carro.velocidad_kmh])
		if giro_hecho and t > _giro_t + _giro_dur:
			Input.action_release(_giro)
		if v_prev - carro.velocidad_kmh > 15.0:
			print("  ¡choque! de %.0f a %.0f km/h en un cuadro; contra: %s" % [v_prev, carro.velocidad_kmh, _contra(carro)])
		v_prev = carro.velocidad_kmh
		if t > _seg:
			break
	Input.action_release("mover_adelante")
	if absf(carro.velocidad_kmh) < 3.0:
		print("  quedó parado; contra: %s" % _contra(carro))
	await _foto("al_final")
	Input.action_press("mover_atras")
	while absf(carro.velocidad_kmh) > 1.0 and t < _seg + 10.0:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	Input.action_release("mover_atras")
	await _esperar(0.5)
	print("manejo: vmax=%.1f km/h incl.max=%.1f° subió.max=%.2f m sobre el arranque" % [max_v, max_incl, max_y - y0])
	_accion("subir_carro", true)
	await get_tree().process_frame
	_accion("subir_carro", false)
	await _esperar(1.0)
	print("manejo: bajó=%s jugador en %s (piso=%s) a %.2f m del carro" % [jugador.carro == null,
		jugador.global_position, jugador.is_on_floor(), carro.distancia_a(jugador.global_position)])
	await _foto("bajando")
	get_tree().quit()


## Con qué chocó: puntos de contacto (en coordenadas del carro) de la carrocería
## adelantada 15 cm.
func _contra(carro: Carro) -> String:
	var col := carro.get_node("Colision") as CollisionShape3D
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = col.shape
	q.transform = (carro.global_transform * col.transform).translated(-carro.global_basis.z * 0.15)
	q.exclude = [carro.get_rid()]
	var puntos := carro.get_world_3d().direct_space_state.collide_shape(q, 8)
	var txt := ""
	for i in range(1, puntos.size(), 2):
		var l: Vector3 = carro.global_transform.affine_inverse() * puntos[i]
		txt += "(%.2f, %.2f, %.2f) " % [l.x, l.y, l.z]
	var info := carro.get_world_3d().direct_space_state.get_rest_info(q)
	if not info.is_empty():
		var obj := instance_from_id(info.collider_id)
		txt += "| %s" % (obj.get_path() if obj is Node else str(obj))
	return txt
