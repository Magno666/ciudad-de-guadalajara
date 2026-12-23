extends Node
## Prueba de los peatones cercanos realistas (scripts/npc/peatones_realistas.gd)
## con el juego corriendo. La agrega mundo.gd con:
##   godot res://escenas/Mundo.tscn -- --peatones-realistas-prueba=/carpeta \
##       [--peatones=60] [--peatones-realistas=20] [--mover_jugador_r=-90,175] [--medir_s=6]
## 1. Espera la carga, mueve al jugador a una calle con banquetas y espera gente.
## 2. Fotos: calle con gente (calle.png), de cerca a 3 realistas (cerca_N.png),
##    jugador de frente y de espaldas (jugador_frente/espalda.png), uno
##    atropellado en el piso (caido.png) y gente huyendo en pánico (panico.png).
## 3. Mide con la misma cámara: ms por cuadro, ms de proceso, draw calls y
##    primitivas con los N realistas y con 0 (todos de piezas). Imprime
##    "REALISTAS …" para comparar.

var _dir := ""
var _medir_s := 6.0
var _mover := Vector2(-90, 175)
var _ciudad: Ciudad
var _peat: Node
var _jug: Jugador
var _cam: Camera3D


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--peatones-realistas-prueba="):
			_dir = a.trim_prefix("--peatones-realistas-prueba=")
		elif a.begins_with("--medir_s="):
			_medir_s = float(a.trim_prefix("--medir_s="))
		elif a.begins_with("--mover_jugador_r="):
			var m := a.trim_prefix("--mover_jugador_r=").split_floats(",")
			_mover = Vector2(m[0], m[1])
	DirAccess.make_dir_recursive_absolute(_dir)
	var raiz := get_tree().current_scene
	_ciudad = raiz.get_node("Ciudad")
	_peat = raiz.get_node("Peatones")
	_jug = raiz.get_node("Jugador")
	_correr.call_deferred()


func _esperar(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _esperar_carga() -> void:
	var listo := 0
	var desde := Time.get_ticks_msec()
	while listo < 3 and Time.get_ticks_msec() - desde < 120000:
		await _esperar(0.25)
		listo = listo + 1 if _ciudad.cuadros_pendientes() == 0 and Time.get_ticks_msec() - desde > 1500 else 0


func _foto(nombre: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var ruta := _dir.path_join(nombre + ".png")
	get_viewport().get_texture().get_image().save_png(ruta)
	print("REALISTAS foto: ", ruta)


func _correr() -> void:
	await _esperar_carga()
	_jug.global_position += Vector3(_mover.x, 0.0, _mover.y)
	_jug.global_position.y = _ciudad.altura_escena(_jug.global_position) + 1.0
	await _esperar_carga()
	var t0 := Time.get_ticks_msec()
	while _peat.personas.size() < _peat.config.cantidad and Time.get_ticks_msec() - t0 < 20000:
		await _esperar(0.5)
	await _esperar(3.0)
	var r: PeatonesRealistas = _peat.realistas
	print("REALISTAS personas=%d realistas=%d creados=%d" % [_peat.personas.size(), r.activos() if r else 0, r.creados if r else 0])
	_cam = Camera3D.new()
	_cam.near = 0.1
	_cam.far = 1500.0
	get_tree().current_scene.add_child(_cam)
	_cam.current = true
	# --- calle con gente: a 1.6 m, viendo al grupo más denso
	var centro := _grupo()
	var lado := (_jug.global_position - centro).slide(Vector3.UP)
	lado = lado.normalized() if lado.length() > 0.5 else Vector3.BACK
	_cam.global_position = centro + lado * 9.0 + Vector3.UP * 1.7
	_cam.look_at(centro + Vector3.UP * 1.0)
	await _esperar(0.6)
	await _foto("calle")
	# --- medición con N realistas y con 0, misma cámara: desde arriba, para
	# que se vean todos los que están a menos de radio_entrar
	if r:
		_cam.global_position = _jug.global_position + Vector3(0, 16, 22)
		_cam.look_at(_jug.global_position)
		await _esperar(1.0)
		await _foto("vista_realistas")
		var anim := await _medir_anim(r, 90)
		print("REALISTAS anim: %d realistas, %.0f us/cuadro de CPU (Personaje._process + AnimationTree), %.0f us c/u; LOD %s" % [
			r.activos(), anim[0], anim[0] / maxf(r.activos(), 1), anim[1]])
		var con := await _muestra()
		var n := r.activos()
		var cuantos := r.config.cuantos
		r.config.cuantos = 0
		r.soltar_todos()
		await _esperar(0.5)
		var sin := await _muestra()
		await _foto("calle_piezas")
		r.config.cuantos = cuantos
		print("REALISTAS medir con %d realistas: %.2f ms/cuadro (p95 %.2f), proceso %.2f ms, peatones _process %.0f us, sincronizar %.0f us, draw calls %.0f, primitivas %.0fk" % [
			n, con[0], con[1], con[2], con[5], r.costo_us, con[3], con[4] / 1000.0])
		print("REALISTAS medir con 0 realistas:  %.2f ms/cuadro (p95 %.2f), proceso %.2f ms, peatones _process %.0f us, draw calls %.0f, primitivas %.0fk" % [
			sin[0], sin[1], sin[2], sin[5], sin[3], sin[4] / 1000.0])
		await _esperar(1.0)
	# --- de cerca
	var cerca := _realistas_cerca(3)
	for i in cerca.size():
		var p: Dictionary = cerca[i]
		for k in 3:  # sigue al que camina unos cuadros
			var pos: Vector3 = p.pos
			var giro := 0.0
			var ri: int = p.get("real", -1)
			if r and ri >= 0 and ri < r._slots.size():
				giro = float(r._slots[ri].giro)
			var frente := Vector3(sin(giro), 0, cos(giro))
			_cam.global_position = pos + frente * 2.3 + Vector3.UP * 1.55 + frente.cross(Vector3.UP) * 0.5
			_cam.look_at(pos + Vector3.UP * 1.25)
			await get_tree().process_frame
		await _foto("cerca_%d" % (i + 1))
	# --- jugador de frente y de espaldas
	var modelo: Node3D = _jug.get_node("Modelo")
	var adelante := -modelo.global_basis.z.slide(Vector3.UP).normalized()
	for vista in [["jugador_frente", 1.0], ["jugador_espalda", -1.0]]:
		_cam.global_position = _jug.global_position + adelante * 2.6 * vista[1] + Vector3.UP * 0.7 + adelante.cross(Vector3.UP) * 0.6
		_cam.look_at(_jug.global_position + Vector3.UP * 0.15)
		await _esperar(0.3)
		await _foto(vista[0])
	# --- atropello (como lo hace un carro: peatones._caer vía golpear) y pánico
	cerca = _realistas_cerca(1)
	if not cerca.is_empty():
		var p: Dictionary = cerca[0]
		var d := (_cam.global_position - (p.pos as Vector3)).slide(Vector3.UP).normalized().cross(Vector3.UP)
		_peat.golpear(p, d, 0.0, true, 6.0)
		_cam.global_position = (p.pos as Vector3) + d.cross(Vector3.UP) * 3.5 + Vector3.UP * 1.8 + d * 1.0
		_cam.look_at((p.pos as Vector3) + d * 0.8 + Vector3.UP * 0.4)
		await _esperar(1.2)
		await _foto("caido")
		var n_s: int = _peat.asustar(p.pos, 25.0, 4.0, 4.5)
		_cam.global_position = centro + lado * 9.0 + Vector3.UP * 1.7
		_cam.look_at(centro + Vector3.UP * 1.0)
		await _esperar(0.9)
		await _foto("panico")
		print("REALISTAS susto a %d; caídas %d" % [n_s, _peat.caidas])
	print("REALISTAS fin: realistas=%d creados=%d" % [r.activos() if r else 0, r.creados if r else 0])
	get_tree().quit()


## Centro del grupo de peatones más denso (a menos de 6 m).
func _grupo() -> Vector3:
	var mejor: Vector3 = _jug.global_position
	var mas := -1
	for p: Dictionary in _peat.personas:
		var c := 0
		for q: Dictionary in _peat.personas:
			if (p.pos as Vector3).distance_to(q.pos) < 6.0:
				c += 1
		if c > mas:
			mas = c
			mejor = p.pos
	return mejor


func _realistas_cerca(n: int) -> Array:
	var lista: Array = []
	for p: Dictionary in _peat.personas:
		if p.has("real") and p.get("caido", -1.0) < 0.0:
			lista.append(p)
	var ojo := _cam.global_position
	lista.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return (a.pos as Vector3).distance_squared_to(ojo) < (b.pos as Vector3).distance_squared_to(ojo))
	return lista.slice(0, n)


## CPU de los realistas: como PruebaPersonajes._muestra (árboles en process
## manual, cronometrando _process + advance). [µs por cuadro, {lod: cuántos}].
func _medir_anim(r: PeatonesRealistas, cuadros: int) -> Array:
	var qs: Array[Personaje] = []
	for s in r._slots:
		qs.append(s.q)
	for q in qs:
		q.set_process(false)
		q.arbol.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var total := 0.0
	var lods := {}
	for k in cuadros:
		await get_tree().process_frame
		var dt := get_process_delta_time()
		var t0 := Time.get_ticks_usec()
		for q in qs:
			if not is_instance_valid(q) or not q.visible:
				continue
			q._process(dt)
			q.arbol.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
			if q.lod_actual() == 1:
				q.arbol.advance(dt)
		total += Time.get_ticks_usec() - t0
	for q in qs:
		q.set_process(true)
		lods[q.lod_actual()] = lods.get(q.lod_actual(), 0) + 1
		q.arbol.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE if q.lod_actual() == 1 else AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	return [total / cuadros, lods]


## [ms por cuadro medio, p95, ms de proceso, draw calls, primitivas, µs de peatones].
func _muestra() -> Array:
	var ms: Array[float] = []
	var proc := 0.0
	var dc := 0.0
	var prim := 0.0
	var peat := 0.0
	var t0 := Time.get_ticks_msec()
	var antes := Time.get_ticks_usec()
	while Time.get_ticks_msec() - t0 < _medir_s * 1000.0:
		await get_tree().process_frame
		var ahora := Time.get_ticks_usec()
		ms.append((ahora - antes) / 1000.0)
		antes = ahora
		proc += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		dc += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		prim += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		peat += _peat.costo_us
	var n := float(ms.size())
	var suma := 0.0
	for x in ms:
		suma += x
	ms.sort()
	return [suma / n, ms[int(n * 0.95)], proc / n, dc / n, prim / n, peat / n]
