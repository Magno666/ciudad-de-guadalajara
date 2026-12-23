extends SceneTree
## Mide la ciudad (Mundo.tscn) con tránsito y mobiliario y toma fotos para
## comparar modelos (carros y mobiliario low-poly contra los realistas).
##
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
##     --resolution 1280x720 --script res://scripts/pruebas/medir_modelos_reales.gd -- \
##     --fotos=/ruta/prefijo [--seg=12]
##
## Imprime draw calls / objetos / primitivas y ms por cuadro (promedio de 30 cuadros) con todo,
## sin vehículos y sin mobiliario (Mob_* y PropsCercanos), VRAM (texturas y
## total) y RAM estática. Fotos: <prefijo>_calle.png (a la altura de la gente,
## hacia el carro de tránsito más cercano), <prefijo>_cerca.png (ese carro a
## ~6 m), <prefijo>_alta.png (tránsito desde arriba) y <prefijo>_lejos.png
## (vista larga para ver los LOD).

var _args := {}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var p := a.trim_prefix("--").split("=", true, 1)
		_args[p[0]] = p[1] if p.size() > 1 else ""
	_correr()


## Promedio de draw calls, objetos y primitivas; w = ms por cuadro (reloj de pared).
func _medir(cuadros := 30) -> Vector4:
	var suma := Vector3.ZERO
	await RenderingServer.frame_post_draw
	var t0 := Time.get_ticks_usec()
	for i in cuadros:
		await RenderingServer.frame_post_draw
		suma += Vector3(
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	var ms := (Time.get_ticks_usec() - t0) / 1000.0 / cuadros
	var p := suma / cuadros
	return Vector4(p.x, p.y, p.z, ms)


func _txt(v: Vector4) -> String:
	return "dc=%.0f obj=%.0f prim=%.0f ms=%.1f" % [v.x, v.y, v.z, v.w]


func _foto(ruta: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ruta)
	print("foto: ", ruta)


func _mobiliario(n: Node, lista: Array) -> void:
	if n is Node3D and (n.name.begins_with("Mob_") or n.name == "PropsCercanos" or n.name == "ArbolesOsm"):
		lista.append(n)
		return
	for h in n.get_children():
		_mobiliario(h, lista)


func _correr() -> void:
	var fotos: String = _args.get("fotos", "")
	var seg := float(_args.get("seg", "12"))
	var mundo: Node3D = load("res://escenas/Mundo.tscn").instantiate()
	root.add_child(mundo)
	current_scene = mundo
	await create_timer(seg).timeout
	var todo := await _medir()
	var carros := get_nodes_in_group("vehiculos")
	for c in carros:
		(c as Node3D).visible = false
	var sin_carros := await _medir()
	for c in carros:
		(c as Node3D).visible = true
	var mob: Array = []
	_mobiliario(mundo, mob)
	for m in mob:
		(m as Node3D).visible = false
	var sin_mob := await _medir()
	for m in mob:
		(m as Node3D).visible = true
	await _medir(5)
	print("ciudad: vehículos=%d, nodos de mobiliario=%d" % [carros.size(), mob.size()])
	print("  todo:          ", _txt(todo))
	print("  sin vehículos: ", _txt(sin_carros), "  → vehículos cuestan dc=%.0f prim=%.0f" % [todo.x - sin_carros.x, todo.z - sin_carros.z])
	print("  sin mobiliario:", _txt(sin_mob), "  → mobiliario cuesta dc=%.0f prim=%.0f" % [todo.x - sin_mob.x, todo.z - sin_mob.z])
	print("  VRAM: texturas %.1f MB, total %.1f MB; RAM estática %.1f MB" % [
		Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0,
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0])
	if fotos == "":
		quit()
		return
	var j := mundo.get_node("Jugador") as Node3D
	var cam := Camera3D.new()
	cam.far = 1500
	cam.fov = 70
	mundo.add_child(cam)
	var cercano: Node3D = null
	for c in carros:
		var d := (c as Node3D).global_position.distance_to(j.global_position)
		if d > 6.0 and (cercano == null or d < cercano.global_position.distance_to(j.global_position)):
			cercano = c
	# a la altura de la gente, viendo hacia el carro más cercano
	var hacia := Vector3.FORWARD
	if cercano:
		hacia = (cercano.global_position - j.global_position) * Vector3(1, 0, 1)
		hacia = hacia.normalized()
	cam.global_position = j.global_position + Vector3.UP * 1.7
	cam.look_at(cam.global_position + hacia * 10.0 + Vector3.DOWN * 0.6)
	cam.current = true
	await _medir(10)
	var calle := await _medir(20)
	print("  calle:        ", _txt(calle))
	await _foto(fotos + "_calle.png")
	if cercano:
		var lado := cercano.global_basis.x * 4.2 - cercano.global_basis.z * 4.0
		cam.global_position = cercano.global_position + lado + Vector3.UP * 1.5
		cam.look_at(cercano.global_position + Vector3.UP * 0.7)
		await _medir(10)
		await _foto(fotos + "_cerca.png")
	cam.global_position = j.global_position + Vector3(-35, 30, 35)
	cam.look_at(j.global_position + Vector3(0, 0, -20))
	await _medir(10)
	var alta := await _medir(20)
	print("  vista alta:   ", _txt(alta))
	await _foto(fotos + "_alta.png")
	cam.global_position = j.global_position + Vector3(0, 9, 0) - hacia * 5.0
	cam.look_at(j.global_position + hacia * 120.0)
	await _medir(10)
	var lejos := await _medir(20)
	print("  vista lejana: ", _txt(lejos))
	await _foto(fotos + "_lejos.png")
	quit()
