extends Node
## Prueba del arte propio integrado (interfaz y vehículos-2), con el juego corriendo:
##   godot res://escenas/Mundo.tscn -- --arte-prueba=/carpeta
## Fotos en /carpeta: aviso (ícono en AvisoAccion), moto_a_pie, moto_radio, moto_lado
## (montado + logo de la estación), moto_manejando, camion, bici, tren,
## muerte (TE FUNARON), arresto, minimapa_carro. Imprime draw calls y
## primitivas de cada foto, y cuántos camiones trae el tránsito.
## La pantalla de título se prueba aparte: -- --titulo-captura=/ruta.png

const CARRO := preload("res://escenas/vehiculos/Carro.tscn")

var _dir := "/tmp/arte"
var _jugador: Jugador
var _ciudad: Ciudad


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--arte-prueba="):
			_dir = a.trim_prefix("--arte-prueba=")
	DirAccess.make_dir_recursive_absolute(_dir)
	_jugador = get_parent().get_node("Jugador")
	_ciudad = get_parent().get_node("Ciudad")
	_correr.call_deferred()


func _foto(nombre: String) -> void:
	await RenderingServer.frame_post_draw
	var r := _dir.path_join(nombre + ".png")
	get_viewport().get_texture().get_image().save_png(r)
	print("foto %-15s draw_calls=%d primitivas=%d fps=%d" % [nombre,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		Engine.get_frames_per_second()])


func _esperar(seg: float) -> void:
	await get_tree().create_timer(seg).timeout


## Un vehículo del modelo dado a `dist` m a la derecha del jugador, mirando igual.
func _vehiculo(modelo: String, lado: float, adelante: float) -> Carro:
	var c: Carro = CARRO.instantiate()
	c.modelo = load("res://escenas/vehiculos/modelos/%s.tscn" % modelo)
	get_parent().get_node("Vehiculos").add_child(c)
	var base := _jugador.get_node("PivoteCamara").global_basis as Basis
	var frente := (-base.z).slide(Vector3.UP).normalized()
	var derecha := base.x.slide(Vector3.UP).normalized()
	var p := _jugador.global_position + derecha * lado + frente * adelante
	p.y = _ciudad.altura_escena(p) + 0.5
	c.global_transform = Transform3D(Basis.looking_at(frente), p)
	return c


func _camara_hacia(objetivo: Vector3, desde: Vector3) -> Camera3D:
	var cam := Camera3D.new()
	add_child(cam)
	cam.global_position = desde
	cam.look_at(objetivo)
	cam.make_current()
	return cam


func _correr() -> void:
	await _esperar(2.0)
	var mi_cam := _jugador.get_node("PivoteCamara/Inclinacion/Brazo/Camara") as Camera3D
	await _foto("inicio")
	# aviso con ícono
	AvisoAccion.mostrar("prueba", "E", "Entrar: Fonda de doña Chuy", 9, "fonda")
	await _esperar(0.3)
	await _foto("aviso")
	AvisoAccion.ocultar("prueba")

	# camión, bici y Tren Ligero sobre la calle de la aparición, desde una cámara aparte
	var camion := _vehiculo("camion_urbano", 0.0, 16.0)
	await _esperar(1.5)
	var cam := _camara_hacia(camion.global_position + Vector3.UP * 1.5,
		camion.global_position + camion.global_basis.x * -7.0 + camion.global_basis.z * -9.0 + Vector3.UP * 3.5)
	await _esperar(0.2)
	await _foto("camion")
	cam.queue_free()
	camion.queue_free()
	var bici := _vehiculo("bici_publica", 1.5, 3.0)
	await _esperar(1.0)
	cam = _camara_hacia(bici.global_position + Vector3.UP * 0.6,
		bici.global_position + bici.global_basis.x * 2.2 + bici.global_basis.z * -1.2 + Vector3.UP * 1.3)
	await _esperar(0.2)
	await _foto("bici")
	cam.queue_free()
	bici.queue_free()
	var tren: Node3D = load("res://escenas/vehiculos/modelos/tren_ligero.tscn").instantiate()
	add_child(tren)
	var frente := (-mi_cam.global_basis.z).slide(Vector3.UP).normalized()
	var pt := _jugador.global_position + frente * 25.0
	pt.y = _ciudad.altura_escena(pt) + 0.1
	tren.global_transform = Transform3D(Basis.looking_at(frente), pt)
	var lado := frente.cross(Vector3.UP)
	cam = _camara_hacia(pt + Vector3.UP * 1.5, pt + frente * -12.0 + lado * 5.0 + Vector3.UP * 4.0)
	await _esperar(0.3)
	await _foto("tren")
	cam.queue_free()
	tren.queue_free()
	mi_cam.make_current()
	await _esperar(0.3)

	# moto: a pie, montado con la radio, manejando
	var moto := _vehiculo("moto_reparto", 2.5, 4.0)
	await _esperar(1.0)
	await _foto("moto_a_pie")
	moto.subir(_jugador)
	Radio.sintonizar(0)
	await _esperar(1.2)
	await _foto("moto_radio")
	var cam_m := _camara_hacia(moto.global_position + Vector3.UP * 0.9,
		moto.global_position + moto.global_basis.x * 3.2 + moto.global_basis.z * -0.8 + Vector3.UP * 1.4)
	await _esperar(0.2)
	await _foto("moto_lado")
	cam_m.queue_free()
	moto.camara().make_current()
	Input.action_press("mover_adelante")
	await _esperar(2.0)
	Radio.sintonizar(3)
	await _esperar(0.4)
	print("moto: %.1f km/h, inclinación %.1f°, llantas en piso %d" % [moto.velocidad_kmh,
		rad_to_deg(moto.global_basis.y.angle_to(Vector3.UP)), moto.llantas_en_piso()])
	await _foto("moto_manejando")
	await _foto("minimapa_carro")
	Input.action_release("mover_adelante")
	await _esperar(1.5)
	moto.bajar()
	await _esperar(0.8)

	# TE FUNARON (muerte) y arresto
	var combate := get_parent().get_node_or_null("Combate")
	if combate:
		combate._al_morir(null)
		await get_tree().create_timer(1.5, true, false, true).timeout
		await _foto("muerte")
		while combate.muerto:
			await _esperar(0.2)
		await _esperar(1.5)
		combate._al_ser_atrapado(600)
		await _esperar(0.8)
		await _foto("arresto")
		await _esperar(2.5)

	# camiones en el tránsito
	var transito := get_parent().get_node_or_null("Transito")
	if transito:
		var n := 0
		var total := 0
		for ia in transito.activos():
			total += 1
			if ia.carro.modelo and "camion" in ia.carro.modelo.resource_path:
				n += 1
		print("transito: %d activos, %d camiones" % [total, n])
	var mm := get_parent().get_node_or_null("Minimapa")
	if mm:
		print("minimapa: ", mm.estadisticas())
	get_tree().quit()
