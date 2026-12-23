extends SceneTree
## Fotos del árbol realista (GLB/glTF de Poly Haven, ver recursos/props/reales/LEEME.md)
## desde varios lados, con fondo transparente, para el impostor del mobiliario
## (cuadros cruzados; scripts/herramientas/hornear_props_reales.gd).
## Necesita pantalla (render de verdad):
##
##   xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 512x512 \
##     --script res://scripts/herramientas/hornear_arbol_impostor.gd -- \
##     --fuente=/ruta/jacaranda_tree_1k.gltf [--vistas=4] [--tam=512] \
##     [--salida=res://recursos/props/reales/arbol_impostor.png]
##
## Escribe una tira de `vistas` cuadros (0°, 180/vistas°, …) de tam px de ancho,
## recortados a la altura del árbol; el tronco queda al centro y abajo de cada
## cuadro y los píxeles son cuadrados (el ancho del cuadro en metros = alto × px).

var _args := {}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var p := a.trim_prefix("--").split("=", true, 1)
		_args[p[0]] = p[1] if p.size() > 1 else ""
	_correr()


func _correr() -> void:
	var vistas := int(_args.get("vistas", "4"))
	var tam := int(_args.get("tam", "512"))
	var salida: String = _args.get("salida", "res://recursos/props/reales/arbol_impostor.png")
	var doc := GLTFDocument.new()
	var estado := GLTFState.new()
	if doc.append_from_file(_args.get("fuente", ""), estado) != OK:
		push_error("hornear_arbol_impostor: no se pudo leer la fuente")
		quit(1)
		return
	var arbol: Node3D = doc.generate_scene(estado)
	var vp := SubViewport.new()
	vp.size = Vector2i(tam, tam)
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.own_world_3d = true
	root.add_child(vp)
	vp.add_child(arbol)
	await process_frame
	var caja := AABB()
	var primero := true
	for mi: MeshInstance3D in arbol.find_children("*", "MeshInstance3D", true, false):
		var ab := mi.global_transform * mi.get_aabb()
		caja = ab if primero else caja.merge(ab)
		primero = false
		# hojas con mezcla alfa → recorte (la foto necesita alfa limpio)
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s) as BaseMaterial3D
			if m and m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				m.alpha_scissor_threshold = 0.5
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.8, 0.85)
	env.environment.ambient_light_energy = 0.55
	vp.add_child(env)
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-60, 20, 0)
	sol.light_energy = 0.85
	vp.add_child(sol)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	# centrado en el tronco (el origen del modelo), no en la copa: así las
	# vistas cruzadas comparten el tronco
	var radio := 0.0
	for x in [caja.position.x, caja.end.x]:
		for z in [caja.position.z, caja.end.z]:
			radio = maxf(radio, Vector2(x, z).length())
	var lado := maxf(caja.size.y, radio * 2.0) * 1.02
	cam.size = lado
	cam.far = lado * 4.0
	vp.add_child(cam)
	cam.current = true
	# solo la parte de abajo de cada foto (el árbol es más ancho que alto)
	var alto_px := mini(tam, ceili(tam * (caja.size.y + 0.3) / lado))
	var tira := Image.create(tam * vistas, alto_px, false, Image.FORMAT_RGBA8)
	for k in vistas:
		var ang := PI * k / vistas
		var dir := Vector3(sin(ang), 0, cos(ang))
		# base del árbol abajo de la foto: el centro de la foto a media altura del cuadro
		var foco := Vector3(0.0, caja.position.y + lado * 0.5, 0.0)
		cam.global_position = foco + dir * lado * 2.0
		cam.look_at(foco)
		for i in 6:
			await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		img.convert(Image.FORMAT_RGBA8)
		tira.blit_rect(img, Rect2i(0, tam - alto_px, tam, alto_px), Vector2i(k * tam, 0))
	tira.save_png(ProjectSettings.globalize_path(salida))
	print("impostor: %d vistas de %d px; cada cuadro mide %.2f m (fuente) y la base del árbol está en y=%.2f → %s" % [vistas, tam, lado, caja.position.y, salida])
	quit()
