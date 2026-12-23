extends Node
## Prueba de la búsqueda con el juego corriendo (la crea busqueda.gd):
##   godot res://escenas/Mundo.tscn -- --busqueda-prueba=/ruta/b.png [--modo=a_pie] [--estrellas=3] [--seg=40]
## Modos:
##  a_pie    estrellas forzadas con el jugador a pie: las patrullas llegan, se
##           paran junto a él y lo agarran (multa, banqueta). Fotos *_aerea_N,
##           *_suelo, *_atrapado.
##  manejar  se sube a un carro estacionado, avanza unos segundos y se detiene:
##           las patrullas lo persiguen/embisten y lo agarran parado. Fotos
##           *_aerea_N, *_manejando, *_atrapado.
##  escape   estrellas sin patrullas: nadie lo ve, parpadean y bajan (foto *_parpadeo).
##  medir    --seg s a pie sin estrellas y luego --seg s con --estrellas: compara
##           el tiempo de física del cuadro (y el costo del script) sin y con patrullas.
##  eventos  atropella a un peatón, choca un carro del tránsito y una patrulla;
##           revisa que cada cosa sume calor.
## Imprime cada segundo estrellas, patrullas, quién lo ve y el costo (µs) del
## script de búsqueda y del cuadro de física. El dinero se regresa al final.

var _ruta := "/tmp/busqueda.png"
var _modo := "a_pie"
var _estrellas := 3
var _seg := 40.0
var _b: Busqueda
var _jugador: Jugador
var _ciudad: Ciudad
var _cam: Camera3D
var _dinero0 := 0
var _fis_ms := 0.0
var _fis_n := 0
var _costos := PackedFloat32Array()
var _fisicas := PackedFloat32Array()


func _ready() -> void:
	_b = get_parent()
	_jugador = _b.get_parent().get_node("Jugador")
	_ciudad = _b.get_parent().get_node("Ciudad")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--busqueda-prueba="):
			_ruta = a.trim_prefix("--busqueda-prueba=")
		elif a.begins_with("--modo="):
			_modo = a.trim_prefix("--modo=")
		elif a.begins_with("--estrellas="):
			_estrellas = int(a.trim_prefix("--estrellas="))
		elif a.begins_with("--seg="):
			_seg = float(a.trim_prefix("--seg="))
	_dinero0 = Progreso.valor("dinero")
	_b.atrapado.connect(func(m: int): print("ATRAPADO: multa $%d, jugador en %s, dinero %d" % [m, _jugador.global_position, Progreso.valor("dinero")]))
	_b.estrellas_cambiaron.connect(func(n: int): print("  estrellas -> %d (calor %.1f)" % [n, _b.calor]))
	_correr.call_deferred()


var _apagadas := false


func _process(_d: float) -> void:
	if _apagadas:
		_b._ui.poner(_b.estrellas, true, false, "")


func _physics_process(_d: float) -> void:
	_fis_ms += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	_fis_n += 1


func _foto(sufijo: String) -> void:
	await RenderingServer.frame_post_draw
	var r := _ruta.get_basename() + "_" + sufijo + ".png"
	get_viewport().get_texture().get_image().save_png(r)
	print("foto: ", r)


func _accion(nombre: String, presionada: bool) -> void:
	if presionada:
		Input.action_press(nombre)
	else:
		Input.action_release(nombre)


func _esperar(seg: float) -> void:
	await get_tree().create_timer(seg).timeout


func _informe(t: float) -> void:
	var e := _b.estadisticas()
	var dist := []
	for p in _b.patrullas():
		dist.append("%.0fm%s%s(v%.0f/%.0f a%.1f %s%.0f° r%d/%d rev%d)" % [p.carro.global_position.distance_to(_objetivo()), "*" if p.ve else "",
			"R" if p.retirada >= 0.0 else "", p.carro.velocidad_kmh, p.v_obj * 3.6, p.carro.acelerador, "D" if p.directo else "C",
			rad_to_deg(p.alfa), p.i, p.ruta.size(), p.reversas])
	var fis := _fis_ms / maxf(_fis_n, 1)
	print("t=%.0f estrellas=%d calor=%.1f patrullas=%d %s sin_ver=%.1f atrapando=%.1f | busqueda=%.0f µs grafo=%d µs (%d nodos) fisica=%.2f ms fps=%d" % [
		t, e.estrellas, e.calor, e.patrullas, dist, e.sin_ver, e.atrapando, e.costo_us, e.grafo_us, e.nodos, fis,
		Engine.get_frames_per_second()])
	if e.patrullas > 0:
		_costos.append(e.costo_us)
		_fisicas.append(fis)
	_fis_ms = 0.0
	_fis_n = 0


func _objetivo() -> Vector3:
	return _jugador.carro.global_position if _jugador.carro else _jugador.global_position


func _resumen() -> void:
	var c := 0.0
	var f := 0.0
	for x in _costos:
		c += x
	for x in _fisicas:
		f += x
	var n := maxf(_costos.size(), 1)
	print("RESUMEN con patrullas: busqueda=%.0f µs/cuadro de física, fisica_cuadro=%.2f ms, eventos=%s" % [c / n, f / n, _b.eventos])


func _terminar() -> void:
	_resumen()
	# el dinero de la prueba no cuenta
	Progreso.valores["dinero"] = _dinero0
	Progreso._guardar()
	get_tree().quit()


## Cámara alta detrás del objetivo para ver a las patrullas llegar.
func _aerea(altura := 55.0, atras := 45.0) -> void:
	if _cam == null:
		_cam = Camera3D.new()
		_cam.far = 900
		add_child(_cam)
	var o := _objetivo()
	var cam_viva := get_viewport().get_camera_3d()
	var fwd := Vector3.FORWARD
	if cam_viva and cam_viva != _cam:
		fwd = (-cam_viva.global_basis.z).slide(Vector3.UP).normalized()
	_cam.global_position = o - fwd * atras + Vector3.UP * altura
	_cam.look_at(o + fwd * 20.0)
	_cam.make_current()


## Cámara detrás del jugador (a `altura`, `atras` m) mirando a la patrulla más cercana.
func _hacia_patrulla(altura: float, atras: float) -> void:
	var o := _objetivo()
	var mejor: Vector3 = o + Vector3.FORWARD * 10.0
	var md := INF
	for p in _b.patrullas():
		var d := p.carro.global_position.distance_to(o)
		if d < md:
			md = d
			mejor = p.carro.global_position
	if _cam == null:
		_cam = Camera3D.new()
		_cam.far = 900
		add_child(_cam)
	var dir := (mejor - o).slide(Vector3.UP).normalized()
	_cam.global_position = o - dir * atras + Vector3.UP * altura
	_cam.look_at(mejor.lerp(o, 0.3) + Vector3.UP * 0.8)
	_cam.make_current()


## Foto desde arriba de la patrulla que lleva más tiempo sin acercarse.
func _foto_atorada() -> void:
	var peor: Busqueda.Patrulla = null
	for p in _b.patrullas():
		if peor == null or p.sin_avance > peor.sin_avance:
			peor = p
	if peor == null:
		return
	if _cam == null:
		_cam = Camera3D.new()
		_cam.far = 900
		add_child(_cam)
	var c := peor.carro.global_position
	var o := _objetivo()
	var dir := (o - c).slide(Vector3.UP).normalized()
	_cam.global_position = c - dir * 12.0 + Vector3.UP * 22.0
	_cam.look_at(c + dir * 10.0)
	_cam.make_current()
	print("atorada: %s ruta=%s yo=%s sin_avance=%.1f" % [_b._ciudad.a_real(c), peor.ruta, _b._ciudad.a_real(o), peor.sin_avance])
	await _foto("atorada")
	_camara_jugador()


func _camara_jugador() -> void:
	if _jugador.carro and _jugador.carro.camara():
		_jugador.carro.camara().make_current()
	else:
		(_jugador.get_node("PivoteCamara/Inclinacion/Brazo/Camara") as Camera3D).make_current()


## Carro estacionado con la calle libre enfrente (como prueba_manejo).
func _carro_libre(largo: float) -> Carro:
	var lista := get_tree().get_nodes_in_group("vehiculos")
	lista.sort_custom(func(a, b): return a.global_position.distance_to(_jugador.global_position) < b.global_position.distance_to(_jugador.global_position))
	for c: Carro in lista:
		if not c.visible or c.get_parent() == _b:
			continue
		var ini := c.global_position + Vector3.UP * 0.7
		var rayo := PhysicsRayQueryParameters3D.create(ini, ini - c.global_basis.z * largo)
		rayo.exclude = [c.get_rid()]
		if c.get_world_3d().direct_space_state.intersect_ray(rayo).is_empty():
			return c
	return null


func _correr() -> void:
	await _esperar(2.5)
	print("busqueda prueba: modo=%s estrellas=%d dinero=%d jugador=%s" % [_modo, _estrellas, _dinero0, _jugador.global_position])
	match _modo:
		"manejar":
			await _manejar()
		"escape":
			await _escape()
		"eventos":
			await _eventos()
		"medir":
			await _medir()
		_:
			await _a_pie()
	_terminar()


func _a_pie() -> void:
	var inicio := _jugador.global_position
	_b.forzar_estrellas(_estrellas)
	var t := 0.0
	var fotos := 0
	var suelo := false
	while t < _seg:
		await _esperar(1.0)
		t += 1.0
		_informe(t)
		if int(t) % 5 == 0 and fotos < 4:
			_aerea()
			await _foto("aerea_%d" % fotos)
			fotos += 1
			_camara_jugador()
		var cerca := INF
		for p in _b.patrullas():
			cerca = minf(cerca, p.carro.global_position.distance_to(_jugador.global_position))
		if not suelo and cerca < 25.0:
			suelo = true
			_hacia_patrulla(2.2, 5.0)
			await _foto("suelo")
			_hacia_patrulla(22.0, 18.0)
			await _foto("cerca")
			_camara_jugador()
		if _b.eventos.has("atrapado"):
			await _esperar(0.5)
			_camara_jugador()
			await _foto("atrapado")
			print("a_pie: agarrado a los %.0f s; se movió %.1f m (%s -> %s); estrellas=%d; dinero %d -> %d" % [
				t, inicio.distance_to(_jugador.global_position), inicio, _jugador.global_position, _b.estrellas,
				_dinero0, Progreso.valor("dinero")])
			return
	print("a_pie: NO lo agarraron en %.0f s" % _seg)


func _manejar() -> void:
	var carro := _carro_libre(45.0)
	if carro == null:
		print("manejar: no hay carro con calle libre")
		return
	carro.subir(_jugador)
	_b.forzar_estrellas(_estrellas)
	var t := 0.0
	var fotos := 0
	var foto_manejo := false
	while t < _seg:
		await get_tree().physics_frame
		var dt := get_physics_process_delta_time()
		var antes := t
		t += dt
		# avanza ~6 s (máx 45 km/h) y luego se queda parado
		# (con conductor el carro lee el Input)
		var acelerar := t < 6.0 and carro.velocidad_kmh < 45.0
		var frenar := t >= 6.0 and carro.velocidad_kmh > 1.0
		_accion("mover_adelante", acelerar)
		_accion("mover_atras", frenar)
		if floor(t) != floor(antes):
			_informe(t)
			if int(t) % 4 == 0 and fotos < 5:
				_hacia_patrulla(45.0, 30.0)
				await _foto("aerea_%d" % fotos)
				fotos += 1
				_camara_jugador()
			if int(t) == 25:
				await _foto_atorada()
		var cerca := INF
		for p in _b.patrullas():
			cerca = minf(cerca, p.carro.global_position.distance_to(carro.global_position))
		if not foto_manejo and cerca < 20.0:
			foto_manejo = true
			await _foto("manejando")
			_hacia_patrulla(15.0, 14.0)
			await _foto("cerca")
			_camara_jugador()
		if _b.eventos.has("atrapado"):
			await _esperar(0.6)
			_camara_jugador()
			await _foto("atrapado")
			print("manejar: agarrado a los %.0f s; a pie=%s en %s; dinero %d -> %d" % [t, _jugador.carro == null,
				_jugador.global_position, _dinero0, Progreso.valor("dinero")])
			return
	print("manejar: NO lo agarraron en %.0f s" % _seg)


func _escape() -> void:
	_b.config = _b.config.duplicate()
	_b.config.max_patrullas = 0
	_b.forzar_estrellas(_estrellas)
	var t := 0.0
	var foto_on := false
	var foto_off := false
	while t < _seg and _b.estrellas > 0:
		await get_tree().physics_frame
		var antes := t
		t += get_physics_process_delta_time()
		if floor(t) != floor(antes):
			_informe(t)
		if not foto_on and _b._ui.parpadeo and _b._ui._encendidas:
			foto_on = true
			await _foto("parpadeo_on")
		if not foto_off and foto_on:
			# a pocos FPS el parpadeo cambia varias veces entre cuadro y cuadro:
			# se fija la fase apagada justo antes de dibujar (_process va después de la física)
			foto_off = true
			_apagadas = true
			await _foto("parpadeo_off")
			_apagadas = false
	print("escape: estrellas=%d a los %.1f s" % [_b.estrellas, t])


func _eventos() -> void:
	var peat: Node = _b.get_parent().get_node("Peatones")
	var carro := _carro_libre(40.0)
	if carro == null:
		print("eventos: no hay carro con calle libre")
		return
	carro.subir(_jugador)
	await _esperar(0.5)
	var base := carro.global_transform
	# 1) atropello: un peatón justo enfrente a ~36 km/h
	var fwd := (-carro.global_basis.z).slide(Vector3.UP).normalized()
	var cuadro: Vector2i = _ciudad.cuadros_actuales().keys()[0]
	carro.linear_velocity = fwd * 10.0
	await get_tree().physics_frame
	var pos := carro.global_position + fwd * (carro.mitad.z + 1.5)
	pos.y = _ciudad.altura_escena(pos) + 0.15
	peat.personas.append({"cuadro": cuadro, "pos": pos, "fin": pos - fwd * 40.0, "inicio": pos, "fase": 0.0,
		"piel": Color(0.75, 0.55, 0.4), "pelo": Color(0.1, 0.07, 0.05), "vel": 0.0, "objetivo": 0.0, "respira": 0.0, "ritmo": 1.0})
	await _esperar(0.3)
	_aerea(14.0, 10.0)
	await _foto("atropello")
	_camara_jugador()
	_accion("mover_atras", true)
	await _esperar(1.0)
	_accion("mover_atras", false)
	print("eventos: atropello=%d estrellas=%d calor=%.1f" % [_b.eventos.get("atropello", 0), _b.estrellas, _b.calor])
	# 2) choque contra un carro del tránsito (con física) puesto enfrente, a ~45 km/h
	var tr: Transito = _b.get_parent().get_node("Transito")
	var otro: Carro = null
	for _k in 20:
		for ia in tr.activos():
			if ia.fisica:
				otro = ia.carro
				break
		if otro:
			break
		await _esperar(0.5)
	if otro:
		await _chocar_contra(carro, otro, base, 12.5, "choque_transito")
		otro.global_position = base.origin + Vector3(0, -5000, 0)   # que no estorbe (el tránsito lo recicla)
	else:
		print("eventos: no hubo carro de tránsito con física")
	# 3) chocar una patrulla (puesta enfrente) a ~30 km/h
	_b.forzar_estrellas(1)
	var t := 0.0
	while _b.patrullas().is_empty() and t < 10.0:
		await _esperar(0.5)
		t += 0.5
	if _b.patrullas().is_empty():
		print("eventos: no apareció patrulla")
		return
	await _chocar_contra(carro, _b.patrullas()[0].carro, base, 8.5, "choque_patrulla")
	# 4) que una patrulla te embista a ti (parado) NO debe contar
	var calor0 := _b.calor
	var n0: int = _b.eventos.get("choque_patrulla", 0)
	_mover(carro, base)
	carro.linear_velocity = Vector3.ZERO
	var pat: Carro = _b.patrullas()[0].carro
	_mover(pat, Transform3D(Basis.looking_at(-fwd, Vector3.UP), _sobre_piso(base.origin + fwd * 12.0, 0.2)))
	pat.linear_velocity = -fwd * 9.0
	await _esperar(1.5)
	print("eventos: te embiste la patrulla: choque_patrulla %d -> %d (debe quedar igual), calor %.1f -> %.1f" % [
		n0, _b.eventos.get("choque_patrulla", 0), calor0, _b.calor])


## Mueve un carro que ya anda en el mundo (con solo el nodo a veces no se deja; ver carreras.gd).
func _mover(c: Carro, t: Transform3D) -> void:
	c.global_transform = t
	PhysicsServer3D.body_set_state(c.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, t)
	c.linear_velocity = Vector3.ZERO
	c.angular_velocity = Vector3.ZERO


## Punto de la escena puesto a `alto` m sobre el terreno (relieve) más 0.1 de la calle.
func _sobre_piso(p: Vector3, alto: float) -> Vector3:
	return Vector3(p.x, _ciudad.altura_escena(p) + 0.1 + alto, p.z)


## Pone a `otro` parado 12 m enfrente del lugar `base` y le echa el carro del jugador encima.
func _chocar_contra(carro: Carro, otro: Carro, base: Transform3D, vel: float, evento: String) -> void:
	var fwd := (-base.basis.z).slide(Vector3.UP).normalized()
	var calor0 := _b.calor
	var n0: int = _b.eventos.get(evento, 0)
	_mover(otro, Transform3D(base.basis, _sobre_piso(base.origin + fwd * 12.0, 0.2)))
	otro.linear_velocity = Vector3.ZERO
	_mover(carro, Transform3D(base.basis, _sobre_piso(base.origin, 0.2)))
	carro.angular_velocity = Vector3.ZERO
	await get_tree().physics_frame
	carro.linear_velocity = fwd * vel
	await _esperar(0.9)
	_aerea(12.0, 9.0)
	await _foto(evento)
	_camara_jugador()
	print("eventos: %s %d -> %d, calor %.1f -> %.1f, estrellas=%d" % [evento, n0, _b.eventos.get(evento, 0), calor0, _b.calor, _b.estrellas])


func _medir() -> void:
	for n: int in [0, _estrellas]:
		_b.forzar_estrellas(n)
		await _esperar(4.0)   # que aparezcan / se acomoden
		_fis_ms = 0.0
		_fis_n = 0
		var costo := 0.0
		var k := 0
		var t := 0.0
		while t < _seg:
			await get_tree().physics_frame
			t += get_physics_process_delta_time()
			costo += _b.costo_us
			k += 1
		print("medir: estrellas=%d patrullas=%d fisica_cuadro=%.2f ms busqueda=%.0f µs fps=%d" % [n, _b.patrullas().size(),
			_fis_ms / maxf(_fis_n, 1), costo / maxf(k, 1), Engine.get_frames_per_second()])
