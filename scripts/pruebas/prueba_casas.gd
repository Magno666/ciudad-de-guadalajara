extends Node
## Prueba de las casas realistas (docs/casas.md) con el juego corriendo: en cada
## toma fotografía y mide ANTES (detalles apagados y shader como antes) y DESPUÉS
## (DetallesCasas + desgaste del shader): draw calls, primitivas, ms por cuadro
## (promedio de ~2 s) e instancias de detalles. La crea DetallesCasas con
##   … res://escenas/Mundo.tscn -- --casas-prueba=/tmp/salida/casas [--casas-tomas=res://ruta.json]
##   [--solo=centro,oblatos] --hora=12 --clima=soleado
## Tomas: [["nombre", [x, alto sobre el piso, z], [x, alto, z]], …] en coordenadas REALES.

const TOMAS := [
	["centro_madero", [141, 1.7, 354], [52, 5, 357]],
	["centro_juarez", [513, 1.7, 165], [381, 6, 170]],
	["centro_aerea", [230, 45, 470], [100, 0, 300]],
	["americana_calle", [-2103, 1.7, 936], [-2241, 5, 938]],
	["oblatos_calle", [6145, 1.7, -1629], [6101, 4, -1497]],
	["oblatos_aerea", [6260, 38, -1720], [6110, 0, -1520]],
	["sanandres_calle", [5910, 1.7, 1957], [5752, 4, 1935]],
	["chapalita_calle", [-5401, 1.7, 1654], [-5495, 4, 1728]],
	["chapalita_aerea", [-5290, 40, 1590], [-5450, 0, 1720]],
]

var detalles: DetallesCasas
var carpeta := ""
var solo := PackedStringArray()
var tomas: Array = TOMAS
var _mat_ciudad: ShaderMaterial


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--casas-prueba="):
			carpeta = a.trim_prefix("--casas-prueba=")
		elif a.begins_with("--solo="):
			solo = a.trim_prefix("--solo=").split(",")
		elif a.begins_with("--casas-tomas="):
			var lista: Variant = JSON.parse_string(FileAccess.get_file_as_string(a.trim_prefix("--casas-tomas=")))
			if lista is Array:
				tomas = lista
	DirAccess.make_dir_recursive_absolute(carpeta)
	_mat_ciudad = load("res://recursos/mat_ciudad.tres")
	var raiz := get_tree().current_scene
	for n in ["Streaming", "Peatones", "Transito"]:
		var nodo := raiz.get_node_or_null(n)
		if nodo:
			nodo.queue_free()
	_correr.call_deferred()


## 0 = antes (todo apagado), 1 = solo el shader, 2 = shader + detalles,
## 3 = lo mismo partido en sectores (descarte por frustum).
func _modo(m: int) -> void:
	detalles.activo = m >= 2
	detalles.sectores = m == 3
	_mat_ciudad.set_shader_parameter("casas_realistas", m >= 1)


func _correr() -> void:
	var raiz := get_tree().current_scene
	var ciudad: Ciudad = raiz.get_node("Ciudad")
	var silueta: Node = raiz.get_node_or_null("Silueta")
	var jugador := ciudad.objetivo
	var cam := Camera3D.new()
	cam.near = 0.2
	cam.far = 6000.0
	raiz.add_child(cam)
	var resumen := []
	for t: Array in tomas:
		var nombre := str(t[0])
		if not solo.is_empty() and not Array(solo).any(func(s: String) -> bool: return nombre.begins_with(s)):
			continue
		var pc := Vector3(t[1][0], t[1][1], t[1][2])
		var mira := Vector3(t[2][0], t[2][1], t[2][2])
		jugador.global_position = ciudad.a_escena(Vector3(pc.x, Relieve.altura(pc.x, pc.z) + 1.0, pc.z))
		jugador.set("velocity", Vector3.ZERO)
		await _esperar(ciudad, silueta)
		var piso_c := Relieve.altura(pc.x, pc.z)
		var piso_m := Relieve.altura(mira.x, mira.z)
		cam.global_position = ciudad.a_escena(Vector3(pc.x, piso_c + pc.y, pc.z))
		cam.look_at(ciudad.a_escena(Vector3(mira.x, piso_m + mira.y, mira.z)))
		cam.current = true
		jugador.global_position = ciudad.a_escena(Vector3(pc.x, piso_c + 0.5, pc.z)) + cam.global_basis.z * 3.0
		for modo: int in [0, 1, 2, 3]:
			var despues := modo >= 2
			_modo(modo)
			for i in 15:
				await get_tree().process_frame
			var t_esp := Time.get_ticks_msec()
			while detalles.pendientes() > 0 and Time.get_ticks_msec() - t_esp < 15000:
				await get_tree().process_frame
			for i in 5:
				await get_tree().process_frame
			var m := await _medir()
			await RenderingServer.frame_post_draw
			var etiqueta: String = ["antes", "shader", "despues", "sectores"][modo]
			var ruta := carpeta.path_join("casas_%s_%s.png" % [nombre, etiqueta])
			get_viewport().get_texture().get_image().save_png(ruta)
			m["toma"] = nombre
			m["modo"] = etiqueta
			m["instancias"] = detalles.instancias_total if despues else 0
			m["por_tipo"] = detalles.instancias.duplicate() if despues else {}
			m["ms_rearmar"] = detalles.ms_rearmar
			resumen.append(m)
			print("casas: %s %s | draw_calls=%d primitivas=%d objetos=%d | ms=%.2f (p90 %.2f) fps=%.1f | instancias=%d | %s" % [
				nombre, etiqueta, m["draw_calls"], m["primitivas"], m["objetos"], m["ms"], m["ms_p90"], m["fps"],
				m["instancias"], ruta])
	var calc := detalles.ms_calculo_total / maxf(1.0, detalles.cuadros_calculados)
	print("casas: cálculo en hilo %.1f ms por cuadro (%d cuadros); rearmado %.2f ms" % [calc, detalles.cuadros_calculados, detalles.ms_rearmar])
	var f := FileAccess.open(carpeta.path_join("metricas_casas.json"), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"tomas": resumen, "ms_calculo_por_cuadro": calc,
			"cuadros": detalles.cuadros_calculados, "gpu": RenderingServer.get_video_adapter_name()}, "\t"))
		f.close()
	_modo(2)
	print("casas: listo")
	print("PRUEBA FIN")
	get_tree().quit()


## ~2 s de cuadros: ms promedio y p90; draw calls y primitivas del último.
func _medir() -> Dictionary:
	var tiempos := PackedFloat64Array()
	var t_prev := Time.get_ticks_usec()
	var t_ini := t_prev
	while Time.get_ticks_usec() - t_ini < 2000000 and tiempos.size() < 240:
		await get_tree().process_frame
		var ahora := Time.get_ticks_usec()
		tiempos.append((ahora - t_prev) / 1000.0)
		t_prev = ahora
	var orden := tiempos.duplicate()
	orden.sort()
	var suma := 0.0
	for x in tiempos:
		suma += x
	var ms := suma / maxf(1.0, tiempos.size())
	return {
		"ms": ms, "ms_p90": orden[int(orden.size() * 0.9)] if orden.size() > 0 else 0.0, "fps": 1000.0 / maxf(ms, 0.001),
		"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"primitivas": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		"objetos": int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
	}


func _esperar(ciudad: Ciudad, silueta: Node) -> void:
	var t0 := Time.get_ticks_msec()
	var quietos := 0
	while Time.get_ticks_msec() - t0 < 90000:
		await get_tree().process_frame
		ciudad.objetivo.set("velocity", Vector3.ZERO)
		var pend := ciudad.cuadros_pendientes() + detalles.pendientes()
		if silueta and silueta.has_method("pendientes"):
			pend += int(silueta.call("pendientes"))
		quietos = quietos + 1 if pend == 0 else 0
		if quietos > 30 and Time.get_ticks_msec() - t0 > 2500:
			return
