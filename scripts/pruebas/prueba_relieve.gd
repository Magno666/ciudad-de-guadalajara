extends Node
## Prueba del relieve con el juego corriendo (docs/relieve.md):
##   godot res://escenas/Mundo.tscn -- --relieve_prueba --captura=/ruta/relieve.png
##        --calle=x0,z0,x1,z1   (tramo de calle en coordenadas REALES; se sube de 0 a 1)
##        [--seg=12]            (segundos acelerando cuesta arriba)
## 1. Foto de la calle en pendiente desde el piso, viendo cuesta arriba (*_calle.png).
## 2. Espera peatones y fotografía la banqueta inclinada (*_peatones.png); imprime
##    a qué altura van respecto al relieve.
## 3. Sube al jugador a un carro al pie de la cuesta, acelera a fondo (foto
##    *_subiendo.png) y luego baja de reversa/frenando; imprime velocidad, altura
##    ganada, pendiente, inclinación máxima, cuadros con llantas en el aire y
##    saltos (subidas bruscas de la velocidad vertical).

var _ruta := "/tmp/relieve.png"
var _a := Vector2.ZERO
var _b := Vector2(0, -100)
var _seg := 12.0
var ciudad: Ciudad
var jugador: Jugador


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--captura="):
			_ruta = arg.trim_prefix("--captura=")
		elif arg.begins_with("--calle="):
			var v := arg.trim_prefix("--calle=").split_floats(",")
			_a = Vector2(v[0], v[1])
			_b = Vector2(v[2], v[3])
		elif arg.begins_with("--seg="):
			_seg = float(arg.trim_prefix("--seg="))
	ciudad = get_parent().get_node("Ciudad")
	jugador = get_parent().get_node("Jugador")
	_correr.call_deferred()


func _foto(sufijo: String) -> void:
	await RenderingServer.frame_post_draw
	var r := _ruta.get_basename() + "_" + sufijo + ".png"
	get_viewport().get_texture().get_image().save_png(r)
	print("foto: ", r)


func _esperar(seg: float) -> void:
	await get_tree().create_timer(seg).timeout


func _escena(p: Vector2, alto: float) -> Vector3:
	var real := Vector3(p.x, 0.0, p.y)
	real.y = ciudad.altura_en(real) + alto
	return ciudad.a_escena(real)


func _accion(nombre: String, presionada: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = nombre
	ev.pressed = presionada
	Input.parse_input_event(ev)


func _correr() -> void:
	var dir := (_b - _a).normalized()
	var largo := _a.distance_to(_b)
	var h_a := ciudad.altura_en(Vector3(_a.x, 0, _a.y))
	var h_b := ciudad.altura_en(Vector3(_b.x, 0, _b.y))
	print("relieve: calle de %.0f m, de %.1f a %.1f m (pendiente media %.1f %%)" % [largo, h_a, h_b, (h_b - h_a) / largo * 100.0])
	# jugador al pie de la cuesta (a un lado de la calle), cuadros cargados
	jugador.global_position = _escena(_a - dir * 6.0, 1.0)
	ciudad.cargar_ya(jugador.global_position)
	await _esperar(2.0)
	# 1) la calle desde el piso
	var cam := Camera3D.new()
	cam.near = 0.05
	cam.far = 3000.0
	add_child(cam)
	cam.global_position = _escena(_a - dir * 4.0, 1.5)
	cam.look_at(_escena(_a + dir * 60.0, 0.5))
	cam.make_current()
	await _esperar(0.5)
	await _foto("calle")
	# 2) peatones en la banqueta
	var lado := Vector2(-dir.y, dir.x)
	jugador.global_position = _escena(_a + dir * 20.0, 1.0)
	await _esperar(4.0)
	var peatones := get_parent().get_node_or_null("Peatones")
	if peatones:
		var difs := []
		for p in peatones.personas:
			var pos: Vector3 = p.pos
			difs.append(snappedf(pos.y - ciudad.altura_escena(pos), 0.01))
		print("relieve: %d peatones; altura sobre el terreno: %s" % [peatones.personas.size(), difs])
		# foto hacia el peatón más cercano, desde un poco arriba
		var cerca: Dictionary = {}
		var dmin := INF
		for p in peatones.personas:
			var d := (p.pos as Vector3).distance_to(jugador.global_position)
			if d < dmin:
				dmin = d
				cerca = p
		if not cerca.is_empty():
			var pp: Vector3 = cerca.pos
			cam.global_position = pp + Vector3(lado.x, 0, lado.y) * 7.0 + Vector3.UP * 2.5 + Vector3(dir.x, 0, dir.y) * -4.0
			cam.look_at(pp + Vector3.UP * 0.8)
	await _esperar(0.3)
	await _foto("peatones")
	# 3) carro cuesta arriba
	var carros := get_tree().get_nodes_in_group("vehiculos")
	if carros.is_empty():
		print("relieve: NO hay carros")
		get_tree().quit(1)
		return
	carros.sort_custom(func(x, y): return x.global_position.distance_to(jugador.global_position) < y.global_position.distance_to(jugador.global_position))
	var carro: Carro = carros[0]
	var frente := Vector3(dir.x, 0, dir.y)
	var p0 := _escena(_a + dir * 3.0, 0.6)
	var dh := ciudad.altura_escena(p0 + frente * 1.4) - ciudad.altura_escena(p0 - frente * 1.4)
	var t0 := Transform3D(Basis.looking_at(Vector3(frente.x, dh / 2.8, frente.z), Vector3.UP), p0)
	carro.global_transform = t0
	PhysicsServer3D.body_set_state(carro.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, t0)
	carro.linear_velocity = Vector3.ZERO
	carro.angular_velocity = Vector3.ZERO
	jugador.global_position = carro.lugar_para_bajar(jugador)
	await _esperar(0.6)
	_accion("subir_carro", true)
	await get_tree().process_frame
	_accion("subir_carro", false)
	await _esperar(0.4)
	if jugador.carro == null:
		print("relieve: no se subió al carro")
		get_tree().quit(1)
		return
	cam.queue_free()
	cam = null
	var y0 := carro.global_position.y
	var max_v := 0.0
	var max_incl := 0.0
	var aire := 0
	var saltos := 0
	var vy_prev := 0.0
	var v_prev := 0.0
	var t := 0.0
	var foto := false
	Input.action_press("mover_adelante")
	while t < _seg:
		await get_tree().physics_frame
		_volante(carro, dir, 1.0)
		var dt := get_physics_process_delta_time()
		t += dt
		max_v = maxf(max_v, carro.velocidad_kmh)
		max_incl = maxf(max_incl, rad_to_deg(carro.global_basis.y.angle_to(Vector3.UP)))
		if carro.llantas_en_piso() < 2:
			aire += 1
		var vy := carro.linear_velocity.y
		if vy - vy_prev > 4.0:  # brinco
			saltos += 1
		vy_prev = vy
		if v_prev - carro.velocidad_kmh > 15.0:
			print("  ¡choque! de %.0f a %.0f km/h en %s; enfrente: %s" % [v_prev, carro.velocidad_kmh, ciudad.a_real(carro.global_position), _enfrente(carro)])
			await _foto("choque")
		v_prev = carro.velocidad_kmh
		if fmod(t, 1.0) < dt:
			var real := ciudad.a_real(carro.global_position)
			var recorrido := Vector2(real.x - _a.x, real.z - _a.y).dot(dir)
			print("  t=%.0f v=%.0f km/h recorrido=%.0f m altura=%.1f m (sobre el terreno %.2f) llantas=%d" % [t, carro.velocidad_kmh,
				recorrido, real.y, carro.global_position.y - ciudad.altura_escena(carro.global_position), carro.llantas_en_piso()])
		if not foto and t > 3.0:
			foto = true
			await _foto("subiendo")
		var real2 := ciudad.a_real(carro.global_position)
		if Vector2(real2.x - _a.x, real2.z - _a.y).dot(dir) > largo:
			break
	Input.action_release("mover_adelante")
	_soltar_volante()
	print("relieve: subida: %.1f s, vmax=%.0f km/h, subió %.1f m, incl.max=%.1f°, cuadros con <2 llantas=%d, brincos=%d" % [
		t, max_v, carro.global_position.y - y0, max_incl, aire, saltos])
	# bajada: se da la vuelta (se pone de frente cuesta abajo) y acelera
	var arriba := carro.global_transform
	var t1 := Transform3D(Basis.looking_at(Vector3(-frente.x, -dh / 2.8, -frente.z), Vector3.UP), arriba.origin + Vector3.UP * 0.3)
	carro.global_transform = t1
	PhysicsServer3D.body_set_state(carro.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, t1)
	carro.linear_velocity = Vector3.ZERO
	carro.angular_velocity = Vector3.ZERO
	await _esperar(0.5)
	max_v = 0.0
	aire = 0
	saltos = 0
	t = 0.0
	Input.action_press("mover_adelante")
	while t < _seg:
		await get_tree().physics_frame
		_volante(carro, -dir, -1.0)
		var dt := get_physics_process_delta_time()
		t += dt
		max_v = maxf(max_v, carro.velocidad_kmh)
		if carro.llantas_en_piso() < 2:
			aire += 1
		var vy := carro.linear_velocity.y
		if vy - vy_prev > 4.0:
			saltos += 1
		vy_prev = vy
		var real3 := ciudad.a_real(carro.global_position)
		if Vector2(real3.x - _a.x, real3.z - _a.y).dot(dir) < 0.0:
			break
	Input.action_release("mover_adelante")
	_soltar_volante()
	print("relieve: bajada: %.1f s, vmax=%.0f km/h, cuadros con <2 llantas=%d, brincos=%d" % [t, max_v, aire, saltos])
	await _foto("bajando")
	get_tree().quit()


## Con qué choca: contactos de la carrocería adelantada 20 cm (coordenadas del carro).
func _enfrente(carro: Carro) -> String:
	var col := carro.get_node("Colision") as CollisionShape3D
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = col.shape
	q.transform = (carro.global_transform * col.transform).translated(-carro.global_basis.z * 0.2)
	q.exclude = [carro.get_rid()]
	var espacio := carro.get_world_3d().direct_space_state
	var puntos := espacio.collide_shape(q, 8)
	var txt := ""
	for i in range(1, puntos.size(), 2):
		var l: Vector3 = carro.global_transform.affine_inverse() * puntos[i]
		txt += "(%.2f, %.2f, %.2f) " % [l.x, l.y, l.z]
	var info := espacio.get_rest_info(q)
	if not info.is_empty():
		var obj := instance_from_id(info.collider_id)
		txt += "| %s forma %d" % [(obj as Node).get_path() if obj is Node else str(obj), info.shape]
	return txt if txt != "" else "nada"


## Mantiene el carro sobre la línea de la calle (carril derecho, 2 m a la derecha
## del eje): volante proporcional al desvío lateral y al error de rumbo.
func _volante(carro: Carro, hacia: Vector2, sentido: float) -> void:
	var real := ciudad.a_real(carro.global_position)
	var dir := (_b - _a).normalized()
	var lateral := Vector2(real.x - _a.x, real.z - _a.y).dot(Vector2(-dir.y, dir.x)) * sentido - 2.0
	var f := -carro.global_basis.z
	var rumbo := Vector2(f.x, f.z).normalized()
	var err := rumbo.angle_to(hacia)  # + = hay que girar a la derecha
	var v := clampf(err * 2.0 - lateral * 0.15, -1.0, 1.0)
	Input.action_release("mover_der")
	Input.action_release("mover_izq")
	if v > 0.0:
		Input.action_press("mover_der", v)
	elif v < 0.0:
		Input.action_press("mover_izq", -v)


func _soltar_volante() -> void:
	Input.action_release("mover_der")
	Input.action_release("mover_izq")
