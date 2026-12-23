extends Node
## Prueba de la calidad de vista con el juego corriendo (la agrega vista.gd
## cuando viene --foto_vista). Espera a que terminen de cargar cuadros y silueta,
## toma la foto y escribe mediciones (cuadros, triángulos, memoria, tiempo).
##   godot res://escenas/Mundo.tscn -- --foto_vista=/ruta/foto.png [--vista=alta]
##        [--camara_vista=dx,dy,dz,giro,inclinacion]  (respecto al jugador; grados)
##        [--mover_jugador=dx,dz]  (ya cargado, lo teletransporta: prueba el recentrado)
##        [--opciones]  (abre el menú de opciones antes de la foto)
##        [--cambiar_a=alta]  (ya cargado, cambia la calidad en caliente y vuelve a esperar)
##        [--medir_s=4]  (antes de la foto: ms por frame medio/p95/máx, draw calls y primitivas medias)
##        [--sin_streaming]  (quita la ventanita EN VIVO, que sale sola a los 6 s y dibuja
##                            otro mundo: para comparar mediciones sin ese ruido)
##        [--recorrer=vx,vz]  (con --medir_s: mueve al jugador a esa velocidad en m/s mientras mide,
##                             para ver los tirones al cruzar cuadros: ms máx. de Ciudad._agregar)
##        [--mirar_peatones]  (antes de la foto: cámara a la altura de la calle apuntando al
##                             grupo de peatones más cercano; ver docs/peatones.md)

const ESPERA_MIN_S := 1.5
const ESPERA_MAX_S := 120.0
const ASENTAR_S := 1.0

var ciudad: Ciudad
var silueta: Silueta
var ruta := ""
var t0 := 0


func _ready() -> void:
	t0 = Time.get_ticks_msec()
	if OS.get_cmdline_user_args().has("--sin_streaming"):
		var st := get_tree().current_scene.get_node_or_null("Streaming")
		if st:
			st.queue_free()
	var camara := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--foto_vista="):
			ruta = arg.trim_prefix("--foto_vista=")
		elif arg.begins_with("--camara_vista="):
			camara = arg.trim_prefix("--camara_vista=")
	await get_tree().process_frame
	await _esperar_carga()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--mover_jugador="):
			var m := arg.trim_prefix("--mover_jugador=").split_floats(",")
			var origen_antes := ciudad.origen
			ciudad.objetivo.global_position += Vector3(m[0], 0.0, m[1])
			# con relieve: que caiga parado sobre el terreno del nuevo lugar
			ciudad.objetivo.global_position.y = ciudad.altura_escena(ciudad.objetivo.global_position) + 1.0
			await _esperar_carga()
			print("vista: jugador movido %s; origen %s -> %s" % [m, origen_antes, ciudad.origen])
	if camara != "":
		var v := camara.split_floats(",")
		var cam := Camera3D.new()
		cam.near = 0.1
		get_tree().current_scene.add_child(cam)
		cam.global_position = ciudad.objetivo.global_position + Vector3(v[0], v[1], v[2])
		cam.rotation_degrees = Vector3(v[4], v[3], 0.0)
		cam.current = true
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--cambiar_a="):
			print("vista: cargado con %s en %.1fs (%d cuadros); cambiando en caliente" % [
				(get_parent() as Vista).actual.nombre, (Time.get_ticks_msec() - t0) / 1000.0, ciudad.cuadros_cargados()])
			t0 = Time.get_ticks_msec()
			(get_parent() as Vista).aplicar_preset(arg.trim_prefix("--cambiar_a="))
			await _esperar_carga()
	var carga_s := (Time.get_ticks_msec() - t0) / 1000.0
	if OS.get_cmdline_user_args().has("--opciones"):
		var menu := get_tree().current_scene.get_node_or_null("Opciones")
		if menu:
			menu.call("abrir")
	await get_tree().create_timer(ASENTAR_S, true, false, true).timeout
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--medir_s="):
			await _medir(float(arg.trim_prefix("--medir_s=")))
	if OS.get_cmdline_user_args().has("--mirar_peatones"):
		_mirar_peatones()
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ruta)
	var s := silueta.estadisticas()
	var m := func(mon: Performance.Monitor) -> float: return Performance.get_monitor(mon) / 1048576.0
	print("vista: preset=%s cuadros=%d carga=%.1fs | silueta: bloques %d/%d (detalle %d) visibles %d, tris dibujables %d (total detalle %d, lejano %d) | cuadro dibujado: objetos=%d primitivas=%d draw_calls=%d | RAM estática=%.0f MB, video=%.0f MB, texturas=%.0f MB, buffers=%.0f MB, objetos=%d, RSS=%s" % [
		(get_parent() as Vista).actual.nombre, ciudad.cuadros_cargados(), carga_s,
		s["bloques_cargados"], s["bloques_total"], s["bloques_detalle"], s["bloques_visibles"], s["triangulos_cargados"],
		s["triangulos_total"], s["triangulos_total_lejano"],
		Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		m.call(Performance.MEMORY_STATIC), m.call(Performance.RENDER_VIDEO_MEM_USED),
		m.call(Performance.RENDER_TEXTURE_MEM_USED), m.call(Performance.RENDER_BUFFER_MEM_USED),
		Performance.get_monitor(Performance.OBJECT_COUNT), _rss()])
	get_tree().quit()


## Mide N segundos de frames (con --recorrer, moviendo al jugador).
func _medir(segundos: float) -> void:
	var vel := Vector2.ZERO
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--recorrer="):
			var v := arg.trim_prefix("--recorrer=").split_floats(",")
			vel = Vector2(v[0], v[1])
	ciudad.agregar_ms_max = 0.0
	var ms: Array[float] = []
	var dc := 0.0
	var prims := 0.0
	var antes := Time.get_ticks_usec()
	var fin := antes + int(segundos * 1e6)
	var cuadros_ini := ciudad.cuadros_cargados()
	var agregados := [0]  # arreglo: la lambda captura las variables por copia
	ciudad.cuadro_cargado.connect(func(_k: Vector2i, _n: Node3D) -> void: agregados[0] += 1)
	while Time.get_ticks_usec() < fin:
		await get_tree().process_frame
		var ahora := Time.get_ticks_usec()
		var dt := (ahora - antes) / 1e6
		antes = ahora
		ms.append(dt * 1000.0)
		dc += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		if vel != Vector2.ZERO:
			ciudad.objetivo.global_position += Vector3(vel.x, 0.0, vel.y) * dt
	var n := ms.size()
	var suma := 0.0
	for x in ms:
		suma += x
	var orden := ms.duplicate()
	orden.sort()
	print("medida: frames=%d ms_medio=%.1f ms_p95=%.1f ms_max=%.1f draw_calls=%.0f primitivas=%.0f agregar_ms_max=%.2f cuadros_agregados=%d (antes %d, ahora %d)" % [
		n, suma / n, orden[int(n * 0.95)], orden[n - 1], dc / n, prims / n, ciudad.agregar_ms_max,
		agregados[0], cuadros_ini, ciudad.cuadros_cargados()])


## Espera a que no quede nada pendiente (cuadros ni silueta) por un rato.
func _esperar_carga() -> void:
	var listo := 0
	var desde := Time.get_ticks_msec()
	while true:
		await get_tree().create_timer(0.25).timeout
		var seg := (Time.get_ticks_msec() - desde) / 1000.0
		if seg > ESPERA_MIN_S and ciudad.cuadros_pendientes() == 0 and silueta.pendientes() == 0:
			listo += 1
		else:
			listo = 0
		if listo >= 3 or seg > ESPERA_MAX_S:
			return


func _rss() -> String:
	var f := FileAccess.open("/proc/self/status", FileAccess.READ)
	if f == null:
		return "?"
	while not f.eof_reached():
		var linea := f.get_line()
		if linea.begins_with("VmRSS:"):
			return linea.trim_prefix("VmRSS:").strip_edges()
	return "?"


## Cámara a 1.6 m del piso, a unos metros del peatón con más gente alrededor
## (a menos de 6 m), mirándolo desde el lado del jugador.
func _mirar_peatones() -> void:
	var peatones := get_tree().current_scene.get_node_or_null("Peatones")
	if peatones == null or peatones.personas.is_empty():
		return
	var mejor: Vector3 = peatones.personas[0].pos
	var mas := -1
	for p: Dictionary in peatones.personas:
		var c := 0
		for q: Dictionary in peatones.personas:
			if (p.pos as Vector3).distance_to(q.pos) < 6.0:
				c += 1
		if c > mas:
			mas = c
			mejor = p.pos
	var yo := ciudad.objetivo.global_position
	var lado := (yo - mejor).slide(Vector3.UP)
	lado = lado.normalized() if lado.length() > 0.5 else Vector3.BACK
	var cam := Camera3D.new()
	cam.near = 0.1
	get_tree().current_scene.add_child(cam)
	cam.global_position = mejor + lado * 7.0 + Vector3.UP * 1.6
	cam.look_at(mejor + Vector3.UP * 0.9)
	cam.current = true
	var tipos := {}
	for p: Dictionary in peatones.personas:
		var t: int = p.get("tipo", -1)
		var nombre: String = peatones.config.tipos[t].nombre if t >= 0 else "?"
		tipos[nombre] = tipos.get(nombre, 0) + 1
	print("vista: cámara a peatones (%d a menos de 6 m de %s); tipos: %s" % [mas, mejor, tipos])
