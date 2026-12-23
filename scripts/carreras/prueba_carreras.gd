extends Node
## Prueba de las carreras con el juego corriendo (la crea scripts/carreras/carreras.gd):
##   godot res://escenas/Mundo.tscn -- --carrera-prueba=/ruta/carreras.png [--carrera=0] [--sin-cancelar]
## Lleva al jugador en un carro al marcador de la carrera, aprieta la tecla de
## inicio y maneja solo (PilotoCarrera apretando las acciones del Input) por
## todos los puntos de control. Fotos: *_marcador, *_cuenta, *_rivales,
## *_control, *_meta y *_cancelada (vuelve a empezar y se baja del carro).

var _ruta := "/tmp/carreras.png"
var _indice := 0
var _cancelar := true
var _limite := 420.0   ## s de carrera; más es que algo falló
var _deltas := {}      ## lo que la prueba sumó a Progreso (se deshace al final)


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--carrera-prueba="):
			_ruta = a.trim_prefix("--carrera-prueba=")
		elif a.begins_with("--carrera="):
			_indice = int(a.trim_prefix("--carrera="))
		elif a == "--sin-cancelar":
			_cancelar = false
	# la prueba no ensucia el progreso ni los récords de verdad
	get_parent().config = get_parent().config.duplicate()
	get_parent().config.archivo_records = "user://carreras_prueba.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://carreras_prueba.cfg"))
	get_parent()._records = ConfigFile.new()
	Progreso.cambio.connect(func(k: String, _v: int, d: int, _m: String) -> void: _deltas[k] = int(_deltas.get(k, 0)) + d)
	_correr.call_deferred()


func _salir(codigo := 0) -> void:
	var c := ConfigFile.new()
	if c.load(Progreso.RUTA) == OK:
		for k in _deltas:
			c.set_value("progreso", k, int(c.get_value("progreso", k, 0)) - int(_deltas[k]))
		c.save(Progreso.RUTA)
	print("prueba carreras: progreso restaurado (la prueba sumó %s)" % [_deltas])
	get_tree().quit(codigo)


func _foto(sufijo: String) -> void:
	await RenderingServer.frame_post_draw
	var r := _ruta.get_basename() + "_" + sufijo + ".png"
	get_viewport().get_texture().get_image().save_png(r)
	print("foto: ", r)


func _esperar(seg: float) -> void:
	await get_tree().create_timer(seg).timeout


func _accion(nombre: String) -> void:
	for presionada in [true, false]:
		var ev := InputEventAction.new()
		ev.action = nombre
		ev.pressed = presionada
		Input.parse_input_event(ev)
		await get_tree().process_frame


func _correr() -> void:
	var carreras: Carreras = get_parent()
	var ciudad := carreras.ciudad
	var jugador := carreras.jugador
	var cfg := carreras.config
	var r: RutaCarrera = cfg.rutas[_indice]
	print("prueba carreras: %s, %.0f m, %d puntos de control" % [r.nombre, r.largo(), r.controles.size()])
	await _esperar(1.0)
	# al marcador: el jugador junto a la calle y un carro sobre el trazo
	var s0 := 6.0
	var p := r.punto_en(s0)
	var dir := r.direccion_en(s0)
	var pj := p + Vector2(dir.y, -dir.x) * 3.0
	jugador.global_position = ciudad.a_escena(Vector3(pj.x, Relieve.altura(pj.x, pj.y) + 0.5, pj.y))
	ciudad.cargar_ya(jugador.global_position)
	await _esperar(1.5)
	var carro: Carro = Carreras.CARRO.instantiate()
	carro.modelo = load("res://escenas/vehiculos/modelos/taxi.tscn")
	carreras.get_parent().add_child(carro)
	carro.global_transform = RutaCarrera.sobre_piso(p, dir, 0.15, Vector2(ciudad.origen.x, ciudad.origen.z))
	await _esperar(0.5)
	carro.subir(jugador)
	await _esperar(1.5)
	# foto del marcador desde adelante
	var cam := Camera3D.new()
	add_child(cam)
	var q := r.punto_en(40.0)
	var dq := r.direccion_en(40.0)
	cam.global_position = ciudad.a_escena(Vector3(q.x + dq.y * 2.0, Relieve.altura(q.x, q.y) + 3.0, q.y - dq.x * 2.0))
	cam.look_at(ciudad.a_escena(Vector3(r.trazo[0].x, Relieve.altura(r.trazo[0].x, r.trazo[0].y) + 5.0, r.trazo[0].y)))
	cam.make_current()
	await _esperar(0.4)
	print("prueba carreras: al alcance=%s, letrero='%s / %s'" % [carreras._al_alcance, carreras._titulo.text, carreras._info.text])
	await _foto("marcador")
	cam.queue_free()
	carro.camara().make_current()
	await _accion(Carreras.ACCION)
	await _esperar(0.3)
	print("prueba carreras: estado=%s rivales=%d" % [carreras.estado, carreras.pilotos.size()])
	if carreras.estado == Carreras.Estado.LIBRE:
		print("prueba carreras: NO arrancó")
		_salir(1)
		return
	await _esperar(0.5)
	await _foto("cuenta")
	var piloto := PilotoCarrera.new(carro, r, cfg, carreras.s_jugador, 0.15, 1.0)
	piloto.por_input = true
	var foto_rivales := false
	var foto_control := false
	var foto_meta := false
	var parado := 0.0
	# vueltas (para ver a qué velocidad entra a cada una)
	var vueltas: Array[float] = []
	for j in range(1, r.trazo.size() - 1):
		if absf(r.angulo_efectivo(j, cfg.ventana_vuelta)) > deg_to_rad(45.0) and absf(r.angulo_en(j)) > deg_to_rad(20.0):
			vueltas.append(r.acumulado()[j])
	var s_antes := 0.0
	var atorones := 0
	var reloj := 0.0
	var max_v := 0.0
	while carreras.estado != Carreras.Estado.LIBRE:
		await get_tree().physics_frame
		var dt := get_physics_process_delta_time()
		var corriendo := carreras.estado == Carreras.Estado.CORRIENDO
		if not carro.global_position.is_finite():
			print("prueba carreras: ¡posición del carro no finita! %s" % carro.global_position)
			_salir(1)
			return
		piloto.s = carreras.s_jugador
		piloto.paso(dt, Vector2(ciudad.origen.x, ciudad.origen.z), carreras.s_jugador, carro.global_position, corriendo)
		if not corriendo:
			continue
		max_v = maxf(max_v, carro.velocidad_kmh)
		reloj += dt
		if reloj > 3.0:
			reloj = 0.0
			var txt := ""
			for pil in carreras.pilotos:
				txt += " %s s=%.0f v=%.0f %s;" % [pil.nombre, pil.s, pil.carro.velocidad_kmh if pil.fisica else pil._v * 3.6, "fís" if pil.fisica else "riel"]
			print("  t=%.1f s=%.0f/%.0f v=%.0f km/h control=%d lugar=%d fps=%d |%s" % [carreras.tiempo, carreras.s_jugador,
				r.largo(), carro.velocidad_kmh, carreras.control, carreras.lugar, Engine.get_frames_per_second(), txt])
		if not foto_rivales and carreras.tiempo > 5.0:
			foto_rivales = true
			await _foto("rivales")
		if not foto_control and carreras.control < r.controles.size() - 1:
			var cp := r.punto_en(r.controles[carreras.control])
			var real := ciudad.a_real(carro.global_position)
			if Vector2(real.x, real.z).distance_to(cp) < 55.0:
				foto_control = true
				await _foto("control")
		if not foto_meta and carreras.control == r.controles.size() - 1:
			var cpm := r.punto_en(r.controles[carreras.control])
			var realm := ciudad.a_real(carro.global_position)
			if Vector2(realm.x, realm.z).distance_to(cpm) < 60.0:
				foto_meta = true
				await _foto("meta_arco")
		for sv in vueltas:
			if s_antes < sv - 3.0 and carreras.s_jugador >= sv - 3.0:
				print("  vuelta en s=%.0f: entra a %.0f km/h, a %.1f m del eje" % [sv, carro.velocidad_kmh,
					r.proyectar(Vector2(ciudad.a_real(carro.global_position).x, ciudad.a_real(carro.global_position).z)).y])
		s_antes = carreras.s_jugador
		# atorado: fotos desde el carro y desde arriba para ver contra qué
		if absf(carro.velocidad_kmh) < 3.0 and carreras.tiempo > 3.0:
			parado += dt
			if parado > 1.0 and atorones < 2:
				atorones += 1
				print("  ¡atorado! en s=%.0f pos real=%s" % [carreras.s_jugador, ciudad.a_real(carro.global_position)])
				await _foto("atorado%d" % atorones)
				var arriba := Camera3D.new()
				add_child(arriba)
				arriba.global_position = carro.global_position + Vector3(0, 35, 0.01)
				arriba.look_at(carro.global_position)
				arriba.make_current()
				await _foto("atorado%d_arriba" % atorones)
				arriba.queue_free()
				carro.camara().make_current()
		else:
			parado = 0.0
		if carreras.tiempo > _limite:
			print("prueba carreras: se pasó del límite de tiempo")
			break
	piloto.soltar_input()
	print("prueba carreras: terminó en %.2f s, lugar %d, vmax %.0f km/h, rescates %d, origen %s; progreso: dinero=%d seguidores=%d" % [
		carreras.tiempo, carreras.lugar, max_v, piloto.rescates, ciudad.origen, Progreso.valor("dinero"), Progreso.valor("seguidores")])
	await _esperar(0.4)
	await _foto("meta")
	var records := ConfigFile.new()
	records.load(cfg.archivo_records)
	print("prueba carreras: récords %s" % [records.encode_to_text().replace("\n", " ")])
	if not _cancelar:
		_salir()
		return
	# cancelar: volver a empezar y bajarse del carro
	await _esperar(1.0)
	carro.linear_velocity = Vector3.ZERO
	carreras.iniciar(r)
	await _esperar(cfg.cuenta_regresiva * cfg.segundos_por_numero + 1.0)
	await _accion("subir_carro")
	await _esperar(0.5)
	print("prueba carreras: tras bajarse estado=%s jugador.carro=%s" % [carreras.estado, jugador.carro])
	await _foto("cancelada")
	_salir()
