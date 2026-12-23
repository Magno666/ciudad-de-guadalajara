extends Node3D
## Pista de pruebas del carro: mide 0-60, vel. máx, frenado, radio de giro,
## banqueta y choque contra pared, e imprime los números. Corre sin pantalla:
##   godot --headless --path . res://escenas/pruebas/PistaCarro.tscn [-- --modelo=sedan]
## Con pantalla y --captura=/ruta.png toma una foto al final.

const ALTO_BANQUETA := 0.26

var _modelo: PackedScene


func _ready() -> void:
	var nombre := "sedan"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--modelo="):
			nombre = a.trim_prefix("--modelo=")
	_modelo = load("res://escenas/vehiculos/modelos/%s.tscn" % nombre)
	_caja(Vector3(0, -0.5, 0), Vector3(3000, 1, 3000), Color(0.35, 0.35, 0.37))
	# banqueta a lo ancho, 40 m adelante (x de -50 a 50)
	_caja(Vector3(0, ALTO_BANQUETA * 0.5, -40 - 1.5), Vector3(100, ALTO_BANQUETA, 3), Color(0.7, 0.7, 0.68))
	# pared lejos, del lado +X
	_caja(Vector3(300, 5, 0), Vector3(2, 10, 60), Color(0.8, 0.6, 0.4))
	var luz := DirectionalLight3D.new()
	luz.rotation_degrees = Vector3(-50, 30, 0)
	add_child(luz)
	print("modelo=%s" % nombre)
	await _correr()
	get_tree().quit()


func _caja(pos: Vector3, tam: Vector3, color: Color) -> void:
	var cuerpo := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var forma := BoxShape3D.new()
	forma.size = tam
	col.shape = forma
	cuerpo.add_child(col)
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = tam
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	bm.material = mat
	m.mesh = bm
	cuerpo.add_child(m)
	cuerpo.position = pos
	add_child(cuerpo)


func _nuevo(pos: Vector3, yaw_grados: float) -> Carro:
	var c := Carro.new()
	c.modelo = _modelo
	c.position = pos
	c.rotation_degrees.y = yaw_grados
	add_child(c)
	return c


func _ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _correr() -> void:
	var dt := 1.0 / Engine.physics_ticks_per_second

	# 1) reposo: altura, que no brinque
	var c := _nuevo(Vector3(0, 0.05, 0), 0)
	await _ticks(90)
	print("reposo: y=%.3f llantas=%d incl=%.1f°" % [c.global_position.y, c.llantas_en_piso(), _incl(c)])

	# 2) aceleración en recta hacia -X (sin banqueta): 0-60, 0-100, vmax
	c.rotation_degrees.y = 90  # -Z local → -X global
	await _ticks(30)
	var t := 0.0
	var t60 := -1.0
	var t100 := -1.0
	var inicio := c.global_position
	c.acelerador = 1.0
	while t < 30.0:
		await get_tree().physics_frame
		t += dt
		if t60 < 0 and c.velocidad_kmh >= 60:
			t60 = t
		if t100 < 0 and c.velocidad_kmh >= 100:
			t100 = t
	print("aceleracion: 0-60=%.2fs 0-100=%.2fs vmax=%.1f km/h (30 s, %.0f m) incl=%.1f° y=%.2f" % [
		t60, t100, c.velocidad_kmh, c.global_position.distance_to(inicio), _incl(c), c.global_position.y])
	# frenado desde vmax
	var desde := c.global_position
	var v0 := c.velocidad_kmh
	c.acelerador = -1.0
	t = 0.0
	while c.velocidad_kmh > 1.0 and t < 15.0:
		await get_tree().physics_frame
		t += dt
	print("frenado: %.0f→0 km/h en %.2fs, %.1f m" % [v0, t, c.global_position.distance_to(desde)])
	# reversa
	t = 0.0
	while t < 6.0:
		await get_tree().physics_frame
		t += dt
	print("reversa: %.1f km/h" % c.velocidad_kmh)
	c.queue_free()

	# 3) giro a distintas velocidades: radio = v / ω, inclinación máxima
	for kmh in [20.0, 50.0, 90.0]:
		c = _nuevo(Vector3(-600, 0.05, 600), 0)
		await _ticks(20)
		c.linear_velocity = -c.global_basis.z * kmh / 3.6
		c.acelerador = 0.0
		var max_incl := 0.0
		var w := 0.0
		var v := 0.0
		t = 0.0
		while t < 4.0:
			await get_tree().physics_frame
			t += dt
			# mantiene la velocidad aprox. (acelera si baja)
			c.acelerador = 1.0 if c.velocidad_kmh < kmh else 0.0
			c.volante = 1.0
			max_incl = maxf(max_incl, _incl(c))
			if t > 2.5:
				w = absf(c.angular_velocity.y)
				v = c.linear_velocity.length()
		print("giro a %.0f km/h: radio=%.1f m (v=%.0f km/h) incl.max=%.1f° llantas=%d" % [kmh, v / maxf(w, 0.001), v * 3.6, max_incl, c.llantas_en_piso()])
		c.queue_free()

	# 4) freno de mano a 60 km/h con volante: derrape
	c = _nuevo(Vector3(-600, 0.05, -600), 0)
	await _ticks(20)
	c.linear_velocity = -c.global_basis.z * 60 / 3.6
	var yaw0 := c.rotation.y
	t = 0.0
	var max_i := 0.0
	while t < 2.0:
		await get_tree().physics_frame
		t += dt
		c.volante = 1.0
		c.freno_mano = true
		max_i = maxf(max_i, _incl(c))
	print("freno de mano 60 km/h 2 s: giró %.0f°, quedó a %.1f km/h, incl.max=%.1f°" % [
		rad_to_deg(absf(angle_difference(yaw0, c.rotation.y))), c.linear_velocity.length() * 3.6, max_i])
	c.queue_free()

	# 5) banqueta: de frente a 15 y 40 km/h
	for kmh in [15.0, 40.0]:
		c = _nuevo(Vector3(-20 if kmh < 20 else 20, 0.05, -25), 0)
		await _ticks(20)
		c.linear_velocity = -c.global_basis.z * kmh / 3.6
		var max_y := 0.0
		var max_vy := 0.0
		max_i = 0.0
		t = 0.0
		while t < 4.0:
			await get_tree().physics_frame
			t += dt
			c.acelerador = 1.0 if c.velocidad_kmh < kmh else 0.0
			max_y = maxf(max_y, c.global_position.y)
			max_vy = maxf(max_vy, c.linear_velocity.y)
			max_i = maxf(max_i, _incl(c))
		print("banqueta a %.0f km/h: z=%.1f (banqueta en -40..-43) y.max=%.2f vy.max=%.2f incl.max=%.1f° vel.final=%.0f" % [
			kmh, c.global_position.z, max_y, max_vy, max_i, c.velocidad_kmh])
		c.queue_free()

	# 6) choque contra pared a ~90 km/h
	c = _nuevo(Vector3(200, 0.05, 0), -90)  # mira a +X
	await _ticks(20)
	c.linear_velocity = -c.global_basis.z * 90 / 3.6
	var max_y2 := 0.0
	max_i = 0.0
	t = 0.0
	while t < 6.0:
		await get_tree().physics_frame
		t += dt
		c.acelerador = 1.0
		max_y2 = maxf(max_y2, c.global_position.y)
		max_i = maxf(max_i, _incl(c))
	print("choque pared (x=299): x=%.2f y.max=%.2f incl.max=%.1f° incl.final=%.1f° vel=%.1f" % [
		c.global_position.x, max_y2, max_i, _incl(c), c.velocidad_kmh])

	for a in OS.get_cmdline_user_args():
		if a.begins_with("--captura="):
			var cam := Camera3D.new()
			add_child(cam)
			cam.global_position = c.global_position + Vector3(-6, 3, 5)
			cam.look_at(c.global_position + Vector3.UP)
			cam.current = true
			await _ticks(10)
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(a.trim_prefix("--captura="))


func _incl(c: Node3D) -> float:
	return rad_to_deg(c.global_basis.y.angle_to(Vector3.UP))
