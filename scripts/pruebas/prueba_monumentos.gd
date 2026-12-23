extends Node
## Prueba de los monumentos con el juego corriendo: lleva al jugador a cada toma,
## espera a que carguen cuadros, silueta y monumentos, pone una cámara y toma la
## foto; imprime draw calls / primitivas y el letrero del monumento.
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##     --resolution 1280x720 res://escenas/Mundo.tscn -- --monumentos-prueba=/ruta/carpeta [--solo=catedral]
## --tomas=/ruta/tomas.json cambia TOMAS por otras (mismo formato:
## [["nombre", [x, alto, z], [x, alto, z]], …]) para fotografiar cualquier lugar.
## Coordenadas REALES (origen = Catedral). [nombre, cámara (x, alto sobre el piso, z), mira a (x, alto, z)]

const TOMAS := [
	["catedral_plaza_guadalajara", Vector3(-125, 1.7, -24), Vector3(-30, 24, -31)],
	["catedral_plaza_armas", Vector3(-70, 1.7, 75), Vector3(-15, 22, -30)],
	["catedral_lejos_alcalde_900m", Vector3(-112, 1.8, -900), Vector3(-14, 40, -30)],
	["catedral_lejos_azotea_1500m", Vector3(-1450, 35, 300), Vector3(-14, 30, -30)],
	["catedral_lejos_aerea_1800m", Vector3(-1300, 90, 1250), Vector3(-14, 25, -30)],
	["rotonda", Vector3(-12, 1.7, -60), Vector3(-11, 8, -101)],
	["palacio", Vector3(-25, 1.7, 50), Vector3(48, 10, 68)],
	["kiosco", Vector3(-20, 1.7, 80), Vector3(-1, 5, 69)],
	["degollado", Vector3(115, 1.7, -22), Vector3(215, 12, -20)],
	["quetzalcoatl", Vector3(626, 1.7, 45), Vector3(626, 11, -13)],
	["cabanas", Vector3(845, 1.7, 2), Vector3(930, 14, -4)],
	["mercado_libertad", Vector3(600, 1.8, 120), Vector3(775, 6, 150)],
	["expiatorio", Vector3(-1245, 1.7, 425), Vector3(-1245, 30, 360)],
	["expiatorio_torre_apostoles", Vector3(-1245, 22, 405), Vector3(-1245, 31, 372)],
	["expiatorio_escultura", Vector3(-1250, 2.5, 398), Vector3(-1258.5, 2.2, 382.5)],
	["musa_paraninfo", Vector3(-1252, 1.7, 205), Vector3(-1260, 10, 248)],
	["san_francisco", Vector3(8, 1.7, 468), Vector3(-3.8, 12, 500)],
	["aranzazu", Vector3(-55, 1.7, 470), Vector3(-64, 9, 500)],
	["santa_monica", Vector3(-200, 25, -330), Vector3(-233, 8, -345)],
	["santuario_guadalupe", Vector3(-138, 1.7, -828), Vector3(-141, 12, -862)],
	["palacio_municipal", Vector3(-88, 1.7, -42), Vector3(-100, 9, -80)],
	["minerva_desde_vallarta_500m", Vector3(-3700, 1.8, 265), Vector3(-4217, 12, 267)],
	["minerva_desde_vallarta_900m", Vector3(-3320, 1.8, 262), Vector3(-4217, 14, 267)],
	["minerva_desde_vallarta_250m", Vector3(-3970, 1.8, 262), Vector3(-4217, 14, 267)],
	["minerva_cerca", Vector3(-4125, 1.7, 285), Vector3(-4217, 14, 267)],
	["minerva_lopezmateos_800m", Vector3(-3804, 1.8, -405), Vector3(-4217, 14, 266)],
	["arcos", Vector3(-3870, 1.7, 262), Vector3(-3950, 10, 267)],
	["ninos_heroes", Vector3(-2249, 1.7, 1165), Vector3(-2249, 16, 1104)],
	["arcos_milenio", Vector3(-3838, 1.7, 2035), Vector3(-3838, 25, 1940)],
	["estadio_jalisco", Vector3(1960, 70, -2830), Vector3(1953, 0, -3111)],
	["basilica_zapopan", Vector3(-4650, 1.7, -4890), Vector3(-4710, 16, -4912)],
	["san_pedro", Vector3(3653, 1.7, 4112), Vector3(3661, 10, 4056)],
]

var ciudad: Ciudad
var silueta: Silueta
var monumentos: Monumentos
var carpeta := ""
var solo := PackedStringArray()
var tomas: Array = TOMAS


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--monumentos-prueba="):
			carpeta = a.trim_prefix("--monumentos-prueba=")
		elif a.begins_with("--solo="):
			solo = a.trim_prefix("--solo=").split(",")
		elif a.begins_with("--tomas="):
			var lista: Variant = JSON.parse_string(FileAccess.get_file_as_string(a.trim_prefix("--tomas=")))
			if lista is Array:
				tomas = []
				for t in lista:
					tomas.append([str(t[0]), Vector3(t[1][0], t[1][1], t[1][2]), Vector3(t[2][0], t[2][1], t[2][2])])
	DirAccess.make_dir_recursive_absolute(carpeta)
	var raiz := get_tree().current_scene
	ciudad = raiz.get_node("Ciudad")
	silueta = raiz.get_node("Silueta")
	monumentos = raiz.get_node("Monumentos")
	for n in ["Streaming", "Peatones", "Transito"]:
		var nodo := raiz.get_node_or_null(n)
		if nodo:
			nodo.queue_free()
	_correr.call_deferred()


func _correr() -> void:
	var jugador := ciudad.objetivo
	var cam := Camera3D.new()
	cam.near = 0.2
	cam.far = 6000.0
	get_tree().current_scene.add_child(cam)
	for t in tomas:
		var nombre: String = t[0]
		if not solo.is_empty() and not Array(solo).any(func(s: String) -> bool: return nombre.begins_with(s)):
			continue
		var pc: Vector3 = t[1]
		var mira: Vector3 = t[2]
		var real := Vector3(pc.x, Relieve.altura(pc.x, pc.z) + 1.0, pc.z)
		jugador.global_position = ciudad.a_escena(real)
		jugador.set("velocity", Vector3.ZERO)
		await _esperar()
		var piso_c := Relieve.altura(pc.x, pc.z)
		var piso_m := Relieve.altura(mira.x, mira.z)
		cam.global_position = ciudad.a_escena(Vector3(pc.x, piso_c + pc.y, pc.z))
		cam.look_at(ciudad.a_escena(Vector3(mira.x, piso_m + mira.y, mira.z)))
		cam.current = true
		# el jugador se queda detrás de la cámara
		jugador.global_position = ciudad.a_escena(Vector3(pc.x, piso_c + 0.5, pc.z)) - cam.global_basis.z * -3.0
		for i in 20:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var ruta := carpeta.path_join("monumentos_%s.png" % nombre)
		get_viewport().get_texture().get_image().save_png(ruta)
		var letrero := ""
		var nc := get_tree().current_scene.get_node_or_null("NombreCalle")
		if nc and nc.get("_monumento"):
			letrero = (nc.get("_monumento") as Label).text
		print("monumentos: %s -> %s | draw_calls=%d primitivas=%d objetos=%d | cuadros=%d | %s | letrero='%s' | nombre_cerca='%s'" % [
			nombre, ruta, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME), ciudad.cuadros_cargados(),
			monumentos.estadisticas(), letrero, monumentos.nombre_cerca(Vector3(pc.x, 0, pc.z))])
	print("monumentos: listo")
	get_tree().quit()


func _esperar() -> void:
	var t0 := Time.get_ticks_msec()
	var quietos := 0
	while Time.get_ticks_msec() - t0 < 60000:
		await get_tree().process_frame
		ciudad.objetivo.set("velocity", Vector3.ZERO)
		var pend := ciudad.cuadros_pendientes() + silueta.pendientes() + int(monumentos.estadisticas()["cargando"]) \
			+ (0 if monumentos.asentados() else 1)  # web: relieve de los monumentos por HTTP
		quietos = quietos + 1 if pend == 0 else 0
		if quietos > 30 and Time.get_ticks_msec() - t0 > 2500:
			return
