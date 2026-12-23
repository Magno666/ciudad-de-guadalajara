extends SceneTree
## Mide lo que cuestan los carros al dibujarse (draw calls, objetos, primitivas)
## y toma fotos para comparar los modelos antes y después de hornearlos.
##
## Banco (escena chica, sin ciudad; un modelo a la vez a varias distancias):
##   godot --path . --rendering-driver opengl3 --resolution 1280x720 \
##     --script res://scripts/pruebas/medir_carros.gd -- --banco \
##     [--dir=res://escenas/vehiculos/modelos/] --fotos=/ruta/prefijo
##   → por modelo: dc/obj/prim extra a 8, 45, 100 y 180 m, y fotos
##     <prefijo>_<modelo>.png (3/4 de frente) y <prefijo>_<modelo>_atras.png;
##     y los 6 en fila a 20, 50 y 90 m: <prefijo>_fila_<d>m.png.
##   --sin_sombras apaga las sombras del sol.
##
## Ciudad (Mundo.tscn con tránsito, preset de vista según --vista=):
##   godot --path . --rendering-driver opengl3 --resolution 1280x720 \
##     --script res://scripts/pruebas/medir_carros.gd -- --ciudad --vista=media \
##     --fotos=/ruta/prefijo [--seg=10]
##   → promedio de 30 cuadros con y sin vehículos (grupo "vehiculos" oculto),
##     fotos <prefijo>_ciudad.png, <prefijo>_ciudad_cerca.png (el vehículo más
##     cercano) y una aérea baja <prefijo>_ciudad_alta.png.

const MODELOS := ["compacto", "sedan", "taxi", "pickup", "patrulla", "combi"]
const DISTANCIAS := [8.0, 45.0, 100.0, 180.0]

var _args := {}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var p := a.trim_prefix("--").split("=", true, 1)
		_args[p[0]] = p[1] if p.size() > 1 else ""
	if _args.has("ciudad"):
		_ciudad()
	else:
		_banco()


func _medir(cuadros := 30) -> Vector3:
	var suma := Vector3.ZERO
	for i in cuadros:
		await RenderingServer.frame_post_draw
		suma += Vector3(
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	return suma / cuadros


func _foto(ruta: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ruta)
	print("foto: ", ruta)


# ---------------------------------------------------------------- banco

func _banco() -> void:
	var dir: String = _args.get("dir", "res://escenas/vehiculos/modelos/")
	var fotos: String = _args.get("fotos", "")
	var escena := Node3D.new()
	root.add_child(escena)
	var amb := Environment.new()
	var cielo := Sky.new()
	cielo.sky_material = ProceduralSkyMaterial.new()
	amb.background_mode = Environment.BG_SKY
	amb.sky = cielo
	amb.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	var we := WorldEnvironment.new()
	we.environment = amb
	escena.add_child(we)
	var sol := DirectionalLight3D.new()  # como el Sol de Mundo.tscn
	sol.transform = Transform3D(Basis(Vector3(0.866025, 0, -0.5), Vector3(-0.25, 0.866025, -0.433013),
		Vector3(0.433013, 0.5, 0.75)), Vector3(0, 20, 0))
	sol.light_energy = 0.6
	sol.shadow_enabled = not _args.has("sin_sombras")
	sol.directional_shadow_max_distance = 120.0
	escena.add_child(sol)
	var piso := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(600, 600)
	piso.mesh = pm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.45, 0.45, 0.47)
	piso.material_override = mat
	escena.add_child(piso)
	var cam := Camera3D.new()
	cam.far = 1000
	escena.add_child(cam)
	cam.current = true
	for i in 3:
		await process_frame
	print("banco: dir=", dir)
	# vacío: cámara mirando a lo largo de -Z
	cam.global_transform = Transform3D(Basis.IDENTITY, Vector3(0, 1.6, 0))
	var vacio := await _medir(10)
	print("vacío: dc=%d obj=%d prim=%d" % [vacio.x, vacio.y, vacio.z])
	var tot := {}
	for nombre: String in MODELOS:
		var ruta := dir.path_join(nombre + ".tscn")
		if not ResourceLoader.exists(ruta):
			print("  falta ", ruta)
			continue
		var m: Node3D = load(ruta).instantiate()
		escena.add_child(m)
		var linea := "%-9s" % nombre
		for d: float in DISTANCIAS:
			cam.global_transform = Transform3D(Basis.IDENTITY, Vector3(0, 1.6, 0))
			m.global_transform = Transform3D(Basis(Vector3.UP, 0.6), Vector3(0, 0, -d))
			var r := await _medir(6)
			var x := r - vacio
			linea += "  %3dm: dc=%2d obj=%2d prim=%5d" % [d, x.x, x.y, x.z]
			tot[d] = tot.get(d, Vector3.ZERO) + x
		print(linea)
		if fotos != "":
			m.global_transform = Transform3D.IDENTITY
			cam.fov = 38.0
			cam.global_position = Vector3(-3.6, 1.9, -4.6)
			cam.look_at(Vector3(0, 0.7, 0))
			await _medir(3)
			await _foto("%s_%s.png" % [fotos, nombre])
			cam.global_position = Vector3(3.8, 2.2, 4.4)
			cam.look_at(Vector3(0, 0.7, 0))
			await _medir(3)
			await _foto("%s_%s_atras.png" % [fotos, nombre])
			cam.fov = 75.0
		m.queue_free()
		await process_frame
	if fotos != "":
		# fila con los 6 modelos a 20, 50 y 90 m (cerca / medio / lejos) con el FOV del juego
		var fila: Array[Node3D] = []
		for i in MODELOS.size():
			var ruta := dir.path_join(MODELOS[i] + ".tscn")
			if ResourceLoader.exists(ruta):
				var m: Node3D = load(ruta).instantiate()
				escena.add_child(m)
				fila.append(m)
		cam.fov = 75.0
		for d: float in [20.0, 50.0, 90.0]:
			for i in fila.size():
				fila[i].global_transform = Transform3D(Basis(Vector3.UP, 0.9),
					Vector3((i - 2.5) * 2.4 * d / 20.0, 0, -d))
			cam.global_transform = Transform3D(Basis.IDENTITY, Vector3(0, 1.6, 0))
			cam.look_at(Vector3(0, 0.8, -d))
			await _medir(4)
			await _foto("%s_fila_%dm.png" % [fotos, d])
		for m in fila:
			m.queue_free()
	var linea_t := "promedio "
	for d: float in DISTANCIAS:
		var x: Vector3 = tot.get(d, Vector3.ZERO) / MODELOS.size()
		linea_t += "  %3dm: dc=%4.1f obj=%4.1f prim=%5d" % [d, x.x, x.y, x.z]
	print(linea_t)
	quit()


# ---------------------------------------------------------------- ciudad

func _ciudad() -> void:
	var fotos: String = _args.get("fotos", "")
	var seg := float(_args.get("seg", "10"))
	var mundo: Node3D = load("res://escenas/Mundo.tscn").instantiate()
	root.add_child(mundo)
	current_scene = mundo
	await create_timer(seg).timeout
	var con := await _medir()
	var carros := get_nodes_in_group("vehiculos")
	var visibles := 0
	for c in carros:
		if (c as Node3D).is_visible_in_tree():
			visibles += 1
	if fotos != "":
		await _foto(fotos + "_ciudad.png")
	for c in carros:
		(c as Node3D).visible = false
	var sin := await _medir()
	print("ciudad: vehículos=%d (visibles %d)" % [carros.size(), visibles])
	print("  con vehículos: dc=%.0f obj=%.0f prim=%.0f" % [con.x, con.y, con.z])
	print("  sin vehículos: dc=%.0f obj=%.0f prim=%.0f" % [sin.x, sin.y, sin.z])
	print("  costo vehículos: dc=%.0f obj=%.0f prim=%.0f" % [con.x - sin.x, con.y - sin.y, con.z - sin.z])
	for c in carros:
		(c as Node3D).visible = true
	if fotos != "":
		var j := mundo.get_node("Jugador") as Node3D
		var cam := Camera3D.new()
		cam.far = 1500
		mundo.add_child(cam)
		# de cerca: el vehículo más cercano al jugador, a ~7 m
		var cercano: Node3D = null
		for c in carros:
			if cercano == null or (c as Node3D).global_position.distance_to(j.global_position) < cercano.global_position.distance_to(j.global_position):
				cercano = c
		if cercano:
			var lado := cercano.global_basis.x * 5.0 - cercano.global_basis.z * 4.5
			cam.global_position = cercano.global_position + lado + Vector3.UP * 1.8
			cam.look_at(cercano.global_position + Vector3.UP * 0.6)
			cam.current = true
			await _medir(10)
			await _foto(fotos + "_ciudad_cerca.png")
		# vista alta sobre el jugador para ver el tránsito
		cam.global_position = j.global_position + Vector3(-35, 30, 35)
		cam.look_at(j.global_position + Vector3(0, 0, -20))
		cam.current = true
		await _medir(10)
		var alta := await _medir(30)
		print("  vista alta con vehículos: dc=%.0f obj=%.0f prim=%.0f" % [alta.x, alta.y, alta.z])
		await _foto(fotos + "_ciudad_alta.png")
	quit()
