extends SceneTree
## Visor de monumentos aislados (sin mapa): fotos desde 4 lados, de detalle y
## de la versión lejana, para revisar los modelos al hornearlos.
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##     --resolution 1280x720 --script res://scripts/pruebas/visor_monumentos.gd -- \
##     --salida=/ruta/carpeta [--solo=catedral,minerva] [--dist=1.0] [--vistas=/ruta/vistas.json]
## --vistas: además, tomas a la medida en coordenadas LOCALES del monumento:
##   {"minerva": [["estatua", [cam x, y, z], [mira x, y, z]], …], …}

var salida := "user://visor"
var solo := PackedStringArray()
var factor := 1.0
var vistas_extra := {}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--salida="):
			salida = a.trim_prefix("--salida=")
		elif a.begins_with("--solo="):
			solo = a.trim_prefix("--solo=").split(",")
		elif a.begins_with("--dist="):
			factor = float(a.trim_prefix("--dist="))
		elif a.begins_with("--vistas="):
			var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(a.trim_prefix("--vistas=")))
			if v is Dictionary:
				vistas_extra = v
	DirAccess.make_dir_recursive_absolute(salida)
	_correr.call_deferred()


func _correr() -> void:
	var mundo := Node3D.new()
	root.add_child(mundo)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var cielo := ProceduralSkyMaterial.new()
	cielo.sky_top_color = Color(0.3, 0.5, 0.85)
	cielo.sky_horizon_color = Color(0.75, 0.8, 0.85)
	env.sky = Sky.new()
	env.sky.sky_material = cielo
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.6, 0.7)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	var we := WorldEnvironment.new()
	we.environment = env
	mundo.add_child(we)
	var sol := DirectionalLight3D.new()
	sol.transform = Transform3D(Basis.from_euler(Vector3(deg_to_rad(-50), deg_to_rad(30), 0)), Vector3.ZERO)
	sol.light_energy = 0.9
	sol.shadow_enabled = true
	sol.directional_shadow_max_distance = 400
	mundo.add_child(sol)
	var piso := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(2000, 2000)
	piso.mesh = pm
	var mp := StandardMaterial3D.new()
	mp.albedo_color = Color(0.55, 0.53, 0.5)
	piso.material_override = mp
	mundo.add_child(piso)
	var cam := Camera3D.new()
	cam.far = 5000
	cam.near = 0.3
	mundo.add_child(cam)
	cam.current = true
	var datos: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://mapa/monumentos/monumentos.json"))
	for m: Dictionary in datos["monumentos"]:
		var id: String = m["id"]
		if (not solo.is_empty() and not solo.has(id)) or not ResourceLoader.exists(m["escena"]):
			continue
		var nodo: Node3D = (load(m["escena"]) as PackedScene).instantiate()
		mundo.add_child(nodo)
		var aabb := (nodo.get_node("Detalle") as MeshInstance3D).get_aabb()
		var radio := aabb.size.length() * 0.5
		var centro := aabb.get_center()
		for nivel in ["detalle", "lejos"]:
			var det := nodo.get_node("Detalle") as GeometryInstance3D
			var lej := nodo.get_node("Lejos") as GeometryInstance3D
			det.visible = nivel == "detalle"
			lej.visible = nivel == "lejos"
			det.visibility_range_end = 0.0
			lej.visibility_range_begin = 0.0
			var vistas := [[-60.0, 15.0], [30.0, 15.0], [120.0, 25.0], [210.0, 10.0]] if nivel == "detalle" else [[-60.0, 15.0], [120.0, 10.0]]
			for v in vistas:
				var giro := deg_to_rad(float(v[0]))
				var incl := deg_to_rad(float(v[1]))
				var d := radio * 2.1 * factor
				cam.global_position = centro + Vector3(sin(giro) * cos(incl), sin(incl), cos(giro) * cos(incl)) * d
				cam.look_at(centro)
				for i in 3:
					await process_frame
				await RenderingServer.frame_post_draw
				var ruta := salida.path_join("%s_%s_%d.png" % [id, nivel, int(v[0])])
				root.get_viewport().get_texture().get_image().save_png(ruta)
		(nodo.get_node("Detalle") as GeometryInstance3D).visible = true
		(nodo.get_node("Lejos") as GeometryInstance3D).visible = false
		for v in vistas_extra.get(id, []):
			cam.global_position = Vector3(v[1][0], v[1][1], v[1][2])
			cam.look_at(Vector3(v[2][0], v[2][1], v[2][2]))
			for i in 3:
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_viewport().get_texture().get_image().save_png(salida.path_join("%s_%s.png" % [id, v[0]]))
		nodo.queue_free()
		await process_frame
	print("visor: listo en ", salida)
	quit()
